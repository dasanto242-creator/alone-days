class_name Story
extends RefCounted
## Estado da história principal (salvo com o jogo):
##   intro_done   — a abertura já passou (ou foi pulada);
##   cache_taken  — o que o pai deixou no baú do alçapão já está com o jogador;
##   dragon_tamed — o dragão foi vencido e domado (aceita sela e cavaleiro);
##   intro_pending — jogo novo esperando a abertura começar (não vai para o arquivo).

const FATHER := "Rodrigo"
const HERO := "Elias"
const NEIGHBOR := "Tomé"
const MARE := "Estrela"
const RAIDERS := "Corvos"

## Carta do pai (o item "father_letter" abre este texto).
const LETTER_TITLE := "Carta do seu pai"
const LETTER := "Elias,\n\nSe você está lendo isto, é porque eu não voltei para abrir este baú com você. Perdoe o seu velho.\n\nOs homens que talvez venham aqui usam uma pena de corvo presa no lenço. Eu os conheci antes de você nascer — andei com eles, e saí. Quem sai dos Corvos fica devendo, e eles cobram.\n\nO arco é seu. A espada também, mas use a cabeça antes dela. Tomé sabe onde fica a égua.\n\nNão procure vingança: procure a verdade. Ela pesa menos.\n\nCom amor,\nseu pai, Rodrigo."

## Itens que o pai deixou no baú: [id, quantidade]. Viram itens de verdade no inventário.
const CACHE := [["backpack", 1], ["father_bow", 1], ["sword", 1], ["arrow", 24], ["bandage", 2],
	["cheese", 2], ["water_bottle", 1], ["father_letter", 1]]

static var intro_done := false
static var intro_pending := false
static var cache_taken := false
static var dragon_tamed := false
static var crow_camp_found := false


static func reset() -> void:
	intro_done = false
	intro_pending = false
	cache_taken = false
	dragon_tamed = false
	crow_camp_found = false


static func to_dict() -> Dictionary:
	return {"intro_done": intro_done, "cache_taken": cache_taken, "dragon_tamed": dragon_tamed,
		"crow_camp_found": crow_camp_found}


static func load_dict(d: Dictionary) -> void:
	intro_done = bool(d.get("intro_done", true))
	cache_taken = bool(d.get("cache_taken", true))
	dragon_tamed = bool(d.get("dragon_tamed", false))
	crow_camp_found = bool(d.get("crow_camp_found", false))


## Entrega o que estava no baú (mochila vestida, espada na cintura, arco nas costas).
static func give_cache(p: PlayerController) -> void:
	if cache_taken or p == null:
		return
	cache_taken = true
	var inv := p.inventory
	# a mochila primeiro (vestida, aumenta o que cabe), depois o resto
	for e: Array in CACHE:
		inv.add_item(StringName(e[0]), int(e[1]))
		if e[0] in ["backpack", "sword", "father_bow"]:
			var i := inv.index_of(StringName(e[0]))
			if i >= 0:
				inv.equip(i)
	inv.changed.emit()
	p.animator().show_equipment(inv)
	var wh := p.get_node_or_null("Weapons") as WeaponHandler
	if wh:
		wh.choose_arrows(&"arrow")


## Égua da família (a do jogador).
static func mare(tree: SceneTree) -> Horse:
	for h in tree.get_nodes_in_group("horses"):
		if (h as Horse).owned:
			return h as Horse
	return null
