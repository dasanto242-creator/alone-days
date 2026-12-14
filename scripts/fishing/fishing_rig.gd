class_name FishingRig
extends RefCounted
## A montagem da linha (o que o pescador escolheu antes de arremessar). A vara é a que está
## equipada nas costas (slot RANGED); o resto vem da mochila e é escolhido na tela "Montar vara".
## Guarda só ids; os atributos vêm de FishingGear. Salvo junto com o jogo.

static var reel: StringName = &"reel_1000"
static var line: StringName = &"line_mono25"
static var hook: StringName = &"hook_m"
## "float" (boia, isca na profundidade escolhida), "bottom" (chumbada no fundo) ou "lure" (artificial)
static var terminal := "float"
static var float_id: StringName = &"float_cork"
static var bait: StringName = &"worm"
static var leader := false
## Profundidade da isca na pesca de boia (m).
static var depth := 1.2


static func reset_to_starter() -> void:
	reel = &"reel_1000"
	line = &"line_mono25"
	hook = &"hook_m"
	terminal = "float"
	float_id = &"float_cork"
	bait = &"worm"
	leader = false
	depth = 1.2


static func rod_id(inv: Inventory) -> StringName:
	var s := inv.equipped(ItemData.Slot.RANGED)
	return s.item_id if s and FishingGear.kind_of(s.item_id) == "rod" else &""


## O que falta para pescar (texto) ou "" se a montagem está completa e tudo está na mochila.
static func missing(inv: Inventory) -> String:
	var rod := rod_id(inv)
	if rod == &"":
		return "Equipe uma vara de pesca"
	var rg := FishingGear.get_gear(rod)
	if String(rg.reel) != "":
		if inv.count_of(reel) <= 0:
			return "Falta molinete ou carretilha"
		var rt: String = FishingGear.get_gear(reel).get("type", "")
		if rt != String(rg.reel):
			return "Essa vara pede %s" % ("carretilha" if String(rg.reel) == "caster" else "molinete")
	if inv.count_of(line) <= 0:
		return "Falta linha"
	if inv.count_of(hook) <= 0 and terminal != "lure":
		return "Faltam anzóis"
	if inv.count_of(bait) <= 0:
		return "Falta isca (%s)" % FishingGear.get_gear(bait).get("name", String(bait))
	if terminal == "float" and inv.count_of(float_id) <= 0:
		return "Falta boia"
	if terminal == "bottom" and inv.count_of(&"sinker") <= 0:
		return "Faltam chumbadas"
	if FishingGear.kind_of(bait) == "lure" and terminal != "lure":
		terminal = "lure"
	if FishingGear.kind_of(bait) == "bait" and terminal == "lure":
		terminal = "float"
	return ""


## Atributos combinados da montagem atual.
static func stats(inv: Inventory) -> Dictionary:
	var rod := FishingGear.get_gear(rod_id(inv))
	var rl := FishingGear.get_gear(reel) if String(rod.get("reel", "")) != "" else {}
	var ln := FishingGear.get_gear(line)
	var hk := FishingGear.get_gear(hook)
	var flt := FishingGear.get_gear(float_id) if terminal == "float" else {}
	var no_reel := rl.is_empty()
	var cast_max := (float(rod.get("len", 2.0)) + 3.0) if no_reel else 34.0 * float(rod.get("cast", 1.0)) * (0.92 if terminal == "float" else 1.0)
	var line_kg := float(ln.get("strength", 4.0))
	var hook_kg := float(hk.get("strength", 9.0)) if terminal != "lure" else 12.0
	return {
		"rod": rod_id(inv),
		"cast_max": cast_max,
		"accuracy": float(rod.get("accuracy", 0.6)) + (0.08 if String(rl.get("type", "")) == "caster" else 0.0),
		"rod_power": float(rod.get("power", 4.0)),
		"line_kg": line_kg,
		"hook_kg": hook_kg,
		"break_kg": minf(line_kg, hook_kg),
		"drag_max": minf(float(rl.get("drag", 2.5)) if not no_reel else 2.5, float(rod.get("power", 4.0))),
		"speed": float(rl.get("speed", 0.0)) if not no_reel else 0.0,
		"sens": (float(rod.get("sens", 0.6)) + float(flt.get("sens", 0.6))) * 0.5 + (0.12 if float(ln.get("stretch", 1.0)) < 0.5 else 0.0),
		"vis": clampf(float(ln.get("vis", 0.5)) + (0.2 if leader else 0.0), 0.0, 1.2),
		"stretch": float(ln.get("stretch", 1.0)),
		"hook_size": int(hk.get("size", 2)) if terminal != "lure" else 3,
		"circle": bool(hk.get("circle", false)),
		"depth_band": FishingGear.bait_depth(bait, terminal),
		"float_depth": depth,
		"no_reel": no_reel,
	}


static func describe(inv: Inventory) -> String:
	var rod := rod_id(inv)
	if rod == &"":
		return "Sem vara"
	var parts := [String(FishingGear.get_gear(rod).name)]
	if String(FishingGear.get_gear(rod).reel) != "":
		parts.append(String(FishingGear.get_gear(reel).get("name", "")))
	parts.append(String(FishingGear.get_gear(line).get("name", "")))
	match terminal:
		"float":
			parts.append("boia a %.1f m" % depth)
		"bottom":
			parts.append("fundo (chumbada)")
	if terminal != "lure":
		parts.append(String(FishingGear.get_gear(hook).get("name", "")))
	parts.append(String(FishingGear.get_gear(bait).get("name", "")))
	if leader:
		parts.append("empate de aço")
	return " · ".join(parts)


static func to_dict() -> Dictionary:
	return {"reel": String(reel), "line": String(line), "hook": String(hook), "terminal": terminal,
		"float": String(float_id), "bait": String(bait), "leader": leader, "depth": depth}


static func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		reset_to_starter()
		return
	reel = StringName(d.get("reel", "reel_1000"))
	line = StringName(d.get("line", "line_mono25"))
	hook = StringName(d.get("hook", "hook_m"))
	terminal = String(d.get("terminal", "float"))
	float_id = StringName(d.get("float", "float_cork"))
	bait = StringName(d.get("bait", "worm"))
	leader = bool(d.get("leader", false))
	depth = float(d.get("depth", 1.2))
