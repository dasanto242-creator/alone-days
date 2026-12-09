extends RefCounted
## Lugares da história:
##
## "Sítio do Riacho" — onde o herói nasceu. A casa do pai existe em duas versões no mesmo lugar:
##   Past    (escondida): casa inteira, telhado de palha, lareira acesa, mesa, cama, o arco do pai
##           na parede, curral com a potra, lenha, alvo de treino, varal. Só a abertura mostra.
##   Present (o jogo): ruína queimada — paredes pretas partidas, vigas caídas, cinza, a lareira de
##           pedra ainda em pé, curral quebrado, o túmulo do pai debaixo do carvalho.
## O alçapão do esconderijo fica no piso (a casa é erguida numa base de pedra, então dá um vão de
## ~0,55 m embaixo do assoalho): é ali que o menino se esconde e é dali que sai o baú do pai.
## Do outro lado do terreiro: a casinha e a cocheira de Tomé, o vizinho que guardou a égua.
##
## "Ninho do Dragão" — no alto do planalto frio ao norte, longe de tudo: chão queimado, pedras
## grandes em roda, ossadas e um ninho de galhos. O dragão dorme ali (build_scenes o coloca).
##
## Tudo em coordenadas locais do sítio; o sítio é girado para a porta da casa olhar morro abaixo.

const WP := preload("res://tools/world_places.gd")

## Casa do pai (centro, no sítio) e medidas.
const HOUSE := Vector3(0.0, 0.0, -4.0)
const HW := 7.0
const HD := 5.6
const HH := 2.7
## Altura do assoalho (base de pedra).
const FY := 0.55
## Alçapão (no piso, coordenadas da casa) e tamanho.
const HATCH := Vector3(-1.2, 0.0, -1.1)
const HATCH_SIZE := 0.95
## Lugares que a abertura e o jogo usam (no sítio).
const SPOTS := {
	"door_out": Vector3(0.0, 0.0, -0.2 + HD * 0.5 + 0.0),
	"yard": Vector3(0.0, 0.0, 6.0),
	"woodpile": Vector3(-6.5, 0.0, 2.5),
	"target": Vector3(9.0, 0.0, 9.0),
	"paddock": Vector3(-12.5, 0.0, -6.0),
	"grave": Vector3(7.5, 0.0, -10.0),
	"oak": Vector3(10.0, 0.0, -12.5),
	"tome_house": Vector3(23.0, 0.0, 12.0),
	"stable": Vector3(21.0, 0.0, -3.0),
	"start": Vector3(1.5, 0.0, 7.5),
	"ridge": Vector3(-6.0, 0.0, 30.0),
}

var wp: WP
var root: Node3D
## Transformação global do sítio (para quem monta o resto: jogador, égua, Tomé, abertura).
var xf: Transform3D
## Onde fica a égua na cocheira e onde Tomé fica (globais).
var stall_xf: Transform3D
var tome_xf: Transform3D


func _init(places: WP) -> void:
	wp = places
	if not wp.mats.has("char"):
		wp.mats["char"] = wp._plain(Color(0.07, 0.06, 0.055), 0.97)
		wp.mats["ash"] = wp._plain(Color(0.3, 0.29, 0.27), 0.99)
		wp.mats["target_red"] = wp._plain(Color(0.62, 0.14, 0.1), 0.9)
		wp.mats["moss"] = wp._plain(Color(0.2, 0.3, 0.12), 0.98)


func T(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


func box(b: WP.Batch, key: String, size: Vector3, t: Transform3D, collide := false) -> void:
	wp.box(b, key, size, t, collide)


func cyl(b: WP.Batch, key: String, top: float, bottom: float, h: float, t: Transform3D, segs := 12) -> void:
	wp.cyl(b, key, top, bottom, h, t, segs)


## Rumo (rad) morro abaixo a partir de (x, z): o lado com o chão mais baixo a ~120 m.
func _downhill_yaw(x: float, z: float) -> float:
	var best := 0.0
	var low := INF
	for k in 24:
		var a := k * TAU / 24.0
		var h := 0.0
		for r: float in [80.0, 140.0, 220.0]:
			h += wp.wg.height(x + sin(a) * r, z + cos(a) * r)
		if h < low:
			low = h
			best = a
	return best


# ================================================================ Sítio do Riacho

func build_homestead(parent: Node3D, i: int) -> Node3D:
	var pl: Array = wp.wg.places[i]
	root = Node3D.new()
	root.name = "SitioDoRiacho"
	root.position = Vector3(pl[2], wp.wg.place_h[i], pl[3])
	root.rotation.y = _downhill_yaw(pl[2], pl[3])
	root.add_to_group("map_labels", true)
	root.add_to_group("homestead", true)
	root.set_meta("label", pl[0])
	root.set_meta("map_kind", "home")
	parent.add_child(root)
	xf = root.transform
	var past := Node3D.new()
	past.name = "Past"
	past.visible = false
	root.add_child(past)
	var present := Node3D.new()
	present.name = "Present"
	root.add_child(present)
	_house_past(past)
	_house_present(present)
	_hatch(root)
	_yard_past(past)
	_yard_present(present)
	_tome(root)
	# carvalho velho (das duas épocas) ao lado do túmulo
	var oak := MeshInstance3D.new()
	oak.mesh = wp.wg._mesh_from("res://assets/models/nature/oak_a.glb", [wp.wg.materials["bark"], wp.wg.materials["leaves"]])
	oak.name = "Oak"
	oak.position = SPOTS["oak"]
	oak.scale = Vector3.ONE * 1.25
	oak.rotation.y = 0.7
	root.add_child(oak)
	var ob := StaticBody3D.new()
	ob.name = "OakBody"
	ob.position = SPOTS["oak"]
	root.add_child(ob)
	var ocs := CollisionShape3D.new()
	var ocap := CylinderShape3D.new()
	ocap.radius = 0.5
	ocap.height = 4.0
	ocs.shape = ocap
	ocs.position.y = 2.0
	ob.add_child(ocs)
	# marcas no mapa
	wp._map_rect(xf, T(HOUSE.x, 0, HOUSE.z), HW + 1.0, HD + 1.0, Color(0.25, 0.22, 0.2))
	wp._map_rect(xf, T(SPOTS["tome_house"].x, 0, SPOTS["tome_house"].z), 6.0, 5.0, Color(0.62, 0.5, 0.3))
	wp._map_rect(xf, T(SPOTS["stable"].x, 0, SPOTS["stable"].z), 8.0, 5.0, Color(0.6, 0.48, 0.3))
	# lugares nomeados (Marker3D) para a abertura e para o jogo
	var marks := Node3D.new()
	marks.name = "Spots"
	root.add_child(marks)
	for k: String in SPOTS:
		var m := Marker3D.new()
		m.name = k
		m.position = SPOTS[k]
		marks.add_child(m)
	var hm := Marker3D.new()
	hm.name = "hatch"
	hm.position = HOUSE + HATCH + Vector3(0, FY, 0)
	marks.add_child(hm)
	return root


## Paredes, piso e base de pedra (comuns às duas versões). hole: deixa o buraco do alçapão.
func _floor(b: WP.Batch, key: String) -> void:
	var hx := HW * 0.5
	var hz := HD * 0.5
	# base de pedra em volta (fecha o vão debaixo do assoalho)
	for sz: float in [-1.0, 1.0]:
		box(b, "stone", Vector3(HW + 0.3, FY, 0.35), T(HOUSE.x, FY * 0.5, HOUSE.z + sz * hz), true)
	for sx: float in [-1.0, 1.0]:
		box(b, "stone", Vector3(0.35, FY, HD), T(HOUSE.x + sx * hx, FY * 0.5, HOUSE.z), true)
	# assoalho com o buraco do alçapão
	var h0 := HATCH
	var s := HATCH_SIZE * 0.5
	var x0 := -hx + 0.15
	var x1 := hx - 0.15
	var z0 := -hz + 0.15
	var z1 := hz - 0.15
	var y := FY - 0.04
	var pieces := [[x0, h0.x - s, z0, z1], [h0.x + s, x1, z0, z1], [h0.x - s, h0.x + s, z0, h0.z - s],
		[h0.x - s, h0.x + s, h0.z + s, z1]]
	for p: Array in pieces:
		var cx := (float(p[0]) + float(p[1])) * 0.5
		var cz := (float(p[2]) + float(p[3])) * 0.5
		var size := Vector3(float(p[1]) - float(p[0]), 0.08, float(p[3]) - float(p[2]))
		box(b, key, size, T(HOUSE.x + cx, y, HOUSE.z + cz), true)
	# vigas por baixo (aparecem pelo alçapão)
	for k in 4:
		box(b, "wood_dark", Vector3(0.14, 0.18, HD - 0.4), T(HOUSE.x - hx + 0.9 + k * 1.75, FY - 0.17, HOUSE.z))
	# chão de terra do vão, um pouco escurecido
	box(b, "soil", Vector3(HW - 0.4, 0.04, HD - 0.4), T(HOUSE.x, 0.02, HOUSE.z))
	# degraus da porta
	box(b, "stone", Vector3(1.6, FY * 0.5, 0.5), T(HOUSE.x, FY * 0.25, HOUSE.z + hz + 0.4), true)
	box(b, "stone", Vector3(1.6, 0.04, 0.4), T(HOUSE.x, FY * 0.5, HOUSE.z + hz + 0.4))


func _house_past(parent: Node3D) -> void:
	var b := WP.Batch.new()
	var hx := HW * 0.5
	var hz := HD * 0.5
	var hc := HOUSE
	_floor(b, "planks")
	var y0 := FY
	var t := 0.22
	# paredes com porta (frente, +z) e janelas
	box(b, "plaster", Vector3(HW, HH, t), T(hc.x, y0 + HH * 0.5, hc.z - hz))
	for sx: float in [-1.0, 1.0]:
		# parede do lado com janela no meio
		box(b, "plaster", Vector3(t, HH, 1.9), T(hc.x + sx * hx, y0 + HH * 0.5, hc.z - hz + 0.95))
		box(b, "plaster", Vector3(t, HH, 1.9), T(hc.x + sx * hx, y0 + HH * 0.5, hc.z + hz - 0.95))
		box(b, "plaster", Vector3(t, 1.05, HD - 3.8), T(hc.x + sx * hx, y0 + 0.525, hc.z))
		box(b, "plaster", Vector3(t, 0.55, HD - 3.8), T(hc.x + sx * hx, y0 + HH - 0.275, hc.z))
		box(b, "wood", Vector3(0.3, 0.08, HD - 3.7), T(hc.x + sx * (hx + 0.05), y0 + 1.07, hc.z))
	var dw := 1.1
	var side := (HW - dw) * 0.5
	for sx: float in [-1.0, 1.0]:
		box(b, "plaster", Vector3(side - 1.1, HH, t), T(hc.x + sx * (hx - (side - 1.1) * 0.5), y0 + HH * 0.5, hc.z + hz))
		# janela da frente
		box(b, "plaster", Vector3(1.1, 0.95, t), T(hc.x + sx * (dw * 0.5 + 0.55), y0 + 0.475, hc.z + hz))
		box(b, "plaster", Vector3(1.1, 0.6, t), T(hc.x + sx * (dw * 0.5 + 0.55), y0 + HH - 0.3, hc.z + hz))
		for sh: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(0.48, 1.0, 0.05), T(hc.x + sx * (dw * 0.5 + 0.55) + sh * 0.85, y0 + 1.55, hc.z + hz + 0.14,
				sh * 0.35))
	box(b, "plaster", Vector3(dw, HH - 2.15, t), T(hc.x, y0 + 2.15 + (HH - 2.15) * 0.5, hc.z + hz))
	# enxaimel (vigas escuras)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(0.24, HH + 0.1, 0.24), T(hc.x + sx * hx, y0 + HH * 0.5, hc.z + sz * hz))
	for sz: float in [-1.0, 1.0]:
		box(b, "wood_dark", Vector3(HW + 0.1, 0.2, 0.26), T(hc.x, y0 + HH - 0.05, hc.z + sz * hz))
		box(b, "wood_dark", Vector3(HW + 0.1, 0.18, 0.26), T(hc.x, y0 + 0.08, hc.z + sz * hz))
	box(b, "wood", Vector3(1.4, 0.16, 0.3), T(hc.x, y0 + 2.22, hc.z + hz))
	# telhado de palha com beiral
	wp._roof(b, Vector3(HD + 1.0, 2.3, HW + 1.2), T(hc.x, y0 + HH + 1.1, hc.z, PI * 0.5), "thatch")
	box(b, "wood_dark", Vector3(HW, 0.14, HD), T(hc.x, y0 + HH + 0.04, hc.z))
	for k in 4:
		box(b, "wood_dark", Vector3(0.16, 0.18, HD - 0.3), T(hc.x - hx + 1.0 + k * 1.65, y0 + HH - 0.12, hc.z))
	# chaminé de pedra (lareira no fundo, à direita)
	box(b, "stone", Vector3(0.9, HH + 2.3, 0.8), T(hc.x + 2.3, y0 + (HH + 2.3) * 0.5, hc.z - hz + 0.25))
	wp._smoke(parent, PackedVector3Array([hc + Vector3(2.3, y0 + HH + 2.4, -hz + 0.25)]))
	wp.flush(b, parent, "PastShell", 500.0)
	# ---- dentro
	var ib := WP.Batch.new()
	var lx := hc.x + 2.3
	var lz := hc.z - hz + 0.55
	box(ib, "stone", Vector3(1.6, 1.3, 0.6), T(lx, y0 + 0.65, lz - 0.1))
	box(ib, "char", Vector3(0.9, 0.62, 0.3), T(lx, y0 + 0.32, lz + 0.12))
	for k in 3:
		cyl(ib, "wood", 0.07, 0.07, 0.6, Transform3D(Basis(Vector3.BACK, PI * 0.5).rotated(Vector3.UP, 0.4 * (k - 1)),
			Vector3(lx, y0 + 0.1 + k * 0.03, lz + 0.18)), 6)
	box(ib, "lamp_glow", Vector3(0.6, 0.08, 0.2), T(lx, y0 + 0.12, lz + 0.2))
	box(ib, "wood_dark", Vector3(1.8, 0.08, 0.28), T(lx, y0 + 1.35, lz - 0.05))
	cyl(ib, "metal", 0.2, 0.17, 0.25, T(lx - 0.1, y0 + 0.32, lz + 0.22), 10)
	cyl(ib, "clay", 0.08, 0.06, 0.18, T(lx - 0.5, y0 + 1.48, lz - 0.05), 8)
	cyl(ib, "copper", 0.07, 0.07, 0.12, T(lx + 0.45, y0 + 1.45, lz - 0.05), 8)
	# mesa e dois banquinhos
	var tp := hc + Vector3(0.7, y0, 0.7)
	box(ib, "wood", Vector3(1.4, 0.07, 0.85), T(tp.x, tp.y + 0.76, tp.z))
	for sx: float in [-0.6, 0.6]:
		for sz: float in [-0.34, 0.34]:
			box(ib, "wood_dark", Vector3(0.07, 0.74, 0.07), T(tp.x + sx, tp.y + 0.37, tp.z + sz))
	for sx: float in [-1.0, 1.0]:
		cyl(ib, "wood", 0.19, 0.19, 0.06, T(tp.x + sx * 0.95, tp.y + 0.46, tp.z), 10)
		for k in 3:
			cyl(ib, "wood_dark", 0.025, 0.03, 0.45, T(tp.x + sx * 0.95 + cos(k * 2.1) * 0.12, tp.y + 0.22, tp.z + sin(k * 2.1) * 0.12), 5)
	box(ib, "bread", Vector3(0.24, 0.1, 0.14), T(tp.x - 0.2, tp.y + 0.84, tp.z))
	cyl(ib, "clay", 0.12, 0.09, 0.08, T(tp.x + 0.25, tp.y + 0.84, tp.z + 0.1), 10)
	cyl(ib, "food_stew", 0.1, 0.1, 0.01, T(tp.x + 0.25, tp.y + 0.88, tp.z + 0.1), 10)
	wp._candle(parent, tp + Vector3(0.0, 0.8, -0.25), true)
	# cama do pai (fundo, esquerda) e esteira do menino ao lado do alçapão
	wp._bed_visual(ib, T(hc.x - hx + 0.65, y0, hc.z - 0.6, PI * 0.5), 1)
	box(ib, "straw", Vector3(0.7, 0.12, 1.5), T(hc.x - 0.1, y0 + 0.06, hc.z - 1.6))
	box(ib, "blanket_blue", Vector3(0.66, 0.05, 1.0), T(hc.x - 0.1, y0 + 0.14, hc.z - 1.4))
	# arco do pai na parede do fundo, aljava pendurada
	for k in 8:
		var a := (k / 7.0 - 0.5) * 1.1
		box(ib, "wood_dark", Vector3(0.045, 0.2, 0.04), T(hc.x - 0.4 + sin(a) * 0.68, y0 + 1.75 + cos(a) * 0.1 - 0.05,
			hc.z - hz + 0.16).rotated_local(Vector3.FORWARD, a))
	box(ib, "linen", Vector3(0.012, 1.3, 0.012), T(hc.x - 0.4, y0 + 1.72, hc.z - hz + 0.2))
	box(ib, "wood_dark", Vector3(0.16, 0.6, 0.12), T(hc.x + 0.45, y0 + 1.55, hc.z - hz + 0.2, 0.2))
	for k in 4:
		box(ib, "cream", Vector3(0.02, 0.14, 0.02), T(hc.x + 0.41 + k * 0.03, y0 + 1.9, hc.z - hz + 0.2))
	# prateleira, potes, ervas penduradas, tapete, vassoura, baú de roupa
	box(ib, "wood_dark", Vector3(0.3, 0.05, 1.5), T(hc.x + hx - 0.3, y0 + 1.5, hc.z + 0.9))
	for k in 4:
		cyl(ib, ["clay", "copper", "linen", "clay"][k], 0.07, 0.08, 0.16, T(hc.x + hx - 0.3, y0 + 1.6, hc.z + 0.35 + k * 0.35), 8)
	for k in 5:
		box(ib, "vines", Vector3(0.1, 0.32, 0.05), T(hc.x + 1.0 + k * 0.35, y0 + HH - 0.5, hc.z - hz + 0.22))
	box(ib, "rug_green", Vector3(1.9, 0.012, 1.3), T(tp.x, y0 + 0.01, tp.z))
	box(ib, "wood", Vector3(0.04, 1.3, 0.04), Transform3D(Basis(Vector3.BACK, 0.18), Vector3(hc.x + 1.1, y0 + 0.65, hc.z + hz - 0.25)))
	box(ib, "straw", Vector3(0.22, 0.12, 0.1), T(hc.x + 0.98, y0 + 0.08, hc.z + hz - 0.25))
	wp._chest_decor(ib, T(hc.x - hx + 0.5, y0, hc.z + 1.6, PI * 0.5))
	wp.flush(ib, parent, "PastInside", 60.0)
	var fl := OmniLight3D.new()
	fl.name = "HearthLight"
	fl.light_color = Color(1.0, 0.55, 0.25)
	fl.light_energy = 1.6
	fl.omni_range = 7.0
	fl.shadow_enabled = true
	fl.position = Vector3(lx, y0 + 0.7, lz + 0.7)
	parent.add_child(fl)
	var hearth := Marker3D.new()
	hearth.name = "HearthFire"
	hearth.position = Vector3(lx, y0 + 0.15, lz + 0.18)
	parent.add_child(hearth)
	# porta de verdade (a abertura abre e arromba): dobradiça na esquerda
	var door := Node3D.new()
	door.name = "Door"
	door.position = Vector3(hc.x - dw * 0.5, y0, hc.z + hz)
	parent.add_child(door)
	var db := WP.Batch.new()
	box(db, "wood_dark", Vector3(dw - 0.04, 2.1, 0.07), T(dw * 0.5, 1.05, 0))
	for k in 3:
		box(db, "wood", Vector3(dw - 0.1, 0.08, 0.08), T(dw * 0.5, 0.35 + k * 0.7, 0.04))
	box(db, "metal", Vector3(0.06, 0.06, 0.1), T(dw - 0.15, 1.05, 0.08))
	wp.flush(db, door, "Mesh", 200.0)


func _house_present(parent: Node3D) -> void:
	var b := WP.Batch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1717
	var hx := HW * 0.5
	var hz := HD * 0.5
	var hc := HOUSE
	_floor(b, "char")
	var y0 := FY
	# paredes queimadas e partidas: pedaços de altura variada, preto de carvão
	for side in 4:
		var along_x := side % 2 == 0
		var length := HW if along_x else HD
		var off := hz if along_x else hx
		var sgn := -1.0 if side < 2 else 1.0
		var x := -length * 0.5
		while x < length * 0.5 - 0.05:
			var seg := minf(rng.randf_range(0.7, 1.8), length * 0.5 - x)
			var door_gap := side == 2 and absf(x + seg * 0.5) < 0.7
			if not door_gap and rng.randf() > 0.15:
				var h := rng.randf_range(0.35, 2.2)
				var p := Vector3(x + seg * 0.5, y0 + h * 0.5, sgn * off) if along_x else Vector3(sgn * off, y0 + h * 0.5, x + seg * 0.5)
				var size := Vector3(seg, h, 0.22) if along_x else Vector3(0.22, h, seg)
				box(b, "char" if rng.randf() < 0.65 else "plaster", size, T(hc.x + p.x, p.y, hc.z + p.z), true)
			x += seg
	# esteios que ficaram em pé (dois cantos)
	box(b, "char", Vector3(0.24, 2.6, 0.24), T(hc.x - hx, y0 + 1.3, hc.z - hz), true)
	box(b, "char", Vector3(0.24, 1.9, 0.24), T(hc.x + hx, y0 + 0.95, hc.z + hz), true)
	# vigas do telhado caídas (inclinadas, uma ponta no chão)
	for k in 5:
		var p := Vector3(rng.randf_range(-hx + 0.8, hx - 0.8), 0.0, rng.randf_range(-hz + 0.6, hz - 0.6))
		if p.distance_to(HATCH) < 1.0:
			p.x += 1.6
		var tilt := rng.randf_range(0.15, 0.55)
		var beam := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, tilt),
			hc + p + Vector3(0, y0 + 0.4 + tilt * 0.9, 0))
		box(b, "char", Vector3(0.18, 0.2, rng.randf_range(2.2, 3.6)), beam)
	# lareira de pedra ainda em pé, chaminé partida
	box(b, "stone", Vector3(1.6, 1.3, 0.6), T(hc.x + 2.3, y0 + 0.65, hc.z - hz + 0.45), true)
	box(b, "stone", Vector3(0.9, 2.2, 0.8), T(hc.x + 2.3, y0 + 1.3 + 1.1, hc.z - hz + 0.25), true)
	box(b, "char", Vector3(0.9, 0.5, 0.3), T(hc.x + 2.3, y0 + 0.25, hc.z - hz + 0.7))
	# mesa tombada, cama queimada, cacos
	box(b, "char", Vector3(1.4, 0.07, 0.85), Transform3D(Basis(Vector3.FORWARD, 1.2), hc + Vector3(0.9, y0 + 0.45, 0.9)))
	box(b, "char", Vector3(2.05, 0.25, 1.05), T(hc.x - hx + 0.65, y0 + 0.12, hc.z - 0.6, PI * 0.5 + 0.1))
	for k in 14:
		var p := Vector3(rng.randf_range(-hx, hx), 0.0, rng.randf_range(-hz, hz)) * 0.85
		if p.distance_to(HATCH) < 0.8:
			continue
		box(b, "ash" if k % 3 else "char", Vector3(rng.randf_range(0.3, 0.9), rng.randf_range(0.05, 0.18), rng.randf_range(0.3, 0.8)),
			T(hc.x + p.x, y0 + 0.04, hc.z + p.z, rng.randf() * TAU))
	# mato que cresceu nas frestas e encostado nas paredes
	for k in 18:
		var a := rng.randf() * TAU
		var p := hc + Vector3(cos(a) * (hx + rng.randf_range(-0.3, 0.6)), 0, sin(a) * (hz + rng.randf_range(-0.3, 0.6)))
		box(b, "vines" if k % 2 else "moss", Vector3(rng.randf_range(0.3, 0.7), rng.randf_range(0.25, 0.9), 0.12),
			T(p.x, rng.randf_range(0.1, 0.4), p.z, rng.randf() * TAU))
	wp.flush(b, parent, "Ruin", 500.0)
	# entulho em cima do alçapão (a abertura tira; no jogo, sem ele)
	var deb := Node3D.new()
	deb.name = "HatchDebris"
	deb.position = hc + HATCH + Vector3(0, y0, 0)
	parent.add_child(deb)
	var db := WP.Batch.new()
	box(db, "char", Vector3(1.3, 0.1, 0.22), T(0.05, 0.06, 0.1, 0.4))
	box(db, "char", Vector3(1.1, 0.09, 0.2), T(-0.1, 0.14, -0.2, -0.6))
	box(db, "ash", Vector3(0.9, 0.05, 0.8), T(0, 0.025, 0))
	wp.flush(db, deb, "Mesh", 120.0)


## Alçapão: tampa articulada (gira em X) e, no vão, o baú do pai (tampa articulada também).
func _hatch(parent: Node3D) -> void:
	var at := HOUSE + HATCH + Vector3(0, FY, 0)
	var s := HATCH_SIZE
	var h := Node3D.new()
	h.name = "Hatch"
	h.position = at
	parent.add_child(h)
	var lid := Node3D.new()
	lid.name = "Lid"
	lid.position = Vector3(0, 0, -s * 0.5)    # dobradiça no lado de trás
	h.add_child(lid)
	var lb := WP.Batch.new()
	for k in 5:
		box(lb, "planks", Vector3(s / 5.0 - 0.035, 0.05, s - 0.02), T(-s * 0.5 + (k + 0.5) * s / 5.0, -0.03, s * 0.5))
	for z: float in [0.18, s - 0.18]:
		box(lb, "wood_dark", Vector3(s - 0.05, 0.04, 0.09), T(0, -0.065, z))
	cyl(lb, "metal", 0.05, 0.05, 0.02, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, -0.01, s - 0.12)), 10)
	wp.flush(lb, lid, "Mesh", 80.0)
	# paredes do buraco e o fundo (escuro)
	var pb := WP.Batch.new()
	for sz: float in [-1.0, 1.0]:
		box(pb, "wood_dark", Vector3(s, FY - 0.08, 0.05), T(0, -(FY - 0.08) * 0.5 - 0.08, sz * s * 0.5))
	box(pb, "soil", Vector3(s + 0.4, 0.04, s + 0.4), T(0, -FY + 0.03, 0))
	wp.flush(pb, h, "Pit", 60.0)
	# baú do pai, no fundo
	var chest := Node3D.new()
	chest.name = "FatherChest"
	chest.position = Vector3(0, -FY + 0.05, 0.02)
	h.add_child(chest)
	var cb := WP.Batch.new()
	box(cb, "wood_dark", Vector3(0.72, 0.32, 0.44), T(0, 0.16, 0))
	box(cb, "metal", Vector3(0.74, 0.04, 0.46), T(0, 0.05, 0))
	box(cb, "metal", Vector3(0.74, 0.04, 0.46), T(0, 0.27, 0))
	box(cb, "linen", Vector3(0.62, 0.02, 0.36), T(0, 0.33, 0))
	wp.flush(cb, chest, "Box", 60.0)
	var clid := Node3D.new()
	clid.name = "Lid"
	clid.position = Vector3(0, 0.32, -0.22)
	chest.add_child(clid)
	var clb := WP.Batch.new()
	box(clb, "wood_dark", Vector3(0.72, 0.1, 0.44), T(0, 0.05, 0.22))
	box(clb, "metal", Vector3(0.1, 0.08, 0.04), T(0, 0.02, 0.45))
	wp.flush(clb, clid, "Mesh", 60.0)
	# luzinha fraca dentro do baú (só acesa na cena do baú)
	var gl := OmniLight3D.new()
	gl.name = "Glow"
	gl.light_color = Color(1.0, 0.82, 0.55)
	gl.light_energy = 0.0
	gl.omni_range = 1.4
	gl.position = Vector3(0, 0.5, 0)
	chest.add_child(gl)
	# interação no jogo: alçapão/baú (pega o que o pai deixou se ainda não pegou)
	var it := StaticBody3D.new()
	it.name = "Interact"
	it.collision_layer = 4
	it.collision_mask = 0
	it.set_script(load("res://scripts/story/father_cache.gd"))
	h.add_child(it)
	var ics := CollisionShape3D.new()
	var ibs := BoxShape3D.new()
	ibs.size = Vector3(s, 0.5, s)
	ics.shape = ibs
	ics.position.y = 0.05
	it.add_child(ics)


func _yard_past(parent: Node3D) -> void:
	var b := WP.Batch.new()
	# lenha e cepo de rachar
	var wpx := T(SPOTS["woodpile"].x, 0, SPOTS["woodpile"].z, 0.3)
	wp.woodpile(b, wpx)
	cyl(b, "wood", 0.32, 0.36, 0.55, wpx * T(1.6, 0.27, 1.2), 10)
	box(b, "wood", Vector3(0.45, 0.14, 0.14), wpx * T(1.9, 0.07, 1.9, 0.6))
	# alvo de treino: fardo de palha + disco com anéis
	var tg := T(SPOTS["target"].x, 0, SPOTS["target"].z, -2.4)
	box(b, "straw", Vector3(1.3, 0.9, 0.7), tg * T(0, 0.45, 0))
	cyl(b, "cream", 0.5, 0.5, 0.05, tg * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1.3, 0.05)), 18)
	cyl(b, "target_red", 0.33, 0.33, 0.055, tg * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1.3, 0.06)), 16)
	cyl(b, "cream", 0.18, 0.18, 0.06, tg * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1.3, 0.07)), 14)
	cyl(b, "target_red", 0.07, 0.07, 0.065, tg * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1.3, 0.08)), 10)
	box(b, "wood_dark", Vector3(0.08, 1.8, 0.08), tg * T(-0.45, 0.9, -0.1))
	box(b, "wood_dark", Vector3(0.08, 1.8, 0.08), tg * T(0.45, 0.9, -0.1))
	# curral da potra e o telheiro
	var pc: Vector3 = SPOTS["paddock"]
	var cs := [pc + Vector3(-3.5, 0, -3), pc + Vector3(3.5, 0, -3), pc + Vector3(3.5, 0, 3), pc + Vector3(-3.5, 0, 3)]
	for k in 4:
		if k == 2:
			wp.fence(b, cs[2], cs[2].lerp(cs[3], 0.35))
			wp.fence(b, cs[2].lerp(cs[3], 0.6), cs[3])
		else:
			wp.fence(b, cs[k], cs[(k + 1) % 4])
	for sx: float in [-1.0, 1.0]:
		box(b, "wood_dark", Vector3(0.16, 2.2, 0.16), T(pc.x + sx * 2.0, 1.1, pc.z - 2.4))
		box(b, "wood_dark", Vector3(0.16, 1.6, 0.16), T(pc.x + sx * 2.0, 0.8, pc.z - 0.6))
	box(b, "thatch", Vector3(4.6, 0.12, 2.4), Transform3D(Basis(Vector3.RIGHT, -0.26), Vector3(pc.x, 1.95, pc.z - 1.5)))
	box(b, "planks", Vector3(4.2, 1.6, 0.1), T(pc.x, 0.8, pc.z - 2.55))
	wp.haystack(b, T(pc.x + 2.4, 0, pc.z + 1.8))
	box(b, "wood", Vector3(1.2, 0.35, 0.45), T(pc.x - 1.8, 0.2, pc.z - 2.1))
	box(b, "water", Vector3(1.1, 0.02, 0.38), T(pc.x - 1.8, 0.37, pc.z - 2.1))
	# varal com roupa
	var lw := Vector3(-3.5, 0, 8.0)
	for sx: float in [-2.0, 2.0]:
		box(b, "wood_dark", Vector3(0.09, 1.9, 0.09), T(lw.x + sx, 0.95, lw.z))
	box(b, "linen", Vector3(4.0, 0.015, 0.015), T(lw.x, 1.8, lw.z))
	for k in 3:
		box(b, ["laundry_a", "linen", "blanket_red"][k], Vector3(0.6, 0.7, 0.02), T(lw.x - 1.2 + k * 1.1, 1.42, lw.z))
	wp.flush(b, parent, "PastYard", 400.0)


func _yard_present(parent: Node3D) -> void:
	var b := WP.Batch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# lenha podre espalhada, cepo rachado
	var wpx := T(SPOTS["woodpile"].x, 0, SPOTS["woodpile"].z, 0.3)
	for k in 6:
		cyl(b, "char" if k % 2 else "wood_dark", 0.15, 0.15, 1.3, wpx * Transform3D(Basis(Vector3.BACK, PI * 0.5).rotated(Vector3.UP,
			rng.randf() * TAU), Vector3(rng.randf_range(-1.5, 0.5), 0.15, rng.randf_range(-1, 1))), 7)
	cyl(b, "wood_dark", 0.32, 0.36, 0.5, wpx * T(1.6, 0.25, 1.2), 10)
	# alvo caído
	var tg := T(SPOTS["target"].x, 0, SPOTS["target"].z, -2.4)
	box(b, "moss", Vector3(1.2, 0.5, 0.7), tg * T(0, 0.25, 0))
	box(b, "wood_dark", Vector3(0.08, 1.8, 0.08), tg * Transform3D(Basis(Vector3.FORWARD, 1.4), Vector3(0.4, 0.1, -0.4)))
	# curral quebrado
	var pc: Vector3 = SPOTS["paddock"]
	wp.fence(b, pc + Vector3(-3.5, 0, -3), pc + Vector3(0.5, 0, -3))
	wp.fence(b, pc + Vector3(3.5, 0, 1), pc + Vector3(3.5, 0, 3))
	for k in 4:
		box(b, "wood_dark", Vector3(0.1, 0.12, rng.randf_range(1.2, 2.2)), T(pc.x + rng.randf_range(-3, 3), 0.06, pc.z + rng.randf_range(-3, 3),
			rng.randf() * TAU))
	box(b, "char", Vector3(0.16, 1.4, 0.16), T(pc.x - 2.0, 0.7, pc.z - 2.4))
	# túmulo do pai: monte de terra, pedras em volta, cruz de madeira amarrada
	var g: Vector3 = SPOTS["grave"]
	var gx := T(g.x, 0, g.z, 0.25)
	box(b, "soil", Vector3(0.95, 0.28, 2.0), gx * T(0, 0.1, 0))
	box(b, "moss", Vector3(0.8, 0.06, 1.7), gx * T(0, 0.26, 0))
	for k in 12:
		var a := k * TAU / 12.0
		box(b, "stone", Vector3(0.28, 0.2, 0.22), gx * T(cos(a) * 0.62, 0.1, sin(a) * 1.15, a))
	box(b, "wood_dark", Vector3(0.1, 1.3, 0.08), gx * T(0, 0.65, -1.15))
	box(b, "wood_dark", Vector3(0.62, 0.09, 0.07), gx * T(0, 1.0, -1.15))
	box(b, "linen", Vector3(0.12, 0.12, 0.1), gx * T(0, 1.0, -1.15))
	wp.flush(b, parent, "PresentYard", 400.0)
	var gm := Marker3D.new()
	gm.name = "GraveFront"
	gm.position = g + Basis(Vector3.UP, 0.25) * Vector3(0, 0, 1.6)
	parent.add_child(gm)


## Casa e cocheira de Tomé (o vizinho).
func _tome(parent: Node3D) -> void:
	var b := WP.Batch.new()
	var tx := T(SPOTS["tome_house"].x, 0, SPOTS["tome_house"].z, -PI * 0.5)
	wp.house(b, xf, tx, 5.4, 4.4, 1, "thatch", true, "timber")
	if not wp._chimneys.is_empty():
		wp._smoke(parent, PackedVector3Array([wp._chimneys[wp._chimneys.size() - 1]]))
	wp.woodpile(b, tx * T(-3.6, 0, 1.0, PI * 0.5))
	# cocheira aberta na frente
	var sx := T(SPOTS["stable"].x, 0, SPOTS["stable"].z, -PI * 0.5)
	var w := 7.0
	var d := 4.4
	for x: float in [-1.0, 0.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(0.22, 2.8, 0.22), sx * T(x * w * 0.5, 1.4, z * d * 0.5))
	box(b, "planks", Vector3(w + 0.3, 2.5, 0.15), sx * T(0, 1.25, -d * 0.5), true)
	for z: float in [-1.0, 1.0]:
		box(b, "planks", Vector3(0.12, 2.0, d), sx * T(z * w * 0.5, 1.0, 0), true)
	box(b, "planks", Vector3(0.1, 1.3, d - 0.8), sx * T(0, 0.65, -0.3))
	wp._roof(b, Vector3(d + 1.2, 1.3, w + 1.0), sx * T(0, 3.45, 0, PI * 0.5), "thatch")
	box(b, "wood", Vector3(2.4, 0.42, 0.55), sx * T(-1.6, 0.32, -d * 0.5 + 0.45), true)
	box(b, "water", Vector3(2.2, 0.02, 0.42), sx * T(-1.6, 0.5, -d * 0.5 + 0.45))
	for k in 4:
		box(b, "thatch", Vector3(1.0, 0.5, 0.7), sx * T(2.4, 0.26 + (k / 2) * 0.5, -d * 0.5 + 0.5 + (k % 2) * 0.75), true)
	box(b, "straw", Vector3(w - 0.4, 0.05, d - 0.4), sx * T(0, 0.025, 0))
	# sela e arreio pendurados no cavalete (somem quando Tomé entrega)
	wp.flush(b, parent, "TomePlace", 500.0)
	var rack := Node3D.new()
	rack.name = "SaddleRack"
	rack.transform = sx * T(1.4, 0, 3.4, 0.3)
	parent.add_child(rack)
	var rb := WP.Batch.new()
	box(rb, "wood_dark", Vector3(0.9, 0.08, 0.08), T(0, 1.0, 0))
	for x: float in [-0.4, 0.4]:
		box(rb, "wood_dark", Vector3(0.07, 1.0, 0.07), T(x, 0.5, 0))
	wp.flush(rb, rack, "Rack", 120.0)
	var saddle := Node3D.new()
	saddle.name = "Saddle"
	rack.add_child(saddle)
	var sb := WP.Batch.new()
	box(sb, "clay", Vector3(0.7, 0.16, 0.5), T(0, 1.12, 0))
	box(sb, "rug_red", Vector3(0.8, 0.04, 0.62), T(0, 1.05, 0))
	box(sb, "metal", Vector3(0.05, 0.25, 0.05), T(0.3, 0.9, 0.28))
	wp.flush(sb, saddle, "Mesh", 120.0)
	var m := Marker3D.new()
	m.name = "StallSpot"
	m.transform = sx * T(-1.75, 0, 0.3, PI)
	parent.add_child(m)
	var tm := Marker3D.new()
	tm.name = "TomeSpot"
	tm.transform = sx * T(-0.2, 0, d * 0.5 + 1.3, PI)
	parent.add_child(tm)
	stall_xf = xf * m.transform
	tome_xf = xf * tm.transform


# ================================================================ Ninho do Dragão

func build_lair(parent: Node3D, i: int) -> Node3D:
	var pl: Array = wp.wg.places[i]
	var lr := Node3D.new()
	lr.name = "NinhoDoDragao"
	lr.position = Vector3(pl[2], wp.wg.place_h[i], pl[3])
	lr.add_to_group("map_labels", true)
	lr.add_to_group("dragon_lair", true)
	lr.set_meta("label", pl[0])
	lr.set_meta("map_kind", "ruin")
	parent.add_child(lr)
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var b := WP.Batch.new()
	# chão queimado (manchas) e o ninho de galhos no meio
	for k in 9:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 11.0)
		box(b, "char" if k % 2 else "ash", Vector3(rng.randf_range(3, 7), 0.03, rng.randf_range(3, 7)), T(cos(a) * r, 0.015, sin(a) * r, rng.randf() * TAU))
	for k in 40:
		var a := k * TAU / 40.0 + rng.randf() * 0.2
		var r := rng.randf_range(5.0, 6.6)
		cyl(b, "wood_dark" if k % 3 else "char", 0.08, 0.1, rng.randf_range(2.0, 3.4),
			Transform3D(Basis(Vector3.UP, a + PI * 0.5) * Basis(Vector3.BACK, PI * 0.5 - rng.randf_range(0.1, 0.5)), Vector3(cos(a) * r, 0.4, sin(a) * r)), 5)
	# ossadas (o que ele comeu): costelas grandes e crânios de boi/cavalo
	for k in 5:
		var a := rng.randf() * TAU
		var r := rng.randf_range(8.0, 16.0)
		var bx := T(cos(a) * r, 0, sin(a) * r, rng.randf() * TAU)
		for j in 5:
			cyl(b, "bone", 0.05, 0.07, 1.4, bx * Transform3D(Basis(Vector3.FORWARD, 0.9 - j * 0.05), Vector3(-0.6 + j * 0.3, 0.4, 0)), 6)
		box(b, "bone", Vector3(0.3, 0.25, 0.55), bx * T(0.9, 0.12, 0.4))
	wp.flush(b, lr, "Lair", 600.0)
	# pedras grandes em roda
	for k in 9:
		var a := k * TAU / 9.0 + rng.randf() * 0.3
		var r := rng.randf_range(20.0, 27.0)
		var rock := (load("res://assets/models/nature/rock_%s.glb" % ("a" if k % 2 else "b")) as PackedScene).instantiate() as Node3D
		rock.name = "Rock%d" % k
		rock.position = Vector3(cos(a) * r, -0.4, sin(a) * r)
		rock.rotation.y = rng.randf() * TAU
		rock.scale = Vector3.ONE * rng.randf_range(2.2, 3.6)
		lr.add_child(rock)
	var spot := Marker3D.new()
	spot.name = "DragonSpot"
	lr.add_child(spot)
	wp.note(lr, Vector3(10.0, 0.0, 4.0), 0.4, "lair")
	return lr
