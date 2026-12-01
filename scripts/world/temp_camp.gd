extends Node3D
## Acampamento que aparece e some (EventDirector): barraca, fogueira e
## - mercador viajante (loja "Mercador ambulante"), ou
## - bandidos (dois, com um baú do que roubaram). Some depois de um dia de jogo.

@export var bandits := false

var _born_day := 0
var _born_hour := 0.0


func _ready() -> void:
	if WorldTime.instance:
		_born_day = WorldTime.instance.day
		_born_hour = WorldTime.instance.hour
	var b := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tent := PrismMesh.new()
	tent.size = Vector3(2.4, 1.8, 3.0)
	st.append_from(tent, 0, Transform3D(Basis(), Vector3(-3.0, 0.9, -1.5)))
	var m := st.commit()
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.55, 0.45, 0.32) if not bandits else Color(0.3, 0.28, 0.24)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(0, cloth)
	b.mesh = m
	add_child(b)
	var fire := preload("res://scripts/world/night_lamp.gd")
	var l := Node3D.new()
	l.set_script(fire)
	l.set("always", true)
	l.position = Vector3(0.5, 0.2, 1.0)
	add_child(l)
	var flame := MeshInstance3D.new()
	flame.name = "Flame"
	var fm := PrismMesh.new()
	fm.size = Vector3(0.5, 0.55, 0.5)
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.6, 0.2)
	fm.material = fmat
	flame.mesh = fm
	l.add_child(flame)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color(1.0, 0.6, 0.28)
	light.omni_range = 7.0
	l.add_child(light)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	add_child(body)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.4, 1.6, 3.0)
	cs.shape = sh
	cs.position = Vector3(-3.0, 0.8, -1.5)
	body.add_child(cs)
	if bandits:
		var camp := Node3D.new()
		camp.set_script(load("res://scripts/ai/bandit_camp.gd"))
		camp.set("max_alive", 2)
		camp.set("no_respawn", true)
		for k in 2:
			var mk := Marker3D.new()
			mk.position = Vector3(1.5 - k * 3.0, 0, 2.5)
			camp.add_child(mk)
		add_child(camp)
		var chest := StaticBody3D.new()
		chest.set_script(load("res://scripts/world/loot_chest.gd"))
		chest.set("tier", 1)
		chest.set("loot_seed", randi())
		chest.set("chest_name", "Baú dos bandidos")
		chest.position = Vector3(-3.0, 0, 0.6)
		add_child(chest)
		var ccs := CollisionShape3D.new()
		var csh := BoxShape3D.new()
		csh.size = Vector3(0.95, 0.7, 0.6)
		ccs.shape = csh
		ccs.position.y = 0.35
		chest.add_child(ccs)
		var cm := MeshInstance3D.new()
		var cbox := BoxMesh.new()
		cbox.size = Vector3(0.95, 0.6, 0.6)
		cm.mesh = cbox
		cm.position.y = 0.3
		chest.add_child(cm)
	else:
		var shop := StaticBody3D.new()
		shop.set_script(load("res://scripts/world/shop.gd"))
		shop.set("kind", "general")
		shop.set("town", "estrada")
		shop.position = Vector3(1.8, 0.5, -1.2)
		add_child(shop)
		var scs := CollisionShape3D.new()
		var ssh := BoxShape3D.new()
		ssh.size = Vector3(1.6, 1.0, 0.8)
		scs.shape = ssh
		shop.add_child(scs)
		var crate := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(1.6, 1.0, 0.8)
		crate.mesh = cb
		shop.add_child(crate)
		var v := (Preloader.get_res("res://scenes/characters/villager.tscn") as PackedScene).instantiate()
		v.set("role", Villager.Role.SHOPKEEPER)
		v.set("jacket_tint", Color(0.6, 0.45, 0.7))
		v.set_meta("shop", shop)
		add_child(v)
		(v as Node3D).position = Vector3(1.8, 0.1, -2.4)


func _process(_delta: float) -> void:
	Prof.begin(&"temp_camp")
	_process_impl(_delta)
	Prof.end(&"temp_camp")


func _process_impl(_delta: float) -> void:
	if WorldTime.instance and (WorldTime.instance.day - _born_day) * 24.0 + WorldTime.instance.hour - _born_hour > 24.0:
		queue_free()
