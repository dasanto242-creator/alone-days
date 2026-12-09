class_name CineFx
extends Node3D
## Efeitos das cenas: fogo (de tocha até casa inteira pegando fogo), fumaça, brasas e a luz
## que tremula junto. Mesmas texturas da fogueira do jogo.

const FLAME_TEX := "res://assets/textures/fx/flame_sheet.png"
const SPARK_TEX := "res://assets/textures/fx/spark.png"
const SMOKE_TEX := "res://assets/textures/fx/smoke.png"
const GLOW_TEX := "res://assets/textures/fx/glow.png"

var light: OmniLight3D
var base_energy := 1.0
var _t := randf() * 10.0
var _parts: Array[GPUParticles3D] = []


## Fogo numa caixa (size = área que queima; k = tamanho das chamas). light_range 0 = sem luz.
static func fire(size: Vector3, k := 1.0, amount := 40, light_range := 8.0, energy := 2.0, smoke := true) -> CineFx:
	var f := CineFx.new()
	f.name = "Fire"
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = size * 0.5
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = 0.4 * k
	pm.initial_velocity_max = 0.9 * k
	pm.gravity = Vector3(0, 1.6 * k, 0)
	pm.damping_min = 0.4
	pm.damping_max = 0.8
	pm.scale_min = 0.6
	pm.scale_max = 1.1
	pm.scale_curve = _curve([[0.0, 0.5], [0.25, 1.0], [0.7, 0.75], [1.0, 0.1]])
	pm.anim_speed_min = 1.0
	pm.anim_speed_max = 1.6
	pm.anim_offset_max = 1.0
	pm.color_ramp = _ramp([[0.0, Color(1.6, 1.35, 0.8, 0.0)], [0.08, Color(1.8, 1.25, 0.55, 0.95)],
		[0.35, Color(1.6, 0.6, 0.14, 0.85)], [0.7, Color(1.0, 0.22, 0.04, 0.45)], [1.0, Color(0.4, 0.06, 0.02, 0.0)]])
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 1.0) * k
	quad.center_offset = Vector3(0, 0.3 * k, 0)
	quad.material = _mat(load(FLAME_TEX), true, 4, 4)
	f._add(amount, 0.85, quad, pm, size + Vector3(2, 4, 2) * k)
	# brasas subindo
	var sp := ParticleProcessMaterial.new()
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sp.emission_box_extents = size * 0.5
	sp.direction = Vector3.UP
	sp.spread = 25.0
	sp.initial_velocity_min = 1.5 * k
	sp.initial_velocity_max = 3.5 * k
	sp.gravity = Vector3(0.3, 0.5, 0)
	sp.turbulence_enabled = true
	sp.turbulence_noise_strength = 1.5
	sp.scale_min = 0.5
	sp.scale_max = 1.3
	sp.lifetime_randomness = 0.6
	sp.color_ramp = _ramp([[0.0, Color(2.2, 1.6, 0.6, 1.0)], [0.5, Color(2.0, 0.7, 0.15, 0.9)], [1.0, Color(0.8, 0.1, 0.02, 0.0)]])
	var sq := QuadMesh.new()
	sq.size = Vector2(0.04, 0.04)
	sq.material = _mat(load(SPARK_TEX), true)
	f._add(maxi(8, amount / 2), 2.4, sq, sp, size + Vector3(4, 10, 4))
	# brilho grande por trás das chamas (fogo forte de longe)
	if k >= 1.0:
		var gm := ParticleProcessMaterial.new()
		gm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		gm.emission_box_extents = size * 0.45
		gm.gravity = Vector3(0, 0.6, 0)
		gm.scale_min = 0.8
		gm.scale_max = 1.3
		gm.color_ramp = _ramp([[0.0, Color(1.4, 0.55, 0.15, 0.0)], [0.3, Color(1.4, 0.5, 0.12, 0.45)], [1.0, Color(1.0, 0.25, 0.05, 0.0)]])
		var gq := QuadMesh.new()
		gq.size = Vector2(2.6, 2.6) * k
		gq.material = _mat(load(GLOW_TEX), true)
		var gp := f._add(maxi(4, amount / 8), 1.2, gq, gm, size + Vector3(6, 8, 6) * k)
		gp.position.y = 0.5 * k
	if smoke:
		var sm := ParticleProcessMaterial.new()
		sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		sm.emission_box_extents = size * 0.5 + Vector3(0, 0.3, 0)
		sm.direction = Vector3.UP
		sm.spread = 15.0
		sm.initial_velocity_min = 0.8 * k
		sm.initial_velocity_max = 1.4 * k
		sm.gravity = Vector3(0.25, 0.25, 0.1)
		sm.angle_min = -180.0
		sm.angle_max = 180.0
		sm.scale_min = 0.8
		sm.scale_max = 1.4
		sm.scale_curve = _curve([[0.0, 0.4], [1.0, 1.0]])
		sm.color_ramp = _ramp([[0.0, Color(0.12, 0.11, 0.1, 0.0)], [0.15, Color(0.15, 0.14, 0.13, 0.55)],
			[0.6, Color(0.25, 0.24, 0.24, 0.3)], [1.0, Color(0.35, 0.35, 0.35, 0.0)]])
		var smq := QuadMesh.new()
		smq.size = Vector2(2.2, 2.2) * k
		var smm := _mat(load(SMOKE_TEX), false)
		smm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		smq.material = smm
		var p := f._add(maxi(6, amount / 3), 5.0, smq, sm, size + Vector3(8, 16, 8))
		p.position.y = 0.6 * k
	if light_range > 0.0:
		f.light = OmniLight3D.new()
		f.light.light_color = Color(1.0, 0.52, 0.2)
		f.light.omni_range = light_range
		f.light.light_energy = energy
		f.light.shadow_enabled = light_range > 6.0
		f.light.position.y = 0.6 * k
		f.base_energy = energy
		f.add_child(f.light)
	return f


## Só fumaça (ruínas fumegando de manhã).
static func smoke_column(radius := 1.0, amount := 10) -> CineFx:
	var f := CineFx.new()
	f.name = "Smoke"
	var sm := ParticleProcessMaterial.new()
	sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sm.emission_sphere_radius = radius
	sm.direction = Vector3.UP
	sm.spread = 8.0
	sm.initial_velocity_min = 0.6
	sm.initial_velocity_max = 1.0
	sm.gravity = Vector3(0.3, 0.15, 0.1)
	sm.angle_min = -180.0
	sm.angle_max = 180.0
	sm.scale_curve = _curve([[0.0, 0.3], [1.0, 1.0]])
	sm.color_ramp = _ramp([[0.0, Color(0.25, 0.24, 0.23, 0.0)], [0.15, Color(0.3, 0.29, 0.28, 0.6)], [0.6, Color(0.42, 0.41, 0.4, 0.35)],
		[1.0, Color(0.6, 0.6, 0.6, 0.0)]])
	var q := QuadMesh.new()
	q.size = Vector2(3.0, 3.0)
	var m := _mat(load(SMOKE_TEX), false)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	q.material = m
	f._add(amount, 9.0, q, sm, AABB(Vector3(-10, -2, -10), Vector3(20, 30, 20)).size)
	return f


## Tocha: cabo de madeira + chama pequena + luz.
static func torch() -> Node3D:
	var t := Node3D.new()
	t.name = "Torch"
	var stick := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.03
	cm.bottom_radius = 0.025
	cm.height = 0.65
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.28, 0.2, 0.13)
	cm.material = wm
	stick.mesh = cm
	stick.position = Vector3(0, 0.12, 0)
	t.add_child(stick)
	var head := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.05
	hm.bottom_radius = 0.04
	hm.height = 0.12
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.1, 0.07, 0.05)
	hm.material = cmat
	head.mesh = hm
	head.position = Vector3(0, 0.46, 0)
	t.add_child(head)
	var f := fire(Vector3(0.06, 0.04, 0.06), 0.42, 14, 7.5, 1.7, false)
	f.position = Vector3(0, 0.5, 0)
	t.add_child(f)
	return t


func _add(amount: int, lifetime: float, mesh: Mesh, pm: ParticleProcessMaterial, extent: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.draw_pass_1 = mesh
	p.process_material = pm
	p.visibility_aabb = AABB(-extent * 0.5 - Vector3(0, 1, 0), extent + Vector3(0, 4, 0))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.local_coords = false
	p.fixed_fps = 30
	add_child(p)
	_parts.append(p)
	return p


func set_on(on: bool) -> void:
	for p in _parts:
		p.emitting = on
	if light:
		light.visible = on


## Escala o fogo (0..1): para fogo que cresce ou que apaga.
func set_power(k: float) -> void:
	base_energy = maxf(base_energy, 0.01)
	for p in _parts:
		p.amount_ratio = clampf(k, 0.0, 1.0)
	if light:
		light.light_energy = base_energy * k
	set_meta("power", k)


func _process(delta: float) -> void:
	if light == null or not light.visible:
		return
	_t += delta
	var k: float = get_meta("power", 1.0)
	light.light_energy = base_energy * k * (0.82 + 0.12 * sin(_t * 9.1) + 0.08 * sin(_t * 23.0 + 1.3) + 0.06 * sin(_t * 3.3))


static func _ramp(stops: Array) -> GradientTexture1D:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for s: Array in stops:
		offs.append(float(s[0]))
		cols.append(s[1] as Color)
	g.offsets = offs
	g.colors = cols
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p: Array in points:
		c.add_point(Vector2(float(p[0]), float(p[1])))
	var t := CurveTexture.new()
	t.curve = c
	return t


static func _mat(tex: Texture2D, additive: bool, h := 1, v := 1) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	if h > 1 or v > 1:
		m.particles_anim_h_frames = h
		m.particles_anim_v_frames = v
		m.particles_anim_loop = true
	return m
