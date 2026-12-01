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


func get_interaction_prompt() -> String:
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
