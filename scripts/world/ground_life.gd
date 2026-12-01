class_name GroundLife
extends Node3D
## Detalhes vivos perto do jogador:
## - Bandos de pássaros no chão dos campos (bicando); quando o jogador chega perto, levantam
##   voo juntos (som de asas) e pousam mais adiante. Na costa, gaivotas planando.
## - Peixes pulando no rio e no lago de vez em quando (com respingo e ondinha).
## - Pegadas na areia, lama e neve (somem com o tempo) e poeira quando cavalos galopam ou o
##   jogador corre em terra seca.

const FLOCK_SIZE := 9
const PRINTS := 64

var _player: PlayerController
var _flocks: Array = []        # {mmi, pos, state, t, birds: [pos, vel]}
var _bird_mesh: Mesh
var _gull_mmi: MultiMeshInstance3D
var _gull_c := Vector3.ZERO
var _gull_t := 0.0
var _fish_t := 6.0
var _fish_mesh: Mesh
var _prints: MultiMeshInstance3D
var _print_i := 0
var _print_age := PackedFloat32Array()
var _dust_t := 0.0
var _tick := 0.0
var _dust_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("ground_life")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3(0, 0, -0.1), Vector3(-0.22, 0.03, 0.05), Vector3(0, 0, 0.08),
			Vector3(0, 0, -0.1), Vector3(0, 0, 0.08), Vector3(0.22, 0.03, 0.05)]:
		st.set_normal(Vector3.UP)
		st.add_vertex(v)
	_bird_mesh = st.commit()
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.14, 0.12, 0.1)
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bird_mesh.surface_set_material(0, bm)
	var gull := _bird_mesh.duplicate() as Mesh
	var gm := bm.duplicate() as StandardMaterial3D
	gm.albedo_color = Color(0.92, 0.92, 0.9)
	gull.surface_set_material(0, gm)
	_gull_mmi = _mmi(gull, 6)
	_gull_mmi.visible = false
	var fish := BoxMesh.new()
	fish.size = Vector3(0.08, 0.12, 0.4)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.6, 0.62, 0.6)
	fmat.metallic = 0.6
	fmat.roughness = 0.3
	fish.material = fmat
	_fish_mesh = fish
	# pegadas
	var q := QuadMesh.new()
	q.size = Vector2(0.13, 0.28)
	q.orientation = PlaneMesh.FACE_Y
	var pm := StandardMaterial3D.new()
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.albedo_color = Color(0.1, 0.08, 0.06, 0.42)
	pm.vertex_color_use_as_albedo = true
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = g
	pm.albedo_texture = tex
	q.material = pm
	_prints = _mmi(q, PRINTS, true)
	_print_age.resize(PRINTS)
	_print_age.fill(999.0)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_dust_mat.vertex_color_use_as_albedo = true
	_dust_mat.albedo_color = Color(0.72, 0.62, 0.48, 0.3)
	_dust_mat.albedo_texture = tex


func _mmi(mesh: Mesh, n: int, colors := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 200.0
	add_child(mi)
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -500, 0)))
	return mi


func _process(delta: float) -> void:
	Prof.begin(&"ground_life")
	_process_impl(delta)
	Prof.end(&"ground_life")


func _process_impl(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as PlayerController
		return
	var p := _player.global_position
	if p.y < -50.0:
		return
	_update_flocks(delta, p)
	_update_gulls(delta, p)
	_update_prints(delta)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.25
		_fish(p)
		_dust(p)


# ---------------------------------------------------------------- pássaros no chão

func _update_flocks(delta: float, p: Vector3) -> void:
	for f in _flocks.duplicate():
		if (f["pos"] as Vector3).distance_to(p) > 140.0:
			(f["mmi"] as Node).queue_free()
			_flocks.erase(f)
	if _flocks.size() < 2 and randf() < delta * 0.3:
		_spawn_flock(p)
	for f in _flocks:
		var mm: MultiMesh = (f["mmi"] as MultiMeshInstance3D).multimesh
		f["t"] += delta
		var birds: Array = f["birds"]
		if f["state"] == "ground":
			if (f["pos"] as Vector3).distance_to(p) < (14.0 if _player.is_sprinting else 9.0):
				f["state"] = "fly"
				f["t"] = 0.0
				Sfx.play_3d(&"wings_flock", f["pos"], 0.0)
				var away := (f["pos"] as Vector3) - p
				away.y = 0.0
				away = away.normalized()
				for b in birds:
					b[1] = (away + Vector3(randf_range(-0.4, 0.4), randf_range(0.6, 1.0), randf_range(-0.4, 0.4))) * randf_range(5.0, 8.0)
		for i in birds.size():
			var b: Array = birds[i]
			var pos: Vector3 = b[0]
			var flap := 0.0
			if f["state"] == "ground":
				var peck := maxf(sin(f["t"] * 6.0 + i * 1.7), 0.0) * 0.06
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, b[2]).rotated(Vector3.RIGHT, peck * 4.0).scaled(Vector3(0.7, 0.7, 0.7)) , pos + Vector3.UP * 0.05))
			else:
				var v: Vector3 = b[1]
				v.y -= 0.6 * delta
				b[1] = v
				pos += v * delta
				b[0] = pos
				flap = sin(f["t"] * 22.0 + i) * 0.6
				var yaw := atan2(v.x, v.z)
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, flap), pos))
		if f["state"] == "fly" and f["t"] > 7.0:
			(f["mmi"] as Node).queue_free()
			_flocks.erase(f)
			break


func _spawn_flock(p: Vector3) -> void:
	var a := randf() * TAU
	var c := p + Vector3(cos(a), 0, sin(a)) * randf_range(28.0, 55.0)
	var q := PhysicsRayQueryParameters3D.create(c + Vector3.UP * 80.0, c + Vector3.DOWN * 80.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.85 or StillWater.depth_at(c.x, c.z) > 0.0:
		return
	if Biomes.region(hit.position) in ["desert", "mountain"]:
		return
	var mi := _mmi(_bird_mesh, FLOCK_SIZE)
	var birds: Array = []
	for i in FLOCK_SIZE:
		var bp: Vector3 = hit.position + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5))
		birds.append([bp, Vector3.ZERO, randf() * TAU])
	_flocks.append({"mmi": mi, "pos": hit.position, "state": "ground", "t": 0.0, "birds": birds})


func _update_gulls(delta: float, p: Vector3) -> void:
	var coast := Biomes.coast(p) > 0.5
	_gull_mmi.visible = coast
	if not coast:
		return
	_gull_t += delta
	if _gull_c == Vector3.ZERO or _gull_c.distance_to(p) > 120.0:
		_gull_c = p + Vector3(randf_range(20, 50), 0, randf_range(-30, 30))
	var mm := _gull_mmi.multimesh
	for i in mm.instance_count:
		var ang := _gull_t * (0.25 + i * 0.03) + i * 1.1
		var r := 12.0 + i * 3.0
		var pos := Vector3(_gull_c.x + cos(ang) * r, 14.0 + sin(ang * 0.7 + i) * 3.0, _gull_c.z + sin(ang) * r)
		var flap := sin(_gull_t * (3.0 + i * 0.2)) * 0.25
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, ang + PI) * Basis(Vector3.FORWARD, flap), pos).scaled_local(Vector3.ONE * 1.6))


# ---------------------------------------------------------------- peixes pulando

func _fish(p: Vector3) -> void:
	_fish_t -= 0.25
	if _fish_t > 0.0:
		return
	_fish_t = randf_range(5.0, 12.0)
	var river := get_tree().get_first_node_in_group("river") as River
	if river == null:
		return
	for k in 6:
		var a := randf() * TAU
		var at := p + Vector3(cos(a), 0, sin(a)) * randf_range(6.0, 25.0)
		var lv := river.surface_at(at)
		if is_nan(lv) or river.depth_at(Vector3(at.x, lv - 0.5, at.z)) <= 0.0:
			continue
		if StillWater.depth_at(at.x, at.z) <= 0.0 and river.depth_at(Vector3(at.x, lv - 0.6, at.z)) < 0.1:
			continue
		var start := Vector3(at.x, lv, at.z)
		var dir := Vector3(cos(a + 1.5), 0, sin(a + 1.5))
		var fish := MeshInstance3D.new()
		fish.mesh = _fish_mesh
		add_child(fish)
		fish.global_position = start
		river.splash(start, "step", Vector3.ZERO, 0.6)
		var tw := create_tween()
		tw.tween_method(func(t: float) -> void:
			var pos := start + dir * t * 1.4 + Vector3.UP * sin(t * PI) * 0.8
			fish.global_position = pos
			fish.look_at(pos + dir + Vector3.UP * cos(t * PI) * 1.5, Vector3.UP), 0.0, 1.0, 0.7)
		tw.tween_callback(func() -> void:
			river.splash(start + dir * 1.4, "step", Vector3.ZERO, 0.5)
			fish.queue_free())
		return


# ---------------------------------------------------------------- pegadas e poeira

func _soft_ground(at: Vector3) -> float:
	var c := Biomes.sample(at.x, at.z)
	var k := maxf(c.r, c.g)
	if at.y > 110.0 or (WorldTime.instance and WorldTime.instance.snow > 0.3 and at.y > 80.0):
		k = 1.0
	if WorldTime.instance and WorldTime.instance.wetness > 0.5:
		k = maxf(k, 0.6)
	if c.b > 0.5 and at.y < -1.0:
		k = 1.0
	return k


## Chamado pelo jogador a cada passo (pé esquerdo/direito).
func add_print(at: Vector3, yaw: float, left: bool) -> void:
	if _soft_ground(at) < 0.4 or StillWater.depth_at(at.x, at.z) > 0.0:
		return
	var side := Vector3(cos(yaw), 0, -sin(yaw)) * (0.11 if left else -0.11)
	var pos := at + side + Vector3.UP * 0.03
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 0.8, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var n: Vector3 = hit.normal
	var b := Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, yaw)
	_prints.multimesh.set_instance_transform(_print_i, Transform3D(b, (hit.position as Vector3) + n * 0.02))
	_prints.multimesh.set_instance_color(_print_i, Color(1, 1, 1, 1))
	_print_age[_print_i] = 0.0
	_print_i = (_print_i + 1) % PRINTS


func _update_prints(delta: float) -> void:
	for i in PRINTS:
		if _print_age[i] > 900.0:
			continue
		_print_age[i] += delta
		var a := clampf(1.0 - (_print_age[i] - 40.0) / 20.0, 0.0, 1.0)
		if _print_age[i] > 60.0:
			_print_age[i] = 999.0
			_prints.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -500, 0)))
		elif _print_age[i] > 40.0:
			_prints.multimesh.set_instance_color(i, Color(1, 1, 1, a))


func _dust(p: Vector3) -> void:
	var movers: Array = []
	for h in get_tree().get_nodes_in_group("horses"):
		if (h as Node3D).global_position.distance_to(p) < 50.0:
			movers.append([h, 5.5])
	if _player.is_sprinting:
		movers.append([_player, 4.0])
	for m in movers:
		var body := m[0] as CharacterBody3D
		if body == null or Vector2(body.velocity.x, body.velocity.z).length() < m[1] or not body.is_on_floor():
			continue
		var at := body.global_position
		var c := Biomes.sample(at.x, at.z)
		var dry := c.r > 0.3 or (WorldTime.instance == null or WorldTime.instance.wetness < 0.3)
		if not dry or StillWater.depth_at(at.x, at.z) > 0.0:
			continue
		var river := get_tree().get_first_node_in_group("river") as River
		if river and river.depth_at(at) > 0.0:
			continue
		var puff := CPUParticles3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE * (1.0 if c.r > 0.3 else 0.7)
		q.material = _dust_mat
		puff.mesh = q
		puff.one_shot = true
		puff.amount = 5 if body != _player else 3
		puff.lifetime = 1.4
		puff.explosiveness = 0.8
		puff.direction = Vector3.UP
		puff.spread = 70.0
		puff.initial_velocity_min = 0.4
		puff.initial_velocity_max = 1.2
		puff.gravity = Vector3(0, 0.2, 0)
		puff.scale_amount_min = 0.6
		puff.scale_amount_max = 1.6
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 0.8))
		fade.set_color(1, Color(1, 1, 1, 0))
		puff.color_ramp = fade
		puff.local_coords = false
		add_child(puff)
		puff.global_position = at + Vector3.UP * 0.2
		puff.emitting = true
		get_tree().create_timer(1.8, false).timeout.connect(puff.queue_free)
