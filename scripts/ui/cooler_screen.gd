class_name CoolerScreen
extends CanvasLayer
## Tela do cooler (tampa aberta): gelo, água do degelo, temperatura lá dentro e lá fora e cada
## peixe guardado (espécie, peso, tamanho, frescor e quanto vale agora). Pôr gelo (saco da mochila),
## esvaziar a água pelo bujão, limpar um peixe (vira filé), jogar fora o estragado, fechar a tampa.

static var _open: CoolerScreen

var cooler: Cooler
var player: PlayerController
var _head: RichTextLabel
var _list: VBoxContainer


static func open(tree: SceneTree, c: Cooler) -> void:
	if is_instance_valid(_open) or c == null:
		return
	var s := CoolerScreen.new()
	s.cooler = c
	s.player = tree.get_first_node_in_group("player") as PlayerController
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
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 90
	panel.offset_right = -90
	panel.offset_top = 40
	panel.offset_bottom = -40
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.07, 0.09, 0.11, 0.95), 16, Color(0.6, 0.8, 0.95, 0.5), 2.0))
	root.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	_head = RichTextLabel.new()
	_head.bbcode_enabled = true
	_head.fit_content = true
	_head.add_theme_font_size_override("normal_font_size", 18)
	_head.add_theme_font_size_override("bold_font_size", 26)
	vb.add_child(_head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	for e in [["Pôr gelo", _add_ice], ["Esvaziar a água", _drain], ["Fechar a tampa", _close_lid], ["Voltar", close]]:
		var b := Button.new()
		b.text = e[0]
		b.custom_minimum_size = Vector2(170, 54)
		b.pressed.connect(e[1])
		row.add_child(b)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	Events.cooler_changed.connect(_on_changed)
	_refresh()


func _on_changed(c: Node) -> void:
	if c == cooler:
		_refresh()


func close() -> void:
	Events.modal_changed.emit(false)
	_open = null
	queue_free()


func _close_lid() -> void:
	cooler.set_lid(false)
	close()


func _add_ice() -> void:
	if player.inventory.count_of(&"ice_bag") <= 0:
		Events.notify.emit("Sem saco de gelo na mochila (peixaria, mercearia, posto)")
		return
	var put := cooler.add_ice(5.0)
	if put <= 0.0:
		Events.notify.emit("O cooler já está cheio de gelo")
		return
	player.inventory.consume(&"ice_bag", 1)
	Sfx.play_3d(&"ice_pour", cooler.global_position + Vector3.UP * 0.4, -4.0)
	player.play_gesture(&"pour_drink", 1.0)


func _drain() -> void:
	if cooler.melt < 0.1:
		return
	cooler.drain()
	Sfx.play_3d(&"pour", cooler.global_position, -4.0)


func _clean(i: int) -> void:
	var f := cooler.take_fish(i)
	if f.is_empty():
		return
	var fillets := maxi(1, roundi(float(f.kg) * 0.45 / 0.3))
	var n := player.inventory.add_item(&"fish_fillet", fillets, 100.0 * float(f.get("fresh", 1.0)))
	Sfx.play_3d(&"knife_cut", cooler.global_position + Vector3.UP * 0.4, -4.0)
	Events.notify.emit("%s limpo: %d filé(s)" % [FishSpecies.display_name(StringName(f.id)), n])


func _discard(i: int) -> void:
	var f := cooler.take_fish(i)
	if not f.is_empty():
		Events.notify.emit("Jogou fora: %s" % FishSpecies.display_name(StringName(f.id)))


func _refresh() -> void:
	if not is_instance_valid(cooler):
		close()
		return
	var amb := cooler.ambient()
	var ice_bar := int(clampf(cooler.ice / Cooler.ICE_MAX, 0.0, 1.0) * 20.0)
	_head.text = "[b]%s[/b]\nGelo: [color=#bdf]%s[/color] %.1f / %.0f kg   ·   Água do degelo: %.1f L\nDentro: [b]%.1f °C[/b]   ·   Fora: %.0f °C%s   ·   Peixe: %.1f / %.0f kg" % [
		cooler.cooler_name, "█".repeat(ice_bar) + "░".repeat(20 - ice_bar), cooler.ice, Cooler.ICE_MAX, cooler.melt, cooler.temp,
		amb.x, " (sol direto)" if amb.y > 0.4 else "", cooler.fish_kg(), Cooler.FISH_CAP]
	if cooler.ice <= 0.0:
		_head.text += "\n[color=#f98]Sem gelo: os peixes estão esquentando e estragam em poucas horas![/color]"
	for c in _list.get_children():
		c.queue_free()
	if cooler.fish.is_empty():
		var l := Label.new()
		l.text = "Nenhum peixe ainda."
		_list.add_child(l)
	for i in cooler.fish.size():
		var f: Dictionary = cooler.fish[i]
		var fr := float(f.get("fresh", 1.0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_list.add_child(row)
		var l2 := RichTextLabel.new()
		l2.bbcode_enabled = true
		l2.fit_content = true
		l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l2.add_theme_font_size_override("normal_font_size", 17)
		var col := "#9e9" if fr > 0.65 else ("#ed8" if fr > 0.45 else "#f87")
		l2.text = "[b]%s[/b] · %.2f kg · %.0f cm · [color=%s]%s (%d%%)[/color] · R$ %d" % [FishSpecies.display_name(StringName(f.id)),
			float(f.kg), float(f.get("cm", 0.0)), col, Cooler.fresh_label(fr), roundi(fr * 100.0), FishSpecies.value(StringName(f.id), float(f.kg), fr)]
		row.add_child(l2)
		var b1 := Button.new()
		b1.text = "Limpar (filé)"
		b1.custom_minimum_size = Vector2(150, 46)
		b1.pressed.connect(_clean.bind(i))
		row.add_child(b1)
		var b2 := Button.new()
		b2.text = "Jogar fora"
		b2.custom_minimum_size = Vector2(120, 46)
		b2.pressed.connect(_discard.bind(i))
		row.add_child(b2)
