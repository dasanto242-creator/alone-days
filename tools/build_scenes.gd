extends Node
## Ferramenta de desenvolvimento: gera as cenas da Etapa 1 a partir de código.
## Uso: godot --headless --path . res://tools/build_scenes.tscn
## (roda como cena para que os autoloads Events/GameSettings/TouchInput existam)
## Depois de gerado, tudo pode ser editado normalmente no editor do Godot.

const PLAYER_SCENE := "res://scenes/player/player.tscn"
const CAMERA_SCENE := "res://scenes/player/camera_rig.tscn"
const HUD_SCENE := "res://scenes/ui/hud.tscn"
const SANDBOX_SCENE := "res://scenes/world/test_sandbox.tscn"
const PICKUP_SCENE := "res://scenes/world/item_pickup.tscn"
const SURVIVOR_MODEL := "res://assets/models/survivor/survivor.glb"
const BANDIT_MODEL := "res://assets/models/bandit/bandit.glb"
const BANDIT_SCENE := "res://scenes/characters/bandit.tscn"
const HORSE_SCENE := "res://scenes/characters/horse.tscn"
const HORSE_MODEL_PATH := "res://assets/models/horse/horse.glb"
## Cavalos soltos no campo: posição, rumo, pelagem (cor que multiplica a baia) e nome.
const HORSES := [[Vector3(-4.0, 0.0, 12.0), 200.0, Color(1, 1, 1), "Cavalo baio"],
	[Vector3(22.0, 0.0, 18.0), 70.0, Color(0.3, 0.27, 0.27), "Cavalo negro"],
	[Vector3(-26.0, 0.0, -6.0), 130.0, Color(1.08, 0.8, 0.64), "Cavalo alazão"]]
## Acampamento de bandidos (fogueira no centro, barracas, pontos de nascimento).
const CAMP_SPOT := Vector3(24.0, 0.0, -30.0)
const DRAGON_SCENE := "res://scenes/characters/dragon.tscn"
const DRAGON_SPOT := Vector3(30.0, 0.0, 4.0)
const WORLD_SCENE := "res://scenes/world/world_terrain.scn"
const PLACES_SCENE := "res://scenes/world/places.scn"
const CAVES_SCENE := "res://scenes/world/caves.scn"
const VILLAGER_SCENE := "res://scenes/characters/villager.tscn"
const VILLAGER_MODEL := "res://assets/models/villager/villager.glb"
const TRUCK_SCENE := "res://scenes/world/truck.tscn"
const COOLER_SCENE := "res://scenes/world/cooler.tscn"
const BOAT_SCENE := "res://scenes/world/boat.tscn"
const WorldGen := preload("res://tools/world_gen.gd")
const WorldPlaces := preload("res://tools/world_places.gd")
const HomesteadGen := preload("res://tools/homestead_gen.gd")
var wp: WorldPlaces
var wg: WorldGen
const CATALOG_PATH := "res://data/item_catalog.tres"

const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_INTERACTABLE := 4
const LAYER_TRIGGER := 8
const LAYER_ENEMY := 16

var _materials := {}


func _ready() -> void:
	var ok := true
	ok = _build_items() and ok
	ok = _save(_build_pickup(), PICKUP_SCENE) and ok
	ok = _save(_build_player(), PLAYER_SCENE) and ok
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes/characters"))
	ok = _save(_build_villager(), VILLAGER_SCENE) and ok
	ok = _save(_build_animal("deer"), "res://scenes/characters/deer.tscn") and ok
	ok = _save(_build_animal("boar"), "res://scenes/characters/boar.tscn") and ok
	ok = _save(_build_animal("wolf"), "res://scenes/characters/wolf.tscn") and ok
	ok = _save(_build_truck(), TRUCK_SCENE) and ok
	ok = _save(_build_cooler(), COOLER_SCENE) and ok
	ok = _save(_node(RigidBody3D, "Boat", null, "res://scripts/vehicles/boat.gd"), BOAT_SCENE) and ok
	ok = _save(_build_camera_rig(), CAMERA_SCENE) and ok
	ok = _save(_build_hud(), HUD_SCENE) and ok
	ok = _save(_build_sandbox(), SANDBOX_SCENE) and ok
	print("build_scenes: ", "OK" if ok else "FALHOU")
	get_tree().quit(0 if ok else 1)


# ---------------------------------------------------------------- utilidades

func _save(root: Node, path: String) -> bool:
	_assign_owner(root, root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		# cenas binárias grandes (terreno, lugares, cavernas) vão comprimidas: APK bem menor
		err = ResourceSaver.save(packed, path, ResourceSaver.FLAG_COMPRESS if path.ends_with(".scn") else 0)
	root.free()
	if err != OK:
		push_error("Falha ao salvar %s (%d)" % [path, err])
	return err == OK


func _assign_owner(node: Node, owner_node: Node) -> void:
	for child in node.get_children():
		child.owner = owner_node
		if child.scene_file_path.is_empty():
			_assign_owner(child, owner_node)


func _node(type: Object, node_name: String, parent: Node = null, script_path := "") -> Node:
	var n: Node = type.new()
	n.name = node_name
	if not script_path.is_empty():
		n.set_script(load(script_path))
	if parent:
		parent.add_child(n)
	return n


func _mat(color: Color, roughness := 0.9) -> StandardMaterial3D:
	var key := "%s_%s" % [color.to_html(), roughness]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = roughness
		_materials[key] = m
	return _materials[key]


func _mesh(parent: Node, node_name: String, mesh: Mesh, color: Variant, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := _node(MeshInstance3D, node_name, parent) as MeshInstance3D
	mi.mesh = mesh
	mi.material_override = color if color is Material else _mat(color)
	mi.position = pos
	return mi


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 12
	m.rings = 4
	return m


## Junta todas as malhas visuais de `root` (menos as dentro de `skip`) numa só, uma superfície
## por material: dezenas de pecinhas viram poucas chamadas de desenho. A colisão fica como está.
func _merge_meshes(root: Node3D, merged_name: String, skip: Array = []) -> void:
	var groups := {}
	var to_free: Array = []
	var inv := root.global_transform.affine_inverse() if root.is_inside_tree() else Transform3D()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var skip_it := false
		for sk in skip:
			if mi == sk or (sk as Node).is_ancestor_of(mi):
				skip_it = true
		if skip_it or mi.material_override == null:
			continue
		var xf := _local_xform(root, mi)
		var mat: Material = mi.material_override
		if not groups.has(mat):
			groups[mat] = []
		groups[mat].append([mi.mesh, xf])
		to_free.append(mi)
	var out := ArrayMesh.new()
	for mat in groups:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for pair in groups[mat]:
			var m: Mesh = pair[0]
			for sidx in m.get_surface_count():
				st.append_from(m, sidx, pair[1])
		st.generate_tangents()
		st.commit(out)
		out.surface_set_material(out.get_surface_count() - 1, mat)
	for mi in to_free:
		mi.free()
	var merged := MeshInstance3D.new()
	merged.name = merged_name
	merged.mesh = out
	root.add_child(merged)


func _local_xform(root: Node, n: Node) -> Transform3D:
	var t := Transform3D()
	var cur := n
	while cur != root and cur != null:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


## Bloco sólido (visual + colisão).
func _block(parent: Node, node_name: String, size: Vector3, pos: Vector3, color: Variant,
		layer := LAYER_WORLD, rot_deg := Vector3.ZERO) -> StaticBody3D:
	var body := _node(StaticBody3D, node_name, parent) as StaticBody3D
	body.position = pos
	body.rotation_degrees = rot_deg
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var col := _node(CollisionShape3D, "Collision", body) as CollisionShape3D
	col.shape = shape
	var box := BoxMesh.new()
	box.size = size
	_mesh(body, "Mesh", box, color)
	return body


# ---------------------------------------------------------------- personagem

func _build_player() -> Node:
	var player := _node(CharacterBody3D, "Player", null, "res://scripts/player/player_controller.gd") as CharacterBody3D
	player.collision_layer = LAYER_PLAYER
	player.collision_mask = LAYER_WORLD | LAYER_ENEMY | 32 | 64  # não atravessa inimigos, montarias nem moradores
	player.floor_max_angle = deg_to_rad(46.0)
	player.floor_snap_length = 0.35

	# cápsula justa ao corpo (ombros ~0,45 m): encosta de verdade em paredes e objetos
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.8
	var col := _node(CollisionShape3D, "CollisionShape3D", player) as CollisionShape3D
	col.shape = capsule
	col.position.y = 0.9

	_node(Node, "Survival", player, "res://scripts/survival/survival_stats.gd")
	_node(Node, "Weapons", player, "res://scripts/player/weapon_handler.gd")
	_node(Node, "Parkour", player, "res://scripts/player/parkour.gd")

	# Modelo 3D do sobrevivente (gerado no Blender por tools/character/build_survivor.py)
	var visual := _node(Node3D, "Visual", player, "res://scripts/player/survivor_animator.gd")
	var model := (load(SURVIVOR_MODEL) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	model.name = "Model"
	model.rotation_degrees.y = 180.0  # o modelo olha para +Z; o jogo usa -Z como frente
	visual.add_child(model)

	# Área à frente do personagem que detecta portas e objetos interativos
	var area := _node(Area3D, "InteractionArea", visual) as Area3D
	area.collision_layer = 0
	area.collision_mask = LAYER_INTERACTABLE
	area.monitorable = false
	var sphere := SphereShape3D.new()
	sphere.radius = 1.1
	var area_col := _node(CollisionShape3D, "Shape", area) as CollisionShape3D
	area_col.shape = sphere
	area_col.position = Vector3(0, 1.0, -0.7)
	return player


# ---------------------------------------------------------------- bandido e cavalo

## Morador das vilas: mesmo esqueleto/animações, roupa clara que cada um tinge com uma cor.
func _build_villager() -> Node:
	var v := _node(CharacterBody3D, "Villager", null, "res://scripts/ai/villager.gd") as CharacterBody3D
	v.collision_layer = 64 | LAYER_INTERACTABLE
	v.collision_mask = LAYER_WORLD | 64
	v.floor_snap_length = 0.3
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	var col := _node(CollisionShape3D, "CollisionShape3D", v) as CollisionShape3D
	col.shape = capsule
	col.position.y = 0.9
	var visual := _node(Node3D, "Visual", v, "res://scripts/player/survivor_animator.gd")
	var model := (load(VILLAGER_MODEL) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	model.name = "Model"
	model.rotation_degrees.y = 180.0
	visual.add_child(model)
	return v


## Bicho do mato: mesmo esqueleto do cavalo em outra escala (cervo esguio, lobo baixo).
func _build_animal(species: String) -> Node:
	var a := _node(CharacterBody3D, species.capitalize(), null, "res://scripts/ai/animal.gd") as CharacterBody3D
	a.set("species", species)
	a.set("max_health", {"deer": 55.0, "wolf": 70.0, "boar": 110.0}[species])
	if species == "boar":
		a.set("damage", 16.0)
	a.collision_layer = LAYER_ENEMY
	a.collision_mask = LAYER_WORLD
	a.floor_snap_length = 0.4
	var col := _node(CollisionShape3D, "CollisionShape3D", a) as CollisionShape3D
	var box := BoxShape3D.new()
	box.size = {"deer": Vector3(0.45, 1.3, 1.4), "wolf": Vector3(0.4, 0.75, 1.1), "boar": Vector3(0.5, 0.8, 1.15)}[species]
	col.shape = box
	col.position.y = box.size.y * 0.5
	var visual := _node(Node3D, "Visual", a)
	var model := (load("res://assets/models/%s/%s.glb" % [species, species]) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	model.name = "Model"
	# cervo, lobo e javali têm anatomia própria em tamanho real (tools/character/*_layout.py)
	model.scale = Vector3.ONE
	visual.add_child(model)
	return a


# ---------------------------------------------------------------- câmera

func _build_camera_rig() -> Node:
	var rig := _node(Node3D, "CameraRig", null, "res://scripts/player/camera_rig.gd")
	var yaw := _node(Node3D, "Yaw", rig)
	var pitch := _node(Node3D, "Pitch", yaw)
	var arm := _node(SpringArm3D, "SpringArm3D", pitch) as SpringArm3D
	arm.collision_mask = LAYER_WORLD
	arm.margin = 0.15
	var probe := SphereShape3D.new()
	probe.radius = 0.2
	arm.shape = probe
	arm.spring_length = 3.6
	var cam := _node(Camera3D, "Camera3D", arm) as Camera3D
	cam.fov = 68.0
	cam.near = 0.05
	cam.far = 700.0
	return rig


# ---------------------------------------------------------------- HUD / controles

func _build_hud() -> Node:
	var hud := _node(CanvasLayer, "HUD", null) as CanvasLayer

	# flash vermelho ao levar dano (atrás dos controles, não bloqueia toques)
	var flash := _node(ColorRect, "DamageFlash", hud, "res://scripts/ui/damage_flash.gd") as ColorRect
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var controls := _node(Control, "MobileControls", hud, "res://scripts/input/mobile_controls.gd") as Control
	controls.set_anchors_preset(Control.PRESET_FULL_RECT)
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var safe := _node(Control, "SafeArea", controls) as Control
	safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.unique_name_in_owner = true

	var joystick := _node(Control, "Joystick", safe, "res://scripts/input/touch_joystick.gd") as Control
	joystick.set_anchors_preset(Control.PRESET_FULL_RECT)
	joystick.unique_name_in_owner = true

	_button(safe, "JumpButton", "jump", "Pular", 48.0, Vector2(-90, -95))
	_button(safe, "CrouchButton", "crouch", "Agachar", 38.0, Vector2(-310, -62))
	_button(safe, "SprintButton", "sprint", "Correr", 38.0, Vector2(-88, -215))
	_button(safe, "InteractButton", "interact", "", 44.0, Vector2(-420, -120))
	_button(safe, "AltInteractButton", "interact_alt", "Guardar", 36.0, Vector2(-420, -238))
	_button(safe, "RodButton", "weapon", "Pescar", 44.0, Vector2(-212, -150))
	# dirigindo (aparecem só na caminhonete)
	_button(safe, "GasButton", "car_gas", "Acelerar", 56.0, Vector2(-110, -120))
	_button(safe, "BrakeButton", "car_brake", "Freio / Ré", 46.0, Vector2(-250, -82))
	_button(safe, "LightsButton", "car_lights", "Faróis", 30.0, Vector2(-80, -262))
	_button(safe, "HornButton", "car_horn", "Buzina", 30.0, Vector2(-180, -262))
	_button(safe, "ViewButton", "camera_view", "Câmera", 30.0, Vector2(-280, -262))
	var stats_hud := _node(Control, "SurvivalHud", safe, "res://scripts/ui/survival_hud.gd") as Control
	stats_hud.anchor_left = 1.0
	stats_hud.anchor_right = 1.0
	stats_hud.offset_left = -140
	stats_hud.offset_right = -18
	stats_hud.offset_top = 16
	stats_hud.offset_bottom = 112

	# condição do cavalo (v0.7): embaixo dos indicadores, só montado ou com o cavalo perto
	var inv_btn := _node(Button, "InventoryButton", safe, "res://scripts/ui/inventory_button.gd") as Button
	inv_btn.unique_name_in_owner = true
	inv_btn.anchor_left = 1.0
	inv_btn.anchor_right = 1.0
	inv_btn.offset_left = -226
	inv_btn.offset_right = -158
	inv_btn.offset_top = 18
	inv_btn.offset_bottom = 86


	var notes := _node(VBoxContainer, "Notifications", hud, "res://scripts/ui/notifications.gd") as VBoxContainer
	notes.anchor_left = 0.5
	notes.anchor_right = 0.5
	notes.offset_left = -260
	notes.offset_right = 260
	notes.offset_top = 70
	notes.offset_bottom = 200

	var overlay := _node(PanelContainer, "PerformanceOverlay", hud, "res://scripts/diagnostics/performance_overlay.gd") as PanelContainer
	# no meio do topo: não cobre mais o minimapa (no celular a área segura empurra o minimapa)
	overlay.set_anchors_preset(Control.PRESET_CENTER_TOP)
	overlay.grow_horizontal = Control.GROW_DIRECTION_BOTH
	overlay.position = Vector2(-170, 8)
	overlay.mouse_filter = Control.MOUSE_FILTER_PASS
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.04, 0.6)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	overlay.add_theme_stylebox_override("panel", style)
	var vbox := _node(VBoxContainer, "VBox", overlay) as VBoxContainer
	var label := _node(Label, "StatsLabel", vbox) as Label
	label.unique_name_in_owner = true
	label.text = "FPS --"
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(0.82, 0.84, 0.76))
	var row := _node(HBoxContainer, "Buttons", vbox)
	for info in [["QualityButton", "Gráfico"], ["FpsButton", "Limite"]]:
		var b := _node(Button, info[0], row) as Button
		b.unique_name_in_owner = true
		b.text = info[1]
		b.custom_minimum_size = Vector2(132, 36)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 13)

	# minimapa (canto superior esquerdo) e mapa inteiro
	var mini := _node(Control, "Minimap", safe, "res://scripts/ui/minimap.gd") as Control
	mini.position = Vector2(16, 14)
	mini.size = Vector2(212, 212)
	var wmap := _node(Control, "WorldMapScreen", hud, "res://scripts/ui/world_map_screen.gd") as Control
	wmap.set_anchors_preset(Control.PRESET_FULL_RECT)
	var inv_screen := _node(Control, "InventoryScreen", hud, "res://scripts/ui/inventory_screen.gd") as Control
	inv_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	inv_screen.unique_name_in_owner = true
	inv_btn.set("inventory_screen_path", NodePath("../../../InventoryScreen"))
	var cont := _node(Control, "ContainerScreen", hud, "res://scripts/ui/container_screen.gd") as Control
	cont.set_anchors_preset(Control.PRESET_FULL_RECT)
	cont.unique_name_in_owner = true
	var shop_ui := _node(Control, "ShopScreen", hud, "res://scripts/ui/shop_screen.gd") as Control
	shop_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	shop_ui.unique_name_in_owner = true
	var note_ui := _node(Control, "NoteScreen", hud, "res://scripts/ui/note_screen.gd") as Control
	note_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	# relógio e clima embaixo do minimapa
	var clock := _node(Label, "Clock", safe, "res://scripts/ui/clock_label.gd") as Label
	clock.position = Vector2(16, 230)
	clock.size = Vector2(212, 24)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	clock.clip_text = true
	clock.add_theme_font_size_override("font_size", 14)
	clock.add_theme_color_override("font_color", Color(0.95, 0.93, 0.86))
	clock.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	clock.add_theme_constant_override("outline_size", 4)
	# menu de pausa: botão ao lado da mochila (salvar, configurações, menu inicial)
	var pause := _node(Control, "PauseMenu", safe, "res://scripts/ui/pause_menu.gd") as Control
	pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var death := _node(Control, "DeathScreen", hud, "res://scripts/ui/death_screen.gd") as Control
	death.set_anchors_preset(Control.PRESET_FULL_RECT)
	return hud


func _button(parent: Node, node_name: String, action: String, text: String, radius: float, center_from_corner: Vector2) -> void:
	var b := _node(Control, node_name, parent, "res://scripts/input/action_button.gd") as Control
	b.unique_name_in_owner = true
	b.set("action", StringName(action))
	b.set("label", text)
	b.set("radius", radius)
	b.anchor_left = 1.0
	b.anchor_top = 1.0
	b.anchor_right = 1.0
	b.anchor_bottom = 1.0
	b.offset_left = center_from_corner.x - radius
	b.offset_right = center_from_corner.x + radius
	b.offset_top = center_from_corner.y - radius
	b.offset_bottom = center_from_corner.y + radius


# ---------------------------------------------------------------- cenário de teste

func _build_sandbox() -> Node:
	var root := _node(Node3D, "TestSandbox", null)

	# Ambiente: céu com nuvens e sol, névoa que azula as montanhas ao longe (perspectiva aérea),
	# curva de cor de cinema (AgX) com um pouco mais de contraste
	wg = WorldGen.new()
	_setup_world_gen()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("cloud_noise", load("res://assets/textures/world/cloud_noise.png"))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.06
	env.fog_enabled = true
	env.fog_light_color = Color(0.66, 0.72, 0.8)
	env.fog_density = 0.0024
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.25
	# brilho leve em volta do que é muito claro (fogo, faróis)
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_hdr_threshold = 1.15
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var world_env := _node(WorldEnvironment, "WorldEnvironment", root, "res://scripts/world/environment_quality.gd") as WorldEnvironment
	world_env.environment = env

	var sun := _node(DirectionalLight3D, "Sun", root, "res://scripts/world/sun_light.gd") as DirectionalLight3D
	sun.rotation_degrees = Vector3(-40, -35, 0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 90.0

	var world := (load(WORLD_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	root.add_child(world)
	# vilas, cidade, ruínas, estradas, baús, acampamentos e cavernas (cenas separadas, binárias)
	var places_root := Node3D.new()
	places_root.name = "Places"
	var caves_root := Node3D.new()
	caves_root.name = "Caves"
	caves_root.set_script(load("res://scripts/world/cave_system.gd"))
	wp = WorldPlaces.new(wg)
	wp.build_all(places_root, caves_root)
	for i in wp.bridges.size():
		var br: Array = wp.bridges[i]
		_build_bridge(places_root, br[0], br[2], br[1], "Bridge%d" % (i + 2))
	# mundo vivo: relógio/clima, bichos, eventos e caravanas, som das regiões, detalhes no chão
	var wt := _node(Node3D, "WorldTime", root, "res://scripts/world/world_time.gd")
	wt.set("start_hour", 9.0)
	_node(Node3D, "Wildlife", root, "res://scripts/world/wildlife.gd")
	_node(Node3D, "FishLife", root, "res://scripts/fishing/fish_life.gd")
	_node(Node3D, "GroundLife", root, "res://scripts/world/ground_life.gd")
	_node(Node3D, "GroundCover", root, "res://scripts/world/ground_cover.gd")
	_node(Node, "Ambience", root, "res://scripts/world/ambience.gd")
	_bake_world_map()
	_bake_world_map(2048, "res://assets/textures/ui/minimap.png", true)
	_save(places_root, PLACES_SCENE)
	_save(caves_root, CAVES_SCENE)
	root.add_child((load(PLACES_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE))
	root.add_child((load(CAVES_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE))
	_build_ground(root)
	_build_house(root, Vector3(0, 0, -14))
	_build_stairs(root, Vector3(12, 0, -4))
	_build_props(root)
	_build_choppable_trees(root)
	# (sem itens soltos no começo: o jogo novo começa no Sítio do Riacho, com a abertura)
	_node(Node3D, "AmbientLife", root, "res://scripts/world/ambient_life.gd")
	var hs = wp.homestead

	# a caminhonete na garagem do rancho e o cooler (com gelo) ao lado da bancada
	var truck := (load(TRUCK_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	truck.name = "Truck"
	root.add_child(truck)
	var gpos: Vector3 = hs.xf * (HomesteadGen.SPOTS["garage"] as Vector3)
	truck.global_transform = Transform3D(hs.xf.basis, Vector3(gpos.x, wg.height(gpos.x, gpos.z) + 0.05, gpos.z))
	var cooler := (load(COOLER_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	cooler.name = "Cooler"
	root.add_child(cooler)
	var cpos: Vector3 = hs.xf * ((HomesteadGen.SPOTS["bench"] as Vector3) + Vector3(-1.2, 0, 1.4))
	cooler.global_transform = Transform3D(hs.xf.basis, Vector3(cpos.x, wg.height(cpos.x, cpos.z) + 0.02, cpos.z))
	cooler.set("ice", 6.0)
	cooler.set("temp", 3.0)
	_place_boats(root)

	var player := (load(PLAYER_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	root.add_child(player)
	player.position = hs.xf * Vector3(1.5, 0.05, 7.5)
	player.rotation.y = hs.xf.basis.get_euler().y
	player.set("camera_rig_path", NodePath("../CameraRig"))
	var rig := (load(CAMERA_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	root.add_child(rig)
	var hud := (load(HUD_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	root.add_child(hud)
	return root



# ---------------------------------------------------------------- caminhonete e cooler

func _build_truck() -> Node:
	var root := _node(RigidBody3D, "Truck", null, "res://scripts/vehicles/truck.gd") as RigidBody3D
	var model := (load("res://assets/models/vehicles/truck.glb") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	model.name = "Model"
	root.add_child(model)
	# colisão: chassi, capô, cabine e as paredes da caçamba (a caçamba é oca)
	var boxes := [
		["Chassis", Vector3(1.86, 0.42, 5.2), Vector3(0, 0.72, 0)],
		["HoodBox", Vector3(1.86, 0.42, 1.6), Vector3(0, 1.08, -1.75)],
		["Cab", Vector3(1.76, 0.62, 1.72), Vector3(0, 1.55, -0.12)],
		["BedL", Vector3(0.1, 0.46, 1.74), Vector3(-0.85, 1.1, 1.65)],
		["BedR", Vector3(0.1, 0.46, 1.74), Vector3(0.85, 1.1, 1.65)],
		["BedF", Vector3(1.6, 0.46, 0.08), Vector3(0, 1.1, 0.8)],
		["Gate", Vector3(1.6, 0.46, 0.08), Vector3(0, 1.1, 2.5)],
	]
	for b in boxes:
		var cs := _node(CollisionShape3D, b[0], root) as CollisionShape3D
		var sh := BoxShape3D.new()
		sh.size = b[1]
		cs.shape = sh
		cs.position = b[2]
	var areas := [["DoorZone", "res://scripts/vehicles/truck_door.gd", Vector3(1.0, 1.8, 1.8), Vector3(-1.35, 0.9, 0.3)],
		["BedZone", "res://scripts/vehicles/truck_bed.gd", Vector3(2.0, 1.8, 1.4), Vector3(0, 0.9, 3.1)],
		["HoodZone", "res://scripts/vehicles/truck_hood.gd", Vector3(1.8, 1.6, 1.0), Vector3(0, 0.9, -3.1)]]
	for a in areas:
		var ar := _node(Area3D, a[0], root, a[1]) as Area3D
		var cs2 := _node(CollisionShape3D, "Shape", ar) as CollisionShape3D
		var sh2 := BoxShape3D.new()
		sh2.size = a[2]
		cs2.shape = sh2
		ar.position = a[3]
	return root


## Barcos amarrados ao lado dos deques e píeres dos lagos e do rio (até 4).
func _place_boats(root: Node) -> void:
	var n := 0
	for sp: Dictionary in wg.spots:
		if n >= 4:
			break
		if String(sp.kind) not in ["deck", "pier"] or String(sp.water) not in ["lake", "lagoon", "river"]:
			continue
		var tgt: Vector3 = sp.target
		var at: Vector3 = sp.at
		var lvl := tgt.y
		var dir := tgt - at
		dir.y = 0.0
		if dir.length() < 0.5:
			continue
		dir = dir.normalized()
		var side := dir.cross(Vector3.UP).normalized()
		# amarrado AO LADO do deque/píer (para descer nas tábuas), onde já tem uns 45 cm de fundo
		var reach := 5.0 if String(sp.kind) == "deck" else 10.0
		var spot := Vector3.INF
		var k := reach
		while k >= 1.0:
			var p := at + dir * k + side * 2.1
			if lvl - wg.height(p.x, p.z) > 0.45:
				spot = p
				break
			k -= 0.5
		if spot == Vector3.INF:
			continue
		var b := (load(BOAT_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
		b.name = "Boat%d" % n
		b.set("start_anchored", true)
		root.add_child(b)
		b.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), Vector3(spot.x, lvl - 0.1, spot.z))   # paralelo ao deque
		print("barco %d em %s (%s)" % [n, String(sp.name), str(spot.round())])
		n += 1


func _build_cooler() -> Node:
	var root := _node(RigidBody3D, "Cooler", null, "res://scripts/fishing/cooler.gd") as RigidBody3D
	var cs := _node(CollisionShape3D, "Shape", root) as CollisionShape3D
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.74, 0.44, 0.44)
	cs.shape = sh
	cs.position.y = 0.22
	return root

func _build_ground(root: Node) -> void:
	# estrada de terra batida (carroças e cavalos), interrompida pela ponte sobre o rio
	var rz: float = wg.river_z(-12.0)
	var gap := 8.0
	for part in [[-88.0, rz - gap], [rz + gap, 88.0]]:
		var road := BoxMesh.new()
		road.size = Vector3(5, 0.03, part[1] - part[0])
		_mesh(root, "Road", road, wg.materials["dirt_road"], Vector3(-12, 0.0, (part[0] + part[1]) * 0.5))
	_build_bridge(root, Vector3(-12.0, 0.0, rz), gap)
	# calçamento de pedra antigo ao lado da estrada (degrau de 15 cm)
	_block(root, "StonePaving", Vector3(1.6, 0.15, 10), Vector3(-8.2, 0.075, -4), wg.materials["rock"])


## Ponte de madeira da estrada sobre o rio: tabuado, vigas, pilares na água e guarda-corpos.
## Tudo junto em 2 malhas (madeira clara/escura) = 2 chamadas de desenho.
func _build_bridge(root: Node, at: Vector3, half: float, yaw := 0.0, node_name := "Bridge") -> void:
	var b := _node(StaticBody3D, node_name, root) as StaticBody3D
	b.position = at
	b.rotation.y = yaw
	b.collision_layer = LAYER_WORLD
	b.collision_mask = 0
	var length := half * 2.0 + 0.6
	var light: Array = []   # [tamanho, posição, giro y (graus)]
	var dark: Array = []
	var n := int(length / 0.31)
	for i in n:
		light.append([Vector3(4.4, 0.06, 0.28), Vector3(0, 0.03 + sin(i * 1.9) * 0.006, -length * 0.5 + 0.16 + i * 0.31),
			sin(i * 2.7) * 0.8])
	for sx in [-1.0, 1.0]:
		dark.append([Vector3(0.22, 0.32, length), Vector3(sx * 1.9, -0.18, 0), 0.0])
		var z := -length * 0.5 + 0.2
		while z <= length * 0.5:
			dark.append([Vector3(0.14, 1.05, 0.14), Vector3(sx * 2.1, 0.5, z), 0.0])
			z += 2.4
		light.append([Vector3(0.1, 0.1, length), Vector3(sx * 2.1, 0.98, 0), 0.0])
		light.append([Vector3(0.06, 0.08, length), Vector3(sx * 2.1, 0.55, 0), 0.0])
		for pz in [-half * 0.45, half * 0.45]:
			dark.append([Vector3(0.3, 2.3, 0.3), Vector3(sx * 1.6, -1.2, pz), 45.0])
	_mesh(b, "Wood", _merged_boxes(light), wg.materials["wood"])
	_mesh(b, "WoodDark", _merged_boxes(dark), wg.materials["wood_dark"])
	for c in [[Vector3(4.4, 0.3, length), Vector3(0, -0.09, 0)], [Vector3(0.14, 1.1, length), Vector3(-2.1, 0.55, 0)],
			[Vector3(0.14, 1.1, length), Vector3(2.1, 0.55, 0)]]:
		var shape := BoxShape3D.new()
		shape.size = c[0]
		var col := _node(CollisionShape3D, "Col", b) as CollisionShape3D
		col.shape = shape
		col.position = c[1]


## Várias caixas numa única malha (menos chamadas de desenho).
func _merged_boxes(boxes: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var src := BoxMesh.new()
	src.size = Vector3.ONE
	var arr := src.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for bx in boxes:
		var size: Vector3 = bx[0]
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(bx[2])), bx[1])
		for k in idx:
			st.set_normal((xf.basis * ns[k]).normalized())
			var v := vs[k] * size
			# UV em metros (a textura não estica nas peças compridas)
			st.set_uv(Vector2(v.x + v.z, v.y) if absf(ns[k].y) < 0.5 else Vector2(v.x, v.z))
			st.add_vertex(xf * v)
	st.generate_tangents()
	return st.commit()


## Mapa do mundo (1024 x 1024 px, 2 m por pixel) desenhado a partir do terreno: relevo sombreado,
## grama, mata, rocha, neve, rio, estradas, pontes, vilas, cidade, ruínas e cavernas.
## Usado no minimapa e no mapa inteiro.
## O minimapa usa uma versão 2048 (≈1 m por pixel) com estradas contornadas: de perto não borra.
func _bake_world_map(n := 1024, path := "res://assets/textures/ui/world_map.png", crisp := false) -> void:
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var half := WorldGen.SIZE * 0.5
	var px := WorldGen.SIZE / n
	var light := Vector3(-0.6, 0.75, -0.4).normalized()
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		for i in n:
			hs[j * n + i] = wg.height(-half + (i + 0.5) * px, -half + (j + 0.5) * px)
	for j in n:
		for i in n:
			var x := -half + (i + 0.5) * px
			var z := -half + (j + 0.5) * px
			var h: float = hs[j * n + i]
			var dx := hs[j * n + mini(i + 1, n - 1)] - hs[j * n + maxi(i - 1, 0)]
			var dz := hs[mini(j + 1, n - 1) * n + i] - hs[maxi(j - 1, 0) * n + i]
			var nrm := Vector3(-dx, 2.0 * px, -dz).normalized()
			var shade := clampf(nrm.dot(light) * 1.1, 0.35, 1.15)
			var f: float = wg.n_forest.get_noise_2d(x, z)
			var col := Color(0.46, 0.55, 0.3).lerp(Color(0.55, 0.58, 0.34), wg.n_hills.get_noise_2d(x * 3.0, z * 3.0) * 0.5 + 0.5)
			var d := maxf(absf(x), absf(z)) - WorldGen.FLAT
			var bu: Vector2 = wg.biome_uv(x, z, h)
			if f > -0.12 + (0.25 if d < 0 else 0.0) and d > -34.0 and nrm.y > 0.8 and h < 112.0 + f * 30.0 \
					and not wg._cleared(x, z, 2.0) and bu.x < 0.2:
				col = Color(0.2, 0.33, 0.17).lerp(Color(0.15, 0.26, 0.14), clampf(f, 0.0, 1.0))
			var slope := 1.0 - nrm.y
			col = col.lerp(Color(0.48, 0.46, 0.42), clampf((slope - 0.3) / 0.18, 0.0, 1.0))
			col = col.lerp(Color(0.92, 0.93, 0.95), clampf((h - 110.0) / 25.0, 0.0, 1.0) * clampf((0.6 - slope) / 0.3, 0.0, 1.0))
			col = col.lerp(Color(0.8, 0.66, 0.46), bu.x)
			# terra da neve: branco (pinheiros aparecem verde-escuro acinzentado)
			var snw: float = wg.snow_w(x, z)
			if snw > 0.0:
				var forest := col.g < 0.36 and col.r < 0.25
				col = col.lerp(Color(0.62, 0.68, 0.66) if forest else Color(0.9, 0.92, 0.95), snw * 0.9)
			col = col.lerp(Color(0.3, 0.34, 0.2), bu.y * 0.6)
			var slv: float = wg.still_water_level(x, z)
			if not is_nan(slv) and h < slv:
				col = Color(0.14, 0.3, 0.42).lerp(Color(0.3, 0.46, 0.5), clampf((h - slv + 3.0) / 3.0, 0.0, 1.0))
				if bu.y > 0.3:
					col = Color(0.22, 0.3, 0.24)
				shade = 1.0
			var sq: Vector4 = wg.stream_query(x, z)
			if sq.x < sq.z + 0.8:
				col = Color(0.2, 0.42, 0.56)
				shade = 1.0
			elif sq.x < sq.z + 2.2:
				col = col.lerp(Color(0.42, 0.38, 0.28), 0.5)
			var rd: float = wg.river_dist(x, z)
			var rw: float = wg.river_half_width(x)
			if rd < rw:
				col = Color(0.18, 0.38, 0.52).lerp(Color(0.3, 0.5, 0.6), rd / rw)
				shade = 1.0
			elif rd < rw + 1.5:
				col = col.lerp(Color(0.42, 0.38, 0.28), 0.6)
			img.set_pixel(i, j, Color(col.r * shade, col.g * shade, col.b * shade))
	var road := Color(0.66, 0.53, 0.35)
	if crisp:
		# contorno escuro primeiro: a estrada se destaca do mato no minimapa
		_map_rect(img, Rect2(-15.3, -88.8, 6.6, 177.6), Color(0.32, 0.25, 0.16))
		for line: PackedVector2Array in wp.map_roads:
			for p in line:
				_map_dot(img, p, 3.2, Color(0.32, 0.25, 0.16))
		road = Color(0.78, 0.66, 0.46)
	_map_rect(img, Rect2(-14.5, -88.0, 5.0, 176.0), road)
	for line: PackedVector2Array in wp.map_roads:
		for p in line:
			_map_dot(img, p, 2.4, road)
	var rz: float = wg.river_z(-12.0)
	_map_rect(img, Rect2(-14.2, rz - 8.3, 4.4, 16.6), Color(0.45, 0.3, 0.16))
	for br: Array in wp.bridges:
		var c: Vector3 = br[0]
		var dir := Vector2(sin(br[1]), cos(br[1]))
		for t in range(-int(br[2]), int(br[2]) + 1):
			_map_dot(img, Vector2(c.x, c.z) + dir * t, 2.2, Color(0.45, 0.3, 0.16))
	for poly_col: Array in wp.map_polys:
		_map_poly(img, poly_col[0], poly_col[1])
	_map_rect(img, Rect2(-4.0, -17.0, 8.0, 6.0), Color(0.72, 0.38, 0.3))     # casa (telhado)
	img.generate_mipmaps()
	img.save_png(path)


func _map_px(p: Vector2, img: Image) -> Vector2:
	var half := WorldGen.SIZE * 0.5
	return (p + Vector2(half, half)) * (img.get_width() / WorldGen.SIZE)


func _map_dot(img: Image, p: Vector2, r_m: float, c: Color) -> void:
	var q := _map_px(p, img)
	var r := r_m * img.get_width() / WorldGen.SIZE
	for j in range(int(q.y - r), int(q.y + r) + 1):
		for i in range(int(q.x - r), int(q.x + r) + 1):
			if i >= 0 and j >= 0 and i < img.get_width() and j < img.get_height() \
					and Vector2(i + 0.5, j + 0.5).distance_to(q) <= r:
				img.set_pixel(i, j, c)


func _map_poly(img: Image, poly: PackedVector2Array, c: Color) -> void:
	var pp := PackedVector2Array()
	var lo := Vector2(INF, INF)
	var hi := -lo
	for p in poly:
		var q := _map_px(p, img)
		pp.append(q)
		lo = lo.min(q)
		hi = hi.max(q)
	for j in range(int(lo.y), int(hi.y) + 1):
		for i in range(int(lo.x), int(hi.x) + 1):
			if i >= 0 and j >= 0 and i < img.get_width() and j < img.get_height() \
					and Geometry2D.is_point_in_polygon(Vector2(i + 0.5, j + 0.5), pp):
				img.set_pixel(i, j, c)


func _map_rect(img: Image, r: Rect2, c: Color) -> void:
	var half := WorldGen.SIZE * 0.5
	var k := img.get_width() / WorldGen.SIZE
	for j in range(int((r.position.y + half) * k), int((r.end.y + half) * k) + 1):
		for i in range(int((r.position.x + half) * k), int((r.end.x + half) * k) + 1):
			if i >= 0 and j >= 0 and i < img.get_width() and j < img.get_height():
				img.set_pixel(i, j, c)


## Áreas onde o gerador não põe árvores, pedras nem grama.
func _setup_world_gen() -> void:
	wg.keep_clear = [
		[-12.0, 0.0, 3.0, 200.0],       # estrada de terra
		[-8.2, -4.0, 1.2, 5.6],         # calçamento de pedra
		[-16.3, 5.0, 2.2, 2.2],         # carroça quebrada
		[0.0, -14.0, 4.6, 3.6],         # casa
		[12.0, -1.6, 2.6, 4.6],         # plataforma e escada
		[16.5, -9.0, 1.3, 1.1], [16.5, 3.0, 1.8, 1.8],   # blocos de escalada
		[-4.0, 2.0, 1.8, 0.5], [5.5, 3.1, 1.3, 0.9], [-6.0, -4.0, 0.8, 0.8], [8.0, -10.0, 0.8, 0.8],
		[-3.0, -22.0, 0.8, 0.8], [7.0, 12.0, 0.3, 5.1],
	]
	wg.make_materials()
	var world := Node3D.new()
	world.name = "WorldTerrain"
	world.add_child(wg.build_terrain())
	world.add_child(wg.build_forest())
	world.add_child(wg.build_grass())
	world.add_child(wg.build_bushes())
	world.add_child(wg.build_river())
	world.add_child(wg.build_shore())
	world.add_child(wg.build_still_water())
	world.add_child(wg.build_biome_props())
	wg.bake_runtime_maps()
	_save(world, WORLD_SCENE)


func _build_house(root: Node, origin: Vector3) -> void:
	var house := _node(Node3D, "House", root) as Node3D
	house.position = origin
	var wall: Material = wg.materials["plaster"]
	var floor_m: Material = wg.materials["wood_dark"]
	var wood: Material = wg.materials["wood"]
	var h := 3.0
	_block(house, "Floor", Vector3(7.8, 0.04, 5.8), Vector3(0, 0.02, 0), floor_m)
	_block(house, "WallBack", Vector3(8, h, 0.2), Vector3(0, h / 2, -3), wall)
	_block(house, "WallLeft", Vector3(0.2, h, 6), Vector3(-4, h / 2, 0), wall)
	_block(house, "WallRight", Vector3(0.2, h, 6), Vector3(4, h / 2, 0), wall)
	_block(house, "WallFrontL", Vector3(3.4, h, 0.2), Vector3(-2.3, h / 2, 3), wall)
	_block(house, "WallFrontR", Vector3(3.4, h, 0.2), Vector3(2.3, h / 2, 3), wall)
	_block(house, "Lintel", Vector3(1.2, 0.8, 0.2), Vector3(0, 2.6, 3), wall)
	_block(house, "Roof", Vector3(8.6, 0.2, 6.6), Vector3(0, h + 0.1, 0), wg.materials["wood_dark"])
	_block(house, "Table", Vector3(1.6, 0.8, 0.9), Vector3(1.8, 0.45, -1.6), wood)
	_block(house, "Shelf", Vector3(0.5, 1.8, 1.8), Vector3(-3.6, 0.95, -1.5), wood)
	# telhado de duas águas (telhas) com as empenas de reboco na frente e atrás
	var rise := 1.6
	var run := 4.3
	var slope := atan2(rise, run)
	var slab_w := sqrt(rise * rise + run * run) + 0.25
	for sx in [-1.0, 1.0]:
		var slab := BoxMesh.new()
		slab.size = Vector3(slab_w, 0.12, 7.0)
		var mi := _mesh(house, "RoofSlope%s" % ("L" if sx < 0 else "R"), slab, wg.materials["roof"],
			Vector3(sx * run * 0.5, h + 0.2 + rise * 0.5 + 0.06, 0))
		mi.rotation.z = -sx * slope
	for sz in [-1.0, 1.0]:
		var gable := PrismMesh.new()
		gable.size = Vector3(8.0, rise, 0.2)
		_mesh(house, "Gable%s" % ("B" if sz < 0 else "F"), gable, wall, Vector3(0, h + 0.2 + rise * 0.5, sz * 3.0))
	var ridge := BoxMesh.new()
	ridge.size = Vector3(0.22, 0.14, 7.1)
	_mesh(house, "Ridge", ridge, wg.materials["roof"], Vector3(0, h + 0.2 + rise + 0.05, 0))
	# janelas (moldura de madeira, vidro escuro, peitoril) e batente da porta
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.09, 0.11, 0.12)
	glass.roughness = 0.08
	glass.metallic = 0.4
	for w in [[Vector3(-4.0, 1.6, -1.2), -90.0], [Vector3(-4.0, 1.6, 1.4), -90.0], [Vector3(4.0, 1.6, 0.0), 90.0],
			[Vector3(-2.0, 1.6, -3.0), 180.0], [Vector3(2.2, 1.6, -3.0), 180.0]]:
		var win := _node(Node3D, "Window%d" % house.get_child_count(), house) as Node3D
		win.position = w[0]
		win.rotation_degrees.y = w[1]
		var pane := BoxMesh.new()
		pane.size = Vector3(1.1, 1.0, 0.03)
		_mesh(win, "Glass", pane, glass, Vector3(0, 0, 0.115))
		for f in [[Vector3(1.24, 0.08, 0.08), Vector3(0, 0.54, 0.13)], [Vector3(1.24, 0.08, 0.08), Vector3(0, -0.54, 0.13)],
				[Vector3(0.08, 1.16, 0.08), Vector3(-0.58, 0, 0.13)], [Vector3(0.08, 1.16, 0.08), Vector3(0.58, 0, 0.13)],
				[Vector3(0.05, 1.0, 0.05), Vector3(0, 0, 0.13)], [Vector3(1.4, 0.06, 0.2), Vector3(0, -0.6, 0.18)]]:
			var fm := BoxMesh.new()
			fm.size = f[0]
			_mesh(win, "Frame%d" % win.get_child_count(), fm, wood, f[1])
	for f in [[Vector3(0.1, 2.2, 0.26), Vector3(-0.62, 1.1, 3.0)], [Vector3(0.1, 2.2, 0.26), Vector3(0.62, 1.1, 3.0)],
			[Vector3(1.34, 0.1, 0.26), Vector3(0, 2.22, 3.0)]]:
		var fm := BoxMesh.new()
		fm.size = f[0]
		_mesh(house, "DoorFrame%d" % house.get_child_count(), fm, wood, f[1])
	# rodapé de concreto em volta da casa
	for b in [[Vector3(8.2, 0.3, 0.26), Vector3(0, 0.15, -3.0)], [Vector3(0.26, 0.3, 6.2), Vector3(-4.0, 0.15, 0)],
			[Vector3(0.26, 0.3, 6.2), Vector3(4.0, 0.15, 0)], [Vector3(3.4, 0.3, 0.26), Vector3(-2.3, 0.15, 3.0)],
			[Vector3(3.4, 0.3, 0.26), Vector3(2.3, 0.15, 3.0)]]:
		var bm := BoxMesh.new()
		bm.size = b[0]
		_mesh(house, "Base%d" % house.get_child_count(), bm, wg.materials["concrete"], b[1])

	# Porta: o próprio corpo fica na dobradiça e gira (a colisão acompanha)
	var door := _node(AnimatableBody3D, "Door", house, "res://scripts/world/door.gd") as AnimatableBody3D
	door.position = Vector3(-0.6, 0.0, 3)
	door.collision_layer = LAYER_WORLD | LAYER_INTERACTABLE
	door.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.16, 2.1, 0.08)
	var door_col := _node(CollisionShape3D, "Collision", door) as CollisionShape3D
	door_col.shape = shape
	door_col.position = Vector3(0.6, 1.07, 0)
	var mesh := BoxMesh.new()
	mesh.size = shape.size
	_mesh(door, "Mesh", mesh, wg.materials["wood_dark"], Vector3(0.6, 1.07, 0))

	_merge_meshes(house, "HouseMesh", [door])
	# Volume interno: a câmera se aproxima quando o jogador entra
	var zone := _node(Area3D, "IndoorZone", house, "res://scripts/world/indoor_zone.gd") as Area3D
	zone.collision_layer = LAYER_TRIGGER
	zone.collision_mask = LAYER_PLAYER
	zone.monitorable = false
	zone.position = Vector3(0, 1.4, 0)
	var zone_shape := BoxShape3D.new()
	zone_shape.size = Vector3(7.6, 2.8, 5.6)
	(_node(CollisionShape3D, "Shape", zone) as CollisionShape3D).shape = zone_shape


func _build_stairs(root: Node, origin: Vector3) -> void:
	var stairs := _node(Node3D, "StairsPlatform", root) as Node3D
	stairs.position = origin
	var concrete: Material = wg.materials["concrete"]
	_block(stairs, "Platform", Vector3(4, 1.5, 4), Vector3(0, 0.75, 0), concrete)
	# Degraus (só visual) + rampa invisível de colisão: subida suave, sem travar
	var steps := 6
	for i in steps:
		var top := 1.5 - (i + 1) * 0.25 + 0.25
		var box := BoxMesh.new()
		box.size = Vector3(2.4, top, 0.4)
		_mesh(stairs, "Step%d" % i, box, concrete, Vector3(0, top / 2, 2.2 + i * 0.4))
	var run := steps * 0.4
	var angle := atan2(1.5, run)
	var ramp := _node(StaticBody3D, "StairsRamp", stairs) as StaticBody3D
	ramp.collision_layer = LAYER_WORLD
	ramp.collision_mask = 0
	ramp.position = Vector3(0, 0.7, 2 + run / 2)
	ramp.rotation.x = angle
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.4, 0.1, sqrt(run * run + 1.5 * 1.5) + 0.1)
	(_node(CollisionShape3D, "Collision", ramp) as CollisionShape3D).shape = shape

	var sz := StairZone.new()
	sz.name = "StairZone"
	sz.rise = 0.25
	sz.run = 0.4
	sz.steps = steps
	sz.width = 2.4
	sz.position = Vector3(0, 0, 2.0 + run)
	sz.rotation.y = PI
	stairs.add_child(sz)
	_merge_meshes(stairs, "StairsMesh")

func _build_props(root: Node) -> void:
	var props := _node(Node3D, "Props", root)
	var crate: Material = wg.materials["wood"]
	var crates := [Vector3(5, 0.5, 3), Vector3(6.1, 0.5, 3.3), Vector3(5.5, 1.5, 3.1),
			Vector3(-6, 0.5, -4), Vector3(8, 0.5, -10), Vector3(-3, 0.5, -22)]
	for i in crates.size():
		_block(props, "Crate%d" % i, Vector3.ONE, crates[i], crate, LAYER_WORLD, Vector3(0, i * 17 % 40, 0))
	_block(props, "LowWall", Vector3(3, 0.6, 0.4), Vector3(-4, 0.3, 2), wg.materials["rock"])
	# área de treino de escalada: bloco baixo (0,8 m) e muro alto (2,2 m)
	_block(props, "LowBlock", Vector3(2.0, 0.8, 1.5), Vector3(16.5, 0.4, -9), wg.materials["rock"])
	_block(props, "ClimbWall", Vector3(3.0, 2.2, 3.0), Vector3(16.5, 1.1, 3), wg.materials["rock"])
	_block(props, "Fence", Vector3(0.15, 1.2, 10), Vector3(7, 0.6, 12), wg.materials["wood_dark"])

	# Carroça quebrada na estrada (no lugar do carro abandonado)
	var cart := _node(Node3D, "BrokenCart", props) as Node3D
	cart.position = Vector3(-16.3, 0, 5.0)
	cart.rotation_degrees.y = 70
	var wood: Material = wg.materials["wood"]
	_block(cart, "Bed", Vector3(1.5, 0.12, 2.6), Vector3(0, 0.62, 0), wood)
	_block(cart, "SideL", Vector3(0.08, 0.45, 2.6), Vector3(-0.71, 0.9, 0), wood)
	_block(cart, "SideR", Vector3(0.08, 0.45, 2.6), Vector3(0.71, 0.82, 0), wood, LAYER_WORLD, Vector3(0, 0, -14))
	_block(cart, "Front", Vector3(1.5, 0.45, 0.08), Vector3(0, 0.9, -1.26), wood)
	_block(cart, "Shaft", Vector3(0.1, 0.1, 2.2), Vector3(-0.4, 0.25, -2.1), wood, LAYER_WORLD, Vector3(-12, 0, 0))
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.48
	wheel.bottom_radius = 0.48
	wheel.height = 0.1
	wheel.radial_segments = 14
	var w1 := _mesh(cart, "Wheel", wheel, wood, Vector3(-0.82, 0.48, 0.3))
	w1.rotation_degrees.z = 90.0
	var w2 := _mesh(cart, "WheelOff", wheel, wood, Vector3(1.3, 0.06, 1.1))  # roda solta caída
	w2.rotation_degrees.x = 4.0


## Pequeno bosque perto do início com árvores que podem ser cortadas com o machado.
func _build_choppable_trees(root: Node) -> void:
	var grove := _node(Node3D, "Grove", root)
	var spots := [Vector3(-17, 0, 10), Vector3(-19.5, 0, 14.5), Vector3(-16, 0, 17.5), Vector3(-21.5, 0, 9),
		Vector3(-22, 0, 18.5), Vector3(-18.5, 0, 21.5)]
	for i in spots.size():
		var t := _node(StaticBody3D, "ChopTree%d" % i, grove, "res://scripts/world/choppable_tree.gd") as StaticBody3D
		t.position = spots[i]
		t.rotation.y = i * 1.3


# ---------------------------------------------------------------- itens

func _item(id: String, display_name: String, desc: String, category: int, weight: float,
		max_stack: int, shape: int, size: Vector3, color: Color, extra := {}) -> ItemData:
	var d := ItemData.new()
	d.id = StringName(id)
	d.display_name = display_name
	d.description = desc
	d.category = category
	d.weight = weight
	d.max_stack = max_stack
	d.world_shape = shape
	d.world_size = size
	d.world_color = color
	for ext in ["svg", "png"]:
		var icon_path := "res://assets/icons/items/%s.%s" % [id, ext]
		if ResourceLoader.exists(icon_path):
			d.icon = load(icon_path)
			break
	var model_id: String = extra.get("model_from", id)
	var model_path := "res://assets/models/weapons/%s.glb" % model_id
	if ResourceLoader.exists(model_path):
		d.model = load(model_path)
	if d.icon == null and extra.has("model_from"):
		d.icon = load("res://assets/icons/items/%s.png" % model_id)
	for key in extra:
		if key != "model_from":
			d.set(key, extra[key])
	if not PRICES.has(id):
		push_error("sem preço: " + id)
	d.price = PRICES.get(id, 1)
	return d


func _gear_item(id: String, display_name: String, desc: String, category: int, weight: float,
		max_stack: int, shape: int, size: Vector3, color: Color, extra := {}) -> ItemData:
	var d := ItemData.new()
	d.id = StringName(id)
	d.display_name = display_name
	d.description = desc
	d.category = category
	d.weight = weight
	d.max_stack = max_stack
	d.world_shape = shape
	d.world_size = size
	d.world_color = color
	for ext in ["svg", "png"]:
		var icon_path := "res://assets/icons/items/%s.%s" % [id, ext]
		if ResourceLoader.exists(icon_path):
			d.icon = load(icon_path)
			break
	for key in extra:
		d.set(key, extra[key])
	return d


## Preços nas lojas (R$). Vender equipamento usado rende 40%.
const PRICES := {
	"can_beans": 18, "cereal_bar": 4, "water_bottle": 3, "soda_can": 6, "bandage": 8, "fish_fillet": 9, "cheese": 22, "meat_pie": 8,
	"stew": 45, "ale": 9, "coffee": 7, "herbal_tea": 6, "bread": 1, "roast_fish": 20, "burnt_meat": 1,
	"backpack": 120, "jacket": 260, "cloak": 60, "vest": 140, "boots": 90, "waders": 390, "hat": 45,
	"axe": 80, "firewood": 2, "coin": 1, "camp_kit": 450, "room_key": 0, "ice_bag": 12, "repellent": 15,
	"wheat": 3, "carrot": 2, "seed_wheat": 1, "seed_carrot": 1, "seed_oats": 2, "egg": 2, "milk": 4, "oats": 4,
}


func _build_items() -> bool:
	var C := ItemData.Category
	var W := ItemData.WorldShape
	var S := ItemData.Slot
	var items: Array[ItemData] = [
		# ---- comida e bebida (de mercearia e boteco)
		_item("can_beans", "Marmita", "Arroz, feijão, ovo e farofa. Almoço de pescador.",
			C.FOOD, 0.6, 3, W.BOX, Vector3(0.18, 0.06, 0.14), Color(0.75, 0.75, 0.72),
			{"use_verb": "Comer", "restore_food": 55.0, "restore_water": 4.0}),
		_item("cereal_bar", "Barra de cereal", "Leve, cabe no bolso do colete.",
			C.FOOD, 0.05, 8, W.BOX, Vector3(0.12, 0.02, 0.04), Color(0.7, 0.55, 0.3),
			{"use_verb": "Comer", "restore_food": 14.0, "restore_stamina": 10.0}),
		_item("water_bottle", "Garrafa de água", "Água gelada (se estiver no cooler).",
			C.DRINK, 0.55, 4, W.CYLINDER, Vector3(0.07, 0.24, 0.07), Color(0.55, 0.75, 0.9),
			{"use_verb": "Beber", "restore_water": 40.0}),
		_item("soda_can", "Refrigerante", "Lata de guaraná. Mata a sede e dá um gás.",
			C.DRINK, 0.36, 6, W.CYLINDER, Vector3(0.066, 0.12, 0.066), Color(0.15, 0.55, 0.2),
			{"use_verb": "Beber", "restore_water": 25.0, "restore_stamina": 15.0}),
		_item("coffee", "Café (garrafa térmica)", "Café passado de manhã cedo. Acorda e firma a mão.",
			C.DRINK, 0.8, 2, W.CYLINDER, Vector3(0.09, 0.28, 0.09), Color(0.6, 0.12, 0.1),
			{"use_verb": "Beber", "restore_water": 15.0, "restore_stamina": 35.0, "buff": "vigor", "buff_time": 600.0}),
		_item("herbal_tea", "Chimarrão", "Cuia e erva-mate: na serra fria, esquenta por dentro.",
			C.DRINK, 0.7, 2, W.CYLINDER, Vector3(0.1, 0.12, 0.1), Color(0.35, 0.5, 0.2),
			{"use_verb": "Tomar", "restore_water": 30.0, "restore_stamina": 20.0, "buff": "aquecido", "buff_time": 900.0}),
		_item("bread", "Pão francês", "Pãozinho da padaria. Também serve de isca (miolo).",
			C.FOOD, 0.05, 10, W.CYLINDER, Vector3(0.12, 0.06, 0.07), Color(0.82, 0.62, 0.32),
			{"use_verb": "Comer", "restore_food": 12.0}),
		_item("cheese", "Queijo minas", "Queijo fresco de fazenda.",
			C.FOOD, 0.5, 2, W.CYLINDER, Vector3(0.14, 0.06, 0.14), Color(0.95, 0.93, 0.82),
			{"use_verb": "Comer", "restore_food": 30.0}),
		_item("meat_pie", "Pastel", "Pastel de feira, de carne. Quentinho.",
			C.FOOD, 0.15, 4, W.BOX, Vector3(0.16, 0.03, 0.1), Color(0.85, 0.65, 0.3),
			{"use_verb": "Comer", "restore_food": 22.0}),
		_item("stew", "Moqueca de peixe", "Peixe, coentro, dendê e leite de coco na panela de barro. Deixa a pessoa forte e satisfeita por horas.",
			C.FOOD, 0.9, 2, W.CYLINDER, Vector3(0.22, 0.09, 0.22), Color(0.85, 0.45, 0.15),
			{"use_verb": "Comer", "restore_food": 80.0, "restore_health": 15.0, "restore_water": 10.0, "buff": "farto", "buff_time": 1500.0}),
		_item("ale", "Cerveja", "Long neck estupidamente gelada.",
			C.DRINK, 0.4, 6, W.CYLINDER, Vector3(0.065, 0.22, 0.065), Color(0.45, 0.28, 0.08),
			{"use_verb": "Beber", "restore_water": 18.0, "restore_stamina": 5.0}),
		_item("roast_fish", "Peixe assado", "Peixe assado na brasa, com sal grosso e limão.",
			C.FOOD, 0.5, 5, W.BOX, Vector3(0.3, 0.06, 0.08), Color(0.6, 0.4, 0.18),
			{"use_verb": "Comer", "restore_food": 40.0, "restore_health": 5.0, "buff": "farto", "buff_time": 600.0}),
		_item("burnt_meat", "Peixe queimado", "Passou do ponto na grelha: preto por fora, seco por dentro.",
			C.FOOD, 0.3, 4, W.BOX, Vector3(0.14, 0.05, 0.08), Color(0.1, 0.07, 0.05),
			{"use_verb": "Comer", "restore_food": 15.0}),
		_item("fish_fillet", "Filé de peixe", "Peixe limpo, pronto para a grelha, a panela ou para cortar isca. Estraga rápido fora do gelo.",
			C.FOOD, 0.3, 10, W.BOX, Vector3(0.2, 0.03, 0.08), Color(0.92, 0.82, 0.78),
			{"use_verb": "Comer cru", "restore_food": 6.0}),
		_item("bandage", "Curativo", "Gaze e esparadrapo para cortes de anzol e de ferrão.",
			C.MEDICAL, 0.05, 6, W.BOX, Vector3(0.1, 0.05, 0.1), Color(0.95, 0.95, 0.95),
			{"use_verb": "Usar", "restore_health": 18.0}),
		_item("repellent", "Repelente", "Contra pernilongo e borrachudo na beira do rio ao entardecer.",
			C.MEDICAL, 0.15, 3, W.CYLINDER, Vector3(0.05, 0.15, 0.05), Color(0.3, 0.6, 0.85),
			{"use_verb": "Passar", "restore_stamina": 5.0, "buff": "repelente", "buff_time": 1800.0}),
		# ---- roupa de pescador
		_item("backpack", "Mochila", "Mochila de lona com bolsos. Leva bem mais coisa.",
			C.BACKPACK, 0.9, 1, W.BAG, Vector3(0.36, 0.48, 0.22), Color(0.3, 0.36, 0.25),
			{"equip_slot": S.BACK, "capacity_bonus": 18.0, "max_durability": 400.0}),
		_item("jacket", "Jaqueta impermeável", "Corta-vento e chuva. Esquenta na serra e no fim de tarde.",
			C.CLOTHING, 0.8, 1, W.BOX, Vector3(0.45, 0.08, 0.35), Color(0.2, 0.32, 0.45),
			{"equip_slot": S.BODY, "capacity_bonus": 2.0, "max_durability": 300.0, "warmth": 0.55}),
		_item("vest", "Colete de pesca", "Colete cheio de bolsos para anzol, alicate e iscas: carrega mais equipamento.",
			C.CLOTHING, 0.5, 1, W.BOX, Vector3(0.45, 0.06, 0.35), Color(0.55, 0.5, 0.32),
			{"equip_slot": S.BODY, "capacity_bonus": 7.0, "max_durability": 300.0, "warmth": 0.15}),
		_item("cloak", "Capa de chuva", "Capa plástica por cima da roupa: a chuva não molha.",
			C.CLOTHING, 0.4, 1, W.BOX, Vector3(0.45, 0.05, 0.35), Color(0.9, 0.75, 0.15),
			{"equip_slot": S.CLOAK, "max_durability": 200.0, "warmth": 0.25}),
		_item("hat", "Chapéu de pescador", "Aba larga contra o sol do meio-dia: cansa menos no calor.",
			C.CLOTHING, 0.15, 1, W.BOX, Vector3(0.32, 0.1, 0.32), Color(0.7, 0.62, 0.42),
			{"equip_slot": S.HEAD, "max_durability": 400.0}),
		_item("boots", "Botas de borracha", "Entra no raso (até a canela) sem molhar o pé.",
			C.CLOTHING, 1.4, 1, W.BOX, Vector3(0.3, 0.35, 0.12), Color(0.12, 0.25, 0.15),
			{"equip_slot": S.FEET, "max_durability": 500.0, "warmth": 0.1}),
		_item("waders", "Macacão impermeável (wader)", "Macacão de borracha até o peito: dá para entrar no rio até a cintura e pescar de dentro da água.",
			C.CLOTHING, 2.2, 1, W.BOX, Vector3(0.45, 0.1, 0.4), Color(0.22, 0.24, 0.2),
			{"equip_slot": S.FEET, "max_durability": 450.0, "warmth": 0.35}),
		# ---- camping, gelo e diversos
		_item("ice_bag", "Saco de gelo (5 kg)", "Gelo em cubos. Coloque no cooler para conservar os peixes (derrete com o calor).",
			C.MISC, 5.0, 4, W.BAG, Vector3(0.3, 0.12, 0.22), Color(0.85, 0.92, 0.98)),
		_item("axe", "Machadinha", "Para rachar lenha no acampamento.",
			C.TOOL, 1.0, 1, W.BOX, Vector3(0.12, 0.05, 0.45), Color(0.45, 0.45, 0.47),
			{"max_durability": 500.0, "chop_power": 1.0}),
		_item("firewood", "Lenha", "Uns pedaços de madeira seca. Três fazem uma fogueira.",
			C.MISC, 1.2, 6, W.BOX, Vector3(0.45, 0.1, 0.1), Color(0.45, 0.3, 0.18)),
		_item("camp_kit", "Kit de camping", "Barraca, colchonete, fogareiro, grelha e panela. Acampe na beira do rio e pesque de madrugada.",
			C.TOOL, 4.5, 1, W.BAG, Vector3(0.5, 0.3, 0.3), Color(0.25, 0.45, 0.3),
			{"use_verb": "Montar acampamento"}),
		_item("room_key", "Chave do quarto", "Chave do quarto da pousada.",
			C.MISC, 0.05, 1, W.BOX, Vector3(0.06, 0.01, 0.02), Color(0.75, 0.6, 0.25)),
		_item("coin", "Dinheiro (R$)", "Reais na carteira.",
			C.MISC, 0.0, 999999, W.BOX, Vector3(0.1, 0.01, 0.06), Color(0.4, 0.6, 0.35)),
		# ---- sítio (terrenos e horta)
		_item("wheat", "Trigo", "Um feixe de trigo colhido.",
			C.MISC, 0.4, 20, W.BOX, Vector3(0.1, 0.4, 0.1), Color(0.85, 0.72, 0.35)),
		_item("carrot", "Cenoura", "Cenoura da horta.",
			C.FOOD, 0.1, 20, W.BOX, Vector3(0.04, 0.04, 0.16), Color(0.95, 0.5, 0.1),
			{"use_verb": "Comer", "restore_food": 6.0, "restore_water": 3.0}),
		_item("oats", "Aveia", "Saco de aveia.",
			C.MISC, 0.5, 10, W.BAG, Vector3(0.15, 0.2, 0.1), Color(0.8, 0.72, 0.5)),
		_item("seed_wheat", "Sementes de trigo", "Para plantar nos canteiros do sítio.",
			C.MISC, 0.02, 50, W.BAG, Vector3(0.08, 0.1, 0.06), Color(0.8, 0.7, 0.4)),
		_item("seed_carrot", "Sementes de cenoura", "Para plantar nos canteiros do sítio.",
			C.MISC, 0.02, 50, W.BAG, Vector3(0.08, 0.1, 0.06), Color(0.9, 0.55, 0.2)),
		_item("seed_oats", "Sementes de aveia", "Para plantar nos canteiros do sítio.",
			C.MISC, 0.02, 50, W.BAG, Vector3(0.08, 0.1, 0.06), Color(0.85, 0.8, 0.55)),
		_item("egg", "Ovo", "Ovo caipira.", C.FOOD, 0.06, 12, W.BOX, Vector3(0.05, 0.06, 0.05), Color(0.9, 0.82, 0.65),
			{"use_verb": "Comer", "restore_food": 5.0}),
		_item("milk", "Leite", "Leite fresco.", C.DRINK, 1.0, 4, W.CYLINDER, Vector3(0.1, 0.25, 0.1), Color(0.97, 0.97, 0.95),
			{"use_verb": "Beber", "restore_water": 20.0, "restore_food": 10.0}),
	]
	# ---- equipamento de pesca (dados em scripts/fishing/fishing_gear.gd)
	for gid in FishingGear.GEAR:
		var g: Dictionary = FishingGear.GEAR[gid]
		var kind: String = g.kind
		var cat: int = {"rod": C.WEAPON, "reel": C.WEAPON, "line": C.WEAPON, "hook": C.WEAPON, "leader": C.WEAPON,
			"float": C.WEAPON, "sinker": C.WEAPON, "bait": C.AMMO, "lure": C.AMMO, "acc": C.TOOL}.get(kind, C.MISC)
		var stack := int(g.get("stack", 40 if kind == "bait" else 1))
		var col: Color = g.get("color", Color(0.4, 0.42, 0.45))
		var size := Vector3(0.12, 0.06, 0.12)
		var shape := W.BOX
		var extra := {"gear": gid}
		if kind == "rod":
			size = Vector3(0.03, 0.03, minf(float(g.len), 1.6))
			extra["equip_slot"] = S.RANGED
			extra["max_durability"] = 600.0
			extra["world_rotation"] = Vector3(90, 0, 0)
		elif kind == "reel":
			shape = W.CYLINDER
			size = Vector3(0.09, 0.07, 0.09)
		elif kind == "acc" and gid == &"net":
			size = Vector3(0.45, 0.05, 1.1)
		elif kind == "acc" and gid == &"tackle_box":
			size = Vector3(0.36, 0.16, 0.2)
			extra["capacity_bonus"] = 6.0
			col = Color(0.15, 0.4, 0.25)
		var d := _gear_item(String(gid), String(g.name), String(g.desc), cat, float(g.weight), stack, shape, size, col, extra)
		d.price = int(g.price)
		items.append(d)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data/items"))
	var catalog := ItemCatalog.new()
	for d in items:
		var path := "res://data/items/%s.tres" % d.id
		if ResourceSaver.save(d, path) != OK:
			push_error("Falha ao salvar " + path)
			return false
		catalog.items.append(load(path))
	return ResourceSaver.save(catalog, CATALOG_PATH) == OK


func _build_pickup() -> Node:
	return _node(RigidBody3D, "ItemPickup", null, "res://scripts/world/item_pickup.gd")


func _pickup(parent: Node, id: String, pos: Vector3, qty := 1) -> void:
	var p := (load(PICKUP_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	p.name = "%s_%d" % [id, parent.get_child_count()]
	parent.add_child(p)
	p.position = pos + Vector3.UP * 0.06  # nasce um pouco acima e assenta com a física
	p.set("item_id", StringName(id))
	p.set("quantity", qty)

