extends Node3D
## Galinhas e vacas da fazenda: andam devagar dentro do cercado, param, ciscam/pastam. Simples e
## barato (só anima com o jogador perto). Os filhos são os bichos (montados por land_gen).

@export var half := Vector2(1.6, 1.4)
@export var speed := 0.35
@export var graze_bone := "Head"

var _goal: Array = []
var _wait: Array = []
var _phase: Array = []
var _player: Node3D


func _ready() -> void:
	for i in get_child_count():
		_goal.append(Vector3.ZERO)
		_wait.append(randf_range(0.5, 4.0))
		_phase.append(randf() * TAU)


func _physics_process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	if _player.global_position.distance_to(global_position) > 55.0:
		return
	for i in get_child_count():
		var a := get_child(i) as Node3D
		var head := a.get_node_or_null(graze_bone) as Node3D
		_phase[i] = float(_phase[i]) + delta
		if float(_wait[i]) > 0.0:
			_wait[i] = float(_wait[i]) - delta
			# parado: cisca/pasta (cabeça abaixa e levanta)
			if head:
				head.rotation.x = lerpf(head.rotation.x, 0.9 if sin(float(_phase[i]) * (5.0 if speed > 0.3 else 0.8)) > 0.2 else 0.0, 1.0 - exp(-8.0 * delta))
			if float(_wait[i]) <= 0.0:
				_goal[i] = Vector3(randf_range(-half.x, half.x), 0, randf_range(-half.y, half.y))
			continue
		var to: Vector3 = (_goal[i] as Vector3) - a.position
		to.y = 0.0
		if head:
			head.rotation.x = lerpf(head.rotation.x, 0.0, 1.0 - exp(-6.0 * delta))
		if to.length() < 0.1:
			_wait[i] = randf_range(2.0, 7.0)
			continue
		var dir := to.normalized()
		a.rotation.y = lerp_angle(a.rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-5.0 * delta))
		a.position += dir * speed * delta
		a.position.y = absf(sin(float(_phase[i]) * 9.0)) * 0.015
