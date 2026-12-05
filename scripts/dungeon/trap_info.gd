extends StaticBody3D
## Examinar / desarmar a armadilha de pressão (ver PressureTrap).

var trap: PressureTrap
var _busy := false


func get_interaction_prompt() -> String:
	if trap == null or not trap.armed or _busy:
		return ""
	return "Desarmar a armadilha" if trap.revealed else "Examinar o chão"


func get_interaction_name() -> String:
	return "Placa de pressão" if trap and trap.revealed else "Chão de pedra"


func interact(actor: Node) -> void:
	var pc := actor as PlayerController
	if pc == null or trap == null or _busy:
		return
	_busy = true
	if not trap.revealed:
		var len := maxf(pc.animator().play_use(&"kneel_inspect"), 1.5)
		pc.set("_busy", len * 0.85)
		get_tree().create_timer(len * 0.5, false).timeout.connect(func() -> void:
			trap.reveal()
			Events.notify.emit("Uma placa de pedra solta, com furinhos nas paredes dos lados... uma armadilha!")
			_busy = false)
		return
	pc.animator().set_pose(&"kneel_work")
	pc.set("_busy", 4.0)
	get_tree().create_timer(4.0, false).timeout.connect(func() -> void:
		if is_instance_valid(pc):
			pc.animator().set_pose(&"")
		trap.disarm()
		Events.notify.emit("Cunha enfiada no mecanismo: armadilha desarmada.")
		Reputation.deed("armadilhas")
		_busy = false)
