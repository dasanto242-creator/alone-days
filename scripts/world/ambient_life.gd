class_name AmbientLife
extends Node3D
## Vida no cenário: bandos de pássaros planando em círculos (batendo asas de vez em quando),
## borboletas coloridas voando perto do jogador e cantos de pássaros vindos das árvores.
## Tudo em MultiMesh (1 chamada de desenho por grupo) e atualizado na CPU com poucas contas.

const FLOCKS := 3
const BIRDS := 7
const BUTTERFLIES := 12

var _birds: MultiMeshInstance3D
var _flies: MultiMeshInstance3D
var _flock_data := []        # [centro, raio, altura, velocidade angular, fase]
var _bird_phase := PackedFloat32Array()
var _fly_pos: Array[Vector3] = []
var _fly_vel: Array[Vector3] = []
var _t := 0.0
var _call_timer := 3.0
var _player: Node3D


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# pássaros: um "V" achatado de dois triângulos (asas), cor escura
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3(0, 0, -0.12), Vector3(-0.32, 0.04, 0.06), Vector3(0, 0, 0.1),
			Vector3(0, 0, -0.12), Vector3(0, 0, 0.1), Vector3(0.32, 0.04, 0.06)]:
		st.set_normal(Vector3.UP)
		st.add_vertex(v)
	var bird_mesh := st.commit()
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.12, 0.11, 0.1)
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bird_mesh.surface_set_material(0, bm)
	_birds = _make_mmi(bird_mesh, FLOCKS * BIRDS, false)
	for f in FLOCKS:
		var c := Vector3(rng.randf_range(-120, 120), 0, rng.randf_range(-120, 120))
		_flock_data.append([c, rng.randf_range(25, 55), rng.randf_range(22, 40), rng.randf_range(0.12, 0.22)
			* (1 if rng.randf() < 0.5 else -1), rng.randf() * TAU])
		for b in BIRDS:
			_bird_phase.append(rng.randf() * TAU)
	# borboletas: duas asas (quadrados) que abrem e fecham; cor por instância
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-1.0, 1.0]:
		var a := Vector3(0, 0, -0.02)
		var b := Vector3(sx * 0.05, 0, -0.035)
		var c2 := Vector3(sx * 0.045, 0, 0.03)
		var d := Vector3(0, 0, 0.02)
		for v in [a, b, c2, a, c2, d]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var fly_mesh := st.commit()
	var fm := StandardMaterial3D.new()
	fm.vertex_color_use_as_albedo = true
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fly_mesh.surface_set_material(0, fm)
	_flies = _make_mmi(fly_mesh, BUTTERFLIES, true)
	var colors := [Color(0.98, 0.75, 0.2), Color(0.95, 0.95, 0.9), Color(0.45, 0.6, 0.98), Color(0.95, 0.45, 0.2)]
	for i in BUTTERFLIES:
		_flies.multimesh.set_instance_color(i, colors[i % colors.size()])
		_fly_pos.append(Vector3(rng.randf_range(-10, 10), 0.6, rng.randf_range(-10, 10)))
		_fly_vel.append(Vector3.ZERO)


## Insetos perto do chão: mosquitinhos em nuvem de dia e vaga-lumes ao anoitecer (não na chuva,
## no deserto nem na neve). Um emissor só, que acompanha o jogador.
var _bugs: CPUParticles3D
var _bug_mat: StandardMaterial3D


func _make_bugs() -> void:
	_bugs = CPUParticles3D.new()
	_bugs.name = "Insects"
	_bugs.amount = 46
	_bugs.lifetime = 5.0
	_bugs.local_coords = false
	_bugs.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_bugs.emission_box_extents = Vector3(9.0, 0.6, 9.0)
	_bugs.direction = Vector3(0, 1, 0)
	_bugs.spread = 180.0
	_bugs.initial_velocity_min = 0.05
	_bugs.initial_velocity_max = 0.25
	_bugs.gravity = Vector3.ZERO
	_bugs.angular_velocity_min = -60.0
	_bugs.angular_velocity_max = 60.0
	_bugs.orbit_velocity_min = -0.3
	_bugs.orbit_velocity_max = 0.3
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.add_point(0.2, Color(1, 1, 1, 1))
	g.add_point(0.8, Color(1, 1, 1, 1))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	_bugs.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.025)
	_bug_mat = StandardMaterial3D.new()
	_bug_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bug_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bug_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_bug_mat.vertex_color_use_as_albedo = true
	q.material = _bug_mat
	_bugs.mesh = q
	_bugs.emitting = false
	add_child(_bugs)


func _update_bugs() -> void:
	if _bugs == null:
		_make_bugs()
	var wt := WorldTime.instance
	var p := _player.global_position
	var ok := wt != null and wt.rain < 0.1 and wt.snow < 0.1 and wt.wind < 0.6 and Biomes.desert(p) < 0.3 \
		and wt.temperature_at(p) > 9.0
	var dusk := wt != null and (wt.hour >= 19.0 or wt.hour < 4.5)
	var bc := _player.get_node_or_null("BodyCondition")
	if bc and bool(bc.get("sheltered")):
		ok = false   # dentro de casa/taverna não tem vaga-lume
	_bugs.emitting = ok
	_bugs.global_position = p + Vector3.UP * 0.9
	if dusk:
		_bug_mat.albedo_color = Color(0.85, 1.0, 0.35)
		_bugs.initial_velocity_max = 0.15
	else:
		_bug_mat.albedo_color = Color(0.08, 0.08, 0.07)
		_bugs.initial_velocity_max = 0.35


func _make_mmi(mesh: Mesh, count: int, colors: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 200.0
	add_child(mmi)
	return mmi


func _process(delta: float) -> void:
	Prof.begin(&"ambient_life")
	_process_impl(delta)
	Prof.end(&"ambient_life")


func _process_impl(delta: float) -> void:
	_t += delta
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	_update_birds()
	_update_butterflies(delta)
	_update_bugs()
	_call_timer -= delta
	if _call_timer <= 0.0:
		_call_timer = randf_range(3.5, 10.0)
		var a := randf() * TAU
		var p := _player.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(14.0, 35.0) + Vector3.UP * 5.0
		Sfx.play_3d(StringName("bird_%d" % (randi() % 3)), p, randf_range(-12.0, -4.0), 0.12)


func _update_birds() -> void:
	var mm := _birds.multimesh
	for f in FLOCKS:
		var d: Array = _flock_data[f]
		var c: Vector3 = d[0]
		var ang: float = d[4] + _t * float(d[3])
		for b in BIRDS:
			var i := f * BIRDS + b
			var ph := _bird_phase[i]
			# formação solta: cada pássaro num raio e altura um pouco diferentes
			var a := ang + b * 0.09 * signf(d[3])
			var r: float = d[1] + sin(ph) * 4.0 + b * 1.3
			var pos := c + Vector3(cos(a) * r, float(d[2]) + sin(_t * 0.7 + ph) * 1.5 + b * 0.4, sin(a) * r)
			var tangent := Vector3(-sin(a), 0, cos(a)) * signf(d[3])
			# bate as asas em rajadas e plana no resto do tempo
			var flap_on := sin(_t * 0.6 + ph) > 0.3
			var flap := sin(_t * 11.0 + ph) * (0.8 if flap_on else 0.08)
			var basis := Basis.looking_at(tangent, Vector3.UP) * Basis(Vector3.FORWARD, -0.25 * signf(d[3]))
			basis = basis * Basis.from_scale(Vector3(1.0, 1.0 + flap * 2.5, 1.0)) * 1.6
			mm.set_instance_transform(i, Transform3D(basis, pos))


func _update_butterflies(delta: float) -> void:
	var mm := _flies.multimesh
	var home := _player.global_position
	for i in BUTTERFLIES:
		var p := _fly_pos[i]
		# voo em zigue-zague, sempre perto do jogador e da grama
		var to := home + Vector3(sin(i * 1.7 + _t * 0.13) * 8.0, 0.0, cos(i * 2.3 + _t * 0.11) * 8.0) - p
		to.y = 0.0
		var wander := Vector3(sin(_t * 2.1 + i * 3.0), sin(_t * 3.3 + i) * 0.6, cos(_t * 1.9 + i * 2.0))
		_fly_vel[i] = _fly_vel[i].lerp(to.limit_length(1.0) * 0.8 + wander * 1.2, 1.0 - exp(-2.0 * delta))
		p += _fly_vel[i] * delta
		if p.distance_to(home) > 22.0:
			p = home + Vector3(randf_range(-8, 8), 0, randf_range(-8, 8))
		p.y = home.y + 0.45 + 0.35 * sin(_t * 1.3 + i * 0.7) + 0.08 * sin(_t * 9.0 + i)
		_fly_pos[i] = p
		var flap := absf(sin(_t * 16.0 + i * 1.3))
		var fwd := _fly_vel[i]
		fwd.y = 0.0
		var basis := Basis.looking_at(fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD, Vector3.UP)
		basis = basis * Basis.from_scale(Vector3(0.25 + 0.75 * flap, 1.0, 1.0)) * 1.4
		mm.set_instance_transform(i, Transform3D(basis, p))
