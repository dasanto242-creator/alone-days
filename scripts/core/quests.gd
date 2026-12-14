extends Node
## Encomendas, desafios e torneios do mural (autoload "Quests").
##
## Cada mural de cidade oferece, por dia de jogo, três trabalhos tirados das águas que existem
## perto dela (os pontos de pesca a até 900 m):
##   - ENTREGA: um restaurante ou peixaria quer X kg de uma espécie, fresca. Entrega-se no
##     mural com o cooler por perto (até 15 m): os peixes saem do cooler, o pagamento é acima
##     do preço da banca.
##   - TROFÉU: pescar um exemplar de pelo menos X kg (pode soltar depois — vale o registro).
##   - DESAFIO: N espécies diferentes, soltar N peixes, ou vender R$ X em peixe.
##   - TORNEIO (dias pares, inscrição até as 11h): das 6h ao meio-dia; ganha quem somar mais
##     quilos pescados perto da cidade. Três pescadores da cidade disputam também.
## Só um trabalho por vez. Prazo vencido = falhou.

signal changed

const BUYERS := ["Restaurante Beira-Rio", "Peixaria do Zé", "Pousada Recanto Verde", "Dona Cida (festa da igreja)",
	"Bar do Tião", "Mercado Municipal", "Hotel Fazenda Pedra Branca", "Cozinha da Dona Lurdes"]
const RIVALS := ["Seu Antônio", "Toninho Carretilha", "Dona Marlene", "Juca do Barranco", "Bené", "Zé da Ponte",
	"Paulinho Isca Viva", "Tia Neide"]

var active := {}
var reputation := {}       # (legado do save)

var _check := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Events.fish_caught.connect(_on_caught)


# ---------------------------------------------------------------- ofertas

func _day() -> int:
	return WorldTime.instance.day if WorldTime.instance else 1


func _hour() -> float:
	return WorldTime.instance.hour if WorldTime.instance else 12.0


## Tipos de água perto do mural → espécies que fazem sentido ali.
func _local_species(board: Node3D) -> Array:
	var waters := {}
	for s in get_tree().get_nodes_in_group("fishing_spots"):
		if (s as Node3D).global_position.distance_to(board.global_position) < 900.0:
			waters[String(s.get("water"))] = true
	if waters.is_empty():
		waters = {"river": true, "lake": true}
	var out: Array = []
	for id in FishSpecies.ids():
		var d := FishSpecies.get_data(id)
		if d.get("legend", false):
			continue
		var w: Dictionary = d.water
		for k in waters:
			if float(w.get(k, 0.0)) >= 0.5:
				out.append(id)
				break
	return out


func offers_for(board: Node3D) -> Array:
	var town := String(board.get("town"))
	var day := _day()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%d" % [town, day])
	var sp := _local_species(board)
	if sp.is_empty():
		return []
	var out: Array = []
	# entrega
	var id: StringName = sp[rng.randi() % sp.size()]
	var d := FishSpecies.get_data(id)
	var big := FishSpecies.weight_for(id, float(d.len[1]))
	var kg := snappedf(clampf(big * rng.randf_range(0.8, 1.6), 0.5, 8.0), 0.5)
	var buyer: String = BUYERS[rng.randi() % BUYERS.size()]
	var pay := roundi(FishSpecies.value(id, kg, 1.0) * 1.7 + 25.0)
	out.append({"kind": "entrega", "town": town, "species": String(id), "kg": kg, "reward": pay, "deadline": day + 2,
		"title": "Encomenda: %.1f kg de %s" % [kg, d.name],
		"text": "%s precisa de %.1f kg de %s FRESCO (bem conservado no gelo) até o fim do dia %d.\n\nTraga o cooler até o mural de %s. Pago R$ %d — mais do que na banca." % [
			buyer, kg, String(d.name).to_lower(), day + 2, town, pay]})
	# troféu
	var id2: StringName = sp[rng.randi() % sp.size()]
	var d2 := FishSpecies.get_data(id2)
	var min_kg := snappedf(FishSpecies.weight_for(id2, lerpf(float(d2.len[0]), float(d2.len[1]), 0.72)), 0.1)
	var pay2 := roundi(80.0 + min_kg * 22.0 / maxf(float(d2.get("rarity", 1.0)), 0.3))
	out.append({"kind": "trofeu", "town": town, "species": String(id2), "kg": min_kg, "reward": pay2, "deadline": day + 3,
		"title": "Troféu: %s de %.1f kg" % [d2.name, min_kg],
		"text": "O clube de pesca de %s paga R$ %d para quem pescar um %s de pelo menos %.1f kg até o dia %d.\n\nPode soltar depois — a captura fica registrada no seu diário." % [
			town, pay2, String(d2.name).to_lower(), min_kg, day + 3]})
	# desafio
	match rng.randi() % 3:
		0:
			var n := 3 + rng.randi() % 2
			out.append({"kind": "desafio", "goal": "especies", "town": town, "need": n, "reward": 60 + n * 30, "deadline": day + 2,
				"title": "Desafio: %d espécies" % n,
				"text": "Desafio do mural: pescar %d espécies diferentes até o dia %d. Vale qualquer água. Prêmio: R$ %d." % [n, day + 2, 60 + n * 30]})
		1:
			var n2 := 3 + rng.randi() % 3
			out.append({"kind": "desafio", "goal": "soltar", "town": town, "need": n2, "reward": 40 + n2 * 20, "deadline": day + 2,
				"title": "Pesque e solte: %d peixes" % n2,
				"text": "Campanha da prefeitura pelo rio: solte %d peixes de volta na água até o dia %d. Prêmio: R$ %d e fama na cidade." % [n2, day + 2, 40 + n2 * 20]})
		_:
			var v := 150 + (rng.randi() % 4) * 50
			out.append({"kind": "desafio", "goal": "vender", "town": town, "need": v, "reward": roundi(v * 0.3), "deadline": day + 3,
				"title": "Meta: vender R$ %d em peixe" % v,
				"text": "A cooperativa de %s dá um bônus de R$ %d para quem vender R$ %d em peixe nas bancas até o dia %d." % [town, roundi(v * 0.3), v, day + 3]})
	# torneio (dias pares, inscrição até as 11h)
	if day % 2 == 0 and _hour() < 11.0:
		var fee := 30
		out.append({"kind": "torneio", "town": town, "fee": fee, "reward": 450, "deadline": day, "start": 6.0, "end": 12.0,
			"title": "Torneio de pesca de %s" % town, "pos": [board.global_position.x, board.global_position.z],
			"text": "TORNEIO HOJE, das 6h ao meio-dia. Inscrição R$ %d. Vale o peso somado de tudo que pescar a até 1,5 km da cidade (pode soltar depois de pesar).\n\n1º lugar R$ 450 · 2º R$ 200 · 3º R$ 80." % fee})
	return out


# ---------------------------------------------------------------- aceitar / desistir

func accept(offer: Dictionary) -> void:
	var o := offer.duplicate(true)
	if String(o.get("kind", "")) == "torneio" and not o.has("state"):
		var p := get_tree().get_first_node_in_group("player")
		var inv: Inventory = p.get("inventory") if p else null
		var fee := int(o.get("fee", 0))
		if inv and inv.count_of(&"coin") < fee:
			Events.notify.emit("A inscrição custa R$ %d" % fee)
			return
		if inv:
			inv.consume(&"coin", fee)
		o["rivals"] = _rivals(o)
	if not o.has("state"):
		o["state"] = "going"
	if not o.has("count"):
		o["count"] = 0
	if not o.has("seen"):
		o["seen"] = {}
	active = o
	changed.emit()


func _rivals(o: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%d:rivais" % [o.town, _day()])
	var names := RIVALS.duplicate()
	var out: Array = []
	for i in 3:
		var nm: String = names.pop_at(rng.randi() % names.size())
		out.append({"name": nm, "kg": snappedf(rng.randf_range(2.0, 9.5) * (1.0 + i * 0.1), 0.1)})
	return out


func abandon(tell := true) -> void:
	if tell and not active.is_empty():
		Events.notify.emit("Desistiu: %s" % active.get("title", ""))
	active = {}
	changed.emit()


# ---------------------------------------------------------------- progresso

func _on_caught(c: Dictionary) -> void:
	if active.is_empty() or active.state != "going":
		return
	match String(active.kind):
		"trofeu":
			if String(c.id) == String(active.species) and float(c.kg) >= float(active.kg):
				_done("Troféu conseguido: %s de %.2f kg! Volte ao mural de %s." % [FishSpecies.display_name(StringName(c.id)), float(c.kg), active.town])
		"desafio":
			if String(active.goal) == "especies":
				var seen: Dictionary = active.seen
				seen[String(c.id)] = true
				active.count = seen.size()
				if int(active.count) >= int(active.need):
					_done("Desafio cumprido: %d espécies! Volte ao mural de %s." % [int(active.count), active.town])
				else:
					changed.emit()
		"torneio":
			var h := _hour()
			var p := get_tree().get_first_node_in_group("player") as Node3D
			var at: Array = active.pos
			if _day() == int(active.deadline) and h >= float(active.start) and h < float(active.end) and p \
					and Vector2(p.global_position.x - float(at[0]), p.global_position.z - float(at[1])).length() < 1500.0:
				active.count = snappedf(float(active.count) + float(c.kg), 0.01)
				Events.notify.emit("Torneio: +%.2f kg (total %.2f kg, %dº lugar)" % [float(c.kg), float(active.count), tournament_place()])
				changed.emit()


func on_released() -> void:
	if not active.is_empty() and active.state == "going" and active.kind == "desafio" and active.goal == "soltar":
		active.count = int(active.count) + 1
		if int(active.count) >= int(active.need):
			_done("Desafio cumprido: %d peixes soltos! Volte ao mural de %s." % [int(active.count), active.town])
		else:
			changed.emit()


func on_fish_sold(_town: String, _count: int, value: int) -> void:
	if not active.is_empty() and active.state == "going" and active.kind == "desafio" and active.goal == "vender":
		active.count = int(active.count) + value
		if int(active.count) >= int(active.need):
			_done("Meta de vendas batida! Volte ao mural de %s." % active.town)
		else:
			changed.emit()


func _done(msg: String) -> void:
	active.state = "done"
	Events.notify.emit(msg)
	Sfx.play_2d(&"cheers", -10.0)
	changed.emit()


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0 or active.is_empty() or WorldTime.instance == null:
		return
	_check = 1.0
	var day := _day()
	if active.kind == "torneio" and active.state == "going":
		if day > int(active.deadline) or _hour() >= float(active.end):
			_finish_tournament()
		return
	if active.state == "going" and day > int(active.deadline):
		Events.notify.emit("Prazo vencido: %s" % active.title)
		active = {}
		changed.emit()


func tournament_place() -> int:
	var mine := float(active.get("count", 0.0))
	var place := 1
	for r in active.get("rivals", []):
		if float(r.kg) > mine:
			place += 1
	return place


func _finish_tournament() -> void:
	var place := tournament_place()
	var prizes := [0, 450, 200, 80, 0]
	var prize: int = prizes[clampi(place, 0, 4)]
	var lines: Array = ["Resultado — %s" % active.title, ""]
	var table: Array = [{"name": "Você", "kg": float(active.count)}]
	table.append_array(active.rivals)
	table.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.kg) > float(b.kg))
	for i in table.size():
		lines.append("%dº  %s — %.2f kg" % [i + 1, table[i].name, float(table[i].kg)])
	Events.note_requested.emit("Torneio encerrado", "\n".join(lines))
	if prize > 0 and float(active.count) > 0.0:
		active.reward = prize
		active.state = "done"
		if place == 1:
			Reputation.deed("torneios_vencidos", Vector3(float(active.pos[0]), 0, float(active.pos[1])))
		Events.notify.emit("Você ficou em %dº lugar! Busque o prêmio no mural." % place)
	else:
		Events.notify.emit("Torneio encerrado: %dº lugar. Fica para a próxima." % place)
		active = {}
	changed.emit()


func objective_text() -> String:
	if active.is_empty():
		return ""
	if active.state == "done":
		return "Concluído — receba no mural de %s" % active.town
	match String(active.kind):
		"entrega":
			return "Levar %.1f kg de %s fresco ao mural de %s (até o dia %d)" % [float(active.kg),
				FishSpecies.display_name(StringName(active.species)).to_lower(), active.town, int(active.deadline)]
		"trofeu":
			return "Pescar %s de %.1f kg ou mais (até o dia %d)" % [FishSpecies.display_name(StringName(active.species)).to_lower(),
				float(active.kg), int(active.deadline)]
		"desafio":
			match String(active.goal):
				"especies":
					return "Espécies diferentes: %d / %d" % [int(active.count), int(active.need)]
				"soltar":
					return "Peixes soltos: %d / %d" % [int(active.count), int(active.need)]
				"vender":
					return "Vendido: R$ %d / %d" % [int(active.count), int(active.need)]
		"torneio":
			return "Torneio (6h–12h): %.2f kg — você está em %dº" % [float(active.count), tournament_place()]
	return ""


## Entrega no mural. Retorna a mensagem do resultado ("" = nada a entregar).
func turn_in(board: Node3D) -> String:
	if active.is_empty() or String(board.get("town")) != String(active.town):
		return ""
	if active.state == "done":
		return _pay(board)
	if active.kind != "entrega":
		return ""
	var c: Cooler = null
	var bd := 15.0
	for n in get_tree().get_nodes_in_group("coolers"):
		var dd := (n as Node3D).global_position.distance_to(board.global_position)
		if dd < bd:
			bd = dd
			c = n as Cooler
	if c == null:
		return "Traga o cooler até perto do mural (15 m)."
	var pick: Array = []
	var sum := 0.0
	for i in c.fish.size():
		var f: Dictionary = c.fish[i]
		if String(f.id) == String(active.species) and float(f.get("fresh", 1.0)) >= 0.5:
			pick.append(i)
			sum += float(f.kg)
			if sum >= float(active.kg):
				break
	if sum < float(active.kg):
		return "No cooler só tem %.1f kg de %s em bom estado (faltam %.1f kg)." % [sum,
			FishSpecies.display_name(StringName(active.species)).to_lower(), float(active.kg) - sum]
	pick.reverse()
	for i in pick:
		c.take_fish(int(i))
	return _pay(board)


func _pay(board: Node3D) -> String:
	var p := get_tree().get_first_node_in_group("player")
	var inv: Inventory = p.get("inventory") if p else null
	var r := int(active.reward)
	if inv:
		inv.add_item(&"coin", r)
	CatchLog.sold(r)
	Reputation.contract_done(String(active.town))
	var msg := "%s — recebeu R$ %d" % [active.title, r]
	Sfx.play_3d(&"coin", board.global_position + Vector3.UP, 0.0)
	active = {}
	changed.emit()
	return msg


func reputation_in(town: String) -> int:
	return int(reputation.get(town, 0))


func change_reputation(town: String, d: int) -> void:
	reputation[town] = reputation_in(town) + d
