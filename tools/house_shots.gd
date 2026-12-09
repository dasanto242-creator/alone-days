extends Node
## Fotos das casas à venda (v0.7): por fora, por dentro (níveis 1 e 3, com enfeites) e a escada.
## Uso: godot ... res://tools/house_shots.tscn -- <qualidade>   Saída: build/screenshots/house_*.png

var _world: Node
var _player: PlayerController
var _rig: Node3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	GameSettings.set_quality(int(args[0]) if args.size() > 0 else 1)
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Player") as PlayerController
	_rig = _world.get_node("CameraRig") as Node3D
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	await get_tree().create_timer(0.6).timeout
	for c in get_tree().get_nodes_in_group("bandit_camps"):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	(_world.get_node("EventDirector") as Node).set("enabled", false)
	_player.set("fall_damage_height", 10000.0)
	var wt := WorldTime.instance
	wt.hour = 15.0
	wt.frozen = true
	wt.set_weather(0, true)
	var only := OS.get_environment("KINDS")
	for p: Property in get_tree().get_nodes_in_group("properties"):
		if only != "" and not p.kind in only.split(","):
			continue
		if p.get_meta("shot", false):
			continue
		for q: Property in get_tree().get_nodes_in_group("properties"):
			if q.kind == p.kind:
				q.set_meta("shot", true)
		await _shoot(p)
	get_tree().quit()


func _place(p: Property, local: Vector3, look_local: Vector3, pitch := -10.0) -> void:
	var tx := p.global_transform
	var at := tx * local
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	var dir := (tx * look_local) - at
	_rig.set("_yaw_deg", rad_to_deg(atan2(-dir.x, -dir.z)))
	_rig.set("_pitch_deg", pitch)
	_player.set_facing_yaw(atan2(-dir.x, -dir.z))
	if _rig.has_method("snap_to_target"):
		_rig.call("snap_to_target")


func _snap(name: String) -> void:
	await get_tree().create_timer(1.6).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://build/screenshots/house_%s.png" % name))
	printerr("shot ", name)


func _shoot(p: Property) -> void:
	var k: Dictionary = load("res://tools/property_gen.gd").KINDS[p.kind]
	var hz: float = k.d * 0.5
	var hx: float = k.w * 0.5
	_place(p, Vector3(2.5, 0.1, hz + 7.0), Vector3(0, 1.5, 0), -6.0)
	await _snap(p.kind + "_0fora")
	p.owned = true
	p.apply()
	(p.get_node("Door") as Door).is_open = true
	(p.get_node("Door") as Node3D).rotation.y = deg_to_rad(100.0)
	_place(p, Vector3(0.3, 0.1, hz - 0.8), Vector3(0, 1.0, -hz), -8.0)
	await _snap(p.kind + "_1dentro")
	_place(p, Vector3(-hx + 1.2, 0.1, 0.4), Vector3(hx, 1.0, -0.5), -8.0)
	await _snap(p.kind + "_2lado")
	p.level = 3
	for id: String in Property.DECOR:
		p.decor[id] = true
	p.apply()
	_place(p, Vector3(0.3, 0.1, hz - 0.8), Vector3(0, 1.0, -hz), -8.0)
	await _snap(p.kind + "_3decorado")
	_place(p, Vector3(-hx + 1.2, 0.1, 0.4), Vector3(hx, 1.0, -0.5), -8.0)
	await _snap(p.kind + "_4decorado_lado")
	_place(p, Vector3(hx + 4.5, 0.1, hz + 4.0), Vector3(hx + 2.0, 0.8, 0), -8.0)
	await _snap(p.kind + "_5cocheira")
	if p.kind == "manor":
		var sz := p.get_node("Stairs") as StairZone
		_player.global_position = sz.global_transform * Vector3(0.0, 0.1, 1.6)
		_place(p, p.global_transform.affine_inverse() * (sz.global_transform * Vector3(0.6, 0.1, -0.4)),
			p.global_transform.affine_inverse() * (sz.global_transform * Vector3(0, 1.0, 3.0)), 5.0)
		await _snap(p.kind + "_6escada")
		_place(p, Vector3(0.0, 3.1, -2.6), Vector3(hx, 3.8, 2.5), -12.0)
		await _snap(p.kind + "_7quarto")
