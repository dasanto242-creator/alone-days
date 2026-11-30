extends RefCounted
## Gera o mundo em volta da área de teste (usado por tools/build_scenes.gd):
## - terreno de 2 km x 2 km: vale plano no meio (início), colinas, quatro maciços de montanha
##   (com cavernas), cordilheira com neve na borda, platôs para vilas/cidade e estradas
##   (pedaços de 128 m para o celular só desenhar o que está na tela + colisão por mapa de altura);
## - floresta de pinheiros (perto: modelo 3D; longe: 2 cartões com a imagem do pinheiro);
## - pedras; grama que balança (em pedaços com distância máxima de desenho);
## - materiais com as texturas de assets/textures/world.

const SIZE := 2048.0
const CHUNK := 128.0
const RES := 20                       # quadrados por pedaço (6,4 m)
const FLAT := 88.0                    # meia-largura da área plana
const NEAR_CELL := 48.0               # célula dos pinheiros 3D (perto)
const TEX := "res://assets/textures/world/"
const NATURE := "res://assets/models/nature/"
const MAT_DIR := "res://assets/materials/"

var n_hills := FastNoiseLite.new()
var n_mount := FastNoiseLite.new()
var n_forest := FastNoiseLite.new()
var materials := {}
## Áreas sem árvores/grama/pedras: [centro x, centro z, meia-largura x, meia-largura z]
var keep_clear: Array = []


# ================================================================ lugares do mapa
## [nome, tipo, x, z, raio do platô]
const PLACES := [
	["Vila do Moinho", "village", -360.0, -40.0, 58.0],
	["Pedra Funda", "village", 240.0, -380.0, 52.0],
	["Valdoria", "city", 420.0, 260.0, 98.0],
	["Recanto", "hamlet", -300.0, 380.0, 40.0],
	["Acampamento do Corvo", "camp", -560.0, 240.0, 16.0],
	["Acampamento da Ravina", "camp", 600.0, -180.0, 16.0],
	["Torre Velha", "ruin", -150.0, -250.0, 13.0],
	["Ruínas do Vigia", "ruin", 160.0, 330.0, 13.0],
	["Capela Esquecida", "ruin", -760.0, -120.0, 13.0],
	["Forte Partido", "ruin", 700.0, 620.0, 15.0],
	["Altar de Pedra", "ruin", 300.0, 680.0, 12.0],
]
## Maciços de montanha: [x, z, raio, altura]
const MASSIFS := [[-560.0, -560.0, 270.0, 235.0], [540.0, -640.0, 230.0, 205.0], [-640.0, 580.0, 250.0, 215.0],
	[840.0, 260.0, 210.0, 185.0]]
## Estradas de terra (pontos x, z); onde cruzam o rio ganham ponte.
const ROADS := [
	[Vector2(-12, -88), Vector2(-50, -150), Vector2(-160, -150), Vector2(-260, -90), Vector2(-318, -52)],
	[Vector2(-12, 88), Vector2(40, 150), Vector2(150, 200), Vector2(260, 245), Vector2(352, 260)],
	[Vector2(-12, -88), Vector2(40, -170), Vector2(120, -260), Vector2(200, -345)],
	[Vector2(-372, 10), Vector2(-392, 120), Vector2(-360, 250), Vector2(-312, 345)],
	[Vector2(420, 192), Vector2(430, 60), Vector2(400, -80), Vector2(320, -250), Vector2(275, -345)],
	[Vector2(-160, -150), Vector2(-150, -235)],
]

var place_h := []          # altura do platô de cada lugar
var caves := []            # [x, z, direção da boca (Vector2), altura do chão]
var road_segs := []        # [a, b] em Vector2


func _init_places() -> void:
	for p in PLACES:
		place_h.append(_raw_height(p[2], p[3]))
	for r in ROADS:
		for i in r.size() - 1:
			road_segs.append([r[i], r[i + 1]])
	# cavernas: na encosta de cada maciço, com a boca virada para o meio do mapa
	for m in MASSIFS:
		var c := Vector2(m[0], m[1])
		var dir := -c.normalized()
		var mr: float = m[2]
		var best: Vector2 = c + dir * mr * 0.5
		for k in range(20, 95, 3):
			var pt: Vector2 = c + dir * mr * k / 100.0
			if _raw_height(pt.x, pt.y) < m[3] * 0.32:
				break
			best = pt
		caves.append([best.x, best.y, dir, _raw_height(best.x, best.y)])
	# platôs pequenos na boca das cavernas
	for c in caves:
		place_h.append(c[3])


func place_count() -> int:
	return PLACES.size()


## Distância (m) até a estrada mais próxima.
func road_dist(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := INF
	for sg in road_segs:
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func _init() -> void:
	n_hills.seed = 11
	n_hills.frequency = 0.0065
	n_hills.fractal_octaves = 4
	n_mount.seed = 23
	n_mount.frequency = 0.0032
	n_mount.fractal_octaves = 5
	n_forest.seed = 31
	n_forest.frequency = 0.012
	n_forest.fractal_octaves = 2
	_init_places()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MAT_DIR))


static func _smooth(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


# ================================================================ rio
# Um rio atravessa o mapa de oeste para leste, serpenteando ao sul da área inicial (passa sob a
# ponte da estrada) e alargando num remanso a leste. O leito é escavado no terreno; a água fica
# 0,55 m abaixo da margem e tem ~1 m de fundo no meio (dá para atravessar a pé ou a cavalo).
const RIVER_X0 := -1000.0
const RIVER_X1 := 1000.0
const RIVER_DROP := 0.55       # da margem até a água
const RIVER_DEPTH := 1.0       # da água até o fundo, no meio
const RIVER_BANK := 6.0        # largura do barranco


func river_z(x: float) -> float:
	return 58.0 + 14.0 * sin(x * 0.018 + 0.6) + 7.0 * sin(x * 0.047 + 2.1)


func river_slope(x: float) -> float:
	return 14.0 * 0.018 * cos(x * 0.018 + 0.6) + 7.0 * 0.047 * cos(x * 0.047 + 2.1)


func river_half_width(x: float) -> float:
	return 4.5 + 7.5 * exp(-pow((x - 150.0) / 32.0, 2.0)) + 1.2 * sin(x * 0.09)


## Margem irregular: enseadas e prainhas (a linha d'água não fica reta).
func bank_wobble(x: float, z: float) -> float:
	return n_hills.get_noise_2d(x * 4.0, z * 4.0) * 1.4 + n_mount.get_noise_2d(x * 9.0, z * 9.0) * 0.5


## Distância (horizontal) até o meio do rio.
func river_dist(x: float, z: float) -> float:
	if x < RIVER_X0 - 20.0 or x > RIVER_X1 + 20.0:
		return 9999.0
	return absf(z - river_z(x)) / sqrt(1.0 + pow(river_slope(x), 2.0))


## Nível da água (m): quase plano, descendo de leve para leste (a correnteza vai para +x).
func water_level(x: float) -> float:
	return -RIVER_DROP - 0.0025 * x


## Altura do terreno (m) no ponto (x, z), com o leito do rio escavado. Nos morros o rio corta
## um vale (o terreno desce em rampa até a margem), então a água nunca sobe ladeira.
func height(x: float, z: float) -> float:
	var b := _padded(x, z)
	var d := river_dist(x, z)
	if d > 160.0:
		return b
	var w := river_half_width(x) + bank_wobble(x, z)
	var wl := water_level(x)
	if d < w:
		var u := d / w
		return minf(b, wl - RIVER_DEPTH * (1.0 - u * u))
	var e := d - w
	var valley := wl + 0.12 * e + 0.011 * e * e
	# mínimo suave (sem quina onde o vale encontra o terreno)
	var k := 1.5
	var hh := clampf(0.5 + 0.5 * (valley - b) / k, 0.0, 1.0)
	return lerpf(valley, b, hh) - k * hh * (1.0 - hh)


func base_height(x: float, z: float) -> float:
	return _padded(x, z)


## Terreno com os platôs das vilas, acampamentos, ruínas e bocas de caverna (sem o rio).
func _padded(x: float, z: float) -> float:
	var h := _raw_height(x, z)
	var n := place_h.size()
	for i in n:
		var px: float
		var pz: float
		var r: float
		if i < PLACES.size():
			px = PLACES[i][2]
			pz = PLACES[i][3]
			r = PLACES[i][4]
		else:
			var c: Array = caves[i - PLACES.size()]
			px = c[0]
			pz = c[1]
			r = 7.0
		var d := Vector2(x - px, z - pz).length()
		if d < r + 30.0:
			h = lerpf(place_h[i], h, _smooth(r, r + 30.0, d))
	return h


## Relevo natural: colinas, maciços com cristas e a cordilheira na borda do mapa.
func _raw_height(x: float, z: float) -> float:
	var d := maxf(absf(x), absf(z)) - FLAT
	if d <= 0.0:
		return 0.0
	var hills := (n_hills.get_noise_2d(x, z) * 0.5 + 0.5) * 30.0 * _smooth(0.0, 80.0, d)
	var ridge := pow(1.0 - absf(n_mount.get_noise_2d(x, z)), 2.3)
	var mount := 0.0
	for m in MASSIFS:
		var k: float = Vector2(x - m[0], z - m[1]).length() / float(m[2])
		if k < 1.0:
			mount += float(m[3]) * pow(_smooth(1.0, 0.15, k), 1.3) * (0.35 + 0.65 * ridge)
	var edge := _smooth(760.0, 990.0, maxf(absf(x), absf(z)))
	mount += 250.0 * edge * (0.4 + 0.6 * ridge)
	return (hills + mount) * _smooth(0.0, 30.0, d)


func normal(x: float, z: float) -> Vector3:
	var e := 1.5
	var dx := height(x + e, z) - height(x - e, z)
	var dz := height(x, z + e) - height(x, z - e)
	return Vector3(-dx, 2.0 * e, -dz).normalized()


func _cleared(x: float, z: float, margin := 0.0) -> bool:
	if river_dist(x, z) < river_half_width(x) + 2.6 + margin:
		return true
	for i in PLACES.size():
		if Vector2(x - PLACES[i][2], z - PLACES[i][3]).length() < float(PLACES[i][4]) + 4.0 + margin:
			return true
	for c in caves:
		if Vector2(x - c[0], z - c[1]).length() < 14.0 + margin:
			return true
	if road_dist(x, z) < 4.0 + margin:
		return true
	for r in keep_clear:
		if absf(x - r[0]) < r[2] + margin and absf(z - r[1]) < r[3] + margin:
			return true
	return false


# ================================================================ materiais

func _tex(name: String) -> Texture2D:
	return load(TEX + name + ".png") as Texture2D


func _save_mat(name: String, m: Material) -> Material:
	var path := MAT_DIR + name + ".tres"
	ResourceSaver.save(m, path)
	m.take_over_path(path)
	materials[name] = m
	return m


## Material de superfície com textura projetada no mundo (paredes, chão, caixas...).
func surface_mat(name: String, tex: String, tile_m: float, roughness := 0.9, tint := Color.WHITE) -> StandardMaterial3D:
	if materials.has(name):
		return materials[name]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(tex + "_albedo")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = _tex(tex + "_normal")
	m.normal_scale = 1.0
	m.roughness = roughness
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3.ONE / tile_m
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _save_mat(name, m) as StandardMaterial3D


func make_materials() -> void:
	var t := ShaderMaterial.new()
	t.shader = load("res://shaders/terrain.gdshader")
	for s in ["grass_albedo", "grass_normal", "dirt_albedo", "dirt_normal", "rock_albedo", "rock_normal", "snow_albedo", "macro_noise"]:
		t.set_shader_parameter(s, _tex(s))
	_save_mat("terrain", t)
	var needles := ShaderMaterial.new()
	needles.shader = load("res://shaders/foliage.gdshader")
	needles.set_shader_parameter("albedo_tex", _tex("pine_needles"))
	needles.set_shader_parameter("mode", 1.0)
	needles.set_shader_parameter("tree_height", 11.0)
	needles.set_shader_parameter("wind_strength", 0.35)
	needles.set_shader_parameter("wind_speed", 0.9)
	needles.set_shader_parameter("alpha_cut", 0.38)
	needles.set_shader_parameter("tint", Color(0.95, 1.0, 0.92))
	_save_mat("pine_needles", needles)
	var far := ShaderMaterial.new()
	far.shader = load("res://shaders/foliage.gdshader")
	far.set_shader_parameter("albedo_tex", load(NATURE + "pine_far.png"))
	far.set_shader_parameter("mode", 1.0)
	far.set_shader_parameter("tree_height", 11.0)
	far.set_shader_parameter("wind_strength", 0.12)
	far.set_shader_parameter("alpha_cut", 0.4)
	far.set_shader_parameter("base_shade", 0.85)
	far.set_shader_parameter("tint", Color(1.15, 1.2, 1.15))
	far.set_shader_parameter("translucency", 0.15)
	_save_mat("pine_far", far)
	var grass := ShaderMaterial.new()
	grass.shader = load("res://shaders/foliage.gdshader")
	grass.set_shader_parameter("albedo_tex", _tex("grass_blades"))
	grass.set_shader_parameter("mode", 0.0)
	grass.set_shader_parameter("wind_strength", 0.13)
	grass.set_shader_parameter("wind_speed", 1.6)
	grass.set_shader_parameter("alpha_cut", 0.35)
	grass.set_shader_parameter("base_shade", 0.62)
	grass.set_shader_parameter("tint", Color(0.92, 0.95, 0.85))
	_save_mat("grass_blades", grass)
	var g2 := ShaderMaterial.new()
	g2.shader = load("res://shaders/grass.gdshader")
	_save_mat("grass", g2)
	var bush := ShaderMaterial.new()
	bush.shader = load("res://shaders/grass.gdshader")
	bush.set_shader_parameter("fade_start", 70.0)
	bush.set_shader_parameter("fade_end", 90.0)
	bush.set_shader_parameter("wind_strength", 0.03)
	_save_mat("bush", bush)
	var water := ShaderMaterial.new()
	water.shader = load("res://shaders/water.gdshader")
	water.set_shader_parameter("normal_tex", _tex("water_normal"))
	water.set_shader_parameter("foam_tex", _tex("water_foam"))
	_save_mat("water", water)
	var reeds := ShaderMaterial.new()
	reeds.shader = load("res://shaders/grass.gdshader")
	reeds.set_shader_parameter("fade_start", 45.0)
	reeds.set_shader_parameter("fade_end", 60.0)
	reeds.set_shader_parameter("wind_strength", 0.12)
	_save_mat("reeds", reeds)
	var bark := StandardMaterial3D.new()
	bark.albedo_texture = _tex("bark_albedo")
	bark.normal_enabled = true
	bark.normal_texture = _tex("bark_normal")
	bark.roughness = 0.95
	_save_mat("bark", bark)
	surface_mat("rock", "rock", 2.5, 0.85)
	surface_mat("plaster", "plaster", 3.4, 0.92)
	surface_mat("wood", "wood", 2.0, 0.8)
	surface_mat("wood_dark", "wood", 2.0, 0.8, Color(0.62, 0.55, 0.5))
	surface_mat("roof", "roof", 2.2, 0.75)
	surface_mat("concrete", "concrete", 3.0, 0.9, Color(0.78, 0.77, 0.74))
	surface_mat("dirt_road", "dirt", 2.4, 0.96, Color(0.92, 0.84, 0.74))


# ================================================================ terreno

## Cor de vértice do terreno perto do rio (o shader usa): r = cascalho/lama da margem,
## g = molhado (escuro e brilhante), b = debaixo d'água (leito: cor esverdeada e luz dançando).
func shore_color(x: float, z: float, h: float) -> Color:
	var d := river_dist(x, z)
	if d > 60.0:
		return Color(0, 0, 0)
	var wl := water_level(x)
	var above := h - wl
	var w := river_half_width(x)
	var band := 1.8 + 2.6 * (n_forest.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5)
	var gravel := clampf(1.0 - (d - w) / band, 0.0, 1.0) * clampf(1.0 - (above - 0.3) / 1.2, 0.0, 1.0)
	var wet := clampf(1.0 - above / 0.35, 0.0, 1.0)
	var under := clampf(-above / 0.9, 0.0, 1.0)
	return Color(gravel, wet, under)


func build_terrain() -> Node3D:
	var root := Node3D.new()
	root.name = "Terrain"
	var mat: Material = materials["terrain"]
	var half := SIZE * 0.5
	var n := int(SIZE / CHUNK)
	for cj in n:
		for ci in n:
			var x0 := -half + ci * CHUNK
			var z0 := -half + cj * CHUNK
			var flat := true
			for j in RES + 1:
				for i in RES + 1:
					if height(x0 + i * CHUNK / RES, z0 + j * CHUNK / RES) != 0.0:
						flat = false
						break
				if not flat:
					break
			var river := false
			for k in 9:
				var rx := x0 + CHUNK * k / 8.0
				var rz := river_z(rx)
				if rz > z0 - 30.0 and rz < z0 + CHUNK + 30.0:
					river = true
			var res := 1 if flat else RES
			for pl in PLACES:
				if pl[2] + pl[4] + 30.0 > x0 and pl[2] - pl[4] - 30.0 < x0 + CHUNK \
						and pl[3] + pl[4] + 30.0 > z0 and pl[3] - pl[4] - 30.0 < z0 + CHUNK:
					res = 40   # vilas: 3,2 m (bordas do platô suaves)
			if river and x0 + CHUNK > RIVER_X0 and x0 < RIVER_X1:
				res = 64   # 2 m: margens e leito bem definidos
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for j in res + 1:
				for i in res + 1:
					var x := x0 + i * CHUNK / res
					var z := z0 + j * CHUNK / res
					var hv := height(x, z)
					st.set_normal(Vector3.UP if flat else normal(x, z))
					st.set_uv(Vector2(x, z) * 0.1)
					st.set_color(shore_color(x, z, hv) if river else Color(0, 0, 0))
					st.add_vertex(Vector3(x, hv, z))
			for j in res:
				for i in res:
					var a := j * (res + 1) + i
					st.add_index(a)
					st.add_index(a + 1)
					st.add_index(a + res + 1)
					st.add_index(a + 1)
					st.add_index(a + res + 2)
					st.add_index(a + res + 1)
			st.generate_tangents()
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [ci, cj]
			mi.mesh = st.commit()
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 900.0
			root.add_child(mi)
	# colisão: mapa de altura (513 x 513 pontos a cada 2 m), escalado
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	var w := int(SIZE / 2.0) + 1
	var step := SIZE / float(w - 1)
	var data := PackedFloat32Array()
	data.resize(w * w)
	for j in w:
		for i in w:
			data[j * w + i] = height(-half + i * step, -half + j * step)
	var hm := HeightMapShape3D.new()
	hm.map_width = w
	hm.map_depth = w
	hm.map_data = data
	var col := CollisionShape3D.new()
	col.name = "HeightMap"
	col.shape = hm
	col.scale = Vector3(step, 1.0, step)
	body.add_child(col)
	return root


# ================================================================ floresta e pedras

func _mesh_from(path: String, surface_mats: Array) -> ArrayMesh:
	var scn := (load(path) as PackedScene).instantiate()
	var mi := scn.find_child("*", true, false) as MeshInstance3D
	if mi == null:
		for c in scn.find_children("*", "MeshInstance3D", true, false):
			mi = c
			break
	var src := mi.mesh as ArrayMesh
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), src.surface_get_arrays(s))
		out.surface_set_material(s, surface_mats[mini(s, surface_mats.size() - 1)])
	scn.free()
	return out


func _impostor_mesh(h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := h * 0.5
	for a in [0.0, PI * 0.5]:
		var s := Vector3(cos(a), 0, sin(a)) * w * 0.5
		var n := Vector3(-sin(a), 0, cos(a))
		var v := [Vector3(-s.x, -0.2, -s.z), Vector3(s.x, -0.2, s.z), Vector3(s.x, h - 0.2, s.z), Vector3(-s.x, h - 0.2, -s.z)]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_uv(uv[idx])
			st.add_vertex(v[idx])
	return st.commit()


func build_forest() -> Node3D:
	var root := Node3D.new()
	root.name = "Forest"
	root.set_script(load("res://scripts/world/forest_quality.gd"))
	var pines := [_mesh_from(NATURE + "pine_a.glb", [materials["bark"], materials["pine_needles"]]),
		_mesh_from(NATURE + "pine_b.glb", [materials["bark"], materials["pine_needles"]])]
	var heights := [9.5, 12.5]
	ResourceSaver.save(pines[0], NATURE + "pine_a_mesh.res")
	ResourceSaver.save(pines[1], NATURE + "pine_b_mesh.res")
	var far := _impostor_mesh(10.4)
	far.surface_set_material(0, materials["pine_far"])
	var rocks := [_mesh_from(NATURE + "rock_a.glb", [materials["rock"]]), _mesh_from(NATURE + "rock_b.glb", [materials["rock"]])]
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var half := SIZE * 0.5
	var n := int(SIZE / CHUNK)
	var chunks := {}   # Vector2i -> {"near": [[], []], "far": [], "rocks": [[], []]}
	var near_cells := {}   # pinheiros 3D em células menores (só as perto são desenhadas)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.28
	trunk.height = 4.0
	var grid := 15.0
	var count := 0
	var z := -half + 8.0
	while z < half - 8.0:
		var x := -half + 8.0
		while x < half - 8.0:
			var px := x + rng.randf_range(-6.0, 6.0)
			var pz := z + rng.randf_range(-6.0, 6.0)
			x += grid
			var d := maxf(absf(px), absf(pz)) - FLAT
			if d < -34.0 or _cleared(px, pz, 4.0):
				continue
			var f := n_forest.get_noise_2d(px, pz)
			var h := height(px, pz)
			var nrm := normal(px, pz)
			if f < -0.12 + (0.25 if d < 0 else 0.0) or h > 112.0 + f * 30.0 or nrm.y < 0.8:
				continue
			var key := Vector2i(int(floor((px + half) / CHUNK)), int(floor((pz + half) / CHUNK)))
			if not chunks.has(key):
				chunks[key] = {"near": [[], []], "far": [], "shapes": []}
			var kind := rng.randi() % 2
			var s := rng.randf_range(0.8, 1.25)
			var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(px, h - 0.15, pz))
			chunks[key]["near"][kind].append(t)
			var cell := Vector2i(int(floor((px + half) / NEAR_CELL)), int(floor((pz + half) / NEAR_CELL)))
			if not near_cells.has(cell):
				near_cells[cell] = [[], []]
			near_cells[cell][kind].append(t)
			var fs: float = s * float(heights[kind]) / 10.0
			chunks[key]["far"].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * fs), t.origin))
			chunks[key]["shapes"].append(Vector3(px, h + 2.0 * s, pz))
			count += 1
		z += grid
	# pedras espalhadas (mais nas encostas)
	var rock_count := 0
	for i in 1700:
		var px := rng.randf_range(-half + 10, half - 10)
		var pz := rng.randf_range(-half + 10, half - 10)
		var d := maxf(absf(px), absf(pz)) - FLAT
		if d < -20.0 or _cleared(px, pz, 3.0):
			continue
		var h := height(px, pz)
		var key := Vector2i(int(floor((px + half) / CHUNK)), int(floor((pz + half) / CHUNK)))
		if not chunks.has(key):
			chunks[key] = {"near": [[], []], "far": [], "shapes": []}
		if not chunks[key].has("rocks"):
			chunks[key]["rocks"] = [[], []]
		var s := rng.randf_range(0.5, 2.2) * (1.0 + clampf(d / 200.0, 0.0, 1.5))
		var nrm := normal(px, pz)
		var b := Basis(Quaternion(Vector3.UP, nrm)) * Basis(Vector3.UP, rng.randf() * TAU)
		chunks[key]["rocks"][rng.randi() % 2].append(Transform3D(b.scaled(Vector3.ONE * s), Vector3(px, h - 0.15 * s, pz)))
		chunks[key]["shapes"].append(Vector4(px, h + 0.25 * s, pz, 0.75 * s))
		rock_count += 1
	for key in chunks:
		var c: Dictionary = chunks[key]
		var node := Node3D.new()
		node.name = "Chunk_%d_%d" % [key.x, key.y]
		root.add_child(node)
		if not c["far"].is_empty():
			node.add_child(_mmi("Far", far, c["far"], 140.0, 680.0, false))
		if c.has("rocks"):
			for kind in 2:
				if not c["rocks"][kind].is_empty():
					node.add_child(_mmi("Rocks%d" % kind, rocks[kind], c["rocks"][kind], 0.0, 450.0, true))
		var body := StaticBody3D.new()
		body.name = "Collision"
		body.collision_layer = 1
		body.collision_mask = 0
		node.add_child(body)
		var k := 0
		for sp in c["shapes"]:
			var col := CollisionShape3D.new()
			col.name = "S%d" % k
			k += 1
			if sp is Vector3:
				col.shape = trunk
				col.position = sp
			else:
				var sph := SphereShape3D.new()
				sph.radius = sp.w
				col.shape = sph
				col.position = Vector3(sp.x, sp.y, sp.z)
			body.add_child(col)
	var near_root := Node3D.new()
	near_root.name = "Near"
	root.add_child(near_root)
	for cell in near_cells:
		var node := Node3D.new()
		node.name = "Cell_%d_%d" % [cell.x, cell.y]
		near_root.add_child(node)
		for kind in 2:
			if not near_cells[cell][kind].is_empty():
				var pm := _mmi("Pines%d" % kind, pines[kind], near_cells[cell][kind], 0.0, 100.0, true)
				# cópia das posições (a física das árvores lê daqui; o buffer da GPU nem sempre)
				pm.set_meta("xforms", near_cells[cell][kind])
				node.add_child(pm)
	print("  floresta: %d pinheiros, %d pedras, %d pedaços" % [count, rock_count, chunks.size()])
	return root


func _mmi(name: String, mesh: Mesh, xforms: Array, vis_begin: float, vis_end: float, shadows: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = name
	mmi.multimesh = mm
	mmi.visibility_range_begin = vis_begin
	mmi.visibility_range_end = vis_end
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


# ================================================================ grama

## Tufo de grama de verdade: 9 lâminas finas (sem textura nem transparência, que no celular é
## o que mais pesa), cada uma curvada, com a base escura e a ponta clara (cor por vértice) e
## UV.y = altura (0 base, 1 ponta) para o vento e o empurrão.
func _grass_clump(blades := 9, radius := 0.16, seed := 5) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in blades:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * radius
		var base := Vector3(cos(a) * r, 0.0, sin(a) * r)
		var h := rng.randf_range(0.2, 0.48)
		var w := rng.randf_range(0.02, 0.032)
		var face := rng.randf() * TAU
		var side := Vector3(cos(face), 0, sin(face)) * w
		var bend_dir := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.06, 0.16)
		var mid := base + Vector3(0, h * 0.55, 0) + bend_dir * 0.35
		var tip := base + Vector3(0, h, 0) + bend_dir
		var c0 := Color(0.3, 0.36, 0.17)
		var c1 := Color(0.5, 0.6, 0.3)
		var c2 := Color(0.72, 0.76, 0.45)
		var n := Vector3(-sin(face), 0.35, cos(face)).normalized()
		var verts := [base - side, base + side, mid + side * 0.7, mid - side * 0.7, tip]
		var cols := [c0, c0, c1, c1, c2]
		var hs := [0.0, 0.0, 0.55, 0.55, 1.0]
		for idx in [0, 1, 2, 0, 2, 3, 3, 2, 4]:
			st.set_normal(n)
			st.set_color(cols[idx])
			st.set_uv(Vector2(0.5, hs[idx]))
			st.add_vertex(verts[idx])
	var m := st.commit()
	m.surface_set_material(0, materials["grass"])
	return m


## Flor: haste + 5 pétalas em estrela (cor vem da instância).
func _flower_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := 0.36
	var stem := Color(0.3, 0.45, 0.2)
	for k in 2:
		var a := k * PI * 0.5
		var s := Vector3(cos(a), 0, sin(a)) * 0.006
		for v in [-s, s, s + Vector3(0, h, 0), -s, s + Vector3(0, h, 0), -s + Vector3(0, h, 0)]:
			st.set_normal(Vector3.UP)
			st.set_color(stem)
			st.set_uv(Vector2(0.5, v.y / h))
			st.add_vertex(v)
	var top := Vector3(0, h, 0)
	for p in 5:
		var a0 := p * TAU / 5.0
		var a1 := a0 + 0.55
		var a2 := a0 - 0.55
		var tip := top + Vector3(cos(a0) * 0.05, 0.012, sin(a0) * 0.05)
		for v in [top, top + Vector3(cos(a1) * 0.022, 0.004, sin(a1) * 0.022), tip,
				top, tip, top + Vector3(cos(a2) * 0.022, 0.004, sin(a2) * 0.022)]:
			st.set_normal(Vector3.UP)
			st.set_color(Color(1, 1, 1))
			st.set_uv(Vector2(0.5, 1.0))
			st.add_vertex(v)
	var m := st.commit()
	m.surface_set_material(0, materials["grass"])
	return m


## Grama em pedaços de 12 m (o celular só desenha os pedaços perto e na tela), mais densa perto
## do caminho do jogador; flores espalhadas em manchas.
func build_grass() -> Node3D:
	var root := Node3D.new()
	root.name = "Grass"
	root.set_script(load("res://scripts/world/grass_field.gd"))
	var clumps := [_grass_clump(12, 0.17, 5), _grass_clump(12, 0.22, 9)]
	var flower := _flower_mesh()
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var size := 12.0
	var extent := 108.0
	var total := 0
	var flowers := 0
	var palette := [Color(0.95, 0.93, 0.85), Color(0.98, 0.82, 0.25), Color(0.62, 0.45, 0.85), Color(0.85, 0.2, 0.15),
		Color(0.4, 0.55, 0.95)]
	# células: o vale do começo inteiro + o entorno das vilas e da cidade (onde o jogador anda)
	var cells_list := []
	var seen := {}
	var areas := [[0.0, 0.0, extent]]
	for pl in PLACES:
		if pl[1] in ["village", "city", "hamlet"]:
			areas.append([pl[2], pl[3], float(pl[4]) + 36.0])
	for a in areas:
		var gz := floorf((a[1] - a[2]) / size) * size
		while gz < a[1] + a[2]:
			var gx := floorf((a[0] - a[2]) / size) * size
			while gx < a[0] + a[2]:
				var k := Vector2i(int(gx), int(gz))
				if not seen.has(k):
					seen[k] = true
					cells_list.append(Vector2(gx, gz))
				gx += size
			gz += size
	for cell_pos: Vector2 in cells_list:
		var cx := cell_pos.x
		var cz := cell_pos.y
		if true:
			var xs: Array = [[], []]
			var cols: Array = [[], []]
			var fx: Array = []
			var fc: Array = []
			var per := 250
			for i in per:
				var px := cx + rng.randf() * size
				var pz := cz + rng.randf() * size
				if _cleared(px, pz):
					continue
				var nrm := normal(px, pz)
				if nrm.y < 0.86:
					continue
				# manchas: a densidade varia com um ruído (clareiras e touceiras)
				var dens := n_forest.get_noise_2d(px * 3.1, pz * 3.1) * 0.5 + 0.65
				if rng.randf() > dens:
					continue
				var s := rng.randf_range(0.75, 1.3)
				var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.35), s))
				var kind := rng.randi() % 2
				xs[kind].append(Transform3D(b, Vector3(px, height(px, pz) - 0.02, pz)))
				var g := rng.randf_range(0.85, 1.12)
				var dry := clampf(n_hills.get_noise_2d(px * 2.0, pz * 2.0) * 0.8 + 0.3, 0.0, 1.0)
				cols[kind].append(Color(g * (1.0 + 0.16 * dry), g * (1.0 - 0.02 * dry), g * (0.85 - 0.25 * dry)))
				var fl := n_mount.get_noise_2d(px * 4.0, pz * 4.0)
				if fl > 0.25 and rng.randf() < 0.32:
					var fs := rng.randf_range(0.7, 1.2)
					var fp := Vector3(px + rng.randf_range(-0.2, 0.2), height(px, pz) - 0.02, pz + rng.randf_range(-0.2, 0.2))
					fx.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * fs), fp))
					fc.append(palette[int(absf(fl * 37.0 + px * 0.01)) % palette.size()])
			var cell := Node3D.new()
			cell.name = "C_%d_%d" % [int(cx), int(cz)]
			var used := false
			for kind in 2:
				if xs[kind].is_empty():
					continue
				cell.add_child(_colored_mmi("G%d" % kind, clumps[kind], xs[kind], cols[kind], 30.0))
				total += xs[kind].size()
				used = true
			if not fx.is_empty():
				cell.add_child(_colored_mmi("Flowers", flower, fx, fc, 26.0))
				flowers += fx.size()
				used = true
			if used:
				root.add_child(cell)
			else:
				cell.free()
	print("  grama: %d tufos, %d flores" % [total, flowers])
	return root


func _colored_mmi(name: String, mesh: Mesh, xforms: Array, colors: Array, vis_end: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = name
	mmi.multimesh = mm
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 6.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


# ================================================================ rio (água)

## Faixa de água ao longo do rio (a cada 2 m), com UV.x = de margem a margem e UV.y = distância
## rio abaixo (a correnteza anda nesse sentido). Devolve também as amostras usadas pelo jogo
## (beber, passos na água, mapa, som): Vector4(x, z, nível, meia-largura).
func build_river() -> Node3D:
	var root := Node3D.new()
	root.name = "River"
	root.set_script(load("res://scripts/world/river.gd"))
	var samples := PackedVector4Array()
	var step := 2.0
	var cols := 13
	var x := RIVER_X0
	var along := 0.0
	var rows: Array = []
	while x <= RIVER_X1:
		var z := river_z(x)
		var sl := river_slope(x)
		var nrm := Vector2(-sl, 1.0).normalized()
		var dir := Vector2(1.0, sl).normalized()
		var hw := river_half_width(x)
		var w := hw + 2.6      # passa por baixo do barranco: a margem é onde o terreno corta a água
		var lv := water_level(x)
		samples.append(Vector4(x, z, lv, hw))
		var v0 := clampf(1.25 * 5.5 / hw, 0.45, 1.6)   # estreito corre mais
		var row := []
		for k in cols:
			var u := k / float(cols - 1)
			var off := lerpf(-w, w, u)
			var px := x + nrm.x * off
			var pz := z + nrm.y * off
			var dep := clampf(lv - height(px, pz), 0.0, 1.5)
			var spd := v0 * clampf(1.0 - pow(off / maxf(hw, 1.0), 2.0) * 0.8, 0.15, 1.0)
			row.append([Vector3(px, lv, pz), Vector2(off, along), Color(dep / 1.5, spd / 2.0, 0.0), dir])
		rows.append(row)
		along += step * sqrt(1.0 + sl * sl)
		x += step
	# a faixa é dividida em pedaços de ~64 m para o celular só desenhar o que está na tela
	var per_rows := 32
	var piece := 0
	var r0 := 0
	while r0 < rows.size() - 1:
		var r1 := mini(r0 + per_rows, rows.size() - 1)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var skip := true
		for r in range(r0, r1):
			for k in cols - 1:
				var quad := [rows[r][k], rows[r][k + 1], rows[r + 1][k + 1], rows[r + 1][k]]
				# quadrado todo em terra seca: nem desenha
				var wet := false
				for v in quad:
					if (v[2] as Color).r > 0.0:
						wet = true
				if not wet:
					continue
				skip = false
				for idx in [0, 2, 1, 0, 3, 2]:
					var v: Array = quad[idx]
					var dv: Vector2 = v[3]
					st.set_normal(Vector3.UP)
					st.set_tangent(Plane(Vector3(dv.x, 0.0, dv.y), 1.0))
					st.set_color(v[2])
					st.set_uv(v[1])
					st.add_vertex(v[0])
		if not skip:
			var m := st.commit()
			m.surface_set_material(0, materials["water"])
			var mi := MeshInstance3D.new()
			mi.name = "Water%d" % piece
			mi.mesh = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 420.0
			root.add_child(mi)
			piece += 1
		r0 = r1
	root.set("samples", samples)
	# área de "Beber água": faixas nas duas margens (onde dá para ajoelhar)
	var area := Area3D.new()
	area.name = "DrinkZone"
	area.set_script(load("res://scripts/world/river_drink.gd"))
	area.collision_layer = 4
	area.collision_mask = 0
	area.monitoring = false
	root.add_child(area)
	var box := BoxShape3D.new()
	box.size = Vector3(6.2, 2.0, 2.6)
	for si in range(0, samples.size() - 3, 3):
		var p0 := samples[si]
		var p1 := samples[si + 3]
		var mid := Vector2((p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5)
		var dir := Vector2(p1.x - p0.x, p1.y - p0.y).normalized()
		var side := Vector2(-dir.y, dir.x)
		for sgn: float in [-1.0, 1.0]:
			var off: float = p0.w + 0.6
			var c := mid + side * off * sgn
			var cs := CollisionShape3D.new()
			cs.shape = box
			cs.position = Vector3(c.x, p0.z + 0.6, c.y)
			cs.rotation.y = -atan2(dir.y, dir.x)
			area.add_child(cs)
	return root


# ================================================================ margens do rio

## Junco: lâminas compridas (até 1,7 m) e duas taboas marrons. UV.y = altura (vento/empurrão).
func _reed_mesh(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 11:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 0.22
		var base := Vector3(cos(a) * r, 0.0, sin(a) * r)
		var h := rng.randf_range(0.8, 1.7)
		var w := rng.randf_range(0.018, 0.03)
		var face := rng.randf() * TAU
		var side := Vector3(cos(face), 0, sin(face)) * w
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.05, 0.3)
		var mid := base + Vector3(0, h * 0.55, 0) + lean * 0.3
		var tip := base + Vector3(0, h, 0) + lean
		var c0 := Color(0.22, 0.28, 0.12)
		var c1 := Color(0.38, 0.46, 0.2)
		var c2 := Color(0.62, 0.6, 0.34)
		var n := Vector3(-sin(face), 0.3, cos(face)).normalized()
		var verts := [base - side, base + side, mid + side * 0.8, mid - side * 0.8, tip]
		var cols := [c0, c0, c1, c1, c2]
		var hs := [0.0, 0.0, 0.55, 0.55, 1.0]
		for idx in [0, 1, 2, 0, 2, 3, 3, 2, 4]:
			st.set_normal(n)
			st.set_color(cols[idx])
			st.set_uv(Vector2(0.5, hs[idx]))
			st.add_vertex(verts[idx])
	# taboas (cabeça marrom num talo firme)
	for k in 2:
		var a := rng.randf() * TAU
		var base := Vector3(cos(a), 0, sin(a)) * 0.08
		var h := rng.randf_range(1.2, 1.5)
		for q in 2:
			var ang := q * PI * 0.5
			var s := Vector3(cos(ang), 0, sin(ang))
			var quads := [[0.0, h - 0.25, 0.008, Color(0.35, 0.42, 0.18)], [h - 0.28, h - 0.05, 0.035, Color(0.32, 0.19, 0.09)]]
			for qd in quads:
				var y0: float = qd[0]
				var y1: float = qd[1]
				var ww: float = qd[2]
				var col: Color = qd[3]
				var v := [base - s * ww + Vector3(0, y0, 0), base + s * ww + Vector3(0, y0, 0),
					base + s * ww + Vector3(0, y1, 0), base - s * ww + Vector3(0, y1, 0)]
				var hv := [y0 / h, y0 / h, y1 / h, y1 / h]
				for idx in [0, 1, 2, 0, 2, 3]:
					st.set_normal(Vector3(-s.z, 0.2, s.x).normalized())
					st.set_color(col)
					st.set_uv(Vector2(0.5, hv[idx] * 0.85))
					st.add_vertex(v[idx])
	var m := st.commit()
	m.surface_set_material(0, materials["reeds"])
	return m


## Folha de vitória-régia: disco achatado com um corte (e às vezes uma flor).
func _lily_mesh(flower: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	var c := Color(0.2, 0.36, 0.14)
	for i in n - 1:
		var a0 := 0.35 + i * (TAU - 0.5) / (n - 1)
		var a1 := 0.35 + (i + 1) * (TAU - 0.5) / (n - 1)
		for v in [Vector3.ZERO, Vector3(cos(a1), 0, sin(a1)), Vector3(cos(a0), 0, sin(a0))]:
			st.set_normal(Vector3.UP)
			st.set_color(c if v != Vector3.ZERO else Color(0.28, 0.42, 0.18))
			st.set_uv(Vector2(0.5, 0.0))
			st.add_vertex(v)
	if flower:
		for p in 6:
			var a := p * TAU / 6.0
			var tip := Vector3(cos(a) * 0.32, 0.14, sin(a) * 0.32)
			var s := Vector3(-sin(a), 0, cos(a)) * 0.09
			for v in [Vector3(0, 0.03, 0), tip + s, tip - s]:
				st.set_normal(Vector3.UP)
				st.set_color(Color(0.96, 0.86, 0.9))
				st.set_uv(Vector2(0.5, 0.0))
				st.add_vertex(v)
	var m := st.commit()
	m.surface_set_material(0, materials["reeds"])
	return m


func _river_spot_clear(x: float, z: float) -> bool:
	for r in keep_clear:
		if absf(x - r[0]) < r[2] + 1.5 and absf(z - r[1]) < r[3] + 1.5:
			return false
	return road_dist(x, z) > 5.0


## Margens: seixos, pedras (algumas dentro d'água, com espuma em volta), juncos com taboas
## (alguns com o pé na água) e vitórias-régias no remanso.
func build_shore() -> Node3D:
	var root := Node3D.new()
	root.name = "RiverShore"
	var rng := RandomNumberGenerator.new()
	rng.seed = 515
	var pebble := SphereMesh.new()
	pebble.radius = 1.0
	pebble.height = 1.1
	pebble.radial_segments = 7
	pebble.rings = 3
	var pebble_mesh := ArrayMesh.new()
	pebble_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pebble.get_mesh_arrays())
	pebble_mesh.surface_set_material(0, materials["rock"])
	var rocks := [_mesh_from(NATURE + "rock_a.glb", [materials["rock"]]), _mesh_from(NATURE + "rock_b.glb", [materials["rock"]])]
	var reeds := [_reed_mesh(3), _reed_mesh(11)]
	var lilies := [_lily_mesh(false), _lily_mesh(true)]
	var foam_mat := ShaderMaterial.new()
	foam_mat.shader = load("res://shaders/rock_foam.gdshader")
	foam_mat.set_shader_parameter("foam_tex", _tex("water_foam"))
	foam_mat.render_priority = 1   # por cima da água
	_save_mat("rock_foam", foam_mat)
	var foam_quad := QuadMesh.new()
	foam_quad.size = Vector2(1, 1)
	foam_quad.orientation = PlaneMesh.FACE_Y
	foam_quad.material = foam_mat
	var cells := {}   # Vector2i -> {pebbles, rocks0, rocks1, reeds0, reeds1, lily0, lily1, foam, cols...}
	var shapes := []
	var counts := {"pebbles": 0, "reeds": 0, "rocks": 0, "lilies": 0}
	var x := RIVER_X0 + 4.0
	while x < RIVER_X1 - 4.0:
		var z := river_z(x)
		var sl := river_slope(x)
		var nrm := Vector2(-sl, 1.0).normalized()
		var dir := Vector2(1.0, sl).normalized()
		var hw := river_half_width(x)
		var lv := water_level(x)
		for sgn: float in [-1.0, 1.0]:
			# seixos
			for k in 3:
				var off := hw + rng.randf_range(-1.6, 3.0)
				var p := Vector2(x, z) + nrm * off * sgn + dir * rng.randf_range(-1.0, 1.0)
				if not _river_spot_clear(p.x, p.y):
					continue
				var h := height(p.x, p.y)
				if h > lv + 1.2:
					continue
				var s := rng.randf_range(0.05, 0.22)
				_cell(cells, p, "pebbles").append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(
					Vector3(s * rng.randf_range(1.0, 1.6), s * 0.6, s)), Vector3(p.x, h - s * 0.15, p.y)))
				counts["pebbles"] += 1
			# juncos em manchas
			var patch := n_forest.get_noise_2d(x * 1.7, z * 1.7 + sgn * 40.0)
			if patch > 0.05:
				for k in 2:
					var off := hw + bank_wobble(x, z + sgn * hw) + rng.randf_range(-0.9, 1.6)
					var p := Vector2(x, z) + nrm * off * sgn + dir * rng.randf_range(-1.0, 1.0)
					if not _river_spot_clear(p.x, p.y):
						continue
					var h := height(p.x, p.y)
					if h > lv + 0.9 or h < lv - 0.45:
						continue
					var s := rng.randf_range(0.75, 1.25)
					var g := rng.randf_range(0.85, 1.1)
					var kind := rng.randi() % 2
					_cell(cells, p, "reeds%d" % kind).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(
						Vector3(s, s * rng.randf_range(0.85, 1.2), s)), Vector3(p.x, h - 0.03, p.y)))
					_cell(cells, p, "reeds%d_c" % kind).append(Color(g, g * rng.randf_range(0.95, 1.05), g * 0.9))
					counts["reeds"] += 1
		# pedras grandes: na margem e às vezes dentro d'água (com espuma)
		if rng.randf() < 0.09:
			var in_water := rng.randf() < 0.45
			var sgn := -1.0 if rng.randf() < 0.5 else 1.0
			var off := (hw * rng.randf_range(0.35, 0.8)) if in_water else (hw + rng.randf_range(0.5, 3.5))
			var p := Vector2(x, z) + nrm * off * sgn
			if _river_spot_clear(p.x, p.y):
				var h := height(p.x, p.y)
				var s := rng.randf_range(0.5, 1.3)
				var b := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))
				_cell(cells, p, "rocks%d" % (rng.randi() % 2)).append(Transform3D(b.scaled(Vector3(s * 1.2, s, s)),
					Vector3(p.x, h - 0.1 * s, p.y)))
				shapes.append(Vector4(p.x, h + 0.25 * s, p.y, 0.7 * s))
				counts["rocks"] += 1
				if in_water and h + s * 0.55 > lv:
					var fs := s * 3.2
					_cell(cells, p, "foam").append(Transform3D(Basis(Vector3.UP, -atan2(dir.y, dir.x)).scaled(
						Vector3(fs * 1.6, 1.0, fs)), Vector3(p.x + dir.x * fs * 0.25, lv + 0.012, p.y + dir.y * fs * 0.25)))
		# vitórias-régias no remanso largo (águas calmas)
		if hw > 8.0:
			for k in 3:
				var off := rng.randf_range(-hw + 1.5, hw - 1.5)
				if absf(off) < hw * 0.45 and rng.randf() < 0.8:
					continue   # mais nas beiradas, onde a água quase não corre
				var p := Vector2(x, z) + nrm * off + dir * rng.randf_range(-1.0, 1.0)
				var s := rng.randf_range(0.22, 0.42)
				var kind := 1 if rng.randf() < 0.12 else 0
				_cell(cells, p, "lily%d" % kind).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s),
					Vector3(p.x, lv + 0.03, p.y)))
				_cell(cells, p, "lily%d_c" % kind).append(Color(rng.randf_range(0.85, 1.1), rng.randf_range(0.9, 1.1), 0.9))
				counts["lilies"] += 1
		x += 2.0
	for key in cells:
		var c: Dictionary = cells[key]
		var node := Node3D.new()
		node.name = "S_%d_%d" % [key.x, key.y]
		root.add_child(node)
		if c.has("pebbles"):
			node.add_child(_mmi("Pebbles", pebble_mesh, c["pebbles"], 0.0, 45.0, false))
		for k in 2:
			if c.has("rocks%d" % k):
				node.add_child(_mmi("Rocks%d" % k, rocks[k], c["rocks%d" % k], 0.0, 260.0, true))
			if c.has("reeds%d" % k):
				node.add_child(_colored_mmi("Reeds%d" % k, reeds[k], c["reeds%d" % k], c["reeds%d_c" % k], 60.0))
			if c.has("lily%d" % k):
				node.add_child(_colored_mmi("Lilies%d" % k, lilies[k], c["lily%d" % k], c["lily%d_c" % k], 90.0))
		if c.has("foam"):
			node.add_child(_mmi("RockFoam", foam_quad, c["foam"], 0.0, 120.0, false))
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	for i in shapes.size():
		var sp: Vector4 = shapes[i]
		var col := CollisionShape3D.new()
		col.name = "R%d" % i
		var sph := SphereShape3D.new()
		sph.radius = sp.w
		col.shape = sph
		col.position = Vector3(sp.x, sp.y, sp.z)
		body.add_child(col)
	print("  margens: %d seixos, %d juncos, %d pedras, %d vitórias-régias" % [counts["pebbles"], counts["reeds"],
		counts["rocks"], counts["lilies"]])
	return root


func _cell(cells: Dictionary, p: Vector2, key: String) -> Array:
	var k := Vector2i(int(floor(p.x / 48.0)), int(floor(p.y / 48.0)))
	if not cells.has(k):
		cells[k] = {}
	if not cells[k].has(key):
		cells[k][key] = []
	return cells[k][key]


# ================================================================ arbustos

func _bush_mesh(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in 5:
		var c := Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(0.35, 0.65), rng.randf_range(-0.35, 0.35))
		var r := rng.randf_range(0.32, 0.5)
		var sph := SphereMesh.new()
		sph.radius = r
		sph.height = r * 1.6
		sph.radial_segments = 7
		sph.rings = 4
		var arr := sph.get_mesh_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var shade := rng.randf_range(0.8, 1.1)
		for k in idx:
			var v := vs[k]
			var jitter := 1.0 + 0.12 * sin(v.x * 23.0 + v.y * 17.0 + v.z * 11.0 + b)
			st.set_normal(ns[k])
			var top := clampf(v.y / r * 0.5 + 0.5, 0.0, 1.0)
			st.set_color(Color(0.26, 0.34, 0.16).lerp(Color(0.46, 0.56, 0.28), top) * shade)
			st.set_uv(Vector2(0.5, clampf((c.y + v.y) / 1.1, 0.0, 1.0)))
			st.add_vertex(c + v * jitter)
	var m := st.commit()
	m.surface_set_material(0, materials["bush"])
	return m


## Arbustos espalhados na beira da mata e do rio (sem colisão: o personagem passa raspando).
func build_bushes() -> Node3D:
	var root := Node3D.new()
	root.name = "Bushes"
	var meshes := [_bush_mesh(3), _bush_mesh(8)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var cells := {}
	for i in 9000:
		var px := rng.randf_range(-940.0, 940.0)
		var pz := rng.randf_range(-940.0, 940.0)
		if _cleared(px, pz, 1.5):
			continue
		var near_river := river_dist(px, pz) < river_half_width(px) + 14.0
		var edge := absf(n_forest.get_noise_2d(px, pz) + 0.12) < 0.12
		if not (near_river or edge) and rng.randf() > 0.15:
			continue
		if height(px, pz) > 108.0:
			continue
		var nrm := normal(px, pz)
		if nrm.y < 0.82:
			continue
		var s := rng.randf_range(0.7, 1.5)
		var key := Vector2i(int(floor(px / 48.0)), int(floor(pz / 48.0)))
		if not cells.has(key):
			cells[key] = [[], []]
		cells[key][rng.randi() % 2].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 0.8, s)),
			Vector3(px, height(px, pz) - 0.08, pz)))
	var count := 0
	for key in cells:
		var node := Node3D.new()
		node.name = "B_%d_%d" % [key.x, key.y]
		root.add_child(node)
		for k in 2:
			if cells[key][k].is_empty():
				continue
			var mmi := _mmi("Bush%d" % k, meshes[k], cells[key][k], 0.0, 90.0, true)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mmi)
			count += cells[key][k].size()
	print("  arbustos: %d" % count)
	return root
