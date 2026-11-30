class_name WorldMapScreen
extends Control
## Mapa inteiro (abre tocando no minimapa): terreno, rio, estrada, florestas, montanhas, com
## o jogador e os marcadores. Tocar em qualquer lugar (ou em Fechar) volta ao jogo.

const WORLD := 1024.0
var _player: Node3D
var _tex: Texture2D


func _ready() -> void:
	add_to_group("world_map_screen")
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_tex = load(Minimap.MAP_PATH)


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
	for m in WorldMapMarkers.collect(get_tree()):
		WorldMapMarkers.draw_icon(self, m.kind, _to_map(m.pos, r), 1.4)
	if _player:
		var dir := Vector2(0, -1)
		if _player.has_method("facing"):
			var f: Vector3 = _player.facing()
			dir = Vector2(f.x, f.z)
		WorldMapMarkers.draw_player(self, _to_map(_player.global_position, r), dir, 1.4)


func _to_map(p: Vector3, r: Rect2) -> Vector2:
	return r.position + Vector2((p.x + WORLD * 0.5) / WORLD, (p.z + WORLD * 0.5) / WORLD) * r.size


func _gui_input(event: InputEvent) -> void:
	var tapped := (event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed) \
		or (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed)
	if tapped:
		close()
		accept_event()
