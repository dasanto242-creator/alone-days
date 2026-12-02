extends Node3D
## Folha de contato das animações de andar/correr (vista de lado e de frente) do jogador e de
## um morador, em várias fases do passo, com e sem o IK dos pés. Uso:
##   godot ... res://tools/anim_shots.tscn -- [ik=1|0] [sword=calm|guard]
## sword=calm: espada na mão sem perigo (braços soltos); sword=guard: em guarda. Só o jogador.

var _cam: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var ik_on := not args.has("ik=0")
	var sword := ""
	for a in args:
		if a.begins_with("sword="):
			sword = a.substr(6)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.6, 0.66)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.78)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	add_child(sun)
	var floor := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(40, 1, 40)
	cs.shape = bs
	cs.position.y = -0.5
	floor.add_child(cs)
	var fm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	fm.mesh = pm
	floor.add_child(fm)
	add_child(floor)
	# grade no chão para ver o pé escorregando
	for k in 40:
		var line := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.01, 0.005, 40)
		line.mesh = lm
		line.position = Vector3(-20 + k, 0.002, 0)
		add_child(line)
	_cam = Camera3D.new()
	add_child(_cam)
	_cam.fov = 40.0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	var who := {"player": "res://scenes/player/player.tscn", "villager": "res://scenes/characters/villager.tscn"}
	if sword != "":
		who.erase("villager")
	for name in who:
		var n := (load(who[name]) as PackedScene).instantiate() as Node3D
		add_child(n)
		n.global_position = Vector3.ZERO
		n.set_physics_process(false)
		n.set_process(false)
		for c in n.get_children():
			if c is Node and c.name != "Visual":
				c.process_mode = Node.PROCESS_MODE_DISABLED
		var anim := n.get_node("Visual") as SurvivorAnimator
		anim.rotation.y = PI * 0.5      # anda para -X (vista de lado: câmera em +Z)
		if not ik_on and anim.get("_feet"):
			(anim.get("_feet") as Node).queue_free()
			anim.set("_feet", null)
		var tag: String = name
		if sword != "":
			var inv := Inventory.new()

			inv.add_item(&"sword", 1)   # arma vai direto para o slot dela
			anim.set_combat_ready(sword == "guard")
			anim.set_wielded(ItemData.Slot.MELEE, inv)
			tag = name + "_sword_" + sword
		for gait in [[0.0, "idle"], [1.3, "walk"], [3.6, "run"]] if sword != "" else [[1.3, "walk"], [3.6, "run"], [5.8, "sprint"]]:
			var speed: float = gait[0]
			for k in 40:
				anim.update_pose(speed, 5.8, true, false, 1.0 / 60.0)
				await get_tree().process_frame
			for view in ["side", "front"]:
				for ph in 4:
					for k in 6:
						anim.update_pose(speed, 5.8, true, false, 1.0 / 60.0)
						await get_tree().process_frame
					if view == "side":
						_cam.global_position = Vector3(0, 1.0, 3.6)
						_cam.look_at(Vector3(0, 0.9, 0))
					else:
						_cam.global_position = Vector3(-3.6, 1.0, 0.0)
						_cam.look_at(Vector3(0, 0.9, 0))
					await get_tree().process_frame
					await get_tree().process_frame
					var img := get_viewport().get_texture().get_image()
					img.save_png("res://build/screenshots/anim_%s_%s_%s_%d.png" % [tag, gait[1], view, ph])
		print("shot ", name)
		n.queue_free()
		await get_tree().process_frame
	get_tree().quit()
