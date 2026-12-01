class_name BanditCamp
extends Node3D
## Acampamento de bandidos: mantém poucos vivos em volta da fogueira (custo previsível no
## celular). Pontos de nascimento = filhos Marker3D. Corpos somem depois de um tempo, sempre
## longe do jogador, e outro bandido chega mais tarde.

const BANDIT_SCENE := "res://scenes/characters/bandit.tscn"

@export var max_alive := 3
@export var respawn_delay := 150.0
@export var corpse_time := 60.0
@export var min_player_distance := 30.0
@export_range(0.0, 1.0) var skill := 0.5
## Chefe (o primeiro a nascer): vida, escala e nome; 0 = bandido comum. Não renasce.
@export var boss_health := 0.0
@export var boss_scale := 1.0
@export var boss_name := ""
## Acampamento que some (eventos): não renasce ninguém.
@export var no_respawn := false
var _boss_spawned := false

var _scene: PackedScene
var _mine: Array[Bandit] = []
var _dead_since := {}
var _respawn_timer := 0.0
var _check_timer := 0.0


func _ready() -> void:
	add_to_group("bandit_camps")
	_scene = load(BANDIT_SCENE)
	var points := _points()
	for i in mini(max_alive, points.size()):
		var b := _spawn_at(points[i].global_position, skill + (0.15 if i == 0 else 0.0))
		if i == 0 and boss_health > 0.0:
			_make_boss(b)


func _make_boss(b: Bandit) -> void:
	_boss_spawned = true
	b.max_health = boss_health
	b.health = boss_health
	b.damage *= 1.6
	b.set_meta("boss", boss_name)
	b.ready.connect(func() -> void:
		(b.get_node("Visual") as Node3D).scale = Vector3.ONE * boss_scale)


func _process(delta: float) -> void:
	Prof.begin(&"bandit_camp")
	_process_impl(delta)
	Prof.end(&"bandit_camp")


func _process_impl(delta: float) -> void:
	_check_timer -= delta
	if _check_timer > 0.0:
		return
	_check_timer = 2.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var alive := 0
	for b in _mine.duplicate():
		if not is_instance_valid(b):
			_mine.erase(b)
			continue
		if not b.is_dead():
			alive += 1
			continue
		_dead_since[b] = _dead_since.get(b, 0.0) + 2.0
		if _dead_since[b] > corpse_time and _far_from(player, b.global_position):
			_dead_since.erase(b)
			_mine.erase(b)
			b.queue_free()
	if alive < max_alive and not no_respawn and boss_health <= 0.0:
		_respawn_timer += 2.0
		if _respawn_timer >= respawn_delay:
			var candidates := _points().filter(func(p: Node3D) -> bool: return _far_from(player, p.global_position))
			if not candidates.is_empty():
				_spawn_at((candidates.pick_random() as Node3D).global_position, skill)
				_respawn_timer = 0.0
	else:
		_respawn_timer = 0.0


func _spawn_at(at: Vector3, s: float) -> Bandit:
	var b := _scene.instantiate() as Bandit
	b.skill = clampf(s, 0.0, 1.0)
	b.position = at + Vector3(randf_range(-0.8, 0.8), 0.05, randf_range(-0.8, 0.8))
	get_parent().add_child.call_deferred(b)
	_mine.append(b)
	return b


func alive_count() -> int:
	return _mine.filter(func(b: Bandit) -> bool: return is_instance_valid(b) and not b.is_dead()).size()


func _points() -> Array:
	return get_children().filter(func(n: Node) -> bool: return n is Marker3D)


func _far_from(player: Node3D, at: Vector3) -> bool:
	return player == null or player.global_position.distance_to(at) >= min_player_distance
