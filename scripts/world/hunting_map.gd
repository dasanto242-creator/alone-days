class_name HuntingMap
extends Node3D
## Mapa de caça em PRIMEIRA PESSOA: o personagem tira o mapa da cintura, abre com as duas mãos
## (animação) e a câmera vai suave para os olhos dele: você vê as mãos segurando o pergaminho
## com as regiões de caça, os lendários, a pesca e "você está aqui". Respiração e balanço leve.
## Botões: Aproximar/Afastar e Guardar o mapa (a câmera volta para trás do personagem).

static var current: HuntingMap

var player: PlayerController
var _cam: Camera3D
var _old_cam: Camera3D
var _vp: SubViewport
var _view: HuntingMapView
var _ui: CanvasLayer
var _zoom := false
var _t := 0.0
var _closing := false
var _ready_to_look := false
var _hidden := {}        # malha da cabeça -> camadas originais
const HIDE_LAYER := 1 << 19


static func open(p: PlayerController) -> bool:
	if is_instance_valid(current):
		return false
	if p.inventory.count_of(&"hunting_map") <= 0 or p.get("_busy") > 0.0 or p.horse != null or p.stats.is_dead:
		return false
	var m := HuntingMap.new()
	m.name = "HuntingMap"
	m.player = p
	p.get_parent().add_child(m)
	current = m
	m._begin()
	return true


func _begin() -> void:
	var p := player
	p.call("_lower_weapon")
	p.call("_set_sprinting", false)
	if p.is_crouching:
		p.call("_set_crouching", false)
	p.set("_busy", 1e6)
	# o desenho do mapa (uma vez) numa textura
	_vp = SubViewport.new()
	_vp.size = Vector2i(1400, 1000)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_vp.transparent_bg = false
	add_child(_vp)
	_view = HuntingMapView.new()
	_view.size = Vector2(1400, 1000)
	_view.player_pos = p.global_position
	var f := p.facing()
	_view.player_dir = Vector2(f.x, f.z)
	_vp.add_child(_view)
	var anim := p.animator()
	anim.set_pose(&"map_read")
	var length := anim.play_use(&"map_open")
	if length <= 0.0:
		length = 1.2
	Sfx.play_3d(&"cloth_flap", p.global_position + Vector3.UP * 1.3, -6.0)
	# o mapa aparece dobrado na mão e abre
	get_tree().create_timer(length * 0.35, false).timeout.connect(func() -> void:
		if not is_instance_valid(self) or _closing:
			return
		anim.set_tool(&"hunting_map")
		var tool := anim.tool_node()
		if tool:
			var paper := tool.get_node_or_null("Paper") as MeshInstance3D
			if paper:
				var m := StandardMaterial3D.new()
				m.albedo_texture = _vp.get_texture()
				m.roughness = 0.9
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				paper.material_override = m
			anim.tool_open = 0.0
			create_tween().tween_property(anim, "tool_open", 1.0, length * 0.5).set_trans(Tween.TRANS_SINE)
		Sfx.play_3d(&"cloth_flap", p.global_position + Vector3.UP * 1.3, -4.0))
	# câmera em primeira pessoa
	_old_cam = get_viewport().get_camera_3d()
	_cam = Camera3D.new()
	_cam.name = "MapCamera"
	_cam.fov = 63.0
	_cam.near = 0.02
	_cam.far = 400.0
	# na leitura não se vê a própria cabeça: cabelo e olhos vão para uma camada que esta câmera
	# não desenha (antes uma franja de cabelo escura cobria a parte de baixo da tela)
	_cam.cull_mask = 0xFFFFF & ~HIDE_LAYER
	for nm in ["HairCards", "Eyes"]:
		var mi := player.find_child(nm, true, false) as VisualInstance3D
		if mi:
			_hidden[mi] = mi.layers
			mi.layers = HIDE_LAYER
	add_child(_cam)
	if _old_cam:
		_cam.global_transform = _old_cam.global_transform
	_cam.current = true
	_ready_to_look = true
	_make_ui()
	Events.modal_changed.emit(true)


func _eye() -> Vector3:
	var anim := player.animator()
	var head: Vector3 = anim.head_position() if anim.has_method("head_position") else player.global_position + Vector3.UP * 1.62
	var fwd := player.facing()
	return head + fwd * 0.16 + Vector3.UP * 0.02


func _process(delta: float) -> void:
	if not is_instance_valid(player):
		_cleanup()
		return
	_t += delta
	var anim := player.animator()
	var tool := anim.tool_node()
	var target := player.global_position + Vector3.UP * 1.3 + player.facing() * 0.4
	var up := Vector3.UP
	if tool and anim.current_use() != &"map_open":
		target = tool.global_position
		# o "em cima" da câmera é o do papel: mapa reto na tela (antes ficava torto ao aproximar)
		up = tool.global_basis.y.normalized()
		# mira um pouco abaixo do centro: o mapa inteiro fica acima dos botões
		target -= up * 0.018
	var eye := _eye()
	if _closing:
		return
	anim.tool_target = eye
	# câmera nos olhos, olhando o mapa (aproximar: chega mais perto dele)
	var from := eye.lerp(target, 0.45 if _zoom else 0.0)
	var want := Transform3D(Basis.looking_at(target - from, up), from)
	var k := 1.0 - exp(-delta * 6.0)
	_cam.global_transform = _cam.global_transform.interpolate_with(want, k)
	var mv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if _t > 1.0 and (mv.length() > 0.55 or player.stats.is_dead):
		close()


func _make_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 25
	add_child(_ui)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.get_theme()
	_ui.add_child(root)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.offset_bottom = -24.0
	row.add_theme_constant_override("separation", 16)
	root.add_child(row)
	var zoom := Button.new()
	zoom.name = "ZoomButton"
	zoom.text = "Aproximar"
	zoom.custom_minimum_size = Vector2(220, 64)
	zoom.add_theme_font_size_override("font_size", 22)
	zoom.add_to_group("touch_blocker")
	zoom.pressed.connect(func() -> void:
		_zoom = not _zoom
		zoom.text = "Afastar" if _zoom else "Aproximar"
		Sfx.play_2d(&"ui_click", -6.0))
	row.add_child(zoom)
	var close_b := Button.new()
	close_b.name = "CloseMapButton"
	close_b.text = "Guardar o mapa"
	close_b.custom_minimum_size = Vector2(260, 64)
	close_b.add_theme_font_size_override("font_size", 22)
	close_b.add_to_group("touch_blocker")
	close_b.pressed.connect(close)
	row.add_child(close_b)


## Guarda o mapa: dobra, a câmera volta para trás do personagem.
func close() -> void:
	if _closing:
		return
	_closing = true
	if _ui:
		_ui.queue_free()
	var anim := player.animator()
	var tool := anim.tool_node()
	Sfx.play_3d(&"cloth_flap", player.global_position + Vector3.UP * 1.3, -6.0)
	if tool:
		create_tween().tween_property(anim, "tool_open", 0.0, 0.3)
	var tw := create_tween()
	if _old_cam and is_instance_valid(_old_cam):
		tw.tween_property(_cam, "global_transform", _old_cam.global_transform, 0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void:
		anim.set_tool(&"")
		anim.set_pose(&"")
		player.set("_busy", 0.0)
		if _old_cam and is_instance_valid(_old_cam):
			_old_cam.current = true
		Events.modal_changed.emit(false)
		_cleanup())


func _cleanup() -> void:
	for mi in _hidden:
		if is_instance_valid(mi):
			(mi as VisualInstance3D).layers = _hidden[mi]
	_hidden.clear()
	if is_instance_valid(player):
		player.animator().tool_open = 1.0
	if current == self:
		current = null
	queue_free()
