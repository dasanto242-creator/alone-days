class_name StepFX
extends RefCounted
## O chão reagindo aos passos (v0.9), cada material do seu jeito:
##   terra seca / rua da vila  -> poeira só correndo (nuvenzinha que sobe e abre devagar)
##   areia                     -> leque de areia correndo, nuvem baixa andando
##   neve                      -> torrões de neve espirrando (mais correndo), sempre
##   lama                      -> gotas escuras pesadas espirrando para trás e caindo rápido
##   grama, pedra, madeira     -> nada (a água tem o seu respingo no rio: WaterFX)
## Barato: um conjunto fixo de 6 emissores CPUParticles3D reaproveitados em rodízio (nada é
## criado durante o jogo); no gráfico Baixo metade das partículas e sem poeira andando.

const POOL := 6

static var _pool: Array = []
static var _i := 0
static var _mats := {}
static var _root: Node = null
static var count := 0                     ## quantos efeitos já saíram (para os testes)
static var last_kind := ""


static func _material(col: Color, soft: bool) -> StandardMaterial3D:
	var key := "%s_%s" % [col.to_html(), soft]
	if _mats.has(key):
		return _mats[key]
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.5 if soft else 0.75, Color(1, 1, 1, 0.6 if soft else 0.95))
	tex.gradient = g
	tex.width = 32
	tex.height = 32
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if soft else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.roughness = 1.0
	_mats[key] = m
	return m


static func _ensure(owner: Node) -> void:
	var scene := owner.get_tree().current_scene
	if scene == null:
		scene = owner.get_tree().root
	if _root == scene and not _pool.is_empty() and is_instance_valid(_pool[0]):
		return
	_root = scene
	_pool.clear()
	for k in POOL:
		var p := CPUParticles3D.new()
		p.name = "StepFX%d" % k
		p.one_shot = true
		p.emitting = false
		p.explosiveness = 0.85
		p.local_coords = false
		p.visibility_range_end = 40.0
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var quad := QuadMesh.new()
		p.mesh = quad
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 0.9))
		fade.set_color(1, Color(1, 1, 1, 0))
		p.color_ramp = fade
		scene.add_child(p)
		_pool.append(p)


## Um passo: lugar do pé, material (Locomotion.Surface), velocidade e quanto está molhado.
static func step(owner: Node, at: Vector3, surface: int, speed: float, wet: float, back := Vector3.ZERO) -> void:
	var low := GameSettings.quality == 0
	var kind := ""
	match surface:
		Locomotion.Surface.DIRT:
			if wet < 0.3 and speed > 3.2:
				kind = "dust"
		Locomotion.Surface.SAND:
			if speed > 3.2 or (speed > 1.0 and not low):
				kind = "sand"
		Locomotion.Surface.SNOW:
			if speed > 0.8:
				kind = "snow"
		Locomotion.Surface.MUD:
			if speed > 1.2:
				kind = "mud"
	if kind == "":
		return
	_ensure(owner)
	var p: CPUParticles3D = _pool[_i]
	_i = (_i + 1) % POOL
	var run := clampf((speed - 1.0) / 4.5, 0.0, 1.0)
	var q := p.mesh as QuadMesh
	match kind:
		"dust", "sand":
			var col := Color(0.62, 0.53, 0.42, 0.42) if kind == "dust" else Color(0.86, 0.74, 0.55, 0.45)
			q.size = Vector2.ONE * 0.32
			q.material = _material(col, true)
			p.amount = 5 if low else 9
			p.lifetime = 1.1
			p.direction = Vector3.UP
			p.spread = 70.0
			p.initial_velocity_min = 0.25 + run * 0.3
			p.initial_velocity_max = 0.6 + run * 0.6
			p.gravity = Vector3(0, -0.15, 0)
			p.damping_min = 0.8
			p.damping_max = 1.4
			p.scale_amount_min = 0.6
			p.scale_amount_max = 1.5 + run
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.12
		"snow":
			q.size = Vector2.ONE * 0.06
			q.material = _material(Color(0.96, 0.97, 1.0, 1.0), false)
			p.amount = 6 if low else 12
			p.lifetime = 0.7
			p.direction = Vector3.UP + back * 0.6
			p.spread = 45.0
			p.initial_velocity_min = 0.8 + run
			p.initial_velocity_max = 1.6 + run * 1.6
			p.gravity = Vector3(0, -7.0, 0)
			p.damping_min = 0.0
			p.damping_max = 0.3
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.4
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.08
		"mud":
			q.size = Vector2.ONE * 0.05
			q.material = _material(Color(0.24, 0.17, 0.1, 1.0), false)
			p.amount = 5 if low else 10
			p.lifetime = 0.55
			p.direction = Vector3.UP * 0.8 + back
			p.spread = 40.0
			p.initial_velocity_min = 0.7 + run
			p.initial_velocity_max = 1.4 + run * 1.8
			p.gravity = Vector3(0, -9.0, 0)
			p.damping_min = 0.0
			p.damping_max = 0.2
			p.scale_amount_min = 0.6
			p.scale_amount_max = 1.3
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.06
	p.global_position = at + Vector3.UP * 0.05
	p.restart()
	p.emitting = true
	count += 1
	last_kind = kind
