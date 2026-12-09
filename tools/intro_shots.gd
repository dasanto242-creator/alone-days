extends Node
## Fotos da abertura: roda o ato pedido e salva um quadro a cada EVERY segundos.
## Uso: ACT=1 EVERY=2.5 MAXT=90 godot ... res://tools/intro_shots.tscn -- <qualidade>
## Saída: build/screenshots/intro_<ato>_<tempo>.png

var _world: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	GameSettings.set_quality(int(args[0]) if args.size() > 0 else 1)
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	await get_tree().create_timer(0.5).timeout
	var act := int(OS.get_environment("ACT")) if OS.get_environment("ACT") != "" else 1
	var every := float(OS.get_environment("EVERY")) if OS.get_environment("EVERY") != "" else 2.5
	var maxt := float(OS.get_environment("MAXT")) if OS.get_environment("MAXT") != "" else 90.0
	var only := OS.get_environment("AT")   # ex.: AT=12.5,30 (só esses tempos)
	var times: Array[float] = []
	if only != "":
		for s in only.split(","):
			times.append(float(s))
	var c := IntroCutscene.start(get_tree(), act)
	var next := every if times.is_empty() else times[0]
	var i := 0
	while is_instance_valid(c) and not c.done and c.clock < maxt:
		await get_tree().process_frame
		if c._act > act and act < 4:
			break
		if c.clock >= next:
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var path := "res://build/screenshots/intro_%d_%05.1f.png" % [act, c.clock]
			img.save_png(ProjectSettings.globalize_path(path))
			var vc := get_viewport().get_camera_3d()
			printerr("shot ", path, " cam=", vc.get_path() if vc else "-", " at ", vc.global_position if vc else Vector3.ZERO, "  sub: ", c.subtitle_text().left(50))
			i += 1
			if times.is_empty():
				next += every
			elif i < times.size():
				next = times[i]
			else:
				break
	print("INTRO shots: OK")
	get_tree().quit()
