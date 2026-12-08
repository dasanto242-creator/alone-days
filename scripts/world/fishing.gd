class_name Fishing
extends Node3D
## Pesca com vara, tudo com animação:
##   1. na beira da água, "Pescar" (vara na mochila): o personagem pega a vara e LANÇA (vara para
##      trás por cima do ombro, chicoteia; a boia voa em arco e cai na água com respingo);
##   2. ESPERA com a vara erguida: a boia balança; às vezes beliscos (a boia treme);
##   3. MORDIDA: a boia afunda com estalo — "Fisgar!" tem ~1,4 s, senão o peixe escapa;
##   4. BRIGA: segure "Puxar" para girar o molinete (a vara sobe, o peixe vem), solte quando a
##      linha estica demais (barra de tensão); o peixe dá arrancadas; linha arrebenta se passar;
##   5. PESCOU: ergue o peixe na mão para olhar (nome e peso), guarda na bolsa.
## Cada água tem seus peixes (rio: truta, salmão; lago: carpa, lúcio; brejo; mar: robalo, cavala).
## Amanhecer, entardecer e chuva = mordem mais. Isca (minhocas) dobra a chance. No lago do
## norte vive o lendário Bagre-Rei (aparece no mapa de caça e pesca).

const FISH := {
	&"trout": {"name": "Truta", "kg": Vector2(0.3, 1.4), "pull": 0.8},
	&"salmon": {"name": "Salmão", "kg": Vector2(2.0, 5.5), "pull": 1.3},
	&"carp": {"name": "Carpa", "kg": Vector2(0.8, 4.0), "pull": 1.0},
	&"perch": {"name": "Perca", "kg": Vector2(0.2, 0.9), "pull": 0.6},
	&"pike": {"name": "Lúcio", "kg": Vector2(1.5, 6.0), "pull": 1.4},
	&"seabass": {"name": "Robalo", "kg": Vector2(0.8, 4.5), "pull": 1.2},
	&"mackerel": {"name": "Cavala", "kg": Vector2(0.3, 1.2), "pull": 0.8},
	&"king_catfish": {"name": "Bagre-Rei", "kg": Vector2(38.0, 52.0), "pull": 2.6},
}
const WATERS := {
	"river": [[&"trout", 50], [&"perch", 25], [&"carp", 13], [&"salmon", 12]],
	"lake": [[&"carp", 40], [&"perch", 32], [&"pike", 16], [&"trout", 12]],
	"swamp": [[&"carp", 55], [&"perch", 25], [&"pike", 20]],
	"sea": [[&"seabass", 55], [&"mackerel", 45]],
}
const WATER_NAMES := {"river": "rio", "lake": "lago", "swamp": "brejo", "sea": "mar"}
## Lendário: lago do norte (centro, raio).
const LEGEND := {"id": &"king_catfish", "at": Vector3(36, 10.8, -630), "r": 70.0}
## Bons pontos de pesca (mapa de caça): [nome, lugar, tipo de água]
const SPOTS := [["Lago do Norte", Vector3(36, 0, -630), "lake"], ["Poças do Brejo", Vector3(-630, 0, 144), "swamp"],
	["Costa Leste", Vector3(1000, 0, 160), "sea"], ["Costa Leste (norte)", Vector3(1000, 0, -680), "sea"]]

const GUIDE := """1. Compre uma vara de pesca (armazém ou casa de caça da cidade) e, se quiser, minhocas de isca.
2. Vá até a beira de um rio, lago, brejo ou do mar e fique DE FRENTE para a água.
3. Mochila > Vara de pesca > "Pescar". O personagem lança a linha e a boia cai na água.
4. Espere. Quando a boia AFUNDAR, toque em "Fisgar!" rápido (tem pouco mais de um segundo).
5. Segure "PUXAR" para girar o molinete e trazer o peixe. Se a barra de tensão ficar VERMELHA, solte um pouco, senão a linha arrebenta.
6. Quando o peixe chega, o personagem mostra o peixe e guarda na bolsa.

Rio: truta e salmão. Lago e brejo: carpa, perca e lúcio. Mar: robalo e cavala.
Amanhecer, entardecer e chuva: os peixes mordem mais. Com isca, quase o dobro.
No Lago do Norte vive o lendário Bagre-Rei: a casa de caça da cidade paga uma fortuna por ele.
Peixe assado na fogueira ("Assar carne") enche muito mais que cru."""

enum St { CAST, WAIT, BITE, FIGHT, CATCH, DONE }

static var current: Fishing
## recordes: peixe -> maior peso (kg); "count" -> total pescado
static var records := {}

var player: PlayerController
var water := "lake"
var target := Vector3.ZERO     # onde a boia cai
var level := 0.0
var state: St = St.CAST
var fish_id: StringName
var fish_kg := 0.0
var bait := false
var _t := 0.0
var _wait := 6.0
var _nibble := 2.0
var _bobber: MeshInstance3D
var _line: MeshInstance3D
var _line_mesh: ImmediateMesh
var _bob_pos := Vector3.ZERO
var _hp0 := 0.0
var _ui: CanvasLayer
var _tension_bar: ProgressBar
var _dist_bar: ProgressBar
var _pull_btn: Button
var _pulling := false
var _tension := 0.0
var _dist := 1.0
var _burst := 0.0
var _hand_fish: Node3D


## Tem água boa para pescar à frente do jogador? Volta {water, at, level} ou {}.
static func water_ahead(p: PlayerController) -> Dictionary:
	if p.global_position.y < -50.0:
		return {}
	var fwd := p.facing()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var river := p.get_tree().get_first_node_in_group("river") as River
	if river and river.depth_at(p.global_position) > 0.7:
		return {}   # com água pela cintura não dá
	for k in range(3, 13):
		var q := p.global_position + fwd * float(k)
		if river:
			var n := river.nearest(q)
			if not n.is_empty() and float(n.dist) < float(n.half_width) - 0.5 and float(n.level) - q.y > -3.0:
				return {"water": "river", "at": Vector3(q.x, float(n.level), q.z), "level": float(n.level)}
		var d := StillWater.depth_at(q.x, q.z)
		if d > 0.35:
			var lv := StillWater.level_at(q.x, q.z)
			if is_nan(lv) or lv - p.global_position.y > 2.0:
				continue
			var reg := Biomes.region(Vector3(q.x, lv, q.z))
			var w := "sea" if (q.x > 960.0 or reg == "coast") else ("swamp" if reg == "swamp" else "lake")
			return {"water": w, "at": Vector3(q.x, lv, q.z), "level": lv}
	return {}


static func start(p: PlayerController) -> bool:
	if is_instance_valid(current):
		return false
	if p.inventory.count_of(&"fishing_rod") <= 0:
		Events.notify.emit("Precisa de uma vara de pesca")
		return false
	if p.get("_busy") > 0.0 or p.horse != null or p.stats.is_dead:
		return false
	var w := water_ahead(p)
	if w.is_empty():
		Events.notify.emit("Chegue na beira da água e fique de frente para ela")
		return false
	var f := Fishing.new()
	f.name = "Fishing"
	f.player = p
	f.water = String(w.water)
	f.target = w.at
	f.level = float(w.level)
	p.get_parent().add_child(f)
	current = f
	f._begin()
	return true


func _begin() -> void:
	var p := player
	_hp0 = p.stats.health
	p.call("_lower_weapon")
	p.call("_set_sprinting", false)
	if p.is_crouching:
		p.call("_set_crouching", false)
	p.set("_busy", 1e6)
	var to := target - p.global_position
	to.y = 0.0
	p.face_dir(to)
	bait = p.inventory.count_of(&"bait") > 0
	if bait:
		p.inventory.consume(&"bait", 1)
	var anim := p.animator()
	anim.set_pose(&"fish_idle")
	anim.set_tool(&"fishing_rod")
	var length := anim.play_use(&"fish_cast")
	if length <= 0.0:
		length = 1.8
	_make_line()
	# a boia sai da ponta da vara no chicote (~50% da animação) e voa em arco até a água
	get_tree().create_timer(length * 0.5, false).timeout.connect(_throw)
	Sfx.play_3d(&"bow_draw", p.global_position + Vector3.UP * 1.5, -10.0)
	state = St.CAST


func _make_line() -> void:
	_bobber = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.045
	sm.height = 0.09
	sm.radial_segments = 8
	sm.rings = 4
	_bobber.mesh = sm
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.85, 0.12, 0.08)
	bm.emission_enabled = true
	bm.emission = Color(0.4, 0.05, 0.02)
	_bobber.material_override = bm
	_bobber.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bobber)
	var top := MeshInstance3D.new()
	var tm := SphereMesh.new()
	tm.radius = 0.025
	tm.height = 0.05
	top.mesh = tm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.95, 0.95, 0.9)
	top.material_override = wm
	top.position = Vector3(0, 0.045, 0)
	_bobber.add_child(top)
	_bobber.visible = false
	_line_mesh = ImmediateMesh.new()
	_line = MeshInstance3D.new()
	_line.mesh = _line_mesh
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(0.9, 0.9, 0.85, 0.75)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line.material_override = lm
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)


func _rod_tip() -> Vector3:
	var rod := player.animator().tool_node()
	if rod == null:
		return player.global_position + Vector3.UP * 1.8
	return rod.global_transform * Vector3(0, 0, -2.15)


func _throw() -> void:
	if state != St.CAST or not is_instance_valid(player):
		return
	_bobber.visible = true
	var from := _rod_tip()
	_bob_pos = from
	var tw := create_tween()
	var dur := 0.7
	tw.tween_method(func(k: float) -> void:
		var p := from.lerp(target, k)
		p.y += sin(k * PI) * 2.2
		_bob_pos = p, 0.0, 1.0, dur)
	tw.tween_callback(func() -> void:
		_bob_pos = target
		Sfx.play_3d(&"water_splash", target, -6.0)
		WaterFX.spawn(get_tree().current_scene, target, "arrow")
		state = St.WAIT
		_t = 0.0
		_wait = _bite_time()
		_nibble = randf_range(1.5, 3.0))


## Quanto tempo até morder: 5–16 s, menos com isca, de manhã/tarde e com chuva.
func _bite_time() -> float:
	var t := randf_range(6.0, 16.0)
	if bait:
		t *= 0.55
	var wt := WorldTime.instance
	if wt:
		var h := wt.hour
		if (h > 5.0 and h < 8.5) or (h > 17.0 and h < 20.0):
			t *= 0.7
		if wt.rain > 0.3:
			t *= 0.8
	return t


func _pick_fish() -> void:
	# o lendário: no lago dele, se ainda não foi pescado, de vez em quando (mais com isca)
	if not records.has("legend") and target.distance_to(LEGEND.at) < float(LEGEND.r) \
			and randf() < (0.3 if bait else 0.15):
		fish_id = LEGEND.id
	else:
		var table: Array = WATERS.get(water, WATERS["lake"])
		var total := 0
		for e in table:
			total += int(e[1])
		var r := randi() % total
		fish_id = table[0][0]
		for e in table:
			r -= int(e[1])
			if r < 0:
				fish_id = e[0]
				break
	var kg: Vector2 = FISH[fish_id].kg
	fish_kg = snappedf(lerpf(kg.x, kg.y, pow(randf(), 1.6)), 0.05)


func _process(delta: float) -> void:
	if not is_instance_valid(player):
		_cleanup()
		return
	_t += delta
	_draw_line()
	if state == St.DONE or state == St.CATCH:
		return
	# interromper: mexer o direcional (fora da briga) ou levar golpe
	var mv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if (_t > 0.8 and state != St.FIGHT and mv.length() > 0.55) or player.stats.health < _hp0 - 0.5 or player.stats.is_dead:
		_finish("Recolheu a linha")
		return
	match state:
		St.WAIT:
			_bob_pos = target + Vector3.UP * (0.015 * sin(_t * 2.2))
			_nibble -= delta
			if _nibble <= 0.0 and _t < _wait - 1.0:
				_nibble = randf_range(2.0, 4.0)
				_shake_bobber(0.03)
			if _t >= _wait:
				_bite()
		St.BITE:
			_bob_pos = target + Vector3.DOWN * 0.12
			if _t > 1.4:
				Events.notify.emit("O peixe escapou (fisgue logo que a boia afundar)")
				ChoicePanel.close()
				state = St.WAIT
				_t = 0.0
				_wait = _bite_time()
		St.FIGHT:
			_fight(delta)


func _shake_bobber(depth: float) -> void:
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void: _bob_pos = target + Vector3.DOWN * depth * sin(k * PI * 4.0), 0.0, 1.0, 0.4)
	Sfx.play_3d(&"water_splash", target, -22.0)


func _bite() -> void:
	state = St.BITE
	_t = 0.0
	_pick_fish()
	Sfx.play_3d(&"water_splash", target, -8.0)
	WaterFX.spawn(get_tree().current_scene, target, "arrow")
	GameSettings.vibrate(40, 0.6)
	ChoicePanel.show_choices("A boia afundou!", [{"text": "Fisgar!", "cb": _hook}])


func _hook() -> void:
	if state != St.BITE:
		return
	state = St.FIGHT
	_t = 0.0
	_tension = 0.25
	_dist = 1.0
	_burst = randf_range(0.8, 2.0)
	player.animator().set_pose(&"fish_reel")
	Sfx.play_3d(&"bow_release", player.global_position + Vector3.UP * 1.5, -8.0)
	_make_fight_ui()
	if fish_id == LEGEND.id:
		Events.notify.emit("Algo ENORME mordeu a isca!")


func _fight(delta: float) -> void:
	var pull: float = FISH[fish_id].pull
	_burst -= delta
	var fish_pull := 0.0
	if _burst <= 0.0:
		# arrancada do peixe: puxa a linha de repente
		_burst = randf_range(2.0, 4.5) / sqrt(pull)
		fish_pull = 0.14 * sqrt(pull)
		_shake_bobber(0.06)
		GameSettings.vibrate(25, 0.5)
	# a arrancada leva a tensão até o vermelho, mas não arrebenta de uma vez: sempre dá tempo de
	# soltar o "Puxar" (antes um peixe forte estourava a linha num quadro, sem chance de reagir)
	var surge_cap := maxf(_tension, 0.95)
	# peixe forte: tensão sobe mais rápido, recolhe mais devagar e leva mais linha ao soltar —
	# mas sempre dá para trazer jogando bem (antes o lúcio e o bagre-rei levavam mais linha do que
	# dava para recolher: impossível pescar). Bagre-rei ~45-60 s, lúcio ~15 s, perca ~5 s.
	if _pulling:
		_dist -= delta * (0.19 / pow(pull, 0.7))
		_tension = minf(_tension + fish_pull, surge_cap) + delta * (0.3 * pow(pull, 0.6))
	else:
		_dist = minf(_dist + delta * 0.02 * sqrt(pull), 1.0)
		_tension = minf(maxf(_tension - delta * 0.45, 0.0) + fish_pull * 0.6, surge_cap)
	_tension = clampf(_tension, 0.0, 1.2)
	# a boia vem chegando
	var near := player.global_position + (target - player.global_position) * 0.15
	near.y = level
	_bob_pos = near.lerp(target, clampf(_dist, 0.0, 1.0)) + Vector3.DOWN * 0.05
	player.animator().set_pose(&"fish_reel" if _pulling else &"fish_idle")
	if _tension_bar:
		_tension_bar.value = _tension
		var hot := _tension > 0.8
		(_tension_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color(0.9, 0.25, 0.15) if hot else Color(0.85, 0.72, 0.4)
		_dist_bar.value = 1.0 - _dist
	if _tension >= 1.0:
		_finish("A linha arrebentou! (solte o \"Puxar\" quando a tensão ficar vermelha)")
		return
	if _dist <= 0.0:
		_catch()


func _make_fight_ui() -> void:
	ChoicePanel.close()
	_ui = CanvasLayer.new()
	_ui.layer = 30
	add_child(_ui)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.get_theme()
	_ui.add_child(root)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	box.position = Vector2(-220, 120)
	box.custom_minimum_size = Vector2(440, 0)
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	var l := Label.new()
	l.text = "Tensão da linha"
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 6)
	box.add_child(l)
	_tension_bar = ProgressBar.new()
	_tension_bar.max_value = 1.0
	_tension_bar.show_percentage = false
	_tension_bar.custom_minimum_size = Vector2(0, 18)
	_tension_bar.add_theme_stylebox_override("background", UiTheme.box(Color(0, 0, 0, 0.55), 6, Color.TRANSPARENT, 0.0))
	_tension_bar.add_theme_stylebox_override("fill", UiTheme.box(Color(0.85, 0.72, 0.4), 6, Color.TRANSPARENT, 0.0))
	box.add_child(_tension_bar)
	var l2 := Label.new()
	l2.text = "Peixe chegando"
	l2.add_theme_font_size_override("font_size", 18)
	l2.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l2.add_theme_constant_override("outline_size", 6)
	box.add_child(l2)
	_dist_bar = ProgressBar.new()
	_dist_bar.max_value = 1.0
	_dist_bar.show_percentage = false
	_dist_bar.custom_minimum_size = Vector2(0, 12)
	_dist_bar.add_theme_stylebox_override("background", UiTheme.box(Color(0, 0, 0, 0.55), 6, Color.TRANSPARENT, 0.0))
	_dist_bar.add_theme_stylebox_override("fill", UiTheme.box(Color(0.4, 0.7, 0.85), 6, Color.TRANSPARENT, 0.0))
	box.add_child(_dist_bar)
	_pull_btn = Button.new()
	_pull_btn.name = "PullButton"
	_pull_btn.text = "PUXAR\n(segure)"
	_pull_btn.add_to_group("touch_blocker")
	_pull_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pull_btn.offset_left = -330.0
	_pull_btn.offset_top = -330.0
	_pull_btn.offset_right = -150.0
	_pull_btn.offset_bottom = -150.0
	_pull_btn.add_theme_font_size_override("font_size", 24)
	_pull_btn.add_theme_stylebox_override("normal", UiTheme.box(Color(0.15, 0.25, 0.32, 0.8), 90, Color(0.6, 0.85, 1.0, 0.7), 10.0))
	_pull_btn.add_theme_stylebox_override("pressed", UiTheme.box(Color(0.25, 0.45, 0.6, 0.9), 90, Color(0.8, 0.95, 1.0), 10.0))
	_pull_btn.button_down.connect(func() -> void: _pulling = true)
	_pull_btn.button_up.connect(func() -> void: _pulling = false)
	root.add_child(_pull_btn)
	var let_go := Button.new()
	let_go.text = "Soltar a linha"
	let_go.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	let_go.offset_left = -330.0
	let_go.offset_top = -130.0
	let_go.offset_right = -150.0
	let_go.offset_bottom = -76.0
	let_go.add_to_group("touch_blocker")
	let_go.pressed.connect(func() -> void: _finish("Soltou a linha"))
	root.add_child(let_go)


## Para os testes e para quem segura o botão: liga/desliga o molinete.
func set_pulling(on: bool) -> void:
	_pulling = on


func _catch() -> void:
	state = St.CATCH
	_pulling = false
	if _ui:
		_ui.queue_free()
		_ui = null
	_bobber.visible = false
	Sfx.play_3d(&"water_splash", player.global_position + (target - player.global_position) * 0.15, -4.0)
	var anim := player.animator()
	anim.set_pose(&"fish_idle")
	var length := anim.play_use(&"fish_catch")
	if length <= 0.0:
		length = 2.0
	var hand := anim.hand_socket("L")
	if hand:
		_hand_fish = Fishing.fish_mesh(fish_id, fish_kg)
		hand.add_child(_hand_fish)
	var info: Dictionary = FISH[fish_id]
	var name_s := String(info.name)
	var best := float(records.get(String(fish_id), 0.0))
	var msg := "Pescou: %s (%.1f kg)" % [name_s, fish_kg]
	if fish_kg > best:
		records[String(fish_id)] = fish_kg
		if best > 0.0:
			msg += " — recorde!"
	records["count"] = int(records.get("count", 0)) + 1
	if fish_id == LEGEND.id:
		records["legend"] = true
		msg = "LENDÁRIO! Pescou o Bagre-Rei (%.0f kg)! Os mercadores pagam caro por ele." % fish_kg
		Reputation.deed("lendarios")
		SaveGame.request("lendário")
	Events.notify.emit(msg)
	get_tree().create_timer(length * 0.85, false).timeout.connect(func() -> void:
		if not is_instance_valid(self):
			return
		var n := player.inventory.add_item(fish_id, 1, 100.0)
		if n < 1:
			ItemPickup.spawn(get_tree().current_scene, fish_id, 1, 100.0, player.global_position + Vector3.UP * 0.5)
			Events.notify.emit("Mochila cheia: o peixe ficou no chão")
		Sfx.play_3d(&"bag", player.global_position + Vector3.UP, -4.0)
		_finish(""))


## Peixe para a mão: corpo alongado, rabo e barbatana; cor e tamanho por espécie/peso.
static func fish_mesh(id: StringName, kg: float) -> Node3D:
	var col: Color = {&"trout": Color(0.55, 0.52, 0.42), &"salmon": Color(0.75, 0.55, 0.45), &"carp": Color(0.6, 0.48, 0.22),
		&"perch": Color(0.5, 0.55, 0.3), &"pike": Color(0.38, 0.45, 0.28), &"seabass": Color(0.7, 0.72, 0.75),
		&"mackerel": Color(0.35, 0.5, 0.55), &"king_catfish": Color(0.25, 0.24, 0.2)}.get(id, Color(0.6, 0.6, 0.6))
	var root := Node3D.new()
	root.name = "Fish"
	var length := clampf(0.22 + pow(kg, 0.36) * 0.16, 0.2, 1.6)
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.3
	m.roughness = 0.35
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 10
	sm.rings = 6
	body.mesh = sm
	body.scale = Vector3(0.16, 0.24, 1.0) * length
	body.material_override = m
	root.add_child(body)
	var tail := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.28, 0.32, 0.02)
	tail.mesh = pm
	tail.scale = Vector3.ONE * length
	tail.rotation = Vector3(PI * 0.5, 0, 0)
	tail.position = Vector3(0, 0, 0.55 * length)
	tail.material_override = m
	root.add_child(tail)
	# segurado pela cabeça: o corpo pende para baixo
	root.rotation = Vector3(-PI * 0.5, 0, 0)
	root.position = Vector3(0, -0.04, 0)
	for c in root.get_children():
		(c as MeshInstance3D).position.z -= 0.0
		(c as MeshInstance3D).position.z += 0.45 * length
	return root


func _draw_line() -> void:
	if _line_mesh == null:
		return
	_line_mesh.clear_surfaces()
	if _bobber:
		_bobber.global_position = _bob_pos
	if not _bobber or not _bobber.visible:
		return
	var a := _rod_tip()
	var b := _bob_pos + Vector3.UP * 0.04
	var sag := 0.35 if state == St.WAIT else (0.05 if state == St.FIGHT else 0.2)
	_line_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in 13:
		var k := i / 12.0
		var p := a.lerp(b, k)
		p.y -= sin(k * PI) * sag
		_line_mesh.surface_add_vertex(p)
	_line_mesh.surface_end()


func _finish(msg: String) -> void:
	if state == St.DONE:
		return
	state = St.DONE
	ChoicePanel.close()
	if msg != "":
		Events.notify.emit(msg)
	if is_instance_valid(player):
		var anim := player.animator()
		anim.set_tool(&"")
		anim.set_pose(&"")
		player.set("_busy", 0.0)
	_cleanup()


func _cleanup() -> void:
	if current == self:
		current = null
	if is_instance_valid(_hand_fish):
		_hand_fish.queue_free()
	queue_free()
