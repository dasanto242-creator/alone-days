class_name DragonBrain
extends Node
## O dragão selvagem: dorme no ninho, longe de tudo. Hostil — acorda com o jogador perto (ou
## levando uma flechada), ruge e luta:
##   mordida      — na frente e perto (dá para esquivar, defender ou APARAR: aparar faz ele recuar);
##   sopro de fogo — cone na frente até ~17 m, varre devagar para o lado do jogador (saia do cone!);
##   rabada       — se o jogador fica atrás ou do lado (pule ou esquive);
##   rugido       — ao acordar e ao mudar de fase: empurra quem está muito perto;
##   voo          — em 65% e 35% da vida levanta voo, paira, sopra fogo de cima e bate as asas
##                  (o vento empurra); flechas alcançam, a espada não. Depois pousa.
## Dano grande seguido faz ele cambalear (janela para bater). Cabeça leva mais dano.
## Com 15% da vida ele cai EXAUSTO: aí, e só aí, "Domar o dragão" (ao lado do ombro). Domado,
## aceita sela e cavaleiro (a montaria de sempre). Se o jogador demorar ~75 s, ele se recupera.
## Se o jogador fugir para longe do ninho, ele volta, se cura e dorme de novo.

enum S { SLEEP, WAKE, ROAR, CHASE, BITE, BREATH, TAIL, HURT, TAKEOFF, HOVER, LAND, EXHAUSTED, RETURN, TAMING }

const MAX_HP := 1200.0
const EXHAUST_AT := 0.15
const WAKE_DIST := 42.0
const LEASH := 75.0
const CHASE_SPEED := 5.2
const TURN := 1.9           # rad/s andando
const BITE_DMG := 34.0
const TAIL_DMG := 26.0
const FIRE_DPS := 30.0

var dragon: Dragon
var state := S.SLEEP
var health := MAX_HP
var home := Vector3.ZERO
var _t := 0.0
var _player: PlayerController
var _cool := 1.5
var _breath_cd := 4.0
var _flights := 0
var _stagger := 0.0
var _stagger_t := 0.0
var _hit_done := false
var _fire_tick := 0.0
var _exhaust_t := 0.0
var _hover_y := 0.0
var _hover_breaths := 0
var _breath: GPUParticles3D
var _breath_light: OmniLight3D
var _layer: CanvasLayer
var _bar: ProgressBar
var _label: Label
var _hurt_snd := 0.0


func _ready() -> void:
	dragon = get_parent() as Dragon
	home = dragon.global_position
	_make_breath()


func is_awake() -> bool:
	return state not in [S.SLEEP, S.RETURN]


func is_exhausted() -> bool:
	return state == S.EXHAUSTED


func ratio() -> float:
	return health / MAX_HP


# ================================================================ dano

## Golpe/flecha/fogo do jogador. Devolve como o golpe foi recebido.
func take_hit(_attacker: Node3D, amount: float, _heavy: bool, _point: Vector3) -> String:
	if state in [S.EXHAUSTED, S.TAMING]:
		return "blocked"
	health = maxf(health - amount, MAX_HP * EXHAUST_AT)
	dragon.set_meta("hud_hit_t", Time.get_ticks_msec())
	HitFlash.flash(dragon.get_node("Pivot/Model"), Color(1, 0.35, 0.25), 0.12, 0.5)
	_stagger += amount
	_stagger_t = 3.0
	if _hurt_snd <= 0.0:
		_hurt_snd = 0.8
		Sfx.play_3d(&"dragon_roar", dragon.head_point(), -14.0, 0.2)
	if state in [S.SLEEP, S.RETURN]:
		_wake()
		return "hit"
	if health <= MAX_HP * EXHAUST_AT + 0.5:
		if state in [S.HOVER, S.TAKEOFF]:
			_enter(S.LAND)
		else:
			_exhaust()
		return "hit"
	# fases de voo
	if (_flights == 0 and ratio() < 0.65) or (_flights == 1 and ratio() < 0.35):
		if state in [S.CHASE, S.BITE, S.TAIL, S.BREATH, S.HURT]:
			_flights += 1
			_enter(S.TAKEOFF)
			return "hit"
	if _stagger > MAX_HP * 0.09 and state in [S.CHASE, S.BITE, S.TAIL]:
		_stagger = 0.0
		_enter(S.HURT)
	return "hit"


# ================================================================ estados

func _wake() -> void:
	if state != S.SLEEP and state != S.RETURN:
		return
	Events.notify.emit("O dragão acordou!")
	if dragon.state == Dragon.State.LYING:
		dragon._enter(Dragon.State.STAND_UP)
	_enter(S.WAKE)


func _exhaust() -> void:
	_enter(S.EXHAUSTED)
	Events.notify.emit("O dragão está exausto! Chegue perto do ombro dele e dome-o.")
	Sfx.play_3d(&"dragon_roar", dragon.head_point(), -6.0, 0.1)


func _enter(s: S) -> void:
	state = s
	_t = 0.0
	_hit_done = false
	_set_breath(false)
	match s:
		S.WAKE:
			pass
		S.ROAR:
			dragon._set_anim(&"roar")
			Sfx.play_3d(&"dragon_roar", dragon.head_point(), 6.0, 0.03)
			_shake(0.6)
		S.BITE:
			dragon._set_anim(&"bite")
		S.BREATH:
			dragon._set_anim(&"breath")
		S.TAIL:
			dragon._set_anim(&"tail_swipe")
		S.HURT:
			dragon._set_anim(&"hurt")
		S.TAKEOFF:
			dragon._set_anim(&"takeoff")
			Sfx.play_3d(&"dragon_gust", dragon.global_position, 4.0)
			_hover_y = dragon.global_position.y + 9.0
			_hover_breaths = 0
		S.HOVER:
			dragon._set_anim(&"hover")
		S.LAND:
			dragon._set_anim(&"hover")
		S.EXHAUSTED:
			dragon._set_anim(&"exhausted")
			_exhaust_t = 75.0
		S.RETURN:
			dragon._set_anim(&"walk")
		S.SLEEP:
			dragon._enter(Dragon.State.LIE_DOWN)
		S.TAMING:
			pass


## Roda no lugar da física normal do dragão (enquanto selvagem).
func tick(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = dragon.get_tree().get_first_node_in_group("player") as PlayerController
	_t += delta
	_cool = maxf(_cool - delta, 0.0)
	_breath_cd = maxf(_breath_cd - delta, 0.0)
	_hurt_snd = maxf(_hurt_snd - delta, 0.0)
	_stagger_t -= delta
	if _stagger_t <= 0.0:
		_stagger = 0.0
	var me := dragon.global_position
	var pp := _player.global_position if _player else me + Vector3(9999, 0, 0)
	var to := pp - me
	to.y = 0.0
	var dist := to.length()
	var fwd := -dragon.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var dot := fwd.dot(to / maxf(dist, 0.01))
	var player_ok := _player != null and not _player.stats.is_dead and _player.global_position.y > -50.0
	_update_bar(dist)
	match state:
		S.SLEEP:
			dragon._ground_hold(delta)
			if dragon.state == Dragon.State.LIE_DOWN and dragon._state_time >= 1.2:
				dragon._enter(Dragon.State.LYING)
			dragon._state_time += delta
			if health < MAX_HP:
				health = minf(health + MAX_HP * 0.05 * delta, MAX_HP)
			if player_ok and dist < WAKE_DIST and _player.riding_dragon() == false:
				_wake()
		S.WAKE:
			dragon._ground_hold(delta)
			dragon._state_time += delta
			if _t > 1.2:
				dragon._enter(Dragon.State.STANDING)
				_enter(S.ROAR)
		S.ROAR:
			dragon._ground_hold(delta)
			_face(to, delta, 1.2)
			if _t > 0.7 and not _hit_done:
				_hit_done = true
				if player_ok and dist < 7.0:
					_player.take_hit(8.0, dragon)
					_player.velocity += to.normalized() * 9.0 + Vector3.UP * 3.0
			if _t > 2.0:
				_enter(S.CHASE)
		S.CHASE:
			if not player_ok or (pp - home).length() > LEASH + 25.0:
				_enter(S.RETURN)
				return
			_choose(dist, dot, to, delta)
		S.BITE:
			dragon._ground_hold(delta)
			_face(to, delta, 0.8)
			if _t > 0.42 and not _hit_done:
				_hit_done = true
				var head := dragon.head_point()
				var hp := pp + Vector3.UP * 1.0
				# o bote alcança uns 4 m à frente da cabeça (ela desce no meio da mordida)
				if player_ok and (head.distance_to(hp) < 3.4 or dist < 6.2) and dot > 0.3:
					var r := _player.receive_attack(dragon, BITE_DMG, true, head)
					if r == "parried":
						_enter(S.HURT)
						Events.notify.emit("Aparou a mordida!")
						return
					elif r == "hit":
						_player.velocity += to.normalized() * 6.0 + Vector3.UP * 2.0
						_shake(0.35)
				Sfx.play_3d(&"swing", dragon.head_point(), 4.0, 0.1)
			if _t > 1.0:
				_cool = randf_range(0.6, 1.4)
				_enter(S.CHASE)
		S.TAIL:
			dragon._ground_hold(delta)
			if _t > 0.5 and not _hit_done:
				_hit_done = true
				Sfx.play_3d(&"dragon_gust", me, 0.0)
				if player_ok and dist < 8.5 and dot < 0.35 and _player.is_on_floor():
					var r2 := _player.receive_attack(dragon, TAIL_DMG, true, me)
					if r2 == "hit":
						_player.velocity += to.normalized() * 10.0 + Vector3.UP * 4.0
						_shake(0.4)
			if _t > 1.2:
				_cool = randf_range(0.8, 1.6)
				_enter(S.CHASE)
		S.BREATH:
			dragon._ground_hold(delta)
			_face(to, delta, 0.42)
			_breath_tick(delta, _t > 0.55 and _t < 2.3)
			if _t > 2.67:
				_breath_cd = randf_range(7.0, 11.0)
				_cool = 1.0
				_enter(S.CHASE)
		S.HURT:
			dragon._ground_hold(delta)
			if _t > 1.3:
				_cool = 0.5
				_enter(S.CHASE)
		S.TAKEOFF:
			dragon.velocity = Vector3(0, 5.5 if _t > 0.35 else 0.0, 0)
			dragon.move_and_slide()
			_gust(dist, to, 0.6)
			if _t > 1.2:
				_enter(S.HOVER)
		S.HOVER:
			_face(to, delta, 1.0)
			var vy := clampf((_hover_y - dragon.global_position.y) * 1.5, -3.0, 3.0) + sin(_t * 2.6) * 0.4
			dragon.velocity = Vector3(0, vy, 0)
			dragon.move_and_slide()
			_gust(dist, to, 0.35)
			dragon._flap_clock += delta
			if dragon._flap_clock >= 0.7:
				dragon._flap_clock -= 0.7
				Sfx.play_3d(&"dragon_flap", dragon.global_position + Vector3.UP * 2.0, 2.0)
			var cyc := fmod(_t, 4.2)
			_breath_tick(delta, cyc > 1.6 and cyc < 3.4 and _hover_breaths < 3)
			if cyc > 3.4 and cyc - delta <= 3.4:
				_hover_breaths += 1
			if _t > 12.5:
				_enter(S.LAND)
		S.LAND:
			var alt := dragon.global_position.y - dragon._ground_height()
			dragon.velocity = Vector3(0, -clampf(alt * 1.2, 2.0, 6.0), 0)
			dragon.move_and_slide()
			if alt < 0.4 or dragon.is_on_floor():
				dragon._set_anim(&"land")
				Sfx.play_3d(&"dragon_step", dragon.global_position, 6.0)
				_shake(0.5)
				if health <= MAX_HP * EXHAUST_AT + 0.5:
					_exhaust()
				else:
					_enter(S.ROAR)
		S.EXHAUSTED:
			dragon._ground_hold(delta)
			_exhaust_t -= delta
			if _exhaust_t <= 0.0:
				health = MAX_HP * 0.4
				Events.notify.emit("O dragão recuperou o fôlego!")
				dragon._set_anim(&"idle")
				_enter(S.ROAR)
		S.TAMING:
			dragon._ground_hold(delta)
		S.RETURN:
			var back := home - me
			back.y = 0.0
			if back.length() < 2.0:
				_enter(S.SLEEP)
				return
			_face(back, delta, TURN)
			_walk(minf(CHASE_SPEED * 0.6, back.length()), delta)
			health = minf(health + MAX_HP * 0.04 * delta, MAX_HP)
			if player_ok and dist < WAKE_DIST * 0.6 and (pp - home).length() < LEASH:
				_enter(S.CHASE)


func _choose(dist: float, dot: float, to: Vector3, delta: float) -> void:
	if _cool <= 0.0:
		if dist < 8.5 and dot < 0.1:
			_enter(S.TAIL)
			return
		if dist < 5.8 and dot > 0.55:
			_enter(S.BITE)
			return
		if _breath_cd <= 0.0 and dist > 6.0 and dist < 17.0 and dot > 0.8:
			_enter(S.BREATH)
			return
	_face(to, delta, TURN)
	var want := 0.0 if dist < 4.6 else CHASE_SPEED
	if (dragon.global_position + to.normalized() * 2.0 - home).length() > LEASH:
		want = 0.0
	_walk(want if dot > 0.5 else want * 0.3, delta)


func _walk(speed: float, delta: float) -> void:
	var dir := -dragon.global_basis.z
	dragon._ground_speed = move_toward(dragon._ground_speed, speed, 6.0 * delta)
	dragon.velocity.x = dir.x * dragon._ground_speed
	dragon.velocity.z = dir.z * dragon._ground_speed
	dragon._gravity(delta)
	dragon.move_and_slide()
	if dragon._ground_speed > 0.3:
		var k := clampf(dragon._ground_speed / 2.6, 0.7, 2.0)
		dragon._set_anim(&"walk", k)
		dragon._step_clock += delta * k
		if dragon._step_clock >= 0.667:
			dragon._step_clock -= 0.667
			Sfx.play_3d(&"dragon_step", dragon.global_position, 0.0)
			_shake(0.08)
	else:
		dragon._set_anim(&"idle")


func _face(to: Vector3, delta: float, rate: float) -> void:
	if to.length_squared() < 0.01:
		return
	var want := atan2(-to.x, -to.z)
	var diff := angle_difference(dragon.rotation.y, want)
	dragon.rotation.y += clampf(diff, -rate * delta, rate * delta)


## Vento das asas: empurra o jogador perto (e dobra a grama).
func _gust(dist: float, to: Vector3, k: float) -> void:
	dragon.gust = lerpf(dragon.gust, 1.1, 0.1)
	if _player and dist < 13.0 and _player.is_on_floor():
		_player.velocity += to.normalized() * k * (13.0 - dist) * 0.25


func _shake(a: float) -> void:
	if _player and _player.camera_rig():
		var d := _player.global_position.distance_to(dragon.global_position)
		_player.camera_rig().add_shake(a * clampf(1.0 - d / 50.0, 0.0, 1.0))


# ================================================================ fogo

func _make_breath() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, -1)
	pm.spread = 9.0
	pm.initial_velocity_min = 15.0
	pm.initial_velocity_max = 19.0
	pm.gravity = Vector3(0, 1.5, 0)
	pm.damping_min = 4.0
	pm.damping_max = 7.0
	pm.scale_min = 0.8
	pm.scale_max = 1.3
	pm.scale_curve = CineFx._curve([[0.0, 0.25], [0.3, 1.0], [1.0, 2.4]])
	pm.anim_speed_min = 1.0
	pm.anim_speed_max = 1.8
	pm.color_ramp = CineFx._ramp([[0.0, Color(2.0, 1.6, 0.8, 0.0)], [0.06, Color(2.0, 1.3, 0.5, 1.0)],
		[0.4, Color(1.7, 0.6, 0.12, 0.85)], [0.8, Color(0.6, 0.12, 0.03, 0.4)], [1.0, Color(0.15, 0.1, 0.08, 0.0)]])
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	q.material = CineFx._mat(load(CineFx.FLAME_TEX), true, 4, 4)
	_breath = GPUParticles3D.new()
	_breath.name = "Breath"
	_breath.amount = 90
	_breath.lifetime = 0.95
	_breath.draw_pass_1 = q
	_breath.process_material = pm
	_breath.local_coords = false
	_breath.emitting = false
	_breath.visibility_aabb = AABB(Vector3(-12, -8, -24), Vector3(24, 16, 26))
	_breath.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dragon.add_child.call_deferred(_breath)
	_breath_light = OmniLight3D.new()
	_breath_light.light_color = Color(1.0, 0.5, 0.15)
	_breath_light.omni_range = 14.0
	_breath_light.light_energy = 0.0
	_breath.add_child(_breath_light)
	_breath_light.position = Vector3(0, 0, -5)


func _set_breath(on: bool) -> void:
	if _breath == null:
		return
	if on != _breath.emitting:
		_breath.emitting = on
		if on:
			Sfx.play_3d(&"fire_ignite", dragon.head_point(), 8.0, 0.05)
	_breath_light.light_energy = 3.0 if on else 0.0


## Sopro: chamas da boca na direção da cabeça; dano no cone a cada pedacinho de tempo.
func _breath_tick(delta: float, on: bool) -> void:
	_set_breath(on)
	if _breath == null or not _breath.is_inside_tree():
		return
	var mouth := dragon.head_point()
	var fwd := -dragon.global_basis.z
	var aim := fwd
	if _player:
		var to_p := (_player.global_position + Vector3.UP * 0.8 - mouth).normalized()
		# a cabeça mira um pouco para baixo, no jogador, sem sair do cone da frente
		aim = fwd.slerp(to_p, 0.6).normalized() if fwd.dot(to_p) > 0.4 else (fwd + Vector3.DOWN * 0.25).normalized()
	_breath.global_transform = Transform3D(Basis.looking_at(aim, Vector3.UP if absf(aim.y) < 0.95 else Vector3.BACK), mouth + aim * 0.5)
	if not on or _player == null:
		return
	_fire_tick -= delta
	if _fire_tick > 0.0:
		return
	_fire_tick = 0.2
	var tp := _player.global_position + Vector3.UP * 0.9
	var v := tp - mouth
	if v.length() < 18.0 and aim.angle_to(v.normalized()) < deg_to_rad(16.0):
		var dodging: bool = _player.combat != null and _player.combat.is_invulnerable()
		if not dodging:
			_player.take_hit(FIRE_DPS * 0.2, dragon)


# ================================================================ domar

func tame(by: PlayerController) -> void:
	if state != S.EXHAUSTED:
		return
	_enter(S.TAMING)
	var len := by.animator().play_use(&"examine_object")
	by.set("_busy", len)
	by.face_dir(dragon.head_point() - by.global_position)
	Sfx.play_3d(&"dragon_roar", dragon.head_point(), -10.0, 0.05)
	var me := self
	dragon.get_tree().create_timer(2.4, false).timeout.connect(func() -> void:
		if is_instance_valid(me):
			me._tamed())


func _tamed() -> void:
	_show_bar(false)
	_set_breath(false)
	Story.dragon_tamed = true
	Events.notify.emit("Você domou o dragão! Ele aceita a sela agora — toque no ombro dele para montar.")
	Sfx.play_3d(&"dragon_roar", dragon.head_point(), 0.0, 0.02)
	SaveGame.request("dragão domado")
	dragon.set_tamed(true)


# ================================================================ barra do chefe

func _update_bar(dist: float) -> void:
	var on := is_awake() and state != S.TAMING and dist < 70.0
	_show_bar(on)
	if on and _bar:
		_bar.value = ratio() * 100.0
		_label.text = "Dragão Ancião" + ("  —  EXAUSTO" if state == S.EXHAUSTED else "")


func _show_bar(on: bool) -> void:
	if _layer == null:
		if not on:
			return
		_layer = CanvasLayer.new()
		_layer.layer = 6
		var box := VBoxContainer.new()
		box.set_anchors_preset(Control.PRESET_CENTER_TOP)
		box.position = Vector2(-280, 46)
		box.custom_minimum_size = Vector2(560, 0)
		_label = Label.new()
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.add_theme_font_size_override("font_size", 20)
		_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.55))
		_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		_label.add_theme_constant_override("outline_size", 6)
		box.add_child(_label)
		_bar = ProgressBar.new()
		_bar.show_percentage = false
		_bar.custom_minimum_size = Vector2(560, 14)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0, 0, 0, 0.6)
		var fg := StyleBoxFlat.new()
		fg.bg_color = Color(0.75, 0.22, 0.08)
		_bar.add_theme_stylebox_override("background", bg)
		_bar.add_theme_stylebox_override("fill", fg)
		box.add_child(_bar)
		_layer.add_child(box)
		add_child(_layer)
	_layer.visible = on
