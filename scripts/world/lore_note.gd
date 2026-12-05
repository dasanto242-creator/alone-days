class_name LoreNote
extends StaticBody3D
## Bilhete, diário ou carta largado no cenário: "Ler" abre o texto na tela. Conta um pedaço
## da história do lugar (e às vezes dá a pista de um baú escondido).

@export var title := "Bilhete"
@export_multiline var text := ""
## Texto do botão ("Ler", "Ler a inscrição", "Examinar") e gesto do personagem ao ler.
@export var prompt := "Ler"
@export var gesture := ""

var read := false


func _ready() -> void:
	collision_layer = 4
	add_to_group("lore_notes")


func get_interaction_prompt() -> String:
	return prompt


func get_interaction_name() -> String:
	return title


func interact(actor: Node) -> void:
	if not read:
		Reputation.deed("lore")
	read = true
	if gesture != "" and actor is PlayerController:
		var len := (actor as PlayerController).animator().play_use(StringName(gesture))
		(actor as PlayerController).set("_busy", len * 0.8)
		get_tree().create_timer(len * 0.45, false).timeout.connect(func() -> void:
			Events.note_requested.emit(title, text))
		return
	Events.note_requested.emit(title, text)
