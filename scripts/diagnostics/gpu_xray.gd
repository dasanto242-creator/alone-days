class_name GpuXray
extends Node
## Raio-X de desempenho NO APARELHO: mede o tempo de quadro e da GPU com tudo ligado e depois
## desligando uma coisa de cada vez (água, terreno, grama, árvores, sombras, luzes, partículas,
## céu, névoa, pessoas/bichos, pedras, interface, resolução). O que mais derruba o tempo é o
## gargalo daquele celular. O resultado aparece no painel de desempenho (dá para tirar print).

signal finished(text: String)

const FRAMES := 24

var _vp: RID
var _world: Node


func run() -> void:
	_world = get_tree().current_scene
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	var old_fps := Engine.max_fps
	Engine.max_fps = 0
	GameSettings.hold_resolution = true
	await get_tree().create_timer(0.6).timeout
	var base := await _measure()
	var lines := []
	var tests := {
		"água": func(on: bool) -> void: _toggle_shader("water", on),
		"terreno": func(on: bool) -> void: _toggle_shader("terrain", on),
		"grama": func(on: bool) -> void: _toggle_class("GrassField", on),
		"árvores": func(on: bool) -> void: _toggle_shader("foliage", on),
		"sombras": func(on: bool) -> void: _toggle_shadows(on),
		"luzes": func(on: bool) -> void: _toggle_type(["OmniLight3D", "SpotLight3D"], on),
		"partículas": func(on: bool) -> void: _toggle_type(["CPUParticles3D", "GPUParticles3D"], on),
		"céu": func(on: bool) -> void: _toggle_sky(on),
		"névoa": func(on: bool) -> void: _toggle_fog(on),
		"pessoas/bichos": func(on: bool) -> void: _toggle_groups(["villagers", "animals"], on),
		"pedras/seixos": func(on: bool) -> void: _toggle_groups(["shore_detail"], on),
		"interface": func(on: bool) -> void: _toggle_ui(on),
		"resolução 25%": func(on: bool) -> void: _toggle_res(on),
	}
	for k in tests:
		(tests[k] as Callable).call(false)
		await get_tree().create_timer(0.35).timeout
		var r := await _measure()
		(tests[k] as Callable).call(true)
		await get_tree().create_timer(0.25).timeout
		lines.append([base.frame - r.frame, "sem %-14s quadro %5.1f (%+5.1f)  GPU %5.1f (%+5.1f)" % [k, r.frame, r.frame - base.frame,
			r.gpu, r.gpu - base.gpu]])
	Engine.max_fps = old_fps
	GameSettings.hold_resolution = false
	lines.sort_custom(func(a, b): return a[0] > b[0])
	var txt := "RAIO-X (%s, 3D %d%%, %s)\nbase: quadro %.1f ms  GPU %.1f  CPU desenho %.1f  draws %d\n" % [
		GameSettings.QUALITY_NAMES[GameSettings.quality], roundi(get_viewport().scaling_3d_scale * 100.0),
		RenderingServer.get_video_adapter_name(), base.frame, base.gpu, base.cpu, base.draws]
	for l in lines:
		txt += String(l[1]) + "\n"
	print(txt)
	finished.emit(txt)


func _measure() -> Dictionary:
	var g := 0.0
	var c := 0.0
	var draws := 0.0
	var t0 := Time.get_ticks_usec()
	for i in FRAMES:
		await get_tree().process_frame
		g += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
		c += RenderingServer.viewport_get_measured_render_time_cpu(_vp)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var frame := (Time.get_ticks_usec() - t0) / 1000.0 / FRAMES
	return {"frame": frame, "gpu": g / FRAMES, "cpu": c / FRAMES, "draws": roundi(draws / FRAMES)}


func _geoms() -> Array:
	return _world.find_children("*", "GeometryInstance3D", true, false)


func _mat_path(gi: GeometryInstance3D) -> String:
	var m := gi.material_override
	if m == null and gi is MeshInstance3D and (gi as MeshInstance3D).mesh and (gi as MeshInstance3D).mesh.get_surface_count() > 0:
		m = (gi as MeshInstance3D).get_active_material(0)
	if m == null and gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh and (gi as MultiMeshInstance3D).multimesh.mesh:
		var mm := (gi as MultiMeshInstance3D).multimesh.mesh
		if mm.get_surface_count() > 0:
			m = mm.surface_get_material(0)
	if m is ShaderMaterial and (m as ShaderMaterial).shader:
		return (m as ShaderMaterial).shader.resource_path
	return ""


var _hidden: Array = []


func _hide(n: Node3D) -> void:
	if n.visible:
		n.visible = false
		_hidden.append(n)


func _restore() -> void:
	for n in _hidden:
		if is_instance_valid(n):
			(n as Node3D).visible = true
	_hidden.clear()


func _toggle_shader(tag: String, on: bool) -> void:
	if on:
		_restore()
		return
	for gi in _geoms():
		if _mat_path(gi).contains(tag):
			_hide(gi)


func _toggle_class(cls: String, on: bool) -> void:
	if on:
		_restore()
		return
	for n in _world.find_children("*", "Node3D", true, false):
		var sc := n.get_script() as Script
		if sc and sc.get_global_name() == cls:
			_hide(n)


func _toggle_type(types: Array, on: bool) -> void:
	if on:
		_restore()
		return
	for t in types:
		for n in _world.find_children("*", t, true, false):
			_hide(n)


func _toggle_groups(groups: Array, on: bool) -> void:
	if on:
		_restore()
		return
	for g in groups:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D:
				_hide(n)


var _shadow_lights: Array = []


func _toggle_shadows(on: bool) -> void:
	if not on:
		_shadow_lights.clear()
		for n in _world.find_children("*", "Light3D", true, false):
			if (n as Light3D).shadow_enabled:
				_shadow_lights.append(n)
				(n as Light3D).shadow_enabled = false
	else:
		for n in _shadow_lights:
			if is_instance_valid(n):
				(n as Light3D).shadow_enabled = true


func _env() -> Environment:
	var we := _world.find_child("WorldEnvironment", true, false) as WorldEnvironment
	return we.environment if we else null


var _bg := -1


func _toggle_sky(on: bool) -> void:
	var e := _env()
	if e == null:
		return
	if not on:
		_bg = e.background_mode
		e.background_mode = Environment.BG_COLOR
	else:
		e.background_mode = _bg


func _toggle_fog(on: bool) -> void:
	var e := _env()
	if e:
		e.fog_enabled = on


var _layers: Array = []


func _toggle_ui(on: bool) -> void:
	if not on:
		_layers.clear()
		for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
			if (n as CanvasLayer).visible:
				_layers.append(n)
				(n as CanvasLayer).visible = false
	else:
		for n in _layers:
			if is_instance_valid(n):
				(n as CanvasLayer).visible = true


var _res := 1.0


func _toggle_res(on: bool) -> void:
	if not on:
		_res = get_viewport().scaling_3d_scale
		get_viewport().scaling_3d_scale = 0.25
	else:
		get_viewport().scaling_3d_scale = _res
