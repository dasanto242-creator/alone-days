extends RefCounted
## Casas à venda (v0.7) — monta a construção inteira, por dentro e por fora, e os móveis que
## funcionam (scripts/world/property.gd cuida de comprar, melhorar, decorar e guardar):
##
##   cottage  "Casebre"        um cômodo: cama, mesa, lareira, baú, armeiro e despensa.
##   house    "Casa da vila"   maior, sala e quarto separados por uma cortina, duas cadeiras.
##   manor    "Casarão"        dois andares com escada de verdade (StairZone): embaixo sala,
##                             cozinha, armeiro e despensa; em cima o quarto com o baú.
## Todos: porta trancada até comprar, placa "À venda" na frente, livro da casa na mesa
## (melhorar e decorar), enfeites escondidos (aparecem quando comprados), peças das melhorias
## (nível 2: lampião, vidraças, cama melhor; nível 3: cocheira com cocho e argola para o cavalo).
## Coordenadas locais da casa: porta na frente (+Z), chão em y = 0.

const WP := preload("res://tools/world_places.gd")

const KINDS := {
	"cottage": {"name": "Casebre", "w": 5.4, "d": 4.8, "h": 2.7, "floors": 1, "price": 150},
	"house": {"name": "Casa da vila", "w": 7.6, "d": 5.8, "h": 2.9, "floors": 1, "price": 400},
	"manor": {"name": "Casarão", "w": 9.0, "d": 7.6, "h": 3.0, "floors": 2, "price": 950},
}
const FL := 3.0
## Distância da parede da frente até o primeiro degrau do casarão (espaço para virar e subir).
const STAIR_GAP := 1.3
const RAD := {"cottage": 6.4, "house": 7.4, "manor": 8.4}

var wp: WP
## Enquanto monta a casca da casa dentro do lote de construções da vila: tudo vai com a
## transformação da casa (as casas à venda entram na mesma malha das outras casas = bem menos
## chamadas de desenho e a sombra otimizada das quadras).
var _base := Transform3D.IDENTITY


func _init(places: WP) -> void:
	wp = places


func radius(kind: String) -> float:
	return RAD[kind]


func T(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


func box(b: WP.Batch, key: String, size: Vector3, t: Transform3D, collide := false) -> void:
	wp.box(b, key, size, _base * t, collide)


func cyl(b: WP.Batch, key: String, top: float, bottom: float, h: float, t: Transform3D, segs := 10) -> void:
	wp.cyl(b, key, top, bottom, h, _base * t, segs)


## Monta a casa em `xf` (local da vila/cidade). Devolve o nó Property.
func build(settlement: Node3D, xf: Transform3D, kind: String, town: String, index: int, shared: WP.Batch = null) -> Node3D:
	var k: Dictionary = KINDS[kind]
	var root := Node3D.new()
	root.name = "Property_%s_%d" % [kind, index]
	root.transform = xf
	root.set_script(load("res://scripts/world/property.gd"))
	root.set("kind", kind)
	root.set("prop_name", k.name)
	root.set("town", town)
	root.set("price", k.price)
	settlement.add_child(root)
	var w: float = k.w
	var d: float = k.d
	var H: float = k.h
	var floors: int = k.floors
	var hx := w * 0.5
	var hz := d * 0.5
	var top := H if floors == 1 else FL + H
	var wall := "plaster" if wp._style in ["timber", "stone", "snow"] else ("adobe" if wp._style == "desert" else "whitewash")
	var roof := "thatch" if wp._style in ["timber", "planks"] else ("slate" if wp._style in ["stone", "snow"] else "roof")
	if kind == "manor":
		wall = "stone" if wp._style != "desert" else "sandstone"
		roof = "slate" if wp._style != "desert" else "roof"
	var shell := shared if shared else WP.Batch.new()
	if shared:
		_base = xf
	_shell(shell, w, d, top, wall, roof, floors, kind)
	# pisos (e o de cima, com o vão da escada)
	box(shell, "planks", Vector3(w - 0.2, 0.1, d - 0.2), T(0, 0.05, 0), true)
	if floors == 2:
		_upper_floor(shell, w, d)
	_base = Transform3D.IDENTITY
	if shared == null:
		wp.flush(shell, root, "Shell", 750.0)
	var b := WP.Batch.new()
	var spots := _interior(b, root, kind, w, d, H, floors)
	wp.flush(b, root, "Inside", WP.INSIDE_VIS)
	_door(root, hz)
	_sign(root, hz, k.name, int(k.price))
	_indoor_zone(root, w, d, top)
	_upgrades(root, kind, w, d, H, floors, spots)
	_decor(root, kind, w, d, H, floors, spots)
	wp._map_rect(settlement.transform, xf, w + 0.8, d + 0.8, wp._roof_map_color(roof))
	return root


func _shell(b: WP.Batch, w: float, d: float, top: float, wall: String, roof: String, floors: int, kind: String) -> void:
	var hx := w * 0.5
	var hz := d * 0.5
	var t := 0.25
	box(b, wall, Vector3(w, top, t), T(0, top * 0.5, -hz), true)
	# paredes dos lados com janela (embaixo e, no casarão, em cima)
	for sx: float in [-1.0, 1.0]:
		var wins := [1.55] if floors == 1 else [1.55, FL + 1.55]
		var segs := [[-hz, -0.55], [0.55, hz]]
		for sg: Array in segs:
			var a: float = sg[0]
			var c: float = sg[1]
			box(b, wall, Vector3(t, top, c - a), T(sx * hx, top * 0.5, (a + c) * 0.5), true)
		for wy: float in wins:
			box(b, "window", Vector3(0.06, 0.9, 1.1), T(sx * (hx + 0.13), wy, 0))
		# parede embaixo, entre e acima das janelas
		var gaps: Array = []
		for wy: float in wins:
			gaps.append([wy - 0.45, wy + 0.45])
		var prev := 0.0
		for g: Array in gaps:
			if float(g[0]) > prev + 0.01:
				box(b, wall, Vector3(t, float(g[0]) - prev, 1.1), T(sx * hx, (prev + float(g[0])) * 0.5, 0), true)
			prev = float(g[1])
		box(b, wall, Vector3(t, top - prev, 1.1), T(sx * hx, (prev + top) * 0.5, 0), true)
	# frente com porta no meio
	var dw := 1.05
	var side := (w - dw) * 0.5
	box(b, wall, Vector3(side, top, t), T(-hx + side * 0.5, top * 0.5, hz), true)
	box(b, wall, Vector3(side, top, t), T(hx - side * 0.5, top * 0.5, hz), true)
	box(b, wall, Vector3(dw, top - 2.15, t), T(0, 2.15 + (top - 2.15) * 0.5, hz), true)
	for sx: float in [-1.0, 1.0]:
		box(b, "window", Vector3(0.8, 0.8, 0.06), T(sx * (side * 0.5 + dw * 0.5), 1.6, hz + 0.14))
		if floors == 2:
			box(b, "window", Vector3(0.8, 0.8, 0.06), T(sx * (side * 0.5 + dw * 0.5), FL + 1.6, hz + 0.14))
		for sz: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(0.24, top, 0.24), T(sx * hx, top * 0.5, sz * hz))
	if floors == 2:
		for sz: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(w + 0.1, 0.22, 0.28), T(0, FL, sz * hz))
	box(b, "wood_dark", Vector3(w, 0.16, d), T(0, top + 0.08, 0))
	if wp._style == "desert":
		box(b, "adobe", Vector3(w + 0.3, 0.4, d + 0.3), T(0, top + 0.3, 0))
	else:
		wp._roof(b, Vector3(w + 0.9, 2.3 if kind != "manor" else 2.8, d + 0.9), _base * T(0, top + 1.15, 0), roof)
	box(b, "stone", Vector3(0.8, 2.8, 0.8), T(hx - 0.75, top + 0.9, -hz + 0.6))
	b.cols.append([Vector3(w, 0.4, d), _base * T(0, top + 0.3, 0)])
	# degraus de pedra na porta
	box(b, "stone", Vector3(1.5, 0.12, 0.55), T(0, 0.06, hz + 0.4), true)


## Piso de cima do casarão, com o vão da escada (lado esquerdo, da frente para o fundo).
func _upper_floor(b: WP.Batch, w: float, d: float) -> void:
	var hx := w * 0.5
	var hz := d * 0.5
	var wx0 := -hx + 0.15
	var wx1 := -hx + 1.35
	var wz0 := hz - STAIR_GAP - 16 * 0.28
	var wz1 := hz - STAIR_GAP + 0.2
	box(b, "planks", Vector3(hx - 0.1 - wx1, 0.14, d - 0.2), T((wx1 + hx - 0.1) * 0.5, FL - 0.07, 0), true)
	box(b, "planks", Vector3(wx1 - wx0, 0.14, wz0 - (-hz + 0.1)), T((wx0 + wx1) * 0.5, FL - 0.07, (wz0 - hz + 0.1) * 0.5), true)
	box(b, "planks", Vector3(wx1 - wx0, 0.14, hz - 0.1 - wz1), T((wx0 + wx1) * 0.5, FL - 0.07, (wz1 + hz - 0.1) * 0.5), true)
	# guarda-corpo do vão
	box(b, "wood", Vector3(0.08, 0.08, wz1 - wz0), T(wx1 + 0.04, FL + 0.95, (wz0 + wz1) * 0.5))
	b.cols.append([Vector3(0.1, 1.0, wz1 - wz0 - 1.0), _base * T(wx1 + 0.04, FL + 0.5, (wz0 + wz1) * 0.5 + 0.5)])
	for k in 6:
		box(b, "wood_dark", Vector3(0.07, 0.95, 0.07), T(wx1 + 0.04, FL + 0.47, wz0 + k * (wz1 - wz0) / 5.0))


## Móveis de dentro. Devolve lugares úteis (para enfeites e melhorias).
func _interior(b: WP.Batch, root: Node3D, kind: String, w: float, d: float, H: float, floors: int) -> Dictionary:
	var hx := w * 0.5
	var hz := d * 0.5
	var spots := {}
	var up := FL if floors == 2 else 0.0
	# lareira (fundo, à direita) com luz
	box(b, "stone", Vector3(1.4, 1.15, 0.65), T(hx - 0.85, 0.57, -hz + 0.45), true)
	box(b, "lamp_glow", Vector3(0.6, 0.08, 0.3), T(hx - 0.85, 0.2, -hz + 0.75))
	cyl(b, "metal", 0.19, 0.15, 0.22, T(hx - 0.85, 0.38, -hz + 0.75), 10)
	box(b, "wood_dark", Vector3(1.5, 0.08, 0.25), T(hx - 0.85, 1.2, -hz + 0.6))
	var fl := OmniLight3D.new()
	fl.name = "HearthLight"
	fl.light_color = Color(1.0, 0.56, 0.26)
	fl.light_energy = 1.1
	fl.omni_range = 6.0
	fl.distance_fade_enabled = true
	fl.distance_fade_begin = 25.0
	fl.distance_fade_length = 8.0
	fl.position = Vector3(hx - 0.85, 0.8, -hz + 1.3)
	wp._inside_light(fl)
	root.add_child(fl)
	var warm := Node3D.new()
	warm.name = "Warm"
	warm.add_to_group("warm_spots")
	warm.position = Vector3(hx - 0.85, 0.4, -hz + 1.4)
	root.add_child(warm)
	# mesa com cadeiras e o livro da casa
	var tp := Vector3(0.5 if kind != "cottage" else 0.6, 0, 0.35)
	var tw := 1.3 if kind == "cottage" else 1.6
	box(b, "wood", Vector3(tw, 0.07, 0.85), T(tp.x, 0.76, tp.z))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(0.07, 0.74, 0.07), T(tp.x + sx * (tw * 0.5 - 0.08), 0.37, tp.z + sz * 0.34))
	var nseats := 1 if kind == "cottage" else (2 if kind == "house" else 4)
	for i in nseats:
		var yaw := PI * 0.5 + (i % 2) * PI
		var dir := Vector3(sin(yaw), 0, cos(yaw))
		var off := 0.0 if nseats < 4 else (-0.4 if i < 2 else 0.4)
		var st := Seat.new()
		st.name = "Seat%d" % i
		st.place = "home"
		st.table_center = Vector3(0, 0, -0.75)
		st.transform = Transform3D(Basis(Vector3.UP, yaw), tp + dir * (tw * 0.5 + 0.1) + Vector3(0, 0, off))
		root.add_child(st)
	_body(root, "Ledger", T(tp.x - 0.25, 0.8, tp.z + 0.1, 0.3), Vector3(0.45, 0.3, 0.4), "res://scripts/world/property_ledger.gd")
	box(b, "wood_dark", Vector3(0.3, 0.05, 0.22), T(tp.x - 0.25, 0.81, tp.z + 0.1, 0.3))
	box(b, "paper", Vector3(0.26, 0.012, 0.2), T(tp.x - 0.25, 0.84, tp.z + 0.1, 0.3))
	wp._candle(root, Vector3(tp.x + 0.35, 0.79, tp.z - 0.15), true)
	spots["table"] = tp
	# cama (no casarão: no andar de cima)
	var bed_xf := T(-hx + 1.15, up, -hz + 0.62, PI) if kind != "manor" else T(hx - 1.2, up, hz - 1.6, PI * 0.5)
	if kind == "house":
		# cortina (meio aberta) separando o quarto
		box(b, "wool_red", Vector3(0.05, 2.2, 1.2), T(-hx + 2.4, 1.15, -hz + 0.75))
		box(b, "wood_dark", Vector3(0.06, 0.06, 2.4), T(-hx + 2.4, 2.28, -hz + 1.25))
	for tier in 3:
		var bv := Node3D.new()
		bv.name = "BedV%d" % tier
		bv.visible = tier == 0
		root.add_child(bv)
		var bb := WP.Batch.new()
		wp._bed_visual(bb, bed_xf, tier)
		wp.flush(bb, bv, "Mesh", WP.INSIDE_VIS)
	var bed := Bed.new()
	bed.name = "Bed"
	bed.tier = 0
	bed.transform = bed_xf
	root.add_child(bed)
	var bcs := CollisionShape3D.new()
	var bbs := BoxShape3D.new()
	bbs.size = Vector3(2.0, 0.55, 1.0)
	bcs.shape = bbs
	bcs.position.y = 0.27
	bed.add_child(bcs)
	spots["bed"] = bed_xf
	# baú (perto da cama), armeiro (parede direita) e despensa (prateleiras perto da lareira)
	var chest_xf := T(-hx + 0.42, 0, -hz + 1.8, PI * 0.5)
	if kind == "manor":
		chest_xf = T(-hx + 2.4, up, -hz + 0.55, 0.0)
	_storage(root, b, "Chest", chest_xf, "chest")
	var rack_xf := T(hx - 0.2, 0, hz - 1.3 if kind != "cottage" else 1.35, -PI * 0.5)
	_storage(root, b, "Rack", rack_xf, "rack")
	var pantry_xf := T(0.3, 0, -hz + 0.33, 0.0)
	_storage(root, b, "Pantry", pantry_xf, "pantry")
	# casarão: escada de verdade (degraus + rampa invisível + zona de escada)
	if floors == 2:
		_stairs(b, root, w, d)
		# luz no quarto de cima
		var ul := OmniLight3D.new()
		ul.name = "UpperLight"
		ul.light_color = Color(1.0, 0.75, 0.5)
		ul.light_energy = 0.7
		ul.omni_range = 6.0
		ul.position = Vector3(hx - 2.0, FL + 2.0, hz - 1.6)
		wp._inside_light(ul)
		root.add_child(ul)
		box(b, "rug_red", Vector3(2.4, 0.012, 1.6), T(hx - 2.4, FL + 0.01, hz - 1.7))
		wp._candle(root, Vector3(hx - 0.45, FL + 0.5, hz - 0.6), true)
		box(b, "wood_dark", Vector3(0.5, 0.5, 0.45), T(hx - 0.45, FL + 0.25, hz - 0.6))
	return spots


func _stairs(b: WP.Batch, root: Node3D, w: float, d: float) -> void:
	var hx := w * 0.5
	var hz := d * 0.5
	var steps := 16
	var rise := FL / steps
	var run := 0.28
	var x := -hx + 0.75
	var z0 := hz - STAIR_GAP
	for k in steps:
		var zz := z0 - (k + 0.5) * run
		var yy := (k + 1) * rise
		box(b, "wood", Vector3(1.0, 0.06, run + 0.04), T(x, yy - 0.03, zz))
		box(b, "wood_dark", Vector3(1.0, yy, 0.04), T(x, yy * 0.5, zz + run * 0.5))
	var total := steps * run
	var slope := atan2(FL, total)
	var ramp_len := sqrt(total * total + FL * FL)
	b.cols.append([Vector3(1.0, 0.1, ramp_len), Transform3D(Basis(Vector3.RIGHT, slope), Vector3(x, FL * 0.5 - 0.02, z0 - total * 0.5))])
	box(b, "wood", Vector3(0.08, 0.08, ramp_len), Transform3D(Basis(Vector3.RIGHT, slope), Vector3(x + 0.55, FL * 0.5 + 0.95, z0 - total * 0.5)))
	for k in 5:
		box(b, "wood_dark", Vector3(0.06, 0.95, 0.06), T(x + 0.55, (k * 0.25) * FL + 0.47, z0 - k * total * 0.25))
	var sz := StairZone.new()
	sz.name = "Stairs"
	sz.rise = rise
	sz.run = run
	sz.steps = steps
	sz.width = 1.0
	sz.transform = T(x, 0, z0, PI)
	root.add_child(sz)


## Móvel que guarda coisas (baú, armeiro, despensa): visual + corpo interativo.
func _storage(root: Node3D, b: WP.Batch, node_name: String, xf: Transform3D, kind: String) -> void:
	match kind:
		"chest":
			box(b, "wood_dark", Vector3(0.9, 0.5, 0.5), xf * T(0, 0.25, 0))
			box(b, "metal", Vector3(0.92, 0.05, 0.52), xf * T(0, 0.08, 0))
			box(b, "metal", Vector3(0.92, 0.05, 0.52), xf * T(0, 0.42, 0))
		"rack":
			box(b, "wood_dark", Vector3(1.4, 0.08, 0.12), xf * T(0, 1.75, -0.05))
			box(b, "wood_dark", Vector3(1.4, 0.08, 0.12), xf * T(0, 0.55, -0.05))
			for sx: float in [-0.7, 0.7]:
				box(b, "wood_dark", Vector3(0.08, 1.9, 0.1), xf * T(sx, 0.95, -0.05))
			for k in 4:
				box(b, "wood", Vector3(0.05, 0.05, 0.16), xf * T(-0.5 + k * 0.33, 1.6, 0.04))
		"pantry":
			for k in 3:
				box(b, "wood_dark", Vector3(1.3, 0.05, 0.35), xf * T(0, 0.45 + k * 0.5, 0.0))
			for sx: float in [-0.65, 0.65]:
				box(b, "wood_dark", Vector3(0.06, 1.5, 0.36), xf * T(sx, 0.75, 0.0))
			for k in 4:
				cyl(b, ["clay", "copper", "linen", "clay"][k], 0.08, 0.09, 0.2, xf * T(-0.45 + k * 0.3, 1.07, 0.0), 8)
			box(b, "bread", Vector3(0.2, 0.1, 0.14), xf * T(-0.3, 0.52, 0.0))
			box(b, "crop", Vector3(0.3, 0.14, 0.2), xf * T(0.25, 0.55, 0.0))
	var size := Vector3(0.95, 0.6, 0.6) if kind == "chest" else (Vector3(1.4, 1.9, 0.35) if kind == "rack" else Vector3(1.3, 1.5, 0.4))
	var sb := _body(root, node_name, xf * T(0, size.y * 0.5 - (0.0 if kind != "chest" else 0.0), 0), size,
		"res://scripts/world/property_storage.gd")
	sb.set("kind", kind)
	if kind == "chest":
		sb.position.y -= 0.0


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
	sb.add_child(cs)
	root.add_child(sb)
	return sb


func _door(root: Node3D, hz: float) -> void:
	var dw := 1.05
	var door := AnimatableBody3D.new()
	door.name = "Door"
	door.set_script(load("res://scripts/world/door.gd"))
	door.position = Vector3(-dw * 0.5, 0, hz)
	door.collision_layer = 1 | 4
	door.collision_mask = 0
	door.set("property_path", NodePath(".."))
	root.add_child(door)
	var cs := CollisionShape3D.new()
	cs.name = "Collision"
	var bs := BoxShape3D.new()
	bs.size = Vector3(dw - 0.04, 2.1, 0.07)
	cs.shape = bs
	cs.position = Vector3(dw * 0.5, 1.05, 0)
	door.add_child(cs)
	var lb := WP.Batch.new()
	box(lb, "wood_dark", Vector3(dw - 0.04, 2.1, 0.06), T(dw * 0.5, 1.05, 0))
	for k in 3:
		box(lb, "wood", Vector3(dw - 0.1, 0.08, 0.08), T(dw * 0.5, 0.35 + k * 0.7, 0.03))
	box(lb, "metal", Vector3(0.06, 0.12, 0.1), T(dw - 0.14, 1.05, 0.07))
	wp.flush(lb, door, "Mesh", 60.0, true)


## Placa "À venda" (poste e tábua) na frente da porta, interativa.
func _sign(root: Node3D, hz: float, title: String, price: int) -> void:
	var sb := _body(root, "Sign", T(1.4, 0, hz + 1.5, 0.2), Vector3(0.6, 1.8, 0.3), "res://scripts/world/property_sign.gd")
	var b := WP.Batch.new()
	box(b, "wood_dark", Vector3(0.1, 1.7, 0.1), T(0, 0.85, 0))
	box(b, "wood", Vector3(0.9, 0.5, 0.05), T(0, 1.45, 0.06))
	wp.flush(b, sb, "Mesh", 80.0)
	var l := Label3D.new()
	l.name = "Text"
	l.text = "À VENDA\n%s\n%d moedas" % [title, price]
	l.font_size = 30
	l.pixel_size = 0.0032
	l.outline_size = 6
	l.modulate = Color(0.2, 0.12, 0.06)
	l.outline_modulate = Color(0.95, 0.88, 0.7)
	l.position = Vector3(0, 1.45, 0.095)
	l.visibility_range_end = 25.0
	sb.add_child(l)
	var mark := Label3D.new()
	mark.name = "HomeLabel"
	mark.text = "Sua casa"
	mark.font_size = 40
	mark.pixel_size = 0.004
	mark.outline_size = 8
	mark.modulate = Color(0.95, 0.85, 0.55)
	mark.position = Vector3(0, 2.5, hz + 0.2)
	mark.visibility_range_end = 25.0
	mark.visible = false
	root.add_child(mark)


func _indoor_zone(root: Node3D, w: float, d: float, top: float) -> void:
	var zone := Area3D.new()
	zone.name = "Indoor"
	zone.set_script(load("res://scripts/world/indoor_zone.gd"))
	zone.collision_layer = 8
	zone.collision_mask = 2
	zone.position = Vector3(0, top * 0.5, 0)
	root.add_child(zone)
	var zs := CollisionShape3D.new()
	var zb := BoxShape3D.new()
	zb.size = Vector3(w - 0.5, top - 0.3, d - 0.5)
	zs.shape = zb
	zone.add_child(zs)


## Peças das melhorias (escondidas): nível 2 lampião, vidraças, cama boa; nível 3 cocheira.
func _upgrades(root: Node3D, kind: String, w: float, d: float, H: float, floors: int, spots: Dictionary) -> void:
	var hx := w * 0.5
	var hz := d * 0.5
	var bed_xf: Transform3D = spots["bed"]
	var l2 := Node3D.new()
	l2.name = "Lvl2"
	l2.visible = false
	root.add_child(l2)
	var b2 := WP.Batch.new()
	for sx: float in [-1.0, 1.0]:
		box(b2, "glass_in", Vector3(0.04, 0.86, 1.06), T(sx * (hx - 0.14), 1.55, 0))
		if floors == 2:
			box(b2, "glass_in", Vector3(0.04, 0.86, 1.06), T(sx * (hx - 0.14), FL + 1.55, 0))
	box(b2, "rug_green", Vector3(1.6, 0.013, 1.1), bed_xf * T(0, 0.02, -1.05))
	wp.flush(b2, l2, "Mesh", WP.INSIDE_VIS)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.8, 0.55)
	lamp.light_energy = 0.8
	lamp.omni_range = 5.0
	lamp.position = Vector3(0, H - 0.5, 0)
	wp._inside_light(lamp)
	l2.add_child(lamp)
	var lb := WP.Batch.new()
	cyl(lb, "metal", 0.1, 0.12, 0.25, T(0, H - 0.4, 0), 8)
	box(lb, "lamp_glow", Vector3(0.12, 0.14, 0.12), T(0, H - 0.45, 0))
	wp.flush(lb, l2, "Lamp", WP.INSIDE_VIS)
	var l3 := Node3D.new()
	l3.name = "Lvl3"
	l3.visible = false
	root.add_child(l3)
	var b3 := WP.Batch.new()
	# cocheira encostada do lado direito, por fora: telheiro, cocho, feno e a argola
	var sx3 := hx + 2.0
	for z: float in [-hz + 0.4, hz - 0.4]:
		box(b3, "wood_dark", Vector3(0.18, 2.4, 0.18), T(sx3 + 1.3, 1.2, z))
	box(b3, "thatch", Vector3(3.0, 0.12, d), Transform3D(Basis(Vector3.FORWARD, -0.25), Vector3(sx3, 2.3, 0)))
	box(b3, "wood", Vector3(0.5, 0.4, 1.8), T(sx3 + 0.6, 0.3, -0.6))
	box(b3, "water", Vector3(0.4, 0.02, 1.7), T(sx3 + 0.6, 0.48, -0.6))
	box(b3, "thatch", Vector3(0.9, 0.5, 0.8), T(sx3 + 0.6, 0.25, hz - 1.0))
	wp.flush(b3, l3, "Mesh", 200.0)
	var hitch := _body(l3, "Hitch", T(sx3 - 0.2, 0, 0.6), Vector3(0.3, 1.2, 0.3), "res://scripts/world/property_hitch.gd")
	var hb := WP.Batch.new()
	box(hb, "wood_dark", Vector3(0.14, 1.1, 0.14), T(0, 0.55, 0))
	cyl(hb, "metal", 0.07, 0.07, 0.02, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.95, 0.08)), 10)
	wp.flush(hb, hitch, "Mesh", 120.0)


## Enfeites que o jogador compra no livro da casa (cada um num nó escondido "Decor/<id>").
func _decor(root: Node3D, kind: String, w: float, d: float, H: float, floors: int, spots: Dictionary) -> void:
	var hx := w * 0.5
	var hz := d * 0.5
	var tp: Vector3 = spots["table"]
	var bed_xf: Transform3D = spots["bed"]
	var up := FL if floors == 2 else 0.0
	var dec := Node3D.new()
	dec.name = "Decor"
	root.add_child(dec)
	var items := {
		"rug": func(b: WP.Batch) -> void:
			box(b, "rug_blue", Vector3(2.0, 0.014, 1.4), T(tp.x, 0.11, tp.z))
			box(b, "cream", Vector3(1.6, 0.016, 1.0), T(tp.x, 0.112, tp.z)),
		"flowers": func(b: WP.Batch) -> void:
			cyl(b, "clay", 0.07, 0.05, 0.14, T(tp.x + 0.1, 0.86, tp.z - 0.2), 10)
			for k in 5:
				box(b, ["wool_red", "cream", "gold", "wool_red", "vines"][k], Vector3(0.05, 0.05, 0.05),
					T(tp.x + 0.1 + cos(k * 1.3) * 0.05, 1.0 + (k % 2) * 0.05, tp.z - 0.2 + sin(k * 1.3) * 0.05))
			box(b, "vines", Vector3(0.03, 0.14, 0.03), T(tp.x + 0.1, 0.96, tp.z - 0.2)),
		"antlers": func(b: WP.Batch) -> void:
			var ax := hx - 0.85
			box(b, "wood_dark", Vector3(0.4, 0.5, 0.05), T(ax, H - 0.7, -hz + 0.16))
			for s: float in [-1.0, 1.0]:
				for k in 3:
					cyl(b, "bone", 0.02, 0.03, 0.35, Transform3D(Basis(Vector3.BACK, s * (0.5 + k * 0.25)), Vector3(ax + s * (0.08 + k * 0.08), H - 0.45 + k * 0.06, -hz + 0.2)), 5),
		"banner": func(b: WP.Batch) -> void:
			box(b, "tapestry_red", Vector3(0.8, 0.9, 0.05), T(0.3, 2.0, -hz + 0.16))
			box(b, "gold", Vector3(0.3, 0.3, 0.055), T(0.3, 2.1, -hz + 0.17))
			box(b, "wood_dark", Vector3(1.0, 0.06, 0.08), T(0.3, 2.48, -hz + 0.18)),
		"bookshelf": func(b: WP.Batch) -> void:
			var bx := T(-hx + 0.3, up, hz - 1.2 if kind != "manor" else -hz + 2.0, PI * 0.5)
			box(b, "wood_dark", Vector3(1.1, 1.8, 0.35), bx * T(0, 0.9, 0))
			for k in 3:
				for j in 6:
					box(b, ["wool_red", "rug_blue", "rug_green", "cream"][(k + j) % 4], Vector3(0.12, 0.3, 0.24),
						bx * T(-0.4 + j * 0.16, 0.4 + k * 0.55, 0.04)),
		"pelt": func(b: WP.Batch) -> void:
			box(b, "fur", Vector3(1.4, 0.03, 1.0), T(hx - 1.2, 0.12, -hz + 1.7, 0.3)),
		"candles": func(b: WP.Batch) -> void:
			cyl(b, "metal", 0.12, 0.15, 0.04, T(tp.x + 0.45, 0.8, tp.z + 0.2), 10)
			for k in 3:
				cyl(b, "cream", 0.025, 0.025, 0.2, T(tp.x + 0.45 + (k - 1) * 0.08, 0.92, tp.z + 0.2), 6),
		"shield": func(b: WP.Batch) -> void:
			cyl(b, "wool_red", 0.38, 0.38, 0.04, Transform3D(Basis(Vector3.BACK, PI * 0.5).rotated(Vector3.UP, 0.0), Vector3(hx - 0.14, 1.8, -0.9)), 16)
			cyl(b, "gold", 0.08, 0.08, 0.05, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(hx - 0.16, 1.8, -0.9)), 10)
			box(b, "metal", Vector3(0.05, 0.9, 0.06), T(hx - 0.13, 1.8, -0.9)),
	}
	for id: String in items:
		var n := Node3D.new()
		n.name = id
		n.visible = false
		dec.add_child(n)
		var b := WP.Batch.new()
		(items[id] as Callable).call(b)
		wp.flush(b, n, "Mesh", WP.INSIDE_VIS)
	# luz das velas (acende com o enfeite)
	var cl := OmniLight3D.new()
	cl.name = "Light"
	cl.light_color = Color(1.0, 0.75, 0.45)
	cl.light_energy = 0.5
	cl.omni_range = 3.5
	cl.position = Vector3(tp.x + 0.45, 1.2, tp.z + 0.2)
	wp._inside_light(cl)
	dec.get_node("candles").add_child(cl)
