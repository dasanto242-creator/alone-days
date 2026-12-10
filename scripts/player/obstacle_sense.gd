class_name ObstacleSense
extends RefCounted
## O personagem "enxerga" o que está logo à frente e ao lado enquanto anda (v0.7):
##
##   PAREDE (bloqueio largo, de frente)  — andando: freia antes de encostar, põe as mãos na parede
##       (wall_touch) e fica parado olhando para ela (nada de andar no lugar); correndo: braços na
##       frente e recua com o impacto (wall_bump); em disparada: impacto forte (wall_bump_hard).
##       Depois de reagir, empurrar de novo contra a mesma parede só mantém ele parado.
##   ESTREITO (árvore, coluna, poste)    — tem espaço de um lado: desvia sozinho para esse lado.
##   BAIXO (cerca, caixote, mureta)      — correndo e dá para saltar (o parkour do jogo): salta;
##       andando: para na frente (o botão de pular continua saltando/escalando).
##   PERTO DE PAREDE/ÁRVORE NO CAMINHO   — afasta um pouco o corpo e tomba o ombro para o lado.
## Parede em ângulo continua deslizando como antes (a física resolve). Só usa raios curtos e
## roda no máximo a cada quadro de física em que o jogador está se movendo no chão.

const MASK := 1 | 128
const CHEST := 1.05
const KNEE := 0.38
const SIDE := 0.3
const REACT_CD := 1.2

enum Kind { CLEAR, WALL, NARROW, LOW }

var player: PlayerController
## Último resultado (para o HUD/testes): Kind e a distância até a face.
var kind := Kind.CLEAR
var face_dist := INF
var last_reaction := &""
var squeeze := 0.0          # -1..1: obstáculo à esquerda (+) / direita (-) bem perto
var reactions := 0

var _cd := 0.0
var _blocked_dir := Vector3.ZERO
var _steer := 0.0


func _init(p: PlayerController) -> void:
	player = p


func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, MASK, [player.get_rid()])
	return space.intersect_ray(q)


## Recebe a direção pedida (normalizada, no chão) e a velocidade-alvo; devolve a velocidade-alvo
## ajustada (desvio, freio ou zero) e dispara as reações quando é o caso.
func adjust(direction: Vector3, target: Vector3, delta: float) -> Vector3:
	_cd = maxf(_cd - delta, 0.0)
	squeeze = lerpf(squeeze, 0.0, 1.0 - exp(-6.0 * delta))
	var speed := target.length()
	if speed < 0.3 or direction.length_squared() < 0.5 or not player.is_on_floor():
		kind = Kind.CLEAR
		face_dist = INF
		_steer = lerpf(_steer, 0.0, 1.0 - exp(-8.0 * delta))
		return target
	var space := player.get_world_3d().direct_space_state
	var o := player.global_position
	var right := direction.cross(Vector3.UP).normalized()
	var reach := 0.42 + clampf(speed * 0.22, 0.2, 1.5)
	var c := _ray(space, o + Vector3.UP * CHEST, o + Vector3.UP * CHEST + direction * reach)
	var k := _ray(space, o + Vector3.UP * KNEE, o + Vector3.UP * KNEE + direction * reach)
	var l := _ray(space, o + Vector3.UP * CHEST - right * SIDE, o + Vector3.UP * CHEST - right * SIDE + direction * reach)
	var r := _ray(space, o + Vector3.UP * CHEST + right * SIDE, o + Vector3.UP * CHEST + right * SIDE + direction * reach)
	_side_check(space, o, direction, right)
	var front: Dictionary = c if not c.is_empty() else k
	if front.is_empty() and l.is_empty() and r.is_empty():
		kind = Kind.CLEAR
		face_dist = INF
		_blocked_dir = Vector3.ZERO
		_steer = lerpf(_steer, 0.0, 1.0 - exp(-8.0 * delta))
		return _apply_steer(direction, target)
	if not front.is_empty():
		var n: Vector3 = front.normal
		var head_on := -Vector3(n.x, 0, n.z).normalized().dot(direction)
		face_dist = ((front.position as Vector3) - o).dot(direction)
		if absf(n.y) > 0.6:
			# rampa ou degrau: o passo/escada resolve
			kind = Kind.CLEAR
			return target
		if c.is_empty() and not k.is_empty():
			# só na altura dos joelhos: obstáculo baixo
			kind = Kind.LOW
			if speed > 2.4 and face_dist < 1.0 and _cd <= 0.0 and player.parkour.try_start():
				last_reaction = &"vault"
				_cd = REACT_CD
				return target
			# em disparada, baixo demais para pular e alto demais para passar: o pé engancha
			if speed > 4.3 and face_dist < 0.8 and _cd <= 0.0 and player.locomotion and player.locomotion.trip():
				last_reaction = &"stumble"
				reactions += 1
				_cd = REACT_CD
				return target * 0.25
			if face_dist < 0.5:
				return target * 0.0
			return target * clampf((face_dist - 0.35) / 0.6, 0.25, 1.0)
		var lh := not l.is_empty()
		var rh := not r.is_empty()
		if head_on > 0.55 and not (lh and rh):
			# estreito (poste, tronco, quina): vai para o lado livre. Só o raio do meio bateu =
			# coisa fina na frente: passa pelo lado mais perto da borda dela.
			var side := 1.0
			if lh != rh:
				side = 1.0 if lh else -1.0
			else:
				var off := ((front.position as Vector3) - o).dot(right)
				side = -1.0 if off > 0.0 else 1.0
			if not _side_free(space, o, direction, right, side) and lh == rh:
				side = -side
			if _side_free(space, o, direction, right, side):
				kind = Kind.NARROW
				var want := side * clampf(1.2 - face_dist / reach, 0.35, 1.0)
				_steer = lerpf(_steer, want, 1.0 - exp(-10.0 * delta))
				return _apply_steer(direction, target)
		if head_on > 0.72:
			kind = Kind.WALL
			return _wall(direction, target, speed, n)
		kind = Kind.CLEAR   # parede em ângulo: desliza
		return target
	# só um dos lados bateu (quina de parede, galho de árvore na lateral): afasta um pouco
	kind = Kind.NARROW
	var away := 1.0 if not l.is_empty() else -1.0
	_steer = lerpf(_steer, away * 0.45, 1.0 - exp(-8.0 * delta))
	return _apply_steer(direction, target)


func _apply_steer(direction: Vector3, target: Vector3) -> Vector3:
	if absf(_steer) < 0.02:
		return target
	return target.rotated(Vector3.UP, -_steer * 0.65)


## Há espaço livre para passar do lado `side` (+1 direita, -1 esquerda)?
func _side_free(space: PhysicsDirectSpaceState3D, o: Vector3, d: Vector3, right: Vector3, side: float) -> bool:
	var from := o + Vector3.UP * CHEST + right * side * 0.65
	return _ray(space, o + Vector3.UP * CHEST, from).is_empty() and _ray(space, from, from + d * 1.0).is_empty()


func _side_check(space: PhysicsDirectSpaceState3D, o: Vector3, d: Vector3, right: Vector3) -> void:
	for side: float in [-1.0, 1.0]:
		var a := o + Vector3.UP * 1.3
		var hit := _ray(space, a, a + right * side * 0.55 + d * 0.15)
		if not hit.is_empty():
			var dist := ((hit.position as Vector3) - a).length()
			squeeze = clampf(squeeze - side * (0.55 - dist) * 3.0, -1.0, 1.0)


func _wall(direction: Vector3, target: Vector3, speed: float, _n: Vector3) -> Vector3:
	var same := _blocked_dir != Vector3.ZERO and _blocked_dir.dot(direction) > 0.75
	if same:
		return Vector3.ZERO   # já reagiu a essa parede: fica parado (não anda no lugar)
	var hv := Vector2(player.velocity.x, player.velocity.z).length()
	if hv > 4.6 and face_dist < 0.75 and _cd <= 0.0:
		_react(&"wall_bump_hard", direction, 3.2, 12.0, 0.45)
		return Vector3.ZERO
	if hv > 2.3 and face_dist < 0.62 and _cd <= 0.0:
		_react(&"wall_bump", direction, 2.0, 5.0, 0.25)
		return Vector3.ZERO
	if face_dist < 0.48:
		if hv > 0.12 and _cd <= 0.0:
			_react(&"wall_touch", direction, 0.0, 0.0, 0.0)
		_blocked_dir = direction
		return Vector3.ZERO
	# chegando na parede andando: freia aos poucos
	return target * clampf((face_dist - 0.42) / 0.55, 0.15, 1.0)


func _react(anim: StringName, direction: Vector3, knock: float, stamina: float, shake: float) -> void:
	_cd = REACT_CD
	_blocked_dir = direction
	last_reaction = anim
	reactions += 1
	var len := player.animator().play_use(anim)
	player.set("_busy", maxf(len * (0.75 if anim == &"wall_touch" else 0.85), 0.3))
	player.velocity.x = -direction.x * knock
	player.velocity.z = -direction.z * knock
	if stamina > 0.0:
		player.stats.spend_stamina(stamina)
	if player.is_sprinting:
		player.call("_set_sprinting", false)
	if shake > 0.0 and player.camera_rig():
		player.camera_rig().add_shake(shake)
	Sfx.play_3d(&"wood_knock" if anim == &"wall_touch" else &"land", player.global_position + Vector3.UP * 1.2 + direction * 0.4,
		-8.0 if anim == &"wall_touch" else -2.0, 0.08)
	if anim != &"wall_touch":
		Sfx.play_3d(&"player_effort", player.global_position + Vector3.UP * 1.6, -6.0, 0.1)
