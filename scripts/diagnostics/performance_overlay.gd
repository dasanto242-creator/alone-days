class_name PerformanceOverlay
extends Control
## Painel de diagnóstico (canto superior esquerdo): FPS, tempo de quadro,
## draw calls, memória e perfil gráfico. Os botões trocam qualidade e limite
## de FPS na hora, para testar no celular sem recompilar.

@export var refresh_interval := 0.5

var _elapsed := 0.0
var _frames := 0
var _worst_frame_ms := 0.0
var _gpu_sum := 0.0
var _xray_btn: Button
var _xray_label: Label
var _xray: GpuXray

@onready var _label: Label = %StatsLabel
@onready var _quality_button: Button = %QualityButton
@onready var _fps_button: Button = %FpsButton


func _ready() -> void:
	add_to_group("touch_blocker")
	_quality_button.pressed.connect(GameSettings.cycle_quality)
	_fps_button.pressed.connect(GameSettings.cycle_fps_limit)
	Events.quality_changed.connect(func(_level: int) -> void:
		_refresh_buttons()
		visible = GameSettings.show_perf)
	Events.modal_changed.connect(func(open: bool) -> void: visible = not open and GameSettings.show_perf)
	visible = GameSettings.show_perf
	_refresh_buttons()
	# mede o tempo da GPU e da CPU de desenho: diz se o gargalo é o processador ou a placa de vídeo
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	# botão Raio-X: mede no aparelho o que pesa (desliga uma coisa de cada vez)
	_xray_btn = Button.new()
	_xray_btn.text = "Raio-X"
	_xray_btn.custom_minimum_size = _fps_button.custom_minimum_size
	_xray_btn.add_theme_font_size_override("font_size", _fps_button.get_theme_font_size("font_size"))
	_fps_button.get_parent().add_child(_xray_btn)
	_xray_btn.pressed.connect(_run_xray)
	_xray_label = Label.new()
	_xray_label.add_theme_font_size_override("font_size", 13)
	_xray_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_xray_label.add_theme_constant_override("outline_size", 4)
	_xray_label.visible = false
	_xray_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.get_parent().add_child(_xray_label)


func _process(delta: float) -> void:
	_elapsed += delta
	_frames += 1
	_worst_frame_ms = maxf(_worst_frame_ms, delta * 1000.0)
	_gpu_sum += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	if _elapsed < refresh_interval:
		return
	var fps := _frames / _elapsed
	var draw_calls := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var primitives := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var video_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var static_mb := OS.get_static_memory_usage() / 1048576.0
	var vp := get_viewport().get_viewport_rid()
	var gpu := _gpu_sum / maxf(_frames, 1)
	var rcpu := RenderingServer.viewport_get_measured_render_time_cpu(vp)
	var phys := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_label.text = ("FPS %d  (quadro %.0f ms, pior %.0f)\nDraw calls %d  ·  Tris %dk\nRAM %.0f MB  ·  VRAM %.0f MB\n"
		+ "GPU %s  ·  física %.0f ms  ·  CPU desenho %.0f ms  ·  3D %d%%") % [
		roundi(fps), 1000.0 / maxf(fps, 0.1), _worst_frame_ms, draw_calls, roundi(primitives / 1000.0), static_mb, video_mb,
		("%.0f ms" % gpu) if gpu > 0.01 else "?", phys, rcpu, roundi(get_viewport().scaling_3d_scale * 100.0)]
	_gpu_sum = 0.0
	_elapsed = 0.0
	_frames = 0
	_worst_frame_ms = 0.0
	_refresh_buttons()


func _run_xray() -> void:
	if _xray != null:
		return
	if _xray_label.visible:
		_xray_label.visible = false
		return
	_xray_btn.text = "Medindo…"
	_xray_btn.disabled = true
	_xray = GpuXray.new()
	add_child(_xray)
	_xray.finished.connect(func(t: String) -> void:
		_xray_label.text = t + "(toque em Raio-X para fechar)"
		_xray_label.visible = true
		_xray_btn.text = "Raio-X"
		_xray_btn.disabled = false
		_xray.queue_free()
		_xray = null)
	_xray.run()


func _refresh_buttons() -> void:
	_quality_button.text = "Gráfico: %s" % GameSettings.QUALITY_NAMES[GameSettings.quality]
	_fps_button.text = "Limite: %s" % GameSettings.fps_label()
