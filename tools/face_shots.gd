extends Node3D
## Fileira de moradores para conferir a variedade de rostos (sementes e regiões diferentes).
## Uso: godot ... res://tools/face_shots.tscn

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.34, 0.37)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.72)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 20, 0)
	sun.light_energy = 1.3
	add_child(sun)
	var scene := load("res://scenes/characters/villager.tscn") as PackedScene
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 30.0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	var regions := ["timber", "coast", "desert", "stone", "city"]
	for page in 4:
		var vs: Array = []
		for i in 5:
			var v := scene.instantiate()
			v.set("look_seed", 1000 + page * 97 + i * 31)
			v.set("region_style", regions[page % regions.size()])
			v.process_mode = Node.PROCESS_MODE_DISABLED
			add_child(v)
			(v as Node3D).position = Vector3(i * 0.42 - 0.84, 0, 0)
			vs.append(v)
		await get_tree().process_frame
		for v in vs:
			v.process_mode = Node.PROCESS_MODE_INHERIT
			v.set_physics_process(false)
			(v.get_node("Visual") as Node3D).rotation.y = PI + 0.25
		cam.position = Vector3(0, 1.62, 2.3)
		cam.look_at(Vector3(0, 1.55, 0))
		for k in 30:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("res://build/screenshots/faces_%d.png" % page)
		print("shot faces_%d" % page)
		for v in vs:
			v.queue_free()
		await get_tree().process_frame
	get_tree().quit()
