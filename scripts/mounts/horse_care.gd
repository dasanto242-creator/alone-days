class_name HorseCare
extends Node
## Vínculo e cuidados do cavalo (v0.7). Fica dentro do Horse.
##
##   vínculo 0..100 — Arisco (<25), Conhecido (<50), Companheiro (<75), Inseparável.
##     Sobe com carinho, comida, escovação e cavalgadas; cai um pouco se ele passa fome/sujeira.
##     Mais vínculo: se assusta menos, não foge, vem mais rápido no assobio, fica perto e vira a
##     cabeça para o dono; galopa um pouco mais rápido.
##   fome 0..100 (100 = satisfeito) e limpeza 0..100: caem com o tempo (mais rápido cavalgando).
##     Com fome: menos fôlego e mais lento. Sujo: o vínculo cresce menos.
##   treino: galopar dá experiência; níveis de VELOCIDADE e RESISTÊNCIA (0..5).
##   equipamento: sela (simples/couro/viagem), manta (cor) e barda (couro/ferro).
## Reações: lobo/javali/urso perto, dragão acordado, luta por perto -> fica alerta (levanta a
## cabeça e olha), bufa; pouco vínculo empina e, solto, foge um pouco.

const TIERS := ["Arisco", "Conhecido", "Companheiro", "Inseparável"]
const GEAR := {
	&"saddle_basic": {"slot": "saddle", "name": "Sela simples", "speed": 0.0, "stamina": 0.0, "tint": Color(0.45, 0.3, 0.18)},
	&"saddle_leather": {"slot": "saddle", "name": "Sela de couro", "speed": 0.04, "stamina": 10.0, "tint": Color(0.28, 0.16, 0.09)},
	&"saddle_travel": {"slot": "saddle", "name": "Sela de viagem", "speed": 0.02, "stamina": 25.0, "tint": Color(0.36, 0.24, 0.14),
		"bags": true},
	&"blanket_red": {"slot": "blanket", "name": "Manta vermelha", "tint": Color(0.6, 0.12, 0.1)},
	&"blanket_blue": {"slot": "blanket", "name": "Manta azul", "tint": Color(0.15, 0.25, 0.55)},
	&"blanket_green": {"slot": "blanket", "name": "Manta verde", "tint": Color(0.18, 0.38, 0.2)},
	&"barding_leather": {"slot": "barding", "name": "Barda de couro", "armor": 0.12, "speed": -0.02, "calm": 0.25,
		"tint": Color(0.35, 0.22, 0.12)},
	&"barding_iron": {"slot": "barding", "name": "Barda de ferro", "armor": 0.25, "speed": -0.06, "calm": 0.45,
		"tint": Color(0.55, 0.56, 0.58), "metal": true},
}
const FEED := {&"soda_can": [14.0, 2.0, "maçã"], &"carrot": [20.0, 3.0, "cenoura"], &"oats": [45.0, 2.5, "aveia"],
	&"wheat": [25.0, 1.5, "trigo"], &"bread": [10.0, 1.0, "pão"]}
const XP_LEVEL := 900.0     # metros galopando por nível

var horse: Horse
var bond := 10.0
var hunger := 80.0
var clean := 80.0
var speed_xp := 0.0
var stamina_xp := 0.0
var gear := {"saddle": &"saddle_basic", "blanket": &"", "barding": &""}
## Alerta (s restantes) e de onde vem o susto.
var alert := 0.0
var threat := Vector3.INF
var flee_t := 0.0
var flee_dir := Vector3.ZERO
var _t := 0.0
var _scan := 0.0
var _pet_cd := 0.0
var _feed_cd := 0.0
var _brush_cd := 0.0
var _look: HorseLook
var _gear_nodes: Array[Node3D] = []
var _last_pos := Vector3.INF


func _ready() -> void:
	horse = get_parent() as Horse
	if horse.owned:
		bond = maxf(bond, 35.0)
	call_deferred("_setup_look")
	call_deferred("apply_gear")


func _setup_look() -> void:
	var sk := horse.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk:
		_look = HorseLook.new()
		_look.name = "HorseLook"
		sk.add_child(_look)


# ================================================================ números

func tier() -> int:
	return clampi(int(bond / 25.0), 0, 3)


func tier_name() -> String:
	return TIERS[tier()]


func speed_level() -> int:
	return clampi(int(speed_xp / XP_LEVEL), 0, 5)


func stamina_level() -> int:
	return clampi(int(stamina_xp / XP_LEVEL), 0, 5)


func _gear_val(key: String) -> float:
	var v := 0.0
	for slot: String in gear:
		var g: Dictionary = GEAR.get(gear[slot], {})
		v += float(g.get(key, 0.0))
	return v


## Multiplicador da velocidade do meio-galope/galope.
func speed_mult() -> float:
	var m := 1.0 + 0.03 * speed_level() + 0.04 * bond / 100.0 + _gear_val("speed")
	if hunger < 20.0:
		m *= 0.9
	return m


func stamina_max() -> float:
	return 100.0 + 12.0 * stamina_level() + _gear_val("stamina")


## Quanto o galope gasta (resistência e fome).
func drain_mult() -> float:
	var m := 1.0 - 0.07 * stamina_level()
	if hunger < 20.0:
		m *= 1.35
	return maxf(m, 0.55)


func regen_mult() -> float:
	return (0.5 if hunger < 20.0 else 1.0) * (1.0 + 0.1 * tier())


## Proteção da barda (o cavaleiro leva menos dano montado).
func armor() -> float:
	return _gear_val("armor")


func status_text() -> String:
	return "%s — %s (vínculo %d)\nFome: %s   Limpeza: %s\nVelocidade nv %d   Resistência nv %d\nSela: %s   Manta: %s   Barda: %s" % [
		horse.horse_name, tier_name(), int(bond), _word(hunger, ["faminto", "com fome", "satisfeito", "cheio"]),
		_word(clean, ["imundo", "sujo", "limpo", "brilhando"]), speed_level(), stamina_level(),
		_gname("saddle"), _gname("blanket"), _gname("barding")]


func _gname(slot: String) -> String:
	var g: Dictionary = GEAR.get(gear.get(slot, &""), {})
	return String(g.get("name", "nenhuma"))


func _word(v: float, w: Array) -> String:
	return w[clampi(int(v / 25.0), 0, 3)]


# ================================================================ tempo

func _process(delta: float) -> void:
	_t += delta
	_pet_cd = maxf(_pet_cd - delta, 0.0)
	_feed_cd = maxf(_feed_cd - delta, 0.0)
	_brush_cd = maxf(_brush_cd - delta, 0.0)
	alert = maxf(alert - delta, 0.0)
	flee_t = maxf(flee_t - delta, 0.0)
	if _t < 0.5:
		return
	var dt := _t
	_t = 0.0
	var riding := horse.rider != null
	hunger = maxf(hunger - dt * (1.0 / 40.0 if riding else 1.0 / 110.0), 0.0)
	clean = maxf(clean - dt * (1.0 / 35.0 if riding else 1.0 / 240.0), 0.0)
	if hunger < 10.0 or clean < 8.0:
		bond = maxf(bond - dt * 0.004, 0.0)
	# cavalgando: treina (galope = velocidade; meio-galope e trote longos = resistência) e cria vínculo
	if riding and _last_pos != Vector3.INF:
		var dist := Vector2(horse.global_position.x - _last_pos.x, horse.global_position.z - _last_pos.z).length()
		if dist < 40.0:
			if horse.speed > 9.0:
				speed_xp += dist
			elif horse.speed > 2.6:
				stamina_xp += dist * 0.6
			bond = minf(bond + dist * 0.0012 * (0.5 if clean < 25.0 else 1.0), 100.0)
	_last_pos = horse.global_position
	_scan -= dt
	if _scan <= 0.0:
		_scan = 1.0
		_scan_threats()
	_update_look()


## Procura perigo por perto: bichos bravos, dragão acordado, luta.
func _scan_threats() -> void:
	var me := horse.global_position
	var best := INF
	var at := Vector3.INF
	for a in horse.get_tree().get_nodes_in_group("animals"):
		var an := a as Node3D
		var k := String(an.get("species")) if "species" in an else ""
		if k in ["wolf", "boar"] and not (an.has_method("is_dead") and an.call("is_dead")):
			var d := an.global_position.distance_to(me)
			if d < 16.0 and d < best:
				best = d
				at = an.global_position
	for dn in horse.get_tree().get_nodes_in_group("dragons"):
		var dr := dn as Dragon
		if dr and dr.brain and dr.brain.is_awake():
			var d2 := dr.global_position.distance_to(me)
			if d2 < 45.0 and d2 < best:
				best = d2
				at = dr.global_position
	for e in horse.get_tree().get_nodes_in_group("enemies"):
		var en := e as Node3D
		if en is Bandit and not (en as Bandit).is_dead():
			var d3 := en.global_position.distance_to(me)
			if d3 < 10.0 and d3 < best:
				best = d3
				at = en.global_position
	if at == Vector3.INF:
		return
	threat = at
	var was := alert > 0.0
	alert = 4.0
	if was:
		return
	Sfx.play_3d(&"horse_snort", me + Vector3.UP * 1.6, 2.0)
	# assusta conforme o vínculo (a barda acalma)
	var fear := (1.0 - bond / 100.0) * (1.0 - _gear_val("calm"))
	if fear > 0.45 and horse.speed < 4.0 and randf() < fear:
		horse.rear()
	if horse.rider == null and bond < 50.0 and randf() < fear + 0.2:
		flee_dir = (me - at)
		flee_dir.y = 0.0
		flee_dir = flee_dir.normalized()
		flee_t = 3.5


## Cabeça: olha o perigo; com vínculo alto, olha o dono quando ele está perto.
func _update_look() -> void:
	if _look == null:
		return
	var p := horse.get_tree().get_first_node_in_group("player") as Node3D
	if alert > 0.0 and threat != Vector3.INF:
		_look.target = threat + Vector3.UP * 1.0
		_look.weight = 1.0
	elif horse.rider == null and p and bond >= 40.0 and p.global_position.distance_to(horse.global_position) < 7.0:
		_look.target = p.global_position + Vector3.UP * 1.5
		_look.weight = 0.6 + 0.4 * bond / 100.0
	else:
		_look.weight = 0.0
	# o modificador do esqueleto só trabalha enquanto vira a cabeça (economiza 1 passe por cavalo)
	_look.active = _look.weight > 0.0 or _look.blending()


## O dono por perto e vínculo alto: o cavalo fica pertinho (anda até ele se ficou longe).
func wants_owner() -> Node3D:
	if horse.rider != null or bond < 60.0 or not horse.owned:
		return null
	var p := horse.get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return null
	var d := p.global_position.distance_to(horse.global_position)
	return p if d > 9.0 and d < 30.0 else null


# ================================================================ cuidados

## Onde o jogador fica para cuidar (lado esquerdo, perto do pescoço) e para onde olha.
func care_spot() -> Transform3D:
	var at := horse.global_transform * Vector3(-0.95, 0.0, -0.75)
	var face := horse.global_transform * Vector3(0.0, 0.0, -0.75)
	var dir := face - at
	dir.y = 0.0
	return Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), at)


func pet() -> String:
	var gain := 0.0
	if _pet_cd <= 0.0:
		gain = 2.0
		_pet_cd = 45.0
	bond = minf(bond + gain, 100.0)
	Sfx.play_3d(&"horse_snort", horse.global_position + Vector3.UP * 1.6, -2.0)
	return "%s encosta a cabeça em você%s." % [horse.horse_name, "" if gain > 0.0 else " (já ganhou carinho agora há pouco)"]


func feed(id: StringName) -> String:
	var f: Array = FEED.get(id, [10.0, 1.0, "comida"])
	hunger = minf(hunger + float(f[0]), 100.0)
	var gain: float = float(f[1]) if _feed_cd <= 0.0 or hunger < 60.0 else 0.5
	_feed_cd = 30.0
	bond = minf(bond + gain, 100.0)
	horse.stamina = minf(horse.stamina + 15.0, stamina_max())
	Sfx.play_3d(&"eat", horse.global_position + Vector3.UP * 1.4, 0.0)
	return "%s comeu a %s. %s" % [horse.horse_name, f[2], "Ainda com fome." if hunger < 50.0 else "Satisfeito."]


func brush(with_tool: bool) -> String:
	clean = minf(clean + (45.0 if with_tool else 18.0), 100.0)
	var gain := 0.0
	if _brush_cd <= 0.0:
		gain = 3.0 if with_tool else 1.5
		_brush_cd = 60.0
	bond = minf(bond + gain, 100.0)
	return "%s está %s." % [horse.horse_name, _word(clean, ["imundo", "sujo", "limpo", "brilhando"])]


## Troca uma peça: devolve o id que estava (ou "" se vazio).
func equip(id: StringName) -> StringName:
	var g: Dictionary = GEAR.get(id, {})
	if g.is_empty():
		return &""
	var slot: String = g.slot
	var old: StringName = gear.get(slot, &"")
	gear[slot] = id
	apply_gear()
	return old


func unequip(slot: String) -> StringName:
	var old: StringName = gear.get(slot, &"")
	gear[slot] = &"saddle_basic" if slot == "saddle" else &""
	apply_gear()
	return old if old != &"saddle_basic" else &""


## Visual: cor da sela/manta, alforjes, peças da barda nos ossos do pescoço e do peito.
func apply_gear() -> void:
	var model := horse.get_node_or_null("Pivot/Model") as Node3D
	if model == null:
		return
	for n in _gear_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_gear_nodes.clear()
	var sd: Dictionary = GEAR.get(gear.get("saddle", &""), {})
	_tint(model, "HorseLeather", sd.get("tint", Color(0.45, 0.3, 0.18)))
	var bl: Dictionary = GEAR.get(gear.get("blanket", &""), {})
	_tint(model, "HorseCloth", bl.get("tint", Color(0.55, 0.5, 0.42)))
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null:
		return
	if sd.get("bags", false):
		for side: float in [-1.0, 1.0]:
			_part(sk, "spine2", Vector3(side * 0.42, 1.45, 0.25), Vector3(0.14, 0.32, 0.38), Color(0.32, 0.2, 0.1), false)
	var bd: Dictionary = GEAR.get(gear.get("barding", &""), {})
	if not bd.is_empty():
		var col: Color = bd.tint
		var metal: bool = bd.get("metal", false)
		_part(sk, "neck2", Vector3(0, 1.75, -1.05), Vector3(0.34, 0.5, 0.5), col, metal, -0.6)
		_part(sk, "chest", Vector3(0, 1.25, -0.85), Vector3(0.62, 0.55, 0.22), col, metal)
		for side: float in [-1.0, 1.0]:
			_part(sk, "spine2", Vector3(side * 0.36, 1.3, 0.0), Vector3(0.06, 0.42, 0.9), col, metal)
		_part(sk, "head", Vector3(0, 2.05, -1.45), Vector3(0.2, 0.08, 0.42), col, metal, 0.95)


func _tint(model: Node3D, mesh_name: String, col: Color) -> void:
	var mi := model.find_child(mesh_name, true, false) as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
		if m:
			var c := m.duplicate() as StandardMaterial3D
			c.albedo_color = col
			mi.set_surface_override_material(i, c)


## Peça presa num osso: pos/size no referencial do modelo em repouso.
func _part(sk: Skeleton3D, bone: String, pos: Vector3, size: Vector3, col: Color, metal: bool, pitch := 0.0) -> void:
	var bi := sk.find_bone(bone)
	if bi < 0:
		bi = sk.find_bone("spine2")
		if bi < 0:
			return
	var ba := BoneAttachment3D.new()
	ba.bone_name = sk.get_bone_name(bi)
	sk.add_child(ba)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.75 if metal else 0.0
	m.roughness = 0.4 if metal else 0.85
	bm.material = m
	mi.mesh = bm
	ba.add_child(mi)
	mi.transform = sk.get_bone_global_rest(bi).affine_inverse() * Transform3D(Basis(Vector3.RIGHT, pitch), pos)
	_gear_nodes.append(ba)


# ================================================================ salvar

func save_state() -> Dictionary:
	return {"bond": bond, "hunger": hunger, "clean": clean, "sxp": speed_xp, "txp": stamina_xp,
		"gear": {"saddle": String(gear.saddle), "blanket": String(gear.blanket), "barding": String(gear.barding)}}


func load_state(d: Dictionary) -> void:
	bond = float(d.get("bond", bond))
	hunger = float(d.get("hunger", hunger))
	clean = float(d.get("clean", clean))
	speed_xp = float(d.get("sxp", speed_xp))
	stamina_xp = float(d.get("txp", stamina_xp))
	var g: Dictionary = d.get("gear", {})
	for k: String in ["saddle", "blanket", "barding"]:
		if g.has(k):
			gear[k] = StringName(g[k])
	apply_gear()
