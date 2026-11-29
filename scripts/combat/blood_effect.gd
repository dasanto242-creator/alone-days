class_name BloodEffect
extends CPUParticles3D
## Respingo de sangue curto (gotas que caem com a gravidade) no ponto do golpe.

static var _mat: StandardMaterial3D


static func spawn(parent: Node, point: Vector3, dir: Vector3) -> BloodEffect:
	var p := BloodEffect.new()
	parent.add_child(p)
	p.global_position = point
	p.setup(dir)
	return p


func setup(dir: Vector3) -> void:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.32, 0.015, 0.01)
		_mat.roughness = 0.3
		_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(0.028, 0.028)
	quad.material = _mat
	mesh = quad
	one_shot = true
	explosiveness = 0.95
	amount = 26
	lifetime = 0.9
	direction = (dir + Vector3.UP * 0.6).normalized()
	spread = 38.0
	initial_velocity_min = 1.2
	initial_velocity_max = 3.4
	gravity = Vector3(0, -9.8, 0)
	scale_amount_min = 0.5
	scale_amount_max = 1.6
	emitting = true
	get_tree().create_timer(1.2).timeout.connect(queue_free)
