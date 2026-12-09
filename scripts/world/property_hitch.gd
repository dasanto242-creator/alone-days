extends StaticBody3D
## Argola da cocheira (casa nível 3): amarra o seu cavalo ao lado do cocho — ele come feno,
## bebe, descansa (fôlego cheio) e fica esperando.


func _prop() -> Property:
	return get_parent().get_parent() as Property


func _my_horse(actor: Node3D) -> Horse:
	var best: Horse = null
	var bd := 60.0
	for h in actor.get_tree().get_nodes_in_group("horses"):
		var hh := h as Horse
		if hh == null or not hh.owned or hh.is_occupied():
			continue
		var d := hh.global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = hh
	return best


func get_interaction_prompt() -> String:
	return "Amarrar o cavalo no cocho"


func get_interaction_name() -> String:
	return "Cocheira"


func interact(actor: Node) -> void:
	var h := _my_horse(actor as Node3D)
	if h == null:
		Events.notify.emit("Traga o seu cavalo até a cocheira (desmonte aqui perto)")
		return
	var spot := global_transform * Vector3(0.9, 0, -0.9)
	if h.global_position.distance_to(spot) > 8.0:
		h.call_to(actor as Node3D)
		Events.notify.emit("%s está vindo…" % h.name)
		return
	var tw := h.create_tween()
	tw.tween_property(h, "global_position", Vector3(spot.x, h.global_position.y, spot.z), 0.8)
	h.tethered = true
	if h.care:
		h.care.hunger = 100.0
		h.care.bond = minf(h.care.bond + 1.0, 100.0)
		h.stamina = h.care.stamina_max()
	Sfx.play_3d(&"bag", global_position, -6.0)
	Events.notify.emit("%s comeu feno, bebeu e descansa na cocheira" % h.name)
