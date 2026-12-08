extends Node
## Fotos dos sistemas novos no jogo: javalis com leitões, rastros, lendário, acampamento montado
## (de dia e de noite com o fogo), sentado no fogo, e o interior das masmorras (salão, corredor,
## armadilha, enigma de pilares, chefe na cripta).
## Uso: godot ... res://tools/systems_shots.tscn -- <qualidade>
## Saída: build/screenshots/sys_<cena>.png

var _world: Node
var _player: PlayerController
var _cam: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	GameSettings.set_quality(int(args[0]) if args.size() > 0 else 1)
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Player") as PlayerController
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	await get_tree().create_timer(0.6).timeout
	for c in get_tree().get_nodes_in_group("bandit_camps"):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	(_world.get_node("EventDirector") as Node).set("enabled", false)
	_cam = Camera3D.new()
	_cam.far = 600.0
	_cam.fov = 50.0
	add_child(_cam)
	var wt := WorldTime.instance
	wt.frozen = true
	wt.hour = 10.0
	wt.set_weather(WorldTime.W.CLEAR, true)
	for id in [&"jacket", &"backpack"]:
		_player.inventory.add_item(id)
		_player.inventory.equip(_player.inventory.index_of(id))
	_player.animator().show_equipment(_player.inventory)

	var only := OS.get_environment("ONLY")
	if only == "marcas":
		var base := _ground(-150.0, 120.0)
		_player.global_position = base + Vector3(0, 0.3, 6)
		await get_tree().create_timer(0.8).timeout
		var i := 0
		for k in Tracks.KINDS:
			Tracks.instance.add(k, _ground(base.x - 1.5 + i * 0.6, base.z), 0.3, 1, "deer", false)
			i += 1
		_look(base + Vector3(0, 1.6, 1.6), base)
		await _save("marcas")
		print("kinds ", Tracks.KINDS)
		get_tree().quit()
		return
	if only == "monstros":
		await _monster_shots()
		print("SYS shots: OK")
		get_tree().quit()
		return
	if only == "minimapa":
		WorldTime.instance.hour = 11.0
		WorldTime.instance.frozen = true
		_cam.current = false
		(get_tree().get_first_node_in_group("camera_rig") as Node).get_node("Yaw/Pitch/SpringArm3D/Camera3D").set("current", true)
		for spot in [Vector2(-60.0, -40.0), Vector2(-350.0, -300.0)]:
			var st := get_tree().get_nodes_in_group("settlements")
			_player.global_position = _ground(spot.x, spot.y) + Vector3.UP * 0.3
			await get_tree().create_timer(2.0).timeout
			await _save("minimapa_%d" % int(absf(spot.x)))
		print("SYS shots: OK")
		get_tree().quit()
		return
	if only == "mapa":
		await _map_shots()
		print("SYS shots: OK")
		get_tree().quit()
		return
	if only == "tempestade":
		await _storm_shots()
		print("SYS shots: OK")
		get_tree().quit()
		return
	if only == "novos":
		await _new_things()
		print("SYS shots: OK")
		get_tree().quit()
		return
	if only == "esfolar":
		await _skin_and_roast()
		print("SYS shots: OK")
		get_tree().quit()
		return
	if only == "" or only == "caca":
		await _hunt()
	if only == "" or only == "camp":
		await _camp()
	await _dungeons()
	print("SYS shots: OK")
	get_tree().quit()


func _hunt() -> void:
	var wt := WorldTime.instance
	var wl := _world.find_child("Wildlife", true, false) as Wildlife
	wl.process_mode = Node.PROCESS_MODE_INHERIT
	var base := _ground(-150.0, 120.0)
	_player.global_position = base + Vector3(0, 0.2, 30)
	await get_tree().create_timer(0.6).timeout
	var sounder := wl.spawn_boars_at(base, 2, 3)
	await get_tree().create_timer(4.0).timeout
	var c := Vector3.ZERO
	for a in sounder:
		c += (a as Node3D).global_position
	c /= sounder.size()
	_look(c + Vector3(6.0, 2.2, 7.0), c + Vector3.UP * 0.4)
	await _save("javalis")
	_look(c + Vector3(2.2, 0.9, 2.6), (sounder[0] as Node3D).global_position + Vector3.UP * 0.4)
	await _save("javali_perto")
	# rastros: o bando sai correndo e deixa marcas
	Events.noise_emitted.emit(_player.global_position, 30.0, _player)
	_player.global_position = c + Vector3(0, 0.3, 4)
	await get_tree().create_timer(4.0).timeout
	_look(c + Vector3(0.0, 2.4, 3.0), c + Vector3(0, 0, -2.0))
	await _save("rastros")
	var leg := wl.spawn_legend_at("white_stag", base + Vector3(25, 0, -10))
	await get_tree().create_timer(1.5).timeout
	_look(leg.global_position + Vector3(5.5, 1.8, 5.5), leg.global_position + Vector3.UP * 1.2)
	await _save("lendario_cervo_branco")
	for a in get_tree().get_nodes_in_group("animals"):
		a.queue_free()
	wl.process_mode = Node.PROCESS_MODE_DISABLED



func _camp() -> void:
	var wt := WorldTime.instance
	wt.hour = 16.0
	_player.global_position = _ground(-60.0, -90.0) + Vector3.UP * 0.2
	await get_tree().create_timer(0.6).timeout
	_player.inventory.add_item(&"camp_kit", 1)
	_player.inventory.add_item(&"firewood", 3)
	for yaw in [0.0, 1.6, 3.1, 4.7]:
		_player.rotation.y = yaw
		await get_tree().process_frame
		if _player.use_item(_player.inventory.index_of(&"camp_kit")):
			break
	var camp := TravelCamp.current
	if camp:
		await get_tree().create_timer(4.0).timeout
		_look(camp.global_position + Vector3(4.0, 2.0, 4.0), camp.global_position + Vector3.UP * 0.5)
		await _save("acampamento_montando")
		await get_tree().create_timer(12.0).timeout
		_look(camp.global_position + Vector3(5.5, 2.4, 5.0), camp.global_position + Vector3.UP * 0.6)
		await _save("acampamento_dia")
		_player.set("_busy", 0.0)
		camp.sit(_player, 0)
		ChoicePanel.close()
		wt.hour = 21.5
		await get_tree().create_timer(2.0).timeout
		_look(camp.global_position + Vector3(3.4, 1.6, 3.0), camp.global_position + Vector3.UP * 0.5)
		await _save("acampamento_noite")
		camp.stand(_player)
		await get_tree().create_timer(1.5).timeout
		_player.set("_busy", 0.0)
		camp.pack_up(_player)
		await get_tree().create_timer(7.5).timeout



func _dungeons() -> void:
	var wt := WorldTime.instance
	wt.hour = 11.0
	var caves := get_tree().get_first_node_in_group("cave_system") as CaveSystem
	for e in Dungeons.entrances(get_tree()):
		if String(e.get_meta("dungeon", "")) == "Catacumbas da Capela":
			_look((e as Node3D).global_position + (e as Node3D).global_basis.z * 7.0 + Vector3.UP * 3.0,
				(e as Node3D).global_position + Vector3.UP * 1.0)
			await _save("entrada_catacumbas")
			_player.global_position = (e as Node3D).global_position + Vector3(0, 0.3, 1.5)
			await get_tree().process_frame
			e.interact(_player)
	await get_tree().create_timer(1.2).timeout
	var dg := caves.find_child("Dungeon0", false, false) as Node3D
	var n := 0
	for room in dg.find_children("Room*", "", false, false):
		var r := room as DungeonRoom
		var hf: Vector2 = r.half
		_look(r.global_position + Vector3(hf.x * 0.55, 1.9, hf.y * 0.55), r.global_position - Vector3(hf.x, -0.6, hf.y) * 0.5)
		await _save("catacumbas_sala%d" % n)
		n += 1
	var trap := dg.find_child("Trap", true, false) as Node3D
	if trap:
		_look(trap.global_position + Vector3(0, 1.7, 3.2), trap.global_position)
		await _save("catacumbas_armadilha")
	var boss_room := dg.find_child("RoomB", false, false) as DungeonRoom
	if boss_room:
		_player.global_position = boss_room.global_position + Vector3(0, 0.4, 3.0)
		await get_tree().create_timer(2.5).timeout
		for b in get_tree().get_nodes_in_group("bandits"):
			if b.has_node("BossBrain"):
				_look((b as Node3D).global_position + Vector3(2.6, 1.8, 3.2), (b as Node3D).global_position + Vector3.UP * 1.2)
				await _save("chefe_abade")
				b.call("_die")
	var tomb := caves.find_child("Dungeon1", false, false) as Node3D
	var pillars := tomb.find_children("Pillar*", "StaticBody3D", true, false)
	if not pillars.is_empty():
		var pp := (pillars[1] as Node3D).global_position
		tomb.visible = true
		_look(pp + Vector3(0, 2.2, 5.0), pp + Vector3.UP * 0.9)
		await _save("tumulo_enigma")


func _skin_and_roast() -> void:
	var wt := WorldTime.instance
	wt.hour = 15.0
	var wl := _world.find_child("Wildlife", true, false) as Wildlife
	wl.process_mode = Node.PROCESS_MODE_INHERIT
	var base := _ground(-150.0, 120.0)
	_player.global_position = base + Vector3(0, 0.3, 4)
	await get_tree().create_timer(0.6).timeout
	var deer := wl.spawn_deer_at(base, 1)[0] as Animal
	await get_tree().create_timer(0.3).timeout
	deer.global_position = base + Vector3.UP * 0.3
	deer.apply_damage(999.0, _player, deer.global_position)
	await get_tree().create_timer(1.0).timeout
	_player.global_position = deer.global_position + Vector3(1.2, 0.3, 0.3)
	await get_tree().create_timer(0.3).timeout
	deer.interact(_player)
	var job := deer.get_node("Skinning") as Skinning
	var side := (_player.global_position - deer.global_position)
	side.y = 0.0
	side = side.normalized()
	var right := side.cross(Vector3.UP)
	var cam_from := func() -> Vector3:
		return deer.global_position + side * 2.4 + right * 1.6 + Vector3.UP * 1.5
	await get_tree().create_timer(1.6).timeout
	_look(cam_from.call(), deer.global_position + side * 0.5 + Vector3.UP * 0.35)
	await _save("esfolar_1_cortando")
	while job.stage != Skinning.St.PULL:
		await get_tree().process_frame
	await get_tree().create_timer(2.2).timeout
	_look(cam_from.call(), deer.global_position + side * 0.5 + Vector3.UP * 0.35)
	await _save("esfolar_2_couro")
	while job.stage != Skinning.St.CARVE:
		await get_tree().process_frame
	await get_tree().create_timer(2.8).timeout
	_look(deer.global_position + side * 1.3 - right * 2.0 + Vector3.UP * 1.6, deer.global_position + side * 0.6)
	await _save("esfolar_3_carne")
	while job.stage != Skinning.St.COLLECT:
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	_look(cam_from.call(), deer.global_position + side * 0.6 + Vector3.UP * 0.3)
	await _save("esfolar_4_recolhendo")
	while not job.is_done():
		await get_tree().process_frame
	# assar
	wt.hour = 19.6
	var fire := Campfire.new()
	_world.add_child(fire)
	fire.global_position = _ground(_player.global_position.x + 3.0, _player.global_position.z)
	await get_tree().create_timer(0.5).timeout
	fire.interact(_player)
	if ChoicePanel.is_showing():
		ChoicePanel.pick("Carne de caça")
	var r := FireRoast.current
	var away := _player.global_position - fire.global_position
	away.y = 0.0
	away = away.normalized()
	var rt := away.cross(Vector3.UP)
	await get_tree().create_timer(1.3).timeout
	_look(fire.global_position + away * 2.6 + rt * 1.7 + Vector3.UP * 1.3, fire.global_position + away * 0.9 + Vector3.UP * 0.5)
	await _save("assar_1_espetando")
	while r.get("_phase") != 1:
		await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	_look(fire.global_position + away * 0.6 + rt * 2.2 + Vector3.UP * 1.0, fire.global_position + away * 0.6 + Vector3.UP * 0.4)
	await _save("assar_2_crua")
	r.k = 0.95
	await get_tree().create_timer(1.0).timeout
	await _save("assar_3_no_ponto")
	r.k = 1.55
	await get_tree().create_timer(1.0).timeout
	await _save("assar_4_queimando")


func _new_things() -> void:
	var wt := WorldTime.instance
	wt.hour = 10.5
	var wl := _world.find_child("Wildlife", true, false) as Wildlife
	wl.process_mode = Node.PROCESS_MODE_DISABLED
	# bichos lado a lado
	var base := _ground(-150.0, 120.0)
	_player.global_position = base + Vector3(0, 0.3, 12)
	await get_tree().create_timer(0.6).timeout
	var row: Array = []
	row.append_array(wl.spawn_deer_at(base + Vector3(-3.0, 0, 0), 1))
	row.append_array(wl.spawn_wolves_at(base + Vector3(0.5, 0, 0), 1))
	row.append_array(wl.spawn_boars_at(base + Vector3(3.5, 0, 0), 1, 0))
	await get_tree().create_timer(0.3).timeout
	for i in row.size():
		var a := row[i] as Animal
		a.process_mode = Node.PROCESS_MODE_DISABLED
		a.global_position = _ground(base.x - 3.0 + i * 3.3, base.z) + Vector3.UP * 0.02
		a.rotation.y = -PI * 0.5
	await get_tree().create_timer(0.5).timeout
	_look(base + Vector3(0.3, 1.3, 6.2), base + Vector3(0.3, 0.6, 0))
	await _save("animais_lado")
	_look(base + Vector3(-5.5, 1.1, 3.0), base + Vector3(-2.0, 0.8, 0))
	await _save("cervo_perto")
	_look(base + Vector3(5.5, 0.9, 2.6), base + Vector3(2.5, 0.5, 0))
	await _save("javali_lobo_perto")
	for a in row:
		a.queue_free()
	# mirante na Campina dos Cervos
	for hs in get_tree().get_nodes_in_group("high_seats"):
		if HuntingGrounds.zone_at((hs as Node3D).global_position).get("name", "") == "Campina dos Cervos":
			var hsp := (hs as Node3D).global_position
			print("mirante em ", hsp)
			var best := Vector3.ZERO
			for k in 8:
				var a := k * TAU / 8.0
				var c := _ground(hsp.x + cos(a) * 11.0, hsp.z + sin(a) * 11.0)
				if best == Vector3.ZERO or c.y < best.y:
					best = c
			_player.global_position = best + Vector3.UP * 0.5
			await get_tree().create_timer(0.8).timeout
			_look(best + Vector3.UP * 3.0, hsp + Vector3(0, 2.6, 0))
			await _save("mirante")
	# casa de caça em Valdoria
	for sh in get_tree().get_nodes_in_group("shops"):
		if String(sh.get("kind")) == "hunter":
			var sp := (sh as Node3D).global_transform
			_player.global_position = sp.origin + sp.basis.z * 4.0 + Vector3.UP * 0.3
			await get_tree().create_timer(1.5).timeout
			_look(sp.origin + sp.basis.z * 5.0 + Vector3.UP * 2.2 + sp.basis.x * 1.5, sp.origin + Vector3.UP * 1.2)
			await _save("casa_de_caca")
	# HUD com o minimapa melhorado (câmera do jogo)
	_player.global_position = _ground(-350.0, -300.0) + Vector3.UP * 0.3
	await get_tree().create_timer(1.5).timeout
	_cam.current = false
	(get_tree().get_first_node_in_group("camera_rig") as Node).get_node("Yaw/Pitch/SpringArm3D/Camera3D").set("current", true)
	await get_tree().create_timer(1.0).timeout
	await _save("hud_minimapa")
	# mapa em primeira pessoa
	_player.inventory.add_item(&"hunting_map", 1)
	_player.use_item(_player.inventory.index_of(&"hunting_map"))
	await get_tree().create_timer(3.0).timeout
	await _save("mapa_primeira_pessoa")
	HuntingMap.current._zoom = true
	await get_tree().create_timer(1.5).timeout
	await _save("mapa_primeira_pessoa_perto")
	HuntingMap.current.close()
	await get_tree().create_timer(1.0).timeout


func _ground(x: float, z: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 300, z), Vector3(x, -100, z), 1)
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else Vector3(x, 0, z)


func _look(from: Vector3, at: Vector3) -> void:
	_cam.global_position = from
	_cam.look_at(at)
	_cam.current = true


func _save(name: String) -> void:
	await get_tree().create_timer(0.35).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://build/screenshots/sys_%s.png" % name)
	print("SYS shot ", name)


## Tempestade à noite: lá fora e dentro de uma casa (câmera do jogo), com e sem relâmpago.
func _storm_shots() -> void:
	var wt := WorldTime.instance
	wt.hour = 23.2
	wt.set_weather(WorldTime.W.STORM, true)
	wt.frozen = true
	_cam.current = false
	(get_tree().get_first_node_in_group("camera_rig") as Node).get_node("Yaw/Pitch/SpringArm3D/Camera3D").set("current", true)
	var zone: Node3D = null
	for z in get_tree().get_nodes_in_group("indoor_zones"):
		if String(z.name).begins_with("HomeIndoor"):
			zone = z as Node3D
			break
	var zp := zone.global_position
	_player.global_position = _ground(zp.x + 25.0, zp.z) + Vector3.UP * 0.3
	await get_tree().create_timer(9.0).timeout
	await _save("tempestade_fora")
	_player.global_position = zp + Vector3.UP * 0.2
	await get_tree().create_timer(9.0).timeout
	print("indoor=", _player.get_meta("indoor", false), " roof=", wt.is_roofed())
	await _save("tempestade_casa")
	var mist := wt.get("_mist") as Node3D
	mist.visible = false
	await get_tree().create_timer(0.3).timeout
	await _save("tempestade_casa_semnevoa_part")
	mist.visible = true
	var env := (get_tree().get_first_node_in_group("world_env") as WorldEnvironment)
	if env == null:
		env = _world.find_child("WorldEnvironment", true, false) as WorldEnvironment
	env.environment.fog_enabled = false
	await get_tree().create_timer(0.3).timeout
	await _save("tempestade_casa_semfog")
	env.environment.fog_enabled = true
	print("fog dens=", env.environment.fog_density, " col=", env.environment.fog_light_color, " energy=", env.environment.fog_light_energy, " sunscat=", env.environment.fog_sun_scatter, " mode=", env.environment.fog_mode)


## Mapa de caça: primeira pessoa, aproximado e de lado (para ver as mãos segurando).
func _map_shots() -> void:
	WorldTime.instance.hour = 11.0
	WorldTime.instance.frozen = true
	_player.global_position = _ground(-320.0, -280.0) + Vector3.UP * 0.3
	await get_tree().create_timer(1.5).timeout
	_player.inventory.add_item(&"hunting_map", 1)
	_player.use_item(_player.inventory.index_of(&"hunting_map"))
	await get_tree().create_timer(3.0).timeout
	var anim := _player.animator()
	var lp: Vector3 = anim.hand_socket("L").global_position
	var rp: Vector3 = anim.hand_socket("R").global_position
	var eye: Vector3 = anim.head_position()
	print("hands L=", lp - eye, " R=", rp - eye, " dist=", lp.distance_to(rp), " tool=", anim.tool_node().global_position - eye)
	await _save("mapa_1p")
	HuntingMap.current._zoom = true
	await get_tree().create_timer(1.5).timeout
	await _save("mapa_1p_perto")
	HuntingMap.current._zoom = false
	await get_tree().create_timer(1.0).timeout
	var f := _player.facing()
	var side := f.cross(Vector3.UP).normalized()
	HuntingMap.current.set_process(false)
	_cam.current = true
	_look(eye + side * 1.3 + f * 0.6 + Vector3.UP * 0.1, eye + f * 0.3 + Vector3.DOWN * 0.25)
	await _save("mapa_lado")
	_look(eye + f * 1.5 + Vector3.UP * 0.2 + side * 0.3, eye + Vector3.DOWN * 0.3)
	await _save("mapa_frente")


## Monstros das masmorras de perto e um momento de luta (rastro, barras, aviso).
func _monster_shots() -> void:
	WorldTime.instance.hour = 16.5
	WorldTime.instance.frozen = true
	var base := _ground(-40.0, 30.0)
	_player.global_position = base + Vector3(0, 0.3, 6.0)
	await get_tree().create_timer(1.0).timeout
	var foes: Array = []
	var kinds := ["esqueleto", "guardiao", "rastejante"]
	for i in kinds.size():
		var at := _ground(-41.6 + i * 1.9, 30.0) + Vector3.UP * 0.2
		var f := DungeonFoes.spawn(_world, kinds[i], at)
		f.process_mode = Node.PROCESS_MODE_DISABLED
		(f.get_node("Visual") as Node3D).rotation.y = 0.0
		foes.append(f)
	await get_tree().create_timer(1.0).timeout
	for f in foes:
		f.process_mode = Node.PROCESS_MODE_INHERIT
		f.set_physics_process(false)
	await get_tree().create_timer(0.6).timeout
	_look(base + Vector3(-0.2, 1.5, -4.2), base + Vector3(-0.2, 0.9, 0.0))
	await _save("monstros_grupo")
	_look(base + Vector3(-1.5, 1.78, -0.62), base + Vector3(-1.6, 1.64, 0.0))
	await _save("monstro_esqueleto_rosto")
	_look(base + Vector3(0.6, 2.1, -2.6), base + Vector3(0.3, 1.4, 0.0))
	await _save("monstro_guardiao")
	_look(base + Vector3(3.2, 1.0, -1.6), base + Vector3(2.2, 0.55, 0.0))
	await _save("monstro_rastejante")
	for f in foes:
		f.queue_free()
	await get_tree().create_timer(0.3).timeout
	# luta vista de lado: aviso dourado na lâmina do esqueleto, barras de vida/postura, rastro
	var sk := DungeonFoes.spawn(_world, "esqueleto", base + Vector3(0, 0.2, 2.0)) as Bandit
	_player.global_position = base + Vector3(0, 0.3, 4.0)
	_player.set_facing_yaw(0.0)
	_player.inventory.add_item(&"sword")
	_player.inventory.add_item(&"shield")
	_player.inventory.equip(_player.inventory.index_of(&"shield"))
	var w := _player.get_node("Weapons") as WeaponHandler
	w.select_entry(0)
	await get_tree().create_timer(3.0).timeout
	sk.set_meta("hud_hit_t", Time.get_ticks_msec())
	sk.posture_hit(45.0)
	_player.combat.set_lock(sk)
	var mid := (sk.global_position + _player.global_position) * 0.5
	var t := 0.0
	while sk.state != Bandit.State.ATTACK and t < 10.0:
		_player.stats.health = 100.0
		await get_tree().create_timer(0.02).timeout
		t += 0.02
	var m: Array = MeleeCombat.MOVES[sk.get("_move")]
	var hit_at := lerpf(m[1], m[2], 0.35) / 0.92
	await get_tree().create_timer(maxf(hit_at - 0.3, 0.02)).timeout
	_look(mid + Vector3(3.2, 1.3, 0.2), mid + Vector3(0, 1.1, 0))
	await _save("luta_aviso_inimigo")
	await get_tree().create_timer(1.6).timeout
	_player.stats.health = 100.0
	sk.process_mode = Node.PROCESS_MODE_DISABLED
	Input.action_press("attack")
	await get_tree().create_timer(0.05).timeout
	Input.action_release("attack")
	await get_tree().create_timer(0.3).timeout
	_look(mid + Vector3(-3.0, 1.5, -0.4), mid + Vector3(0, 1.1, 0))
	await _save("luta_golpe_rastro")
	sk.process_mode = Node.PROCESS_MODE_INHERIT
	sk.posture_hit(200.0)
	await get_tree().create_timer(0.4).timeout
	_look(mid + Vector3(2.6, 1.6, -1.6), mid + Vector3(0, 1.0, 0))
	await _save("luta_postura_quebrada")
