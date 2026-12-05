extends RefCounted
## Masmorras, ruínas e civilizações antigas, montadas por código no build (como as cavernas:
## interiores bem abaixo do mapa, mostrados só com o jogador dentro — o mundo lá de cima some).
##
## Cada masmorra é uma planta em quadrados de 4 m (uma letra por sala) com: alturas diferentes,
## escadarias que descem de verdade, salas grandes, corredores estreitos, salas secretas
## (parede falsa + alavanca escondida), portas com chave, portas de enigma (pilares de símbolos
## com a pista numa inscrição), placas de pressão (dardos/lâminas, dá para examinar e desarmar),
## estátuas, sarcófagos, nichos de ossos, estantes de livros, trilhos de mina, casas escavadas,
## inscrições e diários que contam a história do lugar, inimigos próprios e um chefe por
## masmorra, com o tesouro e a relíquia no fim.
##
##   Catacumbas da Capela — mortos-vivos, sala secreta, chave na cripta, o Abade Sem Descanso.
##   Túmulo do Rei Varn   — galeria dos reis, lâminas no corredor, enigma dos três pilares, o Rei.
##   Templo de Aurenos    — colunata, dardos, enigma das quatro serpentes, o Guardião de Pedra.
##   Biblioteca Perdida   — (sem marca no mapa) estantes, estante falsa, a Sentinela de Bronze.
##   Cidade Subterrânea   — (sem marca no mapa) praça escavada, feras, a Mãe das Profundezas.

const CELL := 4.0
const WP := preload("res://tools/world_places.gd")

var wp            # tools/world_places.gd (box, flush, mats, rng, wg...)
var rng: RandomNumberGenerator


func _init(world_places) -> void:
	wp = world_places
	rng = wp.rng


# ---------------------------------------------------------------- as cinco masmorras

func defs() -> Array:
	return [
		{"name": "Catacumbas da Capela", "site": "Capela Esquecida", "off": Vector2(0, 2), "hidden": false,
			"prompt_in": "Descer às catacumbas", "prompt_out": "Subir para a capela",
			"theme": {"floor": "dg_floor", "wall": "dg_stone", "ceil": "dg_stone", "trim": "wood_dark", "light": Color(1.0, 0.62, 0.32)},
			"map": [
				"....E.....",
				"....S.....",
				"....S.....",
				".XXAAA.KK.",
				".XXAAATKK.",
				"...AAA....",
				"....L.....",
				"....L.....",
				"..PPPPP...",
				"..PPPPP...",
				"..BBBBB...",
				"..BBBBB...",
				"..BBBBB...",
				"...RRR....",
			],
			"rooms": {
				"E": {"y": 0.0, "h": 4.5, "kind": "entry"},
				"S": {"y": 0.0, "h": 5.0, "stair": [0.0, -4.0, "z"]},
				"A": {"y": -4.0, "h": 5.5, "lights": 1, "feat": ["niches", "bones", "pillars4"],
					"spawns": [["esqueleto", Vector3(-3, 0, 2)], ["esqueleto", Vector3(3, 0, -2)]],
					"rise": "Ossos estalam nos nichos... os mortos se levantam!",
					"lore": [["Diário do irmão Anselmo", "Dia 40 da peste. Os que morreram não ficam deitados. O abade mandou lacrar as galerias de baixo com o Selo da ordem e ficou lá dentro, rezando.\n\nSe alguém ler isto: a chave da capela dos selos ficou na cripta leste, com o irmão Tomás. Não acordem o abade.", "wall_s"]]},
				"T": {"y": -4.0, "h": 3.4, "trap": "darts"},
				"K": {"y": -4.0, "h": 4.0, "lights": 1, "feat": ["sarcophagi2"], "chest": {"tier": 1, "items": {"old_key": 1}, "name": "Ossário do irmão Tomás"},
					"spawns": [["esqueleto", Vector3(0, 0, 2)]], "rise": "A tampa do sarcófago desliza..."},
				"X": {"y": -4.0, "h": 3.4, "lights": 1, "feat": ["bones"], "chest": {"tier": 2, "name": "Tesouro escondido dos monges"},
					"lore": [["Inscrição na parede", "AQUI OS IRMÃOS GUARDARAM O QUE A PESTE NÃO PODIA LEVAR.", "wall_n"]]},
				"L": {"y": -4.0, "h": 3.4},
				"P": {"y": -4.0, "h": 5.0, "lights": 1, "feat": ["altar", "banners"],
					"lore": [["Placa de bronze", "CAPELA DOS SELOS. QUEM PASSAR DESTA PORTA ENCONTRARÁ O ABADE SEM DESCANSO.", "wall_s"]]},
				"B": {"y": -4.0, "h": 7.0, "lights": 2, "feat": ["sarcophagi4", "pillars4", "bones"],
					"boss": ["abade", Vector3(0, 0, 2), "Abade Sem Descanso"]},
				"R": {"y": -4.0, "h": 4.5, "lights": 1, "feat": ["altar"],
					"chest": {"tier": 2, "items": {"relic_seal": 1, "coin": 120}, "name": "Relicário do Abade", "boss_lock": true}},
			},
			"links": [["E", "S", ""], ["S", "A", ""], ["A", "T", ""], ["T", "K", "door"], ["A", "X", "secret"],
				["A", "L", ""], ["L", "P", "key"], ["P", "B", "boss"], ["B", "R", ""]],
			"hidden_lever": "A"},

		{"name": "Túmulo do Rei Varn", "site": "Castelo de Varn", "off": Vector2(6, 6), "hidden": false,
			"prompt_in": "Descer ao túmulo do rei", "prompt_out": "Subir ao castelo",
			"theme": {"floor": "cobble", "wall": "stone", "ceil": "dg_stone", "trim": "gold", "light": Color(1.0, 0.7, 0.4)},
			"map": [
				".....E......",
				".....S......",
				".....S......",
				"AAGGGGGGG...",
				"AAGGGGGGG...",
				".....H......",
				".....H......",
				"...QQQQQ....",
				"...QQQQQ....",
				".....V......",
				"..TTTTTTT...",
				"..TTTTTTT...",
				"..TTTTTTT...",
				"..TTTTTTT...",
				".....W......",
				"....WWW.....",
			],
			"rooms": {
				"E": {"y": 0.0, "h": 4.5, "kind": "entry"},
				"S": {"y": 0.0, "h": 5.5, "stair": [0.0, -5.0, "z"]},
				"G": {"y": -5.0, "h": 6.5, "lights": 2, "feat": ["statues_kings", "banners"],
					"lever": "A",
					"lore": [["Galeria dos Reis", "SETE REIS DE VARN. SEIS DORMEM EM PAZ. O SÉTIMO JUROU QUE NENHUM INIMIGO TOCARIA SUA COROA — NEM DEPOIS DA MORTE.", "wall_n"]]},
				"A": {"y": -5.0, "h": 4.0, "lights": 1, "feat": ["racks"], "chest": {"tier": 2, "items": {"lockpick": 3}, "name": "Arsenal da guarda real"}},
				"H": {"y": -5.0, "h": 3.4, "trap": "spikes"},
				"Q": {"y": -5.0, "h": 5.0, "lights": 1,
					"puzzle": [0, 1, 3],
					"spawns": [["esqueleto", Vector3(-4, 0, 0)], ["esqueleto", Vector3(4, 0, 0)]],
					"rise": "Os guardas do rei despertam para defender a porta!",
					"lore": [["Inscrição sobre a porta", "AO NASCER, O REI OLHAVA O SOL.\nAO DORMIR, A LUA.\nAO MORRER, O OLHO DE DEUS O VIU.\n\n(Três pilares giratórios, da esquerda para a direita.)", "wall_s"]]},
				"V": {"y": -5.0, "h": 3.6},
				"T": {"y": -5.0, "h": 8.0, "lights": 2, "feat": ["pillars6", "throne", "banners"],
					"boss": ["rei", Vector3(0, 0, 3), "Rei Varn, o Morto-Vivo"]},
				"W": {"y": -5.0, "h": 4.5, "lights": 1, "feat": ["sarcophagus_king"],
					"chest": {"tier": 2, "items": {"relic_crown": 1, "ancient_mail": 1, "coin": 150}, "name": "Câmara mortuária de Varn", "boss_lock": true},
					"lore": [["Carta selada", "Meu senhor partiu levando a coroa. Que quem a tirar dele tenha mais coragem do que eu.\n— Aldric, último capitão da guarda de Varn", "floor"]]},
			},
			"links": [["E", "S", ""], ["S", "G", ""], ["G", "A", "lever"], ["G", "H", ""], ["H", "Q", ""], ["Q", "V", "puzzle"],
				["V", "T", "boss"], ["T", "W", ""]]},

		{"name": "Templo de Aurenos", "site": "Templo Afundado", "off": Vector2(-4, 5), "hidden": false,
			"prompt_in": "Entrar no templo afundado", "prompt_out": "Sair do templo",
			"theme": {"floor": "sandstone", "wall": "sandstone", "ceil": "sandstone", "trim": "gold", "light": Color(1.0, 0.78, 0.45)},
			"map": [
				"......E.....",
				"......S.....",
				"ZZZCCCCCCC..",
				"ZZZCCCCCCC..",
				"...CCCCCCC..",
				"......D.....",
				"......D.....",
				"......D.....",
				"....YYYYY...",
				"....YYYYY...",
				"......N.....",
				"...MMMMMMM..",
				"...MMMMMMM..",
				"...MMMMMMM..",
				"......O.....",
				".....OOO....",
			],
			"rooms": {
				"E": {"y": 0.0, "h": 4.5, "kind": "entry"},
				"S": {"y": 0.0, "h": 5.0, "stair": [0.0, -3.0, "z"]},
				"C": {"y": -3.0, "h": 7.0, "lights": 2, "feat": ["columns", "statues_aurenos", "rubble"],
					"spawns": [["guardiao", Vector3(-6, 0, 0)], ["guardiao", Vector3(6, 0, 2)]],
					"rise": "Pedra raspa em pedra: as estátuas da colunata se movem!",
					"lore": [["Mural de Aurenos", "O povo de Aurenos ergueu este templo à serpente que dorme sob a montanha. Quando a serpente acordou, a terra engoliu a cidade, e o templo afundou com ela.", "wall_n"]]},
				"Z": {"y": -3.0, "h": 4.0, "lights": 1, "feat": ["idols"], "chest": {"tier": 2, "items": {"coin": 200}, "name": "Oferendas de Aurenos"}},
				"D": {"y": -3.0, "h": 3.4, "trap": "darts"},
				"Y": {"y": -3.0, "h": 5.0, "lights": 1,
					"puzzle": [2, 0, 3, 1],
					"lore": [["Versos na parede", "PRIMEIRO A SERPENTE QUE RASTEJA,\nDEPOIS O SOL QUE A QUEIMA,\nO OLHO QUE TUDO VÊ,\nE POR FIM A LUA QUE ESCONDE.\n\n(Quatro pilares, da esquerda para a direita.)", "wall_s"]]},
				"N": {"y": -3.0, "h": 4.0},
				"M": {"y": -3.0, "h": 9.0, "lights": 2, "feat": ["columns", "altar", "serpent"],
					"boss": ["golem", Vector3(0, 0, 2), "Guardião de Pedra de Aurenos"]},
				"O": {"y": -3.0, "h": 4.5, "lights": 1, "feat": ["altar"],
					"chest": {"tier": 2, "items": {"relic_tablet": 1, "ancient_blade": 1}, "name": "Altar das Oferendas", "boss_lock": true}},
			},
			"links": [["E", "S", ""], ["S", "C", ""], ["C", "Z", "secret"], ["C", "D", ""], ["D", "Y", ""], ["Y", "N", "puzzle"],
				["N", "M", "boss"], ["M", "O", ""]],
			"hidden_lever": "C"},

		{"name": "Biblioteca Perdida", "near": Vector2(-470, -430), "hidden": true,
			"prompt_in": "Descer pela escada escondida", "prompt_out": "Subir para a montanha",
			"theme": {"floor": "planks", "wall": "dg_stone", "ceil": "wood_dark", "trim": "wood_dark", "light": Color(1.0, 0.75, 0.5)},
			"map": [
				"....E......",
				"....S......",
				"..LLLLLLVV.",
				"..LLLLLLVV.",
				"..LLLLLL...",
				"....c......",
				"...RRRR....",
				"...RRRR....",
				".....a.....",
				"...AAAAA...",
				"...AAAAA...",
				"...AAAAA...",
			],
			"rooms": {
				"E": {"y": 0.0, "h": 4.5, "kind": "entry"},
				"S": {"y": 0.0, "h": 5.0, "stair": [0.0, -3.5, "z"]},
				"L": {"y": -3.5, "h": 7.0, "lights": 2, "feat": ["shelves", "tables"],
					"spawns": [["esqueleto", Vector3(-4, 0, 0)], ["esqueleto", Vector3(5, 0, 2)]],
					"rise": "Entre as estantes, os antigos guardiões dos livros se levantam!",
					"lore": [["Livro aberto sobre a mesa", "Catálogo da Grande Biblioteca de Aurenos. Ala norte: história. Ala sul: as estrelas. O Último Livro, que conta como a cidade caiu, foi escondido atrás da estante dos reis — só a alavanca de bronze a move.", "table"]]},
				"V": {"y": -3.5, "h": 3.6, "lights": 1, "feat": ["shelves"],
					"chest": {"tier": 2, "items": {"old_book": 1, "aurenos_bow": 1}, "name": "Cofre do bibliotecário"}},
				"c": {"y": -3.5, "h": 3.4},
				"R": {"y": -3.5, "h": 4.5, "lights": 1, "feat": ["tables", "shelves"],
					"lore": [["Diário do último bibliotecário", "A cidade lá em cima já caiu. Selei a porta e acordei a Sentinela de bronze para guardar o arquivo. Ela não distingue amigo de inimigo. Que os deuses me perdoem.", "table"]]},
				"a": {"y": -3.5, "h": 3.4, "trap": "darts"},
				"A": {"y": -3.5, "h": 6.0, "lights": 2, "feat": ["shelves", "pillars4"],
					"boss": ["sentinela", Vector3(0, 0, 2), "Sentinela de Bronze"],
					"chest": {"tier": 2, "items": {"coin": 160}, "name": "Arquivo de Aurenos", "boss_lock": true}},
			},
			"links": [["E", "S", ""], ["S", "L", ""], ["L", "V", "secret"], ["L", "c", ""], ["c", "R", ""], ["R", "a", ""], ["a", "A", "boss"]],
			"hidden_lever": "L"},

		{"name": "Cidade Subterrânea", "near": Vector2(470, 690), "hidden": true,
			"prompt_in": "Descer pela escada na areia", "prompt_out": "Subir para o deserto",
			"theme": {"floor": "sandstone", "wall": "cave", "ceil": "cave", "trim": "wood_dark", "light": Color(1.0, 0.6, 0.3)},
			"map": [
				".....E......",
				".....S......",
				".....S......",
				"..PPPPPPPP..",
				"HHPPPPPPPP..",
				"HHPPPPPPPP..",
				"..PPPPPPPP..",
				"......g.....",
				"......g.....",
				"....NNNNN...",
				"....NNNNN...",
				"....NNNNN...",
				"......I.....",
			],
			"rooms": {
				"E": {"y": 0.0, "h": 4.5, "kind": "entry"},
				"S": {"y": 0.0, "h": 5.5, "stair": [0.0, -6.0, "z"]},
				"P": {"y": -6.0, "h": 11.0, "lights": 2, "feat": ["houses", "well", "rubble"],
					"spawns": [["rastejante", Vector3(-5, 0, 2)], ["rastejante", Vector3(4, 0, -2)], ["rastejante", Vector3(8, 0, 4)]],
					"rise": "Algo se arrasta entre as casas escavadas...",
					"lore": [["Tábua de um morador", "As feras subiram dos poços. Fechamos o portão do templo e escondemos a chave em casa. O Ídolo ficou lá dentro, com a Mãe delas.", "wall_n"]]},
				"H": {"y": -6.0, "h": 4.0, "lights": 1, "feat": ["tables"], "chest": {"tier": 1, "items": {"old_key": 1}, "name": "Arca de uma casa"}},
				"g": {"y": -6.0, "h": 4.0, "trap": "spikes"},
				"N": {"y": -6.0, "h": 8.0, "lights": 1, "feat": ["bones", "rubble"],
					"boss": ["mae", Vector3(0, 0, 2), "Mãe das Profundezas"]},
				"I": {"y": -6.0, "h": 4.5, "lights": 1, "feat": ["altar"],
					"chest": {"tier": 2, "items": {"relic_idol": 1, "coin": 120}, "name": "Santuário do Ídolo", "boss_lock": true}},
			},
			"links": [["E", "S", ""], ["S", "P", ""], ["P", "H", "door"], ["P", "g", "key"], ["g", "N", "boss"], ["N", "I", ""]]},
	]


# ---------------------------------------------------------------- montagem

func build_all(root: Node3D, caves_root: Node3D) -> void:
	var list := defs()
	for k in list.size():
		build(root, caves_root, list[k], k)
	print("  masmorras: %d" % list.size())


func _place_index(nm: String) -> int:
	for i in wp.wg.places.size():
		if wp.wg.places[i][0] == nm:
			return i
	return -1


## Lugar plano perto de (x, z) para a entrada escondida.
func _flat_near(c: Vector2) -> Vector3:
	var best := Vector3(c.x, wp.wg.height(c.x, c.y), c.y)
	var bs := INF
	for k in 40:
		var a := k * 2.399
		var r := 6.0 + k * 2.0
		var p := c + Vector2(cos(a), sin(a)) * r
		var h0: float = wp.wg.height(p.x, p.y)
		var slope := 0.0
		for o in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
			slope = maxf(slope, absf(float(wp.wg.height(p.x + o.x, p.y + o.y)) - h0))
		if h0 < -2.0:
			continue
		if slope < bs:
			bs = slope
			best = Vector3(p.x, h0, p.y)
		if slope < 0.6:
			break
	return best


func build(root: Node3D, caves_root: Node3D, d: Dictionary, k: int) -> void:
	var origin: Vector3 = WP.CAVE_ORIGIN + Vector3(k * 480.0, 0, 900.0)
	var droot := Node3D.new()
	droot.name = "Dungeon%d" % k
	droot.position = origin
	caves_root.add_child(droot)
	# ---- planta
	var cells := {}       # Vector2i -> letra
	var rows: Array = d.map
	for z in rows.size():
		var row: String = rows[z]
		for x in row.length():
			var ch := row[x]
			if ch != ".":
				cells[Vector2i(x, z)] = ch
	var rooms: Dictionary = d.rooms
	var bounds := {}      # letra -> Rect2i
	for c: Vector2i in cells:
		var l: String = cells[c]
		if not bounds.has(l):
			bounds[l] = Rect2i(c, Vector2i.ONE)
		else:
			bounds[l] = (bounds[l] as Rect2i).merge(Rect2i(c, Vector2i.ONE))
	var th: Dictionary = d.theme
	var b = WP.Batch.new()
	b.cell = 16.0   # quadras: no celular cada malha recebe no máximo 8 luzes
	# ---- portas (arestas com passagem) e quem fica com cada uma
	var doorways := {}    # "x,z|dir" (aresta) -> [link]
	for link in d.links:
		var e := _shared_edge(cells, String(link[0]), String(link[1]))
		if e.is_empty():
			push_error("masmorra %s: %s e %s não se encostam" % [d.name, link[0], link[1]])
			continue
		doorways[_edge_key(e[0], e[1])] = [link, e]
	# ---- piso, teto e paredes por quadrado
	for c: Vector2i in cells:
		var l: String = cells[c]
		var info: Dictionary = rooms.get(l, {})
		var y0 := _floor_y(info, bounds[l], c, 0.5)
		var h: float = info.get("h", 4.0)
		var center := Vector3((c.x + 0.5) * CELL, 0, (c.y + 0.5) * CELL)
		if info.has("stair"):
			_stairs(b, th, info, bounds[l], c)
		else:
			wp.box(b, th.floor, Vector3(CELL, 0.5, CELL), WP.T(center.x, y0 - 0.25, center.z), true)
		var ylo := minf(_floor_y(info, bounds[l], c, 0.0), _floor_y(info, bounds[l], c, 1.0))
		var yhi := maxf(_floor_y(info, bounds[l], c, 0.0), _floor_y(info, bounds[l], c, 1.0)) + h
		wp.box(b, th.ceil, Vector3(CELL, 0.5, CELL), WP.T(center.x, yhi + 0.25, center.z))
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dir
			var nl: String = cells.get(n, "")
			var key := _edge_key(c, n)
			var edge_mid := center + Vector3(dir.x, 0, dir.y) * CELL * 0.5
			var along := Vector3(absf(dir.y), 0, absf(dir.x))
			if nl == l:
				continue
			if doorways.has(key):
				# lintel em cima da passagem (só um lado constrói)
				if l < nl or nl == "":
					var top := yhi
					var ninfo: Dictionary = rooms.get(nl, {})
					top = maxf(top, ylo + float(ninfo.get("h", 4.0)))
					var lh := top - (ylo + 3.2)
					if lh > 0.05:
						wp.box(b, th.wall, along * CELL + Vector3(dir.x, 0, dir.y).abs() * 0.6 + Vector3.UP * lh,
							WP.T(edge_mid.x, ylo + 3.2 + lh * 0.5, edge_mid.z), true)
					# batentes da passagem
					for s: float in [-1.0, 1.0]:
						var jp := edge_mid + along * s * 1.55
						wp.box(b, th.wall, along * 0.9 + Vector3(dir.x, 0, dir.y).abs() * 0.6 + Vector3.UP * 3.2,
							WP.T(jp.x, ylo + 1.6, jp.z), true)
						wp.box(b, th.trim, Vector3(0.25, 3.3, 0.25) + Vector3(dir.x, 0, dir.y).abs() * 0.4,
							WP.T(edge_mid.x + along.x * s * 1.15, ylo + 1.65, edge_mid.z + along.z * s * 1.15))
				continue
			# parede cheia (de cada lado a sua)
			var wall_h := yhi - ylo + 0.5
			wp.box(b, th.wall, along * CELL + Vector3(dir.x, 0, dir.y).abs() * 0.5 + Vector3.UP * wall_h,
				WP.T(edge_mid.x - dir.x * 0.25, ylo + wall_h * 0.5 - 0.25, edge_mid.z - dir.y * 0.25), true)
	# ---- portas de verdade (objetos) nas passagens
	var door_nodes := {}
	for key in doorways:
		var link: Array = doorways[key][0]
		var e: Array = doorways[key][1]
		var lock := String(link[2])
		if lock == "":
			continue
		var dn := _door(droot, th, cells, rooms, bounds, e, lock, "%s%s" % [link[0], link[1]])
		door_nodes["%s%s" % [link[0], link[1]]] = dn
	# ---- salas: luzes, mobília, inimigos, tesouros, histórias
	var entry_pos := Vector3.ZERO
	var entry_yaw := 0.0
	var rewards: Array = []
	for l in bounds:
		var info: Dictionary = rooms.get(l, {})
		var r: Rect2i = bounds[l]
		var rc := Vector3((r.position.x + r.size.x * 0.5) * CELL, _floor_y(info, r, r.position, 0.5), (r.position.y + r.size.y * 0.5) * CELL)
		var half := Vector2(r.size.x * CELL * 0.5, r.size.y * CELL * 0.5)
		if info.get("kind", "") == "entry":
			entry_pos = rc + Vector3(0, 0.3, 0)
			entry_yaw = PI
			_exit_stairs(b, th, droot, rc, d)
		for i in int(info.get("lights", 0)):
			var lp := rc + Vector3((i - (int(info.lights) - 1) * 0.5) * half.x * 0.9, float(info.get("h", 4.0)) - 1.2, 0)
			_light(b, droot, lp, th.light, maxf(half.x, half.y) * 1.6 + 6.0)
		for f in info.get("feat", []):
			_feature(b, droot, String(f), rc, half, info, th)
		for lo in info.get("lore", []):
			_lore(b, droot, lo, rc, half)
		if info.has("chest"):
			_chest(b, droot, info.chest, rc, half, k, l)
		if info.has("trap"):
			_trap(droot, String(info.trap), rc)
		if info.has("puzzle"):
			var door: Node = null
			for dk in door_nodes:
				if String(dk).begins_with(l) and (door_nodes[dk] as Node).get("lock") == "puzzle":
					door = door_nodes[dk]
			_puzzle(b, droot, info.puzzle, rc, half, door)
		if info.has("lever"):
			for dk in door_nodes:
				if String(dk).ends_with(String(info.lever)) or String(dk).begins_with(String(info.lever)):
					_lever(b, droot, rc + Vector3(-half.x + 0.4, 1.3, 0), PI * 0.5, door_nodes[dk], false)
		if d.get("hidden_lever", "") == l:
			for dk in door_nodes:
				if String(dk).begins_with(l) and (door_nodes[dk] as Node).get("lock") == "lever":
					_lever(b, droot, rc + Vector3(0, 1.2, -half.y + 0.35), 0.0, door_nodes[dk], true)
		if info.has("spawns") or info.has("boss"):
			var room := DungeonRoom.new()
			room.name = "Room" + l
			room.position = rc
			room.half = half - Vector2(0.6, 0.6)
			var sp: Array = []
			for s in info.get("spawns", []):
				sp.append([s[0], s[1]])
			room.spawns = sp
			if info.has("boss"):
				room.boss = info.boss
			room.rise_text = info.get("rise", "")
			room.set_meta("dungeon", d.name)
			droot.add_child(room)
			if info.has("boss"):
				for dk in door_nodes:
					if (door_nodes[dk] as Node).get("lock") == "boss" and String(dk).ends_with(l):
						room.gate = room.get_path_to(door_nodes[dk])
				rewards.append([room, l])
	# o baú do chefe pode ser criado depois da sala dele: liga no fim
	for rw in rewards:
		var rroom := rw[0] as Node3D
		var chest := droot.find_child("Chest_" + _next_room(d, rw[1]), false, false)
		if chest == null:
			chest = droot.find_child("Chest_" + rw[1], false, false)
		if chest:
			rroom.reward = rroom.get_path_to(chest)
		else:
			push_warning("masmorra %s: sala do chefe sem baú" % d.name)
	wp.flush(b, droot, "Shell", 260.0, false)
	# ---- entrada lá em cima
	_surface_entrance(root, d, droot, entry_pos, entry_yaw, k)


func _next_room(d: Dictionary, l: String) -> String:
	for link in d.links:
		if String(link[0]) == l:
			var nxt := String(link[1])
			if (d.rooms.get(nxt, {}) as Dictionary).has("chest"):
				return nxt
	return l


func _edge_key(a: Vector2i, c: Vector2i) -> String:
	var p := a if (a.x < c.x or (a.x == c.x and a.y < c.y)) else c
	var q := c if p == a else a
	return "%d,%d|%d,%d" % [p.x, p.y, q.x, q.y]


## Aresta compartilhada entre duas salas (a do meio, se houver várias).
func _shared_edge(cells: Dictionary, a: String, c: String) -> Array:
	var pairs: Array = []
	for p: Vector2i in cells:
		if cells[p] != a:
			continue
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if cells.get(p + dir, "") == c:
				pairs.append([p, p + dir])
	if pairs.is_empty():
		return []
	return pairs[pairs.size() / 2]


## Altura do chão num ponto do quadrado (t = 0..1 ao longo da escada).
func _floor_y(info: Dictionary, r: Rect2i, c: Vector2i, t: float) -> float:
	if not info.has("stair"):
		return float(info.get("y", 0.0))
	var st: Array = info.stair
	var axis: String = st[2]
	var n := r.size.y if axis == "z" else r.size.x
	var i := (c.y - r.position.y) if axis == "z" else (c.x - r.position.x)
	var f := (i + t) / float(n)
	return lerpf(float(st[0]), float(st[1]), f)


func _stairs(b, th: Dictionary, info: Dictionary, r: Rect2i, c: Vector2i) -> void:
	var steps := 8
	var axis: String = info.stair[2]
	for s in steps:
		var t0 := float(s) / steps
		var y := _floor_y(info, r, c, t0 + 0.5 / steps)
		var along := (s + 0.5) / steps * CELL
		var pos := Vector3((c.x) * CELL, 0, (c.y) * CELL)
		var sz := Vector3(CELL, 0.0, CELL / steps)
		if axis == "z":
			pos += Vector3(CELL * 0.5, 0, along)
		else:
			pos += Vector3(along, 0, CELL * 0.5)
			sz = Vector3(CELL / steps, 0.0, CELL)
		var top := y
		var bottom := minf(float(info.stair[0]), float(info.stair[1])) - 0.5
		sz.y = top - bottom
		wp.box(b, th.floor, sz, WP.T(pos.x, bottom + sz.y * 0.5, pos.z), true)


func _light(b, parent: Node3D, at: Vector3, col: Color, rng_m: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col.lerp(Color(1.0, 0.92, 0.8), 0.35)
	l.light_energy = 2.3
	l.omni_range = clampf(rng_m, 9.0, 18.0)
	l.omni_attenuation = 0.85
	l.shadow_enabled = false
	l.position = at
	parent.add_child(l)
	# braseiro pendurado (corrente + bacia com brasa e chama macia)
	wp.cyl(b, "metal", 0.01, 0.01, 1.0, WP.T(at.x, at.y + 0.7, at.z), 4)
	wp.cyl(b, "metal", 0.28, 0.16, 0.18, WP.T(at.x, at.y, at.z), 10)
	wp.box(b, "coal", Vector3(0.3, 0.06, 0.3), WP.T(at.x, at.y + 0.08, at.z))
	var flame := MeshInstance3D.new()
	flame.name = "Flame"
	var fm := QuadMesh.new()
	fm.size = Vector2(0.4, 0.55)
	fm.material = wp.mats["flame_soft"]
	flame.mesh = fm
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.position = at + Vector3(0, 0.3, 0)
	parent.add_child(flame)


# ---------------------------------------------------------------- mobília e cenário

func _feature(b, parent: Node3D, f: String, rc: Vector3, half: Vector2, info: Dictionary, th: Dictionary) -> void:
	var h: float = info.get("h", 4.0)
	match f:
		"pillars4", "pillars6", "columns":
			var nx := 2 if f == "pillars4" else 3
			for i in nx:
				for s: float in [-1.0, 1.0]:
					var x := rc.x + (i - (nx - 1) * 0.5) * (half.x * 1.2 / nx) * 1.6
					var z := rc.z + s * half.y * 0.55
					if f == "columns":
						wp.cyl(b, th.wall, 0.55, 0.6, h, WP.T(x, rc.y + h * 0.5, z), 12)
						wp.box(b, th.trim, Vector3(1.4, 0.35, 1.4), WP.T(x, rc.y + h - 0.2, z))
						wp.box(b, th.wall, Vector3(1.4, 0.4, 1.4), WP.T(x, rc.y + 0.2, z))
					else:
						wp.box(b, th.wall, Vector3(1.0, h, 1.0), WP.T(x, rc.y + h * 0.5, z), true)
					b.cols.append([Vector3(1.1, h, 1.1), WP.T(x, rc.y + h * 0.5, z)])
		"niches":
			# nichos nas paredes com ossos e crânios
			for s: float in [-1.0, 1.0]:
				for i in int(half.y / 1.3):
					var z := rc.z - half.y + 1.0 + i * 2.4
					var x := rc.x + s * (half.x - 0.35)
					wp.box(b, "coal", Vector3(0.3, 0.7, 1.4), WP.T(x, rc.y + 1.2, z))
					for j in 3:
						var sk := SphereMesh.new()
						sk.radius = 0.1
						sk.height = 0.18
						sk.radial_segments = 8
						sk.rings = 4
						b.add(sk, WP.T(x - s * 0.1, rc.y + 1.0 + rng.randf_range(-0.1, 0.25), z + (j - 1) * 0.4), "bone")
		"bones":
			for i in 3:
				wp.skeleton(b, WP.T(rc.x + rng.randf_range(-half.x, half.x) * 0.7, rc.y, rc.z + rng.randf_range(-half.y, half.y) * 0.7, rng.randf() * TAU))
		"sarcophagi2", "sarcophagi4":
			var n := 2 if f == "sarcophagi2" else 4
			for i in n:
				var x := rc.x + (i % 2 - 0.5) * half.x * 1.0
				var z := rc.z + (float(i / 2) - (n / 2 - 1) * 0.5) * 3.2
				_sarcophagus(b, WP.T(x, rc.y, z, PI * 0.5 * float(i % 2)))
		"sarcophagus_king":
			_sarcophagus(b, WP.T(rc.x, rc.y, rc.z - 0.5), 1.3)
		"altar":
			wp.box(b, th.wall, Vector3(2.0, 1.0, 1.0), WP.T(rc.x, rc.y + 0.5, rc.z - half.y + 1.4), true)
			wp.box(b, th.trim, Vector3(2.2, 0.12, 1.1), WP.T(rc.x, rc.y + 1.06, rc.z - half.y + 1.4))
			for s: float in [-0.7, 0.0, 0.7]:
				wp.cyl(b, "cream", 0.04, 0.05, 0.25, WP.T(rc.x + s, rc.y + 1.25, rc.z - half.y + 1.2), 6)
		"banners":
			for s: float in [-1.0, 1.0]:
				wp.box(b, "tapestry_red" if s < 0 else "tapestry_blue", Vector3(1.4, 2.6, 0.04),
					WP.T(rc.x + s * half.x * 0.5, rc.y + h - 1.9, rc.z - half.y + 0.3))
		"statues_kings", "statues_aurenos":
			var n := int(half.x / 2.2)
			for i in n:
				for s: float in [-1.0, 1.0]:
					var x := rc.x - half.x + 2.2 + i * 4.4
					var z := rc.z + s * (half.y - 0.9)
					_statue(b, WP.T(x, rc.y, z, PI if s > 0 else 0.0), th, f == "statues_kings")
		"throne":
			var z := rc.z - half.y + 1.5
			wp.box(b, th.wall, Vector3(3.0, 0.5, 2.0), WP.T(rc.x, rc.y + 0.25, z), true)
			wp.box(b, th.trim, Vector3(1.2, 0.5, 0.8), WP.T(rc.x, rc.y + 0.75, z))
			wp.box(b, th.trim, Vector3(1.2, 1.8, 0.2), WP.T(rc.x, rc.y + 1.4, z - 0.4))
		"racks":
			for i in 2:
				var x := rc.x + (i - 0.5) * 2.4
				wp.box(b, "wood_dark", Vector3(1.6, 0.1, 0.4), WP.T(x, rc.y + 1.2, rc.z - half.y + 0.4))
				for j in 4:
					wp.box(b, "metal", Vector3(0.05, 1.3, 0.05), WP.T(x - 0.6 + j * 0.4, rc.y + 0.75, rc.z - half.y + 0.5, 0.1))
		"rubble":
			for i in 8:
				wp.box(b, th.wall, Vector3.ONE * rng.randf_range(0.3, 0.9),
					Transform3D(Basis.from_euler(Vector3(rng.randf(), rng.randf() * TAU, rng.randf())),
					Vector3(rc.x + rng.randf_range(-half.x, half.x) * 0.85, rc.y + 0.2, rc.z + rng.randf_range(-half.y, half.y) * 0.85)))
		"idols":
			for i in 3:
				var x := rc.x + (i - 1) * 2.0
				wp.box(b, th.wall, Vector3(0.6, 1.0, 0.6), WP.T(x, rc.y + 0.5, rc.z - half.y + 0.8))
				wp.cyl(b, "gold", 0.15, 0.2, 0.6, WP.T(x, rc.y + 1.3, rc.z - half.y + 0.8), 8)
		"serpent":
			# serpente de pedra enrolada no centro do santuário
			for i in 14:
				var a := i * 0.6
				var rr := 3.2 - i * 0.12
				var sm := SphereMesh.new()
				sm.radius = 0.55 - i * 0.02
				sm.height = sm.radius * 2.0
				sm.radial_segments = 10
				sm.rings = 6
				b.add(sm, WP.T(rc.x + cos(a) * rr, rc.y + 0.4 + i * 0.12, rc.z + sin(a) * rr), th.wall)
		"shelves":
			for s: float in [-1.0, 1.0]:
				var n := int(half.y / 1.4)
				for i in n:
					var z := rc.z - half.y + 1.2 + i * 2.6
					var x := rc.x + s * (half.x - 0.45)
					_shelf(b, WP.T(x, rc.y, z, PI * 0.5 * s), minf(h - 0.5, 3.2))
		"tables":
			for i in 2:
				var x := rc.x + (i - 0.5) * half.x
				wp.box(b, "wood_dark", Vector3(2.0, 0.1, 0.9), WP.T(x, rc.y + 0.8, rc.z))
				for c in 4:
					wp.box(b, "wood_dark", Vector3(0.1, 0.8, 0.1), WP.T(x + (c % 2 - 0.5) * 1.8, rc.y + 0.4, rc.z + (c / 2 - 0.5) * 0.7))
				wp.box(b, "paper", Vector3(0.4, 0.02, 0.3), WP.T(x + 0.3, rc.y + 0.86, rc.z, 0.3))
		"houses":
			# fachadas escavadas nas paredes: portas escuras, janelas, degraus
			for s: float in [-1.0, 1.0]:
				for i in int(half.x / 2.5):
					var x := rc.x - half.x + 2.5 + i * 5.0
					var z := rc.z + s * (half.y - 0.6)
					wp.box(b, th.floor, Vector3(4.2, 4.5, 0.6), WP.T(x, rc.y + 2.25, z))
					wp.box(b, "coal", Vector3(1.2, 2.2, 0.62), WP.T(x, rc.y + 1.1, z - s * 0.02))
					wp.box(b, "coal", Vector3(0.7, 0.6, 0.62), WP.T(x + 1.3, rc.y + 2.8, z - s * 0.02))
					wp.box(b, th.floor, Vector3(2.0, 0.3, 0.8), WP.T(x, rc.y + 0.15, z - s * 0.6))
		"well":
			wp.cyl(b, th.floor, 1.1, 1.2, 0.9, WP.T(rc.x, rc.y + 0.45, rc.z), 16)
			wp.cyl(b, "coal", 0.9, 0.9, 0.92, WP.T(rc.x, rc.y + 0.47, rc.z), 16)
			b.cols.append([Vector3(2.3, 0.9, 2.3), WP.T(rc.x, rc.y + 0.45, rc.z)])


func _sarcophagus(b, xf: Transform3D, s := 1.0) -> void:
	wp.box(b, "stone", Vector3(1.0, 0.8, 2.3) * s, xf * WP.T(0, 0.4 * s, 0), true)
	wp.box(b, "stone", Vector3(1.1, 0.15, 2.4) * s, xf * Transform3D(Basis(Vector3.UP, 0.08), Vector3(0.06, 0.86 * s, 0.05)))
	wp.box(b, "stone", Vector3(0.5, 0.12, 0.6) * s, xf * WP.T(0, 0.99 * s, -0.7 * s))


func _statue(b, xf: Transform3D, th: Dictionary, king: bool) -> void:
	wp.box(b, th.wall, Vector3(1.0, 0.8, 1.0), xf * WP.T(0, 0.4, 0), true)
	wp.cyl(b, th.wall, 0.32, 0.42, 1.6, xf * WP.T(0, 1.6, 0), 10)
	wp.box(b, th.wall, Vector3(0.9, 0.45, 0.4), xf * WP.T(0, 2.25, 0))
	var head := SphereMesh.new()
	head.radius = 0.22
	head.height = 0.46
	head.radial_segments = 10
	head.rings = 6
	b.add(head, xf * WP.T(0, 2.68, 0), th.wall)
	if king:
		wp.cyl(b, "gold", 0.2, 0.18, 0.12, xf * WP.T(0, 2.9, 0), 8)
		wp.box(b, th.wall, Vector3(0.1, 1.8, 0.1), xf * WP.T(0.35, 1.7, -0.3))   # espada em pé
	else:
		wp.box(b, th.wall, Vector3(0.12, 1.2, 0.12), xf * Transform3D(Basis(Vector3.BACK, 0.4), Vector3(0.45, 1.8, -0.2)))


func _shelf(b, xf: Transform3D, h: float) -> void:
	wp.box(b, "wood_dark", Vector3(2.2, h, 0.45), xf * WP.T(0, h * 0.5, 0), true)
	var cols := ["tapestry_red", "tapestry_blue", "linen", "wood", "rug_green", "clay"]
	for row in int(h / 0.6):
		var x := -0.95
		while x < 0.95:
			var w := rng.randf_range(0.05, 0.11)
			var bh := rng.randf_range(0.3, 0.45)
			wp.box(b, cols[rng.randi() % cols.size()], Vector3(w, bh, 0.3), xf * WP.T(x + w * 0.5, 0.15 + row * 0.6 + bh * 0.5, 0.08))
			x += w + 0.01


# ---------------------------------------------------------------- objetos com função

func _door(parent: Node3D, th: Dictionary, cells: Dictionary, rooms: Dictionary, bounds: Dictionary, e: Array, lock: String, nm: String) -> Node:
	var a: Vector2i = e[0]
	var c: Vector2i = e[1]
	var la: String = cells[a]
	var y := _floor_y(rooms.get(la, {}), bounds[la], a, 1.0 if (c - a).y > 0 or (c - a).x > 0 else 0.0)
	var mid := Vector3((a.x + c.x + 1) * 0.5 * CELL, y, (a.y + c.y + 1) * 0.5 * CELL)
	var dir := Vector3(c.x - a.x, 0, c.y - a.y)
	var along := Vector3(absf(dir.z), 0, absf(dir.x))
	var d := StaticBody3D.new()
	d.name = "Door_" + nm
	d.set_script(load("res://scripts/dungeon/dungeon_door.gd"))
	d.set("lock", "lever" if lock == "secret" else lock)
	d.position = mid
	parent.add_child(d)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = along * 2.3 + dir.abs() * 0.35 + Vector3.UP * 3.2
	mi.mesh = bm
	mi.position.y = 1.6
	var key_mat: String = th.wall if lock == "secret" else ("metal" if lock == "boss" else th.wall)
	mi.material_override = wp.mats[key_mat]
	d.add_child(mi)
	if lock not in ["secret", "boss"]:
		# entalhes: moldura e argola/símbolo
		var deco := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = along * 0.6 + dir.abs() * 0.42 + Vector3.UP * 0.6
		deco.mesh = dm
		deco.position.y = 1.7
		deco.material_override = wp.mats[th.trim]
		d.add_child(deco)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = bm.size
	cs.shape = bs
	cs.position.y = 1.6
	d.add_child(cs)
	match lock:
		"key":
			d.set("hint", "Trancada. A fechadura é antiga — a chave deve estar em alguma sala por aqui.")
		"puzzle":
			d.set("hint", "Uma porta sem fechadura, coberta de símbolos. Os pilares da sala devem abri-la.")
		"lever":
			d.set("hint", "Não abre por fora. Deve haver uma alavanca.")
		"secret":
			d.set("hint", "")
		"boss":
			# começa aberta (afundada): fecha quando o chefe acorda
			d.set_meta("y0", d.position.y)
			d.position.y -= 3.6
			d.set("opened", true)
			cs.disabled = true
	return d


func _lever(b, parent: Node3D, at: Vector3, yaw: float, target: Node, hidden: bool) -> void:
	var l := StaticBody3D.new()
	l.name = "Lever"
	l.set_script(load("res://scripts/dungeon/dungeon_lever.gd"))
	l.position = at
	l.rotation.y = yaw
	parent.add_child(l)
	var tg: Array[NodePath] = [l.get_path_to(target)]
	l.set("targets", tg)
	l.set("hidden", hidden)
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.35, 0.5, 0.15)
	base.mesh = bm
	base.material_override = wp.mats["metal"]
	l.add_child(base)
	var handle := Node3D.new()
	handle.name = "Handle"
	handle.rotation_degrees.x = -50.0
	l.add_child(handle)
	var hm := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.03
	cm.bottom_radius = 0.03
	cm.height = 0.6
	cm.radial_segments = 6
	hm.mesh = cm
	hm.position = Vector3(0, 0.3, 0.1)
	hm.material_override = wp.mats["wood_dark"]
	handle.add_child(hm)
	if hidden:
		# pedra solta cobrindo
		var cover := MeshInstance3D.new()
		cover.name = "Cover"
		var cbm := BoxMesh.new()
		cbm.size = Vector3(0.7, 0.8, 0.25)
		cover.mesh = cbm
		cover.position = Vector3(0, 0.1, 0.12)
		cover.material_override = wp.mats["stone"]
		l.add_child(cover)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.9, 1.2, 0.8)
	cs.shape = bs
	l.add_child(cs)


func _puzzle(b, parent: Node3D, want: Array, rc: Vector3, half: Vector2, door: Node) -> void:
	var holder := Node3D.new()
	holder.name = "Puzzle"
	holder.position = rc
	parent.add_child(holder)
	var n := want.size()
	var sym_mats := [_sym_mat(Color(1.0, 0.75, 0.25)), _sym_mat(Color(0.7, 0.8, 1.0)), _sym_mat(Color(0.35, 0.75, 0.35)), _sym_mat(Color(0.85, 0.35, 0.3))]
	for i in n:
		var p := StaticBody3D.new()
		p.name = "Pillar%d" % i
		p.set_script(load("res://scripts/dungeon/symbol_pillar.gd"))
		p.position = Vector3((i - (n - 1) * 0.5) * minf(3.0, half.x * 1.6 / n), 0, 0.5)
		var start := (int(want[i]) + 1 + i) % 4
		p.set("face", start)
		p.set("want", int(want[i]))
		holder.add_child(p)
		if door:
			p.set("door", p.get_path_to(door))
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.0, 2.4, 1.0)
		body.mesh = bm
		body.position.y = 1.2
		body.material_override = wp.mats["stone"]
		p.add_child(body)
		# os quatro símbolos (cores e formas diferentes) nas quatro faces; a face "atual" olha para -Z
		for f in 4:
			var s := MeshInstance3D.new()
			var shape: Mesh
			match f:
				0:
					var sm := SphereMesh.new()
					sm.radius = 0.25
					sm.height = 0.1
					shape = sm
				1:
					var tm := TorusMesh.new()
					tm.inner_radius = 0.14
					tm.outer_radius = 0.24
					shape = tm
				2:
					var cm := CapsuleMesh.new()
					cm.radius = 0.08
					cm.height = 0.6
					shape = cm
				_:
					var pm := PrismMesh.new()
					pm.size = Vector3(0.45, 0.35, 0.08)
					shape = pm
			s.mesh = shape
			s.material_override = sym_mats[f]
			var face_dir := Vector3(0, 0, -0.52).rotated(Vector3.UP, -f * PI * 0.5)
			s.position = Vector3(0, 1.5, 0) + face_dir
			s.rotation.y = -f * PI * 0.5
			if f == 1:
				s.rotation.x = PI * 0.5
			if f == 2:
				s.rotation.z = PI * 0.5
			p.add_child(s)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.0, 2.4, 1.0)
		cs.shape = bs
		cs.position.y = 1.2
		p.add_child(cs)


func _sym_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c * 0.35
	m.roughness = 0.5
	return m


func _trap(parent: Node3D, kind: String, rc: Vector3) -> void:
	var t := Area3D.new()
	t.name = "Trap"
	t.set_script(load("res://scripts/dungeon/pressure_trap.gd"))
	t.set("kind", kind)
	t.position = rc
	parent.add_child(t)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.0, 0.6, 1.4)
	cs.shape = bs
	cs.position.y = 0.3
	t.add_child(cs)
	var plate := MeshInstance3D.new()
	plate.name = "Plate"
	var pm := BoxMesh.new()
	pm.size = Vector3(1.6, 0.04, 1.0)
	plate.mesh = pm
	plate.position.y = 0.02
	plate.material_override = wp.mats["stone"]
	t.add_child(plate)
	if kind == "spikes":
		var sp := Node3D.new()
		sp.name = "Spikes"
		sp.position.y = -0.6
		t.add_child(sp)
		for i in 12:
			var s := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 0.05
			cm.height = 0.6
			cm.radial_segments = 4
			s.mesh = cm
			s.position = Vector3((i % 4 - 1.5) * 0.4, 0.3, (i / 4 - 1) * 0.35)
			s.material_override = wp.mats["metal"]
			sp.add_child(s)


func _chest(b, parent: Node3D, c: Dictionary, rc: Vector3, half: Vector2, k: int, l: String) -> void:
	var chest := StaticBody3D.new()
	chest.name = "Chest_" + l
	chest.set_script(load("res://scripts/world/loot_chest.gd"))
	chest.set("tier", int(c.get("tier", 1)))
	chest.set("loot_seed", 7000 + k * 37 + l.unicode_at(0))
	chest.set("chest_name", String(c.get("name", "Baú antigo")))
	var g := {}
	for id in c.get("items", {}):
		g[String(id)] = int(c.items[id])
	chest.set("guaranteed", g)
	if c.get("boss_lock", false):
		chest.set("key_item", "boss")
	chest.position = rc + Vector3(0, 0, -half.y + 1.1)
	parent.add_child(chest)
	var wood: Material = wp.mats["wood_dark"]
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.1, 0.6, 0.65)
	mi.mesh = bm
	mi.position.y = 0.3
	mi.material_override = wood
	chest.add_child(mi)
	var lid := MeshInstance3D.new()
	lid.name = "Lid"
	var lm := BoxMesh.new()
	lm.size = Vector3(1.14, 0.14, 0.69)
	lid.mesh = lm
	lid.position = Vector3(0, 0.67, 0)
	lid.material_override = wood
	chest.add_child(lid)
	for s: float in [-0.4, 0.4]:
		var band := MeshInstance3D.new()
		var bbm := BoxMesh.new()
		bbm.size = Vector3(0.08, 0.66, 0.7)
		band.mesh = bbm
		band.position = Vector3(s, 0.33, 0)
		band.material_override = wp.mats["gold" if c.get("tier", 1) >= 2 else "metal"]
		chest.add_child(band)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.1, 0.75, 0.65)
	cs.shape = bs
	cs.position.y = 0.37
	chest.add_child(cs)


func _lore(b, parent: Node3D, lo: Array, rc: Vector3, half: Vector2) -> void:
	var n := StaticBody3D.new()
	n.name = "Lore_" + String(lo[0]).left(12).replace(" ", "")
	n.set_script(load("res://scripts/world/lore_note.gd"))
	n.set("title", lo[0])
	n.set("text", lo[1])
	var where: String = lo[2]
	var pos := rc
	var yaw := 0.0
	match where:
		"wall_n":
			pos = rc + Vector3(1.6, 1.5, -half.y + 0.32)
			n.set("prompt", "Ler a inscrição")
			n.set("gesture", "examine_object")
		"wall_s":
			pos = rc + Vector3(-1.6, 1.5, half.y - 0.32)
			yaw = PI
			n.set("prompt", "Ler a inscrição")
			n.set("gesture", "examine_object")
		"table":
			pos = rc + Vector3(-half.x * 0.5 + 0.3, 0.88, 0)
			n.set("prompt", "Ler o livro")
			n.set("gesture", "examine_object")
		_:
			pos = rc + Vector3(1.0, 0.05, 1.0)
			n.set("prompt", "Ler")
			n.set("gesture", "kneel_inspect")
	n.position = pos
	n.rotation.y = yaw
	parent.add_child(n)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	if where.begins_with("wall"):
		bm.size = Vector3(1.6, 1.0, 0.06)
		mi.material_override = wp.mats["metal"]
	else:
		bm.size = Vector3(0.36, 0.06, 0.28)
		mi.material_override = wp.mats["paper"]
	mi.mesh = bm
	n.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = bm.size + Vector3(0.4, 0.4, 0.4)
	cs.shape = bs
	n.add_child(cs)


## Escada de saída (subindo para a superfície) atrás da sala de entrada.
func _exit_stairs(b, th: Dictionary, parent: Node3D, rc: Vector3, d: Dictionary) -> void:
	for s in 6:
		wp.box(b, th.floor, Vector3(2.4, 0.25 + s * 0.25, 0.45), WP.T(rc.x, rc.y + (0.25 + s * 0.25) * 0.5, rc.z - 1.2 - s * 0.45), true)
	var exit := StaticBody3D.new()
	exit.name = "Exit"
	exit.set_script(load("res://scripts/world/cave_door.gd"))
	exit.set("inside", true)
	exit.set("cave_name", d.name)
	exit.set("prompt_out", d.prompt_out)
	exit.position = rc + Vector3(0, 1.6, -1.6)
	parent.add_child(exit)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.4, 2.0, 1.0)
	cs.shape = bs
	exit.add_child(cs)


## A entrada na superfície: alçapão/escadaria de pedra que desce no escuro, com moldura e tochas.
func _surface_entrance(root: Node3D, d: Dictionary, droot: Node3D, entry_pos: Vector3, entry_yaw: float, k: int) -> void:
	var pos: Vector3
	var site_node: Node = null
	if d.has("site"):
		var i := _place_index(String(d.site))
		var pl: Array = wp.wg.places[i]
		var off: Vector2 = d.off
		pos = Vector3(float(pl[2]) + off.x, 0, float(pl[3]) + off.y)
		pos.y = wp.wg.height(pos.x, pos.z)
	else:
		pos = _flat_near(d.near)
	var ent := Node3D.new()
	ent.name = "DungeonEntrance%d" % k
	ent.position = pos
	ent.rotation.y = rng.randf() * TAU
	root.add_child(ent)
	var b = WP.Batch.new()
	var stone: String = d.theme.wall if d.theme.wall != "cave" else "stone"
	# moldura de pedra e degraus descendo para o escuro
	for sx: float in [-1.0, 1.0]:
		wp.box(b, stone, Vector3(0.6, 2.4, 3.4), WP.T(sx * 1.6, 0.9, 0), true)
	wp.box(b, stone, Vector3(3.8, 0.6, 0.8), WP.T(0, 2.2, -1.4), true)
	wp.box(b, stone, Vector3(3.8, 0.4, 3.6), WP.T(0, -0.15, 0))
	b.add(QuadMesh.new(), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3(2.6, 3.0, 1.0)), Vector3(0, 0.05, 0.2)), "mouth")
	for s in 3:
		wp.box(b, stone, Vector3(2.6, 0.2, 0.5), WP.T(0, -0.1 - s * 0.2, 1.5 - s * 0.5))
	for sx: float in [-1.0, 1.0]:
		wp.box(b, "wood_dark", Vector3(0.1, 1.4, 0.1), WP.T(sx * 2.2, 0.7, 1.6))
		wp.box(b, "flame_soft" if wp.mats.has("flame_soft") else "flame", Vector3(0.25, 0.3, 0.25), WP.T(sx * 2.2, 1.55, 1.6))
	wp.flush(b, ent, "Entrance", 500.0)
	var door := StaticBody3D.new()
	door.name = "DungeonDoor"
	door.set_script(load("res://scripts/world/cave_door.gd"))
	door.set("cave_name", d.name)
	door.set("prompt_in", d.prompt_in)
	door.set("hidden_on_map", d.hidden)
	door.set("target", droot.position + entry_pos)
	door.set("target_yaw", entry_yaw)
	door.set_meta("dungeon", d.name)
	door.add_to_group("dungeon_entrances", true)
	door.position = Vector3(0, 0.8, 0.6)
	ent.add_child(door)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.6, 1.6, 2.0)
	cs.shape = bs
	door.add_child(cs)
	if d.hidden:
		site_node = wp.discovery(ent, d.name, "ruin", 26.0)
		door.set_meta("site_path", String(door.get_path_to(site_node)))
	# saída lá de dentro: volta para a frente da escada
	var exit := droot.find_child("Exit", false, false)
	if exit:
		var out := ent.transform * Vector3(0, 0.4, 3.2)
		exit.set("target", out)
		exit.set("target_yaw", ent.rotation.y)
	wp._map_disc(Vector2(pos.x, pos.z), 3.0, Color(0.2, 0.18, 0.16))
