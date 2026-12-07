class_name ShopScreen
extends Control
## Tela da loja: à esquerda o que o vendedor tem (toque = comprar), à direita a mochila
## (toque = vender uma unidade por 40% do preço). Moedas no topo.

const SLOT_SIZE := Vector2(104, 112)

var _player: PlayerController
var _shop: Shop
var _title: Label
var _coins: Label
var _weight: Label
var _left_grid: GridContainer
var _right_grid: GridContainer
var _info: Label


func _ready() -> void:
	visible = false
	theme = UiTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	Events.shop_requested.connect(open)


var _craft_btn: Button


func open(shop: Node) -> void:
	_player = get_tree().get_first_node_in_group("player") as PlayerController
	if _player == null or _player.stats.is_dead or not (shop is Shop):
		return
	_shop = shop
	_title.text = _shop.shop_title().to_upper()
	_craft_btn.visible = _shop.kind in ["clothes", "weapons"]
	_info.text = "Toque num item à venda para comprar • toque num item seu para vender"
	if not _player.inventory.changed.is_connected(_refresh):
		_player.inventory.changed.connect(_refresh)
	visible = true
	_refresh()
	Sfx.play_2d(&"bag", -10.0)
	Events.modal_changed.emit(true)


func close() -> void:
	if not visible:
		return
	visible = false
	Events.modal_changed.emit(false)


func is_open() -> bool:
	return visible


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("inventory") or event.is_action_pressed("ui_cancel")):
		close()
		get_viewport().set_input_as_handled()


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.02, 0.74)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(margin)
	var panel := PanelContainer.new()
	margin.add_child(panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	root.add_child(header)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 24)
	_title.add_theme_color_override("font_color", UiTheme.ACCENT)
	header.add_child(_title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_coins = Label.new()
	_coins.name = "Coins"
	_coins.add_theme_font_size_override("font_size", 22)
	_coins.add_theme_color_override("font_color", Color(0.95, 0.8, 0.35))
	header.add_child(_coins)
	_craft_btn = Button.new()
	_craft_btn.name = "CraftButton"
	_craft_btn.text = "Encomendar"
	_craft_btn.custom_minimum_size = Vector2(160, 60)
	_craft_btn.pressed.connect(func() -> void:
		var st := "tailor" if _shop.kind == "clothes" else "smith"
		close()
		Crafting.show_menu(_player, st, func() -> void: Events.shop_requested.emit(_shop)))
	header.add_child(_craft_btn)
	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.icon = load("res://assets/icons/ui/close.svg")
	close_btn.expand_icon = true
	close_btn.custom_minimum_size = Vector2(60, 60)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)
	_info = Label.new()
	_info.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_info.add_theme_font_size_override("font_size", 15)
	root.add_child(_info)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	root.add_child(body)
	_left_grid = _column(body, "À VENDA")[1]
	var sep := VSeparator.new()
	body.add_child(sep)
	var right := _column(body, "SUA MOCHILA (vende por 40%)")
	_weight = right[0]
	_right_grid = right[1]


func _column(parent: Node, caption: String) -> Array:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	parent.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	var t := Label.new()
	t.text = caption
	t.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	t.add_theme_font_size_override("font_size", 15)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	var w := Label.new()
	w.add_theme_font_size_override("font_size", 15)
	top.add_child(w)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	return [w, grid]


func _refresh() -> void:
	if not visible or _player == null or _shop == null:
		return
	var inv := _player.inventory
	var money := inv.count_of(&"coin")
	_coins.text = "%d moedas" % money
	_weight.text = "%.1f / %.0f kg" % [inv.total_weight(), inv.capacity()]
	for c in _left_grid.get_children():
		c.queue_free()
	for e in _shop.stock():
		var d := Items.get_item(e[0])
		if d == null:
			continue
		var price := _shop.buy_price(e[0], e[1])
		var label := d.display_name if e[1] == 1 else "%s x%d" % [d.display_name, e[1]]
		var b := _slot(d, "%s\n%d moedas" % [label, price])
		b.name = "Buy_%s" % e[0]
		b.tooltip_text = d.description
		if price > money:
			b.modulate = Color(1, 1, 1, 0.45)
		b.pressed.connect(_buy.bind(e[0], e[1]))
		_left_grid.add_child(b)
	for c in _right_grid.get_children():
		c.queue_free()
	for i in inv.stacks.size():
		var s := inv.stacks[i]
		var d := s.data()
		if d == null or s.item_id == &"coin":
			continue
		var value := _shop.sell_value(s.item_id, s.durability)
		var name_q := ("%s x%d" % [d.display_name, s.quantity]) if s.quantity > 1 else d.display_name
		var b := _slot(d, "%s\n+%d" % [name_q, value])
		b.name = "Sell_%d" % i
		if value <= 0:
			b.disabled = true
		b.pressed.connect(_sell.bind(i))
		_right_grid.add_child(b)


func _slot(d: ItemData, text: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = SLOT_SIZE
	b.expand_icon = true
	b.icon = d.icon
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_constant_override("icon_max_width", 50)
	b.add_theme_font_size_override("font_size", 12)
	b.clip_text = true
	b.text = text
	return b


func buy(id: StringName, qty := 1) -> bool:
	var err := _shop.buy(_player, id, qty)
	if err != "":
		Events.notify.emit(err)
		return false
	Sfx.play_2d(&"bag", -6.0)
	var d := Items.get_item(id)
	Events.notify.emit("Comprou: %s" % d.display_name)
	_refresh()
	return true


func _buy(id: StringName, qty: int) -> void:
	SaveGame.request("loja")
	buy(id, qty)


func sell_index(index: int) -> int:
	var v := _shop.sell(_player, index)
	if v > 0:
		Sfx.play_2d(&"bag", -8.0)
		_refresh()
	return v


func _sell(index: int) -> void:
	SaveGame.request("loja")
	sell_index(index)
