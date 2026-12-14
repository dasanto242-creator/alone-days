class_name Shop
extends StaticBody3D
## Loja/banca (mercearia, loja de pesca, peixaria, roupas e camping, boteco): o vendedor fica
## atrás do balcão. "Comprar" abre a tela da loja; na peixaria, "Vender peixes" vende o cooler.
## stock: [id do item, quantidade por compra] (flechas saem em feixes de 10).

const KINDS := {
	"food": "Mercearia",
	"tackle": "Loja de pesca",
	"fish": "Peixaria e gelo",
	"clothes": "Roupas e camping",
	"tavern": "Boteco",
	"general": "Vendedor ambulante",
}
const STOCKS := {
	"food": [["bread", 1], ["can_beans", 1], ["cereal_bar", 1], ["soda_can", 1], ["cheese", 1], ["meat_pie", 1],
		["water_bottle", 1], ["coffee", 1], ["bandage", 1], ["repellent", 1], ["egg", 2], ["milk", 1], ["seed_wheat", 2],
		["seed_carrot", 2], ["seed_oats", 2], ["ice_bag", 1]],
	"tackle": [["rod_bamboo", 1], ["rod_tele", 1], ["rod_carbon", 1], ["rod_fiber_bc", 1], ["rod_heavy", 1], ["rod_surf", 1],
		["reel_1000", 1], ["reel_3000", 1], ["reel_6000", 1], ["reel_bc", 1], ["reel_bc_heavy", 1],
		["line_mono25", 1], ["line_mono35", 1], ["line_multi30", 1], ["line_multi65", 1],
		["hook_s", 10], ["hook_m", 10], ["hook_l", 10], ["hook_circle", 6], ["leader_steel", 5], ["float_cork", 3],
		["float_quill", 3], ["sinker", 5], ["worm", 20], ["bigworm", 10], ["dough", 20], ["corn", 20], ["fruit", 10],
		["livebait", 6], ["shrimp", 10], ["cutbait", 10], ["lure_top", 1], ["lure_crank", 1], ["lure_jig", 1],
		["lure_spinner", 1], ["net", 1], ["pliers", 1], ["scale", 1], ["tackle_box", 1]],
	"fish": [["ice_bag", 1], ["livebait", 6], ["shrimp", 10], ["cutbait", 10], ["worm", 20]],
	"clothes": [["hat", 1], ["vest", 1], ["jacket", 1], ["cloak", 1], ["boots", 1], ["waders", 1], ["backpack", 1],
		["camp_kit", 1], ["axe", 1], ["firewood", 3]],
	"tavern": [["bread", 1], ["stew", 1], ["ale", 1], ["soda_can", 1], ["meat_pie", 1], ["can_beans", 1], ["coffee", 1],
		["water_bottle", 1], ["roast_fish", 1]],
	"general": [["worm", 20], ["dough", 20], ["bandage", 1], ["cereal_bar", 1], ["water_bottle", 1], ["ice_bag", 1],
		["firewood", 3], ["repellent", 1], ["hook_m", 10], ["float_cork", 3]],
}
## Itens caros só nas lojas da cidade.
const CITY_ONLY := [&"rod_heavy", &"reel_bc_heavy", &"line_multi65", &"waders"]

@export var kind := "food"
@export var town := ""
@export var is_city := false


func _ready() -> void:
	collision_layer = 1 | 4   # balcão sólido + interativo
	add_to_group("shops")


func shop_title() -> String:
	return "%s — %s" % [KINDS.get(kind, "Loja"), town] if town != "" else KINDS.get(kind, "Loja")


func stock() -> Array:
	var out := []
	for e in STOCKS.get(kind, []):
		if not is_city and StringName(e[0]) in CITY_ONLY:
			continue
		out.append([StringName(e[0]), int(e[1])])
	return out


## Preço de compra (cidade cobra 15% a mais) e de venda (40% do preço base).
func buy_price(id: StringName, qty := 1) -> int:
	var d := Items.get_item(id)
	if d == null:
		return 0
	return maxi(1, roundi(d.price * qty * (1.15 if is_city else 1.0) * Reputation.price_factor(town)))


static func sell_price(id: StringName, durability := 100.0) -> int:
	var d := Items.get_item(id)
	if d == null or id == &"coin":
		return 0
	var cond := clampf(durability / 100.0, 0.3, 1.0) if d.max_durability > 0.0 else 1.0
	return maxi(1 if d.price >= 2 else 0, floori(d.price * 0.4 * cond))


## Compra: tira as moedas e põe o item na mochila. Retorna uma mensagem de erro ("" = deu certo).
func buy(player: Node, id: StringName, qty := 1) -> String:
	var inv: Inventory = player.inventory
	if not Reputation.will_trade(town):
		return "O vendedor se recusa a te vender"
	var cost := buy_price(id, qty)
	if inv.count_of(&"coin") < cost:
		return "Dinheiro insuficiente"
	if inv.room_for(id) < qty:
		return "Não cabe na mochila"
	inv.consume(&"coin", cost)
	inv.add_item(id, qty, 100.0)
	return ""


## Quanto ESTA loja paga por um item da mochila (peixe se vende na peixaria, direto do cooler).
func sell_value(id: StringName, durability := 100.0) -> int:
	return sell_price(id, durability)


## Venda de uma unidade da pilha `index` da mochila.
func sell(player: Node, index: int) -> int:
	var inv: Inventory = player.inventory
	if index < 0 or index >= inv.stacks.size():
		return 0
	var s := inv.stacks[index]
	if s.item_id == &"coin":
		return 0
	var value := sell_value(s.item_id, s.durability)
	if value <= 0:
		return 0
	inv.take_from(index, 1)
	inv.add_item(&"coin", value)
	return value


func get_interaction_prompt() -> String:
	return "Comprar"


func get_interaction_name() -> String:
	return shop_title()


## Banca fechada pelo vendedor (lona por cima da mercadoria) / aberta de novo de manhã.
var closed_by_keeper := false


func set_closed(on: bool) -> void:
	closed_by_keeper = on
	var cover := get_node_or_null("Cover") as Node3D
	if cover:
		cover.visible = true
		var tw := create_tween().set_trans(Tween.TRANS_SINE)
		if on:
			cover.scale = Vector3(1, 0.05, 1)
			tw.tween_property(cover, "scale", Vector3.ONE, 0.8)
		else:
			tw.tween_property(cover, "scale", Vector3(1, 0.05, 1), 0.8)
			tw.tween_callback(func() -> void: cover.visible = false)


func is_open() -> bool:
	if closed_by_keeper:
		return false
	if kind in ["tavern", "general"] or WorldTime.instance == null:
		return true
	var h := WorldTime.instance.hour
	return h >= 6.0 and h < 21.0


func get_alt_prompt() -> String:
	return "Vender peixes" if kind == "fish" else ""


## Peixaria: compra os peixes do cooler que estiver perto (no chão, nas mãos ou na caçamba da
## caminhonete estacionada a até 15 m). Preço = espécie × peso × frescor (estragado ou abaixo da
## medida não compra). Na costa o peixe do mar vale mais; na cidade tudo vale um pouco mais.
func interact_alt(actor: Node) -> void:
	if kind != "fish":
		return
	if not is_open():
		Events.notify.emit("A peixaria está fechada (abre às 6h)")
		return
	var c := nearest_cooler(15.0)
	if c == null:
		Events.notify.emit("Traga o cooler (ou a caminhonete com ele na caçamba) para perto da peixaria")
		return
	var offer := appraise(c)
	if offer.lines.is_empty():
		Events.notify.emit("O cooler está vazio")
		return
	var opts: Array = []
	var txt := ""
	for l in offer.lines:
		txt += "%s\n" % l
	opts.append({"text": "Vender (R$ %d)" % int(offer.total), "cb": func() -> void: sell_cooler(actor, c), "disabled": int(offer.total) <= 0})
	opts.append({"text": "Agora não", "cb": func() -> void: ChoicePanel.close()})
	ChoicePanel.show_choices("Peixaria de %s\n%s" % [town, txt.strip_edges()], opts, true)


func nearest_cooler(radius: float) -> Cooler:
	var best: Cooler = null
	var bd := radius
	for n in get_tree().get_nodes_in_group("coolers"):
		var c := n as Cooler
		var d := c.global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = c
	return best


## Multiplicador da praça: na costa, peixe de mar/foz vale +25%; na cidade, tudo +10%.
func price_mult(id: StringName) -> float:
	var d := FishSpecies.get_data(id)
	var w: Dictionary = d.get("water", {})
	var m := 1.1 if is_city else 1.0
	if town == "Porto Sal" and (w.has("sea") or w.has("estuary")):
		m *= 1.25
	if town == "Serra Fria" and id == &"truta":
		m *= 1.2
	return m


## {lines: [texto], total, take: [índices vendáveis]}
func appraise(c: Cooler) -> Dictionary:
	var lines: Array = []
	var total := 0
	var take: Array = []
	for i in c.fish.size():
		var f: Dictionary = c.fish[i]
		var id := StringName(f.id)
		var nm := FishSpecies.display_name(id)
		var fr := float(f.get("fresh", 1.0))
		var ml := FishSpecies.min_length(id)
		if ml > 0.0 and float(f.get("cm", 0.0)) < ml:
			lines.append("%s %.1f kg — abaixo da medida (%d cm): não compro" % [nm, float(f.kg), int(ml)])
			continue
		if fr < 0.25:
			lines.append("%s %.1f kg — estragado: não compro" % [nm, float(f.kg)])
			continue
		var v := roundi(FishSpecies.value(id, float(f.kg), fr) * price_mult(id))
		lines.append("%s %.1f kg (%s) — R$ %d" % [nm, float(f.kg), Cooler.fresh_label(fr), v])
		total += v
		take.append(i)
	return {"lines": lines, "total": total, "take": take}


func sell_cooler(actor: Node, c: Cooler) -> int:
	ChoicePanel.close()
	var offer := appraise(c)
	var take: Array = offer.take
	take.reverse()
	for i in take:
		var f := c.take_fish(int(i))
		CatchLog.kept(f)
	var inv: Inventory = actor.get("inventory")
	if inv and int(offer.total) > 0:
		inv.add_item(&"coin", int(offer.total))
		CatchLog.sold(int(offer.total))
		Reputation.add_honor(town, minf(float(offer.total) / 60.0, 4.0), 0.0)
		Sfx.play_3d(&"coin", global_position + Vector3.UP, 0.0)
		Events.notify.emit("Vendeu %d peixe(s) por R$ %d" % [take.size(), int(offer.total)])
	Quests.on_fish_sold(town, take.size(), int(offer.total))
	return int(offer.total)


## O vendedor desta banca (testemunha principal do furto).
func _keeper() -> Node:
	for v in get_tree().get_nodes_in_group("villagers"):
		if (v.get_meta("shop") if v.has_meta("shop") else null) == self:
			return v
	return null


func interact(_actor: Node) -> void:
	if not is_open():
		Events.notify.emit("A loja está fechada (abre às 6h). O boteco fica aberto.")
		return
	Events.shop_requested.emit(self)
