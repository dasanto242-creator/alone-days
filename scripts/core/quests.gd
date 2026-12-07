extends Node
## Contratos (missões secundárias) dos quadros de avisos das vilas e da cidade.
##
## Cada quadro oferece contratos gerados para a região (a partir de uma semente por dia):
##   lobos       — uma alcateia ataca o gado perto da vila: abater todos.
##   recompensa  — um bandido procurado acampou na região: derrotar o chefe.
##   mercadorias — ladrões levaram um fardo da feira: recuperar no esconderijo e devolver.
##   desaparecido— alguém sumiu perto de umas ruínas: achar e trazer de volta em segurança.
##   colheita    — o lavrador precisa de braços: colher os feixes de trigo da lavoura.
##   ruinas      — o mestre-escola quer saber o que há num lugar esquecido: encontrar o lugar.
##   caca        — o caçador da vila encomenda troféus (presas, galhadas, peles): caçar e entregar.
##   lendario    — (vila que gosta do jogador) caçadores pagam pela cabeça de um bicho lendário.
##   expedicao   — (fama alta) um comerciante/sábio financia a busca de uma relíquia numa
##                 masmorra esquecida; termina com a masmorra descoberta e a relíquia entregue.
## Um contrato por vez. Objetivo no topo da tela e losango amarelo no mapa e no minimapa.
## Ao terminar, volte ao quadro para receber (moedas e, às vezes, um item).

signal changed

const KINDS := ["lobos", "recompensa", "mercadorias", "desaparecido", "colheita", "ruinas", "caca"]
## Encomendas de caça: [item, quantidade, bicho que dá, título]
const HUNT_ORDERS := [[&"tusks", 2, "boar", "Presas de javali"], [&"antlers", 2, "deer", "Galhadas para o arqueiro"],
	[&"fangs", 3, "wolf", "Presas de lobo"], [&"boar_hide", 2, "boar", "Couro para o curtidor"],
	[&"deer_hide", 3, "deer", "Peles para o alfaiate"]]
const NAMES := ["Caolho", "Mão-Rubra", "Velho Brás", "Dente-de-Lobo", "Marta Ruiva", "Corvo"]
const LOST := ["o filho do moleiro", "a pastora Inês", "o velho Tomé", "o aprendiz do ferreiro"]

var active := {}          # contrato aceito (vazio = nenhum)
## Reputação por vila: sobe a cada contrato entregue, cai se o jogador machuca moradores.
var reputation := {}
var _nodes: Array = []    # coisas criadas para o contrato (lobos, bandidos, baú, feixes...)
var _hud: Label
var _check := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Events.place_discovered.connect(_on_discovered)


# ---------------------------------------------------------------- ofertas

## Contratos que um quadro mostra hoje (mudam a cada dia do jogo).
func offers_for(board: Node3D) -> Array:
	var day := WorldTime.instance.day if WorldTime.instance else 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(board.get("town")) + day * 7907
	var kinds := KINDS.duplicate()
	var out: Array = []
	for k in 3:
		var kind: String = kinds.pop_at(rng.randi() % kinds.size())
		var o := _make_offer(kind, board, rng)
		if not o.is_empty():
			out.append(o)
	# boa fama abre trabalhos especiais
	var hon := Reputation.honor(String(board.get("town")))
	if hon >= 15.0:
		var o2 := _make_offer("lendario", board, rng)
		if not o2.is_empty():
			out.append(o2)
	if hon >= 40.0 or Reputation.deed_count("convite") > 0:
		var o3 := _make_offer("expedicao", board, rng)
		if not o3.is_empty():
			out.append(o3)
	return out


func _make_offer(kind: String, board: Node3D, rng: RandomNumberGenerator) -> Dictionary:
	var town: String = board.get("town")
	var home := board.global_position
	var away := home + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(170.0, 320.0)
	match kind:
		"lobos":
			return {"kind": kind, "town": town, "title": "Lobos no pasto", "reward": 55, "at": away,
				"text": "Uma alcateia está matando as ovelhas perto de %s. Abata os lobos e volte ao quadro.\nRecompensa: 55 moedas." % town}
		"recompensa":
			var nm: String = NAMES[rng.randi() % NAMES.size()]
			return {"kind": kind, "town": town, "title": "Procurado: %s" % nm, "reward": 90, "at": away, "boss": nm,
				"text": "%s e seu bando assaltam quem passa pela estrada. Ele foi visto acampado na região (marcado no mapa).\nVivo ou morto. Recompensa: 90 moedas." % nm}
		"mercadorias":
			return {"kind": kind, "town": town, "title": "Mercadorias roubadas", "reward": 60, "at": away,
				"text": "Ladrões levaram um fardo de tecidos da feira de %s e esconderam num baú no acampamento deles. Recupere o fardo e traga de volta.\nRecompensa: 60 moedas." % town}
		"desaparecido":
			var who: String = LOST[rng.randi() % LOST.size()]
			var site := _nearest_ruin(home, rng)
			if site == Vector3.INF:
				return {}
			return {"kind": kind, "town": town, "title": "Desaparecido", "reward": 50, "at": site, "who": who,
				"text": "Procura-se %s, que saiu para as bandas das ruínas e não voltou. Encontre e traga de volta para %s.\nRecompensa: 50 moedas." % [who, town]}
		"colheita":
			var farm := _farm_spot(board)
			return {"kind": kind, "town": town, "title": "Braços para a colheita", "reward": 30, "at": farm,
				"text": "O lavrador de %s está sozinho com a colheita. Junte 5 feixes de trigo na lavoura e traga ao quadro.\nRecompensa: 30 moedas e pão." % town}
		"caca":
			var order: Array = HUNT_ORDERS[rng.randi() % HUNT_ORDERS.size()]
			var d0 := Items.get_item(order[0])
			return {"kind": kind, "town": town, "title": "Encomenda: %s" % order[3], "reward": 40 + 15 * int(order[1]), "at": away,
				"item": order[0], "qty": order[1], "species": order[2],
				"text": "O caçador de %s precisa de %d × %s. Há bichos assim para os lados marcados no mapa.\nRecompensa: %d moedas e flechas de caça." % [
					town, int(order[1]), d0.display_name if d0 else String(order[0]), 40 + 15 * int(order[1])]}
		"lendario":
			for id in Hunting.LEGEND_SPOTS:
				if Hunting.killed.has(id):
					continue
				var L: Dictionary = Hunting.LEGEND_SPOTS[id]
				var nm: String = Animal.LEGENDS[id].name
				var when: String = {"dawn_dusk": "só aparece de manhãzinha ou ao entardecer", "night": "só sai à noite", "any": "anda por lá a qualquer hora"}[L.when]
				return {"kind": kind, "town": town, "title": "Caça lendária: %s" % nm, "reward": 260, "at": L.at, "legend": id,
					"text": "A guilda de caçadores de %s paga 260 moedas pela cabeça do %s. Foi visto ao %s (região marcada no mapa) e %s. Siga os rastros enormes.\nRecompensa: 260 moedas e fama." % [
						town, nm, Rumors.direction_word(home, L.at), when]}
			return {}
		"expedicao":
			var dg := Dungeons.offer_target(home)
			if dg.is_empty():
				return {}
			return {"kind": kind, "town": town, "title": "Expedição: %s" % dg.relic_name, "reward": 300, "at": dg.at,
				"relic": dg.relic, "site": dg.name,
				"text": "%s\nRecompensa: 300 moedas, e a relíquia vale fama." % dg.pitch}
		"ruinas":
			var d := _undiscovered(home, rng)
			if d == null:
				return {}
			return {"kind": kind, "town": town, "title": "O lugar esquecido", "reward": 45, "at": d.global_position,
				"site": d.get("place_name"),
				"text": "O mestre-escola de %s quer saber se é verdade o que contam de um lugar esquecido (marcado no mapa, mais ou menos). Vá até lá e volte para contar.\nRecompensa: 45 moedas." % town}
	return {}


func _nearest_ruin(home: Vector3, rng: RandomNumberGenerator) -> Vector3:
	var best := Vector3.INF
	var bd := INF
	for d in get_tree().get_nodes_in_group("discovery_sites") + get_tree().get_nodes_in_group("map_labels"):
		if d is Settlement:
			continue
		var p := (d as Node3D).global_position
		var dd := p.distance_to(home) + rng.randf() * 120.0
		if dd > 120.0 and dd < bd:
			bd = dd
			best = p
	return best


func _undiscovered(home: Vector3, rng: RandomNumberGenerator) -> Node3D:
	var best: Node3D = null
	var bd := INF
	for d in get_tree().get_nodes_in_group("discovery_sites"):
		if d.get("discovered"):
			continue
		var dd := (d as Node3D).global_position.distance_to(home) + rng.randf() * 200.0
		if dd < bd:
			bd = dd
			best = d
	return best


func _farm_spot(board: Node3D) -> Vector3:
	var s := board.get_parent()
	while s and not (s is Settlement):
		s = s.get_parent()
	if s:
		var farm: Array = (s as Settlement).spots.get("farm", [])
		if not farm.is_empty():
			return (s as Node3D).to_global(farm[0][0])
	return board.global_position + Vector3(25, 0, 10)


# ---------------------------------------------------------------- aceitar / acompanhar

func accept(offer: Dictionary) -> void:
	abandon(false)
	active = offer.duplicate()
	active["state"] = "going"
	active["count"] = 0
	match String(active.kind):
		"lobos":
			var wl := get_tree().get_first_node_in_group("wildlife")
			if wl:
				_nodes = wl.spawn_wolves_at(_ground(active.at), 3)
		"recompensa":
			var ed := get_tree().get_first_node_in_group("event_director")
			for k in 3:
				var b: Node3D = ed.call("_bandit", (active.at as Vector3) + Vector3(k * 2.5, 0, k * 1.5), 0.75 if k == 0 else 0.5)
				if k == 0:
					b.set_meta("boss", active.boss)
					b.set("max_health", 220.0)
					b.set("health", 220.0)
					(b.get_node("Visual") as Node3D).scale = Vector3.ONE * 1.15
				_nodes.append(b)
		"mercadorias":
			var ed := get_tree().get_first_node_in_group("event_director")
			for k in 2:
				_nodes.append(ed.call("_bandit", (active.at as Vector3) + Vector3(k * 3.0, 0, 2.0), 0.5))
			var chest := _make_chest(_ground((active.at as Vector3) + Vector3(-2, 0, -2)))
			_nodes.append(chest)
		"desaparecido":
			var ed := get_tree().get_first_node_in_group("event_director")
			var v: Villager = ed.call("_villager", (active.at as Vector3) + Vector3(6, 0, 4), Villager.Role.WANDER)
			v.set_meta("lost", active.who)
			v.wander_radius = 2.0
			_nodes.append(v)
		"caca":
			var wl := get_tree().get_first_node_in_group("wildlife") as Wildlife
			if wl:
				match String(active.species):
					"boar":
						_nodes.append_array(wl.spawn_boars_at(_ground(active.at), 3, 1))
					"deer":
						_nodes.append_array(wl.spawn_deer_at(_ground(active.at), 4))
					"wolf":
						_nodes.append_array(wl.spawn_wolves_at(_ground(active.at), 3))
		"expedicao":
			Dungeons.reveal(String(active.site))
		"colheita":
			for k in 5:
				var sheaf := StaticBody3D.new()
				sheaf.set_script(load("res://scripts/world/sheaf.gd"))
				get_tree().current_scene.add_child(sheaf)
				var off := Vector3(cos(k * 1.3) * (4.0 + k * 1.6), 0, sin(k * 1.3) * (4.0 + k * 1.6))
				sheaf.global_position = _ground((active.at as Vector3) + off)
				_nodes.append(sheaf)
	var marker := Node3D.new()
	marker.name = "QuestMarker"
	marker.add_to_group("quest_markers")
	get_tree().current_scene.add_child(marker)
	marker.global_position = active.at
	_nodes.append(marker)
	Events.notify.emit("Contrato aceito: %s" % active.title)
	changed.emit()


func abandon(tell := true) -> void:
	for n in _nodes:
		if is_instance_valid(n) and not (n is Villager and n.get_meta("lost", "") == ""):
			(n as Node).queue_free()
	_nodes.clear()
	if tell and not active.is_empty():
		Events.notify.emit("Contrato abandonado")
	active = {}
	changed.emit()


## Baú do esconderijo (com o fardo roubado dentro).
func _make_chest(at: Vector3) -> StaticBody3D:
	var chest := StaticBody3D.new()
	chest.set_script(load("res://scripts/world/loot_chest.gd"))
	chest.set("chest_name", "Esconderijo dos ladrões")
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, 0.55, 0.6)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.24, 0.14)
	bm.material = mat
	mi.mesh = bm
	mi.position.y = 0.28
	chest.add_child(mi)
	var lid := MeshInstance3D.new()
	lid.name = "Lid"
	var lm := BoxMesh.new()
	lm.size = Vector3(1.04, 0.12, 0.64)
	lm.material = mat
	lid.mesh = lm
	lid.position = Vector3(0, 0.6, 0)
	chest.add_child(lid)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.0, 0.7, 0.6)
	cs.shape = bs
	cs.position.y = 0.35
	chest.add_child(cs)
	get_tree().current_scene.add_child(chest)
	chest.global_position = at
	chest.set("_filled", true)
	(chest.get("inventory") as Inventory).add_item(&"stolen_goods", 1)
	(chest.get("inventory") as Inventory).add_item(&"coin", 12)
	return chest


func objective_text() -> String:
	if active.is_empty():
		return ""
	if active.state == "done":
		return "%s — volte ao quadro de %s" % [active.title, active.town]
	match String(active.kind):
		"lobos":
			return "%s — lobos abatidos: %d/3" % [active.title, active.count]
		"recompensa":
			return "%s — derrote %s" % [active.title, active.boss]
		"mercadorias":
			return "%s — recupere o fardo no baú dos ladrões" % active.title
		"desaparecido":
			if active.state == "escort":
				return "%s — leve %s até %s" % [active.title, active.who, active.town]
			return "%s — encontre %s" % [active.title, active.who]
		"colheita":
			return "%s — feixes de trigo: %d/5" % [active.title, _player_count(&"wheat")]
		"caca":
			var d0 := Items.get_item(active.item)
			return "%s — %s: %d/%d" % [active.title, d0.display_name if d0 else "", _player_count(active.item), int(active.qty)]
		"lendario":
			return "%s — encontre o rastro e abata o bicho" % active.title
		"expedicao":
			return "%s — traga a relíquia de %s" % [active.title, active.site]
		"ruinas":
			return "%s — encontre o lugar marcado" % active.title
	return active.title


## Entrega no quadro. Retorna a mensagem (ou "" se ainda não terminou).
func turn_in(board: Node3D) -> String:
	SaveGame.request("contrato")
	if active.is_empty() or active.state != "done" or String(board.get("town")) != String(active.town):
		return ""
	var player := get_tree().get_first_node_in_group("player")
	var inv: Inventory = player.get("inventory")
	match String(active.kind):
		"mercadorias":
			inv.consume(&"stolen_goods", 1)
		"colheita":
			inv.consume(&"wheat", 5)
			inv.add_item(&"bread", 2)
		"caca":
			inv.consume(active.item, int(active.qty))
			inv.add_item(&"arrow_broad", 10)
			Reputation.deed("encomendas_caca", (board as Node3D).global_position)
		"lendario":
			Reputation.add_honor(String(active.town), 10.0, 0.5)
		"expedicao":
			inv.consume(active.relic, 1)
			Reputation.deed("reliquias", (board as Node3D).global_position)
			Reputation.deed("ruinas")
	inv.add_item(&"coin", int(active.reward))
	reputation[String(active.town)] = clampi(reputation_in(String(active.town)) + 1, -5, 10)
	Reputation.contract_done(String(active.town))
	if String(active.kind) == "recompensa":
		Reputation.bounty_collected((board as Node3D).global_position)
	var msg := "%s concluído! +%d moedas" % [active.title, int(active.reward)]
	for n in _nodes:
		if is_instance_valid(n) and n.is_in_group("quest_markers"):
			n.queue_free()
	_nodes.clear()
	active = {}
	changed.emit()
	return msg


func reputation_in(town: String) -> int:
	return int(reputation.get(town, 0))


func change_reputation(town: String, d: int) -> void:
	if town.is_empty():
		return
	reputation[town] = clampi(reputation_in(town) + d, -5, 10)
	Reputation.add_honor(town, d * 6.0)


func _player_count(id: StringName) -> int:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return 0
	var inv: Inventory = player.get("inventory")
	return inv.count_of(id) if inv else 0


func _process(delta: float) -> void:
	_update_hud()
	if active.is_empty() or active.state == "done":
		return
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.5
	var done := false
	match String(active.kind):
		"lobos":
			var alive := _nodes.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n is Animal and not (n as Animal).is_dead())
			active.count = 3 - alive.size()
			done = alive.is_empty()
		"recompensa":
			var boss: Variant = _nodes[0] if not _nodes.is_empty() else null
			done = boss == null or not is_instance_valid(boss) or (boss as Bandit).is_dead()
		"mercadorias":
			done = _player_count(&"stolen_goods") > 0
		"desaparecido":
			var v: Variant = _nodes[0] if not _nodes.is_empty() else null
			if v == null or not is_instance_valid(v) or (v as Villager).is_dead():
				Events.notify.emit("%s não sobreviveu..." % active.who)
				abandon(false)
				return
			if (v as Node).get_meta("found", false):
				active.state = "escort"
				var town := _town_node(active.town)
				if town and (v as Node3D).global_position.distance_to(town.global_position) < float(town.get("radius")) + 10.0:
					(v as Villager).follow = null
					(v as Node).remove_meta("lost")
					Events.notify.emit("\"Cheguei em casa! Obrigado!\"")
					done = true
		"colheita":
			done = _player_count(&"wheat") >= 5
		"caca":
			done = _player_count(active.item) >= int(active.qty)
		"lendario":
			done = Hunting.killed.has(String(active.legend))
		"expedicao":
			done = _player_count(active.relic) > 0
	if done:
		active.state = "done"
		Events.notify.emit("Objetivo cumprido: volte ao quadro de %s" % active.town)
		var town := _town_node(active.town)
		for n in _nodes:
			if is_instance_valid(n) and n.is_in_group("quest_markers") and town:
				(n as Node3D).global_position = town.global_position
		changed.emit()


func on_animal_killed(_a: Animal) -> void:
	_check = 0.0


func _on_discovered(place: String) -> void:
	if not active.is_empty() and active.kind == "ruinas" and active.state == "going" and place == String(active.site):
		active.state = "done"
		Events.notify.emit("Você encontrou %s. Volte ao quadro de %s" % [place, active.town])
		var town := _town_node(active.town)
		for n in _nodes:
			if is_instance_valid(n) and n.is_in_group("quest_markers") and town:
				(n as Node3D).global_position = town.global_position
		changed.emit()


func _town_node(town: String) -> Node3D:
	for s in get_tree().get_nodes_in_group("settlements"):
		if s.get("place_name") == town:
			return s
	return null


func _ground(p: Vector3) -> Vector3:
	var world := get_tree().current_scene as Node3D
	if world == null:
		var pl := get_tree().get_first_node_in_group("player") as Node3D
		world = pl
	if world == null:
		return p
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400, p.z), Vector3(p.x, -100, p.z), 1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit.position as Vector3) + Vector3.UP * 0.1 if not hit.is_empty() else p


func _update_hud() -> void:
	var txt := objective_text()
	if txt == "" and _hud == null:
		return
	if _hud == null:
		var layer := CanvasLayer.new()
		layer.layer = 5
		_hud = Label.new()
		_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hud.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_hud.position = Vector2(-300, 10)
		_hud.size = Vector2(600, 30)
		_hud.add_theme_font_size_override("font_size", 19)
		_hud.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45))
		_hud.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		_hud.add_theme_constant_override("outline_size", 5)
		layer.add_child(_hud)
		add_child(layer)
	_hud.text = ("◆ " + txt) if txt != "" else ""
