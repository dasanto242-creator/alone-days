class_name BodyCondition
extends Node
## O corpo do personagem reage ao ambiente, aos poucos e de forma coerente:
##   SUOR  — correndo no calor (sol forte, deserto) a roupa fica úmida nas costas, peito e axilas,
##           a pele brilha e aparecem gotinhas na testa; à sombra/parado/em lugar fresco seca.
##   CHUVA — a roupa e o cabelo encharcam de cima para baixo, gotas escorrem; dentro de casa
##           continua molhado e seca devagar (bem mais rápido perto do fogo). Entrando no rio,
##           molha até a linha da água.
##   FRIO  — respiração visível, esfrega as mãos, esquenta as mãos na fogueira; roupas quentes
##           (gibão, couro, capa de lã) protegem; molhado sente muito mais frio.
##   NEVE  — acumula nos ombros, na cabeça e na capa; derrete no abrigo.
##   POEIRA— correndo no deserto as roupas (pernas principalmente) ficam empoeiradas; a chuva lava.
##   CANSAÇO — depois de correr muito, para com as mãos nos joelhos recuperando o fôlego.
## Efeitos no jogo: frio recupera menos fôlego (e machuca no frio extremo), calor e suor dão sede.

const OVERLAY := preload("res://shaders/body_weather.gdshader")
const OVERLAY_ADD := preload("res://shaders/body_weather_add.gdshader")

var wet := 0.0
var sweat := 0.0
var dust := 0.0
## lama nas botas/pernas (0..1) e no traseiro/costas (caiu sentado na lama)
var mud := 0.0
var mud_seat := 0.0
var snow := 0.0
var cold := 0.0
var air_temp := 18.0
var feels := 18.0
var sheltered := false
var near_fire := false
var water_line := -1.0

var _p: PlayerController
var _mat: ShaderMaterial
var _mat_add: ShaderMaterial
var _applied := false
var _meshes: Array[GeometryInstance3D] = []
var _check := 0.0
var _breath: BreathPuffs
var _breath_t := 0.0
var _gesture_cd := 8.0
var _idle_t := 0.0
var _was_rain_exposed := false
var _shake_pending := false
var _sprint_t := 0.0
var _notify_cd := {}
var _warming := false
var _climate_pose := &""
## Postura parada por clima que está tocando agora (para testes e para o HUD).
var climate_pose := &""
var _skel: Skeleton3D
var _head := -1


func _ready() -> void:
	_p = get_parent() as PlayerController
	_mat = ShaderMaterial.new()
	_mat.shader = OVERLAY
	_mat_add = ShaderMaterial.new()
	_mat_add.shader = OVERLAY_ADD
	_mat.next_pass = _mat_add
	call_deferred("_collect_meshes")


func _collect_meshes() -> void:
	var anim := _p.animator()
	if anim == null:
		return
	_meshes.clear()
	for g in anim.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi.name in ["Eyes", "HairCards"] or not (gi is MeshInstance3D) or gi.get_parent() is BoneAttachment3D:
			continue
		_meshes.append(gi)
		var kind := 1.0
		if gi.name == "Body":
			kind = 0.0
		elif String(gi.name).begins_with("Hair") or gi.name in ["Beard", "BeardLong", "Mustache"]:
			kind = 0.5
		gi.set_instance_shader_parameter(&"cloth", kind)
	var sk := anim.find_children("*", "Skeleton3D", true, false)
	if not sk.is_empty():
		_skel = sk[0] as Skeleton3D
		_head = _skel.find_bone("head")
		if _breath == null:
			_breath = BreathPuffs.new()
			_breath.name = "Breath"
			add_child(_breath)
			if not _breath.setup(_skel):
				_breath.queue_free()
				_breath = null


## Gibão, couro, capa: quanto aquecem somados (0 a ~1).
func warmth() -> float:
	var w := 0.0
	for slot in [ItemData.Slot.BODY, ItemData.Slot.CLOAK]:
		var st := _p.inventory.equipped(slot)
		if st and st.data():
			w += st.data().warmth
	return w


func _process(delta: float) -> void:
	if _p == null or _p.stats.is_dead:
		return
	var wt := WorldTime.instance
	var pos := _p.global_position
	var speed := Vector2(_p.velocity.x, _p.velocity.z).length()
	var exertion := 0.0 if _p.is_resting() else (1.0 if speed > 4.6 else (0.55 if speed > 2.6 else (0.12 if speed > 0.6 else 0.0)))
	_check -= delta
	if _check <= 0.0:
		_check = 0.5
		_probe(pos)
	air_temp = wt.temperature_at(pos) if wt else 18.0
	if _p.get_meta("indoor", false):
		air_temp = maxf(air_temp, 16.0)   # dentro da taverna/casa: lareira, fogão, gente (sem bafo)
	var sun := 0.0
	if wt and not sheltered:
		sun = clampf(1.0 - wt.night * 1.5, 0.0, 1.0) * (1.0 - wt.cloud * 0.6)
	feels = air_temp + warmth() * 14.0 + exertion * 5.0 - wet * 7.0 + (14.0 if near_fire else 0.0) \
		+ (4.0 if sheltered and air_temp < 12.0 else 0.0) + sun * 3.0 \
		+ (8.0 if _p.stats.has_buff("aquecido") else 0.0)
	cold = clampf((6.0 - feels) / 14.0, 0.0, 1.0)
	# ---- molhado: chuva (fora do abrigo) e rio
	var rain := wt.rain if wt else 0.0
	var depth: float = _p.get("_water_depth")
	var exposed := rain > 0.05 and not sheltered and (Biomes.desert(pos) < 0.4)
	if exposed:
		wet = minf(wet + rain * 0.05 * delta, 1.0)
	if depth > 0.2:
		water_line = maxf(water_line, depth + 0.1)
		if depth > 1.1:
			wet = 1.0
	var dry := (0.0025 + 0.007 * sun + maxf(air_temp - 14.0, 0.0) * 0.0004) * (4.0 if near_fire else 1.0) * (1.3 if sheltered else 1.0)
	if not exposed:
		wet = maxf(wet - dry * delta, 0.0)
	if depth < 0.15 and water_line > -1.0:
		water_line = maxf(water_line - dry * 1.4 * delta, -1.0)
	# ---- suor: esforço no calor
	var heat := clampf((feels - 14.0) / 16.0, 0.0, 1.3)
	if exertion > 0.2 and heat > 0.0:
		sweat = minf(sweat + exertion * heat * 0.018 * delta, 1.0)
	else:
		sweat = maxf(sweat - (0.012 if (sheltered or _p.is_resting() or heat <= 0.0) else 0.004) * delta, 0.0)
	if wet > 0.5:
		sweat = maxf(sweat - 0.02 * delta, 0.0)
	# ---- poeira (deserto, correndo, seco) e neve
	if wt and Biomes.desert(pos) > 0.4 and exertion > 0.3 and wet < 0.2:
		dust = minf(dust + 0.008 * exertion * delta, 0.9)
	dust = maxf(dust - (0.0006 + wet * 0.04) * delta, 0.0)
	# lama: a chuva lava devagar, entrar no rio lava o que ficou debaixo d'água, seca e cai aos poucos
	var wash := 0.0004 + (rain * 0.004 if not sheltered else 0.0) + (0.06 if depth > 0.2 else 0.0)
	mud = maxf(mud - wash * delta, 0.0)
	mud_seat = maxf(mud_seat - (wash + (0.06 if depth > 0.7 else 0.0)) * delta, 0.0)
	var snowing := wt != null and wt.snow > 0.3 and not sheltered
	if snowing:
		snow = minf(snow + wt.snow * 0.025 * delta, 1.0)
	else:
		snow = maxf(snow - (0.05 if (near_fire or sheltered) else (0.02 if air_temp > 1.0 else 0.002)) * delta, 0.0)
	# ---- efeitos no jogo
	var stats := _p.stats
	stats.env_stamina_mult = 1.0 - cold * 0.55
	stats.env_harm_per_sec = 0.12 if feels < -6.0 else 0.0
	stats.env_water_mult = 1.0 + clampf((feels - 27.0) / 10.0, 0.0, 1.0) * 0.8 + sweat * 0.35
	_apply_visuals()
	_update_face(exertion)
	_update_breath(delta, exertion)
	_gestures(delta, speed, rain)
	_warn()


## Abrigo (telhado em cima: casa, taverna, banca) e fogo por perto (2x por segundo).
func _probe(pos: Vector3) -> void:
	var space := _p.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.9, pos + Vector3.UP * 16.0, 1)
	q.exclude = [_p.get_rid()]
	sheltered = not space.intersect_ray(q).is_empty()
	near_fire = false
	for f in _p.get_tree().get_nodes_in_group("warm_spots"):
		if (f as Node3D).global_position.distance_squared_to(pos) < 4.5 * 4.5:
			var lit: Variant = f.get("lit")
			var always: Variant = f.get("always")
			if lit == null or lit == true or always == true:
				near_fire = true
				break


## Lama nas botas e pernas (passos na lama, escorregão); seat = caiu sentado na lama.
func add_mud(amount: float, seat := false) -> void:
	mud = minf(mud + amount, 1.0)
	if seat:
		mud_seat = minf(mud_seat + 0.8, 1.0)


func _apply_visuals() -> void:
	var on := wet > 0.02 or sweat > 0.03 or dust > 0.03 or snow > 0.02 or water_line > 0.0 or mud > 0.02 or mud_seat > 0.02
	if on != _applied:
		_applied = on
		for g in _meshes:
			if is_instance_valid(g):
				g.material_overlay = _mat if on else null
	if not on:
		return
	for m in [_mat, _mat_add]:
		m.set_shader_parameter(&"wet", wet)
		m.set_shader_parameter(&"sweat", sweat)
		m.set_shader_parameter(&"water_line", water_line)
	_mat.set_shader_parameter(&"dust", dust)
	_mat.set_shader_parameter(&"mud", mud)
	_mat.set_shader_parameter(&"mud_seat", mud_seat)
	_mat_add.set_shader_parameter(&"snow", snow)
	var cape := _p.animator().get_node_or_null("ClothCape")
	if cape:
		cape.set("wetness", wet)
		cape.set("snow", snow)


## O rosto acompanha o corpo: frio aperta os olhos e a boca, correr/cansaço é esforço,
## sol forte no calor faz apertar os olhos; cabelo molhado escurece e para de balançar.
func _update_face(exertion: float) -> void:
	var anim := _p.animator()
	anim.set_hair_wet(wet)
	var f := anim.face
	if f == null:
		return
	f.set_base(&"cold", clampf(cold * 1.2, 0.0, 0.9))
	var tired := clampf((35.0 - _p.stats.stamina) / 35.0, 0.0, 1.0)
	var sun_glare := 0.25 if (feels > 29.0 and not sheltered and WorldTime.instance and WorldTime.instance.night < 0.2) else 0.0
	f.set_base(&"effort", maxf(maxf(exertion * 0.35, tired * 0.55), sun_glare))
	f.set_base(&"smile", 0.22 if (near_fire and cold > 0.05 and _warming) else 0.0)


## Respiração visível no ar frio: baforadas da boca no ritmo da respiração (mais rápido cansado).
func _update_breath(_delta: float, exertion: float) -> void:
	if _breath == null:
		return
	_breath.active = air_temp < 7.0 and not _p.stats.is_dead and not (_p.global_position.y < -50.0)
	_breath.strength = clampf((7.0 - air_temp) / 14.0, 0.2, 1.0)
	_breath.period = lerpf(3.6, 1.1, clampf(exertion + (1.0 - _p.stats.stamina / 100.0) * 0.6, 0.0, 1.0))


func _gestures(delta: float, speed: float, rain: float) -> void:
	var anim := _p.animator()
	_gesture_cd -= delta
	var idle := speed < 0.25 and _p.is_on_floor() and not _p.is_busy() and not _p.is_resting() \
		and _p.held == null and not anim.is_using() and _p.vehicle == null and not anim.is_wielding()
	# um gesto (esfregar as mãos, enxugar o rosto) no meio da postura não conta como "se mexeu"
	var gesture_on := anim.is_using() and anim.current_use() in [&"rub_hands", &"wipe_face", &"shake_off", &"catch_breath"]
	_idle_t = _idle_t + delta if (idle or gesture_on) else 0.0
	if speed > 0.8 and anim.is_using() and anim.current_use() in [&"wipe_face", &"rub_hands", &"shake_off", &"catch_breath"]:
		anim.cancel_use()
	# parado: a postura muda com o clima (perto do fogo esquenta as mãos; no frio se abraça e
	# treme; na chuva se encolhe; no calor se abana; tempo bom = só respira)
	var exposed := rain > 0.05 and not sheltered
	var warm := idle and near_fire and cold > 0.05 and _idle_t > 1.2
	var want := &""
	if (idle or gesture_on) and _idle_t > 1.2:
		if warm:
			want = &"warm_hands"
		elif cold > 0.12:
			want = &"idle_cold"
		elif exposed and rain > 0.25:
			want = &"idle_rain"
		elif feels > 29.0 and not sheltered:
			want = &"idle_hot"
	_warming = want == &"warm_hands"
	if want != _climate_pose:
		# só mexe na postura que ela mesma pôs (sentar/deitar/ofícios põem as deles)
		var mine := anim.current_pose() in [&"", _climate_pose]
		_climate_pose = want
		if mine:
			anim.set_pose(want)
	climate_pose = _climate_pose
	if _was_rain_exposed and not exposed and wet > 0.4:
		_shake_pending = true
	_was_rain_exposed = exposed
	# correu demais: mãos nos joelhos
	if speed > 4.6:
		_sprint_t += delta
	if idle and _sprint_t > 6.0 and _p.stats.stamina < 30.0 and _gesture_cd <= 0.0:
		_sprint_t = 0.0
		_play(&"catch_breath", 25.0)
		return
	if idle and _idle_t > 0.6:
		_sprint_t = maxf(_sprint_t - delta * 2.0, 0.0)
	if not idle or _gesture_cd > 0.0 or _warming:
		return
	if _shake_pending and _idle_t > 0.4:
		_shake_pending = false
		_play(&"shake_off", 10.0)
	elif cold > 0.3 and _idle_t > 7.0:
		_play(&"rub_hands", 22.0)
		Sfx.play_3d(&"breath_cold", _p.global_position + Vector3.UP * 1.6, -6.0)
	elif (sweat > 0.5 or (wet > 0.55 and exposed)) and _idle_t > 6.0:
		_play(&"wipe_face", 26.0)


func _play(anim_name: StringName, cooldown: float) -> void:
	if _p.animator().play_use(anim_name) > 0.0:
		_gesture_cd = cooldown


func _warn() -> void:
	for k in _notify_cd.keys():
		_notify_cd[k] = float(_notify_cd[k]) - 0.016
	if wet > 0.85:
		_say("wet", "Você está encharcado. Perto do fogo seca mais rápido.")
	if cold > 0.45:
		_say("cold", "Está frio demais. Procure abrigo, uma fogueira ou roupas quentes.")
	if feels > 33.0 and sweat > 0.6:
		_say("hot", "Que calor... você está suando muito e vai sentir mais sede.")


func _say(key: String, text: String) -> void:
	if float(_notify_cd.get(key, 0.0)) > 0.0:
		return
	_notify_cd[key] = 90.0
	Events.notify.emit(text)


## Bebeu algo: água/cerveja refresca no calor, hidromel esquenta no frio.
func on_drink(item: ItemData) -> void:
	if item.id == &"ale":
		feels += 2.0
	else:
		sweat = maxf(sweat - 0.1, 0.0)


## Dormiu: roupa seca, suor some, poeira diminui.
func after_sleep() -> void:
	mud *= 0.5
	mud_seat *= 0.5
	wet = 0.0
	sweat = 0.0
	snow = 0.0
	water_line = -1.0
	dust *= 0.5


func debug_state() -> Dictionary:
	return {"wet": wet, "sweat": sweat, "dust": dust, "snow": snow, "cold": cold, "temp": air_temp, "feels": feels,
		"sheltered": sheltered, "fire": near_fire}
