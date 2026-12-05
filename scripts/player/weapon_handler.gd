class_name WeaponHandler
extends Node
## Empunhar e guardar armas. Fica como filho do Player.
## A espada fica na bainha, na cintura (lado esquerdo); o escudo nas costas. Ao empunhar, a mão
## direita cruza o corpo e saca a espada, e o escudo vai para o braço esquerdo.
## Os golpes da arma branca ficam no MeleeCombat (sequências, golpe forte, defesa, esquiva).

const MELEE_HIT_DELAY := 0.33   # momento do golpe dentro da animação (s)
const RELOAD_TIME := 1.2

var wielded_slot := -1           # -1 = mãos livres, ou ItemData.Slot.MELEE / SIDEARM
var _cooldown := 0.0
var _busy := 0.0                 # golpe ou recarga em andamento
var _player: PlayerController


func _ready() -> void:
	_player = get_parent() as PlayerController
	_player.inventory.changed.connect(_on_inventory_changed)
	_emit_state.call_deferred()


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_busy = maxf(_busy - delta, 0.0)
	if _player.stats.is_dead:
		return
	if Input.is_action_just_pressed("weapon"):
		cycle_weapon()
	for i in 4:
		if Input.is_action_just_pressed("weapon_%d" % (i + 1)):
			select_entry(i)
	if Input.is_action_just_pressed("aim"):
		set_aiming(not aiming)
	# mira cai sozinha ao correr, entrar em ação de corpo inteiro ou trocar de arma
	if aiming and (_player.is_sprinting or _player.is_busy() or _player.in_vehicle() or not can_aim()):
		set_aiming(false)
	if Input.is_action_just_pressed("reload"):
		reload()
	if Input.is_action_just_pressed("attack"):
		attack()
	_bow_tick()


## Mirar: só com arma de fogo em mãos. Câmera sobre o ombro com zoom, arma na linha dos olhos,
## tiro bem mais preciso e passos mais lentos.
var aiming := false


func can_aim() -> bool:
	var d := wielded_data()
	return d != null and d.weapon_kind in [ItemData.WeaponKind.PISTOL, ItemData.WeaponKind.BOW]


func has_bow_in_hand() -> bool:
	var d := wielded_data()
	return d != null and d.weapon_kind == ItemData.WeaponKind.BOW


func set_aiming(on: bool) -> void:
	on = on and can_aim() and not _player.in_vehicle()
	if on == aiming:
		return
	aiming = on
	if on and _player.is_sprinting:
		_player.call("_set_sprinting", false)
	_player.animator().set_aim(on)
	if has_bow_in_hand():
		_player.face_camera = on
		if on:
			_bow_draw()
		else:
			_bow_release_string()
	if _player.camera_rig():
		# arco: câmera um pouco mais afastada e ao lado (o corpo fica de lado ao puxar a corda)
		var bow := has_bow_in_hand()
		_player.camera_rig().aim_distance = 1.9 if bow else 1.25
		_player.camera_rig().aim_shoulder = 0.8 if bow else 0.58
		_player.camera_rig().aiming = on
	Events.aim_changed.emit(on)


func wielded_stack() -> ItemStack:
	return _player.inventory.equipped(wielded_slot) if wielded_slot >= 0 else null


func wielded_data() -> ItemData:
	var s := wielded_stack()
	return s.data() if s else null


func has_weapons() -> bool:
	var inv := _player.inventory
	return inv.equipped(ItemData.Slot.MELEE) != null or inv.equipped(ItemData.Slot.SIDEARM) != null \
		or inv.equipped(ItemData.Slot.RANGED) != null


## Armas para a barra de armas: primeiro as que estão no corpo (costas e coldre), depois as que
## estão na mochila. Cada entrada: {stack, slot, equipped, index (na mochila, ou -1)}. Máx. 4.
func weapon_entries() -> Array:
	var inv := _player.inventory
	var out := []
	for slot in [ItemData.Slot.MELEE, ItemData.Slot.RANGED, ItemData.Slot.SIDEARM]:
		var s := inv.equipped(slot)
		if s:
			out.append({"stack": s, "slot": slot, "equipped": true, "index": -1})
	for i in inv.stacks.size():
		var d := inv.stacks[i].data()
		if d and d.is_weapon() and d.equip_slot != ItemData.Slot.NONE and out.size() < 4:
			out.append({"stack": inv.stacks[i], "slot": d.equip_slot, "equipped": false, "index": i})
	return out


## Toque num espaço da barra de armas: empunha / guarda / troca pela arma da mochila.
func select_entry(i: int) -> void:
	if _busy > 0.0 or _player.is_busy():
		return
	var entries := weapon_entries()
	if i < 0 or i >= entries.size():
		return
	if _player.held != null and not _player.store_held():
		return
	var e: Dictionary = entries[i]
	if e.equipped:
		set_wielded(-1 if wielded_slot == e.slot else e.slot)
		return
	# arma da mochila: troca com a que está no corpo (a antiga vai para a mochila) e empunha
	if _player.inventory.equip(e.index):
		set_wielded(e.slot)
		var d := (e.stack as ItemStack).data()
		Events.notify.emit("Empunhou %s" % (d.display_name if d else "arma"))


## Mãos livres -> arma branca -> pistola -> mãos livres (pula o que não estiver equipado).
func cycle_weapon() -> void:
	if _busy > 0.0:
		return
	var order := [-1, ItemData.Slot.MELEE, ItemData.Slot.RANGED, ItemData.Slot.SIDEARM]
	var i := order.find(wielded_slot)
	for step in range(1, order.size() + 1):
		var slot: int = order[(i + step) % order.size()]
		if slot == -1 or _player.inventory.equipped(slot) != null:
			set_wielded(slot)
			return


## Sacar/guardar a espada: a arma só troca de lugar (bainha <-> mão) no quadro em que a mão
## chega no cabo.
const DRAW_SWAP := 0.27
const SHEATHE_SWAP := 0.42


func set_wielded(slot: int, animate := true) -> void:
	var old := wielded_slot
	if slot == old:
		return
	wielded_slot = slot
	if aiming and slot != ItemData.Slot.SIDEARM:
		set_aiming(false)
	_player.face_camera = slot == ItemData.Slot.SIDEARM  # pistola: corpo acompanha a câmera
	if old == ItemData.Slot.RANGED:
		_bow_release_string()
	var anim_ok := animate and not _player.is_busy() and not _player.in_vehicle() and _player.dragon == null
	if anim_ok and slot == ItemData.Slot.MELEE:
		_player.animator().play_action(&"draw_sword")
		_busy = 0.45
		Sfx.play_3d(&"sword_draw", _player.global_position + Vector3.UP * 1.0)
		get_tree().create_timer(DRAW_SWAP, false).timeout.connect(func() -> void:
			if wielded_slot == slot:
				_player.animator().set_wielded(slot, _player.inventory))
	elif anim_ok and old == ItemData.Slot.MELEE and slot == -1:
		_player.animator().play_action(&"sheathe_sword")
		_busy = 0.5
		get_tree().create_timer(SHEATHE_SWAP, false).timeout.connect(func() -> void:
			if wielded_slot == -1:
				_player.animator().set_wielded(-1, _player.inventory)
				Sfx.play_3d(&"sword_draw", _player.global_position + Vector3.UP * 1.0, -6.0))
	else:
		_player.animator().set_wielded(slot, _player.inventory)
	_emit_state()


func attack() -> void:
	var d := wielded_data()
	if d == null or _cooldown > 0.0 or _busy > 0.0 or _player.is_busy():
		return
	if d.weapon_kind == ItemData.WeaponKind.BOW:
		_bow_attack()
		return
	if d.weapon_kind == ItemData.WeaponKind.MELEE:
		if _player.combat == null:
			_melee(d)
	elif d.weapon_kind == ItemData.WeaponKind.PISTOL:
		_shoot(d)


func reload() -> void:
	var s := wielded_stack()
	var d := wielded_data()
	if d == null or d.weapon_kind != ItemData.WeaponKind.PISTOL or _busy > 0.0:
		return
	var missing := d.magazine_size - s.loaded
	var available := _player.inventory.count_of(d.ammo_item)
	if missing <= 0:
		return
	if available <= 0:
		Events.notify.emit("Sem munição na mochila")
		return
	_busy = RELOAD_TIME
	if aiming:
		set_aiming(false)  # baixa a arma para recarregar
	_player.animator().play_action(&"reload_pistol")
	Sfx.play_3d(&"reload", _player.global_position + Vector3.UP * 1.2)
	await get_tree().create_timer(RELOAD_TIME * 0.7).timeout
	if wielded_stack() != s:
		return
	s.loaded += _player.inventory.consume(d.ammo_item, mini(missing, available))
	_emit_state()


# ---------------------------------------------------------------- golpe

func _melee(d: ItemData) -> void:
	if _player.stats.stamina < d.attack_stamina:
		Events.notify.emit("Sem fôlego")
		return
	_player.stats.spend_stamina(d.attack_stamina)
	_cooldown = d.attack_cooldown
	_busy = d.attack_cooldown * 0.8
	_player.animator().play_action(&"attack_melee")
	get_tree().create_timer(0.18).timeout.connect(
		func() -> void: Sfx.play_3d(&"swing", _player.global_position + Vector3.UP * 1.3))
	Events.noise_emitted.emit(_player.global_position, 5.0, _player)
	await get_tree().create_timer(MELEE_HIT_DELAY).timeout
	if _player.stats.is_dead:
		return
	var forward := _player.facing()
	var center := _player.global_position + Vector3.UP * 1.1 + forward * d.attack_range * 0.6
	var shape := SphereShape3D.new()
	shape.radius = d.attack_range * 0.5
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis(), center)
	query.collision_mask = 1 | 4 | 16
	query.exclude = [_player.get_rid()]
	var hit_something := false
	for result in _player.get_world_3d().direct_space_state.intersect_shape(query, 8):
		var target: Object = result.collider
		if target.has_method("apply_damage"):
			target.apply_damage(d.damage, _player, center)
			Events.hit_landed.emit(target, d.damage, center)
			hit_something = true
	if hit_something:
		GameSettings.vibrate(25, 0.7)
		_wear(wielded_stack(), 2.0)


func _wear(s: ItemStack, amount: float) -> void:
	if s == null or s.data().max_durability <= 0.0:
		return
	s.durability = maxf(s.durability - amount, 0.0)
	if s.durability <= 0.0:
		Events.notify.emit("%s quebrou" % s.data().display_name)
		_player.inventory.take_equipment(wielded_slot)
		set_wielded(-1, false)


# ---------------------------------------------------------------- tiro

func _shoot(d: ItemData) -> void:
	var s := wielded_stack()
	if s.loaded <= 0:
		_cooldown = 0.3
		Sfx.play_3d(&"gun_empty", _player.global_position + Vector3.UP * 1.2)
		Events.notify.emit("Sem munição — recarregue" if _player.inventory.count_of(d.ammo_item) > 0 else "Sem munição")
		return
	s.loaded -= 1
	_cooldown = d.attack_cooldown
	_player.snap_to_camera()
	_player.animator().play_action(&"fire_pistol_aim" if aiming else &"fire_pistol")
	_player.animator().muzzle_flash()
	Sfx.play_3d(&"gunshot", _player.global_position + Vector3.UP * 1.4)
	Events.noise_emitted.emit(_player.global_position, 45.0, _player)  # tiro: ouvido de longe
	_player.camera_rig().add_recoil(1.6)
	GameSettings.vibrate(18, 0.6)
	# o tiro sai do centro da tela (mira), a partir da câmera
	var cam := _player.get_viewport().get_camera_3d()
	var from := cam.global_position
	var dir := -cam.global_basis.z
	# atirar andando/correndo é menos preciso; agachado e parado é o mais firme
	var spread := deg_to_rad(current_spread_degrees())
	if spread > 0.0:
		var right := cam.global_basis.x
		var up := cam.global_basis.y
		var a := randf() * TAU
		var r := sqrt(randf()) * spread
		dir = (dir + (right * cos(a) + up * sin(a)) * tan(r)).normalized()
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * d.attack_range, 1 | 4 | 16)
	query.exclude = [_player.get_rid()]
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		# marca de bala só em superfícies fixas; corpos que se mexem (zumbi, item, porta) não
		# podem ficar com a marca "flutuando" quando saem do lugar — zumbi solta sangue
		var col: Object = hit.collider
		if col is StaticBody3D or col is CSGShape3D:
			ImpactEffect.spawn(_player.get_parent(), hit.position, hit.normal)
		elif col is Node3D and not col.has_method("receive_attack"):
			var fx := ImpactEffect.spawn(_player.get_parent(), hit.position, hit.normal)
			fx.reparent(col as Node3D)
		if hit.collider.has_method("apply_damage"):
			hit.collider.apply_damage(d.damage, _player, hit.position)
			Events.hit_landed.emit(hit.collider, d.damage, hit.position)
	_emit_state()


# ---------------------------------------------------------------- estado

func _on_inventory_changed() -> void:
	# arma que estava na mão foi largada/desequipada
	if wielded_slot >= 0 and _player.inventory.equipped(wielded_slot) == null:
		set_wielded(-1, false)
	else:
		_player.animator().set_wielded(wielded_slot, _player.inventory)
		_emit_state()


## Imprecisão atual da arma (graus): cresce com a velocidade e no ar, diminui agachado.
func current_spread_degrees() -> float:
	var speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	var deg := 0.35 + minf(speed, 5.0) * 1.1
	if aiming:
		deg *= 0.3
	if not _player.is_on_floor():
		deg += 4.0
	if _player.is_crouching:
		deg *= 0.6
	return deg


func ammo_text() -> String:
	var d := wielded_data()
	if d and d.weapon_kind == ItemData.WeaponKind.BOW:
		var aid := arrow_id()
		var nm: String = {&"arrow": "flechas", &"arrow_broad": "de caça", &"arrow_bodkin": "perfurantes"}.get(aid, "flechas")
		return "%d %s" % [_player.inventory.count_of(aid), nm]
	if d == null or d.weapon_kind != ItemData.WeaponKind.PISTOL:
		return ""
	return "%d/%d  (+%d)" % [wielded_stack().loaded, d.magazine_size, _player.inventory.count_of(d.ammo_item)]


func _emit_state() -> void:
	Events.weapons_changed.emit()
	var d := wielded_data()
	Events.weapon_state_changed.emit(d.weapon_kind if d else ItemData.WeaponKind.NONE, ammo_text(), has_weapons())


# ---------------------------------------------------------------- arco

## Flecha escolhida (comum, de caça, perfurante). Sem dela na bolsa, usa a que tiver.
var arrow_kind: StringName = &"arrow"
const ARROWS: Array[StringName] = [&"arrow", &"arrow_broad", &"arrow_bodkin"]


func arrow_id() -> StringName:
	if _player.inventory.count_of(arrow_kind) > 0:
		return arrow_kind
	for a in ARROWS:
		if _player.inventory.count_of(a) > 0:
			return a
	return arrow_kind


func choose_arrows(id: StringName) -> void:
	arrow_kind = id
	_emit_state()

## Arco: ao mirar a mão direita pega uma flecha na aljava, encaixa e puxa até o queixo
## (~0,65 s). Com a corda puxada, Atacar solta a flecha; a mão já busca a próxima (0,85 s por
## flecha). Tocar em Atacar sem estar mirando mira e atira assim que a corda estiver puxada.
const BOW_DRAW_TIME := 0.66
const BOW_REFIRE := 0.85
const ARROW_SPEED := 58.0

var _bow_ready_at := INF
var _bow_queued := false
var _bow_clock := 0.0
var _bow_timers: Array = []


func _bow_visual() -> Node3D:
	var w := _player.animator().weapon_node(ItemData.Slot.RANGED)
	return w if w and w.has_method("launch_point") else null


func _bow_draw() -> void:
	_player.animator().play_action(&"bow_draw")
	Sfx.play_3d(&"bow_draw", _player.global_position + Vector3.UP * 1.4, -4.0)
	_bow_ready_at = _bow_clock + BOW_DRAW_TIME
	_bow_later(0.3, _bow_nock)


func _bow_nock() -> void:
	var v := _bow_visual()
	if v == null or not aiming:
		return
	v.set("pull", _player.animator().hand_socket("R"))
	v.set("nocked", _player.inventory.count_of(arrow_id()) > 0)


func _bow_release_string() -> void:
	_bow_ready_at = INF
	_bow_queued = false
	var v := _bow_visual()
	if v:
		v.set("pull", null)
		v.set("nocked", false)


## Agenda algo para daqui a `t` s (cancelado se o arco sair da mão).
func _bow_later(t: float, fn: Callable) -> void:
	_bow_timers.append([_bow_clock + t, fn])


func _bow_tick() -> void:
	_bow_clock += get_physics_process_delta_time()
	for e in _bow_timers.duplicate():
		if _bow_clock >= e[0]:
			_bow_timers.erase(e)
			if has_bow_in_hand():
				(e[1] as Callable).call()
	if _bow_queued and aiming and _bow_clock >= _bow_ready_at:
		_bow_queued = false
		_bow_shoot()


func _bow_attack() -> void:
	if _player.is_busy() or _player.in_vehicle():
		return
	if _player.inventory.count_of(arrow_id()) <= 0:
		Events.notify.emit("Sem flechas")
		return
	if not aiming:
		set_aiming(true)
		_bow_queued = true
		return
	if _bow_clock >= _bow_ready_at:
		_bow_shoot()
	else:
		_bow_queued = true


func _bow_shoot() -> void:
	var d := wielded_data()
	var v := _bow_visual()
	var aid := arrow_id()
	if d == null or v == null or _player.inventory.consume(aid, 1) <= 0:
		return
	_player.snap_to_camera()
	# a flecha vai do arco até o ponto que está no centro da tela
	var cam := _player.get_viewport().get_camera_3d()
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var spread := deg_to_rad(current_spread_degrees())
	if spread > 0.0:
		var a := randf() * TAU
		var r := sqrt(randf()) * spread
		dir = (dir + (cam.global_basis.x * cos(a) + cam.global_basis.y * sin(a)) * tan(r)).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 150.0, 1 | 16 | 32)
	q.exclude = [_player.get_rid()]
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	var target: Vector3 = hit.position if hit else from + dir * 150.0
	var start: Vector3 = v.launch_point()
	var to := target - start
	# compensa a queda (a mira aponta para onde a flecha vai chegar)
	var t := to.length() / ARROW_SPEED
	var aim := (to + Vector3.UP * 0.5 * ArrowProjectile.GRAVITY * t * t) / maxf(t, 0.001)
	var arrow := ArrowProjectile.fire(_player.get_parent(), start + to.normalized() * 0.2, aim.normalized() * ARROW_SPEED,
		d.damage * (1.12 if _player.stats.has_buff("focado") else 1.0), _player)
	arrow.kind = aid
	v.set("pull", null)
	v.set("nocked", false)
	_player.animator().play_action(&"bow_fire")
	Sfx.play_3d(&"bow_release", start, 0.0, 0.05)
	Events.noise_emitted.emit(_player.global_position, 8.0, _player)
	if _player.camera_rig():
		_player.camera_rig().add_shake(0.08)
	_wear(wielded_stack(), 0.5)
	_bow_ready_at = _bow_clock + BOW_REFIRE
	_bow_later(0.5, _bow_nock)
	_bow_later(0.45, func() -> void: Sfx.play_3d(&"bow_draw", _player.global_position + Vector3.UP * 1.4, -8.0))
	_emit_state()
