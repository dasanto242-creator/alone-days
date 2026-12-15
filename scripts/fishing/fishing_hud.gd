class_name FishingHud
extends CanvasLayer
## Tela da pescaria: discreta. Botões grandes à direita (o que dá para fazer agora), barra de força
## no arremesso, e na briga só o essencial: tensão da linha (fica vermelha perto de arrebentar),
## metros de linha fora e a fricção. Peixe na mão: cartão com espécie, peso, comprimento, lugar e
## hora, e as escolhas (cooler, soltar, isca viva).

var fishing: Fishing
var _root: Control
var _btn_main: Button      # ARREMESSAR / FISGAR / RECOLHER / TIRAR
var _btn_reel: Button
var _btn_minus: Button
var _btn_plus: Button
var _btn_setup: Button
var _btn_exit: Button
var _btn_left: Button       # vara para a esquerda (segure)
var _btn_right: Button      # vara para a direita (segure)
var _btn_pump: Button       # bombear
var _btn_twitch: Button     # toque na isca artificial
var _btn_rest: Button       # apoiar a vara no suporte
var _dir_label: Label       # para onde o peixe está correndo
var _power: ProgressBar
var _tension: ProgressBar
var _info: Label
var _hint: Label
var _hint_t := 0.0
var _card: PanelContainer
var _card_text: RichTextLabel
var _card_btns: HBoxContainer
var _main_mode := ""


func _ready() -> void:
	layer = 30
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiTheme.get_theme()
	add_child(_root)
	# tudo fica dentro da área segura (entalhe da câmera, bordas arredondadas, barra de gestos)
	_safe = Control.new()
	_safe.name = "Safe"
	_safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_safe)
	_build_top()
	# grupo da direita (medidas a partir do canto inferior direito da área segura)
	_btn_main = _round_btn("FishMain", "ARREMESSAR", Vector2(-190, -200), 170.0, 22)
	_btn_main.button_down.connect(_on_main_down)
	_btn_main.button_up.connect(_on_main_up)
	_btn_reel = _round_btn("FishReel", "RECOLHER\n(segure)", Vector2(-340, -150), 124.0, 17)
	_btn_reel.button_down.connect(func() -> void: fishing.set_reeling(true))
	_btn_reel.button_up.connect(func() -> void: fishing.set_reeling(false))
	_btn_pump = _round_btn("Pump", "BOMBEAR", Vector2(-340, -150), 124.0, 17)
	_btn_pump.pressed.connect(func() -> void: fishing.pump())
	_btn_twitch = _round_btn("Twitch", "TOQUE\nNA ISCA", Vector2(-340, -150), 124.0, 16)
	_btn_twitch.pressed.connect(func() -> void: fishing.twitch())
	# força do arremesso: logo acima do botão principal
	_power = _bar_at(Vector2(-200, -238), Vector2(190, 18), Color(0.95, 0.8, 0.3))
	# linha de baixo: fricção (− valor +)
	_drag_row = HBoxContainer.new()
	_drag_row.name = "DragRow"
	_drag_row.add_theme_constant_override("separation", 8)
	_place_br(_drag_row, Vector2(-720, -84), Vector2(360, 52))
	_btn_minus = _row_btn(_drag_row, "DragMinus", "Fricção −")
	_btn_minus.pressed.connect(func() -> void: fishing.set_drag(fishing.drag - 0.1))
	_drag_label = Label.new()
	_drag_label.custom_minimum_size = Vector2(70, 0)
	_drag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drag_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_drag_label.add_theme_font_size_override("font_size", 18)
	_drag_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_drag_label.add_theme_constant_override("outline_size", 6)
	_drag_row.add_child(_drag_label)
	_btn_plus = _row_btn(_drag_row, "DragPlus", "Fricção +")
	_btn_plus.pressed.connect(func() -> void: fishing.set_drag(fishing.drag + 0.1))
	# linha de cima: montar/apoiar e guardar/cortar
	_act_row = HBoxContainer.new()
	_act_row.name = "ActRow"
	_act_row.add_theme_constant_override("separation", 8)
	_act_row.alignment = BoxContainer.ALIGNMENT_END
	_place_br(_act_row, Vector2(-720, -146), Vector2(360, 52))
	_btn_setup = _row_btn(_act_row, "Setup", "Montar a vara")
	_btn_setup.pressed.connect(func() -> void: Events.rig_requested.emit())
	_btn_rest = _row_btn(_act_row, "Rest", "Apoiar a vara")
	_btn_rest.pressed.connect(func() -> void: fishing.rest_rod())
	_btn_exit = _row_btn(_act_row, "Exit", "Guardar a vara")
	_btn_exit.pressed.connect(func() -> void:
		if fishing.state == Fishing.St.FIGHT:
			fishing._lose("Cortou a linha", true)
		else:
			fishing.finish(""))
	# esquerda: vara de lado (pressão lateral) na briga
	_btn_left = _round_btn("RodLeft", "◀\nVARA", Vector2(0, 0), 110.0, 18)
	_place_bl(_btn_left, Vector2(36, -196), Vector2(110, 110))
	_btn_left.button_down.connect(func() -> void: fishing._side_btn = -1.0)
	_btn_left.button_up.connect(func() -> void: fishing._side_btn = 0.0)
	_btn_right = _round_btn("RodRight", "VARA\n▶", Vector2(0, 0), 110.0, 18)
	_place_bl(_btn_right, Vector2(164, -196), Vector2(110, 110))
	_btn_right.button_down.connect(func() -> void: fishing._side_btn = 1.0)
	_btn_right.button_up.connect(func() -> void: fishing._side_btn = 0.0)
	_make_card()
	get_viewport().size_changed.connect(_layout)
	_layout()


var _safe: Control
var _top: PanelContainer
var _top_box: VBoxContainer
var _tension_row: HBoxContainer
var _tension_val: Label
var _drag_row: HBoxContainer
var _drag_label: Label
var _act_row: HBoxContainer


## Painel do topo (centro): tensão da linha com o valor em kg, linha/fricção, direção do peixe e
## a dica. Largura acompanha a tela; textos longos quebram ou ganham "…" — nunca saem da tela.
func _build_top() -> void:
	_top = PanelContainer.new()
	_top.name = "TopPanel"
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_theme_stylebox_override("panel", UiTheme.box(Color(0.03, 0.05, 0.06, 0.55), 12, Color.TRANSPARENT, 0.0))
	_safe.add_child(_top)
	_top_box = VBoxContainer.new()
	_top_box.add_theme_constant_override("separation", 4)
	_top.add_child(_top_box)
	_tension_row = HBoxContainer.new()
	_tension_row.add_theme_constant_override("separation", 10)
	_top_box.add_child(_tension_row)
	var tl := _plain_label(17)
	tl.text = "Tensão"
	_tension_row.add_child(tl)
	_tension = ProgressBar.new()
	_tension.max_value = 1.0
	_tension.show_percentage = false
	_tension.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tension.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tension.custom_minimum_size = Vector2(80, 16)
	_tension.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tension.add_theme_stylebox_override("background", UiTheme.box(Color(0, 0, 0, 0.5), 6, Color.TRANSPARENT, 0.0))
	_tension.add_theme_stylebox_override("fill", UiTheme.box(Color(0.5, 0.8, 0.45), 6, Color.TRANSPARENT, 0.0))
	_tension_row.add_child(_tension)
	_tension_val = _plain_label(17)
	_tension_val.custom_minimum_size = Vector2(118, 0)
	_tension_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tension_row.add_child(_tension_val)
	_info = _plain_label(16)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_info.clip_text = true
	_top_box.add_child(_info)
	_dir_label = _plain_label(20)
	_dir_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dir_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_dir_label.clip_text = true
	_top_box.add_child(_dir_label)
	_hint = _plain_label(18)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.max_lines_visible = 2
	_top_box.add_child(_hint)


func _plain_label(font: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", Color(0.97, 0.95, 0.88))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Margens da área segura + folga, e o painel do topo abaixo do painel de desempenho (se aberto).
func _layout() -> void:
	var m := UiTheme.safe_margins(get_viewport())
	_safe.offset_left = m.x
	_safe.offset_top = m.y
	_safe.offset_right = -m.z
	_safe.offset_bottom = -m.w
	var w := _safe.size.x if _safe.size.x > 0.0 else get_viewport().get_visible_rect().size.x - m.x - m.z
	var pw := clampf(w * 0.5, 340.0, 640.0)
	pw = minf(pw, w - 24.0)
	_top.anchor_left = 0.5
	_top.anchor_right = 0.5
	_top.anchor_top = 0.0
	_top.anchor_bottom = 0.0
	_top.offset_left = -pw * 0.5
	_top.offset_right = pw * 0.5
	_top.offset_top = _top_y()
	_top.offset_bottom = _top.offset_top
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = 0.5
	_card.anchor_bottom = 0.5
	var cw := minf(560.0, w - 24.0)
	_card.custom_minimum_size = Vector2(cw, 0)
	_card_text.custom_minimum_size = Vector2(cw - 40.0, 0)
	_card.offset_left = -cw * 0.5
	_card.offset_right = cw * 0.5
	_card.offset_top = -200.0
	_card.offset_bottom = -200.0
	_card.grow_vertical = Control.GROW_DIRECTION_END
	# tela estreita (4:3, celular dobrável): os botões de fricção sobem para não encostar nos da vara
	var narrow := w < 1060.0
	_place_br(_drag_row, Vector2(-720, -84) if not narrow else Vector2(-360, -262), Vector2(360, 52))
	_place_br(_act_row, Vector2(-720, -146) if not narrow else Vector2(-360, -324), Vector2(360, 52))


## Topo do painel: embaixo do painel de desempenho quando ele está aberto (não se cobrem).
func _top_y() -> float:
	var perf := get_tree().current_scene.find_child("PerformanceOverlay", true, false) as Control if get_tree().current_scene else null
	if perf and perf.is_visible_in_tree():
		return perf.get_global_rect().end.y - UiTheme.safe_margins(get_viewport()).y + 8.0
	return 10.0


func _place_br(c: Control, from_corner: Vector2, size: Vector2) -> void:
	if c.get_parent() == null:
		_safe.add_child(c)
	c.anchor_left = 1.0
	c.anchor_right = 1.0
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = from_corner.x
	c.offset_top = from_corner.y
	c.offset_right = from_corner.x + size.x
	c.offset_bottom = from_corner.y + size.y


func _place_bl(c: Control, from_corner: Vector2, size: Vector2) -> void:
	c.anchor_left = 0.0
	c.anchor_right = 0.0
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = from_corner.x
	c.offset_top = from_corner.y
	c.offset_right = from_corner.x + size.x
	c.offset_bottom = from_corner.y + size.y


func _row_btn(row: HBoxContainer, n: String, text: String) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.add_to_group("touch_blocker")
	b.custom_minimum_size = Vector2(130, 50)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.add_theme_font_size_override("font_size", 16)
	row.add_child(b)
	return b


func _bar_at(from_corner: Vector2, size: Vector2, col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.max_value = 1.0
	pb.show_percentage = false
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pb.add_theme_stylebox_override("background", UiTheme.box(Color(0, 0, 0, 0.5), 6, Color.TRANSPARENT, 0.0))
	pb.add_theme_stylebox_override("fill", UiTheme.box(col, 6, Color.TRANSPARENT, 0.0))
	_place_br(pb, from_corner, size)
	return pb


func _round_btn(n: String, text: String, from_corner: Vector2, size: float, font: int) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.add_to_group("touch_blocker")
	b.add_theme_font_size_override("font_size", font)
	b.add_theme_stylebox_override("normal", UiTheme.box(Color(0.1, 0.2, 0.28, 0.78), int(size * 0.5), Color(0.6, 0.85, 1.0, 0.7), 8.0))
	b.add_theme_stylebox_override("pressed", UiTheme.box(Color(0.25, 0.45, 0.6, 0.9), int(size * 0.5), Color(0.85, 0.95, 1.0), 8.0))
	b.add_theme_stylebox_override("hover", UiTheme.box(Color(0.12, 0.24, 0.32, 0.82), int(size * 0.5), Color(0.6, 0.85, 1.0, 0.8), 8.0))
	_place_br(b, from_corner, Vector2(size, size))
	return b


func _make_card() -> void:
	_card = PanelContainer.new()
	_card.name = "CatchCard"
	_card.custom_minimum_size = Vector2(560, 0)
	_card.add_theme_stylebox_override("panel", UiTheme.box(Color(0.06, 0.08, 0.09, 0.88), 14, Color(0.7, 0.85, 0.95, 0.6), 2.0))
	_card.add_to_group("touch_blocker")
	_card.visible = false
	_safe.add_child(_card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_card.add_child(vb)
	_card_text = RichTextLabel.new()
	_card_text.bbcode_enabled = true
	_card_text.fit_content = true
	_card_text.scroll_active = false
	_card_text.custom_minimum_size = Vector2(520, 0)
	_card_text.add_theme_font_size_override("normal_font_size", 18)
	_card_text.add_theme_font_size_override("bold_font_size", 26)
	vb.add_child(_card_text)
	_card_btns = HBoxContainer.new()
	_card_btns.add_theme_constant_override("separation", 10)
	_card_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(_card_btns)


func on_state(s: int) -> void:
	var st := s as Fishing.St
	_power.visible = st == Fishing.St.READY
	_tension_row.visible = st in [Fishing.St.FIGHT, Fishing.St.LAND]
	_drag_row.visible = st in [Fishing.St.WAIT, Fishing.St.LURE, Fishing.St.FIGHT, Fishing.St.LAND]
	_btn_setup.visible = st == Fishing.St.READY
	_btn_reel.visible = st in [Fishing.St.WAIT, Fishing.St.FIGHT, Fishing.St.LAND]
	_btn_main.visible = st in [Fishing.St.READY, Fishing.St.WAIT, Fishing.St.LURE, Fishing.St.FIGHT, Fishing.St.LAND]
	_btn_exit.visible = st != Fishing.St.HOLD and st != Fishing.St.CAST
	var fighting := st in [Fishing.St.FIGHT, Fishing.St.LAND]
	_btn_left.visible = fighting
	_btn_right.visible = fighting
	_btn_pump.visible = st == Fishing.St.FIGHT
	_btn_twitch.visible = st == Fishing.St.LURE
	_btn_rest.visible = st == Fishing.St.WAIT and FishingRig.terminal in ["bottom", "float"]
	_dir_label.visible = st == Fishing.St.FIGHT
	if not fighting:
		fishing._side_btn = 0.0
	_btn_exit.text = "Cortar a linha" if st == Fishing.St.FIGHT else "Guardar a vara"
	match st:
		Fishing.St.READY:
			_main_mode = "cast"
			_btn_main.text = "ARREMESSAR\n(segure)"
			hint("Mire com a câmera · segure e solte no ponto")
		Fishing.St.WAIT:
			_main_mode = "hook"
			_btn_main.text = "FISGAR!"
			hint("Olho na boia..." if FishingRig.terminal == "float" else "Olho na ponta da vara (e no guizo)...")
		Fishing.St.LURE:
			_main_mode = "lure"
			_btn_main.text = "RECOLHER\n(trabalhar a isca)"
			hint("Recolha, dê toques e pausas na isca · ataque: FISGAR")
		Fishing.St.FIGHT:
			_main_mode = "reel"
			_btn_main.text = "RECOLHER\n(segure)"
			_btn_reel.visible = false
			hint("Peixe na linha! Vara para o lado contrário da corrida · BOMBEAR e recolher")
		Fishing.St.LAND:
			_main_mode = "land"
			_btn_main.text = "TIRAR DA\nÁGUA"
		Fishing.St.HOLD:
			_main_mode = ""


func _on_main_down() -> void:
	match _main_mode:
		"cast":
			fishing.begin_charge()
		"hook":
			fishing.hook_set()
		"lure", "reel":
			if _main_mode == "lure" and not fishing._bite.is_empty():
				fishing.hook_set()
			else:
				fishing.set_reeling(true)
		"land":
			fishing.land_fish()


func _on_main_up() -> void:
	match _main_mode:
		"cast":
			fishing.release_cast()
		"lure", "reel":
			fishing.set_reeling(false)


func hint(t: String) -> void:
	_hint.text = t
	_hint_t = 4.0


func _process(delta: float) -> void:
	if fishing == null:
		return
	if not _tension_row.visible and fishing.state not in [Fishing.St.WAIT, Fishing.St.LURE]:
		_dir_label.text = ""
	_hint_t -= delta
	_hint.modulate.a = clampf(_hint_t, 0.0, 1.0)
	_power.value = fishing.power
	if _main_mode == "lure" and not fishing._bite.is_empty():
		_btn_main.text = "FISGAR!"
	elif _main_mode == "lure":
		_btn_main.text = "RECOLHER\n(trabalhar a isca)"
	_drag_label.text = "%d%%" % roundi(fishing.drag * 100.0)
	_top.visible = _tension_row.visible or _info.visible or _hint.modulate.a > 0.02 or _dir_label.text != ""
	if _top.visible:
		var ty := _top_y()
		if absf(ty - _top.offset_top) > 1.0:
			_top.offset_top = ty
			_top.offset_bottom = ty
	if _tension_row.visible:
		var lim := float(fishing.rig.get("break_kg", 5.0))
		var k := clampf(fishing.tension / maxf(lim, 0.1), 0.0, 1.2)
		_tension.value = k
		_tension_val.text = "%.1f / %.1f kg" % [fishing.tension, lim]
		var hot := k > 0.8
		(_tension.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color(0.92, 0.22, 0.12) if hot else (Color(0.95, 0.7, 0.25) if k > 0.6 else Color(0.5, 0.8, 0.45))
		_info.text = "Linha fora %.0f m  ·  Fricção %.1f kg" % [fishing.line_out, float(fishing.rig.get("drag_max", 3.0)) * fishing.drag]
		_info.visible = true
		# para onde ele corre (e para que lado puxar)
		var lat := float(fishing.fish.get("lateral", 0.0))
		var mode := String(fishing.fish.get("mode", ""))
		if mode == "run" and absf(lat) > 0.35:
			var good := (lat > 0.0 and fishing.rod_side < -0.3) or (lat < 0.0 and fishing.rod_side > 0.3)
			_dir_label.text = ("◀◀ correndo" if lat < 0.0 else "correndo ▶▶") + ("  ✓ virando a cabeça" if good else "  — puxe para o outro lado")
			_dir_label.modulate = Color(0.6, 1.0, 0.6) if good else Color(1.0, 0.85, 0.5)
		elif mode == "jump":
			_dir_label.text = "SALTOU! Pare de recolher"
			_dir_label.modulate = Color(1.0, 0.6, 0.4)
		elif mode == "dive":
			_dir_label.text = "Mergulhando — bombeie para tirar do fundo"
			_dir_label.modulate = Color(0.7, 0.85, 1.0)
		elif mode == "tired":
			_dir_label.text = "Cansado — recolha!"
			_dir_label.modulate = Color(0.6, 1.0, 0.6)
		else:
			_dir_label.text = ""
		if fishing._pump_t >= 0.0 and fishing._pump_t < 0.9:
			_btn_pump.modulate = Color(0.6, 1.0, 0.6)
		else:
			_btn_pump.modulate = Color(1, 1, 1)
	elif fishing.state in [Fishing.St.WAIT, Fishing.St.LURE]:
		_info.text = "%s · %.0f m" % [FishSpecies.WATER_NAMES.get(fishing.water, "água").capitalize(), fishing.line_out]
		if fishing.state == Fishing.St.LURE and fishing.lure_action > 0.3:
			_info.text += " · isca viva na água!"
		_info.visible = true
	else:
		_info.visible = false


func show_catch(c: Dictionary) -> void:
	var d := FishSpecies.get_data(StringName(c.id))
	var best: Dictionary = CatchLog.records.get(String(c.id), {})
	var rec := not best.is_empty() and is_equal_approx(float(best.get("kg", -1.0)), float(c.kg))
	var kg_txt := ("%.2f kg" % float(c.kg)) if bool(c.get("exact", false)) else ("~%.1f kg (sem balança)" % float(c.kg_shown))
	var ml := FishSpecies.min_length(StringName(c.id))
	var under := ml > 0.0 and float(c.cm) < ml
	var hh := float(c.hour)
	_card_text.text = "[b]%s[/b]   [i]%s[/i]\n%s · %.1f cm%s\n%s · dia %d, %02d:%02d\n%s%s" % [
		String(d.get("name", c.id)), String(d.get("sci", "")), kg_txt, float(c.cm),
		("  [color=#ffd060]★ recorde pessoal[/color]" if rec else ""), String(c.place), int(c.day), int(hh),
		int(fmod(hh, 1.0) * 60.0), ("[color=#ff8a6a]Abaixo da medida mínima (%d cm): solte![/color]\n" % int(ml)) if under else "",
		"Valor estimado na peixaria: R$ %d" % FishSpecies.value(StringName(c.id), float(c.kg), 1.0) if not under else ""]
	for b in _card_btns.get_children():
		b.queue_free()
	_card_btn("Guardar no cooler", func() -> void: fishing.keep_fish())
	_card_btn("Soltar", func() -> void: fishing.release_fish())
	if String(c.id) == "lambari":
		_card_btn("Isca viva", func() -> void: fishing.make_livebait())
	_card.visible = true
	Sfx.play_2d(&"fish_flop", -8.0)


func _card_btn(t: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(160, 56)
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(cb)
	_card_btns.add_child(b)


func hide_catch() -> void:
	_card.visible = false
