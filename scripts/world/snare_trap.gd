class_name SnareTrap
extends StaticBody3D
## Armadilha de laço: estaca batida no chão com um laço de couro aberto. O personagem se ajoelha,
## bate a estaca e arma o laço (não aparece pronta do nada). O bicho que pisa nela fica preso,
## se debatendo, até o caçador chegar (ou se soltar depois de um tempo).
## Com carne de isca, os herbívoros da redondeza vêm farejar (javali e cervo).
## Interações: "Pôr isca" (carne) / "Recolher armadilha".

const CATCH_R := 1.15
const LURE_R := 70.0

var baited := false
var caught: Animal
var _armed := false
var _rope: MeshInstance3D
var _bait: MeshInstance3D
var _check := 0.0
var _lure_t := 0.0


const GUIDE := """1. Vá para onde há bichos (pegadas, sangue ou tufos de pelo no chão mostram o caminho).
2. Abra a mochila, toque no Laço e em "Armar": o personagem se ajoelha, bate a estaca e arma.
3. Toque no laço armado e ponha uma isca de carne: atrai os bichos de até 70 m.
4. Afaste-se e espere. Bicho preso se debate no lugar: chegue perto e abata.
5. Depois do abate, "Esfolar" para pegar carne, couro e ossos."""


static func place(player: PlayerController) -> bool:
	if player.inventory.count_of(&"snare") <= 0:
		return false
	if player.global_position.y < -50.0 or player.get_meta("indoor", false):
		Events.notify.emit("Aqui não dá para armar o laço")
		return false
	player.inventory.consume(&"snare", 1)
	var t := SnareTrap.new()
	t.name = "Snare"
	player.get_parent().add_child(t)
	var fwd := -player.global_basis.z
	fwd.y = 0.0
	t.global_position = player.global_position + fwd.normalized() * 0.7
	t.rotation.y = player.rotation.y
	# trabalho no chão: ajoelha, bate a estaca, arma o laço
	player.animator().set_pose(&"hammer_stake")
	player.set("_busy", 3.2)
	Sfx.play_3d(&"hammer_nail", t.global_position, -10.0)
	player.get_tree().create_timer(1.6, false).timeout.connect(func() -> void:
		if is_instance_valid(player):
			player.animator().set_pose(&"kneel_work")
		Sfx.play_3d(&"hammer_nail", t.global_position, -12.0))
	player.get_tree().create_timer(3.2, false).timeout.connect(func() -> void:
		if is_instance_valid(player):
			player.animator().set_pose(&"")
		if is_instance_valid(t):
			t._arm()
			Events.notify.emit("Laço armado. Ponha carne de isca para atrair os bichos."))
	return true


func _ready() -> void:
	add_to_group("snares")
	collision_layer = 4
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.5
	cs.shape = sh
	cs.position.y = 0.2
	add_child(cs)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.36, 0.25, 0.15)
	var stake := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = 0.03
	cm.height = 0.45
	cm.radial_segments = 6
	cm.material = wood
	stake.mesh = cm
	stake.position = Vector3(0, 0.05, 0)   # começa enterrada pela metade (vai subindo ao bater)
	add_child(stake)
	_rope = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.17
	tm.outer_radius = 0.2
	tm.rings = 12
	tm.ring_segments = 4
	var rope := StandardMaterial3D.new()
	rope.albedo_color = Color(0.5, 0.36, 0.22)
	tm.material = rope
	_rope.mesh = tm
	_rope.position = Vector3(0, 0.03, -0.3)
	_rope.scale = Vector3(0.05, 1, 0.05)
	add_child(_rope)


func _arm() -> void:
	_armed = true
	var tw := create_tween()
	tw.tween_property(_rope, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func get_interaction_prompt() -> String:
	if is_instance_valid(caught) and not caught.is_dead():
		return ""
	if not baited and _armed:
		return "Pôr isca"
	return "Recolher armadilha"


func get_alt_prompt() -> String:
	return "Recolher armadilha" if not baited else ""


func get_interaction_name() -> String:
	if is_instance_valid(caught) and not caught.is_dead():
		return "Laço com %s preso!" % caught.display_name().to_lower()
	return "Armadilha de laço" + (" (com isca)" if baited else "")


func interact(actor: Node) -> void:
	var inv: Inventory = actor.get("inventory")
	if inv == null:
		return
	if not baited and _armed:
		for id in [&"venison", &"boar_meat"]:
			if inv.count_of(id) > 0:
				inv.consume(id, 1)
				baited = true
				_bait = MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.14, 0.06, 0.1)
				var m := StandardMaterial3D.new()
				m.albedo_color = Color(0.55, 0.16, 0.14)
				bm.material = m
				_bait.mesh = bm
				_bait.position = Vector3(0, 0.04, -0.3)
				add_child(_bait)
				Events.notify.emit("Isca no laço. Afaste-se e espere quieto.")
				return
		Events.notify.emit("Precisa de carne para isca (cervo ou javali)")
		return
	interact_alt(actor)


func interact_alt(actor: Node) -> void:
	var inv: Inventory = actor.get("inventory")
	if inv == null:
		return
	if is_instance_valid(caught) and not caught.is_dead():
		return
	inv.add_item(&"snare", 1)
	Events.notify.emit("Armadilha recolhida")
	queue_free()


func release() -> void:
	caught = null
	if is_instance_valid(_rope):
		_rope.scale = Vector3(0.05, 1, 0.05)
	_armed = false
	get_tree().create_timer(4.0, false).timeout.connect(func() -> void:
		if is_instance_valid(self):
			_arm())


func _physics_process(delta: float) -> void:
	if not _armed or is_instance_valid(caught):
		return
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.25
	for g in ["deer", "boars", "wolves"]:
		for a in get_tree().get_nodes_in_group(g):
			var an := a as Animal
			if an.is_dead() or an.legend != "":
				continue
			if Vector2(an.global_position.x - global_position.x, an.global_position.z - global_position.z).length() < CATCH_R:
				if an.catch_in(self):
					caught = an
					_armed = false
					if baited and is_instance_valid(_bait):
						_bait.queue_free()
						baited = false
					var p := get_tree().get_first_node_in_group("player") as Node3D
					if p and p.global_position.distance_to(global_position) < 120.0:
						Events.notify.emit("Algo caiu no laço!")
					return
	# isca: chama os herbívoros por perto (vêm andando, farejando)
	if baited:
		_lure_t -= 0.25
		if _lure_t <= 0.0:
			_lure_t = 6.0
			for g in ["deer", "boars"]:
				for a in get_tree().get_nodes_in_group(g):
					var an := a as Animal
					if an.is_dead() or an.legend != "" or an.state not in [Animal.S.IDLE, Animal.S.GRAZE, Animal.S.WANDER, Animal.S.REST]:
						continue
					if an.global_position.distance_to(global_position) < LURE_R:
						an._target = global_position + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
						an._set_state(Animal.S.WANDER)
						an._t = -20.0   # vai até o fim (não desiste no meio)
						break
