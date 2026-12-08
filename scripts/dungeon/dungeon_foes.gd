class_name DungeonFoes
extends RefCounted
## Monstros das masmorras, cada um com modelo e texturas próprios (tools/character/build_monster.py):
##   esqueleto  — guerreiro morto-vivo de osso, elmo e ombreira enferrujados, olhos azuis acesos;
##                luta de espada e escudo (herda todos os golpes do esqueleto humano).
##   guardiao   — guardião de pedra com veios de runa e cristais acesos: grande, golpes pesados.
##   rastejante — fera das profundezas: carapaça de placas, espinhos, ferrão, seis olhos vermelhos.
## Chefes: o mesmo monstro maior, com peças (coroa) e um cérebro de chefe (BossBrain).

const BANDIT := "res://scenes/characters/bandit.tscn"
const WOLF := "res://scenes/characters/wolf.tscn"
const SKELETON_MODEL := "res://assets/models/monsters/skeleton.glb"
const GOLEM_MODEL := "res://assets/models/monsters/golem.glb"
const CRAWLER_MODEL := "res://assets/models/monsters/crawler.glb"


## Troca o corpo do bandido/lobo pelo do monstro (antes de entrar na cena: o animador acha o
## esqueleto e as animações no modelo novo — mesmos ossos, mesmas animações).
static func _swap_model(root: Node, path: String) -> void:
	var vis := root.get_node("Visual")
	var old := vis.get_node("Model") as Node3D
	var m := (Preloader.get_res(path) as PackedScene).instantiate() as Node3D
	m.transform = old.transform
	vis.remove_child(old)
	old.free()
	m.name = "Model"
	vis.add_child(m)
	# olhos/cristais acesos: luz própria, sem sombra
	for g in m.find_children("EyeGlow*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func spawn(parent: Node, kind: String, at: Vector3) -> Node3D:
	match kind:
		"rastejante":
			var w := (Preloader.get_res(WOLF) as PackedScene).instantiate() as Animal
			_swap_model(w, CRAWLER_MODEL)
			w.max_health = 85.0
			w.damage = 14.0
			w.set_meta("feral", true)
			w.set_meta("dungeon_foe", kind)
			parent.add_child(w)
			w.global_position = at
			_glow(w, Color(1.0, 0.15, 0.1), Vector3(0, 0.95, 0.7))
			return w
	var b := (Preloader.get_res(BANDIT) as PackedScene).instantiate() as Bandit
	match kind:
		"esqueleto":
			_swap_model(b, SKELETON_MODEL)
			b.max_health = 85.0
			b.damage = 15.0
			b.skill = 0.35
			b.walk_speed = 1.0
			b.run_speed = 2.8
			b.sight_range = 18.0
		"guardiao":
			_swap_model(b, GOLEM_MODEL)
			b.max_health = 230.0
			b.damage = 24.0
			b.skill = 0.6
			b.walk_speed = 1.0
			b.run_speed = 2.4
			b.poise = 2.2   # pedra: precisa de muito mais golpe para quebrar a postura
	b.set_meta("dungeon_foe", kind)
	b.set_meta("monster", true)
	parent.add_child(b)
	b.global_position = at
	match kind:
		"esqueleto":
			_glow(b, Color(0.4, 0.7, 1.0), Vector3(0, 1.68, 0.12))
		"guardiao":
			(b.get_node("Visual") as Node3D).scale = Vector3.ONE * 1.3
			_glow(b, Color(1.0, 0.6, 0.25), Vector3(0, 2.1, 0.15))
	return b


## Chefe: o monstro grande, peças e o BossBrain com os golpes dele.
static func spawn_boss(parent: Node, kind: String, at: Vector3, title: String) -> Node3D:
	var foe: Node3D
	if kind == "mae":
		foe = spawn(parent, "rastejante", at)
		var a := foe as Animal
		a.max_health = 520.0
		a.health = 520.0
		a.damage = 26.0
		(a.get_node("Visual") as Node3D).scale = Vector3.ONE * 2.4
		_tint(a.get_node("Visual"), Color(1.25, 0.9, 0.9))
	else:
		foe = spawn(parent, "guardiao" if kind in ["golem", "sentinela"] else "esqueleto", at)
		var b := foe as Bandit
		b.max_health = {"abade": 420.0, "rei": 560.0, "golem": 700.0, "sentinela": 480.0}.get(kind, 450.0)
		b.health = b.max_health
		b.damage = {"abade": 20.0, "rei": 28.0, "golem": 34.0, "sentinela": 26.0}.get(kind, 24.0)
		b.skill = 0.7
		b.poise = {"abade": 2.0, "rei": 2.6, "golem": 3.4, "sentinela": 2.6}.get(kind, 2.4)
		var vis := b.get_node("Visual") as Node3D
		vis.scale = Vector3.ONE * {"abade": 1.25, "rei": 1.4, "golem": 1.85, "sentinela": 1.5}.get(kind, 1.3)
		if kind == "rei":
			_crown(b)
		if kind == "abade":
			_tint(vis, Color(0.72, 0.62, 0.9))
		if kind == "sentinela":
			_tint(vis, Color(1.2, 0.85, 0.5))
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


## Luz fraca da cor dos olhos (o brilho em si é do modelo).
static func _glow(n: Node3D, c: Color, at: Vector3) -> void:
	var l := OmniLight3D.new()
	l.name = "EyeGlow"
	l.light_color = c
	l.light_energy = 0.7
	l.omni_range = 1.5
	l.shadow_enabled = false
	l.position = at
	n.add_child(l)


## Coroa de ouro presa no osso da cabeça (acompanha os golpes e a queda).
static func _crown(b: Node3D) -> void:
	var sk := b.find_children("*", "Skeleton3D", true, false)
	if sk.is_empty():
		return
	var att := BoneAttachment3D.new()
	att.name = "CrownBone"
	att.bone_name = "head"
	(sk[0] as Skeleton3D).add_child(att)
	var c := MeshInstance3D.new()
	c.name = "Crown"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.105
	cm.bottom_radius = 0.095
	cm.height = 0.07
	cm.radial_segments = 10
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.66, 0.25)
	m.metallic = 1.0
	m.roughness = 0.3
	cm.material = m
	c.mesh = cm
	c.position = Vector3(0, 0.15, 0.02)
	att.add_child(c)
