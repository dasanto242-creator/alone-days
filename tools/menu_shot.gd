extends Node
## Arte do menu inicial: o herói no acampamento ao entardecer, fogo aceso, cervos pastando no
## campo e o vale atrás. Salva assets/ui/menu_bg.jpg (1920×1080).
## Uso: godot --path . --rendering-driver vulkan --resolution 1920x1080 res://tools/menu_shot.tscn

func _ready() -> void:
	GameSettings.set_quality(2)
	var world := (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(world)
	var p := world.get_node("Player") as PlayerController
	await get_tree().create_timer(0.8).timeout
	for c in get_tree().get_nodes_in_group("bandit_camps"):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	(world.get_node("EventDirector") as Node).set("enabled", false)
	var wt := WorldTime.instance
	wt.frozen = true
	wt.hour = float(OS.get_environment("HOUR")) if OS.get_environment("HOUR") != "" else 18.3
	wt.set_weather(WorldTime.W.CLEAR, true)
	for id in [&"jacket_fur", &"backpack", &"bow"]:
		p.inventory.add_item(id)
		p.inventory.equip(p.inventory.index_of(id))
	p.animator().show_equipment(p.inventory)
	for c in world.get_children():
		if c is CanvasLayer:
			(c as CanvasLayer).visible = false
	# beira do Lago do Norte, de frente para a água
	var c0: Vector3 = Fishing.LEGEND.at
	var spot := Vector3.ZERO
	var dir := Vector3.FORWARD
	for k in 16:
		var a := k * TAU / 16.0 + float(OS.get_environment("ANG")) if OS.get_environment("ANG") != "" else k * TAU / 16.0
		dir = Vector3(cos(a), 0, sin(a))
		var d := 6.0
		while d < 160.0 and StillWater.depth_at(c0.x + dir.x * d, c0.z + dir.z * d) > 0.0:
			d += 2.0
		var g := _ground(p, c0.x + dir.x * (d + 2.5), c0.z + dir.z * (d + 2.5))
		if d < 160.0 and absf(g.y - c0.y) < 3.0:
			spot = g
			break
	p.global_position = spot + Vector3.UP * 0.2
	p.rotation.y = atan2(dir.x, dir.z)
	await get_tree().create_timer(0.6).timeout
	var fwd := -p.global_basis.z
	var side := p.global_basis.x
	var camp_at := _ground(p, spot.x - fwd.x * 6.0 + side.x * 4.0, spot.z - fwd.z * 6.0 + side.z * 4.0)
	TravelCamp.restore(p, Transform3D(Basis(Vector3.UP, p.rotation.y + 2.2), camp_at), true, true)
	p.inventory.add_item(&"fishing_rod", 1)
	Fishing.start(p)
	await get_tree().create_timer(4.0).timeout
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.far = 900.0
	add_child(cam)
	var cp := spot - fwd * 4.6 - side * 3.2
	cp.y = _ground(p, cp.x, cp.z).y + 1.7
	cam.global_position = cp
	cam.look_at(spot + fwd * 14.0 + Vector3.UP * 2.2)
	cam.current = true
	await get_tree().create_timer(2.5).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_jpg("res://assets/ui/menu_bg.jpg", 0.88)
	print("MENU BG OK ", img.get_size())
	get_tree().quit()


func _ground(p: Node3D, x: float, z: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 400, z), Vector3(x, -100, z), 1)
	var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else Vector3(x, 0, z)
