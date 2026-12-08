class_name SettingsPanel
extends Control
## Configurações (no menu inicial e na pausa): gráficos, limite de FPS, sensibilidade e inversão
## da câmera, vibração, volume geral e da música, painel de desempenho. Tudo salvo na hora em
## user://settings.cfg (GameSettings).

signal closed

const ROW_H := 58.0
const GOLD := Color(0.86, 0.74, 0.46)

var _quality_btns: Array[Button] = []
var _fps_btns: Array[Button] = []


static func open_over(parent: Node) -> SettingsPanel:
	var p := SettingsPanel.new()
	p.name = "SettingsPanel"
	parent.add_child(p)
	return p


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiTheme.get_theme()
	add_to_group("touch_blocker")
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.07, 0.07, 0.065, 0.97), 10, GOLD * Color(1, 1, 1, 0.45), 22.0))
	panel.custom_minimum_size = Vector2(760, 0)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	var title := Label.new()
	title.text = "CONFIGURAÇÕES"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MainMenu.title_font(title, 34)
	title.add_theme_color_override("font_color", GOLD)
	col.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 430)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	# gráficos
	var qrow := _row(rows, "Gráficos")
	for i in GameSettings.QUALITY_NAMES.size():
		var b := _choice(qrow, GameSettings.QUALITY_NAMES[i])
		b.pressed.connect(func() -> void:
			GameSettings.set_quality(i)
			_refresh())
		_quality_btns.append(b)
	var frow := _row(rows, "Limite de FPS")
	for v in GameSettings.FPS_OPTIONS:
		var b2 := _choice(frow, "Auto" if v == 0 else str(v))
		b2.pressed.connect(func() -> void:
			GameSettings.set_fps_limit(v)
			_refresh())
		_fps_btns.append(b2)
	_slider(rows, "Sensibilidade da câmera", 0.3, 2.5, GameSettings.look_sensitivity,
		func(v: float) -> void: GameSettings.set_option("look_sensitivity", v), "%.1f×")
	_toggle(rows, "Inverter câmera (cima/baixo)", GameSettings.invert_y,
		func(on: bool) -> void: GameSettings.set_option("invert_y", on))
	_toggle(rows, "Assistência de mira do arco", GameSettings.aim_assist,
		func(on: bool) -> void: GameSettings.set_option("aim_assist", on))
	_toggle(rows, "Vibração", GameSettings.haptics_enabled,
		func(on: bool) -> void: GameSettings.set_option("haptics", on))
	_slider(rows, "Volume geral", 0.0, 1.0, GameSettings.master_volume,
		func(v: float) -> void: GameSettings.set_volume(v, GameSettings.music_volume), "%d%%", 100.0)
	_slider(rows, "Música", 0.0, 1.0, GameSettings.music_volume,
		func(v: float) -> void: GameSettings.set_volume(GameSettings.master_volume, v), "%d%%", 100.0)
	_toggle(rows, "Mostrar FPS e desempenho", GameSettings.show_perf,
		func(on: bool) -> void: GameSettings.set_option("show_perf", on))
	var back := Button.new()
	back.name = "BackButton"
	back.text = "Voltar"
	back.custom_minimum_size = Vector2(260, 60)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.add_theme_font_size_override("font_size", 22)
	back.pressed.connect(close)
	col.add_child(back)
	_refresh()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.18)


func close() -> void:
	Sfx.play_2d(&"ui_click", -6.0)
	closed.emit()
	queue_free()


func _row(parent: Control, label: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(0, ROW_H)
	h.add_theme_constant_override("separation", 8)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(290, 0)
	l.add_theme_font_size_override("font_size", 20)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	parent.add_child(h)
	return h


func _choice(row: HBoxContainer, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(98, ROW_H - 6)
	b.add_theme_font_size_override("font_size", 18)
	row.add_child(b)
	return b


func _slider(parent: Control, label: String, lo: float, hi: float, value: float, cb: Callable, fmt: String,
		show_mul := 1.0) -> void:
	var h := _row(parent, label)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05 if hi <= 1.0 else 0.1
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(240, 40)
	var grab := UiTheme.box(GOLD, 14, Color.TRANSPARENT, 12.0)
	s.add_theme_stylebox_override("slider", UiTheme.box(Color(0.2, 0.2, 0.18), 4, Color.TRANSPARENT, 4.0))
	s.add_theme_stylebox_override("grabber_area", UiTheme.box(GOLD * Color(1, 1, 1, 0.55), 4, Color.TRANSPARENT, 4.0))
	s.add_theme_stylebox_override("grabber_area_highlight", grab)
	h.add_child(s)
	var v := Label.new()
	v.custom_minimum_size = Vector2(80, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_font_size_override("font_size", 18)
	v.text = fmt % (value * show_mul)
	h.add_child(v)
	s.value_changed.connect(func(x: float) -> void:
		v.text = fmt % (x * show_mul)
		cb.call(x))


func _toggle(parent: Control, label: String, on: bool, cb: Callable) -> void:
	var h := _row(parent, label)
	var c := CheckButton.new()
	c.button_pressed = on
	c.text = "Ligado" if on else "Desligado"
	c.add_theme_font_size_override("font_size", 18)
	c.custom_minimum_size = Vector2(180, ROW_H - 6)
	c.toggled.connect(func(x: bool) -> void:
		c.text = "Ligado" if x else "Desligado"
		cb.call(x))
	h.add_child(c)


func _refresh() -> void:
	for i in _quality_btns.size():
		_quality_btns[i].set_pressed_no_signal(i == GameSettings.quality)
	for i in _fps_btns.size():
		_fps_btns[i].set_pressed_no_signal(GameSettings.FPS_OPTIONS[i] == GameSettings.fps_limit)
