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
	sub.text = "Sobreviva  ·  Cace  ·  Explore"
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
	["0.9.0", [
		"Movimento: soltar correndo derrapa até parar; inverter o rumo planta o pé e vira; ladeira abaixo o passo fica controlado",
		"Lama, pedra/madeira molhada, grama molhada na ladeira e neve na descida fazem escorregar (às vezes cair sentado)",
		"Em disparada por pedras o pé pode enganchar (tropeço); cair em chão torto pede equilíbrio",
		"Abaixa sozinho sob galhos e vigas, salta de bordas de 1–3 m e pula muretas só empurrando contra elas",
		"Poeira na terra seca, areia no deserto, neve e lama espirrando dos pés; lama acumula nas botas e na roupa",
		"Capim faz barulho ao passar e galhos baixos das árvores se afastam do corpo",
		"Bandidos com coragem e medo: cautelosos quando feridos, fogem, se rendem (poupar ou tomar a bolsa), pedem ajuda, lutam com desespero encurralados",
		"Bandidos aproveitam aberturas (você bebendo, atordoado ou errando um golpe forte) e cobrem o aliado que apanha",
		"Moradores levam susto, correm para casa ou se encolhem, saem aliviados quando passa e às vezes vão ver o que houve; falas em cima da cabeça",
		"Baldes, cestos, potes, banquinhos e barriletes soltos nas vilas: são empurrados pelo peso, potes quebram com golpes e flechas",
		"Gestos (parar, equilíbrio, examinar...) podem ser interrompidos empurrando o controle",
	]],
	["0.8.1", [
		"Desempenho: moradores entre 18 e 60 m pensam, andam e se animam em menos passos (menos CPU nas vilas e na cidade)",
		"Casas à venda entram na mesma malha das outras casas da vila (menos chamadas de desenho e sombra mais leve)",
		"Trabalhadores da fazenda chegam um de cada vez (antes nasciam todos juntos e o jogo engasgava)",
		"Resolução automática troca menos vezes (cada troca dava uma travadinha)",
		"Cavalo só calcula o movimento da cabeça quando está olhando para algo; cerca e canteiros sem sombra",
	]],
	["0.8.0", [
		"Terrenos à venda para fazenda: hortas perto de Pedra Funda e Recanto, sítios na Várzea do Riacho e no Moinho, e a grande Fazenda de Valdoria",
		"Lavoura de verdade: compre sacos de sementes (trigo, cenoura, aveia), plante nos canteiros, veja crescer com as horas e colha",
		"Livro da fazenda: construa celeiro, poço (cresce mais rápido), galinheiro com galinhas, curral com vacas, casa dos trabalhadores e pomar",
		"Contrate gente: lavradores plantam e colhem sozinhos, o cuidador recolhe ovos, leite e maçãs, o guarda protege o celeiro dos ladrões",
		"Cofre da fazenda: os salários saem dele toda manhã; sem pagamento ninguém trabalha, e três dias sem receber vão embora",
		"Venda a produção do celeiro direto pelo livro (o dinheiro vai para o cofre)",
		"Baú de testes no Sítio do Riacho, ao lado de onde você começa, com 30.000 moedas",
		"Moedas não têm mais limite na mochila",
	]],
	["0.7.0", [
		"Casas à venda: Casebre nos povoados, Casa da vila nas vilas e Casarão de dois andares na cidade (placa na frente)",
		"A casa é sua de verdade: porta que só abre para você, sua cama (dormir escolhendo as horas), mesa e lareira",
		"Guardar coisas: baú (tudo), armeiro (armas, armaduras e munição) e despensa (comida e bebida), tudo salvo",
		"Livro da casa: reformas (cama melhor, vidraças, lampião, mais espaço; nível 3 com cocheira e cocho) e enfeites",
		"Cuidar do cavalo: afagar, alimentar (cenoura, aveia, trigo, maçã), escovar; vínculo de Arisco até Inseparável",
		"Selas, mantas e bardas (couro e ferro) na Cocheira; o cavalo melhora a velocidade e o fôlego com a estrada",
		"O cavalo vira a cabeça para você, fica alerta com lobos e javalis, foge do perigo e vem correndo quando tem vínculo",
		"Painel pequeno do cavalo (vínculo, fôlego, fome e limpeza) quando você monta ou chega perto",
		"Escadas: animações de subir, descer, subir devagar e descer com cuidado, com cada pé em cima do degrau",
		"Paredes: andando encosta a mão e para; correndo bate com as mãos e recua; desvia de postes e árvores no caminho",
		"Abrir portas empurrando com a mão",
	]],
	["0.6.0", [
		"Nova abertura cinematográfica em 4 atos: a infância com o pai, a noite dos Corvos, os anos passando e a volta",
		"Falas com legenda e boca mexendo no ritmo, expressões no rosto, câmeras de cinema e trilha própria (dá para pular)",
		"Jogo novo começa no Sítio do Riacho (a casa queimada da família): sem itens soltos pelo chão",
		"O baú do pai: mochila, o arco do seu pai, espada, flechas, mantimentos e uma carta (item de verdade: Ler)",
		"Estrela, a égua da família (estrela branca na testa): Tomé guardou para você; o assobio chama ela de qualquer lugar",
		"Tomé, o vizinho: fica no sítio e conta o que sabe dos Corvos, do seu pai e do dragão",
		"Marcador no mapa: o Acampamento do Corvo, onde começa a trilha dos homens que mataram seu pai",
		"O dragão agora é selvagem e mora longe, no Ninho do Dragão (planalto gelado ao norte)",
		"Luta contra o dragão: mordida, sopro de fogo, rabada, rugido e voo com fogo do alto; barra de chefe",
		"Só vencendo: com 15% da vida ele cai exausto — aí dá para domá-lo e montá-lo (fica salvo)",
	]],
	["0.5.0", [
		"Combate: postura dos inimigos (barra amarela); quebrou = atordoado e EXECUÇÃO com câmera lenta",
		"Aviso na lâmina do inimigo: dourado = hora de defender para aparar, vermelho = golpe forte",
		"Esquiva perfeita (rolar em cima do golpe): câmera lenta e contra-ataque",
		"Rastro das lâminas, clarão no corpo de quem apanha, câmera lenta no último inimigo",
		"Barras de vida e postura sobre os inimigos na luta",
		"Arco: segure para puxar (mais força e precisão), solte no dourado = tiro perfeito",
		"Arco: assistência de mira (dá para desligar), marcador de acerto, tiro na cabeça de verdade, rastro da flecha",
		"Masmorras com monstros de verdade: esqueleto guerreiro, guardião de pedra com runas e a fera rastejante",
		"Sons próprios dos monstros (ossos chocalhando, pedra rangendo, guincho da fera)",
	]],
	["0.4.0", [
		"Mapa de caça seguro com as duas mãos, inteiro na tela, sem o cabelo na frente",
		"Minimapa mais nítido (estradas contornadas, casas), maior e com o nome das vilas",
		"Fogueira do acampamento acende sozinha, sem lenha (e reacende sem lenha)",
		"O machado corta qualquer árvore do mapa, não só as do começo",
		"Número da versão no menu e nesta tela de novidades",
	]],
	["0.3.0", [
		"Corrigido: andar torto depois de esfolar, assar, pescar ou acampar",
		"Corrigido: névoa cinza clara na tempestade, principalmente dentro das casas",
		"Corrigido: moradores deslizando e cachorros das vilas andando de costas",
		"Corrigido: menu de pausa travava a tela no celular",
		"Menos engasgos: salvamento automático 90× mais rápido, bichos longe pesam menos",
		"Lúcio e bagre-rei agora dá para pescar; acampamento 15 moedas, mapa de caça 10",
	]],
	["0.2.0", [
		"Pesca, casa de caça, mapa de caça em primeira pessoa e peles lendárias",
		"Cervo, lobo e javali novos; terrenos de caça com mirante",
		"Salvamento automático, menu inicial com configurações e carregamento rápido",
	]],
	["0.1.0", [
		"Reputação, acampamento, caça, masmorras, esfolar e assar",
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
