class_name ArrowProjectile
extends Node3D
## Flecha em voo: velocidade inicial, gravidade e um pouco de arrasto; a ponta acompanha a
## trajetória. A cada quadro um raio do ponto anterior ao atual decide o acerto:
## - inimigo: dano (cabeça = dobro), sangue; o bandido pode defender com o escudo;
## - árvore/parede/chão: crava e fica tremendo; some depois de um tempo.

const GRAVITY := 7.5
const LIFETIME := 6.0
const STUCK_TIME := 40.0

var velocity := Vector3.ZERO
var damage := 40.0
var shooter: Node3D
var _age := 0.0
var _stuck := false


static func fire(parent: Node, from: Vector3, vel: Vector3, dmg: float, by: Node3D) -> ArrowProjectile:
	var a := ArrowProjectile.new()
	a.velocity = vel
	a.damage = dmg
	a.shooter = by
	parent.add_child(a)
	a.global_position = from
	var model := (load("res://assets/models/weapons/arrow.glb") as PackedScene).instantiate() as Node3D
	a.add_child(model)
	# o modelo cresce em +Y a partir do encaixe; a ponta fica 0,83 m à frente
	model.position = Vector3(0, -0.8, 0)
	a._orient()
	return a


func _orient() -> void:
	if velocity.length_squared() < 0.01:
		return
	var y := velocity.normalized()
	var x := Vector3.UP.cross(y)
	if x.length_squared() < 0.001:
		x = Vector3.RIGHT
	x = x.normalized()
	global_basis = Basis(x, y, x.cross(y)).orthonormalized()


func _physics_process(delta: float) -> void:
	_age += delta
	if _stuck:
		if _age > STUCK_TIME:
			queue_free()
		return
	if _age > LIFETIME:
		queue_free()
		return
	var from := global_position
	velocity.y -= GRAVITY * delta
	velocity *= 1.0 - 0.02 * delta
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 16 | 32)
	if shooter:
		q.exclude = [shooter.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		global_position = to
		_orient()
		return
	_on_hit(hit)


func _on_hit(hit: Dictionary) -> void:
	var col: Object = hit.collider
	var point: Vector3 = hit.position
	var dir := velocity.normalized()
	if col.has_method("receive_attack"):
		var dmg := damage
		if col is Node3D and point.y - (col as Node3D).global_position.y > 1.45:
			dmg *= 2.0   # na cabeça
		var result: String = col.receive_attack(shooter, dmg, false, point)
		if result == "blocked" or result == "parried":
			Sfx.play_3d(&"arrow_hit_wood", point, 2.0)
			SparkEffect.spawn(get_parent(), point, -dir, false)
			# ricocheteia e cai
			velocity = (-dir * 3.0 + Vector3.UP * 2.0)
			global_position = point - dir * 0.1
			return
		if result == "dodged":
			global_position = point + dir * 0.6
			return
		Sfx.play_3d(&"arrow_hit_flesh", point, 2.0)
		BloodEffect.spawn(get_parent(), point, -dir)
		Events.hit_landed.emit(col, dmg, point)
		_stick(col as Node3D, point, dir, 0.25)
		return
	if col.has_method("apply_damage"):
		col.apply_damage(damage * 0.5, shooter, point)
		Events.hit_landed.emit(col, damage, point)
	Sfx.play_3d(&"arrow_hit_wood", point, 0.0)
	_stick(col as Node3D, point, dir, 0.32)


## Crava: a ponta entra um pouco no que acertou e a flecha passa a seguir esse objeto.
func _stick(target: Node3D, point: Vector3, dir: Vector3, depth: float) -> void:
	_stuck = true
	_age = 0.0
	global_position = point + dir * depth
	if target and is_instance_valid(target):
		reparent(target, true)
	# no corpo de um bandido some logo (o corpo pode desaparecer)
	if target is Bandit:
		get_tree().create_timer(8.0, false).timeout.connect(func() -> void:
			if is_instance_valid(self):
				queue_free())
