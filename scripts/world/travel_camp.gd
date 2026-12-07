class_name TravelCamp
extends Node3D
## Acampamento de viagem do jogador (item "Kit de acampamento").
##
## Montagem de verdade, em etapas, com o corpo trabalhando (nada aparece pronto):
##   1. larga a bolsa no chão; 2. ajoelha e bate as quatro estacas (marreta); 3. levanta a lona
##   da barraca com os braços; 4. arma a roda de pedras e acende a fogueira (3 lenhas); 5. arruma a
##   catre dentro da barraca, a trempe com a panela e o espeto, o cavalete das armas e os tocos.
## No acampamento:
##   - Barraca: "Dormir na barraca" (catre de campanha: deita, escolhe as horas; a noite pode ser
##     interrompida por acontecimentos) e "Desmontar acampamento" (desfaz tudo e o kit volta).
##   - Fogueira (a mesma Campfire do jogo): lenha, apagar.
##   - Trempe: "Cozinhar" (receitas com carne de caça, pão, ervas, água) — carne no espeto girando
##     sobre o fogo, panela borbulhando; o personagem cuida do preparo; bônus que duram.
##   - Toco: "Sentar perto do fogo": aquecer as mãos, comer, cuidar dos ferimentos, organizar e
##     afiar o equipamento, fabricar pequenos itens, observar o ambiente, descansar.
##   - Cavalo por perto: "Cuidar do cavalo" (escova; fôlego do cavalo volta todo).
## Acontecimentos da noite (enquanto o jogador está no acampamento): lobos rondando, viajante
## pedindo abrigo (senta no fogo, conta um boato), barulhos estranhos (às vezes uma pista),
## bandidos (mais perto da estrada), tempo virando, visita de um mercador.
## Escondido (longe das estradas e das vilas): bandidos e patrulhas quase nunca acham — bom para
## quem está sendo procurado.
## Companheiros (futuro): pontos de sentar/dormir livres em companion_spots(); join(npc).

static var current: TravelCamp

const SEATS := [Vector3(1.6, 0, 1.2), Vector3(-1.6, 0, 1.4), Vector3(0.0, 0, 3.4)]
const FIRE := Vector3(0.0, 0.0, 2.0)
const COT := Vector3(0.0, 0.0, -0.4)

var hidden := false
var fire: Campfire
var companions: Array = []
var _parts := {}
var _player: PlayerController
var _event_t := 0.0
var _cook_t := 0.0
var _cooking := {}
var _spit_meat: MeshInstance3D
var _pot_steam: CPUParticles3D
var _visitors: Array = []
var _night_done := {}        # dia -> quantos acontecimentos já houve


# ---------------------------------------------------------------- montar

const GUIDE := """O que precisa
• O kit de acampamento (vende no armazém e no alfaiate, 60 moedas). Ele vai na mochila.
• 3 lenhas para a fogueira (corte árvores com o machado, ou compre no armazém). Sem lenha o acampamento fica pronto, mas com a fogueira apagada.

Onde montar
• Fora das vilas e cidades (dentro dos muros, use a hospedaria).
• Chão plano e seco, sem árvores ou pedras em volta: deixe uns 4 m livres na sua frente.
• Longe da estrada e escondido no mato, os bandidos acham menos.

Como montar
1. Abra a mochila, toque no Kit de acampamento e em "Montar acampamento". Fique virado para o lugar vazio onde quer a barraca.
2. Espere uns 15 segundos sem mexer: o personagem abre a trouxa, bate as estacas, levanta a lona, faz a roda de pedras e acende o fogo.

Usando
• Fogueira: "Assar carne" (com carne crua na bolsa) ou "Adicionar lenha".
• Trempe (ao lado do fogo): "Cozinhar" receitas no espeto grande e na panela.
• Tocos: "Sentar perto do fogo" (aquecer as mãos, comer, enfaixar feridas, afiar o equipamento, fazer flechas e laços, descansar).
• Barraca: "Dormir na barraca". No segundo botão de ação (o de cima) aparece "Desmontar acampamento": tudo volta para o kit.
• Se veio a cavalo: "Cuidar do cavalo".

Se não montar, a mensagem na tela diz o motivo (chão inclinado, sem espaço, dentro da vila, molhado...)."""


static func pitch(player: PlayerController) -> bool:
	if player.inventory.count_of(&"camp_kit") <= 0:
		return false
	if is_instance_valid(current):
		Events.notify.emit("Você já tem um acampamento montado (desmonte o outro primeiro)")
		return false
	var why := _site_problem(player)
	if why != "":
		Events.notify.emit(why)
		return false
	player.inventory.consume(&"camp_kit", 1)
	var c := TravelCamp.new()
	c.name = "TravelCamp"
	player.get_parent().add_child(c)
	var fwd := -player.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	# a barraca fica à frente, a fogueira entre a barraca e o jogador
	var at := player.global_position + fwd * 3.4
	c.global_position = _ground(player, at)
	c.rotation.y = atan2(fwd.x, fwd.z) + PI   # frente da barraca (+Z local) olha para o jogador
	c._player = player
	c.hidden = _is_hidden(player, c.global_position)
	current = c
	c._build_sequence()
	return true


## Acampamento salvo: volta montado de uma vez (sem a montagem animada).
static func restore(player: PlayerController, xf: Transform3D, lit: bool, is_hidden: bool) -> void:
	if is_instance_valid(current):
		return
	var c := TravelCamp.new()
	c.name = "TravelCamp"
	player.get_parent().add_child(c)
	c.global_transform = xf
	c._player = player
	c.hidden = is_hidden
	current = c
	for i in 4:
		c._part("stake%d" % i, c._stake(i))
	c._part("tent", c._tent())
	c._part("tent_body", c._tent_body())
	c._part("ring", c._stone_ring())
	if lit:
		c._light_fire()
	c._part("cot", c._cot())
	c._part("tripod", c._tripod())
	c._part("rack", c._rack())
	c._part("seats", c._seats())
	c._part("spot_tent", c._spot("TentSpot", Vector3(0, 0.6, 0.9), "tent"))
	c._part("spot_cook", c._spot("CookSpot", FIRE + Vector3(0.9, 0.5, 0.0), "cook"))
	for i in SEATS.size():
		c._part("spot_seat%d" % i, c._spot("SeatSpot%d" % i, SEATS[i] + Vector3(0, 0.5, 0), "seat"))
	c._part("spot_horse", c._spot("HorseSpot", Vector3(-2.6, 0.6, 1.0), "horse"))
	for k in c._parts:
		(c._parts[k] as Node3D).scale = Vector3.ONE
	c._merge_static.call_deferred()


static func _ground(player: Node3D, p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 6.0, 1)
	q.exclude = [(player as CollisionObject3D).get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else p


static func _site_problem(player: PlayerController) -> String:
	if player.global_position.y < -50.0 or player.get_meta("indoor", false):
		return "Aqui dentro não dá para acampar"
	if player.horse != null or player.is_busy():
		return "Agora não"
	if StillWater.depth_at(player.global_position.x, player.global_position.z) > 0.05:
		return "Molhado demais para acampar"
	var t := Reputation.region_at(player.global_position)
	for s in player.get_tree().get_nodes_in_group("settlements"):
		var n := s as Node3D
		if String(n.get("kind")) in ["village", "hamlet", "city"] \
				and n.global_position.distance_to(player.global_position) < float(n.get("radius")) + 15.0:
			return "Dentro da vila não — procure a hospedaria (ou acampe fora dos muros)"
	var _unused := t
	# chão: plano o bastante numa área de ~7 × 7 m à frente
	var fwd := -player.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP)
	var c := player.global_position + fwd * 3.4
	var hs: Array = []
	for o in [Vector3.ZERO, fwd * 2.2, -fwd * 2.2, side * 2.2, -side * 2.2]:
		var g := _ground(player, c + o)
		hs.append(g.y)
	if hs.max() - hs.min() > 0.9:
		return "Chão muito inclinado: procure um lugar plano"
	var sh := BoxShape3D.new()
	sh.size = Vector3(3.0, 1.6, 3.4)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis(Vector3.UP, atan2(fwd.x, fwd.z)), _ground(player, c) + Vector3.UP * 1.1)
	q.collision_mask = 1 | 32
	q.exclude = [player.get_rid()]
	if not player.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
		return "Sem espaço para a barraca aqui (árvores, pedras...)"
	return ""


## Escondido: longe das estradas (caravanas) e das vilas.
static func _is_hidden(player: Node3D, p: Vector3) -> bool:
	for c in player.get_tree().get_nodes_in_group("caravans"):
		var route: PackedVector3Array = (c as Caravan).route
		for i in range(0, route.size(), 4):
			if route[i].distance_to(p) < 70.0:
				return false
	for s in player.get_tree().get_nodes_in_group("settlements"):
		if (s as Node3D).global_position.distance_to(p) < float(s.get("radius")) + 140.0:
			return false
	return true


func _build_sequence() -> void:
	var p := _player
	p.call("_lower_weapon")
	p.call("_set_sprinting", false)
	var anim := p.animator()
	p.set("_busy", 15.0)
	Events.notify.emit("Montando o acampamento%s..." % (" (lugar escondido, longe das estradas)" if hidden else ""))
	# 1. bolsa no chão
	anim.play_use(&"pickup")
	_after(0.7, func() -> void: _part("bag", _bag()))
	# 2. estacas: ajoelha e bate as quatro
	_after(1.4, func() -> void: anim.set_pose(&"hammer_stake"))
	for i in 4:
		_after(1.8 + i * 1.15, func() -> void:
			_part("stake%d" % i, _stake(i))
			Sfx.play_3d(&"hammer_nail", global_position, -6.0))
	# 3. levanta a lona
	_after(6.4, func() -> void:
		anim.set_pose(&"hang_laundry")
		var tent := _tent()
		_part("tent", tent)
		tent.scale = Vector3(1, 0.05, 1)
		var tw := create_tween()
		tw.tween_property(tent, "scale", Vector3.ONE, 2.2).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func() -> void: _part("tent_body", _tent_body()))
		Sfx.play_3d(&"cloth_flap", global_position + Vector3.UP, -2.0))
	# 4. roda de pedras e fogueira
	_after(9.0, func() -> void:
		anim.set_pose(&"kneel_work")
		_part("ring", _stone_ring()))
	_after(10.8, func() -> void:
		anim.set_pose(&"")
		if p.inventory.count_of(&"firewood") >= 3:
			anim.play_use(&"build_fire")
			p.inventory.consume(&"firewood", 3)
			_after(1.6, func() -> void: _light_fire())
		else:
			Events.notify.emit("Sem lenha (3) a fogueira fica apagada: corte lenha e acenda depois."))
	# 5. catre, trempe, espeto, cavalete, tocos
	_after(12.6, func() -> void:
		_part("cot", _cot())
		_part("tripod", _tripod())
		_part("rack", _rack())
		_part("seats", _seats())
		_part("spot_tent", _spot("TentSpot", Vector3(0, 0.6, 0.9), "tent"))
		_part("spot_cook", _spot("CookSpot", FIRE + Vector3(0.9, 0.5, 0.0), "cook"))
		for i in SEATS.size():
			_part("spot_seat%d" % i, _spot("SeatSpot%d" % i, SEATS[i] + Vector3(0, 0.5, 0), "seat"))
		_part("spot_horse", _spot("HorseSpot", Vector3(-2.6, 0.6, 1.0), "horse"))
		p.set("_busy", 0.3)
		_after(0.6, _merge_static)
		Events.notify.emit("Acampamento montado.%s" % (" Ninguém vai achar você aqui." if hidden else " Perto da estrada: cuidado com bandidos.")))


## Depois de montado, junta as peças paradas (pedras, tocos, cavalete, lona, catre) numa malha
## por material: de ~100 objetos para uns 10 (menos chamadas de desenho no celular).
func _merge_static() -> void:
	for key in ["ring", "seats", "rack", "tent", "cot"]:
		var root := _parts.get(key) as Node3D
		if root == null or not is_instance_valid(root):
			continue
		var groups := {}   # material -> [SurfaceTool, [nós]]
		var inv := root.global_transform.affine_inverse()
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.mesh == null or m.material_override == null or m.get_script() != null:
				continue
			var mat := m.material_override
			if not groups.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[mat] = [st, []]
			var xf := inv * m.global_transform
			for si in m.mesh.get_surface_count():
				(groups[mat][0] as SurfaceTool).append_from(m.mesh, si, xf)
			(groups[mat][1] as Array).append(m)
		for mat in groups:
			if (groups[mat][1] as Array).size() < 2:
				continue
			var merged := MeshInstance3D.new()
			merged.name = "Merged"
			merged.mesh = (groups[mat][0] as SurfaceTool).commit()
			merged.material_override = mat
			root.add_child(merged)
			for old in groups[mat][1]:
				(old as Node).queue_free()


func _after(t: float, fn: Callable) -> void:
	get_tree().create_timer(t, false).timeout.connect(func() -> void:
		if is_instance_valid(self):
			fn.call())


func _part(key: String, n: Node3D) -> void:
	_parts[key] = n
	add_child(n)
	if not key.begins_with("spot") and not key in ["tent", "fire", "tent_body", "cot"]:
		n.scale = Vector3.ONE * 0.2
		create_tween().tween_property(n, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _light_fire() -> void:
	fire = Campfire.new()
	fire.name = "CampFire"
	add_child(fire)
	fire.position = FIRE
	fire.fuel = fire.seconds_per_log * 3.0
	Events.notify.emit("Fogueira acesa")


# ---------------------------------------------------------------- modelos (feitos por código)

func _mat(c: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _mesh(mesh: Mesh, pos: Vector3, rot := Vector3.ZERO, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	if mat:
		mi.material_override = mat
	return mi


func _cyl(r: float, h: float, segs := 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


func _bag() -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(1.3, 0, -0.9)
	n.add_child(_mesh(_box(Vector3(0.5, 0.32, 0.32)), Vector3(0, 0.16, 0), Vector3(0, 0.3, 0), _mat(Color(0.5, 0.42, 0.28))))
	n.add_child(_mesh(_cyl(0.05, 0.6, 6), Vector3(0.1, 0.36, 0), Vector3(0, 0, PI * 0.5), _mat(Color(0.3, 0.2, 0.12))))
	return n


func _stake(i: int) -> Node3D:
	var x := 1.25 if i % 2 == 0 else -1.25
	var z := 1.35 if i < 2 else -1.35
	var n := Node3D.new()
	n.position = Vector3(x, 0, z)
	n.add_child(_mesh(_cyl(0.025, 0.3, 5), Vector3(0, 0.1, 0), Vector3(0.3 * sign(z), 0, -0.3 * sign(x)), _mat(Color(0.4, 0.28, 0.16))))
	return n


## Barraca em "A": duas águas de lona, fundo fechado, frente aberta com as abas presas, mastros,
## cumeeira e cordas até as estacas.
func _tent() -> Node3D:
	var n := Node3D.new()
	n.name = "Tent"
	var canvas := _mat(Color(0.72, 0.66, 0.52), 0.95)
	canvas.cull_mode = BaseMaterial3D.CULL_DISABLED
	var w := 1.15
	var h := 1.55
	var d := 2.4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads := [
		[Vector3(-w, 0, -d * 0.5), Vector3(0, h, -d * 0.5), Vector3(0, h, d * 0.5), Vector3(-w, 0, d * 0.5)],
		[Vector3(w, 0, d * 0.5), Vector3(0, h, d * 0.5), Vector3(0, h, -d * 0.5), Vector3(w, 0, -d * 0.5)],
	]
	for qd: Array in quads:
		var nrm: Vector3 = ((qd[1] as Vector3) - (qd[0] as Vector3)).cross((qd[3] as Vector3) - (qd[0] as Vector3)).normalized()
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(nrm)
			st.set_uv(Vector2(idx % 2, idx / 2))
			st.add_vertex(qd[idx])
	# fundo
	for v in [Vector3(-w, 0, -d * 0.5), Vector3(w, 0, -d * 0.5), Vector3(0, h, -d * 0.5)]:
		st.set_normal(Vector3(0, 0, -1))
		st.set_uv(Vector2(0, 0))
		st.add_vertex(v)
	# abas da frente (meia-porta de cada lado)
	for sx: float in [-1.0, 1.0]:
		for v in [Vector3(sx * w, 0, d * 0.5), Vector3(sx * w * 0.35, 0, d * 0.5 + 0.25), Vector3(0, h, d * 0.5)]:
			st.set_normal(Vector3(0, 0, 1))
			st.set_uv(Vector2(0, 0))
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = canvas
	n.add_child(mi)
	var wood := _mat(Color(0.38, 0.26, 0.15))
	for z in [-d * 0.5, d * 0.5]:
		n.add_child(_mesh(_cyl(0.035, h + 0.15, 6), Vector3(0, (h + 0.15) * 0.5, z), Vector3.ZERO, wood))
	n.add_child(_mesh(_cyl(0.03, d + 0.3, 6), Vector3(0, h, 0), Vector3(PI * 0.5, 0, 0), wood))
	# cordas da cumeeira às estacas
	var rope := _mat(Color(0.6, 0.52, 0.38))
	for z in [-1.0, 1.0]:
		var a := Vector3(0, h + 0.05, z * (d * 0.5))
		var b := Vector3(0, 0.05, z * (d * 0.5 + 0.9))
		var mid := (a + b) * 0.5
		var r := _mesh(_cyl(0.008, a.distance_to(b), 4), mid, Vector3.ZERO, rope)
		r.look_at_from_position(mid, b, Vector3.RIGHT)
		r.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		n.add_child(r)
	return n


## Colisão da barraca (corpo sem escala: entra depois que a lona termina de subir). Só nas
## laterais: dá para entrar pela frente.
func _tent_body() -> Node3D:
	var n := StaticBody3D.new()
	n.name = "TentBody"
	n.collision_layer = 1
	for sx: float in [-1.0, 1.0]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.12, 1.3, 2.4)
		cs.shape = bs
		cs.position = Vector3(sx * 1.15 * 0.72, 0.6, 0)
		cs.rotation.z = sx * 0.55
		n.add_child(cs)
	return n


func _stone_ring() -> Node3D:
	var n := Node3D.new()
	n.position = FIRE
	var stone := _mat(Color(0.42, 0.41, 0.39))
	for k in 9:
		var a := k * TAU / 9.0
		var s := SphereMesh.new()
		s.radius = randf_range(0.11, 0.16)
		s.height = s.radius * 1.3
		s.radial_segments = 7
		s.rings = 4
		n.add_child(_mesh(s, Vector3(cos(a), 0.05, sin(a)) * 0.62, Vector3(0, randf() * TAU, 0), stone))
	return n


## Catre de campanha (dentro da barraca): estrado de madeira e lona — quem dorme deita nele (Bed).
func _cot() -> Node3D:
	var bed := StaticBody3D.new()
	bed.name = "Cot"
	bed.set_script(load("res://scripts/world/bed.gd"))
	bed.set("tier", 1)
	bed.position = COT
	bed.rotation.y = 0.0
	var wood := _mat(Color(0.4, 0.28, 0.16))
	for x in [-0.9, 0.9]:
		for z in [-0.35, 0.35]:
			bed.add_child(_mesh(_cyl(0.03, 0.42, 5), Vector3(x, 0.21, z), Vector3.ZERO, wood))
	bed.add_child(_mesh(_box(Vector3(1.95, 0.06, 0.78)), Vector3(0, 0.45, 0), Vector3.ZERO, _mat(Color(0.55, 0.5, 0.38))))
	bed.add_child(_mesh(_box(Vector3(1.6, 0.08, 0.66)), Vector3(0.1, 0.5, 0), Vector3.ZERO, _mat(Color(0.42, 0.18, 0.12))))
	bed.add_child(_mesh(_box(Vector3(0.36, 0.1, 0.5)), Vector3(-0.78, 0.52, 0), Vector3.ZERO, _mat(Color(0.8, 0.76, 0.66))))
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.95, 0.5, 0.78)
	cs.shape = bs
	cs.position.y = 0.25
	bed.add_child(cs)
	return bed


## Trempe sobre o fogo: tripé com a panela pendurada e o espeto em duas forquilhas.
func _tripod() -> Node3D:
	var n := Node3D.new()
	n.position = FIRE
	var wood := _mat(Color(0.35, 0.24, 0.14))
	for k in 3:
		var a := k * TAU / 3.0 + 0.4
		var foot := Vector3(cos(a), 0, sin(a)) * 0.75
		var top := Vector3(0, 1.25, 0)
		var mid := (foot + top) * 0.5
		var leg := _mesh(_cyl(0.025, foot.distance_to(top), 5), mid, Vector3.ZERO, wood)
		leg.look_at_from_position(mid, top, Vector3.RIGHT)
		leg.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		n.add_child(leg)
	var chain := _mesh(_cyl(0.006, 0.55, 4), Vector3(0, 0.98, 0), Vector3.ZERO, _mat(Color(0.25, 0.25, 0.26), 0.5))
	n.add_child(chain)
	var pot := MeshInstance3D.new()
	pot.name = "Pot"
	var pm := CylinderMesh.new()
	pm.top_radius = 0.17
	pm.bottom_radius = 0.13
	pm.height = 0.22
	pm.radial_segments = 12
	pot.mesh = pm
	pot.material_override = _mat(Color(0.14, 0.13, 0.13), 0.45)
	pot.position = Vector3(0, 0.62, 0)
	n.add_child(pot)
	# espeto (forquilhas dos lados, vara atravessada)
	for sx: float in [-0.55, 0.55]:
		n.add_child(_mesh(_cyl(0.02, 0.6, 5), Vector3(sx, 0.3, 0.32), Vector3.ZERO, wood))
	var spit := _mesh(_cyl(0.012, 1.25, 5), Vector3(0, 0.58, 0.32), Vector3(0, 0, PI * 0.5), wood)
	spit.name = "Spit"
	n.add_child(spit)
	_pot_steam = CPUParticles3D.new()
	_pot_steam.emitting = false
	_pot_steam.amount = 10
	_pot_steam.lifetime = 1.6
	_pot_steam.direction = Vector3.UP
	_pot_steam.spread = 12.0
	_pot_steam.initial_velocity_min = 0.3
	_pot_steam.initial_velocity_max = 0.5
	_pot_steam.gravity = Vector3(0, 0.15, 0)
	_pot_steam.scale_amount_min = 0.12
	_pot_steam.scale_amount_max = 0.3
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var sm := _mat(Color(1, 1, 1, 0.2))
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	gt.gradient = g
	sm.albedo_texture = gt
	q.material = sm
	_pot_steam.mesh = q
	_pot_steam.position = Vector3(0, 0.75, 0)
	n.add_child(_pot_steam)
	return n


func _rack() -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(-1.6, 0, -0.6)
	var wood := _mat(Color(0.36, 0.25, 0.15))
	for x in [-0.4, 0.4]:
		n.add_child(_mesh(_cyl(0.025, 1.1, 5), Vector3(x, 0.55, 0), Vector3.ZERO, wood))
	n.add_child(_mesh(_cyl(0.022, 0.9, 5), Vector3(0, 1.0, 0), Vector3(0, 0, PI * 0.5), wood))
	# peles secando no cavalete
	n.add_child(_mesh(_box(Vector3(0.6, 0.55, 0.02)), Vector3(0, 0.72, 0.02), Vector3(0.1, 0, 0), _mat(Color(0.45, 0.33, 0.22))))
	return n


func _seats() -> Node3D:
	var n := Node3D.new()
	var wood := _mat(Color(0.33, 0.23, 0.14))
	for s in SEATS:
		var to_fire := (FIRE - (s as Vector3))
		n.add_child(_mesh(_cyl(0.17, 0.62, 8), (s as Vector3) + Vector3(0, 0.17, 0) - to_fire.normalized() * 0.35,
			Vector3(0, atan2(to_fire.x, to_fire.z), PI * 0.5), wood))
	return n


## Ponto interativo (área) de cada coisa do acampamento.
func _spot(nm: String, at: Vector3, kind: String) -> Node3D:
	var a := StaticBody3D.new()
	a.name = nm
	a.collision_layer = 4
	a.collision_mask = 0
	a.set_script(load("res://scripts/world/camp_spot.gd"))
	a.set("camp", self)
	a.set("kind", kind)
	a.position = at
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.5
	cs.shape = sh
	a.add_child(cs)
	return a


# ---------------------------------------------------------------- uso

func is_ready() -> bool:
	return _parts.has("cot")


func seat_transform(i: int) -> Transform3D:
	var s: Vector3 = SEATS[i]
	var to_fire := FIRE - s
	var yaw := atan2(to_fire.x, to_fire.z)
	return global_transform * Transform3D(Basis(Vector3.UP, yaw + PI), s)


func cot() -> Bed:
	return _parts.get("cot") as Bed


func fire_lit() -> bool:
	return is_instance_valid(fire) and fire.lit


func light_fire(player: PlayerController) -> bool:
	if fire_lit():
		return true
	if player.inventory.count_of(&"firewood") < 3:
		Events.notify.emit("Precisa de 3 lenhas para acender")
		return false
	player.inventory.consume(&"firewood", 3)
	var len := player.animator().play_use(&"build_fire")
	player.set("_busy", len)
	if is_instance_valid(fire):
		_after(len * 0.8, func() -> void: fire.add_fuel(fire.seconds_per_log * 3.0))
	else:
		_after(len * 0.8, _light_fire)
	return true


## Lugares livres para companheiros (futuro): sentar no fogo e dormir.
func companion_spots() -> Array:
	var out: Array = []
	for i in range(1, SEATS.size()):
		out.append(seat_transform(i))
	return out


func join(npc: Node3D) -> void:
	if npc not in companions:
		companions.append(npc)


# ---------------------------------------------------------------- cozinha

const RECIPES := [
	{"id": &"roast_venison", "name": "Lombo de cervo no espeto", "needs": {&"venison": 1}, "gives": 1, "time": 9.0, "how": "spit"},
	{"id": &"roast_boar", "name": "Pernil de javali no espeto", "needs": {&"boar_meat": 2}, "gives": 1, "time": 11.0, "how": "spit"},
	{"id": &"hunter_stew", "name": "Ensopado do caçador (panela)", "needs": {&"venison": 1, &"can_beans": 1, &"water_bottle": 1}, "alt": {&"boar_meat": 1, &"bread": 1, &"water_bottle": 1}, "gives": 2, "time": 12.0, "how": "pot"},
	{"id": &"herbal_tea", "name": "Chá de ervas (panela)", "needs": {&"herbs": 2, &"water_bottle": 1}, "gives": 2, "time": 7.0, "how": "pot"},
	{"id": &"cereal_bar", "name": "Defumar carne seca", "needs": {&"venison": 1}, "alt": {&"boar_meat": 1}, "gives": 2, "time": 10.0, "how": "spit"},
]


func _has_all(inv: Inventory, needs: Dictionary) -> bool:
	for id in needs:
		if inv.count_of(id) < int(needs[id]):
			return false
	return true


func _needs_text(needs: Dictionary) -> String:
	var parts: Array = []
	for id in needs:
		var d := Items.get_item(id)
		parts.append("%d %s" % [int(needs[id]), d.display_name.to_lower() if d else String(id)])
	return ", ".join(parts)


func show_cook_menu(player: PlayerController) -> void:
	if not fire_lit():
		ChoicePanel.show_choices("A fogueira está apagada", [
			{"text": "Acender a fogueira (3 lenhas)", "disabled": player.inventory.count_of(&"firewood") < 3,
				"cb": func() -> void: light_fire(player)},
			{"text": "Voltar"}], false)
		return
	if not _cooking.is_empty():
		Events.notify.emit("Já tem comida no fogo")
		return
	var opts: Array = []
	for r: Dictionary in RECIPES:
		var needs: Dictionary = r.needs
		var ok := _has_all(player.inventory, needs)
		if not ok and r.has("alt") and _has_all(player.inventory, r.alt):
			needs = r.alt
			ok = true
		var d := Items.get_item(r.id)
		opts.append({"text": "%s → %d %s" % [r.name, int(r.gives), d.display_name.to_lower() if d else ""],
			"hint": _needs_text(needs), "disabled": not ok,
			"cb": _start_cooking.bind(player, r, needs)})
	opts.append({"text": "Voltar"})
	ChoicePanel.show_choices("Cozinhar na fogueira", opts, false)


func _start_cooking(player: PlayerController, r: Dictionary, needs: Dictionary) -> void:
	for id in needs:
		player.inventory.consume(id, int(needs[id]))
	_cooking = r
	_cook_t = float(r.time)
	var tri := _parts.get("tripod") as Node3D
	if String(r.how) == "spit":
		_spit_meat = _mesh(_box(Vector3(0.32, 0.14, 0.16)), Vector3(0, 0.58, 0.32), Vector3.ZERO, _mat(Color(0.55, 0.18, 0.15), 0.6))
		tri.add_child(_spit_meat)
		player.animator().set_pose(&"spit_turn")
		Sfx.play_3d(&"fire_log", global_transform * FIRE, -2.0)
	else:
		_pot_steam.emitting = true
		player.animator().set_pose(&"stir_pot")
		Sfx.play_3d(&"pour", global_transform * FIRE, -4.0)
	player.set("_busy", _cook_t + 0.5)
	Events.notify.emit("Cozinhando: %s" % r.name)


func _process(delta: float) -> void:
	if _cook_t > 0.0:
		_cook_t -= delta
		if is_instance_valid(_spit_meat):
			_spit_meat.rotate_x(delta * 1.6)
			var k := clampf(1.0 - _cook_t / float(_cooking.get("time", 1.0)), 0.0, 1.0)
			(_spit_meat.material_override as StandardMaterial3D).albedo_color = Color(0.55, 0.18, 0.15).lerp(Color(0.38, 0.2, 0.08), k)
		if _cook_t <= 0.0:
			_finish_cooking()
	_event_t -= delta
	if _event_t <= 0.0:
		_event_t = 20.0
		_night_tick()


func _finish_cooking() -> void:
	var r := _cooking
	_cooking = {}
	if is_instance_valid(_spit_meat):
		_spit_meat.queue_free()
	_pot_steam.emitting = false
	var p := _player
	if is_instance_valid(p):
		p.animator().set_pose(&"")
		var d := Items.get_item(r.id)
		var n := p.inventory.add_item(r.id, int(r.gives), 100.0)
		if n < int(r.gives):
			ItemPickup.spawn(get_parent(), r.id, int(r.gives) - n, 100.0, global_transform * (FIRE + Vector3(1, 0.5, 0)))
		Events.notify.emit("Pronto: %d %s" % [int(r.gives), d.display_name.to_lower() if d else ""])
		Reputation.deed("refeicoes")


# ---------------------------------------------------------------- sentado no fogo

func sit(player: PlayerController, i: int) -> void:
	var xf := seat_transform(i)
	player.global_position = Vector3(xf.origin.x, player.global_position.y, xf.origin.z)
	var f := global_transform * FIRE - player.global_position
	player.rotation.y = atan2(-f.x, -f.z)
	player.call("_lower_weapon")
	player.animator().set_pose(&"sit_ground")
	player.set("_busy", 1e6)
	player.stats.resting = true
	_seated_menu(player)


func _seated_menu(player: PlayerController) -> void:
	var inv := player.inventory
	var foods: Array = []
	for s in inv.stacks:
		var d := s.data()
		if d and d.category in [ItemData.Category.FOOD, ItemData.Category.DRINK] and d.is_usable() and d.id not in foods:
			foods.append(d.id)
	var opts: Array = [
		{"text": "Aquecer as mãos no fogo", "disabled": not fire_lit(), "cb": func() -> void:
			player.animator().play_use(&"rub_hands")
			player.stats.add_buff("aquecido", 240.0)
			_after(2.6, func() -> void: _seated_menu(player))},
		{"text": "Comer ou beber algo", "disabled": foods.is_empty(), "cb": func() -> void: _food_menu(player, foods)},
		{"text": "Cuidar dos ferimentos (atadura)", "disabled": inv.count_of(&"bandage") <= 0, "cb": func() -> void:
			inv.consume(&"bandage", 1)
			player.animator().play_use(&"wipe_face")
			player.stats.health = minf(100.0, player.stats.health + 35.0)
			player.stats.add_buff("vigor", 300.0)
			Events.notify.emit("Ferida limpa e enfaixada com calma: +35 de vida")
			_after(2.0, func() -> void: _seated_menu(player))},
		{"text": "Organizar e afiar o equipamento", "cb": func() -> void: _maintain(player)},
		{"text": "Fabricar pequenos itens", "cb": func() -> void: Crafting.show_menu(player, "camp", func() -> void: _seated_menu(player))},
		{"text": "Observar o ambiente", "cb": func() -> void: _observe(player)},
		{"text": "Descansar uma hora", "cb": func() -> void:
			ChoicePanel.fade_through(func() -> void:
				var wt := WorldTime.instance
				if wt:
					wt.hour += 1.0
					if wt.hour >= 24.0:
						wt.hour -= 24.0
						wt.day += 1
				player.stats.stamina = 100.0
				player.stats.health = minf(100.0, player.stats.health + 8.0)
				Events.notify.emit("Uma hora de descanso perto do fogo.")
				_night_tick(true)
				_seated_menu(player), 0.8)},
		{"text": "Levantar", "cb": func() -> void: stand(player)},
	]
	ChoicePanel.show_choices("", opts, false)


func _food_menu(player: PlayerController, foods: Array) -> void:
	var opts: Array = []
	for id in foods:
		var d := Items.get_item(id)
		opts.append({"text": "%s %s" % [d.use_verb, d.display_name.to_lower()], "cb": func() -> void:
			player.inventory.consume(id, 1)
			player.stats.consume(d)
			player.animator().play_use(&"sit_drink" if d.category == ItemData.Category.DRINK else &"sit_eat")
			Events.notify.emit("%s: %s" % [d.use_verb, d.display_name])
			_after(3.0, func() -> void: _seated_menu(player))})
	opts.append({"text": "Voltar", "cb": func() -> void: _seated_menu(player)})
	ChoicePanel.show_choices("Comer ou beber", opts, false)


func _maintain(player: PlayerController) -> void:
	player.animator().set_pose(&"kneel_work")
	Sfx.play_3d(&"sword_draw", player.global_position + Vector3.UP, -6.0)
	var fixed := 0
	for s in player.inventory.stacks:
		var d := s.data()
		if d and d.max_durability > 0.0 and s.durability < 100.0:
			s.durability = minf(100.0, s.durability + 35.0)
			fixed += 1
	for slot in player.inventory.equipment:
		var s = player.inventory.equipment[slot]
		if s and s.data() and s.data().max_durability > 0.0 and s.durability < 100.0:
			s.durability = minf(100.0, s.durability + 35.0)
			fixed += 1
	_after(4.0, func() -> void:
		player.animator().set_pose(&"sit_ground")
		Events.notify.emit("Lâminas afiadas, correias apertadas, flechas endireitadas (%d itens cuidados)." % fixed if fixed > 0 else "Tudo já estava em ordem.")
		player.inventory.changed.emit()
		_seated_menu(player))


## Olhar em volta com calma: ouve bichos por perto, vê a direção de rastros e às vezes nota algo.
func _observe(player: PlayerController) -> void:
	player.animator().set_pose(&"")
	player.animator().play_use(&"examine_object")
	_after(2.8, func() -> void:
		var lines: Array = []
		var near := {}
		for a in get_tree().get_nodes_in_group("animals"):
			var an := a as Animal
			if an.is_dead():
				continue
			var d := an.global_position.distance_to(global_position)
			if d < 160.0:
				var nm := an.display_name()
				if not near.has(nm) or d < float(near[nm][0]):
					near[nm] = [d, an.global_position]
		for nm in near:
			lines.append("%s ao %s" % [nm, Rumors.direction_word(global_position, near[nm][1])])
		var tip := ""
		var legend := Hunting.legend_here(global_position)
		if legend != "":
			tip = " Um silêncio estranho caiu sobre o mato... algo grande anda por perto."
		for d in get_tree().get_nodes_in_group("discovery_sites"):
			if not d.get("discovered") and (d as Node3D).global_position.distance_to(global_position) < 260.0:
				tip += " Ao longe, ao %s, uma silhueta de pedra que não parece natural." % Rumors.direction_word(global_position, (d as Node3D).global_position)
				break
		Events.notify.emit(("Você observa e escuta: " + ", ".join(lines) + "." if not lines.is_empty() else "Só o vento e o crepitar do fogo.") + tip)
		player.animator().set_pose(&"sit_ground")
		_seated_menu(player))


func stand(player: PlayerController) -> void:
	ChoicePanel.close()
	player.animator().set_pose(&"")
	player.stats.resting = false
	player.set("_busy", 0.6)


# ---------------------------------------------------------------- cavalo

func care_for_horse(player: PlayerController) -> void:
	var best: Horse = null
	var bd := 30.0
	for h in get_tree().get_nodes_in_group("horses"):
		var d := (h as Node3D).global_position.distance_to(player.global_position)
		if d < bd and not (h as Horse).is_occupied():
			bd = d
			best = h
	if best == null:
		Events.notify.emit("Nenhum cavalo por perto (assobie para chamar o seu)")
		return
	var at := player.global_position + (-player.global_basis.z) * 1.4
	best.global_position = Vector3(at.x, best.global_position.y, at.z)
	best.rotation.y = player.rotation.y + PI * 0.5
	player.animator().set_pose(&"brush_horse")
	player.set("_busy", 6.0)
	Sfx.play_3d(&"horse_snort", best.global_position + Vector3.UP * 1.5, -2.0)
	_after(6.0, func() -> void:
		if is_instance_valid(player):
			player.animator().set_pose(&"")
		if is_instance_valid(best):
			best.stamina = 100.0
			Sfx.play_3d(&"horse_neigh", best.global_position + Vector3.UP * 1.6, -6.0)
		Events.notify.emit("Cavalo escovado, alimentado e descansado: fôlego cheio."))


# ---------------------------------------------------------------- desmontar

func pack_up(player: PlayerController) -> void:
	if not _cooking.is_empty():
		Events.notify.emit("Espere a comida ficar pronta")
		return
	player.set("_busy", 7.0)
	player.animator().set_pose(&"kneel_work")
	if is_instance_valid(fire) and fire.lit:
		fire.extinguish()
	var tent := _parts.get("tent") as Node3D
	_after(1.0, func() -> void:
		for k in ["seats", "rack", "tripod", "cot", "ring", "tent_body"]:
			if _parts.has(k) and is_instance_valid(_parts[k]):
				(_parts[k] as Node3D).queue_free()
		for k in _parts.keys():
			if String(k).begins_with("spot"):
				(_parts[k] as Node3D).queue_free())
	_after(2.5, func() -> void:
		player.animator().set_pose(&"hang_laundry")
		if is_instance_valid(tent):
			create_tween().tween_property(tent, "scale", Vector3(1, 0.05, 1), 1.8))
	_after(4.8, func() -> void:
		player.animator().set_pose(&"hammer_stake"))
	_after(6.8, func() -> void:
		player.animator().set_pose(&"")
		player.inventory.add_item(&"camp_kit", 1)
		Events.notify.emit("Acampamento desmontado. O kit voltou para a bolsa.")
		if current == self:
			current = null
		queue_free())


# ---------------------------------------------------------------- acontecimentos da noite

## De vez em quando (jogador no acampamento à noite, ou dormindo nele): algo acontece.
func _night_tick(force := false) -> void:
	if not is_ready() or not is_instance_valid(_player):
		return
	var wt := WorldTime.instance
	if wt == null or (not wt.is_night() and not force):
		return
	if _player.global_position.distance_to(global_position) > 25.0:
		return
	var day := wt.day
	if int(_night_done.get(day, 0)) >= 2:
		return
	if randf() > (0.5 if force else 0.12):
		return
	_night_done[day] = int(_night_done.get(day, 0)) + 1
	start_event(roll_event())


func roll_event() -> String:
	var opts := ["wolves", "traveler", "sounds", "weather", "merchant"]
	if not hidden:
		opts += ["bandits", "bandits"]
	elif Reputation.total_bounty() > 0:
		opts.append("sounds")
	if Reputation.total_bounty() >= 100 and not hidden:
		opts.append("patrol")
	return opts.pick_random()


## Dormindo na barraca: a noite pode ser interrompida. Retorna quantas horas dormiu de fato
## e o acontecimento que acordou (ou "").
func sleep_roll(hours: float) -> Array:
	var wt := WorldTime.instance
	var night := wt != null and (wt.is_night() or hours >= 3.0)
	if not night or randf() > clampf(0.12 * hours, 0.0, 0.55):
		return [hours, ""]
	return [randf_range(1.0, maxf(1.0, hours - 0.5)), roll_event()]


func start_event(kind: String) -> void:
	var ed := get_tree().get_first_node_in_group("event_director") as EventDirector
	var wl := get_tree().get_first_node_in_group("wildlife") as Wildlife
	var away := global_position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 45.0
	match kind:
		"wolves":
			if wl:
				var pack := wl.spawn_wolves_at(_ground(_player, away), randi_range(2, 3))
				for w in pack:
					(w as Animal)._target = global_position
				Events.notify.emit("Olhos brilhando no escuro, além da fogueira... Lobos rondando o acampamento!")
		"traveler":
			if ed:
				var v := ed._villager(away, Villager.Role.WANDER, Color(0.55, 0.45, 0.35))
				v.set_meta("traveler", true)
				_visitors.append(v)
				var xf := seat_transform(2)
				v.waypoints = PackedVector3Array([xf.origin])
				v.wander_radius = 1.0
				v.global_position = _ground(_player, global_position.lerp(away, 0.3))
				Events.notify.emit("Um viajante se aproxima com as mãos à vista: \"Posso me aquecer no seu fogo esta noite?\"")
				_after(8.0, func() -> void:
					if is_instance_valid(v) and is_instance_valid(_player):
						var tip := Rumors.pick(v, 35.0)
						Events.notify.emit("O viajante: \"Obrigado pelo fogo, amigo. %s\"" % (tip if tip != "" else "Que a estrada te seja leve.")))
				_after(240.0, func() -> void:
					if is_instance_valid(v):
						v.queue_free())
		"sounds":
			Sfx.play_3d(&"tree_creak", away, 6.0)
			_after(2.0, func() -> void: Sfx.play_3d(&"wood_knock", away, 4.0))
			var t := Tracks.instance
			if t:
				for k in 6:
					t.add("giant", away.lerp(global_position, k / 12.0), randf() * TAU, 999, "elder_wolf" if randf() < 0.5 else "iron_tusk")
			Events.notify.emit("Galhos estalando no escuro... algo enorme passou perto do acampamento. De manhã dá para ver as marcas.")
		"bandits":
			if ed:
				for k in 2:
					var b := ed._bandit(away + Vector3(k * 1.5, 0, 0), 0.5)
					b.set_meta("camp_raider", true)
				Events.notify.emit("Vozes baixas e o brilho de lâminas na escuridão... Bandidos atrás do seu acampamento!")
		"weather":
			var wt := WorldTime.instance
			if wt:
				wt.set_weather(WorldTime.W.STORM if randf() < 0.5 else WorldTime.W.RAIN)
				Events.notify.emit("O vento muda, cheiro de chuva: o tempo vira. Ainda bem que a barraca está firme.")
		"merchant":
			if ed:
				var v := ed._villager(away, Villager.Role.SHOPKEEPER, Color(0.5, 0.35, 0.25))
				var shop := Shop.new()
				shop.kind = "general"
				v.add_child(shop)
				v.set_meta("shop", shop)
				v.waypoints = PackedVector3Array([seat_transform(2).origin])
				_visitors.append(v)
				Events.notify.emit("Um mercador de estrada para no seu fogo: \"Algo para comprar ou vender, caçador?\"")
				_after(300.0, func() -> void:
					if is_instance_valid(v):
						v.queue_free())
		"patrol":
			if ed:
				for k in 2:
					var g := ed._villager(away + Vector3(k * 1.2, 0, 0), Villager.Role.GUARD)
					g.waypoints = PackedVector3Array([global_position])
				Events.notify.emit("Tochas na estrada... uma patrulha está seguindo o rastro do seu fogo!")
