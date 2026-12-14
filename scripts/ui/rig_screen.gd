class_name RigScreen
extends CanvasLayer
## "Montar a vara": escolhe, com o que tem na mochila, a vara (vai para as costas), o molinete ou
## carretilha, a linha, o anzol, como pescar (boia na profundidade escolhida, fundo com chumbada ou
## isca artificial), a boia, a isca e o empate de aço. Mostra o que a montagem faz (alcance,
## linha aguenta, fricção máxima, sensibilidade, profundidade) e o que está faltando.

static var _open: RigScreen

var player: PlayerController
var _list: VBoxContainer
var _stats: RichTextLabel


static func open(tree: SceneTree) -> void:
	if is_instance_valid(_open):
		return
	var p := tree.get_first_node_in_group("player") as PlayerController
	if p == null:
		return
	var s := RigScreen.new()
	s.player = p
	tree.current_scene.add_child(s)
	_open = s


func _ready() -> void:
	layer = 40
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
	panel.offset_top = 40
	panel.offset_bottom = -40
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.07, 0.09, 0.1, 0.95), 16, Color(0.6, 0.8, 0.9, 0.5), 2.0))
	root.add_child(panel)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 20)
	panel.add_child(hb)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hb.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(380, 0)
	right.add_theme_constant_override("separation", 10)
	hb.add_child(right)
	var title := Label.new()
	title.text = "Montar a vara"
	title.add_theme_font_size_override("font_size", 28)
	right.add_child(title)
	_stats = RichTextLabel.new()
	_stats.bbcode_enabled = true
	_stats.fit_content = true
	_stats.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats.add_theme_font_size_override("normal_font_size", 17)
	right.add_child(_stats)
	var guide := Button.new()
	guide.text = "Como pescar"
	guide.custom_minimum_size = Vector2(0, 52)
	guide.pressed.connect(func() -> void: Events.note_requested.emit("Como pescar", Fishing.GUIDE))
	right.add_child(guide)
	var close_b := Button.new()
	close_b.name = "CloseButton"
	close_b.text = "Pronto"
	close_b.custom_minimum_size = Vector2(0, 60)
	close_b.pressed.connect(close)
	right.add_child(close_b)
	_refresh()


func close() -> void:
	Events.modal_changed.emit(false)
	if is_instance_valid(Fishing.current):
		Fishing.current.rig = FishingRig.stats(player.inventory)
	_open = null
	queue_free()


func _section(t: String) -> HFlowContainer:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 19)
	l.add_theme_color_override("font_color", Color(0.75, 0.88, 0.95))
	_list.add_child(l)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	_list.add_child(flow)
	return flow


func _choice(flow: Container, text: String, on: bool, cb: Callable, enabled := true) -> void:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = on
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(0, 48)
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(func() -> void:
		cb.call()
		_refresh())
	flow.add_child(b)


func _owned(kind: String) -> Array:
	var out := []
	for id in FishingGear.ids_of_kind(kind):
		if player.inventory.count_of(id) > 0 or (kind == "rod" and FishingRig.rod_id(player.inventory) == id):
			out.append(id)
	return out


func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	var inv := player.inventory
	var rod := FishingRig.rod_id(inv)
	var f := _section("Vara")
	for id in _owned("rod"):
		var g := FishingGear.get_gear(id)
		_choice(f, String(g.name), id == rod, func() -> void:
			var i := inv.index_of(id)
			if i >= 0:
				inv.equip(i))
	if rod == &"":
		var l := Label.new()
		l.text = "Sem vara: compre uma na loja de pesca."
		f.add_child(l)
	var rg := FishingGear.get_gear(rod)
	if String(rg.get("reel", "")) != "":
		f = _section("Molinete / carretilha (esta vara pede %s)" % ("carretilha" if String(rg.reel) == "caster" else "molinete"))
		for id in _owned("reel"):
			var g2 := FishingGear.get_gear(id)
			_choice(f, "%s · %.0f kg" % [g2.name, float(g2.drag)], id == FishingRig.reel, func() -> void: FishingRig.reel = id,
				String(g2.type) == String(rg.reel))
	f = _section("Linha")
	for id in _owned("line"):
		var g3 := FishingGear.get_gear(id)
		var dur := 100.0
		var li := inv.index_of(id)
		if li >= 0:
			dur = inv.stacks[li].durability
		_choice(f, "%s (%d%%)" % [g3.name, roundi(dur)], id == FishingRig.line, func() -> void: FishingRig.line = id)
	f = _section("Como pescar")
	_choice(f, "Boia", FishingRig.terminal == "float", func() -> void:
		FishingRig.terminal = "float"
		if FishingGear.kind_of(FishingRig.bait) == "lure":
			FishingRig.bait = _first_bait())
	_choice(f, "Fundo (chumbada)", FishingRig.terminal == "bottom", func() -> void:
		FishingRig.terminal = "bottom"
		if FishingGear.kind_of(FishingRig.bait) == "lure":
			FishingRig.bait = _first_bait())
	_choice(f, "Isca artificial", FishingRig.terminal == "lure", func() -> void:
		FishingRig.terminal = "lure"
		var lures := _owned("lure")
		if not lures.is_empty() and FishingGear.kind_of(FishingRig.bait) != "lure":
			FishingRig.bait = lures[0], not _owned("lure").is_empty())
	if FishingRig.terminal == "float":
		f = _section("Boia e profundidade da isca: %.1f m" % FishingRig.depth)
		for id in _owned("float"):
			_choice(f, String(FishingGear.get_gear(id).name), id == FishingRig.float_id, func() -> void: FishingRig.float_id = id)
		_choice(f, "− raso", false, func() -> void: FishingRig.depth = clampf(FishingRig.depth - 0.3, 0.3, 4.0))
		_choice(f, "+ fundo", false, func() -> void: FishingRig.depth = clampf(FishingRig.depth + 0.3, 0.3, 4.0))
	if FishingRig.terminal != "lure":
		f = _section("Anzol")
		for id in _owned("hook"):
			_choice(f, "%s (%d)" % [FishingGear.get_gear(id).name, inv.count_of(id)], id == FishingRig.hook, func() -> void: FishingRig.hook = id)
		f = _section("Isca natural")
		for id in _owned("bait"):
			_choice(f, "%s (%d)" % [FishingGear.get_gear(id).name, inv.count_of(id)], id == FishingRig.bait, func() -> void: FishingRig.bait = id)
	else:
		f = _section("Isca artificial")
		for id in _owned("lure"):
			_choice(f, String(FishingGear.get_gear(id).name), id == FishingRig.bait, func() -> void: FishingRig.bait = id)
	f = _section("Empate de aço (contra dentes)")
	_choice(f, "Com empate (%d)" % inv.count_of(&"leader_steel"), FishingRig.leader, func() -> void: FishingRig.leader = not FishingRig.leader,
		inv.count_of(&"leader_steel") > 0 or FishingRig.leader)
	_update_stats()


func _first_bait() -> StringName:
	var b := _owned("bait")
	return b[0] if not b.is_empty() else &"worm"


func _update_stats() -> void:
	var inv := player.inventory
	var miss := FishingRig.missing(inv)
	if FishingRig.leader and inv.count_of(&"leader_steel") <= 0:
		FishingRig.leader = false
	var st := FishingRig.stats(inv)
	var txt := "[color=#9fd]%s[/color]\n\n" % FishingRig.describe(inv)
	txt += "Alcance: até %.0f m\nPrecisão: %d%%\nLinha aguenta: %.1f kg (anzol %.0f kg)\nFricção máxima: %.1f kg\nSensibilidade: %d%%\nIsca trabalha: %s\nLinha visível: %s\n" % [
		float(st.cast_max), roundi(float(st.accuracy) * 100.0), float(st.line_kg), float(st.hook_kg), float(st.drag_max),
		roundi(float(st.sens) * 100.0), {"top": "na superfície", "mid": "a meia-água", "bottom": "no fundo"}.get(String(st.depth_band), ""),
		"pouco" if float(st.vis) < 0.5 else ("média" if float(st.vis) < 0.8 else "muito (peixe desconfiado foge)")]
	var bait := FishingRig.bait
	var likes: Array = []
	for id in FishSpecies.DATA:
		var d: Dictionary = FishSpecies.DATA[id]
		if float((d.baits as Dictionary).get(bait, 0.0)) >= 0.7 and CatchLog.species.has(String(id)):
			likes.append(String(d.name))
	if not likes.is_empty():
		txt += "\nEssa isca já pegou: %s" % ", ".join(likes)
	if miss != "":
		txt += "\n\n[color=#f98]Falta: %s[/color]" % miss
	else:
		txt += "\n\n[color=#9e9]Pronta para pescar.[/color]"
	_stats.text = txt
