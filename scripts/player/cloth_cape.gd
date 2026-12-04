class_name ClothCape
extends MeshInstance3D
## Capa de tecido simulada (física de verdade, não animação): uma malha de pontos ligados por
## "molas" rígidas (Verlet), presa nos ombros e na nuca, que cai com a gravidade, é empurrada
## pelo vento (direção e força do WorldTime, com rajadas), fica para trás quando o personagem
## corre, sobe quando ele pula ou cai, e não atravessa o corpo (esferas nas costas, quadril e
## pernas). Molhada fica mais pesada, escura e mexe menos com o vento; com neve, branca em cima.
## Longe da câmera a simulação para (só acompanha o corpo) para não pesar no celular.

const COLS := 7
const ROWS := 9
const LENGTH := 1.0
const TOP_W := 0.38
const BOTTOM_W := 0.64
const ITER := 3
const STEP := 1.0 / 45.0

var color := Color(0.24, 0.3, 0.22)
var wetness := 0.0
var snow := 0.0
## Tecido: "wool" (capa comprida, pesada) ou "linen" (leve, voa mais).
var fabric := "wool"

var _skel: Skeleton3D
var _anim: Node3D
var _pos := PackedVector3Array()
var _prev := PackedVector3Array()
var _rest_local := PackedVector3Array()   # forma de repouso no referencial do corpo
var _links: Array[Vector3i] = []          # i, j, comprimento*1000
var _lens := PackedFloat32Array()
var _bones := {}
var _acc := 0.0
var _imesh: ImmediateMesh
var _mat: ShaderMaterial
var _t := 0.0
var _flap_cd := 0.0


static func attach(anim: Node3D, skel: Skeleton3D, tint: Color) -> ClothCape:
	var c := ClothCape.new()
	c.name = "ClothCape"
	c.color = tint
	c._skel = skel
	c._anim = anim
	anim.add_child(c)
	return c


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for b in ["upperarm01.L", "upperarm01.R", "neck01", "spine01", "spine03", "spine05", "root", "upperleg02.L",
			"upperleg02.R", "lowerleg01.L", "lowerleg01.R", "clavicle.L", "clavicle.R"]:
		_bones[b] = _skel.find_bone(b)
	_imesh = ImmediateMesh.new()
	mesh = _imesh
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/cloth.gdshader")
	material_override = _mat
	# links: horizontais, verticais e diagonais (cisalhamento) — a malha não estica nem enruga feio
	for r in ROWS:
		for c in COLS:
			var i := r * COLS + c
			if c + 1 < COLS:
				_links.append(Vector3i(i, i + 1, 0))
			if r + 1 < ROWS:
				_links.append(Vector3i(i, i + COLS, 0))
			if r + 1 < ROWS and c + 1 < COLS:
				_links.append(Vector3i(i, i + COLS + 1, 0))
				_links.append(Vector3i(i + 1, i + COLS, 0))
	_build_rest()
	_reset()


## Forma de repouso no referencial do corpo (x direita, y cima, z trás): trapézio pendurado.
func _build_rest() -> void:
	_rest_local.resize(COLS * ROWS)
	for r in ROWS:
		var v := float(r) / (ROWS - 1)
		var w := lerpf(TOP_W, BOTTOM_W, v)
		for c in COLS:
			var u := float(c) / (COLS - 1) - 0.5
			var bulge := 0.11 * (1.0 - absf(u) * 2.0) * (1.0 - v * 0.6)
			_rest_local[r * COLS + c] = Vector3(u * w, -v * LENGTH, 0.1 + bulge + v * 0.06)
	_lens.resize(_links.size())
	for k in _links.size():
		var l := _links[k]
		_lens[k] = _rest_local[l.x].distance_to(_rest_local[l.y])


func _body_xf() -> Transform3D:
	# referencial do corpo: origem na nuca, olhando para a frente do personagem
	var neck := _bone_pos("neck01")
	var yaw := _anim.global_rotation.y
	return Transform3D(Basis(Vector3.UP, yaw), neck + Vector3.DOWN * 0.04)


func _bone_pos(b: String) -> Vector3:
	var i: int = _bones.get(b, -1)
	if i < 0:
		return _anim.global_position + Vector3.UP * 1.45
	return (_skel.global_transform * _skel.get_bone_global_pose(i)).origin


func _reset() -> void:
	var xf := _body_xf()
	_pos.resize(COLS * ROWS)
	_prev.resize(COLS * ROWS)
	for i in _pos.size():
		_pos[i] = xf * _rest_local[i]
		_prev[i] = _pos[i]


## Pontos de cima (presos): da clavícula esquerda à direita, passando atrás da nuca.
func _pins() -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(COLS)
	var l := _bone_pos("upperarm01.L")
	var r := _bone_pos("upperarm01.R")
	var neck := _bone_pos("neck01")
	var back := _anim.global_basis.z.normalized()
	for c in COLS:
		var u := float(c) / (COLS - 1)
		var p := r.lerp(l, u)
		var mid := 1.0 - absf(u - 0.5) * 2.0
		p = p.lerp(neck + Vector3.DOWN * 0.05, mid * 0.35)
		out[c] = p + back * (0.07 + 0.05 * mid) + Vector3.UP * 0.02
	return out


func _process(delta: float) -> void:
	if _skel == null or not is_instance_valid(_skel):
		return
	_t += delta
	var cam := get_viewport().get_camera_3d()
	var far := cam == null or cam.global_position.distance_to(_anim.global_position) > 24.0 or not _anim.is_visible_in_tree()
	visible = _anim.is_visible_in_tree()
	if far:
		_follow_rigid()
	else:
		_acc = minf(_acc + delta, STEP * 3.0)
		while _acc >= STEP:
			_acc -= STEP
			_step(STEP)
	_draw()
	_mat.set_shader_parameter(&"color", color)
	_mat.set_shader_parameter(&"wet", wetness)
	_mat.set_shader_parameter(&"snow", snow)


## Longe: a capa só acompanha o corpo, sem física.
func _follow_rigid() -> void:
	var xf := _body_xf()
	for i in _pos.size():
		_pos[i] = xf * _rest_local[i]
		_prev[i] = _pos[i]


func _step(dt: float) -> void:
	var wt := WorldTime.instance
	var heavy := 1.0 + wetness * 0.45 + (0.25 if fabric == "wool" else 0.0)
	var g := Vector3.DOWN * 9.8 * heavy
	var wind := Vector3.ZERO
	if wt:
		var gust := 0.65 + 0.35 * sin(_t * 1.7) * sin(_t * 0.63 + 1.0)
		var indoor := _sheltered()
		wind = wt.wind_dir() * wt.wind_strength() * 9.0 * gust * (1.0 - wetness * 0.6) * (0.0 if indoor else 1.0)
		if fabric == "linen":
			wind *= 1.5
	var damp := 0.985
	var pins := _pins()
	var back := _anim.global_basis.z.normalized()
	for i in _pos.size():
		var r := i / COLS
		if r == 0:
			_prev[i] = _pos[i]
			_pos[i] = pins[i]
			continue
		var p := _pos[i]
		var v := (p - _prev[i]) * damp
		var flutter := sin(_t * 7.0 + float(i) * 1.3) * 0.25 + 1.0
		var f := g + wind * flutter * (float(r) / ROWS)
		_prev[i] = p
		_pos[i] = p + v + f * dt * dt
	# vínculos (comprimentos fixos) + colisão com o corpo
	var spheres := _spheres(back)
	for it in ITER:
		for k in _links.size():
			var l := _links[k]
			var a := _pos[l.x]
			var b := _pos[l.y]
			var d := b - a
			var len := d.length()
			if len < 0.0001:
				continue
			var diff := (len - _lens[k]) / len
			var a_pin := l.x < COLS
			var b_pin := l.y < COLS
			if a_pin and b_pin:
				continue
			if a_pin:
				_pos[l.y] = b - d * diff
			elif b_pin:
				_pos[l.x] = a + d * diff
			else:
				_pos[l.x] = a + d * diff * 0.5
				_pos[l.y] = b - d * diff * 0.5
		for i in range(COLS, _pos.size()):
			var p := _pos[i]
			for s in spheres:
				var c: Vector3 = s[0]
				var rad: float = s[1]
				var d := p - c
				var dl := d.length()
				if dl < rad:
					p = c + (d / maxf(dl, 0.0001)) * rad if dl > 0.0001 else c + back * rad
			_pos[i] = p
	# som da capa batendo no vento forte
	_flap_cd -= dt
	if wind.length() > 5.0 and _flap_cd <= 0.0:
		_flap_cd = randf_range(1.5, 3.5)
		Sfx.play_3d(&"cloth_flap", _anim.global_position + Vector3.UP * 1.2, -12.0)


var _shelter_t := 0.0
var _shelter := false


func _sheltered() -> bool:
	_shelter_t -= STEP
	if _shelter_t <= 0.0:
		_shelter_t = 0.5
		var pl := _anim.get_parent()
		var bc := pl.get_node_or_null("BodyCondition") if pl else null
		_shelter = bc != null and bool(bc.get("sheltered"))
	return _shelter


func _spheres(back: Vector3) -> Array:
	return [
		[_bone_pos("spine01") + back * 0.02, 0.17], [_bone_pos("spine03") + back * 0.03, 0.17],
		[_bone_pos("spine05") + back * 0.02, 0.17], [_bone_pos("root") + back * 0.02, 0.17],
		[_bone_pos("upperleg02.L"), 0.11], [_bone_pos("upperleg02.R"), 0.11],
		[_bone_pos("lowerleg01.L"), 0.09], [_bone_pos("lowerleg01.R"), 0.09],
		[_bone_pos("upperarm01.L"), 0.07], [_bone_pos("upperarm01.R"), 0.07],
	]


func _draw() -> void:
	_imesh.clear_surfaces()
	_imesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var normals := PackedVector3Array()
	normals.resize(_pos.size())
	for r in ROWS:
		for c in COLS:
			var i := r * COLS + c
			var dx := _pos[r * COLS + mini(c + 1, COLS - 1)] - _pos[r * COLS + maxi(c - 1, 0)]
			var dy := _pos[mini(r + 1, ROWS - 1) * COLS + c] - _pos[maxi(r - 1, 0) * COLS + c]
			normals[i] = dy.cross(dx).normalized()
	for r in ROWS - 1:
		for c in COLS - 1:
			var i := r * COLS + c
			for idx in [i, i + 1, i + COLS, i + 1, i + COLS + 1, i + COLS]:
				_imesh.surface_set_normal(normals[idx])
				_imesh.surface_set_uv(Vector2(float(idx % COLS) / (COLS - 1), float(idx / COLS) / (ROWS - 1)))
				_imesh.surface_add_vertex(_pos[idx])
	_imesh.surface_end()
