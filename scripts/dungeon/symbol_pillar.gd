class_name SymbolPillar
extends StaticBody3D
## Pilar com quatro símbolos entalhados (sol, lua, serpente, olho). "Girar o pilar": o personagem
## empurra (push_heavy) e ele gira um quarto de volta, rangendo. Quando todos os pilares da sala
## mostram a ordem certa (a pista está numa inscrição), a porta do enigma abre.

const SYMBOLS := ["sol", "lua", "serpente", "olho"]

@export var face := 0
@export var want := 0
@export var door: NodePath
@export var group_id := "puzzle"

var _turning := false
static var solved := {}


func _ready() -> void:
	collision_layer = 1 | 4
	add_to_group("symbol_pillars")
	rotation.y = face * PI * 0.5


func get_interaction_prompt() -> String:
	return "" if solved.get(_key(), false) or _turning else "Girar o pilar"


func get_interaction_name() -> String:
	return "Pilar — mostra: %s" % SYMBOLS[face]


func _key() -> String:
	return "%s:%s" % [group_id, get_parent().get_path()]


func interact(actor: Node) -> void:
	if _turning or solved.get(_key(), false):
		return
	_turning = true
	var pc := actor as PlayerController
	if pc:
		pc.animator().set_pose(&"push_heavy")
		pc.set("_busy", 1.8)
	Sfx.play_3d(&"tree_creak", global_position + Vector3.UP, 4.0)
	face = (face + 1) % 4
	var tw := create_tween()
	tw.tween_interval(0.3)
	tw.tween_property(self, "rotation:y", rotation.y + PI * 0.5, 1.3).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void:
		_turning = false
		if is_instance_valid(pc):
			pc.animator().set_pose(&"")
		Events.notify.emit("O pilar agora mostra: %s" % SYMBOLS[face])
		_check())


func _check() -> void:
	var all := true
	var n := 0
	for p in get_parent().get_children():
		if p is SymbolPillar and (p as SymbolPillar).group_id == group_id:
			n += 1
			if (p as SymbolPillar).face != (p as SymbolPillar).want:
				all = false
	if all and n > 0:
		solved[_key()] = true
		Events.notify.emit("Os símbolos se alinham. Um mecanismo antigo desperta!")
		var d := get_node_or_null(door)
		if d and d.has_method("open"):
			d.call("open", 1.0)
