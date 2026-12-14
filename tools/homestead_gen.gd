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
	"garage": Vector3(-12.5, 0.0, -5.0),
	"bench": Vector3(5.6, 0.0, 2.4),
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
	# paredes da casa do rancho são sólidas (antes dava para atravessar e a câmera não via o cômodo)
	wp.box(b, key, size, t, collide or (key == "plaster" and size.y >= 0.5))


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
	# v1.0 (pesca): o rancho do pescador — a casa inteira (a antiga "Past"), garagem com telheiro
	# para a caminhonete, bancada de equipamento. "Present" continua existindo (o baú de testes).
	var past := Node3D.new()
	past.name = "House"
	root.add_child(past)
	var present := Node3D.new()
	present.name = "Present"
	root.add_child(present)
	_house_past(past)
	_yard_past(past)
	_garage(root)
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
	wp._map_rect(xf, T(SPOTS["garage"].x, 0, SPOTS["garage"].z), 4.0, 6.5, Color(0.5, 0.45, 0.4))
	# lugares nomeados (Marker3D) para a abertura e para o jogo
	var marks := Node3D.new()
	marks.name = "Spots"
	root.add_child(marks)
	for k: String in SPOTS:
		var m := Marker3D.new()
		m.name = k
		m.position = SPOTS[k]
		marks.add_child(m)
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
	# cama (fundo, esquerda)
	wp._bed_visual(ib, T(hc.x - hx + 0.65, y0, hc.z - 0.6, PI * 0.5), 1)
	# varas de pesca antigas na parede do fundo (decoração) e um puçá pendurado
	for k in 3:
		box(ib, "wood_dark", Vector3(0.025, 0.025, 2.4), T(hc.x - 0.4, y0 + 1.45 + k * 0.22, hc.z - hz + 0.16).rotated_local(Vector3.UP, PI * 0.5))
	cyl(ib, "metal", 0.28, 0.28, 0.02, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(hc.x + 1.4, y0 + 1.6, hc.z - hz + 0.18)), 14)
	box(ib, "linen", Vector3(0.5, 0.45, 0.02), T(hc.x + 1.4, y0 + 1.35, hc.z - hz + 0.2))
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
	door.rotation.y = deg_to_rad(100.0)   # porta aberta (casa do jogador)
	parent.add_child(door)
	var db := WP.Batch.new()
	box(db, "wood_dark", Vector3(dw - 0.04, 2.1, 0.07), T(dw * 0.5, 1.05, 0))
	for k in 3:
		box(db, "wood", Vector3(dw - 0.1, 0.08, 0.08), T(dw * 0.5, 0.35 + k * 0.7, 0.04))
	box(db, "metal", Vector3(0.06, 0.06, 0.1), T(dw - 0.15, 1.05, 0.08))
	wp.flush(db, door, "Mesh", 200.0)


func _yard_past(parent: Node3D) -> void:
	var b := WP.Batch.new()
	# lenha e cepo de rachar
	var wpx := T(SPOTS["woodpile"].x, 0, SPOTS["woodpile"].z, 0.3)
	wp.woodpile(b, wpx)
	cyl(b, "wood", 0.32, 0.36, 0.55, wpx * T(1.6, 0.27, 1.2), 10)
	box(b, "wood", Vector3(0.45, 0.14, 0.14), wpx * T(1.9, 0.07, 1.9, 0.6))
	# varal com roupa
	var lw := Vector3(-3.5, 0, 8.0)
	for sx: float in [-2.0, 2.0]:
		box(b, "wood_dark", Vector3(0.09, 1.9, 0.09), T(lw.x + sx, 0.95, lw.z))
	box(b, "linen", Vector3(4.0, 0.015, 0.015), T(lw.x, 1.8, lw.z))
	for k in 3:
		box(b, ["laundry_a", "linen", "blanket_red"][k], Vector3(0.6, 0.7, 0.02), T(lw.x - 1.2 + k * 1.1, 1.42, lw.z))
	wp.flush(b, parent, "Yard", 400.0)


# ================================================================ Ninho do Dragão

## Garagem: telheiro aberto (4 postes, telhado de telha) onde a caminhonete fica, e a bancada do
## pescador do lado de fora da casa (caixas, baldes, varas encostadas).
func _garage(parent: Node3D) -> void:
	var b := WP.Batch.new()
	var g: Vector3 = SPOTS["garage"]
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(0.18, 2.9, 0.18), T(g.x + sx * 1.9, 1.45, g.z + sz * 3.1), true)
	box(b, "roof", Vector3(4.6, 0.1, 7.2), Transform3D(Basis(Vector3.FORWARD, 0.12), Vector3(g.x, 3.0, g.z)))
	box(b, "planks", Vector3(0.08, 1.2, 6.2), T(g.x - 1.95, 2.25, g.z))
	box(b, "dirt", Vector3(3.8, 0.04, 6.6), T(g.x, 0.02, g.z))
	# bancada do pescador
	var bn := T(SPOTS["bench"].x, 0, SPOTS["bench"].z, PI * 0.5)
	box(b, "wood", Vector3(1.8, 0.08, 0.7), bn * T(0, 0.86, 0), true)
	for sx: float in [-0.8, 0.8]:
		for sz: float in [-0.28, 0.28]:
			box(b, "wood_dark", Vector3(0.07, 0.86, 0.07), bn * T(sx, 0.43, sz))
	box(b, "metal", Vector3(0.45, 0.2, 0.3), bn * T(-0.5, 1.0, 0))
	cyl(b, "metal", 0.16, 0.13, 0.32, bn * T(1.2, 0.16, 0.3), 10)
	for k in 3:
		box(b, "wood_dark", Vector3(0.025, 2.2, 0.025), bn * Transform3D(Basis(Vector3.RIGHT, -0.22), Vector3(-0.2 + k * 0.18, 1.1, -0.42)))
	wp.flush(b, parent, "Garage", 400.0)
