extends Node3D
## Confere as interações de verdade (mesmo código do jogo) numa salinha de teste:
##   sentar (puxar cadeira, passo, sentar, chegar para a frente), beber do copo servido, comer,
##   levantar; deitar na cama e levantar; garçom com bandeja.
## Salva build/screenshots/life_<cena>_<n>.png. Uso: godot ... res://tools/life_shots.tscn

var _cam: Camera3D
var _player: PlayerController
var _n := 0


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.6, 0.66)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.78)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	_box(Vector3(30, 1, 30), Vector3(0, -0.5, 0), Color(0.5, 0.45, 0.4), true)
	# mesa (tampo 0.78) à frente da cadeira
	var seat := Seat.new()
	seat.name = "Seat"
	seat.transform = Transform3D(Basis(), Vector3(0, 0, 0.75))
	add_child(seat)
	seat.table_center = Vector3(0, 0, -0.75)
	_box(Vector3(0.9, 0.06, 0.9), Vector3(0, 0.75, 0), Color(0.45, 0.3, 0.18), true)
	_box(Vector3(0.1, 0.72, 0.1), Vector3(0, 0.36, 0), Color(0.3, 0.2, 0.1), true)
	var bed := Bed.new()
	bed.name = "Bed"
	bed.transform = Transform3D(Basis(), Vector3(4.0, 0, 0))
	add_child(bed)
	var bcs := CollisionShape3D.new()
	var bb := BoxShape3D.new()
	bb.size = Vector3(2.0, 0.5, 1.0)
	bcs.shape = bb
	bcs.position.y = 0.25
	bed.add_child(bcs)
	_box(Vector3(2.0, 0.42, 1.0), Vector3(4.0, 0.21, 0), Color(0.4, 0.27, 0.16), false)
	_box(Vector3(1.9, 0.1, 0.92), Vector3(4.0, 0.46, 0), Color(0.85, 0.82, 0.72), false)
	_box(Vector3(0.4, 0.08, 0.6), Vector3(3.2, 0.54, 0), Color(0.95, 0.93, 0.88), false)
	_player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
	_player.global_position = Vector3(-1.2, 0.05, 2.2)
	_player.set("fall_damage_height", 10000.0)
	_cam = Camera3D.new()
	_cam.fov = 45.0
	add_child(_cam)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	await get_tree().create_timer(0.5).timeout
	# ---- sentar
	_player.sit_at(seat)
	var t0 := Time.get_ticks_msec()
	var last := ""
	while _player._rest_stage.begins_with("approach") and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
		if Engine.get_process_frames() % 20 == 0:
			print("dbg ", _player._rest_stage, " ", _player.global_position, " tgt ", _player._rest_target.origin, " to ", _player._rest_timeout)
	print("chegou na cadeira: ", _player._rest_stage, " ", _player.global_position)
	for t in [0.0, 0.5, 0.75, 1.1, 1.45, 1.75, 2.1, 2.6]:
		await _shot_at("sit", t, seat.global_position + Vector3(0.0, 0.0, -0.4))
	# servido: caneca e tigela na mesa
	var mug := Props.make("mug_ale")
	add_child(mug)
	mug.global_position = Vector3(0.6, 0.8, -0.3)
	seat.serve(mug, &"ale", 3)
	var bowl := Props.make("bowl_stew")
	add_child(bowl)
	bowl.global_position = Vector3(0.6, 0.8, -0.3)
	seat.serve(bowl, &"stew", 3)
	await get_tree().create_timer(0.6).timeout
	_player._rest_drink()
	for t in [0.0, 0.6, 1.0, 1.4, 1.8, 2.4]:
		await _shot_at("drink", t, seat.global_position + Vector3(0.0, 0.0, -0.4))
	await get_tree().create_timer(0.6).timeout
	_player._rest_eat()
	for t in [0.0, 0.4, 0.8, 1.2, 2.0, 2.9]:
		await _shot_at("eat", t, seat.global_position + Vector3(0.0, 0.0, -0.4))
	await get_tree().create_timer(0.8).timeout
	_player._stand()
	for t in [0.0, 0.5, 0.9, 1.3, 1.7, 2.2]:
		await _shot_at("stand", t, seat.global_position + Vector3(0.0, 0.0, -0.4))
	while _player._rest_stage != "":
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	# ---- cama
	print("antes da cama: stage='", _player._rest_stage, "' busy=", _player._busy, " pos=", _player.global_position, " anchor=", bed.anchor_transform().origin)
	_player.lie_in_bed(bed)
	print("depois: ", _player._rest_stage)
	t0 = Time.get_ticks_msec()
	while _player._rest_stage.begins_with("approach") and Time.get_ticks_msec() - t0 < 9000:
		await get_tree().process_frame
	print("chegou na cama: ", _player._rest_stage)
	for t in [0.0, 0.6, 1.0, 1.5, 2.0, 2.6, 3.2]:
		await _shot_at("bed", t, bed.global_position)
	_player._stand()
	for t in [0.0, 0.6, 1.2, 1.8, 2.6]:
		await _shot_at("getup", t, bed.global_position)
	print("SHOTS ", _n)
	get_tree().quit()


var _since := 0.0


func _shot_at(tag: String, t: float, focus: Vector3) -> void:
	# t = segundos desde o começo da animação atual (aproximado: espera até lá)
	if t == 0.0:
		_since = Time.get_ticks_msec() / 1000.0
	while Time.get_ticks_msec() / 1000.0 - _since < t:
		await get_tree().process_frame
	for view in ["side", "front"]:
		var off := Vector3(2.6, 1.2, 0.2) if view == "side" else Vector3(0.4, 1.3, -2.6)
		if tag in ["bed", "getup"]:
			off = Vector3(0.3, 1.4, -2.8) if view == "side" else Vector3(-2.8, 1.6, 0.4)
		_cam.global_position = focus + off
		_cam.look_at(focus + Vector3.UP * 0.75)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://build/screenshots/life_%s_%s_%d.png" % [tag, view, int(t * 10)])
	_n += 1


func _box(size: Vector3, at: Vector3, c: Color, collide: bool) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	mi.material_override = m
	mi.position = at
	add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		sb.position = at
		add_child(sb)
