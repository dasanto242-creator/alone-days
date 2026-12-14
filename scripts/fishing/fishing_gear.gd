class_name FishingGear
extends RefCounted
## Equipamento de pesca: cada peça tem atributos que mudam a pescaria de verdade.
## Os itens do inventário (data/items/*.tres) são gerados daqui (tools/build_scenes.gd), então
## nome, preço, peso e atributos ficam num lugar só.
##
## Montagem (o que vai na linha) = vara + molinete/carretilha + linha + anzol + isca, e opcionais:
## boia (pesca de boia, define a profundidade), chumbada (fundo) e empate de aço (dentes).
##   rod:   cast (alcance ×), accuracy (0..1, espalha menos), power (kg que a vara aguenta antes de
##          estourar), sens (sente a beliscada: janela de fisgada maior), reel ("spin", "caster" ou "")
##   reel:  drag (fricção máx. kg), speed (m/s recolhendo), cap (m de linha), type
##   line:  strength (kg), vis (o peixe desconfiado vê: 0 invisível .. 1 grossa), stretch (amortece trancos)
##   hook:  size 1..4 (peixe pequeno não engole anzol grande; anzol pequeno abre com peixe grande),
##          strength (kg), circle (fisga sozinho no peixe que leva a isca)
##   float: depth (m padrão), sens
##   bait:  natural (gasta uma a cada arremesso/beliscada); lure: artificial (fica, perde se arrebentar)
##          depth: "top", "mid", "bottom" (onde a isca trabalha), action (precisa recolher trabalhando)

const GEAR := {
	# ---------------- varas
	&"rod_bamboo": {"kind": "rod", "name": "Caniço de bambu 3,6 m", "price": 25, "weight": 0.6,
		"desc": "Vara de bambu sem molinete, linha amarrada na ponta. Só pesca perto (até uns 6 m), com boia. Simples e sensível.",
		"cast": 0.35, "accuracy": 0.9, "power": 2.5, "sens": 0.85, "reel": "", "len": 3.6, "color": Color(0.75, 0.62, 0.35)},
	&"rod_tele": {"kind": "rod", "name": "Vara telescópica 2,1 m (molinete)", "price": 90, "weight": 0.35,
		"desc": "Vara de fibra que encolhe para caber na caçamba. Ação média, boa para começar.",
		"cast": 1.0, "accuracy": 0.6, "power": 4.0, "sens": 0.6, "reel": "spin", "len": 2.1, "color": Color(0.15, 0.15, 0.16)},
	&"rod_carbon": {"kind": "rod", "name": "Vara de carbono 2,4 m (molinete)", "price": 540, "weight": 0.2,
		"desc": "Leve e rápida: arremessa longe e sente o mais leve toque. Para tucunaré, dourado e robalo.",
		"cast": 1.3, "accuracy": 0.8, "power": 6.5, "sens": 0.95, "reel": "spin", "len": 2.4, "color": Color(0.1, 0.12, 0.18)},
	&"rod_fiber_bc": {"kind": "rod", "name": "Vara de fibra 1,8 m (carretilha)", "price": 260, "weight": 0.3,
		"desc": "Vara curta e firme para carretilha: arremesso preciso perto das galhadas.",
		"cast": 1.05, "accuracy": 0.9, "power": 8.0, "sens": 0.7, "reel": "caster", "len": 1.8, "color": Color(0.35, 0.08, 0.06)},
	&"rod_heavy": {"kind": "rod", "name": "Vara pesada 2,1 m (peixe grande)", "price": 720, "weight": 0.55,
		"desc": "Vara de ação pesada para pintado e jaú nos poços fundos. Arremessa menos, aguenta muito.",
		"cast": 0.95, "accuracy": 0.6, "power": 20.0, "sens": 0.5, "reel": "", "len": 2.1, "color": Color(0.1, 0.1, 0.1)},
	&"rod_surf": {"kind": "rod", "name": "Vara de praia 3,9 m", "price": 480, "weight": 0.6,
		"desc": "Vara longa de arremesso: passa a arrebentação. Para pesca de praia e de foz.",
		"cast": 1.8, "accuracy": 0.5, "power": 9.0, "sens": 0.55, "reel": "spin", "len": 3.9, "color": Color(0.85, 0.85, 0.82)},
	# ---------------- molinetes e carretilhas
	&"reel_1000": {"kind": "reel", "name": "Molinete 1000", "price": 80, "weight": 0.25,
		"desc": "Molinete pequeno. Fricção até 3 kg.", "drag": 3.0, "speed": 1.6, "cap": 150.0, "type": "spin"},
	&"reel_3000": {"kind": "reel", "name": "Molinete 3000", "price": 210, "weight": 0.3,
		"desc": "Molinete médio, o mais versátil. Fricção até 6 kg.", "drag": 6.0, "speed": 1.9, "cap": 200.0, "type": "spin"},
	&"reel_6000": {"kind": "reel", "name": "Molinete 6000", "price": 430, "weight": 0.5,
		"desc": "Molinete grande para praia e peixe de rio grande. Fricção até 11 kg.", "drag": 11.0, "speed": 1.7, "cap": 280.0, "type": "spin"},
	&"reel_bc": {"kind": "reel", "name": "Carretilha perfil baixo", "price": 390, "weight": 0.22,
		"desc": "Carretilha de arremesso preciso e recolhimento rápido. Fricção até 7 kg.", "drag": 7.0, "speed": 2.3, "cap": 140.0, "type": "caster"},
	&"reel_bc_heavy": {"kind": "reel", "name": "Carretilha pesada 400", "price": 820, "weight": 0.45,
		"desc": "Carretilha robusta para os gigantes do rio. Fricção até 16 kg.", "drag": 16.0, "speed": 1.9, "cap": 230.0, "type": "caster"},
	# ---------------- linhas
	&"line_mono25": {"kind": "line", "name": "Linha mono 0,25 mm (10 lb)", "price": 18, "weight": 0.05,
		"desc": "Fina e quase invisível. Aguenta uns 4,5 kg de tranco.", "strength": 4.5, "vis": 0.35, "stretch": 1.0},
	&"line_mono35": {"kind": "line", "name": "Linha mono 0,35 mm (20 lb)", "price": 24, "weight": 0.05,
		"desc": "Linha de uso geral. Aguenta uns 9 kg.", "strength": 9.0, "vis": 0.6, "stretch": 0.9},
	&"line_multi30": {"kind": "line", "name": "Multifilamento 30 lb", "price": 85, "weight": 0.05,
		"desc": "Não estica: sente tudo e fisga melhor. Aguenta uns 13 kg.", "strength": 13.5, "vis": 0.75, "stretch": 0.25},
	&"line_multi65": {"kind": "line", "name": "Multifilamento 65 lb", "price": 140, "weight": 0.05,
		"desc": "Linha grossa para peixe grande e lugar com pedra e galho. Aguenta uns 29 kg.", "strength": 29.0, "vis": 1.0, "stretch": 0.25},
	# ---------------- anzóis e terminais
	&"hook_s": {"kind": "hook", "name": "Anzóis pequenos nº 10", "price": 6, "weight": 0.01, "stack": 20,
		"desc": "Para lambari, piau, tilápia e mandi. Abre com peixe grande.", "size": 1, "strength": 3.0},
	&"hook_m": {"kind": "hook", "name": "Anzóis médios 1/0", "price": 8, "weight": 0.01, "stack": 20,
		"desc": "O anzol de tudo: de tilápia a tucunaré.", "size": 2, "strength": 9.0},
	&"hook_l": {"kind": "hook", "name": "Anzóis grandes 5/0", "price": 12, "weight": 0.02, "stack": 20,
		"desc": "Para isca viva e peixe grande. Peixe pequeno não consegue engolir.", "size": 3, "strength": 18.0},
	&"hook_circle": {"kind": "hook", "name": "Anzóis circulares 8/0", "price": 18, "weight": 0.03, "stack": 12,
		"desc": "Fisga sozinho quando o peixe leva a isca e vira. Para bagres grandes; machuca menos o peixe.", "size": 4, "strength": 40.0, "circle": true},
	&"leader_steel": {"kind": "leader", "name": "Empates de aço", "price": 10, "weight": 0.02, "stack": 10,
		"desc": "Cabo de aço entre a linha e o anzol: os dentes da traíra e do dourado não cortam. A linha fica mais visível."},
	&"float_cork": {"kind": "float", "name": "Boia de isopor", "price": 4, "weight": 0.01, "stack": 6,
		"desc": "Segura a isca na profundidade escolhida e mostra a beliscada.", "depth": 1.2, "sens": 0.7},
	&"float_quill": {"kind": "float", "name": "Boia de pena (sensível)", "price": 9, "weight": 0.01, "stack": 6,
		"desc": "Fininha: mostra até a beliscada do lambari. Janela de fisgada maior em peixe pequeno.", "depth": 0.8, "sens": 1.0},
	&"sinker": {"kind": "sinker", "name": "Chumbadas oliva", "price": 5, "weight": 0.05, "stack": 10,
		"desc": "Leva a isca para o fundo (pescaria de fundo, sem boia): para bagres, pintado, corvina, piau."},
	# ---------------- iscas naturais (gastam)
	&"worm": {"kind": "bait", "name": "Minhocas", "price": 1, "weight": 0.01, "stack": 40,
		"desc": "A isca de tudo em água doce.", "depth": ""},
	&"bigworm": {"kind": "bait", "name": "Minhocuçu", "price": 3, "weight": 0.03, "stack": 20,
		"desc": "Minhoca gigante do cerrado: bagres e pintado adoram.", "depth": ""},
	&"dough": {"kind": "bait", "name": "Massa de pesca", "price": 1, "weight": 0.01, "stack": 40,
		"desc": "Massa de farinha e essência. Lambari, tilápia, piau, curimbatá, tainha.", "depth": ""},
	&"corn": {"kind": "bait", "name": "Milho verde", "price": 1, "weight": 0.01, "stack": 40,
		"desc": "Para piau, pacu e tilápia.", "depth": ""},
	&"bread": {"kind": "bait", "name": "Miolo de pão", "price": 1, "weight": 0.01, "stack": 30,
		"desc": "Bolinha de pão: tilápia e tainha.", "depth": ""},
	&"fruit": {"kind": "bait", "name": "Frutinhas (pacu)", "price": 2, "weight": 0.02, "stack": 30,
		"desc": "Coquinhos e frutinhas que caem na água: pacu e piraputanga.", "depth": ""},
	&"shrimp": {"kind": "bait", "name": "Camarão vivo", "price": 3, "weight": 0.02, "stack": 30,
		"desc": "A melhor isca do mar e da foz: robalo, pescada, corvina, betara.", "depth": ""},
	&"livebait": {"kind": "bait", "name": "Lambari vivo (isca)", "price": 4, "weight": 0.05, "stack": 20,
		"desc": "Isca viva para predadores (dourado, traíra, tucunaré, pintado). Lambari pescado também vira isca.", "depth": ""},
	&"cutbait": {"kind": "bait", "name": "Isca de peixe (filé)", "price": 2, "weight": 0.03, "stack": 30,
		"desc": "Pedaço de peixe: bagres, traíra, pintado. Dá para cortar de um peixe do cooler.", "depth": ""},
	# ---------------- iscas artificiais (ficam)
	&"lure_top": {"kind": "lure", "name": "Isca de superfície (zara)", "price": 65, "weight": 0.03,
		"desc": "Trabalha na tona d'água, zigue-zague: tucunaré, traíra, dourado e robalo atacam com explosão.", "depth": "top", "color": Color(0.95, 0.85, 0.2)},
	&"lure_crank": {"kind": "lure", "name": "Isca de meia-água", "price": 55, "weight": 0.03,
		"desc": "Mergulha ao recolher e rebola: tucunaré, dourado, robalo.", "depth": "mid", "color": Color(0.2, 0.55, 0.3)},
	&"lure_jig": {"kind": "lure", "name": "Jig de fundo", "price": 35, "weight": 0.04,
		"desc": "Cabeça de chumbo e corpo de silicone: pula no fundo. Robalo, pescada, tucunaré.", "depth": "bottom", "color": Color(0.9, 0.9, 0.88)},
	&"lure_spinner": {"kind": "lure", "name": "Spinner (colherzinha)", "price": 28, "weight": 0.01,
		"desc": "Pazinha que gira e brilha: truta, piraputanga, tucunaré pequeno.", "depth": "mid", "color": Color(0.85, 0.75, 0.3)},
	# ---------------- acessórios
	&"net": {"kind": "acc", "name": "Puçá", "price": 70, "weight": 0.8,
		"desc": "Rede de cabo para tirar peixe grande da água. Sem ele, peixe acima de ~4 kg pode escapar na beira."},
	&"pliers": {"kind": "acc", "name": "Alicate de pesca", "price": 45, "weight": 0.15,
		"desc": "Tira o anzol rápido e sem machucar: o peixe solto sobrevive e você volta mais rápido a pescar."},
	&"scale": {"kind": "acc", "name": "Balança digital", "price": 40, "weight": 0.1,
		"desc": "Peso exato na hora (sem ela, o peso é estimado a olho)."},
	&"tackle_box": {"kind": "acc", "name": "Caixa de pesca", "price": 60, "weight": 1.2,
		"desc": "Organiza anzóis, iscas e linhas: +6 kg de capacidade para equipamento de pesca."},
}

## Montagem padrão do começo do jogo (está no rancho).
const STARTER := {&"rod": &"rod_tele", &"reel": &"reel_1000", &"line": &"line_mono25", &"hook": &"hook_m"}


static func get_gear(id: StringName) -> Dictionary:
	return GEAR.get(id, {})


static func kind_of(id: StringName) -> String:
	return String(GEAR.get(id, {}).get("kind", ""))


static func is_gear(id: StringName) -> bool:
	return GEAR.has(id)


static func ids_of_kind(kind: String) -> Array:
	var out := []
	for id in GEAR:
		if GEAR[id].kind == kind:
			out.append(id)
	return out


## Profundidade em que a isca trabalha: "top", "mid" ou "bottom".
static func bait_depth(bait: StringName, rig: String) -> String:
	var g: Dictionary = GEAR.get(bait, {})
	if g.get("kind", "") == "lure":
		return String(g.depth)
	return "bottom" if rig == "bottom" else "mid"
