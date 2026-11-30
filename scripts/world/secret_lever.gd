class_name SecretLever
extends StaticBody3D
## Alavanca/pedra solta que abre uma passagem secreta: o nó "door" afunda no chão.

@export var door: NodePath
@export var prompt := "Puxar a alavanca"

var opened := false


func _ready() -> void:
	collision_layer = 4


func get_interaction_prompt() -> String:
	return "" if opened else prompt


func get_interaction_name() -> String:
	return "Mecanismo antigo"


func interact(_actor: Node) -> void:
	if opened:
		return
	opened = true
	var d := get_node_or_null(door) as Node3D
	Sfx.play_3d(&"door", global_position, 4.0)
	if d:
		var tw := create_tween()
		tw.tween_property(d, "position:y", d.position.y - 4.2, 2.5).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func() -> void:
			for c in d.find_children("*", "CollisionShape3D", true, false):
				(c as CollisionShape3D).disabled = true)
	Events.notify.emit("Uma passagem se abriu!")
