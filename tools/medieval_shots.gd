extends Node
## Ferramenta de desenvolvimento: capturas do combate (espada e escudo), bandidos e cavalos.
## Uso: godot --path . res://tools/medieval_shots.tscn  (precisa de tela/GPU)

var _cam: Camera3D
var _world: Node
var _player: PlayerController


## Foto com câmera num ponto relativo a `n` (no referencial do corpo dele), olhando para outro.
func _shot(file: String, n: Node3D, from_local: Vector3, at_local: Vector3, fov := 50.0) -> void:
	var rig_cam := get_viewport().get_camera_3d()
	if _cam == null:
		_cam = Camera3D.new()
		add_child(_cam)
	_cam.fov = fov
	_cam.global_position = n.global_transform * from_local
	_cam.look_at(n.global_transform * at_local)
	_cam.make_current()
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://build/screenshots/" + file)
	rig_cam.make_current()


func _ready() -> void:
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Player") as PlayerController
	var rig := _world.get_node("CameraRig") as CameraRig
	var visual := _player.get_node("Visual") as Node3D
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	await get_tree().create_timer(0.5).timeout
	var camp := _world.get_node("BanditCamp") as Node3D
	camp.process_mode = Node.PROCESS_MODE_DISABLED
	# acampamento visto de longe (bandidos parados em volta da fogueira)
	for b in get_tree().get_nodes_in_group("bandits"):
		b.process_mode = Node.PROCESS_MODE_DISABLED
	await _shot("md_0_camp.png", camp, Vector3(7.0, 3.2, 9.0), Vector3(0, 0.8, 0), 55.0)
	for b in get_tree().get_nodes_in_group("bandits"):
		b.free()
	# jogador com espada e escudo
	for id in [&"jacket", &"sword", &"shield"]:
		_player.inventory.add_item(id)
		_player.inventory.equip(_player.inventory.index_of(id))
	var w := _player.get_node("Weapons") as WeaponHandler
	_player.global_position = Vector3(2.0, 0.05, 20.0)
	_player.reset_physics_interpolation()
	visual.rotation.y = 0.0
	await get_tree().create_timer(0.4).timeout
	await _shot("md_1_sheathed.png", visual, Vector3(1.6, 1.3, -2.2), Vector3(0, 1.0, 0))
	await _shot("md_1b_sheathed_back.png", visual, Vector3(-1.2, 1.4, 2.0), Vector3(0, 1.0, 0))
	w.set_wielded(ItemData.Slot.MELEE)
	await get_tree().create_timer(0.2).timeout
	await _shot("md_2_drawing.png", visual, Vector3(1.4, 1.3, -2.4), Vector3(0, 1.0, 0))
	await get_tree().create_timer(0.8).timeout
	await _shot("md_3_guard.png", visual, Vector3(1.4, 1.3, -2.4), Vector3(0, 1.0, 0))
	await _shot("md_3b_guard_side.png", visual, Vector3(-2.8, 1.2, 0.0), Vector3(0, 1.0, 0))
	var combat := _player.get_node("Combat") as MeleeCombat
	# sequência de golpes (foto no meio de cada golpe)
	for mv in [[&"sw_atk1", 0.3], [&"sw_atk2", 0.3], [&"sw_atk3", 0.33], [&"sw_atk4", 0.4], [&"sw_heavy", 0.62]]:
		_player.global_position = Vector3(2.0, 0.05, 20.0)
		visual.rotation.y = 0.0
		_player.stats.stamina = 100.0
		combat.call("_start_attack", mv[0])
		await get_tree().create_timer(mv[1] * 0.55).timeout
		await _shot("md_4_%s_a.png" % mv[0], visual, Vector3(2.2, 1.4, -2.0), Vector3(0, 1.1, 0))
		await get_tree().create_timer(mv[1] * 0.45).timeout
		await _shot("md_4_%s_b.png" % mv[0], visual, Vector3(2.2, 1.4, -2.0), Vector3(0, 1.1, 0))
		await get_tree().create_timer(1.2).timeout
	# defesa
	Input.action_press("block")
	await get_tree().create_timer(0.5).timeout
	await _shot("md_5_block.png", visual, Vector3(1.0, 1.4, -2.6), Vector3(0, 1.1, 0))
	Input.action_release("block")
	await get_tree().create_timer(0.5).timeout
	# rolamento
	Input.action_press("move_right")
	await get_tree().process_frame
	combat.dodge()
	Input.action_release("move_right")
	await get_tree().create_timer(0.22).timeout
	await _shot("md_6_roll.png", visual, Vector3(0.0, 1.5, -4.0), Vector3(0, 0.6, 0), 60.0)
	await get_tree().create_timer(1.2).timeout
	# duelo: bandido rodeando
	var b := (load("res://scenes/characters/bandit.tscn") as PackedScene).instantiate() as Bandit
	_world.add_child(b)
	b.global_position = _player.global_position + Vector3(0, 0, -3.0)
	(b.get_node("Visual") as Node3D).rotation.y = PI
	await get_tree().create_timer(0.3).timeout
	b.awareness = 1.0
	b.call("_alert")
	await get_tree().create_timer(2.5).timeout
	await _shot("md_7_duel.png", visual, Vector3(1.8, 1.6, 2.6), Vector3(0, 1.0, -1.8), 55.0)
	b.set("_queue", [&"sw_heavy"])
	b.call("_next_attack")
	await get_tree().create_timer(0.45).timeout
	await _shot("md_7b_bandit_heavy.png", b.get_node("Visual"), Vector3(2.0, 1.4, -2.4), Vector3(0, 1.1, 0))
	await get_tree().create_timer(1.6).timeout
	b.queue_free()
	w.set_wielded(-1, false)
	# cavalos
	var h := _world.get_node("Horse0") as Horse
	h.global_position = Vector3(-12, 0.05, -60)
	h.rotation.y = PI
	h.reset_physics_interpolation()
	await get_tree().create_timer(0.6).timeout
	await _shot("md_8_horse.png", h, Vector3(-4.2, 1.6, -0.5), Vector3(0, 1.2, 0), 50.0)
	await _shot("md_8b_horse_front.png", h, Vector3(-2.2, 1.6, -3.6), Vector3(0, 1.3, 0), 50.0)
	for other in ["Horse1", "Horse2"]:
		var o := _world.get_node(other) as Horse
		await _shot("md_8c_%s.png" % other, o, Vector3(-4.0, 1.6, -1.0), Vector3(0, 1.1, 0), 50.0)
	_player.global_position = h.mount_position() + h.global_transform.basis * Vector3(-0.5, 0, 0)
	_player.reset_physics_interpolation()
	await get_tree().create_timer(0.2).timeout
	_player.mount_horse(h)
	for i in 4:
		await get_tree().create_timer(0.38).timeout
		await _shot("md_9_mount_%d.png" % i, h, Vector3(-3.4, 1.7, -1.5), Vector3(0, 1.4, 0), 50.0)
	await get_tree().create_timer(0.6).timeout
	await _shot("md_10_seated.png", h, Vector3(-3.4, 1.8, -1.0), Vector3(0, 1.6, 0), 50.0)
	rig.set("_yaw_deg", 180.0)
	var gaits := [[0.4, 0, "walk"], [1.0, 0, "trot"], [1.0, 1, "canter"], [1.0, 1, "gallop"]]
	for g in gaits:
		Input.action_press("move_forward", g[0])
		for i in g[1]:
			Input.action_press("sprint")
			await get_tree().physics_frame
			Input.action_release("sprint")
		await get_tree().create_timer(2.6).timeout
		for k in 3:
			await get_tree().create_timer(0.09).timeout
			await _shot("md_11_%s_%d.png" % [g[2], k], h, Vector3(-4.6, 1.5, -0.2), Vector3(0, 1.4, 0), 55.0)
		_save_rig("md_12_%s_cam.png" % g[2])
	Input.action_press("move_right", 1.0)
	await get_tree().create_timer(0.7).timeout
	await _shot("md_13_turn.png", h, Vector3(0.0, 2.0, 6.0), Vector3(0, 1.4, 0), 55.0)
	Input.action_release("move_right")
	Input.action_release("move_forward")
	await get_tree().create_timer(4.0).timeout
	Input.action_press("jump")
	await get_tree().physics_frame
	Input.action_release("jump")
	await get_tree().create_timer(0.75).timeout
	await _shot("md_14_rear.png", h, Vector3(-5.0, 1.8, 0.0), Vector3(0, 1.8, 0), 55.0)
	await get_tree().create_timer(2.0).timeout
	_player.dismount_horse()
	await get_tree().create_timer(0.7).timeout
	await _shot("md_15_dismount.png", h, Vector3(-3.4, 1.7, -1.5), Vector3(0, 1.4, 0), 50.0)
	await get_tree().create_timer(1.5).timeout
	# outro cavalo pastando
	var h2 := _world.get_node("Horse1") as Horse
	h2.set("_graze", true)
	h2.set("_idle_clock", 20.0)
	await get_tree().create_timer(1.0).timeout
	await _shot("md_16_graze.png", h2, Vector3(-3.6, 1.4, -2.2), Vector3(0, 0.8, -0.6), 50.0)
	get_tree().quit()


func _save_rig(file: String) -> void:
	get_viewport().get_texture().get_image().save_png("res://build/screenshots/" + file)
