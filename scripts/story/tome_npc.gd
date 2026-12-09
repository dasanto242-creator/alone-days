class_name TomeNpc
extends StaticBody3D
## Tomé, o vizinho velho que guardou a égua do pai: fica na frente da cocheira, escovando o
## cavalo ou olhando o vale. "Falar com Tomé" — conta o que sabe (os Corvos, o pai, o dragão).
## Não anda pelo mundo (é a âncora do lugar onde a história começa).

const LINES := [
	"Os Corvos acampam a oeste, na beira do brejo. Leva o arco do seu pai — e volta inteiro.",
	"Seu pai não falava do passado, Elias. Mas tinha medo de alguém. Dava para ver nos olhos dele.",
	"A Estrela atende ao seu assobio de qualquer canto do vale. Ela é teimosa como ele era.",
	"Dizem que tem um dragão dormindo lá no planalto gelado, ao norte. Ninguém que subiu lá voltou montado.",
	"Quando precisar de um teto, a casinha é sua também. Não tem muito, mas tem fogo.",
]
const SEED := 410

var actor: CineActor
var _i := 0
var _t := 0.0
var _player: Node3D


func _ready() -> void:
	collision_layer = 4 | 1
	collision_mask = 0
	add_to_group("story_npcs")
	actor = CineActor.make("villager", SEED, "timber")
	actor.name = "Tome"
	add_child(actor)
	actor.floor_y = NAN
	actor.play(&"idle", 0.0)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)


func get_interaction_prompt() -> String:
	return "Falar com Tomé"


func get_interaction_name() -> String:
	return "Tomé"


func interact(actor_node: Node) -> void:
	var line: String = LINES[_i % LINES.size()]
	_i += 1
	Events.notify.emit("Tomé: \"%s\"" % line)
	actor.talk(line, minf(line.length() * 0.055, 5.0))
	actor.play(&"talk_gesture", 0.3)
	if actor_node is Node3D:
		actor.look_at_target(actor_node, 1.0)
	_t = 5.0


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	var d := global_position.distance_to(_player.global_position)
	actor.set_process(d < 60.0)
	if d > 60.0:
		return
	_t -= delta
	if d < 7.0 and _t <= 0.0:
		actor.look_at_target(_player, 0.9)
	elif d >= 7.0:
		actor.look_at_target(null, 0.0)
	if _t <= -6.0:
		_t = 0.0
		actor.play([&"idle", &"brush_horse", &"idle", &"rub_hands"][randi() % 4], 0.5)
