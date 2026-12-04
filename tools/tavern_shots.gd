extends "res://tools/world_shots.gd"
## Fotos da taverna-hospedaria de Valdoria e de uma casa de família, com o atendimento rodando:
## salão à noite, jogador sentado, garçom vindo, servindo, bandeja, fregueses; escada; os três
## quartos; casa de família no jantar e dormindo. Uso: godot ... res://tools/tavern_shots.tscn -- <qualidade>

func _ready() -> void:
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Player")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	var args := OS.get_cmdline_user_args()
	GameSettings.set_quality(int(args[0]) if args.size() > 0 else 1)
	await get_tree().create_timer(0.6).timeout
	for c in get_tree().get_nodes_in_group("bandit_camps"):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	(_world.get_node("EventDirector") as Node).set("enabled", false)
	(_world.get_node("Wildlife") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	_player.set("fall_damage_height", 10000.0)
	_time(20.5, WorldTime.W.CLEAR)
	var city := _world.find_child("Valdoria", true, false) as Settlement
	var svc := city.find_child("TavernService", true, false) as TavernService
	var tx := svc.global_transform
	_player.global_position = tx * Vector3(0, 0.3, 3.0)
	await get_tree().create_timer(3.0).timeout
	city.spawn_residents()
	Spawner.flush()
	await get_tree().create_timer(4.0).timeout
	# salão visto do canto da porta
	_cam_at(tx * Vector3(4.6, 2.4, 3.8), tx * Vector3(-1.5, 0.8, -1.5))
	await _wait_save("tav_hall_1.png", 1.0)
	_cam_at(tx * Vector3(-4.0, 2.2, 3.4), tx * Vector3(2.5, 0.8, -2.0))
	await _wait_save("tav_hall_2.png", 0.5)
	# jogador senta numa cadeira livre e o garçom atende
	var seat: Seat = null
	for st in svc.all_seats():
		if st.is_free(_player):
			seat = st
			break
	_player.global_position = seat.anchor_transform().origin + seat.anchor_transform().basis.z * 1.0
	await get_tree().create_timer(0.3).timeout
	var inv: Inventory = _player.get("inventory")
	if inv:
		inv.add_item(&"coin", 40)
	_player.sit_at(seat)
	var cam_from := seat.global_transform * Vector3(1.9, 1.7, 1.6)
	var look := seat.table_world() + Vector3.UP * 0.8
	for k in 6:
		await get_tree().create_timer(0.55).timeout
		_cam_at(cam_from, look)
		await _wait_save("tav_sit_%d.png" % k, 0.0)
	var t0 := Time.get_ticks_msec()
	while not ChoicePanel.is_showing() or not String(ChoicePanel.current_options()[0].text).contains("moedas"):
		await get_tree().create_timer(0.3).timeout
		if OS.get_environment("TAV_DEBUG") != "" and (Time.get_ticks_msec() - t0) % 2000 < 300:
			print("DBG ", svc.debug_state(), " busy=", svc.busy_with(seat), " seated=", _player.get("_rest_stage"))
		if Time.get_ticks_msec() - t0 > 40000:
			break
	_cam_at(cam_from, look)
	await _wait_save("tav_order.png", 0.2)
	ChoicePanel.pick("Ensopado")
	var waiter: Villager = null
	for v in get_tree().get_nodes_in_group("villagers"):
		if v.get("job") == "waiter":
			waiter = v
	var shots := 0
	t0 = Time.get_ticks_msec()
	var last_stage := ""
	while not seat.has_food() and Time.get_ticks_msec() - t0 < 70000:
		await get_tree().create_timer(0.25).timeout
		var stage := String(svc.debug_state().cur)
		if stage != last_stage and stage in ["cook", "pour", "deliver", "place"]:
			last_stage = stage
			await get_tree().create_timer(0.8).timeout
			var wp := waiter.global_position
			_cam_at(wp + (wp - look).normalized() * 0.0 + Vector3(2.2, 1.8, 2.2), wp + Vector3.UP * 1.0)
			await _wait_save("tav_waiter_%s.png" % stage, 0.0)
			shots += 1
	await get_tree().create_timer(0.8).timeout
	_cam_at(cam_from, look)
	await _wait_save("tav_served.png", 0.2)
	_player.call("_rest_eat")
	await get_tree().create_timer(0.85).timeout
	_cam_at(seat.global_transform * Vector3(-1.4, 1.5, -1.6), seat.global_transform * Vector3(0, 1.1, 0))
	await _wait_save("tav_eat.png", 0.0)
	await get_tree().create_timer(3.0).timeout
	_player.call("_stand")
	await get_tree().create_timer(3.0).timeout
	# escada e quartos
	_cam_at(tx * Vector3(-3.6, 1.8, 3.9), tx * Vector3(-5.2, 2.0, -1.0))
	await _wait_save("tav_stairs.png", 0.6)
	var inn := city.find_child("Inn", true, false) as InnService
	for ri in 3:
		var b := inn.bed(ri)
		var bx := b.global_transform
		_cam_at(bx * Vector3(1.0, 2.0, -2.6), bx * Vector3(-0.2, 0.6, 0.0))
		await _wait_save("tav_room_%d.png" % ri, 0.6)
	# casa de família: jantar e de noite dormindo
	var hl: HomeLife = null
	for h in get_tree().get_nodes_in_group("home_lives"):
		if (h as Node).get_parent() == city:
			hl = h
			break
	if hl:
		var hx := hl.global_transform
		_player.global_position = hx * Vector3(0, 0.3, 4.0)
		_time(19.7, WorldTime.W.CLEAR)
		await get_tree().create_timer(12.0).timeout
		_cam_at(hx * Vector3(1.8, 2.1, 2.0), hx * Vector3(-0.8, 0.7, -0.6))
		await _wait_save("home_dinner.png", 0.3)
		_time(23.0, WorldTime.W.CLEAR)
		for v in get_tree().get_nodes_in_group("villagers"):
			if v.get_meta("home_life", null) == hl:
				hl.place_sleeping(v)
		await get_tree().create_timer(1.5).timeout
		_cam_at(hx * Vector3(0.6, 2.0, 1.6), hx * Vector3(-2.2, 0.5, -0.5))
		await _wait_save("home_night.png", 0.3)
	get_tree().quit()


func _cam_at(from: Vector3, at: Vector3) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 900.0
		add_child(_cam)
	_cam.fov = 70.0
	_cam.global_position = from
	_cam.look_at(at)
	_cam.make_current()


func _wait_save(file: String, wait: float) -> void:
	if wait > 0.0:
		await get_tree().create_timer(wait).timeout
	await _save(file)
