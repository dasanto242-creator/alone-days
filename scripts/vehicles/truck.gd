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
var _shift_timer := 0.0
var _last_hit := 0.0
var _reverse_hold := 0.0
var _heads: Array[SpotLight3D] = []
var _tails: Array[OmniLight3D] = []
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
	_engine = _make_audio(&"engine_loop", -6.0)
	_skid = _make_audio(&"tire_skid", -60.0)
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
	driver = d
	if d == null:
		throttle = 0.0
		steer_input = 0.0
		brake = 0.0
		handbrake = true
	sleeping = false
	driver_changed.emit(d)


func set_tailgate_open(open: bool) -> void:
	if open == tailgate_open:
		return
	tailgate_open = open
	sleeping = false
	get_tree().create_timer(0.3 if open else 0.45).timeout.connect(func() -> void:
		Sfx.play_3d(&"car_door", global_transform * Vector3(0, 0.9, 2.6), -4.0))


func set_hood_open(open: bool) -> void:
	hood_open = open
	sleeping = false
	Sfx.play_3d(&"car_door", global_transform * Vector3(0, 1.2, -2.0), -6.0)


func set_lights(on: bool) -> void:
	lights_on = on
	for s in _heads:
		s.visible = on
	Sfx.play_3d(&"ui_click", global_position + Vector3.UP, -8.0)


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
	for w in _wheels:
		var mount: Vector3 = global_transform * (w.mount as Vector3)
		var down := -global_basis.y
		var ray_len: float = suspension_rest + wheel_radius + 0.1
		var q := PhysicsRayQueryParameters3D.create(mount, mount + down * ray_len, 1 | 32)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		w.contact = not hit.is_empty()
		if not w.contact:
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
		w.length = length
		compress[w.name] = x
		var spring := spring_k * x + damper_c * vel_comp
		spring = maxf(spring, 0.0)
		w.load = spring
		var contact: Vector3 = hit.position
		var normal: Vector3 = hit.normal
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
	if frame_now == int(DOOR_OPEN_F.x) or frame_now == int(DOOR_CLOSE_F.y):
		Sfx.play_3d(&"car_door", _door.global_position + Vector3.UP * 0.6)


static func door_angle(frame: float) -> float:
	var s := func(t: float) -> float:
		t = clampf(t, 0.0, 1.0)
		return t * t * (3.0 - 2.0 * t)
	if frame <= DOOR_OPEN_F.y:
		return DOOR_OPEN_DEG * s.call((frame - DOOR_OPEN_F.x) / (DOOR_OPEN_F.y - DOOR_OPEN_F.x))
	return DOOR_OPEN_DEG * (1.0 - s.call((frame - DOOR_CLOSE_F.x) / (DOOR_CLOSE_F.y - DOOR_CLOSE_F.x)))


func _update_audio(delta: float) -> void:
	if _engine and _engine.stream:
		var running := driver != null
		if running and not _engine.playing:
			_engine.play()
		elif not running and _engine.playing:
			_engine.stop()
		_engine.pitch_scale = clampf(0.5 + rpm / max_rpm * 1.1, 0.45, 1.8)
		_engine.volume_db = lerpf(_engine.volume_db, -9.0 + throttle * 7.0, 1.0 - exp(-6.0 * delta))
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
