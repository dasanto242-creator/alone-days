extends Node
## Reputação e consequências (autoload "Reputation").
##
## Nada é escolhido em menu: tudo vem do que o jogador FAZ, e cada vila lembra do que viu.
##   - Honra por região (-100..100): sobe com contratos, defesas da vila, bandidos e lobos abatidos
##     por perto, relíquias devolvidas; cai com crimes vistos. Notícias viajam: um pedaço do que
##     acontece numa vila chega às outras da mesma facção.
##   - Facções (Coroa de Valdoria, Tribos de Kharun, Clã de Alvaneve, Bando do Corvo, Lâminas da
##     Ravina): a média das suas vilas, e para os bandos, quantos deles o jogador matou.
##   - Feitos (contadores): bandidos, lobos, contratos, recompensas cobradas, ruínas exploradas,
##     caças lendárias, crimes... Dão os TÍTULOS: Herói, Guerreiro, Mercenário, Aventureiro,
##     Criminoso, Caçador de recompensas, Protetor de vilarejos, Inimigo de <facção>, Caçador.
##     O título é POR REGIÃO: herói em Pedra Funda e criminoso em Valdoria ao mesmo tempo.
##   - Crimes (furto, invasão, agressão, assassinato, resistir à prisão): só contam se alguém VIU.
##     Testemunha = morador/guarda perto com linha de visão. De noite e de longe, ou agachado no
##     escuro, ela vê o crime mas não reconhece o rosto (guardas ficam alerta, sem recompensa).
##     Corpo escondido é achado depois: os guardas investigam e, se alguém viu o jogador na vila
##     naquela hora, a culpa cai nele.
##   - Recompensa pela cabeça do jogador por vila: guardas que o reconhecem dão voz de prisão
##     (pagar a multa, ir preso — o tempo passa e o que foi roubado é confiscado — ou resistir/fugir).
##     Com recompensa alta, caçadores de recompensa saem atrás dele pelas estradas.

signal changed
signal title_changed(town: String, title: String)

const FACTION_OF := {
	"Vila do Moinho": "coroa", "Pedra Funda": "coroa", "Valdoria": "coroa", "Recanto": "coroa", "Porto Sal": "coroa",
	"Oásis de Kharun": "kharun", "Alvaneve": "alvaneve",
}
const FACTIONS := {
	"coroa": "Coroa de Valdoria", "kharun": "Tribos de Kharun", "alvaneve": "Clã de Alvaneve",
	"corvo": "Bando do Corvo", "ravina": "Lâminas da Ravina",
}
const ENEMY_OF := {"coroa": "Inimigo da Coroa", "kharun": "Inimigo das Tribos de Kharun",
	"alvaneve": "Inimigo do Clã de Alvaneve", "corvo": "Inimigo do Bando do Corvo", "ravina": "Inimigo das Lâminas da Ravina"}
## Acampamentos de bandidos de cada bando (o bando de um bandido é o do acampamento mais perto).
const BANDS := {"corvo": Vector3(-560, 0, 240), "ravina": Vector3(600, 0, -180)}
const CRIMES := {
	"furto": {"name": "furto", "fine": 40, "honor": -8},
	"invasao": {"name": "invasão de propriedade", "fine": 25, "honor": -5},
	"agressao": {"name": "agressão a um morador", "fine": 60, "honor": -12},
	"agressao_guarda": {"name": "agressão a um guarda", "fine": 120, "honor": -18},
	"assassinato": {"name": "assassinato", "fine": 400, "honor": -45},
	"resistencia": {"name": "resistir à prisão", "fine": 80, "honor": -10},
	"caca_ilegal": {"name": "caça na reserva do lorde", "fine": 50, "honor": -6},
}
const SHOUT := {
	"furto": ["Ladrão! Pega ladrão!", "Ei! Isso não é seu!", "Guardas! Roubaram a banca!"],
	"invasao": ["O que você está fazendo na minha casa?!", "Fora daqui! Guardas!"],
	"agressao": ["Socorro! Ele me atacou!", "Guardas! Um louco armado!"],
	"agressao_guarda": ["Atacaram a guarda! Às armas!"],
	"assassinato": ["Assassino! Mataram um homem!", "Socorro! Assassino!", "Chamem a guarda! Mataram ele!"],
	"resistencia": ["Ele resiste! Peguem!"],
	"caca_ilegal": ["Caçador clandestino! Essas terras são do lorde!"],
}

var towns := {}       # vila -> {honor, bounty, crimes: [nomes], alert (s)}
var factions := {}    # facção -> -100..100 (bandos: só cai)
var deeds := {}       # contadores de feitos
var stolen := {}      # item -> quantidade roubada ainda com o jogador (confiscada se preso)
var _titles := {}     # vila -> último título anunciado
var _bodies: Array = []   # [{node, town, time, seen_near}] corpos que ninguém viu cair
var _last_seen := {}      # vila -> hora (ms) em que algum morador viu o jogador lá
var _check := 0.0
var _greet_ms := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Events.place_discovered.connect(func(_n: String) -> void: deed("descobertas"))


# ---------------------------------------------------------------- consulta

func _town(t: String) -> Dictionary:
	if not towns.has(t):
		towns[t] = {"honor": 0.0, "bounty": 0, "crimes": [], "alert": 0.0}
	return towns[t]


func honor(t: String) -> float:
	return float(_town(t).honor) if t != "" else 0.0


func bounty(t: String) -> int:
	return int(_town(t).bounty) if t != "" else 0


func total_bounty() -> int:
	var n := 0
	for t in towns:
		n += int(towns[t].bounty)
	return n


func deed_count(kind: String) -> int:
	return int(deeds.get(kind, 0))


func faction(f: String) -> float:
	return float(factions.get(f, 0.0))


## Vila da região deste ponto (a mais perto, até ~raio + 120 m). "" = ermo.
func region_at(p: Vector3) -> String:
	var best := ""
	var bd := INF
	var tree := get_tree()
	if tree == null:
		return ""
	for s in tree.get_nodes_in_group("settlements"):
		var n := s as Node3D
		var kind := String(n.get("kind"))
		if kind not in ["village", "hamlet", "city"]:
			continue
		var d := Vector2(n.global_position.x - p.x, n.global_position.z - p.z).length()
		if d < float(n.get("radius")) + 120.0 and d < bd:
			bd = d
			best = String(n.get("place_name"))
	return best


func band_at(p: Vector3) -> String:
	var best := ""
	var bd := INF
	for b in BANDS:
		var d := Vector2(BANDS[b].x - p.x, BANDS[b].z - p.z).length()
		if d < bd:
			bd = d
			best = b
	return best


## Desconto/acréscimo nas lojas da vila (1.0 = preço normal).
func price_factor(t: String) -> float:
	var h := honor(t)
	if bounty(t) > 0 or h <= -40.0:
		return 1.4
	if h >= 70.0:
		return 0.75
	if h >= 45.0:
		return 0.85
	if h >= 20.0:
		return 0.93
	return 1.0


func will_trade(t: String) -> bool:
	return honor(t) > -60.0


## Moradores com medo (afastam-se, crianças correm): fama de assassino ou honra muito baixa.
func feared_in(t: String) -> bool:
	return honor(t) <= -40.0 or (deed_count("assassinato") > 0 and bounty(t) > 0)


func wanted_in(t: String) -> bool:
	return bounty(t) > 0


## Vila que cobra o jogador perto daqui (a da região, ou a de maior recompensa). "" = ninguém.
func wanted_town(p: Vector3) -> String:
	var t := region_at(p)
	if t != "" and bounty(t) > 0:
		return t
	var best := ""
	var bb := 0
	for n in towns:
		if int(towns[n].bounty) > bb:
			bb = int(towns[n].bounty)
			best = n
	return best


# ---------------------------------------------------------------- títulos

## Títulos conquistados (globais) — em ordem de peso.
func titles() -> Array:
	var out: Array = []
	if total_bounty() >= 100 or deed_count("assassinato") > 0:
		out.append("Criminoso")
	if deed_count("contratos") >= 5 and _best_honor() >= 50.0 and deed_count("assassinato") == 0:
		out.append("Herói")
	if deed_count("defesas") + deed_count("lobos_vila") >= 3:
		out.append("Protetor de vilarejos")
	if deed_count("recompensas") >= 3:
		out.append("Caçador de recompensas")
	if deed_count("bandidos") >= 12 or deed_count("chefes") >= 2:
		out.append("Guerreiro")
	if deed_count("contratos") >= 4 and deed_count("contratos_pagos") >= 4:
		out.append("Mercenário")
	if deed_count("ruinas") + deed_count("descobertas") >= 4:
		out.append("Aventureiro")
	if deed_count("lendarios") >= 1 or deed_count("caca") >= 15:
		out.append("Caçador")
	for f in factions:
		if faction(f) <= -50.0:
			out.append(ENEMY_OF[f])
	return out


func _best_honor() -> float:
	var b := -100.0
	for t in towns:
		b = maxf(b, float(towns[t].honor))
	return b if not towns.is_empty() else 0.0


## Como a vila conhece o jogador (o título dali).
func title_in(t: String) -> String:
	if t == "":
		return ""
	var h := honor(t)
	if bounty(t) > 0 or h <= -30.0:
		return "Criminoso"
	var all := titles()
	all.erase("Criminoso")
	if h >= 50.0 and "Herói" in all:
		return "Herói"
	if h >= 25.0 and "Protetor de vilarejos" in all:
		return "Protetor de vilarejos"
	for want in ["Caçador de recompensas", "Guerreiro", "Mercenário", "Caçador", "Aventureiro"]:
		if want in all and h >= 5.0:
			return want
	if h >= 25.0:
		return "Amigo da vila"
	return "Forasteiro" if h > -10.0 else "Malvisto"


## O que um morador fala ao ver o jogador passar (vazio = nada).
func greeting(t: String) -> String:
	var title := title_in(t)
	match title:
		"Herói":
			return ["Salve, herói! %s não esquece o que você fez." % t, "É o herói! Que os céus te protejam!",
				"Bem-vindo de volta, herói."].pick_random()
		"Protetor de vilarejos":
			return ["Graças a você as ovelhas dormem em paz.", "O protetor da vila! Obrigado, de coração."].pick_random()
		"Caçador de recompensas":
			return ["Olha o caçador de recompensas... Quem será o próximo?", "Dizem que nenhum procurado escapa de você."].pick_random()
		"Guerreiro":
			return ["Que braço! Ouvi o que fez com aqueles bandidos.", "O guerreiro da estrada. Respeito."].pick_random()
		"Mercenário":
			return ["Trabalho não falta para quem cobra direito, hein?", "O mercenário... Sempre atrás de moedas."].pick_random()
		"Caçador":
			return ["Belo arco. Dizem que você caçou o que ninguém caça.", "Caçador! Os lobos devem ter medo de você."].pick_random()
		"Aventureiro":
			return ["Ainda fuçando ruínas antigas, aventureiro?", "Achou algum tesouro nas ruínas?"].pick_random()
		"Amigo da vila":
			return ["Bom te ver por aqui.", "Bom dia, amigo!"].pick_random()
		"Criminoso":
			return ["É ele... o procurado.", "Não olhe, não olhe...", "Guardas! ... Não, melhor ficar quieto."].pick_random()
	return ""


## Nobres convidam guerreiros respeitados: carta do lorde de Valdoria (uma vez), que abre a
## expedição especial no quadro de avisos.
func _check_invite() -> void:
	if deed_count("convite") > 0:
		return
	var ts := titles()
	if honor("Valdoria") >= 45.0 and ("Guerreiro" in ts or "Herói" in ts or "Caçador de recompensas" in ts):
		deeds["convite"] = 1
		Events.note_requested.emit("Carta com o selo de Valdoria",
			"Ao guerreiro de quem tanto se fala,\n\nOs feitos que chegam aos meus ouvidos honram o reino. Peço que venha a Valdoria: há um trabalho que não confio a mais ninguém. Procure o quadro de avisos da cidade — meu mordomo deixou ali os detalhes de uma expedição.\n\nLorde Aldric de Valdoria")
		Events.notify.emit("Um mensageiro entrega uma carta com o selo do lorde de Valdoria.")


## Um cumprimento de cada vez (não vira um coro de "salve, herói" a cada passo).
func try_greet() -> bool:
	if Time.get_ticks_msec() < _greet_ms:
		return false
	_greet_ms = Time.get_ticks_msec() + 25000
	return true


func _announce_titles() -> void:
	_check_invite()
	for t in towns:
		var nt := title_in(t)
		if _titles.get(t, "") != nt:
			var was: String = _titles.get(t, "")
			_titles[t] = nt
			if was != "" or nt not in ["Forasteiro"]:
				if nt not in ["Forasteiro", "Malvisto", "Amigo da vila"] or was != "":
					Events.notify.emit("Em %s agora te conhecem como: %s" % [t, nt])
					title_changed.emit(t, nt)


# ---------------------------------------------------------------- feitos e honra

## Muda a honra numa vila; as outras da mesma facção ouvem falar (parte da mudança).
func add_honor(t: String, amount: float, spread := 0.3) -> void:
	if t == "":
		return
	var d := _town(t)
	d.honor = clampf(float(d.honor) + amount, -100.0, 100.0)
	var f: String = FACTION_OF.get(t, "")
	if spread > 0.0 and f != "":
		for other in FACTION_OF:
			if other != t and FACTION_OF[other] == f:
				var o := _town(other)
				o.honor = clampf(float(o.honor) + amount * spread, -100.0, 100.0)
	if f != "":
		_recompute_faction(f)
	changed.emit()
	_announce_titles()


func _recompute_faction(f: String) -> void:
	var s := 0.0
	var n := 0
	for t in FACTION_OF:
		if FACTION_OF[t] == f:
			s += honor(t)
			n += 1
	factions[f] = s / maxf(n, 1)


## Um feito do jogador (não é crime): conta para títulos e para a honra da região.
func deed(kind: String, where: Vector3 = Vector3.INF, amount := 1) -> void:
	deeds[kind] = deed_count(kind) + amount
	var t := region_at(where) if where != Vector3.INF else ""
	match kind:
		"bandidos":
			if t != "":
				add_honor(t, 2.0)
			var b := band_at(where) if where != Vector3.INF else ""
			if b != "":
				factions[b] = clampf(faction(b) - 6.0, -100.0, 100.0)
		"chefes":
			if t != "":
				add_honor(t, 8.0)
		"lobos":
			if t != "":
				deeds["lobos_vila"] = deed_count("lobos_vila") + 1
				add_honor(t, 1.5, 0.1)
		"defesas":
			if t != "":
				add_honor(t, 10.0)
		"lendarios":
			for tn in FACTION_OF:
				add_honor(tn, 3.0, 0.0)
		"reliquias":
			if t != "":
				add_honor(t, 12.0, 0.5)
	changed.emit()
	_announce_titles()


func contract_done(t: String, paid := true) -> void:
	deeds["contratos"] = deed_count("contratos") + 1
	if paid:
		deeds["contratos_pagos"] = deed_count("contratos_pagos") + 1
	add_honor(t, 7.0)


# ---------------------------------------------------------------- crimes

## O jogador cometeu um crime aqui. Procura testemunhas; retorna "visto", "sem_rosto" ou "".
func commit_crime(kind: String, where: Vector3, victim: Node = null) -> String:
	var info: Dictionary = CRIMES.get(kind, CRIMES["agressao"])
	var t := region_at(where)
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var seen := false
	var face := false
	var shouter: Node3D = null
	for w in _witnesses(where, victim):
		seen = true
		if _identifies(w, player):
			face = true
			if shouter == null:
				shouter = w
	if victim is Villager and not (victim as Villager).is_dead() and kind in ["agressao", "agressao_guarda", "invasao"]:
		# a própria vítima viu quem foi (estava ali)
		seen = true
		face = face or _identifies(victim as Node3D, player)
		if shouter == null and face:
			shouter = victim as Node3D
	if not seen:
		if kind == "assassinato" and victim is Node3D:
			_bodies.append({"node": victim, "town": t, "time": Time.get_ticks_msec(),
				"seen_near": _last_seen.get(t, -999999) > Time.get_ticks_msec() - 90000})
		deeds["crimes_ocultos"] = deed_count("crimes_ocultos") + 1
		return ""
	if t != "":
		_town(t).alert = 120.0
	if not face:
		Events.notify.emit("Alguém viu o %s, mas não reconheceu seu rosto. A guarda de %s está alerta." % [info.name, t if t != "" else "região"])
		_shout(shouter if shouter else (victim as Node3D if victim is Node3D else null), kind)
		return "sem_rosto"
	_shout(shouter, kind)
	_register(kind, t)
	return "visto"


func _register(kind: String, t: String) -> void:
	var info: Dictionary = CRIMES.get(kind, CRIMES["agressao"])
	deeds[kind] = deed_count(kind) + 1
	if t == "":
		return
	var d := _town(t)
	d.bounty = int(d.bounty) + int(info.fine)
	(d.crimes as Array).append(info.name)
	add_honor(t, float(info.honor), 0.25)
	Events.notify.emit("Crime visto: %s. Recompensa pela sua cabeça em %s: %d moedas." % [info.name, t, int(d.bounty)])


func _shout(who: Node3D, kind: String) -> void:
	var lines: Array = SHOUT.get(kind, SHOUT["agressao"])
	Events.notify.emit("\"%s\"" % lines.pick_random())
	if who is Villager:
		(who as Villager).startle(who.global_position - (who as Node3D).global_basis.z)
	# quem ouve o grito foge (não-guardas) ou vem ver (guardas)
	for v in get_tree().get_nodes_in_group("villagers"):
		if v is Villager and (v as Node3D).global_position.distance_to(who.global_position if who else Vector3.ZERO) < 25.0:
			(v as Villager).hear_crime(who.global_position if who else Vector3.ZERO)


## Moradores que viram: perto, acordados, com linha de visão até o jogador.
func _witnesses(where: Vector3, victim: Node) -> Array:
	var out: Array = []
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return out
	var space := player.get_world_3d().direct_space_state
	var eye_p := player.global_position + Vector3.UP * 1.4
	for v in get_tree().get_nodes_in_group("villagers"):
		var n := v as Node3D
		if n == victim or not n.visible or (n.has_method("is_dead") and n.is_dead()):
			continue
		var d := n.global_position.distance_to(where)
		if d > 26.0:
			continue
		var head := n.global_position + Vector3.UP * 1.6
		# de costas e longe não vê (de perto ouve e se vira)
		var fwd := -n.global_basis.z
		var to := (eye_p - head)
		if d > 7.0 and fwd.dot(to.normalized()) < -0.2:
			continue
		var q := PhysicsRayQueryParameters3D.create(head, eye_p, 1)
		if not space.intersect_ray(q).is_empty():
			continue
		out.append(n)
	return out


## Reconhece o rosto? De noite e de longe, ou agachado no escuro, não.
func _identifies(w: Node3D, player: Node3D) -> bool:
	if player == null:
		return false
	var d := w.global_position.distance_to(player.global_position)
	var night := WorldTime.instance != null and WorldTime.instance.is_night()
	var crouch := bool(player.get("is_crouching"))
	if night and (d > 9.0 or (crouch and d > 4.0)):
		return false
	return d < 22.0


## Algum morador viu o jogador na vila agora (para a investigação de corpos achados depois).
func seen_in(t: String) -> void:
	if t != "":
		_last_seen[t] = Time.get_ticks_msec()


func _process(delta: float) -> void:
	for t in towns:
		if float(towns[t].alert) > 0.0:
			towns[t].alert = maxf(0.0, float(towns[t].alert) - delta)
	_check -= delta
	if _check > 0.0:
		return
	_check = 2.0
	_investigate()


## Corpos que ninguém viu cair: depois de um tempo alguém acha; a guarda investiga.
func _investigate() -> void:
	for b in _bodies.duplicate():
		var age := (Time.get_ticks_msec() - int(b.time)) / 1000.0
		if age < 25.0:
			continue
		_bodies.erase(b)
		var t: String = b.town
		if t == "":
			continue
		_town(t).alert = 240.0
		if bool(b.seen_near):
			Events.notify.emit("Acharam um corpo em %s. Testemunhas lembram de você por perto: a guarda te acusa." % t)
			_register("assassinato", t)
		else:
			Events.notify.emit("Acharam um corpo em %s. A guarda investiga, mas ninguém sabe quem foi." % t)


## A guarda dessa vila está procurando alguém (crime sem rosto ou corpo achado)?
func on_alert(t: String) -> bool:
	return t != "" and float(_town(t).alert) > 0.0


# ---------------------------------------------------------------- justiça

## Pagar a multa: some a recompensa e o que foi roubado é devolvido.
func pay_fine(t: String, player: Node) -> bool:
	var inv: Inventory = player.get("inventory")
	var due := bounty(t)
	if inv == null or inv.count_of(&"coin") < due:
		return false
	inv.consume(&"coin", due)
	_confiscate(inv)
	_clear(t, 3.0)
	Events.notify.emit("Multa paga em %s: %d moedas. O que foi roubado voltou ao dono." % [t, due])
	return true


## Ir preso: o tempo passa (um dia a cada ~150 moedas), o roubado é confiscado, fome e sede.
func go_to_jail(t: String, player: Node) -> void:
	var due := bounty(t)
	var days := clampi(1 + due / 150, 1, 5)
	var inv: Inventory = player.get("inventory")
	ChoicePanel.fade_through(func() -> void:
		if inv:
			_confiscate(inv)
		var wt := WorldTime.instance
		if wt:
			wt.hour = 7.0
			wt.day += days
		var stats = player.get("stats")
		if stats:
			stats.food = maxf(20.0, float(stats.food) - 30.0)
			stats.water = maxf(20.0, float(stats.water) - 30.0)
		var jail := _jail_spot(t)
		if jail != Vector3.INF and player is Node3D:
			(player as Node3D).global_position = jail
		_clear(t, 8.0)
		Events.notify.emit("%d dia(s) na cadeia de %s. Pena cumprida — a vila não esqueceu, mas a dívida está paga." % [days, t]), 2.0)


func _jail_spot(t: String) -> Vector3:
	for s in get_tree().get_nodes_in_group("settlements"):
		if String(s.get("place_name")) == t:
			var p := (s as Node3D).global_position + Vector3(4, 0, 4)
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 60.0, p + Vector3.DOWN * 60.0, 1)
			var hit := (s as Node3D).get_world_3d().direct_space_state.intersect_ray(q)
			return (hit.position as Vector3) + Vector3.UP * 0.2 if not hit.is_empty() else p
	return Vector3.INF


func _clear(t: String, honor_back: float) -> void:
	var d := _town(t)
	d.bounty = 0
	d.alert = 0.0
	(d.crimes as Array).clear()
	add_honor(t, honor_back, 0.0)
	changed.emit()


func _confiscate(inv: Inventory) -> void:
	for id in stolen:
		var n := mini(int(stolen[id]), inv.count_of(id))
		if n > 0:
			inv.consume(id, n)
	stolen.clear()


## Resistir/fugir da prisão: mais um crime, e os guardas lutam.
func resist(t: String) -> void:
	_register("resistencia", t)


## Recompensa cobrada de um procurado (contrato "recompensa" ou caçador de recompensas vencido).
func bounty_collected(where: Vector3) -> void:
	deed("recompensas", where)


# ---------------------------------------------------------------- texto para a tela

func summary_text() -> String:
	var lines: Array = []
	var ts := titles()
	lines.append("Títulos: " + (", ".join(ts) if not ts.is_empty() else "nenhum ainda — o mundo ainda não sabe quem você é"))
	lines.append("")
	var names := towns.keys()
	names.sort()
	for t in names:
		var d: Dictionary = towns[t]
		var s := "%s — %s (honra %+d)" % [t, title_in(t), roundi(float(d.honor))]
		if int(d.bounty) > 0:
			s += " · PROCURADO: %d moedas (%s)" % [int(d.bounty), ", ".join(d.crimes)]
		var pf := price_factor(t)
		if pf < 1.0:
			s += " · desconto de %d%%" % roundi((1.0 - pf) * 100.0)
		elif pf > 1.0:
			s += " · preços %d%% mais caros" % roundi((pf - 1.0) * 100.0)
		lines.append(s)
	lines.append("")
	for f in FACTIONS:
		if factions.has(f):
			lines.append("%s: %s" % [FACTIONS[f], _standing_word(faction(f))])
	lines.append("")
	lines.append("Feitos: %d bandidos, %d chefes, %d lobos, %d contratos, %d recompensas cobradas, %d ruínas exploradas, %d caçadas" % [
		deed_count("bandidos"), deed_count("chefes"), deed_count("lobos"), deed_count("contratos"),
		deed_count("recompensas"), deed_count("ruinas"), deed_count("caca")])
	return "\n".join(lines)


func _standing_word(v: float) -> String:
	if v >= 50.0:
		return "aliado (%+d)" % roundi(v)
	if v >= 15.0:
		return "amigável (%+d)" % roundi(v)
	if v > -15.0:
		return "neutro (%+d)" % roundi(v)
	if v > -50.0:
		return "hostil (%+d)" % roundi(v)
	return "inimigo jurado (%+d)" % roundi(v)


func reset() -> void:
	towns.clear()
	factions.clear()
	deeds.clear()
	stolen.clear()
	_titles.clear()
	_bodies.clear()
	changed.emit()
