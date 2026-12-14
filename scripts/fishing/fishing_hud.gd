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
	_btn_main = _round_btn("FishMain", "ARREMESSAR", Vector2(-300, -300), 170.0, 24)
	_btn_main.button_down.connect(_on_main_down)
	_btn_main.button_up.connect(_on_main_up)
	_btn_reel = _round_btn("FishReel", "RECOLHER\n(segure)", Vector2(-480, -190), 120.0, 18)
	_btn_reel.button_down.connect(func() -> void: fishing.set_reeling(true))
	_btn_reel.button_up.connect(func() -> void: fishing.set_reeling(false))
	_btn_minus = _small_btn("DragMinus", "Fricção −", Vector2(-640, -110))
	_btn_minus.pressed.connect(func() -> void: fishing.set_drag(fishing.drag - 0.1))
	_btn_plus = _small_btn("DragPlus", "Fricção +", Vector2(-480, -60))
	_btn_plus.pressed.connect(func() -> void: fishing.set_drag(fishing.drag + 0.1))
	_btn_setup = _small_btn("Setup", "Montar a vara", Vector2(-640, -110))
	_btn_setup.pressed.connect(func() -> void: Events.rig_requested.emit())
	_btn_exit = _small_btn("Exit", "Guardar a vara", Vector2(-220, -60))
	_btn_exit.pressed.connect(func() -> void:
		if fishing.state == Fishing.St.FIGHT:
			fishing._lose("Cortou a linha", true)
		else:
			fishing.finish(""))
	# briga: vara de lado (pressão lateral) e bombear
	_btn_left = _round_btn("RodLeft", "◀\nVARA", Vector2(0, 0), 110.0, 18)
	_btn_left.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_btn_left.offset_left = 40
	_btn_left.offset_top = -190
	_btn_left.offset_right = 150
	_btn_left.offset_bottom = -80
	_btn_left.button_down.connect(func() -> void: fishing._side_btn = -1.0)
	_btn_left.button_up.connect(func() -> void: fishing._side_btn = 0.0)
	_btn_right = _round_btn("RodRight", "VARA\n▶", Vector2(0, 0), 110.0, 18)
	_btn_right.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_btn_right.offset_left = 170
	_btn_right.offset_top = -190
	_btn_right.offset_right = 280
	_btn_right.offset_bottom = -80
	_btn_right.button_down.connect(func() -> void: fishing._side_btn = 1.0)
	_btn_right.button_up.connect(func() -> void: fishing._side_btn = 0.0)
	_btn_pump = _round_btn("Pump", "BOMBEAR", Vector2(-480, -190), 120.0, 17)
	_btn_pump.pressed.connect(func() -> void: fishing.pump())
	_btn_twitch = _round_btn("Twitch", "TOQUE\nNA ISCA", Vector2(-480, -190), 120.0, 16)
	_btn_twitch.pressed.connect(func() -> void: fishing.twitch())
	_btn_rest = _small_btn("Rest", "Apoiar a vara", Vector2(-640, -110))
	_btn_rest.pressed.connect(func() -> void: fishing.rest_rod())
	_dir_label = _label(Vector2(-200, 160), 22)
	_dir_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_dir_label.position = Vector2(-200, 160)
	_dir_label.size = Vector2(400, 30)
	_dir_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# força do arremesso
	_power = _bar(Vector2(-360, -400), Vector2(240, 16), Color(0.95, 0.8, 0.3))
	# tensão (topo, centro)
	_tension = _bar(Vector2(-200, 70), Vector2(400, 14), Color(0.85, 0.72, 0.4))
	_tension.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_tension.position = Vector2(-200, 70)
	_info = _label(Vector2(-220, 90), 16)
	_info.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_info.position = Vector2(-220, 90)
	_info.size = Vector2(440, 24)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint = _label(Vector2(-300, 130), 20)
	_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_hint.position = Vector2(-300, 130)
	_hint.size = Vector2(600, 30)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_make_card()


func _round_btn(n: String, text: String, from_corner: Vector2, size: float, font: int) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.add_to_group("touch_blocker")
	b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b.offset_left = from_corner.x
	b.offset_top = from_corner.y
	b.offset_right = from_corner.x + size
	b.offset_bottom = from_corner.y + size
	b.add_theme_font_size_override("font_size", font)
	b.add_theme_stylebox_override("normal", UiTheme.box(Color(0.1, 0.2, 0.28, 0.78), int(size * 0.5), Color(0.6, 0.85, 1.0, 0.7), 8.0))
	b.add_theme_stylebox_override("pressed", UiTheme.box(Color(0.25, 0.45, 0.6, 0.9), int(size * 0.5), Color(0.85, 0.95, 1.0), 8.0))
	b.add_theme_stylebox_override("hover", UiTheme.box(Color(0.12, 0.24, 0.32, 0.82), int(size * 0.5), Color(0.6, 0.85, 1.0, 0.8), 8.0))
	_root.add_child(b)
	return b


func _small_btn(n: String, text: String, from_corner: Vector2) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.add_to_group("touch_blocker")
	b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b.offset_left = from_corner.x
	b.offset_top = from_corner.y
	b.offset_right = from_corner.x + 150.0
	b.offset_bottom = from_corner.y + 46.0
	b.add_theme_font_size_override("font_size", 16)
	_root.add_child(b)
	return b


func _bar(pos: Vector2, size: Vector2, col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.max_value = 1.0
	pb.show_percentage = false
	pb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	pb.position = pos
	pb.custom_minimum_size = size
	pb.size = size
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pb.add_theme_stylebox_override("background", UiTheme.box(Color(0, 0, 0, 0.5), 6, Color.TRANSPARENT, 0.0))
	pb.add_theme_stylebox_override("fill", UiTheme.box(col, 6, Color.TRANSPARENT, 0.0))
	_root.add_child(pb)
	return pb


func _label(pos: Vector2, font: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", Color(0.97, 0.95, 0.88))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(l)
	return l


func _make_card() -> void:
	_card = PanelContainer.new()
	_card.name = "CatchCard"
	_card.set_anchors_preset(Control.PRESET_CENTER)
	_card.position = Vector2(-280, -200)
	_card.custom_minimum_size = Vector2(560, 0)
	_card.add_theme_stylebox_override("panel", UiTheme.box(Color(0.06, 0.08, 0.09, 0.88), 14, Color(0.7, 0.85, 0.95, 0.6), 2.0))
	_card.add_to_group("touch_blocker")
	_card.visible = false
	_root.add_child(_card)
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
	_tension.visible = st in [Fishing.St.FIGHT, Fishing.St.LAND]
	_btn_minus.visible = st in [Fishing.St.FIGHT, Fishing.St.LAND]
	_btn_plus.visible = st in [Fishing.St.FIGHT, Fishing.St.LAND]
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
	_hint_t -= delta
	_hint.modulate.a = clampf(_hint_t, 0.0, 1.0)
	_power.value = fishing.power
	if _main_mode == "lure" and not fishing._bite.is_empty():
		_btn_main.text = "FISGAR!"
	elif _main_mode == "lure":
		_btn_main.text = "RECOLHER\n(trabalhar a isca)"
	if _tension.visible:
		var lim := float(fishing.rig.get("break_kg", 5.0))
		var k := clampf(fishing.tension / maxf(lim, 0.1), 0.0, 1.2)
		_tension.value = k
		var hot := k > 0.8
		(_tension.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color(0.92, 0.22, 0.12) if hot else (Color(0.95, 0.7, 0.25) if k > 0.6 else Color(0.5, 0.8, 0.45))
		_info.text = "Linha fora: %.0f m · Fricção %d%% (%.1f kg)" % [fishing.line_out, roundi(fishing.drag * 100.0),
			float(fishing.rig.get("drag_max", 3.0)) * fishing.drag]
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
