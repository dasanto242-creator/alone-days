extends StaticBody3D
## Placa "À venda" na frente da casa: comprar (com confirmação).


func _prop() -> Property:
	return get_parent() as Property


func get_interaction_prompt() -> String:
	var p := _prop()
	return "Comprar %s (%d moedas)" % [p.prop_name, p.price] if p else "Placa"


func get_interaction_name() -> String:
	return "Placa: À venda"


func interact(actor: Node) -> void:
	var p := _prop()
	if p == null or p.owned:
		return
	var inv: Inventory = actor.get("inventory")
	var have := inv.count_of(&"coin") if inv else 0
	var desc: String = {"cottage": "um cômodo, cama, lareira, baú, armeiro e despensa",
		"house": "sala e quarto, mesa para dois, baú, armeiro e despensa",
		"manor": "dois andares com escada, quarto em cima, mesa para quatro"}.get(p.kind, "")
	ChoicePanel.show_choices("%s — %s\n%s\nVocê tem %d moedas" % [p.title(), "%d moedas" % p.price, desc, have], [
		{"text": "Comprar por %d moedas" % p.price, "cb": p.buy.bind(actor), "disabled": have < p.price,
			"hint": "" if have >= p.price else "faltam %d" % (p.price - have)},
		{"text": "Agora não"},
	], true)
