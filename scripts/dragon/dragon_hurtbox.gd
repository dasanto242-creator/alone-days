extends StaticBody3D
## Parte do corpo do dragão que leva golpe (corpo, pescoço, cabeça): repassa para o dragão.

var dragon: Node3D


func receive_attack(attacker: Node3D, amount: float, heavy := false, point := Vector3.ZERO) -> String:
	return dragon.receive_attack(attacker, amount, heavy, point) if is_instance_valid(dragon) else "blocked"


func apply_damage(amount: float, source: Node3D = null, point := Vector3.ZERO) -> void:
	if is_instance_valid(dragon):
		dragon.apply_damage(amount, source, point)


func is_dead() -> bool:
	return false


func head_point() -> Vector3:
	return dragon.head_point()


func head_radius() -> float:
	return 0.6
