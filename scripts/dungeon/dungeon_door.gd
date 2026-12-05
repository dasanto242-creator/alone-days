class_name DungeonDoor
extends StaticBody3D
## Porta de pedra das masmorras. Abre afundando no chão (ou subindo, as grades).
##   lock = ""       → porta comum: "Empurrar a porta" (o personagem empurra; ela range e abre)
##   lock = "key"    → precisa da chave antiga (achada em outra sala); "Destrancar"
##   lock = "puzzle" → só abre quando o enigma da sala for resolvido (pilares de símbolos)
##   lock = "lever"  → aberta por uma alavanca (às vezes escondida)
##   lock = "boss"   → grade que fecha a arena e só abre quando o chefe cai

@export var lock := ""
@export var key_item := "old_key"
@export var hint := ""            # o que aparece ao tentar abrir trancada
@export var drop := 4.0           # quanto afunda ao abrir

var opened := false


func _ready() -> void:
	collision_layer = 1 | 4
	add_to_group("dungeon_doors")


func get_interaction_prompt() -> String:
	if opened:
		return ""
	match lock:
		"":
			return "Empurrar a porta"
		"key":
			return "Destrancar"
		"puzzle", "lever", "boss":
			return "Examinar a porta"
	return ""


func get_interaction_name() -> String:
	return "Porta de pedra" if lock != "boss" else "Grade de ferro"


func interact(actor: Node) -> void:
	if opened:
		return
	var pc := actor as PlayerController
	match lock:
		"":
			if pc:
				pc.animator().set_pose(&"push_heavy")
				pc.set("_busy", 1.6)
				get_tree().create_timer(1.5, false).timeout.connect(func() -> void:
					if is_instance_valid(pc):
						pc.animator().set_pose(&""))
			open(0.9)
		"key":
			var inv: Inventory = actor.get("inventory")
			if inv and inv.count_of(StringName(key_item)) > 0:
				inv.consume(StringName(key_item), 1)
				if pc:
					pc.animator().play_use(&"pickup")
				Events.notify.emit("A chave antiga entra rangendo... a porta destrava.")
				open(0.8)
			else:
				Events.notify.emit(hint if hint != "" else "Trancada. A fechadura é antiga — a chave deve estar em algum lugar por aqui.")
		_:
			if pc:
				pc.animator().play_use(&"examine_object")
			Events.notify.emit(hint if hint != "" else "Não há maçaneta nem fechadura. Algum mecanismo deve abri-la.")


func open(delay := 0.0) -> void:
	if opened:
		return
	opened = true
	get_tree().create_timer(delay, false).timeout.connect(func() -> void:
		if not is_instance_valid(self):
			return
		Sfx.play_3d(&"door_creak", global_position + Vector3.UP, 6.0)
		Sfx.play_3d(&"tree_crack", global_position, -4.0)
		var tw := create_tween()
		tw.tween_property(self, "position:y", position.y - drop, 2.4).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func() -> void:
			for c in find_children("*", "CollisionShape3D", true, false):
				(c as CollisionShape3D).set_deferred("disabled", true)))


func close_now() -> void:
	opened = false
	for c in find_children("*", "CollisionShape3D", true, false):
		(c as CollisionShape3D).set_deferred("disabled", false)
	var tw := create_tween()
	tw.tween_property(self, "position:y", get_meta("y0", position.y), 0.6)
	Sfx.play_3d(&"shield_block", global_position + Vector3.UP, 6.0)
