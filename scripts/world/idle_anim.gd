extends Node3D
## Modelo animado parado (cavalo na cocheira): toca a animação de descanso, cada um num tempo.


func _ready() -> void:
	var ap := find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return
	for a in ap.get_animation_list():
		if String(a).ends_with("idle"):
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
			ap.play(a)
			ap.seek(randf() * ap.current_animation_length)
			ap.speed_scale = randf_range(0.8, 1.1)
			break
	for g in find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).visibility_range_end = 90.0
