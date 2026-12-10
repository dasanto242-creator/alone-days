class_name SurvivorAnimator
extends Node3D
## Anima o modelo 3D do sobrevivente e posiciona armas/equipamentos no corpo.
##
## Camadas (AnimationTree):
##   1. Locomoção (pernas e corpo): idle, walk, run, sprint, agachado, pulo, morte.
##      A velocidade de reprodução acompanha a velocidade real (pés não deslizam).
##   2. Segurar arma (só tronco e braços): hold_melee / hold_pistol.
##   3. Ação (one-shot, tronco e braços): golpe, disparo, recarga.
##   4. Aterrissagem (one-shot curto, corpo inteiro): leve ou pesada, conforme a altura da queda.
##   5. Uso (one-shot, corpo inteiro): beber, comer, pegar do chão, pular obstáculo, escalar.
## Por cima de tudo, uma inclinação procedural do corpo: tomba para dentro das curvas e para
## frente/trás ao acelerar e frear (como uma pessoa de verdade compensando o peso).

## Velocidade no chão (m/s) de cada ciclo: distância do pé no apoio / tempo de apoio.
const NOMINAL_SPEED := {&"walk": 1.3, &"run": 3.57, &"sprint": 5.78, &"crouch_walk": 0.88,
	&"stairs_up": 0.49, &"stairs_down": 0.5, &"stairs_up_slow": 0.27, &"stairs_down_slow": 0.25}
## Inclinação (espelho/piso) que as animações de escada já trazem (move_anims.RISE / RUN).
const STAIR_ANIM_SLOPE := 0.18 / 0.28
## Velocidade nominal por direção (frente, trás, lado) dos ciclos direcionais.
const DIRECTIONAL_SPEED := {&"walk": Vector3(1.3, 1.03, 1.01), &"run": Vector3(3.57, 2.14, 2.5),
	&"crouch_walk": Vector3(0.88, 0.68, 0.67), &"walk_aim": Vector3(1.03, 0.86, 0.84)}
## Espaços de mistura 2D: x = direita, y = frente.
const BLEND_SPACES := {
	&"walk": {&"walk": Vector2(0, 1), &"walk_back": Vector2(0, -1), &"walk_left": Vector2(-1, 0), &"walk_right": Vector2(1, 0)},
	&"run": {&"run": Vector2(0, 1), &"run_back": Vector2(0, -1), &"run_left": Vector2(-1, 0), &"run_right": Vector2(1, 0)},
	&"crouch_walk": {&"crouch_walk": Vector2(0, 1), &"crouch_walk_back": Vector2(0, -1),
		&"crouch_walk_left": Vector2(-1, 0), &"crouch_walk_right": Vector2(1, 0)},
	&"walk_aim": {&"walk_aim": Vector2(0, 1), &"walk_aim_back": Vector2(0, -1), &"walk_aim_left": Vector2(-1, 0),
		&"walk_aim_right": Vector2(1, 0)},
}
const LOCO: Array[StringName] = [&"idle", &"walk", &"walk_aim", &"run", &"sprint", &"crouch_idle", &"crouch_walk",
	&"jump", &"jump_run", &"fall", &"death", &"stairs_up", &"stairs_down", &"stairs_up_slow", &"stairs_down_slow",
	&"stairs_idle"]
const LOOPING: Array[StringName] = [&"idle", &"walk", &"run", &"sprint", &"crouch_idle", &"crouch_walk",
	&"hold_melee", &"hold_pistol", &"hold_item", &"walk_back", &"walk_left", &"walk_right", &"run_back", &"run_left",
	&"run_right", &"crouch_walk_back", &"crouch_walk_left", &"crouch_walk_right", &"walk_aim", &"walk_aim_back",
	&"walk_aim_left", &"walk_aim_right", &"fall", &"aim_pistol", &"drive", &"drive_left", &"drive_right",
	&"ride", &"ride_left", &"ride_right", &"hold_sword", &"block", &"horse_ride", &"horse_trot", &"horse_canter",
	&"horse_gallop", &"horse_ride_left", &"horse_ride_right", &"hold_bow", &"aim_bow", &"carry_sword",
	&"hold_tray", &"carry_crate", &"shield_head", &"stairs_up", &"stairs_down", &"stairs_up_slow", &"stairs_down_slow",
	&"stairs_idle"]
## Poses de corpo inteiro que ficam em laço (sentado, deitado, ofícios): camada "pose".
const POSES: Array[StringName] = [&"sit_idle", &"sit_rest", &"sit_talk", &"sit_cards", &"sit_sleep", &"lie_idle",
	&"wipe_table", &"sweep", &"stir_pot", &"warm_hands", &"sad_idle", &"play_lute", &"hang_laundry",
	&"idle_cold", &"idle_rain", &"idle_hot", &"kneel_work", &"hammer_stake", &"brush_horse", &"push_heavy", &"sit_ground",
	&"skin_cut", &"skin_pull", &"carve_meat", &"roast_stick", &"spit_turn", &"fish_idle", &"fish_reel", &"map_read",
	&"surrender_idle", &"cower"]
## Usos que acontecem sentado/deitado (o IK dos pés fica desligado: os pés não estão no chão firme)
const POSE_USES: Array[StringName] = [&"sit_down", &"stand_up", &"sit_drink", &"sit_eat", &"sit_wipe_mouth",
	&"lie_down", &"get_up", &"slip_fall", &"surrender"]
const LANDS: Array[StringName] = [&"land", &"land_hard"]
const AIR: Array[StringName] = [&"jump", &"jump_run", &"fall"]
const HOLDS: Array[StringName] = [&"hold_melee", &"hold_pistol", &"hold_item", &"aim_pistol", &"hold_sword", &"block",
	&"hold_bow", &"aim_bow", &"hold_tray", &"carry_crate", &"shield_head"]
const ACTIONS: Array[StringName] = [&"attack_melee", &"fire_pistol", &"reload_pistol", &"fire_pistol_aim",
	&"draw_sword", &"sheathe_sword", &"bow_draw", &"bow_fire", &"bow_lower", &"wave", &"talk_gesture", &"cheer"]
## Usos que começam/terminam com o corpo teletransportado (assento da montaria): sem mistura.
const SNAP_USES: Array[StringName] = [&"mount_dragon", &"dismount_dragon", &"horse_mount", &"horse_dismount"]
## Corpo inteiro, rápidos (entram em 0,05 s): golpes, defesa, esquiva e reações.
const COMBAT: Array[StringName] = [&"sw_atk1", &"sw_atk2", &"sw_atk3", &"sw_atk4", &"sw_heavy", &"sw_riposte",
	&"sw_parry", &"sw_block_hit", &"sw_stagger", &"hit_light", &"hit_heavy", &"dodge_roll", &"dodge_back"]
const USES: Array[StringName] = [&"drink", &"eat", &"pickup", &"vault", &"climb", &"mantle_low", &"climb_high",
	&"build_fire", &"mount_dragon", &"dismount_dragon", &"horse_mount", &"horse_dismount", &"drink_river",
	&"sit_down", &"stand_up", &"sit_drink", &"sit_eat", &"sit_wipe_mouth", &"lie_down", &"get_up", &"waiter_order",
	&"place_on_table", &"pour_drink", &"rub_hands", &"wipe_face", &"shake_off", &"catch_breath", &"laugh", &"startle",
	&"kneel_inspect", &"pull_lever", &"examine_object", &"trunk_open", &"skewer_meat", &"fish_cast", &"fish_catch", &"map_open",
	&"wall_touch", &"wall_bump", &"wall_bump_hard", &"pet_horse", &"feed_horse", &"push_door", &"trunk_close",
	&"run_stop", &"pivot_turn", &"slip_recover", &"slip_fall", &"stumble", &"balance", &"ledge_drop", &"step_up",
	&"duck_under", &"surrender", &"call_help", &"relief", &"taunt_desperate"]
const UPPER_BONES := ["spine02", "spine01", "neck", "head", "jaw", "clavicle", "shoulder", "upperarm",
	"lowerarm", "wrist", "finger"]
const ACTION_BONES := ["spine04", "spine03"]
## só os braços: a espada "solta" fora de combate não mexe no tronco (ele segue a caminhada)
const ARM_BONES := ["clavicle", "shoulder", "upperarm", "lowerarm", "wrist", "finger"]

@export var blend_time := 0.22
@export var model_path: NodePath = ^"Model"
## Pés plantados no chão (IK nas pernas) e cabeça que olha para as coisas.
@export var foot_ik := true
@export var head_look := true

var _model: Node3D
var _anim: AnimationPlayer
var _tree: AnimationTree
var _current: StringName = &""
var _dead := false
var _airborne_time := 0.0
var _hold_amount := 0.0
var _hold_target := 0.0
## Espada na mão fora de combate: braços relaxados (camada só dos braços) em vez da guarda alta.
## Quem controla decide quando há perigo (set_combat_ready); o padrão é pronto (bandidos).
var combat_ready := true
var _carry_amount := 0.0
var _carry_target := 0.0
var _wielded := -1
var _jacket: Node3D
var _jacket_mats := {}
var _fixed_tint := false
var _backpack: Node3D
var _holster: Node3D
var _sockets := {}
var _weapon_nodes := {}   # slot -> Node3D
var _weapon_ids := {}     # slot -> StringName
var _flash_timer := 0.0
var _shirt: Node3D
var _prop: Node3D
var _prop_show_at := -1.0
var _prop_hide_at := -1.0
var _use_time := 0.0
var _jump_anim: StringName = &""     # pulo iniciado pelo jogador ("" = caiu de algum lugar)
## Rosto (piscar e expressões) quando o modelo tem as formas (protagonista e moradores).
var face: FaceExpressions
var _gear: Array = []
var _hair_cards: MeshInstance3D
var _hair_mat: ShaderMaterial
var _last_pos := Vector3.INF
var _hair_motion := Vector3.ZERO
var _model_basis := Basis()
var _jump_since := 0.0
var _lean_roll := 0.0
var _lean_pitch := 0.0
var _last_yaw := 0.0
var _last_speed := 0.0
## Escada (v0.7): 1 subindo, -1 descendo, 0 fora; devagar = passos curtos e cuidadosos.
var stairs := 0
var stairs_slow := false
## Obstáculo bem perto de um lado (ObstacleSense.squeeze): tomba o ombro para longe dele.
var squeeze := 0.0


## Moradores e bandidos foram exportados antes de algumas animações (mesmo esqueleto, mesmos
## caminhos de osso): pega emprestadas do herói as que faltam, uma vez por biblioteca (todos os
## moradores dividem a mesma), antes de montar a árvore de animação.
const HERO_MODEL := "res://assets/models/survivor/survivor.glb"
static var _hero_anims: AnimationLibrary


static func borrow_anims(ap: AnimationPlayer) -> void:
	if ap == null:
		return
	var lib := ap.get_animation_library(&"")
	if lib == null or lib.has_meta("borrowed_v09"):
		return
	lib.set_meta("borrowed_v09", true)
	if _hero_anims == null:
		var src := (load(HERO_MODEL) as PackedScene).instantiate()
		var sap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_hero_anims = sap.get_animation_library(&"") if sap else null
		src.free()
	if _hero_anims == null or _hero_anims == lib:
		return
	for n in _hero_anims.get_animation_list():
		if not lib.has_animation(n):
			lib.add_animation(n, _hero_anims.get_animation(n))


func _ready() -> void:
	_model = get_node(model_path)
	_model_basis = _model.basis
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_jacket = _model.find_child("Jacket", true, false) as Node3D
	_backpack = _model.find_child("Backpack", true, false) as Node3D
	_holster = _model.find_child("Holster", true, false) as Node3D
	_shirt = _model.find_child("Shirt", true, false) as Node3D
	# peças pequenas não precisam projetar sombra (economiza uma passada de desenho)
	for small in ["Eyes", "Holster"]:
		var g := _model.find_child(small, true, false) as GeometryInstance3D
		if g:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _holster:
		_holster.visible = false
	# protagonista: rosto vivo (piscar e expressões), mechas de cabelo, cinto/braçadeiras
	face = FaceExpressions.new()
	face.name = "Face"
	if face.setup(_model):
		add_child(face)
	else:
		face.free()
		face = null
	_gear = [_model.find_child("Gear", true, false), _model.find_child("GearMetal", true, false)]
	_hair_cards = _model.find_child("HairCards", true, false) as MeshInstance3D
	if _hair_cards:
		_setup_hair_cards()
	_setup_skin()
	for socket in ["Socket_Hand_R", "Socket_Back", "Socket_Back_Pack", "Socket_Holster", "Socket_Shield",
			"Socket_Back_Shield", "Socket_Hip_L", "Socket_Hand_L", "Socket_Back_Bow", "Socket_Quiver"]:
		_sockets[socket] = _model.find_child(socket, true, false)
	borrow_anims(_anim)
	for anim_name in LOOPING + POSES:
		if _anim.has_animation(anim_name):
			_anim.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	_build_tree()
	_set_loco(&"idle")
	var sk := _model.find_children("*", "Skeleton3D", true, false)
	if not sk.is_empty():
		_skel = sk[0] as Skeleton3D
		if foot_ik:
			_feet = FootPlanter.attach(_skel, self)
		if head_look:
			_make_look()


var _skel: Skeleton3D
var _feet: FootPlanter
var _look: LookAtModifier3D
var _look_target: Node3D
var _look_w := 0.0
var _look_want := 0.0


## A cabeça vira para um ponto (com limite de ângulo e transição suave).
func _make_look() -> void:
	var head := _skel.find_bone("head")
	if head < 0:
		return
	_look_target = Node3D.new()
	_look_target.name = "LookTarget"
	_look_target.top_level = true
	add_child(_look_target)
	_look = LookAtModifier3D.new()
	_look.name = "HeadLook"
	_skel.add_child(_look)
	_look.bone_name = "head"
	# qual eixo do osso da cabeça aponta para onde o rosto olha (o modelo olha para -Z)
	var hb := (_skel.global_basis * _skel.get_bone_global_rest(head).basis).orthonormalized()
	var face := -global_basis.z.normalized()
	var best := 0
	var best_d := -2.0
	var axes := [hb.x, -hb.x, hb.y, -hb.y, hb.z, -hb.z]
	for i in 6:
		var d := (axes[i] as Vector3).normalized().dot(face)
		if d > best_d:
			best_d = d
			best = i
	_look.forward_axis = best as SkeletonModifier3D.BoneAxis
	_look.primary_rotation_axis = Vector3.AXIS_Y if best < 2 or best > 3 else Vector3.AXIS_Z
	_look.use_angle_limitation = true
	_look.symmetry_limitation = true
	_look.primary_limit_angle = deg_to_rad(65.0)
	_look.primary_damp_threshold = 0.7
	_look.secondary_limit_angle = deg_to_rad(30.0)
	_look.secondary_damp_threshold = 0.7
	_look.duration = 0.35
	_look.transition_type = Tween.TRANS_SINE
	_look.target_node = _look.get_path_to(_look_target)
	_look.influence = 0.0


## Olhar para um ponto do mundo (on = false: volta a olhar para frente devagar).
func look_at_point(p: Vector3, on := true) -> void:
	if _look == null:
		return
	_look_want = 1.0 if on else 0.0
	if on:
		_look_target.global_position = p


func _update_look(delta: float) -> void:
	if _look == null:
		return
	_look_w = move_toward(_look_w, _look_want, delta * 2.5)
	_look.influence = _look_w * 0.85


func _process(delta: float) -> void:
	Prof.begin(&"survivor_animator")
	_process_impl(delta)
	Prof.end(&"survivor_animator")


func _process_impl(delta: float) -> void:
	# cabelo: as pontas ficam para trás conforme o corpo se move
	if _hair_mat:
		var p := global_position
		if _last_pos != Vector3.INF and delta > 0.0:
			var v := (p - _last_pos) / delta
			var local := global_basis.inverse() * v
			_hair_motion = _hair_motion.lerp(local, 1.0 - exp(-6.0 * delta))
			_hair_mat.set_shader_parameter(&"motion", _hair_motion)
		_last_pos = p
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			var weapon: Node3D = _weapon_nodes.get(ItemData.Slot.SIDEARM)
			if weapon and weapon.has_node("Flash"):
				(weapon.get_node("Flash") as Node3D).visible = false
	if _prop:
		_use_time += delta
		_prop.visible = _use_time >= _prop_show_at and _use_time < _prop_hide_at
		if _use_time >= _prop_hide_at:
			_prop.queue_free()
			_prop = null
	_hold_amount = move_toward(_hold_amount, _hold_target, delta * 5.0)
	_tree.set("parameters/hold/blend_amount", _hold_amount)
	_carry_amount = move_toward(_carry_amount, _carry_target, delta * 4.0)
	_tree.set("parameters/carry/blend_amount", _carry_amount)
	if _detail_level >= 1 and _tree:
		# LOD da animação (v0.8.1): 18-42 m anima a cada 2 quadros, mais longe a cada 3
		_half_t += delta
		if Engine.get_process_frames() % (2 if _detail_level == 1 else 3) == 0:
			_tree.advance(_half_t)
			_half_t = 0.0
	_pose_amount = move_toward(_pose_amount, 1.0 if _pose != &"" else 0.0, delta * _pose_rate)
	_tree.set("parameters/pose/blend_amount", _pose_amount)
	if _tool:
		_update_tool()


## move_dir: direção do movimento em relação ao corpo (x = direita, y = frente).
## aiming: arma em posição (andar mirando, mais baixo e cuidadoso).
func update_pose(ground_speed: float, _max_speed: float, grounded: bool, crouching: bool, delta: float,
		move_dir := Vector2(0, 1), aiming := false) -> void:
	if _dead:
		return
	_airborne_time = 0.0 if grounded else _airborne_time + delta
	_jump_since += delta
	# pulo do jogador termina quando volta ao chão (depois da preparação)
	if _jump_anim != &"" and grounded and _jump_since > _jump_wait + 0.2:
		_jump_anim = &""
	# virando no lugar: dá passinhos em vez de girar parado como um boneco
	var yaw_now := global_rotation.y
	var turn := absf(wrapf(yaw_now - _turn_last_yaw, -PI, PI)) / maxf(delta, 0.0001)
	_turn_last_yaw = yaw_now
	_turn_rate = lerpf(_turn_rate, turn, 1.0 - exp(-10.0 * delta))
	var turning_in_place := grounded and not crouching and ground_speed < 0.2 and _turn_rate > 1.4
	var target: StringName
	if _jump_anim != &"":
		target = &"fall" if _airborne_time > 0.75 else _jump_anim
	elif _airborne_time > 0.25:
		target = &"fall"     # saiu de uma beirada sem pular
	elif crouching:
		target = &"crouch_walk" if ground_speed > 0.2 else &"crouch_idle"
	elif stairs != 0 and _anim.has_animation(&"stairs_up"):
		if ground_speed < 0.15:
			target = &"stairs_idle" if stairs > 0 else &"idle"
		elif stairs > 0:
			target = &"stairs_up_slow" if stairs_slow else &"stairs_up"
		else:
			target = &"stairs_down_slow" if stairs_slow else &"stairs_down"
	elif turning_in_place:
		target = &"walk"
		ground_speed = clampf(_turn_rate * 0.35, 0.7, 1.1)
	elif ground_speed < 0.2:
		target = &"idle"
	else:
		# troca de andamento com folga (não fica piscando entre andar e correr perto do limite)
		var walk_top := 2.55 if _current in [&"walk", &"walk_aim"] else 2.05
		var run_top := 5.0 if _current == &"run" else 4.45
		if ground_speed < walk_top:
			target = &"walk_aim" if aiming else &"walk"
		elif ground_speed < run_top:
			target = &"run"
		else:
			target = &"sprint"
	var scale := 1.0
	if move_dir.length_squared() < 0.01:
		move_dir = Vector2(0, 1)
	move_dir = move_dir.normalized()
	if DIRECTIONAL_SPEED.has(target):
		_tree.set("parameters/loco_%s/blend_position" % target, move_dir)
		var n: Vector3 = DIRECTIONAL_SPEED[target]
		var w := absf(move_dir.x) + absf(move_dir.y)
		var nominal := (absf(move_dir.y) * (n.x if move_dir.y > 0.0 else n.y) + absf(move_dir.x) * n.z) / w
		scale = clampf(ground_speed / nominal, 0.4, 1.75)
	elif NOMINAL_SPEED.has(target):
		scale = clampf(ground_speed / NOMINAL_SPEED[target], 0.4, 1.75)
	_set_loco(target)
	_tree.set("parameters/loco_speed/scale", scale)
	if _feet:
		var seated := float(_tree.get("parameters/seat/blend_amount")) > 0.01
		_feet.anim_slope = STAIR_ANIM_SLOPE * signf(float(stairs)) if target in [&"stairs_up", &"stairs_up_slow", &"stairs_idle",
			&"stairs_down", &"stairs_down_slow"] else 0.0
		var busy := bool(_tree.get("parameters/use/active")) or bool(_tree.get("parameters/combat/active"))
		var ok := grounded and _airborne_time < 0.1 and _jump_anim == &"" and not seated and not busy \
			and _pose_amount < 0.01 and _detail_level == 0
		# só parado ou andando: correndo o pé fica pouco no chão e a animação já está certa
		_feet.weight_target = (1.0 if ground_speed < 1.9 else clampf((2.6 - ground_speed) / 0.7, 0.0, 1.0)) if ok else 0.0
	_update_look(delta)
	# correndo muito rápido a arma fica mais "solta" (braços acompanham a corrida)
	if _wielded >= 0:
		_hold_target = 0.0 if _relaxed_carry() else (0.55 if target == &"sprint" else 1.0)
	# espada relaxada: parado os braços ficam na pose; andando/correndo um pouco do balanço natural
	# dos braços passa por cima (senão o braço fica "travado" enquanto as pernas andam)
	_carry_target = 0.0
	if _relaxed_carry():
		_carry_target = 1.0 if ground_speed < 0.4 else (0.8 if ground_speed < 2.6 else 0.62)
	_update_lean(ground_speed if grounded else 0.0, delta)


var _jump_wait := 0.0
var _turn_last_yaw := 0.0
var _turn_rate := 0.0


## Escada sob o personagem (v0.7): sentido (1 sobe, -1 desce, 0 fora) e se vai devagar.
func set_stairs(zone: StairZone, dir: int, slow: bool) -> void:
	stairs = dir if zone else 0
	stairs_slow = slow
	if _feet:
		_feet.stair = zone


## Começa a animação de pulo (parado: com preparação; correndo: impulso numa perna só).
func start_jump(running: bool, anticipation := 0.0) -> void:
	_jump_anim = &"jump_run" if running else &"jump"
	_jump_wait = anticipation
	_jump_since = 0.0
	_current = &""
	_set_loco(_jump_anim, true)
	_tree.set("parameters/loco_speed/scale", 1.0)


## Aterrissagem: leve (joelhos absorvem) ou pesada (agacha fundo e apoia a mão no chão).
func play_land(hard: bool) -> void:
	if _dead:
		return
	_jump_anim = &""
	_tree.set("parameters/land_kind/transition_request", "land_hard" if hard else "land")
	_tree.set("parameters/land/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Inclinação procedural: tomba para o lado de dentro da curva e para frente ao acelerar
## (para trás ao frear). Mais forte quanto maior a velocidade.
func _update_lean(speed: float, delta: float) -> void:
	if delta <= 0.0:
		return
	var yaw := global_rotation.y
	var yaw_rate := wrapf(yaw - _last_yaw, -PI, PI) / delta
	_last_yaw = yaw
	var accel := (speed - _last_speed) / delta
	_last_speed = speed
	var target_roll := clampf(yaw_rate * speed * 0.035, -0.22, 0.22) + squeeze * 0.09
	var target_pitch := clampf(-accel * 0.018, -0.12, 0.12)
	# ladeira: tomba o tronco para frente subindo e para trás descendo (só andando)
	if _feet:
		var slope := _feet.ground_normal.dot(-global_basis.z.normalized())
		target_pitch += clampf(slope * 0.9, -0.16, 0.16) * clampf(speed / 2.0, 0.0, 1.0)
	if _current in [&"crouch_walk", &"crouch_idle"]:
		target_roll *= 0.5
	_lean_roll = lerpf(_lean_roll, target_roll, 1.0 - exp(-6.0 * delta))
	_lean_pitch = lerpf(_lean_pitch, target_pitch, 1.0 - exp(-5.0 * delta))
	# inclinação aplicada no modelo, girando em volta dos pés (origem do Visual)
	_model.basis = Basis(Vector3(0, 0, 1), _lean_roll) * Basis(Vector3(1, 0, 0), _lean_pitch) * _model_basis


## Mostra no corpo o que está equipado (mochila, jaqueta, armas guardadas).
func show_equipment(inventory: Inventory) -> void:
	if not is_node_ready():
		await ready
	if _backpack:
		_backpack.visible = inventory.equipped(ItemData.Slot.BACK) != null
	if _jacket:
		var body := inventory.equipped(ItemData.Slot.BODY)
		_jacket.visible = body != null
		if body and not _fixed_tint:
			match body.item_id:
				&"leather_armor":
					tint_jacket(Color(0.62, 0.42, 0.28), 0.0, 0.7)
				&"chainmail":
					tint_jacket(Color(0.7, 0.72, 0.76), 0.75, 0.42)
				_:
					tint_jacket(Color.WHITE)
	if _shirt:
		_shirt.visible = not (_jacket and _jacket.visible)  # coberta pela jaqueta: não desenha
	# cinto, bolsa e braçadeiras vão por cima do gibão: sem ele, ficam guardados
	for g in _gear:
		if g:
			(g as Node3D).visible = _jacket != null and _jacket.visible
	# capa de tecido (simulada) quando equipada
	var cloak := inventory.equipped(ItemData.Slot.CLOAK)
	var cape := get_node_or_null("ClothCape") as ClothCape
	if cloak and cape == null and _skel:
		ClothCape.attach(self, _skel, cape_color)
	elif cloak == null and cape:
		cape.queue_free()
	_refresh_weapons(inventory)


## Mechas do cabelo: troca o material importado pelo de cabelo (fios com recorte, brilho ao
## longo do fio, balanço com vento e movimento).
func _setup_hair_cards() -> void:
	var m := _hair_cards.get_active_material(0) as StandardMaterial3D
	_hair_mat = ShaderMaterial.new()
	_hair_mat.shader = preload("res://shaders/hair_cards.gdshader")
	if m and m.albedo_texture:
		_hair_mat.set_shader_parameter(&"albedo_tex", m.albedo_texture)
	_hair_mat.set_shader_parameter(&"phase", randf() * TAU)
	_hair_cards.set_surface_override_material(0, _hair_mat)
	_hair_cards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Pele: um pouco de brilho de borda (luz atravessando a pele nas bordas: orelha, nariz) — o
## celular não tem dispersão sob a pele, isto imita barato. Olhos molhados (brilho forte).
func _setup_skin() -> void:
	var body := _model.find_child("Body", true, false) as MeshInstance3D
	if body and body.mesh and body.find_blend_shape_by_name(&"blink") >= 0:
		for s in body.mesh.get_surface_count():
			var m := body.get_active_material(s) as StandardMaterial3D
			if m == null:
				continue
			var mm := m.duplicate() as StandardMaterial3D
			mm.rim_enabled = true
			mm.rim = 0.12
			mm.rim_tint = 0.7
			body.set_surface_override_material(s, mm)
	var eyes := _model.find_child("Eyes", true, false) as MeshInstance3D
	if eyes and eyes.mesh:
		for s in eyes.mesh.get_surface_count():
			var m := eyes.get_active_material(s) as StandardMaterial3D
			if m:
				var mm := m.duplicate() as StandardMaterial3D
				mm.roughness = 0.12
				mm.metallic_specular = 0.5
				mm.albedo_color = Color(0.72, 0.71, 0.7)   # branco do olho menos estourado
				eyes.set_surface_override_material(s, mm)


func set_hair_wet(w: float) -> void:
	if _hair_mat:
		_hair_mat.set_shader_parameter(&"wet", w)


## Muda a cor do gibão (armadura de couro, cota de malha, roupa dos aldeões). Branco = original.
## fixed: a cor fica (aldeões) e o equipamento não a troca mais.
func tint_jacket(color: Color, metallic := 0.0, roughness := -1.0, fixed := false) -> void:
	if not is_node_ready():
		await ready
	_fixed_tint = fixed
	if _jacket == null:
		return
	var meshes: Array = _jacket.find_children("*", "MeshInstance3D", true, false)
	if _jacket is MeshInstance3D:
		meshes.append(_jacket)
	for m: MeshInstance3D in meshes:
		for s in m.mesh.get_surface_count():
			var key := "%s:%d" % [m.get_instance_id(), s]
			if not _jacket_mats.has(key):
				_jacket_mats[key] = m.get_active_material(s)
			var base := _jacket_mats[key] as StandardMaterial3D
			if base == null:
				continue
			if color == Color.WHITE and metallic == 0.0 and roughness < 0.0:
				m.set_surface_override_material(s, null)
				continue
			var mat := base.duplicate() as StandardMaterial3D
			mat.albedo_color = base.albedo_color * color
			mat.metallic = metallic
			if roughness >= 0.0:
				mat.roughness = roughness
			m.set_surface_override_material(s, mat)


## Qual arma está na mão (-1 = nenhuma). Reposiciona os modelos e a pose dos braços.
func set_wielded(slot: int, inventory: Inventory) -> void:
	if not is_node_ready():
		await ready
	_wielded = slot
	_hold_target = 1.0 if slot >= 0 or _held_prop != null else 0.0
	if _relaxed_carry():
		_hold_target = 0.0
	if slot < 0 and _held_prop != null:
		_tree.set("parameters/hold_kind/transition_request", "hold_item")
	elif slot == ItemData.Slot.MELEE:
		_tree.set("parameters/hold_kind/transition_request", "block" if _guard else "hold_sword")
	elif slot == ItemData.Slot.SIDEARM:
		_tree.set("parameters/hold_kind/transition_request", "aim_pistol" if _aim else "hold_pistol")
	elif slot == ItemData.Slot.RANGED:
		_tree.set("parameters/hold_kind/transition_request", "aim_bow" if _aim else "hold_bow")
	_refresh_weapons(inventory)


## Mirar: arma sobe para a linha dos olhos (pose de mira) ou volta para a posição de pronto.
var _aim := false


func set_aim(on: bool) -> void:
	_aim = on
	if _wielded == ItemData.Slot.SIDEARM:
		_tree.set("parameters/hold_kind/transition_request", "aim_pistol" if on else "hold_pistol")
	elif _wielded == ItemData.Slot.RANGED:
		_tree.set("parameters/hold_kind/transition_request", "aim_bow" if on else "hold_bow")


## Arma na mão (espada, arco, pistola...): as posturas de clima não entram.
func is_wielding() -> bool:
	return _wielded >= 0


func is_aiming() -> bool:
	return _aim


## Defesa: escudo alto (só tronco e braços; dá para andar defendendo).
var _guard := false


func set_guard(on: bool) -> void:
	_guard = on
	_update_carry()
	if _wielded == ItemData.Slot.MELEE:
		_tree.set("parameters/hold_kind/transition_request", "block" if on else "hold_sword")


## Perigo por perto / lutando: espada em guarda. Sem perigo: espada solta ao lado do corpo.
func set_combat_ready(on: bool) -> void:
	if on == combat_ready:
		return
	combat_ready = on
	_update_carry()


func _relaxed_carry() -> bool:
	return _wielded == ItemData.Slot.MELEE and not combat_ready and not _guard and _anim != null \
		and _anim.has_animation(&"carry_sword")


func _update_carry() -> void:
	if _wielded != ItemData.Slot.MELEE:
		return
	_hold_target = 0.0 if _relaxed_carry() else 1.0
	if not _relaxed_carry():
		_carry_target = 0.0


## Golpe, esquiva ou reação de corpo inteiro. Devolve a duração (s) já com a velocidade.
func play_combat(anim_name: StringName, speed := 1.0) -> float:
	if face:
		# golpe/defesa: esforço; levar golpe: dor
		if anim_name in [&"hit_light", &"hit_heavy", &"sw_stagger", &"sw_block_hit"]:
			face.express(&"pain", 1.0 if anim_name == &"hit_heavy" else 0.75, 0.6)
		elif anim_name not in [&"dodge_roll", &"dodge_back"]:
			face.express(&"effort", 0.95, 0.45)
	if _dead or not _anim.has_animation(anim_name):
		return 0.0
	_tree.set("parameters/combat_speed/scale", speed)
	_tree.set("parameters/combat_kind/transition_request", String(anim_name))
	_tree.set("parameters/combat/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_combat_anim = anim_name
	return _anim.get_animation(anim_name).length / speed


var _combat_anim: StringName = &""


func stop_combat() -> void:
	_tree.set("parameters/combat/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


func is_in_combat_anim() -> bool:
	return bool(_tree.get("parameters/combat/active"))


func combat_animation() -> StringName:
	return _combat_anim if is_in_combat_anim() else &""


## Montado a cavalo: pose do cavaleiro conforme o andamento (0 passo, 1 trote, 2 meio-galope,
## 3 galope em pé nos estribos) e um sobe-e-desce do trote "postado" (procedural).
func set_riding_horse(on: bool) -> void:
	_tree.set("parameters/seat_kind/transition_request", "horse" if on else "drive")
	set_driving(on)
	if not on:
		_model.position.y = 0.0


func set_horse_gait(gait: float, post := 0.0, lean := 0.0) -> void:
	_tree.set("parameters/horse_space/blend_position", clampf(gait, 0.0, 3.0))
	_model.basis = Basis(Vector3(0, 0, 1), lean) * _model_basis
	_model.position.y = post


## Golpe, disparo ou recarga (só tronco e braços; as pernas continuam).
func play_action(action: StringName) -> void:
	if _dead:
		return
	_tree.set("parameters/action_kind/transition_request", String(action))
	_tree.set("parameters/action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Animação de corpo inteiro (beber, comer, pegar). Mostra o item na mão direita entre
## show_from e show_until (segundos). Devolve a duração da animação.
func play_use(anim_name: StringName, item: ItemData = null, show_from := 0.0, show_until := -1.0) -> float:
	if _dead or not _anim.has_animation(anim_name):
		return 0.0
	var length := _anim.get_animation(anim_name).length
	# subir/descer de montaria: o corpo é posto direto no assento, então a animação entra sem
	# mistura (senão aparece um instante "em pé em cima da sela")
	var use_node := (_tree.tree_root as AnimationNodeBlendTree).get_node("use") as AnimationNodeOneShot
	# começando de uma pose sentada/deitada (o 1º quadro é a própria pose): entra sem mistura,
	# senão aparece meio corpo em pé por um instante
	var from_pose := anim_name in [&"stand_up", &"get_up", &"sit_drink", &"sit_eat", &"sit_wipe_mouth"]
	use_node.fadein_time = 0.0 if (anim_name in SNAP_USES or from_pose) else 0.2
	use_node.fadeout_time = 0.08 if anim_name in SNAP_USES else 0.3
	_tree.set("parameters/use_kind/transition_request", String(anim_name))
	_tree.set("parameters/use/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_use_name = anim_name
	if _prop:
		_prop.queue_free()
		_prop = null
	var hand := _sockets.get("Socket_Hand_R") as Node3D
	if item and hand:
		_prop = _make_prop(item)
		hand.add_child(_prop)
		_use_time = 0.0
		_prop_show_at = show_from
		_prop_hide_at = length - 0.15 if show_until < 0.0 else show_until
		_prop.visible = false
	return length


## Segurando um item consumível na mão (antes de decidir consumir ou guardar).
var _held_prop: Node3D
var _quiver: Node3D


## Posição da cabeça (olhos) no mundo.
func head_position() -> Vector3:
	if _skel == null:
		return global_position + Vector3.UP * 1.62
	var hb := _skel.find_bone("head")
	if hb < 0:
		return global_position + Vector3.UP * 1.62
	return _skel.global_transform * _skel.get_bone_global_pose(hb).origin + Vector3.UP * 0.07


func hand_socket(side: String) -> Node3D:
	return _sockets.get("Socket_Hand_" + side) as Node3D


func set_holding(item: ItemData) -> void:
	if _held_prop:
		_held_prop.queue_free()
		_held_prop = null
	if item == null:
		if _wielded < 0:
			_hold_target = 0.0
		return
	var hand := _sockets.get("Socket_Hand_R") as Node3D
	if hand:
		_held_prop = _make_prop(item)
		hand.add_child(_held_prop)
	_tree.set("parameters/hold_kind/transition_request", "hold_item")
	_hold_target = 1.0


func is_holding() -> bool:
	return _held_prop != null


## Sentado dirigindo (pose do motorista) e quanto o volante está virado (-1..1).
func set_driving(on: bool) -> void:
	_tree.set("parameters/seat/blend_amount", 1.0 if on else 0.0)
	if on:
		_hold_target = 0.0
		_model.basis = _model_basis


## Montado no dragão (true) ou no carro (false) quando sentado.
func set_riding(on: bool) -> void:
	_tree.set("parameters/seat_kind/transition_request", "ride" if on else "drive")
	set_driving(on)


func set_ride_lean(amount: float) -> void:
	_tree.set("parameters/ride_space/blend_position", clampf(amount, -1.0, 1.0))


func set_drive_steer(amount: float) -> void:
	_tree.set("parameters/drive_space/blend_position", clampf(amount, -1.0, 1.0))


func is_driving() -> bool:
	return float(_tree.get("parameters/seat/blend_amount")) > 0.5


func is_using() -> bool:
	return bool(_tree.get("parameters/use/active"))


var _use_name := &""


func current_use() -> StringName:
	return _use_name if is_using() else &""


## Interrompe um gesto (o jogador começou a andar): sai suavemente.
func cancel_use() -> void:
	_tree.set("parameters/use/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


# ---------------------------------------------------------------- poses, objetos nas mãos e ferramentas

## Cor da capa (o jogo pode tingir para guardas, viajantes...).
var cape_color := Color(0.24, 0.3, 0.22)
var _pose: StringName = &""
var _pose_amount := 0.0
var _pose_rate := 5.0
var _tool: Node3D
var _tool_kind := &""


## Pose de corpo inteiro em laço (sitting, lying, sweeping...). "" volta para a locomoção.
## instant: entra/sai sem mistura (quando um uso de corpo inteiro está tocando por cima).
func set_pose(pose_name: StringName, instant := false) -> void:
	if pose_name != &"" and not _anim.has_animation(pose_name):
		return
	if pose_name != &"":
		_tree.set("parameters/pose_kind/transition_request", String(pose_name))
	_pose = pose_name
	_pose_rate = 60.0 if instant else 4.0
	if pose_name != &"" and _look and pose_name == &"lie_idle":
		_look_want = 0.0


## 0: tudo; 1: sem IK dos pés e sem olhar (longe); 2: animação a meia taxa (bem longe).
var _detail_level := 0
var _half_t := 0.0


func set_detail(level: int) -> void:
	_detail_level = level
	# longe (> 22 m): olhos somem (2 chamadas de desenho a menos por pessoa, invisíveis dali) e
	# ninguém projeta sombra (a sombra do sol no celular só vai até 16-28 m)
	if _model:
		var eyes := _model.find_child("Eyes", true, false) as Node3D
		if eyes:
			eyes.visible = level == 0
		for g: GeometryInstance3D in _model.find_children("*", "GeometryInstance3D", true, false):
			if g.name in ["Eyes", "Holster"]:
				continue
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if level == 0 \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if face:
		face.set_active(level == 0)
	if _look:
		_look.active = level == 0
	if _tree:
		_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if level >= 1 \
			else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE


func current_pose() -> StringName:
	return _pose


func pose_amount() -> float:
	return _pose_amount


## Carregando algo com o tronco (bandeja, caixa, pano na cabeça). "" solta.
func set_carry_pose(hold_name: StringName) -> void:
	if hold_name == &"":
		if _wielded < 0 and _held_prop == null:
			_hold_target = 0.0
		return
	if not _anim.has_animation(hold_name):
		return
	_tree.set("parameters/hold_kind/transition_request", String(hold_name))
	_hold_target = 1.0


## Duração de uma animação (0 se não existir).
func anim_length(anim_name: StringName) -> float:
	return _anim.get_animation(anim_name).length if _anim and _anim.has_animation(anim_name) else 0.0


## Prende um objeto do mundo na mão mantendo a posição atual (sem pular): quem chama garante que a
## mão está no objeto naquele instante (eventos das animações).
func grab(node: Node3D, side := "R") -> void:
	var hand := hand_socket(side)
	if hand and node:
		node.reparent(hand, true)


## Solta o objeto da mão em outro pai; se `to` for dado, ele assenta ali suavemente.
func release(node: Node3D, parent: Node, to := Transform3D(), settle := 0.18) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.reparent(parent, true)
	if to != Transform3D() and settle > 0.0:
		var tw := node.create_tween().set_trans(Tween.TRANS_SINE)
		tw.tween_property(node, "global_transform", to, settle)
	elif to != Transform3D():
		node.global_transform = to


## Ferramenta nas mãos acompanhando a animação: vassoura (entre as duas mãos, até o chão), pano,
## concha, tabuinha, alaúde e bandeja (sempre nivelada sobre a mão esquerda).
func set_tool(kind: StringName) -> void:
	if kind == _tool_kind:
		return
	if _tool:
		_tool.queue_free()
		_tool = null
	_tool_kind = kind
	tool_option = &""
	tool_target = Vector3.INF
	if kind == &"":
		return
	_tool = Props.tool_mesh(kind)
	add_child(_tool)
	_update_tool()


## Variação de como a ferramenta é segurada ("left": espeto só na mão esquerda).
var tool_option := &""
## Ponto no mundo para onde a ferramenta aponta (o espeto mira o fogo). INF = só as mãos.
var tool_target := Vector3.INF
## Mapa de caça abrindo (0 = dobrado, 1 = aberto).
var tool_open := 1.0


func tool_node() -> Node3D:
	return _tool


## Para onde os dedos da mão apontam (do punho ao dedo médio), no mundo.
func _finger_dir(side: String) -> Vector3:
	if _skel == null:
		return -global_basis.z
	var w := _skel.find_bone("wrist." + side)
	var f := _skel.find_bone("finger3-1." + side)
	if w < 0 or f < 0:
		return -global_basis.z
	var a := _skel.global_transform * _skel.get_bone_global_pose(w).origin
	var b := _skel.global_transform * _skel.get_bone_global_pose(f).origin
	return (b - a).normalized() if a.distance_to(b) > 0.001 else -global_basis.z


func _update_tool() -> void:
	var r := hand_socket("R")
	var l := hand_socket("L")
	if r == null or l == null:
		return
	var rp := r.global_position
	var lp := l.global_position
	var fwd := -global_basis.z
	match _tool_kind:
		&"hunting_map":
			# pergaminho aberto ENTRE as mãos: a largura acompanha a distância entre elas, então cada
			# mão segura uma borda (antes o papel era mais largo e as mãos ficavam no meio dele);
			# um pouco acima dos punhos, virado para os olhos (tool_target = olhos)
			var span := (rp - lp)
			var hand_d := span.length()
			var xr := span / hand_d if hand_d > 0.05 else global_basis.x
			var center := (lp + rp) * 0.5 + Vector3.UP * 0.07
			var to_eye := (tool_target - center) if tool_target != Vector3.INF else (Vector3.UP * 0.6 - fwd * 0.3)
			var zn := to_eye.normalized()
			xr = (xr - zn * xr.dot(zn)).normalized()
			var yn := zn.cross(xr)
			var k := clampf((hand_d + 0.05) / 0.64, 0.45, 1.0)
			var kx := k * lerpf(0.22, 1.0, clampf(tool_open, 0.0, 1.0))
			_tool.global_transform = Transform3D(Basis(xr * kx, yn * k, zn), center)
		&"broom":
			# cabo passa pelas duas mãos e vai até o chão
			var axis := (lp - rp).normalized()
			_tool.global_transform = Transform3D(Basis.looking_at(axis, fwd), rp - axis * 1.0)
		&"lute":
			var axis := (lp - rp).normalized()
			_tool.global_transform = Transform3D(Basis.looking_at(axis, -fwd), rp + (lp - rp) * 0.18)
		&"tray":
			_tool.global_transform = Transform3D(global_basis, lp + Vector3.UP * 0.035 + (rp - lp) * 0.35 * Vector3(1, 0, 1))
		&"slate":
			_tool.global_transform = Transform3D(Basis.looking_at(-fwd + Vector3.UP * 1.2, Vector3.UP), lp + Vector3.UP * 0.02)
		&"ladle":
			# concha em pé dentro do caldeirão
			_tool.global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y), rp)
		&"roast_stick":
			if tool_option == &"left":
				# só na esquerda, atravessado na frente do corpo (antes de espetar a carne)
				var across := (-global_basis.x * 0.8 + fwd * 0.6).normalized()
				_tool.global_transform = Transform3D(Basis.looking_at(across, Vector3.UP), lp - across * 0.35)
			else:
				# entre as duas mãos, da direita (atrás) para a esquerda (à frente) e além; com um
				# alvo (o fogo), o espeto aponta para ele e a carne fica bem em cima das chamas
				var axis := (lp - rp).normalized()
				var reach := 0.95
				if tool_target != Vector3.INF:
					var to_t := tool_target - rp
					axis = to_t.normalized()
					reach = clampf(to_t.length() + 0.1, 0.5, 1.12)
				var up := Vector3.UP if absf(axis.y) < 0.95 else fwd
				_tool.global_transform = Transform3D(Basis.looking_at(axis, up), rp - axis * 0.1)
				var meat := _tool.get_node_or_null("Meat") as Node3D
				if meat:
					meat.position.z = -reach
		_:
			# na mão direita: colher/jarra apontam para onde os dedos apontam; martelo atravessa a palma
			var fingers := _finger_dir("R")
			var thumb := r.global_basis.y.normalized()
			if absf(fingers.dot(thumb)) > 0.95:
				thumb = Vector3.UP
			var b := Basis.looking_at(thumb, fingers) if _tool_kind in [&"hammer", &"crate", &"knife", &"fishing_rod"] else Basis.looking_at(fingers, thumb)
			if _tool_kind == &"crate":
				b = Basis(Vector3.UP, global_rotation.y)
				rp = (rp + lp) * 0.5 + Vector3.DOWN * 0.02 + fwd * 0.02
			_tool.global_transform = Transform3D(b, rp)


## Modelo do item segurado na mão (o eixo +Y da mão é o do polegar: o item fica "em pé").
func _make_prop(d: ItemData) -> Node3D:
	if d.model:
		var m := d.model.instantiate() as Node3D
		for g in m.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return m
	var mi := MeshInstance3D.new()
	var size := d.world_size
	match d.world_shape:
		ItemData.WorldShape.CYLINDER:
			var c := CylinderMesh.new()
			c.top_radius = size.x * 0.5
			c.bottom_radius = size.x * 0.5
			c.height = size.y
			c.radial_segments = 10
			mi.mesh = c
		_:
			var b := BoxMesh.new()
			b.size = Vector3(minf(size.x, 0.1), minf(size.y, 0.16), minf(size.z, 0.1))
			mi.mesh = b
	var mat := StandardMaterial3D.new()
	mat.albedo_color = d.world_color
	mat.roughness = 0.6
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, 0.02, -0.02)
	return mi


func muzzle_flash() -> void:
	var weapon: Node3D = _weapon_nodes.get(ItemData.Slot.SIDEARM)
	if weapon == null:
		return
	var flash := weapon.get_node_or_null("Flash") as Node3D
	if flash == null:
		return
	flash.visible = true
	_flash_timer = 0.05


## Luz + brilho do disparo, criados uma vez junto com a arma e reaproveitados.
func _attach_flash(weapon: Node3D) -> void:
	var muzzle := weapon.find_child("Muzzle", true, false) as Node3D
	var flash := Node3D.new()
	flash.name = "Flash"
	flash.visible = false
	weapon.add_child(flash)
	if muzzle:
		flash.position = weapon.to_local(muzzle.global_position)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.45)
	light.light_energy = 3.0
	light.omni_range = 4.0
	light.shadow_enabled = false
	flash.add_child(light)
	var mesh := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.12, 0.12)
	mesh.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.85, 0.5, 0.9)
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.add_child(mesh)


func play_death() -> void:
	_dead = true
	_hold_target = 0.0
	if _model:
		_model.basis = _model_basis
	_tree.set("parameters/use/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	_tree.set("parameters/loco_speed/scale", 1.0)
	_set_loco(&"death")


## Longe da câmera: para de calcular a animação (economia de CPU no celular).
func set_anim_active(on: bool) -> void:
	if _tree and _tree.active != on:
		_tree.active = on


func current_animation() -> StringName:
	return _current


func weapon_node(slot: int) -> Node3D:
	return _weapon_nodes.get(slot)


# ---------------------------------------------------------------- interno

func _set_loco(anim_name: StringName, force := false) -> void:
	if anim_name == _current and not force:
		return
	_current = anim_name
	_tree.set("parameters/loco/transition_request", String(anim_name))


func _refresh_weapons(inventory: Inventory) -> void:
	for slot in [ItemData.Slot.MELEE, ItemData.Slot.SIDEARM, ItemData.Slot.SHIELD, ItemData.Slot.RANGED]:
		var stack := inventory.equipped(slot)
		var id: StringName = stack.item_id if stack else &""
		if _weapon_ids.get(slot, &"") != id:
			if _weapon_nodes.has(slot):
				(_weapon_nodes[slot] as Node).queue_free()
				_weapon_nodes.erase(slot)
			_weapon_ids[slot] = id
			var d := stack.data() if stack else null
			if d and d.model:
				var w := d.model.instantiate() as Node3D
				add_child(w)
				for g in w.find_children("*", "GeometryInstance3D", true, false):
					(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if d.weapon_kind == ItemData.WeaponKind.PISTOL:
					_attach_flash(w)
				elif d.weapon_kind == ItemData.WeaponKind.BOW:
					w.set_script(load("res://scripts/combat/bow_visual.gd"))
				_weapon_nodes[slot] = w
		if not _weapon_nodes.has(slot):
			continue
		var socket := "Socket_Hand_R"
		if slot == ItemData.Slot.RANGED:
			socket = "Socket_Hand_L" if _wielded == ItemData.Slot.RANGED else "Socket_Back_Bow"
		elif slot == ItemData.Slot.SHIELD:
			socket = "Socket_Shield" if _wielded == ItemData.Slot.MELEE else "Socket_Back_Shield"
		elif slot != _wielded:
			if slot == ItemData.Slot.SIDEARM:
				socket = "Socket_Holster"
			else:
				socket = "Socket_Hip_L"
		var node := _weapon_nodes[slot] as Node3D
		if _sockets.get(socket) and node.get_parent() != _sockets[socket]:
			node.reparent(_sockets[socket], false)
		node.transform = Transform3D.IDENTITY
	if _holster:
		_holster.visible = inventory.equipped(ItemData.Slot.SIDEARM) != null
	# aljava no quadril enquanto tiver o arco
	var has_bow := inventory.equipped(ItemData.Slot.RANGED) != null
	if has_bow and _quiver == null and _sockets.get("Socket_Quiver"):
		_quiver = (load("res://assets/models/weapons/quiver.glb") as PackedScene).instantiate() as Node3D
		(_sockets["Socket_Quiver"] as Node3D).add_child(_quiver)
		for g in _quiver.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _quiver:
		_quiver.visible = has_bow


func _build_tree() -> void:
	var bt := AnimationNodeBlendTree.new()
	var loco := _transition(bt, "loco", LOCO, blend_time)
	var speed := AnimationNodeTimeScale.new()
	bt.add_node("loco_speed", speed)
	bt.connect_node("loco_speed", 0, "loco")
	# espada solta (só braços) por cima da locomoção
	var carry := AnimationNodeBlend2.new()
	_filter(carry, ARM_BONES)
	bt.add_node("carry", carry)
	bt.connect_node("carry", 0, "loco_speed")
	var carry_anim := AnimationNodeAnimation.new()
	carry_anim.animation = &"carry_sword" if _anim.has_animation(&"carry_sword") else &"hold_sword"
	bt.add_node("carry_anim", carry_anim)
	bt.connect_node("carry", 1, "carry_anim")
	_transition(bt, "hold_kind", HOLDS, 0.15)
	var hold := AnimationNodeBlend2.new()
	_filter(hold, UPPER_BONES)
	bt.add_node("hold", hold)
	bt.connect_node("hold", 0, "carry")
	bt.connect_node("hold", 1, "hold_kind")
	_transition(bt, "action_kind", ACTIONS, 0.0)
	var action := AnimationNodeOneShot.new()
	action.fadein_time = 0.06
	action.fadeout_time = 0.18
	_filter(action, UPPER_BONES + ACTION_BONES)
	bt.add_node("action", action)
	bt.connect_node("action", 0, "hold")
	bt.connect_node("action", 1, "action_kind")
	_transition(bt, "land_kind", LANDS, 0.0)
	var land := AnimationNodeOneShot.new()
	land.fadein_time = 0.04
	land.fadeout_time = 0.15
	bt.add_node("land", land)
	bt.connect_node("land", 0, "action")
	bt.connect_node("land", 1, "land_kind")
	_transition(bt, "combat_kind", COMBAT, 0.0)
	var cspeed := AnimationNodeTimeScale.new()
	bt.add_node("combat_speed", cspeed)
	bt.connect_node("combat_speed", 0, "combat_kind")
	var combat := AnimationNodeOneShot.new()
	combat.fadein_time = 0.05
	combat.fadeout_time = 0.14
	bt.add_node("combat", combat)
	bt.connect_node("combat", 0, "land")
	bt.connect_node("combat", 1, "combat_speed")
	# sentado no carro: mistura de 3 poses pelo esterço (mãos acompanham o volante)
	var drive := AnimationNodeBlendSpace1D.new()
	drive.min_space = -1.0
	drive.max_space = 1.0
	for pair in [[&"drive_left", -1.0], [&"drive", 0.0], [&"drive_right", 1.0]]:
		if _anim.has_animation(pair[0]):
			var a := AnimationNodeAnimation.new()
			a.animation = pair[0]
			drive.add_blend_point(a, pair[1], -1, String(pair[0]))
	bt.add_node("drive_space", drive)
	# montado no dragão: sentado de pernas abertas, inclina o corpo para dentro das curvas
	var ride := AnimationNodeBlendSpace1D.new()
	ride.min_space = -1.0
	ride.max_space = 1.0
	for pair in [[&"ride_left", -1.0], [&"ride", 0.0], [&"ride_right", 1.0]]:
		if _anim.has_animation(pair[0]):
			var a := AnimationNodeAnimation.new()
			a.animation = pair[0]
			ride.add_blend_point(a, pair[1], -1, String(pair[0]))
	bt.add_node("ride_space", ride)
	# a cavalo: pose do cavaleiro pelo andamento
	var horse := AnimationNodeBlendSpace1D.new()
	horse.min_space = 0.0
	horse.max_space = 3.0
	for pair in [[&"horse_ride", 0.0], [&"horse_trot", 1.0], [&"horse_canter", 2.0], [&"horse_gallop", 3.0]]:
		if _anim.has_animation(pair[0]):
			var a := AnimationNodeAnimation.new()
			a.animation = pair[0]
			horse.add_blend_point(a, pair[1], -1, String(pair[0]))
	bt.add_node("horse_space", horse)
	var seat_kind := AnimationNodeTransition.new()
	seat_kind.xfade_time = 0.0
	seat_kind.add_input("drive")
	seat_kind.add_input("ride")
	seat_kind.add_input("horse")
	bt.add_node("seat_kind", seat_kind)
	bt.connect_node("seat_kind", 0, "drive_space")
	bt.connect_node("seat_kind", 1, "ride_space")
	bt.connect_node("seat_kind", 2, "horse_space")
	var seat := AnimationNodeBlend2.new()
	bt.add_node("seat", seat)
	bt.connect_node("seat", 0, "combat")
	bt.connect_node("seat", 1, "seat_kind")
	# poses em laço (sentado, deitado, varrendo...) por cima de tudo, menos dos usos
	var pose_kind := _transition(bt, "pose_kind", POSES, 0.35)
	var _unused_pk := pose_kind
	var pose := AnimationNodeBlend2.new()
	bt.add_node("pose", pose)
	bt.connect_node("pose", 0, "seat")
	bt.connect_node("pose", 1, "pose_kind")
	_transition(bt, "use_kind", USES, 0.0)
	var use := AnimationNodeOneShot.new()
	use.fadein_time = 0.2
	use.fadeout_time = 0.3
	bt.add_node("use", use)
	bt.connect_node("use", 0, "pose")
	bt.connect_node("use", 1, "use_kind")
	bt.connect_node("output", 0, "use")
	_tree = AnimationTree.new()
	_tree.name = "AnimationTree"
	_tree.tree_root = bt
	_anim.get_parent().add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_anim)
	_tree.active = true
	_tree.set("parameters/hold/blend_amount", 0.0)
	_tree.set("parameters/carry/blend_amount", 0.0)
	_tree.set("parameters/loco_speed/scale", 1.0)
	_tree.set("parameters/seat/blend_amount", 0.0)
	_tree.set("parameters/pose/blend_amount", 0.0)
	var _unused := loco
	_tree.set("parameters/combat_speed/scale", 1.0)


func _transition(bt: AnimationNodeBlendTree, node_name: String, anims: Array[StringName], xfade: float) -> AnimationNodeTransition:
	var t := AnimationNodeTransition.new()
	t.xfade_time = xfade
	t.allow_transition_to_self = node_name == "loco"
	for anim_name in anims:
		t.add_input(String(anim_name))
	bt.add_node(node_name, t)
	for i in anims.size():
		var n := "%s_%s" % [node_name, anims[i]]
		if node_name == "loco" and BLEND_SPACES.has(anims[i]):
			bt.add_node(n, _blend_space(BLEND_SPACES[anims[i]]))
		else:
			var a := AnimationNodeAnimation.new()
			a.animation = anims[i]
			bt.add_node(n, a)
		bt.connect_node(node_name, i, n)
	return t


func _blend_space(points: Dictionary) -> AnimationNodeBlendSpace2D:
	var bs := AnimationNodeBlendSpace2D.new()
	bs.min_space = Vector2(-1, -1)
	bs.max_space = Vector2(1, 1)
	for anim_name in points:
		if not _anim.has_animation(anim_name):
			continue
		var a := AnimationNodeAnimation.new()
		a.animation = anim_name
		bs.add_blend_point(a, points[anim_name], -1, String(anim_name))
	bs.sync = true  # ciclos sincronizados: as pernas não "embaralham" na mistura
	return bs


## Liga o filtro só nos ossos do tronco/braços (as pernas continuam com a locomoção).
func _filter(node: AnimationNode, prefixes: Array) -> void:
	node.filter_enabled = true
	var anim := _anim.get_animation(&"hold_melee")
	for i in anim.get_track_count():
		var path := anim.track_get_path(i)
		var bone := path.get_concatenated_subnames()
		for prefix in prefixes:
			if bone.begins_with(prefix):
				node.set_filter_path(path, true)
				break
