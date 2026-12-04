class_name StillWater
extends Node3D
## Água parada do mapa (mar, poças do pântano, lago) e a cachoeira.
## - Consulta rápida para o jogo: nível da água e altura do chão em (x, z), num mapa de 4 m
##   assado junto com o terreno (assets/textures/world/water_map.res).
## - Registra os materiais no rio (as ondas de impacto aparecem em toda água).
## - Cachoeira: som, névoa e ondas constantes no pé; o mar tem som de ondas na praia.

const MAP_PATH := "res://assets/textures/world/water_map.res"
const WORLD := 2304.0

static var _map: Image
var _sound: AudioStreamPlayer3D
var _sea_sound: AudioStreamPlayer3D
var _foot: Vector3
var _tick := 0.0
var _mist: CPUParticles3D


static func _load() -> void:
	if _map == null and ResourceLoader.exists(MAP_PATH):
		_map = load(MAP_PATH) as Image


static func _sample(x: float, z: float) -> Color:
	_load()
	if _map == null:
		return Color(-9999.0, 0.0, 0.0)
	var n := _map.get_width()
	var i := clampi(int((x + WORLD * 0.5) / WORLD * n), 0, n - 1)
	var j := clampi(int((z + WORLD * 0.5) / WORLD * n), 0, n - 1)
	return _map.get_pixel(i, j)


## Nível da água parada sobre (x, z); NAN se ali não tem (fora do mapa a leste = mar).
static func level_at(x: float, z: float) -> float:
	if x > WORLD * 0.5:
		return -2.85
	var c := _sample(x, z)
	return NAN if c.r < -9000.0 else c.r


## Profundidade (nível - chão) em (x, z); 0 se não tem água.
static func depth_at(x: float, z: float) -> float:
	if x > WORLD * 0.5:
		return 30.0
	var c := _sample(x, z)
	return 0.0 if c.r < -9000.0 else maxf(c.r - c.g, 0.0)


func _ready() -> void:
	add_to_group("still_water")
	var river := get_tree().get_first_node_in_group("river")
	var mats := {}
	for mi in find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial
		if m and m.shader and m.shader.resource_path.ends_with("water.gdshader"):
			mats[m] = true
	if river:
		for m in mats:
			river.register_material(m)
	var foot := find_child("Foot", true, false) as Node3D
	if foot:
		_foot = foot.global_position
		_sound = AudioStreamPlayer3D.new()
		_sound.stream = load("res://assets/audio/sfx/waterfall_loop.wav")
		_sound.max_distance = 110.0
		_sound.unit_size = 14.0
		_sound.volume_db = 2.0
		_sound.autoplay = true
		add_child(_sound)
		_sound.global_position = _foot + Vector3(0, 2, 0)
		_mist = CPUParticles3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 2.2
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = Color(0.9, 0.94, 0.96, 0.18)
		var tex := GradientTexture2D.new()
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		tex.gradient = g
		mat.albedo_texture = tex
		quad.material = mat
		_mist.mesh = quad
		_mist.amount = 26
		_mist.lifetime = 3.0
		_mist.direction = Vector3(0, 1, 0.6)
		_mist.spread = 50.0
		_mist.initial_velocity_min = 0.6
		_mist.initial_velocity_max = 1.8
		_mist.gravity = Vector3(0, 0.15, 0)
		_mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_mist.emission_box_extents = Vector3(3.5, 0.3, 1.5)
		_mist.scale_amount_min = 0.8
		_mist.scale_amount_max = 2.2
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 0))
		fade.add_point(0.2, Color(1, 1, 1, 1))
		fade.set_color(1, Color(1, 1, 1, 0))
		_mist.color_ramp = fade
		add_child(_mist)
		_mist.global_position = _foot + Vector3(0, 0.4, 0)
	# ondas do mar batendo na praia (som que segue a linha da costa perto da câmera)
	_sea_sound = AudioStreamPlayer3D.new()
	_sea_sound.stream = load("res://assets/audio/sfx/sea_waves.wav")
	_sea_sound.max_distance = 140.0
	_sea_sound.unit_size = 18.0
	_sea_sound.autoplay = true
	add_child(_sea_sound)


func _process(delta: float) -> void:
	Prof.begin(&"still_water")
	_process_impl(delta)
	Prof.end(&"still_water")


func _process_impl(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.25
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	# cachoeira: espuma/ondas constantes no pé quando alguém está perto
	if _foot != Vector3.ZERO:
		var near := cp.distance_to(_foot) < 140.0
		if _mist:
			_mist.emitting = near
		if near:
			var river := get_tree().get_first_node_in_group("river")
			if river:
				river.add_ripple(_foot + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-0.5, 1.5)), 1.4)
	# o som do mar fica na praia mais perto da câmera (linha da costa ~ x 900)
	if _sea_sound:
		var shore_x := 900.0
		_sea_sound.global_position = Vector3(maxf(cp.x, shore_x - 10.0) if cp.x < shore_x else cp.x, -2.5, cp.z)
		_sea_sound.stream_paused = cp.x < 720.0
