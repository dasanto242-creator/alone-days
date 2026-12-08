class_name WeaponHud
extends Control
## Mira no centro da tela (com pistola em mãos) e contador de munição.
## A mira fica vermelha por um instante quando um tiro/golpe acerta algo.

var _kind := ItemData.WeaponKind.NONE
var _hit_flash := 0.0
var _ammo_label: Label
var _gap := 6.0
var _weapons: WeaponHandler
var _was_aiming := false
var _marker_t := 0.0
var _marker_kind := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ammo_label = Label.new()
	_ammo_label.add_theme_font_size_override("font_size", 18)
	_ammo_label.add_theme_color_override("font_color", UiTheme.TEXT)
	_ammo_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_ammo_label.add_theme_constant_override("shadow_offset_x", 1)
	_ammo_label.add_theme_constant_override("shadow_offset_y", 1)
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_label.anchor_left = 1.0
	_ammo_label.anchor_right = 1.0
	_ammo_label.offset_left = -260
	_ammo_label.offset_right = -20
	_ammo_label.offset_top = 120
	_ammo_label.offset_bottom = 146
	add_child(_ammo_label)
	Events.weapon_state_changed.connect(_on_weapon_state_changed)
	Events.hit_landed.connect(func(_t: Node, _a: float, _p: Vector3) -> void: _hit_flash = 0.25)
	Events.hit_feedback.connect(func(kind: String) -> void:
		if kind in ["hit", "head", "kill"]:
			_marker_kind = kind
			_marker_t = 0.38 if kind != "hit" else 0.25
			queue_redraw())
	# barras de vida/postura dos inimigos na luta
	var bars := EnemyBars.new()
	bars.name = "EnemyBars"
	add_child(bars)
	Events.modal_changed.connect(func(open: bool) -> void: visible = not open)


func _process(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(_hit_flash - delta, 0.0)
		queue_redraw()
	if _marker_t > 0.0:
		_marker_t = maxf(_marker_t - delta, 0.0)
		queue_redraw()
	if _kind != ItemData.WeaponKind.PISTOL and _kind != ItemData.WeaponKind.BOW:
		return
	# a mira abre quando a arma fica imprecisa (andando, correndo, pulando) e fecha parado
	if _weapons == null or not is_instance_valid(_weapons):
		var p := get_tree().get_first_node_in_group("player")
		_weapons = p.get_node_or_null("Weapons") as WeaponHandler if p else null
	if _weapons:
		if _kind == ItemData.WeaponKind.BOW and _weapons.aiming != _was_aiming:
			_was_aiming = _weapons.aiming
			queue_redraw()
		if _kind == ItemData.WeaponKind.BOW and _weapons.aiming:
			queue_redraw()   # anel da puxada
		var cam := get_viewport().get_camera_3d()
		var px_per_deg := size.y / (cam.fov if cam else 70.0)
		var target := 4.0 + _weapons.current_spread_degrees() * px_per_deg
		var g := lerpf(_gap, target, 1.0 - exp(-10.0 * delta))
		if absf(g - _gap) > 0.05:
			_gap = g
			queue_redraw()


func _on_weapon_state_changed(kind: int, ammo_text: String, _has_weapons: bool) -> void:
	_kind = kind
	var label := "ARCO  " if kind == ItemData.WeaponKind.BOW else "PISTOLA  "
	_ammo_label.text = (label + ammo_text) if not ammo_text.is_empty() else ""
	queue_redraw()


func _draw() -> void:
	if _kind == ItemData.WeaponKind.BOW:
		# arco: círculo que fecha conforme a mira firma (só mirando)
		if _weapons == null or not _weapons.aiming:
			return
		var cc := size * 0.5
		var col := UiTheme.DANGER if _hit_flash > 0.0 else Color(0.95, 0.93, 0.85, 0.9)
		var r := 6.0 + _gap
		draw_arc(cc, r, 0, TAU, 32, Color(0, 0, 0, 0.45), 3.5)
		draw_arc(cc, r, 0, TAU, 32, col, 1.6)
		draw_circle(cc, 2.0, col)
		# anel da puxada: enche com a força; dourado piscando = solte agora (tiro perfeito)
		var p := _weapons.bow_power()
		var full := _weapons.bow_full_for()
		var pr := r + 7.0
		draw_arc(cc, pr, 0, TAU, 40, Color(0, 0, 0, 0.35), 4.0)
		if p > 0.0:
			var gold := Color(1.0, 0.78, 0.3)
			var pc := Color(0.95, 0.95, 0.9, 0.85)
			if full >= 0.0 and full <= WeaponHandler.PERFECT_WINDOW:
				pc = gold.lerp(Color.WHITE, 0.5 + 0.5 * sin(full * 40.0))
			elif full > WeaponHandler.PERFECT_WINDOW:
				pc = gold * Color(1, 1, 1, 0.8)
			draw_arc(cc, pr, -PI * 0.5, -PI * 0.5 + TAU * p, 40, pc, 2.6)
		_draw_marker(cc)
		return
	if _kind != ItemData.WeaponKind.PISTOL:
		return
	var c := size * 0.5
	var color := UiTheme.DANGER if _hit_flash > 0.0 else Color(0.92, 0.92, 0.86, 0.85)
	var gap := _gap
	var length := 9.0
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(c + dir * gap, c + dir * (gap + length), Color(0, 0, 0, 0.5), 4.0)
		draw_line(c + dir * gap, c + dir * (gap + length), color, 2.0)
	draw_circle(c, 1.8, color)
	_draw_marker(c)


## Marcador de acerto em X: branco = acertou, dourado = na cabeça, vermelho = abateu.
func _draw_marker(c: Vector2) -> void:
	if _marker_t <= 0.0:
		return
	var col := Color(1, 1, 1)
	if _marker_kind == "head":
		col = Color(1.0, 0.8, 0.3)
	elif _marker_kind == "kill":
		col = Color(1.0, 0.25, 0.2)
	col.a = clampf(_marker_t / 0.2, 0.0, 1.0)
	var k := 1.0 + (0.38 - _marker_t) * 0.8
	for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var a: Vector2 = c + d.normalized() * 9.0 * k
		var b: Vector2 = c + d.normalized() * (17.0 if _marker_kind != "hit" else 14.0) * k
		draw_line(a, b, Color(0, 0, 0, col.a * 0.6), 4.0)
		draw_line(a, b, col, 2.2)
