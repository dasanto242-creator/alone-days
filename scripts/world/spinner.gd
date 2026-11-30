extends Node3D
## Gira em volta do eixo Z local (pás do moinho). Para quando está longe (economia).

@export var speed_deg := 28.0


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_squared_to(global_position) > 250.0 * 250.0:
		return
	rotate_object_local(Vector3.FORWARD, deg_to_rad(speed_deg) * delta)
