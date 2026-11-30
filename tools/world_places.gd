extends RefCounted
## Gera os lugares do mapa a partir de WorldGen.PLACES: vilas (casas enxaimel, praça, poço,
## bancas de feira com vendedores, moinho, campos), a cidade murada de Valdoria (muralhas,
## torres, portões, igreja, castelo), ruínas, estradas com pontes, baús de saque e as cavernas
## (boca na encosta + interior escavado bem abaixo do mapa, com luzes, cristais e baú no fundo).
## Tudo que é parado vira poucas malhas juntas por material (poucas chamadas de desenho).

const WorldGen := preload("res://tools/world_gen.gd")
const SETTLEMENT := "res://scripts/world/settlement.gd"
const SHOP := "res://scripts/world/shop.gd"
const CHEST := "res://scripts/world/loot_chest.gd"
const CAVE_DOOR := "res://scripts/world/cave_door.gd"
const BANDIT_CAMP := "res://scripts/ai/bandit_camp.gd"
const PICKUP_SCENE := "res://scenes/world/item_pickup.tscn"
## Interiores das cavernas: fora do mapa (ninguém anda por cima) e bem abaixo.
const CAVE_ORIGIN := Vector3(1500.0, -220.0, 1500.0)
const STALL_COLORS := {"food": Color(0.72, 0.2, 0.15), "clothes": Color(0.22, 0.34, 0.62), "weapons": Color(0.3, 0.3, 0.32)}
const TINTS := [Color(1.0, 0.85, 0.7), Color(0.7, 0.78, 0.95), Color(0.75, 0.9, 0.7), Color(0.95, 0.7, 0.7),
	Color(0.85, 0.8, 0.95), Color(1.0, 0.95, 0.75), Color(0.65, 0.6, 0.55), Color(0.9, 0.75, 0.55)]

var wg: WorldGen
var rng := RandomNumberGenerator.new()
var mats := {}
var _prims := {}
var _chest_seed := 1000
## Para o mapa: [polígono (Vector2 no mundo), cor]; estradas: PackedVector2Array.
var map_polys: Array = []
var map_roads: Array = []
## Pontes a construir: [centro (Vector3), rumo (rad), meio-comprimento].
var bridges: Array = []
## Acampamentos de bandidos novos (Vector3) — build_scenes monta como o primeiro.
var camp_spots: Array = []
var chest_count := 0
var _rocks: Array = []
var house_count := 0


class Batch:
	var tools := {}
	var cols: Array = []   # [tamanho, Transform3D]

	func add(mesh: Mesh, xf: Transform3D, key: String) -> void:
		if not tools.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[key] = st
		(tools[key] as SurfaceTool).append_from(mesh, 0, xf)


func _init(gen: WorldGen) -> void:
	wg = gen
	rng.seed = 2024
	mats["plaster"] = wg.materials["plaster"]
	mats["wood"] = wg.materials["wood"]
	mats["wood_dark"] = wg.materials["wood_dark"]
	mats["roof"] = wg.materials["roof"]
	mats["dirt"] = wg.materials["dirt_road"]
	mats["stone"] = wg.surface_mat("stone", "rock", 2.4, 0.9, Color(0.86, 0.84, 0.78))
	mats["cobble"] = wg.surface_mat("cobble", "rock", 1.1, 0.85, Color(0.72, 0.69, 0.64))
	mats["thatch"] = wg.surface_mat("thatch", "wood", 1.1, 0.97, Color(0.96, 0.8, 0.5))
	mats["soil"] = wg.surface_mat("soil", "dirt", 1.6, 0.98, Color(0.62, 0.48, 0.36))
	var cave := wg.surface_mat("cave_rock", "rock", 3.2, 0.95, Color(0.6, 0.56, 0.53))
	cave.cull_mode = BaseMaterial3D.CULL_DISABLED
	ResourceSaver.save(cave, cave.resource_path)
	mats["cave"] = cave
	mats["window"] = _plain(Color(0.07, 0.065, 0.06), 0.35)
	mats["metal"] = _plain(Color(0.35, 0.35, 0.36), 0.4, 0.8)
	mats["crop"] = _plain(Color(0.78, 0.64, 0.3), 0.95)
	mats["water"] = _plain(Color(0.08, 0.14, 0.16), 0.08)
	mats["cream"] = _plain(Color(0.86, 0.82, 0.7), 0.95, 0.0, true)
	for k in STALL_COLORS:
		mats["cloth_" + k] = _plain(STALL_COLORS[k], 0.95, 0.0, true)
	var mouth := StandardMaterial3D.new()
	mouth.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mouth.albedo_color = Color(0.01, 0.01, 0.012)
	mats["mouth"] = mouth
	var flame := StandardMaterial3D.new()
	flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame.albedo_color = Color(1.0, 0.62, 0.2)
	mats["flame"] = flame
	var crystal := StandardMaterial3D.new()
	crystal.albedo_color = Color(0.35, 0.65, 1.0)
	crystal.emission_enabled = true
	crystal.emission = Color(0.25, 0.55, 1.0)
	crystal.emission_energy_multiplier = 2.2
	crystal.roughness = 0.15
	mats["crystal"] = crystal
	_rocks = [wg._mesh_from(WorldGen.NATURE + "rock_a.glb", [wg.materials["rock"]]),
		wg._mesh_from(WorldGen.NATURE + "rock_b.glb", [wg.materials["rock"]])]


func _plain(c: Color, rough := 0.9, metal := 0.0, two_sided := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if two_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


# ================================================================ primitivas e malhas juntas

func _boxm(size: Vector3) -> Mesh:
	var k := "b%s" % size
	if not _prims.has(k):
		var m := BoxMesh.new()
		m.size = size
		_prims[k] = m
	return _prims[k]


func _prismm(size: Vector3) -> Mesh:
	var k := "p%s" % size
	if not _prims.has(k):
		var m := PrismMesh.new()
		m.size = size
		_prims[k] = m
	return _prims[k]


func _cylm(top: float, bottom: float, h: float, segs := 12) -> Mesh:
	var k := "c%.2f_%.2f_%.2f_%d" % [top, bottom, h, segs]
	if not _prims.has(k):
		var m := CylinderMesh.new()
		m.top_radius = top
		m.bottom_radius = bottom
		m.height = h
		m.radial_segments = segs
		m.rings = 1
		_prims[k] = m
	return _prims[k]


static func T(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


func box(b: Batch, key: String, size: Vector3, xf: Transform3D, collide := false) -> void:
	b.add(_boxm(size), xf, key)
	if collide:
		b.cols.append([size, xf])


func cyl(b: Batch, key: String, top: float, bottom: float, h: float, xf: Transform3D, segs := 12) -> void:
	b.add(_cylm(top, bottom, h, segs), xf, key)


## Transforma o lote em uma malha (uma superfície por material) + corpo de colisão.
func flush(b: Batch, parent: Node3D, node_name: String, vis_end := 700.0, shadows := true) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for key in b.tools:
		var st := b.tools[key] as SurfaceTool
		var arr := st.commit_to_arrays()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats[key])
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.visibility_range_end = vis_end
	mi.visibility_range_end_margin = 20.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	if not b.cols.is_empty():
		var body := StaticBody3D.new()
		body.name = node_name + "Body"
		body.collision_layer = 1
		body.collision_mask = 0
		parent.add_child(body)
		var k := 0
		for c in b.cols:
			var cs := CollisionShape3D.new()
			cs.name = "C%d" % k
			k += 1
			var shape := BoxShape3D.new()
			shape.size = c[0]
			cs.shape = shape
			cs.transform = c[1]
			body.add_child(cs)
	return mi


func _map_rect(origin: Transform3D, xf: Transform3D, w: float, d: float, col: Color) -> void:
	var full := origin * xf
	var poly := PackedVector2Array()
	for p in [Vector3(-w, 0, -d), Vector3(w, 0, -d), Vector3(w, 0, d), Vector3(-w, 0, d)]:
		var g: Vector3 = full * (p * 0.5)
		poly.append(Vector2(g.x, g.z))
	map_polys.append([poly, col])


# ================================================================ construções

## Casa enxaimel: paredes de reboco, vigas escuras (cantos, frechais, montantes e mãos-francesas),
## porta, janelas com venezianas, telhado de duas águas (telha ou palha) e chaminé.
func house(b: Batch, origin: Transform3D, xf: Transform3D, w: float, d: float, floors := 1, roof_key := "roof",
		stone_base := false) -> void:
	house_count += 1
	var fh := 2.9
	var H := fh * floors
	box(b, "plaster", Vector3(w, H, d), xf * T(0, H * 0.5, 0))
	if stone_base:
		box(b, "stone", Vector3(w + 0.1, 1.1, d + 0.1), xf * T(0, 0.55, 0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(0.24, H, 0.24), xf * T(sx * w * 0.5, H * 0.5, sz * d * 0.5))
	for f in floors + 1:
		var y := 0.12 + f * fh - (0.12 if f == floors else 0.0)
		if f == 0 and stone_base:
			continue
		for sz: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(w + 0.1, 0.2, 0.2), xf * T(0, y, sz * (d * 0.5 + 0.02)))
		for sx: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(0.2, 0.2, d + 0.1), xf * T(sx * (w * 0.5 + 0.02), y, 0))
	var door_x := rng.randf_range(-w * 0.2, w * 0.2)
	for f in floors:
		var y0 := f * fh
		for sz: float in [-1.0, 1.0]:
			var z := sz * (d * 0.5 + 0.04)
			# mãos-francesas (diagonais) perto dos cantos
			for sx: float in [-1.0, 1.0]:
				var brace := Transform3D(Basis(Vector3.BACK, sx * sz * 0.72), Vector3(sx * (w * 0.5 - 0.62), y0 + 1.45, z))
				box(b, "wood_dark", Vector3(0.13, 1.85, 0.1), xf * brace)
			# janelas
			var nwin := maxi(1, int(w / 3.2))
			for k in nwin:
				var wx := -w * 0.5 + w * (k + 0.5) / nwin
				if f == 0 and sz > 0.0 and absf(wx - door_x) < 1.2:
					continue
				_window(b, xf * Transform3D(Basis(Vector3.UP, 0.0 if sz > 0.0 else PI), Vector3(wx, y0 + 1.55, z)))
		for sx: float in [-1.0, 1.0]:
			if d > 4.5:
				_window(b, xf * Transform3D(Basis(Vector3.UP, sx * PI * 0.5), Vector3(sx * (w * 0.5 + 0.04), y0 + 1.55, 0)))
			box(b, "wood_dark", Vector3(0.1, fh, 0.14), xf * T(sx * (w * 0.5 + 0.04), y0 + fh * 0.5, 0))
	# porta com verga
	var dz := d * 0.5 + 0.07
	box(b, "wood_dark", Vector3(1.1, 2.15, 0.1), xf * T(door_x, 1.075, dz))
	box(b, "wood", Vector3(1.4, 0.16, 0.18), xf * T(door_x, 2.22, dz))
	box(b, "stone", Vector3(1.4, 0.16, 0.7), xf * T(door_x, 0.08, d * 0.5 + 0.35))
	# telhado: cumeeira no sentido mais comprido
	var rh := clampf(minf(w, d) * 0.55, 1.8, 4.2)
	var along_x := w > d
	var rs := Vector3(d + 1.0, rh, w + 0.9) if along_x else Vector3(w + 1.0, rh, d + 0.9)
	var rxf := xf * Transform3D(Basis(Vector3.UP, PI * 0.5 if along_x else 0.0), Vector3(0, H + rh * 0.5 - 0.05, 0))
	b.add(_prismm(rs), rxf, roof_key)
	# chaminé
	var cx := w * 0.25 if along_x else -w * 0.18
	var cz := -d * 0.18 if along_x else d * 0.25
	box(b, "stone", Vector3(0.6, rh + 1.0, 0.6), xf * T(cx, H + (rh + 1.0) * 0.5 - 0.3, cz))
	b.cols.append([Vector3(w, H + rh * 0.5, d), xf * T(0, (H + rh * 0.5) * 0.5, 0)])
	_map_rect(origin, xf, w + 1.0, d + 1.0, Color(0.66, 0.36, 0.28) if roof_key == "roof" else Color(0.78, 0.66, 0.42))


func _window(b: Batch, xf: Transform3D) -> void:
	box(b, "window", Vector3(0.72, 0.85, 0.06), xf)
	box(b, "wood", Vector3(0.95, 0.08, 0.16), xf * T(0, -0.47, 0.04))
	for sx: float in [-1.0, 1.0]:
		box(b, "wood", Vector3(0.36, 0.86, 0.05), xf * Transform3D(Basis(Vector3.UP, sx * -0.5), Vector3(sx * 0.6, 0, 0.12)))


## Banca de feira: balcão, toldo colorido, mercadorias, placa e o nó da loja (interativo).
func stall(b: Batch, parent: Node3D, origin: Transform3D, xf: Transform3D, kind: String, town: String,
		city: bool) -> Node3D:
	box(b, "wood", Vector3(2.8, 0.95, 0.85), xf * T(0, 0.475, 0))
	box(b, "wood_dark", Vector3(2.9, 0.08, 0.95), xf * T(0, 0.98, 0))
	for sx: float in [-1.35, 1.35]:
		for sz: float in [-0.4, 1.4]:
			box(b, "wood_dark", Vector3(0.1, 2.5 if sz < 0.0 else 2.2, 0.1), xf * T(sx, 1.2, -sz))
	var canopy := Transform3D(Basis(Vector3.RIGHT, -0.22), Vector3(0, 2.35, -0.5))
	box(b, "cloth_" + kind, Vector3(3.2, 0.05, 2.4), xf * canopy)
	box(b, "cream", Vector3(3.2, 0.32, 0.03), xf * T(0, 2.45, 0.62))
	# mercadorias no balcão
	match kind:
		"food":
			for k in 5:
				cyl(b, "crop" if k % 2 == 0 else "wood", 0.14, 0.16, 0.12, xf * T(-1.1 + k * 0.55, 1.08, 0.05), 8)
			box(b, "wood", Vector3(0.5, 0.35, 0.4), xf * T(1.7, 0.18, 0.6))
		"clothes":
			for k in 4:
				box(b, ["cloth_clothes", "cream", "cloth_food", "soil"][k], Vector3(0.5, 0.14, 0.4), xf * T(-0.9 + k * 0.6, 1.09, 0.0))
			box(b, "wood_dark", Vector3(0.08, 1.8, 0.08), xf * T(1.9, 0.9, -0.2))
		"weapons":
			box(b, "wood_dark", Vector3(1.8, 0.1, 0.4), xf * T(0, 1.07, 0.0))
			for k in 4:
				box(b, "metal", Vector3(0.06, 0.04, 0.9), xf * Transform3D(Basis(Vector3.UP, 0.3), Vector3(-0.8 + k * 0.5, 1.15, 0.0)))
			box(b, "wood_dark", Vector3(1.4, 1.6, 0.12), xf * T(0, 0.8, -1.7))   # cavalete com escudos
			for k in 2:
				cyl(b, "wood", 0.42, 0.42, 0.06, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.35 + k * 0.7, 1.15, -1.62)), 12)
	var shop := StaticBody3D.new()
	shop.name = "Shop_" + kind
	shop.set_script(load(SHOP))
	shop.set("kind", kind)
	shop.set("town", town)
	shop.set("is_city", city)
	shop.transform = xf * T(0, 0.5, 0)
	parent.add_child(shop)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.8, 1.0, 0.85)
	cs.shape = shape
	shop.add_child(cs)
	var sign := Label3D.new()
	sign.name = "Sign"
	sign.text = {"food": "MERCEARIA", "clothes": "ALFAIATE", "weapons": "ARMEIRO"}[kind]
	sign.font_size = 64
	sign.pixel_size = 0.0045
	sign.outline_size = 10
	sign.modulate = Color(0.98, 0.93, 0.8)
	sign.outline_modulate = Color(0.15, 0.1, 0.05)
	sign.position = Vector3(0, 1.95, 0.66)
	sign.visibility_range_end = 45.0
	shop.add_child(sign)
	_map_rect(origin, xf, 3.0, 2.0, STALL_COLORS[kind])
	return shop


func well(b: Batch, xf: Transform3D) -> void:
	cyl(b, "stone", 1.15, 1.2, 0.9, xf * T(0, 0.45, 0), 14)
	cyl(b, "water", 0.95, 0.95, 0.02, xf * T(0, 0.75, 0), 14)
	for sx: float in [-1.0, 1.0]:
		box(b, "wood_dark", Vector3(0.16, 2.3, 0.16), xf * T(sx * 1.0, 1.15, 0))
	box(b, "wood", Vector3(2.3, 0.12, 0.12), xf * T(0, 2.05, 0))
	b.add(_prismm(Vector3(1.8, 0.7, 2.6)), xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 2.55, 0)), "roof")
	cyl(b, "wood", 0.16, 0.13, 0.25, xf * T(0.2, 1.4, 0), 8)
	b.cols.append([Vector3(2.4, 1.0, 2.4), xf * T(0, 0.5, 0)])


func fountain(b: Batch, xf: Transform3D) -> void:
	cyl(b, "stone", 3.2, 3.3, 0.7, xf * T(0, 0.35, 0), 20)
	cyl(b, "water", 2.9, 2.9, 0.02, xf * T(0, 0.6, 0), 20)
	cyl(b, "stone", 0.45, 0.6, 2.4, xf * T(0, 1.2, 0), 10)
	cyl(b, "stone", 1.1, 0.5, 0.35, xf * T(0, 2.5, 0), 12)
	b.cols.append([Vector3(6.2, 0.8, 6.2), xf * T(0, 0.4, 0)])


func cart(b: Batch, xf: Transform3D) -> void:
	box(b, "wood", Vector3(1.5, 0.5, 2.4), xf * T(0, 0.85, 0), true)
	for sx: float in [-1.0, 1.0]:
		cyl(b, "wood_dark", 0.5, 0.5, 0.1, xf * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(sx * 0.82, 0.5, 0.3)), 10)
	box(b, "wood_dark", Vector3(0.08, 0.08, 1.6), xf * T(0.3, 0.75, -1.9))
	box(b, "wood_dark", Vector3(0.08, 0.08, 1.6), xf * T(-0.3, 0.75, -1.9))
	box(b, "thatch", Vector3(1.3, 0.4, 1.5), xf * T(0, 1.25, 0.2))


func barrels(b: Batch, xf: Transform3D, n := 3) -> void:
	for k in n:
		cyl(b, "wood_dark", 0.32, 0.32, 0.85, xf * T((k % 2) * 0.7, 0.425, (k / 2) * 0.7), 10)
	b.cols.append([Vector3(1.4, 0.85, 1.4), xf * T(0.35, 0.425, 0.35)])


func haystack(b: Batch, xf: Transform3D) -> void:
	cyl(b, "thatch", 0.4, 1.4, 2.0, xf * T(0, 1.0, 0), 10)
	b.cols.append([Vector3(2.0, 1.8, 2.0), xf * T(0, 0.9, 0)])


func fence(b: Batch, a: Vector3, c: Vector3) -> void:
	var v := c - a
	var len := v.length()
	var yaw := atan2(v.x, v.z)
	var mid := (a + c) * 0.5
	for y: float in [0.45, 0.9]:
		box(b, "wood", Vector3(0.07, 0.1, len), T(mid.x, mid.y + y, mid.z, yaw))
	var n := int(len / 2.0) + 1
	for k in n + 1:
		var p := a + v * (float(k) / n)
		box(b, "wood_dark", Vector3(0.12, 1.1, 0.12), T(p.x, p.y + 0.55, p.z, yaw))


## Campo de trigo: terra arada e fileiras de espigas (caixas finas douradas).
func field(b: Batch, origin: Transform3D, xf: Transform3D, w: float, d: float) -> void:
	box(b, "soil", Vector3(w, 0.12, d), xf * T(0, 0.04, 0))
	var rows := int(d / 0.9)
	for r in rows:
		var z := -d * 0.5 + 0.45 + r * 0.9
		box(b, "crop", Vector3(w - 0.6, 0.85 + 0.15 * sin(r * 1.7), 0.32), xf * T(0, 0.5, z))
	var c1: Vector3 = xf * Vector3(-w * 0.5 - 0.3, 0, -d * 0.5 - 0.3)
	var c2: Vector3 = xf * Vector3(w * 0.5 + 0.3, 0, -d * 0.5 - 0.3)
	var c3: Vector3 = xf * Vector3(w * 0.5 + 0.3, 0, d * 0.5 + 0.3)
	fence(b, c1, c2)
	fence(b, c2, c3)
	_map_rect(origin, xf, w, d, Color(0.78, 0.66, 0.36))


## Moinho de vento: torre de pedra, chapéu de palha e pás que giram (nó separado).
func windmill(b: Batch, parent: Node3D, origin: Transform3D, xf: Transform3D) -> void:
	cyl(b, "stone", 2.0, 2.8, 9.0, xf * T(0, 4.5, 0), 14)
	cyl(b, "thatch", 0.2, 2.6, 3.0, xf * T(0, 10.4, 0), 14)
	box(b, "wood_dark", Vector3(1.2, 2.1, 0.2), xf * T(0, 1.05, 2.55))
	b.cols.append([Vector3(4.6, 9.0, 4.6), xf * T(0, 4.5, 0)])
	var hub := Node3D.new()
	hub.name = "Sails"
	hub.set_script(load("res://scripts/world/spinner.gd"))
	hub.transform = xf * T(0, 8.4, 2.6)
	parent.add_child(hub)
	var sb := Batch.new()
	cyl(sb, "wood_dark", 0.35, 0.35, 0.6, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), 10)
	for k in 4:
		var rot := Basis(Vector3.BACK, k * PI * 0.5)
		box(sb, "wood_dark", Vector3(0.18, 7.2, 0.12), Transform3D(rot, rot * Vector3(0, 3.6, 0.25)))
		box(sb, "cream", Vector3(1.2, 5.4, 0.04), Transform3D(rot, rot * Vector3(0.7, 4.2, 0.3)))
	flush(sb, hub, "Blades", 500.0)
	_map_rect(origin, xf, 5.6, 5.6, Color(0.6, 0.58, 0.52))


func sign_post(b: Batch, parent: Node3D, xf: Transform3D, text: String) -> void:
	box(b, "wood_dark", Vector3(0.16, 2.6, 0.16), xf * T(0, 1.3, 0))
	box(b, "wood", Vector3(2.2, 0.6, 0.08), xf * T(0, 2.15, 0.1))
	var lab := Label3D.new()
	lab.name = "Sign_" + text.replace(" ", "")
	lab.text = text
	lab.font_size = 56
	lab.pixel_size = 0.0045
	lab.outline_size = 8
	lab.modulate = Color(0.98, 0.94, 0.82)
	lab.outline_modulate = Color(0.12, 0.08, 0.04)
	lab.transform = xf * T(0, 2.15, 0.16)
	lab.visibility_range_end = 50.0
	parent.add_child(lab)


## Baú de saque (corpo + tampa articulada).
func chest(parent: Node3D, pos: Vector3, yaw: float, tier: int, chest_name := "Baú") -> Node3D:
	chest_count += 1
	_chest_seed += 17
	var c := StaticBody3D.new()
	c.name = "Chest%d" % chest_count
	c.set_script(load(CHEST))
	c.set("tier", tier)
	c.set("loot_seed", _chest_seed)
	c.set("chest_name", chest_name)
	c.transform = T(pos.x, pos.y, pos.z, yaw)
	parent.add_child(c)
	var b := Batch.new()
	box(b, "wood_dark", Vector3(0.95, 0.5, 0.6), T(0, 0.25, 0))
	for sx: float in [-0.35, 0.35]:
		box(b, "metal", Vector3(0.07, 0.52, 0.62), T(sx, 0.26, 0))
	box(b, "metal", Vector3(0.14, 0.16, 0.04), T(0, 0.42, 0.31))
	flush(b, c, "Body", 90.0, false)
	var lid := Node3D.new()
	lid.name = "Lid"
	lid.position = Vector3(0, 0.5, -0.3)
	c.add_child(lid)
	var lb := Batch.new()
	box(lb, "wood_dark", Vector3(0.97, 0.18, 0.62), T(0, 0.09, 0.3))
	for sx: float in [-0.35, 0.35]:
		box(lb, "metal", Vector3(0.07, 0.2, 0.64), T(sx, 0.09, 0.3))
	flush(lb, lid, "LidMesh", 90.0, false)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.95, 0.7, 0.6)
	cs.shape = shape
	cs.position = Vector3(0, 0.35, 0)
	c.add_child(cs)
	return c


func pickup(parent: Node, id: String, pos: Vector3, qty := 1) -> void:
	var p := (load(PICKUP_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	p.name = "%s_%d" % [id, parent.get_child_count()]
	parent.add_child(p)
	p.position = pos + Vector3.UP * 0.08
	p.set("item_id", StringName(id))
	p.set("quantity", qty)


# ================================================================ vilas e cidade

func build_all(root: Node3D, caves_root: Node3D) -> void:
	var places := Node3D.new()
	places.name = "Settlements"
	root.add_child(places)
	for i in WorldGen.PLACES.size():
		var kind: String = WorldGen.PLACES[i][1]
		match kind:
			"village", "hamlet":
				_village(places, i)
			"city":
				_city(places, i)
			"ruin":
				_ruin(places, i)
			"camp":
				camp_spots.append(Vector3(WorldGen.PLACES[i][2], wg.place_h[i], WorldGen.PLACES[i][3]))
	_roads(root)
	_hidden_chests(root)
	for k in wg.caves.size():
		_cave(root, caves_root, k)
	print("  lugares: %d casas, %d baús, %d pontes, %d cavernas" % [house_count, chest_count, bridges.size(), wg.caves.size()])


func _settlement_node(parent: Node3D, i: int) -> Node3D:
	var pl: Array = WorldGen.PLACES[i]
	var s := Node3D.new()
	s.name = String(pl[0]).replace(" ", "")
	s.set_script(load(SETTLEMENT))
	s.set("place_name", pl[0])
	s.set("kind", pl[1])
	s.set("radius", pl[4])
	s.position = Vector3(pl[2], wg.place_h[i], pl[3])
	parent.add_child(s)
	return s


## Direções (locais) por onde as estradas chegam neste lugar.
func _entries(i: int) -> Array:
	var c := Vector2(WorldGen.PLACES[i][2], WorldGen.PLACES[i][3])
	var r: float = WorldGen.PLACES[i][4]
	var out := []
	for road in WorldGen.ROADS:
		for p: Vector2 in [road[0], road[road.size() - 1]]:
			if p.distance_to(c) < r + 45.0 and p.distance_to(c) > 1.0:
				out.append((p - c).normalized())
	return out


func _free(occ: Array, p: Vector2, r: float) -> bool:
	for o in occ:
		if p.distance_to(o[0]) < r + float(o[1]):
			return false
	return true


func _village(parent: Node3D, i: int) -> void:
	var pl: Array = WorldGen.PLACES[i]
	var s := _settlement_node(parent, i)
	var origin := s.transform
	var R: float = pl[4]
	var hamlet: bool = pl[1] == "hamlet"
	var town: String = pl[0]
	var b := Batch.new()
	var occ: Array = []
	var pr := 7.0 if hamlet else 10.0
	var pts := PackedVector3Array()
	# praça de pedra com o poço no meio
	cyl(b, "cobble", pr, pr, 0.12, T(0, 0.0, 0), 24)
	well(b, T(0, 0, 0))
	occ.append([Vector2.ZERO, pr + 1.5])
	for k in 8:
		var a := k * TAU / 8.0
		pts.append(Vector3(cos(a), 0, sin(a)) * (pr - 2.0))
	# ruas: para as entradas das estradas + algumas a mais
	var dirs: Array = _entries(i)
	var want := 3 if hamlet else 4
	var tries := 0
	while dirs.size() < want and tries < 50:
		tries += 1
		var a := rng.randf() * TAU
		var dv := Vector2(cos(a), sin(a))
		var ok := true
		for dd: Vector2 in dirs:
			if dd.angle_to(dv) < 1.0 and dd.angle_to(dv) > -1.0:
				ok = false
		if ok:
			dirs.append(dv)
	for dv: Vector2 in dirs:
		var len := R - pr + 2.0
		var mid := dv * (pr + len * 0.5)
		box(b, "dirt", Vector3(4.0, 0.06, len), T(mid.x, 0.0, mid.y, atan2(dv.x, dv.y)))
		var t := pr
		while t < R + 2.0:
			occ.append([dv * t, 2.6])
			pts.append(Vector3(dv.x * t, 0, dv.y * t))
			t += 4.0
		sign_post(b, s, T(dv.x * (R - 1.0) + dv.y * 3.2, 0, dv.y * (R - 1.0) - dv.x * 3.2, atan2(dv.x, dv.y)), town)
	# bancas da feira na beira da praça, de frente para o poço
	var kinds := ["food"] if hamlet else ["food", "clothes", "weapons"]
	var shops := []
	var a0 := atan2(dirs[0].y, dirs[0].x) + PI / kinds.size() * 0.5 + 0.35
	for k in kinds.size():
		var a := a0 + k * TAU / kinds.size()
		var p := Vector2(cos(a), sin(a)) * (pr + 1.2)
		var yaw := atan2(-p.x, -p.y)
		var st := stall(b, s, origin, T(p.x, 0, p.y, yaw), kinds[k], town, false)
		occ.append([p, 2.8])
		shops.append([st, p + Vector2(cos(a), sin(a)) * 1.2, yaw])
	# casas: anel em volta da praça e fileiras ao longo das ruas
	var placed := 0
	var ring := pr + 9.0
	var n := int(TAU * ring / 11.0)
	for k in n:
		var a := k * TAU / n + rng.randf_range(-0.1, 0.1)
		var p := Vector2(cos(a), sin(a)) * (ring + rng.randf_range(0.0, 2.0))
		if _try_house(b, origin, occ, p, atan2(-p.x, -p.y), R, hamlet):
			placed += 1
	for dv: Vector2 in dirs:
		var perp := Vector2(-dv.y, dv.x)
		var t := pr + 7.0
		while t < R - 5.0:
			for side in [-1.0, 1.0]:
				var p: Vector2 = dv * t + perp * side * rng.randf_range(7.0, 8.5)
				var face: Vector2 = -perp * side
				_try_house(b, origin, occ, p, atan2(face.x, face.y), R, hamlet)
			t += rng.randf_range(9.0, 11.5)
	for k in (8 if hamlet else 22):
		var a := rng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * rng.randf_range(pr + 14.0, R - 6.0)
		_try_house(b, origin, occ, p, atan2(-p.x, -p.y) + rng.randf_range(-0.5, 0.5), R, hamlet)
	# moinho, campos, carroças, barris, feno
	if not hamlet:
		_place_feature(occ, R, 6.0, func(p: Vector2) -> void: windmill(b, s, origin, T(p.x, 0, p.y, atan2(-p.x, -p.y))))
	for k in (1 if hamlet else 2):
		_place_feature(occ, R, 8.5, func(p: Vector2) -> void: field(b, origin, T(p.x, 0, p.y, rng.randf() * TAU), 13.0, 9.0))
	for k in 4:
		_place_feature(occ, R, 2.0, func(p: Vector2) -> void: cart(b, T(p.x, 0, p.y, rng.randf() * TAU)))
		_place_feature(occ, R, 1.4, func(p: Vector2) -> void: barrels(b, T(p.x, 0, p.y, rng.randf() * TAU), 2 + k % 3))
		_place_feature(occ, R, 1.8, func(p: Vector2) -> void: haystack(b, T(p.x, 0, p.y)))
	# baús: um escondido atrás das casas (comum), outro raro na vila maior
	_place_feature(occ, R, 1.2, func(p: Vector2) -> void: chest(s, Vector3(p.x, 0, p.y), rng.randf() * TAU, 0))
	if not hamlet:
		_place_feature(occ, R, 1.2, func(p: Vector2) -> void: chest(s, Vector3(p.x, 0, p.y), rng.randf() * TAU, 1))
	flush(b, s, "Buildings", 750.0)
	_map_disc(Vector2(pl[2], pl[3]), pr, Color(0.6, 0.58, 0.54))
	# moradores
	var res := []
	for sh in shops:
		var p: Vector2 = sh[1]
		res.append({"pos": Vector3(p.x, 0, p.y), "role": 1, "tint": TINTS[rng.randi() % TINTS.size()], "yaw": sh[2] + PI,
			"shop": s.get_path_to(sh[0])})
	for k in (3 if hamlet else 5):
		var p: Vector3 = pts[rng.randi() % pts.size()]
		res.append({"pos": p, "role": 0, "tint": TINTS[rng.randi() % TINTS.size()], "yaw": 0.0})
	s.set("residents", res)
	s.set("street_points", pts)


func _try_house(b: Batch, origin: Transform3D, occ: Array, p: Vector2, yaw: float, R: float, small: bool) -> bool:
	var w := rng.randf_range(5.5, 8.0) if not small else rng.randf_range(5.0, 6.5)
	var d := rng.randf_range(4.6, 6.0)
	var r := maxf(w, d) * 0.5 + 1.3
	if p.length() + r > R - 1.0 or not _free(occ, p, r):
		return false
	occ.append([p, r])
	house(b, origin, T(p.x, 0, p.y, yaw), w, d, 2 if (not small and rng.randf() < 0.25) else 1,
		"thatch" if rng.randf() < (0.6 if small else 0.35) else "roof")
	return true


func _place_feature(occ: Array, R: float, r: float, f: Callable) -> void:
	for k in 40:
		var a := rng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * rng.randf_range(10.0, R - r - 2.0)
		if _free(occ, p, r):
			occ.append([p, r])
			f.call(p)
			return


func _map_disc(c: Vector2, r: float, col: Color) -> void:
	var poly := PackedVector2Array()
	for k in 16:
		var a := k * TAU / 16.0
		poly.append(c + Vector2(cos(a), sin(a)) * r)
	map_polys.append([poly, col])


## Valdoria: muralha quadrada com torres e quatro portões, ruas de pedra em cruz, praça com
## chafariz e feira, igreja com torre, castelo, casas de dois andares e guardas.
func _city(parent: Node3D, i: int) -> void:
	var pl: Array = WorldGen.PLACES[i]
	var s := _settlement_node(parent, i)
	var origin := s.transform
	var town: String = pl[0]
	var b := Batch.new()
	var half := 66.0
	var wh := 7.5
	var occ: Array = []
	var pts := PackedVector3Array()
	# muralha com ameias, portões no meio de cada lado
	for side in 4:
		var yaw := side * PI * 0.5
		var basis := Basis(Vector3.UP, yaw)
		for part in [[-half, -4.5], [4.5, half]]:
			var a0: float = part[0]
			var a1: float = part[1]
			var mid := (a0 + a1) * 0.5
			var len := a1 - a0
			box(b, "stone", Vector3(len, wh, 2.4), Transform3D(basis, basis * Vector3(mid, wh * 0.5, -half)), true)
			box(b, "stone", Vector3(len, 0.3, 3.0), Transform3D(basis, basis * Vector3(mid, wh, -half)))
			var m := a0 + 0.8
			while m < a1 - 0.5:
				box(b, "stone", Vector3(0.9, 0.9, 0.5), Transform3D(basis, basis * Vector3(m, wh + 0.6, -half - 1.1)))
				m += 1.8
		# portão: duas torres quadradas e um arco
		for sx: float in [-1.0, 1.0]:
			box(b, "stone", Vector3(4.0, wh + 3.5, 4.4), Transform3D(basis, basis * Vector3(sx * 6.5, (wh + 3.5) * 0.5, -half)), true)
			b.add(_prismm(Vector3(4.6, 2.6, 5.0)), Transform3D(basis, basis * Vector3(sx * 6.5, wh + 3.5 + 1.3, -half)), "roof")
		box(b, "stone", Vector3(9.0, 2.0, 2.6), Transform3D(basis, basis * Vector3(0, wh - 0.4, -half)), true)
		box(b, "wood_dark", Vector3(0.3, 4.0, 0.3), Transform3D(basis, basis * Vector3(-4.3, 2.0, -half + 1.3)))
		var gate_dir := basis * Vector3(0, 0, -1)
		sign_post(b, s, Transform3D(Basis(Vector3.UP, yaw + PI), basis * Vector3(7.5, 0, -half - 7.0)), town)
		pts.append(gate_dir * (half - 6.0))
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			cyl(b, "stone", 4.2, 4.6, 12.0, T(cx * half, 6.0, cz * half), 14)
			cyl(b, "roof", 0.2, 5.2, 5.0, T(cx * half, 14.5, cz * half), 14)
			b.cols.append([Vector3(8.0, 12.0, 8.0), T(cx * half, 6.0, cz * half)])
	_map_wall(Vector2(pl[2], pl[3]), half)
	# ruas em cruz (pedra) e praça
	var pr := 17.0
	cyl(b, "cobble", pr, pr, 0.12, T(0, 0, 0), 28)
	occ.append([Vector2.ZERO, pr + 1.0])
	for side in 4:
		var dv := Vector2(0, -1).rotated(-side * PI * 0.5)
		var mid := dv * (pr + (half - pr) * 0.5)
		box(b, "cobble", Vector3(6.5, 0.08, half - pr + 4.0), T(mid.x, 0.0, mid.y, atan2(dv.x, dv.y)))
		var t := pr
		while t < half + 4.0:
			occ.append([dv * t, 3.6])
			if int(t) % 8 < 4:
				pts.append(Vector3(dv.x * t, 0, dv.y * t))
			t += 4.0
	for k in 10:
		var a := k * TAU / 10.0
		pts.append(Vector3(cos(a), 0, sin(a)) * (pr - 3.0))
	fountain(b, T(0, 0, 0))
	# feira
	var shops := []
	var kinds := ["food", "clothes", "weapons"]
	for k in 3:
		var a := PI * 0.25 + k * PI * 0.5
		var p := Vector2(cos(a), sin(a)) * (pr - 4.5)
		var yaw := atan2(-p.x, -p.y)
		var st := stall(b, s, origin, T(p.x, 0, p.y, yaw), kinds[k], town, true)
		shops.append([st, p + Vector2(cos(a), sin(a)) * 1.2, yaw])
	# igreja (quadrante nordeste) e castelo (noroeste)
	_church(b, origin, T(34.0, 0, -36.0, 0.0))
	occ.append([Vector2(34.0, -36.0), 16.0])
	_keep(b, origin, T(-38.0, 0, -38.0, 0.0))
	occ.append([Vector2(-38.0, -38.0), 19.0])
	# casas: duas fileiras de cada lado das ruas, mais o miolo das quadras
	for side in 4:
		var dv := Vector2(0, -1).rotated(-side * PI * 0.5)
		var perp := Vector2(-dv.y, dv.x)
		for row: float in [9.5, 20.0]:
			var t := pr + 6.0
			while t < half - 6.0:
				for sgn: float in [-1.0, 1.0]:
					var p: Vector2 = dv * t + perp * sgn * (row + rng.randf_range(-0.5, 0.5))
					var face: Vector2 = -perp * sgn if row < 15.0 else perp * sgn
					_try_city_house(b, origin, occ, p, atan2(face.x, face.y), half)
				t += rng.randf_range(9.0, 10.5)
	for k in 40:
		var p := Vector2(rng.randf_range(-half + 8, half - 8), rng.randf_range(-half + 8, half - 8))
		_try_city_house(b, origin, occ, p, rng.randi() % 4 * PI * 0.5, half)
	for k in 6:
		_place_square(occ, half, 1.4, func(p: Vector2) -> void: barrels(b, T(p.x, 0, p.y, rng.randf() * TAU), 3))
		_place_square(occ, half, 2.0, func(p: Vector2) -> void: cart(b, T(p.x, 0, p.y, rng.randf() * TAU)))
	_place_square(occ, half, 1.2, func(p: Vector2) -> void: chest(s, Vector3(p.x, 0, p.y), rng.randf() * TAU, 1, "Baú da cidade"))
	flush(b, s, "Buildings", 900.0)
	_map_disc(Vector2(pl[2], pl[3]), pr, Color(0.62, 0.6, 0.56))
	# moradores e guardas
	var res := []
	for sh in shops:
		var p: Vector2 = sh[1]
		res.append({"pos": Vector3(p.x, 0, p.y), "role": 1, "tint": TINTS[rng.randi() % TINTS.size()], "yaw": sh[2] + PI,
			"shop": s.get_path_to(sh[0])})
	for k in 8:
		res.append({"pos": pts[rng.randi() % pts.size()], "role": 0, "tint": TINTS[rng.randi() % TINTS.size()], "yaw": 0.0})
	for side in [0, 1]:   # portões norte e oeste (onde chegam as estradas)
		var basis := Basis(Vector3.UP, side * PI * 0.5)
		for sx: float in [-1.0, 1.0]:
			var gp := basis * Vector3(sx * 3.2, 0, -half + 4.0)
			res.append({"pos": gp, "role": 2, "tint": Color.WHITE, "yaw": side * PI * 0.5, "stay": true})
	for k in 2:
		res.append({"pos": pts[rng.randi() % pts.size()], "role": 2, "tint": Color.WHITE, "yaw": 0.0})
	s.set("residents", res)
	s.set("street_points", pts)


func _try_city_house(b: Batch, origin: Transform3D, occ: Array, p: Vector2, yaw: float, half: float) -> bool:
	var w := rng.randf_range(6.0, 8.5)
	var d := rng.randf_range(5.0, 6.5)
	var r := maxf(w, d) * 0.5 + 1.0
	if absf(p.x) + r > half - 2.5 or absf(p.y) + r > half - 2.5 or not _free(occ, p, r):
		return false
	occ.append([p, r])
	house(b, origin, T(p.x, 0, p.y, yaw), w, d, 2 if rng.randf() < 0.7 else 1, "roof", true)
	return true


func _place_square(occ: Array, half: float, r: float, f: Callable) -> void:
	for k in 40:
		var p := Vector2(rng.randf_range(-half + 5, half - 5), rng.randf_range(-half + 5, half - 5))
		if _free(occ, p, r):
			occ.append([p, r])
			f.call(p)
			return


func _church(b: Batch, origin: Transform3D, xf: Transform3D) -> void:
	box(b, "stone", Vector3(10.0, 9.0, 20.0), xf * T(0, 4.5, 0), true)
	b.add(_prismm(Vector3(11.2, 5.0, 20.8)), xf * T(0, 11.5, 0), "roof")
	box(b, "stone", Vector3(6.0, 20.0, 6.0), xf * T(0, 10.0, 12.0), true)
	cyl(b, "roof", 0.1, 4.4, 8.0, xf * T(0, 24.0, 12.0), 4)
	box(b, "wood_dark", Vector3(2.2, 3.6, 0.2), xf * T(0, 1.8, 15.05))
	for k in 4:
		for sx: float in [-1.0, 1.0]:
			box(b, "window", Vector3(0.1, 3.0, 1.1), xf * T(sx * 5.03, 4.8, -7.0 + k * 4.0))
	cyl(b, "window", 1.2, 1.2, 0.1, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 15.0, 15.04)), 12)
	_map_rect(origin, xf * T(0, 0, 0), 10.5, 20.5, Color(0.52, 0.32, 0.26))
	_map_rect(origin, xf * T(0, 0, 12.0), 6.5, 6.5, Color(0.42, 0.26, 0.22))


func _keep(b: Batch, origin: Transform3D, xf: Transform3D) -> void:
	box(b, "stone", Vector3(22.0, 15.0, 22.0), xf * T(0, 7.5, 0), true)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			cyl(b, "stone", 3.0, 3.2, 20.0, xf * T(sx * 11.0, 10.0, sz * 11.0), 12)
			cyl(b, "roof", 0.2, 3.8, 5.0, xf * T(sx * 11.0, 22.5, sz * 11.0), 12)
	for k in 12:
		for side in 4:
			var basis := Basis(Vector3.UP, side * PI * 0.5)
			box(b, "stone", Vector3(1.0, 1.0, 0.6), xf * Transform3D(basis, basis * Vector3(-8.25 + k * 1.5, 15.5, -10.8)))
	box(b, "wood_dark", Vector3(3.0, 4.5, 0.3), xf * T(0, 2.25, 11.05))
	for k in 3:
		_window(b, xf * T(-6.0 + k * 6.0, 9.5, 11.04))
	_map_rect(origin, xf, 24.0, 24.0, Color(0.5, 0.48, 0.45))


func _map_wall(c: Vector2, half: float) -> void:
	var col := Color(0.45, 0.43, 0.4)
	for side in 4:
		var poly := PackedVector2Array()
		var rot := side * PI * 0.5
		for p in [Vector2(-half - 1.5, -half - 1.5), Vector2(half + 1.5, -half - 1.5), Vector2(half + 1.5, -half + 1.5),
				Vector2(-half - 1.5, -half + 1.5)]:
			poly.append(c + (p as Vector2).rotated(rot))
		map_polys.append([poly, col])


# ================================================================ ruínas

func _ruin(parent: Node3D, i: int) -> void:
	var pl: Array = WorldGen.PLACES[i]
	var root := Node3D.new()
	root.name = String(pl[0]).replace(" ", "")
	root.position = Vector3(pl[2], wg.place_h[i], pl[3])
	root.add_to_group("map_labels", true)
	root.set_meta("label", pl[0])
	root.set_meta("map_kind", "ruin")
	parent.add_child(root)
	var origin := root.transform
	var b := Batch.new()
	var r: float = pl[4]
	var tower := String(pl[0]).contains("Torre") or String(pl[0]).contains("Forte")
	if tower:
		# torre redonda partida + pedaços no chão
		cyl(b, "stone", 4.0, 4.4, 9.0, T(0, 4.5, 0), 16)
		b.cols.append([Vector3(7.5, 9.0, 7.5), T(0, 4.5, 0)])
		for k in 7:
			var a := k * TAU / 7.0 + 0.3
			var hgt := rng.randf_range(0.6, 3.5)
			box(b, "stone", Vector3(1.6, hgt, 1.0), T(cos(a) * 4.3, 9.0 + hgt * 0.5 - 0.2, sin(a) * 4.3, -a))
	# paredes quebradas num retângulo
	var w := r * 1.3
	var d := r * 0.9
	for side in 4:
		var basis := Basis(Vector3.UP, side * PI * 0.5)
		var len := w if side % 2 == 0 else d
		var off := d if side % 2 == 0 else w
		var x := -len * 0.5
		while x < len * 0.5:
			var seg := rng.randf_range(1.5, 3.2)
			if rng.randf() > 0.3:
				var hgt := rng.randf_range(0.6, 4.2)
				box(b, "stone", Vector3(minf(seg, len * 0.5 - x), hgt, 0.9),
					Transform3D(basis, basis * Vector3(x + seg * 0.5, hgt * 0.5, -off * 0.5)), true)
			x += seg
	for k in 14:
		var p := Vector3(rng.randf_range(-w, w), 0, rng.randf_range(-d, d)) * 0.6
		var sz := rng.randf_range(0.4, 1.1)
		box(b, "stone", Vector3(sz * 1.4, sz * 0.7, sz), Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)), p + Vector3.UP * sz * 0.3))
	flush(b, root, "Ruin", 600.0)
	_map_rect(origin, T(0, 0, 0), w, d, Color(0.55, 0.53, 0.48))
	chest(root, Vector3(0, 0, 0) if not tower else Vector3(0, 0, -5.0), rng.randf() * TAU, 2 if i % 2 == 0 else 1,
		"Baú antigo")
	pickup(root, "arrow", Vector3(1.5, 0, 2.0), rng.randi_range(4, 9))
	if rng.randf() < 0.6:
		pickup(root, "coin", Vector3(-2.0, 0, 1.2), rng.randi_range(5, 15))


# ================================================================ estradas

## Faixa de terra batida que acompanha o relevo (pontos a cada 2,5 m), em pedaços de ~60 m.
## Onde cruza o rio, para e vira ponte.
func _roads(root: Node3D) -> void:
	var node := Node3D.new()
	node.name = "Roads"
	root.add_child(node)
	var piece := 0
	for road in WorldGen.ROADS:
		var line := PackedVector2Array()
		var samples: Array = []
		for s in road.size() - 1:
			var a: Vector2 = road[s]
			var c: Vector2 = road[s + 1]
			var n := maxi(1, int(a.distance_to(c) / 2.5))
			for k in n:
				samples.append(a.lerp(c, float(k) / n))
		samples.append(road[road.size() - 1])
		for p: Vector2 in samples:
			line.append(p)
		map_roads.append(line)
		# corta nos trechos de rio
		var runs: Array = [[]]
		var wet_start := -1
		for k in samples.size():
			var p: Vector2 = samples[k]
			var wet: bool = wg.river_dist(p.x, p.y) < wg.river_half_width(p.x) + 2.5
			if wet:
				if wet_start < 0:
					wet_start = k
					runs.append([])
			else:
				if wet_start >= 0:
					var a: Vector2 = samples[maxi(wet_start - 1, 0)]
					var c: Vector2 = p
					var ha: float = wg.height(a.x, a.y)
					var hc: float = wg.height(c.x, c.y)
					var mid := (a + c) * 0.5
					var dir := (c - a).normalized()
					bridges.append([Vector3(mid.x, maxf(ha, hc) + 0.05, mid.y), atan2(dir.x, dir.y), a.distance_to(c) * 0.5 + 0.6])
					wet_start = -1
				(runs[runs.size() - 1] as Array).append(p)
		for run: Array in runs:
			var k := 0
			while k < run.size() - 1:
				var part := run.slice(k, mini(k + 25, run.size()))
				if part.size() >= 2:
					node.add_child(_ribbon(part, 4.4, "Road%d" % piece))
					piece += 1
				k += 24


func _ribbon(pts: Array, width: float, node_name: String) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	for k in n:
		var p: Vector2 = pts[k]
		var dir: Vector2 = ((pts[mini(k + 1, n - 1)] as Vector2) - (pts[maxi(k - 1, 0)] as Vector2)).normalized()
		var side := Vector2(-dir.y, dir.x) * width * 0.5
		for sgn: float in [-1.0, 1.0]:
			var q: Vector2 = p + side * sgn
			st.set_normal(wg.normal(q.x, q.y))
			st.set_uv(Vector2(sgn * 0.5 + 0.5, k * 0.4))
			st.add_vertex(Vector3(q.x, wg.height(q.x, q.y) + 0.07, q.y))
	for k in n - 1:
		var a := k * 2
		st.add_index(a)
		st.add_index(a + 2)
		st.add_index(a + 1)
		st.add_index(a + 1)
		st.add_index(a + 2)
		st.add_index(a + 3)
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mats["dirt"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 450.0
	return mi


# ================================================================ baús escondidos

## Baús espalhados pela mata e pelas encostas, longe das estradas: achar dá trabalho.
func _hidden_chests(root: Node3D) -> void:
	var node := Node3D.new()
	node.name = "HiddenChests"
	root.add_child(node)
	var placed := 0
	var tries := 0
	while placed < 16 and tries < 4000:
		tries += 1
		var x := rng.randf_range(-900.0, 900.0)
		var z := rng.randf_range(-900.0, 900.0)
		if Vector2(x, z).length() < 160.0 or wg.road_dist(x, z) < 40.0 or wg._cleared(x, z, 6.0):
			continue
		var h: float = wg.height(x, z)
		if h > 150.0 or wg.normal(x, z).y < 0.86 or wg.n_forest.get_noise_2d(x, z) < 0.05:
			continue
		var ok := true
		for c in node.get_children():
			if (c as Node3D).position.distance_to(Vector3(x, h, z)) < 140.0:
				ok = false
		if not ok:
			continue
		chest(node, Vector3(x, h - 0.04, z), rng.randf() * TAU, 1 if rng.randf() < 0.45 else 0, "Baú escondido")
		placed += 1


# ================================================================ cavernas

func _cave(root: Node3D, caves_root: Node3D, k: int) -> void:
	var c: Array = wg.caves[k]
	var dir: Vector2 = c[2]
	var floor_h: float = c[3]
	var pos := Vector3(c[0], floor_h, c[1])
	var names := ["Gruta do Lobo", "Caverna dos Cristais", "Mina Abandonada", "Toca do Urso"]
	var cave_name: String = names[k % names.size()]
	var yaw := atan2(dir.x, dir.y)   # a boca olha para dir
	# --- boca na encosta: arco de pedra, buraco escuro, tochas
	var ent := Node3D.new()
	ent.name = "CaveEntrance%d" % k
	ent.position = pos - Vector3(dir.x, 0, dir.y) * 6.5
	ent.rotation.y = yaw
	root.add_child(ent)
	var b := Batch.new()
	for sx: float in [-1.0, 1.0]:
		for j in 3:
			var sz := Vector3(rng.randf_range(1.6, 2.4), rng.randf_range(1.6, 2.2), rng.randf_range(2.0, 3.0))
			box(b, "stone", sz, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.4, 0.4),
				rng.randf_range(-0.25, 0.25))), Vector3(sx * (2.8 + j * 0.3), 0.9 + j * 1.6, -0.6 + j * 0.2)), true)
	for j in 3:
		box(b, "stone", Vector3(2.6, 1.6, 2.8), Transform3D(Basis.from_euler(Vector3(0.1, rng.randf_range(-0.3, 0.3),
			rng.randf_range(-0.2, 0.2))), Vector3(-2.2 + j * 2.2, 5.2 + rng.randf_range(-0.2, 0.3), -0.4)), true)
	# rochedo que encosta a boca no morro
	box(b, "stone", Vector3(11.0, 7.5, 4.0), T(0, 3.2, -3.2), true)
	b.add(QuadMesh.new(), T(0, 2.1, -1.15) * Transform3D(Basis().scaled(Vector3(4.6, 4.2, 1.0)), Vector3.ZERO), "mouth")
	for sx: float in [-1.0, 1.0]:
		box(b, "wood_dark", Vector3(0.12, 1.6, 0.12), T(sx * 3.6, 0.8, 1.6))
		box(b, "flame", Vector3(0.22, 0.32, 0.22), T(sx * 3.6, 1.75, 1.6))
	flush(b, ent, "Arch", 700.0)
	# pedras de verdade por cima dos blocos (o arco fica com cara de rocha natural)
	var rock_spots := [[Vector3(-3.4, 0.6, -0.4), 2.6], [Vector3(3.4, 0.6, -0.5), 2.8], [Vector3(-3.0, 3.6, -0.6), 2.3],
		[Vector3(3.1, 3.5, -0.7), 2.4], [Vector3(0.0, 5.6, -0.8), 3.2], [Vector3(-1.8, 6.4, -2.6), 3.6],
		[Vector3(2.4, 6.0, -2.8), 3.4], [Vector3(-5.2, 1.6, -2.2), 3.0], [Vector3(5.4, 1.8, -2.4), 3.1]]
	for ri in rock_spots.size():
		var rs: Array = rock_spots[ri]
		var rm := MeshInstance3D.new()
		rm.name = "Rock%d" % ri
		rm.mesh = _rocks[ri % 2]
		var sc: float = rs[1] * rng.randf_range(0.9, 1.15)
		rm.transform = Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU,
			rng.randf_range(-0.3, 0.3))).scaled(Vector3(sc, sc * 0.85, sc)), rs[0])
		rm.visibility_range_end = 400.0
		ent.add_child(rm)
	var door := StaticBody3D.new()
	door.name = "CaveDoor"
	door.set_script(load(CAVE_DOOR))
	door.set("cave_name", cave_name)
	door.position = Vector3(0, 1.0, 0.2)
	ent.add_child(door)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var sh := BoxShape3D.new()
	sh.size = Vector3(3.6, 2.0, 1.0)
	cs.shape = sh
	door.add_child(cs)
	_map_disc(Vector2(ent.position.x, ent.position.z), 4.0, Color(0.15, 0.13, 0.12))
	# --- interior
	var origin := CAVE_ORIGIN + Vector3(k * 320.0, 0, 0)
	var inside := _cave_interior(caves_root, k, origin, cave_name)
	door.set("target", inside[0])
	door.set("target_yaw", inside[1])
	var exit_door := inside[2] as Node
	var out_pos := pos + Vector3(dir.x, 0, dir.y) * 1.5 + Vector3.UP * 0.3
	exit_door.set("target", out_pos)
	exit_door.set("target_yaw", atan2(-dir.x, -dir.y))


## Túnel escavado: anel de 16 pontos ao longo de um caminho sinuoso, chão plano, paredes com
## ruído; três salões (o do meio com cristais) e o baú no último. Em pedaços (cada um com
## poucas luzes por perto) com colisão de malha.
func _cave_interior(caves_root: Node3D, k: int, origin: Vector3, cave_name: String) -> Array:
	var root := Node3D.new()
	root.name = "Interior%d" % k
	root.position = origin
	caves_root.add_child(root)
	var noise := FastNoiseLite.new()
	noise.seed = 300 + k
	noise.frequency = 0.18
	# trechos: [comprimento, raio]
	var plan := [[10.0, 2.4], [16.0, 6.5], [18.0, 2.3], [18.0, 7.5], [16.0, 2.4], [16.0, 6.8]]
	var total := 0.0
	for p in plan:
		total += p[0]
	var step := 1.0
	var n := int(total / step) + 1
	var centers: Array = []
	var radii: Array = []
	var heading := 0.0
	var turn := rng.randf_range(-0.05, 0.05)
	var cur := Vector3.ZERO
	var floor_y := 0.0
	for i in n:
		var s := i * step
		# raio suave entre trechos
		var acc := 0.0
		var r := 2.4
		for j in plan.size():
			var len: float = plan[j][0]
			if s <= acc + len or j == plan.size() - 1:
				var t := clampf((s - acc) / len, 0.0, 1.0)
				var r0: float = plan[j][1]
				var prev: float = plan[maxi(j - 1, 0)][1]
				var nxt: float = plan[mini(j + 1, plan.size() - 1)][1]
				r = r0
				if t < 0.25:
					r = lerpf((prev + r0) * 0.5, r0, smoothstep(0.0, 0.25, t))
				elif t > 0.75:
					r = lerpf(r0, (r0 + nxt) * 0.5, smoothstep(0.75, 1.0, t))
				break
			acc += len
		if i % 10 == 0:
			turn = rng.randf_range(-0.06, 0.06)
		heading += turn
		floor_y += sin(i * 0.11 + k) * 0.06
		centers.append(cur + Vector3(0, floor_y, 0))
		radii.append(r)
		cur += Vector3(sin(heading), 0, -cos(heading)) * step
	# malha em pedaços de 12 anéis
	var K := 16
	var F := 1.3   # chão fica F abaixo do eixo
	var seg_start := 0
	var piece := 0
	while seg_start < n - 1:
		var seg_end := mini(seg_start + 12, n - 1)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var faces := PackedVector3Array()
		var rings: Array = []
		for i in range(seg_start, seg_end + 1):
			var c: Vector3 = centers[i] + Vector3(0, F, 0)
			var fwd: Vector3 = ((centers[mini(i + 1, n - 1)] as Vector3) - (centers[maxi(i - 1, 0)] as Vector3)).normalized()
			fwd.y = 0.0
			fwd = fwd.normalized()
			var side := fwd.cross(Vector3.UP).normalized()
			var r: float = radii[i]
			var ring: Array = []
			for j in K:
				var a := j * TAU / K
				var ry := r * 0.85
				var rx := r * 1.15
				var nz := 1.0 + 0.22 * noise.get_noise_3d(c.x, c.y + sin(a) * 4.0, c.z + cos(a) * 4.0)
				var off := side * cos(a) * rx * nz + Vector3.UP * sin(a) * ry * nz
				if off.y < -F:
					off.y = -F + noise.get_noise_2d(c.x * 2.0 + off.x, c.z * 2.0) * 0.08
				ring.append(c + off)
			rings.append(ring)
		for ri in rings.size() - 1:
			for j in K:
				var j2 := (j + 1) % K
				var a: Vector3 = rings[ri][j]
				var b2: Vector3 = rings[ri][j2]
				var cc: Vector3 = rings[ri + 1][j]
				var d: Vector3 = rings[ri + 1][j2]
				for v in [a, cc, b2, b2, cc, d]:
					faces.append(v)
		# tampas nas pontas
		if seg_start == 0:
			_cap(faces, rings[0], centers[0] + Vector3(0, F, 0))
		if seg_end == n - 1:
			_cap(faces, rings[rings.size() - 1], centers[n - 1] + Vector3(0, F, 0))
		for fi in range(0, faces.size(), 3):
			var p0 := faces[fi]
			var p1 := faces[fi + 1]
			var p2 := faces[fi + 2]
			var nrm := (p1 - p0).cross(p2 - p0).normalized()
			# normal sempre para dentro (para o eixo do túnel)
			var ci := clampi(seg_start + fi / (6 * K), 0, n - 1)
			var axis: Vector3 = centers[ci] + Vector3(0, F, 0)
			if nrm.dot(axis - p0) < 0.0:
				nrm = -nrm
			for p in [p0, p1, p2]:
				st.set_normal(nrm)
				st.set_uv(Vector2(p.x + p.z, p.y) * 0.3)
				st.add_vertex(p)
		st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.name = "Rock%d" % piece
		mi.mesh = st.commit()
		mi.material_override = mats["cave"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		var body := StaticBody3D.new()
		body.name = "RockBody%d" % piece
		body.collision_layer = 1
		body.collision_mask = 0
		root.add_child(body)
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		shape.backface_collision = true
		var col := CollisionShape3D.new()
		col.name = "Shape"
		col.shape = shape
		body.add_child(col)
		piece += 1
		seg_start = seg_end
	# salões: índices do meio de cada trecho largo
	var halls: Array = []
	var acc2 := 0.0
	for j in plan.size():
		if plan[j][1] > 5.0:
			halls.append(int((acc2 + plan[j][0] * 0.5) / step))
		acc2 += plan[j][0]
	var deco := Batch.new()
	for hi in halls.size():
		var idx: int = halls[hi]
		var c: Vector3 = centers[idx]
		var light := OmniLight3D.new()
		light.name = "HallLight%d" % hi
		light.position = c + Vector3(0, 4.0, 0)
		light.omni_range = 15.0
		light.light_energy = 1.4 if hi != 1 else 1.8
		light.light_color = Color(1.0, 0.7, 0.42) if hi != 1 else Color(0.45, 0.65, 1.0)
		light.omni_attenuation = 1.2
		root.add_child(light)
		# estalagmites em volta
		for s in 7:
			var a := rng.randf() * TAU
			var p := c + Vector3(cos(a), 0, sin(a)) * rng.randf_range(3.0, 5.5)
			var hgt := rng.randf_range(0.8, 2.4)
			cyl(deco, "cave", 0.04, rng.randf_range(0.25, 0.5), hgt, T(p.x, p.y + hgt * 0.5 - 0.1, p.z), 7)
		if hi == 1:
			# cristais azuis brilhando
			for s in 9:
				var a := rng.randf() * TAU
				var p := c + Vector3(cos(a), 0, sin(a)) * rng.randf_range(2.0, 6.0)
				var hgt := rng.randf_range(0.6, 1.8)
				var xf := Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))), p + Vector3.UP * hgt * 0.4)
				cyl(deco, "crystal", 0.02, rng.randf_range(0.15, 0.3), hgt, xf, 6)
	# tochas nos túneis
	for t in [5, 30, 40, 68, 75]:
		if t >= n:
			continue
		var c: Vector3 = centers[t]
		var fwd: Vector3 = ((centers[mini(t + 1, n - 1)] as Vector3) - c).normalized()
		var side := fwd.cross(Vector3.UP).normalized()
		var p: Vector3 = c + side * (float(radii[t]) * 0.85) + Vector3(0, 1.9, 0)
		box(deco, "wood_dark", Vector3(0.08, 0.6, 0.08), T(p.x, p.y, p.z))
		box(deco, "flame", Vector3(0.16, 0.22, 0.16), T(p.x, p.y + 0.38, p.z))
		var tl := OmniLight3D.new()
		tl.name = "Torch%d" % t
		tl.position = p + Vector3(-side.x * 0.4, 0.5, -side.z * 0.4)
		tl.omni_range = 8.0
		tl.light_energy = 1.1
		tl.light_color = Color(1.0, 0.6, 0.3)
		root.add_child(tl)
	flush(deco, root, "Deco", 200.0, false)
	# saída perto do começo, baú no fundo, achados pelo caminho
	var start: Vector3 = centers[1]
	var exit_door := StaticBody3D.new()
	exit_door.name = "ExitDoor"
	exit_door.set_script(load(CAVE_DOOR))
	exit_door.set("cave_name", cave_name)
	exit_door.set("inside", true)
	exit_door.position = centers[0] + Vector3(0, 1.0, 0)
	root.add_child(exit_door)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var shp := BoxShape3D.new()
	shp.size = Vector3(4.0, 2.0, 1.2)
	cs.shape = shp
	exit_door.add_child(cs)
	var lab := Label3D.new()
	lab.name = "ExitSign"
	lab.text = "↑ SAÍDA"
	lab.font_size = 48
	lab.pixel_size = 0.005
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.modulate = Color(1.0, 0.85, 0.6)
	lab.position = centers[2] + Vector3(0, 2.2, 0)
	root.add_child(lab)
	var end_c: Vector3 = centers[n - 4]
	chest(root, end_c + Vector3(0, -0.02, 0), rng.randf() * TAU, 2, "Baú do tesouro")
	pickup(root, "coin", centers[halls[0]] + Vector3(1.5, 0, 0.8), rng.randi_range(6, 16))
	pickup(root, "arrow", centers[halls[1]] + Vector3(-1.2, 0, 1.4), rng.randi_range(5, 12))
	if k % 2 == 0:
		# bandidos morando no primeiro salão
		var camp := Node3D.new()
		camp.name = "CaveBandits"
		camp.set_script(load(BANDIT_CAMP))
		camp.set("max_alive", 2)
		camp.set("skill", 0.55)
		camp.position = centers[halls[0]]
		root.add_child(camp)
		for m in 2:
			var mk := Marker3D.new()
			mk.name = "Spawn%d" % m
			mk.position = Vector3(1.5 - m * 3.0, 0, 0.5)
			camp.add_child(mk)
	var fwd0: Vector3 = (centers[3] as Vector3) - (centers[1] as Vector3)
	return [origin + start + Vector3(0, 0.2, 0), atan2(-fwd0.x, -fwd0.z), exit_door]


func _cap(faces: PackedVector3Array, ring: Array, center: Vector3) -> void:
	for j in ring.size():
		faces.append(center)
		faces.append(ring[j])
		faces.append(ring[(j + 1) % ring.size()])
