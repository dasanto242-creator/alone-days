class_name DungeonRoom
extends Node3D
## Sala de masmorra com inimigos: quando o jogador entra no retângulo dela, eles aparecem (dos
## sarcófagos, das sombras) — e quem já caiu não volta. A arena do chefe fecha a grade atrás do
## jogador e só abre quando o chefe cai (então o baú do tesouro destrava).
## spawns: [[tipo, posição local]] ; boss: [tipo, posição local, título] ; size: metade (x, z).

@export var spawns: Array = []
@export var boss: Array = []
@export var half := Vector2(6, 6)
@export var gate: NodePath
@export var reward: NodePath
@export var rise_text := ""

var _done := false
var _alive: Array = []
var _player: Node3D
var _t := 0.0


func _ready() -> void:
	add_to_group("dungeon_rooms")


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.3
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	var local := to_local(_player.global_position)
	var inside := absf(local.x) < half.x and absf(local.z) < half.y and absf(local.y) < 6.0
	if inside and not _done:
		_done = true
		_wake()
	elif not inside and _done and not is_visible_in_tree():
		_alive.clear()


func _wake() -> void:
	if rise_text != "":
		Events.notify.emit(rise_text)
	for s in spawns:
		var f := DungeonFoes.spawn(get_parent(), String(s[0]), to_global(s[1] as Vector3) + Vector3.UP * 0.3)
		_alive.append(f)
		if f is Bandit:
			(f as Bandit).call_deferred("_alert")
	if not boss.is_empty():
		var b := DungeonFoes.spawn_boss(get_parent(), String(boss[0]), to_global(boss[1] as Vector3) + Vector3.UP * 0.3, String(boss[2]))
		b.set_meta("room", self)
		_alive.append(b)
		if b is Bandit:
			(b as Bandit).call_deferred("_alert")
		var g := get_node_or_null(gate) as DungeonDoor
		if g:
			g.close_now()
		Events.notify.emit("A grade desce atrás de você com um estrondo!")


func on_boss_down() -> void:
	var g := get_node_or_null(gate) as DungeonDoor
	if g:
		g.open(1.5)
	var r := get_node_or_null(reward)
	if r and r is LootChest:
		(r as LootChest).key_item = ""
	Events.notify.emit("A grade se ergue. O tesouro está livre.")
