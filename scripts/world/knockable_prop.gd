class_name KnockableProp
extends RigidBody3D
## Objeto pequeno solto nas vilas (v0.9): balde, cesto, pote de barro, banquinho, barrilete.
## Fica dormindo (custo zero de física) até alguém esbarrar, golpear ou flechar:
##   - leve (cesto, balde) voa/rola longe; pesado (barrilete) mal sai do lugar — o empurrão vira
##     variação de velocidade proporcional a 4/massa;
##   - pote de barro quebra com golpe/flecha ou esbarrão forte (cacos se espalham e somem);
##   - madeira bate e rola com som de madeira, sem atravessar paredes nem chão (física de verdade).
## Montado por tools/world_places.gd (loose_props) com malha e forma próprias.

const MASS := {"bucket": 3.0, "basket": 1.5, "pot": 5.0, "stool": 4.0, "keg": 14.0}

@export var kind := "bucket"
@export var breakable := false

var knocks := 0
var broken := false
var _cool := 0.0


func _ready() -> void:
	add_to_group("knockables")
	mass = MASS.get(kind, 3.0)
	can_sleep = true
	continuous_cd = false
	linear_damp = 0.4
	angular_damp = 0.8
	if physics_material_override == null:
		var pm := PhysicsMaterial.new()
		pm.friction = 0.8
		pm.bounce = 0.05 if kind != "pot" else 0.0
		physics_material_override = pm
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	_cool -= delta
	if _cool <= 0.0:
		set_physics_process(false)


## Quem andou (move_and_slide) e encostou em objeto solto empurra ele (moradores, bandidos).
static func push_from(body: CharacterBody3D, speed: float) -> void:
	if speed < 0.5:
		return
	for i in body.get_slide_collision_count():
		var sc := body.get_slide_collision(i)
		var o := sc.get_collider()
		if o is KnockableProp:
			(o as KnockableProp).knock(-sc.get_normal(), speed, false, sc.get_position())


## Empurrão/golpe: dir = direção, speed = velocidade de quem bateu (m/s), hard = golpe/flecha.
func knock(dir: Vector3, speed: float, hard := false, at := Vector3.INF) -> void:
	if broken or _cool > 0.0:
		return
	_cool = 0.25
	set_physics_process(true)
	knocks += 1
	if breakable and (hard or speed > 4.5):
		shatter(dir)
		return
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD
	var dv := speed * clampf(4.0 / mass, 0.12, 1.1) * (1.4 if hard else 0.8)
	var impulse := (flat * dv + Vector3.UP * dv * 0.35) * mass
	var off := Vector3.ZERO if at == Vector3.INF else (at - global_position).limit_length(0.4)
	sleeping = false
	apply_impulse(impulse, off + Vector3.UP * 0.15)
	apply_torque_impulse(flat.cross(Vector3.UP) * -dv * mass * 0.12)
	Sfx.play_3d(&"prop_tumble" if speed > 2.0 or hard else &"wood_knock", global_position, -6.0 if not hard else -2.0)


## Pote de barro: quebra em cacos que se espalham e somem.
func shatter(dir: Vector3) -> void:
	broken = true
	Sfx.play_3d(&"pot_break", global_position, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.36, 0.22)
	mat.roughness = 0.9
	for k in 6:
		var shard := RigidBody3D.new()
		shard.mass = 0.3
		shard.collision_layer = 0
		shard.collision_mask = 1
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.1, 0.03, 0.08)
		cs.shape = bs
		shard.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = bs.size
		mi.mesh = bm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shard.add_child(mi)
		get_parent().add_child(shard)
		shard.global_position = global_position + Vector3(randf_range(-0.12, 0.12), 0.15 + k * 0.04, randf_range(-0.12, 0.12))
		shard.apply_central_impulse((dir * 0.6 + Vector3(randf_range(-1, 1), randf_range(0.6, 1.4), randf_range(-1, 1))) * 0.5)
		shard.apply_torque_impulse(Vector3(randf(), randf(), randf()) * 0.05)
		shard.get_tree().create_timer(12.0, false).timeout.connect(shard.queue_free)
	queue_free()
