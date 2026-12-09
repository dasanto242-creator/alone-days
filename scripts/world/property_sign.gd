extends StaticBody3D
## Placa "À venda" na frente da casa ou no portão do terreno: comprar (com confirmação).
## O dono (Property ou LandPlot) tem prop_name, price, owned, title(), describe() e buy(actor).


func _prop() -> Node:
	var p := get_parent()
	return p if p and p.has_method("buy") else null


func get_interaction_prompt() -> String:
	var p := _prop()
	return "Comprar %s (%d moedas)" % [p.get("prop_name"), p.get("price")] if p else "Placa"


func get_interaction_name() -> String:
	return "Placa: À venda"


func interact(actor: Node) -> void:
	var p := _prop()
	if p == null or p.get("owned"):
		return
	var price: int = p.get("price")
	var inv: Inventory = actor.get("inventory")
	var have := inv.count_of(&"coin") if inv else 0
	var desc := String(p.call("describe")) if p.has_method("describe") else ""
	ChoicePanel.show_choices("%s — %d moedas\n%s\nVocê tem %d moedas" % [p.call("title"), price, desc, have], [
		{"text": "Comprar por %d moedas" % price, "cb": Callable(p, "buy").bind(actor), "disabled": have < price,
			"hint": "" if have >= price else "faltam %d" % (price - have)},
		{"text": "Agora não"},
	], true)
