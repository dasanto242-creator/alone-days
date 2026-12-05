class_name River
extends Node3D
## O rio: amostras da linha do meio (a cada 2 m): x, z, nível da água, meia-largura.
## Serve para saber se algo está dentro da água (passos, cavalo), achar a margem mais
## próxima (beber), desenhar no mapa e tocar o som da correnteza perto do jogador.
## Também cuida das ondas de impacto: quem anda na água (jogador, cavalos, bandidos, dragão),
## flechas, quedas e o vento das asas do dragão criam círculos que o shader da água desenha.

@export var samples := PackedVector4Array()

const STEP := 2.0
const MAX_RIPPLES := 16
var _sound: AudioStreamPlayer3D
var _tick := 0.0
var _water_mat: ShaderMaterial
var _other_mats: Array[ShaderMaterial] = []
## [x, z, idade, força]
var _ripples: Array[Vector4] = []
var _near := false
var _scan := 0.0
var _emit := {}         # corpo -> tempo até a próxima onda
var _was_wet := {}      # corpo -> estava na água
var _spray_t := 0.0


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
	for c in get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh:
			_water_mat = (c as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial
			break


## Outras águas (mar, pântano, lago) recebem as mesmas ondas de impacto.
func register_material(m: ShaderMaterial) -> void:
	if m != _water_mat and not _other_mats.has(m):
		_other_mats.append(m)


## Onda circular na superfície (força ~0,3 parado na água, 1 passo, 1,5+ respingo com espuma).
func add_ripple(p: Vector3, strength := 1.0) -> void:
	if _ripples.size() >= MAX_RIPPLES:
		# substitui a mais velha
		var oldest := 0
		for i in _ripples.size():
			if _ripples[i].z > _ripples[oldest].z:
				oldest = i
		_ripples.remove_at(oldest)
	_ripples.append(Vector4(p.x, p.z, 0.0, strength))


## Nível da água em (x, z) se o ponto estiver sobre o rio; NAN fora dele.
func surface_at(p: Vector3) -> float:
	var n := nearest(p)
	if n.is_empty() or n.dist > float(n.half_width) + 2.2:
		# mar, pântano ou lago (só se o chão ali estiver abaixo da água)
		if StillWater.depth_at(p.x, p.z) > 0.02:
			return StillWater.level_at(p.x, p.z)
		return NAN
	return float(n.level)


## Algo caiu/bateu na água: respingo, ondas e som. kind: "arrow", "land", "step", "run".
func splash(p: Vector3, kind: String, dir := Vector3.ZERO, strength := 1.0) -> void:
	var lv := surface_at(p)
	if is_nan(lv):
		return
	var at := Vector3(p.x, lv + 0.02, p.z)
	match kind:
		"arrow":
			add_ripple(at, 1.6)
			add_ripple(at, 0.7)
			Sfx.play_3d(&"arrow_water", at, 0.0)
		"land":
			add_ripple(at, 2.2 * strength)
			add_ripple(at + Vector3(0.3, 0, 0.2), 1.2)
			Sfx.play_3d(&"splash_big", at, 2.0)
		"run":
			add_ripple(at, 1.15)
		_:
			add_ripple(at, 0.85)
	WaterFX.spawn(get_parent(), at, kind, dir, strength)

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
	# cavernas e masmorras ficam debaixo do mapa, além da borda (onde o "mar" é fundo): lá não há água
	if p.y < -100.0:
		return 0.0
	var n := nearest(p)
	if n.is_empty() or n.dist > float(n.half_width) + 2.2:
		var lv := StillWater.level_at(p.x, p.z)
		if is_nan(lv) or StillWater.depth_at(p.x, p.z) <= 0.0:
			return 0.0
		return maxf(lv - p.y, 0.0)
	return maxf(float(n.level) - p.y, 0.0)


func _process(delta: float) -> void:
	Prof.begin(&"river")
	_process_impl(delta)
	Prof.end(&"river")


func _process_impl(delta: float) -> void:
	_update_ripples(delta)
	if _near:
		_scan -= delta
		if _scan <= 0.0:
			_scan = 0.05
			_scan_bodies(0.05)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.4
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var n := nearest(cam.global_position)
	_near = (not n.is_empty() and n.dist < 160.0) or StillWater.depth_at(cam.global_position.x, cam.global_position.z) > 0.0 \
		or not is_nan(StillWater.level_at(cam.global_position.x + 30.0, cam.global_position.z)) \
		or not is_nan(StillWater.level_at(cam.global_position.x - 30.0, cam.global_position.z))
	if n.is_empty() or n.dist > 45.0:
		if _sound.playing:
			_sound.stop()
		return
	_sound.global_position = n.point
	if not _sound.playing:
		_sound.play()


func _update_ripples(delta: float) -> void:
	if _water_mat == null:
		return
	var had := not _ripples.is_empty()
	var i := _ripples.size() - 1
	while i >= 0:
		var r := _ripples[i]
		r.z += delta
		if r.z > 3.2:
			_ripples.remove_at(i)
		else:
			_ripples[i] = r
		i -= 1
	if _ripples.is_empty() and not had:
		return
	var arr := PackedVector4Array()
	arr.resize(MAX_RIPPLES)
	for k in _ripples.size():
		arr[k] = _ripples[k]
	_water_mat.set_shader_parameter("ripples", arr)
	_water_mat.set_shader_parameter("ripple_count", _ripples.size())
	for m in _other_mats:
		m.set_shader_parameter("ripples", arr)
		m.set_shader_parameter("ripple_count", _ripples.size())


## Quem está com o pé na água faz ondas ao andar (mais e mais fortes correndo); parado, só
## umas marolinhas em volta das pernas. Saindo do rio, fica pingando. Cavalo a galope espirra.
func _scan_bodies(dt: float) -> void:
	var bodies: Array = []
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player:
		bodies.append(player)
	for g in ["horses", "bandits", "dragons"]:
		for b in get_tree().get_nodes_in_group(g):
			var b3 := b as Node3D
			if player == null or b3.global_position.distance_squared_to(player.global_position) < 90.0 * 90.0:
				bodies.append(b3)
	for b: Node3D in bodies:
		if b == player and (player.get("horse") != null or player.get("dragon") != null):
			continue
		var pos := b.global_position
		var lv := surface_at(pos)
		var wet := not is_nan(lv) and pos.y < lv - 0.02 and pos.y > lv - 2.5
		if b is Dragon:
			_dragon_wind(b as Dragon)
			wet = wet and not (b as Dragon).is_flying()
		var was: bool = _was_wet.get(b, false)
		_was_wet[b] = wet
		if not wet:
			if was and b == player:
				WaterFX.drip(b, 4.0)
			continue
		var v := Vector3.ZERO
		if b is CharacterBody3D:
			v = (b as CharacterBody3D).velocity
		var spd := Vector2(v.x, v.z).length()
		var big := 1.6 if b is Dragon else (1.25 if b.is_in_group("horses") else 1.0)
		var t: float = _emit.get(b, 0.0) - dt
		if t <= 0.0:
			var at := Vector3(pos.x, lv, pos.z)
			if spd > 0.35:
				add_ripple(at + Vector3(v.x, 0, v.z) * 0.12, minf(0.55 + spd * 0.13, 1.3) * big)
				t = clampf(0.5 - spd * 0.07, 0.13, 0.45)
				if spd > 4.0 and b != player:
					WaterFX.spawn(get_parent(), at, "run", v, big)
			else:
				add_ripple(at, 0.3 * big)
				t = randf_range(1.1, 1.8)
		_emit[b] = t
	# limpa quem sumiu
	for k in _was_wet.keys():
		if not is_instance_valid(k):
			_was_wet.erase(k)
			_emit.erase(k)


## Dragão voando baixo sobre o rio: o vento das asas arrepia a água e levanta borrifo.
func _dragon_wind(d: Dragon) -> void:
	if d.gust < 0.2:
		return
	var lv := surface_at(d.global_position)
	if is_nan(lv) or d.global_position.y - lv > 14.0:
		return
	var a := randf() * TAU
	var r := randf_range(1.0, 7.0)
	var at := Vector3(d.global_position.x + cos(a) * r, lv, d.global_position.z + sin(a) * r)
	add_ripple(at, 0.6 + d.gust * 0.6)
	_spray_t -= 0.05
	if _spray_t <= 0.0:
		_spray_t = 0.35
		WaterFX.spawn(get_parent(), at, "spray", Vector3(cos(a), 0, sin(a)), d.gust)
