extends Node
## Investiga a taverna como no celular (câmera do jogo atrás do jogador): luz de dia e de noite,
## chuva dentro, quanto custa cada coisa. Para cada cena tira foto, mede o brilho médio da tela,
## tempo de quadro, draw calls e triângulos. Depois liga/desliga partes (cidade de fora, luzes,
## sombra do sol, moradores, partículas) para achar o que pesa.
## Uso: godot ... res://tools/interior_probe.tscn -- <qualidade> [cenas] [testes]
## Saída: "PROBE <cena> | ms=.. draws=.. tris=.. lum=.." e "COST <teste> ms=.. draws=.."

var _world: Node
var _player: PlayerController
var _rig: Node3D
var _svc: TavernService
var _city: Settlement


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	GameSettings.set_quality(int(args[0]) if args.size() > 0 else 0)
	var scenes: PackedStringArray = (args[1] if args.size() > 1 else "rua_dia,taverna_dia,taverna_noite,taverna_chuva").split(",")
	var tests: PackedStringArray = (args[2] if args.size() > 2 else "").split(",", false)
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
	_city = _world.find_child("Valdoria", true, false) as Settlement
	_svc = _city.find_child("TavernService", true, false) as TavernService
	_player.global_position = _svc.global_transform * Vector3(0, 0.3, 3.0)
	await get_tree().create_timer(3.0).timeout
	_city.spawn_residents()
	Spawner.flush()
	await get_tree().create_timer(3.0).timeout
	for sc in scenes:
		await _scene(sc)
	for t in tests:
		await _cost(t)
	get_tree().quit()


func _time(h: float, w: int) -> void:
	var wt := WorldTime.instance
	wt.hour = h
	wt.frozen = true
	wt.set_weather(w, true)


## Jogador num ponto (local da taverna) olhando para outro; a câmera de verdade segue.
func _place(local: Vector3, look_local: Vector3) -> void:
	var tx := _svc.global_transform
	var p := tx * local
	_player.global_position = p
	_player.velocity = Vector3.ZERO
	var dir := (tx * look_local) - p
	_rig.set("_yaw_deg", rad_to_deg(atan2(-dir.x, -dir.z)))
	_rig.set("_pitch_deg", -12.0)
	_player.rotation.y = atan2(-dir.x, -dir.z)


func _scene(sc: String) -> void:
	match sc:
		"rua_dia":
			_time(11.0, WorldTime.W.CLEAR)
			_place(Vector3(0, 0.3, 9.0), Vector3(0, 0.3, 30.0))
		"taverna_dia":
			_time(11.0, WorldTime.W.CLEAR)
			_place(Vector3(2.5, 0.3, 2.5), Vector3(-2.0, 0.5, -2.0))
		"taverna_noite":
			_time(21.0, WorldTime.W.CLEAR)
			_place(Vector3(2.5, 0.3, 2.5), Vector3(-2.0, 0.5, -2.0))
		"taverna_chuva":
			_time(11.0, WorldTime.W.STORM)
			_place(Vector3(2.5, 0.3, 2.5), Vector3(-2.0, 0.5, -2.0))
		"quarto_dia":
			_time(11.0, WorldTime.W.CLEAR)
			_place(Vector3(-3.0, 3.6, -1.0), Vector3(-6.0, 3.6, -1.0))
		"rua_noite":
			_time(21.5, WorldTime.W.CLEAR)
			_place(Vector3(0, 0.3, 9.0), Vector3(0, 0.3, 30.0))
		"rua_chuva":
			_time(11.0, WorldTime.W.STORM)
			_place(Vector3(0, 0.3, 9.0), Vector3(0, 0.3, 30.0))
	(_rig as CameraRig).snap_to_target()
	await get_tree().create_timer(4.0).timeout
	var m := await _measure(30)
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://build/screenshots/probe_%s.png" % sc)
	print("PROBE %s | ms=%.1f draws=%d tris=%dk lum=%.3f indoor=%s" % [sc, m.ms, m.draws, m.tris / 1000, _lum(img),
		_player.get_meta("indoor", false)])


func _lum(img: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			var c := img.get_pixel(x, y)
			s += c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			n += 1
	return s / maxf(n, 1)


func _measure(frames: int) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var draws := 0
	var tris := 0
	for i in frames:
		await get_tree().process_frame
		draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		tris += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	return {"ms": (Time.get_ticks_usec() - t0) / 1000.0 / frames, "draws": draws / frames, "tris": tris / frames}


## Liga/desliga uma parte na taverna à noite e mede de novo.
func _cost(t: String) -> void:
	if t == "lights":
		await _lights()
		return
	if t == "ae":
		await _ae()
		return
	if t.begins_with("expo"):
		await _expo(t)
		return
	_time(21.0, WorldTime.W.CLEAR)
	_place(Vector3(2.5, 0.3, 2.5), Vector3(-2.0, 0.5, -2.0))
	(_rig as CameraRig).snap_to_target()
	await get_tree().create_timer(2.0).timeout
	var base := await _measure(20)
	var undo: Array = []
	match t:
		"luzes":
			for l in _all(get_tree().root, "Light3D"):
				if not (l is DirectionalLight3D) and (l as Light3D).visible:
					l.visible = false
					undo.append(l)
		"sol":
			var sun := _world.get_node("Sun") as DirectionalLight3D
			sun.shadow_enabled = false
			undo.append(sun)
		"moradores":
			for v in get_tree().get_nodes_in_group("villagers"):
				if (v as Node3D).visible:
					v.visible = false
					undo.append(v)
		"particulas":
			for p in _all(get_tree().root, "CPUParticles3D"):
				if (p as Node3D).visible:
					p.visible = false
					undo.append(p)
		"cidade":
			for mi in _all(_city, "MeshInstance3D"):
				if mi.name.begins_with("Buildings") and (mi as Node3D).visible:
					mi.visible = false
					undo.append(mi)
		"terreno":
			var wt := _world.get_node_or_null("WorldTerrain") as Node3D
			if wt:
				wt.visible = false
				undo.append(wt)
		"jogador":
			_player.visible = false
			undo.append(_player)
	await get_tree().create_timer(1.0).timeout
	var m := await _measure(20)
	print("COST %s | antes ms=%.1f draws=%d tris=%dk -> sem ms=%.1f draws=%d tris=%dk (%d nós)" % [t, base.ms, base.draws,
		base.tris / 1000, m.ms, m.draws, m.tris / 1000, undo.size()])
	for n in undo:
		if n is DirectionalLight3D:
			n.shadow_enabled = true
		else:
			n.visible = true


func _all(root: Node, cls: String) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.is_class(cls):
			out.append(n)
		stack.append_array(n.get_children())
	return out


## Brilho do dia: tira foto da rua e da taverna com várias exposições ("expo:1.05/1.3/1.5").
func _expo(t: String) -> void:
	var env := (_world.get_node("WorldEnvironment") as WorldEnvironment).environment
	var vals := t.split(":")[1].split("/") if ":" in t else PackedStringArray(["1.05", "1.3", "1.5"])
	var orig := env.tonemap_exposure
	for where in ["rua", "taverna"]:
		_time(11.0, WorldTime.W.CLEAR)
		if where == "rua":
			_place(Vector3(0, 0.3, 9.0), Vector3(0, 0.3, 30.0))
		else:
			_place(Vector3(2.5, 0.3, 2.5), Vector3(-2.0, 0.5, -2.0))
		(_rig as CameraRig).snap_to_target()
		for v in vals:
			env.tonemap_exposure = float(v)
			await get_tree().create_timer(2.5).timeout
			var img := get_viewport().get_texture().get_image()
			img.save_png("res://build/screenshots/expo_%s_%s.png" % [where, v])
			print("EXPO %s %s lum=%.3f" % [where, v, _lum(img)])
	env.tonemap_exposure = orig


func _ae() -> void:
	var we := _world.get_node("WorldEnvironment") as WorldEnvironment
	var ca := we.camera_attributes as CameraAttributesPractical
	var env := we.environment
	var cfgs := [[80.0, 130.0, 0.15, 1.05], [100.0, 170.0, 0.2, 1.05], [100.0, 180.0, 0.3, 1.05], [100.0, 180.0, 0.25, 1.2], [0.0, 0.0, 0.0, 1.25]]
	for where in ["rua", "taverna", "noite"]:
		_time(11.0 if where != "noite" else 21.0, WorldTime.W.CLEAR)
		if where == "rua":
			_place(Vector3(0, 0.3, 9.0), Vector3(0, 0.3, 30.0))
		else:
			_place(Vector3(2.5, 0.3, 2.5), Vector3(-2.0, 0.5, -2.0))
		(_rig as CameraRig).snap_to_target()
		for c in cfgs:
			if c[0] == 0.0:
				ca.auto_exposure_enabled = false
			else:
				ca.auto_exposure_enabled = true
				ca.auto_exposure_min_sensitivity = c[0]
				ca.auto_exposure_max_sensitivity = c[1]
				ca.auto_exposure_scale = c[2]
			env.tonemap_exposure = c[3]
			await get_tree().create_timer(4.0).timeout
			var img := get_viewport().get_texture().get_image()
			var tag := "%d_%d_%.2f_%.2f" % [c[0], c[1], c[2], c[3]]
			img.save_png("res://build/screenshots/ae_%s_%s.png" % [where, tag])
			print("AE %s %s lum=%.3f" % [where, tag, _lum(img)])


## Quantas luzes alcançam cada malha perto da taverna à noite (o celular usa no máximo 8 por malha).
func _lights() -> void:
	_time(21.0, WorldTime.W.CLEAR)
	_place(Vector3(2.5, 0.3, 2.5), Vector3(-2.0, 0.5, -2.0))
	(_rig as CameraRig).snap_to_target()
	await get_tree().create_timer(3.0).timeout
	var lights: Array = []
	for l in _all(get_tree().root, "OmniLight3D"):
		if (l as Node3D).is_visible_in_tree():
			lights.append(l)
	var p := _player.global_position
	for mi in _all(_city, "MeshInstance3D"):
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree():
			continue
		var box := m.global_transform * m.get_aabb()
		if box.get_center().distance_to(p) > 60.0 and box.size.length() < 100.0:
			continue
		if box.size.length() < 6.0:
			continue
		var n := 0
		var names := []
		for l in lights:
			var o := l as OmniLight3D
			var c := o.global_position
			var r := o.omni_range
			var cl := c.clamp(box.position, box.end)
			if cl.distance_to(c) <= r:
				n += 1
				names.append(o.name)
		if n > 0:
			print("LIGHTS %s %d %s" % [m.name, n, names if n > 8 else ""])
