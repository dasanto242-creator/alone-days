class_name Rumors
extends RefCounted
## Boatos que os moradores contam numa conversa: liga a reputação à exploração e à caça.
##   - lugares escondidos ainda não descobertos (ruínas, masmorras): a direção e a distância;
##     quem gosta MUITO do jogador (honra alta) marca o lugar no mapa.
##   - bichos lendários: a região onde foram vistos (nunca o ponto exato).
##   - outros sistemas registram boatos com Rumors.add() (caçadores, comerciantes, masmorras).
## Cada boato é contado poucas vezes; depois o povo fala de outra coisa.

static var _extra: Array = []      # [{id, text, at, min_honor, reveal: Callable}]
static var _told := {}             # id -> vezes contado


static func add(id: String, text: String, at: Vector3, min_honor := -100.0, reveal := Callable()) -> void:
	for e in _extra:
		if e.id == id:
			return
	_extra.append({"id": id, "text": text, "at": at, "min_honor": min_honor, "reveal": reveal})


static func remove(id: String) -> void:
	_extra = _extra.filter(func(e: Dictionary) -> bool: return e.id != id)


static func direction_word(from: Vector3, to: Vector3) -> String:
	var d := Vector2(to.x - from.x, to.z - from.z)
	var a := rad_to_deg(atan2(d.x, -d.y))   # 0 = norte (-z), 90 = leste
	var names := ["norte", "nordeste", "leste", "sudeste", "sul", "sudoeste", "oeste", "noroeste"]
	return names[int(round(fposmod(a, 360.0) / 45.0)) % 8]


static func distance_word(from: Vector3, to: Vector3) -> String:
	var d := Vector2(to.x - from.x, to.z - from.z).length()
	if d < 250.0:
		return "aqui perto"
	if d < 550.0:
		return "a meio dia de caminhada"
	return "longe daqui"


## Um boato para este morador contar (vazio = nada a dizer).
static func pick(teller: Node3D, honor: float) -> String:
	var tree := teller.get_tree()
	var cands: Array = []
	for d in tree.get_nodes_in_group("discovery_sites"):
		if d.get("discovered"):
			continue
		var id := "site:" + String(d.get("place_name"))
		if int(_told.get(id, 0)) >= 2:
			continue
		cands.append({"id": id, "node": d, "at": (d as Node3D).global_position})
	for e in _extra:
		if int(_told.get(e.id, 0)) >= 3 or honor < float(e.min_honor):
			continue
		cands.append(e)
	if cands.is_empty():
		return ""
	# o mais perto tem mais chance
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return teller.global_position.distance_to(a.at) < teller.global_position.distance_to(b.at))
	var c: Dictionary = cands[mini(randi() % 2, cands.size() - 1)]
	_told[c.id] = int(_told.get(c.id, 0)) + 1
	var where := "%s, %s" % [direction_word(teller.global_position, c.at), distance_word(teller.global_position, c.at)]
	if c.has("node"):
		var n: Node = c.node
		var txt := "Meu avô falava de um lugar esquecido ao %s. Ninguém volta de lá igual." % where
		if honor >= 30.0:
			n.call_deferred("discover")
			txt = "Para você eu conto: há um lugar antigo ao %s — %s. Marquei no seu mapa." % [where, n.get("place_name")]
		return txt
	var text: String = String(c.text).replace("{onde}", where)
	if honor >= 30.0 and (c.reveal as Callable).is_valid():
		(c.reveal as Callable).call()
		text += " (marcado no mapa)"
	return text


static func reset() -> void:
	_extra.clear()
	_told.clear()
