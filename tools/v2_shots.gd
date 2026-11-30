extends Node
## Capturas: grama nova, rio e ponte, beber no rio, arco (mira), mapa, vento do dragão.
## Uso: godot --path . res://tools/v2_shots.tscn  (precisa de tela/GPU)

var _world: Node
var _player: PlayerController
var _rig: CameraRig
var _cam: Camera3D


func _save(file: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://build/screenshots/" + file)


func _shot(file: String, from: Vector3, at: Vector3, fov := 55.0) -> void:
	var rc := get_viewport().get_camera_3d()
	if _cam == null:
		_cam = Camera3D.new()
		add_child(_cam)
	_cam.fov = fov
	_cam.global_position = from
	_cam.look_at(at)
	_cam.make_current()
	await _save(file)
	rc.make_current()


func _place(p: Vector3, yaw: float, pitch := -12.0) -> void:
	_player.global_position = p
	_player.reset_physics_interpolation()
	_rig.set("_yaw_deg", yaw)
	_rig.set("_pitch_deg", pitch)
	(_player.get_node("Visual") as Node3D).rotation.y = deg_to_rad(yaw)
	await get_tree().create_timer(0.9).timeout


func _ready() -> void:
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Player")
	_rig = _world.get_node("CameraRig")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	GameSettings.set_quality(int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 1)
	await get_tree().create_timer(0.5).timeout
	_world.get_node("BanditCamp").process_mode = Node.PROCESS_MODE_DISABLED
	for b in get_tree().get_nodes_in_group("bandits"):
		b.free()
	await _place(Vector3(2, 0.05, 16), 20.0)
	await _save("v2_0_start.png")
	await _shot("v2_1_grass.png", Vector3(3, 0.9, 14), Vector3(-2, 0.2, 6), 60.0)
	var river := _world.find_child("River", true, false) as River
	var bridge := _world.find_child("Bridge", true, false) as Node3D
	await _shot("v2_2_bridge.png", bridge.global_position + Vector3(16, 3.5, -12), bridge.global_position, 55.0)
	var s := river.sample_at(25.0)
	await _shot("v2_3_river.png", Vector3(25, 2.0, s.y - 14), Vector3(30, -0.5, s.y), 60.0)
	# bebendo no rio
	await _place(Vector3(30.0, 0.3, river.sample_at(30.0).y - river.sample_at(30.0).w - 1.2), 0.0)
	_player.drink_from_river(river)
	await get_tree().create_timer(1.05).timeout
	await _shot("v2_4_drink.png", _player.global_position + Vector3(2.4, 1.2, -0.6), _player.global_position + Vector3(0, 0.6, 0.8), 50.0)
	await get_tree().create_timer(2.0).timeout
	# arco
	for id in [&"jacket", &"bow"]:
		_player.inventory.add_item(id)
		_player.inventory.equip(_player.inventory.index_of(id))
	_player.inventory.add_item(&"arrow", 20)
	await _place(Vector3(8.4, 0.05, 19.0), -20.0, -4.0)
	await _shot("v2_5_bow_back.png", _player.global_position + Vector3(-1.2, 1.5, 2.0), _player.global_position + Vector3(0, 1.1, 0), 45.0)
	var w := _player.get_node("Weapons") as WeaponHandler
	w.set_wielded(ItemData.Slot.RANGED, false)
	await get_tree().create_timer(0.3).timeout
	w.set_aiming(true)
	await get_tree().create_timer(1.0).timeout
	await _save("v2_6_bow_aim.png")
	var v := _player.get_node("Visual") as Node3D
	await _shot("v2_6b_bow_side.png", v.global_transform * Vector3(-2.4, 1.5, -1.0), v.global_transform * Vector3(0, 1.3, -0.3), 45.0)
	await _shot("v2_6c_bow_front.png", v.global_transform * Vector3(0.6, 1.5, -2.6), v.global_transform * Vector3(0, 1.3, 0), 45.0)
	w.attack()
	await get_tree().create_timer(0.12).timeout
	await _save("v2_7_arrow.png")
	await get_tree().create_timer(1.0).timeout
	w.set_aiming(false)
	# mapa
	(_world.find_child("WorldMapScreen", true, false) as WorldMapScreen).open()
	await _save("v2_8_map.png")
	(_world.find_child("WorldMapScreen", true, false) as WorldMapScreen).close()
	# dragão decolando perto das árvores
	var d := _world.get_node("Dragon") as Dragon
	d.global_position = Vector3(62, 0.05, -20)
	d.reset_physics_interpolation()
	d.call("_enter", Dragon.State.STANDING)
	await get_tree().create_timer(0.5).timeout
	d.take_off()
	await get_tree().create_timer(0.9).timeout
	await _shot("v2_9_gust.png", Vector3(40, 4, -2), Vector3(62, 3, -20), 60.0)
	await get_tree().create_timer(0.5).timeout
	await _shot("v2_9b_gust.png", Vector3(40, 4, -2), Vector3(62, 3, -20), 60.0)
	get_tree().quit()
