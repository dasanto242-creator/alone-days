class_name BreathPuffs
extends Node3D
## Bafo visível no frio, saindo da BOCA (ponto preso ao osso da cabeça, segue o rosto quando a
## cabeça baixa ou vira). Nuvenzinhas macias (textura redonda) que nascem na expiração, vão para
## a frente, sobem um pouco, crescem, levam o vento e somem. Feito à mão com 8 quadrinhos — sem
## sistema de partículas (no celular as partículas ligando/desligando a cada respiração soltavam
## um quadrado preto e saíam da testa).
## Usado pelo jogador (BodyCondition) e pelos moradores no frio (só de perto).

const POOL := 8
static var _mesh: QuadMesh

var period := 3.2           ## segundos por respiração (cansado: mais curto)
var strength := 1.0         ## 0..1 (quão frio está: bafo mais denso)
var active := false

var _skel: Skeleton3D
var _head := -1
var _off := Vector3.ZERO     # boca no espaço do osso da cabeça
var _dir := Vector3.FORWARD  # para onde sai o ar, no espaço do osso da cabeça
var _t := 0.0
var _spawn_t := 0.0
var _puffs: Array = []       # [MeshInstance3D, velocidade, idade, vida]
var _next := 0


func setup(skel: Skeleton3D) -> bool:
	_skel = skel
	_head = skel.find_bone("head") if skel else -1
	if _head < 0:
		return false
	var rest := skel.get_bone_global_rest(_head)
	var up := Vector3.UP
	var fwd := _forward_in_skeleton(skel)
	# lábios: 12 cm à frente e 2,5 cm abaixo da base do crânio (medido no modelo no Blender)
	var mouth := rest.origin + fwd * 0.125 - up * 0.025
	_off = rest.affine_inverse() * mouth
	_dir = (rest.basis.inverse() * (fwd - up * 0.25)).normalized()
	top_level = true
	if _mesh == null:
		_mesh = QuadMesh.new()
		_mesh.size = Vector2.ONE
		var tex := GradientTexture2D.new()
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		tex.gradient = g
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true   # sem isto o Godot ignora a escala: cada baforada tinha 1 m
		m.albedo_texture = tex
		m.albedo_color = Color(0.93, 0.95, 1.0, 0.26)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
		# perto da câmera some (a baforada passando na frente da lente virava um véu branco que
		# "piscava" a tela inteira a cada respiração)
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 0.6
		m.distance_fade_max_distance = 1.5
		_mesh.material = m
	for i in POOL:
		var mi := MeshInstance3D.new()
		mi.mesh = _mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_puffs.append([mi, Vector3.ZERO, 99.0, 1.0])
	return true


## Frente do corpo no espaço do esqueleto (do calcanhar para a ponta do pé), sem supor eixos.
static func _forward_in_skeleton(skel: Skeleton3D) -> Vector3:
	for pair in [["foot.L", "toe1-1.L"], ["foot.R", "toe1-1.R"], ["foot.L", "toe2-1.L"]]:
		var a := skel.find_bone(pair[0])
		var b := skel.find_bone(pair[1])
		if a >= 0 and b >= 0:
			var d := skel.get_bone_global_rest(b).origin - skel.get_bone_global_rest(a).origin
			d.y = 0.0
			if d.length() > 0.02:
				return d.normalized()
	return Vector3(0, 0, 1)


## Onde fica a boca agora (mundo).
func mouth() -> Vector3:
	return _skel.global_transform * (_skel.get_bone_global_pose(_head) * _off)


func _process(delta: float) -> void:
	if _skel == null or _head < 0:
		return
	_t += delta
	var phase := fmod(_t, period) / period
	if active and phase > 0.56 and phase < 0.74:
		_spawn_t -= delta
		if _spawn_t <= 0.0:
			_spawn_t = 0.1
			_spawn()
	var wind := Vector3.ZERO
	var wt := WorldTime.instance
	if wt:
		var wd: Vector3 = wt.wind_dir()
		wind = Vector3(wd.x, 0.0, wd.z) * wt.wind_strength() * 0.5
	for p: Array in _puffs:
		var mi := p[0] as MeshInstance3D
		if not mi.visible:
			continue
		p[2] = float(p[2]) + delta
		var k := float(p[2]) / float(p[3])
		if k >= 1.0:
			mi.visible = false
			continue
		var v: Vector3 = p[1]
		v = v.lerp(Vector3(0, 0.08, 0) + wind * 0.6, 1.0 - exp(-2.6 * delta))
		p[1] = v
		mi.global_position += v * delta
		# nuvenzinha do tamanho de um punho que abre até ~1 palmo (antes chegava a 40 cm: bola enorme)
		var size := lerpf(0.025, 0.12, sqrt(k)) * (0.8 + 0.3 * strength)
		mi.scale = Vector3.ONE * size
		# aparece rápido, some devagar
		var alpha := minf(k / 0.12, 1.0) * (1.0 - k) * (1.0 - k) * (0.4 + 0.35 * strength)
		mi.transparency = 1.0 - clampf(alpha, 0.0, 1.0)


func _spawn() -> void:
	var p: Array = _puffs[_next]
	_next = (_next + 1) % POOL
	var mi := p[0] as MeshInstance3D
	var head := _skel.global_transform * _skel.get_bone_global_pose(_head)
	var dir := (head.basis * _dir).normalized()
	mi.global_position = head * _off + dir * 0.02
	mi.scale = Vector3.ONE * 0.03
	mi.transparency = 1.0
	mi.visible = true
	p[1] = dir * randf_range(0.28, 0.42) + Vector3(randf_range(-0.03, 0.03), 0.01, randf_range(-0.03, 0.03))
	p[2] = 0.0
	p[3] = randf_range(0.8, 1.15)
