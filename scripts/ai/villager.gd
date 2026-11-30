class_name Villager
extends CharacterBody3D
## Morador das vilas com rotina pelo relógio do mundo (WorldTime):
## - 6h sai de casa; 7h–12h e 13h–18h trabalha (ferreiro martelando na bigorna, lenhador
##   rachando lenha, agricultor agachado na roça, cozinheira mexendo o caldeirão, pescador no
##   píer); ao meio-dia e no fim da tarde junta gente na praça para conversar; às 21h volta para
##   casa (entra pela porta e some). Taverneiro e fregueses ficam na taverna até tarde.
## - Crianças correm brincando de pega-pega na praça durante o dia.
## - Vendedores ficam na banca de dia; guardas vigiam o portão ou patrulham, de dia e de noite.
## - Bandido ou lobo por perto: quem não é guarda foge correndo; guardas e escoltas lutam
##   (duelo simples com o inimigo, golpes de espada animados).
## - "Conversar" dá uma dica, um boato ou um comentário da hora/clima.
## Longe do jogador dorme (sem física nem animação).

const LINES := [
	"Dizem que nas cavernas das montanhas os bandidos escondem baús cheios de prata.",
	"O ferreiro de Valdoria faz espadas de aço. Caro, mas vale cada moeda.",
	"Cuidado na estrada à noite... os do Acampamento do Corvo não perdoam ninguém.",
	"A Torre Velha caiu faz anos, mas ainda tem coisa enterrada por lá.",
	"Se tiver sede, o rio é limpo. Só não beba perto dos cavalos.",
	"Uma cota de malha salva mais vidas que muita reza.",
	"Vendi umas flechas ontem para um caçador que ia subir a montanha. Não voltou.",
	"Leve tochas se for às cavernas. Dentro é breu.",
	"Tem uma cachoeira no norte. Os velhos juram que tem uma gruta atrás da água.",
	"Um navio encalhou na praia do leste faz anos. Ninguém teve coragem de mexer no que sobrou.",
	"No deserto do sul tem uma ossada de bicho do tamanho de uma casa.",
	"O Castelo de Varn está em ruínas, mas à noite ainda se vê luz nas janelas.",
	"Lá no brejo do oeste tinha uma aldeia. Um dia todo mundo sumiu.",
	"Os lobos descem das montanhas quando escurece. Fique perto do fogo.",
	"Uma caravana sai de Valdoria quase todo dia. Os guardas cobram caro, mas protegem.",
	"Pele de lobo vende bem no alfaiate. Carne de caça também enche a barriga.",
	"Tem um templo afundado nas encostas do sudoeste. Dizem que o altar esconde uma passagem.",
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

var health := 100.0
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


func _ready() -> void:
	add_to_group("villagers")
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
	for g in _visual.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	_anim.show_equipment(_inv)
	if role == Role.CHILD:
		_visual.scale = Vector3.ONE * 0.64
		walk_speed = 2.6
		var cs := $CollisionShape3D as CollisionShape3D
		var cap := (cs.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
		cap.radius = 0.22
		cap.height = 1.15
		cs.shape = cap
		cs.position.y = 0.58


func _hour() -> float:
	return WorldTime.instance.hour if WorldTime.instance else 12.0


func is_dead() -> bool:
	return _dead


## Hora de estar em casa (quem não é guarda nem da taverna).
func _bedtime() -> bool:
	var h := _hour()
	if role in [Role.GUARD, Role.ESCORT] or indoor:
		return false
	if role == Role.CHILD:
		return h >= 19.5 or h < 7.0
	return h >= 21.0 or h < 6.0


func _physics_process(delta: float) -> void:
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
	_think -= delta
	if _think <= 0.0:
		_think = 0.5
		_look_for_threats()
		if not _going_home and _bedtime():
			_go_home()
	var desired := Vector3.ZERO
	var speed := walk_speed
	_crouch = false
	_run = false
	if has_meta("needs_help"):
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
	elif _flee_t > 0.0:
		_flee_t -= delta
		var away := global_position - _flee_from
		away.y = 0.0
		desired = away.normalized()
		speed = 3.4
		_run = true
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
	elif role == Role.SHOPKEEPER:
		if dist < 6.0:
			_turn_to(to_p, delta, 4.0)
		else:
			_visual.rotation.y = lerp_angle(_visual.rotation.y, face_yaw, 1.0 - exp(-2.0 * delta))
	elif role == Role.WORKER and _working_hours():
		desired = _work(delta, dist, to_p)
	elif role == Role.CHILD:
		desired = _play(delta)
		speed = walk_speed
		_run = desired != Vector3.ZERO
	else:
		desired = _stroll(delta, dist, to_p)
	if dist < 1.4 and duel == null and _flee_t <= 0.0 and not _going_home:
		desired = Vector3.ZERO   # não atropela o jogador
	var hv := Vector3(velocity.x, 0, velocity.z).lerp(desired * speed, 1.0 - exp(-8.0 * delta))
	velocity.x = hv.x
	velocity.z = hv.z
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = -0.5
	move_and_slide()
	if desired != Vector3.ZERO:
		_turn_to(desired, delta, 6.0)
	_anim.update_pose(Vector2(velocity.x, velocity.z).length(), 3.4, true, _crouch, delta)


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


func _working_hours() -> bool:
	var h := _hour()
	if job == "patron":
		return h >= 11.0 or h < 1.0
	return (h >= 7.0 and h < 12.0) or (h >= 13.0 and h < 18.0)


## Trabalho no lugar certo: anda até o posto e repete o gesto do ofício.
func _work(delta: float, dist: float, to_p: Vector3) -> Vector3:
	var tt := _home - global_position
	tt.y = 0.0
	if tt.length() > 0.9:
		_stuck_check(delta)
		return tt.normalized()
	_visual.rotation.y = lerp_angle(_visual.rotation.y, face_yaw, 1.0 - exp(-4.0 * delta))
	_act_t -= delta
	match job:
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
		"cook", "fish":
			if _act_t <= 0.0:
				_act_t = randf_range(5.0, 10.0)
				_anim.play_use(&"pickup")
		"patron":
			if _act_t <= 0.0:
				_act_t = randf_range(7.0, 14.0)
				_anim.play_use(&"drink")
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
		if dist < 3.0:
			_turn_to(to_p, delta, 3.0)
		else:
			var other := _nearest_villager(4.0)
			if other:
				_turn_to(other.global_position - global_position, delta, 2.0)
		if _wait <= 0.0:
			_pick_target()
		return Vector3.ZERO
	if tt.length() < 0.7:
		_wait = randf_range(3.0, 10.0) if not _social_hour() else randf_range(12.0, 30.0)
		return Vector3.ZERO
	_stuck_check(delta)
	return tt.normalized()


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
	var pts := waypoints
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
	else:
		if _flee_t <= 0.0 and best < 10.0 and randf() < 0.2:
			Events.notify.emit("\"Socorro!\"")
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
	duel_hit(amount, source as Node3D)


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
		var from := global_position + Vector3.UP * 1.5 + to.normalized() * 0.6
		var aim := prey.global_position + Vector3.UP * 0.8 + prey.velocity * (bd / 40.0) + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))
		var v := (aim - from).normalized() * 40.0
		v.y += ArrowProjectile.GRAVITY * (bd / 40.0) * 0.5
		ArrowProjectile.fire(get_parent(), from, v, 45.0, self)
		Sfx.play_3d(&"bow_release", from, -4.0)
	return Vector3.ZERO


func get_interaction_prompt() -> String:
	if has_meta("needs_help"):
		return "Ajudar"
	return "Conversar"


func get_interaction_name() -> String:
	if role == Role.CHILD:
		return "Criança"
	if role == Role.WORKER:
		return {"smith": "Ferreiro", "wood": "Lenhador", "farm": "Agricultor", "cook": "Cozinheira", "fish": "Pescador",
			"patron": "Freguês"}.get(job, "Morador")
	return ["Morador", "Vendedor", "Guarda", "Trabalhador", "Criança", "Escolta"][role]


func interact(_actor: Node) -> void:
	_wait = maxf(_wait, 4.0)
	velocity = Vector3.ZERO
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
	if role == Role.SHOPKEEPER:
		var shop := get_meta("shop", null) as Node
		if shop:
			Events.shop_requested.emit(shop)
			return
	var line: String = LINES[(get_instance_id() + Time.get_ticks_msec() / 4000) % LINES.size()]
	var h := _hour()
	if role == Role.CHILD:
		line = ["Você é um cavaleiro de verdade?", "Pega! Tá com você!", "Minha mãe disse para não falar com estranhos..."][randi() % 3]
	elif role in [Role.GUARD, Role.ESCORT]:
		line = ["Mantenha a espada na bainha dentro dos muros.", "Tudo calmo por aqui. Por enquanto.",
			"Bandidos na estrada do leste. Ande armado.", "À noite os lobos chegam até a muralha."][randi() % 4]
	elif job == "smith":
		line = "Aço bom precisa de fogo forte e braço firme. Quer uma lâmina? Fale com o armeiro da feira."
	elif job == "fish":
		line = "O mar anda bravo. Quando a tempestade vem, nem os peixes ficam."
	elif WorldTime.instance and WorldTime.instance.weather in [WorldTime.W.RAIN, WorldTime.W.STORM] and randf() < 0.5:
		line = "Que chuva... Melhor esperar na taverna, tem fogo e hidromel."
	elif h >= 18.0 and randf() < 0.3:
		line = "Já está escurecendo. Não fique na estrada depois que o sol se pôr."
	Events.notify.emit("\"%s\"" % line)
