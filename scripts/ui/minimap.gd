class_name Minimap
extends Control
## Minimapa (canto superior esquerdo): o mapa do mundo em volta do jogador, girando com a
## câmera (a seta do jogador aponta para onde ele olha). Moldura com N/L/S/O, nome do lugar onde
## você está, mais longe quando a cavalo, mais escuro à noite. Marca vilas, cavernas e ruínas
## descobertas, terrenos de caça, lendários e pesca (com o mapa de caça), cavalos, dragão,
## acampamento, objetivo (na borda, com a distância) e inimigos que viram você.
## Tocar abre o mapa inteiro.

const MAP_PATH := "res://assets/textures/ui/world_map.png"
## Versão 2048 px (≈1 m por pixel, estradas contornadas) só para o minimapa: de perto não borra.
const MINI_PATH := "res://assets/textures/ui/minimap.png"
const WORLD := 2304.0
const RANGE := 62.0          # metros do centro até a borda (a pé)
const RANGE_RIDING := 120.0

var _range := RANGE
var _place := ""

var _player: Node3D
var _rig: CameraRig
var _map: TextureRect
var _mat: ShaderMaterial
var _tick := 0.0


func _ready() -> void:
	add_to_group("touch_blocker")
	mouse_filter = Control.MOUSE_FILTER_STOP
	Events.cave_changed.connect(func(inside: bool) -> void: visible = not inside)
	_map = TextureRect.new()
	_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.texture = load(MINI_PATH) if ResourceLoader.exists(MINI_PATH) else load(MAP_PATH)
	_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# o mapa fica ATRÁS do desenho do minimapa (seta, N/L/S/O, vilas, marcadores); antes o filho
	# era desenhado por cima e escondia tudo: só aparecia o verde
	_map.show_behind_parent = true
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/minimap.gdshader")
	_mat.set_shader_parameter("map_tex", _map.texture)
	_mat.set_shader_parameter("radius_uv", RANGE / WORLD)
	_map.material = _mat
	add_child(_map)
	move_child(_map, 0)
	Events.modal_changed.connect(func(open: bool) -> void: visible = not open)


func world_to_uv(p: Vector3) -> Vector2:
	return Vector2((p.x + WORLD * 0.5) / WORLD, (p.z + WORLD * 0.5) / WORLD)


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 1.0 / 20.0
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		_rig = get_tree().get_first_node_in_group("camera_rig") as CameraRig
		if _player == null:
			return
	# a cavalo/dragão vê mais longe
	var riding := _player.get("horse") != null or _player.get("dragon") != null
	_range = move_toward(_range, RANGE_RIDING if riding else RANGE, 3.0)
	_mat.set_shader_parameter("radius_uv", _range / WORLD)
	_mat.set_shader_parameter("center_uv", world_to_uv(_player.global_position))
	_mat.set_shader_parameter("rot", -_yaw())
	var night := WorldTime.instance.night if WorldTime.instance else 0.0
	_mat.set_shader_parameter("dark", night * 0.45)
	if Engine.get_process_frames() % 20 == 0:
		_place = _place_name()
	queue_redraw()


## Onde o jogador está: vila/cidade, terreno de caça ou a região.
func _place_name() -> String:
	var p := _player.global_position
	for st in get_tree().get_nodes_in_group("settlements"):
		if (st as Node3D).global_position.distance_to(p) < float(st.get("radius")) + 20.0:
			return String(st.get("place_name"))
	var z := HuntingGrounds.zone_at(p)
	if not z.is_empty():
		return String(z.name)
	return {"swamp": "Pântano", "coast": "Costa", "snow": "Terras geladas", "desert": "Deserto",
		"mountain": "Montanhas", "plains": "Campos"}.get(Biomes.region(p), "")


func _yaw() -> float:
	return _rig.get_yaw() if _rig else 0.0


## Ponto do mundo -> posição no minimapa (girado com a câmera). Fora do círculo: na borda.
func _to_local(p: Vector3, clamp_edge := false) -> Vector2:
	var r := size.x * 0.5
	var d := Vector2(p.x - _player.global_position.x, p.z - _player.global_position.z) / _range * r
	d = d.rotated(_yaw())
	if clamp_edge and d.length() > r * 0.86:
		d = d.normalized() * r * 0.86
	return size * 0.5 + d


func _draw() -> void:
	if _player == null:
		return
	var r := size.x * 0.5
	var font := ThemeDB.fallback_font
	var me := _player.global_position
	# terrenos de caça: anel verde tracejado
	for z in HuntingGrounds.ZONES:
		var c := _to_local(z.at)
		var rad: float = float(z.r) / _range * r
		if c.distance_to(size * 0.5) - rad < r:
			_arc_dashed(c, rad, Color(0.45, 0.8, 0.35, 0.8), 1.6)
	# com o mapa de caça: os lugares dos lendários (vermelho) e os pontos de pesca
	var pc := _player as PlayerController
	if pc and pc.inventory.count_of(&"hunting_map") > 0:
		for id in Hunting.LEGEND_SPOTS:
			if Hunting.killed.has(id):
				continue
			var L: Dictionary = Hunting.LEGEND_SPOTS[id]
			_arc_dashed(_to_local(L.at), float(L.r) / _range * r, Color(0.95, 0.3, 0.2, 0.85), 2.0)
		for f in Fishing.SPOTS:
			var fp: Vector3 = f[1]
			if Vector2(fp.x - me.x, fp.z - me.z).length() < _range * 1.3:
				HuntingMapView._fish_icon(self, _to_local(fp, true), 0.8, Color(0.5, 0.8, 1.0))
	# vilas, cavernas e ruínas (descobertas)
	for n in get_tree().get_nodes_in_group("map_labels"):
		var np := (n as Node3D).global_position
		var dist := Vector2(np.x - me.x, np.z - me.z).length()
		if dist > _range * 1.05:
			continue
		var at := _to_local(np)
		var kind: String = n.call("map_kind") if n.has_method("map_kind") else String(n.get_meta("map_kind", ""))
		if kind in ["city", "village", "hamlet"]:
			draw_rect(Rect2(at - Vector2(4, 4), Vector2(8, 8)), Color(0.95, 0.88, 0.65))
			draw_rect(Rect2(at - Vector2(4, 4), Vector2(8, 8)), Color(0, 0, 0, 0.7), false, 1.5)
			# nome da vila ao lado (quando está dentro do círculo)
			var nm_v := String(n.get("place_name")) if n.get("place_name") else ""
			if nm_v != "" and at.distance_to(size * 0.5) < r * 0.75:
				draw_string_outline(font, at + Vector2(7, 4), nm_v, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0, 0, 0, 0.75))
				draw_string(font, at + Vector2(7, 4), nm_v, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.95, 0.8))
		elif kind == "cave":
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -5), at + Vector2(5, 4), at + Vector2(-5, 4)]), Color(0.15, 0.12, 0.12))
		elif kind == "farm":
			draw_rect(Rect2(at - Vector2(4, 3), Vector2(8, 6)), Color(0.42, 0.55, 0.22))
			draw_line(at + Vector2(-3, 0), at + Vector2(3, 0), Color(0.55, 0.38, 0.2), 1.2)
		elif kind == "home":
			draw_rect(Rect2(at - Vector2(4, 1), Vector2(8, 6)), Color(0.95, 0.8, 0.45))
			draw_colored_polygon(PackedVector2Array([at + Vector2(-6, -1), at + Vector2(0, -7), at + Vector2(6, -1)]), Color(0.6, 0.25, 0.15))
		else:
			draw_rect(Rect2(at - Vector2(3, 3), Vector2(6, 6)), Color(0.5, 0.47, 0.42))
	for m in WorldMapMarkers.collect(get_tree()):
		var pos: Vector3 = m.pos
		var dist2 := Vector2(pos.x - me.x, pos.z - me.z).length()
		if dist2 > _range * 1.4 and not m.always:
			continue
		var at2 := _to_local(pos, true)
		WorldMapMarkers.draw_icon(self, m.kind, at2, 1.0)
		if m.kind == "quest" and dist2 > _range * 0.86:
			draw_string(font, at2 + Vector2(-14, 20), "%d m" % int(dist2), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.9, 0.5))
	# moldura: anel de bronze duplo com N, L, S, O girando com a câmera
	draw_arc(size * 0.5, r - 1.5, 0, TAU, 72, Color(0.12, 0.09, 0.05, 0.95), 4.0)
	draw_arc(size * 0.5, r - 4.5, 0, TAU, 72, Color(0.78, 0.62, 0.36, 0.9), 1.6)
	# marquinhas a cada 30°
	for i in 12:
		var a := float(i) / 12.0 * TAU - _yaw()
		var v := Vector2(sin(a), -cos(a))
		draw_line(size * 0.5 + v * (r - 9.0), size * 0.5 + v * (r - 5.0), Color(0.85, 0.75, 0.5, 0.8), 1.4)
	for i in 4:
		var dirv := [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][i] as Vector3
		var lp := _to_local(me + dirv * _range * 5.0, true)
		var nm := ["N", "L", "S", "O"][i] as String
		draw_circle(lp, 9.0, Color(0.1, 0.1, 0.1, 0.78) if i > 0 else Color(0.55, 0.12, 0.08, 0.9))
		draw_string(font, lp + Vector2(-4.5, 5.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.9, 0.7))
	# nome do lugar, numa faixa embaixo
	if _place != "":
		var w := font.get_string_size(_place, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var band := Rect2(Vector2(size.x * 0.5 - w * 0.5 - 8, size.y - 56), Vector2(w + 16, 20))
		draw_rect(band, Color(0, 0, 0, 0.6))
		draw_string(font, band.position + Vector2(8, 15), _place, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.9, 0.75))
	# jogador: seta no centro apontando para onde o corpo está virado
	var dir := Vector2(0, -1)
	if _player.has_method("facing"):
		var f: Vector3 = _player.facing()
		dir = Vector2(f.x, f.z).rotated(_yaw())
	WorldMapMarkers.draw_player(self, size * 0.5, dir)


func _arc_dashed(c: Vector2, rad: float, col: Color, w: float) -> void:
	var r := size.x * 0.5
	var mid := size * 0.5
	var n := maxi(16, int(rad / 4.0))
	for i in n:
		if i % 2 == 1:
			continue
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := c + Vector2(cos(a0), sin(a0)) * rad
		var p1 := c + Vector2(cos(a1), sin(a1)) * rad
		if p0.distance_to(mid) < r - 3.0 and p1.distance_to(mid) < r - 3.0:
			draw_line(p0, p1, col, w)


func _gui_input(event: InputEvent) -> void:
	var tapped := (event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed) \
		or (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)
	if tapped:
		var screen := get_tree().get_first_node_in_group("world_map_screen")
		if screen:
			screen.open()
		accept_event()
