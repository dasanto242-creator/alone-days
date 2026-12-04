class_name Candle
extends Node3D
## Vela de verdade: acesa à noite (e em lugar fechado), vai DIMINUINDO enquanto queima e é trocada
## por uma nova de manhã (o pessoal da casa repõe). A chama tremula; algumas têm luz de verdade
## (só as perto do jogador acendem a luz, para não pesar).

@export var with_light := false

const BURN_HOURS := 9.0

var _wax: MeshInstance3D
var _flame: MeshInstance3D
var _light: OmniLight3D
var _t := 0.0
var _burnt := 0.0
var _last_h := -1.0


func _ready() -> void:
	add_to_group("candles")
	_wax = Props.make("candle")
	_wax.name = "Wax"
	_wax.visibility_range_end = 35.0
	add_child(_wax)
	_flame = MeshInstance3D.new()
	_flame.name = "Flame"
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.06)
	q.material = Props.mat("flame")
	_flame.mesh = q
	_flame.visibility_range_end = 60.0
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flame)
	if with_light:
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.7, 0.4)
		_light.light_energy = 0.8
		_light.omni_range = 3.8
		_light.shadow_enabled = false
		_light.distance_fade_enabled = true
		_light.distance_fade_begin = 9.0
		_light.distance_fade_length = 3.0
		# não ilumina a malha da cidade lá fora (ver world_places CITY_LAYER)
		_light.light_cull_mask = 0xFFFFF & ~4
		add_child(_light)
	_t = randf() * 10.0
	set_process(true)


func lit() -> bool:
	var wt := WorldTime.instance
	if wt == null:
		return true
	return wt.hour >= 17.5 or wt.hour < 6.5 or wt.storm > 0.6


var _acc := 0.0
var _near := false
var _light_ok := false
var _light_k := 0.0
var _near_t := 0.0


func _process(delta: float) -> void:
	_t += delta
	_acc += delta
	_near_t -= delta
	if _near_t <= 0.0:
		_near_t = 1.0 + randf() * 0.3
		var p := get_tree().get_first_node_in_group("player") as Node3D
		_near = p != null and p.global_position.distance_squared_to(global_position) < 45.0 * 45.0
		# luz de verdade só nas velas perto do jogador e no MESMO andar (no celular cada malha
		# aceita 8 luzes; vela de outro andar ou do outro lado da casa não faz diferença)
		_light_ok = p != null and absf(p.global_position.y - global_position.y) < 2.4 \
			and Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length() < 10.0
	if _acc < (0.05 if _near else 1.5):
		return
	_acc = 0.0
	var wt := WorldTime.instance
	var h := wt.hour if wt else 20.0
	var on := lit()
	# queima ao longo das horas acesas; de manhã põem vela nova
	if _last_h >= 0.0:
		var dh := fmod(h - _last_h + 24.0, 24.0)
		if on and dh < 3.0:
			_burnt = minf(_burnt + dh / BURN_HOURS, 0.85)
		if _last_h < 7.0 and h >= 7.0:
			_burnt = 0.0
	_last_h = h
	var k := 1.0 - _burnt
	_wax.scale = Vector3(1.0, k, 1.0)
	_flame.visible = on
	_flame.position.y = 0.16 * k + 0.03
	var flick := 1.0 + 0.12 * sin(_t * 13.0) * sin(_t * 7.3 + 1.0)
	_flame.scale = Vector3(1.0, flick, 1.0)
	if _light:
		# acende/apaga a luz suave (sem estalo) ao chegar perto / se afastar
		_light_k = move_toward(_light_k, 1.0 if (on and _light_ok) else 0.0, 0.08 if _near else 1.0)
		_light.visible = _light_k > 0.01
		_light.position.y = _flame.position.y + 0.05
		_light.light_energy = 0.8 * flick * _light_k
