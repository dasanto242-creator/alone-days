class_name MeleeCombat
extends Node
## Combate corpo a corpo com espada (ou machado) e escudo, no estilo de ação medieval:
##
## - Atacar (toque): sequência de até 4 golpes (diagonal, revés, vertical, estocada). O próximo
##   golpe só sai se o botão for apertado na janela certa do golpe atual (ritmo).
## - Atacar (segurar): golpe forte carregado (quebra a defesa do inimigo).
## - Defender (segurar): escudo alto. Apertar no instante do golpe inimigo = APARAR: ele fica
##   desequilibrado e o próximo ataque vira contra-ataque (empurrão de escudo + estocada).
##   Defesa gasta fôlego; sem fôlego a guarda quebra.
## - Esquivar: rolamento na direção do joystick (ou passo para trás), com invencibilidade
##   no meio do movimento.
## - Travar alvo: corpo e câmera ficam virados para o inimigo; andar vira passo lateral.
## O acerto é calculado pelo caminho real da lâmina a cada quadro (não por uma esfera fixa),
## com pausa curtinha no impacto, tremor de câmera, faísca/sangue e som.
## - Rastro da lâmina no golpe; clarão no corpo de quem apanha.
## - Esquiva perfeita (rolar em cima do golpe): câmera lenta e contra-ataque liberado.
## - Postura: golpes enchem a barra de postura do inimigo; quebrou, ele fica atordoado e o
##   próximo ataque vira EXECUÇÃO (dano triplo, câmera lenta).
## - Último inimigo caindo: câmera lenta curta.

signal state_changed

enum State { IDLE, ATTACK, DODGE, PARRY, REACT }

## nome -> [duração, início do acerto, fim do acerto, avanço (m), dano (x), fôlego, abre próximo, golpe pesado]
const MOVES := {
	&"sw_atk1": [0.8, 0.2, 0.44, 0.55, 1.0, 1.0, 0.34, false],
	&"sw_atk2": [0.8, 0.2, 0.44, 0.45, 1.0, 1.0, 0.34, false],
	&"sw_atk3": [0.9, 0.24, 0.48, 0.6, 1.2, 1.1, 0.4, false],
	&"sw_atk4": [1.03, 0.28, 0.56, 1.1, 1.5, 1.4, 0.0, true],
	&"sw_heavy": [1.4, 0.55, 0.8, 0.9, 2.3, 2.4, 0.0, true],
	&"sw_riposte": [1.07, 0.3, 0.56, 0.9, 3.2, 0.5, 0.0, true],
}
const COMBO: Array[StringName] = [&"sw_atk1", &"sw_atk2", &"sw_atk3", &"sw_atk4"]
const HEAVY_HOLD := 0.32       # segurar Atacar por mais que isso = golpe forte
const PARRY_WINDOW := 0.2      # aparar: escudo levantado há menos que isso
const DODGE_COST := 16.0
const BLOCK_COST := 1.1        # fôlego por ponto de dano defendido

var state := State.IDLE
var blocking := false
var lock_target: Node3D = null
## Para onde o corpo deve virar (golpe mirado no inimigo, rolamento).
var face_dir := Vector3.ZERO

var _player: PlayerController
var _move: StringName = &""
var _t := 0.0
var _length := 0.0
var _combo := 0
var _queued := false
var _attack_hold := -1.0
var _block_since := 0.0
var _riposte_target: Node3D = null
var _riposte_until := 0.0
var _hit_done := {}
var _prev_blade: Array[Vector3] = []
var _dodge_dir := Vector3.ZERO
var _dodge_dist := 0.0
var _iframes := Vector2.ZERO
var _lunge := 0.0
var _clock := 0.0
var _trail: TrailRibbon
const PERFECT_DODGE := 0.2     # esquiva que começou há menos que isso quando o golpe chegou


func _ready() -> void:
	_player = get_parent() as PlayerController


func weapon_ready() -> bool:
	var w := _player.get_node_or_null("Weapons") as WeaponHandler
	if w == null or w.wielded_slot != ItemData.Slot.MELEE:
		return false
	var d := w.wielded_data()
	return d != null and d.weapon_kind == ItemData.WeaponKind.MELEE


func has_shield() -> bool:
	return _player.inventory.equipped(ItemData.Slot.SHIELD) != null


## Golpe/esquiva/reação em andamento: o corpo é controlado pelo combate.
func is_locked() -> bool:
	return state != State.IDLE


## Golpe em andamento (para os inimigos reagirem): nome e tempo desde o início.
func current_attack() -> StringName:
	return _move if state == State.ATTACK else &""


func attack_time() -> float:
	return _t


func is_invulnerable() -> bool:
	return state == State.DODGE and _t >= _iframes.x and _t <= _iframes.y


func _physics_process(delta: float) -> void:
	_clock += delta
	if _player.stats.is_dead or _player.riding_dragon() or _player.riding_horse():
		if blocking:
			_set_block(false)
		_reset()
		return
	var ready := weapon_ready()
	if not ready and lock_target:
		set_lock(null)
	if lock_target and (not is_instance_valid(lock_target) or _is_dead(lock_target)
			or lock_target.global_position.distance_to(_player.global_position) > 22.0):
		set_lock(_find_target(20.0) if ready else null)
	if Input.is_action_just_pressed("lock_on"):
		if lock_target:
			set_lock(null)
		elif ready:
			set_lock(_find_target(18.0))
			if lock_target == null:
				Events.notify.emit("Nenhum inimigo por perto")
	# defesa (segurar) — escudo alto também sem escudo (bloqueia com a espada, pior)
	var want_block := ready and Input.is_action_pressed("block") and state in [State.IDLE, State.PARRY] \
		and not _player.is_busy()
	if want_block != blocking:
		_set_block(want_block)
	if blocking:
		_block_since += delta
	# atacar: toque = sequência; segurar = golpe forte
	if ready and Input.is_action_just_pressed("attack"):
		_attack_hold = 0.0
		if state == State.ATTACK and _t >= _open_time():
			_queued = true
	if _attack_hold >= 0.0:
		_attack_hold += delta
		if Input.is_action_pressed("attack"):
			if _attack_hold >= HEAVY_HOLD and state == State.IDLE and not blocking:
				_attack_hold = -1.0
				_start_attack(&"sw_heavy")
		else:
			if state == State.IDLE and not blocking:
				_start_attack(_next_light())
			elif state == State.PARRY and _t > 0.1:
				# aparou: o ataque sai na hora como contra-ataque
				state = State.IDLE
				_start_attack(_next_light())
			elif state != State.ATTACK:
				_buffer_until = _clock + 0.4   # apertou no fim da esquiva/reação: sai assim que puder
			_attack_hold = -1.0
	if Input.is_action_just_pressed("dodge") and state in [State.IDLE, State.ATTACK] and not _player.is_busy():
		if state != State.ATTACK or _t > _length * 0.45:
			dodge()
	_update(delta)


func _open_time() -> float:
	var m: Array = MOVES.get(_move, [])
	return m[6] if m.size() > 6 and m[6] > 0.0 else 99.0


func _next_light() -> StringName:
	if _riposte_target and is_instance_valid(_riposte_target) and _clock < _riposte_until \
			and _riposte_target.global_position.distance_to(_player.global_position) < 3.2:
		return &"sw_riposte"
	if _clock - _last_attack_end > 0.6:
		_combo = 0
	return COMBO[_combo % COMBO.size()]


var _last_attack_end := -10.0
var _buffer_until := -1.0


func _start_attack(move: StringName) -> void:
	var m: Array = MOVES[move]
	var stamina: float = _weapon_stamina() * m[5]
	if _player.stats.stamina < stamina * 0.5:
		Events.notify.emit("Sem fôlego")
		return
	_player.stats.spend_stamina(stamina)
	_move = move
	state = State.ATTACK
	_t = 0.0
	_queued = false
	_hit_done.clear()
	_prev_blade.clear()
	_lunge = m[3]
	if move in COMBO:
		_combo = COMBO.find(move) + 1
	else:
		_combo = 0
	if move == &"sw_riposte":
		_riposte_until = 0.0
	# mira no inimigo travado ou no mais próximo à frente
	var target := lock_target if lock_target else _find_target(4.0, 0.0, true)
	if target:
		var to := target.global_position - _player.global_position
		to.y = 0.0
		face_dir = to.normalized()
		# não "atravessa" o inimigo: o avanço para antes de encostar
		_lunge = clampf(to.length() - 1.1, 0.0, m[3])
	else:
		face_dir = _input_dir() if _input_dir() != Vector3.ZERO else _player.facing()
	_length = _player.animator().play_combat(move)
	get_tree().create_timer(m[1] * 0.85, false).timeout.connect(func() -> void:
		if state == State.ATTACK and _move == move:
			Sfx.play_3d(&"sword_swing", _player.global_position + Vector3.UP * 1.3, 2.0 if m[7] else 0.0, 0.08))
	Events.noise_emitted.emit(_player.global_position, 6.0, _player)
	state_changed.emit()


func _weapon_stamina() -> float:
	var w := _player.get_node_or_null("Weapons") as WeaponHandler
	var d := w.wielded_data() if w else null
	return d.attack_stamina if d else 12.0


func _weapon_damage() -> float:
	var w := _player.get_node_or_null("Weapons") as WeaponHandler
	var d := w.wielded_data() if w else null
	return d.damage if d else 20.0


func dodge() -> void:
	if _player.stats.stamina < DODGE_COST * 0.6:
		Events.notify.emit("Sem fôlego")
		return
	_player.stats.spend_stamina(DODGE_COST)
	var dir := _input_dir()
	_set_block(false)
	state = State.DODGE
	_t = 0.0
	if dir == Vector3.ZERO:
		_move = &"dodge_back"
		_dodge_dir = -_player.facing()
		_dodge_dist = 1.6
		_iframes = Vector2(0.04, 0.34)
		face_dir = _player.facing()
	else:
		_move = &"dodge_roll"
		_dodge_dir = dir
		_dodge_dist = 3.4
		_iframes = Vector2(0.08, 0.52)
		face_dir = dir
	_length = _player.animator().play_combat(_move)
	Sfx.play_3d(&"land", _player.global_position, -6.0)
	state_changed.emit()


func _input_dir() -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back", 0.2)
	if input == Vector2.ZERO:
		return Vector3.ZERO
	var yaw := _player.camera_rig().get_yaw() if _player.camera_rig() else 0.0
	return Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, yaw).normalized()


func _set_block(on: bool) -> void:
	blocking = on
	_block_since = 0.0
	_player.animator().set_guard(on)
	state_changed.emit()


func _reset() -> void:
	if state != State.IDLE:
		state = State.IDLE
		_move = &""
		_player.animator().stop_combat()
		state_changed.emit()


func _update(delta: float) -> void:
	if state == State.IDLE:
		return
	_t += delta
	if state == State.ATTACK:
		var m: Array = MOVES[_move]
		if _t >= m[1] and _t <= m[2]:
			_trace_blade()
		if _t >= m[1] - 0.06 and _t <= m[2] + 0.04:
			_trail_sample(m[7])
		if _queued and _t >= m[2] + 0.02 and _move in COMBO and COMBO.find(_move) < COMBO.size() - 1:
			_last_attack_end = _clock
			var nxt := _next_light()
			state = State.IDLE
			_start_attack(nxt)
			return
	if _t >= _length - 0.12:
		if state == State.ATTACK:
			_last_attack_end = _clock
		state = State.IDLE
		_move = &""
		_prev_blade.clear()
		state_changed.emit()
		if _clock < _buffer_until and weapon_ready() and not blocking:
			_buffer_until = -1.0
			_start_attack(_next_light())


## Deslocamento do corpo neste quadro (avanço do golpe, rolamento, empurrão de impacto).
func motion_velocity() -> Vector3:
	match state:
		State.ATTACK:
			var m: Array = MOVES[_move]
			# avança na preparação e no golpe (curva suave), parado na recuperação
			var a: float = m[1] * 0.4
			var b: float = m[2]
			if _t < a or _t > b or _lunge <= 0.0:
				return Vector3.ZERO
			var u: float = (_t - a) / (b - a)
			return face_dir * (_lunge / (b - a)) * 1.6 * sin(PI * u) * 0.98
		State.DODGE:
			var dur := _length * 0.75
			if _t > dur:
				return Vector3.ZERO
			var u2 := _t / dur
			return _dodge_dir * (_dodge_dist / dur) * 1.5 * sin(PI * u2) * 1.05
		State.REACT, State.PARRY:
			return _push * maxf(1.0 - _t * 3.0, 0.0)
	return Vector3.ZERO


var _push := Vector3.ZERO


# ---------------------------------------------------------------- lâmina

func _blade_points() -> Array[Vector3]:
	var w := _player.animator().weapon_node(ItemData.Slot.MELEE)
	var out: Array[Vector3] = []
	if w == null:
		return out
	var reach := 0.92 if _weapon_id() == &"sword" else 0.66
	for i in 5:
		out.append(w.global_transform * Vector3(0, 0.12 + reach * i / 4.0, 0))
	return out


func _weapon_id() -> StringName:
	var w := _player.get_node_or_null("Weapons") as WeaponHandler
	var s := w.wielded_stack() if w else null
	return s.item_id if s else &""


func _trace_blade() -> void:
	var pts := _blade_points()
	if pts.is_empty():
		return
	var space := _player.get_world_3d().direct_space_state
	var mask := 1 | 4 | 16 | 256
	var hits: Array = []
	if _prev_blade.size() == pts.size():
		for i in pts.size():
			var q := PhysicsRayQueryParameters3D.create(_prev_blade[i], pts[i], mask)
			q.exclude = [_player.get_rid()]
			var h := space.intersect_ray(q)
			if h:
				hits.append(h)
	var q2 := PhysicsRayQueryParameters3D.create(pts[0], pts[-1], mask)
	q2.exclude = [_player.get_rid()]
	var h2 := space.intersect_ray(q2)
	if h2:
		hits.append(h2)
	# rede de segurança: inimigo muito perto da lâmina (quadros rápidos podem "pular" o corpo)
	var shape := SphereShape3D.new()
	shape.radius = 0.28
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = shape
	sq.transform = Transform3D(Basis(), pts[3])
	sq.collision_mask = 16
	sq.exclude = [_player.get_rid()]
	for r in space.intersect_shape(sq, 4):
		hits.append({"collider": r.collider, "position": pts[3], "normal": Vector3.UP})
	_prev_blade = pts
	for h in hits:
		var target: Object = h.collider
		if target == null or _hit_done.has(target.get_instance_id()):
			continue
		_hit_done[target.get_instance_id()] = true
		_on_blade_hit(target, h.position, h.get("normal", Vector3.UP))


func _on_blade_hit(target: Object, point: Vector3, normal: Vector3) -> void:
	if target is KnockableProp:
		var away := (target as Node3D).global_position - _player.global_position
		(target as KnockableProp).knock(away.normalized(), 5.0, true, point)
		return
	var m: Array = MOVES[_move]
	var dmg := _weapon_damage() * float(m[4])
	var heavy: bool = m[7]
	if target.has_method("receive_attack"):
		var result: String = target.receive_attack(_player, dmg, heavy, point)
		match result:
			"parried":
				Sfx.play_3d(&"parry", point, 2.0)
				_spark(point, normal, true)
				_hitstop(0.09)
				react(&"sw_stagger", (_player.global_position - (target as Node3D).global_position).normalized() * 2.0)
			"blocked":
				Sfx.play_3d(&"shield_block", point, 0.0)
				_spark(point, normal, false)
				_hitstop(0.05)
				_wear(1.0)
			"dodged":
				pass
			_:
				var execution := _move == &"sw_riposte"
				Sfx.play_3d(&"sword_hit", point, 4.0 if execution else (2.0 if heavy else 0.0))
				BloodEffect.spawn(_player.get_parent(), point, (point - _player.global_position).normalized())
				if execution:
					BloodEffect.spawn(_player.get_parent(), point + Vector3.UP * 0.1, (point - _player.global_position).normalized())
				_hitstop(0.14 if execution else (0.1 if heavy else 0.065))
				if _player.camera_rig():
					_player.camera_rig().add_shake(0.5 if execution else (0.35 if heavy else 0.2))
				GameSettings.vibrate(45 if execution else (30 if heavy else 18), 0.8)
				_wear(1.5)
				Events.hit_landed.emit(target, dmg, point)
				var dead: bool = target.has_method("is_dead") and target.is_dead()
				if execution:
					TimeFx.slowmo(get_tree(), 0.55, 0.3)
					Events.notify.emit("Execução!")
				if dead:
					Events.hit_feedback.emit("kill")
					# último inimigo da luta caindo: câmera lenta curta
					if not _enemies_left(target as Node3D):
						TimeFx.slowmo(get_tree(), 0.7, 0.25)
				else:
					Events.hit_feedback.emit("hit")
	elif target.has_method("apply_damage"):
		# árvores, alvos de treino, objetos
		target.apply_damage(dmg, _player, point)
		Sfx.play_3d(&"shield_block", point, -6.0)
		_hitstop(0.04)
		_wear(1.0)
	elif target is StaticBody3D:
		# lâmina bateu em parede/pedra: faísca e o golpe para ali
		_spark(point, normal, false)
		Sfx.play_3d(&"parry", point, -10.0)


func _wear(amount: float) -> void:
	var w := _player.get_node_or_null("Weapons") as WeaponHandler
	if w:
		w.call("_wear", w.wielded_stack(), amount)


## Pausa no impacto: o mundo quase para por uma fração de segundo (sensação de peso).
func _hitstop(duration: float) -> void:
	TimeFx.hitstop(get_tree(), duration)


## Rastro da lâmina: base e ponta a cada quadro do golpe (dourado no golpe forte).
func _trail_sample(heavy: bool) -> void:
	var pts := _blade_points()
	if pts.is_empty():
		return
	if _trail == null or not is_instance_valid(_trail):
		_trail = TrailRibbon.make(_player.get_parent(), Color(1.0, 0.95, 0.85, 0.5), 0.16)
	_trail.color = Color(1.0, 0.78, 0.35, 0.65) if heavy else Color(0.95, 0.95, 1.0, 0.45)
	_trail.add_pair(pts[1], pts[-1])


## Rolou em cima do golpe: o mundo fica lento e o contra-ataque está liberado.
func _perfect_dodge(attacker: Node3D) -> void:
	if _clock - _last_perfect < 1.0:
		return
	_last_perfect = _clock
	TimeFx.slowmo(get_tree(), 0.9, 0.28)
	_riposte_target = attacker
	_riposte_until = _clock + 1.6
	Sfx.play_3d(&"sword_swing", _player.global_position + Vector3.UP * 1.2, 4.0, 0.0)
	GameSettings.vibrate(25, 0.5)
	Events.notify.emit("Esquiva perfeita!")
	Events.hit_feedback.emit("perfect")


var _last_perfect := -10.0


func _spark(point: Vector3, normal: Vector3, big: bool) -> void:
	SparkEffect.spawn(_player.get_parent(), point, normal, big)


# ---------------------------------------------------------------- recebendo golpes

## Um inimigo acertou o jogador. Devolve "dodged", "parried", "blocked" ou "hit".
func receive(attacker: Node3D, damage: float, heavy: bool) -> String:
	if is_invulnerable():
		if state == State.DODGE and _t - _iframes.x < PERFECT_DODGE and attacker:
			_perfect_dodge(attacker)
		return "dodged"
	var to := attacker.global_position - _player.global_position
	to.y = 0.0
	var front := to.normalized().dot(_player.facing()) > 0.25
	if blocking and front:
		if _block_since <= PARRY_WINDOW and has_shield():
			# aparou: o inimigo fica aberto para o contra-ataque
			_riposte_target = attacker
			_riposte_until = _clock + 1.6
			state = State.PARRY
			_t = 0.0
			_move = &"sw_parry"
			_push = Vector3.ZERO
			_length = _player.animator().play_combat(&"sw_parry")
			Sfx.play_3d(&"parry", _player.global_position + Vector3.UP * 1.3, 3.0)
			_spark(_player.global_position + Vector3.UP * 1.25 + _player.facing() * 0.5, _player.facing(), true)
			_hitstop(0.1)
			TimeFx.slowmo(get_tree(), 0.45, 0.4)
			if _player.camera_rig():
				_player.camera_rig().add_shake(0.3)
			if attacker.has_method("posture_hit"):
				attacker.posture_hit(45.0)
			GameSettings.vibrate(40, 0.6)
			Events.notify.emit("Aparou!")
			return "parried"
		var cost := damage * BLOCK_COST * (1.0 if has_shield() else 2.2) * (1.6 if heavy else 1.0)
		var sh := _player.inventory.equipped(ItemData.Slot.SHIELD)
		if sh and sh.data():
			cost *= 1.0 - sh.data().armor   # escudo de ferro: defende gastando menos fôlego
		_player.stats.spend_stamina(cost)
		Sfx.play_3d(&"shield_block", _player.global_position + Vector3.UP * 1.3, 2.0)
		_spark(_player.global_position + Vector3.UP * 1.2 + _player.facing() * 0.45, _player.facing(), false)
		if _player.stats.stamina <= 0.5 or heavy and _player.stats.stamina < 15.0:
			# guarda quebrada: escudo aberto, toma parte do golpe e cambaleia
			_set_block(false)
			react(&"sw_stagger", -to.normalized() * 2.2)
			_player.take_hit(damage * 0.35, attacker)
			Events.notify.emit("Guarda quebrada")
			return "hit"
		react(&"sw_block_hit", -to.normalized() * (1.6 if heavy else 1.0), false)
		if not has_shield():
			_player.take_hit(damage * 0.25, attacker)
		return "blocked"
	# acertou: interrompe o que estava fazendo
	if blocking:
		_set_block(false)
	react(&"hit_heavy" if heavy else &"hit_light", -to.normalized() * (2.5 if heavy else 1.2))
	_player.take_hit(damage, attacker)
	return "hit"


func react(anim: StringName, push: Vector3, keep_block := false) -> void:
	state = State.REACT
	_t = 0.0
	_move = anim
	_push = push
	_queued = false
	_attack_hold = -1.0
	_length = _player.animator().play_combat(anim)
	if not keep_block and blocking and anim != &"sw_block_hit":
		_set_block(false)
	state_changed.emit()


# ---------------------------------------------------------------- alvo

func set_lock(t: Node3D) -> void:
	lock_target = t
	if _player.camera_rig():
		_player.camera_rig().lock_target = t
	Events.lock_changed.emit(t)


func _is_dead(n: Node) -> bool:
	return n.has_method("is_dead") and n.is_dead()


## Inimigo mais adequado: perto e na frente (da câmera, ou do corpo se `body`).
func _find_target(max_dist: float, min_dot := 0.2, body := false) -> Node3D:
	var best: Node3D = null
	var best_score := INF
	var fwd := _player.facing()
	if not body and _player.camera_rig():
		fwd = -_player.camera_rig().global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	for e in get_tree().get_nodes_in_group("enemies"):
		var n := e as Node3D
		if n == null or _is_dead(n):
			continue
		var to := n.global_position - _player.global_position
		to.y = 0.0
		var d := to.length()
		if d > max_dist or d < 0.01:
			continue
		var dot := to.normalized().dot(fwd)
		if dot < min_dot:
			continue
		var score := d * (2.0 - dot)
		if score < best_score:
			best_score = score
			best = n
	return best


## Ainda tem inimigo vivo e acordado por perto (fora `except`)?
func _enemies_left(except: Node3D) -> bool:
	for e in get_tree().get_nodes_in_group("enemies"):
		var n := e as Node3D
		if n == null or n == except or _is_dead(n):
			continue
		if n.global_position.distance_to(_player.global_position) > 14.0:
			continue
		if n is Bandit and (n as Bandit).awareness < 1.0:
			continue
		return true
	return false


## Inimigo ficou aberto (postura quebrada): o próximo ataque perto dele é uma execução.
func allow_execution(target: Node3D, seconds: float) -> void:
	_riposte_target = target
	_riposte_until = _clock + seconds
