class_name Villager
extends CharacterBody3D
## Morador das vilas: passeia entre pontos da rua, para, olha em volta, conversa ("Conversar"
## dá uma dica ou um boato). Vendedores ficam atrás do balcão; guardas andam armados.
## Longe do jogador dorme (nem física nem animação), como os bandidos.

const LINES := [
	"Dizem que nas cavernas das montanhas os bandidos escondem baús cheios de prata.",
	"O ferreiro de Valdoria faz espadas de aço. Caro, mas vale cada moeda.",
	"Cuidado na estrada à noite... os do Acampamento do Corvo não perdoam ninguém.",
	"A Torre Velha caiu faz anos, mas ainda tem coisa enterrada por lá.",
	"Se tiver sede, o rio é limpo. Só não beba perto dos cavalos.",
	"Os guardas da cidade não deixam bandido passar dos portões.",
	"Uma cota de malha salva mais vidas que muita reza.",
	"Vendi umas flechas ontem para um caçador que ia subir a montanha. Não voltou.",
	"O moinho mói o trigo de três vilas. Sem ele, ninguém come pão.",
	"Dizem que tem um altar de pedra perdido lá no sul, além do rio.",
	"Ouvi um rugido sobre as montanhas. Dragão, juram os pastores.",
	"Leve tochas se for às cavernas. Dentro é breu.",
]

enum Role { WANDER, SHOPKEEPER, GUARD }

@export var role := Role.WANDER
@export var jacket_tint := Color(1, 1, 1)
@export var wander_radius := 18.0
@export var walk_speed := 1.25
## Pontos de rua por onde ele anda (globais). Vazio = em volta de onde nasceu.
@export var waypoints := PackedVector3Array()
@export var face_yaw := 0.0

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


func _ready() -> void:
	add_to_group("villagers")
	collision_layer = 64 | 4
	collision_mask = 1 | 64
	_home = global_position
	_target = _home
	_wait = randf_range(0.5, 6.0)
	_visual = $Visual
	_anim = _visual as SurvivorAnimator
	_visual.rotation.y = face_yaw if role != Role.WANDER else randf() * TAU
	_anim.tint_jacket(jacket_tint, 0.0, -1.0, true)
	# moradores não projetam sombra (no celular, cada personagem com sombra = o dobro de desenho)
	for g in _visual.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_inv.base_capacity = 99.0
	if role == Role.GUARD:
		for id in [&"jacket", &"sword", &"shield"]:
			_inv.add_item(id)
			_inv.equip(_inv.index_of(id))
		_anim.tint_jacket(Color(0.62, 0.66, 0.72), 0.65, 0.45, true)
	else:
		_inv.add_item(&"jacket")
		_inv.equip(0)
	_anim.show_equipment(_inv)


func _physics_process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	var to_p := _player.global_position - global_position
	var dist := Vector2(to_p.x, to_p.z).length()
	var asleep := dist > 60.0
	if asleep != _asleep:
		_asleep = asleep
		_anim.set_anim_active(not asleep)
		_anim.visible = dist < 80.0
	if asleep:
		_anim.visible = dist < 80.0
		return
	var desired := Vector3.ZERO
	if role == Role.SHOPKEEPER:
		# atrás do balcão; vira para o jogador quando ele chega perto
		if dist < 6.0:
			_turn_to(to_p, delta, 4.0)
		else:
			_visual.rotation.y = lerp_angle(_visual.rotation.y, face_yaw, 1.0 - exp(-2.0 * delta))
	else:
		var tt := _target - global_position
		tt.y = 0.0
		if _wait > 0.0:
			_wait -= delta
			if dist < 3.0:
				_turn_to(to_p, delta, 3.0)   # para e olha quem chegou
			if _wait <= 0.0:
				_pick_target()
		elif tt.length() < 0.7:
			_wait = randf_range(3.0, 10.0)
		else:
			desired = tt.normalized()
			if dist < 1.6:
				desired = Vector3.ZERO   # não atropela o jogador
			_stuck += delta
			if _stuck > 1.5:
				if global_position.distance_to(_last_pos) < 0.5:
					_pick_target()
				_stuck = 0.0
				_last_pos = global_position
	var hv := Vector3(velocity.x, 0, velocity.z).lerp(desired * walk_speed, 1.0 - exp(-8.0 * delta))
	velocity.x = hv.x
	velocity.z = hv.z
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = -0.5
	move_and_slide()
	if desired != Vector3.ZERO:
		_turn_to(desired, delta, 6.0)
	_anim.update_pose(Vector2(velocity.x, velocity.z).length(), 3.4, true, false, delta)


func _turn_to(dir: Vector3, delta: float, rate: float) -> void:
	_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-rate * delta))


func _pick_target() -> void:
	_stuck = 0.0
	_last_pos = global_position
	if waypoints.size() > 0:
		_target = waypoints[randi() % waypoints.size()] + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
	else:
		_target = _home + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(1.0, wander_radius)


func get_interaction_prompt() -> String:
	return "Conversar"


func get_interaction_name() -> String:
	return ["Morador", "Vendedor", "Guarda"][role]


func interact(_actor: Node) -> void:
	_wait = maxf(_wait, 4.0)
	velocity = Vector3.ZERO
	if role == Role.SHOPKEEPER:
		var shop := get_meta("shop", null) as Node
		if shop:
			Events.shop_requested.emit(shop)
			return
	var line: String = LINES[(get_instance_id() + Time.get_ticks_msec() / 4000) % LINES.size()]
	if role == Role.GUARD:
		line = ["Mantenha a espada na bainha dentro dos muros.", "Tudo calmo por aqui. Por enquanto.",
			"Bandidos na estrada do leste. Ande armado."][randi() % 3]
	Events.notify.emit("\"%s\"" % line)
