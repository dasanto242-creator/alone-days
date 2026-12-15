class_name Boat
extends RigidBody3D
## Barco de alumínio (5 m) com motor de popa — para pescar no meio do lago e no rio.
##
## Flutua de verdade: 8 pontos no fundo do casco sentem o nível da água (Waters) e empurram para
## cima conforme afundam; marola e correnteza mexem o barco. O motor de popa empurra na popa e a
## cana do leme vira o empuxo (o barco gira em volta do meio). Âncora: segura o barco num ponto
## (a correnteza ainda balança um pouco). Fora da água, é só um casco pesado no chão.
##
## Frente do barco = -Z. Piloto senta no banco de trás, com a mão na cana do leme.

signal driver_changed(d: Node)

const LENGTH := 4.8
const BEAM := 1.55
const DEPTH := 0.55
const HULL_KG := 360.0        # casco + motor + tralha
const THRUST := 1100.0          # N à frente (15 hp: ~28 km/h)
const THRUST_BACK := 420.0
const BUOY_K := 5600.0          # N por metro afundado, por ponto
const BUOY_C := 420.0           # amortecimento vertical por ponto

## Amarrado no lugar onde foi posto (barcos dos píeres): não sai derivando rio abaixo.
@export var start_anchored := false

var driver: Node = null
var throttle := 0.0             # -1 (ré) .. 1
var steer_input := 0.0
var anchored := false
var anchor_at := Vector3.ZERO
var kmh := 0.0
var in_water := false

var _points: Array[Vector3] = []
var _motor: Node3D
var _prop: Node3D
var _tiller := 0.0
var _prop_spin := 0.0
var _engine: AudioStreamPlayer3D
var _water_snd: AudioStreamPlayer3D
var _wake: CPUParticles3D
var _anchor_rope: MeshInstance3D
var _anchor_node: Node3D
var _t := 0.0


func _ready() -> void:
	add_to_group("vehicles")
	add_to_group("boats")
	add_to_group("saveable")
	if not has_meta("save_key"):
		set_meta("save_key", String(name))
	mass = HULL_KG
	collision_layer = 32
	collision_mask = 1 | 2 | 32 | 512
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.12, 0.2)
	can_sleep = true
	var hx := BEAM * 0.5 - 0.05
	for z in [-LENGTH * 0.38, 0.0, LENGTH * 0.42]:
		for x in [-hx, hx]:
			_points.append(Vector3(x, 0.02, z))
	_points.append(Vector3(0, 0.08, -LENGTH * 0.47))
	_points.append(Vector3(0, 0.02, LENGTH * 0.48))
	_build_model()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(BEAM, 0.42, LENGTH * 0.92)
	col.shape = box
	col.position = Vector3(0, 0.21, 0.05)
	add_child(col)
	_make_board_zone()
	_engine = _audio(&"truck_mid_loop", Vector3(0, 0.6, LENGTH * 0.5 + 0.2))
	_water_snd = _audio(&"truck_water_loop", Vector3(0, 0.2, -LENGTH * 0.3))
	_make_wake()
	if start_anchored:
		anchored = true
		anchor_at = global_position


# ---------------------------------------------------------------- modelo

func _mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


## Casco de chapa: fundo chato, laterais abertas e proa que sobe e afina (feito em fatias).
func _hull_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	var rings: Array = []
	for i in n + 1:
		var u := float(i) / n                     # 0 = popa, 1 = proa
		var z := LENGTH * 0.5 - u * LENGTH
		var bow := clampf((u - 0.62) / 0.38, 0.0, 1.0)
		var half := BEAM * 0.5 * (1.0 - bow * bow * 0.82)
		var bottom := bow * bow * 0.34            # o fundo sobe na proa
		var top := DEPTH + bow * 0.08
		var bh := half * (0.78 - bow * 0.3)        # quina do fundo
		rings.append([Vector3(-half, top, z), Vector3(-bh, bottom, z), Vector3(bh, bottom, z), Vector3(half, top, z)])
	for i in n:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		for k in 3:
			# por fora
			st.add_vertex(a[k])
			st.add_vertex(b[k])
			st.add_vertex(b[k + 1])
			st.add_vertex(a[k])
			st.add_vertex(b[k + 1])
			st.add_vertex(a[k + 1])
			# por dentro (mesma chapa vista de dentro)
			st.add_vertex(a[k])
			st.add_vertex(b[k + 1])
			st.add_vertex(b[k])
			st.add_vertex(a[k])
			st.add_vertex(a[k + 1])
			st.add_vertex(b[k + 1])
	# espelho de popa
	var r0: Array = rings[0]
	for tri in [[0, 1, 2], [0, 2, 3]]:
		for k in tri:
			st.add_vertex(r0[k])
		for k in [tri[0], tri[2], tri[1]]:
			st.add_vertex(r0[k])
	st.generate_normals()
	return st.commit()


func _build_model() -> void:
	var v := Node3D.new()
	v.name = "Model"
	add_child(v)
	var alum := _mat(Color(0.62, 0.66, 0.64), 0.38, 0.75)
	var paint := _mat(Color(0.16, 0.34, 0.26), 0.5, 0.2)
	var wood := _mat(Color(0.46, 0.34, 0.22), 0.8)
	var black := _mat(Color(0.05, 0.05, 0.05), 0.5)
	var white := _mat(Color(0.9, 0.9, 0.88), 0.35)
	var hull := MeshInstance3D.new()
	hull.mesh = _hull_mesh()
	hull.material_override = paint
	v.add_child(hull)
	# borda (frisos de alumínio) e costelas
	for sx in [-1.0, 1.0]:
		_box(v, Vector3(0.05, 0.05, LENGTH * 0.78), Vector3(sx * (BEAM * 0.5 - 0.03), DEPTH + 0.01, 0.35), alum)
	for k in 7:
		_box(v, Vector3(BEAM * 0.7, 0.03, 0.05), Vector3(0, 0.05 + 0.0, LENGTH * 0.4 - k * 0.6), alum)
	# bancos
	for z in [LENGTH * 0.33, 0.0, -LENGTH * 0.3]:
		_box(v, Vector3(BEAM * 0.9, 0.05, 0.32), Vector3(0, 0.38, z), wood)
	# motor de popa (capota branca, perna, hélice) e a cana do leme
	_motor = Node3D.new()
	_motor.name = "Motor"
	_motor.position = Vector3(0, DEPTH, LENGTH * 0.5 + 0.06)
	v.add_child(_motor)
	_box(_motor, Vector3(0.34, 0.4, 0.46), Vector3(0, 0.3, 0.18), white)
	_box(_motor, Vector3(0.3, 0.06, 0.4), Vector3(0, 0.08, 0.16), black)
	_box(_motor, Vector3(0.1, 0.72, 0.14), Vector3(0, -0.3, 0.2), black)
	_box(_motor, Vector3(0.16, 0.12, 0.3), Vector3(0, -0.66, 0.2), black)
	_prop = Node3D.new()
	_prop.position = Vector3(0, -0.66, 0.38)
	_motor.add_child(_prop)
	for k in 3:
		_box(_prop, Vector3(0.03, 0.2, 0.05), Vector3.ZERO, alum, Vector3(0, 0, k * TAU / 3.0))
	var tiller := _box(_motor, Vector3(0.05, 0.05, 0.62), Vector3(0.0, 0.2, -0.3), black, Vector3(-0.25, 0, 0))
	tiller.name = "Tiller"
	# âncora com corda na proa, porta-varas
	_anchor_node = Node3D.new()
	_anchor_node.position = Vector3(0, DEPTH + 0.05, -LENGTH * 0.42)
	v.add_child(_anchor_node)
	_box(_anchor_node, Vector3(0.05, 0.26, 0.05), Vector3.ZERO, black)
	_box(_anchor_node, Vector3(0.24, 0.04, 0.05), Vector3(0, -0.12, 0), black)
	for sx in [-1.0, 1.0]:
		for z in [0.6, -0.4]:
			_box(v, Vector3(0.05, 0.22, 0.05), Vector3(sx * (BEAM * 0.5 - 0.04), DEPTH + 0.1, z), black, Vector3(0.5, 0, 0))
	_anchor_rope = MeshInstance3D.new()
	_anchor_rope.mesh = ImmediateMesh.new()
	_anchor_rope.material_override = _mat(Color(0.75, 0.68, 0.45), 0.9)
	_anchor_rope.top_level = true
	add_child(_anchor_rope)


func _make_board_zone() -> void:
	var a := Area3D.new()
	a.name = "BoardZone"
	a.set_script(load("res://scripts/vehicles/boat_board.gd"))
	var sh := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(BEAM + 1.4, 1.6, LENGTH + 0.6)
	sh.shape = b
	sh.position = Vector3(0, 0.6, 0)
	a.add_child(sh)
	add_child(a)


func _audio(sound: StringName, pos: Vector3) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var s: AudioStream = Sfx.stream(sound)
	if s is AudioStreamWAV:
		s = (s as AudioStreamWAV).duplicate()
		(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(s as AudioStreamWAV).loop_end = int(s.get_length() * (s as AudioStreamWAV).mix_rate)
	p.stream = s
	p.volume_db = -80.0
	p.unit_size = 6.0
	p.max_distance = 60.0
	p.position = pos
	add_child(p)
	return p


func _make_wake() -> void:
	_wake = CPUParticles3D.new()
	_wake.amount = 40
	_wake.lifetime = 1.4
	_wake.local_coords = false
	_wake.emitting = false
	_wake.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_wake.emission_box_extents = Vector3(0.5, 0.02, 0.1)
	_wake.direction = Vector3(0, 0.3, 1)
	_wake.spread = 25.0
	_wake.initial_velocity_min = 0.4
	_wake.initial_velocity_max = 1.2
	_wake.gravity = Vector3(0, -1.5, 0)
	_wake.scale_amount_min = 0.2
	_wake.scale_amount_max = 0.45
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.55))
	g.set_color(1, Color(1, 1, 1, 0.0))
	_wake.color_ramp = g
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = Truck._soft_dot()
	q.material = m
	_wake.mesh = q
	_wake.position = Vector3(0, 0.05, LENGTH * 0.5 + 0.3)
	add_child(_wake)


# ---------------------------------------------------------------- pontos para o jogador

## Onde o piloto senta (banco de trás, virado para a proa). Origem do jogador já compensada para a
## pose "sentado" (que põe o quadril 0,45 m à direita e 0,14 m à frente da âncora).
func seat_transform() -> Transform3D:
	var local := Transform3D(Basis(), Vector3(-0.45 + 0.25, 0.42 - 0.46, LENGTH * 0.33 + 0.14))
	return global_transform * local


## Em pé no meio do barco, para pescar (virado para a proa; a câmera escolhe para onde arremessar).
func stand_transform() -> Transform3D:
	return global_transform * Transform3D(Basis(), Vector3(0, 0.08, -0.2))


## Ponto da margem para descer (o lado do barco mais perto de chão firme). INF = longe da margem.
func shore_exit() -> Vector3:
	var space := get_world_3d().direct_space_state
	var best := Vector3.INF
	var bd := INF
	for side in [-1.0, 1.0]:
		for z in [-1.4, 0.0, 1.4, -2.6]:
			for out in [1.2, 2.0, 2.8]:
				var p: Vector3 = global_transform * Vector3(side * (BEAM * 0.5 + out), 0, z) if z != -2.6 else global_transform * Vector3(0, 0, -LENGTH * 0.5 - out)
				var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 4.0, 1)
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					continue
				var hp: Vector3 = hit.position
				var lv := Waters.level_at(hp)
				if not is_nan(lv) and lv > hp.y + 0.25:
					continue
				var d := hp.distance_to(global_position)
				if d < bd:
					bd = d
					best = hp
	return best


func is_occupied() -> bool:
	return driver != null


func set_driver(d: Node) -> void:
	driver = d
	sleeping = false
	if d == null:
		throttle = 0.0
		steer_input = 0.0
	else:
		Sfx.play_3d_pitch(&"truck_start", global_transform * Vector3(0, 0.8, LENGTH * 0.5), -10.0, 1.5)
	driver_changed.emit(d)


func set_anchor(on: bool) -> void:
	anchored = on
	sleeping = false
	if on:
		anchor_at = global_transform * Vector3(0, 0, -LENGTH * 0.45)
		var lv := Waters.level_at(anchor_at)
		var gnd := Waters.ground_at(anchor_at.x, anchor_at.z)
		anchor_at.y = gnd if not is_nan(gnd) else anchor_at.y - 2.0
		Sfx.play_3d(&"water_splash", global_transform * Vector3(0, 0.2, -LENGTH * 0.5), -4.0)
		Events.notify.emit("Âncora no fundo (%.1f m)" % maxf((lv if not is_nan(lv) else global_position.y) - anchor_at.y, 0.0))
	else:
		Events.notify.emit("Âncora recolhida")
		Sfx.play_3d(&"reel_crank", global_position + Vector3.UP, -6.0)


func is_flying() -> bool:
	return false


func speed_kmh() -> float:
	return kmh


func camera_center() -> Vector3:
	return global_position + Vector3.UP * 1.4


func camera_distance() -> float:
	return 5.2


var pitch_deg: float:
	get:
		return rad_to_deg(global_rotation.x)


# ---------------------------------------------------------------- física

## Barco longe do jogador (e sem ninguém nele) fica parado ancorado sem simular a flutuação a
## cada passo (4 barcos pelo mundo custavam física o tempo todo). Perto volta a balançar.
var _far := false
var _far_t := 0.0


func _check_far(delta: float) -> bool:
	_far_t -= delta
	if _far_t > 0.0:
		return _far
	_far_t = 0.5
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	var d := pl.global_position.distance_to(global_position) if pl else 0.0
	var want := driver == null and linear_velocity.length() < 0.5 and (d > 55.0 or (_far and d > 45.0))
	if want != _far:
		_far = want
		if _far:
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			in_water = not is_nan(Waters.level_at(global_position))
		freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		freeze = _far
	return _far


func _physics_process(delta: float) -> void:
	if _check_far(delta):
		return
	_t += delta
	kmh = linear_velocity.length() * 3.6
	var submerged := 0
	var wave := sin(_t * 1.3) * 0.025 + sin(_t * 2.1 + 1.0) * 0.015
	var wt := WorldTime.instance
	if wt:
		wave *= 1.0 + wt.wind * 3.0
	for p in _points:
		var wp := global_transform * p
		var lv := Waters.level_at(wp)
		if is_nan(lv):
			continue
		var depth := lv + wave * (1.0 if p.z < 0 else -1.0) - wp.y
		if depth <= 0.0:
			continue
		submerged += 1
		var pv := linear_velocity + angular_velocity.cross(wp - global_position)
		var f := BUOY_K * minf(depth, 0.45) - BUOY_C * pv.y
		apply_force(Vector3.UP * maxf(f, 0.0), wp - global_position)
	in_water = submerged >= 4
	if not in_water:
		_update_audio(delta)
		return
	sleeping = false
	# arrasto: anda fácil para a frente, quase nada de lado (quilha), gira devagar
	var fwd := -global_basis.z
	var right := global_basis.x
	var v := linear_velocity
	var vf := v.dot(fwd)
	var vr := v.dot(right)
	var cur := Waters.current_at(global_position)
	var rel := v - cur
	var drag := -fwd * rel.dot(fwd) * absf(rel.dot(fwd)) * 18.0 - right * rel.dot(right) * 520.0
	drag.y = 0.0
	apply_central_force(drag)
	apply_torque(-angular_velocity * Vector3(500.0, 900.0, 500.0))
	# motor de popa: empuxo na popa, virado pela cana do leme
	_tiller = move_toward(_tiller, steer_input, delta * 2.5)
	if driver != null and absf(throttle) > 0.01:
		var thrust := (THRUST if throttle > 0.0 else THRUST_BACK) * throttle
		var dir := fwd.rotated(Vector3.UP, -_tiller * 0.55)
		var at := global_transform * Vector3(0, 0.0, LENGTH * 0.5) - global_position
		apply_force(dir * thrust, at)
	elif driver != null and absf(vf) > 0.3:
		# sem acelerar, a cana ainda vira um pouco (barco andando)
		apply_torque(Vector3.UP * -_tiller * vf * 60.0)
	# âncora: corda segura o barco perto do ponto (folga de uns 3 m)
	if anchored:
		var to := anchor_at - global_position
		to.y = 0.0
		var stretch := to.length() - 2.5
		# corda esticada puxa; a âncora arrastando no fundo freia sempre (sem ficar dando voltas)
		if stretch > 0.0:
			apply_central_force(to.normalized() * stretch * 1400.0)
		apply_central_force(-Vector3(v.x, 0, v.z) * 520.0)
		apply_torque(Vector3.UP * -angular_velocity.y * 600.0)
	_update_audio(delta)
	var _unused := vr


func _process(delta: float) -> void:
	_prop_spin += throttle * delta * 40.0 if driver != null else 0.0
	if _prop:
		_prop.rotation.z = _prop_spin
	if _motor:
		_motor.rotation.y = _tiller * 0.55
	if _wake:
		_wake.emitting = in_water and kmh > 4.0
		_wake.speed_scale = clampf(0.6 + kmh / 25.0, 0.6, 1.6)
	_draw_rope()


func _draw_rope() -> void:
	var im := _anchor_rope.mesh as ImmediateMesh
	im.clear_surfaces()
	if not anchored:
		_anchor_node.visible = true
		return
	_anchor_node.visible = false
	var a := _anchor_node.global_position
	var b := anchor_at
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in 9:
		var k := i / 8.0
		var p := a.lerp(b, k)
		p.y -= sin(k * PI) * 0.3
		im.surface_add_vertex(p)
	im.surface_end()


func _update_audio(delta: float) -> void:
	var on := driver != null
	var load := absf(throttle)
	var db := -80.0 if not on else lerpf(-14.0, -3.0, load)
	_engine.volume_db = lerpf(_engine.volume_db, db, 1.0 - exp(-8.0 * delta))
	_engine.pitch_scale = 1.1 + load * 0.9 + kmh * 0.01
	if _engine.volume_db > -55.0 and not _engine.playing:
		_engine.play()
	elif _engine.volume_db <= -55.0 and _engine.playing:
		_engine.stop()
	var wdb := -80.0 if not in_water or kmh < 1.5 else lerpf(-24.0, -8.0, clampf(kmh / 25.0, 0.0, 1.0))
	_water_snd.volume_db = lerpf(_water_snd.volume_db, wdb, 1.0 - exp(-6.0 * delta))
	if _water_snd.volume_db > -55.0 and not _water_snd.playing:
		_water_snd.play()
	elif _water_snd.volume_db <= -55.0 and _water_snd.playing:
		_water_snd.stop()


# ---------------------------------------------------------------- salvar

func save_state() -> Dictionary:
	return {"xf": global_transform, "anchored": anchored, "anchor_at": anchor_at}


func load_state(d: Dictionary) -> void:
	global_transform = d.get("xf", global_transform)
	anchored = bool(d.get("anchored", false))
	anchor_at = d.get("anchor_at", anchor_at)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()
