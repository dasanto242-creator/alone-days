class_name FishingSpot
extends DiscoverySite
## Ponto de pesca do mapa (deque, píer, pedras na beira do poço, prainha): aparece no mapa e no
## minimapa (peixinho azul) depois de descoberto. Guarda o tipo de água e o ponto na água para onde
## o pescador costuma arremessar (a "boa"). Pescadores da região às vezes estão aqui.

@export var water := "river"
@export var target := Vector3.ZERO     # global: onde a água é boa
@export var structure := "rocks"

var spot_name: String:
	get:
		return place_name


const _VILLAGER := "res://scenes/characters/villager.tscn"

var _fishers: Array = []
var _fcheck := 0.0


func _ready() -> void:
	super._ready()
	add_to_group("fishing_spots")
	kind = "fish"


## Pescadores da região: de dia, com tempo bom, um ou dois aparecem pescando aqui quando o
## jogador chega perto (cada ponto tem seus dias); somem quando ele vai embora ou escurece.
func _process(delta: float) -> void:
	super._process(delta)
	_fcheck -= delta
	if _fcheck > 0.0:
		return
	_fcheck = 2.0
	var p := get_tree().get_first_node_in_group("player") as Node3D
	var wt := WorldTime.instance
	if p == null or wt == null:
		return
	var d := p.global_position.distance_to(global_position)
	var ok := wt.hour > 5.0 and wt.hour < 19.0 and wt.rain < 0.55 and wt.storm < 0.3
	if _fishers.is_empty():
		if ok and d < 120.0 and d > 35.0 and hash("%s:%d" % [place_name, wt.day]) % 3 != 0:
			_spawn_fishers()
	elif d > 170.0 or not ok:
		for v in _fishers:
			if is_instance_valid(v):
				(v as Node).queue_free()
		_fishers.clear()


func _spawn_fishers() -> void:
	if not ResourceLoader.exists(_VILLAGER):
		return
	var n := 1 + int(hash(place_name) % 2 == 0)
	var to_w := target - global_position
	to_w.y = 0.0
	var fwd := to_w.normalized() if to_w.length() > 0.5 else -global_basis.z
	var side := fwd.cross(Vector3.UP)
	_fishers.append(null)     # marca: já pediu (a fila do Spawner cria um por quadro, sem engasgo)
	for i in n:
		Spawner.enqueue(_spawn_fisher.bind(i, fwd, side), global_position.distance_to(get_tree().get_first_node_in_group("player").global_position))


func _spawn_fisher(i: int, fwd: Vector3, side: Vector3) -> void:
	if _fishers.is_empty() or not is_inside_tree():
		return
	if true:
		var v := (Preloader.get_res(_VILLAGER) as PackedScene).instantiate() as Villager
		v.role = Villager.Role.WORKER
		v.job = "fish"
		v.look_seed = hash("%s%d" % [place_name, i])
		v.face_yaw = atan2(fwd.x, fwd.z)
		v.set_meta("water", water)
		var at := global_position + side * (4.0 + i * 3.5) * (1.0 if i % 2 == 0 else -1.0) + fwd * 0.5
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30.0, at + Vector3.DOWN * 30.0, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			v.free()
			return
		# não põe o pescador dentro da água
		if Waters.depth_at(float(hit.position.x), float(hit.position.z)) > 0.2:
			v.free()
			return
		get_parent().add_child(v)
		v.global_position = hit.position + Vector3.UP * 0.1
		_fishers.append(v)


func discover() -> void:
	if discovered:
		return
	super.discover()
	var sp: Array = []
	for id in FishSpecies.ids():
		var d := FishSpecies.get_data(id)
		if float((d.water as Dictionary).get(water, 0.0)) >= 0.6 and not d.get("legend", false):
			sp.append(String(d.name))
	if not sp.is_empty():
		Events.notify.emit("Ponto de pesca: %s (%s) — %s" % [place_name, FishSpecies.WATER_NAMES.get(water, water), ", ".join(sp.slice(0, 4))])
