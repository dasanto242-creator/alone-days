class_name Waters
extends RefCounted
## Consulta única de água para o jogo (pesca, peixes, barco, física): nível, profundidade,
## tipo de água e correnteza em qualquer ponto. Junta o River (rio grande e afluentes), a água
## parada (lagos, lagoas, brejo, mar: mapa assado) e o mapa de tipos de água.

const TYPE_MAP := "res://assets/textures/world/water_type.res"
const TYPES := ["", "river", "pool", "creek", "creek_cold", "lake", "lagoon", "swamp", "estuary", "sea"]
const WORLD := 2304.0

static var _types: Image
static var _river: River


static func _river_node() -> River:
	if _river == null or not is_instance_valid(_river):
		var tree := Engine.get_main_loop() as SceneTree
		_river = tree.get_first_node_in_group("river") as River if tree else null
	return _river


static func _type_px(x: float, z: float) -> String:
	if _types == null and ResourceLoader.exists(TYPE_MAP):
		_types = load(TYPE_MAP) as Image
	if _types == null:
		return ""
	var n := _types.get_width()
	var i := clampi(int((x + WORLD * 0.5) / WORLD * n), 0, n - 1)
	var j := clampi(int((z + WORLD * 0.5) / WORLD * n), 0, n - 1)
	var code := roundi(_types.get_pixel(i, j).r * 255.0)
	return TYPES[code] if code < TYPES.size() else ""


## Nível da água em (x, z) ou NAN se não tem água ali.
static func level_at(p: Vector3) -> float:
	var r := _river_node()
	if r:
		return r.surface_at(p)
	return StillWater.level_at(p.x, p.z)


## Altura do chão (fundo) em (x, z), do mapa assado.
static func ground_at(x: float, z: float) -> float:
	var c := StillWater._sample(x, z)
	return c.g


## Profundidade da água em (x, z): nível - fundo (0 se seco).
static func depth_at(x: float, z: float) -> float:
	var lv := level_at(Vector3(x, 0.0, z))
	if is_nan(lv):
		return 0.0
	return maxf(lv - ground_at(x, z), 0.0)


## Tipo de água em (x, z): "river", "pool", "creek", "creek_cold", "lake", "lagoon", "swamp",
## "estuary", "sea" ou "" (seco).
static func type_at(x: float, z: float) -> String:
	var t := _type_px(x, z)
	if t != "":
		return t
	# afluente estreito que o mapa (4,5 m) não pegou: pergunta ao River
	var r := _river_node()
	if r:
		var n := r.nearest(Vector3(x, 0.0, z))
		if not n.is_empty() and float(n.dist) < float(n.half_width) + 0.5:
			return String(n.get("type", "river"))
	if not is_nan(StillWater.level_at(x, z)) and StillWater.depth_at(x, z) > 0.0:
		return "sea" if x > 780.0 else "lake"
	return ""


## Correnteza (m/s, direção da água) em `p`; parado em lagos e no mar.
static func current_at(p: Vector3) -> Vector3:
	var r := _river_node()
	return r.current_at(p) if r else Vector3.ZERO


## Nome do lugar de pesca mais perto (rio/afluente/lago) para o registro das capturas.
static func place_name(p: Vector3) -> String:
	var best := ""
	var bd := 220.0
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		for s in tree.get_nodes_in_group("fishing_spots"):
			var d := (s as Node3D).global_position.distance_to(p)
			if d < bd:
				bd = d
				best = String(s.get("spot_name"))
		if best == "":
			for st in tree.get_nodes_in_group("settlements"):
				var d2 := (st as Node3D).global_position.distance_to(p)
				if d2 < float(st.get("radius")) + 160.0:
					return "perto de %s" % st.get("place_name")
	if best != "":
		return best
	var r := _river_node()
	if r:
		var n := r.nearest(p)
		if not n.is_empty() and float(n.dist) < 60.0 and int(n.get("stream", -1)) >= 0:
			return r.stream_names[int(n.stream)]
		if not n.is_empty() and float(n.dist) < 60.0:
			return "Rio Grande"
	var t := type_at(p.x, p.z)
	return FishSpecies.WATER_NAMES.get(t, "").capitalize() if t != "" else ""
