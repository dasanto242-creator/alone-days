class_name Crafting
extends RefCounted
## Fabricação com o que a caça e as ruínas dão.
##   camp  — no acampamento (sentado no fogo): curtir couro, flechas, laços, carne seca.
##   tailor — alfaiate e couros (loja de roupas): capas de pele, gibão forrado, mantos lendários.
##   smith — ferreiro e armeiro: armadura reforçada, escudo Presa-de-Ferro, arco de chifre,
##           pontas perfurantes.
## Cada receita: o que pede, o que dá, quanto tempo leva (o personagem trabalha nesse tempo) e,
## nos artesãos, quanto custa o serviço.

const RECIPES := [
	# ---- acampamento
	{"station": "camp", "id": &"leather", "qty": 1, "needs": {&"deer_hide": 1}, "time": 5.0, "name": "Curtir pele de cervo na fumaça"},
	{"station": "camp", "id": &"leather", "qty": 2, "needs": {&"boar_hide": 1}, "time": 6.0, "name": "Curtir couro de javali"},
	{"station": "camp", "id": &"arrow", "qty": 8, "needs": {&"firewood": 1, &"bones": 1}, "time": 5.0, "name": "Talhar flechas"},
	{"station": "camp", "id": &"arrow_broad", "qty": 6, "needs": {&"firewood": 1, &"bones": 2}, "time": 6.0, "name": "Flechas de caça (ponta de osso larga)"},
	{"station": "camp", "id": &"snare", "qty": 2, "needs": {&"leather": 1, &"firewood": 1}, "time": 4.0, "name": "Trançar laços"},
	{"station": "camp", "id": &"bandage", "qty": 2, "needs": {&"leather": 1, &"herbs": 1}, "time": 3.0, "name": "Compressas de ervas"},
	# ---- alfaiate e couros
	{"station": "tailor", "id": &"leather", "qty": 3, "needs": {&"deer_hide": 2}, "fee": 4, "time": 2.0, "name": "Curtir peles"},
	{"station": "tailor", "id": &"fur_cloak", "qty": 1, "needs": {&"wolf_pelt": 3, &"leather": 1}, "fee": 15, "time": 3.0, "name": "Capa de pele de lobo"},
	{"station": "tailor", "id": &"jacket_fur", "qty": 1, "needs": {&"jacket": 1, &"wolf_pelt": 2}, "fee": 10, "time": 3.0, "name": "Forrar o gibão de pele"},
	{"station": "tailor", "id": &"stag_mantle", "qty": 1, "needs": {&"white_stag_pelt": 1, &"leather": 1}, "fee": 40, "time": 4.0, "name": "Manto do Cervo Branco"},
	{"station": "tailor", "id": &"elder_cloak", "qty": 1, "needs": {&"elder_pelt": 1, &"leather": 2}, "fee": 40, "time": 4.0, "name": "Capa do Lobo Ancião"},
	# ---- ferreiro e armeiro
	{"station": "smith", "id": &"leather_armor_plus", "qty": 1, "needs": {&"leather_armor": 1, &"leather": 2, &"bones": 4}, "fee": 25, "time": 3.0, "name": "Reforçar a armadura de couro"},
	{"station": "smith", "id": &"iron_tusk_shield", "qty": 1, "needs": {&"shield": 1, &"iron_tusk": 1, &"boar_hide": 1}, "fee": 60, "time": 4.0, "name": "Escudo Presa-de-Ferro"},
	{"station": "smith", "id": &"horn_bow", "qty": 1, "needs": {&"bow": 1, &"antlers": 2, &"leather": 1}, "fee": 30, "time": 3.0, "name": "Arco de chifre"},
	{"station": "smith", "id": &"arrow_bodkin", "qty": 10, "needs": {&"arrow": 10}, "fee": 15, "time": 2.0, "name": "Pontas perfurantes (10 flechas)"},
	{"station": "smith", "id": &"iron_shield", "qty": 1, "needs": {&"shield": 1, &"tusks": 2}, "fee": 45, "time": 3.0, "name": "Forrar escudo com ferro e presas"},
]


static func for_station(station: String) -> Array:
	return RECIPES.filter(func(r: Dictionary) -> bool: return r.station == station)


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
