class_name TreePhysics
extends Node
## Pinheiros reagindo ao dragão (os pinheiros são instâncias de MultiMesh, sem física própria):
## - o corpo, a cauda e as asas do dragão encostando na copa empurram a árvore, que enverga
##   e volta balançando como uma mola (com amortecimento);
## - batendo no tronco o dragão é freado e empurrado para fora (colisão de verdade);
## - batida forte (dragão rápido) quebra o tronco: a árvore vira um corpo rígido que tomba na
##   direção do golpe, com estalo e folhas voando.
## Só as árvores perto do dragão são verificadas (grade de 8 m), então o custo é pequeno.

const CELL := 8.0
const TRUNK_R := 0.4
const CANOPY_R := 2.1
const BREAK_SPEED := 11.0
const CHOP_HITS := 6          # golpes de machado (força 1) para derrubar
const REGROW_TIME := 420.0    # a árvore cortada volta a crescer

static var instance: TreePhysics
const FOREST_COLLISION := preload("res://scripts/world/forest_collision.gd")

class TreeRef:
	var mmi: MultiMeshInstance3D
	var index: int
	var base: Transform3D
	var height: float
	var angle := Vector2.ZERO      # inclinação (x, z) em radianos
	var spin := Vector2.ZERO       # velocidade angular
	var broken := false
	var shape: CollisionShape3D
	var creak := 0.0
	var hits := 0
	var stump: Node3D

var _grid := {}                    # Vector2i -> Array[TreeRef]
var _active: Array = []            # árvores balançando agora
var _forest: Node3D
var _hint_t := 0.0


func _ready() -> void:
	instance = self
	_forest = get_parent() as Node3D
	_index.call_deferred()


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _index() -> void:
	var near := _forest.get_node_or_null("Near")
	if near == null:
		return
	# colisões dos troncos (para desligar quando a árvore quebra)
	var shapes := {}
	for chunk in _forest.get_children():
		var body := chunk.get_node_or_null("Collision")
		if body == null:
			continue
		# troncos recebem golpes de machado (cortar qualquer árvore do mapa)
		if body.get_script() == null:
			body.set_script(FOREST_COLLISION)
		for c in body.get_children():
			var cs := c as CollisionShape3D
			if cs and cs.shape is CylinderShape3D:
				shapes[Vector2i(roundi(cs.global_position.x * 4.0), roundi(cs.global_position.z * 4.0))] = cs
	for cell in near.get_children():
		for c in cell.get_children():
			var mmi := c as MultiMeshInstance3D
			if mmi == null or not (c.name.begins_with("Pines") or c.name.begins_with("Oaks") or c.name.begins_with("Dead")):
				continue
			var h := 9.5 if c.name.ends_with("0") else 12.5
			if c.name.begins_with("Dead"):
				h = 7.0
			var xforms: Array = mmi.get_meta("xforms", [])
			for i in mmi.multimesh.instance_count:
				var t := TreeRef.new()
				t.mmi = mmi
				t.index = i
				t.base = xforms[i] if i < xforms.size() else mmi.multimesh.get_instance_transform(i)
				t.height = h * t.base.basis.get_scale().y
				t.shape = shapes.get(Vector2i(roundi(t.base.origin.x * 4.0), roundi(t.base.origin.z * 4.0)))
				var key := Vector2i(floori(t.base.origin.x / CELL), floori(t.base.origin.z / CELL))
				if not _grid.has(key):
					_grid[key] = []
				_grid[key].append(t)


func _physics_process(delta: float) -> void:
	Prof.begin(&"tree_physics")
	_physics_process_impl(delta)
	Prof.end(&"tree_physics")


func _physics_process_impl(delta: float) -> void:
	_hint_t = maxf(_hint_t - delta, 0.0)
	for d in get_tree().get_nodes_in_group("dragons"):
		var dragon := d as Dragon
		if dragon and dragon.state != Dragon.State.LYING:
			_dragon_contacts(dragon, delta)
	_simulate(delta)


## Esferas que representam o dragão: corpo, peito, cauda e (voando) as pontas das asas.
func _probes(dragon: Dragon) -> Array:
	var x := dragon.global_transform
	var out := [[x * Vector3(0, 2.1, -0.5), 1.4], [x * Vector3(0, 2.6, -3.0), 1.0], [x * Vector3(0, 1.6, 2.8), 0.9],
		[x * Vector3(0, 1.0, 5.0), 0.6]]
	if dragon.is_flying():
		for s in [-1.0, 1.0]:
			out.append([x * Vector3(s * 4.0, 2.6, -0.6), 1.0])
			out.append([x * Vector3(s * 7.2, 2.6, -0.2), 0.8])
	return out


func _dragon_contacts(dragon: Dragon, delta: float) -> void:
	var vel := dragon.velocity
	var speed := vel.length()
	var probes := _probes(dragon)
	var c := dragon.global_position
	var k0 := Vector2i(floori(c.x / CELL), floori(c.z / CELL))
	for gx in range(k0.x - 2, k0.x + 3):
		for gz in range(k0.y - 2, k0.y + 3):
			var list: Array = _grid.get(Vector2i(gx, gz), [])
			for t: TreeRef in list:
				if t.broken:
					continue
				_touch(t, dragon, probes, vel, speed, delta)


func _touch(t: TreeRef, dragon: Dragon, probes: Array, vel: Vector3, speed: float, delta: float) -> void:
	var o: Vector3 = t.base.origin
	for p in probes:
		var pos: Vector3 = p[0]
		var r: float = p[1]
		var y := pos.y - o.y
		if y < -r or y > t.height + r:
			continue
		var d := Vector2(pos.x - o.x, pos.z - o.z)
		var dist := d.length()
		# copa: mais larga embaixo, fina em cima
		var hk := clampf(y / t.height, 0.0, 1.0)
		var canopy := CANOPY_R * (1.15 - hk) if hk > 0.18 else TRUNK_R
		if dist > canopy + r:
			continue
		var push_dir := -d / maxf(dist, 0.01)    # do dragão para a árvore
		var hv := Vector2(vel.x, vel.z)
		var into := maxf(hv.dot(push_dir), 0.0)
		var depth := (canopy + r - dist) / (canopy + r)
		# empurra a árvore (mais forte quanto mais alto e mais rápido)
		t.spin += push_dir * (into * 0.08 + depth * 2.5) * (0.4 + hk) * delta * 8.0
		if not t in _active:
			_active.append(t)
		if t.creak <= 0.0 and into > 2.0:
			t.creak = 1.2
			Sfx.play_3d(&"tree_creak", o + Vector3.UP * t.height * 0.5, -2.0, 0.15)
			_leaves(o + Vector3.UP * clampf(y, 2.0, t.height - 1.0), push_dir, 10)
		# tronco: colisão de verdade (só na altura do tronco/copa baixa)
		if dist < TRUNK_R + r * 0.8 and y < t.height * 0.8:
			if into > BREAK_SPEED or (dragon.is_flying() and speed > BREAK_SPEED * 1.2):
				_break(t, push_dir, into, y)
				dragon.velocity *= 0.75
			else:
				# empurra o dragão para fora e tira a velocidade que entrava na árvore
				var n3 := Vector3(-push_dir.x, 0.0, -push_dir.y)
				var vin := dragon.velocity.dot(-n3)
				if vin > 0.0:
					dragon.velocity += n3 * vin * 1.2
				dragon.global_position += n3 * (TRUNK_R + r * 0.8 - dist) * 0.5
			return


## Mola amortecida: cada árvore volta para o prumo balançando.
func _simulate(delta: float) -> void:
	for t: TreeRef in _active.duplicate():
		t.creak = maxf(t.creak - delta, 0.0)
		if t.broken:
			_active.erase(t)
			continue
		var acc := -t.angle * 28.0 - t.spin * 3.2
		t.spin += acc * delta
		t.angle += t.spin * delta
		t.angle = t.angle.limit_length(0.5)
		if t.angle.length() < 0.002 and t.spin.length() < 0.004:
			t.angle = Vector2.ZERO
			t.spin = Vector2.ZERO
			_active.erase(t)
		_apply(t)


func _apply(t: TreeRef) -> void:
	var a := t.angle
	var amount := a.length()
	var xf := t.base
	if amount > 0.0001:
		# gira em volta da base, no eixo perpendicular à direção do empurrão
		var axis := Vector3(a.y, 0.0, -a.x).normalized()
		xf = Transform3D(Basis(axis, amount) * t.base.basis, t.base.origin)
	t.mmi.multimesh.set_instance_transform(t.index, xf)


## Quebra: esconde a instância, desliga a colisão do tronco e cria uma árvore com física que
## tomba na direção do golpe.
func _break(t: TreeRef, dir: Vector2, speed: float, hit_y: float) -> void:
	t.broken = true
	t.mmi.multimesh.set_instance_transform(t.index, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), t.base.origin))
	if t.shape:
		t.shape.set_deferred("disabled", true)
	var body := RigidBody3D.new()
	body.mass = 600.0
	body.collision_layer = 1
	body.collision_mask = 1 | 32
	var mi := MeshInstance3D.new()
	mi.mesh = t.mmi.multimesh.mesh
	mi.transform = Transform3D(t.base.basis, Vector3.ZERO)
	body.add_child(mi)
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = t.height * 0.9
	var col := CollisionShape3D.new()
	col.shape = cap
	col.position = Vector3(0, t.height * 0.45, 0)
	body.add_child(col)
	var canopy := SphereShape3D.new()
	canopy.radius = 1.6
	var col2 := CollisionShape3D.new()
	col2.shape = canopy
	col2.position = Vector3(0, t.height * 0.55, 0)
	body.add_child(col2)
	_forest.get_parent().add_child(body)
	body.global_position = t.base.origin + Vector3.UP * 0.15
	var push := Vector3(dir.x, 0.0, dir.y)
	body.apply_impulse(push * (speed * 90.0 + 900.0), Vector3.UP * clampf(hit_y, 2.0, t.height * 0.8))
	body.angular_damp = 0.6
	Sfx.play_3d(&"tree_crack", t.base.origin + Vector3.UP * 2.0, 4.0)
	get_tree().create_timer(1.2, false).timeout.connect(func() -> void:
		if is_instance_valid(body):
			Sfx.play_3d(&"tree_fall", body.global_position, 2.0))
	_leaves(t.base.origin + Vector3.UP * hit_y, dir, 40)
	# depois de cair e parar, vira cenário (para de calcular física)
	get_tree().create_timer(12.0, false).timeout.connect(func() -> void:
		if is_instance_valid(body):
			body.freeze = true)


static var _leaf_mat: StandardMaterial3D


func _leaves(at: Vector3, dir: Vector2, amount: int) -> void:
	if _leaf_mat == null:
		_leaf_mat = StandardMaterial3D.new()
		_leaf_mat.albedo_color = Color(0.22, 0.32, 0.16)
		_leaf_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.03)
	q.material = _leaf_mat
	p.mesh = q
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = 2.5
	p.direction = Vector3(dir.x, 0.6, dir.y)
	p.spread = 60.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -1.6, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.angular_velocity_min = -200.0
	p.angular_velocity_max = 200.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.2
	_forest.get_parent().add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(3.0, false).timeout.connect(p.queue_free)


# ---------------------------------------------------------------- machado

## Árvore em pé mais perto do ponto (no plano), até `radius` metros.
func _nearest(point: Vector3, radius: float) -> TreeRef:
	var k0 := Vector2i(floori(point.x / CELL), floori(point.z / CELL))
	var best: TreeRef = null
	var bd := radius
	for gx in range(k0.x - 1, k0.x + 2):
		for gz in range(k0.y - 1, k0.y + 2):
			for t: TreeRef in _grid.get(Vector2i(gx, gz), []):
				if t.broken:
					continue
				var d := Vector2(t.base.origin.x - point.x, t.base.origin.z - point.z).length()
				if d < bd:
					bd = d
					best = t
	return best


## Golpe de machado num tronco da floresta: lascas, a árvore treme; no último golpe ela tomba
## para longe de quem corta, solta lenha, fica o toco e depois cresce de novo.
func chop(point: Vector3, source: Node) -> bool:
	var t := _nearest(point, 2.6)
	if t == null:
		return false
	var d: ItemData = null
	var w := source.get_node_or_null("Weapons") if source else null
	if w and w.has_method("wielded_data"):
		d = w.wielded_data()
	var power := d.chop_power if d else 0.0
	var from: Vector3 = (source as Node3D).global_position if source is Node3D else point + Vector3.BACK
	var o := t.base.origin
	var away := Vector2(o.x - from.x, o.z - from.z)
	away = away.normalized() if away.length() > 0.01 else Vector2(0, -1)
	var hit_at := Vector3(o.x - away.x * 0.3, clampf(point.y, o.y + 0.6, o.y + 1.6), o.z - away.y * 0.3)
	if power <= 0.0:
		# flecha no tronco não dá dica; soco/espada sim
		if d == null or d.weapon_kind == ItemData.WeaponKind.MELEE:
			Sfx.play_3d(&"wood_knock", hit_at)
			if _hint_t <= 0.0 and source is PlayerController:
				Events.notify.emit("Precisa de um machado para cortar")
				_hint_t = 4.0
		return false
	t.hits += 1
	Sfx.play_3d(&"axe_chop", hit_at)
	_chips(hit_at, from)
	t.spin += away * 0.25
	if not t in _active:
		_active.append(t)
	if t.hits >= ceili(float(CHOP_HITS) / power):
		_fell(t, away)
	return true


func _fell(t: TreeRef, away2: Vector2) -> void:
	t.broken = true
	_active.erase(t)
	t.mmi.multimesh.set_instance_transform(t.index, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), t.base.origin))
	if t.shape:
		t.shape.set_deferred("disabled", true)
	var o := t.base.origin
	var scene_root := _forest.get_parent()
	# a árvore que cai: mesma malha, girando na base
	var pivot := Node3D.new()
	pivot.name = "FallingTree"
	scene_root.add_child(pivot)
	pivot.global_position = o
	var mi := MeshInstance3D.new()
	mi.mesh = t.mmi.multimesh.mesh
	mi.transform = Transform3D(t.base.basis, Vector3.ZERO)
	pivot.add_child(mi)
	t.stump = _make_stump(t)
	scene_root.add_child(t.stump)
	t.stump.global_position = o
	var away := Vector3(away2.x, 0.0, away2.y)
	var axis := Vector3.UP.cross(away).normalized()
	Sfx.play_3d(&"tree_crack", o + Vector3.UP * 1.5, 2.0)
	var tw := pivot.create_tween()
	tw.tween_property(pivot, "basis", Basis(axis, deg_to_rad(6.0)), 0.7).set_trans(Tween.TRANS_SINE)
	tw.tween_property(pivot, "basis", Basis(axis, deg_to_rad(86.0)), 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		Sfx.play_3d(&"tree_fall", o + away * 4.0, 2.0)
		Events.noise_emitted.emit(o, 25.0, self)
		_leaves(o + away * t.height * 0.6 + Vector3.UP * 0.8, away2, 30)
		var side := Vector3.UP.cross(away).normalized()
		var n := 3 if t.height < 8.0 else 4
		for i in n:
			var p := o + away * (1.4 + i * (t.height * 0.55 / n)) + side * randf_range(-0.35, 0.35) + Vector3.UP * 0.4
			var pk := ItemPickup.spawn(scene_root, &"firewood", 1, 100.0, p)
			if pk:
				pk.rotation.y = randf() * TAU)
	tw.tween_property(pivot, "basis", Basis(axis, deg_to_rad(80.0)), 0.15).set_ease(Tween.EASE_OUT)
	tw.tween_property(pivot, "basis", Basis(axis, deg_to_rad(84.0)), 0.25).set_ease(Tween.EASE_IN)
	tw.tween_interval(6.0)
	tw.tween_property(pivot, "position:y", o.y - 1.2, 3.0).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(pivot.queue_free)
	get_tree().create_timer(REGROW_TIME, false).timeout.connect(_regrow.bind(t))


## Cresce de novo (só quando o jogador está longe, para não "brotar" na frente dele).
func _regrow(t: TreeRef) -> void:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p and p.global_position.distance_to(t.base.origin) < 60.0:
		get_tree().create_timer(30.0, false).timeout.connect(_regrow.bind(t))
		return
	t.broken = false
	t.hits = 0
	t.angle = Vector2.ZERO
	t.spin = Vector2.ZERO
	t.mmi.multimesh.set_instance_transform(t.index, t.base)
	if t.shape:
		t.shape.set_deferred("disabled", false)
	if is_instance_valid(t.stump):
		t.stump.queue_free()
	t.stump = null


static var _bark: StandardMaterial3D
static var _cut: StandardMaterial3D


func _make_stump(t: TreeRef) -> Node3D:
	if _bark == null:
		_bark = StandardMaterial3D.new()
		_bark.albedo_color = Color(0.27, 0.2, 0.14)
		_bark.roughness = 0.95
		_cut = StandardMaterial3D.new()
		_cut.albedo_color = Color(0.72, 0.58, 0.4)
		_cut.roughness = 0.85
	var k := t.base.basis.get_scale().x
	var r := 0.24 * k
	var root := Node3D.new()
	root.name = "Stump"
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r * 1.25
	c.height = 0.45
	c.radial_segments = 9
	c.material = _bark
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.position.y = 0.2
	root.add_child(mi)
	var top := CylinderMesh.new()
	top.top_radius = r * 0.92
	top.bottom_radius = r * 0.92
	top.height = 0.02
	top.radial_segments = 9
	top.material = _cut
	var tmi := MeshInstance3D.new()
	tmi.mesh = top
	tmi.position.y = 0.43
	root.add_child(tmi)
	# o toco continua sólido
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = 0.45
	cs.shape = sh
	cs.position.y = 0.22
	body.add_child(cs)
	root.add_child(body)
	return root


static var _chip_mesh: BoxMesh


func _chips(point: Vector3, from: Vector3) -> void:
	if _chip_mesh == null:
		_chip_mesh = BoxMesh.new()
		_chip_mesh.size = Vector3(0.05, 0.015, 0.03)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.78, 0.64, 0.45)
		_chip_mesh.material = m
	var fx := CPUParticles3D.new()
	fx.one_shot = true
	fx.amount = 10
	fx.lifetime = 0.7
	fx.explosiveness = 0.95
	var out := from - point
	out.y = 0.0
	fx.direction = (out.normalized() + Vector3.UP * 0.6).normalized() if out.length_squared() > 0.0 else Vector3.UP
	fx.spread = 45.0
	fx.initial_velocity_min = 1.5
	fx.initial_velocity_max = 3.0
	fx.gravity = Vector3(0, -9.8, 0)
	fx.angular_velocity_min = -400.0
	fx.angular_velocity_max = 400.0
	fx.mesh = _chip_mesh
	_forest.get_parent().add_child(fx)
	fx.global_position = point
	fx.emitting = true
	get_tree().create_timer(1.2).timeout.connect(fx.queue_free)
