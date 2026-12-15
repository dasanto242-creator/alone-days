class_name TireTracks
extends MeshInstance3D
## Rastros dos pneus: cada roda deixa uma faixa com o desenho da banda de rodagem exatamente
## onde encostou no chão (ponto do raio da suspensão), seguindo a trajetória real. Só em chão
## que marca (lama, areia, neve, terra/capim molhados, barranco). As marcas ficam alguns minutos
## e vão sumindo (a chuva apaga a areia mais rápido). Uma malha só para a caminhonete inteira
## (1 chamada de desenho), refeita no máximo ~7 vezes por segundo.

const MAX_POINTS := 1800           # por caminhonete (~110 m de rastro por roda)
const STEP := 0.28                  # m entre pontos
const WIDTH := 0.25                 # largura da banda
const LIFE := 240.0                 # s até sumir de vez

## Cor e intensidade da marca por chão: [cor (rgb), força 0..1]
const MARK := {
	Locomotion.Surface.MUD: [Color(0.13, 0.1, 0.07), 0.85],
	Locomotion.Surface.SAND: [Color(0.42, 0.34, 0.22), 0.55],
	Locomotion.Surface.SNOW: [Color(0.55, 0.6, 0.68), 0.7],
	Locomotion.Surface.DIRT: [Color(0.2, 0.15, 0.1), 0.35],
	Locomotion.Surface.GRASS: [Color(0.1, 0.16, 0.06), 0.22],
}

## Por roda: lista de pontos {p, side, col, a, t, brk}
var _strips: Array = []
var _last: Array[Vector3] = []
var _count := 0
var _dirty := false
var _rebuild_t := 0.0
var _age_t := 0.0
static var _tread: Texture2D


func _ready() -> void:
	top_level = true
	global_transform = Transform3D()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = ArrayMesh.new()
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _tread_tex()
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = -1
	material_override = m
	visibility_range_end = 110.0


func setup(wheels: int) -> void:
	_strips.clear()
	_last.clear()
	for i in wheels:
		_strips.append([])
		_last.append(Vector3.INF)


## Uma roda passou por `p` (no chão, normal `n`), com o eixo da roda `axle` e o chão `surface`.
## Chamar todo quadro de física para cada roda com contato.
func touch(i: int, p: Vector3, n: Vector3, axle: Vector3, surface: int, wet: float, speed: float) -> void:
	var strip: Array = _strips[i]
	var info: Array = MARK.get(surface, [])
	var strength := 0.0
	if not info.is_empty():
		strength = float(info[1])
		# terra e capim só marcam de verdade molhados
		if surface in [Locomotion.Surface.DIRT, Locomotion.Surface.GRASS]:
			strength *= clampf(wet * 1.6, 0.25, 1.0)
	if strength <= 0.01 or speed < 0.25:
		_break(i)
		return
	if _last[i] != Vector3.INF and p.distance_to(_last[i]) < STEP:
		return
	var brk := _last[i] == Vector3.INF or p.distance_to(_last[i]) > STEP * 4.0
	_last[i] = p
	var side := (axle - n * axle.dot(n)).normalized()
	var col: Color = info[0]
	strip.append({"p": p + n * 0.018, "side": side, "col": col, "a": strength, "t": 0.0, "brk": brk})
	_count += 1
	_dirty = true
	if _count > MAX_POINTS:
		_drop_oldest()


func lift(i: int) -> void:
	_break(i)


func _break(i: int) -> void:
	_last[i] = Vector3.INF


func _drop_oldest() -> void:
	# tira o ponto mais velho de quem tem mais pontos
	var best := 0
	for i in _strips.size():
		if (_strips[i] as Array).size() > (_strips[best] as Array).size():
			best = i
	if not (_strips[best] as Array).is_empty():
		(_strips[best] as Array).pop_front()
		_count -= 1


func _process(delta: float) -> void:
	_age_t += delta
	_rebuild_t -= delta
	# envelhece a cada 2 s (barato); a chuva apaga mais depressa
	if _age_t >= 2.0:
		var wt := WorldTime.instance
		var k := 1.0 + (wt.rain * 2.5 if wt else 0.0)
		for strip in _strips:
			var s: Array = strip
			for pt in s:
				pt.t = float(pt.t) + _age_t * k
			while not s.is_empty() and float(s[0].t) > LIFE:
				s.pop_front()
				_count -= 1
		_age_t = 0.0
		_dirty = true
	if _dirty and _rebuild_t <= 0.0:
		_rebuild_t = 0.15
		_dirty = false
		_rebuild()


func _rebuild() -> void:
	var am := mesh as ArrayMesh
	am.clear_surfaces()
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for strip in _strips:
		var s: Array = strip
		var v := 0.0
		for j in s.size():
			var pt: Dictionary = s[j]
			if j > 0 and bool(pt.brk):
				v = 0.0
			var half := (pt.side as Vector3) * WIDTH * 0.5
			var fade := clampf(1.0 - float(pt.t) / LIFE, 0.0, 1.0)
			var c: Color = pt.col
			c.a = float(pt.a) * fade * fade
			var base := verts.size()
			verts.append((pt.p as Vector3) - half)
			verts.append((pt.p as Vector3) + half)
			cols.append(c)
			cols.append(c)
			uvs.append(Vector2(0.0, v))
			uvs.append(Vector2(1.0, v))
			v += STEP / 0.6
			if j > 0 and not bool(pt.brk):
				idx.append_array([base - 2, base - 1, base, base - 1, base + 1, base])
	if idx.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	arr[Mesh.ARRAY_NORMAL] = normals
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


func point_count() -> int:
	return _count


## Desenho da banda de rodagem (gomos de pneu de terra), branco no alfa: a cor vem do chão.
static func _tread_tex() -> Texture2D:
	if _tread:
		return _tread
	var w := 32
	var h := 64
	var img := Image.create(w, h, true, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var u := float(x) / w
			var vv := float(y) / h
			# gomos em "V" alternados + bordas mais fracas
			var lug := fmod(vv * 4.0 + absf(u - 0.5) * 1.2, 1.0)
			var a := 0.55 + (0.45 if lug < 0.45 else 0.0)
			a *= smoothstep(0.0, 0.12, u) * smoothstep(1.0, 0.88, u)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	_tread = ImageTexture.create_from_image(img)
	return _tread
