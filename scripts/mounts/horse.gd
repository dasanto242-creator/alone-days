class_name Horse
extends CharacterBody3D
## Cavalo de montaria.
##
## Montado: o joystick aponta para onde ele deve ir (relativo à câmera) e a inclinação escolhe
## entre passo e trote; "Correr" acelera para meio-galope e, tocando de novo, galope. Soltar o
## joystick freia (do galope ele derrapa e pode empinar). Cada andamento tem a própria
## velocidade e o raio de curva cresce com ela; o corpo inclina para dentro da curva e acompanha
## a rampa do terreno. A animação roda na velocidade real (patas não "patinam") e o som dos
## cascos segue as batidas de cada andamento (4 no passo, 2 no trote, 3 no meio-galope, 4 no
## galope).
## Sem cavaleiro: pasta e anda devagar; atende ao assobio do jogador correndo até ele.

enum Gait { STAND, WALK, TROT, CANTER, GALLOP }

const SEAT_BONE := "spine2"
const SEAT_POINT := Vector3(0.0, 1.78, -0.33)     # sela no modelo (pose de repouso)
const MOUNT_SPOT := Vector3(-0.9, 0.0, -0.32)     # onde o jogador sobe (lado esquerdo)
const CENTER := Vector3(0.0, 1.35, 0.0)
const G := 9.8
## Velocidade de cada andamento (m/s) e da animação (o passo foi animado para essa velocidade).
const SPEED := [0.0, 1.7, 3.6, 6.5, 12.0]
const ANIM := [&"idle", &"walk", &"trot", &"canter", &"gallop"]
## Batidas dos cascos por ciclo e duração do ciclo da animação (s).
const BEATS := {&"walk": [0.0, 0.25, 0.5, 0.75], &"trot": [0.0, 0.5], &"canter": [0.0, 0.18, 0.36],
	&"gallop": [0.0, 0.1, 0.42, 0.52]}
const CYCLE := {&"walk": 1.1, &"trot": 0.7, &"canter": 0.62, &"gallop": 0.46}
## Curva máxima (graus/s) em cada andamento.
const TURN := [150.0, 110.0, 95.0, 72.0, 48.0]
const LOOPS: Array[StringName] = [&"idle", &"graze", &"walk", &"trot", &"canter", &"gallop"]
const STATES: Array[StringName] = [&"idle", &"graze", &"walk", &"trot", &"canter", &"gallop", &"rear"]

@export var coat_tint := Color(1, 1, 1)
@export var horse_name := "Cavalo"
## Cavalo do jogador (a égua da família): o assobio chama este primeiro, de qualquer distância.
@export var owned := false
## Estrela branca na testa.
@export var star := false
## Amarrado (na cocheira): não sai passeando sozinho.
@export var tethered := false

var rider: Node3D = null
## Vínculo, fome, limpeza, treino e equipamento (v0.7).
var care: HorseCare
var gait := Gait.STAND
var speed := 0.0
## Cavaleiro: direção desejada (mundo, plano) e força do joystick (0..1).
var steer_dir := Vector3.ZERO
var steer_strength := 0.0
var stamina := 100.0
var lean := 0.0

var _boost := 0      # 0 = passo/trote pelo joystick, 1 = meio-galope, 2 = galope
var _anim_state := &""
var _tree: AnimationTree
var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _model: Node3D
var _seat_bone := -1
var _phase := 0.0
var _beat := 0
var _rear_time := -1.0
var _slope := 0.0
var _yaw_rate := 0.0
var _idle_clock := 0.0
var _graze := false
var _wander_dir := Vector3.ZERO
var _wander_time := 0.0
var _called_by: Node3D = null
var _snort_clock := 4.0
var _stuck := 0.0

@onready var _pivot: Node3D = $Pivot


func _ready() -> void:
	add_to_group("horses")
	collision_layer = 32
	collision_mask = 1 | 16 | 32
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.5
	_model = _pivot.get_node("Model") as Node3D
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skeleton = _model.find_child("Skeleton3D", true, false) as Skeleton3D
	_seat_bone = _skeleton.find_bone(SEAT_BONE)
	for a in LOOPS:
		if _anim.has_animation(a):
			_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	_tint()
	care = HorseCare.new()
	care.name = "Care"
	add_child(care)
	add_to_group("saveable")
	if star:
		add_star(_model)
	_build_tree()
	_set_anim(&"idle")
	_idle_clock = randf() * 6.0


## Estrela branca na testa (no osso da cabeça, encostada na pele). Serve para qualquer modelo de
## cavalo (a abertura usa no potro).
static func add_star(model: Node3D) -> void:
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null or sk.find_bone("head") < 0:
		return
	var ba := BoneAttachment3D.new()
	ba.name = "StarAttach"
	ba.bone_name = "head"
	sk.add_child(ba)
	var rest := sk.get_bone_global_rest(sk.find_bone("head"))
	# testa: rosto inclinado (do focinho para as orelhas); normal para frente e para cima
	var up := Vector3(0, 0.864, 0.503)
	var n := Vector3(0, 0.503, -0.864)
	var at := Vector3(0, 2.062, -1.497) + n * 0.012
	var star_xf := Transform3D(Basis(Vector3.RIGHT, up, -n).orthonormalized(), at)
	var mi := MeshInstance3D.new()
	mi.name = "Star"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.075, 0.12, 0.006)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.94, 0.9)
	mat.roughness = 0.9
	bm.material = mat
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ba.add_child(mi)
	mi.transform = rest.affine_inverse() * star_xf


func save_state() -> Dictionary:
	var d := care.save_state() if care else {}
	if owned:
		d["xf"] = global_transform
		d["tack"] = has_tack()
	return d


func load_state(d: Dictionary) -> void:
	if care:
		care.load_state(d)
	if d.has("xf") and rider == null:
		global_transform = d["xf"]
		velocity = Vector3.ZERO
		tethered = false
	if d.has("tack"):
		set_tack(bool(d["tack"]))


## Sela, arreio e manta (some no potro e enquanto Tomé não sela a égua na abertura).
func set_tack(on: bool) -> void:
	for n in ["HorseLeather", "HorseIron", "HorseCloth"]:
		var m := _model.find_child(n, true, false) as Node3D
		if m:
			m.visible = on


func has_tack() -> bool:
	var m := _model.find_child("HorseLeather", true, false) as Node3D
	return m == null or m.visible


## Pelagem: a textura baia é multiplicada pela cor (preto, alazão...).
func _tint() -> void:
	if coat_tint == Color(1, 1, 1):
		return
	var body := _model.find_child("HorseBody", true, false) as MeshInstance3D
	if body == null:
		return
	for i in body.mesh.get_surface_count():
		var m := body.mesh.surface_get_material(i) as StandardMaterial3D
		if m:
			var c := m.duplicate() as StandardMaterial3D
			c.albedo_color = coat_tint
			body.set_surface_override_material(i, c)


func _build_tree() -> void:
	_tree = AnimationTree.new()
	_tree.name = "AnimationTree"
	_model.add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_anim)
	var bt := AnimationNodeBlendTree.new()
	var tr := AnimationNodeTransition.new()
	tr.xfade_time = 0.3
	for s in STATES:
		tr.add_input(String(s))
	bt.add_node("state", tr)
	var i := 0
	for s in STATES:
		var a := AnimationNodeAnimation.new()
		a.animation = s
		bt.add_node(String(s), a)
		bt.connect_node("state", i, String(s))
		i += 1
	var ts := AnimationNodeTimeScale.new()
	bt.add_node("speed", ts)
	bt.connect_node("speed", 0, "state")
	bt.connect_node("output", 0, "speed")
	_tree.tree_root = bt
	_tree.active = true
	_tree.set("parameters/speed/scale", 1.0)


func _set_anim(n: StringName, scale := 1.0) -> void:
	_tree.set("parameters/speed/scale", scale)
	if n == _anim_state:
		return
	# troca de andamento: o novo começa na mesma fase da passada (sem tropeço)
	_anim_state = n
	_tree.set("parameters/state/transition_request", String(n))


func current_anim() -> StringName:
	return _anim_state


# ================================================================ cavaleiro

func is_occupied() -> bool:
	return rider != null


func set_rider(r: Node3D) -> void:
	if r != null:
		tethered = false
	rider = r
	if r:
		speed = 0.0       # para para o cavaleiro subir
		_wander_time = 0.0
	_boost = 0
	steer_strength = 0.0
	_called_by = null
	_graze = false


func mount_position() -> Vector3:
	return global_transform * MOUNT_SPOT


func seat_transform() -> Transform3D:
	var pose := _skeleton.get_bone_global_pose(_seat_bone)
	var rest := _skeleton.get_bone_global_rest(_seat_bone)
	var t := _skeleton.global_transform * pose * rest.affine_inverse() * Transform3D(Basis(), SEAT_POINT)
	return Transform3D(t.basis.orthonormalized(), t.origin)


func speed_kmh() -> float:
	return speed * 3.6


func is_flying() -> bool:
	return false


var pitch_deg := 0.0


func camera_center() -> Vector3:
	return get_global_transform_interpolated() * Vector3(0, 2.3, 0.1)


func camera_distance() -> float:
	return 4.6 + clampf(speed * 0.12, 0.0, 1.6)


func is_standing() -> bool:
	return speed < 0.4 and _rear_time < 0.0


## Andamento para o cavaleiro (0 passo .. 3 galope) e fase da passada (0..1).
func rider_gait() -> float:
	var g := 0.0
	if speed <= SPEED[1]:
		g = 0.0
	elif speed <= SPEED[2]:
		g = (speed - SPEED[1]) / (SPEED[2] - SPEED[1])
	elif speed <= SPEED[3]:
		g = 1.0 + (speed - SPEED[2]) / (SPEED[3] - SPEED[2])
	else:
		g = 2.0 + clampf((speed - SPEED[3]) / (SPEED[4] - SPEED[3]), 0.0, 1.0)
	return g


func stride_phase() -> float:
	return _phase


## "Correr" montado: acelera um andamento (meio-galope, depois galope).
func spur() -> void:
	if stamina < 12.0:
		Sfx.play_3d(&"horse_snort", global_position + Vector3.UP * 1.6)
		return
	if _boost < 2:
		_boost += 1
		if _boost == 2:
			Sfx.play_3d(&"horse_snort", global_position + Vector3.UP * 1.6, 2.0)


func slow_down() -> void:
	_boost = 0


## Empina (parado ou devagar): relincha e levanta as patas da frente.
func rear() -> bool:
	if _rear_time >= 0.0 or speed > 4.0:
		return false
	_rear_time = 0.0
	_set_anim(&"rear")
	Sfx.play_3d(&"horse_neigh", global_position + Vector3.UP * 2.0, 3.0)
	return true


func is_rearing() -> bool:
	return _rear_time >= 0.0


## Assobio do jogador: corre até ele.
func call_to(p: Node3D) -> void:
	if rider:
		return
	_called_by = p
	_graze = false
	Sfx.play_3d(&"horse_neigh", global_position + Vector3.UP * 2.0, 0.0)


# ================================================================ física

func _physics_process(delta: float) -> void:
	Prof.begin(&"horse")
	_physics_process_impl(delta)
	Prof.end(&"horse")


func _physics_process_impl(delta: float) -> void:
	# solto e longe da câmera: congela (sem animação, sem raios no chão)
	if rider == null and _called_by == null:
		var cam := get_viewport().get_camera_3d()
		var far := cam != null and cam.global_position.distance_squared_to(global_position) > 60.0 * 60.0
		_tree.active = not far
		if far:
			return
	elif not _tree.active:
		_tree.active = true
	if _rear_time >= 0.0:
		_rear_time += delta
		speed = move_toward(speed, 0.0, 10.0 * delta)
		_apply_motion(delta, 0.0)
		if _rear_time > _anim.get_animation(&"rear").length - 0.25:
			_rear_time = -1.0
			_anim_state = &""
		return
	var want_speed := 0.0
	var want_dir := Vector3.ZERO
	if rider:
		want_dir = steer_dir
		if steer_strength < 0.08:
			_boost = 0
			want_speed = 0.0
		elif _boost == 2:
			want_speed = SPEED[Gait.GALLOP] * care.speed_mult()
		elif _boost == 1:
			want_speed = SPEED[Gait.CANTER] * care.speed_mult()
		else:
			want_speed = SPEED[Gait.WALK] if steer_strength < 0.62 else SPEED[Gait.TROT]
		# muito virado para trás: diminui para fazer a volta
		if want_dir != Vector3.ZERO:
			var fwd := -global_basis.z
			var c := fwd.dot(want_dir)
			if c < -0.2:
				want_speed = minf(want_speed, SPEED[Gait.TROT])
	else:
		var ai := _riderless(delta)
		want_dir = ai[0]
		want_speed = ai[1]
	# fôlego: galope cansa; sem fôlego volta ao meio-galope e depois ao trote
	if speed > SPEED[Gait.CANTER] + 1.0:
		stamina = maxf(stamina - 7.0 * care.drain_mult() * delta, 0.0)
	elif speed > SPEED[Gait.TROT] + 0.5:
		stamina = maxf(stamina - 1.5 * care.drain_mult() * delta, 0.0)
	else:
		stamina = minf(stamina + (10.0 if speed < 2.0 else 5.0) * care.regen_mult() * delta, care.stamina_max())
	if stamina <= 0.0 and _boost > 0:
		_boost -= 1
		stamina = 6.0
		Sfx.play_3d(&"horse_snort", global_position + Vector3.UP * 1.6, 3.0)
	# acelera aos poucos, freia mais forte (do galope derrapa)
	var accel := 3.2 if want_speed > speed else (7.5 if speed > SPEED[Gait.CANTER] else 5.0)
	if speed > 9.0 and want_speed < 0.1 and rider:
		Sfx.play_3d(&"hoof", global_position, 0.0, 0.2)  # derrapada: cascos arrastando
	speed = move_toward(speed, want_speed, accel * delta)
	# curva: limitada pelo andamento, vira mais devagar quanto mais rápido
	var turn_rate := 0.0
	if want_dir != Vector3.ZERO:
		var fwd2 := -global_basis.z
		var ang := fwd2.signed_angle_to(want_dir, Vector3.UP)
		var max_turn := deg_to_rad(_turn_limit())
		turn_rate = clampf(ang * 4.0, -max_turn, max_turn)
		rotation.y += turn_rate * delta
		# virando parado: dá uns passinhos (anima o passo)
		if absf(ang) > 0.3 and speed < 0.6 and (rider == null or steer_strength > 0.08):
			speed = maxf(speed, 0.6)
	_yaw_rate = lerpf(_yaw_rate, turn_rate, 1.0 - exp(-6.0 * delta))
	_apply_motion(delta, turn_rate)


func _turn_limit() -> float:
	var k := rider_gait() / 3.0
	return lerpf(TURN[1], TURN[4], clampf(k, 0.0, 1.0)) if speed > 0.5 else TURN[0]


func _apply_motion(delta: float, _turn: float) -> void:
	var dir := -global_basis.z
	# não entra no mar/lago fundo
	if speed > 0.1:
		var ahead := global_position + Vector3(dir.x, 0, dir.z).normalized() * 2.2
		if StillWater.depth_at(ahead.x, ahead.z) > 1.5 and StillWater.depth_at(ahead.x, ahead.z) > \
				StillWater.depth_at(global_position.x, global_position.z):
			speed = 0.0
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if not is_on_floor():
		velocity.y -= G * delta
	else:
		velocity.y = -0.5
	var before := global_position
	move_and_slide()
	# bateu de frente em algo: para
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	if speed > 2.0 and moved < speed * delta * 0.3:
		_stuck += delta
		if _stuck > 0.25:
			speed *= 0.3
			_boost = 0
	else:
		_stuck = 0.0
	_update_anim(delta)
	_update_body(delta)


func _update_anim(delta: float) -> void:
	if _rear_time >= 0.0:
		return
	if speed < 0.35:
		if _graze and rider == null:
			_set_anim(&"graze")
		else:
			_set_anim(&"idle")
		_snort_clock -= delta
		if _snort_clock <= 0.0:
			_snort_clock = randf_range(6.0, 14.0)
			Sfx.play_3d(&"horse_snort", global_position + Vector3.UP * 1.6, -6.0)
		return
	# escolhe o andamento cujo intervalo contém a velocidade (com folga para não ficar trocando)
	var g := Gait.WALK
	if speed > 9.0:
		g = Gait.GALLOP
	elif speed > 5.0:
		g = Gait.CANTER
	elif speed > 2.6:
		g = Gait.TROT
	gait = g
	var a: StringName = ANIM[g]
	var scale := clampf(speed / SPEED[g], 0.55, 1.5)
	_set_anim(a, scale)
	# cascos
	var cycle: float = CYCLE[a]
	var beats: Array = BEATS[a]
	var prev := _phase
	_phase = fmod(_phase + delta * scale / cycle, 1.0)
	for b in beats:
		var bf: float = b
		var crossed := (prev <= bf and _phase > bf) if _phase >= prev else (bf >= prev or bf < _phase)
		if crossed:
			var vol := -8.0 if g == Gait.WALK else (-4.0 if g == Gait.TROT else 0.0)
			Sfx.play_3d(&"hoof", global_position, vol, 0.1)


## Corpo acompanha a rampa do chão e inclina para dentro da curva.
var _body_tick := 0


func _update_body(delta: float) -> void:
	_body_tick += 1
	if speed < 0.3 and _body_tick % 6 != 0:
		return   # parado: a rampa quase não muda
	var space := get_world_3d().direct_space_state
	var fwd := -global_basis.z
	var front := _ground_at(space, global_position + fwd * 1.0)
	var back := _ground_at(space, global_position - fwd * 1.0)
	var want_slope := 0.0
	if front > -999.0 and back > -999.0:
		want_slope = atan2(front - back, 2.0)
	_slope = lerpf(_slope, clampf(want_slope, -0.45, 0.45), 1.0 - exp(-6.0 * delta))
	lean = lerpf(lean, clampf(-_yaw_rate * speed * 0.045, -0.3, 0.3), 1.0 - exp(-5.0 * delta))
	pitch_deg = rad_to_deg(_slope)
	var b := Basis(Vector3.RIGHT, _slope) * Basis(Vector3.FORWARD, -lean)
	_pivot.transform = Transform3D(b, CENTER)
	_model.position = -CENTER


func _ground_at(space: PhysicsDirectSpaceState3D, p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 2.5, 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	return (hit.position as Vector3).y if hit else -1000.0


# ================================================================ sem cavaleiro

## Comportamento solto: pasta, olha em volta, anda alguns passos. Chamado: corre até o jogador.
func _riderless(delta: float) -> Array:
	# assustado (pouco vínculo): sai correndo do perigo
	if care and care.flee_t > 0.0 and not tethered:
		_graze = false
		return [_avoid(care.flee_dir), SPEED[Gait.CANTER]]
	# alerta: para de pastar e fica olhando
	if care and care.alert > 0.0:
		_graze = false
		return [Vector3.ZERO, 0.0]
	# muito vínculo: não se afasta do dono
	var own := care.wants_owner() if care and not tethered else null
	if own and _called_by == null:
		var to2 := own.global_position - global_position
		to2.y = 0.0
		return [_avoid(to2.normalized()), SPEED[Gait.WALK] if to2.length() < 18.0 else SPEED[Gait.TROT]]
	if _called_by and is_instance_valid(_called_by):
		var to := _called_by.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d < 3.0:
			_called_by = null
			return [Vector3.ZERO, 0.0]
		var sp := SPEED[Gait.CANTER] if d > 25.0 else (SPEED[Gait.TROT] if d > 9.0 else SPEED[Gait.WALK])
		if care and care.tier() >= 2 and d > 25.0:
			sp = SPEED[Gait.GALLOP] * 0.8   # companheiro: vem a galope
		return [_avoid(to / d), sp]
	_idle_clock -= delta
	if _idle_clock <= 0.0:
		var r := randf()
		if r < 0.45:
			_graze = true
			_wander_time = 0.0
			_idle_clock = randf_range(6.0, 14.0)
		elif r < 0.75:
			_graze = false
			_wander_time = randf_range(2.0, 4.5)
			_wander_dir = Vector3.FORWARD.rotated(Vector3.UP, rotation.y + randf_range(-1.6, 1.6))
			_idle_clock = _wander_time + randf_range(2.0, 4.0)
		else:
			_graze = false
			_wander_time = 0.0
			_idle_clock = randf_range(3.0, 7.0)
	if _wander_time > 0.0 and not tethered:
		_wander_time -= delta
		_graze = false
		return [_avoid(_wander_dir), SPEED[Gait.WALK]]
	return [Vector3.ZERO, 0.0]


## Desvia de obstáculos: se há algo à frente, vira para o lado livre.
func _avoid(dir: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 1.0
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 3.0, 1 | 32)
	q.exclude = [get_rid()]
	if space.intersect_ray(q).is_empty():
		return dir
	for a in [0.7, -0.7, 1.4, -1.4]:
		var d2 := dir.rotated(Vector3.UP, a)
		var q2 := PhysicsRayQueryParameters3D.create(from, from + d2 * 3.0, 1 | 32)
		q2.exclude = [get_rid()]
		if space.intersect_ray(q2).is_empty():
			return d2
	return -dir
