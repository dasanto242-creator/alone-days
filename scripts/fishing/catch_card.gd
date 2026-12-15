class_name CatchCard
extends PanelContainer
## Ficha da captura: aparece de lado (não cobre o pescador segurando o peixe), com o desenho da
## espécie, nome, peso / comprimento / valor em destaque, recorde, medida mínima, local e hora, e
## os botões grandes: GUARDAR (principal) e SOLTAR.

signal keep_pressed
signal release_pressed
signal bait_pressed

const BG := Color(0.055, 0.075, 0.085, 0.94)
const LINE := Color(1, 1, 1, 0.08)
const TEXT := Color(0.96, 0.95, 0.9)
const MUTED := Color(0.72, 0.76, 0.76)
const GOLD := Color(1.0, 0.8, 0.3)
const GREEN := Color(0.24, 0.62, 0.36)

var _badge: FishBadge
var _header: PanelContainer
var _name: Label
var _sci: Label
var _record: Label
var _stats: HBoxContainer
var _warn: PanelContainer
var _warn_lbl: Label
var _where: Label
var _btns: HBoxContainer
var _tw: Tween


func _init() -> void:
	name = "CatchCard"
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group("touch_blocker")
	var sb := UiTheme.box(BG, 18, Color(1, 1, 1, 0.1), 0.0)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 14
	add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	add_child(vb)
	# cabeçalho colorido com o peixe desenhado
	_header = PanelContainer.new()
	var hs := UiTheme.box(Color(0.12, 0.2, 0.22), 18, Color.TRANSPARENT, 0.0)
	hs.corner_radius_bottom_left = 0
	hs.corner_radius_bottom_right = 0
	_header.add_theme_stylebox_override("panel", hs)
	vb.add_child(_header)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	_header.add_child(hv)
	_record = _label(14, GOLD, true)
	_record.text = "★  NOVO RECORDE PESSOAL"
	_record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var rm := MarginContainer.new()
	rm.add_theme_constant_override("margin_top", 10)
	rm.add_child(_record)
	hv.add_child(rm)
	_badge = FishBadge.new()
	_badge.custom_minimum_size = Vector2(0, 104)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hv.add_child(_badge)
	# corpo
	var body := MarginContainer.new()
	for side in ["left", "right"]:
		body.add_theme_constant_override("margin_" + side, 22)
	body.add_theme_constant_override("margin_top", 14)
	body.add_theme_constant_override("margin_bottom", 18)
	vb.add_child(body)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 10)
	body.add_child(bv)
	_name = _label(30, TEXT, true)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(_name)
	_sci = _label(15, MUTED, false)
	_sci.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sci.add_theme_font_size_override("font_size", 15)
	bv.add_child(_sci)
	bv.add_child(_sep())
	_stats = HBoxContainer.new()
	_stats.add_theme_constant_override("separation", 6)
	_stats.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.add_child(_stats)
	_warn = PanelContainer.new()
	_warn.add_theme_stylebox_override("panel", UiTheme.box(Color(0.55, 0.14, 0.08, 0.85), 10, Color.TRANSPARENT, 8.0))
	_warn_lbl = _label(15, Color(1, 0.92, 0.86), true)
	_warn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warn_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_warn.add_child(_warn_lbl)
	bv.add_child(_warn)
	_where = _label(14, MUTED, false)
	_where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_where.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bv.add_child(_where)
	_btns = HBoxContainer.new()
	_btns.add_theme_constant_override("separation", 10)
	bv.add_child(_btns)
	visible = false


func _label(sz: int, col: Color, bold: bool) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	if bold:
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
		l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _sep() -> Control:
	var c := ColorRect.new()
	c.color = LINE
	c.custom_minimum_size = Vector2(0, 1)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Um "cartão" de número: VALOR grande e o nome embaixo.
func _stat(value: String, cap: String, col := TEXT) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(1, 1, 1, 0.05), 12, Color.TRANSPARENT, 8.0))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var a := _label(24, col, true)
	a.text = value
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(a)
	var b := _label(12, MUTED, false)
	b.text = cap.to_upper()
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(b)
	return p


static func _num(x: float, dec := 1) -> String:
	return (("%." + str(dec) + "f") % x).replace(".", ",")


func _button(t: String, primary: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 60)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_stretch_ratio = 1.6 if primary else 1.0
	b.add_theme_font_size_override("font_size", 19)
	var col := GREEN if primary else Color(1, 1, 1, 0.06)
	var bd := Color.TRANSPARENT if primary else Color(1, 1, 1, 0.35)
	for st in ["normal", "focus"]:
		b.add_theme_stylebox_override(st, UiTheme.box(col, 14, bd, 10.0))
	b.add_theme_stylebox_override("hover", UiTheme.box(col.lightened(0.1), 14, bd, 10.0))
	b.add_theme_stylebox_override("pressed", UiTheme.box(col.darkened(0.2), 14, bd, 10.0))
	b.add_theme_color_override("font_color", Color.WHITE)
	b.pressed.connect(cb)
	_btns.add_child(b)
	return b


## c: {id, kg, kg_shown, exact, cm, place, day, hour}
func show_catch(c: Dictionary, record: bool) -> void:
	var id := StringName(c.id)
	var d := FishSpecies.get_data(id)
	_badge.set_species(id)
	var look: Dictionary = d.get("look", {})
	var hs := _header.get_theme_stylebox("panel") as StyleBoxFlat
	var bc: Color = look.get("back", Color(0.2, 0.3, 0.3))
	# fundo do cabeçalho: "água" escura puxando para a cor do peixe, com um degradê de luz
	hs.bg_color = Color(0.08, 0.17, 0.2).lerp(bc.darkened(0.6), 0.3)
	_record.visible = record
	_name.text = String(d.get("name", c.id))
	_sci.text = String(d.get("sci", ""))
	for ch in _stats.get_children():
		ch.queue_free()
	var exact := bool(c.get("exact", false))
	var kg_txt := (_num(float(c.kg), 2) + " kg") if exact else ("~" + _num(float(c.kg_shown)) + " kg")
	_stats.add_child(_stat(kg_txt, "peso" if exact else "peso (a olho)", GOLD if record else TEXT))
	_stats.add_child(_stat(_num(float(c.cm)) + " cm", "comprimento"))
	var ml := FishSpecies.min_length(id)
	var under := ml > 0.0 and float(c.cm) < ml
	var price := FishSpecies.value(id, float(c.kg), 1.0)
	_stats.add_child(_stat("—" if under else "R$ %d" % price, "valor na peixaria", Color(0.6, 0.95, 0.6) if not under else MUTED))
	_warn.visible = under
	_warn_lbl.text = "Abaixo da medida mínima (%d cm) — devolva à água" % int(ml)
	var hh := float(c.hour)
	_where.text = "%s  ·  dia %d, %02d:%02d" % [String(c.place), int(c.day), int(hh), int(fmod(hh, 1.0) * 60.0)]
	for b in _btns.get_children():
		b.queue_free()
	_button("Guardar no cooler", not under, func() -> void: keep_pressed.emit())
	_button("Soltar", under, func() -> void: release_pressed.emit())
	if String(c.id) == "lambari":
		_button("Isca viva", false, func() -> void: bait_pressed.emit())
	# entra deslizando da direita
	visible = true
	modulate.a = 0.0
	var slide := 40.0
	position.x += slide
	if _tw:
		_tw.kill()
	_tw = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_property(self, "modulate:a", 1.0, 0.22)
	_tw.tween_property(self, "position:x", position.x - slide, 0.28)


func hide_card() -> void:
	if _tw:
		_tw.kill()
	visible = false
