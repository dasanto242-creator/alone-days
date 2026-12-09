class_name FatherCacheHatch
extends StaticBody3D
## Alçapão no piso da casa queimada: o esconderijo do pai. Se o jogador ainda não pegou o que
## estava no baú (abertura desligada ou jogo antigo), "Abrir o baú do seu pai" entrega tudo.


func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	add_to_group("story_refresh")


## Depois de carregar o jogo / da abertura: alçapão aberto se o baú já foi pego.
func refresh_story() -> void:
	if Story.cache_taken:
		open_visual(get_parent() as Node3D)


func get_interaction_prompt() -> String:
	return "" if Story.cache_taken else "Abrir o baú do seu pai"


func get_interaction_name() -> String:
	return "Alçapão"


func interact(actor: Node) -> void:
	if Story.cache_taken or not actor is PlayerController:
		return
	var p := actor as PlayerController
	var len := p.animator().play_use(&"trunk_open")
	p.set("_busy", len)
	open_visual(get_parent() as Node3D)
	get_tree().create_timer(len * 0.6, false).timeout.connect(func() -> void:
		Story.give_cache(p)
		Events.notify.emit("Mochila, o arco do seu pai, espada, flechas e uma carta")
		SaveGame.request("baú do pai"))


## Tampa do alçapão e do baú abertas (sem animação: a abertura anima por conta própria).
static func open_visual(hatch: Node3D) -> void:
	if hatch == null:
		return
	var lid := hatch.get_node_or_null("Lid") as Node3D
	if lid:
		lid.rotation.x = -1.75
	var cl := hatch.get_node_or_null("FatherChest/Lid") as Node3D
	if cl:
		cl.rotation.x = -1.9
	var deb := hatch.get_parent().get_node_or_null("Present/HatchDebris") as Node3D
	if deb:
		deb.visible = false
