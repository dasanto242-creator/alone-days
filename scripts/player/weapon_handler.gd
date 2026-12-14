class_name WeaponHandler
extends Node
## Equipamento na mão (v1.0, pesca): a vara de pesca vai presa nas costas (slot RANGED) e o
## botão "Vara" tira/guarda. Sem armas: o jogo é de pescaria.
## Fica como filho do Player (nó "Weapons"); o nome da classe ficou o mesmo para não quebrar
## quem já usava (inventário, salvamento, ações de corpo inteiro).

var wielded_slot := -1           # -1 = mãos livres, ou ItemData.Slot.RANGED (vara)
var aiming := false              # mantido para a câmera/HUD antigos (sempre falso)
var _busy := 0.0
var _player: PlayerController


func _ready() -> void:
	_player = get_parent() as PlayerController
	_player.inventory.changed.connect(_on_inventory_changed)
	_emit_state.call_deferred()


func _physics_process(delta: float) -> void:
	_busy = maxf(_busy - delta, 0.0)
	if _player.stats.is_dead:
		return
	if Input.is_action_just_pressed("weapon"):
		cycle_weapon()


func can_aim() -> bool:
	return false


func set_aiming(_on: bool) -> void:
	aiming = false


func wielded_stack() -> ItemStack:
	return _player.inventory.equipped(wielded_slot) if wielded_slot >= 0 else null


func wielded_data() -> ItemData:
	var s := wielded_stack()
	return s.data() if s else null


func has_weapons() -> bool:
	return _player.inventory.equipped(ItemData.Slot.RANGED) != null


## Botão "Pescar": com a vara nas costas e água na frente, começa a pescaria (a vara vai para a
## mão); pescando, guarda a vara.
func cycle_weapon() -> void:
	if is_instance_valid(Fishing.current):
		Fishing.current.finish("")
		return
	if _busy > 0.0 or _player.is_busy() or _player.in_vehicle():
		return
	if not has_weapons():
		Events.notify.emit("Sem vara nas costas (Mochila > vara > Equipar)")
		return
	Fishing.start(_player)


func set_wielded(slot: int, animate := true) -> void:
	var old := wielded_slot
	if slot == old:
		return
	wielded_slot = slot
	if animate and not _player.is_busy() and not _player.in_vehicle():
		_player.animator().play_action(&"pickup")
		_busy = 0.35
	_player.animator().set_wielded(slot, _player.inventory)
	_emit_state()


func _on_inventory_changed() -> void:
	if wielded_slot >= 0 and _player.inventory.equipped(wielded_slot) == null:
		set_wielded(-1, false)
	else:
		_player.animator().set_wielded(wielded_slot, _player.inventory)
		_emit_state()


func ammo_text() -> String:
	return ""


func _emit_state() -> void:
	Events.weapons_changed.emit()
	var d := wielded_data()
	Events.weapon_state_changed.emit(d.weapon_kind if d else ItemData.WeaponKind.NONE, ammo_text(), has_weapons())
