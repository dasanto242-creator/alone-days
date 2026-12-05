class_name BossBrain
extends Node
## Ataques próprios de cada chefe, por cima da luta normal do corpo (bandido ou fera):
##   abade      — "Ergam-se!": chama mortos-vivos; golpe de báculo que empurra.
##   rei        — Varredura real (aviso no chão, meia-lua de 3,5 m na frente: pule ou esquive);
##                chama a guarda real em 2/3 e 1/3 da vida.
##   golem      — Golpe sísmico (anel no chão cresce; acerta tudo a 5 m que estiver no chão);
##                de frente as flechas quase não entram, pelas costas dói o dobro.
##   sentinela  — Investida (corre em linha reta) e golpe sísmico menor.
##   mae        — fera gigante: uiva e chama rastejantes; investida que derruba.
## Barra de vida do chefe no alto da tela enquanto a luta dura. Ao cair: abre a grade da arena,
## conta como feito e larga o espólio dele.

@export var kind := "rei"
@export var title := "Chefe"

var _body: Node3D
var _t := 6.0
var _summons := 0
var _bar: ProgressBar
var _label: Label
var _layer: CanvasLayer
var _dead := false
var _player: PlayerController


func _ready() -> void:
	_body = get_parent() as Node3D
	_player = get_tree().get_first_node_in_group("player") as PlayerController


func _process(delta: float) -> void:
	if _body == null or not is_instance_valid(_body) or _dead:
		return
	if _body.call("is_dead"):
		_on_death()
		return
	if _player == null:
		return
	var d := _body.global_position.distance_to(_player.global_position)
	if d > 40.0:
		_show_bar(false)
		return
	_show_bar(true)
	var hp: float = float(_body.get("health"))
	var mx: float = float(_body.get("max_health"))
	_bar.value = hp / mx * 100.0
	_t -= delta
	# chamados de reforço em 2/3 e 1/3
	if kind in ["abade", "rei", "mae"] and ((hp < mx * 0.66 and _summons == 0) or (hp < mx * 0.33 and _summons == 1)):
		_summons += 1
		_summon()
	if _t > 0.0 or d > 14.0:
		return
	match kind:
		"abade":
			_t = randf_range(10.0, 13.0)
			_summon()
		"rei":
			_t = randf_range(7.0, 9.0)
			_telegraph(3.6, 1.0, 1.15, true)
		"golem":
			_t = randf_range(8.0, 10.0)
			_telegraph(5.2, 1.2, 1.3, false)
		"sentinela":
			_t = randf_range(7.0, 9.0)
			if randf() < 0.5:
				_dash()
			else:
				_telegraph(4.0, 1.0, 1.0, false)
		"mae":
			_t = randf_range(8.0, 11.0)
			if randf() < 0.5:
				_dash()
			else:
				_summon()


func _show_bar(on: bool) -> void:
	if _layer == null:
		_layer = CanvasLayer.new()
		_layer.layer = 6
		var box := VBoxContainer.new()
		box.set_anchors_preset(Control.PRESET_CENTER_TOP)
		box.position = Vector2(-260, 48)
		box.custom_minimum_size = Vector2(520, 0)
		_label = Label.new()
		_label.text = title
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.add_theme_font_size_override("font_size", 20)
		_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.6))
		_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		_label.add_theme_constant_override("outline_size", 6)
		box.add_child(_label)
		_bar = ProgressBar.new()
		_bar.show_percentage = false
		_bar.custom_minimum_size = Vector2(520, 14)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0, 0, 0, 0.6)
		var fg := StyleBoxFlat.new()
		fg.bg_color = Color(0.7, 0.12, 0.08)
		_bar.add_theme_stylebox_override("background", bg)
		_bar.add_theme_stylebox_override("fill", fg)
		box.add_child(_bar)
		_layer.add_child(box)
		add_child(_layer)
	_layer.visible = on


func _summon() -> void:
	var n := 2
	var what := "rastejante" if kind == "mae" else "esqueleto"
	Events.notify.emit({"abade": "%s: \"Ergam-se, irmãos!\"" % title, "rei": "%s: \"Guarda! A mim!\"" % title,
		"mae": "Um uivo ecoa pela caverna — algo responde no escuro."}.get(kind, "Reforços!"))
	for k in n:
		var a := k * PI + randf()
		var p := _body.global_position + Vector3(cos(a), 0.3, sin(a)) * 4.0
		var f := DungeonFoes.spawn(_body.get_parent(), what, p)
		if f is Bandit:
			(f as Bandit).call_deferred("_alert")


## Aviso no chão (anel/meia-lua vermelha que cresce) e depois o golpe: acerta quem estiver
## dentro e no chão (pulo e esquiva escapam).
func _telegraph(radius: float, wait: float, dmg_mult: float, front_only: bool) -> void:
	if _body is Bandit:
		(_body as Bandit).call("_set_block", false)
		(_body.get_node("Visual") as SurvivorAnimator).play_combat(&"sw_heavy", 0.8)
	var ring := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.02
	cm.radial_segments = 32
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.2, 0.1, 0.35)
	cm.material = m
	ring.mesh = cm
	_body.get_parent().add_child(ring)
	var fwd := -_body.global_basis.z
	ring.global_position = _body.global_position + Vector3.UP * 0.05 + (fwd * radius * 0.4 if front_only else Vector3.ZERO)
	ring.scale = Vector3(0.1, 1, 0.1)
	var tw := ring.create_tween()
	tw.tween_property(ring, "scale", Vector3.ONE, wait)
	tw.tween_callback(func() -> void:
		Sfx.play_3d(&"tree_fall", ring.global_position, 2.0)
		if is_instance_valid(_player) and is_instance_valid(_body):
			var to := _player.global_position - ring.global_position
			to.y = 0.0
			var inside := to.length() < radius
			if front_only and inside:
				inside = (-_body.global_basis.z).dot((_player.global_position - _body.global_position).normalized()) > -0.1
			var dodging: bool = _player.combat != null and _player.combat.is_invulnerable()
			if inside and _player.is_on_floor() and not dodging:
				_player.take_hit(float(_body.get("damage")) * dmg_mult, _body)
				_player.velocity += to.normalized() * 7.0 + Vector3.UP * 3.0
				BloodEffect.spawn(_player.get_parent(), _player.global_position + Vector3.UP, Vector3.UP)
			if _player.camera_rig():
				_player.camera_rig().add_shake(0.4)
		ring.queue_free())


func _dash() -> void:
	if _body is Animal:
		(_body as Animal)._threat = _player
		(_body as Animal)._set_state(Animal.S.CHARGE)
		return
	var to := _player.global_position - _body.global_position
	to.y = 0.0
	Events.notify.emit("%s avança!" % title)
	var tw := _body.create_tween()
	var dest := _body.global_position + to.normalized() * minf(to.length() + 2.0, 12.0)
	tw.tween_property(_body, "global_position", Vector3(dest.x, _body.global_position.y, dest.z), 0.7)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_player) and _player.global_position.distance_to(_body.global_position) < 2.2:
			_player.receive_attack(_body, float(_body.get("damage")) * 1.2, true))


func _on_death() -> void:
	_dead = true
	_show_bar(false)
	Events.notify.emit("%s caiu! O silêncio volta às pedras." % title)
	Reputation.deed("chefes", _body.global_position)
	Reputation.deed("ruinas")
	Dungeons.boss_down(_body)
