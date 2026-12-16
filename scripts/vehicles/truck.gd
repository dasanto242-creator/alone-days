class_name Truck
extends RigidBody3D
## Caminhonete do pescador (picape cabine simples, 4x4) com física própria ("raycast vehicle"):
## cada roda é um raio para baixo com mola e amortecedor; o pneu gera força lateral (aderência) e
## longitudinal (motor/freio) limitadas pelo atrito, que depende do CHÃO embaixo de cada roda
## (terra, grama, pedra, areia, lama, neve, água): na lama e na areia ela patina e afunda, no rio a
## água freia e espirra, em estrada ruim a suspensão trabalha e a cabine sacode.
##
## Direção suave (não vira instantâneo), menos ângulo em alta velocidade, volta ao centro sozinho.
## Motor com curva de torque, câmbio automático de 5 marchas e ré (segurar o freio parado engata a
## ré). Freio de mão trava as rodas de trás. Faróis, lanternas e luz de freio.
##
## Caçamba: tampa que abre e fecha, inventário de equipamento (varas, caixas: aparecem lá) e um lugar
## para o cooler (o cooler é um objeto de verdade preso na caçamba enquanto viaja).

signal driver_changed(driver: Node)

const MODEL_SCENE := "res://assets/models/vehicles/truck.glb"
## Quadros (30 fps) da animação de entrar (iguais a tools/character/car_layout.py).
const ENTER_FRAMES := 60
const DOOR_OPEN_F := Vector2(3, 12)
const DOOR_CLOSE_F := Vector2(44, 52)
const DOOR_OPEN_DEG := 66.0
const TAILGATE_OPEN_DEG := 92.0
const HOOD_OPEN_DEG := 60.0

@export_group("Chassi")
@export var vehicle_mass := 1850.0
@export var wheel_radius := 0.39
@export var suspension_rest := 0.32      ## comprimento livre da mola (m)
@export var spring_k := 52000.0          ## N/m por roda
@export var damper_c := 5200.0           ## N·s/m por roda
@export var anti_roll := 11000.0
@export_group("Pneus")
@export var grip := 1.0                  ## atrito pneu-chão na terra seca
@export var lateral_stiffness := 0.8
@export var handbrake_rear_grip := 0.45
@export_group("Motor e câmbio")
@export var peak_torque := 320.0         ## N·m (diesel)
@export var gear_ratios := PackedFloat32Array([4.3, 2.5, 1.55, 1.12, 0.85])
@export var reverse_ratio := 4.0
@export var final_drive := 3.9
@export var max_rpm := 4200.0
@export var idle_rpm := 780.0
@export var brake_force := 11500.0       ## N (total)
@export var handbrake_force := 8000.0
@export_group("Direção")
@export var max_steer_deg := 32.0
@export var steer_speed := 2.2
@export var steer_return := 3.0
@export var steering_wheel_turns := 2.8

## Caçamba: equipamento guardado (kg). Itens de pesca aparecem nela (varas no suporte, caixas).
@export var bed_capacity := 150.0
var bed: Inventory
var tailgate_open := false
var hood_open := false
var lights_on := false

var driver: Node = null
var throttle := 0.0
var brake := 0.0
var steer_input := 0.0
var handbrake := false
var gear := 1
var rpm := 780.0
var kmh := 0.0
var pitch_deg := 0.0       ## para a câmera (como numa montaria)
## Chão sob as rodas (Locomotion.Surface) e quanto de água tem em volta (m)
var surface := Locomotion.Surface.DIRT
var water_depth := 0.0
## Carga presa na caçamba: nome do lugar -> nó (o cooler)
var cargo := {}

var _steer := 0.0
var _wheels: Array[Dictionary] = []
var _model: Node3D
var _door: Node3D
var _door_base: Basis
var _tailgate: Node3D
var _tailgate_base: Basis
var _tg_angle := 0.0
var _hood: Node3D
var _hood_base: Basis
var _hood_angle := 0.0
var _steering_wheel: Node3D
var _sw_base: Basis
var _door_anim := -1.0
var _door_reverse := false
var _engine: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
## Motor em camadas (marcha lenta / médio / alto, misturadas pela rotação), turbo, rodagem por
## tipo de chão, vento e água. Os laços tocam juntos; o volume de cada um decide o que se ouve.
var _eng_layers: Array[AudioStreamPlayer3D] = []
const ENG_RPM := [780.0, 1700.0, 3000.0]
var _turbo: AudioStreamPlayer3D
var _road: Dictionary = {}           # "gravel"/"road"/"mud"/"sand"/"water" -> player
var _wind: AudioStreamPlayer3D
var _engine_on := false
var _door_frame_sfx := -1
var _starting := 0.0                 # s até o motor "pegar" depois da partida
var _last_gear := 1
var _boost := 0.0
var _thump_t := 0.0
var _rough_now := 0.0
var _shift_timer := 0.0
var _last_hit := 0.0
var _reverse_hold := 0.0
var _heads: Array[SpotLight3D] = []
var _tails: Array[OmniLight3D] = []
var _revs: Array[OmniLight3D] = []
var _fogs: Array[SpotLight3D] = []
var _smoke: CPUParticles3D
var _smoke_kick := 0.0
var _tail_mats: Array[StandardMaterial3D] = []
var _fx_t := 0.0
var _surf_t := 0.0
var _shake := 0.0
var _rods_shown: Array[Node3D] = []


func _ready() -> void:
	add_to_group("vehicles")
	add_to_group("saveable")
	if not has_meta("save_key"):
		set_meta("save_key", String(name))
	mass = vehicle_mass
	collision_layer = 32         # veículos
	collision_mask = 1 | 2 | 16 | 32 | 512
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.62, 0.2)
	angular_damp = 0.6
	linear_damp = 0.02
	contact_monitor = true
	max_contacts_reported = 4
	can_sleep = true
	body_entered.connect(_on_body_entered)
	handbrake = true
	_model = get_node_or_null("Model")
	if _model == null:
		_model = (load(MODEL_SCENE) as PackedScene).instantiate()
		_model.name = "Model"
		add_child(_model)
	_door = _model.find_child("Door_FL", true, false) as Node3D
	_door_base = _door.basis if _door else Basis()
	_tailgate = _model.find_child("Tailgate", true, false) as Node3D
	_tailgate_base = _tailgate.basis if _tailgate else Basis()
	_hood = _model.find_child("Hood", true, false) as Node3D
	_hood_base = _hood.basis if _hood else Basis()
	bed = Inventory.new()
	bed.base_capacity = bed_capacity
	bed.changed.connect(_show_bed_gear)
	_steering_wheel = _model.find_child("SteeringWheel", true, false) as Node3D
	_sw_base = _steering_wheel.basis if _steering_wheel else Basis()
	for n in ["FL", "FR", "RL", "RR"]:
		var node := _model.find_child("Wheel_" + n, true, false) as Node3D
		if node == null:
			continue
		var p := node.position
		_wheels.append({
			"name": n, "node": node, "base": node.basis, "front": n[0] == "F", "left": n[1] == "L",
			"mount": Vector3(p.x, p.y + suspension_rest - _static_sag(), p.z), "length": suspension_rest,
			"spin": 0.0, "contact": false, "load": 0.0, "slip": 0.0, "surface": Locomotion.Surface.DIRT,
		})
	_engine = _make_audio(&"engine_loop", -80.0)
	_skid = _make_audio(&"tire_skid", -60.0)
	if Sfx.stream(&"truck_idle_loop") != null:
		for nm in [&"truck_idle_loop", &"truck_mid_loop", &"truck_high_loop"]:
			_eng_layers.append(_make_audio(nm, -80.0))
		_turbo = _make_audio(&"truck_turbo_loop", -80.0)
		_turbo.position = Vector3(0.3, 0.9, 1.6)
		for k in ["gravel", "road", "mud", "sand", "water"]:
			var rp := _make_audio(StringName("truck_%s_loop" % k), -80.0)
			rp.position = Vector3(0, 0.3, 0)
			rp.unit_size = 5.0
			_road[k] = rp
		_wind = _make_audio(&"truck_wind_loop", -80.0)
		_wind.position = Vector3(0, 1.5, 0.8)
	_make_lights()


func _static_sag() -> float:
	return vehicle_mass * 9.8 * 0.25 / spring_k


func _make_audio(sound: StringName, vol: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var stream: AudioStream = Sfx.stream(sound) if Sfx.has_method("stream") else null
	if stream is AudioStreamWAV:
		stream = (stream as AudioStreamWAV).duplicate()
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(stream as AudioStreamWAV).loop_end = int(stream.get_length() * (stream as AudioStreamWAV).mix_rate)
	p.stream = stream
	p.volume_db = vol
	p.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	p.unit_size = 7.0
	p.max_distance = 70.0
	p.position = Vector3(0, 0.9, -1.8)
	add_child(p)
	return p


func _make_lights() -> void:
	for nm in ["HeadL", "HeadR"]:
		var m := _model.find_child(nm, true, false) as Node3D
		var s := SpotLight3D.new()
		s.name = "Light" + nm
		s.light_color = Color(1.0, 0.95, 0.82)
		s.light_energy = 3.2
		s.spot_range = 38.0
		s.spot_angle = 32.0
		s.spot_attenuation = 0.8
		s.shadow_enabled = false
		s.visible = false
		add_child(s)
		s.position = (m.position if m else Vector3(0, 0.96, -2.66)) + Vector3(0, 0, -0.05)
		s.rotation_degrees = Vector3(-6, 0, 0)
		_heads.append(s)
	for nm in ["TailL", "TailR"]:
		var m2 := _model.find_child(nm, true, false) as Node3D
		var o := OmniLight3D.new()
		o.name = "Light" + nm
		o.light_color = Color(1.0, 0.1, 0.06)
		o.light_energy = 0.0
		o.omni_range = 3.5
		add_child(o)
		o.position = (m2.position if m2 else Vector3(0, 1.08, 2.66)) + Vector3(0, 0, 0.12)
		_tails.append(o)
	# luz de ré (branca) e faróis de milha (amarelados, baixos, abertos)
	for nm in ["RevL", "RevR"]:
		var m3 := _model.find_child(nm, true, false) as Node3D
		if m3 == null:
			continue
		var r := OmniLight3D.new()
		r.light_color = Color(0.95, 0.95, 1.0)
		r.light_energy = 0.0
		r.omni_range = 4.5
		add_child(r)
		r.position = m3.position + Vector3(0, 0, 0.1)
		_revs.append(r)
	for nm in ["FogL", "FogR"]:
		var m4 := _model.find_child(nm, true, false) as Node3D
		if m4 == null:
			continue
		var f := SpotLight3D.new()
		f.light_color = Color(1.0, 0.88, 0.62)
		f.light_energy = 1.6
		f.spot_range = 16.0
		f.spot_angle = 52.0
		f.shadow_enabled = false
		f.visible = false
		add_child(f)
		f.position = m4.position
		f.rotation_degrees = Vector3(-14, 0, 0)
		_fogs.append(f)
	_make_exhaust()
	_paint_finish()
	_make_needles()
	_make_tracks()
	_apply_dirt_quality(GameSettings.quality)
	Events.quality_changed.connect(_apply_dirt_quality)


## Fumaça do escapamento: fiapo cinza parado, mais forte acelerando, baforada escura na partida.
func _make_exhaust() -> void:
	var ex := _model.find_child("Exhaust", true, false) as Node3D
	if ex == null:
		return
	_smoke = CPUParticles3D.new()
	_smoke.name = "Exhaust"
	_smoke.amount = 26
	_smoke.lifetime = 1.6
	_smoke.local_coords = false
	_smoke.emitting = false
	_smoke.direction = Vector3(0, 0.4, 1.0)
	_smoke.spread = 18.0
	_smoke.initial_velocity_min = 0.6
	_smoke.initial_velocity_max = 1.3
	_smoke.gravity = Vector3(0, 0.35, 0)
	_smoke.damping_min = 0.8
	_smoke.damping_max = 1.4
	_smoke.scale_amount_min = 0.12
	_smoke.scale_amount_max = 0.22
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 2.6))
	_smoke.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(0.32, 0.32, 0.33, 0.32))
	fade.set_color(1, Color(0.6, 0.6, 0.62, 0.0))
	_smoke.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = _soft_dot()
	quad.material = mat
	_smoke.mesh = quad
	add_child(_smoke)
	_smoke.position = ex.position


static var _dot_tex: Texture2D


static func _soft_dot() -> Texture2D:
	if _dot_tex:
		return _dot_tex
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0) ** 1.6))
	_dot_tex = ImageTexture.create_from_image(img)
	return _dot_tex


## Pintura com verniz (reflexo do céu e do sol na lataria, mais "carro de verdade").
func _paint_finish() -> void:
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i) as StandardMaterial3D
			if mat == null:
				continue
			var nm := mat.resource_name.to_lower()
			if nm.begins_with("paint"):
				var c := mat.duplicate() as StandardMaterial3D
				c.clearcoat_enabled = true
				c.clearcoat = 0.75
				c.clearcoat_roughness = 0.12
				c.roughness = 0.38
				_dirty_mats.append(c)
				m.set_surface_override_material(i, c)
			elif nm.begins_with("chrome") or nm.begins_with("rim"):
				var c2 := mat.duplicate() as StandardMaterial3D
				c2.metallic_specular = 0.8
				_dirty_mats.append(c2)
				m.set_surface_override_material(i, c2)
			elif nm.begins_with("tire") or nm.begins_with("trim"):
				var c3 := mat.duplicate() as StandardMaterial3D
				_dirty_mats.append(c3)
				m.set_surface_override_material(i, c3)


## Sujeira da carroceria (um material compartilhado por todas as peças pintadas). No Baixo fica
## desligada (é uma segunda passada de desenho em cada peça).
var _dirt: ShaderMaterial
var _dirty_mats: Array[StandardMaterial3D] = []


func _apply_dirt_quality(level: int) -> void:
	for m in _dirty_mats:
		m.next_pass = _dirt_mat() if level >= GameSettings.Quality.MEDIUM else null
var mud_level := 0.0      # 0..1, sobe em lama/areia molhada, cai na água e com chuva forte
var dust_level := 0.0     # 0..1, poeira em estrada de terra seca
var _tracks: TireTracks
var _ground_y := 0.0


func _dirt_mat() -> ShaderMaterial:
	if _dirt == null:
		_dirt = ShaderMaterial.new()
		_dirt.shader = preload("res://shaders/vehicle_dirt.gdshader")
		_dirt.render_priority = 1
	return _dirt


func _update_dirt(delta: float) -> void:
	var wt := WorldTime.instance
	var rain := wt.rain if wt else 0.0
	var spd := clampf(kmh / 40.0, 0.0, 1.0)
	var mud_in := 0.0
	var dust_in := 0.0
	var wash := 0.0
	for w in _wheels:
		if not w.contact:
			continue
		match int(w.surface):
			Locomotion.Surface.MUD:
				mud_in += 0.25
			Locomotion.Surface.SAND:
				mud_in += 0.05 * rain
				dust_in += 0.12 * (1.0 - rain)
			Locomotion.Surface.DIRT, Locomotion.Surface.GRASS:
				mud_in += 0.06 * rain
				dust_in += 0.08 * (1.0 - rain)
			Locomotion.Surface.WATER:
				wash += 0.25
	mud_level = clampf(mud_level + (mud_in * (0.3 + spd) * 0.03 - wash * spd * 0.05 - rain * 0.0015) * delta * 4.0, 0.0, 1.0)
	dust_level = clampf(dust_level + (dust_in * spd * 0.02 - (rain * 0.02 + wash * 0.08)) * delta * 4.0, 0.0, 1.0)
	if _dirt == null:
		return
	_dirt.set_shader_parameter("ground_y", _ground_y)
	_dirt.set_shader_parameter("mud", mud_level)
	_dirt.set_shader_parameter("dust", dust_level)
	_dirt.set_shader_parameter("wet", clampf(rain + wash * 2.0, 0.0, 1.0))


func _make_tracks() -> void:
	_tracks = TireTracks.new()
	_tracks.name = "TireTracks"
	add_child(_tracks)
	_tracks.setup(_wheels.size())


func track_points() -> int:
	return _tracks.point_count() if _tracks else 0


# ---------------------------------------------------------------- pontos

func seat_transform() -> Transform3D:
	var seat := _model.find_child("Seat", true, false) as Node3D
	return seat.global_transform if seat else global_transform


func exit_position() -> Vector3:
	var e := _model.find_child("Exit_L", true, false) as Node3D
	return e.global_position if e else global_position + global_basis.x * -1.6


## Onde o jogador fica atrás da caçamba (pôr/tirar o cooler), olhando para a caminhonete.
func rear_stand() -> Transform3D:
	var e := _model.find_child("RearStand", true, false) as Node3D
	var p := e.global_position if e else global_transform * Vector3(0, 0, 3.0)
	return Transform3D(Basis(Vector3.UP, global_rotation.y + PI), p)


## Lugar do cooler na caçamba (global): sobre o assoalho, encostado na lateral.
func cooler_slot() -> Transform3D:
	var e := _model.find_child("CoolerSlot", true, false) as Node3D
	var local := e.transform if e else Transform3D(Basis(), Vector3(0.34, 0.86, 2.02))
	return global_transform * Transform3D(Basis(Vector3.UP, PI * 0.5), local.origin)


func is_occupied() -> bool:
	return driver != null


## Para a câmera (mesma interface das montarias).
func is_flying() -> bool:
	return false


func speed_kmh() -> float:
	return kmh


func camera_center() -> Vector3:
	return get_global_transform_interpolated() * Vector3(0, 1.75, 0.3)


func camera_distance() -> float:
	return 7.4


func play_door(exiting: bool) -> void:
	_door_anim = 0.0
	_door_reverse = exiting


func set_driver(d: Node) -> void:
	var had := driver != null
	driver = d
	# partida ao sentar / desliga ao sair (com o barulho de cada um)
	if d != null and not had and not _engine_on:
		_engine_on = true
		_starting = 1.0
		_sfx_at(&"truck_start", Vector3(0, 0.9, 1.6), -2.0)
	elif d == null and had and _engine_on:
		_engine_on = false
		_sfx_at(&"truck_stop", Vector3(0, 0.9, 1.6), -4.0)
	if d == null:
		throttle = 0.0
		steer_input = 0.0
		brake = 0.0
		handbrake = true
		set_horn(false)
	_unpark()
	sleeping = false
	driver_changed.emit(d)


func set_tailgate_open(open: bool) -> void:
	if open == tailgate_open:
		return
	tailgate_open = open
	sleeping = false
	get_tree().create_timer(0.1 if open else 0.3).timeout.connect(func() -> void:
		_sfx_at(&"truck_tailgate", Vector3(0, 0.9, -2.55), -3.0, 1.0 if open else 1.12))


func set_hood_open(open: bool) -> void:
	hood_open = open
	sleeping = false
	if open:
		_sfx_at(&"truck_door_open", Vector3(0, 1.1, 1.9), -6.0, 0.8)
	get_tree().create_timer(0.05 if open else 0.55).timeout.connect(func() -> void:
		_sfx_at(&"truck_hood", Vector3(0, 1.1, 2.0), -4.0 if not open else -12.0))


func set_lights(on: bool) -> void:
	lights_on = on
	for s in _heads:
		s.visible = on
	Sfx.play_3d(&"ui_click", global_position + Vector3.UP, -8.0)


## Olhos do motorista (para a câmera de dentro): cabeça do personagem, um palmo à frente,
## virado para a frente da caminhonete.
func cockpit_eye() -> Transform3D:
	# altura dos olhos de quem está sentado no banco (assento + tronco); a cabeça do personagem
	# só é usada quando está numa pose sentada plausível (acompanha o balanço do corpo)
	var local := Vector3(-0.42, 1.47, 0.08)
	if driver and driver.has_method("animator"):
		var h := global_transform.affine_inverse() * (driver.animator() as SurvivorAnimator).head_position()
		if h.y > 1.25 and h.y < 1.66 and absf(h.x + 0.42) < 0.25:
			local = h + Vector3.UP * 0.02
	return Transform3D(global_basis, global_transform * (local + Vector3.FORWARD * 0.16))


# ---------------------------------------------------------------- painel (ponteiros)

var _needles: Array[Node3D] = []      # [velocímetro, conta-giros]
var _cabin_k := 0.0                   # 0 = câmera de fora, 1 = dentro (som abafado)
const CUT_OUT := 16000.0              # corte "aberto" (de fora): som cheio


## Ponteiros vermelhos acesos sobre os dois relógios do painel (posição do modelo).
func _make_needles() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.25, 0.1)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.25, 0.08)
	mat.emission_energy_multiplier = 1.6
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# relógios: Blender (x, 0.555, piso + 0.62), inclinados 10° para cima, de frente para o motorista
	for x in [-0.51, -0.33]:
		var pivot := Node3D.new()
		pivot.name = "Needle"
		add_child(pivot)
		pivot.position = Vector3(x, 0.74 + 0.62, -0.555 + 0.012)
		pivot.rotation = Vector3(deg_to_rad(-10.0), 0, 0)
		var n := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.006, 0.055, 0.003)
		n.mesh = b
		n.material_override = mat
		n.position = Vector3(0, 0.024, 0.004)
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visibility_range_end = 12.0
		var hub := Node3D.new()
		pivot.add_child(hub)
		hub.add_child(n)
		_needles.append(hub)


func _update_dash(delta: float) -> void:
	if _needles.size() < 2:
		return
	# velocímetro 0–160 km/h e conta-giros 0–4500 rpm, de -120° a +120°
	var on := _engine_on and driver != null
	var sp := clampf(kmh / 160.0, 0.0, 1.0)
	var rv := clampf((rpm if on else 0.0) / 4500.0, 0.0, 1.0)
	var a0 := deg_to_rad(120.0 - 240.0 * sp)
	var a1 := deg_to_rad(120.0 - 240.0 * rv)
	_needles[0].rotation.z = lerp_angle(_needles[0].rotation.z, a0, 1.0 - exp(-10.0 * delta))
	_needles[1].rotation.z = lerp_angle(_needles[1].rotation.z, a1, 1.0 - exp(-12.0 * delta))
	# som de dentro da cabine: motor e pneus abafados (vidro fechado), vento quase some
	var inside := driver != null and CameraRig.cockpit_active
	_cabin_k = move_toward(_cabin_k, 1.0 if inside else 0.0, delta * 3.0)
	# (o corte do filtro fica SEMPRE abaixo de 18 kHz: acima da metade da taxa de amostragem o
	# filtro do Godot fica instável, solta valores inválidos e o jogo inteiro ficava MUDO dirigindo)
	var cut := lerpf(CUT_OUT, 1400.0, _cabin_k)
	for p in _eng_layers:
		p.attenuation_filter_cutoff_hz = minf(cut * 1.6, CUT_OUT)
	for k in _road:
		(_road[k] as AudioStreamPlayer3D).attenuation_filter_cutoff_hz = minf(cut, CUT_OUT)
	if _wind:
		_wind.attenuation_filter_cutoff_hz = minf(cut * 0.7, CUT_OUT)
	if _turbo:
		_turbo.attenuation_filter_cutoff_hz = minf(cut * 2.0, CUT_OUT)


## Buzina de dois tons: toca enquanto segura (assusta bicho e chama atenção do povo).
var _horn: AudioStreamPlayer3D


func set_horn(on: bool) -> void:
	if _horn == null:
		if not on:
			return
		_horn = _make_audio(&"horn", -2.0)
		_horn.position = Vector3(0, 0.8, -2.5)
		_horn.max_distance = 120.0
	if on and not _horn.playing:
		_horn.play()
		Events.noise_emitted.emit(global_position, 40.0, self)
	elif not on and _horn.playing:
		_horn.stop()


func toggle_lights() -> void:
	set_lights(not lights_on)


# ---------------------------------------------------------------- caçamba

## Prende algo (o cooler) num lugar da caçamba: vira filho da caminhonete, parado, sem física.
func load_cargo(slot: String, obj: Node3D) -> void:
	cargo[slot] = obj
	var xf := cooler_slot()
	obj.reparent(self, true)
	obj.global_transform = xf
	if obj is RigidBody3D:
		(obj as RigidBody3D).freeze = true
	sleeping = false


func unload_cargo(slot: String) -> Node3D:
	var obj: Node3D = cargo.get(slot)
	cargo.erase(slot)
	return obj


func has_cargo(slot: String) -> bool:
	return cargo.has(slot) and is_instance_valid(cargo[slot])


## Varas guardadas aparecem no suporte da caçamba (até 3).
func _show_bed_gear() -> void:
	for r in _rods_shown:
		if is_instance_valid(r):
			r.queue_free()
	_rods_shown.clear()
	var rack := _model.find_child("RodRack", true, false) as Node3D
	var base := rack.position if rack else Vector3(-0.7, 1.26, 1.9)
	var k := 0
	for s in bed.stacks:
		if FishingGear.kind_of(s.item_id) != "rod" or k >= 3:
			continue
		var rod := Props.make("fishing_rod")
		if rod == null:
			continue
		add_child(rod)
		rod.position = base + Vector3(0.0, 0.02 + k * 0.03, -0.55 * k)
		rod.rotation = Vector3(0.0, 0.0, PI * 0.5)
		_rods_shown.append(rod)
		k += 1


# ---------------------------------------------------------------- física

static func surface_at(pos: Vector3, rain: float) -> int:
	var depth := Waters.depth_at(pos.x, pos.z)
	if depth > 0.12:
		return Locomotion.Surface.WATER
	var bio := Biomes.sample(pos.x, pos.z)
	if pos.y > 112.0 or Biomes.snowland(pos) > 0.45:
		return Locomotion.Surface.SNOW
	if bio.r > 0.45:
		return Locomotion.Surface.SAND
	if bio.g > 0.45 or (rain > 0.5 and bio.a < 0.3):
		return Locomotion.Surface.MUD
	return Locomotion.Surface.GRASS if bio.a > 0.3 else Locomotion.Surface.DIRT


## Atrito e resistência ao rolamento de cada chão: [atrito, resistência (N por m/s por roda), afunda (m)]
const SURF := {
	Locomotion.Surface.GRASS: [0.85, 30.0, 0.0],
	Locomotion.Surface.DIRT: [1.0, 22.0, 0.0],
	Locomotion.Surface.HARD: [1.05, 18.0, 0.0],
	Locomotion.Surface.SAND: [0.68, 150.0, 0.06],
	Locomotion.Surface.MUD: [0.55, 210.0, 0.09],
	Locomotion.Surface.SNOW: [0.5, 70.0, 0.04],
	Locomotion.Surface.WATER: [0.7, 260.0, 0.0],
	Locomotion.Surface.WOOD: [0.95, 20.0, 0.0],
}


func _physics_process(delta: float) -> void:
	_update_door(delta)
	_update_parts(delta)
	var fwd := -global_basis.z
	var v_fwd := linear_velocity.dot(fwd)
	kmh = absf(v_fwd) * 3.6
	pitch_deg = rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0)))
	_update_controls(delta, v_fwd)
	if _parked_logic(delta):
		return
	if sleeping and driver == null:
		return
	var wt := WorldTime.instance
	var rain := wt.rain if wt else 0.0
	_surf_t -= delta
	var resample := _surf_t <= 0.0
	if resample:
		_surf_t = 0.25
		water_depth = Waters.depth_at(global_position.x, global_position.z)
	var max_angle := deg_to_rad(max_steer_deg) * lerpf(1.0, 0.35, clampf(kmh / 110.0, 0.0, 1.0))
	var steer_angle := _steer * max_angle
	var space := get_world_3d().direct_space_state
	var drive_force := _engine_force(v_fwd, delta)
	# afogou: água acima do capô o motor não puxa
	if water_depth > 1.05:
		drive_force *= 0.15
	var compress := {}
	var rough := 0.0
	_rough_now = 0.0
	for w in _wheels:
		var mount: Vector3 = global_transform * (w.mount as Vector3)
		var down := -global_basis.y
		var ray_len: float = suspension_rest + wheel_radius + 0.1
		var q := PhysicsRayQueryParameters3D.create(mount, mount + down * ray_len, 1 | 32)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		w.contact = not hit.is_empty()
		if not w.contact:
			if _tracks:
				_tracks.lift(_wheels.find(w))
			w.length = lerpf(w.length, suspension_rest, 1.0 - exp(-10.0 * delta))
			w.load = 0.0
			compress[w.name] = 0.0
			continue
		if resample:
			w.surface = surface_at(hit.position, rain)
		var sf: Array = SURF.get(int(w.surface), SURF[Locomotion.Surface.DIRT])
		var sink: float = sf[2] * clampf(kmh / 25.0 + 0.3, 0.0, 1.0)
		var length: float = clampf(mount.distance_to(hit.position) - wheel_radius + sink, 0.0, suspension_rest)
		var x: float = suspension_rest - length
		var vel_comp: float = clampf(((w.length as float) - length) / delta, -1.8, 1.8)
		rough += absf(vel_comp)
		_rough_now = maxf(_rough_now, absf(vel_comp))
		w.length = length
		compress[w.name] = x
		var spring := spring_k * x + damper_c * vel_comp
		spring = maxf(spring, 0.0)
		w.load = spring
		var contact: Vector3 = hit.position
		var normal: Vector3 = hit.normal
		_ground_y = lerpf(_ground_y, contact.y, 0.25)
		if _tracks and int(w.surface) != Locomotion.Surface.WATER:
			var ws: float = (linear_velocity + angular_velocity.cross(contact - global_position)).length()
			_tracks.touch(_wheels.find(w), contact, normal, global_basis.x, int(w.surface), rain, ws)
		apply_force(normal * spring, contact - global_position)
		var basis_w := global_basis
		if w.front:
			basis_w = basis_w * Basis(Vector3.UP, -steer_angle)
		var t_fwd := (-basis_w.z).slide(normal).normalized()
		var t_side := basis_w.x.slide(normal).normalized()
		var v := linear_velocity + angular_velocity.cross(contact - global_position)
		var v_long := v.dot(t_fwd)
		var v_lat := v.dot(t_side)
		var mu: float = grip * float(sf[0]) * (0.85 if rain > 0.5 else 1.0)
		if handbrake and not w.front:
			mu *= handbrake_rear_grip
		var max_f := mu * spring
		var wheel_mass := mass * 0.25
		var f_lat := -v_lat * wheel_mass / delta * lateral_stiffness
		# resistência ao rolamento do chão (areia e lama seguram)
		var f_long := -v_long * float(sf[1])
		# 4x4: 40% na frente, 60% atrás
		f_long += drive_force * (0.2 if w.front else 0.3)
		var pedal_brake := throttle if gear == -1 else brake
		var b := pedal_brake * brake_force * 0.25 * (1.2 if w.front else 0.8)
		if handbrake and not w.front:
			b += handbrake_force * 0.5
		# freio-motor: sem pedal a caminhonete vai perdendo velocidade e, quase parada, fica parada
		if driver != null and throttle < 0.05 and brake < 0.05:
			b += (2600.0 if absf(v_long) > 0.6 else 9000.0) * 0.25
		if b > 0.0:
			var stop := wheel_mass * absf(v_long) / delta
			f_long -= signf(v_long) * minf(b, stop)
		var total := Vector2(f_long, f_lat)
		if total.length() > max_f:
			total = total.normalized() * max_f
			w.slip = 1.0
		else:
			w.slip = 0.0
		var app := contact + global_basis.y * (center_of_mass.y - 0.05) * 0.75
		apply_force(t_fwd * total.x + t_side * total.y, app - global_position)
		var spin_v := v_long
		if w.slip > 0.5 and absf(drive_force) > 10.0:
			spin_v = signf(drive_force) * maxf(absf(v_long), 4.0)   # patinando: a roda gira mais que anda
		w.spin = fmod((w.spin as float) + spin_v / wheel_radius * delta, TAU)
	for pair in [["FL", "FR"], ["RL", "RR"]]:
		var diff: float = compress.get(pair[0], 0.0) - compress.get(pair[1], 0.0)
		var f := diff * anti_roll
		for i in 2:
			var w := _find_wheel(pair[i])
			if w.is_empty() or not w.contact:
				continue
			var sgn := 1.0 if i == 0 else -1.0
			apply_force(global_basis.y * f * sgn, global_transform * (w.mount as Vector3) - global_position)
	# arrasto do ar e da água (atravessar o rio freia e empurra com a correnteza)
	apply_central_force(-linear_velocity * linear_velocity.length() * 0.55)
	if water_depth > 0.15:
		var wd := clampf(water_depth, 0.0, 1.2)
		apply_central_force(-linear_velocity * mass * 0.9 * wd)
		apply_central_force(Waters.current_at(global_position) * mass * 0.35 * wd)
	_shake = lerpf(_shake, clampf(rough * 0.06 * clampf(kmh / 30.0, 0.2, 1.0), 0.0, 1.0), 1.0 - exp(-6.0 * delta))
	_update_visuals(delta, steer_angle)
	_update_fx(delta)
	_update_audio(delta)
	_update_dash(delta)
	_update_dirt(delta)


## Estacionada: sem motorista, parada e com as rodas no chão, a caminhonete fica TRAVADA no lugar
## (freio de mão + engatada). Antes o modelo de atrito só freava a velocidade e não segurava o peso:
## num morro ela ia escorregando devagar até cair no rio. Travada ela também não gasta física
## (4 raios por passo) — ajuda o desempenho. Destrava quando alguém entra.
var parked := false
var _park_t := 0.0
var _park_xf := Transform3D()


func _parked_logic(delta: float) -> bool:
	if driver != null:
		if parked:
			_unpark()
		return false
	if parked:
		# alguém a moveu (carregar o jogo, guincho, teleporte): destrava, assenta e trava de novo
		if not global_transform.origin.is_equal_approx(_park_xf.origin) and global_position.distance_to(_park_xf.origin) > 0.05 \
				or not global_basis.is_equal_approx(_park_xf.basis):
			_unpark()
			return false
		kmh = 0.0
		return true
	var on_ground := 0
	for w in _wheels:
		if w.contact:
			on_ground += 1
	var still := linear_velocity.length() < 0.6 and angular_velocity.length() < 0.4
	_park_t = _park_t + delta if (still and on_ground >= 3 and water_depth < 0.9) else 0.0
	if _park_t > 0.5:
		parked = true
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		freeze = true
		_park_xf = global_transform
		kmh = 0.0
		return true
	return false


func _unpark() -> void:
	_park_t = 0.0
	if parked:
		parked = false
		freeze = false
		sleeping = false


func _find_wheel(n: String) -> Dictionary:
	for w in _wheels:
		if w.name == n:
			return w
	return {}


func _update_controls(delta: float, v_fwd: float) -> void:
	var target := steer_input
	var rate := steer_speed if absf(target) > absf(_steer) or signf(target) != signf(_steer) else steer_return
	rate *= lerpf(1.0, 1.6, clampf(kmh / 80.0, 0.0, 1.0)) if is_zero_approx(target) else 1.0
	_steer = move_toward(_steer, target, rate * delta)
	if driver == null:
		return
	if gear >= 1 and brake > 0.3 and throttle < 0.05 and absf(v_fwd) < 0.4:
		_reverse_hold += delta
	else:
		_reverse_hold = 0.0
	if gear >= 1 and _reverse_hold > 0.45:
		gear = -1
	elif gear == -1 and throttle > 0.3 and v_fwd > -0.5:
		gear = 1


func _engine_force(v_fwd: float, delta: float) -> float:
	_shift_timer = maxf(_shift_timer - delta, 0.0)
	var wheel_rpm := absf(v_fwd) / wheel_radius * 60.0 / TAU
	var ratio := reverse_ratio if gear == -1 else gear_ratios[clampi(gear, 1, gear_ratios.size()) - 1]
	var engine_rpm := wheel_rpm * ratio * final_drive
	var accel := brake if gear == -1 else throttle
	if driver == null:
		accel = 0.0
	if gear >= 1 and _shift_timer <= 0.0:
		if engine_rpm > max_rpm * 0.88 and gear < gear_ratios.size():
			gear += 1
			_shift_timer = 0.55
		elif engine_rpm < 1300.0 and gear > 1:
			gear -= 1
			_shift_timer = 0.55
	var slipping := false
	for w in _wheels:
		if w.slip > 0.5:
			slipping = true
	var target_rpm := maxf(engine_rpm, idle_rpm + accel * 1500.0 * (1.0 if kmh < 8.0 or slipping else 0.0))
	rpm = lerpf(rpm, clampf(target_rpm, idle_rpm, max_rpm), 1.0 - exp(-7.0 * delta))
	if _shift_timer > 0.3 or accel <= 0.01:
		return 0.0
	var t := clampf(rpm / max_rpm, 0.0, 1.0)
	var torque := peak_torque * (0.7 + 0.3 * sin(t * PI * 0.9)) * (0.0 if rpm >= max_rpm * 0.99 else 1.0)
	var force := torque * ratio * final_drive * 0.86 / wheel_radius * accel
	if gear == -1:
		force = -force * (0.0 if kmh > 20.0 else 1.0)
	return force


func _update_visuals(delta: float, steer_angle: float) -> void:
	for w in _wheels:
		var node: Node3D = w.node
		var m: Vector3 = w.mount
		node.position = Vector3(m.x, m.y - (w.length as float), m.z)
		var b := Basis(Vector3.RIGHT, -(w.spin as float))
		if w.front:
			b = Basis(Vector3.UP, -steer_angle) * b
		node.basis = b * (w.base as Basis)
	if _steering_wheel:
		_steering_wheel.basis = _sw_base * Basis(Vector3.UP, -_steer * steering_wheel_turns)
	# luz de freio e lanternas (acesas com o farol)
	var braking := (brake > 0.1 and gear >= 1) or handbrake and driver != null
	var target := (2.2 if braking else 0.0) + (0.6 if lights_on else 0.0)
	for t in _tails:
		t.light_energy = lerpf(t.light_energy, target, 1.0 - exp(-14.0 * delta))
	var rev := 1.3 if gear == -1 and driver != null else 0.0
	for r in _revs:
		r.light_energy = lerpf(r.light_energy, rev, 1.0 - exp(-14.0 * delta))
	for f in _fogs:
		f.visible = lights_on
	if _smoke:
		var on := _engine_on and driver != null
		_smoke_kick = maxf(_smoke_kick - delta, 0.0)
		if _starting > 0.0 and _starting < 0.4:
			_smoke_kick = 0.8
		_smoke.emitting = on
		var load := throttle if gear != -1 else brake
		_smoke.speed_scale = clampf(0.6 + load * 0.9 + _smoke_kick, 0.5, 1.8)
		var k := clampf(load * 0.6 + _smoke_kick, 0.0, 1.0)
		(_smoke.color_ramp as Gradient).set_color(0, Color(0.32 - k * 0.2, 0.32 - k * 0.2, 0.33 - k * 0.2, 0.25 + k * 0.3))
	# tremor da cabine em estrada ruim (câmera e vibração)
	if driver != null and _shake > 0.25:
		var cam := get_tree().get_first_node_in_group("camera_rig")
		if cam and cam.has_method("add_shake") and randf() < _shake * 0.25:
			cam.call("add_shake", _shake * 0.08)


func _update_parts(delta: float) -> void:
	if _tailgate:
		var target := TAILGATE_OPEN_DEG if tailgate_open else 0.0
		_tg_angle = move_toward(_tg_angle, target, (160.0 if tailgate_open else 120.0) * delta)
		_tailgate.basis = _tailgate_base * Basis(Vector3.RIGHT, deg_to_rad(_tg_angle))
	if _hood:
		var ht := HOOD_OPEN_DEG if hood_open else 0.0
		_hood_angle = move_toward(_hood_angle, ht, 90.0 * delta)
		_hood.basis = _hood_base * Basis(Vector3.RIGHT, deg_to_rad(_hood_angle))


## Barro, areia e água espirrando das rodas, poeira na terra seca.
func _update_fx(delta: float) -> void:
	_fx_t -= delta
	if _fx_t > 0.0 or kmh < 4.0:
		return
	_fx_t = clampf(0.35 - kmh * 0.004, 0.08, 0.35)
	for w in _wheels:
		if not w.contact or w.front:
			continue
		var at: Vector3 = global_transform * Vector3((w.mount as Vector3).x, 0.15, (w.mount as Vector3).z + 0.4)
		var surf: int = w.surface
		var spd := kmh / 3.6 + (4.0 if w.slip > 0.5 else 0.0)
		if surf == Locomotion.Surface.WATER:
			var river := get_tree().get_first_node_in_group("river")
			if river and randf() < 0.6:
				river.splash(at, "run", -global_basis.z * spd, clampf(spd / 6.0, 0.6, 1.6))
		else:
			StepFX.step(self, at, surf, spd, 0.0, global_basis.z)


func steer_amount() -> float:
	return _steer


func _update_door(delta: float) -> void:
	if _door == null or _door_anim < 0.0:
		return
	_door_anim += delta
	var f := _door_anim * 30.0
	if _door_reverse:
		f = ENTER_FRAMES - f
	var a := door_angle(f)
	_door.basis = _door_base * Basis(Vector3.UP, -deg_to_rad(a))
	if _door_anim * 30.0 >= ENTER_FRAMES:
		_door_anim = -1.0
		_door.basis = _door_base
	var frame_now := int(_door_anim * 30.0)
	if frame_now != _door_frame_sfx:
		_door_frame_sfx = frame_now
		var opening := frame_now == int(DOOR_OPEN_F.x) if not _door_reverse else frame_now == ENTER_FRAMES - int(DOOR_OPEN_F.y)
		var closing := frame_now == int(DOOR_CLOSE_F.y) if not _door_reverse else frame_now == ENTER_FRAMES - int(DOOR_CLOSE_F.x)
		if opening:
			Sfx.play_3d(&"truck_door_open" if Sfx.stream(&"truck_door_open") else &"car_door", _door.global_position + Vector3.UP * 0.6, -4.0)
		elif closing:
			Sfx.play_3d(&"truck_door_close" if Sfx.stream(&"truck_door_close") else &"car_door", _door.global_position + Vector3.UP * 0.6, 0.0)


static func door_angle(frame: float) -> float:
	var s := func(t: float) -> float:
		t = clampf(t, 0.0, 1.0)
		return t * t * (3.0 - 2.0 * t)
	if frame <= DOOR_OPEN_F.y:
		return DOOR_OPEN_DEG * s.call((frame - DOOR_OPEN_F.x) / (DOOR_OPEN_F.y - DOOR_OPEN_F.x))
	return DOOR_OPEN_DEG * (1.0 - s.call((frame - DOOR_CLOSE_F.x) / (DOOR_CLOSE_F.y - DOOR_CLOSE_F.x)))


func _sfx_at(sound: StringName, local: Vector3, vol := 0.0, pitch := 1.0) -> void:
	if Sfx.stream(sound) == null:
		sound = &"car_door"
	Sfx.play_3d_pitch(sound, global_transform * local, vol, pitch)


func _set_loop(p: AudioStreamPlayer3D, db: float, pitch: float, delta: float, rate := 8.0) -> void:
	if p == null or p.stream == null:
		return
	p.volume_db = lerpf(p.volume_db, db, 1.0 - exp(-rate * delta))
	p.pitch_scale = clampf(pitch, 0.3, 2.5)
	var audible := p.volume_db > -55.0
	if audible and not p.playing:
		p.play(randf() * 0.5)
	elif not audible and p.playing:
		p.stop()


func _update_audio(delta: float) -> void:
	var running := _engine_on and driver != null
	_starting = maxf(_starting - delta, 0.0)
	if _eng_layers.is_empty():
		_update_audio_old(delta, running)
	else:
		# motor: cada camada soa perto da rotação em que foi gravada; o tom acompanha o giro
		var load := clampf(throttle if gear != -1 else brake, 0.0, 1.0)
		for i in _eng_layers.size():
			var r0: float = ENG_RPM[i]
			var lo: float = ENG_RPM[i - 1] if i > 0 else 0.0
			var hi: float = ENG_RPM[i + 1] if i < ENG_RPM.size() - 1 else 99999.0
			var w := 0.0
			if rpm <= r0:
				w = 1.0 if i == 0 else clampf((rpm - lo) / (r0 - lo), 0.0, 1.0)
			else:
				w = 1.0 if i == ENG_RPM.size() - 1 else clampf((hi - rpm) / (hi - r0), 0.0, 1.0)
			var db := -80.0
			if running and _starting <= 0.25 and w > 0.01:
				db = linear_to_db(w) + lerpf(-8.0, -2.0, load) - (2.0 if i == 0 else 0.0)
			_set_loop(_eng_layers[i], db, rpm / r0, delta, 14.0)
		# turbo: assobio com carga e giro; ao tirar o pé, o alívio ("tsss")
		var want_boost := clampf((rpm - 1500.0) / 2000.0, 0.0, 1.0) * load if running else 0.0
		if _boost > 0.55 and want_boost < 0.15 and running:
			_sfx_at(&"truck_turbo_blow", Vector3(0.3, 1.0, 1.6), -12.0, randf_range(0.95, 1.08))
		_boost = lerpf(_boost, want_boost, 1.0 - exp(-(3.0 if want_boost > _boost else 6.0) * delta))
		_set_loop(_turbo, -80.0 if _boost < 0.05 else lerpf(-30.0, -15.0, _boost), 0.7 + _boost * 0.6, delta)
		# câmbio
		if gear != _last_gear:
			if running and gear > 0 and _last_gear > 0:
				_sfx_at(&"truck_gear", Vector3(0, 0.6, 0.4), -10.0, randf_range(0.95, 1.05))
			_last_gear = gear
		# rodagem: o chão debaixo das rodas (e a água) muda o barulho dos pneus
		var spd := linear_velocity.length()
		var mix := {"gravel": 0.0, "road": 0.0, "mud": 0.0, "sand": 0.0, "water": 0.0}
		var touching := 0
		for w in _wheels:
			if not w.contact:
				continue
			touching += 1
			match int(w.surface):
				Locomotion.Surface.HARD, Locomotion.Surface.WOOD:
					mix.road += 0.25
				Locomotion.Surface.MUD:
					mix.mud += 0.25
				Locomotion.Surface.SAND, Locomotion.Surface.SNOW:
					mix.sand += 0.25
				Locomotion.Surface.WATER:
					mix.water += 0.25
				_:
					mix.gravel += 0.25
		var in_water := false
		var lv := Waters.level_at(global_position)
		if not is_nan(lv) and lv > global_position.y + 0.15:
			in_water = true
			mix.water = 1.0
		var sk := clampf(spd / 14.0, 0.0, 1.0)
		for k in _road:
			var amt: float = mix[k]
			var db2 := -80.0 if amt <= 0.01 or spd < 0.4 else linear_to_db(amt * sk) + (-6.0 if k != "water" else 0.0) + _rough_now * 3.0
			_set_loop(_road[k], db2, 0.75 + sk * 0.5, delta, 10.0)
		# vento cresce com a velocidade
		_set_loop(_wind, -80.0 if spd < 8.0 else lerpf(-34.0, -10.0, clampf((spd - 8.0) / 25.0, 0.0, 1.0)), 0.8 + spd * 0.012, delta, 4.0)
		# pancadas da suspensão em buraco/pedra
		_thump_t -= delta
		if _rough_now > 1.4 and _thump_t <= 0.0 and spd > 2.0 and touching > 0:
			_thump_t = 0.35
			_sfx_at(&"truck_thump", Vector3(0, 0.4, 0), clampf(-16.0 + _rough_now * 3.0, -14.0, -2.0), randf_range(0.85, 1.1))
	if _skid and _skid.stream:
		var slipping := 0.0
		for w in _wheels:
			if w.contact and w.slip > 0.5 and linear_velocity.length() > 3.0 and int(w.surface) in [Locomotion.Surface.HARD,
					Locomotion.Surface.DIRT, Locomotion.Surface.GRASS]:
				slipping += 0.25
		var target_db := -60.0 if slipping <= 0.0 else lerpf(-16.0, -4.0, slipping)
		_skid.volume_db = lerpf(_skid.volume_db, target_db, 1.0 - exp(-10.0 * delta))
		if slipping > 0.0 and not _skid.playing:
			_skid.play()
		elif _skid.volume_db < -50.0 and _skid.playing:
			_skid.stop()
	_last_hit = maxf(_last_hit - delta, 0.0)


func _update_audio_old(delta: float, running: bool) -> void:
	if _engine and _engine.stream:
		if running and not _engine.playing:
			_engine.play()
		elif not running and _engine.playing:
			_engine.stop()
		_engine.pitch_scale = clampf(0.5 + rpm / max_rpm * 1.1, 0.45, 1.8)
		_engine.volume_db = lerpf(_engine.volume_db, -9.0 + throttle * 7.0, 1.0 - exp(-6.0 * delta))


## Batidas: barulho, tranco e vibração (e quem estiver perto se assusta).
func _on_body_entered(_body: Node) -> void:
	var speed := linear_velocity.length()
	if speed > 3.0 and _last_hit <= 0.0:
		_last_hit = 0.4
		Sfx.play_3d(&"car_crash", global_position, clampf(-14.0 + speed, -12.0, 4.0))
		Events.noise_emitted.emit(global_position, 25.0, self)
		if driver != null:
			GameSettings.vibrate(int(clampf(speed * 25.0, 60.0, 300.0)), 1.0)


# ---------------------------------------------------------------- salvar

func save_state() -> Dictionary:
	return {"xf": global_transform, "tailgate": tailgate_open, "hood": hood_open, "lights": lights_on, "bed": bed.to_dict()}


func load_state(d: Dictionary) -> void:
	global_transform = d.get("xf", global_transform)
	reset_physics_interpolation()
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	tailgate_open = bool(d.get("tailgate", false))
	_tg_angle = TAILGATE_OPEN_DEG if tailgate_open else 0.0
	hood_open = bool(d.get("hood", false))
	set_lights(bool(d.get("lights", false)))
	bed.load_dict(d.get("bed", {}))
	bed.changed.emit()
