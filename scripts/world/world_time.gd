class_name WorldTime
extends Node3D
## Relógio do mundo e clima.
## - Dia de 24 min (1 min real = 1 h no jogo). O sol nasce ~5h30 e se põe ~18h30; no nascer e
##   no pôr o céu e a luz ficam alaranjados; de noite a luz principal vira a lua (azulada,
##   fraca), aparecem estrelas e as janelas/lampiões das vilas acendem.
## - Clima muda de tempos em tempos conforme a região onde o jogador está:
##   limpo, nublado, chuva, tempestade (raios e trovões), neblina, ventania, tempestade de areia
##   (deserto); chuva vira neve nas montanhas. O chão molha/seca devagar, a neve desce o morro,
##   o vento sacode árvores e grama (variáveis globais dos shaders).
## Leve: o céu é recalculado só a cada ~1,5 s; partículas presas à câmera, poucas no Baixo.

signal weather_changed(kind: String)

enum W { CLEAR, CLOUDY, RAIN, STORM, FOG, WINDY, SANDSTORM }
const NAMES := ["limpo", "nublado", "chuva", "tempestade", "neblina", "ventania", "tempestade de areia"]
const NOTICES := ["O céu abriu", "O céu fechou", "Começou a chover", "Tempestade chegando!", "A neblina baixou",
	"O vento apertou", "Tempestade de areia!"]

static var instance: WorldTime

@export var day_minutes := 24.0
@export var start_hour := 8.5

var hour := 8.5
var day := 1
var weather := W.CLEAR
## Intensidades atuais (vão até o alvo devagar)
var rain := 0.0
var storm := 0.0
var fog := 0.0
var wind := 0.0
var sand := 0.0
var cloud := 0.25
var wetness := 0.0
var snow := 0.0
var night := 0.0
var frozen := false          # testes/capturas: para o relógio

var _target := {}
var _next_change := 0.0
var _sky_tick := 0.0
var _sun: DirectionalLight3D
var _env: Environment
var _sky_mat: ShaderMaterial
var _precip: CPUParticles3D
var _splash: CPUParticles3D       # pingos estourando na água (gotinhas pulando)
var _water_lv := NAN
var _water_t := 0.0
var _snowfx: CPUParticles3D
var _sandfx: CPUParticles3D
var _leaves: CPUParticles3D
var _mist: CPUParticles3D
var _mist_mat: StandardMaterial3D
var _rain_mat: StandardMaterial3D
var _rain_snd: AudioStreamPlayer
var _wind_snd: AudioStreamPlayer
var _flash := 0.0
var _bolt_timer := 8.0
var _bolt: MeshInstance3D
var _lamp_tick := 0.0
var _player: Node3D
var _base_fog := 0.0024


func _ready() -> void:
	instance = self
	add_to_group("world_time")
	hour = start_hour
	var root := get_parent()
	_sun = root.get_node_or_null("Sun") as DirectionalLight3D
	var we := root.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we:
		_env = we.environment
		_base_fog = _env.fog_density
		if _env.sky:
			_sky_mat = _env.sky.sky_material as ShaderMaterial
			# o céu muda aos poucos (hora, nuvens, clima): o reflexo/luz ambiente do céu é
			# refeito em partes ao longo de vários quadros, não tudo de uma vez a cada mudança
			_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
			_env.sky.radiance_size = Sky.RADIANCE_SIZE_64
	_target = {"rain": 0.0, "storm": 0.0, "fog": 0.0, "wind": 0.0, "sand": 0.0, "cloud": 0.25}
	_next_change = randf_range(2.5, 5.0)
	_build_fx()
	_apply_light(0.0, true)


func _exit_tree() -> void:
	if instance == self:
		instance = null


## 0..24
func time_of_day() -> float:
	return hour


func is_night() -> bool:
	return night > 0.5


func clock_text() -> String:
	return "Dia %d · %02d:%02d" % [day, int(hour), int(fmod(hour, 1.0) * 60.0)]


func weather_name() -> String:
	if weather == W.RAIN and snow > 0.5:
		return "neve"
	return NAMES[weather]


## Direção do vento (gira devagar ao longo do dia): capas, cabelos, varais e roupas no varal.
func wind_dir() -> Vector3:
	var a := day * 1.7 + hour * 0.12
	return Vector3(cos(a), 0.0, sin(a))


## Força do vento de 0 a 1 (brisa leve sempre; ventania, tempestade e areia bem mais).
func wind_strength() -> float:
	return clampf(0.15 + wind * 0.6 + storm * 0.45 + sand * 0.5, 0.0, 1.0)


## Temperatura do ar (°C) num ponto: hora do dia, altitude, deserto (quente de dia, frio de
## noite), chuva, tempestade, vento, neve e nuvens.
func temperature_at(p: Vector3) -> float:
	var daylight := 0.5 - 0.5 * cos((hour - 3.0) / 24.0 * TAU)   # 0 às 3h, 1 às 15h
	var t := 17.0 + 13.0 * daylight    # clima tropical: 17 °C de madrugada, 30 °C à tarde
	var des := Biomes.desert(p)
	t += des * (12.0 * daylight - 6.0 * (1.0 - daylight))
	t -= clampf((p.y - 45.0) * 0.22, 0.0, 30.0)
	t -= Biomes.snowland(p) * 22.0   # terra da neve, no norte: abaixo de zero quase o dia todo
	t -= rain * 4.0 + storm * 3.0 + wind * 2.0 + snow * 6.0
	t -= cloud * 2.0 * daylight
	return t


## Temperatura da água (°C): segue a média do lugar e só um pouco o vaivém do dia (água tem
## inércia); riacho de serra é frio, rio de corredeira um pouco mais fresco, lagoa rasa esquenta.
func water_temperature_at(p: Vector3, water_type := "") -> float:
	var h0 := hour
	var air := temperature_at(p)
	hour = 9.0
	var mean := temperature_at(p)
	hour = h0
	var t := mean + (air - mean) * 0.25 + 1.0
	match water_type:
		"creek_cold":
			t = minf(t - 6.0, 17.0)
		"creek", "pool":
			t -= 2.0
		"lagoon", "swamp":
			t += 1.5
		"sea", "estuary":
			t = lerpf(t, 24.0, 0.6)
	return clampf(t, 2.0, 34.0)


## Muda o clima já (testes, eventos). kind = índice de W.
func set_weather(kind: int, instant := false) -> void:
	weather = kind
	match kind:
		W.CLEAR:
			_target = {"rain": 0.0, "storm": 0.0, "fog": 0.0, "wind": 0.15, "sand": 0.0, "cloud": 0.22}
		W.CLOUDY:
			_target = {"rain": 0.0, "storm": 0.0, "fog": 0.1, "wind": 0.3, "sand": 0.0, "cloud": 0.72}
		W.RAIN:
			_target = {"rain": 0.55, "storm": 0.25, "fog": 0.25, "wind": 0.35, "sand": 0.0, "cloud": 0.9}
		W.STORM:
			_target = {"rain": 1.0, "storm": 1.0, "fog": 0.35, "wind": 0.9, "sand": 0.0, "cloud": 0.97}
		W.FOG:
			_target = {"rain": 0.0, "storm": 0.0, "fog": 1.0, "wind": 0.05, "sand": 0.0, "cloud": 0.6}
		W.WINDY:
			_target = {"rain": 0.0, "storm": 0.0, "fog": 0.05, "wind": 1.0, "sand": 0.0, "cloud": 0.5}
		W.SANDSTORM:
			_target = {"rain": 0.0, "storm": 0.0, "fog": 0.0, "wind": 1.0, "sand": 1.0, "cloud": 0.55}
	if instant:
		rain = _target["rain"]
		storm = _target["storm"]
		fog = _target["fog"]
		wind = _target["wind"]
		sand = _target["sand"]
		cloud = _target["cloud"]
	weather_changed.emit(NAMES[kind])


func _pick_weather() -> void:
	var region := "plains"
	if _player:
		region = Biomes.region(_player.global_position)
	var table: Array = {
		"plains": [[W.CLEAR, 40], [W.CLOUDY, 20], [W.RAIN, 16], [W.STORM, 8], [W.FOG, 9], [W.WINDY, 7]],
		"mountain": [[W.CLEAR, 30], [W.CLOUDY, 20], [W.RAIN, 22], [W.STORM, 8], [W.FOG, 10], [W.WINDY, 10]],
		"swamp": [[W.CLEAR, 15], [W.CLOUDY, 20], [W.RAIN, 22], [W.STORM, 6], [W.FOG, 37]],
		"coast": [[W.CLEAR, 35], [W.CLOUDY, 20], [W.RAIN, 15], [W.STORM, 12], [W.FOG, 8], [W.WINDY, 10]],
		"desert": [[W.CLEAR, 55], [W.WINDY, 18], [W.SANDSTORM, 22], [W.CLOUDY, 5]],
		# na neve quase sempre neva (chuva lá é neve; tempestade é nevasca)
		"snow": [[W.RAIN, 42], [W.CLOUDY, 22], [W.STORM, 10], [W.FOG, 12], [W.CLEAR, 14]],
	}[region]
	var total := 0
	for e in table:
		total += int(e[1])
	var r := randi_range(1, total)
	for e in table:
		r -= int(e[1])
		if r <= 0:
			if int(e[0]) != weather:
				set_weather(int(e[0]))
				var snowy := snow > 0.5 or region == "snow"
				var msg: String = NOTICES[int(e[0])]
				if snowy and int(e[0]) == W.RAIN:
					msg = "Começou a nevar"
				elif snowy and int(e[0]) == W.STORM:
					msg = "Nevasca chegando!"
				Events.notify.emit(msg)
			break


func _process(delta: float) -> void:
	Prof.begin(&"world_time")
	_process_impl(delta)
	Prof.end(&"world_time")


func _process_impl(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if not frozen:
		hour += delta * 24.0 / (day_minutes * 60.0)
		if hour >= 24.0:
			hour -= 24.0
			day += 1
		_next_change -= delta * 24.0 / (day_minutes * 60.0)
		if _next_change <= 0.0:
			_next_change = randf_range(3.0, 8.0)
			_pick_weather()
	# intensidades indo para o alvo (uns 20 s de transição)
	var k := 1.0 - exp(-delta * 0.12)
	rain = lerpf(rain, _target["rain"], k)
	storm = lerpf(storm, _target["storm"], k)
	fog = lerpf(fog, _target["fog"], k)
	wind = lerpf(wind, _target["wind"], k)
	sand = lerpf(sand, _target["sand"], k)
	cloud = lerpf(cloud, _target["cloud"], k)
	# fora do deserto não há areia voando; no deserto não chove
	var in_desert := _player != null and Biomes.desert(_player.global_position) > 0.4
	# tempestade de areia só existe no deserto: saindo dele vira ventania
	if weather == W.SANDSTORM and _player != null and Biomes.desert(_player.global_position) < 0.15:
		set_weather(W.WINDY)
	var sand_k := sand if in_desert else 0.0
	var snowland := Biomes.snowland(_player.global_position) if _player != null else 0.0
	var high := _player != null and (_player.global_position.y > 95.0 or snowland > 0.35)
	var target_snow := 1.0 if (rain > 0.1 and high) else 0.0
	# chegou na terra da neve com o tempo virando: a troca do clima vem antes da hora
	if snowland > 0.45 and _region_was != "snow":
		_next_change = minf(_next_change, 0.3)
	_region_was = "snow" if snowland > 0.45 else ""
	snow = move_toward(snow, target_snow, delta * (0.25 if snowland > 0.35 else 0.05))
	wetness = move_toward(wetness, rain * (0.0 if in_desert else 1.0) * (1.0 - snow * 0.8), delta * (0.02 if rain > wetness else 0.006))
	RenderingServer.global_shader_parameter_set("wetness", wetness)
	RenderingServer.global_shader_parameter_set("rain_amount", clampf(rain, 0.0, 1.0) if snow <= 0.2 else 0.0)
	RenderingServer.global_shader_parameter_set("snow_cover", maxf(snow, 0.0) * 0.8)
	RenderingServer.global_shader_parameter_set("weather_wind", wind)
	RenderingServer.global_shader_parameter_set("wind_dir", wind_dir())
	RenderingServer.global_shader_parameter_set("wind_strength", wind_strength())
	RenderingServer.global_shader_parameter_set("night", night)
	_update_fx(delta, in_desert, high, sand_k)
	_lightning(delta)
	_sky_tick -= delta
	_apply_light(delta, _sky_tick <= 0.0)
	if _sky_tick <= 0.0:
		_sky_tick = 1.5
	_lamp_tick -= delta
	if _lamp_tick <= 0.0:
		_lamp_tick = 1.0
		_update_lamps()


## Sol/lua, cor da luz, céu, névoa e luz ambiente conforme a hora e o clima.
func _apply_light(_delta: float, update_sky: bool) -> void:
	Prof.begin(&"world_time.apply_light")
	_apply_light_x(_delta, update_sky)
	Prof.end(&"world_time.apply_light")


func _apply_light_x(_delta: float, update_sky: bool) -> void:
	# altura do sol: -1 (meia-noite) .. 1 (meio-dia)
	var sun_h := sin((hour - 6.0) / 12.0 * PI)
	night = clampf(smoothstep(0.05, -0.18, sun_h), 0.0, 1.0)
	var twilight := clampf(1.0 - absf(sun_h) / 0.32, 0.0, 1.0)
	var overcast := clampf((cloud - 0.4) / 0.55, 0.0, 1.0)
	if _sun:
		var day_light := sun_h > -0.08
		var elev: float
		var az: float
		if day_light:
			elev = rad_to_deg(asin(clampf(sun_h, -0.1, 1.0))) * 0.9
			az = lerpf(-100.0, 100.0, clampf((hour - 5.5) / 13.0, 0.0, 1.0))
		else:
			# lua cruzando o céu de noite
			var mh := sin((hour - 18.0 + (24.0 if hour < 6.0 else 0.0)) / 12.0 * PI)
			elev = 20.0 + 45.0 * maxf(mh, 0.0)
			az = lerpf(-80.0, 80.0, clampf((hour - 18.0 + (24.0 if hour < 6.0 else 0.0)) / 12.0, 0.0, 1.0))
		# o sol anda ~0,25°/s: girar a luz a cada quadro faz as sombras "nadarem" o tempo todo.
		# Só gira quando juntou um passinho (imperceptível) ou num salto de hora (dormir, teste).
		var want := Vector3(-maxf(elev, 4.0), az - 35.0, 0.0)
		var cur := _sun.rotation_degrees
		if absf(want.x - cur.x) > 0.6 or absf(angle_difference(deg_to_rad(want.y), deg_to_rad(cur.y))) > deg_to_rad(0.6) \
				or _sun_snap:
			_sun.rotation_degrees = want
			_sun_snap = false
		var day_col := Color(1.0, 0.94, 0.84).lerp(Color(1.0, 0.62, 0.36), twilight * (1.0 - night))
		var col := day_col.lerp(Color(0.55, 0.65, 0.95), night)
		var energy := lerpf(1.45, 0.22, night) * lerpf(1.0, 0.75, twilight * (1.0 - night))
		energy *= 1.0 - overcast * 0.55 - fog * 0.2
		energy += _flash * 2.5
		_sun.light_color = col.lerp(Color(0.85, 0.9, 1.0), _flash)
		_sun.light_energy = maxf(energy, 0.08)
	if _env:
		var amb := lerpf(0.9, 0.26, night) * (1.0 - overcast * 0.25) + _flash * 0.8
		_env.ambient_light_energy = amb
		var fog_day := Color(0.66, 0.72, 0.8).lerp(Color(0.92, 0.66, 0.5), twilight * 0.6 * (1.0 - night))
		var fog_col := fog_day.lerp(Color(0.08, 0.1, 0.16), night)
		fog_col = fog_col.lerp(Color(0.55, 0.58, 0.6), overcast * 0.5 * (1.0 - night))
		# amanhecer/entardecer: a névoa acompanha o céu, que ainda está com pouca luz (antes ficava
		# um véu claro, rosado, por cima de tudo às 6 h)
		fog_col = fog_col.darkened(0.4 * twilight * (1.0 - night))
		var in_desert := _player != null and Biomes.desert(_player.global_position) > 0.4
		var sand_k := sand if in_desert else 0.0
		fog_col = fog_col.lerp(Color(0.78, 0.6, 0.4), sand_k * 0.85)
		_env.fog_light_color = fog_col
		# névoa rasteira e chuva não têm luz própria: escurecem com a noite (antes brilhavam
		# cinza-claro no escuro, cobrindo a tela)
		var lit := clampf(lerpf(1.0, 0.16, night) * (1.0 - overcast * 0.3) + _flash * 0.6, 0.0, 1.0)
		if _mist_mat:
			var mc := Color(0.85, 0.88, 0.9).lerp(fog_col, 0.35 + 0.6 * night)
			_mist_mat.albedo_color = Color(mc.r, mc.g, mc.b, 0.07)
		if _rain_mat:
			var rc := Color(0.75, 0.8, 0.88) * lit
			_rain_mat.albedo_color = Color(rc.r, rc.g, rc.b, lerpf(0.45, 0.3, night))
		var swamp_mist := 0.0
		if _player:
			swamp_mist = Biomes.swamp(_player.global_position) * 0.6
			# neblina sobre rios e lagos ao amanhecer (água mais quente que o ar da madrugada)
			swamp_mist = maxf(swamp_mist, _water_mist())
		var density := _base_fog * (1.0 + fog * 3.2 + rain * 1.2 + storm * 1.0 + swamp_mist * 1.6) + sand_k * 0.016
		# dentro de casa não tem neblina de chuva/tempestade (ficava um véu cinza lá dentro)
		_indoor_k = move_toward(_indoor_k, 1.0 if _roof else 0.0, _delta * 1.5)
		density *= lerpf(1.0, 0.25, _indoor_k)
		_env.fog_density = density
	if update_sky and _sky_mat:
		var zen := Color(0.24, 0.39, 0.62).lerp(Color(0.02, 0.035, 0.08), night)
		var hor := Color(0.68, 0.74, 0.8).lerp(Color(0.08, 0.1, 0.17), night)
		zen = zen.lerp(Color(0.38, 0.4, 0.44), overcast * 0.7 * (1.0 - night))
		hor = hor.lerp(Color(0.6, 0.62, 0.64), overcast * 0.6 * (1.0 - night))
		_sky_mat.set_shader_parameter("zenith", zen)
		_sky_mat.set_shader_parameter("horizon", hor)
		# a água reflete estas cores (já em luz linear, como o céu desenha)
		var zl := zen.srgb_to_linear()
		var hl := hor.srgb_to_linear()
		RenderingServer.global_shader_parameter_set("sky_zenith_col", Vector3(zl.r, zl.g, zl.b))
		RenderingServer.global_shader_parameter_set("sky_horizon_col", Vector3(hl.r, hl.g, hl.b))
		_sky_mat.set_shader_parameter("night", night)
		_sky_mat.set_shader_parameter("sunset", twilight * (1.0 - overcast * 0.7))
		_sky_mat.set_shader_parameter("storm", clampf(storm * 0.8 + overcast * 0.3, 0.0, 1.0))
		_sky_mat.set_shader_parameter("cloud_cover", clampf(cloud, 0.1, 0.95))
		_sky_mat.set_shader_parameter("cloud_lit", Color(1.0, 0.97, 0.92).lerp(Color(0.12, 0.13, 0.17), night))
		_sky_mat.set_shader_parameter("cloud_dark", Color(0.52, 0.56, 0.62).lerp(Color(0.05, 0.06, 0.08), night).darkened(storm * 0.4))
		_sky_mat.set_shader_parameter("cloud_shift", fmod(hour * 0.03 + day * 0.7, 10.0))
		_sky_mat.set_shader_parameter("flash", _flash)


# ---------------------------------------------------------------- partículas e som

const RAIN_SPEED := 14.5
const RAIN_LIFE := 0.9


## Nível da água mais perto de `p` (procura num raio de ~12 m); NAN se não tiver água.
func _near_water_level(p: Vector3) -> float:
	if Waters.depth_at(p.x, p.z) > 0.15:
		var lv0 := Waters.level_at(p)
		if not is_nan(lv0):
			return lv0
	for r in [6.0, 12.0, 18.0]:
		for i in 8:
			var a := TAU * i / 8.0
			var q: Vector3 = p + Vector3(cos(a), 0.0, sin(a)) * r
			if Waters.depth_at(q.x, q.z) > 0.15:
				var lv := Waters.level_at(q)
				if not is_nan(lv):
					return lv
	return NAN


func _drop_material(color: Color, billboard_y: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if billboard_y else BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = color
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0) if not billboard_y else Vector2(0.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = g
	m.albedo_texture = tex
	return m


func _emitter(mesh_size: Vector2, mat: Material, amount: int, life: float, box: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = mesh_size
	q.material = mat
	p.mesh = q
	p.amount = amount
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.local_coords = false
	p.emitting = false
	add_child(p)
	return p


func _build_fx() -> void:
	var q: int = GameSettings.quality
	var scale: float = [0.35, 0.65, 1.0, 1.0][q]
	_rain_mat = _drop_material(Color(0.75, 0.8, 0.88, 0.45), true)
	_precip = _emitter(Vector2(0.02, 0.7), _rain_mat, int(900 * scale), 0.9,
		Vector3(16, 1, 16))
	_precip.direction = Vector3(0, -1, 0)
	_precip.spread = 4.0
	# velocidade fixa: a gota percorre sempre os mesmos 13 m e some EXATAMENTE na superfície da
	# água (o emissor fica 13 m acima do nível quando a câmera está perto de rio/lago)
	_precip.initial_velocity_min = RAIN_SPEED
	_precip.initial_velocity_max = RAIN_SPEED
	_precip.emission_box_extents = Vector3(16, 0.05, 16)
	_precip.gravity = Vector3.ZERO
	# respingo: 2-3 gotinhas pulando onde a gota bate na água
	var sm := _drop_material(Color(0.85, 0.9, 0.95, 0.75), false)
	_splash = _emitter(Vector2(0.025, 0.06), sm, int(260 * scale), 0.3, Vector3(13, 0.02, 13))
	_splash.direction = Vector3.UP
	_splash.spread = 28.0
	_splash.initial_velocity_min = 0.9
	_splash.initial_velocity_max = 1.7
	_splash.gravity = Vector3(0, -9.8, 0)
	_splash.scale_amount_min = 0.6
	_splash.scale_amount_max = 1.3
	_snowfx = _emitter(Vector2(0.06, 0.06), _drop_material(Color(1, 1, 1, 0.9), false), int(700 * scale), 6.0,
		Vector3(18, 1, 18))
	_snowfx.direction = Vector3(0.3, -1, 0.1)
	_snowfx.spread = 25.0
	_snowfx.initial_velocity_min = 1.2
	_snowfx.initial_velocity_max = 2.0
	_snowfx.gravity = Vector3.ZERO
	_sandfx = _emitter(Vector2(3.5, 3.5), _drop_material(Color(0.85, 0.66, 0.42, 0.16), false), int(120 * scale), 3.0,
		Vector3(22, 2.5, 22))
	_sandfx.direction = Vector3(1, 0.05, 0.3)
	_sandfx.spread = 12.0
	_sandfx.initial_velocity_min = 9.0
	_sandfx.initial_velocity_max = 15.0
	_sandfx.gravity = Vector3.ZERO
	_sandfx.scale_amount_min = 0.6
	_sandfx.scale_amount_max = 2.0
	_leaves = _emitter(Vector2(0.1, 0.07), _drop_material(Color(0.42, 0.36, 0.14, 0.95), false), int(60 * scale), 4.0,
		Vector3(14, 4, 14))
	_leaves.direction = Vector3(1, 0.2, 0.4)
	_leaves.spread = 35.0
	_leaves.initial_velocity_min = 4.0
	_leaves.initial_velocity_max = 8.0
	_leaves.gravity = Vector3(0, -0.8, 0)
	_leaves.angular_velocity_min = -360.0
	_leaves.angular_velocity_max = 360.0
	# bancos de névoa rente ao chão (neblina, pântano, amanhecer)
	_mist_mat = _drop_material(Color(0.85, 0.88, 0.9, 0.07), false)
	# some perto da câmera: um banco de névoa colado na lente vira uma parede cinza
	_mist_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	_mist_mat.distance_fade_min_distance = 2.0
	_mist_mat.distance_fade_max_distance = 9.0
	_mist = _emitter(Vector2(12, 7), _mist_mat, int(28 * scale) + 6, 14.0,
		Vector3(40, 1.2, 40))
	_mist.direction = Vector3(1, 0, 0.2)
	_mist.spread = 40.0
	_mist.initial_velocity_min = 0.3
	_mist.initial_velocity_max = 0.9
	_mist.gravity = Vector3.ZERO
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.25, Color(1, 1, 1, 1))
	fade.add_point(0.75, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	_mist.color_ramp = fade
	_sandfx.color_ramp = fade
	_rain_snd = AudioStreamPlayer.new()
	_rain_snd.stream = Biomes.loop_stream("rain_heavy_loop")
	_rain_snd.volume_db = -60.0
	add_child(_rain_snd)
	_wind_snd = AudioStreamPlayer.new()
	_wind_snd.stream = Biomes.loop_stream("wind_strong_loop")
	_wind_snd.volume_db = -60.0
	add_child(_wind_snd)
	_bolt = MeshInstance3D.new()
	_bolt.name = "Bolt"
	_bolt.visible = false
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(0.85, 0.9, 1.0)
	bm.emission_enabled = true
	bm.emission = Color(0.8, 0.88, 1.0)
	bm.emission_energy_multiplier = 6.0
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bolt.material_override = bm
	add_child(_bolt)


var _warming := false


## Liga todos os efeitos por alguns quadros na tela de carregamento (compila os shaders antes).
func warmup_fx(on: bool) -> void:
	_warming = on
	var cam := get_viewport().get_camera_3d()
	for p: CPUParticles3D in [_precip, _snowfx, _sandfx, _leaves, _mist]:
		p.emitting = on
		if on:
			p.visible = true
		if on and cam:
			p.global_position = cam.global_transform * Vector3(0, 0, -6)
	_bolt.visible = on
	if on and cam:
		_bolt.global_position = cam.global_transform * Vector3(2, 0, -12)


func _update_fx(delta: float, in_desert: bool, _high: bool, sand_k: float) -> void:
	if _warming:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var indoor := _player != null and _player.global_position.y < -50.0   # dentro de caverna
	# dentro de casa/taverna (ou com o jogador E a câmera debaixo de telhado): a chuva é gerada em
	# volta da câmera e atravessaria o telhado — desliga e só se ouve abafada lá fora
	var roofed := _roofed(cp, delta)
	var r := 0.0 if (indoor or in_desert or roofed) else rain
	# nível da água perto (se tiver): a chuva termina nela e estoura em respingos
	_water_t -= delta
	if _water_t <= 0.0:
		_water_t = 0.4
		_water_lv = _near_water_level(cp + cam.global_basis.z * -4.0)
	var ahead := cp + cam.global_basis.z * -6.0
	var raining := r * (1.0 - snow) > 0.05
	if not is_nan(_water_lv) and cp.y - _water_lv < 9.0:
		_precip.global_position = Vector3(ahead.x, _water_lv + RAIN_SPEED * RAIN_LIFE, ahead.z)
	else:
		_precip.global_position = cp + Vector3(0, 9, 0) + cam.global_basis.z * -6.0
	_precip.emitting = raining
	_splash.emitting = raining and not is_nan(_water_lv) and cp.y - _water_lv < 9.0
	if _splash.emitting:
		var sp := cp + cam.global_basis.z * -9.0
		_splash.global_position = Vector3(sp.x, _water_lv + 0.02, sp.z)
	_precip.direction = Vector3(wind * 0.25, -1, 0.05).normalized()
	_snowfx.global_position = cp + Vector3(0, 7, 0) + cam.global_basis.z * -6.0
	_snowfx.emitting = r * snow > 0.05
	_sandfx.global_position = cp + Vector3(-10, 0.5, 0)
	_sandfx.emitting = sand_k > 0.15 and not indoor and not roofed
	var forest_wind := wind > 0.6 and not in_desert and not indoor and not roofed
	_leaves.global_position = cp + Vector3(-6, 1, 0)
	_leaves.emitting = forest_wind
	var mist_k := 0.0
	if _player and not indoor and not roofed:
		mist_k = maxf(fog, Biomes.swamp(_player.global_position))
		var dawn := clampf(1.0 - absf(hour - 6.3) / 1.2, 0.0, 1.0)
		mist_k = maxf(mist_k, dawn * 0.7)
		mist_k = maxf(mist_k, _water_mist() * 1.4)
	_mist.global_position = Vector3(cp.x, (_player.global_position.y if _player else cp.y) + 0.6, cp.z)
	_mist.emitting = mist_k > 0.3
	# as partículas acompanham a câmera e vivem 14 s: sem esconder, a névoa de fora entrava
	# junto em casa/caverna e virava um véu cinza claro lá dentro (pior à noite na tempestade)
	var sheltered := indoor or roofed
	_mist.visible = not sheltered
	_precip.visible = not sheltered
	_snowfx.visible = not sheltered
	_sandfx.visible = not sheltered
	if sheltered and _was_sheltered == false:
		_mist.restart()
		_mist.emitting = false
	_was_sheltered = sheltered
	# sons
	var heard := r if not roofed else (0.0 if (indoor or in_desert) else rain * 0.35)
	var rain_db := linear_to_db(maxf(heard * (1.0 - snow * 0.8), 0.0001)) - 4.0
	_rain_snd.volume_db = lerpf(_rain_snd.volume_db, rain_db, 1.0 - exp(-delta * 2.0))
	if not _rain_snd.playing and rain_db > -50.0:
		_rain_snd.play()
	var w := 0.0 if indoor else maxf(wind - 0.35, 0.0) / 0.65 * (0.3 if roofed else 1.0)
	if _player and _player.global_position.y > 80.0 and not indoor:
		w = maxf(w, 0.45)   # vento no alto da montanha
	var wind_db := linear_to_db(maxf(w, 0.0001)) - 6.0
	_wind_snd.volume_db = lerpf(_wind_snd.volume_db, wind_db, 1.0 - exp(-delta * 1.5))
	if not _wind_snd.playing and wind_db > -50.0:
		_wind_snd.play()


var _region_was := ""
var _was_sheltered := false
var _roof_t := 0.0
var _indoor_k := 0.0
var _sun_snap := true
var _roof := false
var _roof_cam := false


## O jogador está num lugar fechado? Zona interna (taverna, casas) ou, fora delas, jogador e
## câmera debaixo de telhado ao mesmo tempo (debaixo de uma banca a câmera fica fora: chuva segue).
## Raio para cima 5x por segundo.
func is_roofed() -> bool:
	return _roof


func _roofed(cp: Vector3, delta: float) -> bool:
	if _player == null:
		return false
	if _player.get_meta("indoor", false):
		_roof = true
		return true
	_roof_t -= delta
	if _roof_t <= 0.0:
		_roof_t = 0.2
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(cp, cp + Vector3.UP * 14.0, 1)
		_roof_cam = not space.intersect_ray(q).is_empty()
		var bc := _player.get_node_or_null("BodyCondition")
		var p_roof := bc != null and bool(bc.get("sheltered"))
		_roof = _roof_cam and p_roof
	return _roof


## Raios na tempestade: clarão no céu e na luz, um risco de luz ao longe e o trovão depois
## (mais demorado quanto mais longe).
func _lightning(delta: float) -> void:
	if _warming:
		return
	_flash = maxf(_flash - delta * 5.0, 0.0)
	if _bolt.visible and _flash < 0.2:
		_bolt.visible = false
	if storm < 0.6 or (_player and _player.global_position.y < -50.0):
		return
	_bolt_timer -= delta
	if _bolt_timer > 0.0:
		return
	_bolt_timer = randf_range(7.0, 22.0)
	strike()


func strike() -> void:
	_flash = 1.0
	var cam := get_viewport().get_camera_3d()
	var dist := randf_range(250.0, 650.0)
	if cam:
		var a := randf() * TAU
		var base := cam.global_position + Vector3(cos(a), 0, sin(a)) * dist
		_bolt.mesh = _bolt_mesh(base, base + Vector3(randf_range(-40, 40), 260, randf_range(-40, 40)))
		_bolt.visible = true
	get_tree().create_timer(0.12, false).timeout.connect(func() -> void: _flash = 0.8)
	var delay := dist / 343.0
	get_tree().create_timer(delay, false).timeout.connect(func() -> void:
		Sfx.play_2d(StringName("thunder_%d" % randi_range(0, 2)), linear_to_db(clampf(500.0 / dist, 0.4, 1.0)) - 2.0))
	_sky_tick = 0.0


func _bolt_mesh(a: Vector3, b: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [a]
	var n := 14
	for i in range(1, n):
		var t := float(i) / n
		pts.append(a.lerp(b, t) + Vector3(randf_range(-8, 8), 0, randf_range(-8, 8)))
	pts.append(b)
	var cam := get_viewport().get_camera_3d()
	for i in pts.size() - 1:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var side := (p1 - p0).cross((cam.global_position - p0) if cam else Vector3.FORWARD).normalized() * 0.9
		for v in [p0 - side, p0 + side, p1 + side, p0 - side, p1 + side, p1 - side]:
			st.add_vertex(v)
	return st.commit()


# ---------------------------------------------------------------- luzes da noite

## Lampiões e tochas das vilas: a chama sempre aparece de noite; luz de verdade só nos mais
## perto do jogador (no máximo 6 acesas: no celular cada luz custa).
func _update_lamps() -> void:
	Prof.begin(&"world_time.update_lamps")
	_update_lamps_x()
	Prof.end(&"world_time.update_lamps")


func _update_lamps_x() -> void:
	var lamps := get_tree().get_nodes_in_group("night_lamps")
	if lamps.is_empty():
		return
	var on := night > 0.35 or storm > 0.7
	var p := _player.global_position if _player else Vector3.ZERO
	var near: Array = []
	for l in lamps:
		var n3 := l as Node3D
		var d := n3.global_position.distance_squared_to(p)
		if on and d < 70.0 * 70.0:
			near.append([d, n3])
		n3.set("lit", on)
		var light := n3.get_node_or_null("Light") as OmniLight3D
		if light:
			light.visible = false
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in mini(near.size(), 6):
		var light := (near[i][1] as Node3D).get_node_or_null("Light") as OmniLight3D
		if light:
			light.visible = true


var _wm_t := 0.0
var _wm := 0.0


## Neblina da água: de madrugada até umas 8h30, mais forte perto de rio/lago, mais fraca com vento.
func _water_mist() -> float:
	var now := Time.get_ticks_msec() * 0.001
	if now - _wm_t < 1.0 or _player == null:
		return _wm
	_wm_t = now
	var k := clampf(1.0 - absf(hour - 6.0) / 2.5, 0.0, 1.0) * (1.0 - wind * 0.7) * (1.0 - rain * 0.5)
	if k <= 0.0:
		_wm = 0.0
		return 0.0
	var p := _player.global_position
	var wet := 0
	for o: Vector2 in [Vector2.ZERO, Vector2(14, 0), Vector2(-14, 0), Vector2(0, 14), Vector2(0, -14)]:
		if Waters.depth_at(p.x + o.x, p.z + o.y) > 0.3:
			wet += 1
	_wm = k * clampf(wet / 3.0, 0.0, 1.0) * 0.8
	return _wm

