class_name FishSpecies
extends RefCounted
## Espécies de peixe (brasileiras) e tudo que define o comportamento de cada uma: onde vive
## (tipo de água), em que profundidade come, a que horas e em que temperatura fica ativa, o que
## gosta de comer (iscas naturais e artificiais), tamanho e peso, como briga na linha, quanto vale.
##
## Tipos de água (o mapa de água assado guarda o tipo de cada ponto, ver Waters):
##   river (rio grande), pool (poço/corredeira abaixo de cachoeira), creek (riacho), creek_cold
##   (riacho de serra, água fria), lake (lago/represa), lagoon (lagoa das dunas), swamp (brejo),
##   estuary (foz do rio no mar), sea (praia/mar).
## Profundidade: [superfície, meia-água, fundo] — peso de cada faixa.
## Horários: [madrugada/amanhecer 4-8h, dia 8-16h, entardecer 16-19h, noite 19-4h].
## Peso pelo comprimento: W(g) = a · L(cm)^b (relação usada em biologia pesqueira).
## Luta: power (força por kg), burst (arrancada m/s), runs (arrancadas por minuto), jump (chance de
## saltar numa arrancada), dive (procura fundo/galhada: enrosca a linha), shake (balança a cabeça:
## solta o anzol com linha frouxa), stamina (s de briga por kg, aprox.), teeth (corta linha sem
## empate de aço).
## bite: como pega a isca — nibble (beliscos rápidos), strike (ataque violento), slow (puxa devagar,
## leva a isca), lift (levanta a boia e deita).

const DATA := {
	&"lambari": {"name": "Lambari", "sci": "Astyanax lacustris",
		"desc": "Peixinho prateado de rabo amarelo, vive em cardume em quase toda água doce. Belisca muito e é difícil de fisgar; ótimo como isca viva para peixes grandes.",
		"water": {"river": 0.9, "creek": 1.0, "lake": 0.8, "lagoon": 0.6, "swamp": 0.5, "pool": 0.5, "creek_cold": 0.3},
		"depth": [0.6, 1.0, 0.3], "hours": [0.8, 1.0, 0.9, 0.15], "temp": [16.0, 26.0, 33.0], "rain": 1.1,
		"baits": {&"dough": 1.0, &"worm": 0.9, &"corn": 0.5, &"lure_spinner": 0.25},
		"len": [8.0, 17.0], "a": 0.012, "b": 3.05, "bite": "nibble", "hook_max": 2,
		"fight": {"power": 1.0, "burst": 1.2, "runs": 6.0, "jump": 0.0, "dive": 0.0, "shake": 0.2, "stamina": 12.0},
		"teeth": 0.0, "price": 18.0, "school": 8, "shy": 0.5, "min_len": 0.0, "rarity": 1.0,
		"look": {"shape": "slim", "base": Color(0.78, 0.8, 0.78), "back": Color(0.45, 0.5, 0.42), "belly": Color(0.95, 0.95, 0.9),
			"fin": Color(0.95, 0.75, 0.2), "pattern": "spot_tail"}},
	&"tilapia": {"name": "Tilápia", "sci": "Oreochromis niloticus",
		"desc": "Comum em lagos e represas, gosta de água quente e parada. Pega bem em massa e milho; boia que sobe e deita é tilápia.",
		"water": {"lake": 1.0, "swamp": 0.8, "lagoon": 0.7, "river": 0.35},
		"depth": [0.3, 1.0, 0.7], "hours": [0.6, 1.0, 0.8, 0.2], "temp": [20.0, 28.0, 35.0], "rain": 0.9,
		"baits": {&"dough": 1.0, &"corn": 0.85, &"worm": 0.6, &"bread": 0.5},
		"len": [15.0, 45.0], "a": 0.02, "b": 3.0, "bite": "lift", "hook_max": 2,
		"fight": {"power": 1.3, "burst": 1.6, "runs": 4.0, "jump": 0.02, "dive": 0.05, "shake": 0.25, "stamina": 9.0},
		"teeth": 0.0, "price": 14.0, "school": 4, "shy": 0.6, "min_len": 0.0, "rarity": 1.0,
		"look": {"shape": "deep", "base": Color(0.6, 0.62, 0.55), "back": Color(0.35, 0.38, 0.33), "belly": Color(0.85, 0.82, 0.75),
			"fin": Color(0.6, 0.4, 0.35), "pattern": "bars_faint"}},
	&"traira": {"name": "Traíra", "sci": "Hoplias malabaricus",
		"desc": "Predadora de tocaia no raso, entre as plantas. Ataca isca viva e artificial de superfície ao entardecer e à noite. Dentes afiados: use empate de aço.",
		"water": {"swamp": 1.0, "lake": 0.7, "lagoon": 0.6, "river": 0.3, "creek": 0.25},
		"depth": [0.9, 0.6, 0.4], "hours": [0.5, 0.35, 1.0, 0.9], "temp": [18.0, 27.0, 34.0], "rain": 1.0,
		"baits": {&"livebait": 1.0, &"lure_top": 0.9, &"cutbait": 0.7, &"worm": 0.35, &"lure_crank": 0.4},
		"len": [20.0, 62.0], "a": 0.011, "b": 3.05, "bite": "strike", "hook_max": 3,
		"fight": {"power": 1.6, "burst": 2.2, "runs": 5.0, "jump": 0.12, "dive": 0.35, "shake": 0.7, "stamina": 7.0},
		"teeth": 0.55, "price": 16.0, "school": 1, "shy": 0.25, "min_len": 0.0, "rarity": 1.0,
		"look": {"shape": "elongated", "base": Color(0.42, 0.4, 0.3), "back": Color(0.22, 0.22, 0.16), "belly": Color(0.7, 0.66, 0.55),
			"fin": Color(0.35, 0.32, 0.24), "pattern": "blotches"}},
	&"tucunare": {"name": "Tucunaré", "sci": "Cichla piquiti",
		"desc": "O rei das represas: ataca isca artificial com explosão, salta e briga até o fim. Ativo no calor do dia; não gosta de frente fria.",
		"water": {"lake": 1.0, "lagoon": 0.55, "river": 0.3},
		"depth": [1.0, 0.9, 0.3], "hours": [0.7, 1.0, 0.8, 0.05], "temp": [22.0, 29.0, 34.0], "rain": 0.7,
		"baits": {&"lure_top": 1.0, &"lure_crank": 0.95, &"lure_spinner": 0.6, &"livebait": 0.85, &"lure_jig": 0.5},
		"len": [25.0, 82.0], "a": 0.012, "b": 3.04, "bite": "strike", "hook_max": 3,
		"fight": {"power": 2.2, "burst": 3.4, "runs": 7.0, "jump": 0.35, "dive": 0.2, "shake": 0.5, "stamina": 8.0},
		"teeth": 0.0, "price": 30.0, "school": 2, "shy": 0.3, "min_len": 0.0, "rarity": 0.8,
		"look": {"shape": "perch", "base": Color(0.72, 0.68, 0.28), "back": Color(0.3, 0.42, 0.2), "belly": Color(0.95, 0.85, 0.55),
			"fin": Color(0.85, 0.35, 0.15), "pattern": "bars_ocellus"}},
	&"dourado": {"name": "Dourado", "sci": "Salminus brasiliensis",
		"desc": "O 'rei do rio': dourado brilhante que caça na correnteza e abaixo das cachoeiras. Saltos acrobáticos, arrancadas fortes e boca dura. Dentes: empate de aço. Medida mínima 55 cm.",
		"water": {"pool": 1.0, "river": 0.7, "creek": 0.15},
		"depth": [0.6, 1.0, 0.4], "hours": [1.0, 0.55, 1.0, 0.25], "temp": [18.0, 25.0, 31.0], "rain": 1.3,
		"baits": {&"livebait": 1.0, &"lure_crank": 0.9, &"lure_spinner": 0.6, &"lure_top": 0.55, &"cutbait": 0.5},
		"len": [35.0, 105.0], "a": 0.008, "b": 3.1, "bite": "strike", "hook_max": 4,
		"fight": {"power": 2.6, "burst": 4.2, "runs": 8.0, "jump": 0.6, "dive": 0.15, "shake": 0.65, "stamina": 7.0},
		"teeth": 0.45, "price": 35.0, "school": 2, "shy": 0.45, "min_len": 55.0, "rarity": 0.55,
		"look": {"shape": "salmon", "base": Color(0.95, 0.68, 0.18), "back": Color(0.72, 0.48, 0.12), "belly": Color(1.0, 0.85, 0.5),
			"fin": Color(0.85, 0.35, 0.1), "pattern": "stripes_dots"}},
	&"pintado": {"name": "Pintado", "sci": "Pseudoplatystoma corruscans",
		"desc": "Bagre grande de couro pintado, dos poços fundos dos rios. Come à noite, puxa a linha devagar e luta pesado, procurando o fundo. Medida mínima 80 cm.",
		"water": {"river": 0.8, "pool": 0.45},
		"depth": [0.0, 0.3, 1.0], "hours": [0.45, 0.15, 0.6, 1.0], "temp": [20.0, 26.0, 32.0], "rain": 1.2,
		"baits": {&"livebait": 1.0, &"bigworm": 0.85, &"cutbait": 0.8, &"lure_jig": 0.3},
		"len": [55.0, 150.0], "a": 0.0048, "b": 3.15, "bite": "slow", "hook_max": 4,
		"fight": {"power": 2.0, "burst": 2.2, "runs": 3.0, "jump": 0.0, "dive": 0.6, "shake": 0.3, "stamina": 5.0},
		"teeth": 0.0, "price": 45.0, "school": 1, "shy": 0.35, "min_len": 80.0, "rarity": 0.45,
		"look": {"shape": "catfish", "base": Color(0.55, 0.55, 0.52), "back": Color(0.32, 0.33, 0.33), "belly": Color(0.92, 0.92, 0.88),
			"fin": Color(0.45, 0.42, 0.4), "pattern": "spots_dark"}},
	&"pacu": {"name": "Pacu", "sci": "Piaractus mesopotamicus",
		"desc": "Peixe redondo e forte que come frutas que caem na água. Briga com força constante, de lado. Medida mínima 40 cm.",
		"water": {"river": 0.7, "lake": 0.55, "lagoon": 0.3},
		"depth": [0.5, 1.0, 0.5], "hours": [0.6, 1.0, 0.8, 0.3], "temp": [21.0, 28.0, 33.0], "rain": 1.1,
		"baits": {&"fruit": 1.0, &"corn": 0.7, &"dough": 0.6},
		"len": [28.0, 72.0], "a": 0.035, "b": 2.95, "bite": "slow", "hook_max": 3,
		"fight": {"power": 2.4, "burst": 2.4, "runs": 4.0, "jump": 0.02, "dive": 0.25, "shake": 0.2, "stamina": 8.0},
		"teeth": 0.15, "price": 22.0, "school": 3, "shy": 0.5, "min_len": 40.0, "rarity": 0.8,
		"look": {"shape": "deep", "base": Color(0.42, 0.44, 0.4), "back": Color(0.26, 0.28, 0.25), "belly": Color(0.85, 0.6, 0.3),
			"fin": Color(0.32, 0.3, 0.28), "pattern": "plain"}},
	&"piau": {"name": "Piau", "sci": "Leporinus obtusidens",
		"desc": "Peixe de rio de boca pequena: belisca o milho e a massa com cuidado. Pescaria de ceva, de manhã.",
		"water": {"river": 0.8, "pool": 0.5, "lake": 0.3},
		"depth": [0.1, 0.6, 1.0], "hours": [1.0, 0.7, 0.8, 0.3], "temp": [18.0, 25.0, 31.0], "rain": 1.0,
		"baits": {&"corn": 1.0, &"dough": 0.85, &"worm": 0.4},
		"len": [20.0, 48.0], "a": 0.013, "b": 3.0, "bite": "nibble", "hook_max": 2,
		"fight": {"power": 1.6, "burst": 2.0, "runs": 5.0, "jump": 0.0, "dive": 0.2, "shake": 0.35, "stamina": 8.0},
		"teeth": 0.0, "price": 15.0, "school": 4, "shy": 0.6, "min_len": 0.0, "rarity": 1.0,
		"look": {"shape": "slim", "base": Color(0.68, 0.66, 0.55), "back": Color(0.42, 0.42, 0.33), "belly": Color(0.9, 0.88, 0.78),
			"fin": Color(0.75, 0.55, 0.3), "pattern": "dots_three"}},
	&"curimbata": {"name": "Curimbatá", "sci": "Prochilodus lineatus",
		"desc": "Anda em cardumes grandes e raspa o lodo do fundo. Difícil de pegar na isca; massa fininha, perto das corredeiras.",
		"water": {"river": 0.7, "pool": 0.6, "lake": 0.25},
		"depth": [0.0, 0.4, 1.0], "hours": [0.7, 0.9, 0.7, 0.3], "temp": [18.0, 25.0, 31.0], "rain": 1.1,
		"baits": {&"dough": 0.8, &"worm": 0.25},
		"len": [25.0, 58.0], "a": 0.015, "b": 3.0, "bite": "nibble", "hook_max": 2,
		"fight": {"power": 1.5, "burst": 2.0, "runs": 4.0, "jump": 0.08, "dive": 0.1, "shake": 0.3, "stamina": 7.0},
		"teeth": 0.0, "price": 10.0, "school": 8, "shy": 0.7, "min_len": 0.0, "rarity": 0.9,
		"look": {"shape": "slim", "base": Color(0.75, 0.75, 0.72), "back": Color(0.5, 0.5, 0.48), "belly": Color(0.92, 0.92, 0.9),
			"fin": Color(0.6, 0.45, 0.35), "pattern": "plain"}},
	&"jundia": {"name": "Jundiá", "sci": "Rhamdia quelen",
		"desc": "Bagrinho de bigode comprido que vive escondido debaixo de pedras e galhos. Sai à noite atrás de minhoca.",
		"water": {"creek": 0.7, "river": 0.6, "lake": 0.3, "creek_cold": 0.4},
		"depth": [0.0, 0.2, 1.0], "hours": [0.5, 0.15, 0.7, 1.0], "temp": [12.0, 22.0, 30.0], "rain": 1.2,
		"baits": {&"worm": 1.0, &"bigworm": 0.8, &"cutbait": 0.6},
		"len": [18.0, 48.0], "a": 0.008, "b": 3.1, "bite": "slow", "hook_max": 2,
		"fight": {"power": 1.3, "burst": 1.5, "runs": 3.0, "jump": 0.0, "dive": 0.45, "shake": 0.2, "stamina": 7.0},
		"teeth": 0.0, "price": 20.0, "school": 1, "shy": 0.3, "min_len": 0.0, "rarity": 1.0,
		"look": {"shape": "catfish", "base": Color(0.45, 0.38, 0.3), "back": Color(0.3, 0.25, 0.2), "belly": Color(0.8, 0.75, 0.68),
			"fin": Color(0.4, 0.34, 0.28), "pattern": "plain"}},
	&"truta": {"name": "Truta-arco-íris", "sci": "Oncorhynchus mykiss",
		"desc": "Vive só nos riachos frios da serra, de água limpa e corrente. Desconfiada: linha fina e iscas pequenas. Salta quando fisgada.",
		"water": {"creek_cold": 1.0, "pool": 0.35},
		"depth": [0.6, 1.0, 0.4], "hours": [1.0, 0.6, 1.0, 0.15], "temp": [6.0, 14.0, 20.0], "rain": 1.1,
		"baits": {&"lure_spinner": 1.0, &"worm": 0.75, &"corn": 0.4},
		"len": [20.0, 52.0], "a": 0.011, "b": 3.0, "bite": "strike", "hook_max": 2,
		"fight": {"power": 1.8, "burst": 2.8, "runs": 7.0, "jump": 0.4, "dive": 0.1, "shake": 0.5, "stamina": 7.0},
		"teeth": 0.0, "price": 50.0, "school": 2, "shy": 0.85, "min_len": 0.0, "rarity": 0.8,
		"look": {"shape": "salmon", "base": Color(0.72, 0.74, 0.68), "back": Color(0.36, 0.44, 0.32), "belly": Color(0.96, 0.94, 0.9),
			"fin": Color(0.6, 0.55, 0.45), "pattern": "rainbow"}},
	&"mandi": {"name": "Mandi", "sci": "Pimelodus maculatus",
		"desc": "Bagrinho amarelo-pintado de ferrão nas nadadeiras (cuidado ao pegar). Morde minhoca no fundo, de tardinha e à noite.",
		"water": {"river": 0.8, "creek": 0.4, "lake": 0.3},
		"depth": [0.0, 0.3, 1.0], "hours": [0.4, 0.3, 0.9, 1.0], "temp": [18.0, 25.0, 31.0], "rain": 1.2,
		"baits": {&"worm": 1.0, &"cutbait": 0.6, &"dough": 0.3},
		"len": [12.0, 32.0], "a": 0.009, "b": 3.0, "bite": "nibble", "hook_max": 2,
		"fight": {"power": 1.1, "burst": 1.3, "runs": 3.0, "jump": 0.0, "dive": 0.2, "shake": 0.25, "stamina": 6.0},
		"teeth": 0.0, "price": 12.0, "school": 5, "shy": 0.4, "min_len": 0.0, "rarity": 1.0,
		"look": {"shape": "catfish", "base": Color(0.78, 0.7, 0.4), "back": Color(0.5, 0.45, 0.3), "belly": Color(0.95, 0.92, 0.82),
			"fin": Color(0.75, 0.62, 0.35), "pattern": "spots_dark"}},
	&"piraputanga": {"name": "Piraputanga", "sci": "Brycon hilarii",
		"desc": "Peixe de águas cristalinas, de rabo vermelho, que se vê nadando em grupo. Come frutinhas e insetos na superfície.",
		"water": {"creek": 0.8, "pool": 0.6, "river": 0.35},
		"depth": [1.0, 0.8, 0.2], "hours": [0.8, 1.0, 0.8, 0.1], "temp": [19.0, 25.0, 31.0], "rain": 0.9,
		"baits": {&"fruit": 1.0, &"lure_spinner": 0.7, &"corn": 0.5, &"dough": 0.4},
		"len": [20.0, 46.0], "a": 0.015, "b": 3.0, "bite": "strike", "hook_max": 2,
		"fight": {"power": 1.7, "burst": 2.6, "runs": 6.0, "jump": 0.25, "dive": 0.05, "shake": 0.4, "stamina": 8.0},
		"teeth": 0.0, "price": 18.0, "school": 6, "shy": 0.75, "min_len": 0.0, "rarity": 0.85,
		"look": {"shape": "slim", "base": Color(0.75, 0.76, 0.72), "back": Color(0.4, 0.45, 0.4), "belly": Color(0.95, 0.95, 0.92),
			"fin": Color(0.9, 0.25, 0.15), "pattern": "spot_tail"}},
	&"jau": {"name": "Jaú", "sci": "Zungaro jahu",
		"desc": "O gigante dos poços fundos. Bagre enorme e escuro que só sai à noite e quase nunca é visto. Exige linha grossa, anzol circular e paciência. Lendário.",
		"water": {"river": 1.0},
		"depth": [0.0, 0.1, 1.0], "hours": [0.3, 0.02, 0.4, 1.0], "temp": [20.0, 26.0, 32.0], "rain": 1.3,
		"baits": {&"livebait": 1.0, &"cutbait": 0.7, &"bigworm": 0.3},
		"len": [90.0, 160.0], "a": 0.008, "b": 3.1, "bite": "slow", "hook_max": 4,
		"fight": {"power": 2.0, "burst": 1.8, "runs": 2.0, "jump": 0.0, "dive": 0.75, "shake": 0.2, "stamina": 2.6},
		"teeth": 0.0, "price": 40.0, "school": 1, "shy": 0.4, "min_len": 0.0, "rarity": 0.04, "legend": true,
		"look": {"shape": "catfish", "base": Color(0.3, 0.28, 0.24), "back": Color(0.16, 0.15, 0.13), "belly": Color(0.75, 0.7, 0.62),
			"fin": Color(0.22, 0.2, 0.18), "pattern": "blotches"}},
	&"robalo": {"name": "Robalo-flecha", "sci": "Centropomus undecimalis",
		"desc": "Predador da foz dos rios e das praias de pedra, de linha lateral preta. Briga forte e esperto, corta a linha nas pedras. Medida mínima 50 cm.",
		"water": {"estuary": 1.0, "sea": 0.55},
		"depth": [0.6, 1.0, 0.6], "hours": [1.0, 0.45, 1.0, 0.6], "temp": [20.0, 26.0, 31.0], "rain": 1.1,
		"baits": {&"shrimp": 1.0, &"livebait": 0.9, &"lure_crank": 0.8, &"lure_top": 0.6, &"lure_jig": 0.6},
		"len": [35.0, 110.0], "a": 0.008, "b": 3.05, "bite": "strike", "hook_max": 3,
		"fight": {"power": 2.4, "burst": 3.4, "runs": 6.0, "jump": 0.3, "dive": 0.45, "shake": 0.55, "stamina": 6.0},
		"teeth": 0.0, "price": 55.0, "school": 2, "shy": 0.6, "min_len": 50.0, "rarity": 0.6,
		"look": {"shape": "perch", "base": Color(0.78, 0.8, 0.76), "back": Color(0.42, 0.48, 0.42), "belly": Color(0.96, 0.96, 0.94),
			"fin": Color(0.75, 0.7, 0.45), "pattern": "lateral_line"}},
	&"pescada": {"name": "Pescada-amarela", "sci": "Cynoscion acoupa",
		"desc": "Peixe de mar e de foz, de boca grande e carne branca muito procurada. Come camarão no fundo, à noite.",
		"water": {"sea": 0.7, "estuary": 0.65},
		"depth": [0.0, 0.5, 1.0], "hours": [0.6, 0.3, 0.8, 1.0], "temp": [19.0, 25.0, 30.0], "rain": 1.0,
		"baits": {&"shrimp": 1.0, &"cutbait": 0.7, &"lure_jig": 0.5},
		"len": [30.0, 95.0], "a": 0.007, "b": 3.05, "bite": "slow", "hook_max": 3,
		"fight": {"power": 1.6, "burst": 2.0, "runs": 4.0, "jump": 0.0, "dive": 0.2, "shake": 0.5, "stamina": 6.0},
		"teeth": 0.0, "price": 28.0, "school": 3, "shy": 0.4, "min_len": 0.0, "rarity": 0.8,
		"look": {"shape": "slim", "base": Color(0.8, 0.72, 0.45), "back": Color(0.55, 0.5, 0.35), "belly": Color(0.95, 0.88, 0.6),
			"fin": Color(0.85, 0.7, 0.3), "pattern": "plain"}},
	&"corvina": {"name": "Corvina", "sci": "Micropogonias furnieri",
		"desc": "Faz um 'ronco' quando sai da água. Peixe de fundo, de praia e de foz, que gosta de camarão e minhoca de praia.",
		"water": {"sea": 0.75, "estuary": 0.5},
		"depth": [0.0, 0.3, 1.0], "hours": [0.7, 0.5, 0.9, 0.9], "temp": [16.0, 23.0, 29.0], "rain": 1.0,
		"baits": {&"shrimp": 1.0, &"worm": 0.6, &"cutbait": 0.6},
		"len": [25.0, 62.0], "a": 0.012, "b": 3.0, "bite": "slow", "hook_max": 3,
		"fight": {"power": 1.5, "burst": 1.8, "runs": 3.5, "jump": 0.0, "dive": 0.25, "shake": 0.35, "stamina": 7.0},
		"teeth": 0.0, "price": 22.0, "school": 4, "shy": 0.4, "min_len": 0.0, "rarity": 1.0,
		"look": {"shape": "perch", "base": Color(0.72, 0.68, 0.55), "back": Color(0.48, 0.44, 0.35), "belly": Color(0.92, 0.88, 0.8),
			"fin": Color(0.7, 0.62, 0.4), "pattern": "bars_faint"}},
	&"tainha": {"name": "Tainha", "sci": "Mugil liza",
		"desc": "Anda em cardumes enormes na foz e na beira do mar, pulando fora d'água. Belisca massa e iscas pequenas.",
		"water": {"estuary": 0.85, "sea": 0.6, "lagoon": 0.2},
		"depth": [0.8, 1.0, 0.2], "hours": [0.8, 1.0, 0.8, 0.2], "temp": [16.0, 22.0, 29.0], "rain": 1.0,
		"baits": {&"dough": 1.0, &"bread": 0.8, &"shrimp": 0.4},
		"len": [28.0, 62.0], "a": 0.011, "b": 3.0, "bite": "nibble", "hook_max": 2,
		"fight": {"power": 1.7, "burst": 2.6, "runs": 6.0, "jump": 0.3, "dive": 0.05, "shake": 0.45, "stamina": 8.0},
		"teeth": 0.0, "price": 20.0, "school": 10, "shy": 0.7, "min_len": 0.0, "rarity": 0.9,
		"look": {"shape": "slim", "base": Color(0.7, 0.72, 0.72), "back": Color(0.38, 0.44, 0.48), "belly": Color(0.95, 0.95, 0.95),
			"fin": Color(0.6, 0.62, 0.62), "pattern": "stripes_dark"}},
	&"betara": {"name": "Betara", "sci": "Menticirrhus americanus",
		"desc": "Papa-terra da arrebentação: fuça a areia atrás de tatuí e camarão. Pescaria de praia com vara longa.",
		"water": {"sea": 1.0, "estuary": 0.2},
		"depth": [0.0, 0.2, 1.0], "hours": [0.9, 0.8, 0.9, 0.5], "temp": [18.0, 24.0, 30.0], "rain": 1.0,
		"baits": {&"shrimp": 1.0, &"worm": 0.6},
		"len": [20.0, 46.0], "a": 0.01, "b": 3.0, "bite": "nibble", "hook_max": 2,
		"fight": {"power": 1.4, "burst": 1.8, "runs": 4.0, "jump": 0.0, "dive": 0.1, "shake": 0.35, "stamina": 7.0},
		"teeth": 0.0, "price": 25.0, "school": 3, "shy": 0.45, "min_len": 0.0, "rarity": 1.0,
		"look": {"shape": "slim", "base": Color(0.68, 0.66, 0.6), "back": Color(0.45, 0.43, 0.38), "belly": Color(0.95, 0.94, 0.9),
			"fin": Color(0.6, 0.55, 0.45), "pattern": "bars_faint"}},
	&"bagre": {"name": "Bagre-guri", "sci": "Genidens genidens",
		"desc": "Bagre de água salobra, da foz e do mangue. Come de tudo no fundo, principalmente à noite. Ferrão: cuidado.",
		"water": {"estuary": 0.8, "sea": 0.45},
		"depth": [0.0, 0.2, 1.0], "hours": [0.5, 0.4, 0.8, 1.0], "temp": [18.0, 25.0, 31.0], "rain": 1.2,
		"baits": {&"shrimp": 0.9, &"cutbait": 0.9, &"worm": 0.8},
		"len": [20.0, 50.0], "a": 0.009, "b": 3.0, "bite": "slow", "hook_max": 2,
		"fight": {"power": 1.3, "burst": 1.5, "runs": 3.0, "jump": 0.0, "dive": 0.3, "shake": 0.25, "stamina": 7.0},
		"teeth": 0.0, "price": 12.0, "school": 4, "shy": 0.3, "min_len": 0.0, "rarity": 1.0,
		"look": {"shape": "catfish", "base": Color(0.55, 0.55, 0.5), "back": Color(0.38, 0.38, 0.36), "belly": Color(0.9, 0.9, 0.86),
			"fin": Color(0.5, 0.48, 0.45), "pattern": "plain"}},
}

## Nomes dos tipos de água (para a interface).
const WATER_NAMES := {"river": "rio", "pool": "poço da cachoeira", "creek": "riacho", "creek_cold": "riacho de serra",
	"lake": "lago", "lagoon": "lagoa", "swamp": "brejo", "estuary": "foz", "sea": "mar"}


static func ids() -> Array:
	return DATA.keys()


static func get_data(id: StringName) -> Dictionary:
	return DATA.get(id, {})


static func display_name(id: StringName) -> String:
	return String(DATA.get(id, {}).get("name", String(id)))


## Peso (kg) de um peixe de `len_cm` (relação comprimento-peso da espécie, ± variação de "gordura").
static func weight_for(id: StringName, len_cm: float, condition := 1.0) -> float:
	var d: Dictionary = DATA.get(id, {})
	if d.is_empty():
		return 0.0
	return float(d.a) * pow(len_cm, float(d.b)) * condition / 1000.0


## Sorteia um comprimento: maioria pequenos/médios, poucos grandes (distribuição inclinada).
## `bias` > 1 favorece maiores (isca/anzol grande escolhem peixe grande).
static func roll_length(id: StringName, rng: RandomNumberGenerator, bias := 1.0) -> float:
	var d: Dictionary = DATA.get(id, {})
	var lo: float = d.len[0]
	var hi: float = d.len[1]
	var u := pow(rng.randf(), 1.7 / maxf(bias, 0.2))
	return lerpf(lo, hi, u)


## Valor (R$) de um peixe: preço/kg da espécie × peso × frescor (0..1). Troféus valem mais.
static func value(id: StringName, kg: float, freshness: float) -> int:
	var d: Dictionary = DATA.get(id, {})
	if d.is_empty():
		return 0
	var k := clampf((freshness - 0.25) / 0.75, 0.0, 1.0)
	var trophy := 1.0
	var big: float = float(d.len[1])
	var lcm := pow(kg * 1000.0 / float(d.a), 1.0 / float(d.b))
	if lcm > big * 0.85:
		trophy = 1.35
	return roundi(float(d.price) * kg * k * trophy)


## Tamanho mínimo para levar/vender (cm); 0 = livre.
static func min_length(id: StringName) -> float:
	return float(DATA.get(id, {}).get("min_len", 0.0))
