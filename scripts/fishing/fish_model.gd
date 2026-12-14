class_name FishModel
extends RefCounted
## Modelo 3D de cada espécie, feito em código (uma malha por espécie, guardada em cache):
## corpo com o perfil da espécie (esguio, alto, alongado, de tucunaré, de salmão, de bagre), cores
## de dorso, flanco e barriga, o desenho dela (faixas, pintas, ocelo no rabo, listra, arco-íris),
## nadadeiras (caudal bifurcada ou redonda, dorsal, anal, peitorais, ventrais, adiposa), olho e
## os barbilhões dos bagres. Comprimento 1 no eixo z (cabeça em -0,5): o nó é escalado pelo tamanho.

const SHADER := "res://shaders/fish.gdshader"
## Formas: [meia-altura máx., meia-largura máx., onde fica a altura máx. (0..1), estreitamento do
## pedúnculo, rabo bifurcado, cabeça achatada (bagre)]
const SHAPES := {
	"slim": [0.115, 0.05, 0.38, 0.32, true, false],
	"deep": [0.215, 0.065, 0.42, 0.3, false, false],
	"elongated": [0.088, 0.066, 0.4, 0.45, false, false],
	"perch": [0.14, 0.06, 0.38, 0.33, false, false],
	"salmon": [0.125, 0.055, 0.4, 0.34, true, false],
	"catfish": [0.085, 0.09, 0.25, 0.32, true, true],
}

static var _cache := {}
static var _shader: Shader


static func length_cm(id: StringName, kg: float) -> float:
	var d := FishSpecies.get_data(id)
	if d.is_empty():
		return 30.0
	return pow(kg * 1000.0 / float(d.a), 1.0 / float(d.b))


## Peixe pronto para pôr na cena (Node3D com a malha), do tamanho do peixe de `kg`.
static func make(id: StringName, kg: float, swim := 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Fish_" + String(id)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh_for(id)
	if _shader == null:
		_shader = load(SHADER)
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("swim", swim)
	m.set_shader_parameter("phase", randf() * TAU)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	var cm := length_cm(id, kg) if kg > 0.0 else 30.0
	root.scale = Vector3.ONE * (cm / 100.0)
	root.set_meta("species", id)
	return root


static func set_swim(model: Node3D, amount: float, freq := 7.0) -> void:
	var mi := model.get_node_or_null("Mesh") as MeshInstance3D
	if mi and mi.material_override:
		(mi.material_override as ShaderMaterial).set_shader_parameter("swim", amount)
		(mi.material_override as ShaderMaterial).set_shader_parameter("freq", freq)


static func set_spoil(model: Node3D, amount: float) -> void:
	var mi := model.get_node_or_null("Mesh") as MeshInstance3D
	if mi and mi.material_override:
		(mi.material_override as ShaderMaterial).set_shader_parameter("spoil", amount)


static func mesh_for(id: StringName) -> ArrayMesh:
	if _cache.has(id):
		return _cache[id]
	var d := FishSpecies.get_data(id)
	var look: Dictionary = d.get("look", {"shape": "slim", "base": Color.GRAY, "back": Color.DIM_GRAY,
		"belly": Color.WHITE, "fin": Color.GRAY, "pattern": "plain"})
	var m := _build(look, hash(id))
	_cache[id] = m
	return m


# ---------------------------------------------------------------- construção

static func _profile(t: float, sh: Array) -> Vector2:
	# t: 0 = focinho, 1 = fim do pedúnculo (o rabo é à parte)
	var hmax: float = sh[0]
	var wmax: float = sh[1]
	var peak: float = sh[2]
	var ped: float = sh[3]
	var nose := 0.25 if bool(sh[5]) else 0.12
	var s := 0.0
	if t < peak:
		var u := t / peak
		s = sqrt(clampf(u * (2.0 - u), 0.0, 1.0)) * (1.0 - nose) + nose * clampf(u * 6.0, 0.0, 1.0)
	else:
		var u2 := (t - peak) / (1.0 - peak)
		s = lerpf(1.0, ped, pow(u2, 1.35))
	var w_k := 1.0
	if bool(sh[5]):
		w_k = lerpf(1.25, 0.8, t)    # bagre: cabeça larga e chata
	return Vector2(hmax * s, wmax * s * w_k)


static func _color_at(look: Dictionary, t: float, ang: float, seed: int) -> Color:
	# ang: 0 = dorso, PI = barriga
	var up := cos(ang)
	var back: Color = look.back
	var base: Color = look.base
	var belly: Color = look.belly
	var c := base.lerp(back, clampf(up * 1.4 - 0.1, 0.0, 1.0)).lerp(belly, clampf(-up * 1.6 - 0.2, 0.0, 1.0))
	var side := absf(sin(ang))
	var y := up   # -1..1
	var n := _hash3(t * 37.0, ang * 11.0, float(seed))
	match String(look.pattern):
		"bars_faint":
			var b := 0.5 + 0.5 * sin(t * 42.0)
			if b > 0.72 and y > -0.3:
				c = c.darkened(0.14)
		"bars_ocellus":
			var b2 := 0.5 + 0.5 * sin((t - 0.1) * 28.0)
			if b2 > 0.78 and y > -0.45 and t > 0.15 and t < 0.85:
				c = c.darkened(0.45)
			# ocelo (o "olho" do rabo): mancha escura com aro amarelo no pedúnculo
			var dd := Vector2((t - 0.93) * 5.0, y * 0.9 - 0.1).length()
			if dd < 0.16:
				c = Color(0.08, 0.06, 0.05)
			elif dd < 0.26:
				c = Color(0.98, 0.75, 0.15)
		"spot_tail":
			if Vector2((t - 0.94) * 4.0, y).length() < 0.32:
				c = Color(0.07, 0.07, 0.07)
		"stripes_dark":
			if absf(sin(y * 9.0)) > 0.86 and y > -0.2:
				c = c.darkened(0.25)
		"lateral_line":
			if absf(y - 0.05) < 0.06 and t > 0.18:
				c = Color(0.08, 0.08, 0.08)
		"rainbow":
			if absf(y) < 0.28 and t > 0.12:
				c = c.lerp(Color(0.92, 0.45, 0.55), 0.7 * (1.0 - absf(y) / 0.28))
			if n > 0.84 and y > -0.1:
				c = c.darkened(0.5)
		"stripes_dots":
			if absf(fmod(y * 6.0 + 10.0, 1.0) - 0.5) < 0.13 and fmod(t * 30.0, 1.0) < 0.45 and y > -0.5 and t > 0.12:
				c = c.darkened(0.42)
		"spots_dark":
			if n > 0.73 and y > -0.35 and t > 0.06:
				c = c.darkened(0.6)
		"dots_three":
			for k in 3:
				if Vector2((t - (0.32 + k * 0.22)) * 4.5, y - 0.05).length() < 0.2:
					c = c.darkened(0.6)
		"blotches":
			var bn := _hash3(floorf(t * 9.0), floorf(y * 3.0), float(seed))
			if bn > 0.55 and y > -0.4:
				c = c.darkened(0.35)
	return c


static func _hash3(a: float, b: float, c: float) -> float:
	var x := sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453
	return x - floorf(x)


static func _build(look: Dictionary, seed: int) -> ArrayMesh:
	var sh: Array = SHAPES.get(String(look.shape), SHAPES["slim"])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 26
	var seg := 16
	var z0 := -0.5
	var z1 := 0.33       # fim do corpo; o rabo vai até 0,5
	var pts := []        # [ring][seg] -> [pos, color]
	for i in rings + 1:
		var t := float(i) / rings
		var z := lerpf(z0, z1, t)
		var pr := _profile(t, sh)
		var ring := []
		for k in seg:
			var a := TAU * k / seg
			var y := cos(a) * pr.x
			var x := sin(a) * pr.y
			# barriga um pouco mais cheia que o dorso
			if cos(a) < 0.0:
				y *= 1.08
			var p := Vector3(x, y, z)
			ring.append([p, _color_at(look, t, a, seed)])
		pts.append(ring)
	for i in rings:
		for k in seg:
			var a: Array = pts[i][k]
			var b: Array = pts[i][(k + 1) % seg]
			var c: Array = pts[i + 1][(k + 1) % seg]
			var d: Array = pts[i + 1][k]
			for v in [a, c, b, a, d, c]:
				var vp: Vector3 = v[0]
				var nrm := Vector3(vp.x, vp.y, 0.0).normalized()
				st.set_normal(nrm if nrm.length_squared() > 0.0 else Vector3.FORWARD)
				var col: Color = v[1]
				st.set_color(Color(col.r, col.g, col.b, 1.0))
				st.add_vertex(vp)
	# focinho fechado
	var tip := Vector3(0, 0, z0 - 0.005)
	for k in seg:
		var a2: Array = pts[0][k]
		var b2: Array = pts[0][(k + 1) % seg]
		for v in [[tip, a2[1]], a2, b2]:
			st.set_normal(Vector3.FORWARD)
			var col2: Color = v[1]
			st.set_color(Color(col2.r, col2.g, col2.b, 1.0))
			st.add_vertex(v[0])
	var fin: Color = look.fin
	var pend := _profile(1.0, sh)
	# nadadeira caudal
	if bool(sh[4]):
		_fin(st, [Vector3(0, pend.x * 0.8, z1 - 0.01), Vector3(0, 0.13, 0.5), Vector3(0, 0.02, 0.42), Vector3(0, -0.13, 0.5),
			Vector3(0, -pend.x * 0.8, z1 - 0.01)], fin)
	else:
		_fin(st, [Vector3(0, pend.x * 0.8, z1 - 0.01), Vector3(0, 0.12, 0.47), Vector3(0, 0.0, 0.5), Vector3(0, -0.12, 0.47),
			Vector3(0, -pend.x * 0.8, z1 - 0.01)], fin)
	# dorsal
	var hd := _profile(0.38, sh).x
	var hd2 := _profile(0.62, sh).x
	var dorsal_h := 0.09 if String(look.shape) in ["perch", "deep"] else 0.06
	_fin(st, [Vector3(0, hd * 0.92, lerpf(z0, z1, 0.3)), Vector3(0, hd + dorsal_h, lerpf(z0, z1, 0.4)),
		Vector3(0, hd2 + dorsal_h * 0.5, lerpf(z0, z1, 0.66)), Vector3(0, hd2 * 0.92, lerpf(z0, z1, 0.7))], fin)
	# adiposa (bagres, dourado, truta, piau)
	if String(look.shape) in ["catfish", "salmon"]:
		var ha := _profile(0.82, sh).x
		_fin(st, [Vector3(0, ha * 0.9, lerpf(z0, z1, 0.78)), Vector3(0, ha + 0.03, lerpf(z0, z1, 0.84)),
			Vector3(0, ha * 0.9, lerpf(z0, z1, 0.9))], fin)
	# anal
	var hb := _profile(0.7, sh).x
	_fin(st, [Vector3(0, -hb * 0.95, lerpf(z0, z1, 0.62)), Vector3(0, -hb - 0.05, lerpf(z0, z1, 0.72)),
		Vector3(0, -hb * 0.9, lerpf(z0, z1, 0.82))], fin)
	# peitorais e ventrais (dos dois lados)
	for sx: float in [-1.0, 1.0]:
		var pp := _profile(0.2, sh)
		_fin(st, [Vector3(sx * pp.y * 0.95, -pp.x * 0.3, lerpf(z0, z1, 0.18)), Vector3(sx * (pp.y + 0.06), -pp.x * 0.6, lerpf(z0, z1, 0.3)),
			Vector3(sx * pp.y * 0.9, -pp.x * 0.5, lerpf(z0, z1, 0.26))], fin)
		var pv := _profile(0.42, sh)
		_fin(st, [Vector3(sx * pv.y * 0.5, -pv.x * 0.95, lerpf(z0, z1, 0.4)), Vector3(sx * (pv.y * 0.6 + 0.02), -pv.x - 0.045, lerpf(z0, z1, 0.5)),
			Vector3(sx * pv.y * 0.4, -pv.x * 0.9, lerpf(z0, z1, 0.5))], fin)
		# olho: disco escuro com aro claro
		var pe := _profile(0.09, sh)
		var eye_c := Vector3(sx * pe.y * 0.92, pe.x * 0.35, lerpf(z0, z1, 0.08))
		_disc(st, eye_c, Vector3(sx, 0, 0), 0.022, Color(0.85, 0.75, 0.4))
		_disc(st, eye_c + Vector3(sx * 0.002, 0, 0), Vector3(sx, 0, 0), 0.013, Color(0.03, 0.03, 0.03))
		# barbilhões (bagres)
		if bool(sh[5]):
			var root := Vector3(sx * 0.03, -0.01, z0 + 0.02)
			_barbel(st, root, root + Vector3(sx * 0.22, -0.02, 0.2), Color(0.2, 0.18, 0.15))
			_barbel(st, Vector3(sx * 0.015, -0.04, z0 + 0.03), Vector3(sx * 0.09, -0.12, z0 + 0.14), Color(0.25, 0.22, 0.18))
	st.index()
	return st.commit()


static func _fin(st: SurfaceTool, poly: Array, col: Color) -> void:
	# leque de triângulos (frente e verso), alfa baixo marca "nadadeira" para o shader
	var c := Color(col.r, col.g, col.b, 0.0)
	for i in range(1, poly.size() - 1):
		var a: Vector3 = poly[0]
		var b: Vector3 = poly[i]
		var d: Vector3 = poly[i + 1]
		var n := (b - a).cross(d - a).normalized()
		for v in [a, b, d]:
			st.set_normal(n)
			st.set_color(c)
			st.add_vertex(v)
		for v in [a, d, b]:
			st.set_normal(-n)
			st.set_color(c)
			st.add_vertex(v)


static func _disc(st: SurfaceTool, c: Vector3, n: Vector3, r: float, col: Color) -> void:
	var u := Vector3(0, 1, 0)
	var w := n.cross(u).normalized()
	for i in 8:
		var a := TAU * i / 8.0
		var b := TAU * (i + 1) / 8.0
		for v in [c, c + (u * cos(a) + w * sin(a)) * r, c + (u * cos(b) + w * sin(b)) * r]:
			st.set_normal(n)
			st.set_color(Color(col.r, col.g, col.b, 1.0))
			st.add_vertex(v)


static func _barbel(st: SurfaceTool, a: Vector3, b: Vector3, col: Color) -> void:
	var d := (b - a)
	var side := d.cross(Vector3.UP).normalized() * 0.004
	var c := Color(col.r, col.g, col.b, 0.0)
	for v in [a - side, a + side, b, b, a + side, a - side]:
		st.set_normal(Vector3.UP)
		st.set_color(c)
		st.add_vertex(v)
