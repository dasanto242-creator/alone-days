class_name Notifications
extends VBoxContainer
## Mensagens curtas que aparecem e somem (ex.: "+ Garrafa de água").

@export var duration := 2.2
@export var max_lines := 4


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_BEGIN
	Events.notify.connect(show_message)
	# na pesca o painel de tensão fica no topo: os avisos descem para não ficar por cima dele
	Events.fishing_changed.connect(func(active: bool) -> void:
		offset_top = _base_top + (150.0 if active else 0.0)
		offset_bottom = offset_top + 130.0)
	_base_top = offset_top
	get_viewport().size_changed.connect(_fit_width)
	_fit_width()


var _base_top := 70.0


## Largura acompanha a tela (com margem), e o texto quebra linha em vez de sair pela borda.
func _fit_width() -> void:
	var w := get_viewport().get_visible_rect().size.x
	var half := clampf(w * 0.5 - 40.0, 160.0, 300.0)
	offset_left = -half
	offset_right = half


func show_message(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(10, 0)
	label.size_flags_horizontal = Control.SIZE_FILL
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", UiTheme.TEXT)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(label)
	while get_child_count() > max_lines:
		get_child(0).free()
	var tween := label.create_tween()
	tween.tween_interval(duration)
	tween.tween_property(label, "modulate:a", 0.0, 0.4)
	tween.tween_callback(label.queue_free)
