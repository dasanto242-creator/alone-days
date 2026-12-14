class_name QuestBoard
extends StaticBody3D
## Mural de pesca da cidade: encomendas, troféus, desafios e torneios (ver Quests).
## Tocar: aceita o trabalho mostrado (o texto completo abre na tela). Segundo botão: mostra
## outro. Com o trabalho cumprido (ou o cooler com a encomenda por perto), tocar entrega e recebe.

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


func get_interaction_prompt() -> String:
	var a: Dictionary = Quests.active
	if not a.is_empty():
		if a.state == "done" and a.town == town:
			return "Receber prêmio (R$ %d)" % int(a.reward)
		if a.kind == "entrega" and a.town == town:
			return "Entregar encomenda"
		return "Ver trabalho atual"
	var o := _offer()
	if o.is_empty():
		return "Ler avisos"
	if o.kind == "torneio":
		return "Inscrever-se: %s (R$ %d)" % [o.title, int(o.fee)]
	return "Aceitar: %s (R$ %d)" % [o.title, int(o.reward)]


func get_interaction_name() -> String:
	return "Mural de pesca de %s" % town


func get_alt_prompt() -> String:
	if not Quests.active.is_empty():
		return "Desistir" if Quests.active.state != "done" else ""
	return "Ver outro"


func interact(_actor: Node) -> void:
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
		Events.notify.emit("Nenhum trabalho hoje.")
		return
	Events.note_requested.emit(o.title, o.text)
	Quests.accept(o)
	if not Quests.active.is_empty():
		Events.notify.emit("Aceito: %s" % o.title)


func interact_alt(_actor: Node) -> void:
	if not Quests.active.is_empty():
		if Quests.active.state != "done":
			Quests.abandon()
		return
	_pick += 1
	Events.notify.emit("No mural: %s" % _offer().get("title", ""))
