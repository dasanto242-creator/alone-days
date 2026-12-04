class_name InnService
extends Node3D
## Hospedaria (andar de cima da taverna): o hospedeiro aluga quartos de três níveis. Alugar dá
## a chave: a porta do quarto destranca e a cama pode ser usada até o meio-dia do dia seguinte.
## Alguns quartos podem estar ocupados por outros viajantes (muda a cada dia).

const TIERS := ["Quarto simples", "Quarto comum", "Suíte"]
const PRICES := [6, 12, 25]
const DESCR := ["cama de palha, banquinho e uma vela", "cama com cobertor, mesa, baú e janela",
	"cama de dossel, lareira, tapete, armário e escrivaninha"]

@export var town := ""
## Um por quarto: [porta (NodePath), cama (NodePath), nível 0..2]
@export var rooms: Array = []

var _rented := -1
var _until_day := 0
var _until_hour := 12.0


func _ready() -> void:
	add_to_group("inns")


static func nearest(tree: SceneTree, p: Vector3, max_d := 40.0) -> InnService:
	var best: InnService = null
	var bd := max_d
	for n in tree.get_nodes_in_group("inns"):
		var d := (n as Node3D).global_position.distance_to(p)
		if d < bd:
			bd = d
			best = n as InnService
	return best


func _now_past_due() -> bool:
	var wt := WorldTime.instance
	if wt == null:
		return false
	return wt.day > _until_day or (wt.day == _until_day and wt.hour >= _until_hour)


func has_access(room: int) -> bool:
	if _rented != room:
		return false
	if _now_past_due():
		_checkout()
		return false
	return true


func rented_room() -> int:
	if _rented >= 0 and _now_past_due():
		_checkout()
	return _rented


func _checkout() -> void:
	_rented = -1
	var p := get_tree().get_first_node_in_group("player")
	if p:
		var inv: Inventory = p.get("inventory")
		if inv and inv.count_of(&"room_key") > 0:
			inv.consume(&"room_key", inv.count_of(&"room_key"))
	Events.notify.emit("A estadia na hospedaria de %s acabou" % town)


## Quarto ocupado por outro hóspede hoje (sorteio fixo por dia: muda de um dia para o outro).
func taken_today(room: int) -> bool:
	if room == _rented:
		return false
	var day := WorldTime.instance.day if WorldTime.instance else 1
	return (hash(town) + day * 31 + room * 7) % 5 == 0


## Conversa com o hospedeiro: lista os quartos com preço e situação.
func open_desk(actor: Node) -> void:
	var opts: Array = []
	var mine := rented_room()
	if mine >= 0:
		Events.notify.emit("\"Seu quarto é o %s, lá em cima. Fica com ele até o meio-dia.\"" % TIERS[_tier(mine)].to_lower())
	for i in rooms.size():
		var tier := _tier(i)
		var label := "%s — %d moedas" % [TIERS[tier], PRICES[tier]]
		var dis := false
		if i == mine:
			label = "%s (alugado)" % TIERS[tier]
			dis = true
		elif taken_today(i):
			label += " (ocupado)"
			dis = true
		opts.append({"text": label, "cb": rent.bind(i, actor), "disabled": dis})
	opts.append({"text": "Só olhando, obrigado", "cb": Callable()})
	ChoicePanel.show_choices("Hospedaria de %s\nSimples: %s. Comum: %s. Suíte: %s." % [town, DESCR[0], DESCR[1], DESCR[2]],
		opts, true)


func _tier(i: int) -> int:
	return int((rooms[i] as Array)[2]) if i < rooms.size() else 0


func rent(i: int, actor: Node) -> bool:
	var inv: Inventory = actor.get("inventory")
	var price: int = PRICES[_tier(i)]
	if inv == null or inv.count_of(&"coin") < price:
		Events.notify.emit("\"Sem moedas, sem quarto. São %d.\"" % price)
		return false
	inv.consume(&"coin", price)
	_rented = i
	var wt := WorldTime.instance
	_until_day = (wt.day if wt else 1) + (1 if (wt == null or wt.hour >= 6.0) else 0)
	_until_hour = 12.0
	if inv.count_of(&"room_key") == 0:
		inv.add_item(&"room_key")
	Sfx.play_3d(&"coin", global_position + Vector3.UP, -6.0)
	Events.notify.emit("\"Aqui está a chave. %s: suba a escada, %s.\"" % [TIERS[_tier(i)], _where(i)])
	return true


func _where(i: int) -> String:
	return ["primeira porta", "porta do meio", "última porta, no fundo"][clampi(i, 0, 2)]


func bed(i: int) -> Bed:
	return get_node_or_null((rooms[i] as Array)[1]) as Bed


func door(i: int) -> Node:
	return get_node_or_null((rooms[i] as Array)[0])
