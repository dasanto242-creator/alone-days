class_name PropertyStorage
extends StaticBody3D
## Móvel da casa que guarda coisas: baú (tudo), armeiro (armas, armaduras e munição) e despensa
## (comida e bebida). Abre a tela de troca do baú; só funciona com a casa comprada.

@export var kind := "chest"
var inventory := Inventory.new()

const NAMES := {"chest": "Baú da casa", "rack": "Armeiro", "pantry": "Despensa", "barn": "Celeiro"}


func _init() -> void:
	inventory.base_capacity = 40.0


func _ready() -> void:
	match kind:
		"rack":
			inventory.only = [ItemData.Category.WEAPON, ItemData.Category.AMMO, ItemData.Category.CLOTHING]
			inventory.only_label = "armas, armaduras e munição"
		"pantry":
			inventory.only = [ItemData.Category.FOOD, ItemData.Category.DRINK]
			inventory.only_label = "comida e bebida"


## Dono (casa ou terreno): o que tiver "owned". O celeiro fica dentro do nó "Barn" do terreno.
func _prop() -> Node:
	var n := get_parent()
	while n and n.get("owned") == null:
		n = n.get_parent()
		if n is Window:
			return null
	return n


func get_interaction_prompt() -> String:
	var p := _prop()
	if p and not p.get("owned"):
		return "%s (casa à venda)" % NAMES.get(kind, "Baú")
	return "Guardar / pegar"


func get_interaction_name() -> String:
	return NAMES.get(kind, "Baú")


func interact(actor: Node) -> void:
	var p := _prop()
	if p and not p.get("owned"):
		Events.notify.emit("Não é seu: a casa está à venda")
		return
	if actor is PlayerController:
		var pc := actor as PlayerController
		var to := global_position - pc.global_position
		to.y = 0.0
		if to.length() > 0.2:
			pc.face_dir(to.normalized())
		var len := pc.animator().play_use(&"trunk_open" if kind != "rack" else &"examine_object")
		pc.set("_busy", maxf(len * 0.55, 0.4))
		get_tree().create_timer(maxf(len * 0.4, 0.35), false).timeout.connect(_open.bind(actor))
		return
	_open(actor)


func _open(actor: Node) -> void:
	Sfx.play_3d(&"bag", global_position, -2.0)
	if actor.has_method("open_container"):
		actor.open_container(inventory, "%s · %.0f kg" % [NAMES.get(kind, "Baú"), inventory.capacity()])
