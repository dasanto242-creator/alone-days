class_name HighSeat
extends StaticBody3D
## Mirante de caça (torre de madeira com escada, nos terrenos de caça). "Subir no mirante":
## sobe a escada (tela escurece rápido), fica na plataforma lá em cima. De lá os bichos num raio
## de 180 m ficam marcados no minimapa enquanto você estiver no alto, e um aviso diz o que tem
## e para que lado. Dá para atirar com o arco de cima. "Descer do mirante" volta ao pé da escada.

@export var top := Vector3(0, 4.2, 0)       # plataforma (local)
@export var foot := Vector3(0, 0.2, 1.6)    # pé da escada (local)

var _up := false
var _tick := 0.0
var _player: PlayerController


func _ready() -> void:
	collision_layer = 4   # só interação: os degraus e a plataforma são a colisão de verdade
	add_to_group("high_seats")


func get_interaction_prompt() -> String:
	return "Descer do mirante" if _up else "Subir no mirante"


func get_interaction_name() -> String:
	return "Mirante de caça"


func interact(actor: Node) -> void:
	var p := actor as PlayerController
	if p == null or p.horse != null:
		return
	_player = p
	ChoicePanel.fade_through(func() -> void:
		if not is_instance_valid(p):
			return
		Sfx.play_3d(&"step_wood_1", global_position, 0.0)
		if _up:
			p.global_position = to_global(foot)
			_up = false
		else:
			p.global_position = to_global(top) + Vector3.UP * 0.1
			_up = true
			_tick = 0.0
			_report(p)
		p.velocity = Vector3.ZERO
		p.set("_last_step_pos", p.global_position)
		p.set("_air_peak_y", p.global_position.y), 0.25)


func _process(delta: float) -> void:
	if not _up or _player == null or not is_instance_valid(_player):
		return
	# saiu da plataforma (pulou/caiu): não está mais no alto
	if _player.global_position.distance_to(to_global(top)) > 2.6:
		_up = false
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 1.0
	_mark(_player.global_position)


## Marca os bichos em volta (o minimapa mostra por 4 s; renovado enquanto estiver em cima).
func _mark(at: Vector3) -> Array:
	var seen: Array = []
	for a in get_tree().get_nodes_in_group("animals"):
		var an := a as Animal
		if an == null or an.is_dead() or an.global_position.distance_to(at) > 180.0:
			continue
		an.set_meta("spotted_until", Time.get_ticks_msec() + 4000)
		seen.append(an)
	return seen


func _report(p: PlayerController) -> void:
	var seen := _mark(p.global_position)
	if seen.is_empty():
		Events.notify.emit("Do mirante: nada à vista por enquanto. Espere quieto, eles aparecem.")
		return
	var groups := {}
	for an: Animal in seen:
		var nm := an.display_name()
		var dir := Rumors.direction_word(p.global_position, an.global_position)
		var key := "%s|%s" % [nm, dir]
		groups[key] = int(groups.get(key, 0)) + 1
	var parts: Array = []
	for k in groups:
		var sp := String(k).split("|")
		parts.append("%d %s ao %s" % [groups[k], sp[0].to_lower(), sp[1]])
	Events.notify.emit("Do mirante você vê: " + ", ".join(parts))
