class_name Shop
extends StaticBody3D
## Banca de feira/loja: o vendedor fica atrás do balcão. "Comprar" abre a tela da loja.
## stock: [id do item, quantidade por compra] (flechas saem em feixes de 10).

const KINDS := {
	"food": "Mercearia",
	"clothes": "Alfaiate e couros",
	"weapons": "Ferreiro e armeiro",
	"tavern": "Taverna",
	"general": "Mercador ambulante",
	"hunter": "Casa de caça",
	"stable": "Cocheira: arreios e ração",
}
const STOCKS := {
	"food": [["bread", 1], ["can_beans", 1], ["cereal_bar", 1], ["soda_can", 1], ["cheese", 1], ["meat_pie", 1],
		["water_bottle", 1], ["bandage", 1], ["herbs", 2], ["egg", 2], ["milk", 1], ["seed_wheat", 2], ["seed_carrot", 2],
		["seed_oats", 2]],
	"clothes": [["jacket", 1], ["cloak", 1], ["leather_armor", 1], ["chainmail", 1], ["backpack", 1], ["camp_kit", 1],
		["leather", 1]],
	"weapons": [["sword", 1], ["steel_sword", 1], ["axe", 1], ["shield", 1], ["iron_shield", 1], ["bow", 1],
		["war_bow", 1], ["arrow", 10], ["arrow_broad", 10], ["arrow_bodkin", 10], ["snare", 1], ["lockpick", 3]],
	"tavern": [["bread", 1], ["stew", 1], ["mead", 1], ["ale", 1], ["meat_pie", 1], ["can_beans", 1], ["cheese", 1], ["water_bottle", 1]],
	"general": [["arrow", 10], ["bandage", 1], ["cereal_bar", 1], ["water_bottle", 1], ["leather_armor", 1], ["bow", 1],
		["mead", 1], ["firewood", 1], ["camp_kit", 1], ["snare", 1], ["arrow_broad", 10], ["herbs", 2],
		["fishing_rod", 1], ["bait", 10]],
	"hunter": [["hunting_map", 1], ["fishing_rod", 1], ["bait", 10], ["arrow_broad", 10], ["arrow_bodkin", 10],
		["snare", 1], ["camp_kit", 1], ["bow", 1], ["horn_bow", 1], ["fur_cloak", 1]],
	"stable": [["carrot", 3], ["oats", 1], ["soda_can", 2], ["horse_brush", 1], ["saddle_leather", 1], ["saddle_travel", 1],
		["blanket_red", 1], ["blanket_blue", 1], ["blanket_green", 1], ["barding_leather", 1], ["barding_iron", 1]],
}
## O que a casa de caça compra caro (85% do valor; lendários pelo valor cheio).
const HUNT_GOODS := [&"venison", &"boar_meat", &"deer_hide", &"wolf_pelt", &"boar_hide", &"antlers", &"tusks", &"fangs",
	&"bones", &"leather", &"trout", &"salmon", &"carp", &"perch", &"pike", &"seabass", &"mackerel", &"roast_venison",
	&"roast_boar", &"roast_fish"]
const LEGEND_GOODS := [&"white_stag_pelt", &"iron_tusk", &"elder_pelt", &"king_catfish"]
## Itens caros só nas lojas da cidade.
const CITY_ONLY := [&"chainmail", &"steel_sword", &"war_bow", &"iron_shield", &"barding_iron"]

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
		return "Moedas insuficientes"
	if inv.room_for(id) < qty:
		return "Não cabe na mochila"
	inv.consume(&"coin", cost)
	inv.add_item(id, qty, 100.0)
	return ""


## Quanto ESTA loja paga: a casa de caça paga bem mais pelos despojos de caça e pesca.
func sell_value(id: StringName, durability := 100.0) -> int:
	if kind == "hunter":
		var d := Items.get_item(id)
		if d and id in LEGEND_GOODS:
			return d.price
		if d and id in HUNT_GOODS:
			return maxi(1, floori(d.price * 0.85))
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
	return "Roubar" if kind != "tavern" and not stock().is_empty() and _steal_cd <= 0.0 else ""


var _steal_cd := 0.0


func _process(delta: float) -> void:
	if _steal_cd > 0.0:
		_steal_cd -= delta


## Furto: pega uma mercadoria da banca. Se alguém vê (o vendedor de frente, quem passa), é crime:
## gritos, guarda, recompensa. De noite e agachado ninguém reconhece. O roubado é confiscado se
## o jogador for preso ou pagar a multa.
func interact_alt(actor: Node) -> void:
	if _steal_cd > 0.0:
		return
	_steal_cd = 4.0
	var items := stock().filter(func(e: Array) -> bool: return e[0] != &"coin")
	if items.is_empty():
		return
	var pick: Array = items.pick_random()
	var id: StringName = pick[0]
	var qty: int = pick[1]
	var anim = actor.call("animator") if actor.has_method("animator") else null
	if anim:
		(anim as SurvivorAnimator).play_use(&"pickup", Items.get_item(id), 0.35)
	var inv: Inventory = actor.get("inventory")
	if inv == null or inv.room_for(id) < qty:
		Events.notify.emit("Não cabe na mochila")
		return
	get_tree().create_timer(0.55, false).timeout.connect(func() -> void:
		if not is_instance_valid(self):
			return
		inv.add_item(id, qty, 100.0)
		Reputation.stolen[id] = int(Reputation.stolen.get(id, 0)) + qty
		var d := Items.get_item(id)
		var r := Reputation.commit_crime("furto", (actor as Node3D).global_position, null)
		if r == "":
			Events.notify.emit("Pegou sem ninguém ver: %s" % (d.display_name if d else String(id))))


## O vendedor desta banca (testemunha principal do furto).
func _keeper() -> Node:
	for v in get_tree().get_nodes_in_group("villagers"):
		if (v.get_meta("shop") if v.has_meta("shop") else null) == self:
			return v
	return null


func interact(_actor: Node) -> void:
	if not Reputation.will_trade(town):
		Events.notify.emit("\"Não vendo nada para gente como você. Saia da minha banca.\"")
		return
	if not is_open():
		Events.notify.emit("A banca está fechada (abre às 6h). A taverna fica aberta.")
		return
	Events.shop_requested.emit(self)
