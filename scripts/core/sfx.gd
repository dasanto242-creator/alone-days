extends Node
## Sons do jogo (autoload "Sfx").
## Todos os efeitos são próprios, sintetizados por tools/audio/make_sounds.py.
##   Sfx.play_3d(&"sword_hit", posição)    -> som no mundo (some com a distância)
##   Sfx.play_2d(&"ui_click")              -> som de interface
## Nomes com variações (step_grass_0..3, step_hard_0..3) são sorteados automaticamente.
## Um conjunto fixo de tocadores é reaproveitado: nada é criado durante o jogo.

const DIR := "res://assets/audio/sfx/"
const NAMES := ["skeleton_hurt_0", "skeleton_hurt_1", "skeleton_hurt_2", "golem_hurt_0", "golem_hurt_1",
	"crawler_hurt_0", "crawler_hurt_1", "monster_death", "step_grass_0", "step_grass_1", "step_grass_2", "step_grass_3",
	"step_hard_0", "step_hard_1", "step_hard_2", "step_hard_3",
	"swing", "hit_flesh", "wood_knock", "axe_chop", "tree_crack",
	"tree_fall", "player_hurt", "player_effort", "land", "climb_scrape", "eat", "drink", "pickup",
	"bag", "door", "ui_click", "fire_loop", "fire_ignite", "fire_log",
	"dragon_flap", "dragon_wind", "dragon_roar", "dragon_step", "sword_swing", "sword_hit", "shield_block", "parry",
	"sword_draw", "hoof", "horse_snort", "horse_neigh", "whistle", "bow_draw", "bow_release", "arrow_hit_wood",
	"arrow_hit_flesh", "water_splash", "step_water_0", "step_water_1", "step_water_2", "river_loop", "bird_0",
	"bird_1", "bird_2", "dragon_gust", "tree_creak", "arrow_water", "splash_big",
	"step_sand_0", "step_sand_1", "step_sand_2", "step_sand_3", "step_snow_0", "step_snow_1", "step_snow_2",
	"step_snow_3", "step_wood_0", "step_wood_1", "step_wood_2", "step_wood_3", "step_mud_0", "step_mud_1",
	"step_mud_2", "step_mud_3", "church_bell", "coin", "pour", "chair", "mug_down", "plate_down", "sweep",
	"dog_bark_0", "dog_bark_1", "cat_meow", "snore", "breath_cold", "cloth_flap", "crowd_laugh", "cheers",
	"hammer_nail", "door_creak", "knife_cut", "hide_tear", "meat_drop", "sizzle_loop",
	"fire_big_loop", "door_smash", "gallop_many_loop", "wind_soft_loop", "heartbeat", "rooster",
	"pot_break", "prop_tumble", "rustle_0", "rustle_1", "rustle_2", "body_fall",
	"engine_loop", "car_door", "car_crash", "tire_skid", "whoosh", "reel_drag", "reel_crank", "bell", "snap",
	"fish_flop", "cooler_lid", "ice_pour", "horn", "seagull",
	"truck_idle_loop", "truck_mid_loop", "truck_high_loop", "truck_turbo_loop", "truck_turbo_blow", "truck_start",
	"truck_stop", "truck_gear", "truck_gravel_loop", "truck_road_loop", "truck_mud_loop", "truck_sand_loop",
	"truck_water_loop", "truck_wind_loop", "truck_thump", "truck_door_close", "truck_door_open", "truck_tailgate",
	"truck_hood"]
## Distância máxima em que cada som ainda é ouvido (m). Padrão: 30.
const RANGE := {&"truck_start": 45.0, &"truck_stop": 35.0, &"truck_door_close": 35.0, &"truck_tailgate": 40.0,
	&"truck_thump": 40.0, &"tree_fall": 70.0, &"tree_crack": 50.0, &"hoof": 45.0,
	&"step_grass": 14.0, &"step_hard": 16.0, &"axe_chop": 40.0, &"sword_hit": 40.0, &"shield_block": 40.0,
	&"dragon_roar": 160.0, &"dragon_flap": 70.0, &"dragon_step": 35.0, &"horse_neigh": 90.0, &"whistle": 120.0,
	&"step_sand": 13.0, &"step_snow": 14.0, &"step_wood": 16.0, &"step_mud": 13.0, &"church_bell": 260.0,
	&"parry": 40.0, &"bird": 45.0, &"dog_bark": 45.0, &"crowd_laugh": 28.0, &"cheers": 24.0, &"snore": 9.0,
	&"breath_cold": 6.0, &"coin": 12.0, &"pour": 12.0, &"chair": 14.0, &"cat_meow": 20.0, &"dragon_gust": 90.0, &"tree_creak": 40.0, &"river_loop": 22.0,
	&"rustle": 12.0, &"pot_break": 26.0, &"prop_tumble": 20.0, &"body_fall": 16.0, &"rooster": 60.0,
	&"car_door": 30.0, &"car_crash": 60.0, &"whoosh": 14.0, &"reel_drag": 18.0, &"bell": 24.0, &"snap": 18.0,
	&"horn": 120.0, &"seagull": 80.0}
const POOL_SIZE := 16

var _streams := {}       # nome -> AudioStream
var _variants := {}      # base -> [nomes]
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0
var _ui: AudioStreamPlayer
var _ambient: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES:
		var path: String = DIR + n + ".wav"
		if not ResourceLoader.exists(path):
			continue
		_streams[StringName(n)] = load(path)
		var parts := (n as String).rsplit("_", true, 1)
		if parts.size() == 2 and parts[1].is_valid_int():
			var base := StringName(parts[0])
			if not _variants.has(base):
				_variants[base] = []
			_variants[base].append(StringName(n))
	for i in POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.unit_size = 4.0
		p.max_polyphony = 1
		add_child(p)
		_pool.append(p)
	_ui = AudioStreamPlayer.new()
	add_child(_ui)
	# eco de sala (taverna, casas): ligado quando o jogador entra num lugar fechado
	var rv := AudioEffectReverb.new()
	rv.room_size = 0.32
	rv.damping = 0.65
	rv.wet = 0.16
	rv.dry = 1.0
	rv.spread = 0.6
	AudioServer.add_bus_effect(0, rv)
	_reverb_idx = AudioServer.get_bus_effect_count(0) - 1
	AudioServer.set_bus_effect_enabled(0, _reverb_idx, false)
	_start_ambient()


var _reverb_idx := -1


func set_indoor(on: bool) -> void:
	if _reverb_idx >= 0:
		AudioServer.set_bus_effect_enabled(0, _reverb_idx, on)


func play_3d(sound: StringName, at: Vector3, volume_db := 0.0, pitch_jitter := 0.07) -> void:
	var stream := _pick(sound)
	if stream == null or not is_inside_tree():
		return
	var p := _free_player()
	p.stream = stream
	p.global_position = at
	p.volume_db = volume_db
	p.max_distance = RANGE.get(_base(sound), 30.0)
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


## Toca com um tom exato (sem sorteio): motor, partida, câmbio, guizo...
func play_3d_pitch(sound: StringName, at: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	var stream := _pick(sound)
	if stream == null or not is_inside_tree():
		return
	var p := _free_player()
	p.stream = stream
	p.global_position = at
	p.volume_db = volume_db
	p.max_distance = RANGE.get(_base(sound), 30.0)
	p.pitch_scale = pitch
	p.play()


func play_2d(sound: StringName, volume_db := 0.0) -> void:
	var stream := _pick(sound)
	if stream == null:
		return
	_ui.stream = stream
	_ui.volume_db = volume_db
	_ui.play()


func stream(sound: StringName) -> AudioStream:
	return _pick(sound)


func has_sound(sound: StringName) -> bool:
	return _pick(sound) != null


func _pick(sound: StringName) -> AudioStream:
	if _streams.has(sound):
		return _streams[sound]
	if _variants.has(sound):
		return _streams[(_variants[sound] as Array).pick_random()]
	return null


func _base(sound: StringName) -> StringName:
	return sound if not _streams.has(sound) else StringName(String(sound).rstrip("0123456789").trim_suffix("_"))


## Pega um tocador livre; se todos estiverem tocando, reaproveita o mais antigo.
func _free_player() -> AudioStreamPlayer3D:
	for i in POOL_SIZE:
		var p := _pool[(_next + i) % POOL_SIZE]
		if not p.playing:
			_next = (_next + i + 1) % POOL_SIZE
			return p
	var oldest := _pool[_next]
	_next = (_next + 1) % POOL_SIZE
	return oldest


## Vento de fundo em loop (baixo, sem posição).
func _start_ambient() -> void:
	var path := DIR + "ambient_wind.wav"
	if not ResourceLoader.exists(path):
		return
	var wind := load(path) as AudioStreamWAV
	if wind == null:
		return
	wind = wind.duplicate() as AudioStreamWAV
	wind.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wind.loop_begin = 0
	wind.loop_end = int(wind.get_length() * wind.mix_rate)
	_ambient = AudioStreamPlayer.new()
	_ambient.stream = wind
	_ambient.volume_db = -14.0
	add_child(_ambient)
	_ambient.play()
