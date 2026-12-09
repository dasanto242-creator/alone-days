class_name PropertyLedger
extends StaticBody3D
## "Livro da casa" em cima da mesa: reformas (níveis) e enfeites.


func _prop() -> Property:
	return get_parent() as Property


func get_interaction_prompt() -> String:
	var p := _prop()
	return "Livro da casa" if p and p.owned else "Livro (casa à venda)"


func get_interaction_name() -> String:
	return "Livro da casa"


func interact(actor: Node) -> void:
	var p := _prop()
	if p == null or not p.owned:
		Events.notify.emit("Não é seu: a casa está à venda")
		return
	if actor is PlayerController:
		(actor as PlayerController).animator().play_use(&"examine_object")
	open_menu(p, actor)


static func open_menu(p: Property, actor: Node) -> void:
	var inv: Inventory = actor.get("inventory")
	var have := inv.count_of(&"coin") if inv else 0
	var opts: Array = []
	var cost := p.upgrade_cost()
	if cost > 0:
		var what := "cama melhor, vidraças, lampião, mais espaço" if p.level == 1 else "cama de dossel, cocheira com cocho para o cavalo, mais espaço"
		opts.append({"text": "Reformar para nível %d (%d moedas)" % [p.level + 1, cost], "hint": what,
			"disabled": have < cost, "cb": _do_upgrade.bind(p, actor)})
	opts.append({"text": "Decorar…", "cb": _decor_menu.bind(p, actor)})
	opts.append({"text": "Fechar"})
	var st := ""
	for s: PropertyStorage in p.storages():
		st += "\n%s: %.0f / %.0f kg" % [PropertyStorage.NAMES.get(s.kind, ""), s.inventory.total_weight(), s.inventory.capacity()]
	ChoicePanel.show_choices("%s · nível %d%s\nMoedas: %d" % [p.title(), p.level, st, have], opts, true)


static func _decor_menu(p: Property, actor: Node) -> void:
	var inv: Inventory = actor.get("inventory")
	var have := inv.count_of(&"coin") if inv else 0
	var opts: Array = []
	for id: String in Property.DECOR:
		var nm: String = Property.DECOR[id][0]
		var cost: int = Property.DECOR[id][1]
		if p.decor.has(id):
			var on := bool(p.decor[id])
			opts.append({"text": ("Guardar: " if on else "Colocar: ") + nm, "cb": _do_toggle.bind(p, actor, id)})
		else:
			opts.append({"text": "Comprar %s (%d)" % [nm, cost], "disabled": have < cost, "cb": _do_decor.bind(p, actor, id)})
	opts.append({"text": "Voltar", "cb": open_menu.bind(p, actor)})
	ChoicePanel.show_choices("Decorar · moedas: %d" % have, opts, true)


static func _do_upgrade(p: Property, actor: Node) -> void:
	p.upgrade(actor)
	open_menu(p, actor)


static func _do_toggle(p: Property, actor: Node, id: String) -> void:
	p.toggle_decor(id)
	_decor_menu(p, actor)


static func _do_decor(p: Property, actor: Node, id: String) -> void:
	p.buy_decor(actor, id)
	_decor_menu(p, actor)
