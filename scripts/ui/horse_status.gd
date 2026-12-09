extends Control
## Condição do cavalo (v0.7), pequena, embaixo dos indicadores: só aparece montado ou com o seu
## cavalo pertinho. Nome + vínculo (4 ferraduras) e três tracinhos: fôlego, fome, limpeza.

const SHOW_DIST := 9.0

var _player: PlayerController
var _horse: Horse
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as PlayerController
		return
	_horse = _player.horse
	if _horse == null:
		var best := SHOW_DIST
		for n in get_tree().get_nodes_in_group("horses"):
			var h := n as Horse
			if h and h.owned and h.visible and h.global_position.distance_to(_player.global_position) < best:
				best = h.global_position.distance_to(_player.global_position)
				_horse = h
	visible = _horse != null and _horse.care != null
	if visible:
		queue_redraw()


func _draw() -> void:
	if _horse == null or _horse.care == null:
		return
	var c := _horse.care
	var w := size.x
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.05, 0.04, 0.45))
	var font := get_theme_default_font()
	draw_string(font, Vector2(8, 17), "%s · %s" % [_horse.horse_name, c.tier_name()], HORIZONTAL_ALIGNMENT_LEFT, w - 70, 13,
		Color(0.96, 0.9, 0.75))
	# vínculo: 4 ferraduras
	for k in 4:
		var x := w - 62 + k * 14
		var on := c.bond >= (k + 1) * 25.0 - 12.5
		var col := Color(0.95, 0.75, 0.35) if on else Color(0.4, 0.38, 0.34)
		draw_arc(Vector2(x, 11), 5.0, PI * 0.15, PI * 1.85, 10, col, 2.4)
	var rows := [["Fôlego", _horse.stamina / maxf(c.stamina_max(), 1.0), Color(0.45, 0.8, 0.45)],
		["Fome", c.hunger / 100.0, Color(0.9, 0.7, 0.3)], ["Limpeza", c.clean / 100.0, Color(0.55, 0.75, 0.95)]]
	for i in rows.size():
		var y := 26 + i * 11
		draw_string(font, Vector2(8, y + 8), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, 60, 10, Color(0.85, 0.83, 0.78))
		draw_rect(Rect2(66, y + 1, w - 74, 6), Color(0, 0, 0, 0.5))
		var v := clampf(float(rows[i][1]), 0.0, 1.0)
		var col2: Color = rows[i][2] if v > 0.2 else Color(0.95, 0.35, 0.25)
		draw_rect(Rect2(66, y + 1, (w - 74) * v, 6), col2)
