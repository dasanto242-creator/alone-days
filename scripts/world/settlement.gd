class_name Settlement
extends Node3D
## Vila, aldeia ou cidade. Os moradores só existem quando o jogador está perto (nascem a
## ~150 m, somem a ~240 m): no celular, personagens animados longe são custo à toa.
## Segue o relógio do mundo: de dia todo mundo sai (das portas das casas); de noite só ficam
## guardas e a turma da taverna (os outros vão para casa sozinhos). Murmúrio da feira de dia.
## residents: [{pos (local), role, job, tint, yaw, shop (NodePath), indoor, stay}]

const VILLAGER_SCENE := "res://scenes/characters/villager.tscn"

@export var place_name := ""
@export_enum("village", "city", "hamlet") var kind := "village"
@export var style := "timber"
@export var radius := 50.0
@export var residents: Array = []
## Pontos das ruas (locais): os moradores andam entre eles.
@export var street_points := PackedVector3Array()
## Lugares: homes (portas), smith/wood/cook/fish [pos, rumo], farm [[pos, rumo]], social, tavern {...}
@export var spots := {}

var _spawned: Array[Node] = []
var _spawned_idx := {}       # índice do morador -> nó
var _check := 0.0
var _market: AudioStreamPlayer3D
var _was_day := true
var _pending := {}           # índice -> true (na fila do Spawner)
var _pts := PackedVector3Array()
var _near := false
var _came_out := false       # amanheceu com o jogador perto: moradores saem pelas portas
var _rain_was := false


func _ready() -> void:
	add_to_group("settlements")
	add_to_group("map_labels")
	_market = AudioStreamPlayer3D.new()
	_market.name = "Market"
	_market.stream = Biomes.loop_stream("market_loop")
	_market.max_distance = 70.0
	_market.unit_size = 10.0
	_market.volume_db = -6.0
	add_child(_market)


func map_kind() -> String:
	return kind


static func _day_now() -> bool:
	if WorldTime.instance == null:
		return true
	var h := WorldTime.instance.hour
	return h >= 6.0 and h < 21.0


func _process(delta: float) -> void:
	Prof.begin(&"settlement")
	_process_impl(delta)
	Prof.end(&"settlement")


func _process_impl(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 1.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var d := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length()
	var near := d < radius + 100.0
	var day := _day_now()
	_near = near or d < radius + 190.0
	if near:
		if day and not _was_day and not _spawned.is_empty():
			_came_out = true   # amanheceu: quem estava em casa sai pela porta
		spawn_residents()
	elif d > radius + 190.0 and not _spawned.is_empty():
		for v in _spawned:
			if is_instance_valid(v):
				v.queue_free()
		_spawned.clear()
		_spawned_idx.clear()
		_came_out = false
	_was_day = day
	# a chuva passou: quem se abrigou em casa sai de novo pelas portas
	var wt := WorldTime.instance
	# na neve a vida segue (só a nevasca recolhe o povo)
	var raining := wt != null and wt.rain > 0.35 and Biomes.desert(global_position) < 0.4 \
		and not (Biomes.snowland(global_position) > 0.4 and wt.storm < 0.6)
	if _rain_was and not raining:
		_came_out = true
	_rain_was = raining
	var market_on := near and day and kind != "hamlet" and d < radius + 40.0
	if market_on and not _market.playing:
		_market.play()
	elif not market_on and _market.playing:
		_market.stop()


## Cria quem deve estar na rua agora (e ainda não existe). De noite só guardas e taverna.
func spawn_residents() -> void:
	Prof.begin(&"settlement.spawn_residents")
	spawn_residents_x()
	Prof.end(&"settlement.spawn_residents")


func spawn_residents_x() -> void:
	var day := _day_now()
	var player := get_tree().get_first_node_in_group("player") as Node3D
	for i in residents.size():
		var r: Dictionary = residents[i]
		if _pending.has(i) or (_spawned_idx.has(i) and is_instance_valid(_spawned_idx[i])):
			continue
		var role: int = r.get("role", 0)
		var night_ok: bool = role == 2 or bool(r.get("indoor", false)) or r.has("home_life")
		if not day and not night_ok:
			continue
		if not _in_hours(r):
			continue
		# chovendo: quem fica na rua (não guarda, não vendedor, não da taverna) fica em casa
		if _rain_was and not r.get("indoor", false) and role in [0, 3, 4] and String(r.get("job", "")) not in ["smith", "cook"]:
			continue
		# cada morador nasce num quadro (fila com orçamento de tempo), os mais perto primeiro
		var at := to_global(r["pos"] as Vector3)
		var prio := player.global_position.distance_to(at) if player else 0.0
		_pending[i] = true
		Spawner.enqueue(_spawn_one.bind(i), prio)


## Horário de quem não fica o dia todo (fregueses da taverna): [início, fim) em horas (fim > 24 = madrugada).
func _in_hours(r: Dictionary) -> bool:
	if not r.has("hours") or WorldTime.instance == null:
		return true
	var hr: Vector2 = r["hours"]
	var h := WorldTime.instance.hour
	return (h >= hr.x and h < hr.y) or (h + 24.0 >= hr.x and h + 24.0 < hr.y)


func _spawn_one(i: int) -> void:
	_pending.erase(i)
	if _spawned_idx.has(i) and is_instance_valid(_spawned_idx[i]):
		return
	if not _near:
		return   # o jogador já foi embora antes da vez dele
	var r: Dictionary = residents[i]
	var role: int = r.get("role", 0)
	var scene := Preloader.get_res(VILLAGER_SCENE) as PackedScene
	if _pts.is_empty():
		for p in street_points:
			_pts.append(to_global(p))
	var homes: PackedVector3Array = spots.get("homes", PackedVector3Array())
	var v := scene.instantiate()
	v.set("role", role)
	v.set("job", r.get("job", ""))
	v.set("jacket_tint", r.get("tint", Color.WHITE))
	v.set("face_yaw", r.get("yaw", 0.0))
	v.set("indoor", r.get("indoor", false))
	v.set("settlement", self)
	v.set("look_seed", hash(place_name) + i * 7919)
	v.set("region_style", style)
	v.set("resident_index", i)
	if homes.size() > 0 and r.get("home", -1) is int and int(r.get("home", -1)) >= 0:
		v.set("home_door", to_global(homes[int(r["home"]) % homes.size()]))
	# amigos: vizinhos de casa e colegas de rua (índices fixos, os mesmos todo dia)
	v.set("friends", [posmod(i + 1, residents.size()), posmod(i - 1, residents.size()), posmod(i * 7 + 3, residents.size())])
	if r.get("stay", false):
		v.set("wander_radius", 2.0)   # guarda de portão: fica no posto
	else:
		v.set("waypoints", _pts)
	if r.has("shop"):
		v.set_meta("shop", get_node_or_null(r["shop"]))
	if r.has("to"):
		v.set_meta("route_b", to_global(r["to"] as Vector3))
	if r.has("hours"):
		v.set_meta("hours", r["hours"])
	var hl: Node = get_node_or_null(r["home_life"]) if r.has("home_life") else null
	if hl:
		v.set_meta("home_life", hl)
	add_child(v)
	var pos: Vector3 = r["pos"]
	# de manhã sai de casa: nasce na porta mais perto e anda até o posto
	var spawn_at := pos
	if _came_out and homes.size() > 0 and not r.get("indoor", false) and role in [0, 3, 4]:
		var best := INF
		for h in homes:
			var dd := h.distance_to(pos)
			if dd < best:
				best = dd
				spawn_at = h
	(v as Node3D).position = spawn_at + Vector3.UP * 0.05
	v.set("_home", to_global(pos))
	# família que mora numa casa com interior: de noite já está lá dentro, dormindo
	if hl and not _day_now():
		hl.call_deferred("place_sleeping", v)
	_spawned.append(v)
	_spawned_idx[i] = v


func resident_count() -> int:
	var n := 0
	for v in _spawned:
		if is_instance_valid(v):
			n += 1
	return n
