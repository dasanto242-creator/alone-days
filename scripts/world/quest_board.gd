class_name QuestBoard
extends StaticBody3D
## Quadro de avisos da vila: contratos para quem quer ganhar moedas (ver Quests).
## Tocar: aceita o contrato mostrado (o texto completo abre na tela). Segundo botão: mostra
## outro contrato. Com um contrato terminado, tocar entrega e recebe a recompensa.

@export var town := ""

var _pick := 0


func _ready() -> void:
	collision_layer = 1 | 4
	add_to_group("quest_boards")


func _offer() -> Dictionary:
	var offers: Array = Quests.offers_for(self)
	if offers.is_empty():
		return {}
	return offers[_pick % offers.size()]


## Relíquias das masmorras que esta vila quer (e o que dá em troca): moedas e fama com a facção.
const RELICS := {
	&"relic_crown": {"towns": ["Valdoria"], "coins": 450, "honor": 25.0, "who": "O lorde de Valdoria"},
	&"relic_seal": {"towns": ["Valdoria", "Vila do Moinho", "Pedra Funda", "Recanto", "Porto Sal"], "coins": 260, "honor": 15.0, "who": "Os monges"},
	&"relic_tablet": {"towns": ["Valdoria"], "coins": 320, "honor": 12.0, "who": "Os sábios da cidade"},
	&"relic_idol": {"towns": ["Oásis de Kharun"], "coins": 380, "honor": 30.0, "who": "Os anciãos das tribos"},
	&"old_book": {"towns": ["Valdoria", "Alvaneve", "Porto Sal"], "coins": 120, "honor": 4.0, "who": "Um colecionador de livros"},
}


func _relic_here(actor: Node) -> StringName:
	var inv: Inventory = actor.get("inventory") if actor else null
	if inv == null:
		return &""
	for id in RELICS:
		if inv.count_of(id) > 0 and town in RELICS[id].towns:
			if not Quests.active.is_empty() and Quests.active.get("relic", &"") == id:
				continue   # é a relíquia do contrato: entrega pelo contrato
			return id
	return &""


func get_interaction_prompt() -> String:
	var p := get_tree().get_first_node_in_group("player")
	var rel := _relic_here(p)
	if rel != &"" and (Quests.active.is_empty() or Quests.active.state != "done"):
		var d := Items.get_item(rel)
		return "Entregar relíquia: %s" % (d.display_name if d else String(rel))
	var a: Dictionary = Quests.active
	if not a.is_empty():
		if a.state == "done" and a.town == town:
			return "Receber recompensa"
		return "Ver contrato"
	var o := _offer()
	return "Aceitar: %s (%d moedas)" % [o.title, o.reward] if not o.is_empty() else "Ler avisos"


func get_interaction_name() -> String:
	return "Quadro de avisos de %s" % town


func get_alt_prompt() -> String:
	if not Quests.active.is_empty():
		return "Desistir" if Quests.active.state != "done" else ""
	return "Outro contrato"


func interact(_actor: Node) -> void:
	var rel := _relic_here(_actor)
	if rel != &"" and (Quests.active.is_empty() or Quests.active.state != "done"):
		var info: Dictionary = RELICS[rel]
		var inv: Inventory = _actor.get("inventory")
		inv.consume(rel, 1)
		inv.add_item(&"coin", int(info.coins), 100.0)
		Reputation.add_honor(town, float(info.honor), 0.5)
		Reputation.deed("reliquias", global_position)
		var d := Items.get_item(rel)
		Events.notify.emit("%s recebem %s: +%d moedas. Seu nome corre pela região." % [info.who, d.display_name if d else "", int(info.coins)])
		Sfx.play_3d(&"coin", global_position, 0.0)
		return
	var a: Dictionary = Quests.active
	if not a.is_empty():
		var msg := Quests.turn_in(self)
		if msg != "":
			Events.notify.emit(msg)
			Sfx.play_3d(&"bag", global_position, 0.0)
		else:
			Events.note_requested.emit(a.title, a.text + "\n\nObjetivo: " + Quests.objective_text())
		return
	var o := _offer()
	if o.is_empty():
		Events.notify.emit("Nenhum contrato hoje.")
		return
	Events.note_requested.emit(o.title, o.text)
	Quests.accept(o)


func interact_alt(_actor: Node) -> void:
	if not Quests.active.is_empty():
		if Quests.active.state != "done":
			Quests.abandon()
		return
	_pick += 1
	Events.notify.emit("Contrato: %s" % _offer().get("title", ""))
