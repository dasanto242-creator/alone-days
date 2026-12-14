class_name TruckBed
extends Area3D
## Área atrás da caçamba. Com a tampa fechada: "Abrir a caçamba". Aberta: pôr o cooler que está
## nas mãos, tirar o cooler que está lá, mexer no equipamento guardado (varas, caixas), fechar.

@export var vehicle_path: NodePath = ^".."


func _ready() -> void:
	collision_layer = 4  # interactable
	collision_mask = 0
	monitoring = false


func vehicle() -> Truck:
	return get_node(vehicle_path) as Truck


func _player_carrying() -> Node:
	var p := get_tree().get_first_node_in_group("player")
	return p.get("carrying") if p else null


func get_interaction_prompt() -> String:
	var v := vehicle()
	if v.is_occupied():
		return ""
	if not v.tailgate_open:
		return "Abrir a caçamba"
	if _player_carrying() != null:
		return "Pôr o cooler na caçamba" if not v.has_cargo("cooler") else ""
	if v.has_cargo("cooler"):
		return "Tirar o cooler"
	return "Equipamento da caçamba"


func get_interaction_name() -> String:
	var v := vehicle()
	if v.tailgate_open:
		return "Caçamba (%.0f / %.0f kg)" % [v.bed.total_weight(), v.bed.capacity()]
	return "Caminhonete"


func get_alt_prompt() -> String:
	var v := vehicle()
	if v.is_occupied() or not v.tailgate_open:
		return ""
	if _player_carrying() != null:
		return ""
	return "Fechar a caçamba" if not v.has_cargo("cooler") else "Equipamento"


func interact(actor: Node) -> void:
	var v := vehicle()
	if v.is_occupied():
		return
	if not v.tailgate_open:
		if actor.has_method("use_tailgate"):
			actor.use_tailgate(v, true)
		return
	if _player_carrying() != null:
		if actor.has_method("load_cooler_in_truck"):
			actor.load_cooler_in_truck(v)
		return
	if v.has_cargo("cooler"):
		if actor.has_method("take_cooler_from_truck"):
			actor.take_cooler_from_truck(v)
		return
	if actor.has_method("open_container"):
		actor.open_container(v.bed, "Caçamba da caminhonete")


func interact_alt(actor: Node) -> void:
	var v := vehicle()
	if not v.tailgate_open or _player_carrying() != null:
		return
	if v.has_cargo("cooler"):
		if actor.has_method("open_container"):
			actor.open_container(v.bed, "Caçamba da caminhonete")
		return
	if actor.has_method("use_tailgate"):
		actor.use_tailgate(v, false)
