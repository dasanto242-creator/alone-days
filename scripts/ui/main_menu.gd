class_name MainMenu
extends Control
## Menu inicial: arte do mundo ao fundo (aproximando devagar), título, Continuar (com o resumo do
## salvamento: dia, hora, lugar, tempo jogado), Novo jogo, Configurações, Créditos e Sair.
## Já no menu o mundo começa a carregar em segundo plano: ao tocar em jogar, quase tudo pronto.

const BG := "res://assets/ui/menu_bg.jpg"
const TITLE_FONT := "res://assets/fonts/Cinzel-700.ttf"
const SUB_FONT := "res://assets/fonts/Cinzel-400.ttf"
const GOLD := Color(0.9, 0.77, 0.47)

var _art: TextureRect
var _buttons: VBoxContainer
var _music: AudioStreamPlayer
var _t := 0.0


static func title_font(l: Control, size: int, bold := true) -> void:
	var path := TITLE_FONT if bold else SUB_FONT
	if ResourceLoader.exists(path):
		l.add_theme_font_override("font", load(path))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", maxi(4, size / 9))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.get_theme()
	SaveGame.enabled = false
	get_tree().paused = false
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.035, 0.04)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	if ResourceLoader.exists(BG):
		_art = TextureRect.new()
		_art.texture = load(BG)
		_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		add_child(_art)
	# sombra à esquerda para o texto
	var shade := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.82))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0.5)
	gt.fill_to = Vector2(1, 0.5)
	shade.texture = gt
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 760
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(shade)
	var safe := MarginContainer.new()
	safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "bottom"]:
		safe.add_theme_constant_override("margin_" + side, 64)
	add_child(safe)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 8)
	safe.add_child(col)
	var title := Label.new()
	title.name = "Title"
	title.text = "ALONE DAYS"
	title_font(title, 86)
	title.add_theme_color_override("font_color", GOLD)
	col.add_child(title)
	var sub := Label.new()
	sub.text = "Explore  ·  Pesque  ·  Viva o rio"
	title_font(sub, 22, false)
	sub.add_theme_color_override("font_color", Color(0.85, 0.82, 0.74))
	col.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 30)
	col.add_child(gap)
	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 12)
	col.add_child(_buttons)
	_build_buttons()
	var ver := Label.new()
	ver.text = "v%s" % ProjectSettings.get_setting("application/config/version", "")
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.position = Vector2(-90, -40)
	ver.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	add_child(ver)
	# música do menu
	# (só quando o arquivo já estiver carregado: esperar a fila do Preloader travaria a abertura)
	_music = AudioStreamPlayer.new()
	_music.bus = &"Music"
	_music.volume_db = -40.0
	add_child(_music)
	# o mundo já começa a carregar enquanto o jogador escolhe (depois da música e da arte, que
	# não podem esperar na fila atrás dele)
	get_tree().create_timer(0.4).timeout.connect(func() -> void:
		if ResourceLoader.load_threaded_get_status(SaveGame.WORLD_SCENE) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_request(SaveGame.WORLD_SCENE, "", false))
	# entra esmaecendo (continua a tela da abertura, que também é escura com o título)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.5)


func _build_buttons() -> void:
	for c in _buttons.get_children():
		c.queue_free()
	if SaveGame.has_save():
		var s := SaveGame.summary()
		var info := ""
		if not s.is_empty():
			var h := int(float(s.get("hour", 8.0)))
			var m := int((float(s.get("hour", 8.0)) - h) * 60.0)
			var pt := int(float(s.get("playtime", 0.0)) / 60.0)
			info = "Dia %d, %02d:%02d%s · %dh%02d jogadas" % [int(s.get("day", 1)), h, m,
				(" · " + String(s.get("place"))) if String(s.get("place", "")) != "" else "", pt / 60, pt % 60]
		_button("Continuar", info, func() -> void: _play(true), "ContinueButton")
	_button("Novo jogo", "", _new_game, "NewGameButton")
	_button("Configurações", "", func() -> void: SettingsPanel.open_over(self), "SettingsButton")
	_button("Novidades (v%s)" % ProjectSettings.get_setting("application/config/version", ""), "", _news, "NewsButton")
	_button("Créditos", "", _credits, "CreditsButton")
	if not OS.has_feature("web"):
		_button("Sair", "", func() -> void: get_tree().quit(), "QuitButton")


func _button(text: String, info: String, cb: Callable, nm: String) -> Button:
	var b := Button.new()
	b.name = nm
	b.text = text if info == "" else "%s\n%s" % [text, info]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(440, 74 if info != "" else 60)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	title_font(b, 26)
	if info != "":
		b.add_theme_font_size_override("font_size", 22)
	b.add_theme_stylebox_override("normal", UiTheme.box(Color(0, 0, 0, 0.35), 6, GOLD * Color(1, 1, 1, 0.25), 16.0))
	b.add_theme_stylebox_override("hover", UiTheme.box(Color(0.2, 0.16, 0.08, 0.6), 6, GOLD * Color(1, 1, 1, 0.6), 16.0))
	b.add_theme_stylebox_override("pressed", UiTheme.box(Color(0.32, 0.24, 0.1, 0.75), 6, GOLD, 16.0))
	b.add_theme_color_override("font_color", Color(0.95, 0.92, 0.84))
	b.add_theme_color_override("font_hover_color", GOLD)
	b.pressed.connect(func() -> void:
		Sfx.play_2d(&"ui_click", -4.0)
		cb.call())
	_buttons.add_child(b)
	return b


func _play(continue_game: bool) -> void:
	for b in _buttons.get_children():
		(b as Button).disabled = true
	create_tween().tween_property(_music, "volume_db", -40.0, 0.6)
	LoadingScreen.go(get_tree(), continue_game)


func _new_game() -> void:
	if not SaveGame.has_save():
		_play(false)
		return
	ChoicePanel.show_choices("Começar um jogo novo? O progresso salvo será apagado.", [
		{"text": "Sim, começar de novo", "cb": func() -> void: _play(false)},
		{"text": "Não, voltar", "cb": func() -> void: pass},
	])


## O que mudou em cada versão (a mais nova em cima).
const NEWS := [
	["1.3.1", [
		"Som dentro da caminhonete corrigido: dirigindo, o jogo inteiro ficava mudo (motor, ambiente, tudo)",
		"A água reage ao personagem: parado, marolinhas saindo das pernas; andando e correndo, anéis, esteira em V e água branca atrás; espuma onde as pernas cortam a água; pular de dentro d'água espirra",
		"Água mais viva: trens de onda que andam de verdade com o vento, ondas mais rápidas e superfície balançando",
		"Desempenho: luzes pequenas sem sombra fora do Alto/Ultra e apagando de longe; painel de desempenho com tempo de quadro e GPU médios",
		"Novo botão RAIO-X no painel de desempenho: mede no seu celular o que mais pesa (água, terreno, grama, árvores, sombras, luzes, partículas, céu, névoa, interface, resolução) — tire um print e mande",
	]],
	["1.3.0", [
		"ÁGUA NOVA: ondas de verdade (sem o padrão repetido e granulado), rajadas de vento arrepiando a água e trechos de calmaria lisa, reflexo do céu da hora e do clima, margens e morros refletidos no horizonte, brilho do sol nas ondas e cristas mais claras",
		"Chuva na água: cada gota termina na superfície, estoura e espirra gotinhas, e abre anéis duplos na água",
		"Desempenho: a água ficou muito mais leve; no Baixo a resolução 3D desce mais quando o celular sofre, a grama e as pedrinhas aparecem só bem perto e o filtro de textura pesado foi desligado; barcos longe e a caminhonete estacionada não gastam mais física; o painel de desempenho agora mostra CPU e GPU separados",
		"Caminhonete: estacionada fica travada (freio de mão) e não escorrega mais morro abaixo até o rio; corrigida a lataria que aparecia transparente",
		"Pesca: ficha do peixe nova, de lado, com o desenho da espécie, peso, comprimento e valor em destaque e botões grandes; painel de tensão pequeno no topo (barra fina e kg); na hora de fisgar o botão pulsa",
	]],
	["1.2.0", [
		"HUD da pesca corrigido: nada mais sai da tela no canto de cima à esquerda; painel central organizado (tensão em kg, linha, fricção, direção do peixe, dicas) dentro da área segura, em qualquer tamanho de celular (entalhe, 4:3, telas largas)",
		"Desempenho: diagnóstico do que pesa na tela (terreno, água, NPCs, sombras, pedras da margem) e cortes onde não aparece; novo nível ULTRA; Baixo e Médio mais leves (NPCs, bichos e pedras da margem desenhados mais perto, sem sombras nas pedras pequenas)",
		"Chão novo em alta resolução: capim, terra de mata com folhas e gravetos, rocha com placas e liquens, areia, lama e cascalho; a beira d'água mistura cascalho, lama e areia molhada",
		"Água: gotas de chuva fazem anéis na superfície; no Ultra, transparência pela profundidade e refração do fundo",
		"Caminhonete: câmera de DENTRO da cabine (botão Câmera / tecla V) com olhar livre, velocímetro e conta-giros funcionando, som abafado com o vidro fechado",
		"Rastros dos pneus no chão (lama, areia, neve, terra molhada) seguindo cada roda e sumindo com o tempo e com a chuva; lama e poeira grudam na lataria e nos pneus, e a água do rio lava",
		"Linha de pesca com física: barriga quando frouxa, reta esticada, balança no vento, afunda e vai com a correnteza; arremesso com trajetória real; molinete de verdade na vara, com manivela girando e carretel soltando linha na fricção",
		"Sons: catraca do molinete recolhendo, linha rangendo perto de arrebentar, vento nas folhas, peixes pulando na água (mais no começo da manhã e no fim da tarde)",
	]],
	["1.1.0", [
		"BARCO de alumínio com motor de popa nos deques e píeres: sobe da margem, pilota pela cana do leme, solta a âncora e pesca em pé no meio do lago ou do rio; o cooler vai junto",
		"Barco boia de verdade: balança com a marola e o vento, a correnteza empurra e deixa esteira; motor e água com som",
		"Animações novas: agachar e levantar o cooler pelas alças (o cooler acompanha as mãos), andar com o peso, pôr no chão, pôr e tirar da caçamba",
		"Pesca: fisgada com puxão de vara, briga bombeando a vara, segurar o peixe com as duas mãos e soltar agachado na beira",
		"Entrar na caminhonete pisando no estribo e apoiando no teto; pés no assoalho certo",
		"Briga mais técnica: vara para o lado contrário da corrida vira a cabeça do peixe (e cansa mais rápido); BOMBEAR traz o peixe e a linha volta rápido na descida; o peixe dispara quando vê você perto; recolher no salto faz ele cuspir o anzol",
		"Isca artificial: toques de ponta de vara e pausas chamam o ataque (muito predador bate na parada)",
		"Vara no suporte com guizo (pesca de boia e de fundo): fique livre na margem; o guizo toca, às vezes o peixe se fisga sozinho e você corre para a vara",
		"Câmera dentro de casa: reconhece cômodo sozinha (teto e paredes), chega mais perto, não sobe no forro, troca de ombro quando a parede encosta e esconde o corpo quando cola na cabeça",
		"Caminhonete com som novo: motor diesel em camadas pela rotação, turbo assobiando e aliviando, troca de marcha, partida e desligar, pneus diferentes em terra, asfalto, lama, areia e água, vento, pancadas de suspensão, portas, tampa e capô",
		"Buzina de dois tons, luz de ré, faróis de milha, fumaça no escapamento (baforada na partida e acelerando)",
		"Visual da caminhonete: rodas de liga, alargadores, estribos, quebra-mato, snorkel, apara-barros, rack no teto, placa Mercosul, pintura com verniz; rádio aceso, pedais, console e para-sóis na cabine",
	]],
	["1.0.0", [
		"O JOGO VIROU UM SIMULADOR DE PESCA em mundo aberto: sem espadas, dragões, cavalos nem bandidos",
		"Começa no Rancho do Pescador com a caminhonete na garagem, o cooler com gelo na bancada, vara, molinete, linha, anzóis, boia, chumbada, minhoca e massa",
		"Caminhonete: porta, capô e tampa da caçamba que abrem, volante e painel, faróis e lanternas de freio, suspensão nas 4 rodas, carroceria inclinando nas curvas, lama/areia/água mudando a aderência, freio-motor e ré segurando o freio",
		"Cooler físico: agacha, pega pelas alças, carrega com o peso no corpo (sem correr), põe no chão ou na caçamba e tira de novo; vai preso na caçamba durante a viagem",
		"Gelo derrete com o calor e o sol; temperatura dentro da caixa; o peixe perde o frescor devagar no gelo e rápido sem ele; dá para pôr gelo, escorrer a água e limpar o peixe",
		"Pesca de verdade: montar a vara (molinete/carretilha, linha, anzol, empate, boia, chumbada e isca), segurar para dar força, mirar, boia derivando na correnteza",
		"Mordidas diferentes (beliscada, puxão, boia afundando devagar, boia subindo) e hora certa de fisgar; cedo ou tarde demais o peixe solta",
		"Briga: o peixe corre, segura, mergulha, pula e cansa; fricção, tensão da linha, desgaste, dentes que cortam a linha, enroscos e o limite de cada vara, anzol e linha",
		"Tirar da água com o puçá, segurar o peixe, ver peso e comprimento, guardar no cooler ou soltar; isca viva com lambari",
		"20 espécies brasileiras com modelo próprio: lambari, tilápia, traíra, tucunaré, dourado, pintado, pacu, piau, curimbatá, jundiá, truta, mandi, piraputanga, robalo, pescada, corvina, tainha, betara, bagre e o lendário jaú",
		"Cada espécie com sua água, profundidade, horário, temperatura, chuva e iscas preferidas; peixes nadando visíveis em água clara, que fogem de você",
		"Mundo novo de águas: Ribeirão das Pedras, Córrego da Mata, Rio Frio e Rio do Lago descendo o relevo, 5 cachoeiras com espuma, névoa e som, poço fundo do jaú, prainha, corredeiras, foz, lagoas nas dunas, mar e 21 pontos de pesca para descobrir",
		"Lojas de pesca, peixarias (preço melhor de peixe do mar no porto e de truta na serra), medida mínima e peixe estragado recusado",
		"Mural de pesca nas cidades: encomendas de restaurantes (entrega com o cooler), troféus, desafios (espécies, pesque e solte, meta de vendas) e torneios com três pescadores rivais",
		"Fama de pescador em cada cidade: títulos, cumprimentos e desconto nas lojas de pesca",
		"Diário de pesca: livro das espécies (silhueta e pista das que faltam), recordes, histórico das capturas e carreira",
		"Tudo salvo: caminhonete, cooler (com gelo e peixes, até na caçamba), montagem da vara, diário, fama e o trabalho do mural",
	]],
]


func _news() -> void:
	var dim := ColorRect.new()
	dim.name = "NewsPanel"
	dim.color = Color(0, 0, 0, 0.6)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	dim.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.07, 0.07, 0.065, 0.97), 10, GOLD * Color(1, 1, 1, 0.45), 22.0))
	panel.custom_minimum_size = Vector2(820, 0)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	var title := Label.new()
	title.text = "Novidades"
	title_font(title, 34, true)
	title.add_theme_color_override("font_color", GOLD)
	col.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 470)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_font_size_override("normal_font_size", 21)
	text.add_theme_font_size_override("bold_font_size", 24)
	var bb := ""
	for v: Array in NEWS:
		bb += "[b][color=#e0bf6e]Versão %s[/color][/b]\n" % v[0]
		for line: String in v[1]:
			bb += "  •  %s\n" % line
		bb += "\n"
	text.text = bb
	scroll.add_child(text)
	var close := Button.new()
	close.text = "Fechar"
	close.custom_minimum_size = Vector2(220, 56)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.add_theme_font_size_override("font_size", 22)
	close.pressed.connect(func() -> void:
		Sfx.play_2d(&"ui_click", -4.0)
		dim.queue_free())
	col.add_child(close)


func _credits() -> void:
	ChoicePanel.show_choices("ALONE DAYS — feito com Godot Engine (godotengine.org). Fonte Cinzel (SIL Open Font License). Modelos, animações, sons e música gerados por código.", [
		{"text": "Fechar", "cb": func() -> void: pass},
	])


func _process(delta: float) -> void:
	_t += delta
	if _music and not _music.playing and _music.volume_db < -39.0 and _t > 0.3:
		const PATH := "res://assets/audio/sfx/music_explore.wav"
		if ResourceLoader.load_threaded_get_status(PATH) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_music.stream = Biomes.loop_stream("music_explore")
			_music.play()
			create_tween().tween_property(_music, "volume_db", -10.0, 2.5)
	if _art:
		# aproximação lenta da arte do fundo
		var k := 1.0 + 0.06 * (0.5 - 0.5 * cos(_t * 0.05))
		_art.pivot_offset = _art.size * 0.5
		_art.scale = Vector2(k, k)
