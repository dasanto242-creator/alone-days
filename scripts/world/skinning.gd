class_name Skinning
extends Node3D
## Esfolar um bicho abatido, etapa por etapa e tudo com animação:
##   1. chega do lado da barriga e se ajoelha, tira a faca da cintura;
##   2. abre o couro em cortes longos (faca, sangue no chão);
##   3. arranca o couro puxando com as duas mãos (a carne vermelha vai aparecendo por baixo);
##      o couro fica dobrado no chão ao lado;
##   4. corta a carne em pedaços (cada golpe, um pedaço cai no couro), separa ossos e troféus;
##   5. guarda a faca e recolhe os montes (carne, couro, ossos/troféus) para a bolsa.
## Mexer o direcional ou levar um golpe interrompe: o que já foi cortado fica no chão e o bicho
## fica com "Continuar esfolando". O nó fica preso no bicho (é ele que segura os pedaços).

enum St { APPROACH, CUT, PULL, CARVE, COLLECT, DONE }

const HIDES := [&"deer_hide", &"wolf_pelt", &"boar_hide", &"white_stag_pelt", &"elder_pelt"]
const MEATS := [&"venison", &"boar_meat"]
const FUR := {"deer": Color(0.55, 0.38, 0.22), "wolf": Color(0.45, 0.43, 0.4), "boar": Color(0.27, 0.2, 0.15)}

var animal: Animal
var player: PlayerController
var stage: St = St.APPROACH
var loot: Array = []
var _t := 0.0
var _stage_len := 0.0
var _hp0 := 0.0
var _beat := 0.0
var _carved := 0
var _hide: Node3D
var _pile_meat: Array[Node3D] = []
var _pile_other: Array[Node3D] = []
var _flesh: StandardMaterial3D
var _base: Vector3
var _right: Vector3
var _fwd: Vector3
var _collect_queue: Array = []
var _slow := 1.0


static func for_animal(a: Animal) -> Skinning:
	var s := a.get_node_or_null("Skinning") as Skinning
	if s == null:
		s = Skinning.new()
		s.name = "Skinning"
		s.animal = a
		s.loot = Hunting.loot_for(a)
		s._slow = 1.4 if a.legend != "" else (0.6 if a.young else 1.0)
		a.add_child(s)
	return s


func is_done() -> bool:
	return stage == St.DONE


func is_working() -> bool:
	return player != null and stage != St.DONE


## Começa ou continua. Volta false se não deu (jogador ocupado...).
func begin(p: PlayerController) -> bool:
	if stage == St.DONE or player != null:
		return false
	player = p
	_hp0 = p.stats.health
	p.call("_lower_weapon")
	p.call("_set_sprinting", false)
	if p.is_crouching:
		p.call("_set_crouching", false)
	p.set("_busy", 1e6)
	# lado da barriga: o bicho deitado de lado tem as patas para o +X dele
	var side := animal.global_basis.x.normalized()
	var to_p := p.global_position - animal.global_position
	if to_p.dot(side) < 0.0:
		side = -side   # já está do outro lado: ajoelha do lado em que chegou
	var reach := 0.82 * (animal.get_node("Visual") as Node3D).scale.x if animal.legend != "" else 0.82
	var spot := animal.global_position + side * reach
	spot.y = p.global_position.y
	_fwd = -side
	_fwd.y = 0.0
	_fwd = _fwd.normalized()
	_right = _fwd.cross(Vector3.UP).normalized()
	_base = spot
	var tw := p.create_tween()
	tw.tween_property(p, "global_position", spot, 0.35).set_trans(Tween.TRANS_SINE)
	p.rotation.y = atan2(-_fwd.x, -_fwd.z)
	p.animator().look_at_point(animal.global_position + Vector3.UP * 0.2)
	if stage == St.APPROACH:
		_enter(St.CUT)
	else:
		_enter(stage)   # continuar de onde parou
		Events.notify.emit("Continuando a esfolar")
	return true


func _enter(s: St) -> void:
	stage = s
	_t = 0.0
	_beat = 0.25
	var anim := player.animator()
	match s:
		St.CUT:
			anim.set_pose(&"skin_cut")
			anim.set_tool(&"knife")
			Sfx.play_3d(&"sword_draw", player.global_position + Vector3.UP, -14.0)
			_stage_len = 3.4 * _slow
			Events.notify.emit("Abrindo o couro com a faca")
		St.PULL:
			if not _has_hide():
				_enter(St.CARVE)
				return
			anim.set_pose(&"skin_pull")
			anim.set_tool(&"")
			_stage_len = 3.2 * _slow
			_make_flesh()
			Events.notify.emit("Arrancando o couro")
		St.CARVE:
			anim.set_pose(&"carve_meat")
			anim.set_tool(&"knife")
			_stage_len = maxf(1.2, anim.anim_length(&"carve_meat")) * float(_carve_count()) + 0.4
			if _flesh:
				_flesh.albedo_color.a = 0.9
			Events.notify.emit("Cortando a carne")
		St.COLLECT:
			anim.set_pose(&"")
			anim.set_tool(&"")
			anim.look_at_point(Vector3.ZERO, false)
			_collect_queue = []
			if not _pile_meat.is_empty():
				_collect_queue.append("meat")
			if is_instance_valid(_hide):
				_collect_queue.append("hide")
			_collect_queue.append("rest")
			_stage_len = 0.0
			_next_pickup()


func _process(delta: float) -> void:
	if player == null or stage == St.DONE:
		return
	if not is_instance_valid(player) or not is_instance_valid(animal):
		_stop(false)
		return
	_t += delta
	# interrompido: levou golpe ou mexeu o direcional
	if _t > 0.6 and stage != St.COLLECT:
		var mv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if player.stats.health < _hp0 - 0.5 or mv.length() > 0.55 or player.stats.is_dead:
			_stop(true)
			return
	var anim := player.animator()
	match stage:
		St.CUT:
			var cyc := maxf(0.6, anim.anim_length(&"skin_cut"))
			_beat -= delta
			if _beat <= 0.0:
				_beat = cyc
				get_tree().create_timer(cyc * 0.3, false).timeout.connect(_cut_fx)
			if _t >= _stage_len:
				_enter(St.PULL)
		St.PULL:
			var cyc2 := maxf(0.6, anim.anim_length(&"skin_pull"))
			_beat -= delta
			if _beat <= 0.0:
				_beat = cyc2
				get_tree().create_timer(cyc2 * 0.25, false).timeout.connect(func() -> void:
					if is_instance_valid(self) and stage == St.PULL:
						Sfx.play_3d(&"hide_tear", animal.global_position, -6.0))
			if _flesh:
				_flesh.albedo_color.a = clampf(_t / _stage_len, 0.0, 1.0) * 0.9
			if _t >= _stage_len:
				_lay_hide()
				_enter(St.CARVE)
		St.CARVE:
			var cyc3 := maxf(0.5, anim.anim_length(&"carve_meat"))
			_beat -= delta
			if _beat <= 0.0 and _carved < _carve_count():
				_beat = cyc3
				# a faca desce em ~70% do ciclo: o pedaço cai junto
				get_tree().create_timer(cyc3 * 0.72, false).timeout.connect(_chop)
			if _t >= _stage_len and _carved >= _carve_count():
				_enter(St.COLLECT)


# ---------------------------------------------------------------- efeitos de cada etapa

func _cut_fx() -> void:
	if not is_instance_valid(self) or stage != St.CUT or player == null:
		return
	var at := animal.global_position + _right * randf_range(-0.25, 0.25) + Vector3.UP * 0.25
	Sfx.play_3d(&"knife_cut", at, -4.0)
	if randf() < 0.5:
		BloodEffect.spawn(get_tree().current_scene, at, _fwd + Vector3.UP * 0.4)
	if Tracks.instance and randf() < 0.6:
		Tracks.instance.add("blood", animal.global_position + _fwd * randf_range(-0.4, 0.1) + _right * randf_range(-0.4, 0.4),
			randf() * TAU, animal.get_instance_id(), animal.species, true)


func _has_hide() -> bool:
	for e in loot:
		if e[0] in HIDES:
			return true
	return false


func _meat_total() -> int:
	var n := 0
	for e in loot:
		if e[0] in MEATS:
			n += int(e[1])
	return n


func _carve_count() -> int:
	# um golpe por pedaço de carne (até 4) e um para separar ossos/troféus
	return mini(4, _meat_total()) + 1


## A carne vermelha por baixo do couro: uma camada por cima do corpo que vai aparecendo enquanto
## o couro sai (os tufos de pelo da crina e do rabo somem).
func _make_flesh() -> void:
	if _flesh:
		return
	_flesh = StandardMaterial3D.new()
	_flesh.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flesh.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	_flesh.albedo_texture = _flesh_texture()
	_flesh.uv1_triplanar = true
	_flesh.uv1_scale = Vector3(2.2, 2.2, 2.2)
	_flesh.roughness = 0.42
	_flesh.metallic_specular = 0.55
	for mi in animal.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.get_parent() == self or m.mesh == null:
			continue
		var cards := false
		for si in m.mesh.get_surface_count():
			var sm := m.get_active_material(si) as BaseMaterial3D
			if sm and sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				cards = true
		if cards:
			var tw := m.create_tween()
			tw.tween_interval(_stage_len * 0.6)
			tw.tween_callback(m.hide)
		else:
			m.material_overlay = _flesh


static var _flesh_tex: ImageTexture


## Carne crua: vermelho-escuro com variação, veios de gordura clara e membranas (feito uma vez).
static func _flesh_texture() -> ImageTexture:
	if _flesh_tex:
		return _flesh_tex
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var veins: Array = []
	for k in 6:
		veins.append([rng.randf(), rng.randf_range(0.5, 2.5), rng.randf() * TAU])
	for y in n:
		for x in n:
			var u := float(x) / n
			var v := float(y) / n
			var base := Color(0.4, 0.07, 0.06).lerp(Color(0.56, 0.12, 0.1), 0.5 + 0.5 * sin(u * 19.0 + sin(v * 7.0) * 2.0))
			var fat := 0.0
			for vn in veins:
				# faixas onduladas que dão a volta na textura (sem emenda)
				var d := absf(fmod(v + 0.08 * sin(u * TAU * float(vn[1]) + float(vn[2])) - float(vn[0]) + 1.0, 1.0) - 0.5)
				fat = maxf(fat, clampf(1.0 - absf(d - 0.47) / 0.02, 0.0, 1.0))
			var c := base.lerp(Color(0.9, 0.8, 0.7), fat * 0.85)
			c = c.darkened(rng.randf() * 0.08)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	_flesh_tex = ImageTexture.create_from_image(img)
	return _flesh_tex


static var _fur_tex: ImageTexture


static func _fur_texture() -> ImageTexture:
	if _fur_tex:
		return _fur_tex
	var n := 48
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	img.fill(Color(1, 1, 1))
	for k in 260:
		# fios curtos inclinados
		var x0 := rng.randi_range(0, n - 1)
		var y0 := rng.randi_range(0, n - 1)
		var shade := rng.randf_range(0.62, 0.88)
		for t in 5:
			img.set_pixel((x0 + t) % n, (y0 + t * 2) % n, Color(shade, shade, shade))
	img.generate_mipmaps()
	_fur_tex = ImageTexture.create_from_image(img)
	return _fur_tex


func _lay_hide() -> void:
	if is_instance_valid(_hide) or not _has_hide():
		return
	var col: Color = FUR.get(animal.species, Color(0.5, 0.4, 0.3))
	if animal.legend == "white_stag":
		col = Color(0.9, 0.88, 0.84)
	elif animal.legend == "elder_wolf":
		col = Color(0.3, 0.3, 0.33)
	# pelagem na cor da espécie, com fios mais escuros (a textura do corpo vira manchas aqui)
	var fur := StandardMaterial3D.new()
	fur.albedo_color = col
	fur.albedo_texture = _fur_texture()
	fur.uv1_triplanar = true
	fur.uv1_scale = Vector3(4, 4, 4)
	fur.roughness = 1.0
	var inner := StandardMaterial3D.new()
	inner.albedo_color = Color(0.74, 0.58, 0.5)
	inner.roughness = 0.75
	_hide = Node3D.new()
	_hide.name = "Hide"
	add_child(_hide)
	var size := 1.25 if animal.legend != "" else (0.8 if animal.species == "wolf" else 1.0)
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 14
	sphere.rings = 6
	# [escala, posição, giro]: corpo, pescoço, quatro pernas (abas), rabo
	var pieces := [[Vector3(0.66, 0.035, 0.44), Vector3.ZERO, 0.0], [Vector3(0.2, 0.03, 0.18), Vector3(0.38, 0.0, 0.0), 0.0],
		[Vector3(0.08, 0.025, 0.07), Vector3(-0.36, 0.0, 0.0), 0.0]]
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			pieces.append([Vector3(0.32, 0.025, 0.09), Vector3(sx * 0.2, -0.004, sz * 0.27), sz * sx * 0.7])
	for pc in pieces:
		var mi := MeshInstance3D.new()
		mi.mesh = sphere
		mi.scale = pc[0] * size
		mi.position = pc[1] * size
		mi.rotation.y = pc[2]
		mi.material_override = fur
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_hide.add_child(mi)
	# a borda do lado de dentro aparecendo numa dobra
	var fold := MeshInstance3D.new()
	fold.mesh = sphere
	fold.scale = Vector3(0.6, 0.02, 0.1) * size
	fold.position = Vector3(0, 0.018, 0.16) * size
	fold.rotation.x = 0.15
	fold.material_override = inner
	_hide.add_child(fold)
	_hide.global_position = _ground(_base + _fwd * 0.3 - _right * 0.75)
	_hide.rotation.y = atan2(-_fwd.x, -_fwd.z) + 0.3
	_hide.scale = Vector3(0.3, 1.0, 0.2)
	create_tween().tween_property(_hide, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Sfx.play_3d(&"meat_drop", _hide.global_position, -4.0)


func _chop() -> void:
	if not is_instance_valid(self) or stage != St.CARVE or player == null:
		return
	_carved += 1
	Sfx.play_3d(&"knife_cut", animal.global_position, -3.0)
	var piece: MeshInstance3D
	var last := _carved >= _carve_count()
	if not last:
		piece = Props.make("meat_chunk")
		_pile_meat.append(piece)
	else:
		piece = Props.make("trophy" if _has_trophy() else "bones")
		_pile_other.append(piece)
	add_child(piece)
	var i := _pile_meat.size() if not last else 0
	var spot := _base + _fwd * 0.32 + _right * (0.42 + 0.03 * i) + _fwd * (0.06 * (i % 2))
	if last:
		spot = _base + _fwd * 0.5 + _right * 0.25
	var from := animal.global_position + Vector3.UP * 0.3
	piece.global_position = from
	piece.rotation.y = randf() * TAU
	var tw := create_tween()
	tw.tween_property(piece, "global_position", _ground(spot) + Vector3.UP * 0.02 * i, 0.25).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func() -> void: Sfx.play_3d(&"meat_drop", spot, -2.0))


func _has_trophy() -> bool:
	for e in loot:
		if e[0] in [&"antlers", &"tusks", &"fangs", &"iron_tusk"]:
			return true
	return false


# ---------------------------------------------------------------- recolher

func _next_pickup() -> void:
	if not is_instance_valid(self) or player == null:
		return
	if _collect_queue.is_empty():
		_finish()
		return
	var what: String = _collect_queue.pop_front()
	var anim := player.animator()
	var target: Vector3 = _base + _fwd * 0.4
	match what:
		"meat":
			target = (_pile_meat[0] as Node3D).global_position if not _pile_meat.is_empty() else target
		"hide":
			target = _hide.global_position
		"rest":
			if not _pile_other.is_empty():
				target = (_pile_other[0] as Node3D).global_position
	var to := target - player.global_position
	to.y = 0.0
	if to.length() > 0.05:
		player.rotation.y = atan2(-to.x, -to.z)
	var length := anim.play_use(&"pickup")
	if length <= 0.0:
		length = 1.0
	if what == "hide" and is_instance_valid(_hide):
		# enrola o couro antes de pegar
		var tw := create_tween()
		tw.tween_property(_hide, "scale", Vector3(0.35, 2.2, 0.32), length * 0.4).set_trans(Tween.TRANS_SINE)
	get_tree().create_timer(length * 0.5, false).timeout.connect(func() -> void: _take(what))
	get_tree().create_timer(length, false).timeout.connect(_next_pickup)


func _take(what: String) -> void:
	if not is_instance_valid(self) or player == null:
		return
	var ids: Array = []
	match what:
		"meat":
			ids = MEATS
			for n in _pile_meat:
				n.queue_free()
			_pile_meat.clear()
		"hide":
			ids = HIDES
			if is_instance_valid(_hide):
				_hide.queue_free()
		"rest":
			for n in _pile_other:
				n.queue_free()
			_pile_other.clear()
	var got: Array = []
	var keep: Array = []
	for e in loot:
		var is_meat: bool = e[0] in MEATS
		var is_hide: bool = e[0] in HIDES
		var mine := (what == "meat" and is_meat) or (what == "hide" and is_hide) or (what == "rest" and not is_meat and not is_hide)
		if not mine:
			keep.append(e)
			continue
		var n := player.inventory.add_item(e[0], e[1], 100.0)
		if n > 0:
			var d := Items.get_item(e[0])
			got.append("%s x%d" % [d.display_name if d else String(e[0]), n])
		if n < int(e[1]):
			ItemPickup.spawn(get_tree().current_scene, e[0], int(e[1]) - n, 100.0, player.global_position + _fwd * 0.6 + Vector3.UP * 0.4)
	loot = keep
	Sfx.play_3d(&"bag", player.global_position + Vector3.UP, -4.0)
	if not got.is_empty():
		Events.notify.emit("Pegou: " + ", ".join(got))
	elif ids.size() > 0:
		Events.notify.emit("Mochila cheia: ficou no chão")


func _finish() -> void:
	stage = St.DONE
	var p := player
	player = null
	if is_instance_valid(p):
		p.set("_busy", 0.0)
		p.animator().set_pose(&"")
		p.animator().set_tool(&"")
		p.animator().look_at_point(Vector3.ZERO, false)
	Hunting.on_skinned(animal)
	animal.call("_after_skinned")


## Interrompido: guarda a faca, levanta; o que já saiu fica no chão (o couro, os pedaços).
func _stop(resumable: bool) -> void:
	var p := player
	player = null
	if is_instance_valid(p):
		p.set("_busy", 0.0)
		p.animator().set_pose(&"")
		p.animator().set_tool(&"")
		p.animator().look_at_point(Vector3.ZERO, false)
	if resumable and stage != St.DONE:
		Events.notify.emit("Parou de esfolar (dá para continuar depois)")


func _ground(p: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 2.0, 1)
	var hit := space.intersect_ray(q)
	return (hit.position as Vector3) + Vector3.UP * 0.02 if not hit.is_empty() else p
