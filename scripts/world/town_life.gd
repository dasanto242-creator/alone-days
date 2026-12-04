class_name TownLife
extends Node3D
## Acontecimentos da vida medieval dentro das vilas e da cidade (perto do jogador):
##   festa     — à noite, fogueira na praça, música e gente dançando em roda;
##   feira     — dia de feira: bancas extras de mercadores de fora e mais gente na praça;
##   arco      — competição de arco e flecha (dá para participar: 3 alvos, 45 s, prêmio);
##   incêndio  — uma casa pega fogo: moradores correm com baldes; ajude a apagar (recompensa);
##   briga     — dois comerciantes discutindo na praça (dá para apartar);
##   cavalo    — um cavalo fugiu da cocheira e corre pela vila (pegue e devolva).
## Festa, feira e competição seguem um calendário por vila (dia do jogo); incêndio, briga e
## cavalo fugido são sorteados de tempos em tempos, sem repetir em seguida.

const VILLAGER := "res://scenes/characters/villager.tscn"
const HORSE_MODEL := "res://assets/models/horse/horse.glb"

var _player: Node3D
var _tick := 0.0
var _town: Settlement
var _active := {}          # tipo -> {nodes: [], town: Settlement, ...}
var _random_t := 90.0
var _last_random := ""
var enabled := true
var _last_hour := -1


func _process(delta: float) -> void:
	if not enabled:
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 2.0
	_town = _nearest_town()
	_update_dogs()
	var wt := WorldTime.instance
	var h := wt.hour if wt else 12.0
	var day := wt.day if wt else 1
	# sino da igreja da cidade: de manhã, ao meio-dia e no fim da tarde
	var hh := int(h)
	if hh != _last_hour:
		_last_hour = hh
		if hh in [7, 12, 18]:
			for s in get_tree().get_nodes_in_group("settlements"):
				if s.get("kind") == "city" and _dist(s) < 450.0:
					Sfx.play_3d(&"church_bell", (s as Node3D).to_global(Vector3(34.0, 18.0, -24.0)), 2.0, 0.0)
	# fim dos acontecimentos (acabou a hora ou o jogador foi embora)
	for kind in _active.keys():
		var ev: Dictionary = _active[kind]
		var t: Settlement = ev.town
		var gone := not is_instance_valid(t) or _dist(t) > float(t.radius) + 160.0
		if gone or not _still_on(kind, h, ev):
			_end(kind)
	if _town == null:
		return
	var idx := _town.place_name.hash()
	var cal := posmod(day + idx, 3)
	if not _active.has("festa") and h >= 19.0 and h < 23.5 and cal == 0 and _town.kind != "hamlet":
		_festa()
	if not _active.has("feira") and h >= 8.5 and h < 15.0 and cal == 1:
		_feira()
	if not _active.has("arco") and h >= 9.5 and h < 16.5 and cal == 2 and _town.kind != "hamlet":
		_arco()
	_random_t -= 2.0
	if _random_t <= 0.0 and h >= 7.0 and h < 20.0:
		_random_t = randf_range(150.0, 300.0)
		var opts := ["incendio", "briga", "cavalo"].filter(func(k: String) -> bool: return k != _last_random and not _active.has(k))
		if not opts.is_empty():
			var k: String = opts.pick_random()
			_last_random = k
			call("_" + k)


func _still_on(kind: String, h: float, ev: Dictionary) -> bool:
	match kind:
		"festa":
			return h >= 19.0 or h < 0.5
		"feira":
			return h >= 8.0 and h < 16.0
		"arco":
			return h >= 9.0 and h < 17.0
		"incendio":
			return float(ev.get("fire", 0.0)) > 0.0 and Time.get_ticks_msec() < int(ev.until)
		_:
			return Time.get_ticks_msec() < int(ev.until)


## Cachorros da vila (2 na vila, 3 na cidade): aparecem quando o jogador chega, somem quando sai.
var _dogs: Array = []
var _dogs_town: Settlement


func _update_dogs() -> void:
	if _town != _dogs_town:
		for dg in _dogs:
			if is_instance_valid(dg):
				dg.queue_free()
		_dogs.clear()
		_dogs_town = _town
		if _town == null or _town.kind == "hamlet" and randf() < 0.5:
			return
		var n := 3 if _town.kind == "city" else 2
		for k in n:
			var dg := TownDog.new()
			dg.name = "Dog%d" % k
			dg.coat = hash(_town.place_name) + k
			var at := _town.global_position + Vector3.FORWARD.rotated(Vector3.UP, k * 2.1 + 0.5) * (6.0 + k * 3.0)
			dg.home = _ground(at)
			add_child(dg)
			dg.global_position = dg.home + Vector3.UP * 0.1
			_dogs.append(dg)


func _nearest_town() -> Settlement:
	var best: Settlement = null
	var bd := INF
	for s in get_tree().get_nodes_in_group("settlements"):
		var d := _dist(s)
		if d < float(s.radius) + 60.0 and d < bd:
			bd = d
			best = s
	return best


func _dist(n: Node3D) -> float:
	var a := n.global_position - _player.global_position
	return Vector2(a.x, a.z).length()


func _ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 60.0, p.z), Vector3(p.x, p.y - 60.0, p.z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return (hit.position as Vector3) if not hit.is_empty() else p


func _villager(at: Vector3, job := "", tint := Color.WHITE) -> Villager:
	var v := (Preloader.get_res(VILLAGER) as PackedScene).instantiate() as Villager
	v.role = Villager.Role.WORKER if job != "" else Villager.Role.WANDER
	v.job = job
	v.jacket_tint = tint
	v.look_seed = randi()
	v.region_style = _town.style if _town else ""
	add_child(v)
	v.global_position = _ground(at) + Vector3.UP * 0.1
	return v


func _end(kind: String) -> void:
	var ev: Dictionary = _active[kind]
	for n in ev.nodes:
		if is_instance_valid(n):
			(n as Node).queue_free()
	_active.erase(kind)


func _plaza() -> Vector3:
	return _town.global_position


# ---------------------------------------------------------------- festa

func _festa() -> void:
	var c := _plaza() + Vector3(0, 0, 0)
	var nodes: Array = []
	var fire := _bonfire(_ground(c + Vector3(5.5, 0, 5.5)), 1.4)
	nodes.append(fire)
	var music := AudioStreamPlayer3D.new()
	music.stream = Biomes.loop_stream("music_town")
	music.unit_size = 14.0
	music.max_distance = 90.0
	music.volume_db = -2.0
	add_child(music)
	music.global_position = fire.global_position + Vector3.UP
	music.play()
	nodes.append(music)
	for k in 7:
		var a := k * TAU / 7.0
		var v := _villager(fire.global_position + Vector3(cos(a), 0, sin(a)) * 3.2, "dance",
			Color.from_hsv(randf(), 0.45, 0.8))
		v.set_meta("dance_center", fire.global_position)
		v.set_meta("dance_angle", a)
		nodes.append(v)
	_active["festa"] = {"nodes": nodes, "town": _town}
	Events.notify.emit("Festa em %s! Música e fogueira na praça" % _town.place_name)


func _bonfire(at: Vector3, size: float) -> Node3D:
	var l := Node3D.new()
	l.name = "Bonfire"
	l.add_to_group("warm_spots")
	add_child(l)
	l.global_position = at
	var logs := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.1 * size
	cm.bottom_radius = 0.9 * size
	cm.height = 1.2 * size
	cm.radial_segments = 6
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.25, 0.16, 0.1)
	cm.material = wm
	logs.mesh = cm
	logs.position.y = 0.5 * size
	l.add_child(logs)
	var fx := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.8, 1.0) * size
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var ft := GradientTexture2D.new()   # chama macia (antes: quadrado laranja no ar)
	ft.fill = GradientTexture2D.FILL_RADIAL
	ft.fill_from = Vector2(0.5, 0.5)
	ft.fill_to = Vector2(1.0, 0.5)
	ft.width = 32
	ft.height = 32
	var fg := Gradient.new()
	fg.set_color(0, Color(1, 1, 1, 1))
	fg.set_color(1, Color(1, 1, 1, 0))
	ft.gradient = fg
	fm.albedo_texture = ft
	fm.albedo_color = Color(1.0, 0.55, 0.18, 0.75)
	fm.vertex_color_use_as_albedo = true
	q.material = fm
	fx.mesh = q
	fx.amount = 24
	fx.lifetime = 0.9
	fx.direction = Vector3.UP
	fx.spread = 18.0
	fx.initial_velocity_min = 1.2
	fx.initial_velocity_max = 2.6
	fx.gravity = Vector3(0, 0.6, 0)
	fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fx.emission_sphere_radius = 0.45 * size
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.9, 0.5, 1))
	g.set_color(1, Color(0.8, 0.2, 0.05, 0))
	fx.color_ramp = g
	fx.position.y = 0.9 * size
	l.add_child(fx)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.22)
	light.light_energy = 2.2
	light.omni_range = 12.0 * size
	light.position.y = 1.5 * size
	l.add_child(light)
	var snd := AudioStreamPlayer3D.new()
	snd.stream = Biomes.loop_stream("fire_loop")
	snd.unit_size = 5.0
	snd.max_distance = 35.0
	l.add_child(snd)
	snd.play()
	return l


# ---------------------------------------------------------------- feira

func _feira() -> void:
	var nodes: Array = []
	var c := _plaza()
	var goods := ["food", "clothes", "general"]
	for k in 3:
		var a := randf() * TAU
		var p := c + Vector3(cos(a), 0, sin(a)) * (14.0 + k * 3.0)
		var stand := _fair_stall(_ground(p), goods[k], atan2(c.x - p.x, c.z - p.z))
		nodes.append(stand)
		var keeper := _villager(p + (c - p).normalized() * 1.6, "", Color.from_hsv(randf(), 0.5, 0.7))
		keeper.role = Villager.Role.SHOPKEEPER
		keeper.set_meta("shop", stand.get_node("Shop"))
		keeper.face_yaw = atan2(-(p.x - c.x), -(p.z - c.z))
		nodes.append(keeper)
	for k in 6:
		var v := _villager(c + Vector3(randf_range(-12, 12), 0, randf_range(-12, 12)))
		v.waypoints = PackedVector3Array([c + Vector3(8, 0, 0), c + Vector3(-8, 0, 3), c + Vector3(0, 0, 10), c + Vector3(3, 0, -9)])
		nodes.append(v)
	_active["feira"] = {"nodes": nodes, "town": _town}
	Events.notify.emit("Dia de feira em %s: mercadores de fora na praça" % _town.place_name)


func _fair_stall(at: Vector3, kind: String, yaw: float) -> Node3D:
	var n := Node3D.new()
	n.name = "FairStall"
	add_child(n)
	n.global_position = at
	n.rotation.y = yaw
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color.from_hsv(randf(), 0.55, 0.75)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.3, 0.18)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.1, 2.2, 0.1)
			pm.material = wood
			post.mesh = pm
			post.position = Vector3(sx * 1.2, 1.1, sz * 0.8)
			n.add_child(post)
	var roof := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(2.8, 0.06, 2.0)
	rm.material = cloth
	roof.mesh = rm
	roof.position.y = 2.25
	roof.rotation.x = 0.12
	n.add_child(roof)
	var table := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(2.4, 0.9, 0.8)
	tm.material = wood
	table.mesh = tm
	table.position = Vector3(0, 0.45, 0.5)
	n.add_child(table)
	var shop := StaticBody3D.new()
	shop.name = "Shop"
	shop.set_script(load("res://scripts/world/shop.gd"))
	shop.set("kind", kind)
	shop.set("town", "feira")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.4, 0.9, 0.8)
	cs.shape = bs
	shop.add_child(cs)
	shop.position = Vector3(0, 0.45, 0.5)
	n.add_child(shop)
	return n


# ---------------------------------------------------------------- competição de arco

func _arco() -> void:
	var nodes: Array = []
	var c := _plaza()
	var out := (Vector3(1, 0, 0.4)).normalized()
	var base := c + out * (float(_town.radius) * 0.55)
	var judge := _villager(base, "", Color(0.3, 0.35, 0.6))
	judge.set_meta("archery", true)
	judge.role = Villager.Role.SHOPKEEPER
	judge.face_yaw = atan2(-out.x, -out.z) + PI
	nodes.append(judge)
	var side := out.cross(Vector3.UP)
	var targets: Array = []
	for k in 3:
		var tp := _ground(base + out * (14.0 + k * 4.0) + side * (k - 1) * 4.0)
		var t := StaticBody3D.new()
		t.set_script(load("res://scripts/world/archery_target.gd"))
		add_child(t)
		t.global_position = tp
		t.look_at(Vector3(base.x, tp.y, base.z))
		nodes.append(t)
		targets.append(t)
	for k in 4:
		var v := _villager(base + side * randf_range(-5, 5) - out * randf_range(2, 5))
		v.wander_radius = 3.0
		nodes.append(v)
	_active["arco"] = {"nodes": nodes, "town": _town, "targets": targets}
	Events.notify.emit("Competição de arco e flecha em %s! Fale com o juiz para participar" % _town.place_name)


## O juiz chama isto quando o jogador paga a inscrição.
func start_archery() -> void:
	if not _active.has("arco"):
		return
	var ev: Dictionary = _active["arco"]
	for t in ev.targets:
		if is_instance_valid(t):
			t.set("hits", 0)
			t.set("score", 0)
	ev["running_until"] = Time.get_ticks_msec() + 45000
	Events.notify.emit("Valendo! 45 segundos: acerte os alvos (o centro vale mais)")
	get_tree().create_timer(45.0, false).timeout.connect(func() -> void:
		if not _active.has("arco"):
			return
		var total := 0
		for t in (_active["arco"] as Dictionary).targets:
			if is_instance_valid(t):
				total += int(t.get("score"))
		var prize := 0
		var msg := ""
		if total >= 25:
			prize = 60
			msg = "Primeiro lugar! %d pontos." % total
		elif total >= 12:
			prize = 25
			msg = "Segundo lugar! %d pontos." % total
		else:
			msg = "%d pontos. Não foi desta vez." % total
		if prize > 0 and _player.get("inventory"):
			(_player.get("inventory") as Inventory).add_item(&"coin", prize)
			msg += " Prêmio: %d moedas" % prize
		Events.notify.emit(msg))


func archery_running() -> bool:
	return _active.has("arco") and Time.get_ticks_msec() < int((_active["arco"] as Dictionary).get("running_until", 0))


# ---------------------------------------------------------------- incêndio

func _incendio() -> void:
	var homes: PackedVector3Array = _town.spots.get("homes", PackedVector3Array())
	if homes.is_empty():
		return
	var door := _town.to_global(homes[randi() % homes.size()])
	var fire := _bonfire(_ground(door) + Vector3.UP * 2.8, 2.0)
	var body := StaticBody3D.new()
	body.set_script(load("res://scripts/world/fire_spot.gd"))
	add_child(body)
	body.global_position = _ground(door)
	body.set("life", self)
	var nodes: Array = [fire, body]
	var water := _town.global_position
	for k in 3:
		var v := _villager(door + Vector3(randf_range(-4, 4), 0, randf_range(2, 5)), "bucket")
		v.set_meta("route_b", water)
		v.set_meta("fire_at", door)
		nodes.append(v)
	_active["incendio"] = {"nodes": nodes, "town": _town, "fire": 1.0, "fx": fire, "until": Time.get_ticks_msec() + 150000}
	Events.notify.emit("Fogo! Uma casa está queimando em %s" % _town.place_name)


## Um balde de água do jogador no fogo.
func douse() -> void:
	if not _active.has("incendio"):
		return
	var ev: Dictionary = _active["incendio"]
	ev.fire = float(ev.fire) - 0.34
	var fx: Node3D = ev.fx
	if is_instance_valid(fx):
		fx.scale = Vector3.ONE * maxf(float(ev.fire), 0.15)
	if float(ev.fire) <= 0.0:
		Events.notify.emit("O fogo apagou! Os moradores agradecem: +20 moedas")
		if _player.get("inventory"):
			(_player.get("inventory") as Inventory).add_item(&"coin", 20)
		_end("incendio")


# ---------------------------------------------------------------- briga e cavalo fugido

func _briga() -> void:
	var c := _plaza() + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
	var a := _villager(c, "argue", Color(0.6, 0.3, 0.2))
	var b := _villager(c + Vector3(1.4, 0, 0.3), "argue", Color(0.2, 0.4, 0.5))
	a.set_meta("argue_with", b)
	b.set_meta("argue_with", a)
	_active["briga"] = {"nodes": [a, b], "town": _town, "until": Time.get_ticks_msec() + 120000}


func calm_argument() -> void:
	if _active.has("briga"):
		Events.notify.emit("\"Está bem, está bem... cada um no seu canto.\" A briga acabou.")
		for v in (_active["briga"] as Dictionary).nodes:
			if is_instance_valid(v):
				(v as Node).remove_meta("argue_with")
				v.set("job", "")
				v.set("role", Villager.Role.WANDER)
		_active["briga"].until = Time.get_ticks_msec() + 20000


func _cavalo() -> void:
	var c := _plaza()
	var h := (Preloader.get_res(HORSE_MODEL) as PackedScene).instantiate() as Node3D
	var loose := StaticBody3D.new()
	loose.set_script(load("res://scripts/world/loose_horse.gd"))
	add_child(loose)
	loose.add_child(h)
	loose.global_position = _ground(c + Vector3(12, 0, 8))
	loose.set("center", c)
	loose.set("life", self)
	_active["cavalo"] = {"nodes": [loose], "town": _town, "until": Time.get_ticks_msec() + 180000}
	Events.notify.emit("Um cavalo fugiu da cocheira em %s!" % _town.place_name)


func horse_caught() -> void:
	if _player.get("inventory"):
		(_player.get("inventory") as Inventory).add_item(&"coin", 15)
	Events.notify.emit("Você segurou o cavalo. O cavalariço agradece: +15 moedas")
	if _active.has("cavalo"):
		_active["cavalo"].until = Time.get_ticks_msec() + 4000
