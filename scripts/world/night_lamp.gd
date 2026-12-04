class_name NightLamp
extends Node3D
## Lampião/tocha das vilas: a chama aparece de noite (e na tempestade); a luz de verdade
## (filho "Light") é ligada pelo WorldTime só nos lampiões mais perto do jogador.

## Sempre acesa (fogueira de cozinhar): a chama fica de dia também.
@export var always := false

var lit := false:
	set(v):
		lit = v
		var f := get_node_or_null("Flame") as Node3D
		if f:
			f.visible = v or always


func _ready() -> void:
	add_to_group("night_lamps")
	if always:
		add_to_group("warm_spots")   # fogo de cozinhar: os moradores esquentam as mãos ali
	lit = false
	var l := get_node_or_null("Light") as Node3D
	if l:
		l.visible = false
