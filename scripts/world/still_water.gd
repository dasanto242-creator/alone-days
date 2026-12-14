class_name StillWater
extends Node3D
## Água parada do mapa (mar, poças do pântano, lago) e a cachoeira.
## - Consulta rápida para o jogo: nível da água e altura do chão em (x, z), num mapa de 4 m
##   assado junto com o terreno (assets/textures/world/water_map.res).
## - Registra os materiais no rio (as ondas de impacto aparecem em toda água).
## - O mar tem som de ondas na praia. (As cachoeiras cuidam de si: scripts/world/waterfall.gd.)

const MAP_PATH := "res://assets/textures/world/water_map.res"
const WORLD := 2304.0

static var _map: Image
var _sea_sound: AudioStreamPlayer3D
var _tick := 0.0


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
	# o som do mar fica na praia mais perto da câmera (linha da costa ~ x 900)
	if _sea_sound:
		var shore_x := 900.0
		_sea_sound.global_position = Vector3(maxf(cp.x, shore_x - 10.0) if cp.x < shore_x else cp.x, -2.5, cp.z)
		_sea_sound.stream_paused = cp.x < 720.0
