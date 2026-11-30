extends Node
## Capturas da água: rio, margem (juncos, seixos, barro molhado), ondas ao andar, flecha na
## água, queda no rio, remanso com vitórias-régias e espuma nas pedras.
## Uso: godot --path . res://tools/water_shots.tscn -- <qualidade>

var _world: Node
var _player: PlayerController
var _rig: CameraRig
var _cam: Camera3D
var _river: River


func _save(file: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://build/screenshots/" + file)
	print("shot ", file)


func _look(from: Vector3, at: Vector3, fov := 55.0) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 700.0
		add_child(_cam)
	_cam.fov = fov
	_cam.global_position = from
	_cam.look_at(at)
	_cam.make_current()


func _shot(file: String, from: Vector3, at: Vector3, fov := 55.0, wait := 0.4) -> void:
	_look(from, at, fov)
	await get_tree().create_timer(wait).timeout
	await _save(file)


func _ready() -> void:
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Player")
	_rig = _world.get_node("CameraRig")
	_river = _world.find_child("River", true, false) as River
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	GameSettings.set_quality(int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 1)
	await get_tree().create_timer(0.5).timeout
	for c in get_tree().get_nodes_in_group("bandit_camps"):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	for b in get_tree().get_nodes_in_group("bandits"):
		b.free()
	var s := _river.sample_at(40.0)
	var z0 := s.y
	# 1. rio visto da margem
	await _shot("w1_river.png", Vector3(28, 2.2, z0 - s.w - 6.0), Vector3(48, s.z, z0 + 2.0), 60.0, 1.2)
	# 2. margem de perto
	await _shot("w2_shore.png", Vector3(60, s.z + 1.3, z0 - s.w - 3.5), Vector3(66, s.z, z0 - s.w + 1.0), 55.0, 0.8)
	# 3. andando no rio: ondas em volta das pernas
	_player.global_position = Vector3(36, s.z - 0.2, z0)
	_player.reset_physics_interpolation()
	_rig.set("_yaw_deg", -90.0)
	(_player.get_node("Visual") as Node3D).rotation.y = deg_to_rad(-90.0)
	await get_tree().create_timer(0.8).timeout
	Input.action_press("move_forward")
	await get_tree().create_timer(1.6).timeout
	await _shot("w3_wading.png", _player.global_position + Vector3(-1.5, 1.8, 3.2), _player.global_position + Vector3(0.6, 0.2, 0), 55.0, 0.05)
	Input.action_release("move_forward")
	await get_tree().create_timer(0.5).timeout
	await _shot("w3b_wading_top.png", _player.global_position + Vector3(-2.5, 3.5, 2.5), _player.global_position, 55.0, 0.05)
	# 4. flecha na água
	var target := Vector3(_player.global_position.x + 6.0, s.z, z0 - 2.0)
	ArrowProjectile.fire(_world, target + Vector3(-3.0, 2.0, 0), Vector3(15, -10, 0), 30.0, _player)
	_look(target + Vector3(-1.5, 1.2, -3.5), target, 50.0)
	await get_tree().create_timer(0.3).timeout
	await _save("w4_arrow_splash.png")
	await get_tree().create_timer(0.6).timeout
	await _save("w4b_arrow_rings.png")
	# 5. queda no rio
	_player.global_position = Vector3(_player.global_position.x, s.z + 3.0, z0 + 1.0)
	_player.velocity = Vector3(0, -2, 0)
	_player.reset_physics_interpolation()
	_look(_player.global_position + Vector3(4.0, -1.2, 4.0), Vector3(_player.global_position.x, s.z + 0.5, z0 + 1.0), 55.0)
	for i in 40:
		await get_tree().physics_frame
		if _player.is_on_floor():
			break
	await get_tree().create_timer(0.12).timeout
	await _save("w5_dive_splash.png")
	# 6. remanso com vitórias-régias
	var p := _river.sample_at(150.0)
	await _shot("w6_pool.png", Vector3(135, p.z + 12.0, p.y - p.w - 8.0), Vector3(152, p.z, p.y), 55.0, 1.0)
	# 7. pedra com espuma
	var foam := _world.find_children("RockFoam", "MultiMeshInstance3D", true, false)
	if foam.size() > 0:
		var mm := (foam[0] as MultiMeshInstance3D).multimesh
		var t := mm.get_instance_transform(0).origin
		_player.global_position = t + Vector3(0, 0, 25)
		await _shot("w7_rock_foam.png", t + Vector3(-3.0, 2.2, -3.5), t, 55.0, 1.0)
	get_tree().quit()
