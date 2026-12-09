class_name FarmLedger
extends StaticBody3D
## "Livro da fazenda" no portão: obras, trabalhadores, cofre dos salários, sementes, venda da
## produção e o que aconteceu nos últimos dias.

const SEED_PACK := 5   # sacos por compra


func _plot() -> LandPlot:
	return get_parent() as LandPlot


func get_interaction_prompt() -> String:
	var p := _plot()
	return "Livro da fazenda" if p and p.owned else "Livro (terreno à venda)"


func get_interaction_name() -> String:
	return "Livro da fazenda"


func interact(actor: Node) -> void:
	var p := _plot()
	if p == null or not p.owned:
		Events.notify.emit("Não é seu: o terreno está à venda (placa no portão)")
		return
	if actor is PlayerController:
		(actor as PlayerController).animator().play_use(&"examine_object")
	open_menu(p, actor)


static func _coins(actor: Node) -> int:
	var inv: Inventory = actor.get("inventory")
	return inv.count_of(&"coin") if inv else 0


static func status(p: LandPlot) -> String:
	var planted := 0
	var ripe := 0
	for b: FieldBed in p.beds():
		if b.crop != "":
			planted += 1
			if b.growth >= 1.0:
				ripe += 1
	var t := "%s · cofre %d moedas (salários %d/dia)\nTrabalhadores %d/%d · canteiros %d/%d plantados, %d prontos" % [
		p.title(), p.cash, p.daily_wages(), p.workers.size(), p.max_staff(), planted, p.beds().size(), ripe]
	var nests: Array = []
	for k: String in p.nest:
		if int(p.nest[k]) > 0:
			nests.append("%d %s" % [p.nest[k], {"egg": "ovos", "milk": "jarras de leite", "soda_can": "maçãs"}[k]])
	if not nests.is_empty():
		t += "\nPara recolher: " + ", ".join(nests)
	return t


static func open_menu(p: LandPlot, actor: Node) -> void:
	var opts: Array = [
		{"text": "Construir…", "cb": _build_menu.bind(p, actor)},
		{"text": "Trabalhadores…", "hint": "%d de %d" % [p.workers.size(), p.max_staff()], "cb": _staff_menu.bind(p, actor)},
		{"text": "Cofre…", "hint": "%d moedas" % p.cash, "cb": _cash_menu.bind(p, actor)},
		{"text": "Comprar sementes…", "cb": _seed_menu.bind(p, actor)},
		{"text": "Lavradores plantam: %s" % String(LandPlot.CROPS[p.auto_crop][3]), "hint": "trocar", "cb": _cycle_crop.bind(p, actor)},
	]
	if p.barn():
		opts.append({"text": "Vender a produção do celeiro", "hint": "o valor vai para o cofre", "cb": _sell.bind(p, actor)})
	opts.append({"text": "O que aconteceu", "cb": _log.bind(p, actor)})
	opts.append({"text": "Fechar"})
	ChoicePanel.show_choices(status(p), opts, true)


static func _build_menu(p: LandPlot, actor: Node) -> void:
	var have := _coins(actor)
	var opts: Array = []
	for id: String in p.info().builds:
		var b: Array = LandPlot.BUILDS[id]
		if p.has(id):
			opts.append({"text": "%s (pronto)" % b[0], "disabled": true, "hint": b[2]})
		else:
			opts.append({"text": "Construir %s (%d)" % [b[0], b[1]], "hint": b[2], "disabled": have < int(b[1]),
				"cb": _do_build.bind(p, actor, id)})
	opts.append({"text": "Voltar", "cb": open_menu.bind(p, actor)})
	ChoicePanel.show_choices("Obras · moedas: %d" % have, opts, true)


static func _do_build(p: LandPlot, actor: Node, id: String) -> void:
	p.build(actor, id)
	_build_menu(p, actor)


static func _staff_menu(p: LandPlot, actor: Node) -> void:
	var opts: Array = []
	var free := p.workers.size() < p.max_staff()
	for role: String in LandPlot.ROLES:
		var r: Array = LandPlot.ROLES[role]
		var need := ""
		if role == "herder" and not (p.has("coop") or p.has("corral") or p.has("orchard")):
			need = "precisa de galinheiro, curral ou pomar"
		opts.append({"text": "Contratar %s (%d/dia)" % [String(r[0]).to_lower(), r[1]], "hint": need if need != "" else String(r[2]),
			"disabled": not free or need != "", "cb": _do_hire.bind(p, actor, role)})
	for i in p.workers.size():
		var w: Dictionary = p.workers[i]
		var st := "sem receber %d dia(s)" % w.unpaid if int(w.unpaid) > 0 else "trabalhando"
		opts.append({"text": "Dispensar %s (%s)" % [w.name, String(LandPlot.ROLES[w.role][0]).to_lower()], "hint": st,
			"cb": _do_fire.bind(p, actor, i)})
	opts.append({"text": "Voltar", "cb": open_menu.bind(p, actor)})
	var hint := "" if p.has("lodge") or not "lodge" in p.info().builds else "\nA casa dos trabalhadores dobra as vagas."
	ChoicePanel.show_choices("Trabalhadores %d/%d · salários %d moedas por dia, pagos do cofre às 6 h%s" % [
		p.workers.size(), p.max_staff(), p.daily_wages(), hint], opts, true)


static func _do_hire(p: LandPlot, actor: Node, role: String) -> void:
	p.hire(role)
	_staff_menu(p, actor)


static func _do_fire(p: LandPlot, actor: Node, i: int) -> void:
	p.fire(i)
	_staff_menu(p, actor)


static func _cash_menu(p: LandPlot, actor: Node) -> void:
	var have := _coins(actor)
	var opts: Array = []
	for n: int in [100, 500, 2000]:
		opts.append({"text": "Depositar %d" % n, "disabled": have < n, "cb": _do_dep.bind(p, actor, n)})
	opts.append({"text": "Sacar tudo (%d)" % p.cash, "disabled": p.cash <= 0, "cb": _do_wd.bind(p, actor)})
	opts.append({"text": "Voltar", "cb": open_menu.bind(p, actor)})
	var days := "" if p.daily_wages() <= 0 else " · dá para %d dia(s) de salário" % (p.cash / p.daily_wages())
	ChoicePanel.show_choices("Cofre da fazenda: %d moedas%s\nVocê tem %d" % [p.cash, days, have], opts, true)


static func _do_dep(p: LandPlot, actor: Node, n: int) -> void:
	p.deposit(actor, n)
	_cash_menu(p, actor)


static func _do_wd(p: LandPlot, actor: Node) -> void:
	p.withdraw(actor)
	_cash_menu(p, actor)


static func seed_price(seed: String) -> int:
	var d := Items.get_item(StringName(seed))
	return (d.price if d else 4) * SEED_PACK


static func _seed_menu(p: LandPlot, actor: Node) -> void:
	var have := _coins(actor)
	var where := "no celeiro" if p.barn() else "na mochila"
	var opts: Array = []
	for s: String in LandPlot.CROPS:
		var c: Array = LandPlot.CROPS[s]
		var cost := seed_price(s)
		opts.append({"text": "%d sacos de %s (%d)" % [SEED_PACK, String(c[3]).to_lower(), cost], "disabled": have < cost,
			"hint": "dá %d %s por canteiro, %d h" % [c[1], Items.get_item(StringName(c[0])).display_name.to_lower(), int(c[2])],
			"cb": _do_seed.bind(p, actor, s)})
	opts.append({"text": "Voltar", "cb": open_menu.bind(p, actor)})
	ChoicePanel.show_choices("Sementes (vão %s) · moedas: %d" % [where, have], opts, true)


static func _do_seed(p: LandPlot, actor: Node, s: String) -> void:
	var inv: Inventory = actor.get("inventory")
	var cost := seed_price(s)
	if inv and inv.count_of(&"coin") >= cost:
		var dst: Inventory = p.barn().inventory if p.barn() else inv
		var got := dst.add_item(StringName(s), SEED_PACK)
		if got > 0:
			inv.consume(&"coin", roundi(cost * got / float(SEED_PACK)))
			Events.notify.emit("%d sacos de sementes %s" % [got, "no celeiro" if p.barn() else "na mochila"])
	_seed_menu(p, actor)


static func _cycle_crop(p: LandPlot, actor: Node) -> void:
	var keys: Array = LandPlot.CROPS.keys()
	p.auto_crop = keys[(keys.find(p.auto_crop) + 1) % keys.size()]
	open_menu(p, actor)


static func _sell(p: LandPlot, actor: Node) -> void:
	var v := p.sell_produce()
	Events.notify.emit("Produção vendida: %d moedas no cofre" % v if v > 0 else "Nada da fazenda no celeiro para vender")
	open_menu(p, actor)


static func _log(p: LandPlot, actor: Node) -> void:
	var t := "\n".join(p.log_lines) if not p.log_lines.is_empty() else "Nada ainda."
	ChoicePanel.show_choices(t, [{"text": "Voltar", "cb": open_menu.bind(p, actor)}], true)
