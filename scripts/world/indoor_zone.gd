class_name IndoorZone
extends Area3D
## Volume colocado dentro de construções. Quando o jogador entra,
## a câmera se aproxima e reduz o deslocamento do ombro (com transição suave).


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body is PlayerController:
		# contador: as zonas da taverna (térreo/andar) se encostam; sair de uma e entrar na outra
		# não pode "abrir o céu" por um quadro
		var n: int = body.get_meta("indoor_n", 0) + 1
		body.set_meta("indoor_n", n)
		body.set_meta("indoor", true)
		Sfx.set_indoor(true)
	var rig := _rig_for(body)
	if rig:
		rig.enter_indoor()


func _on_body_exited(body: Node3D) -> void:
	if body is PlayerController:
		var n: int = maxi(body.get_meta("indoor_n", 1) - 1, 0)
		body.set_meta("indoor_n", n)
		body.set_meta("indoor", n > 0)
		if n == 0:
			Sfx.set_indoor(false)
	var rig := _rig_for(body)
	if rig:
		rig.exit_indoor()


func _rig_for(body: Node3D) -> CameraRig:
	if body is PlayerController and not (body as PlayerController).camera_rig_path.is_empty():
		return body.get_node((body as PlayerController).camera_rig_path) as CameraRig
	return null
