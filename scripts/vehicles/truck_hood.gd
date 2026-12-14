class_name TruckHood
extends Area3D
## Frente da caminhonete: abrir/fechar o capô (o motor aparece) e acender os faróis.

@export var vehicle_path: NodePath = ^".."


func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	monitoring = false


func vehicle() -> Truck:
	return get_node(vehicle_path) as Truck


func get_interaction_prompt() -> String:
	if vehicle().is_occupied():
		return ""
	return "Fechar o capô" if vehicle().hood_open else "Abrir o capô"


func get_interaction_name() -> String:
	return "Caminhonete (diesel 4x4)"


func get_alt_prompt() -> String:
	return "" if vehicle().is_occupied() else ("Apagar faróis" if vehicle().lights_on else "Acender faróis")


func interact(actor: Node) -> void:
	var v := vehicle()
	if v.is_occupied():
		return
	if actor.has_method("play_gesture"):
		actor.play_gesture(&"trunk_open" if not v.hood_open else &"trunk_close", 0.9)
	v.set_hood_open(not v.hood_open)


func interact_alt(_actor: Node) -> void:
	vehicle().toggle_lights()
