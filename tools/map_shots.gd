extends Node
## Capturas do mapa grande: vilas, feira, cidade murada, montanhas, caverna (boca e dentro),
## ruínas, loja e mapa. Uso: godot --path . res://tools/map_shots.tscn -- <qualidade>

var _world: Node
var _player: PlayerController
var _rig: CameraRig
var _cam: Camera3D


func _save(file: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://build/screenshots/" + file)
	print("shot ", file, " t=", Time.get_ticks_msec() / 1000.0, " fps=", Engine.get_frames_per_second())


func _shot(file: String, from: Vector3, at: Vector3, fov := 55.0) -> void:
	var rc := get_viewport().get_camera_3d()
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 900.0
		add_child(_cam)
	_cam.fov = fov
	_cam.global_position = from
	_cam.look_at(at)
	_cam.make_current()
	await get_tree().create_timer(0.4).timeout
	await _save(file)
	rc.make_current()


func _place(p: Vector3, yaw: float, pitch := -12.0) -> void:
	_player.global_position = p
	_player.reset_physics_interpolation()
	_rig.set("_yaw_deg", yaw)
	_rig.set("_pitch_deg", pitch)
	(_player.get_node("Visual") as Node3D).rotation.y = deg_to_rad(yaw)
	_rig.snap_to_target()
	await get_tree().create_timer(1.6).timeout


func _ready() -> void:
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Player")
	_rig = _world.get_node("CameraRig")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	GameSettings.set_quality(int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 1)
	await get_tree().create_timer(0.5).timeout
	for c in get_tree().get_nodes_in_group("bandit_camps"):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	for b in get_tree().get_nodes_in_group("bandits"):
		b.free()
	var moinho := _world.find_child("ViladoMoinho", true, false) as Node3D
	var city := _world.find_child("Valdoria", true, false) as Node3D
	var m := moinho.global_position
	var c := city.global_position
	await _place(m + Vector3(0, 0.1, 22), 0.0)
	await _save("map_1_village_player.png")
	await _shot("map_2_village_air.png", m + Vector3(60, 45, 60), m, 55.0)
	await _shot("map_3_market.png", m + Vector3(-6, 3.0, 9), m + Vector3(0, 1, 0), 60.0)
	await _place(c + Vector3(-90, 0.1, 0), -90.0, -6.0)
	await get_tree().create_timer(1.0).timeout
	await _save("map_4_city_gate.png")
	await _shot("map_5_city_air.png", c + Vector3(-140, 90, 120), c, 55.0)
	await _place(c + Vector3(0, 0.1, 30), 0.0, -8.0)
	await get_tree().create_timer(1.5).timeout
	await _save("map_6_city_street.png")
	await _shot("map_7_mountains.png", Vector3(-60, 30, -60), Vector3(-520, 120, -520), 60.0)
	var door: Node3D = null
	for d in get_tree().get_nodes_in_group("cave_doors"):
		if not d.get("inside") and d.get("cave_name") == "Caverna dos Cristais":
			door = d
	await _shot("map_8_cave_mouth.png", door.global_transform * Vector3(4, 3, 14), door.global_position + Vector3(0, 2, 0), 55.0)
	await _place(door.global_position + door.global_transform.basis.z * 1.3, rad_to_deg(door.global_rotation.y) + 180.0)
	door.interact(_player)
	await get_tree().create_timer(1.5).timeout
	await _save("map_9_cave_in.png")
	Input.action_press("move_forward")
	await get_tree().create_timer(4.5).timeout
	Input.action_release("move_forward")
	await get_tree().create_timer(0.6).timeout
	await _save("map_10_cave_hall.png")
	var sys := _world.get_node("Caves") as CaveSystem
	for it in sys.get_children():
		var lamp := it.find_child("HallLight1", false, false) as Node3D
		if lamp and lamp.is_visible_in_tree():
			await _shot("map_11_crystals.png", lamp.global_position + Vector3(4, -1.5, 4), lamp.global_position + Vector3(0, -3.5, 0), 65.0)
	for d in get_tree().get_nodes_in_group("cave_doors"):
		if d.get("inside") and (d as Node3D).is_visible_in_tree():
			d.interact(_player)
			break
	await get_tree().create_timer(1.0).timeout
	var ruin := _world.find_child("TorreVelha", true, false) as Node3D
	await _shot("map_12_ruin.png", ruin.global_position + Vector3(16, 7, 14), ruin.global_position + Vector3(0, 2, 0), 55.0)
	# loja
	var shop: Node = null
	for s in moinho.find_children("Shop_weapons", "", true, false):
		shop = s
	await _place(m + Vector3(0, 0.1, 5), 0.0)
	_player.inventory.add_item(&"coin", 60)
	Events.shop_requested.emit(shop)
	await get_tree().create_timer(0.5).timeout
	await _save("map_13_shop.png")
	(_world.find_child("ShopScreen", true, false) as ShopScreen).close()
	var wm := _world.find_child("WorldMapScreen", true, false) as WorldMapScreen
	wm.open()
	await get_tree().create_timer(0.5).timeout
	await _save("map_14_world_map.png")
	wm.close()
	get_tree().quit()
