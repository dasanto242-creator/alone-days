class_name Crafting
extends RefCounted
## Pequenos preparos de pescador.
##   camp  — no acampamento (sentado no fogo): isca de filé, massa de pesca, bolinhas de pão.
##   tackle — na loja de pesca: o vendedor monta terminais (empate de aço, chumbadas).
## Cada receita: o que pede, o que dá, quanto tempo leva (o personagem trabalha nesse tempo) e,
## nos serviços de loja, quanto custa.

const RECIPES := [
	# ---- acampamento
	{"station": "camp", "id": &"cutbait", "qty": 6, "needs": {&"fish_fillet": 1}, "time": 3.0, "name": "Cortar isca de filé"},
	{"station": "camp", "id": &"dough", "qty": 10, "needs": {&"bread": 2, &"water_bottle": 1}, "time": 4.0, "name": "Fazer massa de pesca"},
	{"station": "camp", "id": &"bread", "qty": 0, "needs": {}, "time": 0.0, "name": "", "hidden": true},
	# ---- loja de pesca
	{"station": "tackle", "id": &"leader_steel", "qty": 5, "needs": {&"line_mono35": 1}, "fee": 15, "time": 2.0, "name": "Montar empates de aço (5)"},
	{"station": "tackle", "id": &"sinker", "qty": 10, "needs": {}, "fee": 12, "time": 1.0, "name": "Chumbadas (10)"},
]


static func for_station(station: String) -> Array:
	return RECIPES.filter(func(r: Dictionary) -> bool: return r.station == station and not r.get("hidden", false))


static func can_make(inv: Inventory, r: Dictionary) -> bool:
	for id in r.needs:
		if inv.count_of(id) < int(r.needs[id]):
			return false
	return inv.count_of(&"coin") >= int(r.get("fee", 0))


static func needs_text(r: Dictionary) -> String:
	var parts: Array = []
	for id in r.needs:
		var d := Items.get_item(id)
		parts.append("%d %s" % [int(r.needs[id]), d.display_name.to_lower() if d else String(id)])
	if int(r.get("fee", 0)) > 0:
		parts.append("%d moedas" % int(r.fee))
	return ", ".join(parts)


## Faz a receita: consome, o personagem trabalha (pose) e o item sai no fim.
static func make(player: PlayerController, r: Dictionary, done := Callable()) -> bool:
	var inv := player.inventory
	if not can_make(inv, r):
		return false
	for id in r.needs:
		inv.consume(id, int(r.needs[id]))
	if int(r.get("fee", 0)) > 0:
		inv.consume(&"coin", int(r.fee))
	var t: float = r.time
	if r.station == "camp":
		player.animator().set_pose(&"kneel_work")
	else:
		player.animator().play_use(&"examine_object")
	var was_busy := player.is_busy()
	player.set("_busy", maxf(float(player.get("_busy")), t))
	player.get_tree().create_timer(t, false).timeout.connect(func() -> void:
		if not is_instance_valid(player):
			return
		if r.station == "camp":
			player.animator().set_pose(&"sit_ground" if was_busy else &"")
		var n := inv.add_item(r.id, int(r.qty), 100.0)
		if n < int(r.qty):
			ItemPickup.spawn(player.get_parent(), r.id, int(r.qty) - n, 100.0, player.global_position + Vector3.UP)
		var d := Items.get_item(r.id)
		Events.notify.emit("Feito: %d %s" % [int(r.qty), d.display_name.to_lower() if d else ""])
		Reputation.deed("oficios")
		if done.is_valid():
			done.call())
	return true


static func show_menu(player: PlayerController, station: String, back := Callable()) -> void:
	var opts: Array = []
	for r: Dictionary in for_station(station):
		var d := Items.get_item(r.id)
		opts.append({"text": "%s → %d %s" % [r.name, int(r.qty), d.display_name.to_lower() if d else ""],
			"hint": needs_text(r), "disabled": not can_make(player.inventory, r),
			"cb": func() -> void: make(player, r, back)})
	opts.append({"text": "Voltar", "cb": back})
	var title: String = {"camp": "Fabricar no acampamento", "tailor": "Encomendar ao alfaiate", "smith": "Encomendar ao ferreiro"}[station]
	ChoicePanel.show_choices(title, opts, station != "camp")
