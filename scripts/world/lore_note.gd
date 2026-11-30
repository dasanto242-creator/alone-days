class_name LoreNote
extends StaticBody3D
## Bilhete, diário ou carta largado no cenário: "Ler" abre o texto na tela. Conta um pedaço
## da história do lugar (e às vezes dá a pista de um baú escondido).

@export var title := "Bilhete"
@export_multiline var text := ""

var read := false


func _ready() -> void:
	collision_layer = 4
	add_to_group("lore_notes")


func get_interaction_prompt() -> String:
	return "Ler"


func get_interaction_name() -> String:
	return title


func interact(_actor: Node) -> void:
	read = true
	Events.note_requested.emit(title, text)
