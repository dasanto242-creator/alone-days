extends Node3D
## Cavaleiro de passagem: cavalo a trote pela estrada com um viajante montado. Some quando
## passa longe do jogador.

const HORSE := "res://assets/models/horse/horse.glb"
const VILLAGER := "res://scenes/characters/villager.tscn"
## Assento na sela (local do modelo do cavalo, que olha para +Z)
const SEAT := Vector3(0.0, 1.78, 0.33)

@export var route := PackedVector3Array()
@export var start_index := 0
@export var speed := 4.2

var _i := 0
var _anim: AnimationPlayer
var _model: Node3D


func _ready() -> void:
	_i = clampi(start_index, 0, maxi(route.size() - 2, 0))
	if route.size() > 0:
		global_position = route[_i]
	_model = (Preloader.get_res(HORSE) as PackedScene).instantiate() as Node3D
	add_child(_model)
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim:
		for a in _anim.get_animation_list():
			if String(a).ends_with("trot"):
				_anim.play(a)
	var v := (Preloader.get_res(VILLAGER) as PackedScene).instantiate() as Node3D
	v.set("role", Villager.Role.ESCORT)
	v.process_mode = Node.PROCESS_MODE_DISABLED
	(v as CollisionObject3D).collision_layer = 0
	add_child(v)
	v.position = SEAT - Vector3(0, 0.95, 0)
	var vis := v.get_node("Visual") as Node3D
	vis.rotation.y = PI
	vis.process_mode = Node.PROCESS_MODE_ALWAYS
	var anim := vis as SurvivorAnimator
	anim.ready.connect(func() -> void:
		anim.set_riding_horse(true)
		anim.set_horse_gait(1.0))
	if anim.is_node_ready():
		anim.set_riding_horse(true)
		anim.set_horse_gait(1.0)


func _process(delta: float) -> void:
	Prof.begin(&"rider")
	_process_impl(delta)
	Prof.end(&"rider")


func _process_impl(delta: float) -> void:
	if route.size() < 2 or _i >= route.size() - 1:
		queue_free()
		return
	var target := route[_i + 1]
	var to := target - global_position
	var step := speed * delta
	if to.length() <= step:
		global_position = target
		_i += 1
	else:
		global_position += to.normalized() * step
	var f := Vector3(to.x, 0, to.z)
	if f.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-f.x, -f.z), 1.0 - exp(-4.0 * delta))   # o cavalo olha para -Z
	if Time.get_ticks_msec() % 700 < 20:
		Sfx.play_3d(&"hoof", global_position, -10.0)
