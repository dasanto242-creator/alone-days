class_name PauseMenu
extends Control
## Menu de pausa: botão no canto de cima (ao lado da mochila) ou o "voltar" do Android.
## Pausa o mundo e mostra: Continuar, Salvar agora, Configurações, Menu inicial (salva antes)
## e Sair do jogo (salva antes).

const MENU_SCENE := "res://scenes/ui/main_menu.tscn"

var _panel: Control
var _button: Button
var _status: Label


var _layer: CanvasLayer


func _ready() -> void:
	add_to_group("pause_menu")
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	_button = Button.new()
	_button.name = "PauseButton"
	_button.icon = load("res://assets/icons/ui/menu.svg")
	_button.expand_icon = true
	_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_button.offset_left = -296.0
	_button.offset_right = -236.0
	_button.offset_top = 22.0
	_button.offset_bottom = 82.0
	_button.add_theme_stylebox_override("normal", UiTheme.box(Color(0, 0, 0, 0.35), 30, Color(1, 1, 1, 0.18), 8.0))
	_button.add_theme_stylebox_override("pressed", UiTheme.box(Color(0.2, 0.17, 0.1, 0.6), 30, MainMenu.GOLD, 8.0))
	_button.add_theme_stylebox_override("hover", UiTheme.box(Color(0, 0, 0, 0.45), 30, Color(1, 1, 1, 0.3), 8.0))
	_button.add_to_group("touch_blocker")
	_button.pressed.connect(toggle)
	add_child(_button)
	# o painel fica numa camada própria: este nó mora dentro dos controles de toque, que se
	# escondem quando um menu abre — no celular o menu de pausa sumia junto e o jogo ficava
	# parado sem nada na tela
	_layer = CanvasLayer.new()
	_layer.name = "PauseLayer"
	_layer.layer = 60
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)
	Events.modal_changed.connect(func(open: bool) -> void:
		if not is_open():
			_button.visible = not open)


func is_open() -> bool:
	return _panel != null and is_instance_valid(_panel)


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func open() -> void:
	if is_open():
		return
	var p := get_tree().get_first_node_in_group("player") as PlayerController
	if p and p.stats.is_dead:
		return
	get_tree().paused = true
	Events.modal_changed.emit(true)
	_button.visible = false
	_panel = Control.new()
	_panel.name = "PausePanel"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_to_group("touch_blocker")
	_layer.add_child(_panel)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	center.add_child(col)
	var t := Label.new()
	t.text = "PAUSADO"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MainMenu.title_font(t, 48)
	t.add_theme_color_override("font_color", MainMenu.GOLD)
	col.add_child(t)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 17)
	_status.add_theme_color_override("font_color", Color(0.8, 0.78, 0.7))
	_status.text = _saved_text()
	col.add_child(_status)
	for e in [["Continuar", close], ["Salvar agora", _save], ["Configurações", _settings],
			["Menu inicial", _to_menu], ["Sair do jogo", _quit]]:
		var b := Button.new()
		b.text = e[0]
		b.custom_minimum_size = Vector2(380, 62)
		MainMenu.title_font(b, 24)
		b.add_theme_stylebox_override("normal", UiTheme.box(Color(0.06, 0.06, 0.055, 0.85), 6, MainMenu.GOLD * Color(1, 1, 1, 0.3), 12.0))
		b.add_theme_stylebox_override("pressed", UiTheme.box(Color(0.3, 0.22, 0.1, 0.9), 6, MainMenu.GOLD, 12.0))
		b.pressed.connect(func() -> void:
			Sfx.play_2d(&"ui_click", -4.0)
			(e[1] as Callable).call())
		col.add_child(b)


func close() -> void:
	if not is_open():
		return
	_panel.queue_free()
	_panel = null
	get_tree().paused = false
	_button.visible = true
	Events.modal_changed.emit(false)


func _saved_text() -> String:
	if SaveGame.last_saved_ms <= 0:
		return "O jogo salva sozinho a cada minuto"
	var s := (Time.get_ticks_msec() - SaveGame.last_saved_ms) / 1000
	return "Salvo há %s" % ("%d s" % s if s < 60 else "%d min" % (s / 60))


func _save() -> void:
	var ok := SaveGame.save_now("manual")
	_status.text = "Jogo salvo!" if ok else "Não deu para salvar agora"


func _settings() -> void:
	var sp := SettingsPanel.open_over(_panel)
	sp.process_mode = Node.PROCESS_MODE_ALWAYS


func _to_menu() -> void:
	SaveGame.save_now("menu")
	SaveGame.enabled = false
	get_tree().paused = false
	ChoicePanel.close()
	get_tree().change_scene_to_file(MENU_SCENE)


func _quit() -> void:
	SaveGame.save_now("sair")
	get_tree().quit()
