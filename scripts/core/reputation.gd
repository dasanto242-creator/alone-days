extends Node
## Fama de pescador (autoload "Reputation").
##
## Cada cidade lembra do que o jogador fez ALI: peixes vendidos, encomendas entregues,
## torneios, recordes e solturas de peixe pequeno. A fama (0..100) dá o TÍTULO local
## ("Forasteiro" → "Pescador conhecido" → "Mestre do rio" → "Lenda da região"),
## o cumprimento dos moradores e um desconto nas lojas de pesca.
## A API antiga de crimes ficou como no-op: o simulador de pesca não tem crimes.

signal changed
signal title_changed(town: String, title: String)

## Cidade → apelido do lugar nas falas ("o povo do <x>").
const TITLES := [
	[85.0, "Lenda da região"],
	[60.0, "Mestre do rio"],
	[35.0, "Pescador respeitado"],
	[15.0, "Pescador conhecido"],
	[3.0, "Pescador de fim de semana"],
	[-INF, "Forasteiro"],
]

var towns := {}       # cidade -> {honor (fama), bounty: 0, crimes: []}
var factions := {}    # (sem uso; mantido no save)
var deeds := {}       # contadores: vendas, encomendas, torneios, recordes, solturas, descobertas
var stolen := {}      # (sem uso)
var _titles := {}
var _greet_ms := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Events.place_discovered.connect(func(_n: String) -> void: deed("descobertas"))


func _town(t: String) -> Dictionary:
	if not towns.has(t):
		towns[t] = {"honor": 0.0, "bounty": 0, "crimes": []}
	return towns[t]


## Fama numa cidade (0..100).
func honor(t: String) -> float:
	return float(_town(t).honor) if t != "" else 0.0


func fame(t: String) -> float:
	return honor(t)


func best_fame() -> float:
	var b := 0.0
	for t in towns:
		b = maxf(b, float(towns[t].honor))
	return b


func deed_count(kind: String) -> int:
	return int(deeds.get(kind, 0))


## Cidade da região deste ponto (a mais perto, até ~raio + 160 m). "" = ermo.
func region_at(p: Vector3) -> String:
	var best := ""
	var bd := INF
	var tree := get_tree()
	if tree == null:
		return ""
	for s in tree.get_nodes_in_group("settlements"):
		var n := s as Node3D
		var kind := String(n.get("kind"))
		if kind not in ["village", "hamlet", "city", "coast"]:
			continue
		var d := Vector2(n.global_position.x - p.x, n.global_position.z - p.z).length()
		if d < float(n.get("radius")) + 160.0 and d < bd:
			bd = d
			best = String(n.get("place_name"))
	return best


## Desconto nas lojas da cidade (1.0 = preço normal; fama alta = até 15% de desconto).
func price_factor(t: String) -> float:
	return 1.0 - clampf(honor(t) / 100.0, 0.0, 1.0) * 0.15


func will_trade(_t: String) -> bool:
	return true


func title_in(t: String) -> String:
	var h := honor(t)
	for row in TITLES:
		if h >= float(row[0]):
			return String(row[1])
	return "Forasteiro"


## Título geral (a melhor fama em qualquer cidade + a carreira).
func titles() -> Array:
	var out: Array = [CatchLog.title()]
	var tl := title_in_best()
	if tl != "Forasteiro" and tl not in out:
		out.append(tl)
	if deed_count("torneios_vencidos") > 0:
		out.append("Campeão de torneio")
	if deed_count("solturas") >= 20:
		out.append("Amigo do rio (pesque e solte)")
	return out


func title_in_best() -> String:
	var bt := ""
	var bh := -1.0
	for t in towns:
		if honor(t) > bh:
			bh = honor(t)
			bt = t
	return title_in(bt) if bt != "" else "Forasteiro"


## O que um morador fala ao ver o jogador passar (vazio = nada).
func greeting(t: String) -> String:
	match title_in(t):
		"Lenda da região":
			return ["Olha quem chegou! O homem que tirou o jaú do poço!", "É a lenda! Conta aquela do peixe de novo?",
				"Com você no rio, os peixes que se cuidem."].pick_random()
		"Mestre do rio":
			return ["Bom dia, mestre! Onde está batendo hoje?", "O mestre do rio... Dá uma dica de isca pra gente?"].pick_random()
		"Pescador respeitado":
			return ["Aquele seu dourado deu o que falar na peixaria.", "Pescador bom é assim: sempre de cooler cheio."].pick_random()
		"Pescador conhecido":
			return ["E aí, pescador! Pegou alguma coisa hoje?", "Bom te ver. O rio está bom hoje?"].pick_random()
	return ""


## Um cumprimento de cada vez (não vira um coro a cada passo).
func try_greet() -> bool:
	if Time.get_ticks_msec() < _greet_ms:
		return false
	_greet_ms = Time.get_ticks_msec() + 25000
	return true


func _announce_titles() -> void:
	for t in towns:
		var nt := title_in(t)
		if _titles.get(t, "Forasteiro") != nt:
			_titles[t] = nt
			Events.notify.emit("Em %s agora te conhecem como: %s" % [t, nt])
			title_changed.emit(t, nt)


## Muda a fama numa cidade; as vizinhas ouvem falar (uma parte).
func add_honor(t: String, amount: float, spread := 0.25) -> void:
	if t == "":
		return
	var d := _town(t)
	d.honor = clampf(float(d.honor) + amount, 0.0, 100.0)
	if spread > 0.0:
		for other in towns.keys():
			if other != t:
				var o := _town(other)
				o.honor = clampf(float(o.honor) + amount * spread, 0.0, 100.0)
	changed.emit()
	_announce_titles()


## Um feito do jogador: conta para os títulos e para a fama da região.
func deed(kind: String, where: Vector3 = Vector3.INF, amount := 1) -> void:
	deeds[kind] = deed_count(kind) + amount
	var t := region_at(where) if where != Vector3.INF else ""
	match kind:
		"recordes":
			if t != "":
				add_honor(t, 4.0, 0.5)
		"solturas":
			if t != "":
				add_honor(t, 0.3, 0.0)
		"torneios_vencidos":
			if t != "":
				add_honor(t, 15.0, 0.4)
	changed.emit()


func contract_done(t: String, _paid := true) -> void:
	deeds["encomendas"] = deed_count("encomendas") + 1
	add_honor(t, 6.0)


# ---------------------------------------------------------------- API antiga (sem crimes no jogo)

func bounty(_t: String) -> int:
	return 0


func total_bounty() -> int:
	return 0


func feared_in(_t: String) -> bool:
	return false


func wanted_in(_t: String) -> bool:
	return false


func wanted_town(_p: Vector3) -> String:
	return ""


func on_alert(_t: String) -> bool:
	return false


func commit_crime(_kind: String, _where: Vector3, _victim: Node = null) -> String:
	return ""


func seen_in(_t: String) -> void:
	pass


func pay_fine(_t: String, _player: Node) -> bool:
	return false


func go_to_jail(_t: String, _player: Node) -> void:
	pass


func resist(_t: String) -> void:
	pass


# ---------------------------------------------------------------- texto para a tela

func summary_text() -> String:
	var lines: Array = []
	lines.append("Carreira: %s (nível %d) — %d peixes, R$ %d em vendas" % [CatchLog.title(), CatchLog.level(),
		CatchLog.total_caught(), CatchLog.earned])
	lines.append("Títulos: " + ", ".join(titles()))
	lines.append("")
	var names := towns.keys()
	names.sort()
	for t in names:
		var s := "%s — %s (fama %d)" % [t, title_in(t), roundi(honor(t))]
		var pf := price_factor(t)
		if pf < 0.995:
			s += " · desconto de %d%%" % roundi((1.0 - pf) * 100.0)
		lines.append(s)
	if names.is_empty():
		lines.append("Ninguém te conhece ainda. Venda peixes e entregue encomendas nas cidades.")
	lines.append("")
	lines.append("Feitos: %d encomendas, %d torneios vencidos, %d recordes, %d peixes soltos, %d lugares descobertos" % [
		deed_count("encomendas"), deed_count("torneios_vencidos"), deed_count("recordes"),
		deed_count("solturas"), deed_count("descobertas")])
	return "\n".join(lines)


func reset() -> void:
	towns.clear()
	factions.clear()
	deeds.clear()
	stolen.clear()
	_titles.clear()
	changed.emit()
