class_name River
extends Node3D
## O rio: amostras da linha do meio (a cada 2 m): x, z, nível da água, meia-largura.
## Serve para saber se algo está dentro da água (passos, cavalo), achar a margem mais
## próxima (beber), desenhar no mapa e tocar o som da correnteza perto do jogador.

@export var samples := PackedVector4Array()

const STEP := 2.0
var _sound: AudioStreamPlayer3D
var _tick := 0.0


func _ready() -> void:
	add_to_group("river")
	_sound = AudioStreamPlayer3D.new()
	var st: AudioStream = Sfx.stream(&"river_loop")
	if st is AudioStreamWAV:
		st = (st as AudioStreamWAV).duplicate()
		(st as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(st as AudioStreamWAV).loop_end = int(st.get_length() * (st as AudioStreamWAV).mix_rate)
	_sound.stream = st
	_sound.unit_size = 6.0
	_sound.max_distance = 40.0
	_sound.volume_db = -4.0
	add_child(_sound)


## Amostra mais próxima em x (o rio corre de oeste para leste, uma amostra por 2 m).
func sample_at(x: float) -> Vector4:
	if samples.is_empty():
		return Vector4(x, 1e6, -1000.0, 0.0)
	var i := clampi(int(round((x - samples[0].x) / STEP)), 0, samples.size() - 1)
	return samples[i]


## Ponto do meio do rio mais perto de `p` (busca nas amostras vizinhas em x).
func nearest(p: Vector3) -> Dictionary:
	if samples.is_empty():
		return {}
	var i0 := clampi(int(round((p.x - samples[0].x) / STEP)), 0, samples.size() - 1)
	var best := -1
	var best_d := INF
	for i in range(maxi(i0 - 25, 0), mini(i0 + 26, samples.size())):
		var s := samples[i]
		var d := Vector2(s.x - p.x, s.y - p.z).length_squared()
		if d < best_d:
			best_d = d
			best = i
	var b := samples[best]
	return {"point": Vector3(b.x, b.z, b.y), "dist": sqrt(best_d), "level": b.z, "half_width": b.w}


## Profundidade da água no ponto (0 = seco).
func depth_at(p: Vector3) -> float:
	var n := nearest(p)
	if n.is_empty() or n.dist > float(n.half_width) + 0.8:
		return 0.0
	return maxf(float(n.level) - p.y, 0.0)


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.4
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var n := nearest(cam.global_position)
	if n.is_empty() or n.dist > 45.0:
		if _sound.playing:
			_sound.stop()
		return
	_sound.global_position = n.point
	if not _sound.playing:
		_sound.play()
