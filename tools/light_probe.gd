extends Node
## Investiga o escurecimento ao olhar para baixo, com a CÂMERA REAL do jogo (CameraRig atrás do
## jogador, como no celular). Para cada inclinação mede: o próprio personagem, o chão logo à frente
## e a tela inteira. Liga/desliga sombras e névoa para achar a causa.
## Uso: godot ... res://tools/light_probe.tscn -- <qualidade> [configs separadas por vírgula]
## Saída: linhas "LIGHT <lugar> <config> | ..." e "LIGHTVAR <lugar> <config> personagem=<variação %>"

var _world: Node3D
var _rig: Node3D
var _player: Node3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	GameSettings.set_quality(int(args[0]) if args.size() > 0 else 0)
	var cfgs: PackedStringArray = (args[1] if args.size() > 1 else "normal,sem_adaptacao,sem_sombra").split(",")
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	var wt := _world.get_node("WorldTime") as WorldTime
	wt.hour = float(OS.get_environment("PROBE_HOUR")) if OS.get_environment("PROBE_HOUR") != "" else 12.0
	wt.frozen = true
	wt.set_weather(WorldTime.W.CLEAR, true)
	(_world.get_node("EventDirector") as Node).set("enabled", false)
	_player = _world.get_node("Player") as Node3D
	_player.set("fall_damage_height", 10000.0)
	_rig = _world.get_node("CameraRig") as Node3D
	await get_tree().create_timer(2.0).timeout
	var env := (_world.get_node("WorldEnvironment") as WorldEnvironment).environment
	var sun := _world.get_node("Sun") as DirectionalLight3D
	var spots := {"inicio": Vector3(0, 0, 6), "campo": Vector3(-30, 0, -40), "vila": _village_spot()}
	var orig_ca: CameraAttributes = null
	for place in spots:
		var at: Vector3 = spots[place]
		at.y = _ground(at) + 0.1
		_player.global_position = at
		(_player as CharacterBody3D).velocity = Vector3.ZERO
		_player.process_mode = Node.PROCESS_MODE_DISABLED
		for cfg in cfgs:
			sun.shadow_enabled = cfg != "sem_sombra"
			env.fog_enabled = cfg != "sem_nevoa"
			var we := _world.get_node("WorldEnvironment") as WorldEnvironment
			if orig_ca == null:
				orig_ca = we.camera_attributes
			we.camera_attributes = null if cfg == "sem_adaptacao" else orig_ca
			if cfg.begins_with("exp_"):
				env.tonemap_exposure = float(cfg.split("_")[1])
			if cfg.begins_with("ae"):   # ae_<escala>_<sens mín>_<sens máx>_<velocidade>
				var p := cfg.split("_")
				var ca := CameraAttributesPractical.new()
				ca.auto_exposure_enabled = true
				ca.auto_exposure_scale = float(p[1])
				ca.auto_exposure_min_sensitivity = float(p[2])
				ca.auto_exposure_max_sensitivity = float(p[3])
				ca.auto_exposure_speed = float(p[4]) if p.size() > 4 else 4.0
				we.camera_attributes = ca
			var res := []
			var body_vals: Array[float] = []
			for pitch in [10.0, -5.0, -14.0, -25.0, -40.0, -55.0, -65.0]:
				_rig.set("_pitch_deg", pitch)
				_rig.set("_yaw_deg", 35.0)
				for k in (40 if cfg.begins_with("ae") else 10):
					await get_tree().process_frame
				var cam := get_viewport().get_camera_3d()
				var img := get_viewport().get_texture().get_image()
				var chest := cam.unproject_position(_player.global_position + Vector3.UP * 1.25)
				var front := _player.global_position + (-cam.global_basis.z * Vector3(1, 0, 1)).normalized() * 1.6
				front.y = _ground(front)
				var gp := cam.unproject_position(front)
				if OS.get_environment("PROBE_SAVE") != "" and pitch in [-14.0, -55.0]:
					img.save_png("/tmp/probe_%s_%s_%d.png" % [place, cfg, int(-pitch)])
				var body := _avg(img, chest, 5)
				body_vals.append(body)
				res.append("p%d: pers=%.3f chao=%.3f tela=%.3f" % [pitch, body, _avg(img, gp, 10),
					_avg(img, Vector2(img.get_width() * 0.5, img.get_height() * 0.5), 260)])
			print("LIGHT ", place, " ", cfg, " | ", " | ".join(res))
			var lo: float = body_vals.min()
			var hi: float = body_vals.max()
			print("LIGHTVAR ", place, " ", cfg, " personagem=%.1f%%" % ((hi - lo) / maxf(hi, 0.001) * 100.0))
		sun.shadow_enabled = true
		env.fog_enabled = true
	get_tree().quit()


func _village_spot() -> Vector3:
	for n in get_tree().get_nodes_in_group("settlement"):
		if n is Node3D:
			return (n as Node3D).global_position + Vector3(4, 0, 4)
	return Vector3(40, 0, 40)


func _avg(img: Image, p: Vector2, r := 6) -> float:
	var s := 0.0
	var n := 0
	for y in range(int(p.y) - r, int(p.y) + r, maxi(1, r / 8)):
		for x in range(int(p.x) - r, int(p.x) + r, maxi(1, r / 8)):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				s += img.get_pixel(x, y).get_luminance()
				n += 1
	return s / maxf(n, 1)


func _ground(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400, p.z), Vector3(p.x, -100, p.z), 1)
	var hit := _world.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit.position as Vector3).y if not hit.is_empty() else 0.0
