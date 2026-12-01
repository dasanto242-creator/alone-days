class_name DiscoverySite
extends Node3D
## Lugar escondido (templo, castelo em ruínas, aldeia abandonada, naufrágio, gruta...):
## não aparece no mapa até o jogador chegar perto. Ao descobrir: aviso na tela e o nome
## entra no mapa.

static var discovered_count := 0

@export var place_name := ""
@export var kind := "ruin"
@export var radius := 28.0

var discovered := false
var _tick := 0.0


func _ready() -> void:
	add_to_group("discovery_sites")


func map_kind() -> String:
	return kind


func _process(delta: float) -> void:
	Prof.begin(&"discovery_site")
	_process_impl(delta)
	Prof.end(&"discovery_site")


func _process_impl(delta: float) -> void:
	if discovered:
		set_process(false)
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 1.0
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p and p.global_position.distance_to(global_position) < radius:
		discover()


func discover() -> void:
	if discovered:
		return
	discovered = true
	discovered_count += 1
	add_to_group("map_labels")
	Events.notify.emit("Descoberto: %s" % place_name)
	Events.place_discovered.emit(place_name)
	Sfx.play_2d(&"ui_click", -2.0)
