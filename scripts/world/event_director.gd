class_name EventDirector
extends Node3D
## Acontecimentos pelo mundo, perto do jogador, variados e sem repetir em seguida:
## - emboscada a uma caravana ou a viajantes (bandidos x escolta; ajudar dá recompensa);
## - viajante ferido pedindo ajuda (uma atadura vale moedas e uma pista de tesouro);
## - patrulha de guardas pela estrada (brigam com bandidos e lobos que encontrarem);
## - caçador perseguindo cervos com o arco;
## - guerra entre facções: soldados de Valdoria contra um bando;
## - cavaleiros passando a trote; manada atravessando a estrada;
## - acampamento que aparece e some (mercador viajante ou bandidos).
## As caravanas (filhos Caravan) rodam o tempo todo pelas estradas.

const VILLAGER := "res://scenes/characters/villager.tscn"
const BANDIT := "res://scenes/characters/bandit.tscn"
const HORSE_MODEL := "res://assets/models/horse/horse.glb"
const EVENTS := ["ambush", "help", "patrol", "hunters", "battle", "riders", "crossing", "camp_merchant", "camp_bandit"]

var enabled := true
var _player: PlayerController
var _timer := 45.0
var _cool := {}
var _active: Array = []        # [nome, [nós], idade]
var last_event := ""


var town_life: TownLife


func _ready() -> void:
	add_to_group("event_director")
	town_life = TownLife.new()
	town_life.name = "TownLife"
	add_child(town_life)


func _process(delta: float) -> void:
	Prof.begin(&"event_director")
	_process_impl(delta)
	Prof.end(&"event_director")


func _process_impl(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as PlayerController
		return
	for k in _cool.keys():
		_cool[k] = maxf(_cool[k] - delta, 0.0)
	_cleanup(delta)
	if not is_instance_valid(town_life):
		town_life = TownLife.new()
		town_life.name = "TownLife"
		add_child(town_life)
	town_life.enabled = enabled
	if not enabled or _player.global_position.y < -50.0:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = randf_range(70.0, 150.0)
	# procurado com recompensa alta: caçadores de recompensa vão atrás dele
	if Reputation.total_bounty() >= 120 and _cool.get("bounty_hunters", 0.0) <= 0.0 and randf() < 0.6:
		if start("bounty_hunters"):
			return
	var options := EVENTS.filter(func(e: String) -> bool: return _cool.get(e, 0.0) <= 0.0)
	if options.is_empty():
		return
	start(options.pick_random())


func _cleanup(delta: float) -> void:
	for ev in _active.duplicate():
		ev[2] += delta
		var nodes: Array = (ev[1] as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n))
		ev[1] = nodes
		var far := true
		for n in nodes:
			if (n as Node3D).global_position.distance_to(_player.global_position) < 260.0:
				far = false
		if nodes.is_empty() or (far and ev[2] > 30.0) or ev[2] > 900.0:
			for n in nodes:
				(n as Node).queue_free()
			_active.erase(ev)


## Ponto da estrada mais perto que fique 70–130 m à frente do jogador (fora da vista).
func _road_spot(min_d := 70.0, max_d := 130.0) -> Dictionary:
	var best := {}
	var bd := INF
	for c in get_tree().get_nodes_in_group("caravans"):
		var route: PackedVector3Array = (c as Caravan).route
		for i in range(0, route.size(), 3):
			var d := route[i].distance_to(_player.global_position)
			if d > min_d and d < max_d:
				var score := absf(d - (min_d + max_d) * 0.5) + randf() * 30.0
				if score < bd:
					bd = score
					var j := mini(i + 1, route.size() - 1)
					best = {"pos": route[i], "dir": (route[j] - route[maxi(i - 1, 0)]).normalized(), "route": route, "i": i}
	return best


## Chão perto de um ponto qualquer (para eventos fora da estrada).
func _ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 120.0, p.z), Vector3(p.x, p.y - 120.0, p.z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else p


func _villager(at: Vector3, role: int, tint := Color.WHITE) -> Villager:
	var v := (Preloader.get_res(VILLAGER) as PackedScene).instantiate() as Villager
	v.role = role
	v.jacket_tint = tint
	add_child(v)
	v.global_position = _ground(at) + Vector3.UP * 0.1
	return v


func _bandit(at: Vector3, skill := 0.45) -> Bandit:
	var b := (Preloader.get_res(BANDIT) as PackedScene).instantiate() as Bandit
	b.skill = skill
	add_child(b)
	b.global_position = _ground(at) + Vector3.UP * 0.1
	return b


func start(kind: String) -> bool:
	Prof.begin(&"event_director.start")
	var r := start_x(kind)
	Prof.end(&"event_director.start")
	return r


func start_x(kind: String) -> bool:
	var spot := _road_spot()
	if kind == "bounty_hunters" and spot.is_empty():
		spot = {"pos": _ground(_player.global_position + Vector3(70, 0, 0).rotated(Vector3.UP, randf() * TAU)), "dir": Vector3.FORWARD}
	if spot.is_empty() and kind in ["ambush", "help", "patrol", "riders", "camp_merchant"]:
		return false
	var nodes: Array = []
	var p: Vector3 = spot.get("pos", _player.global_position + Vector3(90, 0, 0).rotated(Vector3.UP, randf() * TAU))
	var fwd: Vector3 = spot.get("dir", Vector3.FORWARD)
	var side := fwd.cross(Vector3.UP).normalized()
	match kind:
		"ambush":
			# caravana por perto? senão, dois viajantes armados
			var victims: Array = []
			var caravan: Caravan = null
			for c in get_tree().get_nodes_in_group("caravans"):
				if (c as Node3D).global_position.distance_to(_player.global_position) < 150.0 and not (c as Caravan).under_attack:
					caravan = c
			if caravan and not caravan.crew().is_empty():
				p = caravan.global_position
				victims = caravan.crew().filter(func(v: Variant) -> bool: return (v as Villager).role == Villager.Role.ESCORT)
			else:
				for k in 2:
					var v := _villager(p + side * (k * 1.5), Villager.Role.ESCORT, Color(0.7, 0.6, 0.5))
					v.max_health = 80.0
					victims.append(v)
					nodes.append(v)
			var bandits: Array = []
			for k in 3:
				var b := _bandit(p + side * (6.0 + k * 1.5) + fwd * randf_range(-3, 3))
				if not victims.is_empty():
					b.duel = victims[k % victims.size()]
				bandits.append(b)
				nodes.append(b)
			if caravan:
				caravan.ambush(bandits)
			Events.notify.emit("Gritos e espadas na estrada à frente!")
		"bounty_hunters":
			# 2-3 caçadores de recompensa (melhores que bandidos comuns) vêm direto no jogador
			var n := 2 if Reputation.total_bounty() < 300 else 3
			for k in n:
				var b := _bandit(p + side * (k * 1.6), 0.7)
				b.max_health = 140.0
				b.health = 140.0
				b.damage = 19.0
				b.set_meta("bounty_hunter", true)
				b.sight_range = 60.0
				b.awareness = 1.0
				b.call_deferred("_alert")
				nodes.append(b)
			Events.notify.emit("Cavaleiros sem bandeira na estrada... Caçadores de recompensa atrás de você!")
		"help":
			var v := _villager(p + side * 3.0, Villager.Role.WANDER, Color(0.6, 0.5, 0.45))
			v.set_meta("needs_help", true)
			nodes.append(v)
			Events.notify.emit("Alguém pede ajuda perto da estrada...")
		"patrol":
			var route: PackedVector3Array = spot["route"]
			var i: int = spot["i"]
			var pts := PackedVector3Array()
			for k in range(i, mini(i + 60, route.size()), 4):
				pts.append(route[k])
			for k in 3:
				var g := _villager(p + side * (k - 1) * 1.2, Villager.Role.GUARD)
				g.waypoints = pts
				g.walk_speed = 1.5
				nodes.append(g)
		"hunters":
			var at := _ground(p + side * 40.0)
			var wl := get_tree().get_first_node_in_group("wildlife") as Wildlife
			if wl == null:
				return false
			var deer := wl.spawn_deer_at(at + side * 25.0, 3)
			var h := _villager(at, Villager.Role.ESCORT, Color(0.45, 0.5, 0.3))
			h.set_meta("hunter_targets", deer)
			nodes.append(h)
		"battle":
			var at := _ground(p + side * 25.0)
			var guards: Array = []
			for k in 3:
				guards.append(_villager(at + side * (k - 1) * 2.0, Villager.Role.GUARD))
			for k in 3:
				var b := _bandit(at + side * (k - 1) * 2.0 + fwd * 8.0, 0.5)
				b.duel = guards[k]
				(guards[k] as Villager).duel = b
				nodes.append(b)
			nodes.append_array(guards)
			Events.notify.emit("Soldados de Valdoria enfrentam um bando por perto!")
		"riders":
			var route: PackedVector3Array = spot["route"]
			for k in 2:
				var r := Node3D.new()
				r.set_script(load("res://scripts/world/rider.gd"))
				r.set("route", route)
				r.set("start_index", maxi(int(spot["i"]) - 30 - k * 3, 0))
				add_child(r)
				nodes.append(r)
		"crossing":
			var wl := get_tree().get_first_node_in_group("wildlife") as Wildlife
			if wl == null:
				return false
			var herd := wl.spawn_deer_at(_ground(p + side * 18.0), 4)
			for a in herd:
				(a as Animal).home = p - side * 30.0
				(a as Animal)._target = p - side * 30.0
				(a as Animal)._set_state(Animal.S.WANDER)
		"camp_merchant", "camp_bandit":
			var at := _ground(p + side * 14.0)
			var camp := Node3D.new()
			camp.set_script(load("res://scripts/world/temp_camp.gd"))
			camp.set("bandits", kind == "camp_bandit")
			add_child(camp)
			camp.global_position = at
			nodes.append(camp)
			if kind == "camp_merchant":
				Events.notify.emit("Fumaça de fogueira: um mercador acampou perto da estrada.")
	_cool[kind] = 420.0
	last_event = kind
	_active.append([kind, nodes, 0.0])
	return true
