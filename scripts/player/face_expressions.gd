class_name FaceExpressions
extends Node
## Rosto vivo: pisca sozinho (às vezes duas vezes seguidas) e mistura expressões feitas no
## modelo (formas "blink", "smile", "frown", "pain", "effort", "cold", "brows_up").
##   express("pain", 1.0, 0.8)  -> sobe rápido, segura 0,8 s e volta devagar (golpe levado)
##   set_base("cold", 0.6)      -> fica assim enquanto durar (frio, cansaço, calor)
## Corpo, cabelo e barba recebem os mesmos pesos (a barba acompanha o queixo, o cabelo a testa).
## Longe da câmera não faz conta (set_active(false)).

const NAMES: Array[StringName] = [&"blink", &"smile", &"frown", &"pain", &"effort", &"cold", &"brows_up"]

var _meshes: Array[MeshInstance3D] = []
var _idx: Array = []           # por malha: {nome: índice da forma}
var _cur := {}
var _pulse := {}               # nome -> [peso, tempo que falta segurando]
var _base := {}
var _blink_t := 3.0
var _blink := -1.0             # >= 0: piscando (tempo da piscada)
var _double := false
var _active := true


func setup(model: Node) -> bool:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.find_blend_shape_by_name(&"blink") < 0:
			continue
		_meshes.append(mi)
		var d := {}
		for n in NAMES:
			var i := mi.find_blend_shape_by_name(n)
			if i >= 0:
				d[n] = i
		_idx.append(d)
	for n in NAMES:
		_cur[n] = 0.0
	_blink_t = randf_range(1.5, 4.5)
	return not _meshes.is_empty()


func has_face() -> bool:
	return not _meshes.is_empty()


func set_active(on: bool) -> void:
	_active = on


## Pulso: chega rápido no peso, segura `hold` segundos e volta.
func express(n: StringName, amount := 1.0, hold := 0.6) -> void:
	var cur: Array = _pulse.get(n, [0.0, 0.0])
	_pulse[n] = [maxf(amount, float(cur[0])), maxf(hold, float(cur[1]))]


## Estado contínuo (0 tira).
func set_base(n: StringName, amount: float) -> void:
	_base[n] = amount


func current(n: StringName) -> float:
	return float(_cur.get(n, 0.0))


func _process(delta: float) -> void:
	if _meshes.is_empty() or not _active:
		return
	# ---- piscar: ~ a cada 2-6 s, 0,14 s fechando/abrindo; às vezes duas seguidas
	_blink_t -= delta
	if _blink < 0.0 and _blink_t <= 0.0:
		_blink = 0.0
		_double = randf() < 0.18
		_blink_t = randf_range(2.0, 6.0)
	var blink_w := 0.0
	if _blink >= 0.0:
		_blink += delta
		var t := _blink / 0.15
		blink_w = 1.0 - absf(t * 2.0 - 1.0) if t < 1.0 else 0.0
		if t >= 1.0:
			if _double:
				_double = false
				_blink = 0.0   # pisca de novo logo em seguida
			else:
				_blink = -1.0
	# ---- pulsos (decaem) + estados contínuos
	for n in _pulse.keys():
		var p: Array = _pulse[n]
		p[1] = float(p[1]) - delta
		if float(p[1]) < 0.0:
			p[0] = maxf(float(p[0]) - delta * 2.2, 0.0)
		if float(p[0]) <= 0.001:
			_pulse.erase(n)
	for n in NAMES:
		var want := float(_base.get(n, 0.0))
		if _pulse.has(n):
			want = maxf(want, float(_pulse[n][0]))
		if n == &"blink":
			# frio/dor apertam os olhos; a piscada fecha tudo
			want = maxf(blink_w, want)
			_cur[n] = want
		else:
			var spd := 9.0 if want > float(_cur[n]) else 3.0
			_cur[n] = move_toward(float(_cur[n]), want, delta * spd)
	for k in _meshes.size():
		var mi := _meshes[k]
		if not is_instance_valid(mi) or not mi.is_visible_in_tree():
			continue
		var d: Dictionary = _idx[k]
		for n in d:
			mi.set_blend_shape_value(int(d[n]), float(_cur[n]))
