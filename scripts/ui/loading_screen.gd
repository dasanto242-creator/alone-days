class_name LoadingScreen
extends CanvasLayer
## Tela de carregamento: o título do jogo, uma barra de progresso e uma dica. Fica por cima da
## troca de cena (vive na raiz, não na cena) até o mundo estar pronto: cena carregada (em
## segundo plano, começou ainda no menu), salvamento aplicado e shaders aquecidos (Preloader).
## Depois some com um esmaecer curto.

const TIPS := [
	"Peixes mordem mais ao amanhecer, ao entardecer e com chuva.",
	"Gelo no cooler: sem ele o peixe estraga em poucas horas no calor.",
	"Fisgue quando a boia afundar de vez — cedo demais o peixe solta.",
	"Fricção travada com peixe grande arrebenta a linha. Afrouxe quando ele correr.",
	"Traíra, dourado e piranha cortam linha: use empate de aço.",
	"O mural da cidade paga mais que a banca por encomendas de peixe fresco.",
	"A peixaria do porto paga mais pelo peixe do mar; a da serra, pela truta.",
	"O jogo salva sozinho a cada minuto e nos momentos importantes.",
	"Peixe abaixo da medida não vende: solte e ganhe fama no pesque e solte.",
]

static var active: LoadingScreen

var _bar: ProgressBar
var _label: Label
var _root: Control
var _shown_progress := 0.0
var _target := 0.0
var _done := false


## Vai para o mundo. continue_game: aplica o salvamento.
static func go(tree: SceneTree, continue_game: bool) -> void:
	if is_instance_valid(active):
		return
	if continue_game:
		if not SaveGame.prepare_continue():
			SaveGame.prepare_new()
	else:
		SaveGame.prepare_new()
	var ls := LoadingScreen.new()
	ls.name = "LoadingScreen"
	tree.root.add_child(ls)
	active = ls
	ls._start()


func _init() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.035, 0.04)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	if ResourceLoader.exists(MainMenu.BG):
		var art := TextureRect.new()
		art.texture = load(MainMenu.BG)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.modulate = Color(0.38, 0.36, 0.34)
		_root.add_child(art)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(620, 0)
	col.add_theme_constant_override("separation", 18)
	center.add_child(col)
	var title := Label.new()
	title.text = "ALONE DAYS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MainMenu.title_font(title, 64)
	title.add_theme_color_override("font_color", MainMenu.GOLD)
	col.add_child(title)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 10)
	_bar.max_value = 1.0
	_bar.add_theme_stylebox_override("background", UiTheme.box(Color(1, 1, 1, 0.1), 5, Color.TRANSPARENT, 0.0))
	_bar.add_theme_stylebox_override("fill", UiTheme.box(MainMenu.GOLD, 5, Color.TRANSPARENT, 0.0))
	col.add_child(_bar)
	_label = Label.new()
	_label.text = "Carregando o mundo..."
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Color(0.85, 0.82, 0.74))
	col.add_child(_label)
	var tip := Label.new()
	tip.text = "Dica: " + TIPS[randi() % TIPS.size()]
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 17)
	tip.add_theme_color_override("font_color", Color(0.7, 0.68, 0.62))
	col.add_child(tip)


func _start() -> void:
	# o menu já pediu a cena; se não pediu (morte -> recarregar), pede agora
	if ResourceLoader.load_threaded_get_status(SaveGame.WORLD_SCENE) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(SaveGame.WORLD_SCENE, "", false)
	get_tree().paused = false
	_poll()


func _poll() -> void:
	var prog: Array = []
	while true:
		var st := ResourceLoader.load_threaded_get_status(SaveGame.WORLD_SCENE, prog)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			break
		if st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_label.text = "Não foi possível carregar o mundo"
			return
		_target = 0.85 * (float(prog[0]) if not prog.is_empty() else 0.0)
		await get_tree().process_frame
	_target = 0.88
	_label.text = "Montando o mundo..."
	await get_tree().process_frame
	var packed := ResourceLoader.load_threaded_get(SaveGame.WORLD_SCENE) as PackedScene
	get_tree().change_scene_to_packed(packed)
	await get_tree().process_frame
	await get_tree().process_frame
	_target = 0.93
	_label.text = "Preparando..."
	SaveGame.apply_pending()
	# o Preloader desenha cada personagem/efeito uma vez (compila os shaders) atrás desta tela
	Preloader.warm_world()
	var t0 := Time.get_ticks_msec()
	while not Preloader.warmed and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	_target = 1.0
	await get_tree().create_timer(0.15).timeout
	_done = true
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func() -> void:
		if active == self:
			active = null
		queue_free())


func _process(delta: float) -> void:
	_shown_progress = move_toward(_shown_progress, _target, delta * 1.6)
	if _bar:
		_bar.value = _shown_progress
