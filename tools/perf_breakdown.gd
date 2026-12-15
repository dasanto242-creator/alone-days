extends Node
## Raio-X do custo de desenho num ponto de pesca (o enquadramento que mais aparece no jogo):
## mede o tempo de GPU com tudo ligado e depois desligando uma coisa de cada vez (água, grama,
## floresta, sombras, céu, terreno detalhado, NPCs...). O que mais derruba o tempo é o gargalo.
## Uso (o renderizador de software do servidor exagera o custo por pixel, mas a proporção vale):
##   godot --path . --rendering-driver vulkan --resolution 960x540 res://tools/perf_breakdown.tscn -- <qualidade 0..3>

const SPOT := "Prainha"
const FRAMES := 40

var _world: Node
var _vp: RID


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var q := int(args[0]) if args.size() > 0 else 0
	GameSettings.set_quality(q)
	GameSettings.set_fps_limit(60)
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	await get_tree().create_timer(2.0).timeout
	var wt := _world.get_node("WorldTime") as WorldTime
	wt.hour = 15.0
	wt.set_weather(WorldTime.W.CLEAR, true)
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	var sp: Node3D = null
	for s in get_tree().get_nodes_in_group("fishing_spots"):
		if String(s.get("place_name")).contains(SPOT):
			sp = s
	player.global_position = sp.global_position + Vector3.UP * 0.3
	var tgt: Vector3 = sp.get("target")
	var to := tgt - sp.global_position
	player.set_facing_yaw(atan2(-to.x, -to.z))
	var rig := get_tree().get_first_node_in_group("camera_rig")
	if rig == null:
		rig = player.camera_rig()
	rig.set("_yaw_deg", rad_to_deg(atan2(-to.x, -to.z)))
	rig.set("_pitch_deg", -14.0)
	await get_tree().create_timer(4.0).timeout
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	var base := await _measure()
	print("RAIO-X qualidade=%s resolução 3D=%.2f" % [GameSettings.QUALITY_NAMES[q], get_viewport().scaling_3d_scale])
	print("RAIO-X base: GPU %.1f ms  CPU %.1f ms  draws %d  tris %dk" % [base.gpu, base.cpu, base.draws, base.tris / 1000])
	var tests := {
		"agua": func(on: bool) -> void: _toggle_shader(&"water", on),
		"grama": func(on: bool) -> void: _toggle_class("GrassField", on),
		"floresta": func(on: bool) -> void: _toggle_name_contains(["Forest", "Trees", "Tree"], on),
		"sombras": func(on: bool) -> void: _toggle_shadows(on),
		"terreno": func(on: bool) -> void: _toggle_shader(&"terrain", on),
		"pessoas_bichos": func(on: bool) -> void: _toggle_groups(["villagers", "animals"], on),
		"ceu": func(on: bool) -> void: _toggle_sky(on),
		"pedras_seixos": func(on: bool) -> void: _toggle_name_contains(["Pebble", "Rock", "Seixo", "Boulder"], on),
	}
	for k in tests:
		(tests[k] as Callable).call(false)
		await get_tree().create_timer(0.4).timeout
		var r := await _measure()
		(tests[k] as Callable).call(true)
		await get_tree().create_timer(0.3).timeout
		print("RAIO-X sem %-15s GPU %6.1f ms (%+5.1f)  draws %4d (%+4d)  tris %5dk" % [k, r.gpu, r.gpu - base.gpu, r.draws,
			r.draws - base.draws, r.tris / 1000])
	get_tree().quit()


func _measure() -> Dictionary:
	var g := []
	var c := []
	var draws := 0.0
	var tris := 0.0
	for i in FRAMES:
		await get_tree().process_frame
		g.append(RenderingServer.viewport_get_measured_render_time_gpu(_vp))
		c.append(RenderingServer.viewport_get_measured_render_time_cpu(_vp))
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		tris += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	g.sort()
	c.sort()
	return {"gpu": g[g.size() / 2], "cpu": c[c.size() / 2], "draws": roundi(draws / FRAMES), "tris": roundi(tris / FRAMES)}


func _vis(n: Node, on: bool) -> void:
	if n is Node3D:
		(n as Node3D).visible = on


func _toggle_shader(tag: StringName, on: bool) -> void:
	for n in _world.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		var m := gi.material_override as ShaderMaterial
		if m == null and gi is MeshInstance3D and (gi as MeshInstance3D).mesh and (gi as MeshInstance3D).mesh.get_surface_count() > 0:
			m = (gi as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial
		if m and m.shader and String(m.shader.resource_path).contains(String(tag)):
			gi.visible = on


func _toggle_class(cls: String, on: bool) -> void:
	for n in _world.find_children("*", "", true, false):
		var sc := n.get_script() as Script
		if sc and sc.get_global_name() == cls:
			_vis(n, on)


func _toggle_name_contains(parts: Array, on: bool) -> void:
	for n in _world.find_children("*", "GeometryInstance3D", true, false):
		for p in parts:
			if String(n.name).contains(p):
				_vis(n, on)
				break


func _toggle_groups(groups: Array, on: bool) -> void:
	for g in groups:
		for n in get_tree().get_nodes_in_group(g):
			_vis(n, on)


func _toggle_shadows(on: bool) -> void:
	for n in _world.find_children("*", "DirectionalLight3D", true, false):
		(n as DirectionalLight3D).shadow_enabled = on


var _bg_mode := -1


func _toggle_sky(on: bool) -> void:
	var we := _world.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we == null:
		return
	if not on:
		_bg_mode = we.environment.background_mode
		we.environment.background_mode = Environment.BG_COLOR
	else:
		we.environment.background_mode = _bg_mode
