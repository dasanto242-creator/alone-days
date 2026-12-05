class_name LootChest
extends StaticBody3D
## Baú com saque sorteado (sempre o mesmo para o mesmo baú: semente fixa). O conteúdo é
## gerado na primeira vez que abre; o que sobrar fica guardado nele.
## tier: 0 comum (comida, ataduras, flechas), 1 raro (moedas, armas simples, couro),
## 2 épico (cavernas e ruínas: aço, cota de malha, arco de guerra, muitas moedas).

const TABLES := [
	[["can_beans", 1, 3, 10], ["cereal_bar", 1, 3, 10], ["soda_can", 1, 3, 8], ["bandage", 1, 2, 8],
		["water_bottle", 1, 1, 6], ["arrow", 4, 10, 6], ["coin", 2, 9, 9], ["firewood", 1, 3, 4], ["cheese", 1, 1, 4]],
	[["coin", 8, 30, 12], ["arrow", 8, 16, 8], ["bandage", 1, 3, 6], ["meat_pie", 1, 2, 5], ["sword", 1, 1, 3],
		["axe", 1, 1, 3], ["shield", 1, 1, 3], ["bow", 1, 1, 3], ["leather_armor", 1, 1, 3], ["backpack", 1, 1, 2],
		["jacket", 1, 1, 3]],
	[["coin", 30, 90, 12], ["steel_sword", 1, 1, 4], ["chainmail", 1, 1, 3], ["war_bow", 1, 1, 4],
		["iron_shield", 1, 1, 4], ["leather_armor", 1, 1, 4], ["arrow", 15, 30, 6], ["meat_pie", 1, 3, 5]],
]

@export var tier := 0
@export var loot_seed := 1
@export var chest_name := "Baú"
## Itens garantidos (relíquias, peças únicas das masmorras): "id" -> quantidade.
@export var guaranteed := {}
## Trancado: precisa desta chave (consumida) ou de uma gazua.
@export var key_item := ""

var inventory := Inventory.new()
var _filled := false
var _lid: Node3D


func _ready() -> void:
	collision_layer = 1 | 4
	add_to_group("loot_chests")
	inventory.base_capacity = 60.0
	_lid = get_node_or_null("Lid") as Node3D


func fill() -> void:
	if _filled:
		return
	_filled = true
	var rng := RandomNumberGenerator.new()
	rng.seed = loot_seed
	var rolls: int = [rng.randi_range(2, 3), rng.randi_range(2, 4), rng.randi_range(3, 4)][clampi(tier, 0, 2)]
	var table: Array = TABLES[clampi(tier, 0, 2)]
	var total := 0
	for e in table:
		total += int(e[3])
	for r in rolls:
		var pick := rng.randi_range(1, total)
		for e in table:
			pick -= int(e[3])
			if pick <= 0:
				inventory.add_item(StringName(e[0]), rng.randi_range(e[1], e[2]), 100.0)
				break
	for id in guaranteed:
		inventory.add_item(StringName(id), int(guaranteed[id]), 100.0)
	# baús de caverna e ruína sempre têm um pouco de comida comum também
	if tier >= 1:
		var common: Array = TABLES[0][rng.randi() % 5]
		inventory.add_item(StringName(common[0]), rng.randi_range(1, 2), 100.0)


func get_interaction_prompt() -> String:
	return "Abrir"


func get_interaction_name() -> String:
	return chest_name


func interact(actor: Node) -> void:
	var inv: Inventory = actor.get("inventory")
	if key_item != "" and inv:
		if inv.count_of(StringName(key_item)) > 0:
			inv.consume(StringName(key_item), 1)
			key_item = ""
			Events.notify.emit("A chave gira com um estalo.")
		elif inv.count_of(&"lockpick") > 0:
			inv.consume(&"lockpick", 1)
			if randf() < 0.45:
				Events.notify.emit("A gazua quebrou na fechadura.")
				return
			key_item = ""
			Events.notify.emit("Com paciência, a fechadura cede.")
		else:
			Events.notify.emit("Trancado. Precisa de uma chave (ou gazua).")
			return
	# o personagem se abaixa e abre a tampa (a tampa sobe junto com o gesto)
	if actor is PlayerController and actor.has_method("animator"):
		var len := (actor as PlayerController).animator().play_use(&"trunk_open")
		(actor as PlayerController).set("_busy", maxf(len * 0.6, 0.6))
		get_tree().create_timer(maxf(len * 0.45, 0.4), false).timeout.connect(_open_for.bind(actor))
		return
	_open_for(actor)


func _open_for(actor: Node) -> void:
	fill()
	if _lid:
		create_tween().tween_property(_lid, "rotation_degrees:x", -105.0, 0.35).set_trans(Tween.TRANS_BACK)
	Sfx.play_3d(&"bag", global_position, -2.0)
	if actor.has_method("open_container"):
		actor.open_container(inventory, chest_name)
