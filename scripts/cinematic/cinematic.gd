class_name Cinematic
extends Node3D
## Base das cenas de cinema (a abertura usa): congela o jogo e devolve tudo no fim.
##
##  - Câmera própria com tomadas: posição e alvo de/para (ou seguindo alguém), lente (FOV) que
##    muda durante a tomada, aceleração suave, tremor de câmera na mão;
##  - faixas pretas (cinemascope), escurecer/clarear, cartelas de título, legendas com o nome
##    de quem fala;
##  - música (troca cruzada) e ambientes em loop;
##  - "Segure para pular": segura o botão ~1 s e a cena vai direto para o estado final.
## Enquanto dura: HUD escondido, jogador parado e invisível, câmera do jogo desligada, bichos e
## eventos parados, salvamento automático desligado, relógio parado.

signal finished

const SKIP_HOLD := 1.0

var skipped := false
var done := false
var cam: Camera3D
var clock := 0.0

var _shot := {}
var _ui: CanvasLayer
var _bars: Array[ColorRect] = []
var _fade: ColorRect
var _sub: RichTextLabel
var _title: Label
var _title2: Label
var _skip_btn: Control
var _skip_fill: ColorRect
var _skip_hold := -1.0
var _music: Array[AudioStreamPlayer] = []
var _music_i := 0
var _amb := {}
var _saved := {}
var _player: PlayerController
var _shake_t := 0.0
var _key_hold := false


# ================================================================ entrar e sair do "modo cinema"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	cam = Camera3D.new()
	cam.name = "CineCamera"
	cam.fov = 50.0
	cam.near = 0.05
	cam.far = 3000.0
	add_child(cam)
	_build_ui()
	for k in 2:
		var m := AudioStreamPlayer.new()
		m.bus = &"Music"
		m.volume_db = -80.0
		add_child(m)
		_music.append(m)


func begin() -> void:
	var tree := get_tree()
	_player = tree.get_first_node_in_group("player") as PlayerController
	_saved["autosave"] = SaveGame.enabled
	SaveGame.enabled = false
	if _player:
		_saved["player_mode"] = _player.process_mode
		_player.process_mode = Node.PROCESS_MODE_DISABLED
		_player.visible = false
	var rig := tree.get_first_node_in_group("camera_rig") as Node
	if rig:
		_saved["rig"] = rig
		_saved["rig_mode"] = rig.process_mode
		rig.process_mode = Node.PROCESS_MODE_DISABLED
	var scene := _player.get_parent() if _player else tree.current_scene
	for n in ["HUD"]:
		var hud := scene.get_node_or_null(n) as CanvasLayer
		if hud:
			_saved["hud"] = hud
			hud.visible = false
	var wl := scene.get_node_or_null("Wildlife")
	if wl:
		_saved["wildlife"] = wl.process_mode
		wl.process_mode = Node.PROCESS_MODE_DISABLED
		for a in tree.get_nodes_in_group("animals"):
			(a as Node3D).visible = false
	var ed := scene.get_node_or_null("EventDirector")
	if ed:
		_saved["events"] = ed.get("enabled")
		ed.set("enabled", false)
	var amb := scene.get_node_or_null("Ambience")
	if amb:
		_saved["ambience"] = amb.process_mode
		amb.process_mode = Node.PROCESS_MODE_DISABLED
		for p in amb.find_children("*", "AudioStreamPlayer", true, false):
			(p as AudioStreamPlayer).stop()
	if WorldTime.instance:
		_saved["frozen"] = WorldTime.instance.frozen
		WorldTime.instance.frozen = true
	cam.make_current()


func end() -> void:
	if done:
		return
	done = true
	var tree := get_tree()
	SaveGame.enabled = bool(_saved.get("autosave", true))
	if _player:
		_player.process_mode = _saved.get("player_mode", Node.PROCESS_MODE_INHERIT)
		_player.visible = true
	var rig: Node = _saved.get("rig")
	if rig and is_instance_valid(rig):
		rig.process_mode = _saved.get("rig_mode", Node.PROCESS_MODE_INHERIT)
		var rc := rig.find_children("*", "Camera3D", true, false)
		if not rc.is_empty():
			(rc[0] as Camera3D).make_current()
		if rig.has_method("snap_to_target"):
			rig.call("snap_to_target")
	var hud: Node = _saved.get("hud")
	if hud and is_instance_valid(hud):
		(hud as CanvasLayer).visible = true
	var scene := _player.get_parent() if _player else tree.current_scene
	var wl := scene.get_node_or_null("Wildlife")
	if wl and _saved.has("wildlife"):
		wl.process_mode = _saved["wildlife"]
		for a in tree.get_nodes_in_group("animals"):
			(a as Node3D).visible = true
	var ed := scene.get_node_or_null("EventDirector")
	if ed and _saved.has("events"):
		ed.set("enabled", _saved["events"])
	var amb := scene.get_node_or_null("Ambience")
	if amb and _saved.has("ambience"):
		amb.process_mode = _saved["ambience"]
	if WorldTime.instance and _saved.has("frozen"):
		WorldTime.instance.frozen = _saved["frozen"]
	for k: String in _amb:
		(_amb[k] as AudioStreamPlayer).stop()
	finished.emit()


# ================================================================ esperar e pular

## Espera (para cedo se pularem).
func wait(t: float) -> void:
	var end_t := clock + t
	while clock < end_t and not skipped and is_inside_tree():
		await get_tree().process_frame


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	clock += delta
	_update_camera(delta)
	_update_skip(delta)


func request_skip() -> void:
	if done or skipped:
		return
	skipped = true


# ================================================================ câmera

## Tomada: câmera vai de p0 (olhando l0) para p1 (olhando l1) em `dur` s.
## Pontos podem ser Vector3 ou Callable (que devolve Vector3: seguir alguém).
func shot(p0: Variant, l0: Variant, p1: Variant = null, l1: Variant = null, dur := 4.0, fov0 := 50.0,
		fov1 := -1.0, shake := 0.0, ease_k := 2.0) -> void:
	_shot = {"p0": p0, "l0": l0, "p1": p1 if p1 != null else p0, "l1": l1 if l1 != null else l0, "dur": maxf(dur, 0.01),
		"t": 0.0, "fov0": fov0, "fov1": fov1 if fov1 > 0.0 else fov0, "shake": shake, "ease": ease_k}
	_update_camera(0.0)


func _pt(v: Variant) -> Vector3:
	if v is Callable:
		return (v as Callable).call()
	return v


func _update_camera(delta: float) -> void:
	if _shot.is_empty() or cam == null:
		return
	_shot.t = float(_shot.t) + delta
	var k := clampf(float(_shot.t) / float(_shot.dur), 0.0, 1.0)
	var e: float = float(_shot.ease)
	var s := k if e <= 0.0 else ease(k, -e)
	var p := _pt(_shot.p0).lerp(_pt(_shot.p1), s)
	var l := _pt(_shot.l0).lerp(_pt(_shot.l1), s)
	# tomadas que seguem alguém: suaviza (a cabeça mexe com a animação)
	if _shot.p0 is Callable or _shot.l0 is Callable:
		if _shot.has("cp"):
			var kk := 1.0 - exp(-7.0 * delta)
			p = (_shot.cp as Vector3).lerp(p, kk)
			l = (_shot.cl as Vector3).lerp(l, kk)
		_shot["cp"] = p
		_shot["cl"] = l
	_shake_t += delta
	var sh: float = _shot.shake
	if sh > 0.0:
		p += Vector3(sin(_shake_t * 1.7) + sin(_shake_t * 4.3) * 0.4, sin(_shake_t * 2.1 + 1.0) * 0.8 + sin(_shake_t * 5.1) * 0.3,
			sin(_shake_t * 1.3 + 2.0)) * sh * 0.03
		l += Vector3(sin(_shake_t * 2.4 + 0.5), sin(_shake_t * 1.9), 0.0) * sh * 0.04
	cam.global_position = p
	if p.distance_squared_to(l) > 0.0001:
		var up := Vector3.UP if absf((l - p).normalized().y) < 0.98 else Vector3.BACK
		cam.look_at(l, up)
	cam.fov = lerpf(float(_shot.fov0), float(_shot.fov1), s)


# ================================================================ tela: faixas, legenda, títulos, fade

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 100
	_ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ui)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(root)
	for top in [true, false]:
		var r := ColorRect.new()
		r.color = Color.BLACK
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.anchor_left = 0.0
		r.anchor_right = 1.0
		r.anchor_top = 0.0 if top else 1.0
		r.anchor_bottom = 0.0 if top else 1.0
		root.add_child(r)
		_bars.append(r)
	_set_bars(0.0)
	_sub = RichTextLabel.new()
	_sub.bbcode_enabled = true
	_sub.fit_content = true
	_sub.scroll_active = false
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub.anchor_left = 0.1
	_sub.anchor_right = 0.9
	_sub.anchor_top = 0.79
	_sub.anchor_bottom = 0.88
	_sub.add_theme_font_size_override("normal_font_size", 26)
	_sub.add_theme_font_size_override("bold_font_size", 26)
	_sub.add_theme_color_override("default_color", Color(0.97, 0.95, 0.9))
	_sub.add_theme_constant_override("outline_size", 8)
	_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_sub)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)
	_title = Label.new()
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 46)
	_title.add_theme_color_override("font_color", Color(0.98, 0.93, 0.8))
	_title.add_theme_constant_override("outline_size", 10)
	_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_title.modulate.a = 0.0
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_title)
	_title2 = Label.new()
	_title2.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title2.offset_top = 70
	_title2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title2.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title2.add_theme_font_size_override("font_size", 24)
	_title2.add_theme_color_override("font_color", Color(0.85, 0.8, 0.7))
	_title2.add_theme_constant_override("outline_size", 6)
	_title2.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_title2.modulate.a = 0.0
	_title2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_title2)
	# "Segure para pular" (canto de cima, à direita)
	_skip_btn = Control.new()
	_skip_btn.anchor_left = 1.0
	_skip_btn.anchor_right = 1.0
	_skip_btn.offset_left = -250
	_skip_btn.offset_right = -24
	_skip_btn.offset_top = 22
	_skip_btn.offset_bottom = 68
	_skip_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_skip_btn)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.45)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip_btn.add_child(bg)
	_skip_fill = ColorRect.new()
	_skip_fill.color = Color(0.95, 0.8, 0.45, 0.55)
	_skip_fill.anchor_bottom = 1.0
	_skip_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip_btn.add_child(_skip_fill)
	var sl := Label.new()
	sl.text = "Segure para pular  ▶▶"
	sl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sl.add_theme_font_size_override("font_size", 19)
	sl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip_btn.add_child(sl)
	_skip_btn.gui_input.connect(_on_skip_input)
	_skip_btn.modulate.a = 0.75


func _on_skip_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch or e is InputEventMouseButton:
		var pressed: bool = e.pressed
		_skip_hold = 0.0 if pressed else -1.0
		_skip_btn.accept_event()


func _update_skip(delta: float) -> void:
	if _skip_btn == null:
		return
	var key := Input.is_key_pressed(KEY_ESCAPE) or Input.is_key_pressed(KEY_BACKSPACE)
	if key and _skip_hold < 0.0:
		_skip_hold = 0.0
		_key_hold = true
	elif not key and _key_hold:
		_key_hold = false
		_skip_hold = -1.0
	if _skip_hold >= 0.0:
		_skip_hold += delta
		if _skip_hold >= SKIP_HOLD:
			_skip_hold = -1.0
			request_skip()
	_skip_fill.anchor_right = clampf(maxf(_skip_hold, 0.0) / SKIP_HOLD, 0.0, 1.0)
	_skip_btn.visible = not done and not skipped


func _set_bars(k: float) -> void:
	var h := 0.11 * k
	_bars[0].anchor_bottom = h
	_bars[1].anchor_top = 1.0 - h
	for b in _bars:
		b.offset_top = 0
		b.offset_bottom = 0


func bars(on: bool, t := 1.2) -> void:
	var from := _bars[0].anchor_bottom / 0.11
	var tw := create_tween()
	tw.tween_method(_set_bars, from, 1.0 if on else 0.0, t)


func fade_to(alpha: float, t := 1.0) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", alpha, t)


func fade_alpha() -> float:
	return _fade.color.a


## Legenda: "Nome: fala". Some depois de `dur` s (0 = fica até a próxima).
func say(who: String, text: String, dur := 3.0, col := Color(0.95, 0.8, 0.45)) -> void:
	var c := col.to_html(false)
	_sub.text = ("[center][b][color=#%s]%s:[/color][/b] %s[/center]" % [c, who, text]) if who != "" else "[center][i]%s[/i][/center]" % text
	_sub.modulate.a = 1.0
	if dur > 0.0:
		var my := _sub.text
		get_tree().create_timer(dur, false).timeout.connect(func() -> void:
			if _sub.text == my:
				var tw := create_tween()
				tw.tween_property(_sub, "modulate:a", 0.0, 0.25))


func clear_sub() -> void:
	_sub.text = ""


func title_card(text: String, sub := "", hold := 3.0, fade := 1.0) -> void:
	_title.text = text
	_title2.text = sub
	var tw := create_tween()
	tw.tween_property(_title, "modulate:a", 1.0, fade)
	tw.parallel().tween_property(_title2, "modulate:a", 1.0, fade * 1.3)
	tw.tween_interval(hold)
	tw.tween_property(_title, "modulate:a", 0.0, fade)
	tw.parallel().tween_property(_title2, "modulate:a", 0.0, fade)


func title_visible() -> bool:
	return _title.modulate.a > 0.05


func subtitle_text() -> String:
	return _sub.text


func bars_amount() -> float:
	return _bars[0].anchor_bottom / 0.11


# ================================================================ som

func music(path: String, t := 2.0, db := -6.0) -> void:
	var old := _music[_music_i]
	_music_i = 1 - _music_i
	var nw := _music[_music_i]
	var st := load(path) as AudioStream if ResourceLoader.exists(path) else null
	if st == null:
		return
	nw.stream = st
	nw.volume_db = -40.0
	nw.play()
	var tw := create_tween()
	tw.tween_property(nw, "volume_db", db, t)
	tw.parallel().tween_property(old, "volume_db", -80.0, t)
	tw.tween_callback(old.stop)


func music_fade(t := 2.0) -> void:
	for m in _music:
		var tw := create_tween()
		tw.tween_property(m, "volume_db", -80.0, t)
		tw.tween_callback(m.stop)


## Ambiente em loop (pelo nome do som do Sfx). db = -80 desliga (com fade).
func amb(n: String, db: float, t := 1.5) -> void:
	var p: AudioStreamPlayer = _amb.get(n)
	if p == null:
		if db <= -79.0:
			return
		p = AudioStreamPlayer.new()
		var st := Sfx.stream(StringName(n))
		if st is AudioStreamWAV:
			st = (st as AudioStreamWAV).duplicate()
			(st as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			(st as AudioStreamWAV).loop_end = int(st.get_length() * (st as AudioStreamWAV).mix_rate)
		p.stream = st
		p.volume_db = -60.0
		add_child(p)
		_amb[n] = p
		p.play()
	var tw := create_tween()
	tw.tween_property(p, "volume_db", db, t)
	if db <= -79.0:
		tw.tween_callback(p.stop)
	elif not p.playing:
		p.play()


func sfx(n: StringName, at: Vector3, db := 0.0) -> void:
	Sfx.play_3d(n, at, db, 0.03)
