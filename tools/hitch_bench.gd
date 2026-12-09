extends Node
## Mede o custo de coisas que podem engasgar o jogo (v0.8.1): salvar, gente da fazenda
## nascendo, fazenda recuperando horas, raios de obstáculo e cuidados do cavalo.

func _ready() -> void:
	var world := (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(world)
	await get_tree().create_timer(1.5).timeout
	var p := get_tree().get_first_node_in_group("player") as PlayerController
	var t := Time.get_ticks_usec()
	for k in 3:
		t = Time.get_ticks_usec()
		SaveGame.save_now("bench")
		print("BENCH save_now %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var vs := load("res://scenes/characters/villager.tscn") as PackedScene
	for k in 3:
		t = Time.get_ticks_usec()
		var v := vs.instantiate()
		world.add_child(v)
		print("BENCH villager spawn %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var lp := get_tree().get_first_node_in_group("land_plots") as LandPlot
	lp.owned = true
	for id: String in lp.info().builds:
		lp.built[id] = true
	lp.apply()
	t = Time.get_ticks_usec()
	lp.last_abs = lp.now_abs() - 24.0 * 20.0
	lp.simulate()
	print("BENCH farm catch-up 20 dias %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	t = Time.get_ticks_usec()
	lp.apply()
	print("BENCH farm apply %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	await get_tree().physics_frame
	t = Time.get_ticks_usec()
	for k in 200:
		p.obstacles.adjust(Vector3(0, 0, -1), Vector3(0, 0, -3), 1.0 / 60.0)
	print("BENCH obstacle adjust %.3f ms/chamada" % ((Time.get_ticks_usec() - t) / 1000.0 / 200.0))
	var h := get_tree().get_first_node_in_group("horses") as Horse
	t = Time.get_ticks_usec()
	for k in 200:
		h.care.call("_scan_threats")
	print("BENCH horse scan %.3f ms/chamada" % ((Time.get_ticks_usec() - t) / 1000.0 / 200.0))
	t = Time.get_ticks_usec()
	for k in 1000:
		StairZone.at(p.global_position)
	print("BENCH stair at %.4f ms/chamada" % ((Time.get_ticks_usec() - t) / 1000.0 / 1000.0))
	print("BENCH nós na cena: %d, saveable: %d" % [get_tree().get_node_count(), get_tree().get_nodes_in_group("saveable").size()])
	get_tree().quit()
