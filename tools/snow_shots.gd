extends Node
## Fotos de Alvaneve (a vila da neve) e das posturas por clima, com a câmera do jogo:
##   vista de cima, praça com braseiros, rua com casas nevadas, moradores agasalhados,
##   jogador parado no frio (bafo pela boca), na chuva, no calor e em tempo bom, e de noite.
## Uso: godot ... res://tools/snow_shots.tscn -- <qualidade>
## Saída: build/screenshots/snow_<cena>.png e linhas "SNOW <cena> ..." com o estado.

var _world: Node
var _player: PlayerController
var _rig: Node3D
var _town: Node3D
var _cam: Camera3D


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
	_town = _world.find_child("Alvaneve", true, false) as Node3D
	if _town == null:
		print("SNOW sem Alvaneve")
		get_tree().quit()
		return
	_place(Vector3(3.0, 0.3, 14.0), Vector3(0, 0.5, 0))
	_time(11.0, WorldTime.W.RAIN)
	await get_tree().create_timer(3.0).timeout
	_town.call("spawn_residents")
	Spawner.flush()
	await get_tree().create_timer(4.0).timeout
	if args.size() > 1 and args[1] == "poses":
		await _pose_shot("frio", WorldTime.W.CLOUDY, "")
		await _pose_shot("calor", WorldTime.W.CLEAR, "deserto")
		get_tree().quit()
		return
	# 1) praça e rua pela câmera do jogo, nevando
	await _shot("praca", Vector3(3.0, 0.3, 14.0), Vector3(0, 0.5, 0))
	await _shot("rua", Vector3(0.0, 0.3, 30.0), Vector3(0, 0.5, 55.0))
	# 2) vista de cima (câmera livre)
	await _free_shot("cima", _town.global_position + Vector3(70, 55, 70), _town.global_position)
	await _free_shot("perto_casas", _town.global_position + Vector3(-22, 6, 26), _town.global_position + Vector3(-30, 3, 40))
	# 3) moradores perto de um braseiro
	var br := _town.find_child("Brazier*", true, false) as Node3D
	if br:
		await _free_shot("braseiro", br.global_position + Vector3(4.0, 1.2, 4.0), br.global_position + Vector3(0, 0.2, 0))
	# 4) jogador parado: frio (aqui), chuva, calor, tempo bom — câmera de frente, perto
	await _pose_shot("frio", WorldTime.W.CLOUDY, "")
	await _pose_shot("frio_nevando", WorldTime.W.RAIN, "")
	await _pose_shot("chuva", WorldTime.W.RAIN, "valdoria")
	await _pose_shot("calor", WorldTime.W.CLEAR, "deserto")
	await _pose_shot("bom", WorldTime.W.CLEAR, "valdoria")
	# 5) noite em Alvaneve
	_player.global_position = _town.global_position + Vector3(3.0, 0.3, 14.0)
	_time(21.5, WorldTime.W.CLOUDY)
	await _shot("noite", Vector3(3.0, 0.3, 14.0), Vector3(0, 0.5, 0))
	get_tree().quit()


func _time(h: float, w: int) -> void:
	var wt := WorldTime.instance
	wt.hour = h
	wt.frozen = true
	wt.set_weather(w, true)


func _place(local: Vector3, look_local: Vector3) -> void:
	var p := _town.global_transform * local
	var hit := _ground(p)
	_player.global_position = Vector3(p.x, hit + 0.1, p.z)
	_player.velocity = Vector3.ZERO
	var dir := (_town.global_transform * look_local) - p
	_rig.set("_yaw_deg", rad_to_deg(atan2(-dir.x, -dir.z)))
	_rig.set("_pitch_deg", -10.0)


func _ground(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 60.0, p + Vector3.DOWN * 80.0, 1)
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit.position as Vector3).y if hit else p.y


func _shot(name: String, local: Vector3, look_local: Vector3) -> void:
	if _cam:
		_cam.current = false
	_place(local, look_local)
	(_rig as CameraRig).snap_to_target()
	await get_tree().create_timer(3.5).timeout
	_save(name)


func _free_shot(name: String, from: Vector3, at: Vector3) -> void:
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 900.0
		add_child(_cam)
	_cam.global_position = from
	_cam.look_at(at)
	_cam.current = true
	await get_tree().create_timer(2.5).timeout
	_save(name)
	_cam.current = false


## Jogador parado num clima, câmera de frente a 2,2 m. where: "" = Alvaneve; senão outro lugar.
func _pose_shot(name: String, w: int, where: String) -> void:
	var at := _town.global_transform * Vector3(4.0, 0.0, 13.0)
	if where == "valdoria":
		var v := _world.find_child("Valdoria", true, false) as Node3D
		at = v.global_position + Vector3(-8.0, 0.0, 28.0)
	elif where == "deserto":
		var o := _world.find_child("OásisdeKharun", true, false) as Node3D
		at = (o.global_position if o else Vector3(560, 0, 790)) + Vector3(30.0, 0.0, 30.0)
	at.y = _ground(at) + 0.1
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_time(13.5 if name == "calor" else 11.0, w)
	await get_tree().create_timer(8.0).timeout
	var bc := _player.get_node_or_null("BodyCondition")
	var fwd := -_player.animator().global_basis.z
	if _cam == null:
		_cam = Camera3D.new()
		_cam.far = 900.0
		add_child(_cam)
	_cam.global_position = at + fwd * 1.6 + Vector3.UP * 1.6 + _player.animator().global_basis.x * 0.5
	_cam.look_at(at + Vector3.UP * 1.4)
	_cam.current = true
	await get_tree().create_timer(1.2).timeout
	_save("pose_" + name)
	print("SNOW pose %s | pose=%s temp=%.1f cold=%.2f breath=%s" % [name, bc.get("climate_pose") if bc else "?",
		float(bc.get("air_temp")) if bc else 0.0, float(bc.get("cold")) if bc else 0.0,
		bc.get_node_or_null("Breath") != null and bool(bc.get_node("Breath").get("active")) if bc else false])
	_cam.current = false


func _save(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://build/screenshots/snow_%s.png" % name)
	var wt := WorldTime.instance
	print("SNOW %s | snow=%.2f rain=%.2f temp=%.1f fps=%d" % [name, wt.snow, wt.rain,
		wt.temperature_at(_player.global_position), Engine.get_frames_per_second()])
