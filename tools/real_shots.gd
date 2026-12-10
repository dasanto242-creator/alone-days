extends Node
## Fotos do realismo (v0.9): bandido rendido, morador encolhido, lama na roupa, poeira,
## parada com derrapagem e escorregão. Saída: build/screenshots/real_*.png

var _world: Node
var _player: PlayerController
var _rig: Node3D


func _ready() -> void:
	GameSettings.set_quality(1)
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Player") as PlayerController
	_rig = _world.get_node("CameraRig") as Node3D
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	await get_tree().create_timer(0.6).timeout
	(_world.get_node("EventDirector") as Node).set("enabled", false)
	var wt := WorldTime.instance
	wt.hour = 11.0
	wt.frozen = true
	wt.set_weather(0, true)
	var at := Vector3(-30, 0.05, 40)
	_player.global_position = at
	_player.reset_physics_interpolation()
	await get_tree().create_timer(0.5).timeout
	# bandido rendido e outro encurralado
	var b := (load("res://scenes/characters/bandit.tscn") as PackedScene).instantiate() as Bandit
	_world.add_child(b)
	b.global_position = at + Vector3(0, 0, -3)
	await get_tree().create_timer(0.3).timeout
	b.awareness = 1.0
	b.call("_surrender")
	_cam(at + Vector3(1.2, 0, 1.0), at + Vector3(0, 0.8, -3), -8.0)
	await _snap("bandido_rendido", 2.5)
	# lama na roupa
	_player.body.add_mud(0.7, true)
	_player.set_facing_yaw(PI)
	_cam(at, at + Vector3(0, 0.8, 0), -10.0, 0.0)
	await _snap("lama_roupa", 1.5)
	_player.set_facing_yaw(0.0)
	# escorregão e parada
	_player.animator().play_use(&"slip_recover")
	await get_tree().create_timer(0.25).timeout
	await _snap("escorregao", 0.0)
	_player.animator().play_use(&"run_stop")
	await get_tree().create_timer(0.3).timeout
	await _snap("parada", 0.0)
	_player.animator().play_use(&"stumble")
	await get_tree().create_timer(0.2).timeout
	await _snap("tropeco", 0.0)
	# poeira
	for k in 4:
		StepFX.step(_player, at + Vector3(0.2 * k, 0, -0.4 * k), Locomotion.Surface.DIRT, 5.5, 0.0)
		await get_tree().create_timer(0.08).timeout
	await _snap("poeira", 0.15)
	for k in 3:
		StepFX.step(_player, at + Vector3(0.2 * k, 0, -0.4 * k), Locomotion.Surface.SNOW, 4.0, 0.0, Vector3(0, 0, 1))
	await _snap("neve", 0.12)
	get_tree().quit()


func _cam(player_at: Vector3, look: Vector3, pitch: float, yaw_off := 0.3) -> void:
	var dir := look - player_at
	_rig.set("_yaw_deg", rad_to_deg(atan2(-dir.x, -dir.z)) + rad_to_deg(yaw_off))
	_rig.set("_pitch_deg", pitch)
	if _rig.has_method("snap_to_target"):
		_rig.call("snap_to_target")


func _snap(name: String, wait: float) -> void:
	if wait > 0.0:
		await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://build/screenshots/real_%s.png" % name))
	printerr("shot ", name)
