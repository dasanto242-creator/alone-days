class_name CaveDoor
extends StaticBody3D
## Boca da caverna (lá fora) ou saída (lá dentro). "Entrar na caverna" / "Sair da caverna"
## leva o jogador para o outro lado (o interior fica bem abaixo do mapa, isolado).

@export var cave_name := "Caverna"
@export var inside := false        # true = esta é a saída (fica dentro)
@export var target := Vector3.ZERO  # onde o jogador aparece (global)
@export var target_yaw := 0.0
## Entrada secreta: só entra no mapa quando for descoberta.
@export var hidden_on_map := false
## Texto do botão (masmorras: "Descer às catacumbas", "Entrar no túmulo"...). Vazio = padrão.
@export var prompt_in := ""
@export var prompt_out := ""


func _ready() -> void:
	collision_layer = 4
	add_to_group("cave_doors")
	if not inside and not hidden_on_map:
		add_to_group("map_labels")


func map_kind() -> String:
	return "cave"


func get_interaction_prompt() -> String:
	if inside and prompt_out != "":
		return prompt_out
	if not inside and prompt_in != "":
		return prompt_in
	return "Sair da caverna" if inside else "Entrar na caverna"


func get_interaction_name() -> String:
	return cave_name


func interact(actor: Node) -> void:
	if actor.get("horse") != null or actor.get("dragon") != null:
		Events.notify.emit("Desça da montaria primeiro")
		return
	var sys := get_tree().get_first_node_in_group("cave_system")
	if sys:
		sys.travel(actor, target, target_yaw, not inside, cave_name)
