class_name DeathScreen
extends Control
## Tela exibida quando o sobrevivente morre.


func _ready() -> void:
	visible = false
	theme = UiTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.02, 0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 24)
	add_child(box)
	var title := Label.new()
	title.text = "VOCÊ NÃO SOBREVIVEU"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(0.78, 0.3, 0.25))
	box.add_child(title)
	var button := Button.new()
	button.name = "RestartButton"
	button.text = "Recomeçar"
	button.custom_minimum_size = Vector2(320, 64)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 22)
	# com salvamento: volta ao último ponto salvo (o jogo salva sozinho); sem: recomeça do zero
	button.pressed.connect(func() -> void:
		if SaveGame.enabled and SaveGame.has_save():
			LoadingScreen.go(get_tree(), true)
		else:
			get_tree().reload_current_scene())
	box.add_child(button)
	var menu := Button.new()
	menu.name = "MenuButton"
	menu.text = "Menu inicial"
	menu.custom_minimum_size = Vector2(320, 56)
	menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	menu.add_theme_font_size_override("font_size", 20)
	menu.pressed.connect(func() -> void:
		SaveGame.enabled = false
		get_tree().change_scene_to_file(PauseMenu.MENU_SCENE))
	menu.visible = false
	box.add_child(menu)
	_restart = button
	_menu = menu
	Events.player_died.connect(_on_player_died)


var _restart: Button
var _menu: Button


func _on_player_died() -> void:
	await get_tree().create_timer(1.2).timeout
	var saved := SaveGame.enabled and SaveGame.has_save()
	_restart.text = "Voltar ao último salvamento" if saved else "Recomeçar"
	_menu.visible = SaveGame.enabled
	visible = true
	Events.modal_changed.emit(true)
