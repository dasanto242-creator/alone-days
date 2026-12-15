class_name PerformanceOverlay
extends Control
## Painel de diagnóstico (canto superior esquerdo): FPS, tempo de quadro,
## draw calls, memória e perfil gráfico. Os botões trocam qualidade e limite
## de FPS na hora, para testar no celular sem recompilar.

@export var refresh_interval := 0.5

var _elapsed := 0.0
var _frames := 0
var _worst_frame_ms := 0.0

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


func _process(delta: float) -> void:
	_elapsed += delta
	_frames += 1
	_worst_frame_ms = maxf(_worst_frame_ms, delta * 1000.0)
	if _elapsed < refresh_interval:
		return
	var fps := _frames / _elapsed
	var draw_calls := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var primitives := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var video_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var static_mb := OS.get_static_memory_usage() / 1048576.0
	var vp := get_viewport().get_viewport_rid()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var rcpu := RenderingServer.viewport_get_measured_render_time_cpu(vp)
	var proc := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var phys := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_label.text = ("FPS %d  (pior %.1f ms)\nDraw calls %d  ·  Tris %dk\nRAM %.0f MB  ·  VRAM %.0f MB\n"
		+ "CPU jogo %.0f + física %.0f + desenho %.0f ms\nGPU %s  ·  3D %d%%") % [
		roundi(fps), _worst_frame_ms, draw_calls, roundi(primitives / 1000.0), static_mb, video_mb,
		proc, phys, rcpu, ("%.0f ms" % gpu) if gpu > 0.01 else "?", roundi(get_viewport().scaling_3d_scale * 100.0)]
	_elapsed = 0.0
	_frames = 0
	_worst_frame_ms = 0.0
	_refresh_buttons()


func _refresh_buttons() -> void:
	_quality_button.text = "Gráfico: %s" % GameSettings.QUALITY_NAMES[GameSettings.quality]
	_fps_button.text = "Limite: %s" % GameSettings.fps_label()
