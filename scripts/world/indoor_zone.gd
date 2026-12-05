class_name IndoorZone
extends Area3D
## Volume colocado dentro de construções. Quando o jogador entra,
## a câmera se aproxima e reduz o deslocamento do ombro (com transição suave).


func _ready() -> void:
	add_to_group("indoor_zones")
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
		if String(name).begins_with("HomeIndoor"):
			_check_trespass(body)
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


## Casa de morador: entrar sem convite é invasão (se alguém vir). De dia, com a família em casa,
## eles reclamam na hora; de noite qualquer um que veja chama a guarda.
func _check_trespass(body: Node3D) -> void:
	var me := self
	get_tree().create_timer(1.6, false).timeout.connect(func() -> void:
		if not is_instance_valid(me) or not is_instance_valid(body) or not me.overlaps_body(body):
			return
		var r := Reputation.commit_crime("invasao", body.global_position, null)
		if r == "":
			Events.notify.emit("Casa de um morador. Ninguém viu você entrar."))


func _rig_for(body: Node3D) -> CameraRig:
	if body is PlayerController and not (body as PlayerController).camera_rig_path.is_empty():
		return body.get_node((body as PlayerController).camera_rig_path) as CameraRig
	return null


## O ponto está dentro de alguma construção com zona de interior (moradores: sem bafo lá dentro).
static func contains(tree: SceneTree, p: Vector3) -> bool:
	for z: IndoorZone in tree.get_nodes_in_group("indoor_zones"):
		if not z.is_inside_tree() or z.global_position.distance_squared_to(p) > 900.0:
			continue
		for c in z.get_children():
			var cs := c as CollisionShape3D
			if cs == null or cs.disabled:
				continue
			var local := cs.global_transform.affine_inverse() * p
			if cs.shape is BoxShape3D:
				var h := (cs.shape as BoxShape3D).size * 0.5
				if absf(local.x) <= h.x and absf(local.y) <= h.y and absf(local.z) <= h.z:
					return true
	return false
