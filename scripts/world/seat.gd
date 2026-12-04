class_name Seat
extends AnimatableBody3D
## Cadeira de verdade junto de uma mesa (taverna, casa). A cadeira é puxada, a pessoa senta,
## chega para a frente, e ao levantar empurra a cadeira de volta — tudo sincronizado com as
## animações sit_down/stand_up (tools/character/life_anims.py usa a mesma geometria).
## A origem do nó é o centro do assento ENCAIXADO na mesa; a frente (-Z) aponta para a mesa.
## Copos e pratos servidos ficam nesta cadeira (cup/plate) e são pegos de verdade pela mão.

const ANCHOR := Vector3(-0.45, 0.0, 0.25)   # onde a pessoa fica em pé (à esquerda da cadeira)
const PULLED := 0.25                         # cadeira puxada para trás (m)
const SEATED := 0.05                         # com a pessoa sentada (chegou para a frente)
# posições na mesa (no referencial da âncora): ver life_anims.CUP / PLATE
const CUP_AT := Vector3(0.65, 0.79, -0.70)
const PLATE_AT := Vector3(0.40, 0.79, -0.72)
# instantes das animações (life_anims.EVENTS)
const SIT_GRAB := 20.0 / 30.0
const SIT_RELEASE := 34.0 / 30.0
const SIT_SCOOT := 64.0 / 30.0
const STAND_PUSH := 8.0 / 30.0
const STAND_GRAB := 48.0 / 30.0
const STAND_TUCK := 52.0 / 30.0
const DRINK_GRAB := 18.0 / 30.0
const DRINK_RELEASE := 72.0 / 30.0
const EAT_GRAB := 12.0 / 30.0
const EAT_BITES := [26.0 / 30.0, 60.0 / 30.0]
const EAT_RELEASE := 88.0 / 30.0

@export var movable := true
@export var table_center := Vector3.ZERO     # local (para o garçom achar a mesa)
@export var place := ""                       # "tavern", "home"

var occupant: Node3D
var reserved_by: Node3D
var cup: Node3D
var plate: Node3D
var order_pending := false
var _rest: Transform3D
var _tw: Tween


func _ready() -> void:
	add_to_group("seats")
	_rest = global_transform
	sync_to_physics = false
	collision_layer = 128 | 4   # móveis (o jogador e os moradores esbarram) + interativo
	collision_mask = 0
	if get_node_or_null("Mesh") == null:
		var mi := Props.make("chair" if movable else "stool")
		mi.name = "Mesh"
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.visibility_range_end = 70.0
		add_child(mi)
	if get_node_or_null("Shape") == null:
		var cs := CollisionShape3D.new()
		cs.name = "Shape"
		var b := BoxShape3D.new()
		b.size = Vector3(0.42, 0.5, 0.42)
		cs.shape = b
		cs.position.y = 0.25
		add_child(cs)


func is_free(who: Node3D = null) -> bool:
	return occupant == null and (reserved_by == null or reserved_by == who or not is_instance_valid(reserved_by))


func rest_transform() -> Transform3D:
	return _rest


## Onde a pessoa fica em pé antes de sentar / depois de levantar (virada para a mesa).
func anchor_transform() -> Transform3D:
	var b := _rest.basis.orthonormalized()
	return Transform3D(b, _rest * ANCHOR)


func anchor_yaw() -> float:
	var f := -_rest.basis.z
	return atan2(-f.x, -f.z)


func cup_transform() -> Transform3D:
	var a := anchor_transform()
	return Transform3D(a.basis, a * CUP_AT)


func plate_transform() -> Transform3D:
	var a := anchor_transform()
	return Transform3D(a.basis, a * PLATE_AT)


## Onde o garçom para para servir: no canto da mesa, à direita de quem está sentado.
func serve_point() -> Vector3:
	# canto livre da mesa (na diagonal entre esta cadeira e a da direita), longe do tampo
	return _rest * Vector3(0.85, 0.0, 0.1)


func table_world() -> Vector3:
	return _rest * table_center


func _slide(z: float, dur: float, delay := 0.0) -> void:
	if not movable:
		return
	var to := _rest.translated_local(Vector3(0, 0, z))
	if _tw and _tw.is_valid() and delay <= 0.0:
		_tw.kill()
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(self, "global_transform", to, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw = tw


## Chamado quando a animação de sentar começa (a cadeira acompanha a mão e o corpo).
func begin_sit(who: Node3D) -> void:
	occupant = who
	reserved_by = who
	_slide(PULLED, SIT_RELEASE - SIT_GRAB, SIT_GRAB)
	var tw := create_tween()
	tw.tween_interval(SIT_SCOOT)
	tw.tween_callback(func() -> void: _slide(SEATED, 0.22))
	if movable:
		get_tree().create_timer(SIT_GRAB, false).timeout.connect(func() -> void:
			if is_inside_tree() and global_position.distance_to(_rest.origin) < 0.6:
				Sfx.play_3d(&"chair", global_position + Vector3.UP * 0.3, -6.0))


func begin_stand() -> void:
	_slide(PULLED, 0.6, STAND_PUSH)
	var tw := create_tween()
	tw.tween_interval(STAND_TUCK)
	tw.tween_callback(func() -> void: _slide(0.0, 0.18))
	var who := occupant
	tw.tween_interval(0.3)
	tw.tween_callback(func() -> void:
		if occupant == who:
			occupant = null
			reserved_by = null)


# ---------------------------------------------------------------- o que está servido na mesa

## Põe na mesa (vindo da bandeja do garçom): o copo/prato desliza até o lugar certo.
func serve(dish: Node3D, item_id: StringName, portions: int) -> void:
	dish.set_meta("item_id", item_id)
	dish.set_meta("portions", portions)
	var drink := Props.is_drink(item_id)
	var old := cup if drink else plate
	if old and is_instance_valid(old):
		old.queue_free()
	var to := cup_transform() if drink else plate_transform()
	var keep := dish.global_transform
	if dish.get_parent():
		dish.get_parent().remove_child(dish)
	get_parent().add_child(dish)
	dish.global_transform = keep
	var tw := dish.create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(dish, "global_transform", to, 0.3)
	if drink:
		cup = dish
	else:
		plate = dish
	order_pending = false


func has_drink() -> bool:
	return cup != null and is_instance_valid(cup) and int(cup.get_meta("portions", 0)) > 0


func has_food() -> bool:
	return plate != null and is_instance_valid(plate) and int(plate.get_meta("portions", 0)) > 0


func dirty_dishes() -> Array:
	var out := []
	for d in [cup, plate]:
		if d != null and is_instance_valid(d) and int(d.get_meta("portions", 0)) <= 0:
			out.append(d)
	return out


func is_dirty() -> bool:
	return not dirty_dishes().is_empty()


## Um gole/uma colherada: devolve o item (para aplicar os efeitos) e troca o visual quando acaba.
func take_portion(drink: bool) -> ItemData:
	var d := cup if drink else plate
	if d == null or not is_instance_valid(d):
		return null
	var n := int(d.get_meta("portions", 0))
	if n <= 0:
		return null
	n -= 1
	d.set_meta("portions", n)
	var data := Items.get_item(d.get_meta("item_id"))
	if n <= 0 and d is MeshInstance3D:
		(d as MeshInstance3D).mesh = Props.mesh("mug" if drink else ("bowl_empty" if d.get_meta("item_id") == &"stew" else "plate_dirty"))
	return data


func portions_total(drink: bool) -> int:
	var d := cup if drink else plate
	return int(d.get_meta("portions_total", 3)) if d else 3


## O garçom recolhe a louça suja (devolve os nós para irem na bandeja).
func collect_dirty() -> Array:
	var out := dirty_dishes()
	if cup in out:
		cup = null
	if plate in out:
		plate = null
	return out


# ---------------------------------------------------------------- beber e comer sentado

## Toca o gole: a mão vai até o copo, PEGA o copo de verdade (ele passa para a mão), bebe e o
## devolve no mesmo lugar. on_sip(item) é chamado com o gole na boca. Devolve a duração.
func drink_sequence(anim: SurvivorAnimator, on_sip: Callable) -> float:
	if not has_drink():
		return 0.0
	var c := cup
	var len := anim.play_use(&"sit_drink")
	var tree := get_tree()
	tree.create_timer(DRINK_GRAB, false).timeout.connect(func() -> void:
		if is_instance_valid(c) and is_instance_valid(anim):
			anim.grab(c, "R"))
	tree.create_timer(1.35, false).timeout.connect(func() -> void:
		if is_instance_valid(c):
			Sfx.play_3d(&"drink", c.global_position, -8.0)
			var item := take_portion(true)
			if item and on_sip.is_valid():
				on_sip.call(item))
	tree.create_timer(DRINK_RELEASE, false).timeout.connect(func() -> void:
		if is_instance_valid(c) and is_instance_valid(anim) and is_inside_tree():
			anim.release(c, get_parent(), cup_transform(), 0.12)
			Sfx.play_3d(&"mug_down", cup_transform().origin, -10.0))
	return len


## Duas colheradas: a colher aparece na mão ao pegar no prato, a comida some na boca.
func eat_sequence(anim: SurvivorAnimator, on_bite: Callable) -> float:
	if not has_food():
		return 0.0
	var len := anim.play_use(&"sit_eat")
	var tree := get_tree()
	tree.create_timer(EAT_GRAB, false).timeout.connect(func() -> void:
		if is_instance_valid(anim):
			anim.set_tool(&"bite"))
	for k in EAT_BITES.size():
		var t: float = EAT_BITES[k]
		tree.create_timer(t, false).timeout.connect(func() -> void:
			if not is_instance_valid(anim):
				return
			anim.set_tool(&"spoon")
			Sfx.play_3d(&"eat", anim.global_position + Vector3.UP * 1.3, -10.0)
			var item := take_portion(false)
			if item and on_bite.is_valid():
				on_bite.call(item))
		if k == 0:
			tree.create_timer(t + 0.75, false).timeout.connect(func() -> void:
				if is_instance_valid(anim) and has_food():
					anim.set_tool(&"bite"))
	tree.create_timer(EAT_RELEASE, false).timeout.connect(func() -> void:
		if is_instance_valid(anim):
			anim.set_tool(&""))
	return len


# ---------------------------------------------------------------- interação

func get_interaction_prompt() -> String:
	if occupant != null:
		return "Ocupado"
	return "Sentar"


func get_interaction_name() -> String:
	return "Cadeira" if movable else "Banco"


func interact(actor: Node) -> void:
	if not is_free(actor as Node3D):
		Events.notify.emit("Lugar ocupado")
		return
	if actor.has_method("sit_at"):
		actor.sit_at(self)
