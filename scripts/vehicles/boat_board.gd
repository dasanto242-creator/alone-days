class_name BoatBoard
extends Area3D
## Em volta do barco: "Subir no barco" (da margem ou do píer). Segundo botão: soltar/recolher a âncora.


func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	monitoring = false


func boat() -> Boat:
	return get_parent() as Boat


func get_interaction_prompt() -> String:
	var b := boat()
	if b == null or b.is_occupied():
		return ""
	return "Subir no barco"


func get_interaction_name() -> String:
	return "Barco de alumínio (motor de popa 15 hp)"


func get_alt_prompt() -> String:
	var b := boat()
	if b == null or b.is_occupied() or not b.in_water:
		return ""
	return "Recolher a âncora" if b.anchored else "Soltar a âncora"


func interact(actor: Node) -> void:
	var b := boat()
	if b and actor.has_method("enter_boat"):
		actor.enter_boat(b)


func interact_alt(_actor: Node) -> void:
	var b := boat()
	if b:
		b.set_anchor(not b.anchored)
