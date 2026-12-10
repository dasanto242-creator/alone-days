class_name PlayerController
extends CharacterBody3D
## Movimentação do sobrevivente em terceira pessoa + ações de inventário.
## Lê apenas ações do InputMap (teclado ou controles touch) e a direção da câmera.

@export_group("Velocidades (m/s)")
@export var walk_speed := 1.5
@export var jog_speed := 3.6
@export var sprint_speed := 5.8
@export var crouch_speed := 1.0
## Inclinação do joystick a partir da qual o personagem corre em vez de andar.
@export_range(0.1, 1.0) var jog_threshold := 0.6

@export_group("Resposta")
@export var acceleration := 10.0
@export var deceleration := 12.0
@export_range(0.0, 1.0) var air_control := 0.3
@export var turn_speed := 10.0
@export var jump_velocity := 4.6
## Altura máxima de degrau que o personagem sobe sozinho (calçadas, soleiras, escadas).
@export var step_height := 0.3
## Segundos parado até o sprint desligar sozinho.
@export var sprint_cancel_delay := 0.6

@export_group("Altura")
@export var stand_height := 1.8
@export var crouch_height := 1.2
@export var stand_camera_height := 1.55
@export var crouch_camera_height := 1.05

@export_group("Referências")
@export var camera_rig_path: NodePath

var is_crouching := false
var is_sprinting := false
## Altura atual do ponto que a câmera segue (suaviza ao agachar).
var camera_height := 1.55
var inventory := Inventory.new()
## Com pistola em mãos o corpo acompanha a câmera (mira); senão vira para onde anda.
var face_camera := false

var _camera_rig: CameraRig
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _focused_interactable: Node = null
var _last_prompt := ""
var _idle_time := 0.0
## Segundos restantes de uma ação de corpo inteiro (beber, comer, pegar): sem andar nem atacar.
var _busy := 0.0
var _noise_timer := 0.0
var _pending_pickup: Node = null
var _pickup_timer := -1.0
## Arma que estava na mão antes de beber/comer/pegar: volta para a mão no fim da ação.
var _rewield_slot := -1

## Raio (m) do barulho dos passos em cada postura: inimigos dentro dele ouvem.
const STEP_NOISE := {"crouch": 1.5, "walk": 4.0, "jog": 9.0, "sprint": 16.0}

@onready var stats: SurvivalStats = $Survival
@onready var _collision: CollisionShape3D = $CollisionShape3D
@onready var _capsule: CapsuleShape3D = _collision.shape
@onready var _visual: Node3D = $Visual
@onready var _animator: SurvivorAnimator = $Visual
@onready var _interaction_area: Area3D = $Visual/InteractionArea
@onready var parkour: Parkour = $Parkour
## v0.7: o que está à frente (paredes, árvores...) e a escada sob os pés.
var obstacles: ObstacleSense
## Chão e velocidade mudando o jeito de andar (ladeira, parada, virada, escorregão, tropeço...)
var locomotion: Locomotion
## Gestos de corpo inteiro que o jogador pode interromper andando (nada de ficar preso neles).
const CANCELLABLE_USES: Array[StringName] = [&"run_stop", &"pivot_turn", &"balance", &"stumble", &"slip_recover",
	&"wall_touch", &"wall_bump", &"examine_object", &"kneel_inspect", &"wipe_face", &"shake_off", &"rub_hands",
	&"catch_breath", &"laugh", &"startle", &"relief", &"trunk_close", &"step_up", &"push_door"]
var _cancel_push := 0.0
var stair: StairZone
var _stair_t := 0.0
var _stair_last := 0

var _approach_from := Vector3.ZERO
const MOUNT_MASK := 32
## Cavalo em que está montado e etapa: "approach", "mount", "ride", "dismount".
var horse: Horse = null
var _horse_stage := ""
var _horse_time := 0.0
const HORSE_MOUNT_TIME := 46.0 / 30.0
## Combate corpo a corpo (espada e escudo): golpes, defesa, esquiva, alvo travado.
var combat: MeleeCombat
## Dragão em que está montado e etapa: "approach", "mount", "ride", "lower", "dismount".
var dragon: Dragon = null
var _dragon_stage := ""
var _dragon_time := 0.0
const MOUNT_TIME := 54.0 / 30.0

## Item consumível na mão (pego do chão com "Pegar"): Consumir ou Guardar.
var held: ItemStack = null
var _pending_hold := false
var _step_distance := 0.0
var _air_time := 0.0
## Pulo parado: o impulso sai depois da preparação (agachar antes de pular).
var _jump_timer := -1.0
var _air_peak_y := 0.0
var _last_step_pos := Vector3.ZERO
var _water_depth := 0.0
var _water_tick := 0.0
var _step_left := false
var _print_left := false
var _deep_warn_ms := -10000
## Altura (m) a partir da qual a queda machuca.
@export var fall_damage_height := 3.2
## Moedas no começo do jogo.
@export var starting_coins := 25


func _ready() -> void:
	obstacles = ObstacleSense.new(self)
	collision_mask |= 256              # objetos soltos (baldes, cestos): esbarra e empurra
	locomotion = Locomotion.new(self)
	add_to_group("player")
	camera_height = stand_camera_height
	if inventory.stacks.is_empty():
		inventory.add_item(&"coin", starting_coins)   # bolsa com umas moedas para a primeira vila
	inventory.changed.connect(func() -> void: _animator.show_equipment(inventory))
	_animator.show_equipment(inventory)
	stats.died.connect(_on_died)
	# levou dano: careta de dor (mais forte quanto maior o golpe)
	stats.damaged.connect(func(amount: float) -> void:
		var f := animator().face if animator() else null
		if f and amount >= 1.0:
			f.express(&"pain", clampf(0.5 + amount / 25.0, 0.5, 1.0), 0.7))
	combat = get_node_or_null("Combat") as MeleeCombat
	collision_mask |= 128   # esbarra em cadeiras e móveis soltos
	body = BodyCondition.new()
	body.name = "BodyCondition"
	add_child(body)
	# bolsinha no cinto, balançando com o movimento (mola)
	var sk := _animator.find_children("*", "Skeleton3D", true, false)
	if not sk.is_empty():
		SpringProp.attach(_animator, sk[0] as Skeleton3D, "pelvis.R", Vector3(0.17, -0.06, -0.03), Props.make("pouch"))
	if not camera_rig_path.is_empty():
		_camera_rig = get_node(camera_rig_path) as CameraRig
		_camera_rig.set_target(self)


## Espada em guarda só quando há perigo: alvo travado, defendendo, golpeando, ferido há pouco ou
## inimigo hostil por perto. Sem isso o personagem anda com a espada solta ao lado do corpo
## (antes ficava o tempo todo na guarda, com os dois braços travados na frente do peito).
const DANGER_RADIUS := 14.0
var _danger_until := -1.0
var _clock_s := 0.0
var _danger_check := 0.0


func _update_combat_ready(delta: float) -> void:
	_clock_s += delta
	if combat and (combat.lock_target != null or combat.blocking or combat.state != MeleeCombat.State.IDLE):
		_danger_until = maxf(_danger_until, _clock_s + 4.0)
	_danger_check -= delta
	if _danger_check <= 0.0:
		_danger_check = 0.3
		for g in ["bandits", "wolves"]:
			for e in get_tree().get_nodes_in_group(g):
				if e is Node3D and not (e.has_method("is_dead") and e.is_dead()) \
						and (e as Node3D).global_position.distance_squared_to(global_position) < DANGER_RADIUS * DANGER_RADIUS:
					_danger_until = maxf(_danger_until, _clock_s + 3.0)
					break
	if _animator:
		_animator.set_combat_ready(_clock_s < _danger_until)


func _physics_process(delta: float) -> void:
	Prof.begin(&"player_controller")
	_physics_process_impl(delta)
	Prof.end(&"player_controller")


func _physics_process_impl(delta: float) -> void:
	# o corpo (raiz) nunca gira: quem vira é o Visual. Se algo girou a raiz (querendo virar o
	# jogador para lá), o Visual assume esse rumo, senão o boneco anda de lado.
	if rotation.y != 0.0 and _visual:
		set_facing_yaw(rotation.y)
	_update_combat_ready(delta)
	if _rest_stage != "":
		_rest_process(delta)
		return
	if _restore_mask_from != Vector3.INF and global_position.distance_to(_restore_mask_from) > 0.6:
		_restore_mask_from = Vector3.INF
		collision_mask |= 128
	if horse != null:
		_horse_process(delta)
		return
	if dragon != null:
		_dragon_process(delta)
		return
	if parkour.is_active():
		global_position = parkour.step(delta)
		velocity = Vector3.ZERO
		_busy = maxf(_busy - delta, 0.0)
		if not parkour.is_active():
			_busy = 0.0
			_air_time = 0.0
			_finish_action()
		_animator.update_pose(0.0, sprint_speed, true, false, delta)
		return
	_update_busy(delta)
	if _jump_timer >= 0.0:
		_jump_timer -= delta
		if _jump_timer < 0.0 and is_on_floor():
			velocity.y = jump_velocity
	var fighting := combat != null and combat.is_locked()
	if _busy <= 0.0 and _jump_timer < 0.0 and not fighting:
		_handle_actions()

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back", 0.05)
	# gestos que não prendem: empurrar o controle interrompe (parada, equilíbrio, olhar, alívio...)
	if _busy > 0.0 and input.length() > 0.6 and _animator.current_use() in CANCELLABLE_USES:
		_cancel_push += delta
		if _cancel_push > 0.15:
			_cancel_push = 0.0
			_busy = 0.0
			_animator.cancel_use()
			_finish_action()
	else:
		_cancel_push = 0.0
	if _busy > 0.0 or stats.is_dead or _jump_timer >= 0.0 or fighting:
		input = Vector2.ZERO
	var strength := minf(input.length(), 1.0)
	var yaw := _camera_rig.get_yaw() if _camera_rig else 0.0
	var direction := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, yaw)
	if direction.length_squared() > 0.0:
		direction = direction.normalized()

	# Sprint desliga se o jogador ficar parado (dá tempo de tocar "Correr" e depois mover)
	_idle_time = _idle_time + delta if strength < 0.05 else 0.0
	if is_sprinting and _idle_time > sprint_cancel_delay:
		_set_sprinting(false)
	if is_sprinting and not stats.can_sprint():
		_set_sprinting(false)
		Events.notify.emit("Sem fôlego")

	if combat and combat.blocking and is_sprinting:
		_set_sprinting(false)
	_water_tick -= delta
	if _water_tick <= 0.0:
		_water_tick = 0.15
		var river := get_tree().get_first_node_in_group("river") as River
		_water_depth = river.depth_at(global_position) if river else 0.0
	var target_velocity := direction * _target_speed(strength) * _direction_factor(direction)
	if _water_depth > 0.25:
		target_velocity *= clampf(1.0 - _water_depth * 0.45, 0.5, 1.0)   # andar dentro do rio é mais pesado
	if fighting:
		# golpe/esquiva: o corpo é levado pelo movimento do golpe (avanço, rolamento, tranco)
		target_velocity = combat.motion_velocity()
	# ao pegar algo um pouco longe, dá um passo curto até o item enquanto abaixa
	if _pending_pickup and is_instance_valid(_pending_pickup) and _pickup_timer > 0.12:
		var to := (_pending_pickup as Node3D).global_position - global_position
		to.y = 0.0
		var gap := to.length() - 0.5
		if gap > 0.05:
			target_velocity = to.normalized() * minf(gap / 0.3, 1.6)
	# água funda (mar aberto, meio do lago): não dá pé, o personagem não entra
	if target_velocity.length_squared() > 0.01:
		var ahead := global_position + target_velocity.normalized() * 1.2
		if StillWater.depth_at(ahead.x, ahead.z) > 1.35 and StillWater.depth_at(ahead.x, ahead.z) > \
				StillWater.depth_at(global_position.x, global_position.z):
			target_velocity = Vector3.ZERO
			if Time.get_ticks_msec() - _deep_warn_ms > 4000:
				_deep_warn_ms = Time.get_ticks_msec()
				Events.notify.emit("Água funda demais")
	# escada: passos no ritmo dos degraus (mais devagar), animação de subir/descer e pés nos degraus
	_stair_t -= delta
	if _stair_t <= 0.0:
		_stair_t = 0.1
		stair = StairZone.at(global_position)
	var stair_dir := 0
	if stair and not fighting and is_on_floor():
		var along := direction.dot(stair.up_dir()) if direction.length_squared() > 0.0 else 0.0
		if absf(along) > 0.25:
			stair_dir = 1 if along > 0.0 else -1
			_stair_last = stair_dir
		elif direction.length_squared() < 0.01:
			stair_dir = _stair_last if _stair_last != 0 else 1
		var cap := 0.38 if strength < 0.55 else (1.0 if is_sprinting else 0.8)
		target_velocity = target_velocity.limit_length(cap)
		_animator.set_stairs(stair, stair_dir, strength < 0.55)
	else:
		_stair_last = 0
		_animator.set_stairs(null, 0, false)
	# obstáculos à frente: desvia, freia ou reage (parede, árvore, coluna, mureta)
	if not fighting and stair == null and _pending_pickup == null and held == null and _water_depth < 0.6:
		target_velocity = obstacles.adjust(direction, target_velocity, delta)
	elif obstacles:
		obstacles.kind = ObstacleSense.Kind.CLEAR
	_animator.squeeze = obstacles.squeeze if obstacles else 0.0
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var rate := acceleration if target_velocity.length_squared() > 0.0 else deceleration
	if locomotion and not fighting and stair == null:
		var lr: Array = locomotion.update(delta, direction, strength, target_velocity, rate, _busy > 0.0)
		target_velocity = lr[0]
		rate = lr[1]
	if fighting:
		rate = 30.0
	if not is_on_floor():
		rate *= air_control
	horizontal = horizontal.lerp(target_velocity, 1.0 - exp(-rate * delta))
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if not is_on_floor():
		velocity.y -= _gravity * delta

	_try_step_up(delta)
	var pre_speed := Vector2(velocity.x, velocity.z).length()
	move_and_slide()
	# esbarrou em objeto solto (balde, cesto, pote): empurra com o peso do corpo
	for i in get_slide_collision_count():
		var sc := get_slide_collision(i)
		var o := sc.get_collider()
		if o is KnockableProp and pre_speed > 0.6:
			(o as KnockableProp).knock(-sc.get_normal(), pre_speed, false, sc.get_position())

	if fighting:
		# golpe mirado: o corpo gira rápido para o alvo nos primeiros instantes
		if combat.face_dir.length_squared() > 0.01:
			var fy := atan2(-combat.face_dir.x, -combat.face_dir.z)
			_visual.rotation.y = lerp_angle(_visual.rotation.y, fy, 1.0 - exp(-22.0 * delta))
	elif _lock_target() and not is_sprinting:
		var to := _lock_target().global_position - global_position
		_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-turn_speed * 1.5 * delta))
	elif _aiming() and _camera_rig:
		_visual.rotation.y = lerp_angle(_visual.rotation.y, _camera_rig.get_yaw(), 1.0 - exp(-turn_speed * 1.5 * delta))
	elif direction.length_squared() > 0.0:
		var target_yaw := atan2(-direction.x, -direction.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))

	var target_cam := crouch_camera_height if is_crouching else stand_camera_height
	camera_height = lerpf(camera_height, target_cam, 1.0 - exp(-8.0 * delta))

	var ground_speed := Vector2(velocity.x, velocity.z).length()
	stats.tick(delta, _exertion(ground_speed))
	_emit_step_noise(delta, ground_speed)
	_footsteps(delta, ground_speed)
	_animator.update_pose(0.0 if fighting else ground_speed, sprint_speed, is_on_floor(), is_crouching, delta,
		_local_move_dir(), _aiming())
	_update_interaction_focus()
	# cabeça acompanha para onde a câmera olha (olhar em volta), mais forte parado
	var cam := get_viewport().get_camera_3d()
	if cam:
		var cf := -cam.global_basis.z
		var face := -_visual.global_basis.z
		_animator.look_at_point(global_position + Vector3.UP * 1.55 + cf * 8.0,
			not fighting and ground_speed < 5.0 and Vector2(cf.x, cf.z).normalized().dot(Vector2(face.x, face.z).normalized()) > 0.1)
	RenderingServer.global_shader_parameter_set(&"player_pos", global_position)


## Fim de uma ação de corpo inteiro: a arma volta para a mão (se não estiver segurando um item).
func _finish_action() -> void:
	if _rewield_slot != -1 and held == null:
		var weapons := get_node_or_null("Weapons") as WeaponHandler
		if weapons and inventory.equipped(_rewield_slot) != null and weapons.wielded_slot == -1:
			weapons.set_wielded(_rewield_slot, false)
		_rewield_slot = -1


# ---------------------------------------------------------------- montaria

func _place_in_seat(seat: Transform3D) -> void:
	global_transform = Transform3D(seat.basis.orthonormalized(), seat.origin)
	_visual.rotation = Vector3.ZERO
	velocity = Vector3.ZERO


func in_vehicle() -> bool:
	return horse != null


## Vai até o lado esquerdo do cavalo, põe o pé esquerdo no estribo e passa a perna por cima.
func mount_horse(h: Horse) -> void:
	if horse != null or dragon != null or h.is_occupied() or _busy > 0.0 or stats.is_dead \
			or parkour.is_active():
		return
	if held != null and not store_held():
		return
	if combat:
		combat.set_lock(null)
	_lower_weapon()
	_rewield_slot = -1
	_set_sprinting(false)
	if is_crouching:
		_set_crouching(false)
	horse = h
	h.set_rider(self)
	_horse_stage = "approach"
	_horse_time = 0.0
	_approach_from = global_position
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	_last_prompt = ""
	Events.interaction_target_changed.emit("", "")
	Events.interaction_alt_changed.emit("")


func riding_horse() -> bool:
	return horse != null


func _horse_process(delta: float) -> void:
	_horse_time += delta
	match _horse_stage:
		"approach":
			var spot := horse.mount_position()
			var t := clampf(_horse_time / 0.4, 0.0, 1.0)
			global_position = _approach_from.lerp(spot, t)
			_visual.rotation.y = lerp_angle(_visual.rotation.y, horse.global_rotation.y, 1.0 - exp(-14.0 * delta))
			_animator.update_pose(1.0 if t < 1.0 else 0.0, sprint_speed, true, false, delta)
			if t >= 1.0:
				_horse_stage = "mount"
				_horse_time = 0.0
				_place_in_seat(horse.seat_transform())
				_animator.play_use(&"horse_mount")
				Sfx.play_3d(&"horse_snort", horse.global_position + Vector3.UP * 1.6, -2.0)
		"mount":
			_place_in_seat(horse.seat_transform())
			if _horse_time >= HORSE_MOUNT_TIME - 0.05:
				_horse_stage = "ride"
				_animator.set_riding_horse(true)
				if _camera_rig:
					_camera_rig.set_mount(horse)
				Events.horse_changed.emit(horse)
				Events.notify.emit("Joystick guia · Galopar acelera (toque de novo: galope) · solte para parar")
		"ride":
			_place_in_seat(horse.seat_transform())
			var mv := Input.get_vector("move_left", "move_right", "move_forward", "move_back", 0.05)
			var yaw := _camera_rig.get_yaw() if _camera_rig else 0.0
			var dir := Vector3(mv.x, 0.0, mv.y).rotated(Vector3.UP, yaw)
			horse.steer_strength = minf(mv.length(), 1.0)
			horse.steer_dir = dir.normalized() if horse.steer_strength > 0.05 else Vector3.ZERO
			if Input.is_action_just_pressed("sprint"):
				horse.spur()
			if Input.is_action_just_pressed("jump"):
				horse.rear()
			# cavaleiro: pose pelo andamento, trote "postado" (sobe a cada passada) e inclina na curva
			var g := horse.rider_gait()
			var trot := clampf(1.0 - absf(g - 1.0) * 1.4, 0.0, 1.0)
			var post := 0.065 * maxf(sin(TAU * horse.stride_phase()), 0.0) * trot
			_animator.set_horse_gait(g, post, horse.lean * 0.5)
			if Input.is_action_just_pressed("interact") and horse.is_standing():
				dismount_horse()
			var prompt := "Desmontar" if horse.is_standing() else ""
			if prompt != _last_prompt:
				_last_prompt = prompt
				Events.interaction_target_changed.emit(prompt, "")
		"dismount":
			_place_in_seat(horse.seat_transform())
			if _horse_time >= HORSE_MOUNT_TIME - 0.05:
				_leave_horse()


## Desmonta (cavalo parado): passa a perna por cima da garupa e desce pelo lado esquerdo.
func dismount_horse() -> bool:
	if horse == null or _horse_stage != "ride" or not horse.is_standing():
		return false
	_horse_stage = "dismount"
	_horse_time = 0.0
	horse.steer_strength = 0.0
	horse.steer_dir = Vector3.ZERO
	_animator.set_riding_horse(false)
	_animator.play_use(&"horse_dismount")
	_last_prompt = ""
	Events.interaction_target_changed.emit("", "")
	if _camera_rig:
		_camera_rig.set_mount(null)
	Events.horse_changed.emit(null)
	return true


func _leave_horse() -> void:
	var h := horse
	var spot := h.mount_position()
	var q := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 2.0, spot + Vector3.DOWN * 3.0, 1)
	q.exclude = [h.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		spot.y = (hit.position as Vector3).y
	horse = null
	_horse_stage = ""
	global_transform = Transform3D(Basis(), spot + Vector3.UP * 0.05)
	_visual.rotation = Vector3(0, h.global_rotation.y, 0)
	reset_physics_interpolation()
	collision_layer = 2
	collision_mask = 1 | 16 | 64 | 256 | MOUNT_MASK
	h.set_rider(null)
	_last_prompt = ""
	Events.interaction_target_changed.emit("", "")


## Assobio: o cavalo mais próximo (livre) vem correndo.
func call_horse() -> void:
	var best: Horse = null
	var best_d := 220.0
	for n in get_tree().get_nodes_in_group("horses"):
		var h := n as Horse
		if h == null or h.is_occupied():
			continue
		var d := h.global_position.distance_to(global_position)
		if h.owned and d < 2500.0:
			# a égua da família ouve o assobio de longe e vem na frente dos outros
			best = h
			best_d = d
			break
		if d < best_d:
			best_d = d
			best = h
	Sfx.play_3d(&"whistle", global_position + Vector3.UP * 1.6, 2.0)
	if best == null:
		Events.notify.emit("Nenhum cavalo ouviu")
		return
	if best_d < 4.0:
		return
	if best.owned and best_d > 200.0:
		# muito longe: ela "chega" de trás do jogador, fora da vista, e vem galopando
		var back := -facing()
		back.y = 0.0
		var spot := global_position + back.normalized() * 70.0
		var q := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 300.0, spot + Vector3.DOWN * 300.0, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			best.global_position = (hit.position as Vector3) + Vector3.UP * 0.2
			best.velocity = Vector3.ZERO
	best.call_to(self)
	Events.notify.emit("%s está vindo" % best.horse_name)

# ---------------------------------------------------------------- dragão

## Vai até o lado esquerdo do dragão deitado, sobe pela asa dobrada e senta na sela.
func mount_dragon(d: Dragon) -> void:
	if dragon != null or horse != null or d.is_occupied() or not d.is_lying() or _busy > 0.0 \
			or stats.is_dead or parkour.is_active() or not d.tamed:
		return
	if held != null and not store_held():
		return
	_lower_weapon()
	_rewield_slot = -1
	_set_sprinting(false)
	if is_crouching:
		_set_crouching(false)
	dragon = d
	d.set_rider(self)
	_dragon_stage = "approach"
	_dragon_time = 0.0
	_approach_from = global_position
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	_last_prompt = ""
	Events.interaction_target_changed.emit("", "")
	Events.interaction_alt_changed.emit("")


func riding_dragon() -> bool:
	return dragon != null


func _dragon_process(delta: float) -> void:
	_dragon_time += delta
	match _dragon_stage:
		"approach":
			var spot := dragon.mount_position()
			var t := clampf(_dragon_time / 0.45, 0.0, 1.0)
			global_position = _approach_from.lerp(spot, t)
			_visual.rotation.y = lerp_angle(_visual.rotation.y, dragon.global_rotation.y - PI * 0.5, 1.0 - exp(-14.0 * delta))
			_animator.update_pose(1.0 if t < 1.0 else 0.0, sprint_speed, true, false, delta)
			if t >= 1.0:
				_dragon_stage = "mount"
				_dragon_time = 0.0
				_place_in_seat(dragon.seat_transform())
				_animator.play_use(&"mount_dragon")
		"mount":
			_place_in_seat(dragon.seat_transform())
			if _dragon_time >= MOUNT_TIME - 0.05:
				_dragon_stage = "ride"
				_animator.set_riding(true)
				dragon.stand_up()
				if _camera_rig:
					_camera_rig.set_dragon(dragon)
				Events.dragon_changed.emit(dragon)
				Events.notify.emit("Voar: decola · segure para bater asas · joystick guia · Pousar · Rugir")
		"ride":
			_place_in_seat(dragon.seat_transform())
			var mv := Input.get_vector("move_left", "move_right", "move_back", "move_forward", 0.05)
			dragon.steer = mv
			dragon.flap_held = Input.is_action_pressed("dragon_flap")
			if Input.is_action_just_pressed("dragon_flap") and dragon.is_grounded_idle():
				dragon.take_off()
			if Input.is_action_just_pressed("dragon_land"):
				dragon.request_land()
			if Input.is_action_just_pressed("dragon_roar"):
				dragon.roar()
			_animator.set_ride_lean(dragon.roll_deg / 40.0)
			if Input.is_action_just_pressed("interact") and dragon.is_grounded_idle():
				dismount_dragon()
			var prompt := "Desmontar" if dragon.is_grounded_idle() else ""
			if prompt != _last_prompt:
				_last_prompt = prompt
				Events.interaction_target_changed.emit(prompt, "")
		"lower":
			# espera o dragão deitar para descer
			_place_in_seat(dragon.seat_transform())
			if dragon.is_lying():
				_dragon_stage = "dismount"
				_dragon_time = 0.0
				_animator.set_riding(false)
				_animator.play_use(&"dismount_dragon")
		"dismount":
			_place_in_seat(dragon.seat_transform())
			if _dragon_time >= MOUNT_TIME - 0.05:
				_leave_dragon()


## Desmonta (só com o dragão parado no chão): ele deita e o jogador desce pela asa.
func dismount_dragon() -> bool:
	if dragon == null or _dragon_stage != "ride" or not dragon.is_grounded_idle():
		return false
	_dragon_stage = "lower"
	_dragon_time = 0.0
	dragon.steer = Vector2.ZERO
	dragon.flap_held = false
	dragon.lie_down()
	_last_prompt = ""
	Events.interaction_target_changed.emit("", "")
	if _camera_rig:
		_camera_rig.set_dragon(null)
	Events.dragon_changed.emit(null)
	return true


func _leave_dragon() -> void:
	var d := dragon
	var spot := d.mount_position()
	# em encosta: pisa no chão de verdade ao lado do dragão
	var q := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 3.0, spot + Vector3.DOWN * 4.0, 1)
	q.exclude = [d.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		spot.y = (hit.position as Vector3).y
	dragon = null
	_dragon_stage = ""
	global_transform = Transform3D(Basis(), spot + Vector3.UP * 0.05)
	_visual.rotation = Vector3(0, d.global_rotation.y - PI * 0.5, 0)
	reset_physics_interpolation()
	collision_layer = 2
	collision_mask = 1 | 16 | 64 | 256 | MOUNT_MASK
	d.set_rider(null)
	_last_prompt = ""
	Events.interaction_target_changed.emit("", "")


# ---------------------------------------------------------------- baú e fogueira

func open_container(inv: Inventory, title: String) -> void:
	if stats.is_dead:
		return
	Events.container_requested.emit(inv, title)


## Monta uma fogueira à frente com 3 lenhas: ajoelha, arruma as pedras e as toras e acende.
func build_campfire() -> bool:
	if _busy > 0.0 or stats.is_dead or horse != null:
		return false
	if inventory.count_of(&"firewood") < 3:
		Events.notify.emit("Precisa de 3 lenhas para a fogueira")
		return false
	var fwd := facing()
	var spot := global_position + fwd * 1.1
	var space := get_world_3d().direct_space_state
	var down := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 0.8, spot + Vector3.DOWN * 1.0, 1)
	down.exclude = [get_rid()]
	var hit := space.intersect_ray(down)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.85 or absf(hit.position.y - global_position.y) > 0.4:
		Events.notify.emit("Precisa de um chão plano à frente")
		return false
	spot = hit.position
	var shape := SphereShape3D.new()
	shape.radius = 0.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(), spot + Vector3.UP * 0.6)
	q.collision_mask = 1 | 32
	if not space.intersect_shape(q, 1).is_empty():
		Events.notify.emit("Sem espaço para a fogueira aqui")
		return false
	for c in get_tree().get_nodes_in_group("campfires"):
		if (c as Node3D).global_position.distance_to(spot) < 1.5:
			Events.notify.emit("Já tem uma fogueira aqui")
			return false
	_lower_weapon()
	_set_sprinting(false)
	var length := _animator.play_use(&"build_fire")
	_busy = length
	inventory.consume(&"firewood", 3)
	get_tree().create_timer(length * 0.85).timeout.connect(func() -> void:
		var fire := Campfire.new()
		get_parent().add_child(fire)
		fire.global_position = spot
		fire.rotation.y = randf() * TAU
		Events.notify.emit("Fogueira acesa"))
	return true


## Ajoelha na margem, pega água com as mãos em concha e bebe (dois goles).
func drink_from_river(river: River) -> void:
	if _busy > 0.0 or stats.is_dead or horse != null or dragon != null or held != null:
		return
	var n := river.nearest(global_position)
	if n.is_empty():
		return
	_lower_weapon()
	_set_sprinting(false)
	if is_crouching:
		_set_crouching(false)
	var to: Vector3 = n.point - global_position
	to.y = 0.0
	if to.length_squared() > 0.01:
		_visual.rotation.y = atan2(-to.x, -to.z)
	velocity = Vector3(0, velocity.y, 0)
	var length := _animator.play_use(&"drink_river")
	_busy = length - 0.1
	for t in [0.62, 1.55]:
		get_tree().create_timer(t * length / 2.6).timeout.connect(func() -> void:
			Sfx.play_3d(&"water_splash", global_position + to.normalized() * 0.6, -4.0))
	for t in [1.0, 1.95]:
		get_tree().create_timer(t * length / 2.6).timeout.connect(func() -> void:
			if not stats.is_dead:
				stats.water = minf(stats.water + 18.0, 100.0)
				Sfx.play_3d(&"drink", global_position + Vector3.UP * 1.2, -2.0))
	Events.notify.emit("Bebendo água do rio")


## Começa um salto/escalada (chamado pelo Parkour).
func begin_parkour(anim: StringName, fwd: Vector3, length: float) -> void:
	_lower_weapon()
	_set_sprinting(false)
	if is_crouching:
		_set_crouching(false)
	_visual.rotation.y = atan2(-fwd.x, -fwd.z)
	_animator.play_use(anim)
	_busy = length
	velocity = Vector3.ZERO


## Guarda a arma durante a ação (mão livre) e lembra qual era para devolver depois.
func _lower_weapon() -> void:
	var weapons := get_node_or_null("Weapons") as WeaponHandler
	if weapons and weapons.wielded_slot != -1:
		_rewield_slot = weapons.wielded_slot
		weapons.set_wielded(-1, false)


func is_busy() -> bool:
	return _busy > 0.0


func _update_busy(delta: float) -> void:
	var was_busy := _busy > 0.0
	_busy = maxf(_busy - delta, 0.0)
	if was_busy and _busy <= 0.0:
		_finish_action()
	if _pickup_timer >= 0.0:
		_pickup_timer -= delta
		if _pickup_timer < 0.0:
			if is_instance_valid(_pending_pickup) and not _pending_pickup.is_queued_for_deletion() \
					and not stats.is_dead:
				if _pending_hold:
					_take_in_hand(_pending_pickup)
				else:
					_pending_pickup.collect(self)
					Sfx.play_3d(&"bag", global_position + Vector3.UP)
			_pending_pickup = null


## Passos fazem barulho conforme a postura (agachado quase não se ouve).
func _emit_step_noise(delta: float, ground_speed: float) -> void:
	_noise_timer -= delta
	if _noise_timer > 0.0 or ground_speed < 0.3 or not is_on_floor():
		return
	_noise_timer = 0.5
	var key := "crouch" if is_crouching else ("sprint" if ground_speed > 4.7 else ("jog" if ground_speed > 2.4 else "walk"))
	Events.noise_emitted.emit(global_position, STEP_NOISE[key], self)


## Golpe de um inimigo: o combate decide se esquivou, aparou, defendeu ou levou o golpe.
## Devolve "dodged", "parried", "blocked" ou "hit".
func receive_attack(attacker: Node3D, damage: float, heavy := false, _point := Vector3.ZERO) -> String:
	if stats.is_dead:
		return "hit"
	if combat and horse == null and dragon == null:
		return combat.receive(attacker, damage, heavy)
	take_hit(damage, attacker)
	return "hit"


func is_dead() -> bool:
	return stats.is_dead


## Fração do dano que a roupa do corpo segura (0 = sem proteção).
func armor_value() -> float:
	var body := inventory.equipped(ItemData.Slot.BODY)
	var d := body.data() if body else null
	var horse_armor := horse.care.armor() if horse and horse.care else 0.0   # barda do cavalo
	return clampf((d.armor if d else 0.0) + horse_armor, 0.0, 0.8)


## Dano direto (golpe que passou, queda, fogo). Flash vermelho, vibração e um tranco na câmera.
func take_hit(amount: float, from: Node3D = null) -> void:
	_danger_until = maxf(_danger_until, _clock_s + 8.0)
	if stats.is_dead:
		return
	if from != null:   # golpe ou flecha: a roupa/armadura segura parte do dano
		amount *= 1.0 - armor_value()
	stats.apply_damage(amount)
	Events.player_damaged.emit(amount)
	Sfx.play_3d(&"player_hurt", global_position + Vector3.UP * 1.5)
	GameSettings.vibrate(120, 1.0)
	if _camera_rig:
		_camera_rig.add_recoil(2.5)
	if from and not stats.is_dead:
		var push := global_position - from.global_position
		push.y = 0.0
		if push.length_squared() > 0.001:
			velocity += push.normalized() * 2.5


## Agacha, pega o item do chão e levanta. O item entra no inventário quando a mão o alcança.
func begin_pickup(pickup: Node3D, hold := false) -> void:
	if _busy > 0.0 or stats.is_dead or _pending_pickup != null:
		return
	if hold and held != null:
		store_held()  # já tinha algo na mão: guarda antes de pegar outro
		if held != null:
			return
	_pending_hold = hold
	_lower_weapon()
	_set_sprinting(false)
	var to := pickup.global_position - global_position
	to.y = 0.0
	if to.length_squared() > 0.01:
		_visual.rotation.y = atan2(-to.x, -to.z)
	var d := Items.get_item(pickup.get("item_id"))
	var length := _animator.play_use(&"pickup", d, 0.5)
	_busy = maxf(length - 0.25, 0.5)
	_pending_pickup = pickup
	_pickup_timer = 0.48
	velocity = Vector3(0, velocity.y, 0)
	Sfx.play_3d(&"pickup", pickup.global_position)


## Item pego com "Pegar": fica na mão até o jogador escolher Consumir ou Guardar.
func _take_in_hand(pickup: Node) -> void:
	var stack := (pickup as ItemPickup).take_one()
	if stack == null:
		return
	held = stack
	_animator.set_holding(stack.data())
	_focused_interactable = null
	_last_prompt = ""


## Come/bebe/usa o item que está na mão.
func consume_held() -> bool:
	if held == null or _busy > 0.0 or stats.is_dead:
		return false
	var d := held.data()
	held = null
	_animator.set_holding(null)
	_last_prompt = ""
	return _consume(d)


## Põe o item da mão na mochila (se couber).
func store_held() -> bool:
	if held == null:
		return false
	var d := held.data()
	if inventory.add_item(held.item_id, 1, held.durability) <= 0:
		Events.notify.emit("Sem espaço para %s" % (d.display_name if d else "o item"))
		return false
	held = null
	_animator.set_holding(null)
	_last_prompt = ""
	Sfx.play_3d(&"bag", global_position + Vector3.UP)
	Events.notify.emit("Guardou %s" % (d.display_name if d else ""))
	_finish_action()
	return true


## Passos: um som a cada passada, de acordo com o piso (grama ou piso duro).
func _footsteps(delta: float, ground_speed: float) -> void:
	# teleporte (entrar em caverna/masmorra, cadeia, viagem, cair de pé num lugar): não é queda.
	# Num quadro ninguém anda 3 m de lado nem cai 12 m.
	var jump := global_position - _last_step_pos
	if absf(jump.y) > 12.0 or Vector2(jump.x, jump.z).length() > 3.0:
		_air_peak_y = global_position.y
	_last_step_pos = global_position
	if not is_on_floor():
		if _air_time == 0.0:
			_air_peak_y = global_position.y
		_air_peak_y = maxf(_air_peak_y, global_position.y)
		_air_time += delta
		return
	if _air_time > 0.2:
		_on_landed(_air_peak_y - global_position.y)
		_step_distance = 0.0
	_air_time = 0.0
	if ground_speed < 0.3:
		_step_distance = 0.0
		return
	_step_distance += ground_speed * delta
	var stride := 0.5 if is_crouching else (0.62 if ground_speed < 2.4 else (1.0 if ground_speed < 4.7 else 1.3))
	if _step_distance < stride:
		return
	_step_distance = 0.0
	var surface := &"step_grass"
	var floor_hit := get_last_slide_collision()
	if get_meta("indoor", false):
		surface = &"step_wood"            # assoalho da taverna
	elif floor_hit and floor_hit.get_collider() is Node and (floor_hit.get_collider() as Node).name != "Ground":
		surface = &"step_hard"
	else:
		# chão do terreno: areia (deserto/praia), lama (pântano) ou neve (montanha alta)
		var bio := Biomes.sample(global_position.x, global_position.z)
		if global_position.y > 112.0:
			surface = &"step_snow"
		elif bio.r > 0.45:
			surface = &"step_sand"
		elif bio.g > 0.45:
			surface = &"step_mud"
	if _water_depth > 0.05:
		surface = &"step_water"
		# respingo no pé que pisou (leque para a frente correndo)
		var river := get_tree().get_first_node_in_group("river") as River
		if river:
			var side := facing().cross(Vector3.UP) * (0.12 if _step_left else -0.12)
			_step_left = not _step_left
			river.splash(global_position + side + facing() * 0.2, "run" if ground_speed > 4.0 else "step",
				velocity, clampf(ground_speed / 3.0, 0.6, 1.4))
	var vol := -12.0 if is_crouching else (-4.0 if ground_speed < 2.4 else 0.0)
	Sfx.play_3d(surface, global_position, vol)
	# poeira, neve, lama ou areia levantando do pé (pelo material do chão e pela velocidade)
	if locomotion:
		StepFX.step(self, global_position + facing() * 0.15, locomotion.surface, ground_speed, locomotion.wet,
			-Vector3(velocity.x, 0.0, velocity.z).normalized())
		if locomotion.tall_grass and not is_crouching and randf() < 0.55:
			Sfx.play_3d(&"rustle", global_position + Vector3.UP * 0.5, -8.0 if ground_speed < 2.4 else -3.0)
		if locomotion.surface == Locomotion.Surface.MUD and body:
			body.add_mud(0.004 * (2.5 if ground_speed > 4.0 else 1.0), false)
	# pegadas na areia, lama e neve
	var gl := get_tree().get_first_node_in_group("ground_life")
	if gl:
		_print_left = not _print_left
		gl.add_print(global_position, (get_node("Visual") as Node3D).rotation.y, _print_left)


## Volta ao chão: a altura da queda decide a aterrissagem (leve, pesada) e o dano.
func _on_landed(drop: float) -> void:
	if drop < 0.25:
		return
	if locomotion:
		locomotion.on_landed(drop)
	var river := get_tree().get_first_node_in_group("river") as River
	if river and river.depth_at(global_position) > 0.05 and drop > 0.6:
		# caiu dentro do rio: coroa d'água, névoa e ondas fortes
		river.splash(global_position, "land", Vector3.ZERO, clampf(drop / 2.5, 0.6, 1.6))
		WaterFX.drip(self, 5.0)
	var hard := drop > 2.2
	_animator.play_land(hard)
	Sfx.play_3d(&"land", global_position, 2.0 if hard else -3.0)
	if hard:
		_busy = maxf(_busy, 0.55)  # leva um tempo para se recuperar
		velocity.x *= 0.2
		velocity.z *= 0.2
		GameSettings.vibrate(60, 0.8)
	var water_depth := river.depth_at(global_position) if river else 0.0
	if drop > fall_damage_height and water_depth < 0.7:   # cair na água funda amortece a queda
		var dmg := (drop - fall_damage_height) * 18.0
		stats.apply_damage(dmg)
		Events.player_damaged.emit(dmg)
		Sfx.play_3d(&"player_hurt", global_position + Vector3.UP * 1.2)
		Events.notify.emit("Queda feia")


## Postura de combate: alvo travado, escudo alto ou arma de mira; sem sprint (no sprint o corpo
## vira para onde corre). Nela o corpo fica de frente e anda de lado/de costas.
func _aiming() -> bool:
	if is_sprinting:
		return false
	return face_camera or _lock_target() != null or (combat != null and combat.blocking)


func _lock_target() -> Node3D:
	return combat.lock_target if combat and is_instance_valid(combat.lock_target) else null


## Com arma em mãos (corpo virado para a câmera) andar de lado ou de costas é mais lento.
func _direction_factor(direction: Vector3) -> float:
	if not _aiming() or direction.length_squared() < 0.001:
		return 1.0
	var c := direction.dot(facing())
	if c >= 0.0:
		return 0.72 + 0.28 * c
	return 0.72 + 0.12 * c


## Direção do movimento em relação a onde o corpo está virado (x = direita, y = frente).
func _local_move_dir() -> Vector2:
	var v := Vector3(velocity.x, 0.0, velocity.z)
	if not _aiming() or v.length_squared() < 0.01:
		return Vector2(0, 1)
	var fwd := facing()
	var right := fwd.cross(Vector3.UP)
	return Vector2(v.dot(right), v.dot(fwd)).normalized()


## Sobe degraus baixos: se o movimento bate numa borda, testa se cabe por cima e sobe.
func _try_step_up(delta: float) -> void:
	if not is_on_floor() or velocity.y > 0.1:
		return
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.length() < 0.0005:
		return
	# pequena folga à frente para detectar a borda antes de encostar
	var probe := motion + motion.normalized() * 0.05
	var collision := KinematicCollision3D.new()
	if not test_move(global_transform, probe, collision):
		return
	if collision.get_normal().y > 0.7:
		return  # é rampa/chão, o move_and_slide resolve
	var up := Vector3.UP * step_height
	if test_move(global_transform, up):
		return  # teto baixo
	var raised := global_transform.translated(up)
	if test_move(raised, probe):
		return  # alto demais (parede)
	var ahead := raised.translated(probe)
	var down := KinematicCollision3D.new()
	if not test_move(ahead, -up * 1.05, down):
		return  # não há chão depois do degrau
	if down.get_normal().y < 0.7:
		return
	var new_pos := ahead.origin + down.get_travel()
	if new_pos.y - global_position.y < 0.02:
		return
	global_position = new_pos - probe + motion


func _exertion(ground_speed: float) -> int:
	if ground_speed < 0.3:
		return SurvivalStats.Exertion.IDLE
	if is_sprinting and ground_speed > jog_speed:
		return SurvivalStats.Exertion.SPRINT
	if ground_speed > walk_speed + 0.3:
		return SurvivalStats.Exertion.JOG
	return SurvivalStats.Exertion.WALK


func _handle_actions() -> void:
	if Input.is_action_just_pressed("crouch"):
		_set_crouching(not is_crouching)
	if Input.is_action_just_pressed("sprint"):
		if not is_sprinting and not stats.can_sprint():
			Events.notify.emit("Sem fôlego")
		else:
			_set_sprinting(not is_sprinting)
	if Input.is_action_just_pressed("jump") and is_on_floor():
		if held == null and parkour.try_start():
			pass
		elif is_crouching:
			_set_crouching(false)
		elif stats.can_jump():
			stats.spend_stamina(stats.jump_cost)
			var speed := Vector2(velocity.x, velocity.z).length()
			if speed > 2.2:
				# correndo: impulso na hora, numa perna só, levando o embalo para frente
				velocity.y = jump_velocity * 0.92
				_animator.start_jump(true)
			else:
				# parado/andando: agacha um instante e então pula
				_jump_timer = 0.13
				_animator.start_jump(false, 0.13)
		else:
			Events.notify.emit("Sem fôlego")
	if held != null:
		if Input.is_action_just_pressed("interact"):
			consume_held()
		elif Input.is_action_just_pressed("interact_alt"):
			store_held()
		return
	if Input.is_action_just_pressed("call_horse"):
		call_horse()
	if Input.is_action_just_pressed("interact") and _focused_interactable:
		_focused_interactable.interact(self)
	elif Input.is_action_just_pressed("interact_alt") and _focused_interactable \
			and _focused_interactable.has_method("interact_alt"):
		_focused_interactable.interact_alt(self)


func _target_speed(strength: float) -> float:
	if strength < 0.05:
		return 0.0
	if is_crouching:
		return crouch_speed * clampf(strength / jog_threshold, 0.4, 1.0)
	if is_sprinting:
		return sprint_speed
	if combat and combat.blocking:
		# escudo alto: passos curtos e firmes
		return walk_speed * 0.85
	if _lock_target():
		# travado no inimigo: anda/trota rodeando sem perder a guarda
		return walk_speed if strength < jog_threshold else jog_speed * 0.78
	var weapons_node := get_node_or_null("Weapons") as WeaponHandler
	if weapons_node and weapons_node.aiming:
		# mirando de verdade (arma na linha dos olhos): só passos lentos e firmes
		return walk_speed * 0.6
	if _aiming():
		# mirando: passos mais curtos e cuidadosos; o "trote" fica contido
		return walk_speed * 0.8 if strength < jog_threshold else jog_speed * 0.72
	return walk_speed if strength < jog_threshold else jog_speed


func _set_crouching(value: bool) -> void:
	if value == is_crouching:
		return
	if not value and not _can_stand_up():
		return
	is_crouching = value
	if is_crouching:
		_set_sprinting(false, false)
	var height := crouch_height if is_crouching else stand_height
	_capsule.height = height
	_collision.position.y = height * 0.5
	_emit_state()


func _set_sprinting(value: bool, emit := true) -> void:
	if value and is_crouching:
		_set_crouching(false)
		if is_crouching:
			return
	if value == is_sprinting:
		return
	is_sprinting = value
	if value:
		_idle_time = 0.0  # dá tempo de começar a andar depois de tocar em "Correr"
	if emit:
		_emit_state()


func _emit_state() -> void:
	Events.player_movement_state_changed.emit(is_crouching, is_sprinting)


func _can_stand_up() -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = _capsule.radius
	shape.height = stand_height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis(), global_position + Vector3.UP * (stand_height * 0.5 + 0.02))
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Escolhe o objeto interativo mais próximo à frente do personagem.
func _update_interaction_focus() -> void:
	var verb := ""
	var target_name := ""
	var alt := ""
	var best: Node = null
	if held != null:
		# item na mão: os botões viram Consumir (Beber/Comer/Usar) e Guardar
		var d := held.data()
		verb = d.use_verb if d and not d.use_verb.is_empty() else "Consumir"
		target_name = d.display_name if d else ""
		alt = "Guardar"
	elif _busy <= 0.0:
		var best_distance := INF
		var candidates: Array = _interaction_area.get_overlapping_bodies()
		candidates.append_array(_interaction_area.get_overlapping_areas())
		for candidate in candidates:
			if not candidate.has_method("interact") or candidate.is_queued_for_deletion():
				continue
			var dist := global_position.distance_squared_to(candidate.global_position)
			if dist < best_distance:
				best_distance = dist
				best = candidate
		if best:
			verb = best.get_interaction_prompt() if best.has_method("get_interaction_prompt") else "Usar"
			target_name = best.get_interaction_name() if best.has_method("get_interaction_name") else ""
			alt = best.get_alt_prompt() if best.has_method("get_alt_prompt") else ""
	var prompt := verb + "|" + target_name + "|" + alt
	if best != _focused_interactable or prompt != _last_prompt:
		_focused_interactable = best
		_last_prompt = prompt
		Events.interaction_target_changed.emit(verb, target_name)
		Events.interaction_alt_changed.emit(alt)


func _on_died() -> void:
	if _rest_stage != "":
		_end_rest()
	_set_sprinting(false)
	set_physics_process(false)
	velocity = Vector3.ZERO
	_animator.play_death()
	Events.player_died.emit()


# ---------------------------------------------------------------- acesso para outros sistemas

func animator() -> SurvivorAnimator:
	return _animator


func camera_rig() -> CameraRig:
	return _camera_rig


## Direção para onde o corpo está virado.
func facing() -> Vector3:
	return -_visual.global_basis.z


## Ângulo (yaw) para onde o corpo está virado.
func facing_yaw() -> float:
	return _visual.global_rotation.y if _visual else rotation.y


## Vira o corpo na hora para o ângulo dado (a raiz do jogador fica sempre sem giro).
func set_facing_yaw(yaw: float) -> void:
	rotation.y = 0.0
	if _visual:
		_visual.rotation.y = wrapf(yaw, -PI, PI)


## Vira o corpo na hora para olhar na direção (só o plano conta).
func face_dir(dir: Vector3) -> void:
	if Vector2(dir.x, dir.z).length() > 0.001:
		set_facing_yaw(atan2(-dir.x, -dir.z))


## Vira o corpo instantaneamente para a direção da câmera (ao atirar).
func snap_to_camera() -> void:
	if _camera_rig:
		_visual.rotation.y = _camera_rig.get_yaw()


# ---------------------------------------------------------------- inventário

## Ao pegar uma arma: se o lugar dela no corpo estiver livre, ela vai direto para lá
## (arma branca nas costas, pistola no coldre).
func auto_equip(item_id: StringName) -> void:
	var d := Items.get_item(item_id)
	if d and d.equip_slot == ItemData.Slot.SHIELD and inventory.equipped(ItemData.Slot.SHIELD) == null:
		var si := inventory.index_of(item_id)
		if si >= 0 and inventory.equip(si):
			Events.notify.emit("%s nas costas" % d.display_name)
		return
	if d == null or not d.is_weapon() or d.equip_slot == ItemData.Slot.NONE:
		return
	if inventory.equipped(d.equip_slot) != null:
		return
	var index := inventory.index_of(item_id)
	if index >= 0 and inventory.equip(index):
		var where := {ItemData.Slot.MELEE: "na cintura", ItemData.Slot.RANGED: "nas costas"}
		Events.notify.emit("%s %s" % [d.display_name, where.get(d.equip_slot, "no coldre")])


## Come, bebe ou usa o item da pilha `index`.
func use_item(index: int) -> bool:
	if index < 0 or index >= inventory.stacks.size():
		return false
	var d := inventory.stacks[index].data()
	if d == null or not d.is_usable():
		return false
	if _busy > 0.0 or stats.is_dead:
		return false
	# ferramentas de verdade: armar laço, montar acampamento (gastam/guardam o item lá dentro)
	if d.id == &"snare":
		return SnareTrap.place(self)
	if d.id == &"camp_kit":
		return TravelCamp.pitch(self)
	if d.id == &"fishing_rod":
		return Fishing.start(self)
	if d.id == &"hunting_map":
		return HuntingMap.open(self)
	if d.id == &"father_letter":
		Events.note_requested.emit(Story.LETTER_TITLE, Story.LETTER)
		return true
	inventory.take_from(index, 1)
	return _consume(d)


func _consume(d: ItemData) -> bool:
	stats.consume(d)
	Events.notify.emit("%s: %s" % [d.use_verb, d.display_name])
	var anim := &""
	if d.category == ItemData.Category.DRINK:
		anim = &"drink"
	elif d.category == ItemData.Category.FOOD:
		anim = &"eat"
	if anim != &"":
		_lower_weapon()
		_set_sprinting(false)
		_busy = _animator.play_use(anim, d, 0.1)
		Sfx.play_3d(&"drink" if anim == &"drink" else &"eat", global_position + Vector3.UP * 1.5)
	return true


func equip_item(index: int) -> bool:
	var ok := inventory.equip(index)
	if ok:
		Events.notify.emit("Equipado")
	return ok


func unequip_item(slot: int) -> bool:
	if inventory.unequip(slot):
		return true
	Events.notify.emit("Sem espaço: esvazie a mochila antes")
	return false


## Solta `quantity` unidades da pilha `index` no chão, à frente do personagem.
func drop_item(index: int, quantity := 1) -> bool:
	var taken := inventory.take_from(index, quantity)
	if taken == null:
		return false
	_spawn_dropped(taken)
	return true


func drop_equipped(slot: int) -> bool:
	var taken := inventory.take_equipment(slot)
	if taken == null:
		return false
	# Se a capacidade cair abaixo do peso carregado, o excesso também cai no chão
	while inventory.total_weight() > inventory.capacity() + 0.0001 and not inventory.stacks.is_empty():
		var last := inventory.stacks.size() - 1
		_spawn_dropped(inventory.take_from(last, inventory.stacks[last].quantity))
	_spawn_dropped(taken)
	return true


func _spawn_dropped(stack: ItemStack) -> void:
	var forward := -_visual.global_basis.z
	var offset := Vector3(randf_range(-0.25, 0.25), 0.0, randf_range(-0.25, 0.25))
	var chest := global_position + Vector3.UP * 0.9
	var at := chest + forward * 0.6 + offset
	# não deixa o item atravessar parede/objeto à frente: para antes do obstáculo
	var ray := PhysicsRayQueryParameters3D.create(chest, at + forward * 0.2, 1)
	ray.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		at = chest + (hit.position - chest) * 0.6
	# o item nasce na altura das mãos e cai com física até o chão (ou em cima de algo)
	var pickup := ItemPickup.spawn(get_parent(), stack.item_id, stack.quantity, stack.durability, at)
	pickup.linear_velocity = forward * 0.8 + velocity * 0.5
	var d := stack.data()
	if d:
		Events.notify.emit("Largou %s" % d.display_name)


# ---------------------------------------------------------------- sentar à mesa e deitar na cama
## O personagem ANDA até o lado da cadeira/cama, vira e só então começa a animação (que puxa a
## cadeira, senta e chega para a frente; ou senta na beirada da cama e deita). Nada de
## teletransporte: a animação começa e termina exatamente onde ele está em pé.

var body: BodyCondition
var seat: Seat = null
var bed: Bed = null
var _rest_stage := ""
var _rest_t := 0.0
var _rest_target := Transform3D()
var _rest_timeout := 0.0
var _rest_push := 0.0
var _tavern: TavernService
var _resting_pose := false
var _restore_mask_from := Vector3.INF
var _panel_sig := ""


func is_resting() -> bool:
	return _rest_stage != ""


func sit_at(s: Seat) -> void:
	if _rest_stage != "" or _busy > 0.0 or horse != null or dragon != null or stats.is_dead:
		return
	seat = s
	s.reserved_by = self
	_begin_rest(s.anchor_transform(), "approach_seat")
	_tavern = TavernService.nearest(get_tree(), s.global_position, 25.0)


func lie_in_bed(b: Bed) -> void:
	if _rest_stage != "" or _busy > 0.0 or horse != null or dragon != null or stats.is_dead:
		return
	bed = b
	b.occupant = self
	_begin_rest(b.anchor_transform(), "approach_bed")


func _begin_rest(target: Transform3D, stage: String) -> void:
	_lower_weapon()
	_set_sprinting(false)
	if is_crouching:
		_set_crouching(false)
	if held != null:
		store_held()
	_rest_target = target
	_rest_stage = stage
	_rest_timeout = 7.0
	collision_mask &= ~128   # cadeiras soltas não travam o caminho até o lugar
	Events.interaction_target_changed.emit("", "")
	Events.interaction_alt_changed.emit("")


func _rest_process(delta: float) -> void:
	var yaw_target := atan2(-(-_rest_target.basis.z).x, -(-_rest_target.basis.z).z)
	match _rest_stage:
		"approach_seat", "approach_bed":
			var to := _rest_target.origin - global_position
			to.y = 0.0
			var dist := to.length()
			_rest_timeout -= delta
			if _rest_timeout <= 0.0 or Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.6:
				if _rest_timeout <= 0.0:
					Events.notify.emit("Não deu para chegar")
				_end_rest()
				return
			var face := yaw_target
			if dist > 0.05:
				var spd := clampf(dist / 0.45, 0.25, 1.0) * walk_speed * 1.1
				var hv := to.normalized() * minf(spd, dist / maxf(delta, 0.001))
				velocity.x = hv.x
				velocity.z = hv.z
				velocity.y = -1.0 if is_on_floor() else velocity.y - _gravity * delta
				move_and_slide()
				# longe: olha para onde anda; perto: já vai virando para a mesa/cama
				var k := clampf((dist - 0.25) / 0.6, 0.0, 1.0)
				face = lerp_angle(yaw_target, atan2(-to.x, -to.z), k)
			else:
				velocity = Vector3.ZERO
			_visual.rotation.y = lerp_angle(_visual.rotation.y, face, 1.0 - exp(-9.0 * delta))
			_animator.update_pose(Vector2(velocity.x, velocity.z).length(), sprint_speed, true, false, delta)
			if dist <= 0.05 and absf(wrapf(_visual.rotation.y - yaw_target, -PI, PI)) < 0.06:
				global_position = Vector3(_rest_target.origin.x, global_position.y, _rest_target.origin.z)
				_visual.rotation.y = yaw_target
				velocity = Vector3.ZERO
				if _rest_stage == "approach_seat":
					_rest_stage = "sit"
					_rest_t = _animator.play_use(&"sit_down")
					_animator.set_pose(&"sit_idle")
					seat.begin_sit(self)
				else:
					_rest_stage = "lie"
					_rest_t = _animator.play_use(&"lie_down")
					_animator.set_pose(&"lie_idle")
				stats.resting = true
		"sit", "lie":
			_rest_t -= delta
			_animator.update_pose(0.0, sprint_speed, true, false, delta)
			if _rest_t <= 0.0:
				_rest_stage = "seated" if _rest_stage == "sit" else "lying"
				if _rest_stage == "seated" and _tavern and not seat.has_drink() and not seat.has_food():
					_tavern.customer_seated(seat, self)
				_show_rest_panel()
		"seated", "lying":
			_animator.update_pose(0.0, sprint_speed, true, false, delta)
			stats.tick(delta, SurvivalStats.Exertion.IDLE)
			# chegou comida/bebida (ou acabou): atualiza os botões (sem mexer no cardápio aberto)
			if _rest_stage == "seated" and seat:
				var sig := "%s|%s|%s|%s" % [seat.has_drink(), seat.has_food(),
					seat.cup.get_meta("portions", 0) if seat.cup else 0, _tavern.busy_with(seat) if _tavern else false]
				if sig != _panel_sig and not _animator.is_using() and not ChoicePanel.is_modal():
					_panel_sig = sig
					_show_rest_panel()
			var mv := Input.get_vector("move_left", "move_right", "move_forward", "move_back").length()
			_rest_push = _rest_push + delta if mv > 0.6 else 0.0
			if _rest_push > 0.35 and not _animator.is_using():
				_stand()
			elif Input.is_action_just_pressed("interact_alt") and not _animator.is_using():
				_stand()
			elif Input.is_action_just_pressed("interact") and not _animator.is_using() and _rest_stage == "seated":
				if seat.has_drink():
					_rest_drink()
				elif seat.has_food():
					_rest_eat()
		"stand", "getup":
			_rest_t -= delta
			_animator.update_pose(0.0, sprint_speed, true, false, delta)
			if _rest_t <= 0.0:
				_end_rest()
	RenderingServer.global_shader_parameter_set(&"player_pos", global_position)


func _stand() -> void:
	ChoicePanel.close()
	if _rest_stage == "seated":
		_rest_stage = "stand"
		_rest_t = _animator.play_use(&"stand_up")
		_animator.set_pose(&"")
		seat.begin_stand()
	elif _rest_stage == "lying":
		_rest_stage = "getup"
		_rest_t = _animator.play_use(&"get_up")
		_animator.set_pose(&"")
	stats.resting = false


func _end_rest() -> void:
	ChoicePanel.close()
	if seat and is_instance_valid(seat):
		if seat.occupant == self and _rest_stage in ["sit", "seated"]:
			seat.begin_stand()
		if seat.reserved_by == self and seat.occupant != self:
			seat.reserved_by = null
	if bed and is_instance_valid(bed) and bed.occupant == self:
		bed.occupant = null
	_animator.set_pose(&"")
	_animator.set_tool(&"")
	seat = null
	bed = null
	_rest_stage = ""
	stats.resting = false
	_restore_mask_from = global_position   # volta a esbarrar nos móveis depois de se afastar
	_last_prompt = ""


func _show_rest_panel() -> void:
	var opts: Array = []
	if _rest_stage == "seated":
		if seat.has_drink():
			var d := Items.get_item(seat.cup.get_meta("item_id"))
			opts.append({"text": "Beber %s (%d/%d)" % [d.display_name.to_lower() if d else "", int(seat.cup.get_meta("portions")),
				seat.portions_total(true)], "cb": _rest_drink})
		if seat.has_food():
			var f := Items.get_item(seat.plate.get_meta("item_id"))
			opts.append({"text": "Comer %s (%d/%d)" % [f.display_name.to_lower() if f else "", int(seat.plate.get_meta("portions")),
				seat.portions_total(false)], "cb": _rest_eat})
		if _tavern and not _tavern.busy_with(seat):
			opts.append({"text": "Chamar o garçom", "cb": func() -> void:
				if _tavern.call_waiter(seat, self):
					Events.notify.emit("Você acena para o garçom.")
					_animator.play_action(&"wave")
				_show_rest_panel()})
		opts.append({"text": "Sentar direito" if _resting_pose else "Recostar e descansar", "cb": func() -> void:
			_resting_pose = not _resting_pose
			_animator.set_pose(&"sit_rest" if _resting_pose else &"sit_idle")
			_show_rest_panel()})
		opts.append({"text": "Limpar a boca", "cb": func() -> void:
			if not _animator.is_using():
				_animator.set_pose(&"sit_idle")
				_resting_pose = false
				_animator.play_use(&"sit_wipe_mouth")
			_show_rest_panel()})
		opts.append({"text": "Levantar", "cb": _stand})
		ChoicePanel.show_choices("", opts, false)
	elif _rest_stage == "lying":
		var wt := WorldTime.instance
		for hrs in [1, 3, 6]:
			opts.append({"text": "Dormir %d hora%s" % [hrs, "" if hrs == 1 else "s"], "cb": _sleep.bind(float(hrs))})
		if wt:
			var to_morning := fmod(7.0 - wt.hour + 24.0, 24.0)
			if to_morning > 1.5:
				opts.append({"text": "Dormir até de manhã", "cb": _sleep.bind(to_morning)})
		opts.append({"text": "Levantar", "cb": _stand})
		ChoicePanel.show_choices("", opts, false)


func _rest_drink() -> void:
	if _animator.is_using() or not seat.has_drink():
		_show_rest_panel()
		return
	_animator.set_pose(&"sit_idle")
	_resting_pose = false
	seat.drink_sequence(_animator, func(item: ItemData) -> void:
		stats.consume_part(item, 1.0 / seat.portions_total(true))
		Events.notify.emit("Um gole de %s" % item.display_name.to_lower())
		if body:
			body.on_drink(item)
		_show_rest_panel())
	ChoicePanel.close()


func _rest_eat() -> void:
	if _animator.is_using() or not seat.has_food():
		_show_rest_panel()
		return
	_animator.set_pose(&"sit_idle")
	_resting_pose = false
	seat.eat_sequence(_animator, func(item: ItemData) -> void:
		stats.consume_part(item, 0.5 / seat.portions_total(false))
		Events.notify.emit("Comendo %s" % item.display_name.to_lower())
		_show_rest_panel())
	ChoicePanel.close()
	get_tree().create_timer(3.4, false).timeout.connect(func() -> void:
		if _rest_stage == "seated":
			_show_rest_panel())


## Dorme N horas: a tela escurece, o relógio anda, o corpo descansa conforme a cama.
func _sleep(hours: float) -> void:
	if _rest_stage != "lying":
		return
	var q := bed.quality() if bed else 0.5
	# no acampamento a noite pode ser interrompida (lobos, viajante, bandidos, tempestade...)
	var camp_event := ""
	var camp := TravelCamp.current if is_instance_valid(TravelCamp.current) and bed and bed.get_parent() == TravelCamp.current else null
	if camp:
		var roll: Array = camp.sleep_roll(hours)
		hours = float(roll[0])
		camp_event = String(roll[1])
	ChoicePanel.fade_through(func() -> void:
		var wt := WorldTime.instance
		if wt:
			wt.hour += hours
			while wt.hour >= 24.0:
				wt.hour -= 24.0
				wt.day += 1
		stats.sleep_hours(hours, q)
		if hours >= 5.0:
			stats.add_buff("descansado", 1500.0)
		if body:
			body.after_sleep()
		if camp_event != "" and is_instance_valid(camp):
			Events.notify.emit("Você acorda de repente no meio da noite!")
			camp.start_event(camp_event)
		Events.notify.emit("Você dormiu %d hora%s. %s" % [int(round(hours)), "" if int(round(hours)) == 1 else "s",
			["Acordou com as costas doendo.", "Descansou bem.", "Que noite! Acordou renovado."][clampi(int(q * 2.99), 0, 2)]])
		SaveGame.request("dormiu")
		_show_rest_panel(), 1.0)
