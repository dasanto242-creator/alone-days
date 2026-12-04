extends Node
## Fotos do PROTAGONISTA no jogo (mesmos materiais, sombras e luz do celular):
##   rosto de frente e de lado no sol, expressões (neutro, sorriso, dor, esforço, frio, piscando),
##   corpo inteiro de frente/costas, andando, correndo, pulando, golpe de espada, esquiva,
##   e à noite/dentro da taverna (luz de fogo).
## Uso: godot ... res://tools/hero_shots.tscn -- <qualidade>
## Saída: build/screenshots/hero_<cena>.png

var _world: Node
var _player: PlayerController
var _cam: Camera3D
var _anim: SurvivorAnimator


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	GameSettings.set_quality(int(args[0]) if args.size() > 0 else 1)
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Player") as PlayerController
	_anim = _player.animator()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	await get_tree().create_timer(0.6).timeout
	for c in get_tree().get_nodes_in_group("bandit_camps"):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	(_world.get_node("EventDirector") as Node).set("enabled", false)
	_cam = Camera3D.new()
	_cam.far = 600.0
	_cam.fov = 40.0
	add_child(_cam)
	var wt := WorldTime.instance
	wt.frozen = true
	wt.hour = 10.5
	wt.set_weather(WorldTime.W.CLEAR, true)
	_player.global_position = Vector3(6.0, 0.1, 10.0)
	# roupa completa: gibão (com cinto, bolsa e braçadeiras) e mochila
	for id in [&"jacket", &"backpack"]:
		_player.inventory.add_item(id)
		_player.inventory.equip(_player.inventory.index_of(id))
	_anim.show_equipment(_player.inventory)
	await get_tree().create_timer(2.0).timeout
	var face := _anim.face
	print("HERO face=%s hair=%s gear=%s" % [face != null and face.has_face(), _anim.find_child("HairCards", true, false) != null,
		_anim.find_child("Gear", true, false) != null])
	# rosto: neutro e expressões
	for e in ["neutro", "smile", "pain", "effort", "cold", "frown", "blink"]:
		if face:
			for n in FaceExpressions.NAMES:
				face.set_base(n, 0.0)
			if e != "neutro":
				face.set_base(StringName(e), 1.0)
			face.set("_blink_t", 99.0)
		await _close(e, 0.0)
	if face:
		for n in FaceExpressions.NAMES:
			face.set_base(n, 0.0)
	await _close("lado", 60.0)
	await _shot_body("frente", 0.0, 3.2, 1.0)
	await _shot_body("costas", 180.0, 3.2, 1.0)
	await _shot_body("cinto", 25.0, 1.1, 0.95)
	await _shot_body("botas", 30.0, 1.0, 0.25)
	# em movimento (câmera de lado acompanhando)
	await _moving("andando", 1.4)
	await _moving("correndo", 5.0)
	# golpe de espada e esquiva
	_anim.play_combat(&"sw_atk1")
	await get_tree().create_timer(0.35).timeout
	_frame_side(3.0, 1.0)
	await get_tree().create_timer(0.05).timeout
	_save("golpe")
	_anim.play_combat(&"dodge_roll")
	await get_tree().create_timer(0.35).timeout
	_frame_side(3.0, 0.7)
	await get_tree().create_timer(0.05).timeout
	_save("esquiva")
	_player.velocity = Vector3.UP * 5.0
	await get_tree().create_timer(0.3).timeout
	_frame_side(3.2, 1.2)
	_save("pulo")
	# noite, perto de fogo (taverna de Valdoria)
	var v := _world.find_child("Valdoria", true, false) as Node3D
	var svc := v.find_child("TavernService", true, false) as Node3D
	wt.hour = 21.5
	_player.global_position = svc.global_transform * Vector3(2.5, 0.3, 2.5)
	await get_tree().create_timer(3.0).timeout
	await _close("noite_taverna", 30.0)
	await _shot_body("noite_corpo", 20.0, 2.6, 1.0)
	get_tree().quit()


func _head() -> Vector3:
	var sk := _anim.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head"))).origin


func _close(name: String, side_deg: float) -> void:
	await get_tree().create_timer(0.6).timeout
	var fwd := -_anim.global_basis.z
	var h := _head() + Vector3.UP * 0.04
	var dir := fwd.rotated(Vector3.UP, deg_to_rad(side_deg))
	_cam.global_position = h + dir * 0.75 + Vector3.UP * 0.03
	_cam.look_at(h)
	_cam.current = true
	await get_tree().create_timer(0.3).timeout
	_save("rosto_" + name)


func _shot_body(name: String, side_deg: float, dist: float, height: float) -> void:
	var fwd := -_anim.global_basis.z
	var c := _player.global_position + Vector3.UP * height
	_cam.global_position = c + fwd.rotated(Vector3.UP, deg_to_rad(side_deg)) * dist + Vector3.UP * 0.2
	_cam.look_at(c)
	_cam.current = true
	await get_tree().create_timer(0.5).timeout
	_save(name)


func _frame_side(dist: float, height: float) -> void:
	var right := _anim.global_basis.x
	var c := _player.global_position + Vector3.UP * height
	_cam.global_position = c + right * dist + Vector3.UP * 0.25
	_cam.look_at(c)
	_cam.current = true


func _moving(name: String, speed: float) -> void:
	if speed > 3.0:
		Input.action_press("sprint")
		await get_tree().process_frame
		Input.action_release("sprint")
	Input.action_press("move_forward", 1.0 if speed > 3.0 else 0.45)
	var t := 0.0
	while t < 1.8:
		_frame_side(3.2, 1.0)
		await get_tree().process_frame
		t += get_process_delta_time()
	_save(name)
	Input.action_release("move_forward")
	await get_tree().create_timer(0.8).timeout


func _save(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://build/screenshots/hero_%s.png" % name)
	print("HERO shot ", name)
