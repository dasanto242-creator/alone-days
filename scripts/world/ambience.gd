class_name Ambience
extends Node
## Som de cada região e música dinâmica.
## - Fundo por região (mistura suave): sapos e insetos no pântano, vento assobiando no deserto,
##   grilos de noite; sons soltos: coruja de noite, galo ao amanhecer perto das vilas, gaivotas
##   na costa. (Rio, mar, cachoeira, feira, ferreiro e chuva vêm de quem está no lugar.)
## - Música: exploração de dia, harpa à noite, alaúde nas vilas, tambores no combate (bandido ou
##   lobo atacando por perto). Toca em blocos de alguns minutos com silêncio entre eles —
##   o combate entra na hora e sai alguns segundos depois de acabar.

const MUSIC_DB := -15.0

var _beds := {}           # nome -> AudioStreamPlayer
var _music: Array[AudioStreamPlayer] = []
var _cur := 0
var _track := ""
var _player: Node3D
var _tick := 0.0
var _oneshot_t := 20.0
var _music_left := 30.0      # tempo até mudar de bloco (tocando/silêncio)
var _music_on := false
var _combat_hold := 0.0
var current_mode := ""


func _ready() -> void:
	add_to_group("ambience")
	for n in ["swamp_loop", "desert_wind_loop", "crickets_loop", "wind_soft_loop"]:
		var p := AudioStreamPlayer.new()
		p.stream = Biomes.loop_stream(n)
		p.volume_db = -80.0
		add_child(p)
		_beds[n] = p
	for k in 2:
		var m := AudioStreamPlayer.new()
		m.volume_db = -80.0
		add_child(m)
		m.bus = &"Music"
		_music.append(m)


func _process(delta: float) -> void:
	Prof.begin(&"ambience")
	_process_impl(delta)
	Prof.end(&"ambience")


func _process_impl(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	_fade(delta)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.5
	var p := _player.global_position
	var cave := p.y < -50.0
	var night := WorldTime.instance.night if WorldTime.instance else 0.0
	var bio := Biomes.sample(p.x, p.z) if not cave else Color(0, 0, 0, 0)
	_bed_target("swamp_loop", bio.g * (1.0 - night * 0.2), -8.0)
	_bed_target("desert_wind_loop", bio.r * 0.9, -10.0)
	_bed_target("crickets_loop", 0.0 if cave else night * (1.0 - bio.r) * (1.0 - bio.g * 0.5), -12.0)
	# folhas: vento passando nas copas (mais forte com vento e longe do deserto/neve)
	var wt := WorldTime.instance
	var wind := wt.wind if wt else 0.2
	var leafy := (1.0 - bio.r) * (1.0 - Biomes.snowland(p)) * clampf(1.0 - bio.b, 0.3, 1.0)
	_bed_target("wind_soft_loop", 0.0 if cave else leafy * clampf(0.25 + wind * 0.9, 0.0, 1.0), -14.0)
	_fish_jumps(p, night, cave)
	_oneshots(p, night, bio, cave)
	_music_logic(p, night, cave)


## Peixe pulando/batendo na superfície perto do jogador (mais no fim da tarde e de manhã cedo,
## quando eles comem): ouve o "tchibum", vê a onda — e fica sabendo onde tem peixe.
var _jump_t := 8.0


func _fish_jumps(p: Vector3, night: float, cave: bool) -> void:
	_jump_t -= 0.5
	if _jump_t > 0.0 or cave:
		return
	var h := WorldTime.instance.hour if WorldTime.instance else 12.0
	var feeding := 1.0 if (h > 5.0 and h < 8.5) or (h > 16.5 and h < 19.5) else 0.35
	_jump_t = randf_range(6.0, 16.0) / feeding
	for _try in 6:
		var a := randf() * TAU
		var r := randf_range(8.0, 34.0)
		var q := p + Vector3(cos(a) * r, 0.0, sin(a) * r)
		if Waters.depth_at(q.x, q.z) < 0.6:
			continue
		var lv := Waters.level_at(q)
		if is_nan(lv):
			continue
		q.y = lv
		var river := get_tree().get_first_node_in_group("river")
		if river:
			river.add_ripple(q, randf_range(0.5, 1.0))
		Sfx.play_3d_pitch(&"water_splash", q, randf_range(-20.0, -13.0) - night * 3.0, randf_range(1.15, 1.6))
		return


func _bed_target(n: String, k: float, top_db: float) -> void:
	var pl: AudioStreamPlayer = _beds[n]
	pl.set_meta("target", linear_to_db(maxf(k, 0.0001)) + top_db)
	if k > 0.02 and not pl.playing:
		pl.play()


func _fade(delta: float) -> void:
	for n in _beds:
		var pl: AudioStreamPlayer = _beds[n]
		var t: float = pl.get_meta("target", -80.0)
		pl.volume_db = move_toward(pl.volume_db, t, delta * 12.0)
		if pl.playing and pl.volume_db < -60.0 and t < -60.0:
			pl.stop()
	for i in 2:
		var m := _music[i]
		var t: float = MUSIC_DB if (i == _cur and _music_on) else -80.0
		m.volume_db = move_toward(m.volume_db, t, delta * (30.0 if current_mode == "combat" else 8.0))
		if m.playing and m.volume_db <= -79.0:
			m.stop()


func _oneshots(p: Vector3, night: float, bio: Color, cave: bool) -> void:
	_oneshot_t -= 0.5
	if _oneshot_t > 0.0 or cave:
		return
	_oneshot_t = randf_range(18.0, 45.0)
	var h := WorldTime.instance.hour if WorldTime.instance else 12.0
	var at := p + Vector3(randf_range(-40, 40), 8.0, randf_range(-40, 40))
	if night > 0.6 and bio.r < 0.3 and randf() < 0.6:
		Sfx.play_3d(&"owl", at, -4.0)
	elif h > 5.3 and h < 7.2 and _near_town(p, 160.0):
		Sfx.play_3d(&"rooster", at, -2.0)
	elif bio.b > 0.5 and night < 0.5:
		Sfx.play_3d(&"seagull", at + Vector3.UP * 10.0, -2.0)


func _near_town(p: Vector3, extra: float) -> bool:
	for s in get_tree().get_nodes_in_group("settlements"):
		if (s as Node3D).global_position.distance_to(p) < float(s.get("radius")) + extra:
			return true
	return false


## Música de tensão: briga com peixe grande (acima de 4 kg) ou peixe que já levou muita linha.
func _in_combat(_p: Vector3) -> bool:
	var f := Fishing.current
	if f == null or not is_instance_valid(f) or f.state != Fishing.St.FIGHT:
		return false
	return float(f.fish.get("kg", 0.0)) >= 4.0 or f.line_out > 40.0


func _music_logic(p: Vector3, night: float, cave: bool) -> void:
	var mode := "explore"
	if _in_combat(p):
		mode = "combat"
		_combat_hold = 8.0
	elif _combat_hold > 0.0:
		_combat_hold -= 0.5
		mode = "combat"
	elif _near_town(p, 15.0) and night < 0.5:
		mode = "town"
	elif night > 0.5 or cave:
		mode = "night"
	if mode != current_mode:
		current_mode = mode
		if mode == "combat" or (_music_on and mode != "combat"):
			_play("music_" + mode)
			_music_on = true
			_music_left = randf_range(120.0, 200.0)
		return
	if mode == "combat":
		return
	_music_left -= 0.5
	if _music_left <= 0.0:
		_music_on = not _music_on
		_music_left = randf_range(150.0, 240.0) if _music_on else randf_range(90.0, 180.0)
		if _music_on:
			_play("music_" + mode)


func _play(track: String) -> void:
	if track == _track and _music[_cur].playing:
		return
	_track = track
	_cur = 1 - _cur
	var m := _music[_cur]
	m.stream = Biomes.loop_stream(track)
	m.volume_db = -40.0
	m.play()
