class_name Caravan
extends Node3D
## Caravana de mercadores indo e voltando por uma estrada entre cidades (carroça coberta puxada
## por cavalo, mercador e dois guardas de escolta). Ela anda mesmo quando o jogador está longe
## (só a posição na estrada avança); os personagens só existem quando ele está perto.
## Falar com o mercador abre a loja ambulante. Pode ser emboscada por bandidos (EventDirector).

const WAGON := "res://scenes/world/wagon.tscn"
const VILLAGER := "res://scenes/characters/villager.tscn"

@export var route := PackedVector3Array()
@export var route_name := ""
@export var speed := 2.1
@export var start_at := 0.0       # 0..1 da estrada

var s := 0.0                      # metros andados na estrada
var dir := 1.0
var facing := Vector3.FORWARD
var paused := 0.0
var under_attack := false
var _len: PackedFloat32Array = PackedFloat32Array()
var _total := 0.0
var _wagon: Node3D
var _crew: Array = []
var _anim: AnimationPlayer
var _tick := 0.0


func _ready() -> void:
	add_to_group("caravans")
	_len.resize(route.size())
	var acc := 0.0
	for i in route.size():
		if i > 0:
			acc += route[i].distance_to(route[i - 1])
		_len[i] = acc
	_total = acc
	s = _total * start_at
	_update_pose()


func pos_at(dist: float) -> Vector3:
	if route.size() < 2:
		return global_position
	dist = clampf(dist, 0.0, _total)
	var lo := 0
	var hi := route.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if _len[mid] < dist:
			lo = mid
		else:
			hi = mid
	var seg := maxf(_len[hi] - _len[lo], 0.001)
	return route[lo].lerp(route[hi], (dist - _len[lo]) / seg)


func _process(delta: float) -> void:
	Prof.begin(&"caravan")
	_process_impl(delta)
	Prof.end(&"caravan")


func _process_impl(delta: float) -> void:
	if route.size() < 2:
		return
	if under_attack:
		_check_attack()
	elif paused > 0.0:
		paused -= delta
	else:
		s += speed * dir * delta
		if s >= _total or s <= 0.0:
			s = clampf(s, 0.0, _total)
			dir = -dir
			paused = randf_range(25.0, 60.0)   # descansa na cidade
	_update_pose()
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		_stream()
	if _anim:
		var moving := paused <= 0.0 and not under_attack
		var want := "walk" if moving else "idle"
		for a in _anim.get_animation_list():
			if String(a).ends_with(want):
				if _anim.current_animation != a:
					_anim.play(a, 0.3)
				# passo do cavalo dura 1,7 m/s: na velocidade da carroça as patas acompanham o chão
				_anim.speed_scale = speed / 1.7 if moving else 1.0
				break


func _update_pose() -> void:
	var p := pos_at(s)
	var ahead := pos_at(s + dir * 3.0)
	var f := ahead - p
	f.y = 0.0
	if f.length() > 0.01:
		facing = f.normalized()
	global_position = p
	rotation.y = atan2(facing.x, facing.z)


## Perto do jogador: cria carroça, cavalo e gente; longe: some tudo (só a posição continua).
func _stream() -> void:
	Prof.begin(&"caravan.stream")
	_stream_x()
	Prof.end(&"caravan.stream")


func _stream_x() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var d := player.global_position.distance_to(global_position)
	if d < 170.0 and _wagon == null and not _queued:
		# carroça e cada pessoa nascem em quadros separados (fila com orçamento)
		_queued = true
		Spawner.enqueue(_make_wagon, d)
		for k in 3:
			Spawner.enqueue(_make_crew.bind(k), d + 0.5)
	elif d > 230.0 and _wagon != null:
		_queued = false
		_wagon.queue_free()
		_wagon = null
		_anim = null
		for v in _crew:
			if is_instance_valid(v):
				(v as Node).queue_free()
		_crew.clear()


var _queued := false


func _make_wagon() -> void:
	if _wagon != null or not _queued:
		return
	_wagon = (Preloader.get_res(WAGON) as PackedScene).instantiate() as Node3D
	add_child(_wagon)
	var rattle := AudioStreamPlayer3D.new()
	rattle.name = "Rattle"
	rattle.stream = Biomes.loop_stream("cart_loop")
	rattle.unit_size = 4.0
	rattle.max_distance = 40.0
	rattle.volume_db = -6.0
	_wagon.add_child(rattle)
	rattle.play()
	_anim = _wagon.find_child("AnimationPlayer", true, false) as AnimationPlayer


func _make_crew(k: int) -> void:
	if not _queued or _crew.size() >= 3:
		return
	var v := (Preloader.get_res(VILLAGER) as PackedScene).instantiate()
	v.set("role", Villager.Role.SHOPKEEPER if k == 0 else Villager.Role.ESCORT)
	v.set("jacket_tint", Color(0.7, 0.5, 0.3) if k == 0 else Color.WHITE)
	v.set("look_seed", get_instance_id() + k * 131)
	get_parent().add_child(v)
	var off: Vector3 = [Vector3(1.5, 0, -1.2), Vector3(-1.5, 0, 1.2), Vector3(1.5, 0, 3.0)][k]
	(v as Node3D).global_position = global_transform * off + Vector3.UP * 0.3
	v.set("follow", self)
	v.set("follow_offset", off)
	if k == 0:
		var shop := _wagon.get_node_or_null("Shop") if _wagon else null
		if shop:
			v.set_meta("shop", shop)
	_crew.append(v)


func crew() -> Array:
	return _crew.filter(func(v: Variant) -> bool: return is_instance_valid(v) and not (v as Villager).is_dead())


## Emboscada: a caravana para; acaba quando os bandidos caem (ou a escolta).
func ambush(bandits: Array) -> void:
	under_attack = true
	set_meta("bandits", bandits)


func _check_attack() -> void:
	var bandits: Array = get_meta("bandits", [])
	var alive := bandits.filter(func(b: Variant) -> bool: return is_instance_valid(b) and not (b as Bandit).is_dead())
	var guards := crew().filter(func(v: Variant) -> bool: return (v as Villager).role == Villager.Role.ESCORT)
	if alive.is_empty() or guards.is_empty():
		under_attack = false
		if alive.is_empty() and not guards.is_empty():
			Events.notify.emit("A caravana segue viagem. O mercador agradece.")
			var player := get_tree().get_first_node_in_group("player") as Node3D
			if player and player.global_position.distance_to(global_position) < 40.0:
				var inv: Inventory = player.get("inventory")
				if inv:
					inv.add_item(&"coin", 30, 100.0)
					Events.notify.emit("Recompensa: 30 moedas")
					Reputation.deed("defesas", global_position)
					Reputation.add_honor(Reputation.region_at(global_position), 4.0)
