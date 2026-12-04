extends Node
## Quanto cada grupo de coisas desenha (triângulos/draw calls) num ponto do mapa.
## Uso: godot ... res://tools/perf_break.tscn -- x z yaw quality

var _world: Node


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var x := float(a[0]) if a.size() > 0 else 420.0
	var z := float(a[1]) if a.size() > 1 else 262.0
	var yaw := float(a[2]) if a.size() > 2 else 0.0
	GameSettings.set_quality(int(a[3]) if a.size() > 3 else 0)
	var t0 := Time.get_ticks_usec()
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	print("BREAK load sandbox %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	var wt := _world.get_node("WorldTime") as WorldTime
	wt.hour = 10.0
	wt.frozen = true
	(_world.get_node("EventDirector") as Node).set("enabled", false)
	var p := get_tree().get_first_node_in_group("player") as CharacterBody3D
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 400, z), Vector3(x, -100, z), 1)
	await get_tree().physics_frame
	var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
	p.global_position = (hit.position if not hit.is_empty() else Vector3(x, 5, z)) + Vector3.UP * 0.2
	p.rotation.y = deg_to_rad(yaw)
	var vs := load("res://scenes/characters/villager.tscn") as PackedScene
	for k in 3:
		t0 = Time.get_ticks_usec()
		var v := vs.instantiate()
		add_child(v)
		(v as Node3D).global_position = p.global_position + Vector3(50, 0, 50)
		print("BREAK villager instantiate+ready %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
		v.queue_free()
	for k in 6:
		await get_tree().create_timer(1.0).timeout
	await _measure("all")
	var groups := {
		"villagers": get_tree().get_nodes_in_group("villagers"),
		"animals": get_tree().get_nodes_in_group("animals"),
		"bandits": get_tree().get_nodes_in_group("bandits"),
	}
	for c in _world.get_children():
		if c is Node3D and c != p:
			groups["node:" + c.name] = [c]
	var w := _world.find_child("World", false, false)
	if w == null:
		w = _world.get_child(0)
	for c in _world.find_children("*", "Node3D", false, false):
		for cc in c.get_children():
			if cc is Node3D and c.name in ["WorldTerrain", "Places"]:
				groups["%s/%s" % [c.name, cc.name]] = [cc]
	var city: Node3D = null
	var best := INF
	for st in get_tree().get_nodes_in_group("settlement"):
		var d: float = (st as Node3D).global_position.distance_to(p.global_position)
		if d < best:
			best = d
			city = st
	print("BREAK cidade ", city.name if city else "nenhuma", " a %.0f m" % best)
	var sets := _world.find_child("Settlements", true, false)
	if sets:
		for st in sets.get_children():
			if st is Node3D and (st as Node3D).global_position.distance_to(p.global_position) < 300.0:
				groups["Settlements/" + st.name] = [st]
				for cc in st.get_children():
					if cc is Node3D:
						groups["%s/%s" % [st.name, cc.name]] = [cc]
	if city:
		for cc in city.get_children():
			if cc is Node3D:
				groups["%s/%s" % [city.name, cc.name]] = [cc]
				for c3 in cc.get_children():
					if c3 is Node3D:
						groups["%s/%s/%s" % [city.name, cc.name, c3.name]] = [c3]
	for g in groups:
		var nodes: Array = groups[g]
		var vis := []
		for n in nodes:
			vis.append(n.visible)
			n.visible = false
		var r := await _measure(g)
		for i in nodes.size():
			nodes[i].visible = vis[i]
	get_tree().quit()


var _base := Vector2.ZERO


func _measure(label: String) -> Vector2:
	for k in 4:
		await get_tree().process_frame
	var tris := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	if label == "all":
		_base = Vector2(tris, draws)
		print("BREAK all: tris=%dk draws=%d" % [tris / 1000, draws])
	else:
		var dt := _base.x - tris
		var dd := _base.y - draws
		if dt > 3000 or dd > 4:
			print("BREAK %-32s tris=%6dk draws=%4d" % [label, dt / 1000, dd])
	return Vector2(tris, draws)
