extends RefCounted
## Terrenos para fazenda (v0.8) — monta o terreno cercado com portão, placa "Terreno à venda",
## livro da fazenda, canteiros (FieldBed) e as obras escondidas (aparecem quando construídas):
## celeiro (guarda tudo), poço, galinheiro com galinhas e ninhos, curral com vacas e baldes,
## casa dos trabalhadores e pomar. scripts/world/land_plot.gd cuida do resto.
## Coordenadas locais: portão na frente (+Z), chão em y = 0.

const WP := preload("res://tools/world_places.gd")
const LP := preload("res://scripts/world/land_plot.gd")

var wp: WP


func _init(places: WP) -> void:
	wp = places


func T(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


func box(b: WP.Batch, key: String, size: Vector3, t: Transform3D, collide := false) -> void:
	wp.box(b, key, size, t, collide)


func cyl(b: WP.Batch, key: String, top: float, bottom: float, h: float, t: Transform3D, segs := 10) -> void:
	wp.cyl(b, key, top, bottom, h, t, segs)


## Terreno do lugar i de wg.places: [nome, "farmland", x, z, raio, tipo, cidade perto].
func build_place(parent: Node3D, i: int) -> Node3D:
	var pl: Array = wp.wg.places[i]
	var kind: String = pl[5] if pl.size() > 5 else "horta"
	var c := Vector3(pl[2], wp.wg.place_h[i], pl[3])
	# portão virado para a vila mais perto
	var best := INF
	var town := ""
	var face := Vector2(0, 1)
	for q: Array in wp.wg.places:
		if q[1] in ["village", "city", "hamlet", "homestead"]:
			var d := Vector2(q[2] - c.x, q[3] - c.z)
			if d.length() < best:
				best = d.length()
				town = q[0]
				face = d.normalized()
	var xf := Transform3D(Basis(Vector3.UP, atan2(face.x, face.y)), c)
	return build(parent, xf, kind, String(pl[0]), town)


func build(parent: Node3D, xf: Transform3D, kind: String, title: String, town: String) -> Node3D:
	var k: Dictionary = LP.KINDS[kind]
	var root := Node3D.new()
	root.name = "Land_" + title.replace(" ", "")
	root.transform = xf
	root.set_script(LP)
	root.set("kind", kind)
	root.set("prop_name", title)
	root.set("town", town)
	root.set("price", k.price)
	parent.add_child(root)
	var W: float = k.w
	var D: float = k.d
	var hx := W * 0.5
	var hz := D * 0.5
	var cols: int = k.cols
	var rows: int = k.rows
	var b := WP.Batch.new()
	# chão de terra batida no caminho do portão e a cerca com portão
	box(b, "dirt", Vector3(3.0, 0.04, D * 0.35), T(0, 0.02, hz - D * 0.175))
	_fence(b, Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz))
	_fence(b, Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz))
	_fence(b, Vector3(hx, 0, -hz), Vector3(hx, 0, hz))
	_fence(b, Vector3(-hx, 0, hz), Vector3(-1.6, 0, hz))
	_fence(b, Vector3(1.6, 0, hz), Vector3(hx, 0, hz))
	for sx: float in [-1.0, 1.0]:
		box(b, "wood_dark", Vector3(0.2, 2.2, 0.2), T(sx * 1.6, 1.1, hz))
	box(b, "wood_dark", Vector3(3.6, 0.2, 0.22), T(0, 2.25, hz))
	wp.flush(b, root, "Fence", 160.0, false)
	# canteiros
	var beds := Node3D.new()
	beds.name = "Beds"
	root.add_child(beds)
	var sb := WP.Batch.new()
	for r in rows:
		for cc in cols:
			var p := Vector3(-hx + 2.2 + cc * 2.8, 0, -hz + 4.0 + r * 6.0)
			box(sb, "soil", Vector3(1.95, 0.14, 4.9), T(p.x, 0.05, p.z))
			for f in 3:
				box(sb, "dirt", Vector3(0.12, 0.05, 4.7), T(p.x - 0.55 + f * 0.55, 0.14, p.z))
			var bed := StaticBody3D.new()
			bed.name = "Bed%d" % (r * cols + cc)
			bed.set_script(load("res://scripts/world/field_bed.gd"))
			bed.position = p
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(1.8, 0.4, 4.7)
			cs.shape = bs
			cs.position.y = 0.2
			bed.add_child(cs)
			beds.add_child(bed)
			# cenouras maduras: pontinhos laranja (aparecem na colheita)
			var tops := WP.Batch.new()
			for z in 9:
				for x in 3:
					box(tops, "carrot", Vector3(0.06, 0.05, 0.06), T(-0.5 + x * 0.5, 0.15, -2.0 + z * 0.5))
			var tn := wp.flush(tops, bed, "Tops", 60.0, false)
			if tn:
				tn.name = "Tops"
				tn.visible = false
	wp.flush(sb, root, "Soil", 180.0, false)
	var xr0 := -hx + 2.2 + (cols - 1) * 2.8 + 3.0
	# livro da fazenda (púlpito no portão) e placa de venda
	var led := _body(root, "Ledger", T(-2.3, 0, hz - 1.2, 0.0), Vector3(0.7, 1.2, 0.6), "res://scripts/world/farm_ledger.gd")
	var lb := WP.Batch.new()
	box(lb, "wood_dark", Vector3(0.18, 1.0, 0.18), T(0, 0.5, 0))
	box(lb, "wood", Vector3(0.6, 0.06, 0.45), Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, 1.05, 0)))
	box(lb, "paper", Vector3(0.5, 0.02, 0.36), Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, 1.09, 0)))
	box(lb, "wood", Vector3(0.12, 0.2, 0.1), T(0.34, 1.2, -0.2))
	wp.flush(lb, led, "Mesh", 80.0)
	led.position.y = 0.0
	(led.get_node("Shape") as Node3D).position.y = 0.6
	_sign(root, hz, title, k.name, int(k.price))
	# obras
	_barn(root, T(xr0 + 3.2, 0, -hz + 3.0))
	_well(root, T(maxf(xr0 + 3.0, 2.8) if kind != "fazenda" else xr0 + 5.0, 0, hz - 3.0))
	_coop(root, T(hx - 2.5, 0, -hz + 2.5))
	if "corral" in k.builds:
		_corral(root, T(hx - 4.0, 0, 1.5))
	if "lodge" in k.builds:
		_lodge(root, T(hx - 3.0, 0, hz - 3.6, PI))
	if "orchard" in k.builds:
		_orchard(root, T(-hx + 6.5, 0, hz - 4.5))
	return root


func _fence(b: WP.Batch, a: Vector3, c: Vector3) -> void:
	wp.fence(b, a, c)
	var v := c - a
	b.cols.append([Vector3(0.15, 1.1, v.length()), T((a.x + c.x) * 0.5, 0.55, (a.z + c.z) * 0.5, atan2(v.x, v.z))])


func _body(root: Node, node_name: String, xf: Transform3D, size: Vector3, script: String) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.set_script(load(script))
	sb.transform = xf
	sb.collision_layer = 1 | 4
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position.y = size.y * 0.5
	sb.add_child(cs)
	root.add_child(sb)
	return sb


func _sign(root: Node3D, hz: float, title: String, kind_name: String, price: int) -> void:
	var sb := _body(root, "Sign", T(2.6, 0, hz + 1.4, -0.25), Vector3(0.6, 1.8, 0.3), "res://scripts/world/property_sign.gd")
	var b := WP.Batch.new()
	box(b, "wood_dark", Vector3(0.1, 1.7, 0.1), T(0, 0.85, 0))
	box(b, "wood", Vector3(1.0, 0.55, 0.05), T(0, 1.45, 0.06))
	wp.flush(b, sb, "Mesh", 80.0)
	var l := Label3D.new()
	l.name = "Text"
	l.text = "TERRENO À VENDA\n%s · %s\n%d moedas" % [title, kind_name, price]
	l.font_size = 26
	l.pixel_size = 0.003
	l.outline_size = 6
	l.modulate = Color(0.2, 0.12, 0.06)
	l.outline_modulate = Color(0.95, 0.88, 0.7)
	l.position = Vector3(0, 1.45, 0.095)
	l.visibility_range_end = 25.0
	sb.add_child(l)


func _group(root: Node3D, node_name: String, xf: Transform3D) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.transform = xf
	n.visible = false
	root.add_child(n)
	var w := Marker3D.new()
	w.name = "Work"
	n.add_child(w)
	return n


## Celeiro de tábuas com portas grandes; as portas abrem o estoque (sementes e colheita).
func _barn(root: Node3D, xf: Transform3D) -> void:
	var n := _group(root, "Barn", xf)
	(n.get_node("Work") as Node3D).position = Vector3(0, 0, 3.0)
	var b := WP.Batch.new()
	var w := 5.0
	var d := 4.0
	var h := 3.0
	box(b, "planks", Vector3(w, h, 0.2), T(0, h * 0.5, -d * 0.5), true)
	for sx: float in [-1.0, 1.0]:
		box(b, "planks", Vector3(0.2, h, d), T(sx * w * 0.5, h * 0.5, 0), true)
		box(b, "planks", Vector3(1.4, h, 0.2), T(sx * 1.8, h * 0.5, d * 0.5), true)
		box(b, "wood_dark", Vector3(1.1, 2.4, 0.1), T(sx * 0.55, 1.2, d * 0.5 + 0.06))
		box(b, "wood", Vector3(0.08, 2.2, 0.08), T(sx * 0.55, 1.2, d * 0.5 + 0.12))
	box(b, "planks", Vector3(2.2, h - 2.4, 0.2), T(0, 2.4 + (h - 2.4) * 0.5, d * 0.5), true)
	box(b, "wood_dark", Vector3(2.2, 0.1, 0.12), T(0, 2.45, d * 0.5 + 0.1))
	wp._roof(b, Vector3(w + 0.6, 1.8, d + 0.6), T(0, h + 0.9, 0), "roof")
	box(b, "straw", Vector3(1.0, 0.5, 0.8), T(-w * 0.5 - 0.6, 0.25, 1.2), true)
	box(b, "straw", Vector3(0.9, 0.45, 0.7), T(-w * 0.5 - 0.6, 0.72, 1.2, 0.2))
	box(b, "planks", Vector3(w - 0.3, 0.1, d - 0.3), T(0, 0.05, 0))
	wp.flush(b, n, "Mesh", 300.0)
	var st := _body(n, "Store", T(0, 0, d * 0.5 + 0.2), Vector3(2.2, 2.4, 0.3), "res://scripts/world/property_storage.gd")
	st.set("kind", "barn")


func _well(root: Node3D, xf: Transform3D) -> void:
	var n := _group(root, "Well", xf)
	var b := WP.Batch.new()
	wp.well(b, T(0, 0, 0))
	box(b, "wood", Vector3(0.5, 0.35, 0.5), T(1.6, 0.18, 0.3), true)
	wp.flush(b, n, "Mesh", 200.0)


func _hen(color: Color) -> Node3D:
	var h := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.15
	sm.height = 0.24
	sm.radial_segments = 10
	sm.rings = 6
	body.mesh = sm
	body.material_override = mat
	body.position = Vector3(0, 0.2, 0)
	body.scale = Vector3(0.85, 1.0, 1.25)
	h.add_child(body)
	var tail := MeshInstance3D.new()
	var tm := PrismMesh.new()
	tm.size = Vector3(0.14, 0.16, 0.05)
	tail.mesh = tm
	tail.material_override = mat
	tail.position = Vector3(0, 0.3, -0.17)
	tail.rotation.x = -0.4
	h.add_child(tail)
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 0.3, 0.13)
	h.add_child(head)
	var hm := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.06
	hs.height = 0.12
	hs.radial_segments = 8
	hs.rings = 4
	hm.mesh = hs
	hm.material_override = mat
	hm.position = Vector3(0, 0.05, 0.05)
	head.add_child(hm)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.8, 0.12, 0.08)
	var comb := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.02, 0.05, 0.07)
	comb.mesh = cm
	comb.material_override = red
	comb.position = Vector3(0, 0.12, 0.05)
	head.add_child(comb)
	var yel := StandardMaterial3D.new()
	yel.albedo_color = Color(0.9, 0.65, 0.15)
	var beak := MeshInstance3D.new()
	var bm := PrismMesh.new()
	bm.size = Vector3(0.04, 0.05, 0.04)
	beak.mesh = bm
	beak.material_override = yel
	beak.position = Vector3(0, 0.05, 0.12)
	beak.rotation.x = PI * 0.5
	head.add_child(beak)
	for sx: float in [-0.05, 0.05]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.02, 0.12, 0.02)
		leg.mesh = lm
		leg.material_override = yel
		leg.position = Vector3(sx, 0.06, 0)
		h.add_child(leg)
	for m in h.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(m as MeshInstance3D).visibility_range_end = 45.0
	return h


## Galinheiro: casinha de tábuas com telhado, ninhos com ovos na frente e um cercadinho com 4 galinhas.
func _coop(root: Node3D, xf: Transform3D) -> void:
	var n := _group(root, "Coop", xf)
	(n.get_node("Work") as Node3D).position = Vector3(-1.2, 0, 1.6)
	var b := WP.Batch.new()
	box(b, "planks", Vector3(2.6, 1.6, 2.0), T(0, 0.8, 0), true)
	wp._roof(b, Vector3(3.0, 0.8, 2.4), T(0, 2.0, 0), "thatch")
	box(b, "wood_dark", Vector3(0.5, 0.6, 0.05), T(0.6, 0.35, 1.02))
	box(b, "wood", Vector3(0.3, 0.05, 0.9), Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0.6, 0.2, 1.4)))
	# ninhos (caixa com palha) encostados na frente
	box(b, "wood", Vector3(1.0, 0.35, 0.45), T(-0.6, 0.45, 1.25), true)
	box(b, "straw", Vector3(0.9, 0.06, 0.38), T(-0.6, 0.63, 1.25))
	# cercadinho na frente
	var yz := 2.8
	for seg: Array in [[Vector3(-1.8, 0, 1.0), Vector3(-1.8, 0, yz + 1.5)], [Vector3(1.8, 0, 1.0), Vector3(1.8, 0, yz + 1.5)],
			[Vector3(-1.8, 0, yz + 1.5), Vector3(1.8, 0, yz + 1.5)]]:
		var a: Vector3 = seg[0]
		var c: Vector3 = seg[1]
		var v := c - a
		box(b, "wood", Vector3(0.05, 0.05, v.length()), T((a.x + c.x) * 0.5, 0.5, (a.z + c.z) * 0.5, atan2(v.x, v.z)))
		box(b, "wood", Vector3(0.05, 0.05, v.length()), T((a.x + c.x) * 0.5, 0.25, (a.z + c.z) * 0.5, atan2(v.x, v.z)))
		for k in int(v.length() / 0.9) + 1:
			var p := a + v.normalized() * k * 0.9
			box(b, "wood_dark", Vector3(0.06, 0.6, 0.06), T(p.x, 0.3, p.z))
		b.cols.append([Vector3(0.1, 0.6, v.length()), T((a.x + c.x) * 0.5, 0.3, (a.z + c.z) * 0.5, atan2(v.x, v.z))])
	box(b, "straw", Vector3(3.4, 0.02, 2.8), T(0, 0.02, yz))
	wp.flush(b, n, "Mesh", 200.0)
	var eggs := Node3D.new()
	eggs.name = "Eggs"
	n.add_child(eggs)
	var em := StandardMaterial3D.new()
	em.albedo_color = Color(0.95, 0.9, 0.8)
	var es := SphereMesh.new()
	es.radius = 0.035
	es.height = 0.09
	es.radial_segments = 8
	es.rings = 4
	for i in 12:
		var e := MeshInstance3D.new()
		e.mesh = es
		e.material_override = em
		e.position = Vector3(-0.95 + (i % 6) * 0.14, 0.7, 1.15 + (i / 6) * 0.15)
		e.visible = false
		e.visibility_range_end = 30.0
		eggs.add_child(e)
	var col := _body(n, "Nests", T(-0.6, 0, 1.25), Vector3(1.0, 0.8, 0.5), "res://scripts/world/farm_collect.gd")
	col.set("what", "egg")
	var hens := Node3D.new()
	hens.name = "Hens"
	hens.set_script(load("res://scripts/world/farm_animals.gd"))
	hens.set("half", Vector2(1.4, 1.0))
	hens.set("speed", 0.35)
	hens.position = Vector3(0, 0, yz)
	n.add_child(hens)
	var colors := [Color(0.95, 0.93, 0.88), Color(0.6, 0.35, 0.18), Color(0.85, 0.6, 0.3), Color(0.25, 0.2, 0.18)]
	for i in 4:
		var h := _hen(colors[i])
		h.position = Vector3(-1.0 + i * 0.6, 0, -0.5 + (i % 2) * 0.8)
		h.rotation.y = i * 1.7
		hens.add_child(h)


func _cow(seed_i: int) -> Node3D:
	var c := Node3D.new()
	var hide := StandardMaterial3D.new()
	hide.albedo_color = [Color(0.42, 0.27, 0.16), Color(0.85, 0.82, 0.76), Color(0.3, 0.22, 0.16)][seed_i % 3]
	hide.roughness = 0.95
	var dark := StandardMaterial3D.new()
	dark.albedo_color = hide.albedo_color * 0.55
	var pink := StandardMaterial3D.new()
	pink.albedo_color = Color(0.85, 0.6, 0.55)
	var body := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.42
	cm.height = 1.9
	cm.radial_segments = 12
	cm.rings = 4
	body.mesh = cm
	body.material_override = hide
	body.rotation.x = PI * 0.5
	body.position = Vector3(0, 1.0, 0)
	body.scale = Vector3(1.0, 1.0, 1.08)
	c.add_child(body)
	var udder := MeshInstance3D.new()
	var us := SphereMesh.new()
	us.radius = 0.15
	us.height = 0.22
	udder.mesh = us
	udder.material_override = pink
	udder.position = Vector3(0, 0.6, -0.35)
	c.add_child(udder)
	for p: Vector3 in [Vector3(-0.24, 0, 0.6), Vector3(0.24, 0, 0.6), Vector3(-0.24, 0, -0.6), Vector3(0.24, 0, -0.6)]:
		var leg := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.09
		lm.bottom_radius = 0.07
		lm.height = 0.75
		lm.radial_segments = 6
		leg.mesh = lm
		leg.material_override = hide
		leg.position = p + Vector3(0, 0.37, 0)
		c.add_child(leg)
		var hoof := MeshInstance3D.new()
		var hm := CylinderMesh.new()
		hm.top_radius = 0.08
		hm.bottom_radius = 0.09
		hm.height = 0.08
		hm.radial_segments = 6
		hoof.mesh = hm
		hoof.material_override = dark
		hoof.position = p + Vector3(0, 0.04, 0)
		c.add_child(hoof)
	var tail := MeshInstance3D.new()
	var tlm := CylinderMesh.new()
	tlm.top_radius = 0.03
	tlm.bottom_radius = 0.02
	tlm.height = 0.7
	tail.mesh = tlm
	tail.material_override = dark
	tail.position = Vector3(0, 0.95, -1.05)
	tail.rotation.x = 0.25
	c.add_child(tail)
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.25, 0.95)
	c.add_child(head)
	var hb := MeshInstance3D.new()
	var hbm := BoxMesh.new()
	hbm.size = Vector3(0.36, 0.38, 0.55)
	hb.mesh = hbm
	hb.material_override = hide
	hb.position = Vector3(0, -0.05, 0.25)
	hb.rotation.x = 0.35
	head.add_child(hb)
	var muzzle := MeshInstance3D.new()
	var mm := BoxMesh.new()
	mm.size = Vector3(0.32, 0.22, 0.16)
	muzzle.mesh = mm
	muzzle.material_override = pink
	muzzle.position = Vector3(0, -0.2, 0.5)
	muzzle.rotation.x = 0.35
	head.add_child(muzzle)
	var horn := StandardMaterial3D.new()
	horn.albedo_color = Color(0.9, 0.85, 0.7)
	for sx: float in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(0.2, 0.06, 0.1)
		ear.mesh = em
		ear.material_override = hide
		ear.position = Vector3(sx * 0.24, 0.08, 0.1)
		head.add_child(ear)
		var hr := MeshInstance3D.new()
		var hrm := CylinderMesh.new()
		hrm.top_radius = 0.01
		hrm.bottom_radius = 0.035
		hrm.height = 0.16
		hr.mesh = hrm
		hr.material_override = horn
		hr.position = Vector3(sx * 0.14, 0.2, 0.08)
		hr.rotation.z = -sx * 0.6
		head.add_child(hr)
	for m in c.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).visibility_range_end = 80.0
	return c


## Curral: cerca de troncos, cocho com feno, baldes de leite na porteira e duas vacas pastando.
func _corral(root: Node3D, xf: Transform3D) -> void:
	var n := _group(root, "Corral", xf)
	(n.get_node("Work") as Node3D).position = Vector3(-3.6, 0, 1.6)
	var b := WP.Batch.new()
	var hw := 3.0
	var hd := 2.5
	for seg: Array in [[Vector3(-hw, 0, -hd), Vector3(hw, 0, -hd)], [Vector3(-hw, 0, hd), Vector3(hw, 0, hd)],
			[Vector3(hw, 0, -hd), Vector3(hw, 0, hd)], [Vector3(-hw, 0, -hd), Vector3(-hw, 0, 0.6)]]:
		_fence(b, seg[0], seg[1])
	box(b, "wood", Vector3(0.5, 0.4, 1.8), T(hw - 0.5, 0.3, -0.6), true)
	box(b, "straw", Vector3(0.4, 0.15, 1.7), T(hw - 0.5, 0.52, -0.6))
	box(b, "dirt", Vector3(hw * 2.0 - 0.2, 0.02, hd * 2.0 - 0.2), T(0, 0.015, 0))
	# banquinho e mesa dos baldes do lado de fora da porteira
	box(b, "wood", Vector3(0.9, 0.06, 0.5), T(-hw - 0.7, 0.55, 1.6), true)
	for sx: float in [-0.38, 0.38]:
		box(b, "wood_dark", Vector3(0.06, 0.55, 0.4), T(-hw - 0.7 + sx, 0.27, 1.6))
	wp.flush(b, n, "Mesh", 220.0)
	var pails := Node3D.new()
	pails.name = "Pails"
	n.add_child(pails)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.55, 0.4, 0.25)
	var milk := StandardMaterial3D.new()
	milk.albedo_color = Color(0.96, 0.95, 0.9)
	for i in 6:
		var pnode := Node3D.new()
		pnode.position = Vector3(-hw - 1.0 + (i % 3) * 0.3, 0.58, 1.5 + (i / 3) * 0.22)
		pnode.visible = false
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.1
		cm.bottom_radius = 0.08
		cm.height = 0.2
		cm.radial_segments = 8
		mi.mesh = cm
		mi.material_override = pm
		mi.position.y = 0.1
		pnode.add_child(mi)
		var top := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.09
		tm.bottom_radius = 0.09
		tm.height = 0.01
		tm.radial_segments = 8
		top.mesh = tm
		top.material_override = milk
		top.position.y = 0.19
		pnode.add_child(top)
		pails.add_child(pnode)
	var col := _body(n, "Milk", T(-hw - 0.7, 0, 1.6), Vector3(1.0, 0.9, 0.6), "res://scripts/world/farm_collect.gd")
	col.set("what", "milk")
	var herd := Node3D.new()
	herd.name = "Cows"
	herd.set_script(load("res://scripts/world/farm_animals.gd"))
	herd.set("half", Vector2(hw - 1.3, hd - 1.2))
	herd.set("speed", 0.25)
	n.add_child(herd)
	for i in 2:
		var cw := _cow(i)
		cw.position = Vector3(-1.0 + i * 2.0, 0, -0.3 + i * 0.6)
		cw.rotation.y = 0.8 + i * 2.2
		herd.add_child(cw)


## Casa dos trabalhadores: casinha de pau a pique com porta e um banco na frente.
func _lodge(root: Node3D, xf: Transform3D) -> void:
	var n := _group(root, "Lodge", xf)
	(n.get_node("Work") as Node3D).position = Vector3(0, 0, 2.2)
	var b := WP.Batch.new()
	box(b, "plaster", Vector3(4.0, 2.4, 3.4), T(0, 1.2, 0), true)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(0.18, 2.45, 0.18), T(sx * 2.0, 1.22, sz * 1.7))
	box(b, "wood_dark", Vector3(0.9, 1.9, 0.06), T(0, 0.95, 1.72))
	box(b, "window", Vector3(0.6, 0.55, 0.06), T(1.2, 1.5, 1.72))
	wp._roof(b, Vector3(4.6, 1.5, 4.0), T(0, 3.1, 0), "thatch")
	box(b, "wood", Vector3(1.4, 0.08, 0.35), T(-1.2, 0.45, 2.1), true)
	for sx: float in [-0.6, 0.6]:
		box(b, "wood_dark", Vector3(0.08, 0.45, 0.3), T(-1.2 + sx, 0.22, 2.1))
	box(b, "stone", Vector3(0.6, 1.4, 0.6), T(1.4, 3.3, -0.9))
	wp.flush(b, n, "Mesh", 300.0)


## Pomar: seis macieiras em duas fileiras e um cesto onde caem as maçãs.
func _orchard(root: Node3D, xf: Transform3D) -> void:
	var n := _group(root, "Orchard", xf)
	(n.get_node("Work") as Node3D).position = Vector3(0, 0, 0.3)
	var b := WP.Batch.new()
	for r in 2:
		for c in 3:
			var p := Vector3(-3.5 + c * 3.5, 0, -1.7 + r * 3.4)
			cyl(b, "wood_dark", 0.11, 0.16, 1.5, T(p.x, 0.75, p.z), 7)
			b.cols.append([Vector3(0.3, 1.5, 0.3), T(p.x, 0.75, p.z)])
			for k in 5:
				var a := k * TAU / 5.0 + c
				var q := p + Vector3(cos(a) * 0.55, 1.9 + (k % 2) * 0.35, sin(a) * 0.55)
				box(b, "vines", Vector3(0.95, 0.75, 0.95), T(q.x, q.y, q.z, a))
			box(b, "vines", Vector3(1.0, 0.8, 1.0), T(p.x, 2.5, p.z, 0.4))
			for k in 6:
				var a2 := k * 1.1 + r
				box(b, "target_red" if wp.mats.has("target_red") else "wool_red", Vector3(0.09, 0.09, 0.09),
					T(p.x + cos(a2) * 0.85, 1.75 + (k % 3) * 0.3, p.z + sin(a2) * 0.85))
	box(b, "wood", Vector3(0.6, 0.35, 0.45), T(0, 0.18, 0), true)
	wp.flush(b, n, "Mesh", 260.0)
	var fruit := Node3D.new()
	fruit.name = "Fruit"
	n.add_child(fruit)
	var am := StandardMaterial3D.new()
	am.albedo_color = Color(0.7, 0.12, 0.08)
	var asm := SphereMesh.new()
	asm.radius = 0.045
	asm.height = 0.09
	asm.radial_segments = 8
	asm.rings = 4
	for i in 18:
		var a := MeshInstance3D.new()
		a.mesh = asm
		a.material_override = am
		a.position = Vector3(-0.22 + (i % 6) * 0.09, 0.38 + (i / 12) * 0.08, -0.12 + ((i / 6) % 2) * 0.12)
		a.visible = false
		a.visibility_range_end = 30.0
		fruit.add_child(a)
	var col := _body(n, "Basket", T(0, 0, 0), Vector3(0.7, 0.6, 0.55), "res://scripts/world/farm_collect.gd")
	col.set("what", "soda_can")
