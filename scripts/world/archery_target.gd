extends StaticBody3D
## Alvo de palha da competição de arco: anéis (centro 5, meio 3, borda 1). A flecha que acerta
## chama apply_damage; o ponto vale pela distância do centro.

var hits := 0
var score := 0
const R := 0.6


func _ready() -> void:
	collision_layer = 1
	var stand := StandardMaterial3D.new()
	stand.albedo_color = Color(0.4, 0.28, 0.16)
	for sx: float in [-0.4, 0.4]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.08, 1.6, 0.08)
		lm.material = stand
		leg.mesh = lm
		leg.position = Vector3(sx, 0.8, 0.1)
		add_child(leg)
	var colors := [Color(0.9, 0.85, 0.7), Color(0.75, 0.15, 0.12), Color(0.95, 0.85, 0.3)]
	for k in 3:
		var ring := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = R * (1.0 - k * 0.33)
		cm.bottom_radius = cm.top_radius
		cm.height = 0.1 + k * 0.01
		cm.radial_segments = 20
		var m := StandardMaterial3D.new()
		m.albedo_color = colors[k]
		m.roughness = 0.95
		cm.material = m
		ring.mesh = cm
		ring.rotation.x = PI * 0.5
		ring.position = Vector3(0, 1.4, k * 0.006)
		add_child(ring)
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = R
	cy.height = 0.12
	cs.shape = cy
	cs.rotation.x = PI * 0.5
	cs.position.y = 1.4
	add_child(cs)


func apply_damage(_amount: float, _source: Node = null, point := Vector3.ZERO) -> void:
	var center := global_transform * Vector3(0, 1.4, 0)
	var d := point.distance_to(center) / R
	var pts := 5 if d < 0.34 else (3 if d < 0.67 else 1)
	var life := get_parent() as TownLife
	if life and life.archery_running():
		hits += 1
		score += pts
		Events.notify.emit("+%d pontos" % pts)
