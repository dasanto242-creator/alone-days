class_name NoteScreen
extends Control
## Tela de leitura de bilhetes/diários achados no mundo.

var _title: Label
var _text: Label


func _ready() -> void:
	visible = false
	theme = UiTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.02, 0.7)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(700, 640)
	panel.position = -panel.custom_minimum_size * 0.5
	add_child(panel)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.86, 0.8, 0.66)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_color_override("font_color", Color(0.25, 0.14, 0.06))
	v.add_child(_title)
	# texto longo (guias de luta, arco, pesca) rola dentro do papel em vez de sair da tela
	var scroll := ScrollContainer.new()
	scroll.name = "TextScroll"
	scroll.custom_minimum_size = Vector2(640, 470)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(620, 0)
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.add_theme_font_size_override("font_size", 19)
	_text.add_theme_color_override("font_color", Color(0.18, 0.12, 0.07))
	scroll.add_child(_text)
	var close := Button.new()
	close.name = "CloseButton"
	close.text = "Fechar"
	close.custom_minimum_size = Vector2(160, 54)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(close_note)
	v.add_child(close)
	Events.note_requested.connect(open)


func open(title: String, text: String) -> void:
	_title.text = title
	_text.text = text
	(find_child("TextScroll", true, false) as ScrollContainer).scroll_vertical = 0
	visible = true
	Sfx.play_2d(&"bag", -12.0)
	Events.modal_changed.emit(true)


func close_note() -> void:
	if not visible:
		return
	visible = false
	Events.modal_changed.emit(false)


func is_open() -> bool:
	return visible


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("inventory") or event.is_action_pressed("interact")):
		close_note()
		get_viewport().set_input_as_handled()
