class_name ServicePoint
extends StaticBody3D
## Serviços das vilas:
##   sleep  — cama da hospedaria: dorme até de manhã (ou 6 h), recupera vida e fôlego.
##   repair — bigorna do ferreiro: conserta armas e armaduras gastas (preço pelo desgaste).
##   stable — cocheira: trata do seu cavalo (escova, água e feno: vida e fôlego cheios).

@export_enum("sleep", "repair", "stable") var service := "sleep"
@export var town := ""

const SLEEP_COST := 8
const STABLE_COST := 5


func _ready() -> void:
	collision_layer = 1 | 4
	add_to_group("services")


func _player() -> Node:
	return get_tree().get_first_node_in_group("player")


func _repair_cost(inv: Inventory) -> int:
	var c := 0
	for st in inv.stacks:
		var d := st.data()
		if d and d.max_durability > 0.0 and st.durability < 99.5:
			c += ceili((100.0 - st.durability) / 100.0 * maxf(d.price, 4.0) * 0.35)
	return c


func get_interaction_prompt() -> String:
	match service:
		"sleep":
			return "Dormir (%d moedas)" % SLEEP_COST
		"repair":
			var p := _player()
			var c := _repair_cost(p.get("inventory")) if p else 0
			return "Consertar equipamento (%d moedas)" % c if c > 0 else "Equipamento em ordem"
		_:
			return "Tratar do cavalo (%d moedas)" % STABLE_COST


func get_interaction_name() -> String:
	return {"sleep": "Cama da hospedaria", "repair": "Bigorna do ferreiro", "stable": "Cocheira"}[service]


func interact(actor: Node) -> void:
	var inv: Inventory = actor.get("inventory")
	match service:
		"sleep":
			if inv.count_of(&"coin") < SLEEP_COST:
				Events.notify.emit("Moedas insuficientes")
				return
			inv.consume(&"coin", SLEEP_COST)
			_sleep(actor)
		"repair":
			var c := _repair_cost(inv)
			if c == 0:
				Events.notify.emit("\"Suas coisas estão inteiras, forasteiro.\"")
				return
			if inv.count_of(&"coin") < c:
				Events.notify.emit("Moedas insuficientes (%d)" % c)
				return
			inv.consume(&"coin", c)
			for st in inv.stacks:
				var d := st.data()
				if d and d.max_durability > 0.0:
					st.durability = 100.0
			inv.changed.emit()
			Sfx.play_3d(&"forge_hammer", global_position, 0.0)
			Events.notify.emit("O ferreiro deixou tudo como novo (-%d moedas)" % c)
		"stable":
			var horse: Node = null
			var bd := 40.0
			for h in get_tree().get_nodes_in_group("horses"):
				var d := (h as Node3D).global_position.distance_to(global_position)
				if d < bd:
					bd = d
					horse = h
			if horse == null:
				Events.notify.emit("Traga seu cavalo até a cocheira")
				return
			if inv.count_of(&"coin") < STABLE_COST:
				Events.notify.emit("Moedas insuficientes")
				return
			inv.consume(&"coin", STABLE_COST)
			if "stamina" in horse:
				horse.set("stamina", 100.0)
			if "health" in horse:
				horse.set("health", horse.get("max_health") if "max_health" in horse else 100.0)
			var hc: HorseCare = horse.get("care")
			if hc:
				hc.hunger = 100.0
				hc.clean = 100.0
				hc.bond = minf(hc.bond + 2.0, 100.0)
				horse.set("stamina", hc.stamina_max())
			Events.notify.emit("O cavalariço escovou e alimentou seu cavalo (vida e fôlego cheios)")


func _sleep(actor: Node) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 110
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	get_tree().current_scene.add_child(layer)
	var tw := layer.create_tween()
	tw.tween_property(bg, "color:a", 1.0, 0.8)
	tw.tween_callback(func() -> void:
		var wt := WorldTime.instance
		if wt:
			if wt.hour >= 18.0 or wt.hour < 5.0:
				if wt.hour >= 18.0:
					wt.day += 1
				wt.hour = 7.0
			else:
				wt.hour = fmod(wt.hour + 6.0, 24.0)
		var stats: Variant = actor.get("stats")
		if stats:
			stats.set("health", 100.0)
			stats.set("stamina", 100.0)
			stats.emit_signal("stats_changed")
		Events.notify.emit("Você dormiu bem na hospedaria"))
	tw.tween_interval(0.8)
	tw.tween_property(bg, "color:a", 0.0, 0.9)
	tw.tween_callback(layer.queue_free)
