class_name IntroCutscene
extends Cinematic
## Abertura da campanha — "o passado do herói", em quatro atos:
##   1. Infância no Sítio do Riacho: o pai racha lenha, ensina o menino a atirar com o arco,
##      a potra com uma estrela na testa ganha nome, e o pai mostra o esconderijo no assoalho.
##   2. A noite dos Corvos: cavaleiros com tochas, o pai esconde o filho debaixo do piso, luta e
##      cai na frente dele (sem sangue); saqueiam a casa e põem fogo.
##   3. A passagem do tempo: a casa em cinzas, Tomé (o vizinho) acolhe o menino, o túmulo; os
##      anos passando — estrada na chuva, trabalho na vila, fogueira sozinho, treino ao amanhecer.
##   4. A volta: o homem adulto volta às ruínas, acha o alçapão, o baú com o arco do pai, a
##      espada, flechas, a mochila e uma carta (viram itens de verdade). Tomé entrega a égua
##      Estrela, selada. Ele monta (a montaria de verdade do jogo) e parte; a câmera sobe e mostra
##      o vale, a música cresce, e o controle passa para o jogador já cavalgando.
## Pode ser pulada a qualquer momento: vai direto para o estado final (itens, égua ao lado).

const FY := 0.55
const HATCH := Vector3(-1.2, 0.0, -5.1)
const SEED_FATHER := 348
const SEED_CHILD := 4
const SEED_TOME := 410
const C_FATHER := Color(0.98, 0.78, 0.42)
const C_CHILD := Color(0.6, 0.82, 1.0)
const C_TOME := Color(0.7, 0.9, 0.6)
const C_BANDIT := Color(1.0, 0.45, 0.35)
const C_HERO := Color(0.95, 0.95, 0.95)
const MUSIC := "res://assets/audio/music/"

var site: Node3D
var cast := {}
var _root: Node3D
var _movers: Array[Dictionary] = []
var _repeat: Array[Dictionary] = []
var _estrela: Horse
var _fires: Array[CineFx] = []
var _act := 0
## Começar já num ato (ferramenta de capturas/testes).
var start_act := 1


## Começa a abertura (jogo novo). Devolve null se o mundo não tem o sítio.
static func start(tree: SceneTree, act := 1) -> IntroCutscene:
	var s := tree.get_first_node_in_group("homestead") as Node3D
	if s == null:
		Story.intro_done = true
		Story.intro_pending = false
		return null
	var c := IntroCutscene.new()
	c.name = "IntroCutscene"
	c.site = s
	c.start_act = act
	tree.current_scene.add_child(c)
	c.call_deferred("_run")
	return c


# ================================================================ ajudas de cena

func L(x: float, y: float, z: float) -> Vector3:
	return site.global_transform * Vector3(x, y, z)


func Lv(v: Vector3) -> Vector3:
	return site.global_transform * v


func gy() -> float:
	return site.global_position.y


func _actor(key: String, kind: String, look_seed := 0, child := false) -> CineActor:
	var a := CineActor.make(kind, look_seed, "timber", child)
	a.name = key.capitalize()
	_root.add_child(a)
	cast[key] = a
	return a


func put(a: CineActor, x: float, z: float, face: Vector3, inside := false) -> void:
	a.floor_y = gy() + (FY if inside else 0.0)
	a.place(L(x, 0, z), 0.0)
	a.face_to(Lv(face), true)


func go(a: CineActor, x: float, z: float, speed := 1.35, anim := &"walk", stop := &"idle") -> float:
	var to := L(x, 0, z)
	a.walk_to(to, speed, anim, stop)
	return a.eta(to, speed)


func line(a: CineActor, who: String, text: String, dur: float, col: Color) -> void:
	if a:
		a.talk(text, dur * 0.85)
	say(who, text, dur + 0.35, col)


func narr(text: String, dur: float) -> void:
	say("", text, dur + 0.3)


func node(path: String) -> Node3D:
	return site.get_node_or_null(path) as Node3D


func era(past: bool) -> void:
	node("Past").visible = past
	node("Present").visible = not past


func hour(h: float, weather := 0) -> void:
	if WorldTime.instance:
		WorldTime.instance.hour = h
		WorldTime.instance.set_weather(weather, true)


## Repete uma animação de tempos em tempos (rachar lenha), chamando cb a cada golpe.
func repeat(a: CineActor, n: StringName, every: float, cb := Callable(), delay := 0.5) -> void:
	_repeat.append({"a": a, "n": n, "every": every, "t": 0.0, "cb": cb, "delay": delay, "hit": false})


func stop_repeat(a: CineActor) -> void:
	_repeat = _repeat.filter(func(r: Dictionary) -> bool: return r.a != a)


## Move um nó (cavalo) de a para b em `dur` s, seguindo o chão e virando para onde vai.
func move(n: Node3D, a: Vector3, b: Vector3, dur: float) -> void:
	_movers = _movers.filter(func(m: Dictionary) -> bool: return m.n != n)
	_movers.append({"n": n, "a": a, "b": b, "dur": dur, "t": 0.0})


func _ground_at(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 60.0, p.z), Vector3(p.x, p.y - 120.0, p.z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return (hit.position as Vector3).y if hit else p.y


func _process(delta: float) -> void:
	super._process(delta)
	if get_tree().paused:
		return
	for m: Dictionary in _movers:
		var n: Node3D = m.n
		if not is_instance_valid(n):
			continue
		m.t = minf(float(m.t) + delta, float(m.dur))
		var k := float(m.t) / float(m.dur)
		var p: Vector3 = (m.a as Vector3).lerp(m.b, k)
		p.y = _ground_at(p)
		var d: Vector3 = (m.b as Vector3) - (m.a as Vector3)
		n.global_position = p
		if Vector2(d.x, d.z).length() > 0.01:
			n.rotation.y = lerp_angle(n.rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-6.0 * delta))
	_movers = _movers.filter(func(m: Dictionary) -> bool: return float(m.t) < float(m.dur) and is_instance_valid(m.n))
	for r: Dictionary in _repeat:
		var a: CineActor = r.a
		if not is_instance_valid(a):
			continue
		r.t = float(r.t) - delta
		if float(r.t) <= 0.0:
			r.t = float(r.every)
			r.hit = false
			a.play(r.n, 0.12)
			a.anim.seek(0.0, true)
		elif not r.hit and float(r.every) - float(r.t) >= float(r.delay):
			r.hit = true
			if (r.cb as Callable).is_valid():
				(r.cb as Callable).call()


# ---------------------------------------------------------------- objetos

func _prop(path: String, scale := 1.0) -> Node3D:
	var n := (load(path) as PackedScene).instantiate() as Node3D
	n.scale = Vector3.ONE * scale
	return n


func _weapon(id: String, scale := 1.0) -> Node3D:
	return _prop("res://assets/models/weapons/%s.glb" % id, scale)


func _paper() -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.2, 0.003, 0.27)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.85, 0.72)
	m.roughness = 0.95
	bm.material = m
	mi.mesh = bm
	return mi


## Cavalo de cena (sem física): modelo, pelagem, estrela, sela; anima pelo AnimationPlayer.
func _horse(tint: Color, scale := 1.0, star := false, tack := true) -> Node3D:
	var root := Node3D.new()
	var m := _prop("res://assets/models/horse/horse.glb")
	m.name = "Model"
	root.add_child(m)
	root.scale = Vector3.ONE * scale
	_root.add_child(root)
	if tint != Color(1, 1, 1):
		var body := m.find_child("HorseBody", true, false) as MeshInstance3D
		for i in body.mesh.get_surface_count():
			var mat := body.mesh.surface_get_material(i) as StandardMaterial3D
			if mat:
				var c := mat.duplicate() as StandardMaterial3D
				c.albedo_color = tint
				body.set_surface_override_material(i, c)
	if star:
		Horse.add_star(m)
	for n in ["HorseLeather", "HorseIron", "HorseCloth"]:
		var t := m.find_child(n, true, false) as Node3D
		if t:
			t.visible = tack
	var ap := m.find_child("AnimationPlayer", true, false) as AnimationPlayer
	root.set_meta("ap", ap)
	_horse_anim(root, &"idle")
	return root


func _horse_anim(h: Node3D, n: StringName, speed := 1.0) -> void:
	var ap: AnimationPlayer = h.get_meta("ap")
	if ap.has_animation(n):
		ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		ap.play(n, 0.3, speed)


## Cavaleiro em cima do cavalo de cena (no osso da sela).
func _ride(h: Node3D, a: CineActor) -> void:
	var sk := h.find_child("Skeleton3D", true, false) as Skeleton3D
	var bone := sk.find_bone(Horse.SEAT_BONE)
	var ba := BoneAttachment3D.new()
	ba.bone_name = Horse.SEAT_BONE
	sk.add_child(ba)
	if a.get_parent():
		a.get_parent().remove_child(a)
	ba.add_child(a)
	a.floor_y = NAN
	a.transform = sk.get_bone_global_rest(bone).affine_inverse() * Transform3D(Basis(), Horse.SEAT_POINT)
	a.set_process(true)
	a.play(&"horse_gallop", 0.1)
	h.set_meta("rider", a)


func _dismount(h: Node3D) -> void:
	var a: CineActor = h.get_meta("rider", null)
	if a == null:
		return
	a.get_parent().remove_child(a)
	_root.add_child(a)
	h.remove_meta("rider")


func _feather(a: CineActor) -> void:
	var i := a.skel.find_bone("head")
	if i < 0:
		return
	var ba := BoneAttachment3D.new()
	ba.bone_name = "head"
	a.skel.add_child(ba)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.012, 0.26, 0.05)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.03, 0.03, 0.04)
	m.roughness = 0.4
	m.metallic = 0.2
	bm.material = m
	mi.mesh = bm
	ba.add_child(mi)
	var rest := a.skel.get_bone_global_rest(i)
	mi.transform = rest.affine_inverse() * Transform3D(Basis(Vector3.BACK, 0.5) * Basis(Vector3.RIGHT, -0.4),
		rest.origin + Vector3(0.09, 0.08, -0.04))


func _hp(a: CineActor) -> Callable:
	return func() -> Vector3: return a.head_pos() if is_instance_valid(a) else cam.global_position + cam.global_basis.z * -2.0


## Close: câmera de frente para o rosto do ator (side = graus para o lado), aproximando devagar.
func cu(a: CineActor, dist := 1.3, side := 20.0, dh := 0.05, dur := 4.0, fov := 34.0, push := 0.15, shake := 0.0) -> void:
	var dir := a.facing().rotated(Vector3.UP, deg_to_rad(side))
	var p0 := func() -> Vector3: return a.head_pos() + dir * dist + Vector3.UP * dh if is_instance_valid(a) else cam.global_position
	var p1 := func() -> Vector3: return a.head_pos() + dir * (dist - push) + Vector3.UP * dh if is_instance_valid(a) else cam.global_position
	shot(p0, _hp(a), p1, _hp(a), dur, fov, fov - 2.0, shake)


## Por cima do ombro de `a`, olhando o rosto de `b`.
func ots(a: CineActor, b: CineActor, dur := 4.0, fov := 36.0, shake := 0.0, back := 0.85, side := 0.42) -> void:
	var f := b.head_pos() - a.head_pos()
	f.y = 0.0
	f = f.normalized()
	var r := f.cross(Vector3.UP)
	var p0 := func() -> Vector3: return a.head_pos() - f * back + r * side + Vector3.UP * 0.12 if is_instance_valid(a) else cam.global_position
	shot(p0, _hp(b), null, null, dur, fov, fov - 1.5, shake)


## Luz de cinema (preenche o rosto dos atores em interiores escuros).
func key(p: Vector3, energy := 1.0, col := Color(1.0, 0.8, 0.6), rng := 6.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	_root.add_child(l)
	l.global_position = p
	return l


func _fire_at(p: Vector3, size: Vector3, k := 1.0, amount := 40, light_range := 8.0, energy := 2.0) -> CineFx:
	var f := CineFx.fire(size, k, amount, light_range, energy)
	_root.add_child(f)
	f.global_position = p
	_fires.append(f)
	return f


# ================================================================ roteiro

func _run() -> void:
	_root = Node3D.new()
	_root.name = "Cast"
	add_child(_root)
	begin()
	_estrela = Story.mare(get_tree())
	for n in get_tree().get_nodes_in_group("story_npcs"):
		(n as Node3D).visible = false
		(n as Node3D).process_mode = Node.PROCESS_MODE_DISABLED
	# espera a tela de carregamento sumir
	var t0 := Time.get_ticks_msec()
	while is_instance_valid(LoadingScreen.active) and Time.get_ticks_msec() - t0 < 15000:
		await get_tree().process_frame
	bars(true, 0.01)
	if start_act <= 1 and not skipped:
		await _act1()
	if start_act <= 2 and not skipped:
		await _act2()
	if start_act <= 3 and not skipped:
		await _act3()
	if not skipped:
		await _act4()
	if skipped:
		await _skip_to_end()
	else:
		fade_to(1.0, 0.8)
		await get_tree().create_timer(0.85, false).timeout
		_finish(true)
		fade_to(0.0, 1.2)


func _clear_cast() -> void:
	_shot = {}
	for k: String in cast:
		var a: Variant = cast[k]
		if is_instance_valid(a):
			(a as Node).queue_free()
	cast.clear()
	for c in _root.get_children():
		c.queue_free()
	_movers.clear()
	_repeat.clear()
	_fires.clear()
	for n in ["fire_big_loop", "gallop_many_loop", "crickets_loop", "wind_soft_loop", "rain_light_loop"]:
		amb(n, -80.0, 0.5)


func _reset_house() -> void:
	(node("Hatch/Lid") as Node3D).rotation.x = 0.0
	(node("Hatch/FatherChest/Lid") as Node3D).rotation.x = 0.0
	(node("Hatch/FatherChest/Glow") as OmniLight3D).light_energy = 0.0
	(node("Past/Door") as Node3D).rotation.y = 0.0
	(node("Present/HatchDebris") as Node3D).visible = true
	var sad := node("SaddleRack/Saddle")
	if sad:
		sad.visible = true
	if _estrela:
		_estrela.visible = false
		_estrela.process_mode = Node.PROCESS_MODE_DISABLED


# ---------------------------------------------------------------- ATO 1: infância

func _act1() -> void:
	_act = 1
	_clear_cast()
	_reset_house()
	era(true)
	hour(8.3)
	var father := _actor("father", "villager", SEED_FATHER)
	var child := _actor("child", "child", SEED_CHILD, true)
	var foal := _horse(Color(1.0, 0.84, 0.72), 0.56, true, false)
	foal.global_position = L(-12.0, 0, -5.0)
	foal.global_position.y = gy()
	foal.rotation.y = site.global_rotation.y + 0.6
	_horse_anim(foal, &"graze")
	var block := L(-4.62, 0, 3.17)
	put(father, -4.62, 3.95, Vector3(-4.62, 0, 3.17))
	father.hold(_weapon("axe"), "R")
	repeat(father, &"hammer_stake", 1.5, func() -> void: sfx(&"axe_chop", block + Vector3.UP * 0.6, 2.0), 0.62)
	put(child, -5.6, 4.4, Vector3(-7.4, 0, 3.0))
	music(MUSIC + "story_peace.ogg", 3.0, -4.0)
	amb("wind_soft_loop", -20.0, 3.0)
	# Tomada 1: o vale pela manhã, a câmera desce até o sítio
	shot(L(16, 42, 78), L(-2, 2, -2), L(5, 9, 22), L(-3, 1.5, 0), 10.0, 55.0, 48.0)
	fade_to(0.0, 2.5)
	await wait(1.6)
	title_card("Vale do Riacho", "Primavera, quinze anos atrás", 3.6, 1.2)
	for k in 3:
		get_tree().create_timer(1.5 + k * 2.3, false).timeout.connect(func() -> void:
			sfx(&"bird_%d" % (k % 3), L(-8 + k * 9, 6, -10 + k * 4), -6.0))
	await wait(8.4)
	if skipped:
		return
	# Tomada 2: a lenha
	shot(L(-2.0, 1.55, 7.2), L(-4.9, 1.05, 3.4), L(-2.6, 1.45, 6.4), L(-5.2, 1.0, 3.3), 10.5, 42.0, 40.0)
	child.hold(_weapon("firewood"), "R")
	go(child, -7.0, 3.3, 1.2)
	await wait(0.8)
	line(father, Story.FATHER, "Devagar, Elias. Lenha não foge.", 2.8, C_FATHER)
	father.look_at_target(child, 0.8)
	await wait(2.4)
	child.play(&"place_on_table", 0.25)
	child.drop("R")
	await wait(1.3)
	child.face_to(father.head_pos())
	child.look_at_target(father, 1.0)
	child.express(&"smile", 0.9, 2.5)
	line(child, "Elias", "Mas o senhor disse que o inverno foge menos ainda!", 3.0, C_CHILD)
	child.play(&"talk_gesture", 0.3)
	await wait(3.0)
	stop_repeat(father)
	father.play(&"laugh", 0.25)
	father.express(&"smile", 1.0, 2.5)
	sfx(&"crowd_laugh", father.global_position + Vector3.UP * 1.6, -14.0)
	await wait(2.4)
	if skipped:
		return
	# Tomada 3: o arco
	var target := L(9.0, 1.3, 9.0)
	var tdir := (Vector3(9.0, 0, 9.0) - Vector3(2.92, 0, 2.37)).normalized()
	put(child, 2.92, 2.37, Vector3(9.0, 0, 9.0))
	child.drop("R")
	var cbow := _weapon("bow", 0.72)
	child.hold(cbow, "L")
	child.play(&"hold_bow", 0.0)
	father.drop("R")
	put(father, 2.92 - tdir.x * 0.7 - tdir.z * 0.45, 2.37 - tdir.z * 0.7 + tdir.x * 0.45, Vector3(9.0, 0, 9.0))
	father.play(&"crouch_idle", 0.0)
	father.look_at_target(child, 1.0)
	var right := tdir.cross(Vector3.UP)
	var ov := Vector3(2.92, 1.42, 2.37) + right * 0.95 - tdir * 1.5
	shot(Lv(ov), target, Lv(ov + Vector3(0, 0.05, 0) + tdir * 0.25), target, 7.5, 38.0, 32.0)
	await wait(0.6)
	line(father, Story.FATHER, "Respira. Olha só para o centro...", 2.6, C_FATHER)
	await wait(2.6)
	child.play(&"bow_draw", 0.2, 0.6)
	sfx(&"bow_draw", child.global_position + Vector3.UP, -4.0)
	line(father, Story.FATHER, "...e solta junto com o ar.", 2.2, C_FATHER)
	child.express(&"effort", 0.6, 2.0)
	await wait(2.3)
	child.play(&"bow_fire", 0.1)
	sfx(&"bow_release", child.global_position + Vector3.UP, -2.0)
	var arrow := _weapon("arrow")
	_root.add_child(arrow)
	var from := child.global_position + Vector3.UP * 1.05
	var hitp := target + (L(9.0 - tdir.x * 0.08, 0, 9.0 - tdir.z * 0.08) - L(9.0, 0, 9.0)) + Vector3(0.05, 0.04, 0)
	arrow.global_position = from
	arrow.look_at(hitp, Vector3.UP)
	arrow.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
	var tw := create_tween()
	tw.tween_property(arrow, "global_position", hitp, 0.45)
	tw.tween_callback(func() -> void: sfx(&"arrow_hit_wood", hitp, 2.0))
	await wait(0.9)
	var fr := Vector3(2.92, 1.25, 2.37) + tdir * 3.4 + right * 1.6
	shot(Lv(fr), L(2.6, 1.05, 2.1), Lv(fr - tdir * 0.4), L(2.6, 1.05, 2.1), 5.0, 40.0, 36.0)
	child.play(&"cheer", 0.15)
	child.express(&"smile", 1.0, 3.0)
	child.look_at_target(father, 0.8)
	await wait(0.6)
	father.play(&"laugh", 0.3)
	father.express(&"smile", 1.0, 3.0)
	line(father, Story.FATHER, "No meio! Esse é o meu garoto!", 2.6, C_FATHER)
	await wait(3.2)
	if skipped:
		return
	# Tomada 4: a potra (fim de tarde)
	hour(17.6)
	child.drop("L")
	var pc := Vector3(-12.5, 0, -6.0)
	foal.global_position = L(pc.x + 0.4, 0, pc.z + 1.7)
	foal.global_position.y = gy()
	foal.rotation.y = site.global_rotation.y + PI
	_horse_anim(foal, &"idle")
	put(child, pc.x + 0.2, pc.z + 3.6, Vector3(pc.x + 0.4, 0, pc.z + 1.6))
	child.play(&"idle", 0.0)
	put(father, pc.x + 2.4, pc.z + 3.8, Vector3(pc.x + 0.4, 0, pc.z + 1.8))
	father.play(&"idle", 0.0)
	child.look_at_target(L(pc.x + 0.4, 1.0, pc.z + 1.2), 1.0)
	father.look_at_target(child, 0.7)
	shot(L(pc.x - 0.8, 0.85, pc.z + 0.2), L(pc.x + 0.6, 1.05, pc.z + 3.7), L(pc.x - 0.6, 0.95, pc.z + 0.6),
		L(pc.x + 0.8, 1.1, pc.z + 3.7), 8.0, 40.0, 36.0)
	sfx(&"horse_snort", foal.global_position + Vector3.UP * 0.8, -6.0)
	await wait(0.8)
	child.express(&"brows_up", 0.8, 2.0)
	child.express(&"smile", 1.0, 3.0)
	line(child, "Elias", "Pai, olha! Ela tem uma estrela na testa!", 2.8, C_CHILD)
	await wait(3.0)
	line(father, Story.FATHER, "Então já tem nome.", 2.0, C_FATHER)
	father.express(&"smile", 0.7, 2.0)
	await wait(2.2)
	child.look_at_target(father, 1.0)
	line(child, "Elias", "Estrela!", 1.4, C_CHILD)
	child.play(&"cheer", 0.2)
	await wait(1.6)
	shot(L(pc.x + 4.6, 1.5, pc.z + 6.6), L(pc.x + 1.0, 1.0, pc.z + 2.8), L(pc.x + 4.0, 1.45, pc.z + 6.0), L(pc.x + 1.0, 1.0, pc.z + 2.6),
		6.0, 45.0, 42.0)
	father.play(&"wave", 0.3, 0.6)
	line(father, Story.FATHER, "Ela é sua, filho. Cuida dela... que um dia ela cuida de você.", 4.2, C_FATHER)
	await wait(4.6)
	if skipped:
		return
	# Tomada 5: o esconderijo (noite chegando, lareira acesa)
	hour(19.8)
	foal.visible = false
	var hearth := node("Past/HearthFire")
	var hf := _fire_at(hearth.global_position, Vector3(0.5, 0.05, 0.2), 0.55, 18, 0.0, 0.0)
	hf.name = "HearthFx"
	put(father, HATCH.x, HATCH.z + 0.8, HATCH, true)
	father.play(&"kneel_work", 0.0)
	put(child, HATCH.x + 0.95, HATCH.z + 1.25, HATCH, true)
	child.play(&"idle", 0.0)
	child.look_at_target(Lv(HATCH + Vector3(0, FY, 0)), 1.0)
	amb("wind_soft_loop", -26.0, 2.0)
	key(L(-0.3, 2.3, -3.0), 1.4, Color(1.0, 0.72, 0.48), 6.5)
	key(L(-1.6, 1.4, -5.9), 0.6, Color(1.0, 0.6, 0.35), 3.5)
	shot(L(-2.45, 1.55, -2.55), Lv(HATCH + Vector3(0.3, FY + 0.35, 0.4)), L(-2.3, 1.45, -2.8), Lv(HATCH + Vector3(0.3, FY + 0.3, 0.3)),
		6.0, 45.0, 40.0)
	await wait(0.8)
	father.play(&"trunk_open", 0.2)
	sfx(&"door_creak", Lv(HATCH + Vector3(0, FY, 0)), -2.0)
	create_tween().tween_property(node("Hatch/Lid"), "rotation:x", -1.75, 1.1).set_trans(Tween.TRANS_SINE)
	await wait(1.4)
	father.play(&"crouch_idle", 0.4)
	father.look_at_target(child, 1.0)
	line(father, Story.FATHER, "Presta atenção, Elias. Se um dia acontecer alguma coisa...", 3.4, C_FATHER)
	await wait(3.6)
	cu(father, 1.15, 55.0, -0.15, 6.0, 38.0, 0.15)
	line(father, Story.FATHER, "...você se esconde aqui embaixo. E não sai até tudo ficar quieto.", 3.8, C_FATHER)
	father.mood(&"frown", 0.35)
	await wait(4.0)
	line(father, Story.FATHER, "Promete?", 1.6, C_FATHER)
	await wait(1.8)
	shot(L(HATCH.x + 0.35, 1.25, HATCH.z - 0.25), child.head_pos(), null, null, 4.0, 36.0, 32.0)
	child.look_at_target(father, 1.0)
	child.express(&"frown", 0.4, 2.0)
	line(child, "Elias", "...Prometo.", 1.8, C_CHILD)
	await wait(2.4)
	father.mood(&"frown", 0.0)
	if skipped:
		return
	# Tomada 6: a casa iluminada na noite (escurece)
	hour(21.6)
	(node("Hatch/Lid") as Node3D).rotation.x = 0.0
	shot(L(7.5, 2.3, 14.0), L(0, 1.6, -3.5), L(6.0, 2.1, 12.0), L(0, 1.6, -3.5), 6.0, 45.0, 42.0)
	amb("crickets_loop", -12.0, 2.0)
	music_fade(4.5)
	await wait(3.5)
	fade_to(1.0, 2.0)
	await wait(2.4)


# ---------------------------------------------------------------- ATO 2: a noite dos Corvos

func _act2() -> void:
	_act = 2
	_clear_cast()
	_reset_house()
	era(true)
	hour(23.6)
	var father := _actor("father", "villager", SEED_FATHER)
	var child := _actor("child", "child", SEED_CHILD, true)
	var hearth := node("Past/HearthFire")
	var hf := _fire_at(hearth.global_position, Vector3(0.5, 0.05, 0.2), 0.4, 10, 5.0, 0.9)
	hf.set_power(0.5)
	(node("Past/HearthLight") as OmniLight3D).light_energy = 0.4
	key(L(1.2, 2.4, -2.2), 0.7, Color(0.55, 0.65, 1.0), 6.0)
	key(L(-1.0, 2.0, -4.0), 0.35, Color(0.55, 0.65, 1.0), 5.0)
	# o pai cochilando na mesa, o menino dormindo encostado na parede
	put(father, 1.65, -3.3, Vector3(0.7, 0, -3.3), true)
	father.play(&"sit_sleep", 0.0)
	father.mood(&"blink", 1.0)
	put(child, -0.1, -6.25, Vector3(-0.1, 0, -4.0), true)
	child.play(&"sit_sleep", 0.0)
	child.mood(&"blink", 1.0)
	amb("crickets_loop", -11.0, 0.5)
	fade_to(0.0, 2.0)
	cu(father, 1.7, 40.0, 0.1, 7.0, 40.0, 0.4)
	await wait(2.5)
	amb("gallop_many_loop", -24.0, 3.5)
	await wait(2.5)
	sfx(&"horse_neigh", L(0, 4, 30), 2.0)
	await wait(0.6)
	father.mood(&"blink", 0.0)
	father.play(&"startle", 0.15)
	father.express(&"brows_up", 1.0, 1.5)
	amb("crickets_loop", -80.0, 1.0)
	music(MUSIC + "story_raid.ogg", 0.5, -3.0)
	await wait(1.3)
	if skipped:
		return
	# cavaleiros com tochas subindo a encosta
	var riders: Array[Node3D] = []
	for k in 3:
		var h := _horse(Color(0.28, 0.24, 0.22) if k != 1 else Color(0.5, 0.36, 0.28))
		var r := _actor("bandit%d" % k, "bandit")
		_ride(h, r)
		r.hold(CineFx.torch(), "R" if k == 1 else "L")
		if k == 0:
			_feather(r)
			r.scale = Vector3.ONE * 1.04
		_horse_anim(h, &"gallop")
		var start := L(-3.0 + k * 3.0, 0, 70.0 + k * 4.0)
		var stop := L(-3.5 + k * 3.5, 0, 11.0 + k * 1.5)
		h.global_position = start
		move(h, start, stop, 6.5)
		riders.append(h)
	put(father, 1.1, -1.75, Vector3(1.1, 0, 4.0), true)
	father.play(&"idle", 0.2)
	father.mood(&"frown", 0.6)
	# lá fora, no escuro: as tochas subindo a encosta (o canto da casa no quadro)
	shot(L(3.6, 1.1, 0.6), L(0.0, 1.8, 40.0), L(3.4, 1.15, 1.2), L(0.0, 1.8, 24.0), 6.0, 44.0, 40.0, 0.3)
	amb("gallop_many_loop", -8.0, 4.0)
	await wait(3.2)
	# o rosto dele na janela, a luz das tochas
	cu(father, 1.6, 10.0, 0.0, 3.0, 32.0, 0.3, 0.3)
	key(father.head_pos() + father.facing() * 1.2, 0.8, Color(1.0, 0.55, 0.25), 4.0)
	line(father, Story.FATHER, "...Corvos.", 1.6, C_FATHER)
	await wait(2.4)
	for h in riders:
		_horse_anim(h, &"idle")
		var r: CineActor = h.get_meta("rider")
		r.play(&"horse_ride", 0.2)
	amb("gallop_many_loop", -80.0, 1.0)
	if skipped:
		return
	# acorda o menino e o esconde
	put(father, -0.1 + 0.5, -6.25 + 0.75, Vector3(-0.1, 0, -6.25), true)
	father.play(&"crouch_idle", 0.0)
	father.look_at_target(child, 1.0)
	child.mood(&"blink", 0.0)
	ots(father, child, 3.5, 40.0, 0.4)
	line(father, Story.FATHER, "Elias! Acorda. Pro esconderijo, agora!", 2.6, C_FATHER)
	await wait(0.6)
	child.play(&"stand_up", 0.2)
	child.express(&"brows_up", 1.0, 2.0)
	child.look_at_target(father, 1.0)
	await wait(2.0)
	# lado a lado: o pai abre o alçapão, o menino desce
	shot(L(1.4, 2.7, -6.2), Lv(HATCH + Vector3(0.3, FY + 0.4, 0.3)), L(1.3, 2.6, -6.0), Lv(HATCH + Vector3(0.2, FY + 0.3, 0.2)),
		3.0, 46.0, 44.0, 0.5)
	put(father, HATCH.x + 0.1, HATCH.z + 0.85, HATCH, true)
	father.play(&"trunk_open", 0.2)
	create_tween().tween_property(node("Hatch/Lid"), "rotation:x", -1.75, 0.6)
	child.floor_y = gy() + FY
	child.walk_to(Lv(HATCH + Vector3(0.55, 0, 0.0)), 1.6)
	await wait(1.4)
	child.floor_y = gy() + 0.04
	child.place(Lv(HATCH + Vector3(0.0, 0, 0.12)), site.global_rotation.y)
	child.play(&"lie_idle", 0.0)
	father.play(&"kneel_work", 0.2)
	father.look_at_target(Lv(HATCH + Vector3(0, 0.15, 0)), 1.0)
	father.mood(&"frown", 0.7)
	key(Lv(HATCH + Vector3(0.6, FY + 1.0, -0.6)), 0.7, Color(1.0, 0.7, 0.45), 3.0)
	cu(father, 1.0, 30.0, -0.45, 4.5, 38.0, 0.15, 0.3)
	line(father, Story.FATHER, "Não importa o que ouvir. Não sai. Nem um pio.", 3.2, C_FATHER)
	await wait(3.4)
	line(child, "Elias", "Pai...", 1.3, C_CHILD)
	child.express(&"pain", 0.6, 2.0)
	await wait(1.4)
	create_tween().tween_property(node("Hatch/Lid"), "rotation:x", 0.0, 0.5)
	sfx(&"wood_knock", Lv(HATCH + Vector3(0, FY, 0)), -4.0)
	await wait(0.7)
	if skipped:
		return
	# arrombam a porta: luta (plano aberto do canto da sala, câmera na mão)
	put(father, -0.4, -3.0, Vector3(-0.3, 0, 0.0), true)
	father.hold(_weapon("sword"), "R")
	father.play(&"hold_sword", 0.0)
	father.look_at_target(null, 0.0)
	var b1 := _actor("raider_a", "bandit")
	var b2 := _actor("raider_b", "bandit")
	var leader := _actor("raider_lead", "bandit")
	_feather(leader)
	leader.scale = Vector3.ONE * 1.04
	b1.hold(_weapon("axe"), "R")
	b1.hold(CineFx.torch(), "L")
	b2.hold(_weapon("sword"), "R")
	b2.hold(CineFx.torch(), "L")
	leader.hold(_weapon("sword"), "R")
	for b: CineActor in [b1, b2, leader]:
		b.floor_y = gy()
	b1.place(L(0.0, 0, 1.0), 0.0)
	b2.place(L(0.9, 0, 2.2), 0.0)
	leader.place(L(-1.0, 0, 3.0), 0.0)
	for b: CineActor in [b1, b2, leader]:
		b.face_to(L(0, 0, -3), true)
	var corner := L(2.75, 2.75, -6.3)
	shot(corner, L(-0.2, 1.3, -2.2), corner + (L(0, -0.1, 0.25) - L(0, 0, 0)), L(-0.2, 1.3, -2.2), 12.0, 54.0, 50.0, 0.9)
	await wait(0.5)
	sfx(&"door_smash", L(0, 1.5, -1.2), 6.0)
	create_tween().tween_property(node("Past/Door"), "rotation:y", -1.95, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	b1.floor_y = gy() + FY
	b1.place(L(0.0, 0, -0.9), b1.rotation.y)
	go(b1, -0.3, -2.05, 3.0, &"run", &"hold_melee")
	await wait(0.5)
	father.express(&"effort", 1.0, 3.0)
	father.play(&"sw_atk1", 0.08)
	sfx(&"sword_swing", father.global_position + Vector3.UP * 1.3, 0.0)
	await wait(0.35)
	sfx(&"sword_hit", b1.global_position + Vector3.UP * 1.2, 2.0)
	b1.play(&"hit_heavy", 0.05)
	b1.express(&"pain", 1.0, 1.0)
	await wait(0.6)
	b1.play(&"death", 0.15)
	b1.drop("L")
	b2.floor_y = gy() + FY
	b2.place(L(0.2, 0, -0.9), b2.rotation.y)
	go(b2, -1.4, -2.5, 3.0, &"run", &"hold_sword")
	await wait(0.7)
	father.face_to(b2.global_position)
	b2.face_to(father.global_position)
	await wait(0.2)
	b2.play(&"sw_atk2", 0.08)
	await wait(0.32)
	father.play(&"sw_block_hit", 0.05)
	sfx(&"parry", father.global_position + Vector3.UP * 1.3, 3.0)
	await wait(0.4)
	father.play(&"sw_atk2", 0.08)
	sfx(&"sword_swing", father.global_position + Vector3.UP * 1.3, 0.0)
	await wait(0.3)
	b2.play(&"sw_stagger", 0.05)
	sfx(&"shield_block", b2.global_position + Vector3.UP * 1.2, 0.0)
	# o líder entra quieto pelas costas
	leader.floor_y = gy() + FY
	leader.place(L(0.1, 0, -1.0), 0.0)
	leader.face_to(father.global_position, true)
	leader.walk_to(father.global_position + (L(0.1, 0, -1.0) - father.global_position).normalized() * 0.9, 1.8, &"walk", &"hold_sword")
	await wait(1.2)
	leader.play(&"attack_melee", 0.08)
	await wait(0.4)
	sfx(&"hit_flesh", father.global_position + Vector3.UP * 1.2, 2.0)
	father.play(&"hit_heavy", 0.05)
	father.express(&"pain", 1.0, 4.0)
	await wait(0.7)
	father.drop("R")
	father.play(&"death", 0.15)
	await wait(1.1)
	# no chão: o rosto dele virado para o alçapão
	var fh := father.head_pos()
	var away := (fh - Lv(HATCH + Vector3(0, FY, 0)))
	away.y = 0.0
	var fcam := fh + away.normalized() * 1.6 + Vector3.UP * 0.25
	shot(fcam, _hp(father), fcam + Vector3.UP * 0.05 - away.normalized() * 0.2, _hp(father), 3.0, 34.0, 30.0, 0.15)
	father.mood(&"blink", 0.6)
	await wait(1.8)
	if skipped:
		return
	# debaixo do assoalho: frestas de luz no rosto do menino
	var slit := SpotLight3D.new()
	slit.light_color = Color(1.0, 0.6, 0.3)
	slit.light_energy = 6.0
	slit.spot_range = 3.0
	slit.spot_angle = 35.0
	slit.shadow_enabled = true
	_root.add_child(slit)
	slit.global_position = Lv(HATCH + Vector3(0.15, FY + 1.0, 0.1))
	slit.look_at(Lv(HATCH), Vector3.FORWARD)
	key(Lv(HATCH + Vector3(0.3, 0.35, 0.3)), 0.25, Color(0.9, 0.5, 0.3), 1.5)
	var pit_cam := func() -> Vector3: return child.head_pos() + child.body_dir() * 0.5 + Vector3.UP * 0.3
	shot(pit_cam, _hp(child), null, null, 7.0, 56.0, 50.0, 0.25)
	child.express(&"pain", 1.0, 7.0)
	child.express(&"frown", 0.8, 7.0)
	child.look_at_target(Lv(HATCH + Vector3(0, FY + 0.5, 0)), 1.0)
	music_fade(1.5)
	for k in 5:
		get_tree().create_timer(0.3 + k * 0.85, false).timeout.connect(func() -> void:
			Sfx.play_2d(&"heartbeat", -2.0))
	go(leader, -0.4, -3.6, 1.0, &"walk", &"idle")
	b2.play(&"idle", 0.3)
	await wait(1.2)
	line(leader, "Corvo", "Revirem tudo. O velho escondia alguma coisa.", 3.0, C_BANDIT)
	await wait(3.2)
	b2.play(&"carry_crate", 0.3)
	line(b2, "Corvo", "Só panela e palha, chefe.", 2.4, C_BANDIT)
	await wait(2.6)
	if skipped:
		return
	# lá em cima: o líder vê a esteira do menino
	leader.face_to(L(-0.1, 0, -6.25))
	leader.look_at_target(L(-0.1, FY + 0.2, -6.25), 1.0)
	await wait(0.4)
	cu(leader, 1.7, 25.0, 0.0, 4.0, 34.0, 0.3, 0.3)
	line(leader, "Corvo", "...Tinha um moleque aqui.", 2.4, C_BANDIT)
	await wait(2.6)
	ots(leader, b2, 2.0, 38.0, 0.3)
	line(b2, "Corvo", "Quer que eu procure?", 1.8, C_BANDIT)
	await wait(2.0)
	cu(leader, 1.5, -20.0, 0.0, 3.0, 36.0, 0.2, 0.3)
	leader.look_at_target(L(-0.4, FY + 2.7, -3.6), 1.0)
	leader.hold(CineFx.torch(), "L")
	line(leader, "Corvo", "Não. O fogo procura.", 2.4, C_BANDIT)
	await wait(1.4)
	music(MUSIC + "story_raid.ogg", 0.1, -6.0)
	(_music[_music_i] as AudioStreamPlayer).seek(34.0)
	shot(L(1.8, 1.0, -5.8), L(-0.4, FY + 2.4, -3.6), L(1.7, 0.95, -5.7), L(-0.4, FY + 2.5, -3.6), 4.0, 50.0, 48.0, 0.6)
	leader.play(&"attack_melee", 0.1)
	await wait(0.4)
	leader.drop("L")
	sfx(&"fire_ignite", L(-0.4, FY + 2.6, -3.6), 4.0)
	var roof_fire := _fire_at(L(-0.4, FY + 2.5, -3.6), Vector3(1.2, 0.1, 1.2), 1.0, 50, 9.0, 3.0)
	roof_fire.set_power(0.2)
	create_tween().tween_method(roof_fire.set_power, 0.2, 1.0, 3.0)
	amb("fire_big_loop", -10.0, 3.0)
	await wait(3.0)
	if skipped:
		return
	# lá fora: a casa queimando, os Corvos indo embora
	slit.queue_free()
	for c in [b1, b2, leader, father, child]:
		(c as Node).queue_free()
	cast.erase("father")
	cast.erase("child")
	for f: Array in [[Vector3(0, FY + HH() + 0.4, -4.0), Vector3(6.0, 1.2, 4.6), 2.4, 140, 26.0, 8.0],
			[Vector3(-2.6, FY + 1.0, -4.0), Vector3(1.2, 1.8, 4.6), 1.5, 50, 0.0, 0.0],
			[Vector3(2.5, FY + 1.0, -4.0), Vector3(1.2, 1.8, 4.6), 1.5, 50, 0.0, 0.0],
			[Vector3(0, FY + 1.2, -4.0), Vector3(5.0, 1.0, 3.6), 1.2, 60, 8.0, 3.0]]:
		_fire_at(Lv(f[0]), f[1], f[2], f[3], f[4], f[5])
	var lead_h := riders[0]
	var lr: CineActor = lead_h.get_meta("rider")
	for h in riders:
		var r: CineActor = h.get_meta("rider")
		r.play(&"horse_gallop", 0.2)
		_horse_anim(h, &"gallop")
		var dst := h.global_position + (L(0, 0, 70) - L(0, 0, 0))
		move(h, h.global_position, dst, 8.0)
	amb("gallop_many_loop", -8.0, 0.4)
	shot(L(7.0, 1.4, 10.0), L(0, 2.6, -4.0), L(8.5, 1.7, 13.0), L(0, 3.0, -4.0), 4.0, 50.0, 46.0, 0.3)
	await wait(2.4)
	# o líder olha para trás: o lenço, a pena preta, o fogo nos olhos
	lr.look_at_target(L(0, 3.0, -4.0), 1.0)
	var ahead := func() -> Vector3:
		return lead_h.global_position + lead_h.global_basis * Vector3(1.6, 2.4, -4.2) if is_instance_valid(lead_h) else cam.global_position
	shot(ahead, _hp(lr), null, null, 4.0, 34.0, 28.0, 0.25)
	await wait(3.4)
	amb("gallop_many_loop", -80.0, 3.0)
	fade_to(1.0, 2.5)
	music_fade(3.0)
	await wait(3.2)


func HH() -> float:
	return 2.7


# ---------------------------------------------------------------- ATO 3: os anos

func _act3() -> void:
	_act = 3
	_clear_cast()
	_reset_house()
	era(false)
	(node("Present/HatchDebris") as Node3D).visible = false
	hour(6.0)
	var child := _actor("child", "child", SEED_CHILD, true)
	var tome := _actor("tome", "villager", SEED_TOME)
	for p: Vector3 in [Vector3(0.5, FY, -4.5), Vector3(-2.0, FY, -3.5), Vector3(2.2, FY, -5.6)]:
		var sm := CineFx.smoke_column(1.0, 8)
		_root.add_child(sm)
		sm.global_position = Lv(p)
	for p: Vector3 in [Vector3(-1.8, FY, -5.2), Vector3(1.5, FY, -3.0)]:
		var f := _fire_at(Lv(p), Vector3(0.4, 0.05, 0.4), 0.35, 8, 0.0, 0.0)
		f.set_power(0.6)
	child.floor_y = gy() + 0.04
	child.place(Lv(HATCH + Vector3(0, 0, 0.1)), site.global_rotation.y + PI)
	child.play(&"crouch_idle", 0.0)
	music(MUSIC + "story_grief.ogg", 3.0, -5.0)
	amb("wind_soft_loop", -16.0, 2.0)
	fade_to(0.0, 3.0)
	shot(L(2.6, 4.6, 0.6), Lv(HATCH + Vector3(0.3, FY + 0.4, 0.3)), L(1.9, 4.1, -0.4), Lv(HATCH + Vector3(0.2, FY + 0.6, 0.2)),
		8.0, 44.0, 40.0)
	await wait(2.4)
	var tw := create_tween()
	tw.tween_property(child, "global_position:y", gy() + FY, 1.4)
	child.play(&"get_up", 0.3)
	await wait(1.6)
	child.floor_y = gy() + FY
	child.play(&"catch_breath", 0.3)
	child.mood(&"pain", 0.4)
	child.mood(&"frown", 0.5)
	await wait(2.0)
	child.look_at_target(L(0, 1.0, 4.0), 0.6)
	child.floor_y = gy()
	go(child, 0.2, 2.2, 0.9, &"walk", &"sad_idle")
	await wait(2.0)
	if skipped:
		return
	# Tomé chega correndo
	put(tome, 14.0, 8.0, Vector3(0.2, 0, 2.2))
	go(tome, 1.3, 2.9, 3.6, &"run", &"crouch_idle")
	shot(L(-2.8, 1.2, 4.8), L(1.0, 1.0, 2.5), L(-2.4, 1.1, 4.4), L(0.8, 1.0, 2.5), 7.0, 40.0, 36.0)
	child.play(&"crouch_idle", 0.4)
	await wait(1.5)
	line(tome, Story.NEIGHBOR, "Elias! Elias...!", 1.8, C_TOME)
	await wait(2.4)
	tome.look_at_target(child, 1.0)
	child.look_at_target(tome, 1.0)
	child.play(&"wipe_face", 0.3)
	tome.mood(&"frown", 0.6)
	line(tome, Story.NEIGHBOR, "Graças a Deus... Vem cá, menino. Vem.", 3.0, C_TOME)
	await wait(3.4)
	if skipped:
		return
	# no túmulo (mais tarde, chuva fina)
	hour(16.0, WorldTime.W.RAIN)
	amb("rain_light_loop", -14.0, 1.0)
	var gf := node("Present/GraveFront")
	var g := gf.position
	put(child, g.x - 0.4, g.z, Vector3(7.5, 0, -10.0))
	put(tome, g.x + 0.55, g.z + 0.35, Vector3(7.5, 0, -10.0))
	child.play(&"sad_idle", 0.0)
	tome.play(&"sad_idle", 0.0)
	child.mood(&"frown", 0.6)
	shot(L(5.9, 1.6, -11.7), L(g.x, 1.3, g.z), L(6.1, 1.55, -11.4), L(g.x, 1.3, g.z), 9.0, 42.0, 38.0)
	await wait(1.0)
	line(child, "Elias", "Eu vi o homem, Tomé. Tinha uma pena de corvo no lenço.", 3.6, C_CHILD)
	await wait(3.8)
	tome.look_at_target(child, 1.0)
	line(tome, Story.NEIGHBOR, "Os Corvos... Esquece eles por agora, filho.", 3.0, C_TOME)
	await wait(3.2)
	line(tome, Story.NEIGHBOR, "Eu cuido da Estrela pra você. Até você voltar.", 3.0, C_TOME)
	await wait(3.2)
	child.look_at_target(L(7.5, 0.8, -10.0), 1.0)
	child.mood(&"frown", 0.9)
	line(child, "Elias", "Eu vou voltar.", 2.0, C_CHILD)
	await wait(2.6)
	fade_to(1.0, 1.2)
	await wait(1.3)
	if skipped:
		return
	# montagem: os anos passando
	amb("rain_light_loop", -80.0, 0.5)
	tome.visible = false
	title_card("Os anos passaram...", "", 2.6, 0.8)
	await _montage_road(child)
	if skipped:
		return
	await _montage_village()
	if skipped:
		return
	await _montage_fire()
	if skipped:
		return
	await _montage_training()
	fade_to(1.0, 1.0)
	await wait(1.2)
	title_card("Quinze anos depois", "", 2.4, 0.9)
	music_fade(3.0)
	await wait(4.4)


func _spot_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, _ground_at(Vector3(p.x, 400.0, p.z)), p.z)


func _montage_road(child: CineActor) -> void:
	hour(18.2, WorldTime.W.RAIN)
	amb("rain_light_loop", -12.0, 0.3)
	var a := _spot_ground(Vector3(-386.0, 0, 120.0))
	var b := _spot_ground(Vector3(-392.0, 0, 100.0))
	_move_player_near(a)
	child.floor_y = NAN
	child.place(a, 0.0)
	child.face_to(b, true)
	child.walk_to(b, 1.0)
	child.mood(&"frown", 0.6)
	child.hold(_weapon("firewood", 0.6), "R")
	var dd := (b - a).normalized()
	var side := dd.cross(Vector3.UP)
	shot(a + side * 2.6 + dd * 3.5 + Vector3.UP * 1.3, a + Vector3.UP * 0.9, a + side * 2.2 + dd * 2.6 + Vector3.UP * 1.4,
		a + dd * 2.0 + Vector3.UP * 0.9, 4.2, 44.0, 40.0)
	fade_to(0.0, 0.6)
	await wait(4.0)
	fade_to(1.0, 0.4)
	await wait(0.45)
	child.visible = false


func _move_player_near(p: Vector3) -> void:
	if _player:
		_player.global_position = p + Vector3(0, 0.3, 0)


func _montage_village() -> void:
	hour(15.0, WorldTime.W.CLOUDY)
	amb("rain_light_loop", -80.0, 0.2)
	era(false)
	var tx := node("TomeSpot").global_transform
	var c := tx * Vector3(-3.4, 0, -2.6)
	c.y = gy()
	_move_player_near(c)
	var teen := _actor("teen", "hero")
	teen.scale = Vector3.ONE * 0.9
	teen.floor_y = gy()
	teen.place(c, 0.0)
	var blk := c + (tx.basis * Vector3(0.0, 0, -0.75))
	teen.face_to(blk, true)
	teen.hold(_weapon("axe"), "R")
	teen.mood(&"frown", 0.4)
	repeat(teen, &"hammer_stake", 1.4, func() -> void: sfx(&"axe_chop", blk + Vector3.UP * 0.5, 0.0), 0.6)
	var stump := _prop("res://assets/models/weapons/firewood.glb", 1.4)
	_root.add_child(stump)
	stump.global_position = blk
	var f := teen.facing()
	var r := f.cross(Vector3.UP)
	shot(c + f * 2.6 + r * 1.8 + Vector3.UP * 1.3, c + Vector3.UP * 1.0, c + f * 2.2 + r * 1.5 + Vector3.UP * 1.35, c + Vector3.UP * 1.0,
		3.8, 42.0, 38.0)
	fade_to(0.0, 0.4)
	await wait(3.6)
	fade_to(1.0, 0.4)
	await wait(0.45)
	stop_repeat(teen)
	teen.queue_free()
	stump.queue_free()


func _montage_fire() -> void:
	hour(22.5)
	var c := _spot_ground(Vector3(-250.0, 0, 140.0))
	_move_player_near(c)
	var man := _actor("young", "hero")
	man.scale = Vector3.ONE * 0.96
	man.floor_y = NAN
	man.place(c, 0.0)
	var fp := c + Vector3(0, 0, -1.1)
	man.face_to(fp, true)
	man.play(&"sit_ground", 0.0)
	man.mood(&"frown", 0.4)
	var camp := _prop("res://assets/models/weapons/campfire.glb")
	_root.add_child(camp)
	camp.global_position = fp
	_fire_at(fp + Vector3.UP * 0.05, Vector3(0.3, 0.05, 0.3), 0.6, 16, 7.0, 1.8)
	amb("crickets_loop", -14.0, 0.3)
	shot(fp + Vector3(1.5, 0.7, -1.4), c + Vector3(0, 0.9, 0), fp + Vector3(1.2, 0.65, -1.1), c + Vector3(0, 0.9, 0), 3.8, 38.0, 34.0)
	fade_to(0.0, 0.4)
	await wait(3.6)
	fade_to(1.0, 0.4)
	await wait(0.45)
	amb("crickets_loop", -80.0, 0.3)
	man.queue_free()
	camp.queue_free()
	for f in _fires:
		if is_instance_valid(f):
			f.queue_free()
	_fires.clear()


func _montage_training() -> void:
	hour(6.4)
	var c := _spot_ground(Vector3(-130.0, 0, 300.0))
	_move_player_near(c)
	var man := _actor("trainee", "hero")
	man.floor_y = NAN
	man.place(c, 0.0)
	man.face_to(c + Vector3(0, 0, -5), true)
	man.hold(_weapon("sword"), "R")
	man.mood(&"frown", 0.5)
	var moves := [&"sw_atk1", &"sw_atk2", &"sw_atk3", &"sw_atk4"]
	shot(c + Vector3(4.0, 1.0, 2.0), c + Vector3(0, 1.3, 0), c + Vector3(3.2, 1.2, 3.0), c + Vector3(0, 1.3, 0), 4.2, 42.0, 38.0)
	fade_to(0.0, 0.4)
	for k in 4:
		man.play(moves[k], 0.1)
		sfx(&"sword_swing", c + Vector3.UP * 1.3, -2.0)
		await wait(0.95)
		if skipped:
			return
	man.queue_free()


# ---------------------------------------------------------------- ATO 4: a volta

func _act4() -> void:
	_act = 4
	_clear_cast()
	_reset_house()
	era(false)
	hour(10.0)
	_move_player_near(L(0, 0, 8))
	var hero := _actor("hero", "hero")
	var tome := _actor("tome", "villager", SEED_TOME)
	# Estrela na cocheira, sem sela; Tomé escovando
	var stall := node("StallSpot")
	if _estrela:
		_estrela.visible = true
		_estrela.process_mode = Node.PROCESS_MODE_INHERIT
		_estrela.tethered = true
		_estrela.global_transform = stall.global_transform
		_estrela.velocity = Vector3.ZERO
		_estrela.set_tack(false)
	var horse_side := stall.global_transform * Vector3(-0.85, 0, -0.4)
	tome.floor_y = gy()
	tome.place(horse_side, 0.0)
	tome.face_to(stall.global_position + Vector3.UP, true)
	tome.play(&"brush_horse", 0.0)
	put(hero, 2.2, 10.8, Vector3(0.5, 0, 0.8))
	music(MUSIC + "story_grief.ogg", 2.0, -7.0)
	amb("wind_soft_loop", -15.0, 2.0)
	fade_to(0.0, 2.0)
	# chegando pela trilha
	go(hero, 0.6, 1.6, 1.25, &"walk", &"idle")
	shot(func() -> Vector3: return hero.global_position + (L(2.6, 1.9, 3.8) - L(0, 0, 0)),
		func() -> Vector3: return hero.head_pos() + (L(0, -0.2, -6) - L(0, 0, 0)), null, null, 9.0, 46.0, 46.0, 0.25)
	await wait(7.0)
	if skipped:
		return
	shot(L(-0.4, 1.55, -3.8), func() -> Vector3: return hero.head_pos(), L(-0.2, 1.6, -3.4),
		func() -> Vector3: return hero.head_pos(), 6.0, 36.0, 30.0)
	await wait(4.0)
	hero.look_at_target(L(-1.0, 0.8, -4.5), 0.8)
	hero.mood(&"frown", 0.5)
	hero.express(&"pain", 0.4, 2.0)
	await wait(2.0)
	if skipped:
		return
	# no túmulo
	var gf := node("Present/GraveFront").position
	hero.place(L(gf.x, 0, gf.z), 0.0)
	hero.face_to(L(7.5, 0, -10.0), true)
	hero.play(&"kneel_inspect", 0.0)
	shot(L(5.9, 1.35, -11.6), _hp(hero), L(6.1, 1.3, -11.3), _hp(hero), 6.0, 40.0, 36.0)
	await wait(1.6)
	line(hero, Story.HERO, "Voltei, pai.", 2.0, C_HERO)
	await wait(3.6)
	if skipped:
		return
	# o alçapão
	hero.floor_y = gy() + FY
	hero.place(Lv(HATCH + Vector3(0.0, 0, 0.85)), 0.0)
	hero.face_to(Lv(HATCH), true)
	hero.play(&"kneel_work", 0.0)
	shot(L(HATCH.x + 1.2, 2.1, HATCH.z + 1.6), Lv(HATCH + Vector3(0, FY, 0)), L(HATCH.x + 0.9, 1.9, HATCH.z + 1.3),
		Lv(HATCH + Vector3(0, FY, 0)), 6.0, 42.0, 38.0)
	sfx(&"sweep", Lv(HATCH + Vector3(0, FY, 0)), 0.0)
	await wait(2.0)
	var deb := node("Present/HatchDebris")
	var dtw := create_tween()
	dtw.tween_property(deb, "position:x", deb.position.x + 0.8, 0.6)
	dtw.tween_callback(func() -> void: deb.visible = false)
	sfx(&"wood_knock", Lv(HATCH + Vector3(0, FY, 0)), -2.0)
	await wait(1.4)
	hero.play(&"trunk_open", 0.2)
	sfx(&"door_creak", Lv(HATCH + Vector3(0, FY, 0)), 0.0)
	create_tween().tween_property(node("Hatch/Lid"), "rotation:x", -1.75, 1.0).set_trans(Tween.TRANS_SINE)
	await wait(1.2)
	if skipped:
		return
	# o baú
	var glow := node("Hatch/FatherChest/Glow") as OmniLight3D
	shot(Lv(HATCH + Vector3(0.25, FY + 1.05, 0.55)), Lv(HATCH + Vector3(0, 0.2, 0)), Lv(HATCH + Vector3(0.2, FY + 0.75, 0.4)),
		Lv(HATCH + Vector3(0, 0.15, 0)), 6.0, 40.0, 34.0)
	music(MUSIC + "story_grief.ogg", 0.1, -6.0)
	(_music[_music_i] as AudioStreamPlayer).seek(20.0)
	await wait(1.2)
	create_tween().tween_property(node("Hatch/FatherChest/Lid"), "rotation:x", -1.9, 1.2).set_trans(Tween.TRANS_SINE)
	create_tween().tween_property(glow, "light_energy", 0.3, 1.2)
	var inside: Array[Node3D] = []
	var bow := _weapon("bow", 0.42)
	_root.add_child(bow)
	bow.global_transform = Transform3D(site.global_basis * Basis(Vector3.UP, 0.4) * Basis(Vector3.RIGHT, PI * 0.5) * Basis().scaled(Vector3.ONE * 0.42),
		Lv(HATCH + Vector3(0, 0.36, 0.02)))
	inside.append(bow)
	var letter := _paper()
	_root.add_child(letter)
	letter.global_transform = Transform3D(site.global_basis * Basis(Vector3.UP, -0.3), Lv(HATCH + Vector3(0.12, 0.395, 0.06)))
	inside.append(letter)
	await wait(3.0)
	for n in inside:
		n.queue_free()
	if skipped:
		return
	# a carta
	hero.floor_y = gy() + FY
	hero.place(Lv(HATCH + Vector3(0.3, 0, 1.15)), 0.0)
	hero.face_to(L(0.0, 0, 3.0), true)
	hero.play(&"map_read", 0.0)
	var held_letter := _paper()
	hero.hold(held_letter, "R", Transform3D(Basis(Vector3.RIGHT, 1.2), Vector3(0.0, 0.06, 0.08)))
	shot(Lv(HATCH + Vector3(1.0, FY + 1.6, 2.4)), func() -> Vector3: return hero.head_pos() - Vector3(0, 0.25, 0), null, null,
		16.0, 36.0, 30.0)
	hero.mood(&"frown", 0.3)
	var lines := ["Elias. Se você está lendo isto, é porque eu não voltei para abrir este baú com você.",
		"Os homens que talvez venham aqui usam uma pena de corvo presa no lenço. Eu andei com eles, antes de você nascer.",
		"Quem sai dos Corvos fica devendo. E eles cobram.",
		"O arco é seu. Tomé sabe onde está a égua. Não procure vingança: procure a verdade."]
	for l: String in lines:
		say(Story.FATHER + " (carta)", l, 3.9, C_FATHER)
		await wait(4.1)
		if skipped:
			return
	hero.drop("R")
	hero.express(&"pain", 0.7, 2.0)
	hero.play(&"wipe_face", 0.3)
	await wait(1.6)
	# pega tudo (vira item de verdade) e se equipa
	Story.give_cache(_player)
	_gear_up(hero)
	hero.play(&"pickup", 0.2)
	sfx(&"bag", hero.global_position + Vector3.UP, 0.0)
	await wait(1.2)
	if skipped:
		return
	# Tomé e a égua
	hero.floor_y = gy()
	var sx := stall.global_transform
	var tspot := sx * Vector3(-1.4, 0, -3.8)
	hero.place(sx * Vector3(-4.5, 0, -9.5), 0.0)
	hero.walk_to(tspot, 1.25)
	shot(sx * Vector3(-4.2, 1.7, -5.8), tome.head_pos(), sx * Vector3(-3.8, 1.65, -5.2), tome.head_pos(), 6.0, 40.0, 36.0)
	await wait(4.6)
	tome.play(&"idle", 0.4)
	tome.face_to(hero.global_position)
	tome.look_at_target(hero, 1.0)
	tome.express(&"brows_up", 1.0, 2.0)
	shot(sx * Vector3(-1.75, 1.65, -4.7), tome.head_pos(), sx * Vector3(-1.7, 1.62, -4.5), tome.head_pos(), 3.0, 34.0, 32.0)
	line(tome, Story.NEIGHBOR, "...Elias? É você, menino?", 2.6, C_TOME)
	await wait(2.9)
	hero.look_at_target(tome, 1.0)
	shot(sx * Vector3(-0.95, 1.6, -1.25), hero.head_pos(), null, null, 4.0, 36.0, 32.0)
	hero.express(&"smile", 0.5, 2.0)
	line(hero, Story.HERO, "Sou eu, Tomé.", 1.8, C_HERO)
	await wait(2.2)
	shot(sx * Vector3(-1.7, 1.62, -4.6), tome.head_pos(), null, null, 6.0, 34.0, 30.0)
	tome.express(&"smile", 1.0, 4.0)
	line(tome, Story.NEIGHBOR, "Eu sabia que você ia voltar. Ela também sabia.", 3.0, C_TOME)
	sfx(&"horse_neigh", stall.global_position + Vector3.UP * 1.8, -2.0)
	await wait(3.2)
	if skipped:
		return
	# Tomé sela a égua
	var rack := node("SaddleRack")
	tome.walk_to(rack.global_position + (stall.global_position - rack.global_position).normalized() * 0.6, 1.1)
	shot(sx * Vector3(-4.6, 2.1, -4.8), stall.global_position + Vector3.UP * 1.2, sx * Vector3(-4.2, 2.0, -4.3),
		stall.global_position + Vector3.UP * 1.2, 7.0, 44.0, 40.0)
	await wait(1.6)
	tome.play(&"pickup", 0.2)
	await wait(0.6)
	node("SaddleRack/Saddle").visible = false
	tome.walk_to(horse_side, 1.0)
	line(tome, Story.NEIGHBOR, "Seu pai me pediu pra guardar ela pra você.", 2.8, C_TOME)
	await wait(2.2)
	tome.face_to(stall.global_position + Vector3.UP)
	tome.play(&"place_on_table", 0.2)
	await wait(0.9)
	if _estrela:
		_estrela.set_tack(true)
	sfx(&"bag", stall.global_position + Vector3.UP * 1.4, 0.0)
	await wait(0.8)
	tome.look_at_target(hero, 1.0)
	tome.face_to(hero.global_position)
	line(tome, Story.NEIGHBOR, "Os Corvos ainda andam por aí. Acampam a oeste, na beira do brejo. Cuidado, filho.", 4.2, C_TOME)
	await wait(4.4)
	line(hero, Story.HERO, "Obrigado, Tomé. Por tudo.", 2.2, C_HERO)
	await wait(2.4)
	if skipped:
		return
	await _ride_out(hero, tome)


## Mochila, arco nas costas, espada na cintura e aljava (no ator do herói).
func _gear_up(hero: CineActor) -> void:
	var bp := hero.model.find_child("Backpack", true, false) as Node3D
	if bp:
		bp.visible = true
	hero.hold(_weapon("bow"), "Back_Bow")
	hero.hold(_weapon("sword"), "Hip_L")
	hero.hold(_prop("res://assets/models/weapons/quiver.glb"), "Quiver")


## Ele monta (a montaria de verdade) e parte; a câmera sobe e mostra o vale.
func _ride_out(hero: CineActor, tome: CineActor) -> void:
	if _estrela == null or _player == null:
		return
	_estrela.tethered = false
	hero.visible = false
	music(MUSIC + "story_journey.ogg", 2.5, -3.0)
	amb("wind_soft_loop", -18.0, 2.0)
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	_player.visible = true
	var spot := _estrela.mount_position()
	_player.global_position = spot + (spot - _estrela.global_position).normalized() * 0.5
	_player.velocity = Vector3.ZERO
	_player.face_dir(_estrela.global_position - _player.global_position)
	_player.animator().show_equipment(_player.inventory)
	await get_tree().physics_frame
	_player.mount_horse(_estrela)
	var side := _estrela.global_transform * Vector3(-2.2, 1.6, -4.4)
	shot(side, _estrela.global_position + Vector3.UP * 1.6, _estrela.global_transform * Vector3(-2.8, 1.7, -3.6),
		_estrela.global_position + Vector3.UP * 1.7, 2.6, 42.0, 44.0)
	tome.play(&"wave", 0.3)
	await wait(2.6)
	# parte: joystick para frente, apontando a "câmera" para cada ponto do caminho
	var path := [L(6.0, 0, 9.0), L(1.0, 0, 34.0), L(-4.0, 0, 90.0), L(-10.0, 0, 160.0)]
	var rig: Node = _saved.get("rig")
	Input.action_press("move_forward", 1.0)
	var spurred := false
	var t0 := clock
	var h := _estrela
	shot(func() -> Vector3: return h.global_position + h.global_basis * Vector3(2.2, 1.8, 4.5),
		func() -> Vector3: return h.global_position + Vector3.UP * 1.6, null, null, 4.0, 46.0, 50.0, 0.2)
	var crane := false
	while clock - t0 < 13.0 and not skipped:
		var me := h.global_position
		var wp: Vector3 = path[0]
		if Vector2(wp.x - me.x, wp.z - me.z).length() < 6.0 and path.size() > 1:
			path.pop_front()
			wp = path[0]
		var d := wp - me
		if rig and is_instance_valid(rig):
			rig.set("_yaw_deg", rad_to_deg(atan2(-d.x, -d.z)))
		if not spurred and clock - t0 > 2.5:
			spurred = true
			h.spur()
			h.spur()
		if not crane and clock - t0 > 4.0:
			crane = true
			var c0 := cam.global_position
			var fwd := (L(0, 0, 1) - L(0, 0, 0)).normalized()
			shot(c0, me + Vector3.UP * 1.5, me - fwd * 6.0 + Vector3.UP * 38.0, me + fwd * 160.0 + Vector3(0, -20, 0), 9.0, 50.0, 62.0)
			get_tree().create_timer(4.0, false).timeout.connect(func() -> void:
				title_card("ALONE DAYS", "", 3.0, 1.2))
		await get_tree().process_frame
	Input.action_release("move_forward")


func _finish(played: bool) -> void:
	Input.action_release("move_forward")
	_clear_cast()
	era(false)
	var deb := node("Present/HatchDebris")
	if deb:
		deb.visible = false
	FatherCacheHatch.open_visual(node("Hatch"))
	if _estrela:
		_estrela.visible = true
		_estrela.process_mode = Node.PROCESS_MODE_INHERIT
		_estrela.set_tack(true)
		_estrela.tethered = false
	var sad := node("SaddleRack/Saddle")
	if sad:
		sad.visible = false
	Story.give_cache(_player)
	for n in get_tree().get_nodes_in_group("story_npcs"):
		(n as Node3D).visible = true
		(n as Node3D).process_mode = Node.PROCESS_MODE_INHERIT
	Story.intro_done = true
	Story.intro_pending = false
	clear_sub()
	if WorldTime.instance:
		WorldTime.instance.set_weather(0, true)
		if not played:
			WorldTime.instance.hour = 10.0
	# a câmera do jogo volta atrás do cavaleiro
	var rig: Node = _saved.get("rig")
	if rig and is_instance_valid(rig) and _player:
		var f := _player.facing()
		rig.set("_yaw_deg", rad_to_deg(atan2(-f.x, -f.z)))
	music_fade(4.0 if played else 1.0)
	bars(false, 1.5)
	end()
	if _player:
		_player.animator().show_equipment(_player.inventory)
	get_tree().call_group("story_refresh", "refresh_story")
	Events.notify.emit("Descubra quem eram os Corvos. Tomé disse: acampam a oeste, na beira do brejo.")
	SaveGame.request("abertura")
	var me := self
	get_tree().create_timer(4.5, false).timeout.connect(func() -> void:
		if is_instance_valid(me):
			me.queue_free())


## Pulou: tela escura, estado final arrumado (jogador de pé ao lado da Estrela já selada) e volta.
func _skip_to_end() -> void:
	clear_sub()
	fade_to(1.0, 0.35)
	music_fade(0.5)
	await get_tree().create_timer(0.4, false).timeout
	_clear_cast()
	if _player and _estrela:
		_player.process_mode = Node.PROCESS_MODE_INHERIT
		var stall := node("StallSpot")
		_estrela.global_transform = stall.global_transform * Transform3D(Basis(), Vector3(0, 0, -4.0))
		_estrela.velocity = Vector3.ZERO
		_player.global_position = _estrela.mount_position() + (_estrela.global_transform.basis * Vector3(-0.8, 0, 0)) + Vector3.UP * 0.1
		_player.velocity = Vector3.ZERO
		_player.face_dir(_estrela.global_position - _player.global_position)
	elif _player:
		_player.global_position = L(1.5, 0.2, 7.5)
	_finish(false)
	fade_to(0.0, 1.0)
	await get_tree().create_timer(0.1, false).timeout
	if _player:
		var rig: Node = _saved.get("rig")
		if rig and rig.has_method("snap_to_target"):
			rig.call("snap_to_target")
