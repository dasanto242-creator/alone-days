class_name CaveSystem
extends Node3D
## Modo caverna: ao entrar, esconde o mundo lá de cima (terreno, vilas, floresta: não precisa
## desenhar nada disso), apaga o sol, troca o céu por breu e acende a tocha do jogador.
## Os interiores ficam bem abaixo do mapa, cada um com suas próprias luzes.

const KEEP := ["Player", "CameraRig", "HUD", "WorldEnvironment"]

var in_cave := false
var _hidden: Array[Node3D] = []
var _env_backup := {}
var _torch: OmniLight3D


func _ready() -> void:
	add_to_group("cave_system")
	_show_interiors(false)


## Interiores só aparecem com o jogador dentro (as luzes deles não custam nada lá fora).
func _show_interiors(on: bool) -> void:
	for c in get_children():
		if c is Node3D:
			(c as Node3D).visible = on


func travel(player: Node, to: Vector3, yaw: float, entering: bool, cave_name := "") -> void:
	var p := player as Node3D
	p.global_position = to
	if p is CharacterBody3D:
		(p as CharacterBody3D).velocity = Vector3.ZERO
	var vis := p.get_node_or_null("Visual") as Node3D
	if vis:
		vis.rotation.y = yaw
	p.reset_physics_interpolation()
	set_cave_mode(entering)
	if entering:
		# só o interior onde o jogador entrou aparece (masmorras e grutas ficam longe umas das outras)
		for c in get_children():
			if c is Node3D:
				(c as Node3D).visible = (c as Node3D).global_position.distance_to(to) < 420.0
		Events.dungeon_entered.emit(cave_name)
	var rig := get_tree().get_first_node_in_group("camera_rig")
	if rig:
		if entering:
			rig.enter_indoor()
		else:
			rig.exit_indoor()
		rig.snap_to_target()
	if entering:
		Events.notify.emit(cave_name)
	Sfx.play_2d(&"bag", -12.0)


func set_cave_mode(on: bool) -> void:
	if on == in_cave:
		return
	in_cave = on
	_show_interiors(on)
	var root := get_parent()
	var env_node := root.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var env := env_node.environment if env_node else null
	if on:
		_hidden.clear()
		for c in root.get_children():
			if c == self or not (c is Node3D) or String(c.name) in KEEP:
				continue
			if (c as Node3D).visible:
				(c as Node3D).visible = false
				_hidden.append(c)
		if env:
			_env_backup = {"bg": env.background_mode, "ambient": env.ambient_light_source,
				"amb_color": env.ambient_light_color, "amb_energy": env.ambient_light_energy,
				"fog": env.fog_enabled, "glow": env.glow_enabled, "reflect": env.reflected_light_source}
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(0.0, 0.0, 0.0)
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.32, 0.3, 0.36)
			env.ambient_light_energy = 0.32
			env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
			env.fog_enabled = false
		_set_torch(true)
	else:
		for n in _hidden:
			if is_instance_valid(n):
				n.visible = true
		_hidden.clear()
		if env and not _env_backup.is_empty():
			env.background_mode = _env_backup["bg"]
			env.ambient_light_source = _env_backup["ambient"]
			env.ambient_light_color = _env_backup["amb_color"]
			env.ambient_light_energy = _env_backup["amb_energy"]
			env.reflected_light_source = _env_backup["reflect"]
			env.fog_enabled = _env_backup["fog"]
		_set_torch(false)
	Events.cave_changed.emit(on)


## Luz quente em volta do jogador (lanterna/tocha) enquanto está na caverna.
func _set_torch(on: bool) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	if _torch == null or not is_instance_valid(_torch):
		_torch = OmniLight3D.new()
		_torch.name = "CaveTorch"
		_torch.light_color = Color(1.0, 0.72, 0.42)
		_torch.light_energy = 1.6
		_torch.omni_range = 11.0
		_torch.omni_attenuation = 1.3
		_torch.shadow_enabled = false
		player.add_child(_torch)
		_torch.position = Vector3(0.35, 1.9, 0.2)
	_torch.visible = on
