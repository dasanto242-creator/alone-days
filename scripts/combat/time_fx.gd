class_name TimeFx
extends Node
## Pausa de impacto (hitstop) e câmera lenta, mexendo no Engine.time_scale. Os pedidos podem se
## sobrepor (golpe + esquiva perfeita + último inimigo): vale o mais lento enquanto durar, e a
## câmera lenta volta ao normal suavemente. Durações em tempo REAL (não encolhem com a própria
## câmera lenta). Antes cada golpe ligava/desligava o time_scale por conta própria e um pedido
## podia cortar o outro no meio.

static var _inst: TimeFx

var _stop_until := 0.0
var _stop_scale := 1.0
var _slow_from := 0.0
var _slow_until := 0.0
var _slow_scale := 1.0


static func _instance(tree: SceneTree) -> TimeFx:
	if _inst == null or not is_instance_valid(_inst):
		_inst = TimeFx.new()
		_inst.name = "TimeFx"
		_inst.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child(_inst)
	return _inst


static func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0


## Mundo quase parado por `duration` s (sensação de peso no impacto).
static func hitstop(tree: SceneTree, duration: float, scale := 0.06) -> void:
	var t := _instance(tree)
	var now := _now()
	if now >= t._stop_until or scale <= t._stop_scale:
		t._stop_scale = scale if now >= t._stop_until else minf(scale, t._stop_scale)
	t._stop_until = maxf(t._stop_until, now + duration)
	t._apply()


## Câmera lenta por `duration` s (os últimos 35% voltam ao normal aos poucos).
static func slowmo(tree: SceneTree, duration: float, scale := 0.3) -> void:
	var t := _instance(tree)
	var now := _now()
	if now >= t._slow_until or scale <= t._slow_scale:
		t._slow_scale = scale
		t._slow_from = now
	t._slow_until = maxf(t._slow_until, now + duration)
	t._apply()


## Câmera lenta acontecendo agora (para o HUD, sons etc.).
static func active() -> bool:
	return _inst != null and is_instance_valid(_inst) and Engine.time_scale < 0.99


## Corta tudo (morte, menu, troca de cena).
static func reset() -> void:
	if _inst and is_instance_valid(_inst):
		_inst._stop_until = 0.0
		_inst._slow_until = 0.0
	Engine.time_scale = 1.0


func _process(_delta: float) -> void:
	_apply()


func _apply() -> void:
	var now := _now()
	var s := 1.0
	if now < _stop_until:
		s = minf(s, _stop_scale)
	if now < _slow_until:
		var total := maxf(_slow_until - _slow_from, 0.001)
		var u := clampf((now - _slow_from) / total, 0.0, 1.0)
		var k := 1.0 if u < 0.65 else 1.0 - smoothstep(0.65, 1.0, u)
		s = minf(s, lerpf(1.0, _slow_scale, k))
	Engine.time_scale = s
	# sons acompanham a câmera lenta (grave e arrastado)
	AudioServer.playback_speed_scale = clampf(lerpf(1.0, s, 0.6), 0.5, 1.0)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	AudioServer.playback_speed_scale = 1.0
