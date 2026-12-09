class_name HorseCareMenu
extends RefCounted
## "Cuidar" do cavalo (botão secundário perto dele): afagar, dar comida, escovar, trocar sela,
## manta e barda, e ver a condição. Cada cuidado tem animação: o jogador vai até o pescoço do
## cavalo (lado esquerdo), vira para ele e o cavalo vira a cabeça para o dono.

const FOODS := [&"carrot", &"oats", &"soda_can", &"wheat", &"bread"]


static func open(p: PlayerController, h: Horse) -> void:
	var c := h.care
	var inv := p.inventory
	var opts: Array = []
	opts.append({"text": "Afagar", "cb": func() -> void: _do(p, h, &"pet_horse", false, func() -> String: return c.pet())})
	for id: StringName in FOODS:
		var n := inv.count_of(id)
		if n > 0:
			var d := Items.get_item(id)
			opts.append({"text": "Dar %s (%d)" % [d.display_name.to_lower() if d else String(id), n], "cb": func() -> void:
				if inv.count_of(id) <= 0:
					return
				_do(p, h, &"feed_horse", false, func() -> String:
					inv.consume(id, 1)
					return c.feed(id))})
	var brush := inv.count_of(&"horse_brush") > 0
	opts.append({"text": "Escovar" + (" (escova)" if brush else " com a mão"), "cb": func() -> void:
		_do(p, h, &"brush_horse", true, func() -> String: return c.brush(brush))})
	opts.append({"text": "Equipamento…", "cb": func() -> void: _gear_menu(p, h)})
	opts.append({"text": "Fechar", "cb": func() -> void: ChoicePanel.close()})
	ChoicePanel.show_choices(c.status_text(), opts, false)


static func _gear_menu(p: PlayerController, h: Horse) -> void:
	var c := h.care
	var inv := p.inventory
	var opts: Array = []
	for id: StringName in HorseCare.GEAR:
		if inv.count_of(id) > 0:
			var g: Dictionary = HorseCare.GEAR[id]
			opts.append({"text": "Pôr %s" % g.name, "cb": func() -> void:
				if inv.count_of(id) <= 0:
					return
				inv.consume(id, 1)
				var old := c.equip(id)
				if old != &"" and old != &"saddle_basic":
					inv.add_item(old, 1)
				Sfx.play_3d(&"bag", h.global_position + Vector3.UP * 1.4, 0.0)
				Events.notify.emit("%s agora usa %s." % [h.horse_name, String(g.name).to_lower()])
				_gear_menu(p, h)})
	for slot: String in ["saddle", "blanket", "barding"]:
		var cur: StringName = c.gear.get(slot, &"")
		if cur != &"" and cur != &"saddle_basic":
			var g2: Dictionary = HorseCare.GEAR[cur]
			opts.append({"text": "Tirar %s" % String(g2.name).to_lower(), "cb": func() -> void:
				var old := c.unequip(slot)
				if old != &"":
					inv.add_item(old, 1)
				_gear_menu(p, h)})
	if opts.is_empty():
		opts.append({"text": "Nenhum arreio na bolsa (o cavalariço vende)", "cb": func() -> void: open(p, h)})
	opts.append({"text": "Voltar", "cb": func() -> void: open(p, h)})
	ChoicePanel.show_choices(c.status_text(), opts, false)


## Vai até o pescoço do cavalo, vira para ele, faz o cuidado (animação) e no meio dela aplica.
static func _do(p: PlayerController, h: Horse, anim: StringName, pose: bool, apply: Callable) -> void:
	ChoicePanel.close()
	if p.is_busy() or h.is_occupied():
		return
	var spot := h.care.care_spot()
	var tw := p.create_tween()
	var to := Vector3(spot.origin.x, p.global_position.y, spot.origin.z)
	var walk := minf(p.global_position.distance_to(to) / 1.3, 1.2)
	p.set("_busy", walk + 0.2)
	tw.tween_property(p, "global_position", to, maxf(walk, 0.15))
	p.face_dir(-spot.basis.z)
	var was_tied := h.tethered
	h.tethered = true
	var look := h.care.get("_look") as HorseLook
	if look:
		look.target = p.global_position + Vector3.UP * 1.3
		look.weight = 1.0
	tw.tween_callback(func() -> void:
		p.face_dir(-spot.basis.z)
		var len := 3.2
		if pose:
			p.animator().set_pose(anim)
		else:
			len = p.animator().play_use(anim)
		p.set("_busy", len)
		var face := p.animator().face
		p.get_tree().create_timer(len * 0.55, false).timeout.connect(func() -> void:
			var msg: String = apply.call()
			Events.notify.emit(msg)
			if face:
				face.express(&"smile", 0.8, 1.5))
		p.get_tree().create_timer(len, false).timeout.connect(func() -> void:
			if pose:
				p.animator().set_pose(&"")
			h.tethered = was_tied
			SaveGame.request("cuidou do cavalo")))
