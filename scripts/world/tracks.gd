class_name Tracks
extends Node3D
## Rastros dos bichos: pegadas (casco de cervo, pata de lobo, casco fendido do javali), gotas de
## sangue de bicho ferido e tufos de pelo presos no mato. Ficam no chão alguns minutos (as velhas
## vão sumindo) — na lama, na terra e na neve dá para segui-los.
##
## Desenho barato: uma MultiMesh por tipo (um desenho por tipo para centenas de marcas), anel de
## posições reaproveitado. Para examinar, um único ponto interativo ("Examinar rastro") anda até
## a marca mais perto do jogador. Examinar diz a espécie, há quanto tempo passou, para onde foi e
## se está ferido; e "acende" as próximas marcas daquele bicho por um tempo (instinto de caçador).

static var instance: Tracks

const MAX := 320
const LIFE := 540.0            # s até sumir
const KINDS := ["hoof", "paw", "boar", "blood", "fur", "giant"]
const NAMES := {"deer": "cervo", "wolf": "lobo", "boar": "javali", "white_stag": "cervo enorme",
	"iron_tusk": "javali gigantesco", "elder_wolf": "lobo descomunal"}

var _mm := {}         # kind -> MultiMesh
var _pos := {}        # kind -> Array[Vector3]
var _yaw := {}
var _time := {}       # s (relógio próprio)
var _who := {}        # kind -> Array[int] (id do bicho)
var _what := {}       # kind -> Array[String] (espécie / lendário)
var _hurt := {}       # kind -> Array[bool]
var _head := {}       # kind -> próximo índice do anel
var _clock := 0.0
var _follow_id := 0
var _follow_t := 0.0
var _spot: Area3D
var _spot_info := {}
var _refresh := 0.0
var _player: Node3D


func _ready() -> void:
	instance = self
	add_to_group("tracks")
	for k in KINDS:
		_pos[k] = []
		_yaw[k] = []
		_time[k] = []
		_who[k] = []
		_what[k] = []
		_hurt[k] = []
		_head[k] = 0
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _mesh_for(k)
		mm.instance_count = MAX
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.name = "Tracks_" + k
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-3000, -500, -3000), Vector3(6000, 1500, 6000))
		add_child(mi)
		_mm[k] = mm
	_spot = Area3D.new()
	_spot.name = "TrackSpot"
	_spot.collision_layer = 0
	_spot.collision_mask = 0
	_spot.set_script(load("res://scripts/world/track_spot.gd"))
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.6
	cs.shape = sh
	_spot.add_child(cs)
	add_child(_spot)
	_spot.set("tracks", self)


static func kind_for(species: String) -> String:
	match species:
		"deer", "white_stag":
			return "hoof"
		"wolf":
			return "paw"
		"boar":
			return "boar"
	return "giant"


## Marca no chão (pegada, sangue ou pelo). who = id do bicho (para seguir o mesmo rastro).
func add(kind: String, at: Vector3, yaw: float, who: int, what: String, hurt := false) -> void:
	if not _mm.has(kind):
		return
	var i: int = _head[kind]
	var arr_p: Array = _pos[kind]
	if arr_p.size() < MAX:
		arr_p.append(at)
		(_yaw[kind] as Array).append(yaw)
		(_time[kind] as Array).append(_clock)
		(_who[kind] as Array).append(who)
		(_what[kind] as Array).append(what)
		(_hurt[kind] as Array).append(hurt)
		i = arr_p.size() - 1
	else:
		arr_p[i] = at
		_yaw[kind][i] = yaw
		_time[kind][i] = _clock
		_who[kind][i] = who
		_what[kind][i] = what
		_hurt[kind][i] = hurt
	_head[kind] = (i + 1) % MAX
	var mm: MultiMesh = _mm[kind]
	mm.visible_instance_count = arr_p.size()
	var s := 1.0
	if kind == "giant":
		s = 1.6
	elif kind == "fur":
		s = randf_range(0.8, 1.2)
	var b := Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s))
	var lift := 0.45 if kind == "fur" else 0.03
	mm.set_instance_transform(i, Transform3D(b, at + Vector3.UP * lift))
	mm.set_instance_color(i, _color(kind, 0.0, who == _follow_id and _follow_t > 0.0))


func _color(kind: String, age: float, lit: bool) -> Color:
	var a := clampf(1.0 - age / LIFE, 0.0, 1.0)
	if lit:
		return Color(1.6, 1.25, 0.45, 0.95)
	match kind:
		"blood":
			return Color(0.42, 0.03, 0.02, 0.9 * a)
		"fur":
			return Color(0.6, 0.5, 0.4, a)
	return Color(0.16, 0.12, 0.09, 0.85 * a)


func _process(delta: float) -> void:
	_clock += delta
	if _follow_t > 0.0:
		_follow_t -= delta
		if _follow_t <= 0.0:
			_relight()
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 0.3
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	# o ponto "Examinar rastro" vai para a marca mais perto do jogador (até 2,5 m)
	var best := {}
	var bd := 2.5
	for k in KINDS:
		var arr: Array = _pos[k]
		for i in arr.size():
			var p: Vector3 = arr[i]
			if absf(p.x - _player.global_position.x) > bd or absf(p.z - _player.global_position.z) > bd:
				continue
			var age: float = _clock - float(_time[k][i])
			if age > LIFE:
				continue
			var d := p.distance_to(_player.global_position)
			if d < bd:
				bd = d
				best = {"kind": k, "i": i, "pos": p}
	if best.is_empty():
		_spot.collision_layer = 0
		_spot_info = {}
	else:
		_spot.collision_layer = 4
		_spot.global_position = best.pos + Vector3.UP * 0.3
		_spot_info = best
	# envelhecimento: de tempos em tempos refaz a cor (some devagar)
	if Engine.get_process_frames() % 20 == 0:
		_relight()


func _relight() -> void:
	for k in KINDS:
		var mm: MultiMesh = _mm[k]
		var arr: Array = _pos[k]
		for i in arr.size():
			var age: float = _clock - float(_time[k][i])
			mm.set_instance_color(i, _color(k, age, _follow_t > 0.0 and int(_who[k][i]) == _follow_id))


## O que o rastro diz (examinado de joelhos). Também "acende" as próximas marcas do mesmo bicho.
func read_spot() -> String:
	if _spot_info.is_empty():
		return ""
	var k: String = _spot_info.kind
	var i: int = _spot_info.i
	var who: int = _who[k][i]
	var what: String = _what[k][i]
	var age: float = _clock - float(_time[k][i])
	var mins := int(age / 60.0)
	var fresh := "fresquinho, passou agora" if age < 45.0 else ("de %d minuto%s atrás" % [maxi(mins, 1), "" if mins <= 1 else "s"])
	var name: String = NAMES.get(what, what)
	var txt := ""
	match k:
		"blood":
			txt = "Sangue de %s, %s. Está ferido — não vai longe." % [name, fresh]
		"fur":
			txt = "Tufo de pelo de %s preso no mato, %s." % [name, fresh]
		_:
			var n := _count_of(who)
			txt = "Pegadas de %s, %s%s." % [name, fresh, " — várias, um bando" if n > 18 else ""]
	# direção: a marca mais nova do mesmo bicho
	var newest := _newest_of(who)
	if newest != Vector3.INF and _player:
		txt += " Seguiu para o %s." % Rumors.direction_word(_spot_info.pos, newest)
	if _is_hurt(who) and k != "blood":
		txt += " Há sangue junto: está ferido."
	if what in ["white_stag", "iron_tusk", "elder_wolf"]:
		txt += " Nunca vi marcas desse tamanho..."
	_follow_id = who
	_follow_t = 90.0
	_relight()
	Reputation.deed("rastros")
	return txt


func _count_of(who: int) -> int:
	var n := 0
	for k in KINDS:
		for w in _who[k]:
			if int(w) == who:
				n += 1
	return n


func _newest_of(who: int) -> Vector3:
	var best := Vector3.INF
	var bt := -1.0
	for k in KINDS:
		var arr: Array = _who[k]
		for i in arr.size():
			if int(arr[i]) == who and float(_time[k][i]) > bt:
				bt = float(_time[k][i])
				best = _pos[k][i]
	return best


func _is_hurt(who: int) -> bool:
	for i in (_who["blood"] as Array).size():
		if int(_who["blood"][i]) == who:
			return true
	return false


## Para testes e para o caçador: quantas marcas recentes perto de um ponto.
func count_near(p: Vector3, r: float, kind := "") -> int:
	var n := 0
	for k in KINDS:
		if kind != "" and k != kind:
			continue
		for q in _pos[k]:
			if (q as Vector3).distance_to(p) < r:
				n += 1
	return n


func following() -> int:
	return _follow_id if _follow_t > 0.0 else 0


# ---------------------------------------------------------------- desenho das marcas

func _mesh_for(kind: String) -> Mesh:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _texture(kind)
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 45.0
	m.distance_fade_max_distance = 30.0
	if kind == "fur":
		var q := QuadMesh.new()
		q.size = Vector2(0.14, 0.12)
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		m.billboard_keep_scale = true
		q.material = m
		return q
	var p := PlaneMesh.new()
	p.size = Vector2(0.16, 0.2) if kind != "blood" else Vector2(0.22, 0.22)
	if kind == "giant":
		p.size = Vector2(0.2, 0.24)
	p.material = m
	return p


func _texture(kind: String) -> ImageTexture:
	var n := 48
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var blobs: Array = []    # [cx, cy, rx, ry] (0..1)
	match kind:
		"hoof", "boar":
			blobs = [[0.36, 0.42, 0.12, 0.27], [0.64, 0.42, 0.12, 0.27]]
			if kind == "boar":
				blobs += [[0.28, 0.82, 0.06, 0.07], [0.72, 0.82, 0.06, 0.07]]
				blobs[0][3] = 0.2
				blobs[1][3] = 0.2
		"paw", "giant":
			blobs = [[0.5, 0.66, 0.2, 0.17], [0.3, 0.38, 0.07, 0.09], [0.43, 0.27, 0.07, 0.09],
				[0.57, 0.27, 0.07, 0.09], [0.7, 0.38, 0.07, 0.09]]
		"blood":
			for k in 7:
				blobs.append([randf_range(0.25, 0.75), randf_range(0.25, 0.75), randf_range(0.04, 0.12), randf_range(0.04, 0.12)])
		"fur":
			for k in 9:
				blobs.append([0.5 + randf_range(-0.25, 0.25), randf_range(0.2, 0.8), 0.04, 0.3])
	for y in n:
		for x in n:
			var u := (x + 0.5) / n
			var v := (y + 0.5) / n
			var a := 0.0
			for b in blobs:
				var dx := (u - float(b[0])) / float(b[2])
				var dy := (v - float(b[1])) / float(b[3])
				var r := dx * dx + dy * dy
				if r < 1.0:
					a = maxf(a, clampf((1.0 - r) * 3.0, 0.0, 1.0))
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
