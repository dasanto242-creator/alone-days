class_name Property
extends Node3D
## Casa que o jogador pode comprar (v0.7). Montada por tools/property_gen.gd.
## Antes de comprar: porta trancada, cama não é sua, placa "À venda" na frente.
## Depois: porta abre, cama é sua (dormir escolhendo as horas), baú/armeiro/despensa guardam
## (cada um com o seu inventário, salvo), o livro da casa na mesa melhora (níveis 1-3) e decora.
## Nível 2: cama melhor, vidraças, lampião, mais espaço. Nível 3: cama de dossel, cocheira com
## cocho para o cavalo (amarra e alimenta) e ainda mais espaço.

@export var kind := "cottage"
@export var prop_name := "Casebre"
@export var town := ""
@export var price := 150

var owned := false
var level := 1
## id do enfeite -> bool (true = colocado; false = comprado mas guardado)
var decor := {}

const DECOR := {
	"rug": ["Tapete grande", 20], "flowers": ["Vaso de flores", 6], "candles": ["Castiçal", 10],
	"pelt": ["Pele no chão", 18], "antlers": ["Galhada na parede", 25], "banner": ["Estandarte", 30],
	"shield": ["Escudo de parede", 35], "bookshelf": ["Estante de livros", 40],
}
## espaço (kg) de cada móvel por nível
const ROOM := {"chest": [40.0, 70.0, 110.0], "rack": [50.0, 80.0, 120.0], "pantry": [25.0, 45.0, 70.0]}


func _ready() -> void:
	add_to_group("saveable")
	add_to_group("properties")
	apply()


func upgrade_cost() -> int:
	if level >= 3:
		return 0
	return int(round(price * (0.35 if level == 1 else 0.7) / 5.0)) * 5


func title() -> String:
	return "%s (%s)" % [prop_name, town] if town != "" else prop_name


func describe() -> String:
	return {"cottage": "um cômodo, cama, lareira, baú, armeiro e despensa",
		"house": "sala e quarto, mesa para dois, baú, armeiro e despensa",
		"manor": "dois andares com escada, quarto em cima, mesa para quatro"}.get(kind, "")


func storages() -> Array:
	var out: Array = []
	for c in get_children():
		if c is PropertyStorage:
			out.append(c)
	return out


func bed() -> Bed:
	return get_node_or_null("Bed") as Bed


func buy(p: Node) -> bool:
	if owned:
		return false
	var inv: Inventory = p.get("inventory")
	if inv == null or inv.count_of(&"coin") < price:
		Events.notify.emit("Faltam moedas: %d de %d" % [inv.count_of(&"coin") if inv else 0, price])
		return false
	inv.consume(&"coin", price)
	owned = true
	Sfx.play_2d(&"coin", -4.0)
	Events.notify.emit("Comprou: %s. A casa é sua!" % title())
	apply()
	SaveGame.request()
	return true


func upgrade(p: Node) -> bool:
	var cost := upgrade_cost()
	if not owned or cost <= 0:
		return false
	var inv: Inventory = p.get("inventory")
	if inv == null or inv.count_of(&"coin") < cost:
		Events.notify.emit("Faltam moedas para a reforma (%d)" % cost)
		return false
	inv.consume(&"coin", cost)
	level += 1
	Sfx.play_3d(&"wood_knock", global_position + Vector3.UP)
	Events.notify.emit("Reforma pronta: %s nível %d" % [prop_name, level])
	apply()
	SaveGame.request()
	return true


func buy_decor(p: Node, id: String) -> bool:
	if not owned or not DECOR.has(id) or decor.has(id):
		return false
	var cost: int = DECOR[id][1]
	var inv: Inventory = p.get("inventory")
	if inv == null or inv.count_of(&"coin") < cost:
		Events.notify.emit("Faltam moedas (%d)" % cost)
		return false
	inv.consume(&"coin", cost)
	decor[id] = true
	Events.notify.emit("Colocado: " + String(DECOR[id][0]))
	apply()
	SaveGame.request()
	return true


func toggle_decor(id: String) -> void:
	if decor.has(id):
		decor[id] = not bool(decor[id])
		apply()
		SaveGame.request()


## Liga/desliga o que depende do estado (placa, níveis, enfeites, cama, espaço dos móveis).
func apply() -> void:
	var sign := get_node_or_null("Sign") as CollisionObject3D
	if sign:
		sign.visible = not owned
		sign.collision_layer = 0 if owned else (1 | 4)
	var hl := get_node_or_null("HomeLabel") as Node3D
	if hl:
		hl.visible = owned
	for i in [2, 3]:
		var n := get_node_or_null("Lvl%d" % i) as Node3D
		if n:
			n.visible = owned and level >= i
			for c in n.get_children():
				if c is CollisionObject3D:
					(c as CollisionObject3D).collision_layer = (1 | 4) if n.visible else 0
	var dec := get_node_or_null("Decor")
	if dec:
		for c in dec.get_children():
			(c as Node3D).visible = owned and bool(decor.get(String(c.name), false))
	var b := bed()
	var tier := clampi(level - 1, 0, 2) if owned else 0
	if b:
		b.tier = tier
	for i in 3:
		var bv := get_node_or_null("BedV%d" % i) as Node3D
		if bv:
			bv.visible = i == tier
	for s: PropertyStorage in storages():
		s.inventory.base_capacity = ROOM[s.kind][clampi(level - 1, 0, 2)]
	if owned:
		add_to_group("map_labels")
		set_meta("map_kind", "home")
		set_meta("label", "Sua casa")
	elif is_in_group("map_labels"):
		remove_from_group("map_labels")


func save_state() -> Dictionary:
	if not owned:
		return {}
	var st := {}
	for s: PropertyStorage in storages():
		st[String(s.name)] = s.inventory.to_dict()
	return {"owned": owned, "level": level, "decor": decor.duplicate(), "store": st}


func load_state(d: Dictionary) -> void:
	owned = bool(d.get("owned", false))
	level = int(d.get("level", 1))
	decor = (d.get("decor", {}) as Dictionary).duplicate()
	var st: Dictionary = d.get("store", {})
	for s: PropertyStorage in storages():
		if st.has(String(s.name)):
			s.inventory.load_dict(st[String(s.name)])
	apply()
