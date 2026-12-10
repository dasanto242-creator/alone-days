extends RefCounted
## Gera os lugares do mapa a partir de wg.places: vilas (casas enxaimel, praça, poço,
## bancas de feira com vendedores, moinho, campos), a cidade murada de Valdoria (muralhas,
## torres, portões, igreja, castelo), ruínas, estradas com pontes, baús de saque e as cavernas
## (boca na encosta + interior escavado bem abaixo do mapa, com luzes, cristais e baú no fundo).
## Tudo que é parado vira poucas malhas juntas por material (poucas chamadas de desenho).

const WorldGen := preload("res://tools/world_gen.gd")
const HomesteadGen := preload("res://tools/homestead_gen.gd")
const SETTLEMENT := "res://scripts/world/settlement.gd"
const SHOP := "res://scripts/world/shop.gd"
const CHEST := "res://scripts/world/loot_chest.gd"
const CAVE_DOOR := "res://scripts/world/cave_door.gd"
const BANDIT_CAMP := "res://scripts/ai/bandit_camp.gd"
const PICKUP_SCENE := "res://scenes/world/item_pickup.tscn"
## Interiores das cavernas: fora do mapa (ninguém anda por cima) e bem abaixo.
const CAVE_ORIGIN := Vector3(1500.0, -220.0, 1500.0)
const STALL_COLORS := {"food": Color(0.72, 0.2, 0.15), "clothes": Color(0.22, 0.34, 0.62), "weapons": Color(0.3, 0.3, 0.32),
	"hunter": Color(0.24, 0.36, 0.2)}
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
## Lugares da história (homestead_gen.gd): o sítio do herói e o ninho do dragão.
var homestead: HomesteadGen
var lair: Node3D
var lair_pos := Vector3.INF


class Batch:
	var tools := {}
	var cols: Array = []   # [tamanho, Transform3D]
	## > 0: separa a geometria em quadras deste tamanho (m), uma malha por quadra — a câmera só
	## desenha as quadras que vê e cada quadra só recebe as luzes de perto dela.
	var cell := 0.0

	func add(mesh: Mesh, xf: Transform3D, key: String) -> void:
		if cell > 0.0:
			key = "%s|%d|%d" % [key, floori(xf.origin.x / cell), floori(xf.origin.z / cell)]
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
	var win := ShaderMaterial.new()
	win.shader = load("res://shaders/window_glow.gdshader")
	mats["window"] = win
	mats["whitewash"] = wg.surface_mat("whitewash", "plaster", 2.5, 0.92, Color(1.05, 1.05, 1.08))
	mats["adobe"] = wg.surface_mat("adobe", "plaster", 3.0, 0.97, Color(1.0, 0.8, 0.58))
	mats["slate"] = wg.surface_mat("slate", "roof", 1.6, 0.8, Color(0.5, 0.52, 0.58))
	mats["planks"] = wg.surface_mat("planks", "wood", 1.4, 0.9, Color(0.85, 0.75, 0.62))
	mats["shutter_blue"] = _plain(Color(0.22, 0.38, 0.55), 0.8)
	mats["vines"] = _plain(Color(0.16, 0.27, 0.1), 0.95, 0.0, true)
	mats["bone"] = _plain(Color(0.84, 0.8, 0.7), 0.75)
	mats["paper"] = _plain(Color(0.88, 0.84, 0.72), 0.9, 0.0, true)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.7, 0.3)
	mats["lamp_glow"] = glow
	mats["metal"] = _plain(Color(0.35, 0.35, 0.36), 0.4, 0.8)
	mats["crop"] = _plain(Color(0.78, 0.64, 0.3), 0.95)
	mats["water"] = _plain(Color(0.08, 0.14, 0.16), 0.08)
	mats["cream"] = _plain(Color(0.86, 0.82, 0.7), 0.95, 0.0, true)
	# interiores: tapetes, tapeçarias, roupa de cama, comida, cobre
	mats["rug_red"] = _plain(Color(0.5, 0.14, 0.1), 0.98)
	mats["rug_green"] = _plain(Color(0.2, 0.32, 0.18), 0.98)
	mats["rug_blue"] = _plain(Color(0.16, 0.22, 0.42), 0.98)
	mats["tapestry_red"] = _plain(Color(0.55, 0.12, 0.1), 0.95, 0.0, true)
	mats["tapestry_blue"] = _plain(Color(0.14, 0.2, 0.45), 0.95, 0.0, true)
	mats["blanket_red"] = _plain(Color(0.6, 0.18, 0.14), 0.97)
	mats["blanket_blue"] = _plain(Color(0.2, 0.28, 0.52), 0.97)
	mats["linen"] = _plain(Color(0.86, 0.83, 0.74), 0.97)
	mats["straw"] = _plain(Color(0.8, 0.68, 0.38), 0.98)
	mats["bread"] = _plain(Color(0.78, 0.55, 0.28), 0.9)
	mats["food_meat"] = _plain(Color(0.5, 0.22, 0.15), 0.7)
	mats["food_stew"] = _plain(Color(0.42, 0.22, 0.1), 0.3)
	mats["copper"] = _plain(Color(0.72, 0.42, 0.25), 0.35, 0.8)
	mats["clay"] = _plain(Color(0.62, 0.38, 0.24), 0.85)
	mats["laundry_a"] = _plain(Color(0.88, 0.85, 0.78), 0.95, 0.0, true)
	mats["glass_in"] = _plain(Color(0.12, 0.16, 0.22), 0.12, 0.3)
	# neve (Alvaneve): neve nos telhados, rua de neve pisada, gelo, peles, boneco de neve
	# masmorras: pedra escura de blocos, piso gasto, arenito de Aurenos, ouro e bronze
	mats["dg_stone"] = wg.surface_mat("dg_stone", "rock", 1.6, 0.92, Color(0.5, 0.48, 0.46))
	mats["dg_floor"] = wg.surface_mat("dg_floor", "rock", 1.0, 0.88, Color(0.46, 0.44, 0.42))
	mats["sandstone"] = wg.surface_mat("sandstone", "rock", 2.0, 0.9, Color(1.08, 0.9, 0.64))
	mats["gold"] = _plain(Color(0.85, 0.65, 0.25), 0.3, 1.0)
	mats["snow_cap"] = wg.surface_mat("snow_cap", "snow", 2.5, 0.62, Color(1.03, 1.05, 1.1))
	mats["snow_path"] = wg.surface_mat("snow_path", "snow", 1.6, 0.8, Color(0.8, 0.8, 0.82))
	var ice := _plain(Color(0.74, 0.86, 0.95), 0.06, 0.05)
	ice.rim_enabled = true
	ice.rim = 0.4
	mats["ice"] = ice
	mats["fur"] = wg.surface_mat("fur", "bark", 0.6, 0.98, Color(0.62, 0.48, 0.34))
	mats["fur_white"] = wg.surface_mat("fur_white", "bark", 0.6, 0.98, Color(1.25, 1.2, 1.12))
	mats["coal"] = _plain(Color(0.05, 0.05, 0.05), 0.6)
	mats["carrot"] = _plain(Color(0.85, 0.4, 0.1), 0.7)
	mats["wool_red"] = _plain(Color(0.55, 0.12, 0.1), 0.98, 0.0, true)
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
	# chama macia: textura em gota (centro amarelo, borda laranja que some), somando luz
	var fs := StandardMaterial3D.new()
	fs.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fs.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fs.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fs.cull_mode = BaseMaterial3D.CULL_DISABLED
	fs.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	fs.billboard_keep_scale = true
	var ft := GradientTexture2D.new()
	ft.fill = GradientTexture2D.FILL_RADIAL
	ft.fill_from = Vector2(0.5, 0.78)
	ft.fill_to = Vector2(0.5, 0.05)
	ft.width = 32
	ft.height = 64
	var fg := Gradient.new()
	fg.set_color(0, Color(1.0, 0.92, 0.55, 1.0))
	fg.set_color(1, Color(1.0, 0.35, 0.08, 0.0))
	fg.add_point(0.45, Color(1.0, 0.6, 0.18, 0.75))
	ft.gradient = fg
	fs.albedo_texture = ft
	mats["flame_soft"] = fs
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
## Alcance dos móveis e objetos de dentro das construções (só aparecem de perto).
const INSIDE_VIS := 38.0
## Camada de desenho das malhas grandes da cidade. As luzes de DENTRO das construções (lareira,
## fogão, velas) não iluminam essa camada: não atravessam a parede para a rua e não disputam as
## 8 luzes por malha do celular com os lampiões (era isso que fazia a luz "piscar").
const CITY_LAYER := 4
const INSIDE_LIGHT_MASK := 0xFFFFF & ~CITY_LAYER


## Materiais que não precisam fazer sombra (chão, detalhes pequenos, vidro, neve por cima, luz).
const NO_SHADOW := ["ice", "snow_cap", "snow_path", "lamp_glow", "window", "glass_in", "paper", "crop", "water",
	"dirt", "cobble", "soil", "vines", "cream", "rug_red", "rug_green", "rug_blue", "food_meat", "food_stew",
	"bread", "linen", "laundry_a", "copper", "clay", "flame", "flame_soft", "coal", "shutter_blue", "carrot"]


func _casts_shadow(key: String) -> bool:
	return not (key in NO_SHADOW)


func _inside_light(l: Light3D) -> void:
	l.light_cull_mask = INSIDE_LIGHT_MASK


func flush(b: Batch, parent: Node3D, node_name: String, vis_end := 700.0, shadows := true, layers := 1) -> MeshInstance3D:
	# agrupa as superfícies por quadra ("" = sem quadras)
	var groups := {}
	for key: String in b.tools:
		var parts := key.split("|")
		var g := "" if parts.size() < 3 else "%s_%s" % [parts[1], parts[2]]
		if not groups.has(g):
			groups[g] = []
		groups[g].append(key)
	var first: MeshInstance3D = null
	# quadras da cidade: a malha desenhada não faz sombra; a sombra vem de uma cópia com UMA
	# superfície só das peças grandes (paredes, telhados, vigas, bancas) — antes a quadra inteira
	# (pingentes, montes de neve, janelas, chão) ia de novo para o passe de sombra, com 15-20
	# chamadas de desenho cada. E a malha ganha níveis de detalhe (LOD) para longe.
	var city := layers == CITY_LAYER and shadows
	for g: String in groups:
		var mesh: ArrayMesh
		var sv := PackedVector3Array()
		var sn := PackedVector3Array()
		var si := PackedInt32Array()
		if city:
			var im := ImporterMesh.new()
			for key: String in groups[g]:
				var st := b.tools[key] as SurfaceTool
				st.index()
				im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, mats[key.split("|")[0]], key)
			im.generate_lods(25.0, 60.0, [])
			mesh = im.get_mesh()
			for i in mesh.get_surface_count():
				var mk := String(groups[g][i]).split("|")[0]
				if _casts_shadow(mk):
					var arr := mesh.surface_get_arrays(i)
					var off := sv.size()
					sv.append_array(arr[Mesh.ARRAY_VERTEX])
					sn.append_array(arr[Mesh.ARRAY_NORMAL])
					for ix: int in arr[Mesh.ARRAY_INDEX]:
						si.append(ix + off)
		else:
			mesh = ArrayMesh.new()
			for key: String in groups[g]:
				var st := b.tools[key] as SurfaceTool
				var arr := st.commit_to_arrays()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				mesh.surface_set_material(mesh.get_surface_count() - 1, mats[key.split("|")[0]])
		var mi := MeshInstance3D.new()
		mi.name = node_name if g == "" else "%s_%s" % [node_name, g]
		mi.mesh = mesh
		mi.visibility_range_end = vis_end
		mi.visibility_range_end_margin = 20.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (shadows and not city) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = layers
		parent.add_child(mi)
		if not si.is_empty():
			var sarr := []
			sarr.resize(Mesh.ARRAY_MAX)
			sarr[Mesh.ARRAY_VERTEX] = sv
			sarr[Mesh.ARRAY_NORMAL] = sn
			sarr[Mesh.ARRAY_INDEX] = si
			var smesh := ArrayMesh.new()
			smesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sarr)
			var sm := MeshInstance3D.new()
			sm.name = mi.name + "_Sombra"
			sm.mesh = smesh
			sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			sm.visibility_range_end = minf(vis_end, 140.0)
			sm.layers = layers
			parent.add_child(sm)
		if first == null:
			first = mi
	var mi := first
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = node_name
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
## Estilos: "timber" enxaimel, "stone" casa de pedra, "planks" de tábuas, "coast" caiada com
## janelas azuis, "desert" de adobe com terraço, "ruin" abandonada (sem telhado em parte).
## Devolve a posição (local da vila) da porta: os moradores entram e saem por ali.
func house(b: Batch, origin: Transform3D, xf: Transform3D, w: float, d: float, floors := 1, roof_key := "roof",
		stone_base := false, style := "timber") -> Vector3:
	house_count += 1
	var fh := 2.9
	var H := fh * floors
	if style == "desert":
		return _desert_house(b, origin, xf, w, d, floors)
	var wall: String = {"timber": "plaster", "stone": "stone", "planks": "planks", "coast": "whitewash", "ruin": "plaster"}.get(style, "plaster")
	var ruin := style == "ruin"
	var wall_h := H if not ruin else H * rng.randf_range(0.55, 0.85)
	if ruin:
		floors = 1
		H = wall_h
		fh = wall_h
	box(b, wall, Vector3(w, wall_h, d), xf * T(0, wall_h * 0.5, 0))
	if stone_base or style == "coast":
		box(b, "stone", Vector3(w + 0.1, 1.1, d + 0.1), xf * T(0, 0.55, 0))
	if style in ["stone", "planks", "coast"]:
		return _plain_house_details(b, origin, xf, w, d, floors, roof_key, style)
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
	if ruin:
		_ruin_top(b, origin, xf, w, d, wall_h)
		return xf * Vector3(door_x, 0, d * 0.5 + 0.9)
	# telhado: cumeeira no sentido mais comprido
	var rh := clampf(minf(w, d) * 0.55, 1.8, 4.2)
	var along_x := w > d
	var rs := Vector3(d + 1.0, rh, w + 0.9) if along_x else Vector3(w + 1.0, rh, d + 0.9)
	var rxf := xf * Transform3D(Basis(Vector3.UP, PI * 0.5 if along_x else 0.0), Vector3(0, H + rh * 0.5 - 0.05, 0))
	_roof(b, rs, rxf, roof_key)
	# chaminé
	var cx := w * 0.25 if along_x else -w * 0.18
	var cz := -d * 0.18 if along_x else d * 0.25
	box(b, "stone", Vector3(0.6, rh + 1.0, 0.6), xf * T(cx, H + (rh + 1.0) * 0.5 - 0.3, cz))
	_chimneys.append(xf * Vector3(cx, H + rh + 0.75, cz))
	b.cols.append([Vector3(w, H + rh * 0.5, d), xf * T(0, (H + rh * 0.5) * 0.5, 0)])
	_map_rect(origin, xf, w + 1.0, d + 1.0, _roof_map_color(roof_key))
	return xf * Vector3(door_x, 0, d * 0.5 + 0.9)


## Telhado (prisma). Na neve ganha uma camada grossa de neve por cima e pingentes de gelo
## pendurados nas beiradas.
func _roof(b: Batch, size: Vector3, xf: Transform3D, key: String) -> void:
	b.add(_prismm(size), xf, key)
	if not _snowy:
		return
	b.add(_prismm(size + Vector3(0.28, 0.16, 0.12)), xf * T(0, 0.1, 0), "snow_cap")
	for side: float in [-1.0, 1.0]:
		var z := -size.z * 0.5 + 0.25
		while z < size.z * 0.5 - 0.2:
			if rng.randf() < 0.65:
				var ln := rng.randf_range(0.08, 0.5) if rng.randf() < 0.7 else rng.randf_range(0.5, 0.8)
				# espeto de 3 faces (3 triângulos; o cilindro tinha 30 e eram milhares na vila)
				b.add(_icicle_mesh(), xf * Transform3D(Basis().scaled(Vector3(1.0, ln, 1.0)),
					Vector3(side * (size.x * 0.5 + 0.1), -size.y * 0.5 + 0.06, z)), "ice")
			z += rng.randf_range(0.26, 0.48)


var _mound_mesh: SphereMesh
var _icicle: ArrayMesh


## Pingente de gelo: pirâmide de 3 faces, base no alto (y = 0) e ponta em y = -1.
func _icicle_mesh() -> ArrayMesh:
	if _icicle == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var r := 0.032
		var base: Array[Vector3] = []
		for k in 3:
			var a := k * TAU / 3.0
			base.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		var tip := Vector3(0, -1, 0)
		for k in 3:
			var a0: Vector3 = base[k]
			var a1: Vector3 = base[(k + 1) % 3]
			var n := (a1 - a0).cross(tip - a0).normalized()
			for v in [a0, tip, a1]:
				st.set_normal(-n if n.y > 0.5 else n)
				st.set_uv(Vector2(v.x * 8.0 + 0.5, -v.y))
				st.add_vertex(v)
		_icicle = st.commit()
	return _icicle


## Monte de neve (meia esfera achatada); collide = dá para tropeçar/subir.
func snow_mound(b: Batch, xf: Transform3D, size: Vector3) -> void:
	if _mound_mesh == null:
		_mound_mesh = SphereMesh.new()
		_mound_mesh.radius = 0.5
		_mound_mesh.height = 0.5
		_mound_mesh.radial_segments = 10
		_mound_mesh.rings = 3
		_mound_mesh.is_hemisphere = true
	b.add(_mound_mesh, xf * Transform3D(Basis().scaled(size), Vector3(0, -0.02, 0)), "snow_cap")


func _roof_map_color(roof_key: String) -> Color:
	return {"roof": Color(0.66, 0.36, 0.28), "thatch": Color(0.78, 0.66, 0.42), "slate": Color(0.42, 0.44, 0.5)}.get(roof_key,
		Color(0.6, 0.5, 0.4))


## Casa de pedra, de tábuas ou caiada (costa): paredes lisas, cunhais/caixilhos, venezianas,
## telhado e chaminé.
func _plain_house_details(b: Batch, origin: Transform3D, xf: Transform3D, w: float, d: float, floors: int,
		roof_key: String, style: String) -> Vector3:
	var fh := 2.9
	var H := fh * floors
	var trim := "stone" if style != "planks" else "wood_dark"
	if style == "stone":
		trim = "wood_dark"
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			box(b, trim if style != "coast" else "stone", Vector3(0.34, H, 0.34), xf * T(sx * w * 0.5, H * 0.5, sz * d * 0.5))
	var door_x := rng.randf_range(-w * 0.2, w * 0.2)
	var shutter := "shutter_blue" if style == "coast" else "wood"
	for f in floors:
		var y0 := f * fh
		for sz: float in [-1.0, 1.0]:
			var z := sz * (d * 0.5 + 0.04)
			var nwin := maxi(1, int(w / 3.0))
			for k in nwin:
				var wx := -w * 0.5 + w * (k + 0.5) / nwin
				if f == 0 and sz > 0.0 and absf(wx - door_x) < 1.2:
					continue
				var wxf := xf * Transform3D(Basis(Vector3.UP, 0.0 if sz > 0.0 else PI), Vector3(wx, y0 + 1.55, z))
				box(b, "window", Vector3(0.72, 0.85, 0.06), wxf)
				box(b, "stone" if style != "planks" else "wood_dark", Vector3(0.95, 0.1, 0.2), wxf * T(0, -0.48, 0.05))
				for sx: float in [-1.0, 1.0]:
					box(b, shutter, Vector3(0.36, 0.86, 0.05), wxf * Transform3D(Basis(Vector3.UP, sx * -0.4), Vector3(sx * 0.6, 0, 0.1)))
		if floors > 1 and f > 0:
			box(b, trim, Vector3(w + 0.12, 0.18, d + 0.12), xf * T(0, y0, 0))
	var dz := d * 0.5 + 0.07
	box(b, "wood_dark" if style != "coast" else "shutter_blue", Vector3(1.1, 2.15, 0.1), xf * T(door_x, 1.075, dz))
	box(b, "stone", Vector3(1.5, 0.2, 0.2), xf * T(door_x, 2.25, dz))
	box(b, "stone", Vector3(1.4, 0.16, 0.7), xf * T(door_x, 0.08, d * 0.5 + 0.35))
	var rh := clampf(minf(w, d) * 0.55, 1.8, 4.2)
	var along_x := w > d
	var rs := Vector3(d + 1.0, rh, w + 0.9) if along_x else Vector3(w + 1.0, rh, d + 0.9)
	_roof(b, rs, xf * Transform3D(Basis(Vector3.UP, PI * 0.5 if along_x else 0.0), Vector3(0, H + rh * 0.5 - 0.05, 0)), roof_key)
	box(b, "stone", Vector3(0.6, rh + 1.0, 0.6), xf * T(w * 0.3 if along_x else 0.0, H + (rh + 1.0) * 0.5 - 0.3,
		0.0 if along_x else -d * 0.3))
	_chimneys.append(xf * Vector3(w * 0.3 if along_x else 0.0, H + rh + 0.75, 0.0 if along_x else -d * 0.3))
	b.cols.append([Vector3(w, H + rh * 0.5, d), xf * T(0, (H + rh * 0.5) * 0.5, 0)])
	_map_rect(origin, xf, w + 1.0, d + 1.0, _roof_map_color(roof_key))
	return xf * Vector3(door_x, 0, d * 0.5 + 0.9)


## Casa de adobe do deserto: cubo de barro, terraço com mureta, vigas saindo da parede,
## porta em arco escura e janelinhas; às vezes um toldo de pano.
func _desert_house(b: Batch, origin: Transform3D, xf: Transform3D, w: float, d: float, floors: int) -> Vector3:
	var H := 3.1 * floors
	box(b, "adobe", Vector3(w, H, d), xf * T(0, H * 0.5, 0))
	box(b, "adobe", Vector3(w + 0.2, 0.25, d + 0.2), xf * T(0, H + 0.05, 0))
	for sz: float in [-1.0, 1.0]:
		box(b, "adobe", Vector3(w + 0.2, 0.55, 0.22), xf * T(0, H + 0.4, sz * (d * 0.5)))
	for sx: float in [-1.0, 1.0]:
		box(b, "adobe", Vector3(0.22, 0.55, d + 0.2), xf * T(sx * w * 0.5, H + 0.4, 0))
	var nb := int(w / 1.1)
	for k in nb:
		var x := -w * 0.5 + (k + 0.5) * w / nb
		for sz: float in [-1.0, 1.0]:
			cyl(b, "wood_dark", 0.09, 0.09, 0.7, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, H - 0.35, sz * (d * 0.5 + 0.3))), 6)
	var door_x := rng.randf_range(-w * 0.2, w * 0.2)
	box(b, "window", Vector3(1.1, 2.1, 0.08), xf * T(door_x, 1.05, d * 0.5 + 0.02))
	cyl(b, "window", 0.55, 0.55, 0.08, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(door_x, 2.1, d * 0.5 + 0.02)), 10)
	for f in floors:
		for sx: float in [-1.0, 1.0]:
			box(b, "window", Vector3(0.5, 0.6, 0.08), xf * T(sx * w * 0.3, 1.7 + f * 3.1, d * 0.5 + 0.02))
			box(b, "window", Vector3(0.5, 0.6, 0.08), xf * T(sx * w * 0.3, 1.7 + f * 3.1, -d * 0.5 - 0.02))
	if rng.randf() < 0.5:
		var col: String = ["cloth_food", "cloth_clothes", "cream"][rng.randi() % 3]
		box(b, col, Vector3(w * 0.6, 0.04, 1.8), xf * Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0, 2.6, d * 0.5 + 0.9)))
		for sx: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(0.08, 2.4, 0.08), xf * T(sx * w * 0.28, 1.2, d * 0.5 + 1.7))
	b.cols.append([Vector3(w, H + 0.6, d), xf * T(0, (H + 0.6) * 0.5, 0)])
	_map_rect(origin, xf, w + 0.4, d + 0.4, Color(0.78, 0.62, 0.45))
	return xf * Vector3(door_x, 0, d * 0.5 + 0.9)


## Casa abandonada: telhado caído (só umas vigas), mato e trepadeiras subindo a parede.
func _ruin_top(b: Batch, origin: Transform3D, xf: Transform3D, w: float, d: float, wall_h: float) -> void:
	for k in 4:
		var x := rng.randf_range(-w * 0.4, w * 0.4)
		box(b, "wood_dark", Vector3(0.18, 0.18, d + 0.6), xf * Transform3D(Basis(Vector3.RIGHT, rng.randf_range(-0.4, 0.4)),
			Vector3(x, wall_h - rng.randf_range(0.0, 1.2), 0)))
	for k in 5:
		var sx := rng.randf_range(-w * 0.5, w * 0.5)
		var hh := rng.randf_range(1.0, wall_h)
		box(b, "vines", Vector3(rng.randf_range(0.5, 1.4), hh, 0.06), xf * T(sx, hh * 0.5, d * 0.5 + 0.06))
	b.cols.append([Vector3(w, wall_h, d), xf * T(0, wall_h * 0.5, 0)])
	_map_rect(origin, xf, w + 0.6, d + 0.6, Color(0.5, 0.47, 0.42))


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
		"hunter":
			# casa de caça: peles penduradas no varal de trás, galhadas e presas no balcão, peixes
			box(b, "wood_dark", Vector3(2.6, 0.08, 0.08), xf * T(0, 2.0, -1.7))
			for k in 4:
				box(b, ["soil", "cream", "wood_dark", "soil"][k], Vector3(0.5, 0.9, 0.04), xf * T(-0.9 + k * 0.6, 1.5, -1.68))
			for k in 2:
				for j in 3:
					cyl(b, "cream", 0.012, 0.018, 0.32, xf * Transform3D(Basis(Vector3.FORWARD, (j - 1) * 0.5).rotated(Vector3.UP, 0.3),
						Vector3(-0.8 + k * 1.6, 1.22, 0.05)), 5)
			box(b, "wood", Vector3(0.6, 0.12, 0.35), xf * T(0.0, 1.06, 0.05))
			for k in 3:
				box(b, "metal", Vector3(0.36, 0.05, 0.1), xf * T(-0.1 + k * 0.08, 1.15, -0.05 + k * 0.08))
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
	# lona que o vendedor estica por cima da mercadoria quando fecha a banca (fim da tarde)
	var cover := MeshInstance3D.new()
	cover.name = "Cover"
	var cbm := BoxMesh.new()
	cbm.size = Vector3(3.0, 0.35, 1.05)
	cover.mesh = cbm
	cover.material_override = mats["cloth_" + kind]
	cover.position = Vector3(0, 0.66, 0)
	cover.visible = false
	cover.visibility_range_end = 120.0
	shop.add_child(cover)
	var sign := Label3D.new()
	sign.name = "Sign"
	sign.text = {"food": "MERCEARIA", "clothes": "ALFAIATE", "weapons": "ARMEIRO", "hunter": "CASA DE CAÇA"}[kind]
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
	_roof(b, Vector3(1.8, 0.7, 2.6), xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 2.55, 0)), "roof")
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


## Trenó de carga (no lugar da carroça, na neve): esquis curvos, caixa e uma lona.
func sled(b: Batch, xf: Transform3D) -> void:
	for sx: float in [-1.0, 1.0]:
		box(b, "wood_dark", Vector3(0.08, 0.08, 2.4), xf * T(sx * 0.55, 0.08, 0))
		box(b, "wood_dark", Vector3(0.08, 0.08, 0.45), xf * Transform3D(Basis(Vector3.RIGHT, -0.9), Vector3(sx * 0.55, 0.22, -1.32)))
		for k in 3:
			box(b, "wood_dark", Vector3(0.07, 0.32, 0.07), xf * T(sx * 0.55, 0.26, -0.8 + k * 0.8))
	box(b, "wood", Vector3(1.3, 0.08, 2.2), xf * T(0, 0.44, 0), true)
	box(b, "planks", Vector3(1.2, 0.4, 1.2), xf * T(0, 0.68, 0.35))
	box(b, "fur", Vector3(1.25, 0.12, 0.9), xf * Transform3D(Basis(Vector3.RIGHT, 0.1), Vector3(0, 0.95, 0.3)))
	box(b, "snow_cap", Vector3(1.0, 0.06, 0.7), xf * T(0, 1.02, 0.3))
	box(b, "wood_dark", Vector3(0.06, 0.06, 1.1), xf * Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(0.35, 0.3, -1.75)))
	box(b, "wood_dark", Vector3(0.06, 0.06, 1.1), xf * Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(-0.35, 0.3, -1.75)))


## Boneco de neve das crianças: três bolas, carvão, nariz de cenoura, galhos e cachecol.
func snowman(b: Batch, xf: Transform3D) -> void:
	cyl(b, "snow_cap", 0.42, 0.5, 0.75, xf * T(0, 0.37, 0), 12)
	cyl(b, "snow_cap", 0.34, 0.42, 0.55, xf * T(0, 0.95, 0), 12)
	cyl(b, "snow_cap", 0.25, 0.3, 0.42, xf * T(0, 1.42, 0), 12)
	for k in 2:
		box(b, "coal", Vector3(0.05, 0.05, 0.03), xf * T(-0.08 + k * 0.16, 1.5, 0.25))
	for k in 3:
		box(b, "coal", Vector3(0.05, 0.05, 0.03), xf * T(0, 0.85 + k * 0.17, 0.4 - k * 0.025))
	cyl(b, "carrot", 0.035, 0.0, 0.22, xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 1.42, 0.36)), 6)
	cyl(b, "wool_red", 0.33, 0.33, 0.1, xf * T(0, 1.22, 0), 12)
	box(b, "wool_red", Vector3(0.12, 0.4, 0.04), xf * Transform3D(Basis(Vector3.BACK, 0.2), Vector3(0.18, 1.02, 0.32)))
	for sx: float in [-1.0, 1.0]:
		box(b, "wood_dark", Vector3(0.6, 0.035, 0.035), xf * Transform3D(Basis(Vector3.BACK, sx * 0.5), Vector3(sx * 0.6, 1.08, 0)))
	b.cols.append([Vector3(0.9, 1.6, 0.9), xf * T(0, 0.8, 0)])


## Varal de peles secando (caçadores): armação de madeira com couros esticados.
func hide_rack(b: Batch, xf: Transform3D) -> void:
	for sx: float in [-1.0, 1.0]:
		box(b, "wood_dark", Vector3(0.1, 2.0, 0.1), xf * T(sx * 1.3, 1.0, 0))
	box(b, "wood_dark", Vector3(2.8, 0.09, 0.09), xf * T(0, 1.95, 0))
	for k in 3:
		var key := "fur" if k != 1 else "fur_white"
		box(b, key, Vector3(0.7, 1.1, 0.04), xf * Transform3D(Basis(Vector3.BACK, rng.randf_range(-0.08, 0.08)), Vector3(-0.85 + k * 0.85, 1.35, 0.02)))
	box(b, "snow_cap", Vector3(2.8, 0.05, 0.14), xf * T(0, 2.02, 0))
	b.cols.append([Vector3(2.8, 2.0, 0.3), xf * T(0, 1.0, 0)])


## Braseiro de ferro na praça: fogo aceso dia e noite, os moradores se juntam para esquentar.
func brazier(b: Batch, parent: Node3D, xf: Transform3D) -> void:
	for k in 3:
		var a := k * TAU / 3.0
		box(b, "metal", Vector3(0.05, 0.9, 0.05), xf * Transform3D(Basis(Vector3(cos(a), 0, sin(a)).cross(Vector3.UP).normalized(), -0.25),
			Vector3(cos(a) * 0.3, 0.42, sin(a) * 0.3)))
	cyl(b, "metal", 0.45, 0.28, 0.3, xf * T(0, 0.92, 0), 12)
	cyl(b, "coal", 0.4, 0.4, 0.04, xf * T(0, 1.05, 0), 12)
	b.cols.append([Vector3(0.9, 1.1, 0.9), xf * T(0, 0.55, 0)])
	var l := Node3D.new()
	l.name = "Brazier"
	l.set_script(load("res://scripts/world/night_lamp.gd"))
	l.set("always", true)
	l.transform = xf * T(0, 1.05, 0)
	parent.add_child(l)
	var flame := MeshInstance3D.new()
	flame.name = "Flame"
	var fm := QuadMesh.new()   # chama macia virada para a câmera (antes: prisma laranja chapado)
	fm.size = Vector2(0.6, 0.85)
	fm.material = mats["flame_soft"]
	flame.mesh = fm
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.position.y = 0.38
	flame.visibility_range_end = 150.0
	l.add_child(flame)
	var sparks := _embers()
	l.add_child(sparks)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color(1.0, 0.58, 0.26)
	light.light_energy = 1.6
	light.omni_range = 7.5
	light.position.y = 0.5
	light.distance_fade_enabled = true
	light.distance_fade_begin = 28.0
	light.distance_fade_length = 12.0
	l.add_child(light)


## Fagulhas subindo do fogo (poucas, baratas).
func _embers() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Embers"
	p.amount = 10
	p.lifetime = 1.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.4
	p.gravity = Vector3(0, 0.3, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.04, 0.04)
	q.material = mats["flame"]
	p.mesh = q
	p.visibility_range_end = 40.0
	return p


## Pinheiro dentro da vila (a neve no galho vem do shader das agulhas).
func town_pine(parent: Node3D, pos: Vector3, sc: float) -> void:
	var path := WorldGen.NATURE + ("pine_a_mesh.res" if rng.randf() < 0.5 else "pine_b_mesh.res")
	if not ResourceLoader.exists(path):
		return
	var mi := MeshInstance3D.new()
	mi.name = "Pine"
	mi.mesh = load(path)
	mi.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), pos + Vector3(0, -0.15, 0))
	mi.visibility_range_end = 400.0
	parent.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "PineTrunk"
	var cs := CollisionShape3D.new()
	var cyl_s := CylinderShape3D.new()
	cyl_s.radius = 0.3 * sc
	cyl_s.height = 4.0
	cs.shape = cyl_s
	cs.position.y = 2.0
	body.add_child(cs)
	body.position = pos
	parent.add_child(body)


## Alvaneve: o que é só da vila da neve (braseiros na praça, boneco de neve, peles secando,
## pinheiros, montes de neve, poço congelado, pilhas de lenha grandes).
func _snow_town_details(b: Batch, s: Node3D, occ: Array, R: float, pr: float, spots: Dictionary) -> void:
	# braseiros em volta da praça (e um perto da taverna)
	for k in 3:
		var a := k * TAU / 3.0 + 0.9
		var p := Vector2(cos(a), sin(a)) * (pr - 2.2)
		brazier(b, s, T(p.x, 0, p.y))
	# gelo na boca do poço e neve em volta da praça
	cyl(b, "ice", 0.95, 0.95, 0.05, T(0, 0.77, 0), 14)
	for k in 10:
		var a := k * TAU / 10.0 + rng.randf_range(-0.15, 0.15)
		var p := Vector2(cos(a), sin(a)) * (pr + 0.8)
		if _free(occ, p, 0.6):
			snow_mound(b, T(p.x, 0, p.y, a), Vector3(rng.randf_range(1.4, 2.6), rng.randf_range(0.3, 0.6), 1.2))
	for k in 3:
		_place_feature(occ, R, 1.0, func(p: Vector2) -> void: snowman(b, T(p.x, 0, p.y, atan2(-p.x, -p.y))))
	for k in 3:
		_place_feature(occ, R, 1.8, func(p: Vector2) -> void: hide_rack(b, T(p.x, 0, p.y, rng.randf() * TAU)))
	for k in 3:
		_place_feature(occ, R, 2.5, func(p: Vector2) -> void: woodpile(b, T(p.x, 0, p.y, rng.randf() * TAU)))
	for k in 14:
		_place_feature(occ, R, 1.6, func(p: Vector2) -> void: town_pine(s, Vector3(p.x, 0, p.y), rng.randf_range(0.6, 1.05)))
	for k in 26:
		_place_feature(occ, R, 1.2, func(p: Vector2) -> void:
			snow_mound(b, T(p.x, 0, p.y, rng.randf() * TAU), Vector3(rng.randf_range(1.5, 3.5), rng.randf_range(0.25, 0.7), rng.randf_range(1.2, 2.6))))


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
	for i in wg.places.size():
		var kind: String = wg.places[i][1]
		match kind:
			"village", "hamlet":
				_village(places, i)
			"city":
				_city(places, i)
			"ruin":
				_ruin(places, i)
			"camp":
				camp_spots.append(Vector3(wg.places[i][2], wg.place_h[i], wg.places[i][3]))
			"abandoned":
				_abandoned(places, i)
			"temple":
				_temple(places, i)
			"castle":
				_castle(places, i)
			"wreck":
				_wreck(places, i)
			"bones":
				_giant_bones(places, i)
			"homestead":
				homestead = HomesteadGen.new(self)
				homestead.build_homestead(places, i)
				# baú de testes (v0.8): moedas para comprar casa, terreno, obras e testar tudo
				var tc := chest(homestead.root.get_node("Present") as Node3D, Vector3(3.6, 0.0, 9.0), PI * 0.85, 0, "Baú de testes (30.000 moedas)")
				tc.set("guaranteed", {"coin": 30000})
			"lair":
				var hg := HomesteadGen.new(self)
				lair = hg.build_lair(places, i)
				lair_pos = lair.position
			"farmland":
				load("res://tools/land_gen.gd").new(self).build_place(places, i)
	_waterfall_cave(root, caves_root)
	_roads(root)
	_hidden_chests(root)
	_hunting_grounds(root)
	for k in wg.caves.size():
		_cave(root, caves_root, k)
	# masmorras e ruínas antigas (interiores lá embaixo, entradas aqui em cima)
	var dg = load("res://tools/dungeon_gen.gd").new(self)
	dg.build_all(root, caves_root)
	print("  lugares: %d casas, %d baús, %d pontes, %d cavernas" % [house_count, chest_count, bridges.size(), wg.caves.size()])


func _settlement_node(parent: Node3D, i: int) -> Node3D:
	var pl: Array = wg.places[i]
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
	var c := Vector2(wg.places[i][2], wg.places[i][3])
	var r: float = wg.places[i][4]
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


var _homes: PackedVector3Array = PackedVector3Array()
## Topos das chaminés da vila (fumaça saindo; um emissor só por vila).
var _chimneys: PackedVector3Array = PackedVector3Array()
var _style := "timber"
var _propgen = null


## Gerador das casas à venda (tools/property_gen.gd).
func _props():
	if _propgen == null:
		_propgen = load("res://tools/property_gen.gd").new(self)
	return _propgen
var _snowy := false


func _village(parent: Node3D, i: int) -> void:
	var pl: Array = wg.places[i]
	var s := _settlement_node(parent, i)
	var origin := s.transform
	var R: float = pl[4]
	var hamlet: bool = pl[1] == "hamlet"
	var town: String = pl[0]
	_style = pl[5] if pl.size() > 5 else "timber"
	_snowy = _style == "snow"
	s.set("style", _style)
	_homes = PackedVector3Array()
	_chimneys = PackedVector3Array()
	var spots := {}
	var b := Batch.new()
	b.cell = 70.0   # quadras: só desenha o que a câmera vê
	var occ: Array = []
	var pr := 7.0 if hamlet else 10.0
	var pts := PackedVector3Array()
	# praça (pedra; no deserto, areia batida com um laguinho do oásis no lugar do poço)
	if _style == "desert":
		cyl(b, "dirt", pr + 1.5, pr + 1.5, 0.08, T(0, 0.0, 0), 24)
		cyl(b, "adobe", 3.2, 3.4, 0.5, T(0, 0.25, 0), 18)
		cyl(b, "water", 2.9, 2.9, 0.02, T(0, 0.45, 0), 18)
		b.cols.append([Vector3(6.6, 0.6, 6.6), T(0, 0.3, 0)])
	else:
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
		if _style == "coast" and dv.x > 0.6:
			ok = false   # o leste é a praia (o píer sai por ali)
		if ok:
			dirs.append(dv)
	for dv: Vector2 in dirs:
		var len := R - pr + 2.0
		var mid := dv * (pr + len * 0.5)
		box(b, "snow_path" if _snowy else "dirt", Vector3(4.0, 0.06, len), T(mid.x, 0.0, mid.y, atan2(dv.x, dv.y)))
		if _snowy:
			# neve tirada da rua com pá, amontoada dos dois lados
			var tt := pr + 3.0
			while tt < R - 2.0:
				for side: float in [-1.0, 1.0]:
					if rng.randf() < 0.6:
						var mp: Vector2 = dv * tt + Vector2(-dv.y, dv.x) * side * 2.6
						snow_mound(b, T(mp.x, 0, mp.y, atan2(dv.x, dv.y)), Vector3(1.0, rng.randf_range(0.35, 0.6), rng.randf_range(1.6, 2.8)))
				tt += rng.randf_range(2.5, 4.5)
		var t := pr
		while t < R + 2.0:
			occ.append([dv * t, 2.6])
			pts.append(Vector3(dv.x * t, 0, dv.y * t))
			t += 4.0
		sign_post(b, s, T(dv.x * (R - 1.0) + dv.y * 3.2, 0, dv.y * (R - 1.0) - dv.x * 3.2, atan2(dv.x, dv.y)), town)
		# lampiões ao longo da rua
		var lt := pr + 6.0
		while lt < R - 2.0:
			var lp: Vector2 = dv * lt + Vector2(-dv.y, dv.x) * 2.6
			lamp(b, s, Vector3(lp.x, 0, lp.y))
			lt += 16.0
	for k in 4:
		var a := k * TAU / 4.0 + 0.4
		lamp(b, s, Vector3(cos(a), 0, sin(a)) * (pr + 0.6))
	# casa à venda (v0.7): casebre nos povoados, casa da vila nas vilas; na beira de uma rua,
	# de frente para ela (reservada antes das casas dos moradores)
	_property_on_street(s, occ, dirs, pr, R, "cottage" if hamlet else "house", town, b)
	# bancas da feira na beira da praça, de frente para o centro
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
		if kinds[k] == "weapons":
			# forja do ferreiro ao lado da banca de armas (procura um canto livre)
			for tryk in 8:
				var side := Vector2(-sin(a), cos(a)) * (4.2 + tryk * 0.8) * (1.0 if tryk % 2 == 0 else -1.0) \
					+ Vector2(cos(a), sin(a)) * (1.6 + tryk * 0.6)
				var fp := p + side
				if _free(occ, fp, 1.8):
					occ.append([fp, 2.0])
					spots["smith"] = forge(b, s, T(fp.x, 0, fp.y, yaw))
					break
	# taverna de frente para a praça (com interior)
	var tav_done := false
	for k in 24:
		var a := rng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * (pr + 10.0 + rng.randf_range(0.0, 4.0))
		if _free(occ, p, 8.2):
			occ.append([p, 8.2])
			spots["tavern"] = tavern(b, s, origin, T(p.x, 0, p.y, atan2(-p.x, -p.y)), town)
			tav_done = true
			break
	# casas: anel em volta da praça e fileiras ao longo das ruas
	var ring := pr + 9.0
	var n := int(TAU * ring / 11.0)
	for k in n:
		var a := k * TAU / n + rng.randf_range(-0.1, 0.1)
		var p := Vector2(cos(a), sin(a)) * (ring + rng.randf_range(0.0, 2.0))
		_try_house(b, origin, occ, p, atan2(-p.x, -p.y), R, hamlet)
	for dv: Vector2 in dirs:
		var perp := Vector2(-dv.y, dv.x)
		var t := pr + 7.0
		while t < R - 5.0:
			for side: float in [-1.0, 1.0]:
				var p: Vector2 = dv * t + perp * side * rng.randf_range(7.0, 8.5)
				var face: Vector2 = -perp * side
				_try_house(b, origin, occ, p, atan2(face.x, face.y), R, hamlet)
			t += rng.randf_range(9.0, 11.5)
	for k in (8 if hamlet else (40 if _snowy else 22)):
		var a := rng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * rng.randf_range(pr + 14.0, R - 6.0)
		_try_house(b, origin, occ, p, atan2(-p.x, -p.y) + rng.randf_range(-0.5, 0.5), R, hamlet)
	# trabalho: campos, moinho, lenha, fogueira de cozinhar; costa = píer e barcos; deserto = palmeiras
	var farms := []
	if _style == "timber" and not hamlet:
		_place_feature(occ, R, 6.0, func(p: Vector2) -> void: windmill(b, s, origin, T(p.x, 0, p.y, atan2(-p.x, -p.y))))
	if _snowy:
		_snow_town_details(b, s, occ, R, pr, spots)
	elif _style != "desert":
		for k in (1 if hamlet else 2):
			_place_feature(occ, R, 8.5, func(p: Vector2) -> void:
				var yaw := rng.randf() * TAU
				field(b, origin, T(p.x, 0, p.y, yaw), 13.0, 9.0)
				farms.append([Vector3(p.x, 0, p.y) + Vector3(sin(yaw), 0, cos(yaw)) * 2.0, yaw]))
	_place_feature(occ, R, 2.5, func(p: Vector2) -> void: spots["wood"] = woodpile(b, T(p.x, 0, p.y, rng.randf() * TAU)))
	_place_feature(occ, R, 2.2, func(p: Vector2) -> void: spots["cook"] = cookfire(b, s, T(p.x, 0, p.y, rng.randf() * TAU)))
	if _style == "coast":
		spots["fish"] = pier(b, s, origin, i)
	if _style == "desert":
		for k in 10:
			_place_feature(occ, R, 1.2, func(p: Vector2) -> void: palm(s, Vector3(p.x, 0, p.y)))
		for k in 5:
			var a := k * TAU / 5.0
			palm(s, Vector3(cos(a), 0, sin(a)) * 4.6)
	spots["farm"] = farms
	for k in 4:
		if _snowy:
			_place_feature(occ, R, 1.8, func(p: Vector2) -> void: sled(b, T(p.x, 0, p.y, rng.randf() * TAU)))
		else:
			_place_feature(occ, R, 2.0, func(p: Vector2) -> void: cart(b, T(p.x, 0, p.y, rng.randf() * TAU)))
		_place_feature(occ, R, 1.4, func(p: Vector2) -> void: barrels(b, T(p.x, 0, p.y, rng.randf() * TAU), 2 + k % 3))
		if _style not in ["desert", "snow"]:
			_place_feature(occ, R, 1.8, func(p: Vector2) -> void: haystack(b, T(p.x, 0, p.y)))
	# baús: um escondido atrás das casas (comum), outro raro na vila maior
	_place_feature(occ, R, 1.2, func(p: Vector2) -> void: chest(s, Vector3(p.x, 0, p.y), rng.randf() * TAU, 0))
	if not hamlet:
		_place_feature(occ, R, 1.2, func(p: Vector2) -> void: chest(s, Vector3(p.x, 0, p.y), rng.randf() * TAU, 1))
	# quadro de avisos na beira da praça, cocheira e serviço de conserto na forja
	for k in 60:
		var a := rng.randf() * TAU
		var qp := Vector2(cos(a), sin(a)) * (pr + 3.2 + (k / 12) * 1.2)
		if _free(occ, qp, 1.2):
			occ.append([qp, 1.2])
			quest_board(b, s, T(qp.x, 0, qp.y, atan2(-qp.x, -qp.y)), town)
			break
	if not hamlet:
		_place_feature(occ, R, 6.0, func(p: Vector2) -> void: spots["groom"] = stable(b, s, T(p.x, 0, p.y, atan2(-p.x, -p.y)), town))
	if spots.has("smith"):
		var sm: Array = spots["smith"]
		repair_point(s, T((sm[0] as Vector3).x, 0, (sm[0] as Vector3).z, float(sm[1]) + PI), town)
	spots["homes"] = _homes
	_street_life(b, s, occ, R, spots)
	# objetos soltos que se derrubam (v0.9): baldes, cestos, potes, banquinhos (depois das casas)
	loose_props(s, occ, R - 3.0, 4 if hamlet else 7, Vector2.ZERO)
	flush(b, s, "Buildings", 750.0, true, CITY_LAYER)
	_smoke(s, _chimneys)
	_map_disc(Vector2(pl[2], pl[3]), pr, Color(0.6, 0.58, 0.54))
	var social := PackedVector3Array()
	for k in 6:
		var a := k * TAU / 6.0
		social.append(Vector3(cos(a), 0, sin(a)) * (pr - 3.0))
	spots["social"] = social
	var vres := _residents(s, shops, spots, hamlet, false)
	# milícia da vila: guardas fazendo ronda pelas ruas (a lei também vale fora da cidade)
	for k in (1 if hamlet else 2):
		if not pts.is_empty():
			vres.append({"pos": pts[rng.randi() % pts.size()], "role": 2, "tint": Color.WHITE, "yaw": 0.0})
	s.set("residents", vres)
	_store_spots(s, spots)
	s.set("street_points", pts)
	_snowy = false


## Guarda os lugares de trabalho/casa na vila (sem referências a nós: a cena salva limpa).
func _store_spots(s: Node3D, spots: Dictionary) -> void:
	var out := {}
	for k in spots:
		var v: Variant = spots[k]
		if v is Dictionary:
			var d := (v as Dictionary).duplicate()
			d.erase("shop")
			out[k] = d
		else:
			out[k] = v
	s.set("spots", out)


## Quem mora na vila e o que faz: vendedores, ferreiro, lenhador, agricultores, cozinheira,
## pescador (costa), dono da taverna e fregueses, crianças e quem só passeia.
func _residents(s: Node3D, shops: Array, spots: Dictionary, small: bool, city: bool) -> Array:
	var res := []
	var tint := func() -> Color: return TINTS[rng.randi() % TINTS.size()]
	for sh in shops:
		var p: Vector2 = sh[1]
		res.append({"pos": Vector3(p.x, 0, p.y), "role": 1, "tint": tint.call(), "yaw": sh[2] + PI,
			"shop": s.get_path_to(sh[0])})
	if spots.has("smith"):
		res.append({"pos": spots["smith"][0], "role": 3, "job": "smith", "tint": Color(0.55, 0.45, 0.4), "yaw": spots["smith"][1]})
	if spots.has("wood") and not city:
		res.append({"pos": spots["wood"][0], "role": 3, "job": "wood", "tint": tint.call(), "yaw": spots["wood"][1]})
	for f in (spots.get("farm", []) as Array).slice(0, 2):
		res.append({"pos": f[0], "role": 3, "job": "farm", "tint": tint.call(), "yaw": f[1]})
	if spots.has("cook"):
		res.append({"pos": spots["cook"][0], "role": 3, "job": "cook", "tint": tint.call(), "yaw": spots["cook"][1]})
	if spots.has("fish"):
		res.append({"pos": spots["fish"][0], "role": 3, "job": "fish", "tint": tint.call(), "yaw": spots["fish"][1]})
	if spots.has("groom"):
		res.append({"pos": spots["groom"][0], "role": 3, "job": "groom", "tint": tint.call(), "yaw": spots["groom"][1]})
	if spots.has("baker"):
		res.append({"pos": spots["baker"][0], "role": 3, "job": "baker", "tint": Color(0.92, 0.9, 0.84), "yaw": spots["baker"][1]})
	if spots.has("porter"):
		var pa: Array = spots["porter"]
		res.append({"pos": pa[0], "role": 3, "job": "porter", "tint": tint.call(), "yaw": 0.0, "to": pa[1]})
	if spots.has("tavern"):
		var tv: Dictionary = spots["tavern"]
		res.append({"pos": tv["keeper"], "role": 1, "tint": tint.call(), "yaw": tv["keeper_yaw"], "shop": s.get_path_to(tv["shop"]),
			"indoor": true})
		# garçom (atende as mesas) e hospedeiro (aluga os quartos)
		res.append({"pos": tv["waiter"], "role": 3, "job": "waiter", "tint": Color(0.9, 0.88, 0.8), "yaw": tv["waiter_yaw"],
			"indoor": true})
		res.append({"pos": tv["innkeeper"], "role": 3, "job": "innkeeper", "tint": Color(0.5, 0.35, 0.25),
			"yaw": tv["innkeeper_yaw"], "indoor": true})
		# fregueses, cada um no seu horário (almoço, fim de tarde, noite, madrugada)
		var hours := [Vector2(11.5, 15.0), Vector2(17.0, 23.5), Vector2(18.5, 25.0), Vector2(19.5, 26.5), Vector2(12.0, 16.5),
			Vector2(20.0, 27.0), Vector2(18.0, 22.0)]
		for k in (3 if small else (7 if city else 5)):
			res.append({"pos": tv["patron_in"], "role": 3, "job": "patron", "tint": tint.call(), "yaw": 0.0, "indoor": true,
				"hours": hours[k % hours.size()]})
		if not small and tv.has("bard"):
			res.append({"pos": tv["bard"], "role": 3, "job": "bard", "tint": Color(0.55, 0.25, 0.3), "yaw": tv["bard_yaw"],
				"indoor": true, "hours": Vector2(17.5, 24.5)})
	for k in (1 if small else (3 if city else 2)):
		res.append({"pos": (spots["social"] as PackedVector3Array)[k], "role": 4, "tint": tint.call(), "yaw": 0.0})
	for k in (2 if small else (5 if city else 3)):
		res.append({"pos": (spots["social"] as PackedVector3Array)[(k + 2) % 6], "role": 0, "tint": tint.call(), "yaw": 0.0})
	# vida das ruas: quem varre a frente de casa de manhã, a lavadeira no varal, o carpinteiro
	if spots.has("sweep"):
		var sw: Array = spots["sweep"]
		res.append({"pos": sw[0], "role": 3, "job": "sweep", "tint": tint.call(), "yaw": sw[1]})
	if spots.has("laundry"):
		var la: Array = spots["laundry"]
		res.append({"pos": la[0], "role": 3, "job": "laundry", "tint": Color(0.92, 0.9, 0.84), "yaw": la[1]})
	if spots.has("repair"):
		var rp: Array = spots["repair"]
		res.append({"pos": rp[0], "role": 3, "job": "repair", "tint": Color(0.6, 0.5, 0.38), "yaw": rp[1]})
	# famílias das casas com interior: dois moradores cada (jantam e dormem lá)
	for f: Array in spots.get("families", []):
		for k in 2:
			res.append({"pos": (f[1] as Vector3) + Vector3(k * 1.2 - 0.6, 0, 0), "role": 0, "tint": tint.call(), "yaw": 0.0,
				"home_life": f[0]})
	# cada morador de fora tem uma casa (porta) fixa
	var homes: PackedVector3Array = spots.get("homes", PackedVector3Array())
	var hk := 0
	for r: Dictionary in res:
		if not r.get("indoor", false) and int(r.get("role", 0)) in [0, 1, 3, 4] and homes.size() > 0:
			r["home"] = hk % homes.size()
			hk += 3
	return res


## Objetos pequenos soltos com física (KnockableProp) espalhados pela vila/cidade.
func loose_props(s: Node3D, occ: Array, R: float, count: int, center: Vector2, square := false) -> void:
	var kinds := ["bucket", "basket", "pot", "stool", "pot", "keg", "bucket", "basket"]
	var made := 0
	for k in count * 12:
		if made >= count:
			break
		var p := Vector2(rng.randf_range(-R, R), rng.randf_range(-R, R)) if square \
			else Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(R * 0.25, R)
		p += center
		if not _free(occ, p, 0.7):
			continue
		occ.append([p, 0.7])
		var kind: String = kinds[(made + rng.randi()) % kinds.size()]
		_loose_prop(s, Vector3(p.x, 0.0, p.y), kind)
		made += 1
		# às vezes um segundo do lado (cesto com pote, dois baldes)
		if made < count and rng.randf() < 0.35:
			_loose_prop(s, Vector3(p.x + 0.55, 0.0, p.y + 0.2), kinds[rng.randi() % kinds.size()])
			made += 1


func _loose_prop(s: Node3D, at: Vector3, kind: String) -> void:
	var body := RigidBody3D.new()
	body.name = "Loose_%s_%d" % [kind, s.get_child_count()]
	body.set_script(load("res://scripts/world/knockable_prop.gd"))
	body.set("kind", kind)
	body.set("breakable", kind == "pot")
	body.collision_layer = 256          # camada própria: a câmera não esbarra neles
	body.collision_mask = 1 | 2 | 128 | 256
	body.sleeping = true
	var cs := CollisionShape3D.new()
	var b := Batch.new()
	var h := 0.4
	match kind:
		"bucket":
			h = 0.36
			cyl(b, "wood", 0.17, 0.14, h, T(0, h * 0.5, 0), 10)
			cyl(b, "metal", 0.175, 0.175, 0.03, T(0, h * 0.78, 0), 10)
			cyl(b, "metal", 0.15, 0.15, 0.03, T(0, h * 0.22, 0), 10)
			var c := CylinderShape3D.new()
			c.radius = 0.17
			c.height = h
			cs.shape = c
		"basket":
			h = 0.3
			cyl(b, "straw", 0.22, 0.17, h, T(0, h * 0.5, 0), 10)
			box(b, "crop", Vector3(0.28, 0.06, 0.28), T(0, h - 0.02, 0))
			var c := CylinderShape3D.new()
			c.radius = 0.22
			c.height = h
			cs.shape = c
		"pot":
			h = 0.42
			cyl(b, "clay", 0.13, 0.2, h * 0.55, T(0, h * 0.27, 0), 10)
			cyl(b, "clay", 0.09, 0.2, h * 0.45, T(0, h * 0.77, 0), 10)
			var c := CylinderShape3D.new()
			c.radius = 0.19
			c.height = h
			cs.shape = c
		"stool":
			h = 0.45
			cyl(b, "wood", 0.18, 0.18, 0.05, T(0, h - 0.025, 0), 10)
			for a in 3:
				var d := Vector3(cos(a * TAU / 3.0), 0, sin(a * TAU / 3.0)) * 0.12
				box(b, "wood_dark", Vector3(0.04, h - 0.05, 0.04), T(d.x, (h - 0.05) * 0.5, d.z))
			var bx := BoxShape3D.new()
			bx.size = Vector3(0.34, h, 0.34)
			cs.shape = bx
		"keg":
			h = 0.6
			cyl(b, "wood", 0.22, 0.2, h, T(0, h * 0.5, 0), 12)
			for y: float in [0.12, 0.48]:
				cyl(b, "metal", 0.225, 0.225, 0.03, T(0, y, 0), 12)
			var c := CylinderShape3D.new()
			c.radius = 0.22
			c.height = h
			cs.shape = c
	cs.position.y = h * 0.5
	body.add_child(cs)
	body.position = at + Vector3.UP * 0.01
	body.rotation.y = rng.randf() * TAU
	s.add_child(body)
	flush(b, body, "Mesh", 70.0, false)


func _property_on_street(s: Node3D, occ: Array, dirs: Array, pr: float, R: float, kind: String, town: String, b: Batch) -> bool:
	var rad: float = _props().radius(kind)
	for dv: Vector2 in dirs:
		var perp := Vector2(-dv.y, dv.x)
		for side: float in [1.0, -1.0]:
			var t := pr + rad + 1.0
			while t < R - rad - 0.5:
				var p: Vector2 = dv * t + perp * side * (rad + 2.7)
				if p.length() + rad < R + 1.0 and _free(occ, p, rad):
					occ.append([p, rad])
					var face: Vector2 = -perp * side
					_props().build(s, T(p.x, 0, p.y, atan2(face.x, face.y)), kind, town, 0, b)
					return true
				t += 1.5
	# sem lugar na rua: em qualquer canto livre
	for k in 80:
		var a := rng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * rng.randf_range(pr + rad, maxf(R - rad, pr + rad + 0.1))
		if _free(occ, p, rad):
			occ.append([p, rad])
			_props().build(s, T(p.x, 0, p.y, atan2(-p.x, -p.y)), kind, town, 0, b)
			return true
	push_warning("Casa à venda sem lugar em " + town)
	return false


func _try_house(b: Batch, origin: Transform3D, occ: Array, p: Vector2, yaw: float, R: float, small: bool) -> bool:
	var w := rng.randf_range(5.5, 8.0) if not small else rng.randf_range(5.0, 6.5)
	var d := rng.randf_range(4.6, 6.0)
	var r := maxf(w, d) * 0.5 + 1.3
	if p.length() + r > R - 1.0 or not _free(occ, p, r):
		return false
	occ.append([p, r])
	var style := _style
	var roof := "thatch" if rng.randf() < (0.6 if small else 0.35) else "roof"
	if style == "timber":
		var k := rng.randf()
		style = "timber" if k < 0.6 else ("stone" if k < 0.85 else "planks")
		if style == "stone" and rng.randf() < 0.5:
			roof = "slate"
	elif style == "coast":
		roof = "thatch" if rng.randf() < 0.5 else "slate"
	var stone_base := false
	if style == "snow":
		# casas do frio: base de pedra alta e enxaimel escuro, ou pedra inteira; telhado de ardósia
		style = "timber" if rng.randf() < 0.55 else "stone"
		stone_base = style == "timber"
		roof = "slate" if rng.randf() < 0.65 else "roof"
	var floors := 2 if (not small and rng.randf() < (0.4 if _snowy else 0.25)) else 1
	var xf := T(p.x, 0, p.y, yaw)
	var door := house(b, origin, xf, w, d, floors, roof, stone_base, style)
	_homes.append(door)
	if _snowy:
		_snow_around_house(b, xf, w, d)
	return true


## Neve encostada nas paredes (o vento junta nos cantos) e lenha empilhada no beiral.
func _snow_around_house(b: Batch, xf: Transform3D, w: float, d: float) -> void:
	for k in 4:
		var sx := -1.0 if k % 2 == 0 else 1.0
		var sz := -1.0 if k < 2 else 1.0
		if rng.randf() < 0.75:
			snow_mound(b, xf * T(sx * (w * 0.5 + 0.2), 0, sz * (d * 0.5 + 0.2)),
				Vector3(rng.randf_range(1.2, 2.4), rng.randf_range(0.4, 0.9), rng.randf_range(1.2, 2.2)))
	# monte comprido ao longo da parede de trás
	snow_mound(b, xf * T(rng.randf_range(-w * 0.2, w * 0.2), 0, -d * 0.5 - 0.3), Vector3(w * 0.8, rng.randf_range(0.5, 0.9), 1.1))
	if rng.randf() < 0.55:
		# lenha rachada empilhada na parede do lado, coberta de neve em cima
		var sx := -1.0 if rng.randf() < 0.5 else 1.0
		var at := xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(sx * (w * 0.5 + 0.35), 0, rng.randf_range(-d * 0.25, d * 0.25)))
		for r in 4:
			for k in 5:
				cyl(b, "wood", 0.1, 0.1, 0.55, at * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.9 + k * 0.42 + (r % 2) * 0.1, 0.11 + r * 0.2, 0.0)), 6)
		box(b, "snow_cap", Vector3(2.2, 0.08, 0.6), at * T(-0.1, 0.92, 0))


# ================================================================ serviços e vida da cidade

## Corpo de interação simples (caixa de colisão) com um script de serviço.
func _interact_body(parent: Node3D, xf: Transform3D, size: Vector3, script_path: String, props: Dictionary) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.set_script(load(script_path))
	for k in props:
		sb.set(k, props[k])
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position.y = size.y * 0.5
	sb.add_child(cs)
	sb.transform = xf
	parent.add_child(sb)
	return sb


## Quadro de avisos (contratos): dois postes, tábua, papéis pregados e um telhadinho.
func quest_board(b: Batch, parent: Node3D, xf: Transform3D, town: String) -> void:
	for sx: float in [-0.9, 0.9]:
		box(b, "wood_dark", Vector3(0.14, 2.3, 0.14), xf * T(sx, 1.15, 0))
	box(b, "wood", Vector3(2.0, 1.2, 0.08), xf * T(0, 1.45, 0))
	_roof(b, Vector3(2.5, 0.45, 0.7), xf * T(0, 2.45, 0), "roof")
	for k in 5:
		box(b, "paper", Vector3(0.32, 0.42, 0.02), xf * T(-0.7 + k * 0.35, 1.45 + (k % 2) * 0.12 - 0.06, 0.05))
	_interact_body(parent, xf, Vector3(2.0, 2.4, 0.5), "res://scripts/world/quest_board.gd", {"town": town, "name": "QuestBoard"})


## Bigorna do ferreiro como serviço de conserto (junto da forja).
func repair_point(parent: Node3D, xf: Transform3D, town: String) -> void:
	_interact_body(parent, xf * T(0.6, 0, 0.2), Vector3(0.9, 0.8, 0.5), "res://scripts/world/service_point.gd",
		{"service": "repair", "town": town, "name": "Anvil"})


## Cocheira: telheiro em postes, cocho, feno, cerca e dois cavalos; o cavalariço trabalha ali.
func stable(b: Batch, parent: Node3D, xf: Transform3D, town: String) -> Array:
	var w := 9.0
	var d := 5.0
	for sx: float in [-1.0, 0.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(0.22, 3.0, 0.22), xf * T(sx * w * 0.5, 1.5, sz * d * 0.5))
	box(b, "planks", Vector3(w + 0.3, 2.6, 0.15), xf * T(0, 1.3, -d * 0.5))
	_roof(b, Vector3(w + 1.0, 1.4, d + 1.2), xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 3.7, 0)) * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3.ZERO), "thatch")
	b.cols.append([Vector3(w, 2.6, 0.3), xf * T(0, 1.3, -d * 0.5)])
	box(b, "wood", Vector3(3.0, 0.45, 0.6), xf * T(0, 0.35, -d * 0.5 + 0.5), true)
	box(b, "water", Vector3(2.8, 0.02, 0.45), xf * T(0, 0.55, -d * 0.5 + 0.5))
	for k in 3:
		box(b, "thatch", Vector3(1.0, 0.55, 0.7), xf * T(w * 0.5 - 0.8, 0.28 + (k / 2) * 0.55, -d * 0.5 + 0.5 + (k % 2) * 0.75), true)
	box(b, "wood", Vector3(w, 0.1, 0.08), xf * T(0, 0.9, d * 0.5 + 0.4))
	for k in 2:
		var horse := (load("res://assets/models/horse/horse.glb") as PackedScene).instantiate() as Node3D
		horse.name = "StableHorse%d" % k
		horse.set_script(load("res://scripts/world/idle_anim.gd"))
		horse.transform = xf * Transform3D(Basis(Vector3.UP, PI * 0.5 if k == 0 else -PI * 0.5), Vector3(-2.2 + k * 3.6, 0, -0.4))
		parent.add_child(horse)
	_interact_body(parent, xf * T(-w * 0.5 + 0.8, 0, d * 0.5 - 0.4), Vector3(1.2, 1.8, 1.2), "res://scripts/world/service_point.gd",
		{"service": "stable", "town": town, "name": "StableService"})
	# arreios e ração (v0.7): cenoura, aveia, escova, selas, mantas e bardas
	box(b, "wood", Vector3(1.4, 0.95, 0.6), xf * T(w * 0.5 - 1.2, 0.47, d * 0.5 - 0.2))
	box(b, "clay", Vector3(0.5, 0.14, 0.38), xf * T(w * 0.5 - 1.4, 1.02, d * 0.5 - 0.2))
	_interact_body(parent, xf * T(w * 0.5 - 1.2, 0, d * 0.5 - 0.2), Vector3(1.4, 1.2, 0.8), "res://scripts/world/shop.gd",
		{"kind": "stable", "town": town, "name": "StableShop"})
	var spot: Vector3 = xf * Vector3(-0.6, 0, 0.2)
	return [spot, xf.basis.get_euler().y + PI * 0.5]


## Padaria: casa com forno de cúpula do lado de fora (fumaça), mesa de massa e banca de pão.
func bakery(b: Batch, parent: Node3D, origin: Transform3D, xf: Transform3D, town: String) -> Array:
	house(b, origin, xf, 7.0, 5.5, 1, "roof", false, "timber")
	var ov := xf * T(4.6, 0, 1.0)
	cyl(b, "stone", 1.3, 1.4, 0.8, ov * T(0, 0.4, 0), 14)
	var dome := SphereMesh.new()
	dome.radius = 1.2
	dome.height = 1.6
	dome.radial_segments = 14
	dome.rings = 6
	b.add(dome, ov * T(0, 0.85, 0), "adobe")
	box(b, "lamp_glow", Vector3(0.5, 0.4, 0.06), ov * T(0, 1.0, 1.15))
	cyl(b, "stone", 0.18, 0.2, 1.1, ov * T(0.5, 2.0, -0.5), 8)
	b.cols.append([Vector3(2.6, 1.8, 2.6), ov * T(0, 0.9, 0)])
	var smoke := CPUParticles3D.new()
	smoke.name = "OvenSmoke"
	var q := QuadMesh.new()
	q.size = Vector2(0.7, 0.7)
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.albedo_texture = _soft_tex()
	sm.albedo_color = Color(0.8, 0.8, 0.8, 0.22)
	q.material = sm
	smoke.mesh = q
	smoke.amount = 10
	smoke.lifetime = 4.0
	smoke.direction = Vector3(0.2, 1, 0)
	smoke.spread = 12.0
	smoke.initial_velocity_min = 0.6
	smoke.initial_velocity_max = 1.0
	smoke.gravity = Vector3(0.15, 0.05, 0)
	smoke.scale_amount_min = 0.8
	smoke.scale_amount_max = 2.2
	smoke.visibility_range_end = 120.0
	smoke.transform = ov * T(0.5, 2.6, -0.5)
	parent.add_child(smoke)
	box(b, "wood", Vector3(1.6, 0.85, 0.8), xf * T(4.4, 0.42, 3.0), true)
	var spot: Vector3 = ov * Vector3(0, 0, 1.9)
	return [spot, (ov.basis.get_euler().y) + PI]


## Armazém: galpão aberto com caixas e sacas (o carregador leva mercadoria até a feira).
func warehouse(b: Batch, xf: Transform3D) -> Vector3:
	house(b, Transform3D(), xf, 9.0, 6.0, 1, "slate", false, "stone")
	for k in 6:
		box(b, "wood", Vector3(0.8, 0.8, 0.8), xf * T(-3.0 + (k % 3) * 0.95, 0.4 + (k / 3) * 0.8, 4.0), true)
	for k in 4:
		cyl(b, "cream", 0.32, 0.38, 0.75, xf * T(1.6 + k * 0.7, 0.37, 4.2), 8)
	return xf * Vector3(-1.2, 0, 4.9)


## Torre de vigia na muralha (com um guarda lá em cima).
func watchtower(b: Batch, xf: Transform3D, h: float) -> Vector3:
	box(b, "stone", Vector3(4.2, h, 4.2), xf * T(0, h * 0.5, 0), true)
	for k in 4:
		var a := k * PI * 0.5
		var bb := Basis(Vector3.UP, a)
		for m in 3:
			box(b, "stone", Vector3(0.7, 0.8, 0.45), xf * Transform3D(bb, bb * Vector3(-1.4 + m * 1.4, h + 0.4, -1.95)))
	_roof(b, Vector3(4.6, 2.2, 4.6), xf * T(0, h + 2.4, 0), "roof")
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(0.18, 1.6, 0.18), xf * T(sx * 1.9, h + 0.8, sz * 1.9))
	return xf * Vector3(0, h + 0.05, 0)


# ================================================================ peças de trabalho e de luz

## Lampião num poste (a chama acende de noite; a luz de verdade só nos mais perto).
func lamp(b: Batch, parent: Node3D, pos: Vector3, wall := false) -> void:
	if not wall:
		box(b, "wood_dark", Vector3(0.14, 2.6, 0.14), T(pos.x, 1.3, pos.z))
		box(b, "wood_dark", Vector3(0.5, 0.1, 0.1), T(pos.x + 0.2, 2.55, pos.z))
	var l := Node3D.new()
	l.name = "Lamp%d" % parent.get_child_count()
	l.set_script(load("res://scripts/world/night_lamp.gd"))
	l.position = pos + (Vector3(0.42, 2.3, 0) if not wall else Vector3.ZERO)
	parent.add_child(l)
	var lb := Batch.new()
	box(lb, "metal", Vector3(0.22, 0.04, 0.22), T(0, 0.17, 0))
	box(lb, "metal", Vector3(0.18, 0.04, 0.18), T(0, -0.15, 0))
	flush(lb, l, "Cage", 120.0, false)
	var flame := MeshInstance3D.new()
	flame.name = "Flame"
	var fm := BoxMesh.new()
	fm.size = Vector3(0.14, 0.24, 0.14)
	fm.material = mats["lamp_glow"]
	flame.mesh = fm
	flame.visibility_range_end = 220.0
	l.add_child(flame)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color(1.0, 0.68, 0.35)
	light.light_energy = 1.5
	light.omni_range = 9.0
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	# some suave de longe: trocar qual lampião está aceso (só os 6 mais perto) não dá estalo
	light.distance_fade_enabled = true
	light.distance_fade_begin = 28.0
	light.distance_fade_length = 12.0
	l.add_child(light)


## Forja: fornalha de pedra com brasa, bigorna, barril d'água e ferramentas. Devolve o lugar
## onde o ferreiro trabalha [posição local, rumo].
func forge(b: Batch, parent: Node3D, xf: Transform3D) -> Array:
	box(b, "stone", Vector3(1.6, 1.0, 1.2), xf * T(-1.0, 0.5, -0.6), true)
	box(b, "stone", Vector3(0.9, 1.6, 0.9), xf * T(-1.0, 1.8, -0.8))
	box(b, "lamp_glow", Vector3(0.9, 0.1, 0.6), xf * T(-1.0, 1.02, -0.5))
	cyl(b, "metal", 0.18, 0.28, 0.55, xf * T(0.6, 0.28, 0.2), 8)
	box(b, "metal", Vector3(0.75, 0.18, 0.28), xf * T(0.6, 0.62, 0.2), true)
	cyl(b, "wood_dark", 0.3, 0.3, 0.7, xf * T(1.5, 0.35, -0.5), 10)
	cyl(b, "water", 0.26, 0.26, 0.02, xf * T(1.5, 0.71, -0.5), 10)
	var glow := OmniLight3D.new()
	glow.name = "ForgeGlow"
	glow.light_color = Color(1.0, 0.45, 0.15)
	glow.light_energy = 1.2
	glow.omni_range = 4.5
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = 30.0
	glow.distance_fade_length = 10.0
	glow.transform = xf * T(-1.0, 1.3, 0.0)
	parent.add_child(glow)
	var spot: Vector3 = xf * Vector3(0.6, 0, 1.05)
	return [spot, xf.basis.get_euler().y + PI]


## Pilha de lenha e um toco de rachar: lugar do lenhador.
func woodpile(b: Batch, xf: Transform3D) -> Array:
	for r in 3:
		for k in 4 - r:
			cyl(b, "wood", 0.17, 0.17, 1.6, xf * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-1.2, 0.17 + r * 0.3, -0.6 + k * 0.36 + r * 0.18)), 7)
	cyl(b, "wood", 0.3, 0.34, 0.5, xf * T(0.6, 0.25, 0.0), 9)
	b.cols.append([Vector3(1.8, 1.0, 1.6), xf * T(-1.2, 0.5, -0.1)])
	var spot: Vector3 = xf * Vector3(0.6, 0, 0.75)
	return [spot, xf.basis.get_euler().y + PI]


## Fogueira com caldeirão no tripé: lugar da cozinheira (e da roda de conversa à noite).
func cookfire(b: Batch, parent: Node3D, xf: Transform3D) -> Array:
	for k in 8:
		var a := k * TAU / 8.0
		box(b, "stone", Vector3(0.3, 0.2, 0.25), xf * Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * 0.55, 0.1, sin(a) * 0.55)))
	for k in 3:
		var a := k * TAU / 3.0
		box(b, "wood_dark", Vector3(0.06, 1.5, 0.06), xf * Transform3D(Basis(Vector3(cos(a), 0, sin(a)).cross(Vector3.UP).normalized(), 0.3),
			Vector3(cos(a) * 0.5, 0.7, sin(a) * 0.5)))
	cyl(b, "metal", 0.28, 0.22, 0.32, xf * T(0, 0.62, 0), 10)
	var l := Node3D.new()
	l.name = "CookFire"
	l.set_script(load("res://scripts/world/night_lamp.gd"))
	l.set("always", true)
	l.transform = xf * T(0, 0.2, 0)
	parent.add_child(l)
	var flame := MeshInstance3D.new()
	flame.name = "Flame"
	var fm := QuadMesh.new()
	fm.size = Vector2(0.5, 0.7)
	fm.material = mats["flame_soft"]
	flame.mesh = fm
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.position.y = 0.3
	flame.visibility_range_end = 150.0
	l.add_child(flame)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color(1.0, 0.6, 0.28)
	light.light_energy = 1.4
	light.omni_range = 7.0
	l.add_child(light)
	var spot: Vector3 = xf * Vector3(0, 0, 1.2)
	return [spot, xf.basis.get_euler().y + PI]


## Vida das ruas: frente de casa para varrer, varal com roupa balançando no vento e uma casa em
## conserto (escada e tábuas). Usa um sorteio próprio (não mexe no resto do traçado da vila).
func _street_life(b: Batch, s: Node3D, occ: Array, R: float, spots: Dictionary) -> void:
	var drng := RandomNumberGenerator.new()
	drng.seed = hash(String(s.get("place_name"))) + 991
	if _homes.size() > 2:
		var door: Vector3 = _homes[drng.randi() % _homes.size()]
		var out := Vector2(door.x, door.z).normalized()
		spots["sweep"] = [door + Vector3(out.x, 0, out.y) * 0.6, atan2(out.x, out.y)]
		var door2: Vector3 = _homes[(drng.randi() + 1) % _homes.size()]
		var side := Vector2(-door2.z, door2.x).normalized() * 2.2
		var rp := door2 + Vector3(side.x, 0, side.y)
		var yaw := atan2(-door2.x, -door2.z)
		# escada encostada e tábuas no chão
		box(b, "wood", Vector3(0.06, 3.2, 0.06), T(rp.x - 0.25, 1.5, rp.z) * Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3.ZERO))
		box(b, "wood", Vector3(0.06, 3.2, 0.06), T(rp.x + 0.25, 1.5, rp.z) * Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3.ZERO))
		for k in 7:
			box(b, "wood", Vector3(0.5, 0.04, 0.04), T(rp.x, 0.3 + k * 0.42, rp.z - 0.08 - k * 0.1))
		for k in 3:
			box(b, "planks", Vector3(2.0, 0.04, 0.22), T(rp.x + 1.0, 0.04 + k * 0.045, rp.z + 0.6 + k * 0.05, 0.1 * k))
		spots["repair"] = [rp + Vector3(0, 0, 0.9), yaw + PI]
	# varal
	for tryk in 40:
		var a := drng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * drng.randf_range(R * 0.35, R * 0.8)
		if not _free(occ, p, 2.8):
			continue
		occ.append([p, 2.8])
		var yaw2 := drng.randf() * TAU
		var lx := T(p.x, 0, p.y, yaw2)
		for sx: float in [-1.8, 1.8]:
			box(b, "wood_dark", Vector3(0.1, 2.0, 0.1), lx * T(sx, 1.0, 0))
		box(b, "wood_dark", Vector3(3.6, 0.015, 0.015), lx * T(0, 1.9, 0))
		var line := Node3D.new()
		line.name = "Laundry"
		line.transform = lx
		s.add_child(line)
		var cols := [Color(0.88, 0.85, 0.78), Color(0.55, 0.3, 0.25), Color(0.3, 0.38, 0.55), Color(0.85, 0.8, 0.6)]
		for k in 4:
			var cloth := MeshInstance3D.new()
			cloth.name = "Cloth%d" % k
			var pm := PlaneMesh.new()
			pm.size = Vector2(0.6, 0.75)
			pm.subdivide_width = 3
			pm.subdivide_depth = 5
			pm.orientation = PlaneMesh.FACE_Z
			cloth.mesh = pm
			var sm := ShaderMaterial.new()
			sm.shader = load("res://shaders/cloth_sway.gdshader")
			sm.set_shader_parameter("color", cols[k])
			sm.set_shader_parameter("phase", float(k) * 1.7)
			cloth.material_override = sm
			cloth.position = Vector3(-1.2 + k * 0.8, 1.9 - 0.375, 0)
			cloth.visibility_range_end = 90.0
			line.add_child(cloth)
		spots["laundry"] = [Vector3(p.x, 0, p.y) + Basis(Vector3.UP, yaw2) * Vector3(0.2, 0, 0.75), yaw2 + PI]
		break
	# casas de família com interior (uma na vila, duas na cidade)
	var fams: Array = []
	var want := 2 if s.get("kind") == "city" else 1
	for tryk in 80:
		if fams.size() >= want:
			break
		var a := drng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * drng.randf_range(R * 0.3, R * 0.75)
		if not _free(occ, p, 4.8):
			continue
		occ.append([p, 4.8])
		var yaw3 := atan2(-p.x, -p.y)
		var hl := open_home(b, s, T(p.x, 0, p.y, yaw3), ["Silva", "Souza", "Ferreira", "Moura", "Pires"][drng.randi() % 5])
		fams.append([s.get_path_to(hl), T(p.x, 0, p.y, yaw3) * Vector3(0, 0, 4.0)])
	spots["families"] = fams


## Casa de família COM INTERIOR (dá para entrar): porta de verdade, lareira acesa com panela,
## mesa com duas cadeiras de verdade, duas camas (onde os moradores dormem), prateleiras com
## potes, baú, tapete, vassoura, ervas penduradas, velas, ferramentas na parede.
func open_home(b: Batch, parent: Node3D, xf: Transform3D, family: String) -> Node3D:
	var w := 6.4
	var d := 5.2
	var H := 2.9
	var hx := w * 0.5
	var hz := d * 0.5
	var t := 0.25
	var wall := "plaster" if _style in ["timber", "stone", "snow"] else ("adobe" if _style == "desert" else "whitewash")
	if _style == "stone":
		wall = "stone"
	var shell := Batch.new()   # casca própria (ver tavern)
	b = shell
	box(b, wall, Vector3(w, H, t), xf * T(0, H * 0.5, -hz), true)
	box(b, wall, Vector3(t, H, d), xf * T(-hx, H * 0.5, 0), true)
	box(b, wall, Vector3(t, H, d), xf * T(hx, H * 0.5, 0), true)
	var dw := 1.0
	var side := (w - dw) * 0.5
	box(b, wall, Vector3(side, H, t), xf * T(-hx + side * 0.5, H * 0.5, hz), true)
	box(b, wall, Vector3(side, H, t), xf * T(hx - side * 0.5, H * 0.5, hz), true)
	box(b, wall, Vector3(dw, H - 2.15, t), xf * T(0, 2.15 + (H - 2.15) * 0.5, hz), true)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			box(b, "wood_dark", Vector3(0.22, H, 0.22), xf * T(sx * hx, H * 0.5, sz * hz))
		box(b, "window", Vector3(0.8, 0.8, 0.06), xf * T(sx * 1.9, 1.6, hz + 0.14))
		box(b, "glass_in", Vector3(0.8, 0.8, 0.04), xf * T(sx * 1.9, 1.6, hz - 0.14))
	box(b, "planks", Vector3(w - 0.2, 0.1, d - 0.2), xf * T(0, 0.05, 0))
	box(b, "wood_dark", Vector3(w, 0.16, d), xf * T(0, H + 0.08, 0))
	for k in 3:
		box(b, "wood_dark", Vector3(0.18, 0.2, d - 0.3), xf * T(-2.0 + k * 2.0, H - 0.12, 0))
	var roof := "thatch" if _style in ["timber", "planks"] else ("slate" if _style in ["stone", "snow"] else "roof")
	if _style == "desert":
		box(b, "adobe", Vector3(w + 0.3, 0.4, d + 0.3), xf * T(0, H + 0.3, 0))
	else:
		_roof(b, Vector3(w + 0.9, 2.2, d + 0.9), xf * T(0, H + 1.1, 0), roof)
	box(b, "stone", Vector3(0.8, 2.6, 0.8), xf * T(2.4, H + 0.8, -2.1))
	_chimneys.append(xf * Vector3(2.4, H + 2.2, -2.1))
	b.cols.append([Vector3(w, 0.4, d), xf * T(0, H + 0.3, 0)])
	house_count += 1
	b = Batch.new()   # miolo da casa: malha própria, só de perto
	# lareira com panela
	box(b, "stone", Vector3(1.5, 1.2, 0.7), xf * T(2.25, 0.6, -2.15), true)
	box(b, "lamp_glow", Vector3(0.7, 0.1, 0.35), xf * T(2.25, 0.22, -1.85))
	cyl(b, "metal", 0.2, 0.16, 0.24, xf * T(2.25, 0.42, -1.85), 10)
	box(b, "wood_dark", Vector3(1.6, 0.08, 0.25), xf * T(2.25, 1.25, -2.0))
	cyl(b, "clay", 0.07, 0.06, 0.16, xf * T(1.8, 1.37, -2.0), 8)
	cyl(b, "copper", 0.07, 0.07, 0.12, xf * T(2.6, 1.35, -2.0), 8)
	var fl := OmniLight3D.new()
	fl.name = "HomeFire"
	fl.light_color = Color(1.0, 0.55, 0.25)
	fl.light_energy = 1.0
	fl.omni_range = 5.5
	fl.distance_fade_enabled = true
	fl.distance_fade_begin = 25.0
	fl.distance_fade_length = 8.0
	fl.transform = xf * T(2.25, 0.8, -1.4)
	_inside_light(fl)
	parent.add_child(fl)
	var warm := Node3D.new()
	warm.name = "HomeWarm"
	warm.add_to_group("warm_spots")
	warm.transform = xf * T(2.25, 0.4, -1.2)
	parent.add_child(warm)
	parent.add_child(_steam(xf * T(2.25, 0.6, -1.85)))
	# mesa e duas cadeiras de verdade
	var tp := Vector3(-0.5, 0, 0.1)
	box(b, "wood", Vector3(0.95, 0.06, 0.95), xf * T(tp.x, 0.75, tp.z))
	for sx: float in [-0.38, 0.38]:
		for sz: float in [-0.38, 0.38]:
			box(b, "wood_dark", Vector3(0.06, 0.72, 0.06), xf * T(tp.x + sx, 0.36, tp.z + sz))
	b.cols.append([Vector3(0.95, 0.8, 0.95), xf * T(tp.x, 0.4, tp.z)])
	_candle(parent, xf * Vector3(tp.x - 0.2, 0.78, tp.z + 0.05), true)
	var hl := HomeLife.new()
	hl.name = "HomeLife_" + family
	hl.family = family
	hl.transform = xf
	parent.add_child(hl)
	var seat_paths: Array[NodePath] = []
	for k in 2:
		var yaw := PI * 0.5 + k * PI     # cadeiras dos lados da mesa (leste e oeste)
		var dir := Vector3(sin(yaw), 0, cos(yaw))
		var st := Seat.new()
		st.name = "HomeSeat_%s%d" % [family, k]
		st.place = "home"
		st.table_center = Vector3(0, 0, -0.75)
		st.transform = xf * Transform3D(Basis(Vector3.UP, yaw), tp + dir * 0.75)
		parent.add_child(st)
		seat_paths.append(hl.get_path_to(st))
	hl.seats = seat_paths
	# duas camas (encostadas no fundo e na parede esquerda)
	var bed_paths: Array[NodePath] = []
	var bed_xfs := [T(-1.9, 0, -1.95, PI), T(-2.6, 0, 1.2, -PI * 0.5)]
	for k in 2:
		var bx: Transform3D = xf * bed_xfs[k]
		_bed_visual(b, bx, 1 if k == 0 else 0)
		var bed := Bed.new()
		bed.name = "HomeBed_%s%d" % [family, k]
		bed.tier = 1 if k == 0 else 0
		bed.owner_name = family
		bed.transform = bx
		parent.add_child(bed)
		var bcs := CollisionShape3D.new()
		bcs.name = "Shape"
		var bbs := BoxShape3D.new()
		bbs.size = Vector3(2.0, 0.55, 1.0)
		bcs.shape = bbs
		bcs.position.y = 0.27
		bed.add_child(bcs)
		bed_paths.append(hl.get_path_to(bed))
	hl.beds = bed_paths
	# prateleira, baú, tapete, vassoura, ervas, ferramentas
	box(b, "wood_dark", Vector3(0.3, 0.05, 1.4), xf * T(hx - 0.3, 1.5, 0.6))
	box(b, "wood_dark", Vector3(0.3, 0.05, 1.4), xf * T(hx - 0.3, 1.1, 0.6))
	for k in 4:
		cyl(b, ["clay", "copper", "linen", "clay"][k], 0.07, 0.08, 0.16 + 0.04 * (k % 2), xf * T(hx - 0.3, 1.6, 0.1 + k * 0.32), 8)
		box(b, ["bread", "crop", "linen", "food_meat"][k], Vector3(0.16, 0.1, 0.14), xf * T(hx - 0.3, 1.18, 0.1 + k * 0.32))
	_chest_decor(b, xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(hx - 0.45, 0, 1.8)))
	box(b, "rug_red" if family.length() % 2 == 0 else "rug_green", Vector3(1.8, 0.012, 1.3), xf * T(-0.5, 0.11, 0.1))
	box(b, "wood", Vector3(0.04, 1.3, 0.04), xf * Transform3D(Basis(Vector3.BACK, 0.18), Vector3(1.2, 0.65, hz - 0.25)))
	box(b, "straw", Vector3(0.22, 0.12, 0.1), xf * T(1.08, 0.08, hz - 0.25))
	for k in 3:
		box(b, "vines", Vector3(0.12, 0.3, 0.06), xf * T(0.6 + k * 0.4, H - 0.45, -hz + 0.2))
	box(b, "metal", Vector3(0.05, 0.6, 0.05), xf * Transform3D(Basis(Vector3.BACK, 0.3), Vector3(-hx + 0.2, 1.6, -0.6)))
	box(b, "wood", Vector3(0.04, 0.9, 0.04), xf * Transform3D(Basis(Vector3.BACK, -0.3), Vector3(-hx + 0.2, 1.4, -0.2)))
	flush(b, parent, "HomeInside_" + family, INSIDE_VIS)
	b = shell
	# porta de verdade
	var door := AnimatableBody3D.new()
	door.name = "HomeDoor_" + family
	door.set_script(load("res://scripts/world/door.gd"))
	door.transform = xf * T(-dw * 0.5, 0, hz)
	door.collision_layer = 1 | 4
	door.collision_mask = 0
	parent.add_child(door)
	var cs := CollisionShape3D.new()
	cs.name = "Collision"
	var bs := BoxShape3D.new()
	bs.size = Vector3(dw - 0.04, 2.1, 0.07)
	cs.shape = bs
	cs.position = Vector3(dw * 0.5, 1.05, 0)
	door.add_child(cs)
	var lb := Batch.new()
	box(lb, "wood_dark", Vector3(dw - 0.04, 2.1, 0.06), T(dw * 0.5, 1.05, 0))
	for k in 3:
		box(lb, "wood", Vector3(dw - 0.1, 0.08, 0.08), T(dw * 0.5, 0.35 + k * 0.7, 0.03))
	flush(lb, door, "Mesh", 60.0, true)
	hl.door_path = hl.get_path_to(door)
	hl.door_out = Vector3(0, 0, hz + 0.9)
	hl.door_in = Vector3(0, 0, hz - 0.8)
	hl.stove = Vector3(2.25, 0, -1.0)
	hl.stove_yaw = 0.0
	var zone := Area3D.new()
	zone.name = "HomeIndoor_" + family
	zone.set_script(load("res://scripts/world/indoor_zone.gd"))
	zone.collision_layer = 8
	zone.collision_mask = 2
	zone.transform = xf * T(0, 1.3, 0)
	parent.add_child(zone)
	var zs := CollisionShape3D.new()
	zs.name = "Shape"
	var zb := BoxShape3D.new()
	zb.size = Vector3(w - 0.6, 2.4, d - 0.6)
	zs.shape = zb
	zone.add_child(zs)
	var sign := Label3D.new()
	sign.name = "HomeSign_" + family
	sign.text = "Casa dos " + family
	sign.font_size = 40
	sign.pixel_size = 0.004
	sign.outline_size = 8
	sign.modulate = Color(0.95, 0.9, 0.75)
	sign.transform = xf * T(0, 2.45, hz + 0.18)
	sign.visibility_range_end = 25.0
	parent.add_child(sign)
	_map_rect(parent.transform, xf, w + 0.8, d + 0.8, _roof_map_color(roof))
	hl.nav = PackedVector3Array([Vector3(-1.6, 0, 0.9), Vector3(1.2, 0, 0.9), Vector3(-1.6, 0, -0.8), Vector3(1.0, 0, -0.9)])
	flush(shell, parent, "HomeShell_" + family, 750.0)
	return hl


## Fumaça das chaminés da vila: um emissor só (pontos = topos das chaminés), fumaça clara e
## lenta que o vento leva; some de longe.
func _smoke(parent: Node3D, pts: PackedVector3Array) -> void:
	if pts.is_empty():
		return
	var use := PackedVector3Array()
	for k in pts.size():
		if k % 2 == 0 or pts.size() < 12:
			use.append(pts[k])
	var p := CPUParticles3D.new()
	p.name = "ChimneySmoke"
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	p.emission_points = use
	p.amount = mini(use.size() * 5, 140)
	p.lifetime = 7.0
	p.direction = Vector3(0.25, 1, 0.1)
	p.spread = 10.0
	p.initial_velocity_min = 0.45
	p.initial_velocity_max = 0.8
	p.gravity = Vector3(0.18, 0.06, 0.05)
	p.damping_min = 0.05
	p.damping_max = 0.1
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.8))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(0.75, 0.74, 0.72, 0.32))
	grad.set_color(1, Color(0.8, 0.8, 0.8, 0.0))
	p.color_ramp = grad
	var q := QuadMesh.new()
	q.size = Vector2(0.7, 0.7)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_tex()
	q.material = m
	p.mesh = q
	p.visibility_range_end = 260.0
	p.local_coords = false
	parent.add_child(p)


## Taverna e hospedaria (dois andares, com interior completo):
##   térreo — salão com balcão, prateleiras de canecas/garrafas/pratos, barris com torneira, cozinha
##            (fogão com caldeirão fumegando, mesa de preparo, panelas penduradas, sacos), lareira,
##            três mesas com quatro cadeiras DE VERDADE cada (Seat), canto do menestrel, balcão do
##            hospedeiro, tapetes, tapeçarias, velas, escada para o andar de cima;
##   em cima — corredor e três quartos de níveis diferentes (simples, comum, suíte), cada um com
##            porta de verdade (trancada até alugar), cama onde dá para deitar, móveis e objetos.
## O atendimento (garçom, fregueses) fica em TavernService; os quartos em InnService.
func tavern(b: Batch, parent: Node3D, origin: Transform3D, xf: Transform3D, town: String) -> Dictionary:
	var w := 12.0
	var d := 9.0
	var H1 := 3.3          # pé-direito do salão
	var FL := 3.45         # piso do andar de cima
	var H := 6.3
	var wall := "plaster" if _style == "timber" else ("adobe" if _style == "desert" else ("whitewash" if _style == "coast" else "stone"))
	if _style == "snow":
		wall = "stone"
	var t := 0.35
	var hx := w * 0.5
	var hz := d * 0.5
	var drng := RandomNumberGenerator.new()
	drng.seed = hash(town) + 77
	# a casca da taverna tem malha própria (fora da camada da cidade): as luzes de dentro iluminam
	# as paredes e o piso por dentro
	var shell := Batch.new()
	b = shell
	# ---- paredes de fora (porta na frente, +z)
	box(b, wall, Vector3(w, H, t), xf * T(0, H * 0.5, -hz), true)
	box(b, wall, Vector3(t, H, d), xf * T(-hx, H * 0.5, 0), true)
	box(b, wall, Vector3(t, H, d), xf * T(hx, H * 0.5, 0), true)
	var door_w := 1.8
	var left := (w - door_w) * 0.5
	box(b, wall, Vector3(left, H, t), xf * T(-hx + left * 0.5, H * 0.5, hz), true)
	box(b, wall, Vector3(left, H, t), xf * T(hx - left * 0.5, H * 0.5, hz), true)
	box(b, wall, Vector3(door_w, H - 2.5, t), xf * T(0, 2.5 + (H - 2.5) * 0.5, hz), true)
	box(b, "wood_dark", Vector3(door_w + 0.3, 0.22, t + 0.1), xf * T(0, 2.5, hz))
	for sx: float in [-1.0, 1.0]:
		box(b, "wood_dark", Vector3(0.2, 2.5, t + 0.1), xf * T(sx * (door_w * 0.5 + 0.1), 1.25, hz))
	# vigas de fora marcando os dois andares
	for z: float in [hz + 0.02, -hz - 0.02]:
		box(b, "wood_dark", Vector3(w + 0.1, 0.22, 0.12), xf * T(0, FL - 0.1, z))
	# janelas: térreo e andar de cima (uma por quarto na frente, corredor atrás)
	for sx: float in [-1.0, 1.0]:
		for z in [hz + 0.2, -hz - 0.2]:
			box(b, "window", Vector3(1.0, 1.0, 0.06), xf * T(sx * w * 0.3, 2.0, z))
			box(b, "glass_in", Vector3(1.0, 1.0, 0.04), xf * T(sx * w * 0.3, 2.0, z - signf(z) * 0.4))
	for x: float in [-3.0, 0.3, 3.9]:
		box(b, "window", Vector3(0.9, 0.9, 0.06), xf * T(x, FL + 1.5, hz + 0.2))
		box(b, "glass_in", Vector3(0.9, 0.9, 0.04), xf * T(x, FL + 1.5, hz - 0.2))
	for x: float in [-4.0, 2.0]:
		box(b, "window", Vector3(0.8, 0.8, 0.06), xf * T(x, FL + 1.6, -hz - 0.2))
		box(b, "glass_in", Vector3(0.8, 0.8, 0.04), xf * T(x, FL + 1.6, -hz + 0.2))
	# ---- pisos, teto do salão (= piso de cima, com vão da escada), telhado
	box(b, "planks", Vector3(w - 0.2, 0.12, d - 0.2), xf * T(0, 0.06, 0))
	var well_x0 := -hx + 0.15
	var well_x1 := -4.65
	var well_z0 := -2.4
	var well_z1 := 3.25
	# piso de cima em pedaços em volta do vão da escada
	box(b, "planks", Vector3(hx - well_x1, 0.15, d - 0.3), xf * T((well_x1 + hx) * 0.5, FL - 0.075, 0), true)
	box(b, "planks", Vector3(well_x1 - well_x0, 0.15, well_z0 + hz - 0.15), xf * T((well_x0 + well_x1) * 0.5, FL - 0.075, (-hz + 0.15 + well_z0) * 0.5), true)
	box(b, "planks", Vector3(well_x1 - well_x0, 0.15, hz - 0.15 - well_z1), xf * T((well_x0 + well_x1) * 0.5, FL - 0.075, (well_z1 + hz - 0.15) * 0.5), true)
	for k in 5:
		box(b, "wood_dark", Vector3(0.22, 0.24, d - 0.4), xf * T(-hx + 1.6 + k * 2.3, FL - 0.27, 0))
	box(b, "wood_dark", Vector3(w, 0.2, d), xf * T(0, H + 0.1, 0))
	if _style == "desert":
		box(b, "adobe", Vector3(w + 0.3, 0.5, d + 0.3), xf * T(0, H + 0.35, 0))
	else:
		_roof(b, Vector3(d + 1.2, 3.2, w + 1.0), xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, H + 1.8, 0)),
			"slate" if _style in ["stone", "snow"] else "roof")
		# chaminés (lareira e fogão)
		box(b, "stone", Vector3(0.9, 3.6, 0.9), xf * T(hx - 0.7, H + 1.5, -1.0))
		box(b, "stone", Vector3(0.7, 3.0, 0.7), xf * T(hx - 1.2, H + 1.2, -3.6))
		_chimneys.append(xf * Vector3(hx - 0.7, H + 3.4, -1.0))
		_chimneys.append(xf * Vector3(hx - 1.2, H + 2.8, -3.6))
	b.cols.append([Vector3(w, 0.5, d), xf * T(0, H + 0.4, 0)])
	# ---- daqui para baixo é o MIOLO (móveis, escada, objetos): malhas próprias, só desenhadas de
	# perto (antes ia junto com a cidade inteira e era desenhado de qualquer lugar), e cada andar
	# recebe só as luzes dele (no celular cada malha aceita até 8 luzes; com a cidade toda numa
	# malha só, as luzes "piscavam" escolhidas ao acaso)
	b = Batch.new()
	# ---- escada (encostada na parede esquerda, sobe da frente para o fundo)
	var steps := 18
	var run := well_z1 - well_z0
	for k in steps:
		var zz := well_z1 - (k + 0.5) * run / steps
		var yy := (k + 1) * FL / steps
		box(b, "wood", Vector3(1.1, 0.06, run / steps + 0.04), xf * T(-5.25, yy - 0.03, zz))
		box(b, "wood_dark", Vector3(1.1, yy, 0.04), xf * T(-5.25, yy * 0.5, zz + run / steps * 0.5))
	# degraus de verdade para os pés (StairZone): sobe da frente para o fundo
	var tsz := StairZone.new()
	tsz.name = "TavernStairs"
	tsz.rise = FL / steps
	tsz.run = run / steps
	tsz.steps = steps
	tsz.width = 1.1
	tsz.transform = xf * T(-5.25, 0, well_z1, PI)
	parent.add_child(tsz)
	# rampa invisível de colisão (subida suave) e corrimão do lado aberto
	var slope := atan2(FL, run)
	var ramp_len := sqrt(run * run + FL * FL)
	b.cols.append([Vector3(1.1, 0.1, ramp_len), xf * Transform3D(Basis(Vector3.RIGHT, slope), Vector3(-5.25, FL * 0.5 - 0.02, (well_z0 + well_z1) * 0.5))])
	for k in 6:
		var zz := well_z1 - k * run / 5.0
		var yy := FL * float(k) / 5.0
		box(b, "wood_dark", Vector3(0.07, 0.95, 0.07), xf * T(-4.68, yy + 0.47, zz))
	box(b, "wood", Vector3(0.08, 0.08, ramp_len), xf * Transform3D(Basis(Vector3.RIGHT, slope), Vector3(-4.68, FL * 0.5 + 0.95, (well_z0 + well_z1) * 0.5)))
	# guarda-corpo em volta do vão, lá em cima
	box(b, "wood", Vector3(0.08, 0.08, well_z1 - well_z0), xf * T(well_x1 + 0.04, FL + 0.95, (well_z0 + well_z1) * 0.5))
	box(b, "wood", Vector3(well_x1 - well_x0, 0.08, 0.08), xf * T((well_x0 + well_x1) * 0.5, FL + 0.95, well_z1))
	b.cols.append([Vector3(0.1, 1.0, well_z1 - well_z0), xf * T(well_x1 + 0.04, FL + 0.5, (well_z0 + well_z1) * 0.5)])
	b.cols.append([Vector3(well_x1 - well_x0, 1.0, 0.1), xf * T((well_x0 + well_x1) * 0.5, FL + 0.5, well_z1)])
	# ---- balcão, prateleiras e barris (bebida)
	box(b, "wood", Vector3(4.0, 1.05, 0.7), xf * T(-1.0, 0.52, -2.6), true)
	box(b, "wood_dark", Vector3(4.2, 0.08, 0.8), xf * T(-1.0, 1.07, -2.6))
	for k in 4:
		cyl(b, "wood_dark", 0.05, 0.045, 0.11, xf * T(-2.6 + k * 0.35, 1.17, -2.7), 8)   # canecas no balcão
	for r in 3:
		box(b, "wood_dark", Vector3(3.8, 0.06, 0.35), xf * T(-1.0, 1.45 + r * 0.55, -hz + 0.35))
		for k in 9:
			var key: String = ["window", "shutter_blue", "wood_dark", "cream"][(k + r) % 4]
			if (k + r) % 3 == 0:
				cyl(b, "clay", 0.12, 0.12, 0.03, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-2.7 + k * 0.42, 1.62 + r * 0.55, -hz + 0.42)), 10)
			else:
				cyl(b, key, 0.05, 0.065, 0.26 if key != "wood_dark" else 0.12, xf * T(-2.7 + k * 0.42, 1.6 + r * 0.55, -hz + 0.35), 7)
	for k in 3:
		var bz := -hz + 0.75 + (k % 2) * 0.82
		cyl(b, "wood_dark", 0.38, 0.38, 0.9, xf * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-4.7, 0.5 + (k / 2) * 0.75, bz)), 10)
		box(b, "metal", Vector3(0.12, 0.05, 0.05), xf * T(-4.2, 0.5 + (k / 2) * 0.75, bz))   # torneira
		cyl(b, "metal", 0.39, 0.39, 0.05, xf * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-4.95, 0.5 + (k / 2) * 0.75, bz)), 10)
	b.cols.append([Vector3(1.2, 1.5, 1.8), xf * T(-4.9, 0.75, -hz + 1.15)])
	# ---- cozinha (fundo à direita): fogão com caldeirão, mesa de preparo, panelas, sacos
	box(b, "stone", Vector3(1.4, 0.75, 0.9), xf * T(4.55, 0.38, -3.75), true)
	box(b, "stone", Vector3(1.4, 2.6, 0.3), xf * T(4.55, 2.0, -4.15))
	box(b, "lamp_glow", Vector3(0.7, 0.08, 0.5), xf * T(4.55, 0.78, -3.7))
	cyl(b, "metal", 0.3, 0.24, 0.36, xf * T(4.55, 1.0, -3.7), 12)
	cyl(b, "food_stew", 0.27, 0.27, 0.02, xf * T(4.55, 1.17, -3.7), 12)
	box(b, "wood", Vector3(1.6, 0.08, 0.7), xf * T(2.4, 0.85, -3.85))
	for sx: float in [-0.7, 0.7]:
		for sz: float in [-0.3, 0.3]:
			box(b, "wood_dark", Vector3(0.07, 0.85, 0.07), xf * T(2.4 + sx, 0.42, -3.85 + sz))
	b.cols.append([Vector3(1.6, 0.9, 0.7), xf * T(2.4, 0.45, -3.85)])
	box(b, "bread", Vector3(0.28, 0.12, 0.16), xf * T(2.0, 0.95, -3.8))
	box(b, "bread", Vector3(0.24, 0.11, 0.15), xf * T(2.3, 0.95, -3.95))
	cyl(b, "food_meat", 0.08, 0.1, 0.25, xf * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(2.8, 0.95, -3.75)), 8)
	box(b, "crop", Vector3(0.3, 0.06, 0.2), xf * T(2.9, 0.92, -3.95))
	box(b, "metal", Vector3(0.03, 0.01, 0.25), xf * T(2.55, 0.9, -3.7))   # faca
	box(b, "wood_dark", Vector3(3.2, 0.1, 0.1), xf * T(3.3, 2.75, -3.2))   # trave das panelas
	for k in 4:
		box(b, "wood_dark", Vector3(0.01, 0.4, 0.01), xf * T(2.1 + k * 0.7, 2.5, -3.2))
		if k % 2 == 0:
			cyl(b, "copper", 0.14, 0.11, 0.16, xf * T(2.1 + k * 0.7, 2.25, -3.2), 10)
		else:
			cyl(b, "food_meat", 0.07, 0.11, 0.35, xf * T(2.1 + k * 0.7, 2.2, -3.2), 8)
	for k in 3:
		cyl(b, "linen", 0.2, 0.25, 0.55, xf * T(5.4, 0.28, -2.0 + k * 0.45), 8)
	var hearth_l := OmniLight3D.new()
	hearth_l.name = "Stove"
	hearth_l.light_color = Color(1.0, 0.55, 0.22)
	hearth_l.light_energy = 1.0
	hearth_l.omni_range = 4.0
	hearth_l.distance_fade_enabled = true
	hearth_l.distance_fade_begin = 28.0
	hearth_l.distance_fade_length = 8.0
	hearth_l.transform = xf * T(4.55, 1.2, -3.2)
	_inside_light(hearth_l)
	parent.add_child(hearth_l)
	parent.add_child(_steam(xf * T(4.55, 1.25, -3.7)))
	var stove := Node3D.new()
	stove.name = "StoveWarm"
	stove.add_to_group("warm_spots")
	stove.transform = xf * T(4.55, 0.5, -3.2)
	parent.add_child(stove)
	# ---- lareira acesa
	box(b, "stone", Vector3(2.4, 2.6, 0.9), xf * T(hx - 0.6, 1.3, -1.0), true)
	box(b, "window", Vector3(1.2, 0.9, 0.1), xf * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(hx - 1.06, 0.55, -1.0)))
	box(b, "lamp_glow", Vector3(0.12, 0.35, 0.8), xf * T(hx - 1.12, 0.3, -1.0))
	box(b, "wood_dark", Vector3(0.25, 0.12, 1.4), xf * T(hx - 1.85, 2.0, -1.0))   # consolo com objetos
	cyl(b, "clay", 0.08, 0.06, 0.2, xf * T(hx - 1.85, 2.16, -1.4), 8)
	cyl(b, "copper", 0.06, 0.06, 0.25, xf * T(hx - 1.85, 2.18, -0.6), 8)
	var fire := OmniLight3D.new()
	fire.name = "Hearth"
	fire.light_color = Color(1.0, 0.58, 0.25)
	fire.light_energy = 1.6
	fire.omni_range = 9.0
	fire.distance_fade_enabled = true
	fire.distance_fade_begin = 35.0
	fire.distance_fade_length = 10.0
	fire.transform = xf * T(hx - 1.8, 1.2, -1.0)
	_inside_light(fire)
	parent.add_child(fire)
	# lustre de ferro com velas no meio do salão
	cyl(b, "metal", 0.55, 0.55, 0.05, xf * T(0.0, FL - 0.9, 0.6), 14)
	for k in 4:
		box(b, "metal", Vector3(0.02, 0.6, 0.02), xf * Transform3D(Basis(Vector3.UP, k * PI * 0.5) * Basis(Vector3.BACK, 0.65), Vector3(0, FL - 0.62, 0.6)))
		cyl(b, "cream", 0.025, 0.025, 0.12, xf * T(cos(k * PI * 0.5) * 0.5, FL - 0.82, 0.6 + sin(k * PI * 0.5) * 0.5), 6)
		box(b, "lamp_glow", Vector3(0.025, 0.05, 0.025), xf * T(cos(k * PI * 0.5) * 0.5, FL - 0.73, 0.6 + sin(k * PI * 0.5) * 0.5))
	var ch := OmniLight3D.new()
	ch.name = "Chandelier"
	ch.light_color = Color(1.0, 0.72, 0.42)
	ch.light_energy = 1.3
	ch.omni_range = 8.0
	ch.distance_fade_enabled = true
	ch.distance_fade_begin = 30.0
	ch.distance_fade_length = 8.0
	ch.transform = xf * T(0.0, FL - 1.0, 0.6)
	_inside_light(ch)
	parent.add_child(ch)
	var hw := Node3D.new()
	hw.name = "HearthWarm"
	hw.add_to_group("warm_spots")
	hw.transform = xf * T(hx - 2.0, 0.5, -1.0)
	parent.add_child(hw)
	# ---- tapetes, tapeçarias, escudo na parede, chifres
	box(b, "rug_red", Vector3(2.6, 0.015, 1.6), xf * T(2.4, 0.13, 1.4))
	box(b, "rug_green", Vector3(2.4, 0.015, 1.5), xf * T(-2.6, 0.13, 0.2))
	box(b, "tapestry_red", Vector3(1.6, 1.4, 0.04), xf * T(1.8, 2.1, -hz + 0.2))
	box(b, "wood_dark", Vector3(1.8, 0.05, 0.05), xf * T(1.8, 2.82, -hz + 0.22))
	box(b, "tapestry_blue", Vector3(0.04, 1.3, 1.5), xf * T(hx - 0.2, 2.0, 2.2))
	cyl(b, "wood", 0.36, 0.36, 0.05, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-1.0, 2.45, hz - 0.22)), 12)
	cyl(b, "metal", 0.08, 0.08, 0.06, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-1.0, 2.45, hz - 0.25)), 8)
	for sx: float in [-1.0, 1.0]:
		box(b, "bone", Vector3(0.05, 0.4, 0.05), xf * Transform3D(Basis(Vector3.BACK, sx * 0.6), Vector3(3.0 + sx * 0.15, 2.7, hz - 0.22)))
	# ---- mesas e cadeiras de verdade (3 mesas x 4 cadeiras)
	var seats: Array = []
	var tables := [Vector3(-2.6, 0, 0.2), Vector3(2.4, 0, 0.2), Vector3(2.4, 0, 2.6)]
	for tp: Vector3 in tables:
		box(b, "wood", Vector3(0.95, 0.07, 0.95), xf * T(tp.x, 0.745, tp.z))
		box(b, "wood_dark", Vector3(0.85, 0.08, 0.85), xf * T(tp.x, 0.67, tp.z))
		for sx: float in [-0.38, 0.38]:
			for sz: float in [-0.38, 0.38]:
				box(b, "wood_dark", Vector3(0.07, 0.68, 0.07), xf * T(tp.x + sx, 0.34, tp.z + sz))
		b.cols.append([Vector3(0.95, 0.8, 0.95), xf * T(tp.x, 0.4, tp.z)])
		# vela na mesa
		_candle(parent, xf * Vector3(tp.x + 0.15, 0.78, tp.z - 0.12), false)
		for k in 4:
			var yaw := k * PI * 0.5
			var dir := Vector3(sin(yaw), 0, cos(yaw))
			# a cadeira olha para a mesa (frente -Z do assento aponta para o centro)
			var cx := Transform3D(Basis(Vector3.UP, yaw), tp + dir * 0.75)
			var st := Seat.new()
			st.name = "Seat%d" % parent.get_child_count()
			st.place = "tavern"
			st.table_center = Vector3(0, 0, -0.75)
			st.transform = xf * cx
			parent.add_child(st)
			seats.append(st)
	# ---- canto do menestrel, balcão do hospedeiro
	box(b, "wood", Vector3(1.2, 1.0, 0.5), xf * T(-1.8, 0.5, 3.55), true)
	box(b, "wood_dark", Vector3(1.3, 0.06, 0.6), xf * T(-1.8, 1.02, 3.55))
	box(b, "paper", Vector3(0.3, 0.02, 0.22), xf * Transform3D(Basis(Vector3.UP, 0.2), Vector3(-1.6, 1.06, 3.5)))
	box(b, "wood_dark", Vector3(0.5, 0.04, 0.12), xf * T(-2.3, 1.08, 3.5))   # quadro das chaves
	box(b, "wood_dark", Vector3(0.7, 0.5, 0.04), xf * T(-1.8, 1.9, hz - 0.2))
	for k in 3:
		box(b, "metal", Vector3(0.03, 0.1, 0.02), xf * T(-2.0 + k * 0.2, 1.85, hz - 0.23))
	# velas e luz do salão
	for cp: Vector3 in [Vector3(-1.0, 1.12, -2.45), Vector3(-1.4, 1.08, 3.4)]:
		_candle(parent, xf * cp, true)
	flush(b, parent, "TavernHallInside", INSIDE_VIS)
	b = Batch.new()
	# ---- andar de cima: corredor e três quartos
	var inn := InnService.new()
	inn.name = "Inn"
	inn.town = town
	inn.transform = xf * T(0, FL, 0)
	parent.add_child(inn)
	var cw := -2.85      # parede do corredor
	var rooms_x := [[-4.65, -1.4, 0], [-1.4, 2.0, 1], [2.0, hx - 0.17, 2]]
	var rooms: Array = []
	for ri in 3:
		var x0: float = rooms_x[ri][0]
		var x1: float = rooms_x[ri][1]
		var tier: int = rooms_x[ri][2]
		var cx := (x0 + x1) * 0.5
		# parede do lado esquerdo de cada quarto (a última já é a parede de fora)
		box(b, "plaster", Vector3(0.16, H - FL, hz - cw - 0.15), xf * T(x0, FL + (H - FL) * 0.5, (cw + hz - 0.15) * 0.5), true)
		# vão da porta no corredor: parede do corredor recortada (paredes sobrepostas com vão)
		var dw := 0.92
		var door := _room_door(parent, xf * T(cx - dw * 0.5, FL, cw + 0.09), dw, ri, inn)
		rooms.append(door)
		var bed := _room(b, parent, xf, x0, x1, cw, FL, H, hz, tier, ri, inn, drng)
		rooms[ri] = [inn.get_path_to(door), inn.get_path_to(bed), tier]
		var plate := Label3D.new()
		plate.name = "RoomSign%d" % ri
		plate.text = ["I", "II", "III"][ri]
		plate.font_size = 48
		plate.pixel_size = 0.004
		plate.modulate = Color(0.95, 0.88, 0.6)
		plate.outline_size = 8
		plate.transform = xf * Transform3D(Basis(Vector3.UP, PI), Vector3(cx, FL + 2.35, cw - 0.11))
		plate.visibility_range_end = 20.0
		parent.add_child(plate)
	# parede do corredor: pedaços entre as portas (o vão da porta fica livre)
	var cuts: Array = [well_x1]
	for ri in 3:
		var cx2 := (float(rooms_x[ri][0]) + float(rooms_x[ri][1])) * 0.5
		cuts.append(cx2 - 0.46)
		cuts.append(cx2 + 0.46)
	cuts.append(hx)
	for k in range(0, cuts.size(), 2):
		var a0: float = cuts[k]
		var a1: float = cuts[k + 1]
		box(b, "plaster", Vector3(a1 - a0, H - FL, 0.18), xf * T((a0 + a1) * 0.5, FL + (H - FL) * 0.5, cw), true)
	for ri in 3:
		var cx3 := (float(rooms_x[ri][0]) + float(rooms_x[ri][1])) * 0.5
		box(b, "plaster", Vector3(0.92, H - FL - 2.15, 0.18), xf * T(cx3, FL + 2.15 + (H - FL - 2.15) * 0.5, cw), true)
		box(b, "wood_dark", Vector3(1.1, 0.12, 0.24), xf * T(cx3, FL + 2.18, cw))
	inn.rooms = rooms
	# corredor: tapete comprido, vela, banco
	box(b, "rug_blue", Vector3(9.5, 0.015, 0.8), xf * T(0.8, FL + 0.01, -3.6))
	_candle(parent, xf * Vector3(-0.2, FL + 1.55, -hz + 0.28), true)
	box(b, "wood_dark", Vector3(0.3, 0.05, 0.2), xf * T(-0.2, FL + 1.5, -hz + 0.28))
	box(b, "wood", Vector3(1.2, 0.45, 0.35), xf * T(4.0, FL + 0.23, -4.05), true)
	flush(b, parent, "TavernRoomsInside", INSIDE_VIS)
	b = shell
	# ---- placa e lampião na porta
	var sign := Label3D.new()
	sign.name = "TavernSign"
	sign.text = "TAVERNA E HOSPEDARIA"
	sign.font_size = 64
	sign.pixel_size = 0.005
	sign.outline_size = 10
	sign.modulate = Color(0.98, 0.9, 0.7)
	sign.outline_modulate = Color(0.15, 0.08, 0.03)
	sign.transform = xf * T(0, 2.95, hz + 0.25)
	sign.visibility_range_end = 60.0
	parent.add_child(sign)
	lamp(b, parent, xf * Vector3(door_w * 0.5 + 0.6, 2.4, hz + 0.3), true)
	# ---- dentro: câmera mais perto (térreo e andar de cima)
	for zi in 2:
		var zone := Area3D.new()
		zone.name = "TavernIndoor" if zi == 0 else "InnIndoor"
		zone.set_script(load("res://scripts/world/indoor_zone.gd"))
		zone.collision_layer = 8
		zone.collision_mask = 2
		zone.transform = xf * T(0, 1.5 if zi == 0 else FL + 1.4, 0)
		parent.add_child(zone)
		var zs := CollisionShape3D.new()
		zs.name = "Shape"
		var zb := BoxShape3D.new()
		zb.size = Vector3(w - 0.8, 2.9 if zi == 0 else 2.6, d - 0.8)
		zs.shape = zb
		zone.add_child(zs)
	# ---- loja da taverna (comida e bebida) no balcão
	var shop := StaticBody3D.new()
	shop.name = "Shop_tavern"
	shop.set_script(load(SHOP))
	shop.set("kind", "tavern")
	shop.set("town", town)
	shop.transform = xf * T(-1.0, 0.5, -2.6)
	parent.add_child(shop)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.0, 1.0, 0.7)
	cs.shape = shape
	shop.add_child(cs)
	_map_rect(origin, xf, w + 1.0, d + 1.0, Color(0.55, 0.3, 0.22))
	# ---- atendimento (garçom e fregueses)
	var svc := TavernService.new()
	svc.name = "TavernService"
	svc.town = town
	svc.transform = xf
	parent.add_child(svc)
	var sp: Array[NodePath] = []
	for st in seats:
		sp.append(svc.get_path_to(st))
	svc.seats = sp
	svc.counter_point = Vector3(0.6, 0, -1.85)
	svc.counter_yaw = 0.0
	svc.kitchen_point = Vector3(4.4, 0, -2.85)
	svc.kitchen_yaw = 0.0
	svc.waiter_home = Vector3(1.7, 0, -1.8)
	svc.waiter_yaw = PI
	svc.door_point = Vector3(0, 0, hz + 1.4)
	svc.aisle = PackedVector3Array([Vector3(0, 0, hz + 1.0), Vector3(0, 0, 3.2), Vector3(0, 0, 1.4), Vector3(0, 0, -1.5),
		Vector3(-1.2, 0, -1.5), Vector3(-3.8, 0, -1.5), Vector3(-4.1, 0, 1.4), Vector3(1.2, 0, -1.5), Vector3(4.0, 0, -1.5),
		Vector3(4.0, 0, 1.4), Vector3(4.0, 0, 3.6), Vector3(1.2, 0, 1.4), Vector3(-1.2, 0, 1.4), Vector3(4.2, 0, -2.6)])
	flush(shell, parent, "TavernShell", 750.0)
	return {"bard": xf * Vector3(4.6, 0, 1.3), "bard_yaw": xf.basis.get_euler().y + PI * 0.5,
		"keeper": xf * Vector3(-1.0, 0, -3.55), "keeper_yaw": xf.basis.get_euler().y, "shop": shop,
		"seats": PackedVector3Array(), "door": xf * Vector3(0, 0, hz + 1.0),
		"waiter": xf * Vector3(1.7, 0, -1.8), "waiter_yaw": xf.basis.get_euler().y + PI,
		"innkeeper": xf * Vector3(-1.8, 0, 4.05), "innkeeper_yaw": xf.basis.get_euler().y,
		"patron_in": xf * Vector3(0, 0, 3.4)}


## Porta de quarto (gira na dobradiça; trancada até alugar).
func _room_door(parent: Node3D, hinge: Transform3D, w: float, room: int, inn: InnService) -> Node3D:
	var door := AnimatableBody3D.new()
	door.name = "RoomDoor%d" % room
	door.set_script(load("res://scripts/world/door.gd"))
	door.transform = hinge
	door.collision_layer = 1 | 4
	door.collision_mask = 0
	parent.add_child(door)
	door.set("room", room)
	door.set("inn_path", door.get_path_to(inn))
	var cs := CollisionShape3D.new()
	cs.name = "Collision"
	var bs := BoxShape3D.new()
	bs.size = Vector3(w - 0.04, 2.1, 0.07)
	cs.shape = bs
	cs.position = Vector3(w * 0.5, 1.05, 0)
	door.add_child(cs)
	var lb := Batch.new()
	box(lb, "wood_dark", Vector3(w - 0.04, 2.1, 0.06), T(w * 0.5, 1.05, 0))
	for k in 3:
		box(lb, "wood", Vector3(w - 0.1, 0.08, 0.08), T(w * 0.5, 0.35 + k * 0.7, 0.02))
	box(lb, "metal", Vector3(0.05, 0.05, 0.12), T(w - 0.14, 1.0, 0.04))
	flush(lb, door, "Mesh", 40.0, true)
	return door


## Um quarto da hospedaria: cama de verdade (Bed) e móveis conforme o nível.
func _room(b: Batch, parent: Node3D, xf: Transform3D, x0: float, x1: float, cw: float, FL: float, H: float,
		hz: float, tier: int, ri: int, inn: InnService, drng: RandomNumberGenerator) -> Node3D:
	var cx := (x0 + x1) * 0.5
	var bz := hz - 0.85                       # cama encostada na parede da frente
	# cama: centro em (cx, bz); comprida em x; deita-se vindo do lado de dentro (-z)
	var bed_xf := xf * T(cx, FL, bz)
	_bed_visual(b, bed_xf, tier)
	var bed := Bed.new()
	bed.name = "Bed%d" % ri
	bed.tier = tier
	bed.room = ri
	bed.transform = bed_xf
	parent.add_child(bed)
	bed.inn_path = bed.get_path_to(inn)
	var bcs := CollisionShape3D.new()
	bcs.name = "Shape"
	var bbs := BoxShape3D.new()
	bbs.size = Vector3(2.0, 0.55, 1.0)
	bcs.shape = bbs
	bcs.position.y = 0.27
	bed.add_child(bcs)
	var floor_y := FL
	match tier:
		0:
			# simples: banquinho com vela, saco de palha, prego com capa velha
			_prop_static(parent, "stool", xf * T(x1 - 0.5, floor_y, bz - 0.2))
			_candle(parent, xf * Vector3(x1 - 0.5, floor_y + 0.47, bz - 0.2), true)
			cyl(b, "linen", 0.22, 0.26, 0.5, xf * T(x0 + 0.45, floor_y + 0.25, cw + 0.6), 8)
			box(b, "wood_dark", Vector3(0.05, 0.05, 0.12), xf * T(x0 + 0.12, floor_y + 1.7, 0.5))
			box(b, "soil", Vector3(0.04, 0.9, 0.35), xf * T(x0 + 0.13, floor_y + 1.25, 0.5))
		1:
			# comum: mesa com cadeira (dá para sentar), baú, tapete, cortina, vela
			box(b, "rug_red", Vector3(1.6, 0.015, 1.0), xf * T(cx, floor_y + 0.01, bz - 1.3))
			var tx := x1 - 0.65
			var tz := cw + 1.2
			box(b, "wood", Vector3(0.7, 0.05, 0.6), xf * T(tx, floor_y + 0.74, tz))
			for sx: float in [-0.3, 0.3]:
				for sz: float in [-0.25, 0.25]:
					box(b, "wood_dark", Vector3(0.05, 0.72, 0.05), xf * T(tx + sx, floor_y + 0.36, tz + sz))
			b.cols.append([Vector3(0.7, 0.78, 0.6), xf * T(tx, floor_y + 0.39, tz)])
			_candle(parent, xf * Vector3(tx + 0.15, floor_y + 0.77, tz), true)
			box(b, "paper", Vector3(0.2, 0.01, 0.28), xf * Transform3D(Basis(Vector3.UP, 0.3), Vector3(tx - 0.12, floor_y + 0.775, tz)))
			var st := Seat.new()
			st.name = "RoomSeat%d" % ri
			st.place = "room"
			st.table_center = Vector3(0, 0, -0.75)
			st.transform = xf * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(tx - 0.75, floor_y, tz))
			parent.add_child(st)
			_chest_decor(b, xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(cx + 1.33, floor_y, bz)))
			box(b, "cloth_clothes", Vector3(1.2, 1.2, 0.04), xf * T(0.3, floor_y + 1.5, hz - 0.2))
		2:
			# suíte: dossel, lareira, armário, escrivaninha com cadeira, baú, tapete grande, tapeçaria
			box(b, "rug_blue", Vector3(2.6, 0.015, 1.8), xf * T(cx, floor_y + 0.01, bz - 1.6))
			box(b, "tapestry_red", Vector3(0.04, 1.5, 1.6), xf * T(x0 + 0.1, floor_y + 1.4, bz - 1.2))
			box(b, "wood_dark", Vector3(0.6, 2.0, 1.1), xf * T(x1 - 0.35, floor_y + 1.0, cw + 0.7), true)   # armário
			box(b, "wood", Vector3(0.03, 1.7, 0.5), xf * T(x1 - 0.66, floor_y + 1.0, cw + 0.45))
			box(b, "wood", Vector3(0.03, 1.7, 0.5), xf * T(x1 - 0.66, floor_y + 1.0, cw + 0.97))
			# lareira do quarto (em cima da do salão)
			box(b, "stone", Vector3(1.6, 1.6, 0.7), xf * T(x1 - 0.4, floor_y + 0.8, -1.0), true)
			box(b, "lamp_glow", Vector3(0.1, 0.25, 0.6), xf * T(x1 - 0.76, floor_y + 0.25, -1.0))
			var rl := OmniLight3D.new()
			rl.name = "SuiteFire"
			rl.light_color = Color(1.0, 0.58, 0.28)
			rl.light_energy = 0.9
			rl.omni_range = 5.0
			rl.distance_fade_enabled = true
			rl.distance_fade_begin = 25.0
			rl.distance_fade_length = 6.0
			rl.transform = xf * T(x1 - 1.0, floor_y + 0.8, -1.0)
			_inside_light(rl)
			parent.add_child(rl)
			var sw := Node3D.new()
			sw.name = "SuiteWarm"
			sw.add_to_group("warm_spots")
			sw.transform = xf * T(x1 - 1.2, floor_y + 0.5, -1.0)
			parent.add_child(sw)
			var tx2 := x0 + 0.7
			var tz2 := cw + 1.0
			box(b, "wood", Vector3(1.0, 0.05, 0.6), xf * T(tx2, floor_y + 0.76, tz2))
			for sx: float in [-0.45, 0.45]:
				for sz: float in [-0.25, 0.25]:
					box(b, "wood_dark", Vector3(0.06, 0.74, 0.06), xf * T(tx2 + sx, floor_y + 0.37, tz2 + sz))
			b.cols.append([Vector3(1.0, 0.8, 0.6), xf * T(tx2, floor_y + 0.4, tz2)])
			box(b, "paper", Vector3(0.22, 0.01, 0.3), xf * T(tx2 - 0.2, floor_y + 0.79, tz2))
			cyl(b, "clay", 0.04, 0.04, 0.08, xf * T(tx2 + 0.1, floor_y + 0.83, tz2), 8)   # tinteiro
			for k in 2:
				_candle(parent, xf * Vector3(tx2 + 0.3 - k * 0.12, floor_y + 0.79, tz2 - 0.1), k == 0)
			var st2 := Seat.new()
			st2.name = "RoomSeat%d" % ri
			st2.place = "room"
			st2.table_center = Vector3(0, 0, -0.75)
			st2.transform = xf * Transform3D(Basis(Vector3.UP, PI), Vector3(tx2, floor_y, tz2 + 0.75))
			parent.add_child(st2)
			_chest_decor(b, xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(cx + 1.4, floor_y, bz)))
			box(b, "cloth_food", Vector3(1.4, 1.4, 0.04), xf * T(cx, floor_y + 1.5, hz - 0.2))
			_candle(parent, xf * Vector3(x1 - 0.4, floor_y + 1.62, -1.0), true)
	return bed


## Cama conforme o nível: palha no chão (simples), cama de madeira com cobertor (comum),
## cama de dossel com colunas, cortinas e almofadas (suíte). Travesseiro do lado -x.
func _bed_visual(b: Batch, xf: Transform3D, tier: int) -> void:
	match tier:
		0:
			box(b, "wood_dark", Vector3(2.0, 0.2, 1.0), xf * T(0, 0.1, 0))
			box(b, "straw", Vector3(1.95, 0.25, 0.95), xf * T(0, 0.32, 0))
			box(b, "linen", Vector3(1.4, 0.05, 0.9), xf * T(0.2, 0.47, 0))
			box(b, "cream", Vector3(0.35, 0.08, 0.55), xf * T(-0.75, 0.48, 0))
		1:
			box(b, "wood", Vector3(2.05, 0.3, 1.05), xf * T(0, 0.15, 0))
			box(b, "wood_dark", Vector3(0.08, 0.9, 1.05), xf * T(-1.02, 0.45, 0))
			box(b, "cream", Vector3(1.95, 0.18, 0.98), xf * T(0, 0.39, 0))
			box(b, "blanket_red", Vector3(1.35, 0.06, 1.02), xf * T(0.3, 0.5, 0))
			box(b, "linen", Vector3(0.4, 0.1, 0.62), xf * T(-0.75, 0.52, 0))
		2:
			box(b, "wood_dark", Vector3(2.1, 0.32, 1.1), xf * T(0, 0.16, 0))
			box(b, "cream", Vector3(2.0, 0.2, 1.02), xf * T(0, 0.4, 0))
			box(b, "blanket_blue", Vector3(1.4, 0.07, 1.06), xf * T(0.3, 0.52, 0))
			for k in 2:
				box(b, "linen", Vector3(0.38, 0.12, 0.42), xf * T(-0.78, 0.55, -0.22 + k * 0.44))
			for sx: float in [-1.02, 1.02]:
				for sz: float in [-0.52, 0.52]:
					box(b, "wood_dark", Vector3(0.09, 2.1, 0.09), xf * T(sx, 1.05, sz))
			box(b, "wood_dark", Vector3(2.15, 0.1, 1.15), xf * T(0, 2.1, 0))
			box(b, "tapestry_red", Vector3(2.1, 0.35, 1.1), xf * T(0, 1.95, 0))
			for sz: float in [-0.55, 0.55]:
				box(b, "tapestry_red", Vector3(0.3, 1.6, 0.03), xf * T(-0.9, 1.3, sz))
				box(b, "tapestry_red", Vector3(0.3, 1.6, 0.03), xf * T(0.9, 1.3, sz))


func _chest_decor(b: Batch, xf: Transform3D) -> void:
	box(b, "wood_dark", Vector3(0.8, 0.45, 0.45), xf * T(0, 0.23, 0), true)
	box(b, "wood", Vector3(0.82, 0.08, 0.47), xf * T(0, 0.48, 0))
	for sx: float in [-0.3, 0.3]:
		box(b, "metal", Vector3(0.05, 0.47, 0.48), xf * T(sx, 0.24, 0))


## Objeto solto do mundo com malha compartilhada (banquinho, cadeira decorativa...).
func _prop_static(parent: Node3D, kind: String, xf: Transform3D) -> void:
	var mi := Props.make(kind)
	mi.transform = xf
	mi.visibility_range_end = 45.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)


## Vela que queima devagar (scripts/world/candle.gd): diminui ao longo da noite e é trocada de manhã.
func _candle(parent: Node3D, pos: Vector3, light: bool) -> void:
	var c := Node3D.new()
	c.name = "Candle%d" % parent.get_child_count()
	c.set_script(load("res://scripts/world/candle.gd"))
	c.position = pos
	c.set("with_light", light)
	parent.add_child(c)


## Vapor subindo de uma panela/caldeirão.
func _steam(xf: Transform3D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Steam"
	p.transform = xf
	p.amount = 8
	p.lifetime = 2.2
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 0.45
	p.gravity = Vector3(0, 0.05, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	var q := QuadMesh.new()
	q.size = Vector2(0.25, 0.25)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _soft_tex()
	m.albedo_color = Color(1, 1, 1, 0.16)
	q.material = m
	p.mesh = q
	p.visibility_range_end = 40.0
	return p


## Píer de madeira entrando no mar, barcos na areia e varais de peixe (Porto Sal).
func pier(b: Batch, parent: Node3D, origin: Transform3D, i: int) -> Array:
	var c := Vector3(wg.places[i][2], wg.place_h[i], wg.places[i][3])
	# acha a praia a leste
	var x := 0.0
	while x < 140.0 and wg.height(c.x + x, c.z) > WorldGen.SEA_LEVEL + 0.3:
		x += 2.0
	var start := Vector3(x - 8.0, 0, 0)
	var len := 26.0
	var deck_y := WorldGen.SEA_LEVEL + 1.1 - c.y
	for k in int(len / 2.0):
		var px := start.x + k * 2.0
		box(b, "planks", Vector3(2.0, 0.12, 2.6), T(px, deck_y, 0), true)
		for sz: float in [-1.0, 1.0]:
			var ground := wg.height(c.x + px, c.z + sz * 1.2) - c.y
			var hh := deck_y - ground + 0.6
			box(b, "wood_dark", Vector3(0.2, hh, 0.2), T(px, deck_y - hh * 0.5, sz * 1.2))
	# barcos virados na areia
	for k in 3:
		var bp := Vector3(start.x - 6.0 - k * 1.5, 0, -6.0 + k * 5.0)
		var gy := wg.height(c.x + bp.x, c.z + bp.z) - c.y
		var bx := T(bp.x, gy + 0.3, bp.z, rng.randf_range(-0.4, 0.4))
		b.add(_prismm(Vector3(1.4, 0.6, 4.2)), bx * Transform3D(Basis(Vector3.BACK, PI), Vector3.ZERO), "planks")
		b.cols.append([Vector3(1.4, 0.6, 4.2), bx])
	# varal de peixe
	var rp := Vector3(start.x - 14.0, 0, 8.0)
	var ry := wg.height(c.x + rp.x, c.z + rp.z) - c.y
	for sx: float in [-1.0, 1.0]:
		box(b, "wood_dark", Vector3(0.1, 2.0, 0.1), T(rp.x + sx * 1.5, ry + 1.0, rp.z))
	box(b, "wood_dark", Vector3(3.2, 0.05, 0.05), T(rp.x, ry + 1.9, rp.z))
	for k in 6:
		box(b, "metal", Vector3(0.08, 0.35, 0.14), T(rp.x - 1.2 + k * 0.48, ry + 1.65, rp.z))
	var spot := Vector3(start.x + len - 3.0, deck_y + 0.06, 0.6)
	return [spot, -PI * 0.5]


func palm(parent: Node3D, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Palm%d" % parent.get_child_count()
	if not mats.has("palm_mesh"):
		mats["palm_mesh"] = wg._mesh_from(WorldGen.NATURE + "palm_a.glb", [wg.materials["bark"], wg.materials["fronds"]])
	mi.mesh = mats["palm_mesh"]
	var s := rng.randf_range(0.8, 1.25)
	mi.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), pos)
	mi.visibility_range_end = 300.0
	parent.add_child(mi)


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
	var pl: Array = wg.places[i]
	var s := _settlement_node(parent, i)
	var city_spots := {}
	_homes = PackedVector3Array()
	_chimneys = PackedVector3Array()
	var origin := s.transform
	var town: String = pl[0]
	var b := Batch.new()
	b.cell = 70.0   # quadras: só desenha o que a câmera vê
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
	var kinds := ["food", "clothes", "weapons", "hunter"]
	for k in 4:
		var a := PI * 0.25 + k * PI * 0.5
		var p := Vector2(cos(a), sin(a)) * (pr - 4.5)
		var yaw := atan2(-p.x, -p.y)
		var st := stall(b, s, origin, T(p.x, 0, p.y, yaw), kinds[k], town, true)
		shops.append([st, p + Vector2(cos(a), sin(a)) * 1.2, yaw])
		if kinds[k] == "weapons":
			var fp := p + Vector2(-sin(a), cos(a)) * 4.5
			occ.append([fp, 2.2])
			city_spots["smith"] = forge(b, s, T(fp.x, 0, fp.y, yaw))
	# taverna (sudoeste) com interior, fogueira de cozinhar e lampiões nas ruas e muralha
	_style = "stone"
	city_spots["tavern"] = tavern(b, s, origin, T(-34.0, 0, 34.0, PI * 0.75), town)
	occ.append([Vector2(-34.0, 34.0), 9.0])
	_style = "timber"
	city_spots["cook"] = cookfire(b, s, T(-12.0, 0, 30.0, 0.4))
	occ.append([Vector2(-12.0, 30.0), 2.6])
	for side in 4:
		var dv := Vector2(0, -1).rotated(-side * PI * 0.5)
		var lt := pr + 4.0
		while lt < half - 4.0:
			var lp2: Vector2 = dv * lt + Vector2(-dv.y, dv.x) * 4.2
			lamp(b, s, Vector3(lp2.x, 0, lp2.y))
			lt += 14.0
		var gb := Basis(Vector3.UP, side * PI * 0.5)
		for sx: float in [-1.0, 1.0]:
			lamp(b, s, gb * Vector3(sx * 4.7, 3.4, -half + 1.4), true)
	# igreja (quadrante nordeste) e castelo (noroeste)
	_church(b, origin, T(34.0, 0, -36.0, 0.0))
	occ.append([Vector2(34.0, -36.0), 16.0])
	_keep(b, origin, T(-38.0, 0, -38.0, 0.0))
	occ.append([Vector2(-38.0, -38.0), 19.0])
	# lugares reservados (cocheira, padaria, armazém, quadro de avisos)
	occ.append([Vector2(14.0, -half + 10.0), 6.5])
	occ.append([Vector2(18.0, 24.0), 7.5])
	occ.append([Vector2(-24.0, 52.0), 7.0])
	occ.append([Vector2(pr + 1.8, -4.0), 1.6])
	# casas à venda (v0.7): um casarão de dois andares e uma casa da vila
	_place_square(occ, half - 4.0, _props().radius("manor"), func(p: Vector2) -> void: _props().build(s, T(p.x, 0, p.y, atan2(-p.x, -p.y)), "manor", town, 0, b))
	_place_square(occ, half - 4.0, _props().radius("house"), func(p: Vector2) -> void: _props().build(s, T(p.x, 0, p.y, atan2(-p.x, -p.y)), "house", town, 1, b))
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
	# quadro de avisos na praça, cocheira perto do portão norte, padaria, armazém, torres de vigia
	quest_board(b, s, T(pr + 1.8, 0, -4.0, -PI * 0.5), town)
	city_spots["groom"] = stable(b, s, T(14.0, 0, -half + 10.0, PI), town)
	var bk := bakery(b, s, origin, T(16.0, 0, 24.0, -PI * 0.5), town)
	city_spots["baker"] = bk
	var wh_spot := warehouse(b, T(-24.0, 0, 52.0, 0.0))
	city_spots["porter"] = [wh_spot, Vector3(cos(PI * 0.75), 0, sin(PI * 0.75)) * (pr - 2.5)]
	if city_spots.has("smith"):
		var smv: Array = city_spots["smith"]
		repair_point(s, T((smv[0] as Vector3).x, 0, (smv[0] as Vector3).z, float(smv[1]) + PI), town)
	var towers: Array = []
	for side in 4:
		var tb := Basis(Vector3.UP, side * PI * 0.5)
		for sx: float in [-1.0, 1.0]:
			var tp: Vector3 = tb * Vector3(sx * half * 0.55, 0, -half)
			towers.append(watchtower(b, Transform3D(tb, tp), wh + 3.0))
	city_spots["homes"] = _homes
	_street_life(b, s, occ, half, city_spots)
	loose_props(s, occ, half - 4.0, 12, Vector2.ZERO, true)
	flush(b, s, "Buildings", 900.0, true, CITY_LAYER)
	_smoke(s, _chimneys)
	_map_disc(Vector2(pl[2], pl[3]), pr, Color(0.62, 0.6, 0.56))
	# moradores e guardas
	var social := PackedVector3Array()
	for k in 6:
		var a := k * TAU / 6.0
		social.append(Vector3(cos(a), 0, sin(a)) * (pr - 5.0))
	city_spots["social"] = social
	var res := _residents(s, shops, city_spots, false, true)
	_store_spots(s, city_spots)
	for side in [0, 1]:   # portões norte e oeste (onde chegam as estradas)
		var basis := Basis(Vector3.UP, side * PI * 0.5)
		for sx: float in [-1.0, 1.0]:
			var gp := basis * Vector3(sx * 3.2, 0, -half + 4.0)
			res.append({"pos": gp, "role": 2, "tint": Color.WHITE, "yaw": side * PI * 0.5, "stay": true})
	for k in 2:
		res.append({"pos": pts[rng.randi() % pts.size()], "role": 2, "tint": Color.WHITE, "yaw": 0.0})
	for k in [0, 3, 5]:
		res.append({"pos": towers[k], "role": 2, "tint": Color.WHITE, "yaw": 0.0, "stay": true})
	s.set("residents", res)
	s.set("street_points", pts)


func _try_city_house(b: Batch, origin: Transform3D, occ: Array, p: Vector2, yaw: float, half: float) -> bool:
	# bairros: nobre perto do castelo (noroeste: pedra, sobrados largos, ardósia) e pobre no
	# sudeste (casinhas baixas de tábua e palha, coladas umas nas outras, com vielas)
	var noble := p.x < -8.0 and p.y < -8.0
	var poor := p.x > 8.0 and p.y > 8.0
	var w := rng.randf_range(8.0, 10.5) if noble else (rng.randf_range(4.6, 6.0) if poor else rng.randf_range(6.0, 8.5))
	var d := rng.randf_range(6.0, 7.5) if noble else (rng.randf_range(4.2, 5.2) if poor else rng.randf_range(5.0, 6.5))
	var r := maxf(w, d) * 0.5 + (0.55 if poor else 1.0)
	if absf(p.x) + r > half - 2.5 or absf(p.y) + r > half - 2.5 or not _free(occ, p, r):
		return false
	occ.append([p, r])
	var roof := "roof" if rng.randf() < 0.65 else "slate"
	var floors := 2 if rng.randf() < 0.7 else 1
	var style := "timber" if rng.randf() < 0.7 else "stone"
	if noble:
		roof = "slate"
		floors = 2
		style = "stone"
	elif poor:
		roof = "thatch" if rng.randf() < 0.7 else "roof"
		floors = 1
		style = "planks" if rng.randf() < 0.55 else "timber"
	_homes.append(house(b, origin, T(p.x, 0, p.y, yaw), w, d, floors, roof, true, style))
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
	var pl: Array = wg.places[i]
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


# ================================================================ terrenos de caça

## Em cada terreno de caça (HuntingGrounds.ZONES): mirante de madeira com escada (sobe e vê os
## bichos), saleiro de pedra, cocho de ração, carcaça velha com ossos e uma trilha de bicho.
func _hunting_grounds(root: Node3D) -> void:
	var node := Node3D.new()
	node.name = "HuntingGrounds"
	root.add_child(node)
	for zi in HuntingGrounds.ZONES.size():
		# um lote por terreno: o alcance de visão conta do centro da malha
		var b := Batch.new()
		var z: Dictionary = HuntingGrounds.ZONES[zi]
		var c: Vector3 = z.at
		# no meio da clareira do terreno (aberta em build_scenes: keep_clear)
		var spot := Vector2(c.x, c.z)
		var h: float = wg.height(spot.x, spot.y)
		var yaw := float(zi) * 1.3 + 0.4
		var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(spot.x, h, spot.y))
		_high_seat(b, node, xf)
		# saleiro (pedra com a crosta branca lambida) e cocho a uns 18 m, de frente para o mirante
		var lick := xf * T(-3.0, 0, -16.0)
		lick.origin.y = wg.height(lick.origin.x, lick.origin.z)
		box(b, "stone", Vector3(0.7, 0.45, 0.5), lick * T(0, 0.2, 0), true)
		box(b, "cream", Vector3(0.62, 0.06, 0.42), lick * T(0, 0.45, 0))
		var feed := xf * T(5.0, 0, -18.0)
		feed.origin.y = wg.height(feed.origin.x, feed.origin.z)
		box(b, "wood_dark", Vector3(1.6, 0.35, 0.5), feed * T(0, 0.35, 0), true)
		box(b, "crop", Vector3(1.45, 0.12, 0.38), feed * T(0, 0.5, 0))
		for sx: float in [-0.7, 0.7]:
			box(b, "wood_dark", Vector3(0.1, 0.4, 0.5), feed * T(sx, 0.18, 0))
		# carcaça velha: costelas e crânio
		var bones := xf * T(-9.0, 0, -20.0, rng.randf() * TAU)
		bones.origin.y = wg.height(bones.origin.x, bones.origin.z)
		for k in 6:
			cyl(b, "cream", 0.018, 0.022, 0.42, bones * Transform3D(Basis(Vector3.FORWARD, 1.2).rotated(Vector3.UP, 0.1 * k),
				Vector3(-0.35 + k * 0.14, 0.12, 0)), 5)
		box(b, "cream", Vector3(0.16, 0.12, 0.26), bones * T(0.6, 0.06, 0.1))
		# trilha de bicho: faixa de terra batida passando pelo saleiro
		for k in 9:
			var tp := lick * T(-12.0 + k * 3.0, 0, sin(k * 0.8) * 1.5)
			tp.origin.y = wg.height(tp.origin.x, tp.origin.z) + 0.02
			box(b, "soil", Vector3(2.8, 0.02, 0.7), tp * T(0, 0, 0, sin(k * 0.8 + 0.4) * 0.5))
		flush(b, node, "Props%d" % zi, 260.0)


func _high_seat(b: Batch, parent: Node3D, xf: Transform3D) -> void:
	var top := 4.0
	for sx: float in [-0.75, 0.75]:
		for sz: float in [-0.75, 0.75]:
			box(b, "wood_dark", Vector3(0.14, top + 1.2, 0.14), xf * T(sx * 1.08, (top + 1.2) * 0.5, sz * 1.08)
				* Transform3D(Basis(Vector3(sz, 0, -sx).normalized(), 0.06), Vector3.ZERO), true)
	box(b, "wood", Vector3(1.8, 0.1, 1.8), xf * T(0, top, 0), true)
	for k in 4:
		var bb := Basis(Vector3.UP, k * PI * 0.5)
		if k == 2:
			continue   # lado da escada aberto
		box(b, "wood_dark", Vector3(1.8, 0.08, 0.08), xf * Transform3D(bb, bb * Vector3(0, top + 0.95, -0.88)), true)
		box(b, "wood", Vector3(1.8, 0.5, 0.04), xf * Transform3D(bb, bb * Vector3(0, top + 0.35, -0.9)))
	# telhadinho
	box(b, "roof", Vector3(2.2, 0.06, 2.2), xf * T(0, top + 1.25, 0) * Transform3D(Basis(Vector3.RIGHT, 0.15), Vector3.ZERO))
	# escada
	for sx: float in [-0.28, 0.28]:
		box(b, "wood_dark", Vector3(0.08, top + 0.4, 0.08), xf * T(sx, (top + 0.2) * 0.5, 1.25) * Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3.ZERO))
	for k in 9:
		var y := 0.35 + k * 0.45
		box(b, "wood", Vector3(0.6, 0.05, 0.06), xf * T(0, y, 1.25 - y * 0.25 + 0.5))
	var seat := StaticBody3D.new()
	seat.name = "HighSeat"
	seat.set_script(load("res://scripts/world/high_seat.gd"))
	seat.set("top", Vector3(0, top + 0.1, 0))
	seat.set("foot", Vector3(0, 0.2, 2.4))
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.9, 1.6, 0.6)
	cs.shape = bs
	cs.position = Vector3(0, 0.8, 1.9)
	seat.add_child(cs)
	# lá em cima também (para "Descer do mirante")
	var cs2 := CollisionShape3D.new()
	var bs2 := BoxShape3D.new()
	bs2.size = Vector3(0.8, 1.0, 0.5)
	cs2.shape = bs2
	cs2.position = Vector3(0, top + 0.6, 0.55)
	seat.add_child(cs2)
	seat.transform = xf
	parent.add_child(seat)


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


# ================================================================ lugares escondidos e histórias

const NOTES := {
	"lair": ["Página de um caçador", "Segui o rastro de queimado até o planalto. Lá no alto, onde nem o vento quer ficar, ele dorme em cima de ossos.\n\nVi de longe: deitado parece pedra, mas quando respira o chão treme. Os velhos de Alvaneve juram que ninguém doma um desses — só quem o vence e fica de pé até ele cansar.\n\nEu não fico. Volto amanhã para casa."],
	"brejo": ["Diário de Mirela", "Dia 12. A água subiu de novo. O poço agora só dá lama.\n\nDia 15. O velho Tomé diz que ouviu sinos no brejo à noite. Ninguém mais sai depois que escurece.\n\nDia 19. Levaram as crianças para Valdoria. Eu fico. Escondi as economias da família debaixo do assoalho da casa do ferreiro — se alguém achar isto, que faça bom uso."],
	"temple": ["Inscrição na parede", "\"Aos que guardam a chama: o caminho dos fiéis abre-se ao toque do altar. Os profanos encontrarão apenas pedra.\"\n\nAbaixo, riscado à faca por outra mão: \"Pedra coisa nenhuma. Tem uma porta atrás do altar. Voltaremos com tochas. — R.\""],
	"crypt": ["Últimas palavras de R.", "A porta fechou atrás de nós. Os outros foram embora com o ouro e me deixaram aqui com a perna quebrada.\n\nSe a passagem abriu para você, saia logo. E leve o que puder do baú: eu já não preciso."],
	"castle": ["Ordem de Varn", "A todos os homens do Castelo:\n\nQuem passar pela estrada do norte paga o pedágio ou fica pendurado nos muros. As caravanas de Valdoria valem o dobro.\n\nO baú da torre de menagem é meu. Quem mexer, perde a mão.\n\n— Varn"],
	"wreck": ["Diário do capitão do Gaivota", "Tempestade há três dias. Perdemos o mastro grande e dois marinheiros.\n\nAvistamos a costa, mas os rochedos ao norte da praia são traiçoeiros. Ordenei guardar a prata da carga no baú da minha cabine.\n\nSe o casco não aguentar esta noite, que pelo menos o mar devolva a prata a alguém honesto."],
	"bones": ["Anotação de um estudioso", "Ninguém em Kharun sabe dizer que bicho era este. As costelas têm o tamanho de um portão.\n\nOs nômades dizem que é um dragão antigo, dos que desciam do céu antes dos reis. Eu acho que foi algo ainda maior.\n\nDeixei meus mantimentos ao lado do crânio. A tempestade de areia está chegando."],
	"waterfall": ["Bilhete úmido", "Achei a gruta atrás da cachoeira, como o velho moleiro contava. Os cristais lá dentro brilham sozinhos.\n\nVou buscar ajuda para carregar tudo. Se você chegou aqui antes de mim... bom, sorte sua."],
}


func discovery(parent: Node3D, place_name: String, kind: String, radius := 28.0) -> Node3D:
	var d := Node3D.new()
	d.name = "Discovery"
	d.set_script(load("res://scripts/world/discovery_site.gd"))
	d.set("place_name", place_name)
	d.set("kind", kind)
	d.set("radius", radius)
	parent.add_child(d)
	return d


func note(parent: Node3D, pos: Vector3, yaw: float, key: String) -> void:
	var n := StaticBody3D.new()
	n.name = "Note_" + key
	n.set_script(load("res://scripts/world/lore_note.gd"))
	n.set("title", NOTES[key][0])
	n.set("text", NOTES[key][1])
	n.transform = T(pos.x, pos.y, pos.z, yaw)
	parent.add_child(n)
	var b := Batch.new()
	box(b, "paper", Vector3(0.32, 0.01, 0.42), T(0, 0.02, 0, 0.2))
	box(b, "paper", Vector3(0.3, 0.01, 0.4), T(0.08, 0.03, 0.05, -0.25))
	flush(b, n, "Paper", 60.0, false)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.6, 0.3, 0.6)
	cs.shape = sh
	cs.position.y = 0.15
	n.add_child(cs)


## Esqueleto humano largado no chão (história contada pela cena).
func skeleton(b: Batch, xf: Transform3D) -> void:
	b.add(_cylm(0.11, 0.11, 0.2, 8), xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.1, -0.85)), "bone")
	cyl(b, "bone", 0.025, 0.025, 0.6, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.05, -0.35)), 5)
	for k in 5:
		var rib := TorusMesh.new()
		rib.inner_radius = 0.12
		rib.outer_radius = 0.15
		rib.rings = 8
		rib.ring_segments = 4
		b.add(rib, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3(1, 1, 0.6)), Vector3(0, 0.07, -0.6 + k * 0.08)), "bone")
	for sx: float in [-1.0, 1.0]:
		cyl(b, "bone", 0.022, 0.022, 0.65, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, sx * 0.2), Vector3(sx * 0.12, 0.04, 0.3)), 5)
		cyl(b, "bone", 0.02, 0.02, 0.55, xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, sx * 0.8), Vector3(sx * 0.35, 0.04, -0.5)), 5)


## Brejo Velho: aldeia abandonada no pântano (casas sem telhado, trepadeiras, poço de lama,
## carroça quebrada, esqueletos e o diário de quem ficou). As economias da família estão
## num baú dentro da casa do ferreiro.
func _abandoned(parent: Node3D, i: int) -> void:
	var pl: Array = wg.places[i]
	var root := Node3D.new()
	root.name = String(pl[0]).replace(" ", "")
	root.position = Vector3(pl[2], wg.place_h[i], pl[3])
	parent.add_child(root)
	var origin := root.transform
	discovery(root, pl[0], "abandoned", 40.0)
	var b := Batch.new()
	well(b, T(0, 0, 0))
	var homes := []
	for k in 7:
		var a := k * TAU / 7.0 + rng.randf_range(-0.2, 0.2)
		var p := Vector2(cos(a), sin(a)) * rng.randf_range(14.0, 22.0)
		var yaw := atan2(-p.x, -p.y)
		house(b, origin, T(p.x, 0, p.y, yaw), rng.randf_range(5.5, 7.5), rng.randf_range(4.6, 5.8), 1, "thatch", false, "ruin")
		homes.append([p, yaw])
	cart(b, T(4.0, 0, -6.0, 0.7) * Transform3D(Basis(Vector3.BACK, 0.35), Vector3.ZERO))
	skeleton(b, T(2.0, 0, 3.0, 0.5))
	skeleton(b, T(-5.0, 0, 7.5, 2.2))
	flush(b, root, "Ruins", 500.0)
	var smith: Array = homes[2]
	var sp: Vector2 = smith[0]
	chest(root, Vector3(sp.x, 0, sp.y), smith[1], 1, "Economias da família")
	note(root, Vector3(1.5, 0.0, 2.2), 0.3, "brejo")


## Templo Afundado: plataforma de pedra, colunas (algumas caídas), estátuas, trepadeiras e um
## altar com mecanismo que baixa a parede do fundo e revela a cripta (baú épico, esqueleto).
func _temple(parent: Node3D, i: int) -> void:
	var pl: Array = wg.places[i]
	var root := Node3D.new()
	root.name = "TemploAfundado"
	root.position = Vector3(pl[2], wg.place_h[i], pl[3])
	root.rotation.y = rng.randf() * TAU
	parent.add_child(root)
	var origin := root.transform
	discovery(root, pl[0], "temple", 35.0)
	var b := Batch.new()
	box(b, "stone", Vector3(16.0, 1.0, 24.0), T(0, 0.5, 0), true)
	for k in 3:
		box(b, "stone", Vector3(6.0, 0.33, 0.8), T(0, 0.17 + k * 0.33, 12.4 + (2 - k) * 0.8), true)
	for row: float in [-1.0, 1.0]:
		for k in 6:
			var z := -9.0 + k * 3.6
			var broken := rng.randf() < 0.3
			var hh := 6.5 if not broken else rng.randf_range(1.5, 3.5)
			cyl(b, "stone", 0.5, 0.58, hh, T(row * 6.0, 1.0 + hh * 0.5, z), 10)
			b.cols.append([Vector3(1.1, hh, 1.1), T(row * 6.0, 1.0 + hh * 0.5, z)])
			if not broken:
				box(b, "stone", Vector3(1.4, 0.4, 1.4), T(row * 6.0, 1.0 + hh + 0.2, z))
			if rng.randf() < 0.5:
				box(b, "vines", Vector3(0.9, hh * 0.8, 0.08), T(row * 6.0 + row * -0.52, 1.0 + hh * 0.4, z))
	# coluna caída
	cyl(b, "stone", 0.5, 0.58, 6.0, T(-2.0, 1.5, 4.0) * Transform3D(Basis(Vector3.BACK, PI * 0.5).rotated(Vector3.UP, 0.4), Vector3.ZERO), 10)
	b.cols.append([Vector3(6.0, 1.0, 1.1), T(-2.0, 1.5, 4.0, 0.4)])
	# fundo: paredes do santuário, estátuas e altar
	box(b, "stone", Vector3(12.0, 5.0, 1.2), T(0, 3.5, -11.4), true)
	for sx: float in [-1.0, 1.0]:
		box(b, "stone", Vector3(1.2, 5.0, 7.0), T(sx * 6.0, 3.5, -8.0), true)
		# estátua (guardião com escudo)
		box(b, "stone", Vector3(1.0, 0.6, 1.0), T(sx * 3.8, 1.3, -9.5))
		box(b, "stone", Vector3(0.7, 1.6, 0.5), T(sx * 3.8, 2.4, -9.5))
		box(b, "stone", Vector3(0.45, 0.45, 0.45), T(sx * 3.8, 3.45, -9.5))
		cyl(b, "stone", 0.5, 0.5, 0.12, T(sx * 3.8, 2.4, -9.15) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), 10)
	box(b, "stone", Vector3(2.4, 1.1, 1.2), T(0, 1.55, -8.6), true)
	# cripta atrás da parede do fundo (fechada até puxar a alavanca)
	box(b, "stone", Vector3(6.0, 0.4, 6.0), T(0, 0.8, -15.2))
	box(b, "stone", Vector3(6.6, 0.5, 6.6), T(0, 4.3, -15.2), true)
	for sx: float in [-1.0, 1.0]:
		box(b, "stone", Vector3(0.6, 3.5, 6.0), T(sx * 3.3, 2.55, -15.2), true)
	box(b, "stone", Vector3(6.6, 3.5, 0.6), T(0, 2.55, -18.5), true)
	skeleton(b, T(1.5, 1.0, -16.5, 1.2))
	flush(b, root, "Temple", 600.0)
	# porta secreta: um bloco da parede do fundo, que afunda
	var door := StaticBody3D.new()
	door.name = "SecretDoor"
	door.position = Vector3(0, 2.2, -11.4)
	root.add_child(door)
	var db := Batch.new()
	box(db, "stone", Vector3(2.6, 3.2, 1.3), T(0, 0, 0), true)
	flush(db, door, "Block", 500.0)
	var dcs := CollisionShape3D.new()
	dcs.name = "Shape"
	var dsh := BoxShape3D.new()
	dsh.size = Vector3(2.6, 3.2, 1.3)
	dcs.shape = dsh
	door.add_child(dcs)
	var lever := StaticBody3D.new()
	lever.name = "AltarLever"
	lever.set_script(load("res://scripts/world/secret_lever.gd"))
	lever.set("door", NodePath("../SecretDoor"))
	lever.set("prompt", "Tocar o altar")
	lever.position = Vector3(0, 2.2, -8.0)
	root.add_child(lever)
	var lcs := CollisionShape3D.new()
	lcs.name = "Shape"
	var lsh := BoxShape3D.new()
	lsh.size = Vector3(2.4, 0.6, 0.8)
	lcs.shape = lsh
	lever.add_child(lcs)
	chest(root, Vector3(-1.2, 1.0, -16.8), 0.0, 2, "Baú da cripta")
	note(root, Vector3(4.6, 1.0, -9.0), 0.0, "temple")
	note(root, Vector3(2.4, 1.0, -15.6), 0.4, "crypt")
	_map_rect(origin, T(0, 0, 0), 16.0, 24.0, Color(0.55, 0.53, 0.48))


## Castelo de Varn: muralha arrebentada, torres caídas, torre de menagem sem teto, entulho;
## Varn, o Carrasco (chefe) e seus homens; baú dele no alto da torre.
func _castle(parent: Node3D, i: int) -> void:
	var pl: Array = wg.places[i]
	var root := Node3D.new()
	root.name = "CasteloDeVarn"
	root.position = Vector3(pl[2], wg.place_h[i], pl[3])
	parent.add_child(root)
	var origin := root.transform
	discovery(root, pl[0], "castle", 45.0)
	var b := Batch.new()
	var half := 24.0
	for side in 4:
		var basis := Basis(Vector3.UP, side * PI * 0.5)
		var x := -half
		while x < half:
			var seg := rng.randf_range(3.0, 6.0)
			var gate := side == 0 and absf(x + seg * 0.5) < 3.5
			if not gate and rng.randf() > 0.18:
				var hh := rng.randf_range(2.5, 7.5)
				box(b, "stone", Vector3(minf(seg, half - x), hh, 2.0), Transform3D(basis, basis * Vector3(x + seg * 0.5, hh * 0.5, half)), true)
			x += seg
	for cx: float in [-1.0, 1.0]:
		for cz: float in [-1.0, 1.0]:
			var hh := rng.randf_range(4.0, 11.0)
			cyl(b, "stone", 3.2, 3.6, hh, T(cx * half, hh * 0.5, cz * half), 12)
			b.cols.append([Vector3(6.4, hh, 6.4), T(cx * half, hh * 0.5, cz * half)])
	# torre de menagem (sem teto) com escada de pedra até o andar de cima
	for side in 4:
		var basis := Basis(Vector3.UP, side * PI * 0.5)
		var hh := 10.0 if side != 0 else 9.0
		if side == 0:
			box(b, "stone", Vector3(4.0, hh, 1.4), Transform3D(basis, basis * Vector3(-4.0, hh * 0.5, 7.0)), true)
			box(b, "stone", Vector3(4.0, hh, 1.4), Transform3D(basis, basis * Vector3(4.0, hh * 0.5, 7.0)), true)
			box(b, "stone", Vector3(4.0, hh - 3.0, 1.4), Transform3D(basis, basis * Vector3(0, 3.0 + (hh - 3.0) * 0.5, 7.0)), true)
		else:
			box(b, "stone", Vector3(14.0, hh, 1.4), Transform3D(basis, basis * Vector3(0, hh * 0.5, 7.0)), true)
	box(b, "planks", Vector3(12.5, 0.3, 6.0), T(0, 5.0, -3.5), true)
	for k in 12:
		box(b, "stone", Vector3(2.0, 0.45, 0.8), T(-4.5, 0.22 + k * 0.42, 5.5 - k * 0.75), true)
	# entulho
	for k in 30:
		var p := Vector3(rng.randf_range(-half, half), 0, rng.randf_range(-half, half)) * 0.9
		var sz := rng.randf_range(0.4, 1.3)
		box(b, "stone", Vector3(sz * 1.5, sz * 0.7, sz), Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.5, rng.randf() * TAU, rng.randf() * 0.5)), p + Vector3.UP * sz * 0.3))
	skeleton(b, T(10.0, 0, 12.0, 0.4))
	skeleton(b, T(-14.0, 0, -6.0, 2.0))
	flush(b, root, "Castle", 800.0)
	chest(root, Vector3(2.0, 5.15, -4.5), PI, 2, "Baú de Varn")
	note(root, Vector3(-2.0, 5.15, -5.0), 0.0, "castle")
	camp_bosses.append([root, Vector3(0, 0, -1.0)])
	_map_rect(origin, T(0, 0, 0), half * 2.0, half * 2.0, Color(0.5, 0.48, 0.44))


var camp_bosses: Array = []   # [nó, posição local] — build_scenes monta o acampamento do chefe


## Naufrágio do Gaivota: casco tombado na areia, mastro partido, vela rasgada, barris e o
## baú do capitão (com a prata da carga).
func _wreck(parent: Node3D, i: int) -> void:
	var pl: Array = wg.places[i]
	var root := Node3D.new()
	root.name = "Naufragio"
	root.position = Vector3(pl[2], wg.place_h[i], pl[3])
	root.rotation.y = 0.6
	parent.add_child(root)
	discovery(root, pl[0], "wreck", 35.0)
	var b := Batch.new()
	var tilt := Basis(Vector3.BACK, 0.45)
	for k in 9:
		var z := -7.0 + k * 1.75
		var w := 2.8 * sin(PI * (k + 0.5) / 9.0) + 0.6
		var rib := TorusMesh.new()
		rib.inner_radius = w - 0.15
		rib.outer_radius = w
		rib.rings = 14
		rib.ring_segments = 4
		b.add(rib, Transform3D(tilt * Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1.2, z)), "wood_dark")
	for k in 7:
		var a := -PI * 0.5 - 0.9 + k * 0.3
		var p := Vector3(cos(a) * 2.6, 1.2 + sin(a) * 2.6, 0)
		box(b, "planks", Vector3(0.6, 0.12, 12.0 + rng.randf_range(-2.0, 0.0)), Transform3D(tilt * Basis(Vector3.BACK, a + PI * 0.5), tilt * p), true)
	cyl(b, "wood_dark", 0.22, 0.28, 9.0, Transform3D(Basis(Vector3.BACK, 1.2), Vector3(4.5, 1.6, 1.0)), 8)
	box(b, "cream", Vector3(4.0, 0.03, 3.0), Transform3D(Basis(Vector3.BACK, 0.2) * Basis(Vector3.RIGHT, 0.3), Vector3(7.0, 0.6, 3.0)))
	for k in 4:
		barrels(b, T(rng.randf_range(-4, 6), 0, rng.randf_range(-6, 8), rng.randf() * TAU), 1 + k % 2)
	skeleton(b, T(-2.5, 0, 9.5, 0.9))
	flush(b, root, "Wreck", 600.0)
	chest(root, Vector3(0.4, 0.2, -3.0), 0.5, 2, "Baú do capitão")
	note(root, Vector3(-2.0, 0.0, 9.0), 0.0, "wreck")


## Ossada do Gigante: crânio do tamanho de uma carroça e costelas como portões no deserto.
func _giant_bones(parent: Node3D, i: int) -> void:
	var pl: Array = wg.places[i]
	var root := Node3D.new()
	root.name = "OssadaDoGigante"
	root.position = Vector3(pl[2], wg.place_h[i], pl[3])
	root.rotation.y = 1.1
	parent.add_child(root)
	discovery(root, pl[0], "bones", 40.0)
	var b := Batch.new()
	var skull := SphereMesh.new()
	skull.radius = 3.2
	skull.height = 4.0
	skull.radial_segments = 14
	skull.rings = 8
	b.add(skull, Transform3D(Basis().scaled(Vector3(1.0, 0.8, 1.5)), Vector3(0, 1.0, -14.0)), "bone")
	b.cols.append([Vector3(6.0, 3.0, 9.0), T(0, 1.2, -14.0)])
	for k in 9:
		var rib := TorusMesh.new()
		rib.inner_radius = 5.6 - absf(k - 3.0) * 0.4
		rib.outer_radius = rib.inner_radius + 0.45
		rib.rings = 18
		rib.ring_segments = 5
		b.add(rib, Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.FORWARD, 0.15 * (k % 2)), Vector3(0, -0.8, -8.0 + k * 2.2)), "bone")
	for k in 14:
		cyl(b, "bone", 0.5, 0.6, 1.6, T(0, 0.5, -10.0 + k * 1.7) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), 8)
	flush(b, root, "Bones", 900.0)
	chest(root, Vector3(2.0, 0, -9.0), 0.3, 1, "Mantimentos do estudioso")
	note(root, Vector3(1.0, 0, -8.0), 0.0, "bones")


## A gruta atrás da cachoeira: a boca fica no pé do paredão, escondida pela água caindo.
func _waterfall_cave(root: Node3D, caves_root: Node3D) -> void:
	var lx := WorldGen.LAKE.x + 3.0
	var lz := WorldGen.LAKE.y - 67.0
	var gy := wg.height(lx, lz)
	var ent := Node3D.new()
	ent.name = "WaterfallCave"
	ent.position = Vector3(lx, gy, lz)
	root.add_child(ent)
	discovery(ent, "Gruta da Cascata", "cave", 12.0)
	var b := Batch.new()
	b.add(QuadMesh.new(), T(0, 1.5, -0.6) * Transform3D(Basis().scaled(Vector3(2.6, 3.0, 1.0)), Vector3.ZERO), "mouth")
	for sx: float in [-1.0, 1.0]:
		box(b, "stone", Vector3(1.6, 3.6, 1.6), T(sx * 1.9, 1.6, -0.4, sx * 0.2), true)
	box(b, "stone", Vector3(4.6, 1.2, 1.8), T(0, 3.6, -0.5), true)
	flush(b, ent, "Mouth", 300.0)
	var door := StaticBody3D.new()
	door.name = "CaveDoor"
	door.set_script(load(CAVE_DOOR))
	door.set("cave_name", "Gruta da Cascata")
	door.position = Vector3(0, 1.0, 0.3)
	door.set("hidden_on_map", true)
	ent.add_child(door)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.4, 2.0, 1.0)
	cs.shape = sh
	door.add_child(cs)
	var origin := CAVE_ORIGIN + Vector3(4 * 320.0, 0, 0)
	var inside := _cave_interior(caves_root, 4, origin, "Gruta da Cascata")
	door.set("target", inside[0])
	door.set("target_yaw", inside[1])
	(inside[2] as Node).set("target", Vector3(lx, gy + 0.3, lz + 2.5))
	(inside[2] as Node).set("target_yaw", PI)
	note(inside[2].get_parent() as Node3D, (inside[2] as Node3D).position + Vector3(1.6, -1.0, -2.0), 0.0, "waterfall")



# ================================================================ rotas (caravanas, viajantes)

var routes: Array = []   # [nome, PackedVector3Array]


func _route(pts: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in pts.size() - 1:
		var a: Vector2 = pts[k]
		var c: Vector2 = pts[k + 1]
		var n := maxi(1, int(a.distance_to(c) / 4.0))
		for j in n:
			var p := a.lerp(c, float(j) / n)
			var h := wg.height(p.x, p.y)
			if wg.river_dist(p.x, p.y) < wg.river_half_width(p.x) + 3.0:
				h = maxf(h, wg.water_level(p.x) + 0.62)   # ponte
			out.append(Vector3(p.x, h, p.y))
	var last: Vector2 = pts[pts.size() - 1]
	out.append(Vector3(last.x, wg.height(last.x, last.y), last.y))
	return out


func build_routes() -> void:
	var R := WorldGen.ROADS
	var r0: Array = (R[0] as Array).duplicate()
	r0.reverse()
	var a: Array = r0 + [Vector2(-12, 0)] + R[1]
	routes.append(["Moinho-Valdoria", _route(a)])
	routes.append(["Valdoria-Porto Sal", _route(R[6])])
	routes.append(["Valdoria-Oasis", _route(R[7])])
	var r4: Array = (R[4] as Array).duplicate()
	routes.append(["Valdoria-Pedra Funda", _route(r4)])


## Textura redonda e macia para fumaça/vapor (sem ela cada partícula era um quadrado cinza).
static var _soft: GradientTexture2D
static func _soft_tex() -> GradientTexture2D:
	if _soft == null:
		_soft = GradientTexture2D.new()
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 64
		_soft.height = 64
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.5, Color(1, 1, 1, 0.45))
		_soft.gradient = g
	return _soft
