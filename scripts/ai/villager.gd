class_name Villager
extends CharacterBody3D
## Morador das vilas com rotina pelo relógio do mundo (WorldTime):
## - 6h sai de casa; 7h–12h e 13h–18h trabalha (ferreiro martelando na bigorna, lenhador
##   rachando lenha, agricultor agachado na roça, cozinheira mexendo o caldeirão, pescador no
##   píer); ao meio-dia e no fim da tarde junta gente na praça para conversar; às 21h volta para
##   casa (entra pela porta e some). Taverneiro e fregueses ficam na taverna até tarde.
## - Crianças correm brincando de pega-pega na praça durante o dia.
## - Vendedores ficam na banca de dia; guardas vigiam o portão ou patrulham, de dia e de noite.
## - Pescadores pescam de verdade nos píeres e nos pontos de pesca: arremessam, esperam,
##   brigam com o peixe e mostram a captura; comentam quando o jogador tira um peixe bom.
## - "Conversar" dá uma dica, um boato ou um comentário da hora/clima.
## Longe do jogador dorme (sem física nem animação).

const LINES := [
	"Traíra come de tudo, mas cuidado com os dentes: sem empate de aço ela corta a linha.",
	"O tucunaré ataca isca artificial de manhã cedo e no fim da tarde. No meio do dia ele some.",
	"Dizem que no Poço Fundo do rio mora um jaú do tamanho de um homem. Só sai à noite.",
	"Leve gelo de sobra. Peixe fora do gelo estraga em poucas horas nesse calor.",
	"Tilápia é bicho de lagoa parada. Massa de pão no anzol pequeno e paciência.",
	"Na serra a água é gelada e tem truta. Colherzinha giratória funciona que é uma beleza.",
	"Depois de chuva forte a água fica barrenta e o peixe de couro come melhor.",
	"Dourado é briga boa: pula, corre, e se a fricção estiver travada, arrebenta tudo.",
	"Na peixaria do porto pagam mais pelo peixe do mar. Robalo então, nem se fala.",
	"Peixe abaixo da medida a peixaria não compra. Solta que ele cresce.",
	"Pintado gosta de poço fundo e de isca grande, de noite.",
	"Lambari serve de isca viva. Tucunaré e traíra não resistem.",
	"Não pare a caminhonete na beira do barranco molhado. Atola que é uma beleza.",
	"Vento forte deixa a boia dançando. Põe mais chumbo e espera.",
	"No mural da cidade sempre tem restaurante encomendando peixe fresco. Paga melhor que a banca.",
	"Tem torneio de pesca dia sim, dia não. Inscrição barata e prêmio bom.",
	"Cachoeira grande tem poço embaixo. É lá que o peixe grande se esconde.",
]

enum Role { WANDER, SHOPKEEPER, GUARD, WORKER, CHILD, ESCORT }

@export var role := Role.WANDER
@export var job := ""
@export var jacket_tint := Color(1, 1, 1)
@export var wander_radius := 18.0
@export var walk_speed := 1.25
@export var waypoints := PackedVector3Array()
@export var face_yaw := 0.0
@export var indoor := false
@export var max_health := 100.0
## Semente da aparência (mesmo morador = mesmo rosto) e estilo da região (pele, cabelo).
@export var look_seed := 0
@export var region_style := ""

var health := 100.0
var look: NpcLook
var settlement: Node3D
var duel: Node3D            # inimigo em luta (bandido, lobo)
var follow: Node3D          # escolta/viajante: segue este nó (caravana)
var follow_offset := Vector3.ZERO

var _home := Vector3.ZERO
var _target := Vector3.ZERO
var _wait := 0.0
var _stuck := 0.0
var _last_pos := Vector3.ZERO
var _visual: Node3D
var _anim: SurvivorAnimator
var _player: Node3D
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _asleep := false
var _inv := Inventory.new()
var _going_home := false
var _act_t := 0.0
var _flee_t := 0.0
var _flee_from := Vector3.ZERO
var _think := 0.0
var _attack_t := 0.0
var _dead := false
var _crouch := false
var _run := false
## Identidade: nome, porta de casa, amigos (índices de outros moradores da mesma vila).
var resident_name := ""
var resident_index := -1
var home_door := Vector3.INF
## Reação ao perigo (v0.9): susto, abrigo em casa, encolher, fugir, alívio, curiosidade.
var alarm: NpcAlarm
var _surprise_ms := 0
var friends: Array = []
var _service: TavernService
var _inn: InnService
var _home_life: HomeLife
var _greet_rep_ms := 0
var _greeted := {}            # id -> hora do jogo (não cumprimenta a mesma pessoa toda hora)
var _weather_t := 0.0
var _warm_spot := Vector3.INF
var _warm_t := 0.0
var _detail := -1
## Guiado por um "cérebro" de lugar (garçom, freguês, família): o caminho já desvia das mesas,
## então não usa o desvio automático de obstáculo (ele empurrava para longe do balcão/mesa).
var _brain_t := 0.0
var _shopping: Node3D
var _bag_t := 0.0
var _stall_closed := false
var _job_pose := &""

const FIRST_NAMES := ["Aldo", "Bento", "Brás", "Caio", "Davi", "Elias", "Fábio", "Gaspar", "Heitor", "Ivo", "Joaquim",
	"Lauro", "Martim", "Nuno", "Otávio", "Pero", "Rui", "Silvério", "Tomé", "Vasco", "Ana", "Beatriz", "Brites",
	"Catarina", "Dulce", "Elvira", "Filipa", "Graça", "Inês", "Joana", "Leonor", "Marta", "Rosa", "Teresa", "Violante"]


func _ready() -> void:
	add_to_group("villagers")
	Events.fish_caught.connect(_on_player_catch)
	collision_mask |= 256          # objetos soltos: esbarra e empurra
	if role in [Role.GUARD, Role.ESCORT]:
		add_to_group("guards")
	collision_layer = 64 | 4
	collision_mask = 1 | 64
	health = max_health
	_home = global_position
	_target = _home
	_wait = randf_range(0.5, 6.0)
	_visual = $Visual
	_anim = _visual as SurvivorAnimator
	_visual.rotation.y = face_yaw if role != Role.WANDER else randf() * TAU
	_anim.tint_jacket(jacket_tint, 0.0, -1.0, true)
	_apply_quality(GameSettings.quality)
	Events.quality_changed.connect(_apply_quality)
	_inv.base_capacity = 99.0
	if role in [Role.GUARD, Role.ESCORT]:
		for id in [&"jacket", &"sword", &"shield"]:
			_inv.add_item(id)
			_inv.equip(_inv.index_of(id))
		_anim.tint_jacket(Color(0.62, 0.66, 0.72), 0.65, 0.45, true)
	elif job in ["smith", "wood"]:
		_inv.add_item(&"jacket")
		_inv.equip(0)
		_inv.add_item(&"axe")
		_inv.equip(_inv.index_of(&"axe"))
	else:
		_inv.add_item(&"jacket")
		_inv.equip(0)
	if region_style == "snow" and role != Role.CHILD and job not in ["waiter", "innkeeper", "cook"]:
		# no frio: capa de lã por cima (balança com o vento) e roupa mais grossa e escura
		_inv.add_item(&"cloak")
		_inv.equip(_inv.index_of(&"cloak"))
		var capes: Array = [Color(0.3, 0.22, 0.16), Color(0.22, 0.25, 0.3), Color(0.42, 0.14, 0.1), Color(0.3, 0.32, 0.26),
			Color(0.5, 0.46, 0.4)]
		_anim.cape_color = capes[absi(look_seed + get_instance_id()) % capes.size()]
		if role not in [Role.GUARD, Role.ESCORT]:
			_anim.tint_jacket(jacket_tint * Color(0.72, 0.68, 0.64), 0.0, -1.0, true)
	_anim.show_equipment(_inv)
	_apply_look()
	# cada um anda no seu passo (idosos mais devagar)
	if role != Role.CHILD:
		walk_speed *= randf_range(0.82, 1.14) * (1.0 - (look.age if look else 0.3) * 0.18)
	collision_mask |= 128     # esbarra em cadeiras e móveis
	resident_name = FIRST_NAMES[absi(look_seed if look_seed != 0 else get_instance_id()) % FIRST_NAMES.size()]
	if job == "porter":
		walk_speed *= 0.85     # carregando peso
	call_deferred("_find_services")
	if role not in [Role.GUARD, Role.ESCORT]:
		alarm = NpcAlarm.new(self)
		Events.hit_landed.connect(_on_hit_landed)
	if role == Role.CHILD:
		_visual.scale = Vector3.ONE * 0.64
		walk_speed = 2.6
		var cs := $CollisionShape3D as CollisionShape3D
		var cap := (cs.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
		cap.radius = 0.22
		cap.height = 1.15
		cs.shape = cap
		cs.position.y = 0.58


func _apply_look() -> void:
	var seed_v := look_seed if look_seed != 0 else randi()
	var reg := region_style
	if settlement and settlement.get("kind") == "city":
		reg = "city"
	reg = {"planks": "timber", "ruin": "stone", "": "city"}.get(reg, reg)
	var model := _visual.get_node_or_null("Model")
	if model:
		look = NpcLook.apply(model, seed_v, reg, role == Role.CHILD, role in [Role.GUARD, Role.ESCORT])
		# altura um pouco diferente de pessoa para pessoa (idosos um pouco mais baixos)
		if role != Role.CHILD:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_v + 17
			_visual.scale = Vector3.ONE * (rng.randf_range(0.94, 1.06) - look.age * 0.03)


func _hour() -> float:
	return WorldTime.instance.hour if WorldTime.instance else 12.0


func is_dead() -> bool:
	return _dead


## Hora de estar em casa (quem não é guarda nem da taverna).
func _bedtime() -> bool:
	if _home_life:
		return false
	var h := _hour()
	if role in [Role.GUARD, Role.ESCORT] or indoor:
		return false
	if role == Role.CHILD:
		return h >= 19.5 or h < 7.0
	return h >= 21.0 or h < 6.0


var _tick_i := 0
var _skip_dt := 0.0
var _every := 1


func _physics_process(delta: float) -> void:
	# nível de detalhe por distância (v0.8.1): 22-42 m pensa, anda e anima a cada 2 passos de
	# física; 42-60 m a cada 3 (com o tempo somado). Guarda em ação, quem segue e duelo: todo passo.
	_tick_i += 1
	var every := 1
	if follow == null and duel == null and not (role == Role.GUARD and _detail < 2):
		every = 2 if _detail == 1 else (3 if _detail >= 2 else 1)
	_every = every
	if every > 1 and _tick_i % every != 0:
		_skip_dt += delta
		return
	delta += _skip_dt
	_skip_dt = 0.0
	Prof.begin(&"villager")
	_physics_process_impl(delta)
	Prof.end(&"villager")


func _physics_process_impl(delta: float) -> void:
	if _dead:
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	var to_p := _player.global_position - global_position
	var dist := Vector2(to_p.x, to_p.z).length()
	var asleep := dist > 60.0 and duel == null and follow == null
	if asleep != _asleep:
		_asleep = asleep
		_anim.set_anim_active(not asleep)
	_anim.visible = dist < 80.0 or follow != null
	if asleep:
		return
	# escondido em casa esperando o perigo passar: só fica de olho
	if alarm and alarm.hidden():
		_think -= delta
		if _think <= 0.0:
			_think = 0.5
			_look_for_threats()
			alarm.think()
		return
	# nível de detalhe: perto tudo (pés no chão, cabeça que olha); longe menos contas
	var detail := 0 if dist < 18.0 else (1 if dist < 42.0 else 2)
	if detail != _detail:
		_detail = detail
		_anim.set_detail(detail)
	_think -= delta
	if _think <= 0.0:
		Prof.begin(&"villager.think")
		_think = randf_range(0.4, 0.6)
		_look_for_threats()
		if alarm:
			alarm.think()
		_scan_neighbors()
		_react_to_player(dist, to_p)
		_react_to_weather()
		if not _going_home and _bedtime():
			_go_home()
		Prof.end(&"villager.think")
	var desired := Vector3.ZERO
	var speed := walk_speed
	_crouch = false
	_run = false
	var law: Variant = _law_tick(delta, dist, to_p) if role == Role.GUARD and not _dead else null
	if law != null:
		desired = law
		speed = _law_speed
		_run = speed > 2.5
	elif has_meta("needs_help"):
		_crouch = true
		if dist < 8.0:
			_turn_to(to_p, delta, 2.0)
	elif has_meta("hunter_targets"):
		desired = _hunt(delta)
		speed = 2.6
		_run = desired != Vector3.ZERO
	elif duel != null:
		desired = _duel_update(delta)
		speed = 3.0
	elif alarm and alarm.active():
		desired = alarm.steer(delta)
		speed = alarm.speed
		_run = speed > 2.5 and desired != Vector3.ZERO
		_brain_t = 0.0
	elif _flee_t > 0.0:
		_flee_t -= delta
		var away := global_position - _flee_from
		away.y = 0.0
		desired = away.normalized()
		speed = 3.4
		_run = true
	elif _home_life and _home_life.wants(self):
		desired = _home_life.tick(self, delta)
		_brain_t = 0.3
	elif follow != null and is_instance_valid(follow):
		var goal := follow.global_transform * follow_offset
		var tt := goal - global_position
		tt.y = 0.0
		if tt.length() > 0.6:
			desired = tt.normalized()
			speed = clampf(tt.length() * 1.2, 0.0, 3.2)
		elif "facing" in follow:
			_turn_to(follow.get("facing"), delta, 3.0)
	elif _going_home:
		var tt := _target - global_position
		tt.y = 0.0
		if tt.length() < 0.8:
			_enter_home()
			return
		desired = tt.normalized()
		_stuck_check(delta)
	elif _service and job == "waiter":
		desired = _service.waiter_tick(self, delta)
		speed = TavernService.WAITER_SPEED
		_brain_t = 0.3
	elif _service and job == "patron":
		desired = _service.patron_tick(self, delta)
		_brain_t = 0.3
	elif _warm_t > 0.0:
		desired = _warm_up(delta)
	elif role == Role.SHOPKEEPER:
		_stall_hours()
		if dist < 6.0:
			_turn_to(to_p, delta, 4.0)
		else:
			_visual.rotation.y = lerp_angle(_visual.rotation.y, face_yaw, 1.0 - exp(-2.0 * delta))
	elif role == Role.WORKER and _working_hours() and not _rain_stop():
		desired = _work(delta, dist, to_p)
	elif role == Role.CHILD:
		desired = _play(delta)
		speed = walk_speed
		_run = desired != Vector3.ZERO
	else:
		if _job_pose != &"" and _job_pose != &"idle_cold":
			_set_job_pose(&"")
		desired = _stroll(delta, dist, to_p)
	if _wary_t > 0.0 and duel == null and _flee_t <= 0.0:
		# jogador de arma na mão bem perto: recua devagar olhando para ele
		_wary_t -= delta
		var back := -to_p
		back.y = 0.0
		desired = back.normalized() * 0.6
		_turn_to(to_p, delta, 5.0)
	if dist < 1.4 and duel == null and _flee_t <= 0.0 and not _going_home and job not in ["patron", "waiter"] \
			and not (_home_life and _home_life.wants(self)):
		desired = Vector3.ZERO   # não atropela o jogador
	if _bag_t > 0.0:
		_bag_t -= 0.0 if desired == Vector3.ZERO else delta
		if _bag_t <= 0.0:
			_anim.set_holding(null)
	Prof.begin(&"villager.steer")
	desired = _steer(desired, delta)
	Prof.end(&"villager.steer")
	if _job_pose == &"idle_cold" and desired.length_squared() > 0.01:
		_set_job_pose(&"")   # vai andar: solta os braços
	# virando para um rumo novo: primeiro gira, depois anda (antes saía de lado/de costas
	# deslizando enquanto o corpo ainda virava)
	if desired != Vector3.ZERO and _wary_t <= 0.0:
		var fw := -_visual.global_basis.z
		var al := Vector2(fw.x, fw.z).normalized().dot(Vector2(desired.x, desired.z).normalized())
		speed *= clampf((al + 0.25) / 1.25, 0.08, 1.0)
	var hv := Vector3(velocity.x, 0, velocity.z).lerp(desired * speed, 1.0 - exp(-8.0 * delta))
	velocity.x = hv.x
	velocity.z = hv.z
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = -0.5
	Prof.begin(&"villager.move")
	_move_cheap(desired, delta)
	Prof.end(&"villager.move")
	if desired != Vector3.ZERO and _wary_t <= 0.0:
		_turn_to(desired, delta, 9.0)
	Prof.begin(&"villager.anim")
	_pose_acc += delta
	if _detail < 2 or _every > 1 or _move_i % 2 == 0:   # longe: escolhe a animação a cada 2 quadros
		# direção do passo em relação ao corpo: recuando/de lado usa o passo para trás/lado
		var bx := _visual.global_basis.x
		var bz := -_visual.global_basis.z
		var md := Vector2(velocity.x * bx.x + velocity.z * bx.z, velocity.x * bz.x + velocity.z * bz.z)
		_anim.update_pose(Vector2(velocity.x, velocity.z).length(), 3.4, true, _crouch, _pose_acc,
			md if md.length() > 0.2 else Vector2(0, 1))
		_pose_acc = 0.0
	Prof.end(&"villager.anim")
	Prof.begin(&"villager.head")
	_update_head(dist, to_p, delta)
	Prof.end(&"villager.head")


## Mover custa caro (colisão com as quadras da cidade, ~0,3 ms por morador no celular era o maior
## gasto da vila). Parado e no chão: não move. Longe: move a cada 2 (22-42 m) ou 3 quadros, com o
## passo correspondente (a interpolação de física deixa o andar contínuo na tela).
var _move_acc := 0.0
var _pose_acc := 0.0
var _move_i := 0


func _move_cheap(desired: Vector3, delta: float) -> void:
	var still := desired == Vector3.ZERO and Vector2(velocity.x, velocity.z).length_squared() < 0.0004
	if still and is_on_floor() and not has_meta("squeezing"):
		_move_acc = 0.0
		return
	# já pulando passos lá em cima: move em todo passo processado
	var every := 1 if (_detail <= 0 or follow != null or duel != null or job == "waiter" or _every > 1) else 2
	_move_i += 1
	_move_acc += delta
	if _move_i % every != 0:
		return
	var k := _move_acc / maxf(get_physics_process_delta_time(), 0.0001)
	_move_acc = 0.0
	if k <= 1.01:
		move_and_slide()
		KnockableProp.push_from(self, Vector2(velocity.x, velocity.z).length())
		return
	var v := velocity
	velocity = v * k
	move_and_slide()
	velocity = velocity / k
	KnockableProp.push_from(self, Vector2(velocity.x, velocity.z).length())


func _turn_to(dir: Vector3, delta: float, rate: float) -> void:
	_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-rate * delta))


func _stuck_check(delta: float) -> void:
	_stuck += delta
	if _stuck > 1.5:
		if global_position.distance_to(_last_pos) < 0.4:
			if _going_home:
				_enter_home()   # empacou num canto: entra assim mesmo
			else:
				_pick_target()
		_stuck = 0.0
		_last_pos = global_position


var _lute: AudioStreamPlayer3D
var _carrying := false
var _porter_to_b := false


## Carregador: leva mercadoria do armazém para a feira e volta (com a carga nos braços).
func _carry(delta: float) -> Vector3:
	var goal: Vector3 = get_meta("route_b") if _porter_to_b else _home
	var tt := goal - global_position
	tt.y = 0.0
	if tt.length() > 1.0:
		_stuck_check(delta)
		return tt.normalized()
	_act_t -= delta
	if _act_t <= 0.0:
		_act_t = 2.2
		_anim.play_use(&"pickup")
		_carrying = _porter_to_b == false   # pegou no armazém: vai carregado para a feira
		# caixa nos dois braços, tronco jogado para trás pelo peso
		_anim.set_carry_pose(&"carry_crate" if _carrying else &"")
		_anim.set_tool(&"crate" if _carrying else &"")
		_porter_to_b = not _porter_to_b
	return Vector3.ZERO


func _working_hours() -> bool:
	var h := _hour()
	if job == "patron":
		return h >= 11.0 or h < 1.0
	if job == "bard":
		return h >= 17.5 or h < 0.5
	if job in ["dance", "bucket", "argue"]:
		return true
	if job == "sweep":
		return h >= 7.0 and h < 10.0
	if job == "laundry":
		return h >= 8.0 and h < 12.5
	if job == "innkeeper":
		return true
	return (h >= 7.0 and h < 12.0) or (h >= 13.0 and h < 18.0)


## Trabalho no lugar certo: anda até o posto e repete o gesto do ofício.
func _work(delta: float, dist: float, to_p: Vector3) -> Vector3:
	if job == "porter" and has_meta("route_b"):
		return _carry(delta)
	if job == "dance":
		# roda em volta da fogueira, de mãos dadas na imaginação
		var c: Vector3 = get_meta("dance_center")
		var ang: float = get_meta("dance_angle") + Time.get_ticks_msec() * 0.00035
		var goal := c + Vector3(cos(ang), 0, sin(ang)) * 3.3
		var tt := goal - global_position
		tt.y = 0.0
		return tt.normalized() if tt.length() > 0.25 else Vector3.ZERO
	if job == "bucket" and has_meta("fire_at"):
		# vai até a praça/poço, enche o balde e corre para jogar no fogo
		_run = true
		var goal: Vector3 = get_meta("fire_at") if _carrying else get_meta("route_b")
		var tt := goal - global_position
		tt.y = 0.0
		if tt.length() > 2.0:
			return tt.normalized()
		_carrying = not _carrying
		_anim.play_use(&"pickup")
		return Vector3.ZERO
	if job == "argue" and has_meta("argue_with"):
		var other := get_meta("argue_with") as Node3D
		if is_instance_valid(other):
			_turn_to(other.global_position - global_position, delta, 4.0)
			_act_t -= delta
			if _act_t <= 0.0:
				_act_t = randf_range(1.2, 2.6)
				_anim.play_action(&"attack_melee" if randf() < 0.15 else &"bow_lower")
				if dist < 9.0 and randf() < 0.35:
					Events.notify.emit("\"%s\"" % ["Esse preço é um roubo!", "Você me deve desde a colheita!",
						"Mentiroso! A balança está viciada!", "Saia da minha banca!"][randi() % 4])
		return Vector3.ZERO
	if job != "bard" and _lute:
		_lute.queue_free()
		_lute = null
	var tt := _home - global_position
	tt.y = 0.0
	if tt.length() > 0.9:
		_stuck_check(delta)
		return tt.normalized()
	_visual.rotation.y = lerp_angle(_visual.rotation.y, face_yaw, 1.0 - exp(-4.0 * delta))
	_act_t -= delta
	match job:
		"sweep":
			_set_job_pose(&"sweep", &"broom")
			if _act_t <= 0.0:
				_act_t = randf_range(1.4, 2.2)
				if dist < 20.0:
					Sfx.play_3d(&"sweep", global_position, -10.0)
		"laundry":
			_set_job_pose(&"hang_laundry")
		"repair":
			if _act_t <= 0.0:
				_act_t = randf_range(0.9, 1.4)
				_anim.play_action(&"attack_melee")
				get_tree().create_timer(0.32, false).timeout.connect(func() -> void:
					if is_instance_valid(self) and dist < 40.0:
						Sfx.play_3d(&"hammer_nail", global_position + Vector3.UP * 1.4, -6.0))
		"smith":
			if _act_t <= 0.0:
				_act_t = randf_range(1.1, 1.6)
				_anim.play_action(&"attack_melee")
				get_tree().create_timer(0.35, false).timeout.connect(func() -> void:
					if is_instance_valid(self) and dist < 45.0:
						Sfx.play_3d(&"forge_hammer", global_position + Vector3.UP, -4.0))
		"wood":
			if _act_t <= 0.0:
				_act_t = randf_range(1.6, 2.4)
				_anim.play_action(&"attack_melee")
				get_tree().create_timer(0.4, false).timeout.connect(func() -> void:
					if is_instance_valid(self) and dist < 45.0:
						Sfx.play_3d(&"axe_chop", global_position + Vector3.UP * 0.5, -6.0))
		"farm":
			_crouch = true
			if _act_t <= 0.0:
				_act_t = randf_range(4.0, 7.0)
				_anim.play_use(&"pickup")
		"fish":
			_fish_routine(delta, dist)
		"groom", "baker":
			if _act_t <= 0.0:
				_act_t = randf_range(5.0, 10.0) if job != "baker" else randf_range(3.5, 6.0)
				_anim.play_use(&"pickup")
		"bard":
			# menestrel: toca e canta na taverna (música de verdade saindo dele), alaúde nas mãos
			_set_job_pose(&"play_lute", &"lute")
			if _lute == null:
				_lute = AudioStreamPlayer3D.new()
				_lute.stream = Biomes.loop_stream("music_town")
				_lute.unit_size = 4.0
				_lute.max_distance = 28.0
				_lute.volume_db = -4.0
				add_child(_lute)
				_lute.play(randf() * 20.0)
			_visual.rotation.y += sin(Time.get_ticks_msec() * 0.002) * delta * 0.25
		"patron":
			if _act_t <= 0.0:
				_act_t = randf_range(7.0, 14.0)
				_anim.play_use(&"drink")
		"cook":
			_set_job_pose(&"stir_pot", &"ladle")
	if dist < 3.0:
		_turn_to(to_p, delta, 2.0)
	return Vector3.ZERO


## Passeio: anda entre pontos da rua; ao meio-dia e no fim da tarde vai para a praça e
## conversa com quem estiver perto (vira para a pessoa).
func _stroll(delta: float, dist: float, to_p: Vector3) -> Vector3:
	var tt := _target - global_position
	tt.y = 0.0
	if _wait > 0.0:
		_wait -= delta
		# parado no frio: braços cruzados, ombros encolhidos, tremendo (conversando também)
		if _cold_here and _job_pose == &"" and role != Role.CHILD and not _going_home:
			_set_job_pose(&"idle_cold")
		if dist < 3.0:
			_turn_to(to_p, delta, 3.0)
		elif is_instance_valid(_chat):
			_turn_to(_chat.global_position - global_position, delta, 2.0)
		if _wait <= 0.0:
			if _job_pose == &"idle_cold":
				_set_job_pose(&"")
			_pick_target()
		return Vector3.ZERO
	if tt.length() < 0.7:
		_wait = randf_range(3.0, 10.0) if not _social_hour() else randf_range(12.0, 30.0)
		if _shopping and is_instance_valid(_shopping):
			_buy_at_stall()
		return Vector3.ZERO
	_stuck_check(delta)
	return tt.normalized()


var _neighbors: Array[Node3D] = []
var _chat: Node3D            # com quem está conversando (parados perto um do outro)
var _detour := Vector3.ZERO  # desvio de obstáculo (dura um pouco)
var _detour_t := 0.0
var _wary_t := 0.0
var _talk_phase := 0.0


## Quem está perto (para desviar e conversar): uma passada pela lista a cada ~0,5 s.
func _scan_neighbors() -> void:
	_neighbors.clear()
	var best := 2.6
	var chat: Node3D = null
	for v in get_tree().get_nodes_in_group("villagers"):
		if v == self:
			continue
		var d := (v as Node3D).global_position.distance_to(global_position)
		if d < 3.5:
			_neighbors.append(v as Node3D)
		if d < best and v.get("_wait") > 0.5 and _wait > 0.5:
			best = d
			chat = v as Node3D
		if d < 5.0 and _is_friend(v) and _wait <= 0.0 and not _going_home and role == Role.WANDER:
			_greet(v as Villager)
	_chat = chat
	# obstáculo na frente (parede, barraca, poço): desvia para o lado por um instante
	var hv := Vector3(velocity.x, 0, velocity.z)
	if hv.length() > 0.3 and _brain_t <= 0.0:
		var from := global_position + Vector3.UP * 0.9
		var q := PhysicsRayQueryParameters3D.create(from, from + hv.normalized() * 1.4, 1)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var n: Vector3 = hit.normal
			n.y = 0.0
			var side := hv.normalized().cross(Vector3.UP)
			if side.dot(n) < 0.0:
				side = -side
			_detour = (side + n * 0.5).normalized()
			_detour_t = 0.9


## Jogador perto: dá passagem a quem vem correndo e se afasta de arma apontada.
func _react_to_player(dist: float, to_p: Vector3) -> void:
	if dist < 22.0:
		Reputation.seen_in(_town_name())
	if role in [Role.GUARD, Role.ESCORT] or duel != null or indoor:
		return
	var town := _town_name()
	if dist < 9.0 and Reputation.feared_in(town) and not _in_pose():
		# fama de assassino: o povo se afasta (crianças correm)
		if _flee_t <= 0.0 and randf() < 0.15:
			Events.notify.emit("\"%s\"" % ["É ele... Corre!", "Não chega perto!", "Mãe!"].pick_random())
		_flee_t = 4.0 if role != Role.CHILD else 7.0
		_flee_from = _player.global_position
		return
	if dist < 6.0 and not _in_pose() and _flee_t <= 0.0 and Time.get_ticks_msec() > _greet_rep_ms:
		var g := Reputation.greeting(town)
		if g != "" and Reputation.try_greet():
			_greet_rep_ms = Time.get_ticks_msec() + 120000
			_wait = maxf(_wait, 2.5)
			if Reputation.title_in(town) != "Criminoso":
				_anim.play_action(&"wave")
			Events.notify.emit("\"%s\"" % g)
	var pv := Vector3.ZERO
	if "velocity" in _player:
		pv = _player.get("velocity")
	pv.y = 0.0
	if dist < 3.2 and pv.length() > 4.0 and pv.normalized().dot(-to_p.normalized()) > 0.6:
		var side := pv.normalized().cross(Vector3.UP)
		if side.dot(-to_p) < 0.0:
			side = -side
		_detour = side
		_detour_t = 0.8
	var wh := _player.get_node_or_null("Weapons")
	var armed := wh != null and int(wh.get("wielded_slot")) >= 0
	# correndo na direção dele com a arma na mão: susto de verdade
	if armed and dist < 7.0 and pv.length() > 4.0 and pv.normalized().dot(-to_p.normalized()) > 0.6:
		_surprised(_player.global_position)
	elif armed and dist < 3.5 and _wary_t <= 0.0:
		_wary_t = 2.0
		if randf() < 0.3:
			Speech.say(self, ["Calma aí, forasteiro!", "Guarde essa arma!", "Opa, sem briga aqui."][randi() % 3], 2.2)


## Direção final: desvio de obstáculo + afastamento suave de quem está muito perto.
func _steer(desired: Vector3, delta: float) -> Vector3:
	if desired == Vector3.ZERO:
		return desired
	if _brain_t > 0.0:
		_brain_t -= delta
		return desired
	if _detour_t > 0.0:
		_detour_t -= delta
		desired = (desired + _detour * 1.4).normalized()
	var push := Vector3.ZERO
	for n in _neighbors:
		if not is_instance_valid(n):
			continue
		var d := global_position - n.global_position
		d.y = 0.0
		var l := d.length()
		if l < 1.1 and l > 0.01:
			push += d / l * (1.1 - l)
	if push != Vector3.ZERO:
		desired = (desired + push * 1.6).normalized()
	return desired


## Cabeça: olha o jogador que chega perto, ou quem está conversando com ele (com um balanço
## de cabeça de quem fala e escuta); senão olha para frente.
func _update_head(dist: float, to_p: Vector3, delta: float) -> void:
	var face := -_visual.global_basis.z
	if dist < 5.5 and Vector2(to_p.x, to_p.z).normalized().dot(Vector2(face.x, face.z).normalized()) > -0.1:
		_anim.look_at_point(_player.global_position + Vector3.UP * 1.6)
	elif is_instance_valid(_chat) and _wait > 0.0:
		_talk_phase += delta
		var bob := Vector3(sin(_talk_phase * 1.7) * 0.08, sin(_talk_phase * 3.1) * 0.06, 0)
		_anim.look_at_point(_chat.global_position + Vector3.UP * 1.55 + bob)
	else:
		_anim.look_at_point(Vector3.ZERO, false)


func _social_hour() -> bool:
	var h := _hour()
	return (h >= 12.0 and h < 13.0) or (h >= 18.0 and h < 21.0)


## Pega-pega: corre atrás de outra criança (ou foge dela) em volta da praça.
func _play(delta: float) -> Vector3:
	_act_t -= delta
	if _act_t <= 0.0:
		_act_t = randf_range(2.0, 4.5)
		var center := _home
		if settlement:
			center = settlement.global_position
		_target = center + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(2.0, 8.0)
		var other := _nearest_villager(10.0, true)
		if other and randf() < 0.5:
			_target = other.global_position
	var tt := _target - global_position
	tt.y = 0.0
	if tt.length() < 0.6:
		return Vector3.ZERO
	return tt.normalized()


func _nearest_villager(r: float, children_only := false) -> Node3D:
	var best: Node3D = null
	var bd := r
	for v in get_tree().get_nodes_in_group("villagers"):
		if v == self or (children_only and v.get("role") != Role.CHILD):
			continue
		var d := (v as Node3D).global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = v
	return best


func _pick_target() -> void:
	_stuck = 0.0
	_last_pos = global_position
	_shopping = null
	var pts := waypoints
	# de dia, às vezes vai às compras numa banca da feira
	var h := _hour()
	if role == Role.WANDER and h >= 7.0 and h < 18.0 and randf() < 0.3:
		var keepers: Array = []
		for v in _neighbors_all():
			if v.get("role") == Role.SHOPKEEPER and not v.get("indoor") and v.global_position.distance_to(global_position) < 40.0:
				keepers.append(v)
		if not keepers.is_empty():
			_shopping = keepers.pick_random()
			var kf := -(_shopping.get_node("Visual") as Node3D).global_basis.z
			_target = _shopping.global_position + kf * 1.5
			return
	if _social_hour() and settlement and settlement.get("spots") is Dictionary:
		var social: Variant = (settlement.get("spots") as Dictionary).get("social")
		if social is PackedVector3Array and (social as PackedVector3Array).size() > 0:
			var sp: Vector3 = (social as PackedVector3Array)[randi() % (social as PackedVector3Array).size()]
			_target = settlement.to_global(sp) + Vector3(randf_range(-1.2, 1.2), 0, randf_range(-1.2, 1.2))
			return
	if pts.size() > 0:
		_target = pts[randi() % pts.size()] + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
	else:
		_target = _home + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(1.0, wander_radius)


# ---------------------------------------------------------------- casa

func _go_home() -> void:
	_going_home = true
	_set_job_pose(&"")
	if home_door != Vector3.INF:
		_target = home_door
		return
	var door := _home
	if settlement and settlement.get("spots") is Dictionary:
		var homes: Variant = (settlement.get("spots") as Dictionary).get("homes")
		if homes is PackedVector3Array and (homes as PackedVector3Array).size() > 0:
			var best := INF
			for h in homes as PackedVector3Array:
				var g := settlement.to_global(h)
				var d := g.distance_to(global_position) + randf() * 25.0
				if d < best:
					best = d
					door = g
	_target = door


func _enter_home() -> void:
	# entra pela porta: some devagar
	_dead = true
	var tw := create_tween()
	tw.tween_property(_visual, "scale", _visual.scale * Vector3(1, 0.98, 1), 0.3)
	tw.tween_callback(queue_free)


# ---------------------------------------------------------------- perigo e luta

func _look_for_threats() -> void:
	if role == Role.SHOPKEEPER and indoor:
		return
	var threat: Node3D = null
	var best := 16.0
	for g in ["bandits", "wolves"]:
		for e in get_tree().get_nodes_in_group(g):
			if e.has_method("is_dead") and e.is_dead():
				continue
			if e.has_method("is_surrendered") and e.is_surrendered():
				continue
			var d := (e as Node3D).global_position.distance_to(global_position)
			if d < best:
				best = d
				threat = e
	if threat == null:
		if duel != null and (not is_instance_valid(duel) or (duel.has_method("is_dead") and duel.is_dead())):
			duel = null
		return
	if role in [Role.GUARD, Role.ESCORT]:
		if duel == null:
			duel = threat
			if threat.get("duel") == null:
				threat.set("duel", self)
	elif alarm and not _sheltered_home():
		alarm.danger(threat.global_position, "lobo" if threat.is_in_group("wolves") else "bandido")
	elif alarm:
		pass
	else:
		if _flee_t <= 0.0 and best < 10.0 and randf() < 0.2:
			Speech.say(self, "Socorro!", 2.0)
		_flee_t = 6.0
		_flee_from = threat.global_position


## Guarda em luta: chega perto, rodeia um pouco e golpeia; o inimigo perde vida (bandido
## pelo apply_damage dele, lobo pelo hurt).
func _duel_update(delta: float) -> Vector3:
	if not is_instance_valid(duel) or (duel.has_method("is_dead") and duel.is_dead()):
		duel = null
		return Vector3.ZERO
	var to := duel.global_position - global_position
	to.y = 0.0
	var d := to.length()
	_turn_to(to, delta, 8.0)
	_attack_t -= delta
	if d > 2.0:
		return to.normalized()
	if _attack_t <= 0.0:
		_attack_t = randf_range(1.0, 1.8)
		_anim.play_combat([&"sw_atk1", &"sw_atk2", &"sw_atk3"][randi() % 3])
		get_tree().create_timer(0.35, false).timeout.connect(func() -> void:
			if not is_instance_valid(self) or not is_instance_valid(duel) or _dead:
				return
			if duel.global_position.distance_to(global_position) < 2.6:
				var p := duel.global_position + Vector3.UP * 1.1
				if duel.has_method("apply_damage"):
					duel.apply_damage(randf_range(14.0, 22.0), self, p)
				Sfx.play_3d(&"sword_hit", p, -2.0))
	# rodeia de leve
	return to.cross(Vector3.UP).normalized() * 0.3


## Levou golpe de um inimigo (duelo).
func duel_hit(amount: float, from: Node3D) -> void:
	if _dead:
		return
	health -= amount
	if duel == null:
		duel = from
	if health <= 0.0:
		_dead = true
		_anim.play_death()
		remove_from_group("guards")
		remove_from_group("villagers")
		collision_layer = 0
		get_tree().create_timer(25.0, false).timeout.connect(queue_free)
	else:
		_anim.play_combat(&"hit_light")


func apply_damage(amount: float, source: Node, _point: Vector3) -> void:
	if source is PlayerController and not _dead:
		if not has_meta("assaulted"):
			set_meta("assaulted", true)
			Reputation.commit_crime("agressao_guarda" if role in [Role.GUARD, Role.ESCORT] else "agressao",
				global_position, self)
		for v in _neighbors:
			if is_instance_valid(v) and v is Villager:
				(v as Villager).startle(global_position)
		if role in [Role.GUARD, Role.ESCORT]:
			_turn_hostile()
		else:
			_flee_t = 8.0
			_flee_from = (source as Node3D).global_position
	var was_alive := not _dead
	duel_hit(amount, source as Node3D)
	if was_alive and _dead and source is PlayerController:
		Reputation.commit_crime("assassinato", global_position, self)


# ---------------------------------------------------------------- conversa

## Caçador: chega a uns 25 m dos cervos e atira flechas de verdade (podem errar).
var _shot_t := 1.5


func _hunt(delta: float) -> Vector3:
	var targets: Array = get_meta("hunter_targets")
	var prey: Animal = null
	var bd := INF
	for a in targets:
		if is_instance_valid(a) and not (a as Animal).is_dead():
			var d := (a as Node3D).global_position.distance_to(global_position)
			if d < bd:
				bd = d
				prey = a
	if prey == null:
		remove_meta("hunter_targets")
		if _player and _player.global_position.distance_to(global_position) < 30.0:
			Events.notify.emit("\"Boa caçada hoje!\"")
		return Vector3.ZERO
	var to := prey.global_position - global_position
	to.y = 0.0
	if bd > 26.0:
		return to.normalized()
	_turn_to(to, delta, 6.0)
	_shot_t -= delta
	if _shot_t <= 0.0:
		_shot_t = randf_range(1.8, 2.8)
		pass
	return Vector3.ZERO


# ---------------------------------------------------------------- lei: guardas, prisão, perseguição

enum Law { NONE, SEARCH, ARREST, FIGHT }
var _law := Law.NONE
var _law_t := 0.0
var _law_speed := 1.25
var _law_look := 0.0
var _law_lost := 0.0
var _law_atk := 0.0
var _search_at := Vector3.ZERO
static var _arresting: Villager


## Um grito de crime por perto: guarda vem ver, o resto se afasta.
func hear_crime(at: Vector3) -> void:
	if _dead:
		return
	if role == Role.GUARD:
		if _law == Law.NONE:
			_law = Law.SEARCH
			_search_at = at
			_law_t = 30.0
	elif not (role == Role.SHOPKEEPER and indoor) and job not in ["waiter", "innkeeper"]:
		_flee_t = 5.0
		_flee_from = at


## Atacaram um guarda (ou resistiram à prisão): os guardas por perto partem para a luta.
func _turn_hostile() -> void:
	for g in get_tree().get_nodes_in_group("guards"):
		if g is Villager and not (g as Villager).is_dead() and (g as Node3D).global_position.distance_to(global_position) < 40.0:
			(g as Villager)._law = Law.FIGHT
			(g as Villager)._law_t = 0.0
	if role == Role.GUARD:
		_law = Law.FIGHT


## A dívida acabou (multa paga, cadeia): os guardas da vila voltam à ronda.
func law_reset(town: String) -> void:
	if (_town_name() == town or _town_name() == "") and _law != Law.NONE:
		_law = Law.NONE
		duel = null


func _sees_player() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.6, _player.global_position + Vector3.UP * 1.2, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Guarda: reconhece o procurado, dá voz de prisão, persegue quem foge, luta com quem resiste.
## Retorna a direção para andar (ou null = segue a rotina normal).
func _law_tick(delta: float, dist: float, to_p: Vector3) -> Variant:
	var town := _town_name()
	if town == "":
		# patrulha de estrada: cobra a recompensa da região (ou a maior que houver)
		town = Reputation.wanted_town(global_position)
	var pc := _player as PlayerController
	if pc == null or pc.stats.is_dead:
		_law = Law.NONE
		return null
	match _law:
		Law.NONE, Law.SEARCH:
			_law_look -= delta
			if Reputation.wanted_in(town) and dist < (18.0 if Reputation.on_alert(town) else 13.0) and _law_look <= 0.0:
				_law_look = 0.5
				if _sees_player():
					_law = Law.ARREST
					_law_lost = 0.0
					Events.notify.emit("Guarda: \"Alto aí! Você é procurado em %s!\"" % town)
					return Vector3.ZERO
			if _law == Law.SEARCH:
				_law_t -= delta
				if _law_t <= 0.0:
					_law = Law.NONE
					return null
				var tt := _search_at - global_position
				tt.y = 0.0
				_law_speed = 2.8 if tt.length() > 6.0 else 1.0
				if tt.length() < 2.0:
					_turn_to(Vector3.FORWARD.rotated(Vector3.UP, _law_t * 0.7), delta, 2.0)
					return Vector3.ZERO
				return tt.normalized()
			return null
		Law.ARREST:
			if not Reputation.wanted_in(town):
				_law = Law.NONE
				return null
			_turn_to(to_p, delta, 6.0)
			if dist > 45.0:
				_law_lost += delta
				if _law_lost > 12.0:
					_law = Law.NONE
					if _arresting == self:
						_arresting = null
					Events.notify.emit("Os guardas de %s perderam você de vista." % town)
					return null
			else:
				_law_lost = 0.0
			if dist > 2.0:
				_law_speed = 3.6 if dist > 5.0 else 1.6
				return Vector3(to_p.x, 0, to_p.z).normalized()
			_flee_grace -= delta
			if (_arresting == null or not is_instance_valid(_arresting)) and not ChoicePanel.is_showing() \
					and not pc.is_resting() and pc.vehicle == null and _flee_grace <= 0.0:
				_arrest_panel(town)
			return Vector3.ZERO
		Law.FIGHT:
			if dist > 50.0 or not is_instance_valid(_player):
				_law_lost += delta
				if _law_lost > 10.0:
					_law = Law.NONE if not Reputation.wanted_in(town) else Law.ARREST
				return null if _law == Law.NONE else Vector3.ZERO
			_law_lost = 0.0
			_turn_to(to_p, delta, 8.0)
			_law_atk -= delta
			if dist > 1.9:
				_law_speed = 3.6
				return Vector3(to_p.x, 0, to_p.z).normalized()
			if _law_atk <= 0.0:
				_law_atk = randf_range(1.1, 1.8)
				_anim.play_combat([&"sw_atk1", &"sw_atk2", &"sw_atk3"].pick_random())
				get_tree().create_timer(0.38, false).timeout.connect(func() -> void:
					if is_instance_valid(self) and not _dead and _law == Law.FIGHT and is_instance_valid(_player) \
							and _player.global_position.distance_to(global_position) < 2.5:
						var r := (_player as PlayerController).receive_attack(self, randf_range(13.0, 19.0), false)
						if r == "hit":
							pass
						Sfx.play_3d(&"sword_hit", _player.global_position + Vector3.UP * 1.1, -2.0))
			return Vector3.ZERO
	return null


func _arrest_panel(town: String) -> void:
	_arresting = self
	var due := Reputation.bounty(town)
	var crimes: Array = Reputation.towns.get(town, {}).get("crimes", [])
	var inv: Inventory = _player.get("inventory")
	var coins := inv.count_of(&"coin") if inv else 0
	var me := self
	ChoicePanel.show_choices("Guarda de %s: \"Você é procurado por %s. A recompensa é de %d moedas. Como vai ser?\"" % [
		town, ", ".join(crimes) if not crimes.is_empty() else "crimes", due], [
		{"text": "Pagar a multa (%d moedas)" % due, "disabled": coins < due, "hint": "devolve o que foi roubado",
			"cb": func() -> void:
				Reputation.pay_fine(town, _player)
				get_tree().call_group("guards", "law_reset", town)
				_arresting = null},
		{"text": "Ir preso", "hint": "o tempo passa; o roubado é confiscado",
			"cb": func() -> void:
				get_tree().call_group("guards", "law_reset", town)
				_arresting = null
				Reputation.go_to_jail(town, _player)},
		{"text": "Resistir à prisão", "hint": "os guardas vão lutar",
			"cb": func() -> void:
				_arresting = null
				Reputation.resist(town)
				if is_instance_valid(me):
					me._turn_hostile()},
		{"text": "Fugir", "hint": "eles vão correr atrás de você",
			"cb": func() -> void:
				_arresting = null
				if is_instance_valid(me):
					me._law_t = 0.0
					me._law_lost = 0.0
					me._flee_grace = 2.5},
	], true)


var _flee_grace := 0.0


## Boato que o morador conta (ruínas, bichos raros, caçadores...). Gente que gosta do jogador conta
## mais coisas (e as melhores).
func _rumor() -> String:
	return Rumors.pick(self, Reputation.honor(_town_name()))


func get_interaction_prompt() -> String:
	if job == "innkeeper" and _inn:
		return "Alugar quarto"
	if has_meta("needs_help") or (has_meta("lost") and not get_meta("found", false)):
		return "Ajudar"
	if has_meta("archery"):
		return "Participar da competição (5 moedas)"
	if has_meta("argue_with"):
		return "Apartar a briga"
	return "Conversar"


func get_interaction_name() -> String:
	if role == Role.CHILD:
		return "Criança"
	if role == Role.WORKER:
		return {"smith": "Ferreiro", "wood": "Lenhador", "farm": "Agricultor", "cook": "Cozinheira", "fish": "Pescador",
			"patron": "Freguês", "groom": "Cavalariço", "baker": "Padeiro", "porter": "Carregador",
			"bard": "Menestrel", "waiter": "Garçom", "innkeeper": "Hospedeiro", "sweep": "Moradora", "laundry": "Lavadeira",
			"repair": "Carpinteiro"}.get(job, "Morador") + (" " + resident_name if not resident_name.is_empty() else "")
	return ["Morador", "Vendedor", "Guarda", "Trabalhador", "Criança", "Escolta"][role] + \
		(" " + resident_name if role in [Role.WANDER, Role.SHOPKEEPER] and not resident_name.is_empty() else "")


func interact(_actor: Node) -> void:
	if job == "innkeeper" and _inn:
		_anim.play_action(&"talk_gesture")
		_inn.open_desk(_actor)
		return
	_wait = maxf(_wait, 4.0)
	velocity = Vector3.ZERO
	if not _in_pose():
		_anim.play_action(&"talk_gesture")
	if has_meta("lost") and not get_meta("found", false):
		set_meta("found", true)
		follow = _actor as Node3D
		follow_offset = Vector3(1.2, 0, 1.6)
		Events.notify.emit("\"Graças a Deus! Eu me perdi... Me leve de volta, por favor.\"")
		return
	if has_meta("needs_help"):
		var inv: Inventory = _actor.get("inventory")
		if inv and inv.count_of(&"bandage") > 0:
			inv.consume(&"bandage", 1)
			inv.add_item(&"coin", 25, 100.0)
			remove_meta("needs_help")
			var tip := ""
			var best := INF
			for d in get_tree().get_nodes_in_group("discovery_sites"):
				if not d.get("discovered"):
					var dd := (d as Node3D).global_position.distance_to(global_position)
					if dd < best:
						best = dd
						tip = d.get("place_name")
						d.call_deferred("discover")
			Events.notify.emit("\"Obrigado! Tome estas moedas. E ouça: dizem que há algo em %s.\" (marcado no mapa)" % tip if tip != "" else "\"Obrigado! Tome estas moedas.\"")
		else:
			Events.notify.emit("\"Fui atacado... preciso de uma atadura, por favor!\"")
		return
	if has_meta("archery"):
		var life := get_parent() as TownLife
		var inv: Inventory = _actor.get("inventory")
		if life and life.archery_running():
			Events.notify.emit("\"Atire! O tempo está correndo!\"")
		elif inv and (inv.count_of(&"bow") + inv.count_of(&"war_bow")) == 0:
			Events.notify.emit("\"Sem arco não dá para competir, forasteiro.\"")
		elif inv and inv.count_of(&"arrow") < 5:
			Events.notify.emit("\"Precisa de pelo menos 5 flechas.\"")
		elif inv and inv.count_of(&"coin") >= 5 and life:
			inv.consume(&"coin", 5)
			life.start_archery()
		else:
			Events.notify.emit("\"A inscrição custa 5 moedas.\"")
		return
	if has_meta("argue_with"):
		var life2 := get_parent() as TownLife
		if life2:
			life2.calm_argument()
		return
	if role == Role.SHOPKEEPER:
		var shop := (get_meta("shop") if has_meta("shop") else null) as Node
		if shop:
			Events.shop_requested.emit(shop)
			return
	var line: String = LINES[(get_instance_id() + Time.get_ticks_msec() / 4000) % LINES.size()]
	var h := _hour()
	if role == Role.CHILD:
		line = ["Você pegou algum peixe grande?", "Pega! Tá com você!", "Meu pai pegou um dourado deste tamanho!"][randi() % 3]
	elif role in [Role.GUARD, Role.ESCORT]:
		line = ["Devagar com a caminhonete dentro da cidade.", "Tudo calmo por aqui.",
			"A estrada de terra do leste atola quando chove.", "Peixe fora da medida dá multa da ambiental, hein."][randi() % 4]
	elif job == "smith":
		line = "Conserto carretilha, troco rolamento e regulo fricção. Equipamento bom dura a vida inteira."
	elif job == "fish":
		line = ["Hoje está batendo bem de massa no fundo.", "Com esse vento a boia não para quieta.",
			"De manhã cedo foi melhor. Agora o sol espantou tudo.", "Esse poço aqui dá curimbatá e piau o ano todo."].pick_random()
	elif WorldTime.instance and WorldTime.instance.weather in [WorldTime.W.RAIN, WorldTime.W.STORM] and randf() < 0.5:
		line = "Que chuva... Mas depois dela o peixe de couro come que é uma beleza."
	elif h >= 18.0 and randf() < 0.3:
		line = "Já está escurecendo. É a hora do pintado e do bagre."
	elif job == "waiter":
		line = "Sente-se numa mesa livre que eu já vou atender."
	var town := _town_name()
	var title := Reputation.title_in(town)
	if Reputation.feared_in(town):
		line = ["Fique longe de mim!", "Por favor... eu não fiz nada.", "Os guardas já sabem de você."].pick_random()
	elif Reputation.wanted_in(town) and role in [Role.GUARD, Role.ESCORT]:
		line = "Você é procurado aqui. Não se mexa."
	elif title in ["Herói", "Protetor de vilarejos", "Amigo da vila"] and randf() < 0.6:
		line = ["Você é quem ajudou a vila! Seja bem-vindo.", "Ouvi falar de você. Obrigado pelo que fez por nós.",
			"A taverna devia te dar bebida de graça, depois de tudo."].pick_random()
	elif title == "Criminoso" or Reputation.honor(town) < -10.0:
		line = ["Depois do que você fez? Some daqui.", "Não quero confusão com gente como você.",
			"Os guardas estão de olho em você."].pick_random()
	elif randf() < 0.35:
		var tip := _rumor()
		if tip != "":
			line = tip
	Events.notify.emit("\"%s\"" % line)


# ---------------------------------------------------------------- rotina, clima e convivência

func anim() -> SurvivorAnimator:
	return _anim


func turn_toward(p: Vector3, delta: float, rate: float) -> void:
	var d := p - global_position
	d.y = 0.0
	if d.length() > 0.05:
		_turn_to(d, delta, rate)


func turn_toward_yaw(yaw: float, delta: float, rate: float) -> void:
	_visual.rotation.y = lerp_angle(_visual.rotation.y, yaw, 1.0 - exp(-rate * delta))


## Fica exatamente na âncora (sentado, deitado): corpo parado, virado para onde a âncora olha.
func place_at(xf: Transform3D) -> void:
	global_position = xf.origin
	velocity = Vector3.ZERO
	var f := -xf.basis.z
	_visual.global_rotation.y = atan2(-f.x, -f.z)


func set_furniture_collision(on: bool) -> void:
	if on:
		collision_mask |= 128
		collision_layer |= 64
	else:
		collision_mask &= ~128
		# sentado/deitado o corpo está na cadeira/cama, não onde a cápsula fica em pé: ela não
		# deve atrapalhar quem passa (o garçom chega pelo canto da mesa)
		collision_layer &= ~64


## Sai de cena (foi embora pela porta da taverna, entrou em casa).
func leave_scene() -> void:
	_enter_home()


## Golpe acertado perto (luta na rua): o povo percebe e reage.
func _on_hit_landed(target: Node, _amount: float, point: Vector3) -> void:
	if alarm == null or _dead or target == self or not is_inside_tree() or _sheltered_home():
		return
	if not (target is Villager or target is PlayerController or target.is_in_group("wolves")):
		return
	if global_position.distance_squared_to(point) < 22.0 * 22.0:
		alarm.danger(point, "luta")


## Já dentro de casa (rotina da família) ou de um lugar fechado: lá fora não chega.
func _sheltered_home() -> bool:
	return indoor or (_home_life != null and _home_life.wants(self))


## Alguém vindo correndo de arma na mão: susto, recua e reclama (sem pânico).
func _surprised(from: Vector3) -> void:
	if Time.get_ticks_msec() < _surprise_ms or _in_pose():
		return
	_surprise_ms = Time.get_ticks_msec() + 9000
	_anim.play_use(&"startle")
	if _anim.face:
		_anim.face.express(&"brows_up", 1.0, 1.0)
		_anim.face.express(&"frown", 0.7, 1.6)
	Speech.say(self, ["Ei! Cuidado com isso!", "Calma aí!", "Quer me matar de susto?"].pick_random(), 2.2)
	_flee_t = 1.2
	_flee_from = from


func startle(from: Vector3) -> void:
	if _in_pose() or role in [Role.GUARD, Role.ESCORT]:
		return
	_anim.play_use(&"startle")
	_flee_t = 3.0
	_flee_from = from


func _in_pose() -> bool:
	return _anim.current_pose() != &"" and job in ["patron", "waiter"]


func _find_services() -> void:
	if not is_inside_tree():
		return
	if job in ["waiter", "patron"]:
		_service = TavernService.nearest(get_tree(), global_position, 30.0)
		if _service and job == "waiter":
			_service.register_waiter(self)
	if job == "innkeeper":
		_inn = InnService.nearest(get_tree(), global_position, 30.0)
	if has_meta("home_life"):
		_home_life = get_meta("home_life") as HomeLife


func _town_name() -> String:
	return String(settlement.get("place_name")) if settlement else ""


func _neighbors_all() -> Array:
	return get_tree().get_nodes_in_group("villagers")


## Pescador: vara na mão; arremessa, espera, às vezes briga com um peixe e mostra a captura.
var _fish_stage := ""
var _fish_show: Node3D


func _fish_routine(delta: float, dist: float) -> void:
	if _fish_stage == "":
		_fish_stage = "wait"
		_set_job_pose(&"fish_idle", &"fishing_rod")
		_act_t = randf_range(2.0, 8.0)
	if _act_t > 0.0:
		return
	match _fish_stage:
		"wait":
			# arremessa de novo, ou o peixe morde
			if randf() < 0.3:
				_fish_stage = "fight"
				_set_job_pose(&"fish_reel", &"fishing_rod")
				_act_t = randf_range(5.0, 12.0)
				if dist < 30.0:
					Sfx.play_3d(&"reel_drag", global_position + Vector3.UP, -8.0)
			else:
				_anim.play_use(&"fish_cast")
				_act_t = randf_range(18.0, 40.0)
				if dist < 30.0:
					get_tree().create_timer(0.9, false).timeout.connect(func() -> void:
						if is_instance_valid(self):
							Sfx.play_3d(&"whoosh", global_position + Vector3.UP * 1.5, -12.0))
		"fight":
			if randf() < 0.25:
				# escapou
				_set_job_pose(&"fish_idle", &"fishing_rod")
				_fish_stage = "wait"
				_act_t = randf_range(6.0, 14.0)
				if dist < 14.0:
					Events.notify.emit("\"%s\"" % ["Ah, escapou! Era dos grandes...", "Arrebentou a linha, que raiva!",
						"Soltou na beirada. Faz parte."].pick_random())
				return
			_set_job_pose(&"fish_idle", &"fishing_rod")
			_anim.play_use(&"fish_catch")
			var id := _npc_species()
			var d := FishSpecies.get_data(id)
			var cm := FishSpecies.roll_length(id, RandomNumberGenerator.new(), 0.8)
			var kg := FishSpecies.weight_for(id, cm)
			if _fish_show:
				_fish_show.queue_free()
			_fish_show = FishModel.make(id, kg)
			var hand := _anim.hand_socket("L")
			if hand:
				hand.add_child(_fish_show)
			else:
				add_child(_fish_show)
				_fish_show.position = Vector3(0.3, 1.1, -0.4)
			var shown := _fish_show
			get_tree().create_timer(4.0, false).timeout.connect(func() -> void:
				if is_instance_valid(shown):
					shown.queue_free())
			if dist < 16.0:
				Sfx.play_3d(&"fish_flop", global_position + Vector3.UP, -6.0)
				Events.notify.emit("%s tirou um %s de %.1f kg" % [get_interaction_name(), String(d.name).to_lower(), kg])
			_fish_stage = "wait"
			_act_t = randf_range(10.0, 25.0)


## Espécie que este pescador tira: das águas do ponto (ou do rio, no píer da vila).
func _npc_species() -> StringName:
	var water := String(get_meta("water", "river"))
	var opts: Array = []
	for id in FishSpecies.ids():
		var d := FishSpecies.get_data(id)
		if not d.get("legend", false) and float((d.water as Dictionary).get(water, 0.0)) >= 0.5:
			opts.append(id)
	return opts.pick_random() if not opts.is_empty() else &"lambari"


## O jogador tirou um peixe por perto: quem está olhando reage.
func _on_player_catch(c: Dictionary) -> void:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null or role == Role.CHILD and randf() < 0.5:
		return
	var dd := global_position.distance_to(p.global_position)
	if dd > 22.0 or _in_pose() and job != "fish":
		return
	var kg := float(c.get("kg", 0.0))
	get_tree().create_timer(randf_range(0.4, 1.4), false).timeout.connect(func() -> void:
		if not is_instance_valid(self):
			return
		_turn_to(p.global_position - global_position, 1.0, 50.0)
		if kg >= 3.0:
			_anim.play_action(&"cheer")
			if dd < 18.0 and randf() < 0.7:
				Events.notify.emit("\"%s\"" % ["Que peixão! Parabéns!", "Rapaz, que bicho bonito!", "Isso é que é peixe!",
					"Esse vai para a foto!"].pick_random())
		elif randf() < 0.4:
			_anim.play_action(&"wave"))


func _set_job_pose(pose: StringName, tool := &"") -> void:
	if _job_pose == pose:
		return
	_job_pose = pose
	_anim.set_pose(pose)
	_anim.set_tool(tool)


func _is_friend(v: Node) -> bool:
	return v is Villager and (v as Villager).settlement == settlement and (v as Villager).resident_index in friends


## Conhecidos se cumprimentam (aceno), param, viram um para o outro e conversam um pouco.
func _greet(v: Villager) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_greeted.get(v.get_instance_id(), -999.0)) < 150.0:
		return
	_greeted[v.get_instance_id()] = now
	_anim.play_action(&"wave")
	_wait = randf_range(7.0, 14.0)
	_chat = v
	v._greeted[get_instance_id()] = now
	if v._wait <= 0.0:
		v._wait = _wait
		v._chat = self
		v.get_tree().create_timer(0.5, false).timeout.connect(func() -> void:
			if is_instance_valid(v):
				v._anim.play_action(&"wave"))
	get_tree().create_timer(randf_range(2.0, 5.0), false).timeout.connect(func() -> void:
		if is_instance_valid(self) and _wait > 0.0:
			if randf() < 0.35:
				_anim.play_use(&"laugh")
			else:
				_anim.play_action(&"talk_gesture"))


## Comprando na banca: conversa com o vendedor, paga e sai carregando a sacola.
func _buy_at_stall() -> void:
	var k := _shopping as Villager
	_shopping = null
	if k == null or not is_instance_valid(k):
		return
	_chat = k
	_anim.play_action(&"talk_gesture")
	k._anim.play_action(&"talk_gesture")
	get_tree().create_timer(2.2, false).timeout.connect(func() -> void:
		if not is_instance_valid(self):
			return
		_anim.play_use(&"pickup")
		Sfx.play_3d(&"coin", global_position + Vector3.UP, -14.0)
		_anim.set_holding(Items.get_item([&"bread", &"cheese", &"soda_can", &"ale"].pick_random()))
		_bag_t = randf_range(25.0, 60.0))


## Banca: fecha no fim da tarde (recolhe a mercadoria e cobre a banca) e abre de manhã.
func _stall_hours() -> void:
	var shop := (get_meta("shop") if has_meta("shop") else null) as Node
	if shop == null or indoor or not shop.has_method("set_closed"):
		return
	var h := _hour()
	var closed := h >= 19.5 or h < 6.5
	if closed != _stall_closed:
		_stall_closed = closed
		_anim.play_use(&"pickup")
		get_tree().create_timer(1.2, false).timeout.connect(func() -> void:
			if is_instance_valid(self):
				_anim.play_use(&"pickup")
				shop.set_closed(closed))
		if closed:
			get_tree().create_timer(4.0, false).timeout.connect(func() -> void:
				if is_instance_valid(self) and not _going_home:
					_go_home())


## Chuva forte: quem está na rua vai para casa (anda encolhido, segurando o pano na cabeça).
## Frio: chega perto do fogo e esquenta as mãos. Calor: passa a mão na testa e anda devagar.
static var _wet_mat: ShaderMaterial
var _wet_on := false


## Roupa molhada na chuva (só lá fora; qualidade média ou alta).
func _update_wet_look(wt: WorldTime) -> void:
	var on := not indoor and wt.wetness > 0.08 and GameSettings.quality >= 1 and Biomes.desert(global_position) < 0.4
	if on == _wet_on:
		return
	_wet_on = on
	if _wet_mat == null:
		_wet_mat = ShaderMaterial.new()
		_wet_mat.shader = preload("res://shaders/npc_wet.gdshader")
	for g in _visual.find_children("*", "MeshInstance3D", true, false):
		var mi := g as MeshInstance3D
		if mi.name == "Eyes" or not mi.visible:
			continue
		mi.material_overlay = _wet_mat if on else null
		mi.set_instance_shader_parameter(&"cloth", 0.0 if mi.name == "Body" else (0.5 if String(mi.name).begins_with("Hair") else 1.0))


func _react_to_weather() -> void:
	var wt := WorldTime.instance
	if wt == null:
		return
	_update_wet_look(wt)
	if indoor or role in [Role.GUARD, Role.ESCORT, Role.SHOPKEEPER] or duel != null:
		return
	# neve fraca não espanta ninguém (na terra da neve a vida segue); só chuva ou nevasca
	var raining := wt.rain > 0.35 and Biomes.desert(global_position) < 0.4 \
		and not ((wt.snow > 0.5 or Biomes.snowland(global_position) > 0.4) and wt.storm < 0.6)
	var outdoor_kid := role in [Role.WANDER, Role.CHILD, Role.WORKER]
	if raining and outdoor_kid and job not in ["smith", "patron", "waiter", "bard", "innkeeper"] and not _going_home:
		if _anim.current_pose() != &"":
			_set_job_pose(&"")
		_anim.set_carry_pose(&"shield_head")
		_go_home()
		return
	if not raining and _anim.is_holding() == false and _job_pose == &"" and job != "porter":
		_anim.set_carry_pose(&"")
	_update_breath(wt)
	_weather_t -= 0.5
	if _weather_t > 0.0:
		return
	_weather_t = randf_range(20.0, 40.0)
	var temp := wt.temperature_at(global_position)
	if temp < 7.0 and role == Role.WANDER and _warm_t <= 0.0:
		var best := INF
		for f in get_tree().get_nodes_in_group("warm_spots"):
			var d := (f as Node3D).global_position.distance_to(global_position)
			if d < best and d < 45.0:
				best = d
				_warm_spot = (f as Node3D).global_position
		if best < INF:
			_warm_t = randf_range(25.0, 45.0)
		elif not _in_pose():
			_anim.play_use(&"rub_hands")
	elif temp > 30.0 and role in [Role.WANDER, Role.WORKER] and randf() < 0.6 and not _in_pose():
		_anim.play_use(&"wipe_face")


var _breath: BreathPuffs
var _inside_now := false   # dentro da taverna/casa (zona de interior): sem bafo nem pose de frio
var _in_t := 0.0
var _cold_here := false


## Frio: bafo saindo da boca (só de perto do jogador; longe não vale a conta).
func _update_breath(wt: WorldTime) -> void:
	var temp := wt.temperature_at(global_position)
	var now := Time.get_ticks_msec() * 0.001
	if now >= _in_t:
		_in_t = now + 0.7
		_inside_now = IndoorZone.contains(get_tree(), global_position)
	_cold_here = temp < 4.0 and not indoor and not _inside_now
	var want := temp < 7.0 and not indoor and not _inside_now and _detail == 0 and not _dead
	if want and _breath == null:
		var sk := _visual.find_children("*", "Skeleton3D", true, false)
		if sk.is_empty():
			return
		_breath = BreathPuffs.new()
		_breath.name = "Breath"
		add_child(_breath)
		if not _breath.setup(sk[0] as Skeleton3D):
			_breath.queue_free()
			_breath = null
			return
		_breath.period = randf_range(3.0, 4.0)
		_breath._t = randf() * 3.0
	if _breath:
		_breath.active = want
		_breath.strength = clampf((7.0 - temp) / 14.0, 0.2, 1.0)


func _rain_stop() -> bool:
	var wt := WorldTime.instance
	return wt != null and wt.rain > 0.35 and job not in ["smith", "bard", "waiter", "patron", "innkeeper", "cook"] \
		and not indoor and Biomes.desert(global_position) < 0.4 \
		and not ((wt.snow > 0.5 or Biomes.snowland(global_position) > 0.4) and wt.storm < 0.6)


func _warm_up(delta: float) -> Vector3:
	_warm_t -= delta
	var to := _warm_spot - global_position
	to.y = 0.0
	if _warm_t <= 0.0:
		_set_job_pose(&"")
		return Vector3.ZERO
	if to.length() > 2.2:
		_stuck_check(delta)
		return to.normalized()
	_turn_to(to, delta, 3.0)
	_set_job_pose(&"warm_hands")
	return Vector3.ZERO



## Longe, a pessoa (malha animada, cara no celular) some do desenho conforme o perfil gráfico;
## refaz na hora quando o jogador troca a qualidade.
func _apply_quality(level: int) -> void:
	var vis_end: float = [55.0, 85.0, 130.0, 180.0][clampi(level, 0, 3)]
	for g in _visual.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(g as GeometryInstance3D).visibility_range_end = vis_end
		(g as GeometryInstance3D).visibility_range_end_margin = 8.0
