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


func set_target(target: PlayerController) -> void:
	if not is_node_ready():
		await ready
	_target = target
	_arm.add_excluded_object(target.get_rid())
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
	return _indoor_count > 0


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
		return

	if _target:
		var goal := _target.get_global_transform_interpolated().origin + Vector3.UP * _target.camera_height
		global_position = global_position.lerp(goal, 1.0 - exp(-follow_sharpness * delta))

	var t := 1.0 - exp(-transition_sharpness * delta)
	var indoor := is_indoor()
	# dentro de casa/taverna não precisa desenhar o mundo lá fora (paredes tapam; pela porta a
	# rua de perto continua aparecendo): corta o plano de fundo e o celular respira
	_camera.far = INDOOR_FAR if indoor else _base_far
	var dist := indoor_distance if indoor else outdoor_distance
	var shoulder := indoor_shoulder if indoor else outdoor_shoulder
	var fov := _base_fov
	if aiming:
		t = 1.0 - exp(-12.0 * delta)  # entrar/sair da mira é rápido
		dist = aim_distance
		shoulder = aim_shoulder
		fov = aim_fov - aim_zoom * 9.0   # arco bem puxado: aproxima mais
	_arm.spring_length = lerpf(_arm.spring_length, dist, t)
	_arm.position.x = lerpf(_arm.position.x, shoulder, t)
	_camera.fov = lerpf(_camera.fov, fov, t)
