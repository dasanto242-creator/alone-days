class_name CameraRig
extends Node3D
## Câmera em terceira pessoa: atrás e um pouco acima do ombro.
## Estrutura: CameraRig > Yaw > Pitch > SpringArm3D > Camera3D.
## O SpringArm3D lança uma esfera da cabeça até a câmera e a aproxima quando
## encontra parede ou objeto, então a câmera nunca atravessa o cenário.

@export var follow_sharpness := 18.0
@export var transition_sharpness := 5.0

@export_group("Distância")
@export var outdoor_distance := 3.6
@export var indoor_distance := 2.1
@export var outdoor_shoulder := 0.45
@export var indoor_shoulder := 0.25

@export_group("Ângulos (graus)")
@export var min_pitch := -65.0
@export var max_pitch := 35.0
@export var start_pitch := -14.0

var _target: PlayerController
var _yaw_deg := 0.0
var _pitch_deg := -14.0
var _indoor_count := 0
var _look_idle := 0.0
## Montado (dragão ou cavalo): câmera atrás e acima, volta sozinha para trás da montaria,
## afasta e abre o campo de visão com a velocidade. A montaria informa camera_center(),
## camera_distance(), speed_kmh(), is_flying() e pitch_deg.
var _dragon: Node3D
## Alvo travado: a câmera fica atrás do jogador olhando para o inimigo.
var lock_target: Node3D
var _trauma := 0.0
## Mirando: câmera colada sobre o ombro direito, com zoom (FOV menor) e giro mais fino.
@export var aim_distance := 1.25
@export var aim_shoulder := 0.58
@export var aim_fov := 46.0
var aiming := false
## 0..1: zoom extra da mira (o arco puxado até o fim aproxima a visão).
var aim_zoom := 0.0
var _base_fov := 70.0
var _base_far := 700.0
const INDOOR_FAR := 55.0
## Camada visual do corpo do jogador: some da câmera quando ela encosta na cabeça (parede atrás).
const PLAYER_LAYER := 1 << 10

## Dentro de casa/garagem detectado também sozinho (teto em cima + paredes em volta), além das
## zonas marcadas: _in_k vai de 0 (rua) a 1 (cômodo) devagar, sem pulo de câmera na porta.
var _in_k := 0.0
var _probe_t := 0.0
var _auto_indoor := false
var _ceiling := INF          # altura livre acima do pivô (m)
var _side := 1.0             # ombro: 1 direita, -1 esquerda (troca quando a parede encosta)
var _side_t := 0.0
var _player_hidden := false
## Câmera de dentro da cabine (primeira pessoa no banco do motorista). Liga/desliga no botão
## "Câmera" (tecla V). O olhar é livre (±110° para os lados), e volta para a frente andando.
static var cockpit_active := false
var cockpit := false
var _ck_yaw := 0.0
var _ck_pitch := -6.0
var _ck_idle := 0.0


func toggle_cockpit() -> void:
	cockpit = not cockpit
	_ck_yaw = 0.0
	_ck_pitch = -6.0

@onready var _yaw: Node3D = $Yaw
@onready var _pitch: Node3D = $Yaw/Pitch
@onready var _arm: SpringArm3D = $Yaw/Pitch/SpringArm3D
@onready var _camera: Camera3D = $Yaw/Pitch/SpringArm3D/Camera3D


func _ready() -> void:
	add_to_group("camera_rig")
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_pitch_deg = start_pitch
	_arm.spring_length = outdoor_distance
	_arm.position.x = outdoor_shoulder
	_base_fov = _camera.fov
	_base_far = _camera.far
	_camera.make_current()
	_camera.cull_mask |= PLAYER_LAYER


func set_target(target: PlayerController) -> void:
	if not is_node_ready():
		await ready
	_target = target
	_arm.add_excluded_object(target.get_rid())
	_tag_player_layer.call_deferred(target)
	_yaw_deg = rad_to_deg(target.global_rotation.y)
	global_position = target.global_position + Vector3.UP * target.camera_height


## Pula direto para o jogador (depois de um teletransporte: entrar/sair de caverna).
func snap_to_target() -> void:
	if _target:
		global_position = _target.global_position + Vector3.UP * _target.camera_height
		reset_physics_interpolation()


func set_dragon(d: Node3D) -> void:
	set_mount(d)


func set_mount(d: Node3D) -> void:
	if _dragon and is_instance_valid(_dragon):
		_arm.remove_excluded_object(_dragon.get_rid())
	_dragon = d
	if d:
		_arm.add_excluded_object(d.get_rid())
		_look_idle = 1.0


## Tremor de câmera (impacto): soma "trauma" que some em menos de meio segundo.
func add_shake(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


## Rotação horizontal da câmera, em radianos. O personagem anda relativo a ela.
func get_yaw() -> float:
	return deg_to_rad(_yaw_deg)


func get_pitch_degrees() -> float:
	return _pitch_deg


## Puxão leve da mira (assistência): gira a câmera alguns graus.
func nudge(yaw_degrees: float, pitch_degrees: float) -> void:
	_yaw_deg += yaw_degrees
	_pitch_deg = clampf(_pitch_deg + pitch_degrees, min_pitch, max_pitch)


## Coice da arma: levanta a mira um pouco.
func add_recoil(degrees: float) -> void:
	_pitch_deg = clampf(_pitch_deg + degrees, min_pitch, max_pitch)
	_yaw_deg += randf_range(-0.4, 0.4) * degrees


func enter_indoor() -> void:
	_indoor_count += 1


func exit_indoor() -> void:
	_indoor_count = maxi(_indoor_count - 1, 0)


func is_indoor() -> bool:
	return _indoor_count > 0 or _auto_indoor


## Põe as malhas do personagem também na camada própria (para escondê-lo da câmera colada).
func _tag_player_layer(target: Node) -> void:
	for m in target.find_children("*", "VisualInstance3D", true, false):
		var vi := m as VisualInstance3D
		if vi is GeometryInstance3D and vi.layers == 1:
			vi.layers = PLAYER_LAYER


## Sonda o lugar: teto logo acima e paredes em pelo menos 3 lados = cômodo (sem precisar de zona).
func _probe_room(pivot: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var ex: Array[RID] = []
	if _target:
		ex.append(_target.get_rid())
	var q := PhysicsRayQueryParameters3D.create(pivot, pivot + Vector3.UP * 4.0, 1)
	q.exclude = ex
	var up := space.intersect_ray(q)
	_ceiling = (up.position.y - pivot.y) if not up.is_empty() else INF
	var walls := 0
	if not up.is_empty():
		for i in 6:
			var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 6.0)
			var qw := PhysicsRayQueryParameters3D.create(pivot, pivot + d * 5.0, 1)
			qw.exclude = ex
			if not space.intersect_ray(qw).is_empty():
				walls += 1
	_auto_indoor = _ceiling < 3.2 and walls >= 2


## Ombro livre: se a parede está colada no lado da câmera, ela passa para o outro ombro.
func _pick_shoulder(pivot: Vector3, want: float) -> float:
	var space := get_world_3d().direct_space_state
	var right := _yaw.global_basis.x
	var ex: Array[RID] = []
	if _target:
		ex.append(_target.get_rid())
	var free := func(dir: float) -> float:
		var q := PhysicsRayQueryParameters3D.create(pivot, pivot + right * dir * (want + 0.3), 1)
		q.exclude = ex
		var h := space.intersect_ray(q)
		return want if h.is_empty() else maxf(pivot.distance_to(h.position) - 0.3, 0.0)
	var mine: float = free.call(_side)
	if mine < want * 0.5 and _side_t <= 0.0:
		var other: float = free.call(-_side)
		if other > mine + 0.1:
			_side = -_side
			_side_t = 1.5
			mine = other
	return mine


func _process(delta: float) -> void:
	Prof.begin(&"camera_rig")
	_process_impl(delta)
	Prof.end(&"camera_rig")


func _process_impl(delta: float) -> void:
	var look := TouchInput.consume_look() * GameSettings.look_sensitivity * (0.5 if aiming else 1.0)
	if GameSettings.invert_y:
		look.y = -look.y
	_yaw_deg = wrapf(_yaw_deg - look.x, -180.0, 180.0)
	_pitch_deg = clampf(_pitch_deg - look.y, min_pitch, max_pitch)
	cockpit_active = cockpit and _dragon != null and is_instance_valid(_dragon) and _dragon.has_method("cockpit_eye")
	if cockpit_active:
		_cockpit_process(look, delta)
		return
	if not global_basis.is_equal_approx(Basis()):
		global_basis = Basis()
	if _dragon and is_instance_valid(_dragon):
		_look_idle = 0.0 if look.length_squared() > 0.0001 else _look_idle + delta
		var flying: bool = _dragon.is_flying()
		var spd: float = _dragon.speed_kmh() / 3.6
		if _look_idle > 0.6 and (flying or spd > 0.5):
			var behind: float = rad_to_deg(_dragon.global_rotation.y)
			var rate := 2.2 if flying else 1.2
			_yaw_deg = rad_to_deg(lerp_angle(deg_to_rad(_yaw_deg), deg_to_rad(behind), 1.0 - exp(-rate * delta)))
			var want: float = (-12.0 - _dragon.pitch_deg * 0.45) if flying else -14.0
			_pitch_deg = lerpf(_pitch_deg, want, 1.0 - exp(-rate * delta))
	if lock_target and is_instance_valid(lock_target) and _target and _dragon == null:
		var to := lock_target.global_position - _target.global_position
		to.y = 0.0
		if to.length() > 0.3:
			var want_yaw := rad_to_deg(atan2(-to.x, -to.z))
			_yaw_deg = rad_to_deg(lerp_angle(deg_to_rad(_yaw_deg), deg_to_rad(want_yaw), 1.0 - exp(-7.0 * delta)))
			_pitch_deg = lerpf(_pitch_deg, -13.0, 1.0 - exp(-4.0 * delta))
	_yaw.rotation.y = deg_to_rad(_yaw_deg)
	_pitch.rotation.x = deg_to_rad(_pitch_deg)
	# tremor
	_trauma = maxf(_trauma - delta * 2.4, 0.0)
	var sh := _trauma * _trauma
	_camera.h_offset = randf_range(-1.0, 1.0) * 0.12 * sh
	_camera.v_offset = randf_range(-1.0, 1.0) * 0.1 * sh

	if _dragon and is_instance_valid(_dragon):
		var spd2: float = _dragon.speed_kmh() / 3.6
		var dgoal: Vector3 = _dragon.camera_center()
		global_position = global_position.lerp(dgoal, 1.0 - exp(-10.0 * delta))
		var td := 1.0 - exp(-3.0 * delta)
		_arm.spring_length = lerpf(_arm.spring_length, _dragon.camera_distance() + clampf(spd2 * 0.18, 0.0, 6.0), td)
		_arm.position.x = lerpf(_arm.position.x, 0.0, td)
		_camera.fov = lerpf(_camera.fov, _base_fov + clampf((spd2 - 10.0) * 0.45, 0.0, 14.0), td)
		_camera.near = 0.05
		return

	if _target:
		var goal := _target.get_global_transform_interpolated().origin + Vector3.UP * _target.camera_height
		global_position = global_position.lerp(goal, 1.0 - exp(-follow_sharpness * delta))

	var t := 1.0 - exp(-transition_sharpness * delta)
	_probe_t -= delta
	_side_t -= delta
	if _probe_t <= 0.0:
		_probe_t = 0.2
		_probe_room(global_position)
	var indoor := is_indoor()
	_in_k = move_toward(_in_k, 1.0 if indoor else 0.0, delta * 1.6)
	# dentro de casa/taverna não precisa desenhar o mundo lá fora (paredes tapam; pela porta a
	# rua de perto continua aparecendo): corta o plano de fundo e o celular respira
	_camera.far = INDOOR_FAR if indoor else _base_far
	var dist := lerpf(outdoor_distance, indoor_distance, _in_k)
	var shoulder := lerpf(outdoor_shoulder, indoor_shoulder, _in_k)
	var fov := _base_fov + 8.0 * _in_k        # lente um pouco mais aberta para ver o cômodo
	# teto baixo: a câmera não sobe acima dele (olhar muito de cima batia no forro e colava na cabeça)
	if _ceiling < 3.5 and _dragon == null:
		var room := maxf(_ceiling - 0.3, 0.15)
		var max_down := rad_to_deg(asin(clampf(room / maxf(dist, 0.5), 0.0, 1.0)))
		if -_pitch_deg > max_down:
			_pitch_deg = lerpf(_pitch_deg, -max_down, 1.0 - exp(-8.0 * delta))
			_pitch.rotation.x = deg_to_rad(_pitch_deg)
	if aiming:
		t = 1.0 - exp(-12.0 * delta)  # entrar/sair da mira é rápido
		dist = aim_distance
		shoulder = aim_shoulder
		fov = aim_fov - aim_zoom * 9.0   # arco bem puxado: aproxima mais
	_arm.spring_length = lerpf(_arm.spring_length, dist, t)
	var sh_free := _pick_shoulder(global_position, shoulder)
	_arm.position.x = lerpf(_arm.position.x, sh_free * _side, t)
	_camera.fov = lerpf(_camera.fov, fov, t)
	_camera.near = lerpf(0.05, 0.03, _in_k)
	# câmera encostada na cabeça (canto da parede): esconde o corpo em vez de mostrar o rosto por dentro
	var head_d := _camera.global_position.distance_to(global_position)
	var hide := head_d < 0.55
	if hide != _player_hidden:
		_player_hidden = hide
		if hide:
			_camera.cull_mask &= ~PLAYER_LAYER
		else:
			_camera.cull_mask |= PLAYER_LAYER



## Primeira pessoa no banco: a câmera fica nos olhos do motorista (cabeça do personagem, um
## pouco à frente para não ver o próprio rosto), presa à caminhonete (balança junto).
func _cockpit_process(look: Vector2, delta: float) -> void:
	var eye: Transform3D = _dragon.cockpit_eye()
	_ck_idle = 0.0 if look.length_squared() > 0.0001 else _ck_idle + delta
	_ck_yaw = clampf(_ck_yaw - look.x, -110.0, 110.0)
	_ck_pitch = clampf(_ck_pitch - look.y, -42.0, 30.0)
	if _ck_idle > 1.5 and float(_dragon.speed_kmh()) > 8.0:
		_ck_yaw = lerpf(_ck_yaw, 0.0, 1.0 - exp(-1.5 * delta))
		_ck_pitch = lerpf(_ck_pitch, -6.0, 1.0 - exp(-1.5 * delta))
	global_transform = eye
	_yaw.rotation.y = deg_to_rad(_ck_yaw)
	_pitch.rotation.x = deg_to_rad(_ck_pitch)
	_arm.spring_length = 0.0
	_arm.position.x = 0.0
	_camera.fov = lerpf(_camera.fov, 74.0, 1.0 - exp(-6.0 * delta))
	_camera.near = 0.02
	_camera.far = _base_far
	_trauma = maxf(_trauma - delta * 2.4, 0.0)
	_camera.h_offset = randf_range(-1.0, 1.0) * 0.03 * _trauma
	_camera.v_offset = randf_range(-1.0, 1.0) * 0.03 * _trauma
