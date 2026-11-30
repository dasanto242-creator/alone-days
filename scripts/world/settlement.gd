class_name Settlement
extends Node3D
## Vila, aldeia ou cidade. Os moradores só existem quando o jogador está perto (nascem a
## 170 m, somem a 240 m): no celular, personagens animados longe são custo à toa.
## residents: [{pos (local), role, tint, yaw, shop (NodePath relativo, opcional)}]

const VILLAGER_SCENE := "res://scenes/characters/villager.tscn"

@export var place_name := ""
@export_enum("village", "city", "hamlet") var kind := "village"
@export var radius := 50.0
@export var residents: Array = []
## Pontos das ruas (locais): os moradores andam entre eles.
@export var street_points := PackedVector3Array()

var _spawned: Array[Node] = []
var _check := 0.0


func _ready() -> void:
	add_to_group("settlements")
	add_to_group("map_labels")


func map_kind() -> String:
	return kind


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0:
		return
	_check = 1.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var d := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length()
	if _spawned.is_empty() and d < radius + 120.0:
		spawn_residents()
	elif not _spawned.is_empty() and d > radius + 190.0:
		for v in _spawned:
			if is_instance_valid(v):
				v.queue_free()
		_spawned.clear()


func spawn_residents() -> void:
	if not _spawned.is_empty():
		return
	var scene := load(VILLAGER_SCENE) as PackedScene
	var pts := PackedVector3Array()
	for p in street_points:
		pts.append(to_global(p))
	for r: Dictionary in residents:
		var v := scene.instantiate()
		v.set("role", r.get("role", 0))
		v.set("jacket_tint", r.get("tint", Color.WHITE))
		v.set("face_yaw", r.get("yaw", 0.0))
		if r.get("stay", false):
			v.set("wander_radius", 2.0)   # guarda de portão: fica no posto
		else:
			v.set("waypoints", pts)
		if r.has("shop"):
			v.set_meta("shop", get_node_or_null(r["shop"]))
		add_child(v)
		(v as Node3D).position = r["pos"] + Vector3.UP * 0.05
		_spawned.append(v)


func resident_count() -> int:
	return _spawned.size()
