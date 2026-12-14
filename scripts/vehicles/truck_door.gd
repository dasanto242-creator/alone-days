class_name TruckDoor
extends Area3D
## Área ao lado da porta do motorista: "Entrar" (o personagem abre a porta, sobe e senta).
## Também liga/desliga os faróis por fora (segundo botão).

@export var vehicle_path: NodePath = ^".."


func _ready() -> void:
	collision_layer = 4  # interactable
	collision_mask = 0
	monitoring = false


func vehicle() -> Truck:
	return get_node(vehicle_path) as Truck


func get_interaction_prompt() -> String:
	return "" if vehicle().is_occupied() else "Entrar"


func get_interaction_name() -> String:
	return "Caminhonete"


func interact(actor: Node) -> void:
	if not vehicle().is_occupied() and actor.has_method("enter_vehicle"):
		actor.enter_vehicle(vehicle())
