class_name TrailRibbon
extends MeshInstance3D
## Rastro que some rápido: o arco da lâmina no golpe (pares base→ponta) ou a linha da flecha em
## voo (pontos, fita virada para a câmera). Mostra o caminho do golpe/tiro e dá leitura à luta.

var life := 0.18
var color := Color(1.0, 0.95, 0.85, 0.55)
var width := 0.02          # só para a fita de pontos (flecha)
var _samples: Array = []   # [tempo, a, b]
var _im := ImmediateMesh.new()
var _clock := 0.0
var _empty_t := 0.0
static var _mat: StandardMaterial3D


static func make(parent: Node, col: Color, lifetime: float) -> TrailRibbon:
	var t := TrailRibbon.new()
	t.color = col
	t.life = lifetime
	parent.add_child(t)
	return t


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.vertex_color_use_as_albedo = true
		_mat.no_depth_test = false
	material_override = _mat
	extra_cull_margin = 4.0


## Lâmina: um par (base, ponta) por quadro.
func add_pair(a: Vector3, b: Vector3) -> void:
	_samples.append([_clock, a, b])


## Flecha: um ponto por quadro (vira fita de `width`).
func add_point(p: Vector3) -> void:
	_samples.append([_clock, p, p])


func is_empty() -> bool:
	return _samples.is_empty()


func _process(delta: float) -> void:
	_clock += delta
	while not _samples.is_empty() and _clock - float(_samples[0][0]) > life:
		_samples.pop_front()
	_im.clear_surfaces()
	if _samples.is_empty():
		# sem nada para desenhar por um tempo: some (quem usa cria outro quando precisar)
		_empty_t += delta
		if _empty_t > 1.0:
			queue_free()
		return
	_empty_t = 0.0
	if _samples.size() < 2:
		return
	var cam := get_viewport().get_camera_3d()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := _samples.size()
	for i in n:
		var s: Array = _samples[i]
		var age := clampf((_clock - float(s[0])) / life, 0.0, 1.0)
		var a: Vector3 = s[1]
		var b: Vector3 = s[2]
		if a == b:
			# fita: largura de lado, virada para a câmera
			var nxt: Vector3 = _samples[mini(i + 1, n - 1)][1]
			var prv: Vector3 = _samples[maxi(i - 1, 0)][1]
			var dir := (nxt - prv)
			var to_cam := (cam.global_position - a) if cam else Vector3.UP
			var side := dir.cross(to_cam)
			side = side.normalized() * width * (1.0 - age * 0.6) if side.length() > 1e-5 else Vector3.ZERO
			a = a - side
			b = b + side
		var c := Color(color.r, color.g, color.b, color.a * (1.0 - age) * (1.0 - age))
		_im.surface_set_color(Color(c.r, c.g, c.b, c.a * 0.25))
		_im.surface_add_vertex(a)
		_im.surface_set_color(c)
		_im.surface_add_vertex(b)
	_im.surface_end()
