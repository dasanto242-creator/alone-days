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
var _breath: CPUParticles3D
var _breath_t := 0.0
var _gesture_cd := 8.0
var _idle_t := 0.0
var _was_rain_exposed := false
var _shake_pending := false
var _sprint_t := 0.0
var _notify_cd := {}
var _warming := false
var _skel: Skeleton3D
var _head := -1


func _ready() -> void:
	_p = get_parent() as PlayerController
	_mat = ShaderMaterial.new()
	_mat.shader = OVERLAY
	_mat_add = ShaderMaterial.new()
	_mat_add.shader = OVERLAY_ADD
	_mat.next_pass = _mat_add
	_breath = CPUParticles3D.new()
	_breath.name = "Breath"
	_breath.top_level = true
	_breath.emitting = false
	_breath.amount = 10
	_breath.lifetime = 1.3
	_breath.one_shot = false
	_breath.explosiveness = 0.0
	_breath.direction = Vector3(0, 0.1, -1)
	_breath.spread = 18.0
	_breath.initial_velocity_min = 0.25
	_breath.initial_velocity_max = 0.45
	_breath.gravity = Vector3(0, 0.12, 0)
	_breath.damping_min = 0.4
	_breath.damping_max = 0.8
	_breath.scale_amount_min = 0.6
	_breath.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(0.4, 1.0))
	curve.add_point(Vector2(1, 1.6))
	_breath.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.35))
	grad.set_color(1, Color(1, 1, 1, 0.0))
	_breath.color_ramp = grad
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.92, 0.94, 1.0)
	q.material = m
	_breath.mesh = q
	add_child(_breath)
	call_deferred("_collect_meshes")


func _collect_meshes() -> void:
	var anim := _p.animator()
	if anim == null:
		return
	_meshes.clear()
	for g in anim.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi.name in ["Eyes"] or not (gi is MeshInstance3D) or gi.get_parent() is BoneAttachment3D:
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
	var sun := 0.0
	if wt and not sheltered:
		sun = clampf(1.0 - wt.night * 1.5, 0.0, 1.0) * (1.0 - wt.cloud * 0.6)
	feels = air_temp + warmth() * 14.0 + exertion * 5.0 - wet * 7.0 + (14.0 if near_fire else 0.0) \
		+ (4.0 if sheltered and air_temp < 12.0 else 0.0) + sun * 3.0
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


func _apply_visuals() -> void:
	var on := wet > 0.02 or sweat > 0.03 or dust > 0.03 or snow > 0.02 or water_line > 0.0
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
	_mat_add.set_shader_parameter(&"snow", snow)
	var cape := _p.animator().get_node_or_null("ClothCape")
	if cape:
		cape.set("wetness", wet)
		cape.set("snow", snow)


## Respiração visível no ar frio: baforadas no ritmo da respiração (mais rápido cansado).
func _update_breath(delta: float, exertion: float) -> void:
	var show := air_temp < 7.0 and not _p.stats.is_dead
	if not show or _skel == null or _head < 0:
		_breath.emitting = false
		return
	var head := _skel.global_transform * _skel.get_bone_global_pose(_head)
	var fwd := -_p.animator().global_basis.z
	_breath.global_position = head.origin + fwd * 0.12 + Vector3.DOWN * 0.07
	_breath.direction = Vector3(0, 0.05, -1)
	_breath.global_rotation.y = _p.animator().global_rotation.y
	var period := lerpf(3.4, 1.1, clampf(exertion + (1.0 - _p.stats.stamina / 100.0) * 0.6, 0.0, 1.0))
	_breath_t += delta
	var phase := fmod(_breath_t, period) / period
	_breath.emitting = phase > 0.55 and phase < 0.72


func _gestures(delta: float, speed: float, rain: float) -> void:
	var anim := _p.animator()
	_gesture_cd -= delta
	var idle := speed < 0.25 and _p.is_on_floor() and not _p.is_busy() and not _p.is_resting() \
		and _p.held == null and not anim.is_using() and _p.horse == null
	_idle_t = _idle_t + delta if idle else 0.0
	if speed > 0.8 and anim.is_using() and anim.current_use() in [&"wipe_face", &"rub_hands", &"shake_off", &"catch_breath"]:
		anim.cancel_use()
	# esquentar as mãos parado perto do fogo
	var warm := idle and near_fire and cold > 0.05 and _idle_t > 1.2
	if warm != _warming:
		_warming = warm
		anim.set_pose(&"warm_hands" if warm else &"")
	if not idle and _warming:
		_warming = false
		anim.set_pose(&"")
	# saiu da chuva encharcado: sacode as mãos
	var exposed := rain > 0.05 and not sheltered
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
	elif cold > 0.3 and _idle_t > 2.5:
		_play(&"rub_hands", 18.0)
		Sfx.play_3d(&"breath_cold", _p.global_position + Vector3.UP * 1.6, -6.0)
	elif (sweat > 0.5 or (wet > 0.55 and exposed)) and _idle_t > 3.0:
		_play(&"wipe_face", 26.0)


func _play(anim_name: StringName, cooldown: float) -> void:
	if _p.animator().play_use(anim_name) > 0.0:
		_gesture_cd = cooldown
		_idle_t = 0.0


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
	if item.id == &"mead":
		feels += 2.0
	else:
		sweat = maxf(sweat - 0.1, 0.0)


## Dormiu: roupa seca, suor some, poeira diminui.
func after_sleep() -> void:
	wet = 0.0
	sweat = 0.0
	snow = 0.0
	water_line = -1.0
	dust *= 0.5


func debug_state() -> Dictionary:
	return {"wet": wet, "sweat": sweat, "dust": dust, "snow": snow, "cold": cold, "temp": air_temp, "feels": feels,
		"sheltered": sheltered, "fire": near_fire}
