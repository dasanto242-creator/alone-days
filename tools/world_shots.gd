extends Node
## Capturas do mundo aberto: biomas, clima, dia/noite, bichos, lugares escondidos.
## Uso: godot --path . res://tools/world_shots.tscn -- <qualidade>

var _world: Node
var _player: PlayerController
var _cam: Camera3D
var _wg_places := {}


func _save(file: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://build/screenshots/" + file)
	print("shot ", file)


func _shot(file: String, from: Vector3, at: Vector3, fov := 60.0, wait := 0.8) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 900.0
		add_child(_cam)
	_cam.fov = fov
	_cam.global_position = from
	_cam.look_at(at)
	_cam.make_current()
	_player.global_position = Vector3(from.x, _ground(from.x, from.z) + 0.3, from.z)
	_player.velocity = Vector3.ZERO
	_player.set("_air_peak_y", _player.global_position.y)
	_player.stats.health = 100.0
	await get_tree().create_timer(wait).timeout
	await _save(file)


func _ground(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 500, z), Vector3(x, -200, z), 1)
	var hit := get_viewport().world_3d.direct_space_state.intersect_ray(q)
	return (hit.position as Vector3).y if not hit.is_empty() else 0.0


func _time(h: float, weather: int) -> void:
	var wt := WorldTime.instance
	wt.frozen = true
	wt.hour = h
	wt.set_weather(weather, true)
	wt.wetness = wt.rain
	wt._sky_tick = 0.0


func _ready() -> void:
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Player")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	GameSettings.set_quality(int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 1)
	await get_tree().create_timer(0.6).timeout
	for c in get_tree().get_nodes_in_group("bandit_camps"):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	(_world.get_node("EventDirector") as Node).set("enabled", false)
	(_world.get_node("Wildlife") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	_time(10.0, WorldTime.W.CLEAR)
	# deserto e oásis
	var oasis := _world.find_child("OásisdeKharun", true, false) as Node3D
	var o := oasis.global_position
	await _shot("x01_desert.png", o + Vector3(-90, 30, -70), o + Vector3(30, 0, 40), 60.0, 1.5)
	await _shot("x02_oasis.png", o + Vector3(-28, 6, 22), o, 60.0, 1.5)
	# pântano com neblina
	_time(7.0, WorldTime.W.FOG)
	var swamp := Vector3(-700, 0, 160)
	swamp.y = _ground(swamp.x, swamp.z) + 2.0
	await _shot("x03_swamp.png", swamp + Vector3(0, 1.0, 0), swamp + Vector3(30, 0, 20), 65.0, 2.5)
	# costa: vila de pescadores, praia e penhascos
	_time(16.5, WorldTime.W.CLEAR)
	var porto := _world.find_child("PortoSal", true, false) as Node3D
	var pp := porto.global_position
	await _shot("x04_coast.png", pp + Vector3(-40, 25, 50), pp + Vector3(60, -3, -10), 60.0, 2.0)
	await _shot("x05_cliffs.png", Vector3(860, 60, 120), Vector3(960, -2, 260), 60.0, 2.0)
	# lago e cachoeira
	_time(11.0, WorldTime.W.CLEAR)
	var fall := _world.find_child("Waterfall", true, false) as Node3D
	var foot := (fall.find_child("Foot", true, false) as Node3D).global_position
	await _shot("x06_waterfall.png", foot + Vector3(-25, 10, 55), foot + Vector3(0, 12, 0), 60.0, 2.0)
	# pôr do sol, noite com lampiões, tempestade
	var moinho := _world.find_child("ViladoMoinho", true, false) as Node3D
	var m := moinho.global_position
	_time(18.4, WorldTime.W.CLEAR)
	await _shot("x07_sunset.png", m + Vector3(50, 18, 60), m, 60.0, 2.0)
	_time(22.5, WorldTime.W.CLEAR)
	await _shot("x08_night_village.png", m + Vector3(10, 4, 22), m, 65.0, 2.5)
	_time(14.0, WorldTime.W.STORM)
	WorldTime.instance.strike()
	await _shot("x09_storm.png", m + Vector3(40, 10, 50), m, 60.0, 0.15)
	_time(13.0, WorldTime.W.RAIN)
	await _shot("x10_rain.png", m + Vector3(-12, 3, 14), m, 60.0, 1.5)
	# campo com capim, cervos
	_time(9.5, WorldTime.W.WINDY)
	var field := Vector3(-150, 0, 120)
	field.y = _ground(field.x, field.z)
	var wl := _world.get_node("Wildlife") as Wildlife
	wl.process_mode = Node.PROCESS_MODE_INHERIT
	wl.spawn_deer_at(field + Vector3(10, 0, -12), 4)
	await _shot("x11_meadow_deer.png", field + Vector3(-6, 2.2, 4), field + Vector3(10, 0.5, -12), 60.0, 2.5)
	var wolves := wl.spawn_wolves_at(field + Vector3(4, 0, -4), 3)
	for w in wolves:
		(w as Animal).process_mode = Node.PROCESS_MODE_DISABLED
	await _shot("x12_wolves.png", field + Vector3(0, 1.6, 2), field + Vector3(4, 0.5, -4), 55.0, 1.0)
	for a in get_tree().get_nodes_in_group("animals"):
		a.queue_free()
	wl.process_mode = Node.PROCESS_MODE_DISABLED
	# lugares escondidos
	_time(10.0, WorldTime.W.CLEAR)
	for nm in ["CasteloDeVarn", "TemploAfundado", "Naufragio", "OssadaDoGigante", "BrejoVelho"]:
		var n := _world.find_child(nm, true, false) as Node3D
		if n:
			await _shot("x13_%s.png" % nm, n.global_position + Vector3(-30, 16, 30), n.global_position, 60.0, 1.5)
	# caravana
	var cv := _world.find_child("Caravan0", true, false) as Caravan
	_player.global_position = cv.global_position + Vector3(10, 2, 10)
	_player.set("_air_peak_y", _player.global_position.y)
	await get_tree().create_timer(1.6).timeout
	await _shot("x14_caravan.png", cv.global_position + cv.facing * 9.0 + Vector3(5, 3, 0), cv.global_position, 60.0, 1.5)
	var wm := _world.find_child("WorldMapScreen", true, false) as WorldMapScreen
	wm.open()
	await get_tree().create_timer(0.5).timeout
	await _save("x15_map.png")
	get_tree().quit()
