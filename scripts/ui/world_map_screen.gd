class_name WorldMapScreen
extends Control
## Mapa inteiro (abre tocando no minimapa): terreno, rio, estrada, florestas, montanhas, com
## o jogador e os marcadores. Tocar em qualquer lugar (ou em Fechar) volta ao jogo.

const WORLD := 2304.0
var _player: Node3D
var _tex: Texture2D
var _hunt: HuntingMapView


func _ready() -> void:
	add_to_group("world_map_screen")
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_tex = load(Minimap.MAP_PATH)


func _exit_tree() -> void:
	if _hunt:
		_hunt.free()


func open() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node3D
	visible = true
	Events.modal_changed.emit(true)
	queue_redraw()


func close() -> void:
	visible = false
	Events.modal_changed.emit(false)


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _map_rect() -> Rect2:
	var side := minf(size.x, size.y) - 40.0
	return Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.03, 0.03, 0.82))
	var r := _map_rect()
	draw_rect(r.grow(4.0), Color(0.55, 0.48, 0.34))
	draw_texture_rect(_tex, r, false)
	var font := ThemeDB.fallback_font
	draw_string(font, r.position + Vector2(10, 28), "N ↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.95, 0.9, 0.7))
	draw_string(font, Vector2(r.end.x - 230, r.position.y + 28), "Toque para fechar", HORIZONTAL_ALIGNMENT_LEFT,
		-1, 18, Color(0.9, 0.88, 0.8, 0.9))
	_draw_labels(r, font)
	# com o mapa de caça na bolsa: as regiões de caça, os lendários e a pesca aparecem aqui também
	var pc := _player as PlayerController
	if pc and pc.inventory.count_of(&"hunting_map") > 0:
		if _hunt == null:
			_hunt = HuntingMapView.new()
			_hunt.paper = false
		_hunt.draw_overlay(self, r, font, 0.85)
	for m in WorldMapMarkers.collect(get_tree()):
		WorldMapMarkers.draw_icon(self, m.kind, _to_map(m.pos, r), 1.4)
	if _player:
		var dir := Vector2(0, -1)
		if _player.has_method("facing"):
			var f: Vector3 = _player.facing()
			dir = Vector2(f.x, f.z)
		WorldMapMarkers.draw_player(self, _to_map(_player.global_position, r), dir, 1.4)


## Nomes das vilas, da cidade, das ruínas e das cavernas.
func _draw_labels(r: Rect2, font: Font) -> void:
	for n in get_tree().get_nodes_in_group("map_labels"):
		var node := n as Node3D
		var text := ""
		var kind := ""
		if node.has_method("map_kind"):
			kind = node.map_kind()
		else:
			kind = String(node.get_meta("map_kind", ""))
		if node.get("place_name"):
			text = node.get("place_name")
		elif node.get("cave_name") != null:
			text = node.get("cave_name")
		else:
			text = String(node.get_meta("label", ""))
		if text == "":
			continue
		var at := _to_map(node.global_position, r)
		var fs: int = {"city": 22, "village": 18, "hamlet": 15}.get(kind, 13)
		var col := Color(1.0, 0.96, 0.82)
		if kind == "cave":
			col = Color(0.85, 0.82, 0.95)
			var tri := PackedVector2Array([at + Vector2(0, -6), at + Vector2(7, 5), at + Vector2(-7, 5)])
			draw_colored_polygon(tri, Color(0.12, 0.1, 0.1))
			draw_polyline(tri + PackedVector2Array([tri[0]]), Color(0.85, 0.82, 0.95), 1.5)
		elif kind == "ruin":
			col = Color(0.88, 0.84, 0.74)
			draw_rect(Rect2(at - Vector2(4, 4), Vector2(8, 8)), Color(0.4, 0.38, 0.34))
		elif kind == "home":
			col = Color(1.0, 0.86, 0.5)
			fs = 16
			draw_rect(Rect2(at - Vector2(5, 2), Vector2(10, 8)), Color(0.95, 0.8, 0.45))
			draw_colored_polygon(PackedVector2Array([at + Vector2(-7, -2), at + Vector2(0, -9), at + Vector2(7, -2)]), Color(0.6, 0.25, 0.15))
		elif kind == "farm":
			col = Color(0.8, 0.92, 0.6)
			fs = 14
			draw_rect(Rect2(at - Vector2(6, 5), Vector2(12, 10)), Color(0.42, 0.55, 0.22))
			for k in 3:
				draw_line(at + Vector2(-5, -3 + k * 3), at + Vector2(5, -3 + k * 3), Color(0.55, 0.38, 0.2), 1.5)
			draw_rect(Rect2(at - Vector2(6, 5), Vector2(12, 10)), Color(0, 0, 0, 0.6), false, 1.0)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := at + Vector2(-w * 0.5, -10.0)
		for o: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_string(font, pos + o * 1.5, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.8))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _to_map(p: Vector3, r: Rect2) -> Vector2:
	return r.position + Vector2((p.x + WORLD * 0.5) / WORLD, (p.z + WORLD * 0.5) / WORLD) * r.size


func _gui_input(event: InputEvent) -> void:
	var tapped := (event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed) \
		or (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed)
	if tapped:
		close()
		accept_event()
