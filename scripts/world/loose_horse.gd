extends StaticBody3D
## Cavalo fugido: galopa em volta da vila assustado; chegue perto devagar e "Segurar".

var center := Vector3.ZERO
var life: Node
var _a := 0.0
var _r := 16.0
var _anim: AnimationPlayer
var _caught := false


func _ready() -> void:
	collision_layer = 4
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.2, 1.8, 2.4)
	cs.shape = bs
	cs.position.y = 1.0
	add_child(cs)
	_anim = find_child("AnimationPlayer", true, false) as AnimationPlayer
	_a = randf() * TAU
	_play("gallop")


func _play(kind: String) -> void:
	if _anim == null:
		return
	for a in _anim.get_animation_list():
		if String(a).ends_with(kind):
			_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
			_anim.play(a, 0.3)
			return


func _process(delta: float) -> void:
	if _caught:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var speed := 0.32
	if player and player.global_position.distance_to(global_position) < 7.0:
		speed = 0.5   # se assusta com quem chega perto
	_a += delta * speed
	var p := center + Vector3(cos(_a) * _r, 0, sin(_a) * _r * 0.7)
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 30.0, p + Vector3.DOWN * 30.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		p.y = (hit.position as Vector3).y
	var dir := p - global_position
	global_position = p
	if dir.length() > 0.001:
		rotation.y = atan2(-dir.x, -dir.z)
	if Time.get_ticks_msec() % 600 < 20:
		Sfx.play_3d(&"hoof", global_position, -8.0)


func get_interaction_prompt() -> String:
	return "Segurar" if not _caught else ""


func get_interaction_name() -> String:
	return "Cavalo fugido"


func interact(_actor: Node) -> void:
	if _caught:
		return
	_caught = true
	_play("idle")
	if life:
		life.horse_caught()
