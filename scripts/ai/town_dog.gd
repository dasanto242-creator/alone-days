class_name TownDog
extends CharacterBody3D
## Cachorro da vila: anda pelas ruas, fareja o chão, deita/descansa na sombra ou perto de uma
## porta, segue o jogador um pedaço quando ele chega perto (abanando, de olho nele), late para
## quem passa correndo e à noite late para o escuro de vez em quando. Usa o mesmo esqueleto e
## animações do lobo/cavalo (passo, trote, parado, farejar), menor e com pelagem de cachorro.

const MODEL := "res://assets/models/wolf/wolf.glb"
const COATS := [Color(0.55, 0.38, 0.22), Color(0.82, 0.72, 0.55), Color(0.2, 0.17, 0.15), Color(0.66, 0.6, 0.55)]

var home := Vector3.ZERO
var coat := 0
var _visual: Node3D
var _anim: AnimationPlayer
var _target := Vector3.ZERO
var _state := "wander"
var _t := 0.0
var _player: Node3D
var _bark_cd := 6.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	add_to_group("town_animals")
	collision_layer = 0
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var sh := CapsuleShape3D.new()
	sh.radius = 0.22
	sh.height = 0.7
	cs.shape = sh
	cs.position.y = 0.35
	add_child(cs)
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	var m := (Preloader.get_res(MODEL) as PackedScene).instantiate() as Node3D
	m.scale = Vector3.ONE * 0.62
	_visual.add_child(m)
	_anim = m.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var base := mi.get_active_material(i) as StandardMaterial3D
			if base and not String(mi.name).contains("Eye"):
				var mat := base.duplicate() as StandardMaterial3D
				mat.albedo_color = COATS[coat % COATS.size()] * (1.6 if String(mi.name).contains("Body") else 1.2)
				mi.set_surface_override_material(i, mat)
	_target = home
	_t = randf_range(1.0, 4.0)


func _play(n: String, speed := 1.0) -> void:
	if _anim == null:
		return
	for a in _anim.get_animation_list():
		if String(a).ends_with(n):
			if _anim.current_animation != a:
				_anim.play(a, 0.3)
				_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
			_anim.speed_scale = speed
			return


func _physics_process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	var to_p := _player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	if dist > 90.0:
		visible = false
		return
	visible = true
	_t -= delta
	_bark_cd -= delta
	var night := WorldTime.instance != null and WorldTime.instance.is_night()
	# alguém passa correndo perto: late
	var pv: Vector3 = _player.get("velocity") if "velocity" in _player else Vector3.ZERO
	if dist < 7.0 and Vector2(pv.x, pv.z).length() > 4.0 and _bark_cd <= 0.0:
		_bark()
	if night and _bark_cd <= 0.0 and randf() < 0.002:
		_bark()
	var desired := Vector3.ZERO
	var speed := 1.0
	match _state:
		"wander":
			var tt := _target - global_position
			tt.y = 0.0
			if tt.length() < 0.6 or _t <= 0.0:
				_pick()
			else:
				desired = tt.normalized()
			if dist < 4.0 and randf() < 0.01:
				_state = "follow"
				_t = randf_range(6.0, 14.0)
		"sniff":
			if _t <= 0.0:
				_pick()
		"rest":
			if _t <= 0.0 or dist < 1.5:
				_pick()
		"follow":
			# vai atrás do jogador, mas fica a um metro e meio dele
			if dist > 2.0:
				desired = to_p.normalized()
				speed = 2.6 if dist > 5.0 else 1.3
			elif dist > 0.1:
				_face(to_p, delta, 4.0)
			if _t <= 0.0 or global_position.distance_to(home) > 40.0:
				_state = "wander"
				_target = home
	var hv := Vector3(velocity.x, 0, velocity.z).lerp(desired * speed, 1.0 - exp(-6.0 * delta))
	velocity.x = hv.x
	velocity.z = hv.z
	velocity.y = -0.5 if is_on_floor() else velocity.y - _gravity * delta
	move_and_slide()
	if desired != Vector3.ZERO:
		_face(desired, delta, 6.0)
	# passada do modelo (lobo de tamanho real, 0,62×): as pernas acompanham o chão, sem deslizar
	var spd := Vector2(velocity.x, velocity.z).length()
	var k := 0.46 * 0.62
	if spd > 2.0:
		_play("gallop", spd / (12.0 * k))
	elif spd > 0.9:
		_play("trot", spd / (3.6 * k))
	elif spd > 0.12:
		_play("walk", spd / (1.7 * k))
	elif _state == "sniff":
		_play("graze", 1.0)
	else:
		_play("idle", 0.8 if _state == "rest" else 1.0)


func _face(dir: Vector3, delta: float, rate: float) -> void:
	# o modelo olha para -Z (como cervo/lobo/javali): antes andava de costas
	_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-rate * delta))


func _pick() -> void:
	var r := randf()
	if r < 0.45:
		_state = "wander"
		_target = home + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(3.0, 16.0)
		_t = randf_range(6.0, 12.0)
	elif r < 0.75:
		_state = "sniff"
		_t = randf_range(3.0, 7.0)
	else:
		_state = "rest"
		_t = randf_range(10.0, 25.0)


func _bark() -> void:
	_bark_cd = randf_range(8.0, 20.0)
	Sfx.play_3d(&"dog_bark", global_position + Vector3.UP * 0.5, -4.0)
