class_name FireRoast
extends Node3D
## Assar carne num espeto de mão, em qualquer fogueira acesa (a do acampamento, a que você
## acende com lenha, a dos acampamentos do mundo). Tudo com animação:
##   1. chega na beira do fogo e se agacha;
##   2. pega um graveto, pega a carne crua e espeta (a carne vai da mão para o espeto);
##   3. segura o espeto sobre as chamas girando devagar; a carne muda de cor (vermelha, rosada,
##      dourada, tostada... queimada), a gordura pinga chiando no fogo e solta fumaça;
##   4. "Tirar do fogo" a qualquer momento: crua volta para a bolsa, no ponto vira o assado,
##      passou demais vira carne queimada (e ela queima sozinha se ninguém tirar);
##   5. com a carne pronta no espeto: comer ali mesmo ou guardar na bolsa.
## Mexer o direcional ou levar um golpe tira a carne do fogo como estiver.

const RAW_TO_ROAST := {&"venison": &"roast_venison", &"boar_meat": &"roast_boar", &"trout": &"roast_fish",
	&"salmon": &"roast_fish", &"carp": &"roast_fish", &"perch": &"roast_fish", &"pike": &"roast_fish",
	&"seabass": &"roast_fish", &"mackerel": &"roast_fish"}
const COOK_TIME := {&"venison": 12.0, &"boar_meat": 15.0, &"trout": 9.0, &"perch": 8.0, &"mackerel": 9.0,
	&"carp": 10.0, &"seabass": 10.0, &"salmon": 12.0, &"pike": 12.0}
const RAW := Color(0.62, 0.15, 0.13)
const PINK := Color(0.66, 0.32, 0.24)
const DONE := Color(0.5, 0.26, 0.1)
const BURNT := Color(0.07, 0.05, 0.04)
## doneness: <0.45 crua, 0.45-0.8 mal passada (já serve), 0.8-1.15 no ponto, 1.15-1.4 bem
## passada, >1.4 queimada (aos 1.7 queima de vez e sai sozinha)
const LABELS := [[0.45, "crua"], [0.8, "mal passada"], [1.15, "no ponto"], [1.4, "bem passada"], [99.0, "queimando"]]

const GUIDE := """1. Consiga carne crua: abata um cervo ou javali e escolha "Esfolar" no corpo (ajoelhado, o personagem abre o couro, arranca, corta a carne e recolhe tudo).
2. Acenda uma fogueira: 3 lenhas (mochila > Lenha > "Fazer fogueira"), ou use a do acampamento.
3. Chegue perto do fogo e toque em "Assar carne". O personagem espeta a carne num graveto e segura sobre as chamas.
4. Olhe a cor da carne e a mensagem: crua, mal passada, NO PONTO, bem passada, queimando.
5. Toque em "Tirar do fogo" quando estiver no ponto (dourada). Se esquecer, ela queima.
6. Depois escolha "Comer agora" ou "Guardar na bolsa".

Lombo de cervo leva uns 12 s; pernil de javali, uns 15 s. Carne assada enche muito mais e dá o bônus "farto"."""

static var current: FireRoast

var player: PlayerController
var fire: Node3D
var meat_id: StringName
var k := 0.0
var _rate := 0.08
var _phase := 0          # 0 espetando, 1 assando, 2 pronto (escolher), 3 saindo
var _meat: MeshInstance3D
var _hand_meat: MeshInstance3D
var _drip: CPUParticles3D
var _smoke: CPUParticles3D
var _sizzle: AudioStreamPlayer3D
var _label := ""
var _hp0 := 0.0
var _t := 0.0


static func raw_meats(inv: Inventory) -> Array:
	var out: Array = []
	for id in RAW_TO_ROAST:
		if inv.count_of(id) > 0:
			out.append(id)
	return out


## Começa a assar `id` na fogueira `fire_node` (precisa estar acesa).
static func start(p: PlayerController, fire_node: Node3D, id: StringName) -> bool:
	if is_instance_valid(current) or p.inventory.count_of(id) <= 0 or p.get("_busy") > 0.0:
		return false
	var r := FireRoast.new()
	r.name = "FireRoast"
	r.player = p
	r.fire = fire_node
	r.meat_id = id
	r._rate = 1.0 / float(COOK_TIME.get(id, 12.0))
	fire_node.add_child(r)
	current = r
	r._begin()
	return true


func _begin() -> void:
	var p := player
	_hp0 = p.stats.health
	p.call("_lower_weapon")
	p.call("_set_sprinting", false)
	if p.is_crouching:
		p.call("_set_crouching", false)
	p.inventory.consume(meat_id, 1)
	p.set("_busy", 1e6)
	# na beira do fogo, de frente para ele (o espeto alcança ~1,2 m à frente)
	var away := p.global_position - fire.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.BACK
	var spot := fire.global_position + away * 1.22
	spot.y = p.global_position.y
	# no chão de verdade (encosta): senão o corpo fica no ar ou enterrado e a física empurra
	var q := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.5, spot + Vector3.DOWN * 3.0, 1)
	q.exclude = [p.get_rid()]
	var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		spot.y = (hit.position as Vector3).y
	p.create_tween().tween_property(p, "global_position", spot, 0.3).set_trans(Tween.TRANS_SINE)
	p.set_facing_yaw(atan2(away.x, away.z))
	var anim := p.animator()
	anim.look_at_point(fire.global_position + Vector3.UP * 0.3)
	var length := anim.play_use(&"skewer_meat")
	if length <= 0.0:
		length = 2.6
	anim.set_tool(&"roast_stick")
	anim.tool_option = &"left"
	var stick := anim.tool_node()
	if stick:
		stick.visible = false
		_meat = stick.get_node_or_null("Meat") as MeshInstance3D
	# a carne crua aparece na mão direita, vai para a ponta do espeto
	_after(length * 0.14, func() -> void:
		if stick:
			stick.visible = true)
	_after(length * 0.3, func() -> void:
		var hand := anim.hand_socket("R")
		if hand:
			_hand_meat = Props.make("meat_chunk")
			_hand_meat.scale = Vector3.ONE * 0.8
			hand.add_child(_hand_meat)
		Sfx.play_3d(&"meat_drop", p.global_position + Vector3.UP * 0.4, -8.0))
	_after(length * 0.52, func() -> void:
		anim.tool_option = &""
		anim.tool_target = fire.global_position + Vector3.UP * 0.42)
	_after(length * 0.74, func() -> void:
		if is_instance_valid(_hand_meat):
			_hand_meat.queue_free()
		if _meat:
			_meat.visible = true
			_make_fx()
		Sfx.play_3d(&"knife_cut", p.global_position + Vector3.UP * 0.5, -10.0))
	_after(length - 0.12, func() -> void:
		anim.set_pose(&"roast_stick")
		_phase = 1
		_show_panel())


func _after(t: float, fn: Callable) -> void:
	get_tree().create_timer(t, false).timeout.connect(func() -> void:
		if is_instance_valid(self) and _phase < 3:
			fn.call())


func _make_fx() -> void:
	# gotas de gordura caindo no fogo (faíscas) e a fumaça da carne
	_drip = CPUParticles3D.new()
	_drip.amount = 10
	_drip.lifetime = 0.5
	_drip.emitting = false
	_drip.direction = Vector3.DOWN
	_drip.spread = 15.0
	_drip.gravity = Vector3(0, -6, 0)
	_drip.initial_velocity_min = 0.2
	_drip.initial_velocity_max = 0.6
	_drip.scale_amount_min = 0.012
	_drip.scale_amount_max = 0.025
	var dm := SphereMesh.new()
	dm.radius = 0.5
	dm.height = 1.0
	dm.radial_segments = 4
	dm.rings = 2
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.albedo_color = Color(1.0, 0.75, 0.35)
	dm.material = dmat
	_drip.mesh = dm
	_drip.local_coords = false
	_meat.add_child(_drip)
	_smoke = CPUParticles3D.new()
	_smoke.amount = 8
	_smoke.lifetime = 1.6
	_smoke.emitting = false
	_smoke.direction = Vector3.UP
	_smoke.spread = 12.0
	_smoke.gravity = Vector3(0, 0.5, 0)
	_smoke.initial_velocity_min = 0.2
	_smoke.initial_velocity_max = 0.45
	_smoke.scale_amount_min = 0.12
	_smoke.scale_amount_max = 0.3
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var smat := StandardMaterial3D.new()
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.billboard_keep_scale = true
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.vertex_color_use_as_albedo = true
	if ResourceLoader.exists(Campfire.SMOKE_TEX):
		smat.albedo_texture = load(Campfire.SMOKE_TEX)
	q.material = smat
	_smoke.mesh = q
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.75, 0.73, 0.7, 0.35))
	ramp.set_color(1, Color(0.75, 0.73, 0.7, 0.0))
	_smoke.color_ramp = ramp
	_smoke.local_coords = false
	_meat.add_child(_smoke)
	_sizzle = AudioStreamPlayer3D.new()
	var st: AudioStream = Sfx.stream(&"sizzle_loop")
	if st is AudioStreamWAV:
		st = (st as AudioStreamWAV).duplicate()
		(st as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(st as AudioStreamWAV).loop_end = int(st.get_length() * (st as AudioStreamWAV).mix_rate)
	_sizzle.stream = st
	_sizzle.unit_size = 2.0
	_sizzle.max_distance = 15.0
	_sizzle.volume_db = -30.0
	_meat.add_child(_sizzle)
	if st:
		_sizzle.play()


func _process(delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(fire):
		_cleanup()
		return
	_t += delta
	if _phase == 1:
		var heat := 1.0
		if fire is Campfire and not (fire as Campfire).lit:
			heat = 0.0
		k += _rate * delta * heat
		_paint()
		var lbl := doneness()
		if lbl != _label:
			_label = lbl
			_show_panel()
			if lbl == "no ponto":
				Events.notify.emit("A carne está no ponto: tire do fogo!")
			elif lbl == "queimando":
				Events.notify.emit("Está queimando!")
		if k >= 1.7:
			take_off()
			return
		var mv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if _t > 1.0 and (mv.length() > 0.55 or player.stats.health < _hp0 - 0.5 or player.stats.is_dead):
			take_off()


func doneness() -> String:
	for e in LABELS:
		if k < float(e[0]):
			return e[1]
	return "queimando"


func _paint() -> void:
	if _meat == null:
		return
	var c: Color
	if k < 0.5:
		c = RAW.lerp(PINK, k / 0.5)
	elif k < 1.0:
		c = PINK.lerp(DONE, (k - 0.5) / 0.5)
	else:
		c = DONE.lerp(BURNT, clampf((k - 1.0) / 0.7, 0.0, 1.0))
	var m := _meat.material_override as StandardMaterial3D
	m.albedo_color = c
	m.roughness = lerpf(0.55, 0.3, clampf(k, 0.0, 1.0)) if k < 1.2 else 0.9
	# a carne encolhe um pouco enquanto assa
	_meat.scale = Vector3(1.0, 1.0, 1.5) * lerpf(1.0, 0.85, clampf(k, 0.0, 1.0))
	if _drip:
		_drip.emitting = k > 0.3 and k < 1.5
	if _smoke:
		_smoke.emitting = k > 0.5
		if k > 1.2:
			_smoke.color_ramp.set_color(0, Color(0.25, 0.24, 0.23, 0.5))
	if _sizzle:
		_sizzle.volume_db = lerpf(-30.0, -7.0, clampf(k / 0.6, 0.0, 1.0))


func _show_panel() -> void:
	if _phase != 1:
		return
	var lbl := doneness()
	var hint := {"crua": "Ainda vermelha por dentro", "mal passada": "Rosada no meio", "no ponto": "Dourada e suculenta",
		"bem passada": "Tostada, ficando seca", "queimando": "Preta e amarga"}
	ChoicePanel.show_choices("Assando %s — %s" % [_meat_name(), lbl], [
		{"text": "Tirar do fogo (%s)" % lbl, "hint": hint.get(lbl, ""), "cb": take_off},
	])


func _meat_name() -> String:
	var d := Items.get_item(meat_id)
	return d.display_name.to_lower() if d else "carne"


## Tira o espeto do fogo e decide o que virou.
func take_off() -> void:
	if _phase != 1:
		return
	_phase = 2
	ChoicePanel.close()
	if _drip:
		_drip.emitting = false
	if _sizzle:
		_sizzle.stop()
	if player.stats.is_dead:
		_end()
		return
	if k < 0.45:
		# crua: tira a carne do espeto e guarda de volta
		player.inventory.add_item(meat_id, 1, 100.0)
		Events.notify.emit("Ainda estava crua: a carne voltou para a bolsa")
		_end()
		return
	var result: StringName = RAW_TO_ROAST.get(meat_id, &"roast_venison")
	var msg := "No ponto!"
	if k >= 1.4:
		result = &"burnt_meat"
		msg = "Queimou..."
	elif k < 0.8:
		msg = "Mal passada, mas dá para comer"
	elif k >= 1.15:
		msg = "Bem passada"
	Reputation.deed("refeicoes")
	var d := Items.get_item(result)
	ChoicePanel.show_choices("%s %s" % [msg, d.display_name.to_lower() if d else ""], [
		{"text": "Comer agora", "cb": func() -> void: _eat(result)},
		{"text": "Guardar na bolsa", "cb": func() -> void: _keep(result)},
	])


func _eat(result: StringName) -> void:
	var d := Items.get_item(result)
	_end()
	if d and is_instance_valid(player):
		player.call("_consume", d)


func _keep(result: StringName) -> void:
	var n := player.inventory.add_item(result, 1, 100.0)
	if n < 1:
		ItemPickup.spawn(get_tree().current_scene, result, 1, 100.0, player.global_position + Vector3.UP * 0.5)
	Sfx.play_3d(&"bag", player.global_position + Vector3.UP, -4.0)
	var d := Items.get_item(result)
	Events.notify.emit("Guardou: %s" % (d.display_name if d else String(result)))
	_end()


func _end() -> void:
	_phase = 3
	if is_instance_valid(player):
		var anim := player.animator()
		anim.set_tool(&"")
		anim.set_pose(&"")
		anim.look_at_point(Vector3.ZERO, false)
		player.set("_busy", 0.0)
	_cleanup()


func _cleanup() -> void:
	if current == self:
		current = null
	if is_instance_valid(_hand_meat):
		_hand_meat.queue_free()
	queue_free()
