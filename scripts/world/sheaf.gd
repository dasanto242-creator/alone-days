extends StaticBody3D
## Feixe de trigo na lavoura (contrato da colheita): "Colher" põe um feixe na mochila.


func _ready() -> void:
	collision_layer = 4 | 1
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.28
	cm.bottom_radius = 0.18
	cm.height = 1.1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.7, 0.32)
	mat.roughness = 0.95
	cm.material = mat
	mi.mesh = cm
	mi.position.y = 0.55
	add_child(mi)
	var band := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.2
	bm.bottom_radius = 0.2
	bm.height = 0.1
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.45, 0.3, 0.15)
	bm.material = bmat
	band.mesh = bm
	band.position.y = 0.5
	add_child(band)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.3
	sh.height = 1.1
	cs.shape = sh
	cs.position.y = 0.55
	add_child(cs)


func get_interaction_prompt() -> String:
	return "Colher"


func get_interaction_name() -> String:
	return "Feixe de trigo"


func interact(actor: Node) -> void:
	var inv: Inventory = actor.get("inventory")
	if inv and inv.add_item(&"wheat", 1) > 0:
		Sfx.play_3d(&"bag", global_position, -4.0)
		queue_free()
