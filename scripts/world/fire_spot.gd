extends StaticBody3D
## Casa pegando fogo: perto dela, "Jogar água" (três baldes apagam).

var life: Node


func _ready() -> void:
	add_to_group("warm_spots")
	collision_layer = 4
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4.0, 3.0, 4.0)
	cs.shape = bs
	cs.position.y = 1.5
	add_child(cs)


func get_interaction_prompt() -> String:
	return "Jogar água"


func get_interaction_name() -> String:
	return "Casa em chamas"


func interact(actor: Node) -> void:
	var anim := actor.get_node_or_null("Visual") as SurvivorAnimator
	if anim:
		anim.play_use(&"pickup")
	WaterFX.spawn(get_parent(), global_position + Vector3.UP * 1.5, "land")
	if life:
		life.douse()
