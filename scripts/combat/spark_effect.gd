class_name SparkEffect
extends CPUParticles3D
## Faíscas de metal (espada no escudo, aparar): riscos brilhantes rápidos + clarão.

static var _mat: StandardMaterial3D


static func spawn(parent: Node, point: Vector3, normal: Vector3, big := false) -> SparkEffect:
	var p := SparkEffect.new()
	parent.add_child(p)
	p.global_position = point
	p.setup(normal, big)
	return p


func setup(normal: Vector3, big: bool) -> void:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.albedo_color = Color(1.0, 0.75, 0.35)
		_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var quad := QuadMesh.new()
	quad.size = Vector2(0.02, 0.09)
	quad.material = _mat
	mesh = quad
	one_shot = true
	explosiveness = 1.0
	amount = 40 if big else 16
	lifetime = 0.35
	direction = normal if normal.length_squared() > 0.01 else Vector3.UP
	spread = 70.0
	initial_velocity_min = 3.0
	initial_velocity_max = 8.0 if big else 5.0
	gravity = Vector3(0, -12, 0)
	damping_min = 2.0
	damping_max = 4.0
	emitting = true
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 3.0 if big else 1.5
	light.omni_range = 3.0
	add_child(light)
	get_tree().create_timer(0.07).timeout.connect(light.queue_free)
	get_tree().create_timer(0.6).timeout.connect(queue_free)
