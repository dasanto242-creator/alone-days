extends Node
## Configurações do jogador (autoload "GameSettings").
## Guarda qualidade gráfica, limite de FPS, sensibilidade e vibração em user://settings.cfg.

enum Quality { LOW, MEDIUM, HIGH, ULTRA }

const SETTINGS_PATH := "user://settings.cfg"
const SETTINGS_VERSION := 2
## 0 = Automático: tenta 60; se o aparelho não sustentar, trava em 30 (ritmo regular, sem trancos).
const FPS_OPTIONS: Array[int] = [0, 30, 45, 60]
const AUTO_WINDOW := 3.0
const AUTO_MIN_FPS := 52.0
const QUALITY_NAMES: Array[String] = ["Baixo", "Médio", "Alto", "Ultra"]

var quality: int = Quality.MEDIUM
var fps_limit: int = 0
## Limite efetivo escolhido pelo modo automático.
var auto_fps := 60
var _auto_time := 0.0
var _auto_frames := 0
var look_sensitivity: float = 1.0
var haptics_enabled: bool = true
## Áudio (0..1): geral (tudo) e música (barramento "Music", dentro do geral).
var master_volume: float = 1.0
var music_volume: float = 0.8
## Painel de desempenho (FPS, draw calls) no canto da tela.
var show_perf: bool = true
## Câmera: inverter o olhar para cima/baixo.
var invert_y: bool = false
## Assistência de mira do arco (puxa a mira de leve para o alvo perto dela).
var aim_assist: bool = true
## Escala de resolução 3D automática: se o FPS não segura, a imagem é desenhada um pouco menor
## (a interface continua nítida) até o mínimo do perfil.
var dynamic_scale := 1.0
var _dyn_time := 0.0
var _dyn_frames := 0
const RES_SCALE := [0.55, 0.72, 0.9, 1.0]
const RES_MIN := [0.42, 0.55, 0.7, 0.8]


func _ready() -> void:
	if AudioServer.get_bus_index("Music") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Music")
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	var first_run := not FileAccess.file_exists(SETTINGS_PATH)
	var old_version := _load()
	if (first_run or old_version < SETTINGS_VERSION) and OS.has_feature("mobile"):
		# no celular começa leve (e quem já tinha a versão antiga volta para o Baixo uma vez,
		# porque os perfis mudaram); dá para subir no painel
		quality = Quality.LOW
		save()
	# luzes pequenas (lareira, lampiões, lanternas): sombra só no Alto/Ultra e somem de longe
	get_tree().node_added.connect(_on_node_added)
	Events.quality_changed.connect(func(_l: int) -> void:
		for n in get_tree().root.find_children("*", "Light3D", true, false):
			_tune_light(n as Light3D))
	if OS.has_feature("mobile"):
		# 30 passos de física por segundo bastam (a posição é interpolada entre eles) e
		# economizam metade da CPU quando o aparelho é fraco
		Engine.physics_ticks_per_second = 30
		Engine.max_physics_steps_per_frame = 2
	apply()


func set_quality(level: int) -> void:
	quality = clampi(level, Quality.LOW, Quality.ULTRA)
	apply()
	save()


func cycle_quality() -> void:
	set_quality((quality + 1) % QUALITY_NAMES.size())


func set_fps_limit(fps: int) -> void:
	fps_limit = fps if fps in FPS_OPTIONS else 0
	auto_fps = 60
	apply()
	save()


func cycle_fps_limit() -> void:
	var i := FPS_OPTIONS.find(fps_limit)
	set_fps_limit(FPS_OPTIONS[(i + 1) % FPS_OPTIONS.size()])


func fps_label() -> String:
	return "Auto (%d)" % auto_fps if fps_limit == 0 else "%d" % fps_limit


## Modo automático: mede o FPS real em janelas de 3 s. Se não segurar ~60, fixa 30 —
## 30 quadros regulares parecem mais lisos que 40 irregulares numa tela de 60 Hz.
func _process(delta: float) -> void:
	_dynamic_resolution(delta)
	if fps_limit != 0 or auto_fps == 30:
		return
	_auto_time += delta
	_auto_frames += 1
	if _auto_time < AUTO_WINDOW:
		return
	var fps := _auto_frames / _auto_time
	_auto_time = 0.0
	_auto_frames = 0
	if fps < AUTO_MIN_FPS:
		auto_fps = 30
		Engine.max_fps = 30


## Mede o FPS a cada 2 s: abaixo de 26 diminui a resolução 3D (até o mínimo do perfil);
## folgado (acima de 40, sem limite de 30) devolve aos poucos.
var _dyn_low := 0
var _dyn_high := 0
var _dyn_floor := 0
var _auto_dropped := false


## Só depois de uns segundos de jogo (carregar o mundo e compilar shaders trava no começo).
func _played_long() -> bool:
	return Time.get_ticks_msec() > 45000 and get_tree().get_first_node_in_group("player") != null


## Raio-X rodando: a resolução não mexe sozinha (estragaria a medição).
var hold_resolution := false


func _dynamic_resolution(delta: float) -> void:
	if hold_resolution:
		return
	_dyn_time += delta
	_dyn_frames += 1
	if _dyn_time < 2.0:
		return
	var fps := _dyn_frames / _dyn_time
	_dyn_time = 0.0
	_dyn_frames = 0
	var target: float = RES_SCALE[quality]
	var lo: float = RES_MIN[quality]
	var cur := get_viewport().scaling_3d_scale
	# cada troca de resolução realoca os buffers da tela e dá um engasgo: só troca depois de
	# 2 janelas seguidas lentas (4 s) ou 3 folgadas (6 s), e em passos maiores
	_dyn_low = _dyn_low + 1 if fps < 26.0 else 0
	_dyn_high = _dyn_high + 1 if fps > 40.0 else 0
	# já no mínimo do perfil e ainda travando (< 20 FPS por ~10 s): no Baixo desce mais um
	# degrau de resolução; nos outros perfis cai um nível de qualidade (uma vez, com aviso)
	_dyn_floor = _dyn_floor + 1 if (fps < 20.0 and cur <= lo + 0.01) else 0
	if _dyn_floor >= 5 and not _auto_dropped and OS.has_feature("mobile") and _played_long():
		_dyn_floor = 0
		if quality > Quality.LOW:
			_auto_dropped = true
			set_quality(quality - 1)
			Events.notify.emit("Gráficos em %s para o jogo ficar liso (dá para mudar em Opções)" % QUALITY_NAMES[quality])
			return
		elif cur > 0.39:
			get_viewport().scaling_3d_scale = 0.38
			return
	if _dyn_low >= 2 and cur > lo + 0.01:
		_dyn_low = 0
		get_viewport().scaling_3d_scale = maxf(cur - 0.1, lo)
	elif _dyn_high >= 3 and cur < target - 0.01:
		_dyn_high = 0
		get_viewport().scaling_3d_scale = minf(cur + 0.1, target)


func apply() -> void:
	Engine.max_fps = auto_fps if fps_limit == 0 else fps_limit
	var viewport := get_viewport()
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	# Ultra: borda serrilhada suavizada (MSAA 2x) com resolução cheia
	viewport.msaa_3d = Viewport.MSAA_2X if quality == Quality.ULTRA else Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if quality == Quality.HIGH else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.scaling_3d_scale = RES_SCALE[quality]
	# filtro anisotrópico (chão nítido de longe) custa leituras extras de textura: fora do Baixo
	viewport.anisotropic_filtering_level = [Viewport.ANISOTROPY_DISABLED, Viewport.ANISOTROPY_2X,
		Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_8X][quality]
	viewport.mesh_lod_threshold = [4.0, 2.0, 1.2, 0.8][quality]
	# terreno/água: Baixo = poucas leituras de textura sem relevo; Médio = relevo; Alto = tudo;
	# Ultra = água com refração e detalhes extras
	RenderingServer.global_shader_parameter_set(&"gfx_detail", float(quality))
	_apply_audio()
	Events.quality_changed.emit(quality)


func _apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
	AudioServer.set_bus_mute(0, master_volume <= 0.001)
	var mi := AudioServer.get_bus_index("Music")
	if mi >= 0:
		AudioServer.set_bus_volume_db(mi, linear_to_db(maxf(music_volume, 0.0001)))
		AudioServer.set_bus_mute(mi, music_volume <= 0.001)


func set_volume(master: float, music: float) -> void:
	master_volume = clampf(master, 0.0, 1.0)
	music_volume = clampf(music, 0.0, 1.0)
	_apply_audio()
	save()


func set_option(key: String, value: Variant) -> void:
	match key:
		"look_sensitivity":
			look_sensitivity = clampf(float(value), 0.3, 2.5)
		"haptics":
			haptics_enabled = bool(value)
		"show_perf":
			show_perf = bool(value)
			Events.quality_changed.emit(quality)
		"invert_y":
			invert_y = bool(value)
		"aim_assist":
			aim_assist = bool(value)
	save()


func vibrate(duration_ms: int = 12, amplitude: float = 0.4) -> void:
	if haptics_enabled and OS.has_feature("mobile"):
		Input.vibrate_handheld(duration_ms, amplitude)


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "version", SETTINGS_VERSION)
	cfg.set_value("graphics", "quality", quality)
	cfg.set_value("graphics", "fps_limit", fps_limit)
	cfg.set_value("controls", "look_sensitivity", look_sensitivity)
	cfg.set_value("controls", "haptics", haptics_enabled)
	cfg.set_value("controls", "invert_y", invert_y)
	cfg.set_value("controls", "aim_assist", aim_assist)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("interface", "show_perf", show_perf)
	cfg.save(SETTINGS_PATH)


func _load() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return 0
	quality = clampi(cfg.get_value("graphics", "quality", quality), Quality.LOW, Quality.ULTRA)
	fps_limit = cfg.get_value("graphics", "fps_limit", fps_limit)
	if not fps_limit in FPS_OPTIONS:
		fps_limit = 0
	look_sensitivity = cfg.get_value("controls", "look_sensitivity", look_sensitivity)
	haptics_enabled = cfg.get_value("controls", "haptics", haptics_enabled)
	invert_y = cfg.get_value("controls", "invert_y", invert_y)
	aim_assist = cfg.get_value("controls", "aim_assist", aim_assist)
	master_volume = cfg.get_value("audio", "master", master_volume)
	music_volume = cfg.get_value("audio", "music", music_volume)
	show_perf = cfg.get_value("interface", "show_perf", show_perf)
	return int(cfg.get_value("graphics", "version", 1))


func _on_node_added(n: Node) -> void:
	if n is OmniLight3D or n is SpotLight3D:
		_tune_light.call_deferred(n)


## Sombra de luz pontual é caríssima (6 desenhos da cena por luz, um para cada lado): só no Alto e
## Ultra. E toda luz pontual some de longe (antes as dos casebres e da vila contavam no chão todo).
func _tune_light(l: Light3D) -> void:
	if not is_instance_valid(l) or l is DirectionalLight3D:
		return
	if not l.has_meta("shadow0"):
		l.set_meta("shadow0", l.shadow_enabled)
	l.shadow_enabled = bool(l.get_meta("shadow0")) and quality >= Quality.HIGH
	if not l.distance_fade_enabled:
		l.distance_fade_enabled = true
		l.distance_fade_begin = [30.0, 45.0, 70.0, 90.0][quality]
		l.distance_fade_length = 8.0
		l.distance_fade_shadow = 20.0
