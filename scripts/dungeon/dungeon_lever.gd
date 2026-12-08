class_name DungeonLever
extends StaticBody3D
## Alavanca antiga na parede: o personagem agarra com as duas mãos e puxa para baixo
## (animação pull_lever). Abre portas, passagens secretas ou desarma armadilhas (targets).
## Escondida: só aparece para quem examina a parede (hidden = true até alguém achar).

@export var targets: Array[NodePath] = []
@export var hidden := false
@export var found_text := "Uma pedra solta... há uma alavanca escondida atrás dela!"

var pulled := false
var _handle: Node3D


func _ready() -> void:
	add_to_group("dungeon_levers")
	collision_layer = 4
	_handle = get_node_or_null("Handle") as Node3D


func get_interaction_prompt() -> String:
	if pulled:
		return ""
	return "Examinar a parede" if hidden else "Puxar a alavanca"


func get_interaction_name() -> String:
	return "Parede" if hidden else "Alavanca antiga"


func interact(actor: Node) -> void:
	if pulled:
		return
	var pc := actor as PlayerController
	if hidden:
		if pc:
			pc.animator().play_use(&"examine_object")
		hidden = false
		var cover := get_node_or_null("Cover") as Node3D
		if cover:
			create_tween().tween_property(cover, "position:z", cover.position.z + 0.4, 0.6)
		Events.notify.emit(found_text)
		return
	pulled = true
	var len := 1.6
	if pc:
		len = maxf(pc.animator().play_use(&"pull_lever"), 1.0)
		pc.set("_busy", len * 0.9)
	get_tree().create_timer(len * 0.55, false).timeout.connect(func() -> void:
		if not is_instance_valid(self):
			return
		if _handle:
			create_tween().tween_property(_handle, "rotation_degrees:x", 70.0, 0.35).set_trans(Tween.TRANS_BACK)
		Sfx.play_3d(&"door", global_position, 4.0)
		for t in targets:
			var n := get_node_or_null(t)
			if n == null:
				continue
			if n.has_method("open"):
				n.call("open", 0.6)
			elif n.has_method("disarm"):
				n.call("disarm")
		Events.notify.emit("Um estrondo de pedra ecoa pelos corredores..."))
