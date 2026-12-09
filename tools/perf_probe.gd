extends Node
## Perfil de quadros: percorre um trajeto (fora da cidade -> Valdoria -> deserto -> oásis)
## com o jogo rodando e anota cada quadro lento com as seções de script que mais pesaram
## (Prof), draw calls, triângulos e quantos nós nasceram. Uso:
##   godot --path . --rendering-driver vulkan --resolution 640x360 res://tools/perf_probe.tscn

var PATH := [Vector3(150, 0, 262), Vector3(330, 0, 262), Vector3(420, 0, 262), Vector3(470, 0, 330),
	Vector3(560, 0, 560), Vector3(560, 0, 760), Vector3(560, 0, 800)]
var SPEED := 11.0

var _world: Node
var _player: CharacterBody3D
var _seg := 0
var _t := 0.0
var _frames: Array = []
var _last_us := 0
var _last_nodes := 0
var _running := false
var _quality := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_quality = int(args[0])
	GameSettings.set_quality(_quality)
	var env_path := OS.get_environment("PERF_PATH")   # "x,z;x,z;..." (ex.: andar dentro de uma vila)
	if env_path != "":
		PATH = []
		for pt in env_path.split(";"):
			var c := pt.split(",")
			PATH.append(Vector3(float(c[0]), 0, float(c[1])))
		SPEED = 4.0
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	await get_tree().create_timer(2.0).timeout
	var wt := _world.get_node("WorldTime") as WorldTime
	wt.hour = 13.0
	wt.set_weather(WorldTime.W.CLEAR, true)
	_place(PATH[0])
	await get_tree().create_timer(4.0).timeout
	if OS.get_environment("PERF_WARM") == "1":
		# como no jogo: aquece os shaders atrás da tela de carregamento
		var t := Time.get_ticks_msec()
		await Preloader.call("_warmup", _world)
		print("PERF warmup %d ms" % (Time.get_ticks_msec() - t))
		await get_tree().create_timer(1.0).timeout
	var off := OS.get_environment("PERF_OFF")   # nós para desligar (bisseção de engasgos)
	for nm in off.split(",", false):
		var n := _world.find_child(nm, true, false)
		print("PERF off ", nm, " ", n)
		if n:
			n.process_mode = Node.PROCESS_MODE_DISABLED
	var grp := OS.get_environment("PERF_OFFGROUP")   # grupo inteiro desligado (ex.: villagers)
	for g in grp.split(",", false):
		var nn := get_tree().get_nodes_in_group(g)
		print("PERF offgroup ", g, " ", nn.size())
		for n in nn:
			n.process_mode = Node.PROCESS_MODE_DISABLED
			if n is Node3D:
				(n as Node3D).visible = false
		Prof.enabled = true
	Prof.take()
	_last_us = Time.get_ticks_usec()
	_last_nodes = get_tree().get_node_count()
	_running = true


func _ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400, p.z), Vector3(p.x, -100, p.z), 1)
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	return ((hit.position as Vector3) if not hit.is_empty() else p) + Vector3.UP * 0.1


func _place(p: Vector3) -> void:
	_player.global_position = _ground(p)
	_player.velocity = Vector3.ZERO
	_player.set("_air_peak_y", _player.global_position.y)


func _physics_process(delta: float) -> void:
	if not _running:
		return
	var a: Vector3 = PATH[_seg]
	var b: Vector3 = PATH[_seg + 1]
	var len := a.distance_to(b)
	_t += SPEED * delta / len
	if _t >= 1.0:
		_t = 0.0
		_seg += 1
		if _seg >= PATH.size() - 1:
			_running = false
			_report()
			return
		a = PATH[_seg]
		b = PATH[_seg + 1]
	var p := a.lerp(b, _t)
	_place(p)
	var f := (b - a).normalized()
	_player.rotation.y = atan2(-f.x, -f.z)


func _process(_delta: float) -> void:
	if not _running:
		return
	var now := Time.get_ticks_usec()
	var nodes := get_tree().get_node_count()
	_frames.append({
		"ms": (now - _last_us) / 1000.0,
		"prof": Prof.take(),
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"tris": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"dn": nodes - _last_nodes,
		"pos": _player.global_position,
		"hour": WorldTime.instance.hour,
		"proc": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"phys": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"res": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"pipe": Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
			+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH),
	})
	_last_us = now
	_last_nodes = nodes


func _report() -> void:
	var ms: Array = _frames.map(func(f: Dictionary) -> float: return f.ms)
	var sorted := ms.duplicate()
	sorted.sort()
	var med: float = sorted[sorted.size() / 2]
	var p95: float = sorted[int(sorted.size() * 0.95)]
	print("PERF frames=%d median=%.1fms p95=%.1fms max=%.1fms" % [ms.size(), med, p95, sorted[-1]])
	var procs: Array = _frames.map(func(f: Dictionary) -> float: return f.proc)
	procs.sort()
	print("PERF proc median=%.1fms" % procs[procs.size() / 2])
	var tris: Array = _frames.map(func(f: Dictionary) -> float: return f.tris)
	var draws: Array = _frames.map(func(f: Dictionary) -> float: return f.draws)
	print("PERF tris max=%dk avg=%dk  draws max=%d avg=%d" % [tris.max() / 1000, _avg(tris) / 1000, draws.max(), _avg(draws)])
	# soma das seções no trajeto todo
	var total := {}
	for f: Dictionary in _frames:
		for k in f.prof:
			total[k] = total.get(k, 0) + int(f.prof[k])
	var keys := total.keys()
	keys.sort_custom(func(x: Variant, y: Variant) -> bool: return total[x] > total[y])
	for k in keys.slice(0, 14):
		print("PERF total %-28s %8.1f ms  (%.2f ms/quadro)" % [k, total[k] / 1000.0, total[k] / 1000.0 / _frames.size()])
	var idx := range(_frames.size())
	idx.sort_custom(func(x: int, y: int) -> bool: return _frames[x].ms > _frames[y].ms)
	for i: int in idx.slice(0, 25):
		var f: Dictionary = _frames[i]
		var pk: Array = f.prof.keys()
		pk.sort_custom(func(x: Variant, y: Variant) -> bool: return f.prof[x] > f.prof[y])
		var top := ""
		for k in pk.slice(0, 4):
			top += " %s=%.1f" % [k, f.prof[k] / 1000.0]
		var nx: Dictionary = _frames[mini(i + 1, _frames.size() - 1)]
		print("PERF slow #%d %.1fms (med %.1f) h=%.2f pos=(%d,%d) nodes%+d draws=%d tris=%dk proc=%.0f/%.0f phys=%.0f/%.0f res%+d pipe=%d/%d |%s" % [
			i, f.ms, med, f.hour, f.pos.x, f.pos.z, f.dn, f.draws, f.tris / 1000, f.proc, nx.proc, f.phys, nx.phys,
			int(nx.res - f.res), int(f.pipe), int(nx.pipe), top])
	get_tree().quit()


func _avg(a: Array) -> float:
	var s := 0.0
	for v: float in a:
		s += v
	return s / maxf(a.size(), 1)
