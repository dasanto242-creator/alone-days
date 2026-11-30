extends Area3D
## Faixa das margens do rio: "Beber água" (o personagem ajoelha e bebe com as mãos).


func get_interaction_prompt() -> String:
	return "Beber água"


func get_interaction_name() -> String:
	return "Rio"


func interact(actor: Node) -> void:
	if actor.has_method("drink_from_river"):
		actor.drink_from_river(get_parent() as River)
