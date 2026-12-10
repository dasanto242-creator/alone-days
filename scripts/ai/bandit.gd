class_name Bandit
extends CharacterBody3D
## Bandido com espada e escudo. Luta em duelo, como um espadachim de verdade:
##
## - Fica no acampamento (parado, andando em volta da fogueira) até ver ou ouvir o jogador.
## - Alerta: grita, saca a espada e se aproxima com o escudo na frente.
## - Rodeia o jogador a uma distância segura, esperando a abertura; às vezes finta.
## - Ataca em sequências de 1 a 3 golpes; o golpe forte tem um brilho de aviso (dá para
##   esquivar, mas não para defender sem perder o equilíbrio).
## - Defende com o escudo (às vezes apara), recua com um passo atrás, cambaleia quando o
##   jogador apara o golpe dele (janela para o contra-ataque).
## - Só dois atacam ao mesmo tempo: os outros rodeiam esperando a vez.
## - Coragem e medo (v0.9, Morale): cada um tem temperamento; ferido fica cauteloso, sozinho e
##   apanhando foge ou se rende, ver os outros caírem dá medo, chama ajuda, alcançado sem saída
##   luta com desespero. Aproveita aberturas (jogador ocupado, aliado apanhando) para atacar.

enum State { IDLE, PATROL, ALERT, APPROACH, CIRCLE, ATTACK, RECOVER, BACKSTEP, STAGGER, HIT, DEAD, FLEE, SURRENDER }
const STATE_NAMES := ["Idle", "Patrol", "Alert", "Approach", "Circle", "Attack", "Recover", "Backstep",
	"Stagger", "Hit", "Dead", "Flee", "Surrender"]

@export var max_health := 100.0
@export var walk_speed := 1.3
@export var run_speed := 3.4
@export var sight_range := 24.0
@export_range(10.0, 180.0) var sight_half_angle := 70.0
@export var damage := 15.0
## 0..1: quanto defende/apara e quão rápido reage.
@export_range(0.0, 1.0) var skill := 0.5
@export var patrol_radius := 5.0
## Resistência da postura (1 = bandido; pedra e chefes aguentam mais golpes até quebrar).
@export var poise := 1.0

var health := 100.0
var guard := 100.0
var state: State = State.IDLE
var awareness := 0.0

static var _attackers := {}

var _player: PlayerController
## Luta com guarda/escolta/viajante (eventos do mundo): enquanto não está atrás do jogador.
var duel: Node3D
var _duel_t := 0.0
var _anim: SurvivorAnimator
var _visual: Node3D
var _inv := Inventory.new()
var _home := Vector3.ZERO
var _target := Vector3.ZERO
var _state_time := 0.0
var _think := 0.0
var _move: StringName = &""
var _length := 0.0
var _hit_done := false
var _combo_left := 0
var _circle_dir := 1.0
var _circle_time := 0.0
var _blocking := false
var _block_time := 0.0
var _last_seen := 0.0
var _push := Vector3.ZERO
var _lunge := 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _reacted_to := &""
var _drawn := false
var _speed := 0.0
var morale: Morale
var _flee_far := 0.0
var _left_alone := 0.0
var _taunted := false

const MOVES := MeleeCombat.MOVES
const COMBOS := [[&"sw_atk1"], [&"sw_atk1", &"sw_atk2"], [&"sw_atk2", &"sw_atk3"],
	[&"sw_atk1", &"sw_atk2", &"sw_atk3"], [&"sw_heavy"], [&"sw_atk3", &"sw_atk4"]]


func _ready() -> void:
	collision_mask |= 256
	add_to_group("enemies")
	add_to_group("bandits")
	health = max_health
	guard = max_guard()
	_home = global_position
	_visual = $Visual
	_anim = _visual as SurvivorAnimator
	for id in [&"jacket", &"sword", &"shield"]:
		_inv.add_item(id)
		_inv.equip(_inv.index_of(id))
	_anim.show_equipment(_inv)
	_circle_dir = 1.0 if randf() < 0.5 else -1.0
	_think = randf() * 0.3
	morale = Morale.new(self)
	Events.noise_emitted.connect(_on_noise)
	_visual.rotation.y = randf() * TAU


func is_dead() -> bool:
	return state == State.DEAD


func state_name() -> String:
	return STATE_NAMES[state]


func _physics_process(delta: float) -> void:
	Prof.begin(&"bandit")
	_physics_process_impl(delta)
	Prof.end(&"bandit")


func _physics_process_impl(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as PlayerController
		if _player == null:
			return
	_state_time += delta
	if state == State.DEAD:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= _gravity * delta
			move_and_slide()
		return
	var to_p := _player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	# longe e sem ter visto: dorme (nem a animação é calculada)
	if dist > 55.0 and awareness < 0.5:
		_anim.set_anim_active(false)
		return
	_anim.set_anim_active(true)
	if duel != null and awareness < 0.5 and _duel_step(delta):
		return
	# postura volta a encher só depois de um tempo sem apanhar
	_posture_t += delta
	if _posture_t > 1.8 and state != State.STAGGER:
		guard = minf(guard + (16.0 if not _blocking else 5.0) * poise * delta, max_guard())
	_think -= delta
	if _think <= 0.0:
		_think = 0.18
		_perceive(dist)
	if morale and awareness >= 1.0 and state not in [State.IDLE, State.PATROL, State.DEAD] \
			and not _player.stats.is_dead:
		if morale.update(delta, _player, dist):
			_on_mode_changed(dist)
	var desired := Vector3.ZERO
	var face := Vector3.ZERO
	var speed := 0.0
	var dir_to := to_p / maxf(dist, 0.001)
	var player_down := _player.stats.is_dead
	match state:
		State.IDLE:
			if _state_time > randf_range(4.0, 9.0):
				_target = _home + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(1.5, patrol_radius)
				_set_state(State.PATROL)
		State.PATROL:
			var tt := _target - global_position
			tt.y = 0.0
			if tt.length() < 0.6 or _state_time > 10.0:
				_set_state(State.IDLE)
			else:
				desired = tt.normalized()
				speed = walk_speed * 0.8
				face = desired
		State.ALERT:
			face = dir_to
			if _state_time > 0.9:
				_set_state(State.APPROACH)
		State.APPROACH:
			face = dir_to
			if player_down:
				_give_up()
			elif dist > 4.2:
				desired = dir_to
				speed = run_speed if dist > 8.0 else walk_speed * 1.4
			else:
				_set_state(State.CIRCLE)
		State.CIRCLE:
			face = dir_to
			if player_down:
				_give_up()
			elif dist > 6.0:
				_set_state(State.APPROACH)
			else:
				# rodeia mantendo ~3 m (cauteloso ~4,5 m); se o jogador avança, recua um pouco
				var mode := morale.mode if morale else Morale.Mode.FIGHT
				var ring := 4.5 if mode == Morale.Mode.CAUTIOUS else (2.4 if mode == Morale.Mode.DESPERATE else 3.0)
				var side := dir_to.cross(Vector3.UP) * _circle_dir
				var keep := clampf((dist - ring) * 0.8, -0.8, 0.8)
				desired = (side * 0.8 + dir_to * keep).normalized()
				speed = walk_speed * (1.1 if mode == Morale.Mode.DESPERATE else 0.75)
				_circle_time -= delta
				if _circle_time <= 0.0:
					_circle_dir = -_circle_dir
					_circle_time = randf_range(1.2, 2.8)
				# escudo alto quando o jogador está perto e virado para ele (desesperado não defende)
				var want_block := dist < (4.8 if mode == Morale.Mode.CAUTIOUS else 3.6) and randf() < 0.9 \
					and skill > 0.2 and mode != Morale.Mode.DESPERATE
				_set_block(want_block)
				var wait := randf_range(0.9, 2.2)
				if mode == Morale.Mode.CAUTIOUS:
					wait = randf_range(2.2, 3.6)
				elif mode == Morale.Mode.DESPERATE:
					wait = 0.35
				var chance := _opening()
				if chance != "":
					wait = 0.15
				if _state_time > wait and (_can_attack() or mode == Morale.Mode.DESPERATE or chance == "aliado"):
					_start_combo(dist)
		State.ATTACK:
			_attack_update(delta, dist, dir_to)
			face = dir_to if _attack_tracking() else Vector3.ZERO
			desired = Vector3.ZERO
		State.RECOVER:
			face = dir_to
			if _state_time > 0.45:
				_set_state(State.CIRCLE)
		State.BACKSTEP:
			face = dir_to
			if _state_time > _length - 0.1:
				_set_state(State.CIRCLE)
		State.STAGGER, State.HIT:
			if _state_time > _length - 0.1:
				_set_state(_after_hit_state())
		State.FLEE:
			var away := -dir_to
			desired = away
			speed = run_speed * 1.05
			face = Vector3.ZERO
			# alcançado e sem conseguir abrir distância: encurralado
			var hv := Vector2(velocity.x, velocity.z).length()
			if dist < 2.6 and _state_time > 1.2 and (hv < 1.2 or _avoid(away) == Vector3.ZERO):
				morale.cornered = true
			# longe e ninguém atrás: se reagrupa no acampamento
			_flee_far = _flee_far + delta if dist > 28.0 else 0.0
			if _flee_far > 4.0:
				_flee_far = 0.0
				morale.mode = Morale.Mode.FIGHT if morale.fear < 0.3 else Morale.Mode.CAUTIOUS
				morale.fear *= 0.5
				morale.cornered = false
				_give_up()
		State.SURRENDER:
			face = dir_to if dist < 8.0 else Vector3.ZERO
			# o jogador foi embora: levanta e some
			_left_alone = _left_alone + delta if dist > 16.0 else 0.0
			if _left_alone > 6.0:
				_get_up_and_go(false)
	_react_to_player(dist, dir_to)
	# movimento
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var target_v := _avoid(desired) * speed
	if state == State.ATTACK:
		target_v = _attack_motion(dir_to)
	elif state in [State.HIT, State.STAGGER, State.BACKSTEP]:
		target_v = _push * maxf(1.0 - _state_time * 2.5, 0.0)
	elif state == State.SURRENDER:
		target_v = Vector3.ZERO
	horizontal = horizontal.lerp(target_v, 1.0 - exp(-10.0 * delta))
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if not is_on_floor():
		velocity.y -= _gravity * delta
	move_and_slide()
	KnockableProp.push_from(self, Vector2(velocity.x, velocity.z).length())
	if face != Vector3.ZERO:
		var yaw := atan2(-face.x, -face.z)
		var rate := 9.0 if state != State.ATTACK else 5.0
		_visual.rotation.y = lerp_angle(_visual.rotation.y, yaw, 1.0 - exp(-rate * delta))
	elif desired != Vector3.ZERO:
		_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-desired.x, -desired.z), 1.0 - exp(-8.0 * delta))
	var gs := Vector2(velocity.x, velocity.z).length()
	var fighting := state in [State.ATTACK, State.HIT, State.STAGGER, State.BACKSTEP]
	var combat_stance := _drawn and state not in [State.IDLE, State.PATROL, State.FLEE, State.SURRENDER]
	_anim.update_pose(0.0 if fighting else gs, run_speed, is_on_floor(), false, delta,
		_local_dir() if combat_stance else Vector2(0, 1), combat_stance and dist < 7.0)


func _local_dir() -> Vector2:
	var v := Vector3(velocity.x, 0.0, velocity.z)
	if v.length_squared() < 0.01:
		return Vector2(0, 1)
	var fwd := -_visual.global_basis.z
	var right := fwd.cross(Vector3.UP)
	return Vector2(v.dot(right), v.dot(fwd)).normalized()


func _facing() -> Vector3:
	return -_visual.global_basis.z


# ---------------------------------------------------------------- percepção

func _perceive(dist: float) -> void:
	if _player.stats.is_dead:
		return
	var sees := false
	if dist < sight_range:
		var to := (_player.global_position - global_position)
		to.y = 0.0
		var ang := rad_to_deg(_facing().angle_to(to.normalized()))
		var close := dist < 3.0
		if close or (ang < sight_half_angle and not (_player.is_crouching and dist > 9.0)):
			var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.6,
				_player.global_position + Vector3.UP * 1.3, 1)
			sees = get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	if sees:
		_last_seen = 0.0
		awareness = minf(awareness + (0.6 if dist < 10.0 else 0.3), 1.0)
		if awareness >= 1.0 and state in [State.IDLE, State.PATROL]:
			_alert()
	else:
		_last_seen += 0.18
		if _last_seen > 20.0 and state in [State.APPROACH, State.CIRCLE]:
			_give_up()


func _on_noise(at: Vector3, radius: float, source: Node) -> void:
	if state == State.DEAD or source != _player:
		return
	if global_position.distance_to(at) < radius and state in [State.IDLE, State.PATROL]:
		awareness = 1.0
		_alert()


static var _shout_ms := 0


func _alert() -> void:
	awareness = 1.0
	_set_state(State.ALERT)
	# fama do jogador: bandidos reconhecem quem anda caçando eles (um grito por bando)
	if Time.get_ticks_msec() > _shout_ms and _player and global_position.distance_to(_player.global_position) < 30.0:
		_shout_ms = Time.get_ticks_msec() + 30000
		var band := Reputation.band_at(global_position)
		var line := ""
		if has_meta("bounty_hunter"):
			line = ["Seu rosto está nos cartazes. Vem comigo, vivo ou morto!", "%d moedas pela sua cabeça. Hoje eu fico rico." % Reputation.total_bounty()].pick_random()
		elif "Caçador de recompensas" in Reputation.titles():
			line = ["É o caçador de recompensas! Não deixem ele levar ninguém!", "O caçador de cabeças... Hoje não!"].pick_random()
			if randf() < 0.35 and not has_meta("boss"):
				set_meta("coward", true)
		elif Reputation.faction(band) <= -50.0:
			line = "É você que anda matando os nossos! O %s não esquece!" % Reputation.FACTIONS.get(band, "bando")
		elif Reputation.total_bounty() >= 100:
			line = "Olha só... um procurado. Vamos dividir o que você roubou?"
		if line != "":
			Events.notify.emit("Bandido: \"%s\"" % line)
	Sfx.play_3d(&"player_effort", global_position + Vector3.UP * 1.6, 4.0, 0.05)
	# avisa os companheiros do acampamento
	for b in get_tree().get_nodes_in_group("bandits"):
		var o := b as Bandit
		if o != self and not o.is_dead() and o.global_position.distance_to(global_position) < 18.0 \
				and o.state in [State.IDLE, State.PATROL]:
			o.awareness = 1.0
			o._set_state(State.ALERT)
	if not _drawn:
		_drawn = true
		_anim.play_action(&"draw_sword")
		Sfx.play_3d(&"sword_draw", global_position + Vector3.UP, 0.0)
		get_tree().create_timer(0.27, false).timeout.connect(func() -> void:
			if is_instance_valid(self) and not is_dead():
				_anim.set_wielded(ItemData.Slot.MELEE, _inv))


func _give_up() -> void:
	awareness = 0.0
	_set_block(false)
	_release_token()
	_target = _home
	_set_state(State.PATROL)


# ---------------------------------------------------------------- ataque

func _can_attack() -> bool:
	for k in _attackers.keys():
		if not is_instance_valid(k) or (k as Bandit).state != State.ATTACK:
			_attackers.erase(k)
	return _attackers.size() < 2 and not _player.riding_dragon()


func _release_token() -> void:
	_attackers.erase(self)


func _start_combo(dist: float) -> void:
	var options: Array = COMBOS
	var combo: Array = options[randi() % options.size()]
	# longe demais para a sequência: abre com a estocada
	if dist > 3.4:
		combo = [&"sw_atk4"]
	_combo_left = combo.size()
	_queue = combo.duplicate()
	_attackers[self] = true
	_next_attack()


var _queue: Array = []


func _next_attack() -> void:
	_set_block(false)
	_move = _queue.pop_front()
	_combo_left = _queue.size()
	_set_state(State.ATTACK)
	_hit_done = false
	var m: Array = MOVES[_move]
	_length = _anim.play_combat(_move, 0.92)
	_lunge = m[3]
	var heavy: bool = m[7]
	# aviso na lâmina um pouco antes do golpe chegar: dourado = dá para aparar (segure Defender
	# agora), vermelho = golpe forte (melhor esquivar)
	var hit_at := lerpf(m[1], m[2], 0.35) / 0.92
	get_tree().create_timer(maxf(hit_at - 0.34, 0.05), false).timeout.connect(_warn_glint.bind(heavy, _move))
	get_tree().create_timer(m[1] * 0.85 / 0.92, false).timeout.connect(func() -> void:
		if state == State.ATTACK and is_instance_valid(self):
			Sfx.play_3d(&"sword_swing", global_position + Vector3.UP * 1.3, 0.0, 0.1))
	if randf() < 0.5:
		Sfx.play_3d(&"player_effort", global_position + Vector3.UP * 1.6, -2.0, 0.08)


func _warn_glint(heavy := false, move := &"") -> void:
	if state != State.ATTACK or not is_instance_valid(self) or (move != &"" and move != _move):
		return
	var w := _anim.weapon_node(ItemData.Slot.MELEE)
	var at := (w.global_transform * Vector3(0, 0.75, 0)) if w else global_position + Vector3.UP * 1.6 + _facing() * 0.4
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.25, 0.1) if heavy else Color(1.0, 0.85, 0.45)
	light.light_energy = 4.5 if heavy else 3.0
	light.omni_range = 1.8
	light.shadow_enabled = false
	get_parent().add_child(light)
	light.global_position = at
	_glint_star(at, light.light_color)
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.35)
	tw.tween_callback(light.queue_free)
	Sfx.play_3d(&"parry", at, -8.0 if heavy else -12.0)


static var _star_mat: StandardMaterial3D


## Estrelinha de brilho na lâmina (aviso visível mesmo de longe, na tela do celular).
func _glint_star(at: Vector3, col: Color) -> void:
	if _star_mat == null:
		_star_mat = StandardMaterial3D.new()
		_star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_star_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_star_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_star_mat.no_depth_test = true
		_star_mat.vertex_color_use_as_albedo = true
	var root := Node3D.new()
	get_parent().add_child(root)
	root.global_position = at
	for k in 2:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.06, 0.55) if k == 0 else Vector2(0.55, 0.06)
		q.mesh = qm
		var m := _star_mat.duplicate() as StandardMaterial3D
		m.albedo_color = col
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(q)
	root.scale = Vector3.ONE * 0.3
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3.ONE * 1.2, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "scale", Vector3.ONE * 0.01, 0.22).set_ease(Tween.EASE_IN)
	tw.tween_callback(root.queue_free)


func _attack_tracking() -> bool:
	var m: Array = MOVES[_move]
	return _state_time < m[1] * 0.75 / 0.92


func _attack_update(_delta: float, dist: float, dir_to: Vector3) -> void:
	var m: Array = MOVES[_move]
	var t := _state_time * 0.92
	if t >= m[1] - 0.05 and t <= m[2] + 0.04 and dist < 25.0:
		var w := _anim.weapon_node(ItemData.Slot.MELEE)
		if w:
			if _trail == null or not is_instance_valid(_trail):
				_trail = TrailRibbon.make(get_parent(), Color(1, 1, 1, 0.4), 0.15)
			_trail.color = Color(1.0, 0.35, 0.2, 0.55) if m[7] else Color(0.9, 0.9, 1.0, 0.35)
			_trail.add_pair(w.global_transform * Vector3(0, 0.25, 0), w.global_transform * Vector3(0, 0.95, 0))
	if not _hit_done and t >= lerpf(m[1], m[2], 0.35):
		_hit_done = true
		var reach := 2.0 + (0.4 if _move == &"sw_atk4" else 0.0)
		var front := _facing().dot(dir_to) > 0.45
		if dist < reach and front and not _player.stats.is_dead:
			var dmg := damage * float(m[4])
			var result := _player.receive_attack(self, dmg, m[7])
			match result:
				"parried":
					if state != State.STAGGER:
						_staggered(1.4)
					return
				"blocked":
					# bate no escudo e volta um pouco
					_push = -dir_to * 1.0
				"hit":
					BloodEffect.spawn(get_parent(), _player.global_position + Vector3.UP * 1.2, dir_to)
					Sfx.play_3d(&"sword_hit", _player.global_position + Vector3.UP * 1.2, 0.0)
	if _state_time >= _length - 0.15:
		if not _queue.is_empty() and dist < 3.6 and not _player.stats.is_dead:
			_next_attack()
		else:
			_release_token()
			_set_state(State.RECOVER)


func _attack_motion(dir_to: Vector3) -> Vector3:
	var m: Array = MOVES[_move]
	var t := _state_time * 0.92
	var a: float = m[1] * 0.4
	var b: float = m[2]
	if t < a or t > b or _lunge <= 0.0:
		return _push * maxf(1.0 - _state_time * 3.0, 0.0)
	var dist := global_position.distance_to(_player.global_position)
	var lunge := clampf(dist - 1.15, 0.0, _lunge)
	var u := (t - a) / (b - a)
	return _facing() * (lunge / (b - a)) * 1.5 * sin(PI * u)


# ---------------------------------------------------------------- defesa

## Vê o golpe do jogador começando: decide defender, aparar ou dar um passo atrás.
func _react_to_player(dist: float, _dir_to: Vector3) -> void:
	if _player.combat == null or dist > 3.4:
		return
	var mv := _player.combat.current_attack()
	if mv == &"":
		_reacted_to = &""
		return
	if mv == _reacted_to or state not in [State.CIRCLE, State.RECOVER, State.APPROACH]:
		return
	_reacted_to = mv
	if _player.combat.attack_time() > 0.25:
		return  # viu tarde demais
	var r := randf()
	var heavy: bool = MOVES.get(mv, [0, 0, 0, 0, 0, 0, 0, false])[7]
	# novato (skill 0) quase não reage; veterano defende ou recua na maioria das vezes
	if heavy and r < skill * 0.6:
		_backstep()
	elif r < skill * 0.75:
		_set_block(true)
	elif r < skill * 0.95:
		_backstep()


func _backstep() -> void:
	_set_block(false)
	_set_state(State.BACKSTEP)
	_length = _anim.play_combat(&"dodge_back")
	_push = -(_player.global_position - global_position).normalized() * 3.0
	_push.y = 0.0


func _set_block(on: bool) -> void:
	if on == _blocking:
		return
	_blocking = on
	_block_time = 0.0
	if _drawn:
		_anim.set_guard(on)


## O jogador acertou (ou tentou). Devolve "dodged", "parried", "blocked" ou "hit".
func receive_attack(attacker: Node3D, amount: float, heavy: bool, point: Vector3) -> String:
	if state == State.DEAD:
		return "dodged"
	if state == State.BACKSTEP and _state_time < 0.35:
		return "dodged"
	if awareness < 1.0:
		# pego de surpresa (pelas costas, sem ter visto): golpe crítico
		amount *= 2.0
		_alert()
	var to := attacker.global_position - global_position
	to.y = 0.0
	var front := _facing().dot(to.normalized()) > 0.3
	if state == State.SURRENDER:
		# atacar quem se rendeu: não se defende
		if attacker == _player and not has_meta("struck_surrendered"):
			set_meta("struck_surrendered", true)
			Events.notify.emit("Você atacou um homem rendido")
		_damage(amount * 2.0, true, -to.normalized())
		return "hit"
	if _blocking and front and state != State.FLEE:
		if not heavy and randf() < skill * 0.22:
			# aparou o golpe do jogador
			_set_block(false)
			Sfx.play_3d(&"parry", point, 2.0)
			return "parried"
		posture_hit(amount * (2.2 if heavy else 1.2))
		if state == State.STAGGER:
			Sfx.play_3d(&"shield_block", point, 3.0)
			return "blocked"
		_set_state(State.RECOVER)
		_anim.play_combat(&"sw_block_hit")
		_push = -to.normalized() * (1.8 if heavy else 1.0)
		return "blocked"
	_damage(amount, heavy, -to.normalized())
	return "hit"


## Dano genérico (fogueira, objetos): sem defesa.
func apply_damage(amount: float, source: Node, point: Vector3) -> void:
	var from := (source as Node3D).global_position if source is Node3D else global_position + _facing()
	var d := global_position - from
	d.y = 0.0
	_damage(amount, false, d.normalized() if d.length() > 0.01 else -_facing())
	if source == _player and state in [State.IDLE, State.PATROL]:
		_alert()
	Events.hit_landed.emit(self, amount, point)


## Fogo: queima sem reação de golpe.
func burn(amount: float) -> void:
	if state == State.DEAD:
		return
	health -= amount
	if health <= 0.0:
		_die()


var _hit_by_player := false


func _damage(amount: float, heavy: bool, push_dir: Vector3) -> void:
	if _player and _player.global_position.distance_to(global_position) < 60.0:
		_hit_by_player = true
	health -= amount
	if has_meta("coward") and health > 0.0 and health < max_health * 0.45 and not has_meta("fled"):
		set_meta("fled", true)
		Events.notify.emit("O bandido larga a espada e foge!")
		_give_up()
		_target = global_position + (global_position - _player.global_position).normalized() * 60.0
		_home = _target
	awareness = 1.0
	set_meta("hud_hit_t", Time.get_ticks_msec())
	HitFlash.flash(_visual, Color(1, 1, 1), 0.16, 0.8 if heavy else 0.6)
	if health <= 0.0:
		_die()
		return
	Sfx.play_3d(_hurt_sound(), global_position + Vector3.UP * 1.6, -2.0, 0.15)
	posture_hit(amount * (0.9 if heavy else 0.45))
	if state == State.STAGGER:
		return   # quebrou a postura: fica atordoado em vez de só recuar
	# golpe forte do próprio bandido: não para por um golpe leve (armadura de peso)
	if state == State.ATTACK and _move == &"sw_heavy" and not heavy and _state_time < 0.55:
		return
	_release_token()
	_set_block(false)
	_set_state(State.HIT)
	_queue.clear()
	_length = _anim.play_combat(&"hit_heavy" if heavy else &"hit_light")
	_push = push_dir * (2.6 if heavy else 1.2)


func _staggered(duration: float) -> void:
	_release_token()
	_set_block(false)
	_queue.clear()
	_set_state(State.STAGGER)
	_length = maxf(_anim.play_combat(&"sw_stagger", 1.0 / duration * 1.0), duration)
	_push = -_facing() * 1.6


func _die() -> void:
	health = 0.0
	_release_token()
	if _hit_by_player:
		Morale.player_kill()
	# quem viu cair fica com medo (mais perto, mais medo)
	for o in get_tree().get_nodes_in_group("bandits"):
		if o != self and is_instance_valid(o) and not o.is_dead() and o.get("morale"):
			var dd := (o as Node3D).global_position.distance_to(global_position)
			if dd < 35.0:
				(o.get("morale") as Morale).ally_down(dd)
	_anim.set_pose(&"")
	_set_state(State.DEAD)
	collision_layer = 0
	collision_mask = 1
	velocity = Vector3.ZERO
	_anim.stop_combat()
	_anim.play_death()
	if has_meta("monster"):
		Sfx.play_3d(&"monster_death", global_position + Vector3.UP * 1.0, 3.0, 0.1)
	else:
		Sfx.play_3d(&"player_hurt", global_position + Vector3.UP * 1.4, 2.0, 0.2)
	# às vezes deixa algo para trás
	var drops := [&"can_beans", &"bandage", &"cereal_bar", &"soda_can"]
	if randf() < 0.7:
		var id: StringName = drops.pick_random()
		get_tree().create_timer(1.2, false).timeout.connect(func() -> void:
			if is_instance_valid(self):
				ItemPickup.spawn(get_parent(), id, 1, 100.0, global_position + Vector3.UP * 0.6 + _facing() * 0.4))
	# bolsa de moedas (quase sempre)
	if randf() < 0.85:
		var coins := randi_range(3, 14)
		get_tree().create_timer(1.4, false).timeout.connect(func() -> void:
			if is_instance_valid(self):
				ItemPickup.spawn(get_parent(), &"coin", coins, 100.0, global_position + Vector3.UP * 0.5 - _facing() * 0.3))
	if _hit_by_player and (has_meta("boss") or not has_meta("monster")):
		Reputation.deed("chefes" if has_meta("boss") else "bandidos", global_position)
		if has_meta("bounty_hunter"):
			Reputation.deed("cacadores_vencidos", global_position)
	if has_meta("boss"):
		Events.notify.emit("%s foi derrotado!" % get_meta("boss"))
		ItemPickup.spawn(get_parent(), &"coin", 120, 100.0, global_position + Vector3.UP * 0.6)
		ItemPickup.spawn(get_parent(), &"steel_sword", 1, 100.0, global_position + Vector3.UP * 0.6 + _facing())
	else:
		Events.notify.emit({"esqueleto": "Esqueleto destruído", "guardiao": "Guardião de pedra destruído"}.get(
			String(get_meta("dungeon_foe", "")), "Bandido derrotado"))


# ---------------------------------------------------------------- coragem e medo

## Estado depois de levar golpe/cambalear: volta à luta, ou à fuga se for o caso.
func _after_hit_state() -> State:
	if morale and morale.mode == Morale.Mode.FLEE:
		return State.FLEE
	return State.CIRCLE if awareness > 0.5 else State.IDLE


## Abertura para atacar já: jogador ocupado (bebendo, comendo, pegando algo), atordoado ou
## errando um golpe forte; ou um aliado apanhando perto do jogador.
func _opening() -> String:
	if _player.is_busy() and not _player.stats.is_dead:
		return "ocupado"
	var c := _player.combat
	if c:
		if int(c.get("state")) == 4:      # MeleeCombat.State.REACT: levou golpe / perdeu a guarda
			return "atordoado"
		var mv := c.current_attack()
		if mv != &"" and MOVES.get(mv, [0, 0, 0, 0, 0, 0, 0, false])[7] and c.attack_time() > 0.55:
			return "errou"
	for o in get_tree().get_nodes_in_group("bandits"):
		if o == self or not is_instance_valid(o) or o.is_dead():
			continue
		if o.state in [State.HIT, State.STAGGER] and (o as Node3D).global_position.distance_to(_player.global_position) < 4.0:
			return "aliado"
	return ""


func _on_mode_changed(_dist: float) -> void:
	match morale.mode:
		Morale.Mode.CAUTIOUS:
			_call_help()
		Morale.Mode.FLEE:
			_call_help()
			_release_token()
			_set_block(false)
			_queue.clear()
			if state not in [State.HIT, State.STAGGER, State.ATTACK]:
				_set_state(State.FLEE)
			if randf() < 0.6:
				_say(["Não! Chega!", "Eu não vou morrer aqui!", "Corram!", "Ele é demais pra mim!"].pick_random())
		Morale.Mode.SURRENDER:
			_surrender()
		Morale.Mode.DESPERATE:
			_set_state(State.CIRCLE)
			if not _taunted:
				_taunted = true
				_anim.play_use(&"taunt_desperate")
				_say(["Então vem! Vem!", "Se é pra morrer, levo você junto!"].pick_random())
				damage *= 1.25
		Morale.Mode.FIGHT:
			if state == State.FLEE:
				_set_state(State.APPROACH)


## Grita chamando os companheiros que ainda não viram a luta (até 55 m).
func _call_help() -> void:
	if morale.called_help:
		return
	var heard := 0
	for o in get_tree().get_nodes_in_group("bandits"):
		var b2 := o as Bandit
		if b2 == null or b2 == self or b2.is_dead():
			continue
		if b2.global_position.distance_to(global_position) < 55.0 and b2.awareness < 1.0:
			b2.awareness = 1.0
			b2._target = global_position
			b2._set_state(State.ALERT)
			heard += 1
	if heard == 0:
		return
	morale.called_help = true
	if state in [State.CIRCLE, State.APPROACH, State.FLEE, State.RECOVER]:
		_anim.play_use(&"call_help")
	Sfx.play_3d(&"player_effort", global_position + Vector3.UP * 1.6, 8.0, 0.1)
	_say(["Aqui! Me ajudem!", "Pessoal! Aqui!", "Socorro, ele tá aqui!"].pick_random())


## Larga a espada, ajoelha com as mãos para cima.
func _surrender() -> void:
	_release_token()
	_set_block(false)
	_queue.clear()
	_set_state(State.SURRENDER)
	_anim.stop_combat()
	_anim.play_use(&"surrender")
	get_tree().create_timer(0.9, false).timeout.connect(_kneel)
	_anim.set_wielded(-1, _inv)
	var sw := _inv.equipped(ItemData.Slot.MELEE)
	if sw != null:
		var at := global_position + _facing() * 0.6 + Vector3.UP * 0.3
		get_tree().create_timer(0.25, false).timeout.connect(ItemPickup.spawn.bind(get_parent(), sw.item_id, 1, 100.0, at))
		_inv.take_equipment(ItemData.Slot.MELEE)
		_anim.show_equipment(_inv)
	collision_layer |= 4          # agora dá para falar com ele
	_say(["Tá bom! Tá bom! Eu me rendo!", "Não me mata! Por favor!", "Chega... eu desisto."].pick_random())
	Events.notify.emit("O bandido se rendeu")


func _kneel() -> void:
	if state == State.SURRENDER:
		_anim.set_pose(&"surrender_idle")


func is_surrendered() -> bool:
	return state == State.SURRENDER


## Levanta e vai embora (solto ou depois de ser roubado).
func _get_up_and_go(thanks: bool) -> void:
	_anim.set_pose(&"")
	collision_layer &= ~4
	morale.mode = Morale.Mode.FLEE
	morale.cornered = false
	morale.locked = true
	_set_state(State.FLEE)
	_home = global_position + (global_position - _player.global_position).normalized() * 80.0
	if thanks:
		_say(["Obrigado... não vai se arrepender.", "Nunca mais me vê por aqui!"].pick_random())
	set_meta("spared", true)
	get_tree().create_timer(30.0, false).timeout.connect(_vanish)


func _vanish() -> void:
	if state == State.FLEE and _player and _player.global_position.distance_to(global_position) > 25.0:
		queue_free()


func get_interaction_prompt() -> String:
	return "Bandido rendido" if state == State.SURRENDER else ""


func get_interaction_name() -> String:
	return "Bandido rendido"


func interact(actor: Node) -> void:
	if state != State.SURRENDER:
		return
	ChoicePanel.show_choices("O bandido está de joelhos, com as mãos para cima.", [
		{"text": "Deixar ir", "hint": "ele foge e não volta", "cb": _spare.bind(actor, false)},
		{"text": "Tomar a bolsa dele", "hint": "ele foge sem as moedas", "cb": _spare.bind(actor, true)},
		{"text": "Fechar"},
	], true)


func _spare(actor: Node, rob: bool) -> void:
	if state != State.SURRENDER:
		return
	if rob:
		var coins := randi_range(6, 22)
		var inv: Inventory = actor.get("inventory")
		if inv:
			inv.add_item(&"coin", coins)
		Sfx.play_2d(&"coin", -4.0)
		Events.notify.emit("Pegou %d moedas do bandido" % coins)
	else:
		Events.notify.emit("Você deixou o bandido ir")
	_get_up_and_go(not rob)


## Fala curta em cima da cabeça (só se o jogador estiver perto para ouvir).
func _say(text: String) -> void:
	if _player == null or _player.global_position.distance_to(global_position) > 25.0:
		return
	Speech.say(self, text, 2.6)


func _set_state(s: State) -> void:
	state = s
	_state_time = 0.0
	if s == State.CIRCLE:
		_circle_time = randf_range(1.0, 2.5)


## Desvia de obstáculos (raio à frente na direção desejada).
func _avoid(dir: Vector3) -> Vector3:
	if dir == Vector3.ZERO:
		return dir
	var from := global_position + Vector3.UP * 0.8
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 1.4, 1 | 32)
	q.exclude = [get_rid()]
	var space := get_world_3d().direct_space_state
	if space.intersect_ray(q).is_empty():
		return dir
	for a in [0.8, -0.8, 1.5, -1.5]:
		var d2 := dir.rotated(Vector3.UP, a)
		var q2 := PhysicsRayQueryParameters3D.create(from, from + d2 * 1.4, 1 | 32)
		q2.exclude = [get_rid()]
		if space.intersect_ray(q2).is_empty():
			return d2
	return Vector3.ZERO



## Duelo com um morador armado (guarda, escolta) ou viajante: vai até ele, golpeia de tempos
## em tempos. Se o jogador chegar e atacar, a IA normal assume.
func _duel_step(delta: float) -> bool:
	if not is_instance_valid(duel) or (duel.has_method("is_dead") and duel.is_dead()):
		duel = null
		return false
	var to := duel.global_position - global_position
	to.y = 0.0
	var d := to.length()
	var desired := Vector3.ZERO
	if d > 1.9:
		desired = to.normalized()
	_duel_t -= delta
	if d < 2.4 and _duel_t <= 0.0 and state != State.DEAD:
		_duel_t = randf_range(1.1, 2.0)
		_anim.play_combat([&"sw_atk1", &"sw_atk2", &"sw_heavy"][randi() % 3])
		var foe := duel
		get_tree().create_timer(0.4, false).timeout.connect(func() -> void:
			if is_instance_valid(self) and state != State.DEAD and is_instance_valid(foe) \
					and foe.global_position.distance_to(global_position) < 2.7 and foe.has_method("duel_hit"):
				foe.duel_hit(damage * randf_range(0.6, 1.0), self)
				Sfx.play_3d(&"sword_hit", foe.global_position + Vector3.UP * 1.1, -3.0))
	var hv := Vector3(velocity.x, 0, velocity.z).lerp(desired * run_speed * 0.8, 1.0 - exp(-8.0 * delta))
	velocity.x = hv.x
	velocity.z = hv.z
	if not is_on_floor():
		velocity.y -= _gravity * delta
	move_and_slide()
	if d > 0.1:
		_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-8.0 * delta))
	_anim.update_pose(Vector2(velocity.x, velocity.z).length(), run_speed, true, false, delta)
	return true


# ---------------------------------------------------------------- postura

var _posture_t := 10.0
var _trail: TrailRibbon


func max_guard() -> float:
	return 100.0 * poise


## 1 = postura cheia; 0 = quebrando (barra amarela sobre a cabeça).
func posture_ratio() -> float:
	return clampf(guard / max_guard(), 0.0, 1.0)


## Golpe na postura (defendido, aparado ou levado). Zerou: fica atordoado e aberto à execução.
func posture_hit(amount: float) -> void:
	if state == State.DEAD:
		return
	guard -= amount
	_posture_t = 0.0
	if guard <= 0.0 and state != State.STAGGER:
		guard = max_guard() * 0.5
		_set_block(false)
		_staggered(2.4)
		HitFlash.flash(_visual, Color(1.0, 0.75, 0.25), 0.4, 0.9)
		Sfx.play_3d(&"shield_block", global_position + Vector3.UP * 1.4, 5.0)
		Events.notify.emit("Postura quebrada! Ataque para executar")
		Events.hit_feedback.emit("break")
		if _player and _player.combat:
			_player.combat.allow_execution(self, 2.4)


## Ponto da cabeça (tiro na cabeça, barra de vida).
func head_point() -> Vector3:
	return _anim.head_position() if _anim else global_position + Vector3.UP * 1.65


func is_staggered() -> bool:
	return state == State.STAGGER


## Grito de dor: gente grunhe, esqueleto chocalha os ossos, pedra range.
func _hurt_sound() -> StringName:
	match String(get_meta("dungeon_foe", "")):
		"esqueleto":
			return &"skeleton_hurt"
		"guardiao":
			return &"golem_hurt"
	return &"player_hurt"
