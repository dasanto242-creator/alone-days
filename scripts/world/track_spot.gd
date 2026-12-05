extends Area3D
## Ponto interativo que acompanha a marca de rastro mais perto do jogador (ver Tracks).
## "Examinar rastro": o personagem se ajoelha, toca a pegada, olha para onde o rastro segue.

var tracks: Tracks
var _busy := false


func get_interaction_prompt() -> String:
	return "Examinar rastro" if not _busy else ""


func get_interaction_name() -> String:
	return "Rastro"


func interact(actor: Node) -> void:
	if _busy or tracks == null:
		return
	_busy = true
	var anim: SurvivorAnimator = actor.call("animator") if actor.has_method("animator") else null
	var len := 1.6
	if anim:
		len = maxf(anim.play_use(&"kneel_inspect"), 1.6)
		if actor is PlayerController:
			(actor as PlayerController).set("_busy", len * 0.85)
	var me := self
	get_tree().create_timer(len * 0.55, false).timeout.connect(func() -> void:
		if not is_instance_valid(me):
			return
		var txt := tracks.read_spot()
		if txt != "":
			Events.notify.emit(txt)
		_busy = false)
