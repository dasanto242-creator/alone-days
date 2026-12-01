class_name Animal
extends CharacterBody3D
## Bicho do mato (cervo ou lobo), com o mesmo esqueleto/animações do cavalo (idle, graze,
## walk, trot, canter, gallop, rear) em outra escala.
## Cervo: pasta em grupo, levanta a cabeça quando ouve algo e foge a galope do jogador (mais
## longe se ele estiver correndo, mais perto se agachado) e dos lobos.
## Lobo: anda em matilha; caça cervos (persegue, derruba e fica comendo); ataca o jogador
## de noite ou quando chega perto demais; foge ferido. Uiva de noite.
## Morto: "Esfolar" dá carne e pele. Longe do jogador dorme.

enum S { IDLE, GRAZE, WANDER, ALERT, FLEE, HUNT, ATTACK, EAT, DEAD }

@export_enum("deer", "wolf") var species := "deer"
@export var max_health := 60.0
@export var damage := 11.0
@export var rare := false          # lobo branco (maior, mais forte)

var health := 60.0
var state := S.IDLE
var herd: Array = []               # outros do grupo
var home := Vector3.ZERO
var duel: Node3D                   # guarda lutando com ele
var _t := 0.0
var _target := Vector3.ZERO
var _prey: Animal
var _threat: Node3D
var _player: PlayerController
var _anim: AnimationPlayer
var _visual: Node3D
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _think := 0.0
var _bite_t := 0.0
var _speed := 0.0
var _asleep := false
var _skinned := false
var _howl_t := 0.0


func _ready() -> void:
	add_to_group("animals")
	add_to_group("wolves" if species == "wolf" else "deer")
	add_to_group("enemies")
	collision_layer = 16
	collision_mask = 1
	health = max_health
	home = global_position
	_visual = $Visual
	_anim = _visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for g in _visual.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if species == "wolf" \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_set_state(S.GRAZE if species == "deer" else S.WANDER)
	_howl_t = randf_range(10.0, 60.0)
	if rare:
		_tint_white()


func _tint_white() -> void:
	for mi in _visual.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var base := m.get_active_material(i) as StandardMaterial3D
			if base:
				var mat := base.duplicate() as StandardMaterial3D
				mat.albedo_color = Color(2.2, 2.2, 2.3)
				m.set_surface_override_material(i, mat)


func is_dead() -> bool:
	return state == S.DEAD


func _play(anim: String, speed := 1.0) -> void:
	if _anim == null:
		return
	var name := anim
	if not _anim.has_animation(name):
		for a in _anim.get_animation_list():
			if String(a).ends_with(anim):
				name = a
				break
	if _anim.current_animation != name:
		_anim.play(name, 0.25)
	_anim.speed_scale = speed


func _set_state(s: S) -> void:
	state = s
	_t = 0.0


func _physics_process(delta: float) -> void:
	Prof.begin(&"animal")
	_physics_process_impl(delta)
	Prof.end(&"animal")


func _physics_process_impl(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as PlayerController
		if _player == null:
			return
	if state == S.DEAD:
		if not is_on_floor():
			velocity = Vector3(0, velocity.y - _gravity * delta, 0)
			move_and_slide()
		return
	var to_p := _player.global_position - global_position
	var dist := Vector2(to_p.x, to_p.z).length()
	var asleep := dist > 95.0 and state != S.HUNT
	if asleep != _asleep:
		_asleep = asleep
		if _anim:
			_anim.active = not asleep
		_visual.visible = not asleep or dist < 160.0
	if asleep:
		return
	_t += delta
	_think -= delta
	if _think <= 0.0:
		_think = 0.3
		if species == "deer":
			_deer_think(dist)
		else:
			_wolf_think(dist, delta)
	var desired := Vector3.ZERO
	var spd := 0.0
	match state:
		S.IDLE:
			_play("idle")
			if _t > randf_range(3.0, 7.0):
				_set_state(S.GRAZE if species == "deer" else S.WANDER)
		S.GRAZE:
			_play("graze")
			if _t > randf_range(6.0, 14.0):
				_target = home + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(3.0, 14.0)
				_set_state(S.WANDER)
		S.WANDER:
			var tt := _target - global_position
			tt.y = 0.0
			if tt.length() < 1.0 or _t > 14.0:
				if species == "wolf":
					_target = home + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(5.0, 25.0)
					_t = 0.0
				else:
					_set_state(S.GRAZE if randf() < 0.7 else S.IDLE)
			else:
				desired = tt.normalized()
				spd = 1.2 if species == "deer" else 2.0
		S.ALERT:
			_play("idle", 1.4)
			if _threat:
				_face(_threat.global_position - global_position, delta, 6.0)
			if _t > 1.0:
				_set_state(S.FLEE)
		S.FLEE:
			var away := global_position - (_threat.global_position if is_instance_valid(_threat) else global_position - Vector3.FORWARD)
			away.y = 0.0
			desired = (away.normalized() + _herd_pull() * 0.3).normalized()
			spd = 9.5 if species == "deer" else 8.0
			if _t > (9.0 if species == "deer" else 6.0):
				home = global_position
				_set_state(S.IDLE)
		S.HUNT:
			if not is_instance_valid(_prey) or (_prey.is_dead() and _prey.global_position.distance_to(global_position) < 2.0):
				_set_state(S.EAT if is_instance_valid(_prey) else S.WANDER)
			else:
				var tt := _prey.global_position - global_position
				tt.y = 0.0
				desired = tt.normalized()
				spd = 9.0
				if tt.length() < 1.8 and not _prey.is_dead():
					_prey.die("wolf")
		S.EAT:
			_play("graze", 1.6)
			if _t > 25.0:
				_set_state(S.WANDER)
		S.ATTACK:
			var foe: Node3D = duel if is_instance_valid(duel) else _player
			var tt := foe.global_position - global_position
			tt.y = 0.0
			var d := tt.length()
			_bite_t -= delta
			if d > 1.7:
				desired = tt.normalized()
				spd = 8.0 if d > 5.0 else 3.5
			else:
				_face(tt, delta, 8.0)
				if _bite_t <= 0.0:
					_bite_t = randf_range(1.1, 1.6)
					_play("rear", 2.2)
					get_tree().create_timer(0.3, false).timeout.connect(_bite.bind(foe))
			if foe == _player and (_player.stats.is_dead or dist > 40.0):
				_set_state(S.WANDER)
	# movimento e animação de andadura
	_speed = lerpf(_speed, spd, 1.0 - exp(-5.0 * delta))
	var hv := desired * _speed
	velocity.x = hv.x
	velocity.z = hv.z
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = -0.5
	move_and_slide()
	if desired != Vector3.ZERO:
		_face(desired, delta, 5.0)
		var k := 0.62 if species == "deer" else 0.46
		if _speed > 6.0:
			_play("gallop", _speed / (12.0 * k))
		elif _speed > 2.6:
			_play("trot", _speed / (3.6 * k))
		elif _speed > 0.2:
			_play("walk", _speed / (1.7 * k))
	elif state in [S.WANDER, S.FLEE, S.HUNT] and _anim and _anim.current_animation.ends_with("walk"):
		_play("idle")


func _face(dir: Vector3, delta: float, rate: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-rate * delta))


func _herd_pull() -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for o in herd:
		if is_instance_valid(o) and o != self and not (o as Animal).is_dead():
			c += (o as Node3D).global_position
			n += 1
	if n == 0:
		return Vector3.ZERO
	var v := c / n - global_position
	v.y = 0.0
	return v.normalized()


func _deer_think(dist: float) -> void:
	if state in [S.FLEE]:
		return
	var hear := 24.0
	if _player.is_sprinting or _player.horse != null:
		hear = 38.0
	if _player.is_crouching:
		hear = 11.0
	if dist < hear:
		_alarm(_player)
		return
	for w in get_tree().get_nodes_in_group("wolves"):
		if not w.is_dead() and (w as Node3D).global_position.distance_to(global_position) < 30.0:
			_alarm(w)
			return


## Assusta: avisa o grupo (todos fogem juntos) e dá o "latido" de alarme.
func _alarm(threat: Node3D) -> void:
	if state in [S.ALERT, S.FLEE, S.DEAD]:
		return
	_threat = threat
	_set_state(S.ALERT if threat == _player and _player.is_crouching else S.FLEE)
	if randf() < 0.5:
		Sfx.play_3d(&"deer_call", global_position + Vector3.UP, -4.0)
	for o in herd:
		if is_instance_valid(o) and o != self:
			(o as Animal)._threat = threat
			if (o as Animal).state not in [S.FLEE, S.DEAD]:
				(o as Animal)._set_state(S.FLEE)


func _wolf_think(dist: float, _delta: float) -> void:
	var night := WorldTime.instance != null and WorldTime.instance.is_night()
	var aggro := 20.0 if night else 9.0
	if rare:
		aggro = 30.0
	# caçando cervo mas o jogador chegou perto demais: larga a presa e vem nele
	if state in [S.HUNT, S.EAT] and dist < aggro * 0.6 and not _player.stats.is_dead and not is_instance_valid(duel):
		_engage()
		return
	if state in [S.FLEE, S.EAT, S.ATTACK, S.HUNT]:
		if state == S.ATTACK and health < max_health * 0.3 and not rare:
			_threat = _player
			_set_state(S.FLEE)
		return
	if dist < aggro and not _player.stats.is_dead:
		_engage()
		return
	if is_instance_valid(duel):
		_set_state(S.ATTACK)
		return
	# caça: cervo por perto
	var best: Animal = null
	var bd := 70.0
	for d in get_tree().get_nodes_in_group("deer"):
		var a := d as Animal
		if a.is_dead():
			continue
		var dd := a.global_position.distance_to(global_position)
		if dd < bd:
			bd = dd
			best = a
	if best:
		_prey = best
		_set_state(S.HUNT)
		for o in herd:
			if is_instance_valid(o) and o != self and (o as Animal).state in [S.WANDER, S.IDLE]:
				(o as Animal)._prey = best
				(o as Animal)._set_state(S.HUNT)
	elif night:
		_howl_t -= 0.3
		if _howl_t <= 0.0:
			_howl_t = randf_range(40.0, 90.0)
			Sfx.play_3d(&"wolf_howl", global_position + Vector3.UP, 4.0)


func _engage() -> void:
	if state == S.ATTACK:
		return
	_set_state(S.ATTACK)
	Sfx.play_3d(&"wolf_growl", global_position + Vector3.UP * 0.6, 0.0)
	for o in herd:
		if is_instance_valid(o) and o != self and (o as Animal).state not in [S.ATTACK, S.DEAD, S.FLEE]:
			(o as Animal)._set_state(S.ATTACK)


func _bite(foe: Node3D) -> void:
	if state == S.DEAD or not is_instance_valid(foe):
		return
	if foe.global_position.distance_to(global_position) > 2.4:
		return
	var dmg := damage * (1.8 if rare else 1.0)
	if foe == _player:
		var result := _player.receive_attack(self, dmg, false)
		if result == "hit":
			BloodEffect.spawn(get_parent(), _player.global_position + Vector3.UP * 0.9, -global_basis.z)
	elif foe.has_method("duel_hit"):
		foe.duel_hit(dmg, self)


# ---------------------------------------------------------------- dano, morte, esfolar

func receive_attack(attacker: Node3D, amount: float, _heavy: bool, point: Vector3) -> String:
	apply_damage(amount, attacker, point)
	return "hit"


func apply_damage(amount: float, source: Node, point: Vector3) -> void:
	if state == S.DEAD:
		return
	health -= amount
	BloodEffect.spawn(get_parent(), point, Vector3.UP)
	if health <= 0.0:
		die("player" if source == _player else "other")
		return
	if species == "deer":
		_threat = source as Node3D if source is Node3D else _player
		_set_state(S.FLEE)
		for o in herd:
			if is_instance_valid(o) and o != self:
				(o as Animal)._threat = _threat
				(o as Animal)._set_state(S.FLEE)
	else:
		if source is Node3D and source != _player and source.has_method("duel_hit"):
			duel = source
		_engage()


func die(_by: String) -> void:
	if state == S.DEAD:
		return
	_set_state(S.DEAD)
	remove_from_group("enemies")
	remove_from_group("deer")
	remove_from_group("wolves")
	collision_layer = 4    # vira interativo (esfolar)
	velocity = Vector3.ZERO
	if _anim:
		_play("idle", 0.0)
	# deita de lado
	var tw := create_tween()
	tw.tween_property(_visual, "rotation:z", deg_to_rad(88.0), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_visual, "position:y", 0.12, 0.5)
	get_tree().create_timer(240.0, false).timeout.connect(queue_free)


func get_interaction_prompt() -> String:
	return "Esfolar" if state == S.DEAD and not _skinned else ""


func get_interaction_name() -> String:
	if state != S.DEAD:
		return ""
	return "Lobo branco" if rare else ("Cervo" if species == "deer" else "Lobo")


func interact(actor: Node) -> void:
	if state != S.DEAD or _skinned:
		return
	_skinned = true
	var inv: Inventory = actor.get("inventory")
	if inv == null:
		return
	if species == "deer":
		inv.add_item(&"venison", 2, 100.0)
		inv.add_item(&"deer_hide", 1, 100.0)
		Events.notify.emit("Pegou: Carne de caça x2, Pele de cervo")
	else:
		inv.add_item(&"wolf_pelt", 2 if rare else 1, 100.0)
		if rare:
			inv.add_item(&"coin", 40, 100.0)
		Events.notify.emit("Pegou: Pele de lobo" + (" x2 (lobo branco!)" if rare else ""))
	Sfx.play_3d(&"bag", global_position, -4.0)
	collision_layer = 0
	var tw := create_tween()
	tw.tween_interval(1.5)
	tw.tween_property(_visual, "scale", Vector3.ONE * 0.01, 0.6)
	tw.tween_callback(queue_free)
