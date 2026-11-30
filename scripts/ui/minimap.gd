class_name Minimap
extends Control
## Minimapa (canto superior esquerdo): o mapa do mundo em volta do jogador, girando com a
## câmera (a seta do jogador aponta para onde ele olha). Marca cavalos, dragão, acampamento,
## casa e inimigos que viram você. Tocar abre o mapa inteiro.

const MAP_PATH := "res://assets/textures/ui/world_map.png"
const WORLD := 2048.0
const RANGE := 70.0          # metros do centro até a borda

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
	_map.texture = load(MAP_PATH)
	_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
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
	_mat.set_shader_parameter("center_uv", world_to_uv(_player.global_position))
	_mat.set_shader_parameter("rot", -_yaw())
	queue_redraw()


func _yaw() -> float:
	return _rig.get_yaw() if _rig else 0.0


## Ponto do mundo -> posição no minimapa (girado com a câmera). Fora do círculo: na borda.
func _to_local(p: Vector3, clamp_edge := false) -> Vector2:
	var r := size.x * 0.5
	var d := Vector2(p.x - _player.global_position.x, p.z - _player.global_position.z) / RANGE * r
	d = d.rotated(_yaw())
	if clamp_edge and d.length() > r * 0.86:
		d = d.normalized() * r * 0.86
	return size * 0.5 + d


func _draw() -> void:
	if _player == null:
		return
	# norte
	var n := _to_local(_player.global_position + Vector3(0, 0, -RANGE * 0.9), true)
	draw_circle(n, 9.0, Color(0.1, 0.1, 0.1, 0.7))
	draw_string(ThemeDB.fallback_font, n + Vector2(-4.5, 5.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
		Color(0.95, 0.9, 0.7))
	for m in WorldMapMarkers.collect(get_tree()):
		var pos: Vector3 = m.pos
		var dist := Vector2(pos.x - _player.global_position.x, pos.z - _player.global_position.z).length()
		if dist > RANGE * 1.4 and not m.always:
			continue
		var at := _to_local(pos, true)
		WorldMapMarkers.draw_icon(self, m.kind, at, 1.0)
	# jogador: seta no centro apontando para onde o corpo está virado
	var dir := Vector2(0, -1)
	if _player.has_method("facing"):
		var f: Vector3 = _player.facing()
		dir = Vector2(f.x, f.z).rotated(_yaw())
	WorldMapMarkers.draw_player(self, size * 0.5, dir)


func _gui_input(event: InputEvent) -> void:
	var tapped := (event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed) \
		or (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)
	if tapped:
		var screen := get_tree().get_first_node_in_group("world_map_screen")
		if screen:
			screen.open()
		accept_event()
