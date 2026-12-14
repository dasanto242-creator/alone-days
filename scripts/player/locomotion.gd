class_name Locomotion
extends RefCounted
## Movimento contextual do jogador (v0.9): o chão e a velocidade mudam o jeito de andar.
## Complementa o que já existia (inclinação do tronco na ladeira e nas curvas — SurvivorAnimator;
## pés no chão — FootPlanter; subir degrau baixo — PlayerController._try_step_up; obstáculos —
## ObstacleSense; escalar — Parkour). Aqui:
##
##   CHÃO       a cada 0,12 s lê o piso (grama, terra seca, pedra/duro, areia, lama, neve, água,
##              madeira), a inclinação no sentido do movimento e se está molhado (chuva / rio).
##   VELOCIDADE ladeira abaixo íngreme: desce controlando o passo (mais devagar); subida pesa;
##              lama, neve e areia freiam um pouco; dentro d'água o corpo acelera devagar.
##   PARADA     correndo e soltando o controle: planta o pé e desliza até parar (run_stop).
##   VIRADA     correndo e invertendo o rumo: abaixa, planta o pé de fora e empurra (pivot_turn).
##   ESCORREGO  lama, pedra/madeira molhada, grama molhada na ladeira e neve na descida: parar,
##              virar ou disparar ladeira abaixo pode escorregar (slip_recover) ou cair sentado
##              (slip_fall, só em disparada), com tempo de espera entre um e outro.
##   TROPEÇO    em disparada por chão difícil (pedra, ladeira forte) às vezes engancha o pé
##              (stumble); cair de uma altura média em chão torto pede equilíbrio (balance).
##   AGACHAR    galho/viga na altura da cabeça e livre embaixo: abaixa sozinho para passar.
##   BEIRADA    andando para fora de uma borda de 1–3 m: agacha na beirada e salta (ledge_drop).
##   TRANSPOR   empurrando contra mureta/cerca baixa por um instante: pula sem precisar do botão.
## Tudo leve: 1–3 raios a cada 0,12 s, nada por quadro além de contas simples.

enum Surface { GRASS, DIRT, HARD, SAND, MUD, SNOW, WATER, WOOD }
const SURFACE_NAMES := ["grama", "terra", "pedra", "areia", "lama", "neve", "água", "madeira"]

var p: PlayerController
var surface: int = Surface.GRASS
var wet := 0.0               ## 0..1 piso molhado (chuva, rio)
var slope := 0.0             ## inclinação no sentido do movimento (+ subindo, − descendo), em graus
var steep := 0.0             ## inclinação do chão (graus), qualquer direção
var rough := false           ## chão difícil (pedra, muito íngreme)
var tall_grass := false      ## capim alto (roça no corpo, faz barulho)
var speed_mult := 1.0
var ducking := false
var last_event := &""        ## último evento (para testes e depuração)
var events := 0

var _tick := 0.0
var _stop_t := 0.0           ## deslizando numa parada brusca
var _turn_t := 0.0
var _cool := 0.0             ## espera entre escorregões/tropeços
var _prev_speed := 0.0
var _prev_dir := Vector3.ZERO
var _push_low := 0.0
var _rng := RandomNumberGenerator.new()
## para testes: força o resultado do sorteio (−1 = sorteio normal)
var force_roll := -1.0


func _init(player: PlayerController) -> void:
	p = player
	_rng.randomize()


func slippery() -> float:
	var s := 0.0
	match surface:
		Surface.MUD:
			s = 0.55 + wet * 0.3
		Surface.HARD, Surface.WOOD:
			s = wet * 0.6
		Surface.GRASS:
			s = wet * 0.35 * clampf(steep / 18.0, 0.3, 1.0)
		Surface.SNOW:
			s = 0.25 + clampf(-slope / 25.0, 0.0, 0.4)
		Surface.SAND:
			s = 0.05
	return clampf(s, 0.0, 1.0)


func _roll() -> float:
	return force_roll if force_roll >= 0.0 else _rng.randf()


# ------------------------------------------------------------------ leitura do chão

func sample(direction: Vector3) -> void:
	var wt := WorldTime.instance
	var rain := wt.rain if wt else 0.0
	var indoor := bool(p.get_meta("indoor", false))
	var water: float = p.get("_water_depth")
	var hit := p.get_last_slide_collision()
	var n := Vector3.UP
	var collider: Object = null
	if p.is_on_floor():
		n = p.get_floor_normal()
		if hit:
			collider = hit.get_collider()
	steep = rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
	var flat := Vector3(direction.x, 0, direction.z)
	if flat.length_squared() > 0.001:
		flat = flat.normalized()
		# subindo = a normal aponta contra o rumo
		slope = rad_to_deg(asin(clampf(-n.dot(flat), -1.0, 1.0)))
	else:
		slope = 0.0
	tall_grass = false
	if water > 0.05:
		surface = Surface.WATER
	elif indoor:
		surface = Surface.WOOD
	elif collider is Node and (collider as Node).name != "Ground":
		surface = Surface.WOOD if (collider as Node).name.contains("Wood") or (collider as Node).name.contains("Plank") \
			else Surface.HARD
	else:
		var pos := p.global_position
		var bio := Biomes.sample(pos.x, pos.z)
		tall_grass = bio.a > 0.45
		if pos.y > 112.0 or Biomes.snowland(pos) > 0.45:
			surface = Surface.SNOW
		elif bio.r > 0.45:
			surface = Surface.SAND
		elif bio.g > 0.45:
			surface = Surface.MUD
		elif steep > 30.0:
			surface = Surface.HARD          # encosta de pedra
		elif rain > 0.5 and steep > 6.0:
			surface = Surface.MUD           # terra encharcada
		else:
			surface = Surface.GRASS if _grassy(pos) else Surface.DIRT
		if surface != Surface.GRASS:
			tall_grass = false
	wet = clampf(maxf(rain * (0.0 if indoor else 1.0), 1.0 if water > 0.05 else 0.0), 0.0, 1.0)
	rough = surface == Surface.HARD and steep > 14.0 or steep > 26.0


static var _towns: Array = []


## Ruas das vilas e da cidade são de terra batida (levanta poeira); fora delas, campo.
func _grassy(pos: Vector3) -> bool:
	if _towns.is_empty():
		for st in p.get_tree().get_nodes_in_group("settlements"):
			var n := st as Node3D
			if n:
				_towns.append([n.global_position, float(n.get("radius")) if n.get("radius") != null else 40.0])
	for t: Array in _towns:
		var c: Vector3 = t[0]
		if Vector2(pos.x - c.x, pos.z - c.z).length() < float(t[1]) * 0.9:
			return false
	return true


## Fator de velocidade pelo chão (chamado com a direção desejada).
func compute_speed_mult(sprinting: bool) -> float:
	var m := 1.0
	if slope < -10.0:
		# ladeira abaixo: controla o passo (correndo mais ainda)
		m *= clampf(1.0 + (slope + 10.0) / (60.0 if sprinting else 80.0), 0.6, 1.0)
	elif slope > 8.0:
		m *= clampf(1.0 - (slope - 8.0) / 70.0, 0.62, 1.0)
	match surface:
		Surface.MUD:
			m *= 0.84
		Surface.SNOW:
			m *= 0.86
		Surface.SAND:
			m *= 0.92
	speed_mult = m
	return m


# ------------------------------------------------------------------ a cada passo de física

## Ajusta a velocidade alvo e dispara reações. Devolve [target_velocity, taxa de aceleração].
func update(delta: float, direction: Vector3, strength: float, target: Vector3, rate: float, busy: bool) -> Array:
	_cool = maxf(_cool - delta, 0.0)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.12
		sample(direction if direction.length_squared() > 0.0 else Vector3(p.velocity.x, 0, p.velocity.z))
		compute_speed_mult(p.is_sprinting)
		_check_duck(direction)
	var hv := Vector3(p.velocity.x, 0, p.velocity.z)
	var speed := hv.length()
	var on_floor := p.is_on_floor()
	target *= speed_mult
	if surface == Surface.WATER:
		rate *= 0.55                       # água segura o corpo: arranca e para mais devagar
	# parada brusca: desliza (mais em chão escorregadio)
	if _stop_t > 0.0:
		_stop_t -= delta
		if strength > 0.3 and _stop_t < 0.22:
			_stop_t = 0.0                  # já dá para sair andando
		else:
			target = Vector3.ZERO
			rate = 4.2 * (1.0 - slippery() * 0.5)
	if _turn_t > 0.0:
		_turn_t -= delta
		rate = maxf(rate, 16.0)
	if not busy and on_floor and p.vehicle == null and p.held == null and p.carrying == null:
		# solta o controle correndo -> parada com derrapagem
		if strength < 0.05 and _prev_speed > 4.0 and speed > 3.4 and _stop_t <= 0.0:
			_stop_t = 0.42 + slippery() * 0.25
			if not _maybe_slip(true):
				_event(&"run_stop", 0.3)
		# inverte o rumo correndo -> pivô
		elif strength > 0.6 and speed > 3.8 and direction.length_squared() > 0.0 \
				and direction.dot(hv / speed) < -0.35 and _turn_t <= 0.0:
			_turn_t = 0.3
			if not _maybe_slip(false):
				_event(&"pivot_turn", 0.18)
		# disparada ladeira abaixo em chão escorregadio
		elif p.is_sprinting and speed > 4.5 and slope < -16.0 and _cool <= 0.0:
			_cool = 1.2
			if _roll() < slippery() * 0.35:
				_slip(true)
		# disparada por chão difícil: tropeça às vezes
		elif p.is_sprinting and speed > 4.5 and rough and _cool <= 0.0:
			_cool = 1.0
			if _roll() < 0.06:
				_stumble()
		_check_ledge(direction, strength, speed)
		_check_low_push(direction, strength, delta)
	_prev_speed = speed
	if direction.length_squared() > 0.0:
		_prev_dir = direction
	return [target, rate]


func _event(anim: StringName, busy_part: float) -> float:
	last_event = anim
	events += 1
	var len := p.animator().play_use(anim)
	if len > 0.0 and busy_part > 0.0:
		p.set("_busy", maxf(float(p.get("_busy")), len * busy_part))
	return len


## Parar ou virar em chão escorregadio pode virar escorregão.
func _maybe_slip(stopping: bool) -> bool:
	var s := slippery()
	if s < 0.15 or _cool > 0.0:
		return false
	_cool = 3.0
	var chance := s * (0.55 if stopping else 0.7) * (1.3 if p.is_sprinting else 1.0)
	if _roll() < chance:
		_slip(p.is_sprinting and _roll() < 0.45)
		return true
	return false


func _slip(fall: bool) -> void:
	_cool = 6.0
	var len := _event(&"slip_fall" if fall else &"slip_recover", 1.0 if fall else 0.6)
	if len <= 0.0:
		return
	Sfx.play_3d(&"step_mud" if surface == Surface.MUD else &"land", p.global_position, -2.0)
	Sfx.play_3d(&"player_effort", p.global_position + Vector3.UP * 1.5, -4.0)
	var bc := p.get_node_or_null("BodyCondition")
	if bc and surface == Surface.MUD:
		bc.call("add_mud", 0.45 if fall else 0.12, fall)
	if fall:
		p.stats.stamina = maxf(p.stats.stamina - 10.0, 0.0)
		p.velocity *= 0.3
		GameSettings.vibrate(80, 0.7)
		if p.is_sprinting:
			p.call("_set_sprinting", false)


## O pé enganchou num obstáculo baixo correndo (chamado pelo ObstacleSense).
func trip() -> bool:
	if _cool > 0.0 or p.is_busy():
		return false
	_stumble()
	return true


func _stumble() -> void:
	_cool = 8.0
	_event(&"stumble", 0.55)
	Sfx.play_3d(&"player_effort", p.global_position + Vector3.UP * 1.5, -6.0)
	p.velocity *= 0.55


## Caiu de uma altura média em chão torto: braços abrem para equilibrar.
func on_landed(drop: float) -> void:
	if drop > 0.5 and drop < 2.2 and (rough or steep > 18.0) and _cool <= 0.0 and not p.is_busy():
		_cool = 4.0
		_event(&"balance", 0.0)
	elif drop >= 1.0 and slippery() > 0.4 and _cool <= 0.0 and _roll() < slippery() * 0.4:
		_slip(drop > 1.8)


## Galho/viga na altura da cabeça com espaço embaixo: abaixa e passa.
func _check_duck(direction: Vector3) -> void:
	var was := ducking
	ducking = false
	var hv := Vector3(p.velocity.x, 0, p.velocity.z)
	var fwd := hv.normalized() if hv.length() > 0.4 else direction
	if fwd.length_squared() < 0.01 or not p.is_on_floor() or p.is_crouching and not was:
		if was:
			_end_duck()
		return
	var space := p.get_world_3d().direct_space_state
	var o := p.global_position
	var reach := 0.9
	var head := _ray(space, o + Vector3.UP * 1.62, o + Vector3.UP * 1.62 + fwd * reach)
	var chest := _ray(space, o + Vector3.UP * 1.0, o + Vector3.UP * 1.0 + fwd * (reach + 0.3))
	var knee := _ray(space, o + Vector3.UP * 0.45, o + Vector3.UP * 0.45 + fwd * (reach + 0.3))
	# ainda debaixo do galho: continua abaixado
	var over := _ray(space, o + Vector3.UP * 1.0, o + Vector3.UP * 1.8)
	if (not head.is_empty() and chest.is_empty() and knee.is_empty()) or (was and not over.is_empty()):
		ducking = true
		if not was:
			last_event = &"duck_under"
			events += 1
			p.call("_set_crouching", true)
			if p.is_sprinting:
				p.call("_set_sprinting", false)
	elif was:
		_end_duck()


func _end_duck() -> void:
	p.call("_set_crouching", false)
	# ainda sem espaço para ficar de pé (a borda do galho em cima): tenta de novo no próximo
	ducking = p.is_crouching


## Andando para fora de uma borda de 1 a 3 m: agacha na beirada e salta para baixo.
func _check_ledge(direction: Vector3, strength: float, speed: float) -> void:
	if strength < 0.2 or p.is_sprinting or speed > 4.0 or direction.length_squared() < 0.01 or _cool > 0.0 \
			or p.stair != null or surface == Surface.WATER:
		return
	var space := p.get_world_3d().direct_space_state
	var o := p.global_position
	var ahead := o + direction * 0.55
	var down := _ray(space, ahead + Vector3.UP * 0.4, ahead + Vector3.DOWN * 3.4)
	if down.is_empty():
		return
	var drop := o.y - (down.position as Vector3).y
	if drop < 1.0 or drop > 3.0 or (down.normal as Vector3).y < 0.7:
		return
	# não é rampa: logo à frente dos pés ainda é chão alto?
	var near := _ray(space, o + direction * 0.25 + Vector3.UP * 0.3, o + direction * 0.25 + Vector3.DOWN * 0.4)
	if near.is_empty():
		return
	# caminho livre na frente (nada de parede no meio)
	if not _ray(space, o + Vector3.UP * 0.9, o + Vector3.UP * 0.9 + direction * 1.4).is_empty():
		return
	_cool = 2.0
	var len := _event(&"ledge_drop", 0.0)
	p.set("_busy", 0.32)
	p.set_facing_yaw(atan2(-direction.x, -direction.z))
	var me := p
	p.get_tree().create_timer(0.3, false).timeout.connect(func() -> void:
		if is_instance_valid(me) and me.is_on_floor():
			me.velocity = direction * 2.2 + Vector3.UP * 2.6)
	if len <= 0.0:
		p.set("_busy", 0.0)


## Empurrando contra mureta/cerca baixa um instante: pula sozinho (mesmo salto do botão Pular).
func _check_low_push(direction: Vector3, strength: float, delta: float) -> void:
	var obs := p.obstacles
	if obs == null or strength < 0.5 or direction.length_squared() < 0.01:
		_push_low = 0.0
		return
	if obs.kind == ObstacleSense.Kind.LOW:
		_push_low += delta
		if _push_low > 0.35:
			_push_low = -1.0
			if p.parkour and p.parkour.try_start():
				last_event = &"vault_auto"
				events += 1
	else:
		_push_low = 0.0


func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1 | 128)
	q.exclude = [p.get_rid()]
	return space.intersect_ray(q)
