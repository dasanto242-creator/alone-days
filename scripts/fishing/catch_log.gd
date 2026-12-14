class_name CatchLog
extends RefCounted
## Caderno do pescador: registro de cada captura (espécie, peso, comprimento, lugar, dia e hora,
## equipamento), recordes pessoais por espécie, livro de espécies (descobertas), soltas, perdidas,
## dinheiro das vendas e a carreira (experiência e nível de pescador). Salvo com o jogo.
##
## Nível de pescador (sobe com experiência de cada peixe; soltar dá bônus):
##   cada nível alarga um pouco a janela de fisgada, firma o arremesso e segura melhor a briga.

const LEVELS := [0, 120, 320, 650, 1100, 1750, 2600, 3700, 5100, 7000, 9500]
const TITLES := ["Iniciante", "Pescador de fim de semana", "Pescador de barranco", "Pescador da região",
	"Pescador experiente", "Mestre do rio", "Piloteiro", "Lenda dos rios", "Lenda dos rios", "Lenda dos rios", "Lenda dos rios"]

static var entries: Array = []          # capturas (as últimas 300)
static var records := {}                # id -> captura de maior peso
static var species := {}                # id -> quantas já pescou
static var released_count := 0
static var kept_count := 0
static var lost_count := 0
static var earned := 0
static var xp := 0.0


static func reset() -> void:
	entries = []
	records = {}
	species = {}
	released_count = 0
	kept_count = 0
	lost_count = 0
	earned = 0
	xp = 0.0


static func level() -> int:
	var lv := 0
	for i in LEVELS.size():
		if xp >= float(LEVELS[i]):
			lv = i
	return lv + 1


static func title() -> String:
	return TITLES[clampi(level() - 1, 0, TITLES.size() - 1)]


## 0..1 até o próximo nível.
static func level_progress() -> float:
	var lv := level() - 1
	if lv + 1 >= LEVELS.size():
		return 1.0
	return clampf((xp - float(LEVELS[lv])) / float(LEVELS[lv + 1] - LEVELS[lv]), 0.0, 1.0)


## Bônus do nível (0 no começo): janela de fisgada, precisão e controle da briga.
static func skill() -> float:
	return clampf((level() - 1) * 0.05, 0.0, 0.45)


static func record(c: Dictionary) -> void:
	entries.append(c.duplicate(true))
	if entries.size() > 300:
		entries.pop_front()
	var id := String(c.id)
	var first := not species.has(id)
	species[id] = int(species.get(id, 0)) + 1
	var best: Dictionary = records.get(id, {})
	var is_record := best.is_empty() or float(c.kg) > float(best.get("kg", 0.0))
	if is_record:
		records[id] = c.duplicate(true)
	var d := FishSpecies.get_data(StringName(id))
	var gain := 10.0 + float(c.kg) * 6.0 / maxf(float(d.get("rarity", 1.0)), 0.2)
	if d.get("legend", false):
		gain += 600.0
	_add_xp(gain)
	if first:
		Events.notify.emit("Nova espécie no livro: %s!" % FishSpecies.display_name(StringName(id)))
	elif is_record:
		Reputation.deed("recordes")
		Events.notify.emit("Recorde pessoal de %s: %.2f kg!" % [FishSpecies.display_name(StringName(id)), float(c.kg)])
	if d.get("legend", false):
		Events.notify.emit("LENDÁRIO! %s de %.0f kg. A notícia vai correr por todas as vilas." % [d.name, float(c.kg)])


static func released(c: Dictionary) -> void:
	released_count += 1
	_add_xp(6.0 + float(c.get("kg", 0.0)) * 3.0)
	if not entries.is_empty():
		(entries[entries.size() - 1] as Dictionary)["released"] = true


static func kept(_c: Dictionary) -> void:
	kept_count += 1


static func lost(_id: String, _kg: float) -> void:
	lost_count += 1


static func sold(value: int) -> void:
	earned += value


static func _add_xp(v: float) -> void:
	var lv0 := level()
	xp += v
	if level() > lv0:
		Events.notify.emit("Subiu de nível: %d — %s" % [level(), title()])
		Sfx.play_2d(&"cheers", -10.0)


static func total_caught() -> int:
	var n := 0
	for k in species:
		n += int(species[k])
	return n


## Quantas espécies (das que existem) já foram pescadas.
static func discovered() -> int:
	return species.size()


static func to_dict() -> Dictionary:
	return {"entries": entries.duplicate(true), "records": records.duplicate(true), "species": species.duplicate(),
		"released": released_count, "kept": kept_count, "lost": lost_count, "earned": earned, "xp": xp}


static func from_dict(d: Dictionary) -> void:
	reset()
	entries = (d.get("entries", []) as Array).duplicate(true)
	records = (d.get("records", {}) as Dictionary).duplicate(true)
	species = (d.get("species", {}) as Dictionary).duplicate()
	released_count = int(d.get("released", 0))
	kept_count = int(d.get("kept", 0))
	lost_count = int(d.get("lost", 0))
	earned = int(d.get("earned", 0))
	xp = float(d.get("xp", 0.0))
