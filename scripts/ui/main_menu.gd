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
