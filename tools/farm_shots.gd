extends Node
## Fotos dos terrenos (v0.8): à venda, depois com tudo construído, lavoura crescendo e gente.
## Uso: godot ... res://tools/farm_shots.tscn -- <qualidade>   Saída: build/screenshots/farm_*.png

var _world: Node
var _player: PlayerController
var _rig: Node3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	GameSettings.set_quality(int(args[0]) if args.size() > 0 else 1)
	_world = (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Player") as PlayerController
	_rig = _world.get_node("CameraRig") as Node3D
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	await get_tree().create_timer(0.6).timeout
	for c in get_tree().get_nodes_in_group("bandit_camps"):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	(_world.get_node("EventDirector") as Node).set("enabled", false)
	_player.set("fall_damage_height", 10000.0)
	var wt := WorldTime.instance
	wt.hour = 10.0
	wt.frozen = true
	wt.set_weather(0, true)
	_player.inventory.add_item(&"coin", 50000)
	var only := OS.get_environment("KINDS")
	var done := {}
	for p: LandPlot in get_tree().get_nodes_in_group("land_plots"):
		if done.has(p.kind) or (only != "" and not p.kind in only.split(",")):
			continue
		done[p.kind] = true
		await _shoot(p)
	get_tree().quit()


func _place(p: Node3D, local: Vector3, look_local: Vector3, pitch := -10.0) -> void:
	var tx := p.global_transform
	var at := tx * local
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	var dir := (tx * look_local) - at
	_rig.set("_yaw_deg", rad_to_deg(atan2(-dir.x, -dir.z)))
	_rig.set("_pitch_deg", pitch)
	_player.set_facing_yaw(atan2(-dir.x, -dir.z))
	if _rig.has_method("snap_to_target"):
		_rig.call("snap_to_target")


func _snap(name: String, wait := 1.6) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://build/screenshots/farm_%s.png" % name))
	printerr("shot ", name)


func _shoot(p: LandPlot) -> void:
	var k := p.info()
	var hz: float = k.d * 0.5
	var hx: float = k.w * 0.5
	_place(p, Vector3(4.0, 0.2, hz + 9.0), Vector3(0, 0.5, 0), -14.0)
	await _snap(p.kind + "_0venda")
	p.buy(_player)
	for id: String in k.builds:
		p.build(_player, id)
	var i := 0
	for b: FieldBed in p.beds():
		b.crop = LandPlot.CROPS.keys()[i % 3]
		b.growth = [0.2, 0.55, 1.0, 0.8][i % 4]
		b.refresh()
		i += 1
	p.nest.egg = 6
	p.nest.milk = 3
	p.nest.soda_can = 10
	for r: String in ["farmhand", "farmhand", "herder", "guard"]:
		p.hire(r)
	p.cash = 1000
	p.apply()
	_place(p, Vector3(1.0, 0.2, hz - 1.0), Vector3(-hx * 0.5, 0.5, -hz * 0.5), -16.0)
	await _snap(p.kind + "_1lavoura", 6.0)
	_place(p, Vector3(-hx + 2.2 + 1.4, 0.2, -hz + 9.0), Vector3(-hx + 2.2 + 1.4, 0.3, -hz + 2.0), -18.0)
	await _snap(p.kind + "_2canteiros", 3.0)
	var barn := p.get_node("Barn") as Node3D
	_place(p, p.global_transform.affine_inverse() * (barn.global_transform * Vector3(-1.5, 0.2, 8.0)),
		p.global_transform.affine_inverse() * (barn.global_transform * Vector3(2.0, 1.2, 0)), -8.0)
	await _snap(p.kind + "_3celeiro_galinheiro")
	if p.has("corral"):
		var cor := p.get_node("Corral") as Node3D
		_place(p, p.global_transform.affine_inverse() * (cor.global_transform * Vector3(-5.5, 0.2, 4.5)),
			p.global_transform.affine_inverse() * (cor.global_transform * Vector3(0, 0.6, 0)), -12.0)
		await _snap(p.kind + "_4curral")
	if p.has("orchard"):
		var orc := p.get_node("Orchard") as Node3D
		_place(p, p.global_transform.affine_inverse() * (orc.global_transform * Vector3(2.0, 0.2, 6.0)),
			p.global_transform.affine_inverse() * (orc.global_transform * Vector3(0, 1.5, 0)), -8.0)
		await _snap(p.kind + "_5pomar")
	_place(p, Vector3(hx - 1.0, 0.2, hz - 1.0), Vector3(-hx * 0.3, 0.5, -hz * 0.3), -20.0)
	await _snap(p.kind + "_6geral", 3.0)
