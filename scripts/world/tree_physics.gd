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

var _grid := {}                    # Vector2i -> Array[TreeRef]
var _active: Array = []            # árvores balançando agora
var _forest: Node3D


func _ready() -> void:
	_forest = get_parent() as Node3D
	_index.call_deferred()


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
		for c in body.get_children():
			var cs := c as CollisionShape3D
			if cs and cs.shape is CylinderShape3D:
				shapes[Vector2i(roundi(cs.global_position.x * 4.0), roundi(cs.global_position.z * 4.0))] = cs
	for cell in near.get_children():
		for c in cell.get_children():
			var mmi := c as MultiMeshInstance3D
			if mmi == null or not (c.name.begins_with("Pines") or c.name.begins_with("Oaks")):
				continue
			var h := 9.5 if c.name.ends_with("0") else 12.5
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
