extends Node
## Raio-X da CPU: quanto cada tipo de script gasta por quadro no ponto de pesca (Prainha).
## Mede o tempo de _process + _physics_process com tudo ligado e depois pausando todos os
## nós de um script de cada vez. Uso:  godot --headless --path . res://tools/cpu_probe.tscn

const SPOT := "Prainha"
const FRAMES := 240

var _world: Node


func _ready() -> void:
	GameSettings.set_quality(0)
	GameSettings.set_fps_limit(0)
	Engine.max_fps = 0
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	await get_tree().create_timer(2.0).timeout
	var wt := _world.get_node("WorldTime") as WorldTime
	wt.hour = 15.0
	wt.set_weather(WorldTime.W.CLEAR, true)
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	for s in get_tree().get_nodes_in_group("fishing_spots"):
		if String(s.get("place_name")).contains(SPOT):
			player.global_position = (s as Node3D).global_position + Vector3.UP * 0.3
	await get_tree().create_timer(5.0).timeout
	var base := await _measure()
	print("CPU base: process %.2f ms  physics %.2f ms  (nós %d)" % [base.p, base.f, get_tree().get_node_count()])
	print("CPU física: corpos ativos %d  pares %d  ilhas %d" % [Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)])
	var procs := 0
	var phys := 0
	for n in get_tree().root.find_children("*", "", true, false):
		if n.is_processing():
			procs += 1
		if n.is_physics_processing():
			phys += 1
	print("CPU nós com _process: %d  com _physics_process: %d" % [procs, phys])
	# custo só do motor de física (scripts de física desligados)
	var off := []
	for n in get_tree().root.find_children("*", "", true, false):
		if n.is_physics_processing() and n != self:
			off.append(n)
			n.set_physics_process(false)
	var rb := await _measure()
	for n in off:
		if is_instance_valid(n):
			n.set_physics_process(true)
	print("CPU sem scripts de física: physics %.2f ms (scripts de física = %.2f ms)" % [rb.f, base.f - rb.f])
	var base2 := await _measure()
	print("CPU base de novo (ruído): process %.2f ms  physics %.2f ms" % [base2.p, base2.f])
	# agrupa os nós por script
	var by: Dictionary = {}
	for n in _world.find_children("*", "", true, false):
		var sc := n.get_script() as Script
		if sc == null:
			continue
		if not (n.has_method("_process") or n.has_method("_physics_process")):
			continue
		var key: String = String(sc.get_global_name()) if sc.get_global_name() != &"" else sc.resource_path.get_file()
		if not by.has(key):
			by[key] = []
		(by[key] as Array).append(n)
	# custo direto: chama _process/_physics_process de cada nó N vezes e cronometra
	var rows := []
	const N := 30
	for k in by:
		var nodes: Array = by[k]
		var tp := 0
		var tf := 0
		for rep in N:
			for n in nodes:
				if not is_instance_valid(n) or not (n as Node).is_inside_tree():
					continue
				if (n as Node).has_method("_process") and (n as Node).is_processing():
					var t0 := Time.get_ticks_usec()
					n.call("_process", 1.0 / 30.0)
					tp += Time.get_ticks_usec() - t0
				if (n as Node).has_method("_physics_process") and (n as Node).is_physics_processing():
					var t1 := Time.get_ticks_usec()
					n.call("_physics_process", 1.0 / 30.0)
					tf += Time.get_ticks_usec() - t1
			await get_tree().process_frame
		rows.append([(tp + tf) / 1000.0 / N, k, nodes.size(), tp / 1000.0 / N, tf / 1000.0 / N])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var tot := 0.0
	for r in rows:
		tot += r[0]
	print("CPU total scripts (process + 1 passo de física): %.2f ms" % tot)
	for r in rows.slice(0, 30):
		print("CPU %-28s x%-4d  %6.3f ms  (process %6.3f, física/passo %6.3f)" % [r[1], r[2], r[0], r[3], r[4]])
	get_tree().quit()


func _measure() -> Dictionary:
	var p := []
	var f := []
	for i in FRAMES:
		await get_tree().process_frame
		p.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		f.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	var sp := 0.0
	var sf := 0.0
	for x in p:
		sp += x
	for x in f:
		sf += x
	return {"p": sp / p.size(), "f": sf / f.size()}
