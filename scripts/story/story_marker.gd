extends Node3D
## Marcador da história no mapa (losango dourado): o Acampamento do Corvo, para onde Tomé
## mandou o jogador depois da abertura. Some quando o jogador chega lá.

const REACH := 45.0

var _player: Node3D
var _t := 0.0


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	var active := Story.intro_done and not Story.crow_camp_found
	if active != is_in_group("quest_markers"):
		if active:
			add_to_group("quest_markers")
		else:
			remove_from_group("quest_markers")
	if not active:
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	if _player.global_position.distance_to(global_position) < REACH:
		Story.crow_camp_found = true
		remove_from_group("quest_markers")
		Events.notify.emit("Acampamento do Corvo. Os homens da pena preta passaram por aqui...")
		SaveGame.request("trilha dos Corvos")
