class_name HorseMount
extends Area3D
## Área ao lado esquerdo do cavalo: "Montar".

@export var horse_path: NodePath = ^".."


func _ready() -> void:
	collision_layer = 4  # interactable
	collision_mask = 0
	monitoring = false


func horse() -> Horse:
	return get_node(horse_path) as Horse


func get_interaction_prompt() -> String:
	var h := horse()
	return "Montar" if not h.is_occupied() and h.speed < 2.5 and not h.is_rearing() else ""


func get_interaction_name() -> String:
	return horse().horse_name


func interact(actor: Node) -> void:
	var h := horse()
	if not h.is_occupied() and h.speed < 2.5 and actor.has_method("mount_horse"):
		actor.mount_horse(h)


func get_alt_prompt() -> String:
	var h := horse()
	return "Cuidar" if not h.is_occupied() and h.speed < 1.0 and not h.is_rearing() else ""


func interact_alt(actor: Node) -> void:
	if actor is PlayerController and not horse().is_occupied():
		HorseCareMenu.open(actor as PlayerController, horse())
