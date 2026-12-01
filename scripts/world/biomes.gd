class_name Biomes
extends RefCounted
## Consulta dos biomas no jogo (mapa de 4 m assado junto com o terreno):
## deserto, pântano, costa e "capim alto" (campos abertos onde nasce grama alta).

const MAP_PATH := "res://assets/textures/world/biome_map.res"
const WORLD := 2048.0
static var _map: Image


static func sample(x: float, z: float) -> Color:
	if _map == null:
		if not ResourceLoader.exists(MAP_PATH):
			return Color(0, 0, 0, 0)
		_map = load(MAP_PATH) as Image
	var n := _map.get_width()
	var fx := clampf((x + WORLD * 0.5) / WORLD * n - 0.5, 0.0, n - 1.001)
	var fz := clampf((z + WORLD * 0.5) / WORLD * n - 0.5, 0.0, n - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var a := _map.get_pixel(i, j).lerp(_map.get_pixel(i + 1, j), tx)
	var b := _map.get_pixel(i, j + 1).lerp(_map.get_pixel(i + 1, j + 1), tx)
	return a.lerp(b, tz)


static func desert(p: Vector3) -> float:
	return sample(p.x, p.z).r


static func swamp(p: Vector3) -> float:
	return sample(p.x, p.z).g


static func coast(p: Vector3) -> float:
	return sample(p.x, p.z).b


## Nome da região (para o clima e os sons).
static func region(p: Vector3) -> String:
	var c := sample(p.x, p.z)
	if c.r > 0.45:
		return "desert"
	if c.g > 0.45:
		return "swamp"
	if c.b > 0.6:
		return "coast"
	if p.y > 85.0:
		return "mountain"
	return "plains"


## Stream em loop (os .wav vêm sem marcação de loop).
static var _loops := {}


## Versão em loop de um som (feita uma vez e reaproveitada; o arquivo já vem carregado
## em segundo plano pelo Preloader, então isto não lê disco no meio do jogo).
static func loop_stream(name: String) -> AudioStream:
	if _loops.has(name):
		return _loops[name]
	var path := "res://assets/audio/sfx/%s.wav" % name
	var st := (Preloader.get_res(path) if Engine.get_main_loop() else load(path)) as AudioStreamWAV
	if st == null:
		return null
	st = st.duplicate() as AudioStreamWAV
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_end = int(st.get_length() * st.mix_rate)
	_loops[name] = st
	return st
