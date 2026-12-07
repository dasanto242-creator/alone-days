extends Node
## Fotos do menu inicial e das configurações (build/screenshots/ui_*.png).

func _ready() -> void:
	var m := (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate()
	add_child(m)
	await get_tree().create_timer(2.5).timeout
	_save("ui_menu")
	(m.find_child("SettingsButton", true, false) as Button).pressed.emit()
	await get_tree().create_timer(0.8).timeout
	_save("ui_configuracoes")
	get_tree().quit()


func _save(n: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	get_viewport().get_texture().get_image().save_png("res://build/screenshots/%s.png" % n)
	print("UI ", n)
