class_name DungeonFoes
extends RefCounted
## Inimigos das masmorras, feitos a partir do bandido (luta de espada) e do lobo (fera):
##   esqueleto  — guerreiro morto-vivo: osso amarelado, olhos azuis acesos, lento e teimoso.
##   guardiao   — guardião antigo de pedra/bronze: grande, golpes pesados, quase não recua.
##   rastejante — fera das profundezas (lobo negro de olhos vermelhos): sempre ataca.
## Chefes: o mesmo corpo com tamanho, cor, peças (coroa, capuz) e um cérebro de chefe
## (BossBrain) com ataques próprios.

const BANDIT := "res://scenes/characters/bandit.tscn"
const WOLF := "res://scenes/characters/wolf.tscn"


static func spawn(parent: Node, kind: String, at: Vector3) -> Node3D:
	match kind:
		"rastejante":
			var w := (Preloader.get_res(WOLF) as PackedScene).instantiate() as Animal
			w.max_health = 85.0
			w.damage = 14.0
			w.set_meta("feral", true)
			parent.add_child(w)
			w.global_position = at
			_tint(w.get_node("Visual"), Color(0.16, 0.15, 0.17))
			_eyes(w, Color(1.0, 0.15, 0.1), Vector3(0, 0.75, 0.55))
			return w
	var b := (Preloader.get_res(BANDIT) as PackedScene).instantiate() as Bandit
	match kind:
		"esqueleto":
			b.max_health = 85.0
			b.damage = 15.0
			b.skill = 0.35
			b.walk_speed = 1.0
			b.run_speed = 2.8
			b.sight_range = 18.0
		"guardiao":
			b.max_health = 230.0
			b.damage = 24.0
			b.skill = 0.6
			b.walk_speed = 1.0
			b.run_speed = 2.4
	b.set_meta("dungeon_foe", kind)
	parent.add_child(b)
	b.global_position = at
	match kind:
		"esqueleto":
			_tint(b.get_node("Visual"), Color(0.82, 0.78, 0.66))
			_eyes(b, Color(0.4, 0.7, 1.0), Vector3(0, 1.62, 0.12))
		"guardiao":
			(b.get_node("Visual") as Node3D).scale = Vector3.ONE * 1.3
			_tint(b.get_node("Visual"), Color(0.55, 0.5, 0.42))
			_eyes(b, Color(1.0, 0.7, 0.3), Vector3(0, 2.1, 0.15))
	return b


## Chefe: corpo de bandido (ou fera) grande, peças e o BossBrain com os golpes dele.
static func spawn_boss(parent: Node, kind: String, at: Vector3, title: String) -> Node3D:
	var foe: Node3D
	if kind == "mae":
		foe = spawn(parent, "rastejante", at)
		var a := foe as Animal
		a.max_health = 520.0
		a.health = 520.0
		a.damage = 26.0
		(a.get_node("Visual") as Node3D).scale = Vector3.ONE * 2.4
	else:
		foe = spawn(parent, "guardiao" if kind in ["golem", "sentinela"] else "esqueleto", at)
		var b := foe as Bandit
		b.max_health = {"abade": 420.0, "rei": 560.0, "golem": 700.0, "sentinela": 480.0}.get(kind, 450.0)
		b.health = b.max_health
		b.damage = {"abade": 20.0, "rei": 28.0, "golem": 34.0, "sentinela": 26.0}.get(kind, 24.0)
		b.skill = 0.7
		var vis := b.get_node("Visual") as Node3D
		vis.scale = Vector3.ONE * {"abade": 1.25, "rei": 1.4, "golem": 1.85, "sentinela": 1.5}.get(kind, 1.3)
		if kind == "rei":
			_crown(b, 1.95 * vis.scale.y / 1.4)
		if kind == "abade":
			_tint(vis, Color(0.35, 0.3, 0.42))
		if kind == "sentinela":
			_tint(vis, Color(0.75, 0.55, 0.3))
		b.set_meta("boss", title)
	var brain := BossBrain.new()
	brain.name = "BossBrain"
	brain.kind = kind
	brain.title = title
	foe.add_child(brain)
	return foe


static func _tint(vis: Node, c: Color) -> void:
	for mi in vis.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var base := m.get_active_material(i)
			if base is StandardMaterial3D:
				var mat := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
				mat.albedo_color = mat.albedo_color * c
				m.set_surface_override_material(i, mat)


static func _eyes(n: Node3D, c: Color, at: Vector3) -> void:
	var l := OmniLight3D.new()
	l.name = "EyeGlow"
	l.light_color = c
	l.light_energy = 0.8
	l.omni_range = 1.4
	l.shadow_enabled = false
	l.position = at
	n.add_child(l)
	for sx in [-0.035, 0.035]:
		var e := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.018
		s.height = 0.036
		s.radial_segments = 6
		s.rings = 3
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c * 1.6
		s.material = m
		e.mesh = s
		e.position = at + Vector3(sx, 0, 0.0)
		n.add_child(e)


static func _crown(b: Node3D, h: float) -> void:
	var c := MeshInstance3D.new()
	c.name = "Crown"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.15
	cm.bottom_radius = 0.13
	cm.height = 0.1
	cm.radial_segments = 10
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.66, 0.25)
	m.metallic = 1.0
	m.roughness = 0.3
	cm.material = m
	c.mesh = cm
	c.position = Vector3(0, h, 0)
	b.add_child(c)
