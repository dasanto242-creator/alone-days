class_name ChoicePanel
extends Control
## Lista de escolhas de toque (cardápio do garçom, quartos da hospedaria, quanto tempo dormir e as
## ações de quem está sentado/deitado). Cada opção chama uma função DE VERDADE ao ser tocada.
##   ChoicePanel.show_choices("Título", [{text, cb, disabled?, hint?}], modal)
## modal = true: escurece a tela e trava os controles (cardápio, quartos); false: só uma coluna de
## botões no lado direito, com o jogo rodando (ações sentado/deitado).

static var instance: ChoicePanel

var _box: VBoxContainer
var _title: Label
var _panel: PanelContainer
var _dim: ColorRect
var _modal := false
var _options: Array = []
var _fade: ColorRect


static func get_or_create(tree: SceneTree) -> ChoicePanel:
	if instance and is_instance_valid(instance):
		return instance
	var layer := CanvasLayer.new()
	layer.layer = 20
	layer.name = "ChoiceLayer"
	tree.root.add_child(layer)
	var cp := ChoicePanel.new()
	cp.name = "ChoicePanel"
	cp.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cp)
	return cp


static func show_choices(title: String, options: Array, modal := false) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	get_or_create(tree)._show(title, options, modal)


static func close() -> void:
	if instance and is_instance_valid(instance):
		instance._hide()


static func is_showing() -> bool:
	return instance != null and is_instance_valid(instance) and instance._panel.visible


static func is_modal() -> bool:
	return is_showing() and instance._modal


static func current_options() -> Array:
	return instance._options if instance and is_instance_valid(instance) else []


## Escolhe a opção cujo texto começa com `prefix` (usado pelos testes automáticos).
static func pick(prefix: String) -> bool:
	if instance == null:
		return false
	for o: Dictionary in instance._options:
		if String(o.text).begins_with(prefix) and not o.get("disabled", false):
			instance._choose(o)
			return true
	return false


## Escurece a tela e volta (dormir): chama `mid` no meio, com a tela preta.
static func fade_through(mid: Callable, hold := 1.2) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var cp := get_or_create(tree)
	cp._fade.visible = true
	cp._fade.modulate.a = 0.0
	var tw := cp.create_tween()
	tw.tween_property(cp._fade, "modulate:a", 1.0, 0.8)
	tw.tween_callback(mid)
	tw.tween_interval(hold)
	tw.tween_property(cp._fade, "modulate:a", 0.0, 1.0)
	tw.tween_callback(func() -> void: cp._fade.visible = false)


func _ready() -> void:
	instance = self
	theme = UiTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.45)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	_panel = PanelContainer.new()
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.offset_right = -24
	_panel.custom_minimum_size = Vector2(300, 0)
	_panel.visible = false
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 19)
	_title.add_theme_color_override("font_color", UiTheme.ACCENT.lightened(0.3))
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(_title)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	v.add_child(_box)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.visible = false
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_fade)


func _show(title: String, options: Array, modal: bool) -> void:
	for c in _box.get_children():
		c.queue_free()
	_options = options
	_title.text = title
	_title.visible = not title.is_empty()
	for o: Dictionary in options:
		var b := Button.new()
		b.text = String(o.text)
		b.custom_minimum_size = Vector2(280, 54)
		b.add_theme_font_size_override("font_size", 18)
		b.disabled = o.get("disabled", false)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_choose.bind(o))
		_box.add_child(b)
	if modal != _modal or not _panel.visible:
		if modal and not (_modal and _panel.visible):
			Events.modal_changed.emit(true)
		elif not modal and _modal and _panel.visible:
			Events.modal_changed.emit(false)
	_modal = modal
	_dim.visible = modal
	_panel.visible = true


func _hide() -> void:
	if not _panel.visible:
		return
	_panel.visible = false
	_dim.visible = false
	_options = []
	if _modal:
		Events.modal_changed.emit(false)
	_modal = false


func _choose(o: Dictionary) -> void:
	var cb: Callable = o.get("cb", Callable())
	Sfx.play_2d(&"bag", -14.0)
	if o.get("keep", false) == false:
		_hide()
	if cb.is_valid():
		cb.call()
