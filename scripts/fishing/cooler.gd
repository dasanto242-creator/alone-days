class_name Cooler
extends RigidBody3D
## Cooler de pesca (caixa térmica): objeto físico de verdade, não item de inventário.
## - Pega pelas alças (agacha, segura, levanta), carrega na frente do corpo (pesa: o jogador anda
##   devagar), põe no chão, põe e tira da caçamba da caminhonete (fica preso lá enquanto viaja).
## - Tampa que abre e fecha (com dobradiça), gelo em cubos por dentro e os peixes guardados
##   aparecem deitados no gelo; a água do gelo derretido fica no fundo.
## - Gelo derrete com o calor (temperatura do ar, sol direto, tampa aberta); a temperatura interna
##   segue o gelo (perto de 1 °C) e sobe quando o gelo acaba. Cada peixe perde frescor conforme a
##   temperatura em que está: no gelo dura dias, no sol estraga em poucas horas.
## Tudo salvo (posição, se está na caminhonete, gelo, água, temperatura, peixes).

const SIZE := Vector3(0.74, 0.44, 0.44)      # comprimento (x), altura, largura
const EMPTY_KG := 6.5
const ICE_MAX := 12.0                        # kg de gelo que cabem
const FISH_CAP := 32.0                       # kg de peixe que cabem
const MELT_J := 334000.0                     # calor latente do gelo (J/kg)

static var instance: Cooler

@export var cooler_name := "Cooler 48 L"
@export var ice := 0.0    # kg
var melt := 0.0           # litros de água no fundo
@export var temp := 24.0   # °C dentro
var lid_open := false
## peixes: [{id, kg, cm, fresh (0..1), day, hour, place, rig, released...}]
var fish: Array = []
var carried := false
var in_truck := false
var truck: Truck = null

var _lid: Node3D
var _lid_angle := 0.0
var _ice_mmi: MultiMeshInstance3D
var _water: MeshInstance3D
var _fish_root: Node3D
var _sim_t := 0.0
var _last_hour := -1.0
var _shown_fish := -1
var _shown_ice := -1.0


func _ready() -> void:
	instance = self
	add_to_group("coolers")
	add_to_group("saveable")
	if not has_meta("save_key"):
		set_meta("save_key", String(name))
	mass = total_kg()
	collision_layer = 512 | 4          # carga + interativo
	collision_mask = 1 | 32 | 512 | 128
	continuous_cd = true
	can_sleep = true
	if get_node_or_null("Shape") == null:
		var cs := CollisionShape3D.new()
		cs.name = "Shape"
		var sh := BoxShape3D.new()
		sh.size = SIZE
		cs.shape = sh
		cs.position.y = SIZE.y * 0.5
		add_child(cs)
	_build_visual()
	_refresh_contents()


# ---------------------------------------------------------------- modelo (feito em código)

static func _mat(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, n := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	if n != "":
		mi.name = n
	parent.add_child(mi)
	return mi


func _build_visual() -> void:
	if get_node_or_null("Visual"):
		_lid = get_node("Visual/Lid")
		return
	var v := Node3D.new()
	v.name = "Visual"
	add_child(v)
	var white := _mat(Color(0.93, 0.93, 0.9), 0.55)
	var blue := _mat(Color(0.12, 0.33, 0.62), 0.5)
	var grey := _mat(Color(0.28, 0.29, 0.3), 0.7)
	var inside := _mat(Color(0.82, 0.84, 0.85), 0.4)
	var t := 0.035
	var hx := SIZE.x * 0.5
	var hz := SIZE.z * 0.5
	var h := SIZE.y - 0.06
	# paredes (oca, para ver o gelo e os peixes com a tampa aberta)
	_box(v, Vector3(SIZE.x, t, SIZE.z), Vector3(0, t * 0.5, 0), white)
	_box(v, Vector3(SIZE.x, h, t), Vector3(0, h * 0.5, hz - t * 0.5), white)
	_box(v, Vector3(SIZE.x, h, t), Vector3(0, h * 0.5, -hz + t * 0.5), white)
	_box(v, Vector3(t, h, SIZE.z), Vector3(hx - t * 0.5, h * 0.5, 0), white)
	_box(v, Vector3(t, h, SIZE.z), Vector3(-hx + t * 0.5, h * 0.5, 0), white)
	_box(v, Vector3(SIZE.x - t * 2.0, 0.01, SIZE.z - t * 2.0), Vector3(0, t + 0.005, 0), inside)
	# faixa azul embaixo, pés de borracha, alças nas pontas, trava e o bujão de dreno
	_box(v, Vector3(SIZE.x + 0.006, 0.05, SIZE.z + 0.006), Vector3(0, 0.03, 0), blue)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(v, Vector3(0.06, 0.02, 0.05), Vector3(sx * (hx - 0.06), -0.005, sz * (hz - 0.06)), grey)
		var handle := Node3D.new()
		handle.name = "Handle" + ("R" if sx > 0 else "L")
		handle.position = Vector3(sx * (hx + 0.03), h * 0.72, 0)
		v.add_child(handle)
		_box(handle, Vector3(0.03, 0.03, 0.2), Vector3.ZERO, grey)
		_box(handle, Vector3(0.05, 0.03, 0.03), Vector3(-sx * 0.015, 0, -0.1), grey)
		_box(handle, Vector3(0.05, 0.03, 0.03), Vector3(-sx * 0.015, 0, 0.1), grey)
	_box(v, Vector3(0.08, 0.05, 0.02), Vector3(0, h - 0.04, hz + 0.01), grey, "Latch")
	_box(v, Vector3(0.04, 0.04, 0.03), Vector3(hx - 0.1, 0.05, hz + 0.01), grey, "Drain")
	# tampa: dobradiça atrás (gira em x)
	_lid = Node3D.new()
	_lid.name = "Lid"
	_lid.position = Vector3(0, h, -hz)
	v.add_child(_lid)
	_box(_lid, Vector3(SIZE.x + 0.01, 0.06, SIZE.z + 0.01), Vector3(0, 0.03, hz), blue)
	_box(_lid, Vector3(SIZE.x - 0.1, 0.015, SIZE.z - 0.12), Vector3(0, 0.067, hz), _mat(Color(0.1, 0.27, 0.52), 0.5))
	for k in 2:
		_box(_lid, Vector3(0.12, 0.012, 0.08), Vector3(-0.2 + k * 0.4, 0.07, hz * 1.4), grey)   # porta-copos
	# gelo (cubos), água do degelo e lugar dos peixes
	_ice_mmi = MultiMeshInstance3D.new()
	_ice_mmi.name = "Ice"
	var cube := BoxMesh.new()
	cube.size = Vector3(0.045, 0.04, 0.045)
	var ice_mat := _mat(Color(0.86, 0.94, 1.0, 0.82), 0.08)
	ice_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ice_mat.rim_enabled = true
	cube.material = ice_mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cube
	_ice_mmi.multimesh = mm
	_ice_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.add_child(_ice_mmi)
	_water = _box(v, Vector3(SIZE.x - t * 2.0, 0.005, SIZE.z - t * 2.0), Vector3(0, t, 0),
		_mat(Color(0.5, 0.62, 0.66, 0.6), 0.05), "Melt")
	(_water.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fish_root = Node3D.new()
	_fish_root.name = "Fish"
	v.add_child(_fish_root)


func _refresh_contents() -> void:
	if _ice_mmi == null:
		return
	# gelo: até 160 cubos, em camadas, proporcional ao que sobrou
	var n := int(clampf(ice / ICE_MAX, 0.0, 1.0) * 160.0)
	if absf(n - _shown_ice) >= 1.0:
		_shown_ice = n
		var mm := _ice_mmi.multimesh
		mm.instance_count = n
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var inner := Vector2(SIZE.x - 0.1, SIZE.z - 0.1)
		for i in n:
			var layer := i / 40
			var p := Vector3(rng.randf_range(-inner.x, inner.x) * 0.5, 0.06 + layer * 0.035 + melt * 0.0012,
				rng.randf_range(-inner.y, inner.y) * 0.5)
			mm.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.6, rng.randf() * TAU, rng.randf() * 0.6)), p))
	_water.position.y = 0.035 + clampf(melt / 25.0, 0.0, 1.0) * 0.12
	_water.visible = melt > 0.2
	if _shown_fish != fish.size():
		_shown_fish = fish.size()
		for c in _fish_root.get_children():
			c.queue_free()
		var top := 0.08 + float(int(clampf(ice / ICE_MAX, 0.0, 1.0) * 160.0) / 40) * 0.035
		for i in mini(fish.size(), 8):
			var f: Dictionary = fish[i]
			var m := FishModel.make(StringName(f.id), float(f.kg))
			_fish_root.add_child(m)
			var cm := float(f.get("cm", 30.0)) / 100.0
			var fit := minf(1.0, (SIZE.x - 0.1) / maxf(cm, 0.01))
			m.scale *= fit
			m.position = Vector3(((i % 2) - 0.5) * 0.08, top + i * 0.025, -0.12 + (i % 3) * 0.12)
			m.rotation = Vector3(0, PI * 0.5 + (i % 2) * PI, PI * 0.5 * (1 if i % 2 == 0 else -1))
			FishModel.set_spoil(m, clampf(1.0 - float(f.get("fresh", 1.0)), 0.0, 1.0))


# ---------------------------------------------------------------- conteúdo

func fish_kg() -> float:
	var s := 0.0
	for f in fish:
		s += float(f.kg)
	return s


func total_kg() -> float:
	return EMPTY_KG + ice + melt + fish_kg()


func room_kg() -> float:
	return FISH_CAP - fish_kg()


func add_fish(f: Dictionary) -> bool:
	if float(f.kg) > room_kg():
		return false
	f = f.duplicate(true)
	if not f.has("fresh"):
		f["fresh"] = 1.0
	fish.append(f)
	mass = total_kg()
	_refresh_contents()
	Events.cooler_changed.emit(self)
	return true


func take_fish(i: int) -> Dictionary:
	if i < 0 or i >= fish.size():
		return {}
	var f: Dictionary = fish[i]
	fish.remove_at(i)
	mass = total_kg()
	_refresh_contents()
	Events.cooler_changed.emit(self)
	return f


## Despeja gelo (kg) que cabe; devolve quanto entrou.
func add_ice(kg: float) -> float:
	var put := minf(kg, ICE_MAX - ice)
	if put <= 0.0:
		return 0.0
	ice += put
	temp = minf(temp, 4.0)
	mass = total_kg()
	_refresh_contents()
	Events.cooler_changed.emit(self)
	return put


## Esvazia a água do degelo pelo bujão (alivia o peso).
func drain() -> void:
	melt = 0.0
	mass = total_kg()
	_refresh_contents()
	Events.cooler_changed.emit(self)


func set_lid(open: bool) -> void:
	if open == lid_open:
		return
	lid_open = open
	Sfx.play_3d(&"cooler_lid", global_position + Vector3.UP * 0.4, -6.0 if open else -3.0)
	Events.cooler_changed.emit(self)


## Estado do frescor (texto) de um peixe.
static func fresh_label(f: float) -> String:
	if f > 0.85:
		return "fresquinho"
	if f > 0.65:
		return "bom"
	if f > 0.45:
		return "passando"
	if f > 0.25:
		return "ruim"
	return "estragado"


# ---------------------------------------------------------------- tempo: gelo, temperatura, frescor

func _process(delta: float) -> void:
	# tampa (animação)
	var target := 105.0 if lid_open else 0.0
	_lid_angle = move_toward(_lid_angle, target, 260.0 * delta)
	if _lid:
		_lid.rotation.x = -deg_to_rad(_lid_angle)
	_sim_t -= delta
	if _sim_t > 0.0:
		return
	_sim_t = 1.0
	var wt := WorldTime.instance
	if wt == null:
		return
	var now := wt.day * 24.0 + wt.hour
	if _last_hour < 0.0:
		_last_hour = now
		return
	var dh := clampf(now - _last_hour, 0.0, 48.0)
	_last_hour = now
	if dh > 0.0:
		simulate(dh, ambient())


## Temperatura em volta do cooler e quanto sol bate (0..1).
func ambient() -> Vector2:
	var wt := WorldTime.instance
	var air := wt.temperature_at(global_position) if wt else 26.0
	var sun := 0.0
	if wt and not wt.is_night():
		sun = clampf(1.0 - wt.cloud - wt.rain, 0.0, 1.0) * clampf(sin((wt.hour - 6.0) / 12.0 * PI), 0.0, 1.0)
	return Vector2(air, sun)


## Avança `hours` horas de jogo com o ar a amb.x °C e sol amb.y (0..1).
func simulate(hours: float, amb: Vector2) -> void:
	var air := amb.x + amb.y * 8.0          # sol direto esquenta a caixa
	# condutância (W/°C): caixa térmica boa fechada ~0,9 (6 kg de gelo duram ~1 dia no calor);
	# tampa aberta troca muito mais calor
	var k := 0.9 + (9.0 if lid_open else 0.0)
	var secs := hours * 3600.0
	if ice > 0.0:
		temp = lerpf(temp, 1.0 + melt * 0.02, 1.0 - exp(-hours * 2.0))
		var heat := maxf(air - temp, 0.0) * k * secs
		var melted := minf(ice, heat / MELT_J)
		ice -= melted
		melt += melted
	else:
		# sem gelo: a caixa (água fria e peixe) esquenta até o ar
		var cap := 4200.0 * (melt + fish_kg() * 0.8) + 1500.0
		temp = air + (temp - air) * exp(-k * secs / cap)
	mass = total_kg()
	for f in fish:
		f["fresh"] = clampf(float(f.get("fresh", 1.0)) - spoil_rate(temp) * hours, 0.0, 1.0)
	_refresh_contents()
	Events.cooler_changed.emit(self)


## Quanto do frescor (0..1) um peixe perde por hora a uma temperatura (°C).
static func spoil_rate(t: float) -> float:
	if t <= 3.0:
		return 0.006          # no gelo: uns 5 dias
	if t <= 8.0:
		return lerpf(0.006, 0.04, (t - 3.0) / 5.0)
	return 0.04 + (t - 8.0) * 0.009   # 28 °C: ~0,22 por hora (estraga em ~4 h)


# ---------------------------------------------------------------- interação

func get_interaction_prompt() -> String:
	if carried or in_truck:
		return ""
	return "Pegar o cooler"


func get_interaction_name() -> String:
	return "%s · %d peixe(s) %.1f kg · gelo %.1f kg · %.0f °C" % [cooler_name, fish.size(), fish_kg(), ice, temp]


func get_alt_prompt() -> String:
	if carried or in_truck:
		return ""
	return "Abrir o cooler" if not lid_open else "Ver o cooler"


func interact(actor: Node) -> void:
	if carried or in_truck:
		return
	if actor.has_method("begin_carry"):
		actor.begin_carry(self)


func interact_alt(actor: Node) -> void:
	if carried or in_truck:
		return
	if not lid_open:
		if actor.has_method("play_gesture"):
			actor.play_gesture(&"kneel_inspect", 0.8)
		set_lid(true)
		return
	Events.cooler_requested.emit(self)


## Física desligada (na mão ou na caçamba) ou ligada (no chão).
var _saved_mask := 0


func set_held(on: bool) -> void:
	freeze = on
	collision_layer = 0 if on else (512 | 4)
	# na mão/na caçamba não enxerga ninguém (um corpo congelado com máscara empurra a caminhonete)
	if on and collision_mask != 0:
		_saved_mask = collision_mask
	collision_mask = 0 if on else (_saved_mask if _saved_mask != 0 else 1 | 32 | 512)
	if not on:
		sleeping = false
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO


# ---------------------------------------------------------------- salvar

func save_state() -> Dictionary:
	return {"xf": global_transform, "ice": ice, "melt": melt, "temp": temp, "fish": fish.duplicate(true),
		"in_truck": in_truck, "truck": String(get_tree().current_scene.get_path_to(truck)) if truck else "",
		"t": _last_hour, "lid": lid_open}


func load_state(d: Dictionary) -> void:
	ice = float(d.get("ice", 0.0))
	melt = float(d.get("melt", 0.0))
	temp = float(d.get("temp", 24.0))
	fish = (d.get("fish", []) as Array).duplicate(true)
	_last_hour = float(d.get("t", -1.0))
	lid_open = bool(d.get("lid", false))
	_shown_fish = -1
	_shown_ice = -1.0
	var tp := String(d.get("truck", ""))
	if bool(d.get("in_truck", false)) and tp != "":
		var tr := get_tree().current_scene.get_node_or_null(NodePath(tp)) as Truck
		if tr:
			var pl0 := get_tree().get_first_node_in_group("player") as Node
			if pl0 and pl0.get("carrying") == self:
				pl0.call("_end_carry")
			truck = tr
			in_truck = true
			set_held(true)
			tr.call_deferred("load_cargo", "cooler", self)
			_refresh_contents()
			return
	in_truck = false
	truck = null
	carried = false
	# estava na caçamba ou na mão: volta para o mundo
	var pl := get_tree().get_first_node_in_group("player") as Node
	if pl and get_parent() != pl.get_parent():
		var held_by: Variant = pl.get("carrying")
		if held_by == self:
			pl.call("_end_carry")
		if get_parent() is Truck:
			(get_parent() as Truck).unload_cargo("cooler")
		reparent(pl.get_parent(), false)
	set_held(false)
	global_transform = d.get("xf", global_transform)
	reset_physics_interpolation()
	mass = total_kg()
	_refresh_contents()
