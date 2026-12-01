extends "res://tools/world_shots.gd"
## Capturas em pontos escolhidos, vista de terceira pessoa (atrás do jogador).
## Uso: godot ... res://tools/spot_shots.tscn -- <qualidade> nome:x:z:rumo[:hora] ...

func _ready() -> void:
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Player")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	var args := OS.get_cmdline_user_args()
	GameSettings.set_quality(int(args[0]))
	await get_tree().create_timer(0.6).timeout
	for c in get_tree().get_nodes_in_group("bandit_camps"):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	(_world.get_node("EventDirector") as Node).set("enabled", false)
	(_world.get_node("Wildlife") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	_player.set("fall_damage_height", 10000.0)
	for a in args.slice(1):
		var p := (a as String).split(":")
		var x := float(p[1])
		var z := float(p[2])
		var yaw := deg_to_rad(float(p[3]))
		_time(float(p[4]) if p.size() > 4 else 10.0, WorldTime.W.CLEAR)
		var fwd := Vector3(sin(yaw), 0, cos(yaw))
		var g := _ground(x, z)
		var from := Vector3(x, g, z) - fwd * 4.5 + Vector3.UP * 2.3
		await _shot(p[0] + ".png", from, Vector3(x, g + 1.2, z) + fwd * 6.0, 65.0, 0.1)
		_player.global_position = Vector3(x, g + 0.2, z)
		_player.rotation.y = atan2(-fwd.x, -fwd.z)
		_player.set("_air_peak_y", _player.global_position.y)
		await get_tree().create_timer(2.0).timeout
		await _save(p[0] + ".png")
	get_tree().quit()
