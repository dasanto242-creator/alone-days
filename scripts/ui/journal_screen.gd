class_name JournalScreen
extends CanvasLayer
## Diário de pesca: livro das espécies (as já pescadas com tudo; as que faltam só com a silhueta
## e uma pista de onde vivem), recordes pessoais, histórico das últimas capturas e a carreira
## (nível, fama nas cidades, trabalho do mural, dinheiro, cooler).

static var _open: JournalScreen

var player: PlayerController
var _tabs: Array[Button] = []
var _body: VBoxContainer
var _scroll: ScrollContainer
var _tab := 0


## Ícone desenhado do peixe (cores e formato da espécie). Escuro = ainda não pescado.
class FishIcon extends Control:
	var look := {}
	var known := true

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var shape := String(look.get("shape", "slim"))
		var tall := {"deep": 0.42, "disc": 0.5, "long": 0.2, "cat": 0.26, "slim": 0.3}.get(shape, 0.3) as float
		var base: Color = look.get("base", Color(0.6, 0.6, 0.6)) if known else Color(0.12, 0.14, 0.16)
		var back: Color = look.get("back", base.darkened(0.3)) if known else Color(0.08, 0.09, 0.1)
		var fin: Color = look.get("fin", base) if known else Color(0.1, 0.11, 0.12)
		var c := Vector2(w * 0.46, h * 0.5)
		var bw := w * 0.36
		var bh := h * tall
		var pts := PackedVector2Array()
		for i in 25:
			var a := TAU * i / 24.0
			var x := cos(a)
			var y := sin(a) * (1.0 - 0.25 * maxf(x, 0.0) * 0.0)
			pts.append(c + Vector2(x * bw, y * bh * (0.75 + 0.25 * (1.0 - absf(x)))))
		# cauda
		var tail := PackedVector2Array([c + Vector2(-bw * 0.9, 0), c + Vector2(-bw * 1.35, -bh * 0.9), c + Vector2(-bw * 1.2, 0),
			c + Vector2(-bw * 1.35, bh * 0.9)])
		draw_colored_polygon(tail, fin)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-bw * 0.1, -bh * 0.8), c + Vector2(bw * 0.3, -bh * 1.25),
			c + Vector2(bw * 0.45, -bh * 0.7)]), fin)
		draw_colored_polygon(pts, base)
		var top := PackedVector2Array()
		for i in 13:
			var a := PI + PI * i / 12.0
			top.append(c + Vector2(cos(a) * bw * 0.96, sin(a) * bh * 0.72))
		draw_colored_polygon(top, back)
		if known:
			draw_circle(c + Vector2(bw * 0.68, -bh * 0.18), maxf(h * 0.05, 2.0), Color(0.05, 0.05, 0.05))
			if shape == "cat":
				draw_line(c + Vector2(bw * 0.95, 0), c + Vector2(bw * 1.3, bh * 0.6), back, 2.0)
				draw_line(c + Vector2(bw * 0.95, 0), c + Vector2(bw * 1.3, -bh * 0.4), back, 2.0)
		else:
			draw_string(get_theme_default_font(), c + Vector2(-8, 8), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * 0.4),
				Color(0.5, 0.55, 0.6))


static func open(tree: SceneTree) -> void:
	if is_instance_valid(_open):
		return
	var s := JournalScreen.new()
	s.player = tree.get_first_node_in_group("player") as PlayerController
	tree.current_scene.add_child(s)
	_open = s


func _ready() -> void:
	layer = 41
	Events.modal_changed.emit(true)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.get_theme()
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 60
	panel.offset_right = -60
	panel.offset_top = 30
	panel.offset_bottom = -30
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.08, 0.1, 0.09, 0.96), 16, Color(0.55, 0.75, 0.6, 0.5), 2.0))
	root.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	vb.add_child(head)
	var title := Label.new()
	title.text = "DIÁRIO DE PESCA"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", UiTheme.ACCENT)
	head.add_child(title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var names := ["Espécies", "Recordes", "Histórico", "Carreira"]
	for i in names.size():
		var b := Button.new()
		b.name = "Tab%d" % i
		b.text = names[i]
		b.custom_minimum_size = Vector2(150, 54)
		b.toggle_mode = true
		b.pressed.connect(_show.bind(i))
		head.add_child(b)
		_tabs.append(b)
	var close_b := Button.new()
	close_b.name = "CloseButton"
	close_b.text = "Fechar"
	close_b.custom_minimum_size = Vector2(130, 54)
	close_b.pressed.connect(close)
	head.add_child(close_b)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	_scroll.add_child(_body)
	_show(0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("inventory"):
		close()
		get_viewport().set_input_as_handled()


func close() -> void:
	Events.modal_changed.emit(false)
	_open = null
	queue_free()


func _show(i: int) -> void:
	_tab = i
	for k in _tabs.size():
		_tabs[k].button_pressed = k == i
	for c in _body.get_children():
		c.queue_free()
	_scroll.scroll_vertical = 0
	match i:
		0:
			_species()
		1:
			_records()
		2:
			_history()
		3:
			_career()


func _label(text: String, size := 17, color := Color(0.92, 0.92, 0.88)) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("normal_font_size", size)
	l.add_theme_font_size_override("bold_font_size", size + 2)
	l.add_theme_color_override("default_color", color)
	l.text = text
	return l


func _row(look: Dictionary, known: bool, text: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(1, 1, 1, 0.05), 10, Color.TRANSPARENT, 0))
	_body.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var icon := FishIcon.new()
	icon.look = look
	icon.known = known
	icon.custom_minimum_size = Vector2(130, 70)
	h.add_child(icon)
	h.add_child(_label(text))


func _hours_text(hours: Array) -> String:
	var names := ["madrugada", "manhã", "tarde", "noite"]
	var best: Array = []
	for i in mini(hours.size(), 4):
		if float(hours[i]) >= 0.75:
			best.append(names[i])
	return ", ".join(best) if not best.is_empty() else "qualquer hora"


func _waters_text(w: Dictionary) -> String:
	var ks := w.keys()
	ks.sort_custom(func(a: Variant, b: Variant) -> bool: return float(w[a]) > float(w[b]))
	var out: Array = []
	for k in ks.slice(0, 3):
		if float(w[k]) >= 0.3:
			out.append(String(FishSpecies.WATER_NAMES.get(k, k)))
	return ", ".join(out)


func _species() -> void:
	var ids := FishSpecies.ids()
	_body.add_child(_label("[b]Livro das espécies[/b] — %d de %d descobertas" % [CatchLog.discovered(), ids.size()], 18,
		UiTheme.ACCENT))
	for id in ids:
		var d := FishSpecies.get_data(id)
		var known := CatchLog.species.has(String(id))
		if known:
			var rec: Dictionary = CatchLog.records.get(String(id), {})
			var baits: Array = []
			for b in (d.baits as Dictionary).keys().slice(0, 3):
				baits.append(String(FishingGear.get_gear(b).get("name", b)))
			var ml := FishSpecies.min_length(id)
			_row(d.look, true, "[b]%s[/b]  [i]%s[/i]\n%s\nOnde: %s · Melhor hora: %s · Iscas: %s\nPescados: %d · Recorde: %.2f kg (%.0f cm)%s · Preço: R$ %.0f/kg" % [
				d.name, d.get("sci", ""), d.get("desc", ""), _waters_text(d.water), _hours_text(d.hours), ", ".join(baits),
				int(CatchLog.species[String(id)]), float(rec.get("kg", 0.0)), float(rec.get("cm", 0.0)),
				(" · Medida mínima %d cm" % int(ml)) if ml > 0.0 else "", float(d.price)])
		else:
			var hint := "Dizem que vive em: %s. Aparece mais de %s." % [_waters_text(d.water), _hours_text(d.hours)]
			if d.get("legend", false):
				hint = "Os velhos falam de um peixe enorme no poço mais fundo do rio, que só aparece de noite."
			_row(d.look, false, "[b]???[/b]\n[color=#a0a8a0]%s[/color]" % hint)


func _records() -> void:
	if CatchLog.records.is_empty():
		_body.add_child(_label("Nenhum recorde ainda. Vá pescar!"))
		return
	var ids := CatchLog.records.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool: return float(CatchLog.records[a].kg) > float(CatchLog.records[b].kg))
	_body.add_child(_label("[b]Recordes pessoais[/b] (o maior de cada espécie)", 18, UiTheme.ACCENT))
	for id in ids:
		var r: Dictionary = CatchLog.records[id]
		var d := FishSpecies.get_data(StringName(id))
		_row(d.look, true, "[b]%s — %.2f kg[/b] · %.0f cm\nDia %d, %02dh — %s\nCom %s" % [d.name, float(r.kg), float(r.cm),
			int(r.get("day", 1)), int(r.get("hour", 0.0)), r.get("place", ""), r.get("rig", "")])


func _history() -> void:
	var n := CatchLog.entries.size()
	_body.add_child(_label("[b]Últimas capturas[/b] — %d guardadas, %d soltas, %d escaparam" % [CatchLog.kept_count,
		CatchLog.released_count, CatchLog.lost_count], 18, UiTheme.ACCENT))
	if n == 0:
		_body.add_child(_label("Nada ainda."))
	for i in range(n - 1, maxi(n - 40, 0) - 1, -1):
		var e: Dictionary = CatchLog.entries[i]
		var d := FishSpecies.get_data(StringName(e.id))
		_row(d.look, true, "[b]%s[/b] %.2f kg, %.0f cm%s\nDia %d, %02dh — %s (%s)" % [d.name, float(e.kg), float(e.cm),
			"  [color=#8fd0ff](solto)[/color]" if e.get("released", false) else "", int(e.get("day", 1)), int(e.get("hour", 0.0)),
			e.get("place", ""), FishSpecies.WATER_NAMES.get(e.get("water", ""), e.get("water", ""))])


func _career() -> void:
	var coins := player.inventory.count_of(&"coin") if player else 0
	var lines: Array = []
	lines.append("[b]%s[/b] — nível %d (%d%% para o próximo)" % [CatchLog.title(), CatchLog.level(), roundi(CatchLog.level_progress() * 100.0)])
	lines.append("Dinheiro: R$ %d · Ganho com peixe: R$ %d" % [coins, CatchLog.earned])
	lines.append("Peixes pescados: %d · Espécies: %d de %d" % [CatchLog.total_caught(), CatchLog.discovered(), FishSpecies.ids().size()])
	var job := Quests.objective_text()
	lines.append("Trabalho do mural: %s" % (job if job != "" else "nenhum (aceite encomendas nos murais das cidades)"))
	var c := _cooler()
	if c:
		lines.append("Cooler: %d peixes, %.1f kg de gelo, %.0f °C dentro%s" % [c.fish.size(), c.ice, c.temp,
			" — na caçamba" if c.in_truck else ""])
	lines.append("Montagem da vara: %s" % FishingRig.describe(player.inventory) if player else "")
	_body.add_child(_label("\n".join(lines), 18))
	_body.add_child(_label("\n" + Reputation.summary_text(), 16, Color(0.8, 0.85, 0.8)))


func _cooler() -> Cooler:
	for n in get_tree().get_nodes_in_group("coolers"):
		return n as Cooler
	return null
