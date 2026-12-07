class_name HuntingGrounds
extends Node3D
## Terrenos de caça: áreas do mapa feitas para caçar, longe das vilas.
##  - Mais bichos da espécie do lugar, e nascendo mais perto (Wildlife pergunta zone_at()).
##  - Vida em volta: cervo berrando ao longe de dia, uivo de lobo à noite, coruja, pica-pau;
##    pássaros levantando voo em bando quando alguém faz barulho (tiro, corrida, briga).
##  - No mapa de caça aparecem com nome e o que se caça ali. Na entrada, um aviso.
##  - Construídos no mapa (tools/world_places.gd): mirante de caça (sobe e vê os bichos em
##    volta), saleiro, cocho de ração, carcaça velha com ossos, trilha de bichos.

const ZONES := [
	{"name": "Campina dos Cervos", "at": Vector3(-350, 0, -300), "r": 120.0, "species": ["deer"],
		"desc": "manadas de cervos, de manhã cedo e no fim da tarde"},
	{"name": "Mata dos Javalis", "at": Vector3(-500, 0, 360), "r": 110.0, "species": ["boar", "deer"],
		"desc": "varas de javali fuçando a lama"},
	{"name": "Serra dos Lobos", "at": Vector3(310, 0, -760), "r": 130.0, "species": ["wolf", "deer"],
		"desc": "matilhas de lobos, mais à noite"},
	{"name": "Planície do Leste", "at": Vector3(630, 0, -50), "r": 110.0, "species": ["deer", "boar"],
		"desc": "cervos e javalis na beira do mato"},
	{"name": "Charco Fundo", "at": Vector3(-650, 0, 70), "r": 95.0, "species": ["boar", "deer"],
		"desc": "javalis e cervos que vêm beber"},
]

static var instance: HuntingGrounds

var _player: Node3D
var _tick := 1.0
var _inside := ""
var _call_t := 8.0
var _flock: CPUParticles3D


static func zone_at(p: Vector3) -> Dictionary:
	for z in ZONES:
		var c: Vector3 = z.at
		if Vector2(p.x - c.x, p.z - c.z).length() < float(z.r):
			return z
	return {}


func _ready() -> void:
	instance = self
	add_to_group("hunting_grounds")
	Events.noise_emitted.connect(_on_noise)
	_make_flock()


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 1.0
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	if _player.global_position.y < -50.0:
		return
	var z := zone_at(_player.global_position)
	var nm: String = z.get("name", "")
	if nm != _inside:
		_inside = nm
		if nm != "":
			Events.notify.emit("Terreno de caça: %s — %s" % [nm, z.desc])
			_call_t = 4.0
	if nm == "":
		return
	_call_t -= 1.0
	if _call_t <= 0.0:
		_call_t = randf_range(10.0, 24.0)
		_animal_call(z)


## Chamados ao longe (vêm de uma direção: dá para ir atrás).
func _animal_call(z: Dictionary) -> void:
	var night := WorldTime.instance != null and WorldTime.instance.is_night()
	var a := randf() * TAU
	var at := _player.global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(70.0, 140.0) + Vector3.UP * 4.0
	var species: Array = z.species
	var snd := &"bird_%d" % (randi() % 3)
	if night:
		snd = &"wolf_howl" if ("wolf" in species and randf() < 0.6) else &"owl"
	elif "deer" in species and randf() < 0.45:
		snd = &"deer_call"
	elif "wolf" in species and randf() < 0.2:
		snd = &"wolf_howl"
	elif randf() < 0.3:
		snd = &"wood_knock"   # pica-pau no tronco
	Sfx.play_3d(snd, at, 6.0 if snd in [&"wolf_howl", &"deer_call"] else 0.0)


## Barulho perto do jogador num terreno de caça: os pássaros levantam voo em bando.
func _on_noise(pos: Vector3, radius: float, _src: Node) -> void:
	if _inside == "" or _player == null or radius < 8.0:
		return
	if pos.distance_to(_player.global_position) > 30.0 or _flock.emitting:
		return
	var a := randf() * TAU
	_flock.global_position = pos + Vector3(cos(a), 0, sin(a)) * randf_range(10.0, 22.0) + Vector3.UP * 2.0
	_flock.restart()
	_flock.emitting = true
	Sfx.play_3d(&"wings_flock", _flock.global_position, 2.0)


func _make_flock() -> void:
	_flock = CPUParticles3D.new()
	_flock.name = "Flock"
	_flock.amount = 14
	_flock.lifetime = 3.0
	_flock.one_shot = true
	_flock.explosiveness = 0.75
	_flock.emitting = false
	_flock.local_coords = false
	_flock.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_flock.emission_sphere_radius = 3.0
	_flock.direction = Vector3(0.3, 1.0, 0.2)
	_flock.spread = 35.0
	_flock.gravity = Vector3(0.0, 1.5, 0.0)
	_flock.initial_velocity_min = 6.0
	_flock.initial_velocity_max = 10.0
	_flock.scale_amount_min = 0.8
	_flock.scale_amount_max = 1.2
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3(0, 0, -0.12), Vector3(-0.3, 0.05, 0.05), Vector3(0, 0, 0.1),
			Vector3(0, 0, -0.12), Vector3(0, 0, 0.1), Vector3(0.3, 0.05, 0.05)]:
		st.set_normal(Vector3.UP)
		st.add_vertex(v)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.11, 0.1)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := st.commit()
	mesh.surface_set_material(0, m)
	_flock.mesh = mesh
	add_child(_flock)
