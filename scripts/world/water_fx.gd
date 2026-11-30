class_name WaterFX
extends Node3D
## Respingos de água (partículas curtas). Tipos:
## - "step": pé entrando na água (gotinhas);   - "run": correndo no rio (leque para a frente);
## - "land": caiu/pulou na água (coroa grande + névoa);  - "arrow": flecha (coluna fina que sobe
##   e cai + gotinhas em volta);  - "spray": névoa levantada pelo vento das asas do dragão;
## - drip(): gotas pingando das pernas por alguns segundos depois de sair do rio.

static var _drop_mat: StandardMaterial3D
static var _mist_mat: StandardMaterial3D
static var _fade: Gradient


static func _materials() -> void:
	if _drop_mat:
		return
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.85))
	tex.gradient = g
	tex.width = 32
	tex.height = 32
	_drop_mat = StandardMaterial3D.new()
	_drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_drop_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_drop_mat.vertex_color_use_as_albedo = true
	_drop_mat.albedo_texture = tex
	_drop_mat.albedo_color = Color(0.86, 0.93, 0.96, 0.9)
	_drop_mat.roughness = 0.15
	_drop_mat.emission_enabled = true
	_drop_mat.emission = Color(0.25, 0.3, 0.32)
	_mist_mat = _drop_mat.duplicate() as StandardMaterial3D
	_mist_mat.albedo_color = Color(0.9, 0.94, 0.95, 0.13)
	_mist_mat.emission = Color(0.12, 0.14, 0.15)
	_fade = Gradient.new()
	_fade.set_color(0, Color(1, 1, 1, 1))
	_fade.set_color(1, Color(1, 1, 1, 0))


static func spawn(parent: Node, point: Vector3, kind: String, dir := Vector3.ZERO, strength := 1.0) -> WaterFX:
	_materials()
	var fx := WaterFX.new()
	fx.name = "WaterFX"
	parent.add_child(fx)
	fx.global_position = point
	var h := Vector3(dir.x, 0.0, dir.z)
	h = h.normalized() if h.length_squared() > 0.0001 else Vector3.ZERO
	match kind:
		"step":
			fx._drops(int(10 * strength), Vector3.UP + h * 0.4, 50.0, 0.7, 1.7, 0.02, 0.045, 0.55)
		"run":
			fx._drops(int(24 * strength), Vector3.UP * 0.8 + h, 40.0, 1.6, 3.4, 0.025, 0.06, 0.7)
			fx._mist(2, h * 0.6 + Vector3.UP * 0.3, 0.12, 0.25, 0.7)
		"land":
			fx._drops(int(60 * strength), Vector3.UP, 70.0, 2.0, 4.8, 0.03, 0.08, 1.1)
			fx._mist(5, Vector3.UP * 0.6, 0.25, 0.6, 1.2)
		"arrow":
			fx._drops(18, Vector3.UP - h * 0.15, 9.0, 2.4, 4.4, 0.025, 0.05, 1.0)    # coluna
			fx._drops(16, Vector3.UP, 78.0, 0.7, 1.6, 0.02, 0.04, 0.6)             # coroa baixa
			fx._mist(1, Vector3.UP, 0.08, 0.15, 0.5)
		"spray":
			fx._mist(int(5 * strength), Vector3.UP * 0.4 + h, 0.6, 0.8, 1.6)
			fx._drops(int(14 * strength), Vector3.UP * 0.5 + h, 60.0, 1.5, 3.5, 0.02, 0.05, 0.8)
	fx.get_tree().create_timer(2.2, false).timeout.connect(fx.queue_free)
	return fx


func _drops(n: int, dir: Vector3, spread_deg: float, v0: float, v1: float, s0: float, s1: float, life: float) -> void:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	var avg := (s0 + s1) * 0.5
	quad.size = Vector2.ONE * avg
	quad.material = _drop_mat
	p.mesh = quad
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = maxi(n, 1)
	p.lifetime = life
	p.direction = dir.normalized()
	p.spread = spread_deg
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = s0 / avg
	p.scale_amount_max = s1 / avg
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.08
	p.color_ramp = _fade
	p.local_coords = false
	add_child(p)
	p.emitting = true


func _mist(n: int, dir: Vector3, size: float, grow: float, life: float) -> void:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = _mist_mat
	p.mesh = quad
	p.one_shot = true
	p.explosiveness = 0.8
	p.amount = maxi(n, 1)
	p.lifetime = life
	p.direction = dir.normalized()
	p.spread = 60.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.0
	p.gravity = Vector3(0, -0.4, 0)
	p.damping_min = 0.8
	p.damping_max = 1.6
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.max_value = 4.0
	curve.add_point(Vector2(0.0, 0.6))
	curve.add_point(Vector2(1.0, 1.0 + grow / maxf(size, 0.01)))
	p.scale_amount_curve = curve
	p.color_ramp = _fade
	p.local_coords = false
	add_child(p)
	p.emitting = true


## Gotas pingando das pernas e da roupa (depois de sair do rio): segue quem está molhado.
static func drip(body: Node3D, seconds: float) -> void:
	_materials()
	var old := body.get_node_or_null("WaterDrip") as CPUParticles3D
	if old:
		old.set_meta("until", Time.get_ticks_msec() + int(seconds * 1000.0))
		old.emitting = true
		return
	var p := CPUParticles3D.new()
	p.name = "WaterDrip"
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.018
	quad.material = _drop_mat
	p.mesh = quad
	p.amount = 14
	p.lifetime = 0.55
	p.direction = Vector3.DOWN
	p.spread = 8.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.6
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.4
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.2, 0.35, 0.15)
	p.position = Vector3(0, 0.55, 0)
	p.local_coords = false
	p.color_ramp = _fade
	p.set_meta("until", Time.get_ticks_msec() + int(seconds * 1000.0))
	body.add_child(p)
	p.emitting = true
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	p.add_child(t)
	t.timeout.connect(func() -> void:
		if Time.get_ticks_msec() > int(p.get_meta("until", 0)):
			p.emitting = false)
