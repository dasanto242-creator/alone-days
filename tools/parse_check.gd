extends Node
## Carrega todos os scripts do projeto (scripts/ e tools/) e lista os que não compilam.
## Uso: godot --headless --path . res://tools/parse_check.tscn


func _ready() -> void:
	var bad := 0
	for dir in ["res://scripts", "res://tools"]:
		for f in _files(dir):
			var s := load(f) as GDScript
			if s == null or not s.can_instantiate():
				printerr("FALHOU: ", f)
				bad += 1
	print("parse_check: %d com erro" % bad)
	get_tree().quit(1 if bad > 0 else 0)


func _files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		out.append_array(_files(dir.path_join(sub)))
	return out
