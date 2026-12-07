class_name Wildlife
extends Node3D
## Bichos em volta do jogador, nascendo longe (fora da vista) e sumindo quando ele se afasta:
## manadas de cervos (com filhotes) nos campos e matas, varas de javalis (com leitões) no brejo,
## nas matas e nas encostas, matilhas de lobos nas florestas e montanhas (mais de noite), e às
## vezes o lobo branco raro na neve. Número limitado (celular).
## Lendários: só nos lugares e horas deles (Hunting.LEGEND_SPOTS), um de cada vez, sem marca.
## Também cria o desenho dos rastros (Tracks) e registra os boatos dos lendários.

const DEER := "res://scenes/characters/deer.tscn"
const WOLF := "res://scenes/characters/wolf.tscn"
const BOAR := "res://scenes/characters/boar.tscn"
const MAX_HERDS := 2
const MAX_SOUNDERS := 1
const MAX_PACKS := 1

var _player: Node3D
var _tick := 2.0
var _herds: Array = []     # arrays de Animal
var _packs: Array = []
var _sounders: Array = []   # varas de javali
var _legend: Animal


func _ready() -> void:
	add_to_group("wildlife")
	if Tracks.instance == null or not is_instance_valid(Tracks.instance):
		var tr := Tracks.new()
		tr.name = "Tracks"
		add_child(tr)
	Hunting.register_rumors()
	if HuntingGrounds.instance == null or not is_instance_valid(HuntingGrounds.instance):
		var hg := HuntingGrounds.new()
		hg.name = "HuntingGrounds"
		add_child(hg)
	# bichos costumam rondar ruínas: ao achar um lugar antigo, há rastros frescos por perto
	Events.place_discovered.connect(func(_n: String) -> void:
		if _player == null or _player.global_position.y < -50.0:
			return
		var spot := _player.global_position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 45.0
		var q := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 200.0, spot + Vector3.DOWN * 200.0, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and StillWater.depth_at(spot.x, spot.z) <= 0.0:
			if randf() < 0.5:
				spawn_boars_at(hit.position, 2, 1)
			else:
				spawn_deer_at(hit.position, 3))


func _process(delta: float) -> void:
	Prof.begin(&"wildlife")
	_process_impl(delta)
	Prof.end(&"wildlife")


func _process_impl(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 3.0
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	if _player.global_position.y < -50.0:
		return   # em caverna
	_cleanup(_herds)
	_cleanup(_packs)
	_cleanup(_sounders)
	var night := WorldTime.instance != null and WorldTime.instance.is_night()
	if _herds.size() < MAX_HERDS:
		var spot := _find_spot(["plains", "swamp", "coast", "snow"])
		if spot != Vector3.INF:
			_herds.append(_spawn_group(DEER, spot, randi_range(3, 5), false, randi_range(0, 2)))
	if _sounders.size() < MAX_SOUNDERS and randf() < 0.5:
		var spot := _find_spot(["swamp", "plains", "mountain"], 110.0)
		if spot != Vector3.INF:
			_sounders.append(_spawn_group(BOAR, spot, randi_range(2, 3), false, randi_range(0, 3)))
	_legend_tick()
	_zone_tick(night)
	if _packs.size() < (MAX_PACKS + (1 if night else 0)) and randf() < (0.5 if night else 0.25):
		var spot := _find_spot(["plains", "mountain", "swamp"], 120.0)
		if spot != Vector3.INF:
			var rare := night and spot.y > 85.0 and randf() < 0.25
			_packs.append(_spawn_group(WOLF, spot, 1 if rare else randi_range(2, 3), rare))


func _cleanup(groups: Array) -> void:
	for g in groups.duplicate():
		var alive: Array = (g as Array).filter(func(a: Variant) -> bool: return is_instance_valid(a))
		var far := true
		for a in alive:
			if (a as Node3D).global_position.distance_to(_player.global_position) < 260.0:
				far = false
		if alive.is_empty() or far:
			for a in alive:
				(a as Node).queue_free()
			groups.erase(g)


## Terreno de caça: um bando a mais da espécie do lugar, nascendo mais perto (60–120 m).
func _zone_tick(night: bool) -> void:
	var zone := HuntingGrounds.zone_at(_player.global_position)
	if zone.is_empty():
		return
	var sp: Array = zone.species
	if "deer" in sp and _herds.size() < MAX_HERDS + 1:
		var spot := _zone_spot(zone)
		if spot != Vector3.INF:
			_herds.append(_spawn_group(DEER, spot, randi_range(3, 6), false, randi_range(1, 2)))
	if "boar" in sp and _sounders.size() < MAX_SOUNDERS + 1 and randf() < 0.6:
		var spot2 := _zone_spot(zone)
		if spot2 != Vector3.INF:
			_sounders.append(_spawn_group(BOAR, spot2, randi_range(2, 4), false, randi_range(1, 3)))
	if "wolf" in sp and _packs.size() < MAX_PACKS + 1 and randf() < (0.6 if night else 0.3):
		var spot3 := _zone_spot(zone)
		if spot3 != Vector3.INF:
			_packs.append(_spawn_group(WOLF, spot3, randi_range(2, 4), false))


func _zone_spot(zone: Dictionary) -> Vector3:
	var space := get_world_3d().direct_space_state
	var c: Vector3 = zone.at
	for k in 12:
		var a := randf() * TAU
		var p := _player.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(60.0, 120.0)
		if Vector2(p.x - c.x, p.z - c.z).length() > float(zone.r) + 30.0:
			continue
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400.0, p.z), Vector3(p.x, -60.0, p.z), 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit.normal as Vector3).y < 0.8 or StillWater.depth_at(p.x, p.z) > 0.0:
			continue
		return hit.position
	return Vector3.INF


## Lugar de chão firme, fora das vilas e da água, a 100–160 m do jogador.
func _find_spot(regions: Array, min_d := 100.0) -> Vector3:
	var space := get_world_3d().direct_space_state
	for k in 12:
		var a := randf() * TAU
		var d := randf_range(min_d, 160.0)
		var p := _player.global_position + Vector3(cos(a), 0, sin(a)) * d
		if absf(p.x) > 980.0 or absf(p.z) > 980.0:
			continue
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400.0, p.z), Vector3(p.x, -60.0, p.z), 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit.normal as Vector3).y < 0.8:
			continue
		var g: Vector3 = hit.position
		if not (Biomes.region(g) in regions) or StillWater.depth_at(g.x, g.z) > 0.0:
			continue
		var near_town := false
		for s in get_tree().get_nodes_in_group("settlements"):
			if (s as Node3D).global_position.distance_to(g) < float(s.get("radius")) + 50.0:
				near_town = true
		if near_town:
			continue
		return g
	return Vector3.INF


## Lendário: perto do lugar dele, na hora dele, longe da vista (nasce a 90-140 m). Um por vez.
func _legend_tick() -> void:
	if is_instance_valid(_legend):
		if _legend.global_position.distance_to(_player.global_position) > 320.0 and not _legend.is_dead():
			_legend.queue_free()
			_legend = null
		return
	var id := Hunting.legend_here(_player.global_position)
	if id == "" or randf() > 0.35:
		return
	var L: Dictionary = Hunting.LEGEND_SPOTS[id]
	var spot := Vector3.INF
	for k in 10:
		var c := _find_spot(["plains", "mountain", "swamp", "snow", "coast"], 90.0)
		if c != Vector3.INF and Vector2(c.x - L.at.x, c.z - L.at.z).length() < float(L.r):
			spot = c
			break
	if spot == Vector3.INF:
		return
	var species: String = Animal.LEGENDS[id].species
	var scene := Preloader.get_res({"deer": DEER, "wolf": WOLF, "boar": BOAR}[species]) as PackedScene
	var a := scene.instantiate() as Animal
	a.legend = id
	add_child(a)
	a.global_position = spot + Vector3.UP
	a.herd = [a]
	_legend = a
	# o Lobo Ancião anda com a matilha
	if id == "elder_wolf":
		var pack := spawn_wolves_at(spot + Vector3(4, 0, 3), 2)
		for w in pack:
			(w as Animal).herd.append(a)
		a.herd.append_array(pack)


func spawn_legend_at(id: String, at: Vector3) -> Animal:
	var species: String = Animal.LEGENDS[id].species
	var a := (Preloader.get_res({"deer": DEER, "wolf": WOLF, "boar": BOAR}[species]) as PackedScene).instantiate() as Animal
	a.legend = id
	add_child(a)
	a.global_position = at + Vector3.UP
	a.herd = [a]
	_legend = a
	return a


func _spawn_group(path: String, at: Vector3, n: int, rare: bool, youngs := 0) -> Array:
	Prof.begin(&"wildlife.spawn_group")
	var r := _spawn_group_x(path, at, n, rare, youngs)
	Prof.end(&"wildlife.spawn_group")
	return r


func _spawn_group_x(path: String, at: Vector3, n: int, rare: bool, youngs := 0) -> Array:
	var scene := Preloader.get_res(path) as PackedScene
	var group: Array = []
	for i in n:
		var a := scene.instantiate() as Animal
		a.rare = rare
		if rare:
			a.max_health = 180.0
			a.damage = 16.0
		add_child(a)
		a.global_position = at + Vector3(randf_range(-4, 4), 1.0, randf_range(-4, 4))
		a.rotation.y = randf() * TAU
		if rare:
			(a.get_node("Visual") as Node3D).scale = Vector3.ONE * 1.35
		group.append(a)
	# filhotes (cervo/javali): seguem a mãe (o primeiro adulto do grupo)
	if youngs > 0 and not group.is_empty():
		for i in youngs:
			var y := scene.instantiate() as Animal
			y.young = true
			add_child(y)
			y.global_position = at + Vector3(randf_range(-3, 3), 1.0, randf_range(-3, 3))
			y.mother = group[0]
			group.append(y)
	for a in group:
		(a as Animal).herd = group
	return group


func spawn_deer_at(at: Vector3, n := 3) -> Array:
	var g := _spawn_group(DEER, at, n, false)
	_herds.append(g)
	return g


func spawn_boars_at(at: Vector3, n := 2, youngs := 2) -> Array:
	var g := _spawn_group(BOAR, at, n, false, youngs)
	_sounders.append(g)
	return g


func spawn_wolves_at(at: Vector3, n := 2) -> Array:
	var g := _spawn_group(WOLF, at, n, false)
	_packs.append(g)
	return g
