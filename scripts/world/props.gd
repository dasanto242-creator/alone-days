class_name Props
extends RefCounted
## Objetos pequenos do dia a dia feitos por código (caneca, prato, tigela, colher, jarra, bandeja,
## vassoura, pano, concha, tabuinha, alaúde, cadeira, vela, cartas, caixa). Cada malha é feita uma
## vez e compartilhada (todas as canecas do mundo usam a mesma malha = desenho em lote).

static var _meshes := {}
static var _mats := {}


static func mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	var c: Color = {
		"wood": Color(0.45, 0.3, 0.17), "wood_dark": Color(0.27, 0.17, 0.1), "tin": Color(0.62, 0.62, 0.6),
		"clay": Color(0.62, 0.38, 0.24), "ale": Color(0.62, 0.38, 0.1), "mead": Color(0.8, 0.55, 0.15),
		"water": Color(0.4, 0.5, 0.55), "stew": Color(0.42, 0.22, 0.1), "bread": Color(0.78, 0.55, 0.28),
		"cheese": Color(0.92, 0.78, 0.36), "pie": Color(0.72, 0.46, 0.2), "meat": Color(0.5, 0.2, 0.14),
		"cloth": Color(0.82, 0.78, 0.66), "straw": Color(0.78, 0.66, 0.36), "wax": Color(0.93, 0.9, 0.78),
		"slate": Color(0.16, 0.17, 0.18), "card": Color(0.9, 0.87, 0.78), "rope": Color(0.6, 0.5, 0.35),
		"dirty": Color(0.35, 0.28, 0.2), "apple": Color(0.62, 0.12, 0.08), "foam": Color(0.95, 0.92, 0.84),
		"leather": Color(0.36, 0.22, 0.12), "iron": Color(0.3, 0.3, 0.32), "steel": Color(0.72, 0.72, 0.74),
		"raw_meat": Color(0.62, 0.15, 0.13), "fat": Color(0.92, 0.86, 0.74), "bone": Color(0.86, 0.82, 0.7),
		"stick": Color(0.5, 0.38, 0.24), "cork": Color(0.62, 0.48, 0.32), "bamboo": Color(0.7, 0.6, 0.38),
	}.get(key, Color(0.5, 0.5, 0.5))
	m.albedo_color = c
	m.roughness = 0.35 if key in ["tin", "ale", "mead", "water", "stew"] else 0.85
	m.metallic = 0.6 if key == "tin" else 0.0
	if key == "flame":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.72, 0.3)
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = m
	return m


## Peças: [forma, material, tamanho/raio, Transform3D]
static func _build(parts: Array) -> ArrayMesh:
	var by_mat := {}
	for p in parts:
		var key: String = p[1]
		if not by_mat.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			by_mat[key] = st
		var pm: PrimitiveMesh
		match p[0]:
			"box":
				var b := BoxMesh.new()
				b.size = p[2]
				pm = b
			"cyl":
				var c := CylinderMesh.new()
				var sz: Vector3 = p[2]
				c.top_radius = sz.x
				c.bottom_radius = sz.z
				c.height = sz.y
				c.radial_segments = 10
				c.rings = 1
				pm = c
			"sph":
				var sp := SphereMesh.new()
				var r: Vector3 = p[2]
				sp.radius = r.x
				sp.height = r.y
				sp.radial_segments = 10
				sp.rings = 6
				pm = sp
			"quad":
				var q := QuadMesh.new()
				q.size = Vector2((p[2] as Vector3).x, (p[2] as Vector3).y)
				pm = q
		(by_mat[key] as SurfaceTool).append_from(pm, 0, p[3])
	var am := ArrayMesh.new()
	for key in by_mat:
		var st: SurfaceTool = by_mat[key]
		st.generate_normals()
		am = st.commit(am)
		am.surface_set_material(am.get_surface_count() - 1, mat(key))
	return am


static func T(x: float, y: float, z: float, rx := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, rx), Vector3(x, y, z))


static func mesh(kind: String) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var parts: Array = []
	match kind:
		"mug", "mug_ale", "mug_mead", "mug_water":
			parts = [["cyl", "wood", Vector3(0.042, 0.11, 0.046), T(0, 0.055, 0)],
				["box", "wood_dark", Vector3(0.016, 0.07, 0.03), T(0.056, 0.06, 0)],
				["cyl", "wood_dark", Vector3(0.046, 0.008, 0.046), T(0, 0.106, 0)]]
			if kind != "mug":
				var liquid := {"mug_ale": "ale", "mug_mead": "mead", "mug_water": "water"}[kind] as String
				parts.append(["cyl", liquid, Vector3(0.038, 0.004, 0.038), T(0, 0.1, 0)])
				if kind == "mug_ale":
					parts.append(["cyl", "foam", Vector3(0.038, 0.01, 0.038), T(0, 0.105, 0)])
		"plate", "plate_dirty":
			parts = [["cyl", "clay", Vector3(0.12, 0.016, 0.1), T(0, 0.008, 0)]]
			if kind == "plate_dirty":
				parts.append(["cyl", "dirty", Vector3(0.07, 0.003, 0.07), T(0.01, 0.017, 0.0)])
		"bowl_stew", "bowl_empty":
			parts = [["cyl", "clay", Vector3(0.085, 0.06, 0.055), T(0, 0.03, 0)]]
			if kind == "bowl_stew":
				parts.append(["cyl", "stew", Vector3(0.078, 0.004, 0.078), T(0, 0.055, 0)])
				parts.append(["sph", "meat", Vector3(0.02, 0.03, 0), T(0.02, 0.058, 0.01)])
		"plate_bread":
			parts = [["cyl", "clay", Vector3(0.12, 0.016, 0.1), T(0, 0.008, 0)],
				["sph", "bread", Vector3(0.07, 0.07, 0), Transform3D(Basis().scaled(Vector3(1.2, 0.8, 0.9)), Vector3(0, 0.04, 0))]]
		"plate_pie":
			parts = [["cyl", "clay", Vector3(0.12, 0.016, 0.1), T(0, 0.008, 0)],
				["cyl", "pie", Vector3(0.09, 0.045, 0.095), T(0, 0.04, 0)]]
		"plate_cheese":
			parts = [["cyl", "clay", Vector3(0.12, 0.016, 0.1), T(0, 0.008, 0)],
				["cyl", "cheese", Vector3(0.06, 0.05, 0.06), T(0, 0.04, 0)], ["sph", "apple", Vector3(0.03, 0.06, 0), T(0.07, 0.045, 0.02)]]
		"spoon":
			parts = [["box", "tin", Vector3(0.012, 0.004, 0.13), T(0, 0, -0.06)], ["sph", "tin", Vector3(0.018, 0.012, 0), T(0, 0, -0.13)]]
		"bite":
			parts = [["box", "tin", Vector3(0.012, 0.004, 0.13), T(0, 0, -0.06)], ["sph", "stew", Vector3(0.02, 0.02, 0), T(0, 0.006, -0.13)]]
		"jug":
			parts = [["cyl", "clay", Vector3(0.045, 0.2, 0.065), T(0, 0.1, 0)], ["box", "clay", Vector3(0.018, 0.1, 0.03), T(-0.07, 0.11, 0)]]
		"tray":
			parts = [["box", "wood", Vector3(0.44, 0.02, 0.3), T(0, 0, 0)], ["box", "wood_dark", Vector3(0.44, 0.03, 0.015), T(0, 0.015, 0.15)],
				["box", "wood_dark", Vector3(0.44, 0.03, 0.015), T(0, 0.015, -0.15)]]
		"broom":
			parts = [["cyl", "wood", Vector3(0.014, 1.4, 0.016), T(0, 0, -0.7, PI * 0.5)],
				["box", "straw", Vector3(0.22, 0.05, 0.14), T(0, 0, 0.02)]]
		"rag":
			parts = [["box", "cloth", Vector3(0.12, 0.02, 0.1), T(0, 0, 0)]]
		"ladle":
			parts = [["cyl", "wood", Vector3(0.01, 0.4, 0.012), T(0, -0.15, 0)], ["sph", "wood", Vector3(0.04, 0.04, 0), T(0, -0.36, 0)]]
		"slate":
			parts = [["box", "wood_dark", Vector3(0.2, 0.012, 0.26), T(0, 0, 0)], ["box", "slate", Vector3(0.17, 0.004, 0.22), T(0, 0.007, 0)]]
		"lute":
			parts = [["sph", "wood", Vector3(0.17, 0.12, 0), Transform3D(Basis().scaled(Vector3(1.0, 1.0, 1.25)), Vector3.ZERO)],
				["box", "wood_dark", Vector3(0.05, 0.025, 0.5), T(0, 0.02, -0.38)]]
		"pouch":
			parts = [["box", "leather", Vector3(0.1, 0.12, 0.05), T(0, 0, 0)], ["box", "leather", Vector3(0.105, 0.05, 0.055), T(0, 0.045, 0.002)],
				["box", "iron", Vector3(0.02, 0.02, 0.01), T(0, 0.03, 0.03)]]
		"hammer":
			parts = [["box", "wood", Vector3(0.025, 0.025, 0.3), T(0, 0, -0.12)], ["box", "iron", Vector3(0.1, 0.035, 0.035), T(0, 0, -0.27)]]
		"cards":
			parts = [["box", "card", Vector3(0.06, 0.004, 0.09), T(0, 0, 0)]]
		"crate":
			parts = [["box", "wood", Vector3(0.48, 0.32, 0.34), T(0, 0, 0)], ["box", "wood_dark", Vector3(0.5, 0.04, 0.36), T(0, 0.15, 0)]]
		"candle":
			parts = [["cyl", "wax", Vector3(0.018, 0.16, 0.02), T(0, 0.08, 0)], ["cyl", "tin", Vector3(0.045, 0.012, 0.045), T(0, 0.006, 0)]]
		"chair":
			# assento a 0.46 m, de frente para -Z (encosto em +Z)
			parts = [["box", "wood", Vector3(0.42, 0.04, 0.42), T(0, 0.45, 0)]]
			for sx: float in [-0.18, 0.18]:
				for sz: float in [-0.18, 0.18]:
					parts.append(["box", "wood_dark", Vector3(0.04, 0.45, 0.04), T(sx, 0.225, sz)])
				parts.append(["box", "wood_dark", Vector3(0.04, 0.5, 0.04), T(sx, 0.72, 0.19)])
			for k in 2:
				parts.append(["box", "wood", Vector3(0.38, 0.06, 0.025), T(0, 0.68 + k * 0.2, 0.19)])
		"knife":
			# faca de caça: cabo de couro com guarda de ferro, lâmina saindo pelo lado do polegar (-Z)
			parts = [["box", "leather", Vector3(0.026, 0.03, 0.11), T(0, 0, 0.02)],
				["box", "iron", Vector3(0.05, 0.012, 0.014), T(0, 0, -0.04)],
				["box", "steel", Vector3(0.004, 0.032, 0.15), T(0, 0.004, -0.12)],
				["box", "steel", Vector3(0.004, 0.018, 0.03), T(0, -0.002, -0.205)]]
		"stick":
			# graveto verde descascado (eixo -Z, 1,15 m), ponta afiada
			parts = [["cyl", "stick", Vector3(0.011, 1.15, 0.013), T(0, 0, -0.575, PI * 0.5)]]
		"fishing_rod":
			# vara: cabo de cortiça na mão, molinete embaixo, vara afinando até a ponta (eixo -Z, 2,2 m)
			parts = [["cyl", "cork", Vector3(0.017, 0.36, 0.017), T(0, 0, 0.04, PI * 0.5)],
				["cyl", "iron", Vector3(0.035, 0.03, 0.035), Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(-0.05, 0, 0.08))],
				["box", "iron", Vector3(0.05, 0.012, 0.012), T(-0.03, 0, 0.08)],
				["cyl", "bamboo", Vector3(0.008, 1.05, 0.012), T(0, 0, -0.66, PI * 0.5)],
				["cyl", "bamboo", Vector3(0.004, 0.85, 0.008), T(0, 0, -1.6, PI * 0.5)]]
		"meat_chunk":
			parts = [["sph", "raw_meat", Vector3(0.075, 0.09, 0), Transform3D(Basis().scaled(Vector3(1.35, 0.7, 1.0)), Vector3(0, 0.03, 0))],
				["box", "fat", Vector3(0.12, 0.012, 0.05), T(0.01, 0.055, 0.01)]]
		"bones":
			parts = [["cyl", "bone", Vector3(0.016, 0.32, 0.018), Transform3D(Basis(Vector3.FORWARD, PI * 0.5).rotated(Vector3.UP, 0.4), Vector3(0, 0.02, 0))],
				["cyl", "bone", Vector3(0.014, 0.26, 0.016), Transform3D(Basis(Vector3.FORWARD, PI * 0.5).rotated(Vector3.UP, -0.5), Vector3(0.02, 0.05, 0.04))],
				["sph", "bone", Vector3(0.03, 0.05, 0), T(0.15, 0.03, -0.06)]]
		"trophy":
			# galhada/presas/caninos: arcos de osso
			for k in 4:
				var a := -0.6 + k * 0.4
				parts.append(["cyl", "bone", Vector3(0.008, 0.16, 0.016),
					Transform3D(Basis(Vector3.RIGHT, 1.1).rotated(Vector3.UP, a), Vector3(cos(a) * 0.05, 0.05, sin(a) * 0.05))])
		"stool":
			parts = [["cyl", "wood", Vector3(0.18, 0.04, 0.18), T(0, 0.45, 0)]]
			for k in 3:
				var a := k * TAU / 3.0
				parts.append(["box", "wood_dark", Vector3(0.035, 0.45, 0.035), T(cos(a) * 0.12, 0.225, sin(a) * 0.12)])
	var m := _build(parts)
	_meshes[kind] = m
	return m


static func make(kind: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(kind)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = kind.capitalize().replace(" ", "")
	return mi


## Ferramenta segurada pela animação (SurvivorAnimator.set_tool).
static func tool_mesh(kind: StringName) -> Node3D:
	if kind == &"roast_stick":
		return roast_stick()
	if kind == &"hunting_map":
		# pergaminho de 64 × 46 cm (a textura do mapa vem do HuntingMap) com uma moldura de couro
		var root := Node3D.new()
		root.name = "HuntingMapProp"
		var paper := MeshInstance3D.new()
		paper.name = "Paper"
		var q := QuadMesh.new()
		q.size = Vector2(0.64, 0.457)
		paper.mesh = q
		paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(paper)
		var back := MeshInstance3D.new()
		var bq := QuadMesh.new()
		bq.size = Vector2(0.65, 0.467)
		back.mesh = bq
		back.position = Vector3(0, 0, -0.003)
		back.rotation.y = PI
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(0.72, 0.62, 0.45)
		back.material_override = bm
		root.add_child(back)
		return root
	return make(String(kind))


## Espeto de mão: o graveto (eixo -Z) com um pedaço de carne perto da ponta. A carne tem material
## próprio (a cor muda enquanto assa) e começa escondida (é enfiada durante a animação).
static func roast_stick() -> Node3D:
	var root := make("stick")
	root.name = "RoastStick"
	var meat := MeshInstance3D.new()
	meat.name = "Meat"
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.12
	sm.radial_segments = 10
	sm.rings = 6
	meat.mesh = sm
	meat.scale = Vector3(1.0, 1.0, 1.5)
	meat.position = Vector3(0, 0, -0.95)
	var m := StandardMaterial3D.new()
	m.albedo_color = mat("raw_meat").albedo_color
	m.roughness = 0.55
	meat.material_override = m
	meat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	meat.visible = false
	root.add_child(meat)
	return root


## Copo/prato certo para cada item da taverna.
static func dish_for(item_id: StringName) -> String:
	match item_id:
		&"mead":
			return "mug_mead"
		&"ale":
			return "mug_ale"
		&"water_bottle":
			return "mug_water"
		&"stew":
			return "bowl_stew"
		&"meat_pie":
			return "plate_pie"
		&"cheese":
			return "plate_cheese"
		_:
			return "plate_bread"


static func is_drink(item_id: StringName) -> bool:
	return item_id in [&"mead", &"ale", &"water_bottle"]
