class_name ArrowProjectile
extends Node3D
## Flecha em voo: velocidade inicial, gravidade e um pouco de arrasto; a ponta acompanha a
## trajetória. A cada quadro um raio do ponto anterior ao atual decide o acerto:
## - inimigo: dano (cabeça = dobro), sangue; o bandido pode defender com o escudo;
## - árvore/parede/chão: crava e fica tremendo; some depois de um tempo;
## - água: respingo (coluna d'água + anel de espuma + "ploc"), a água freia a flecha, que
##   afunda devagar e crava no leito do rio (dá para ver pela água rasa).

const GRAVITY := 7.5
const LIFETIME := 6.0
const STUCK_TIME := 40.0

var velocity := Vector3.ZERO
var damage := 40.0
var shooter: Node3D
## Tipo de flecha: &"arrow", &"arrow_broad" (caça: +dano em bicho e sangramento),
## &"arrow_bodkin" (perfurante: atravessa escudo e armadura).
var kind: StringName = &"arrow"
## Tiro perfeito (soltou na hora certa): rastro dourado.
var perfect := false
var _age := 0.0
var _trail: TrailRibbon
var _stuck := false
var _in_water := false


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
	if by is PlayerController:
		# rastro: dá para ver a curva da flecha e ajustar o próximo tiro
		a._trail = TrailRibbon.make(parent, Color(1, 1, 1, 0.5), 0.35)
		a._trail.width = 0.012
		a._trail.add_point(from)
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
	if _in_water:
		velocity.y -= 1.2 * delta
		velocity *= maxf(1.0 - 2.6 * delta, 0.0)
		if velocity.length_squared() < 0.04:
			velocity = Vector3(0, -0.25, 0) + velocity.normalized() * 0.1
	else:
		velocity.y -= GRAVITY * delta
		velocity *= 1.0 - 0.02 * delta
	var to := from + velocity * delta
	if not _in_water and _water_entry(from, to):
		return
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 16 | 32 | 256)
	if shooter:
		q.exclude = [shooter.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if _trail and is_instance_valid(_trail):
		if perfect:
			_trail.color = Color(1.0, 0.8, 0.35, 0.7)
		_trail.add_point(to if hit.is_empty() else hit.position)
	if hit.is_empty():
		global_position = to
		_orient()
		return
	_on_hit(hit)


func _on_hit(hit: Dictionary) -> void:
	var col: Object = hit.collider
	var point: Vector3 = hit.position
	var dir := velocity.normalized()
	if col is KnockableProp:
		(col as KnockableProp).knock(dir, 6.0, true, point)
	if col.has_method("receive_attack"):
		var dmg := damage
		var head := _is_headshot(col as Node3D, point)
		if head:
			dmg *= 2.0   # na cabeça
		if col is Animal:
			if kind == &"arrow_broad":
				dmg *= 1.4
				(col as Animal).bleed(25.0)
			elif kind == &"arrow_bodkin":
				dmg *= 0.85
		elif kind == &"arrow_bodkin":
			dmg *= 1.3
		var result: String = col.receive_attack(shooter, dmg, false, point)
		if kind == &"arrow_bodkin" and result == "blocked" and col.has_method("apply_damage"):
			# a ponta fina atravessa o escudo: parte do dano passa
			col.apply_damage(dmg * 0.6, shooter, point)
			result = "hit"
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
		if shooter is PlayerController:
			var dead: bool = (col.has_method("is_dead") and col.is_dead()) or (col is Animal and (col as Animal).state == Animal.S.DEAD)
			Events.hit_feedback.emit("kill" if dead else ("head" if head else "hit"))
			if head:
				Sfx.play_3d(&"sword_hit", point, 0.0, 0.0)
				if dead:
					TimeFx.slowmo(get_tree(), 0.45, 0.35)
		_stick(col as Node3D, point, dir, 0.25)
		return
	if col.has_method("apply_damage"):
		col.apply_damage(damage * 0.5, shooter, point)
		Events.hit_landed.emit(col, damage, point)
	if not _in_water:
		Sfx.play_3d(&"arrow_hit_wood", point, 0.0)
	_stick(col as Node3D, point, dir, 0.18 if _in_water else 0.32)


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


## A flecha passou da superfície do rio neste passo? Respingo e ela segue freada, debaixo d'água.
func _water_entry(from: Vector3, to: Vector3) -> bool:
	var river := get_tree().get_first_node_in_group("river") as River
	if river == null:
		return false
	var s := river.sample_at(to.x)
	if absf(to.z - s.y) > s.w + 6.0 or to.y > s.z + 0.5:
		return false
	var lv := river.surface_at(to)
	if is_nan(lv) or to.y >= lv or from.y < lv:
		return false
	var t := (from.y - lv) / maxf(from.y - to.y, 0.0001)
	var hitp := from.lerp(to, t)
	# bateu em algo antes de chegar na água?
	var q := PhysicsRayQueryParameters3D.create(from, hitp, 1 | 16 | 32)
	if shooter:
		q.exclude = [shooter.get_rid()]
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return false
	river.splash(hitp, "arrow", velocity)
	_in_water = true
	velocity *= 0.22
	global_position = hitp
	_orient()
	return true


## Acertou a cabeça? Usa a cabeça de verdade do alvo (osso "head"), não uma altura fixa —
## vale para gente, bicho e chefe grande.
func _is_headshot(target: Node3D, point: Vector3) -> bool:
	if target == null:
		return false
	if target.has_method("head_point"):
		var hp: Vector3 = target.head_point()
		var r: float = target.head_radius() if target.has_method("head_radius") else 0.2
		if target is Bandit:
			r = 0.2 * (target.get_node("Visual") as Node3D).scale.x
		return point.distance_to(hp) < r
	return point.y - target.global_position.y > 1.45
