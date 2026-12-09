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
const WorldGen := preload("res://tools/world_gen.gd")
const WorldPlaces := preload("res://tools/world_places.gd")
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
	ok = _save(_build_bandit(), BANDIT_SCENE) and ok
	ok = _save(_build_villager(), VILLAGER_SCENE) and ok
	ok = _save(_build_animal("deer"), "res://scenes/characters/deer.tscn") and ok
	ok = _save(_build_animal("boar"), "res://scenes/characters/boar.tscn") and ok
	ok = _save(_build_animal("wolf"), "res://scenes/characters/wolf.tscn") and ok
	ok = _save(_build_wagon(), "res://scenes/world/wagon.tscn") and ok
	ok = _save(_build_horse(), HORSE_SCENE) and ok
	ok = _save(_build_dragon(), DRAGON_SCENE) and ok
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
	_node(Node, "Combat", player, "res://scripts/combat/melee_combat.gd")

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

## Bandido: o mesmo esqueleto e animações do jogador (modelo próprio: gibão vermelho, capuz).
func _build_bandit() -> Node:
	var z := _node(CharacterBody3D, "Bandit", null, "res://scripts/ai/bandit.gd") as CharacterBody3D
	z.collision_layer = LAYER_ENEMY
	z.collision_mask = LAYER_WORLD | LAYER_PLAYER | LAYER_ENEMY | 32
	z.floor_snap_length = 0.3
	z.floor_max_angle = deg_to_rad(46.0)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	var col := _node(CollisionShape3D, "CollisionShape3D", z) as CollisionShape3D
	col.shape = capsule
	col.position.y = 0.9
	var visual := _node(Node3D, "Visual", z, "res://scripts/player/survivor_animator.gd")
	var model := (load(BANDIT_MODEL) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	model.name = "Model"
	model.rotation_degrees.y = 180.0
	visual.add_child(model)
	return z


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


## Carroça coberta de caravana puxada por cavalo (o cavalo é só o modelo animado), com a loja
## do mercador ambulante. Olha para +Z (o Caravan gira).
func _build_wagon() -> Node:
	var w := _node(Node3D, "Wagon", null)
	var horse := (load(HORSE_MODEL_PATH) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	horse.name = "Horse"
	horse.position = Vector3(0, 0, 3.2)
	horse.rotation.y = PI   # o modelo do cavalo olha para -Z; a carroça anda para +Z
	w.add_child(horse)
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = load("res://assets/textures/world/wood_albedo.png")
	wood.uv1_triplanar = true
	wood.uv1_scale = Vector3.ONE * 0.8
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.86, 0.8, 0.66)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.roughness = 0.95
	var body := MeshInstance3D.new()
	body.name = "Body"
	var bm := BoxMesh.new()
	bm.size = Vector3(1.6, 0.6, 3.0)
	bm.material = wood
	body.mesh = bm
	body.position = Vector3(0, 1.0, -0.5)
	w.add_child(body)
	var cover := MeshInstance3D.new()
	cover.name = "Cover"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.85
	cm.bottom_radius = 0.85
	cm.height = 2.8
	cm.radial_segments = 14
	cm.material = cloth
	cover.mesh = cm
	cover.rotation_degrees.x = 90.0
	cover.position = Vector3(0, 1.35, -0.5)
	w.add_child(cover)
	for k in 4:
		var wh := MeshInstance3D.new()
		wh.name = "Wheel%d" % k
		var wm := CylinderMesh.new()
		wm.top_radius = 0.45
		wm.bottom_radius = 0.45
		wm.height = 0.1
		wm.radial_segments = 12
		wm.material = wood
		wh.mesh = wm
		wh.rotation_degrees.z = 90.0
		wh.position = Vector3(0.85 if k % 2 == 0 else -0.85, 0.45, 0.4 if k < 2 else -1.4)
		w.add_child(wh)
	var shaft := MeshInstance3D.new()
	shaft.name = "Shaft"
	var sm := BoxMesh.new()
	sm.size = Vector3(0.1, 0.1, 2.2)
	sm.material = wood
	shaft.mesh = sm
	shaft.position = Vector3(0, 0.9, 1.9)
	w.add_child(shaft)
	var shop := _node(StaticBody3D, "Shop", w, "res://scripts/world/shop.gd") as StaticBody3D
	shop.set("kind", "general")
	shop.set("town", "caravana")
	shop.position = Vector3(0, 1.0, -0.5)
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.7, 1.8, 3.0)
	(_node(CollisionShape3D, "Shape", shop) as CollisionShape3D).shape = bs
	return w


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


## Cavalo: colisão (pés + tronco), modelo num pivô que acompanha a rampa e inclina nas curvas,
## área "Montar" do lado esquerdo.
func _build_horse() -> Node:
	var h := _node(CharacterBody3D, "Horse", null, "res://scripts/mounts/horse.gd") as CharacterBody3D
	h.collision_layer = 32
	h.collision_mask = LAYER_WORLD | LAYER_ENEMY | 32
	var foot := SphereShape3D.new()
	foot.radius = 0.4
	var fcol := _node(CollisionShape3D, "FootShape", h) as CollisionShape3D
	fcol.shape = foot
	fcol.position = Vector3(0, 0.4, 0)
	var body := CapsuleShape3D.new()
	body.radius = 0.42
	body.height = 2.3
	var bcol := _node(CollisionShape3D, "BodyShape", h) as CollisionShape3D
	bcol.shape = body
	bcol.position = Vector3(0, 1.35, -0.05)
	bcol.rotation_degrees.x = 90.0
	var pivot := _node(Node3D, "Pivot", h) as Node3D
	pivot.position = Vector3(0, 1.35, 0)
	var model := (load("res://assets/models/horse/horse.glb") as PackedScene).instantiate(
		PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	model.name = "Model"
	pivot.add_child(model)
	model.position = Vector3(0, -1.35, 0)
	var mount := _node(Area3D, "MountArea", h, "res://scripts/mounts/horse_mount.gd") as Area3D
	mount.position = Vector3(-0.8, 1.0, -0.3)
	var sphere := SphereShape3D.new()
	sphere.radius = 0.9
	(_node(CollisionShape3D, "Shape", mount) as CollisionShape3D).shape = sphere
	return h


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
	_button(safe, "AttackButton", "attack", "Atacar", 54.0, Vector2(-212, -140))
	_button(safe, "CrouchButton", "crouch", "Agachar", 38.0, Vector2(-310, -62))
	_button(safe, "SprintButton", "sprint", "Correr", 38.0, Vector2(-88, -215))
	_button(safe, "ReloadButton", "reload", "Recarregar", 34.0, Vector2(-196, -262))
	_button(safe, "InteractButton", "interact", "", 44.0, Vector2(-420, -120))
	_button(safe, "AltInteractButton", "interact_alt", "Guardar", 36.0, Vector2(-420, -238))
	_button(safe, "AimButton", "aim", "Mirar", 36.0, Vector2(-318, -182))
	# combate: Defender (segurar) ao lado de Atacar, Esquivar acima, Travar alvo
	_button(safe, "BlockButton", "block", "Defender", 44.0, Vector2(-322, -166))
	_button(safe, "DodgeButton", "dodge", "Esquivar", 40.0, Vector2(-200, -270))
	_button(safe, "LockButton", "lock_on", "Travar", 30.0, Vector2(-306, -292))
	_button(safe, "CallHorseButton", "call_horse", "Cavalo", 30.0, Vector2(-70, -322))
	_button(safe, "DragonFlapButton", "dragon_flap", "Voar", 58.0, Vector2(-100, -110))
	_button(safe, "DragonLandButton", "dragon_land", "Pousar", 42.0, Vector2(-240, -78))
	_button(safe, "DragonRoarButton", "dragon_roar", "Rugir", 36.0, Vector2(-150, -262))
	# barra de armas: centro, embaixo
	var bar := _node(HBoxContainer, "WeaponHotbar", safe, "res://scripts/ui/weapon_hotbar.gd") as HBoxContainer
	bar.unique_name_in_owner = true
	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = -170
	bar.offset_right = 170
	bar.offset_top = -92
	bar.offset_bottom = -12

	# Indicadores de sobrevivência (canto superior direito)
	var stats_hud := _node(Control, "SurvivalHud", safe, "res://scripts/ui/survival_hud.gd") as Control
	stats_hud.anchor_left = 1.0
	stats_hud.anchor_right = 1.0
	stats_hud.offset_left = -140
	stats_hud.offset_right = -18
	stats_hud.offset_top = 16
	stats_hud.offset_bottom = 112

	# condição do cavalo (v0.7): embaixo dos indicadores, só montado ou com o cavalo perto
	var hs := _node(Control, "HorseStatus", safe, "res://scripts/ui/horse_status.gd") as Control
	hs.anchor_left = 1.0
	hs.anchor_right = 1.0
	hs.offset_left = -220
	hs.offset_right = -18
	hs.offset_top = 118
	hs.offset_bottom = 178

	var inv_btn := _node(Button, "InventoryButton", safe, "res://scripts/ui/inventory_button.gd") as Button
	inv_btn.unique_name_in_owner = true
	inv_btn.anchor_left = 1.0
	inv_btn.anchor_right = 1.0
	inv_btn.offset_left = -226
	inv_btn.offset_right = -158
	inv_btn.offset_top = 18
	inv_btn.offset_bottom = 86

	_node(Control, "WeaponHud", hud, "res://scripts/ui/weapon_hud.gd")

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
	for i in wp.camp_spots.size():
		_build_camp(places_root, wp.camp_spots[i], "BanditCamp%d" % (i + 2))
	for cb: Array in wp.camp_bosses:
		var bc := _build_camp(cb[0], cb[1], "VarnCamp")
		bc.set("boss_health", 420.0)
		bc.set("boss_scale", 1.22)
		bc.set("boss_name", "Varn, o Carrasco")
		bc.set("skill", 0.8)
	for i in wp.bridges.size():
		var br: Array = wp.bridges[i]
		_build_bridge(places_root, br[0], br[2], br[1], "Bridge%d" % (i + 2))
	# mundo vivo: relógio/clima, bichos, eventos e caravanas, som das regiões, detalhes no chão
	var wt := _node(Node3D, "WorldTime", root, "res://scripts/world/world_time.gd")
	wt.set("start_hour", 9.0)
	_node(Node3D, "Wildlife", root, "res://scripts/world/wildlife.gd")
	_node(Node3D, "GroundLife", root, "res://scripts/world/ground_life.gd")
	_node(Node3D, "GroundCover", root, "res://scripts/world/ground_cover.gd")
	_node(Node, "Ambience", root, "res://scripts/world/ambience.gd")
	var director := _node(Node3D, "EventDirector", root, "res://scripts/world/event_director.gd")
	wp.build_routes()
	for k in wp.routes.size():
		var r: Array = wp.routes[k]
		var cv := _node(Node3D, "Caravan%d" % k, director, "res://scripts/world/caravan.gd")
		cv.set("route", r[1])
		cv.set("route_name", r[0])
		cv.set("start_at", [0.15, 0.55, 0.35, 0.8][k % 4])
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
	_build_targets(root)
	_build_camp(root, CAMP_SPOT, "BanditCamp")
	_node(Node3D, "AmbientLife", root, "res://scripts/world/ambient_life.gd")
	for i in HORSES.size():
		var hc: Array = HORSES[i]
		var horse := (load(HORSE_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
		horse.name = "Horse%d" % i
		root.add_child(horse)
		horse.position = hc[0]
		horse.rotation_degrees.y = hc[1]
		horse.set("coat_tint", hc[2])
		horse.set("horse_name", hc[3])
	# o dragão: selvagem, dormindo no ninho do planalto ao norte (bem longe do começo)
	var dragon := (load(DRAGON_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	root.add_child(dragon)
	dragon.position = wp.lair_pos if wp.lair_pos != Vector3.INF else DRAGON_SPOT
	dragon.rotation_degrees.y = 25.0
	# história: a égua da família na cocheira de Tomé, Tomé, e a trilha dos Corvos
	var hs = wp.homestead
	var mare := (load(HORSE_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	mare.name = "Estrela"
	root.add_child(mare)
	mare.transform = hs.stall_xf
	mare.position.y += 0.05
	mare.set("coat_tint", Color(1.0, 0.84, 0.72))
	mare.set("horse_name", "Estrela")
	mare.set("owned", true)
	mare.set("star", true)
	mare.set("tethered", true)
	var tome := _node(StaticBody3D, "Tome", root, "res://scripts/story/tome_npc.gd") as Node3D
	tome.transform = hs.tome_xf
	for i in wg.places.size():
		if wg.places[i][0] == "Acampamento do Corvo":
			var mk := _node(Node3D, "CrowCampMarker", root, "res://scripts/story/story_marker.gd") as Node3D
			mk.position = Vector3(wg.places[i][2], wg.place_h[i], wg.places[i][3])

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
	_map_rect(img, Rect2(CAMP_SPOT.x - 5.0, CAMP_SPOT.z - 4.5, 10.0, 9.0), Color(0.55, 0.47, 0.36))
	for sp: Vector3 in wp.camp_spots:
		_map_rect(img, Rect2(sp.x - 5.0, sp.z - 4.5, 10.0, 9.0), Color(0.55, 0.47, 0.36))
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
		[CAMP_SPOT.x, CAMP_SPOT.z, 6.5, 6.5],   # acampamento dos bandidos
		[0.0, -14.0, 4.6, 3.6],         # casa
		[12.0, -1.6, 2.6, 4.6],         # plataforma e escada
		[16.5, -9.0, 1.3, 1.1], [16.5, 3.0, 1.8, 1.8],   # blocos de escalada
		[-4.0, 2.0, 1.8, 0.5], [5.5, 3.1, 1.3, 0.9], [-6.0, -4.0, 0.8, 0.8], [8.0, -10.0, 0.8, 0.8],
		[-3.0, -22.0, 0.8, 0.8], [7.0, 12.0, 0.3, 5.1],
	]
	# clareira de cada terreno de caça (mirante, saleiro, cocho: tools/world_places.gd)
	for z in HuntingGrounds.ZONES:
		wg.keep_clear.append([z.at.x, z.at.z, 22.0, 26.0])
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


## Preços nas lojas (moedas). Vender rende 40%.
const PRICES := {
	"can_beans": 3, "cereal_bar": 5, "water_bottle": 6, "soda_can": 2, "bandage": 6, "cheese": 4, "meat_pie": 9,
	"backpack": 30, "jacket": 25, "leather_armor": 65, "chainmail": 150,
	"sword": 40, "steel_sword": 115, "shield": 35, "iron_shield": 95, "bow": 45, "war_bow": 125, "arrow": 1,
	"axe": 30, "firewood": 1, "coin": 1,
	"mead": 5, "stew": 7, "venison": 6, "deer_hide": 16, "wolf_pelt": 26, "lore_note": 0,
	"bread": 2, "wheat": 3, "stolen_goods": 0, "ale": 3, "room_key": 0, "cloak": 45,
	# caça
	"boar_meat": 5, "boar_hide": 18, "bones": 2, "antlers": 22, "tusks": 20, "fangs": 12, "leather": 22, "herbs": 2,
	"white_stag_pelt": 650, "iron_tusk": 520, "elder_pelt": 600,
	# pesca e mapa de caça
	"fishing_rod": 35, "bait": 1, "trout": 8, "salmon": 22, "carp": 9, "perch": 5, "pike": 18, "seabass": 14,
	"mackerel": 7, "king_catfish": 480, "roast_fish": 9, "hunting_map": 10,
	"fur_cloak": 85, "stag_mantle": 420, "elder_cloak": 440, "jacket_fur": 75, "leather_armor_plus": 125,
	"iron_tusk_shield": 380, "horn_bow": 155, "arrow_broad": 2, "arrow_bodkin": 3, "snare": 12, "camp_kit": 15, "father_bow": 60, "father_letter": 1,
	"carrot": 2, "oats": 4, "horse_brush": 8, "saddle_leather": 45, "saddle_travel": 60, "blanket_red": 12,
	"blanket_blue": 12, "blanket_green": 12, "barding_leather": 70, "barding_iron": 160,
	"seed_wheat": 1, "seed_carrot": 1, "seed_oats": 2, "egg": 2, "milk": 4,
	"roast_venison": 10, "roast_boar": 12, "burnt_meat": 1, "hunter_stew": 14, "herbal_tea": 6,
	# ruínas
	"old_key": 0, "relic_crown": 0, "relic_seal": 500, "relic_tablet": 350, "relic_idol": 420, "ancient_blade": 260,
	"ancient_mail": 340, "aurenos_bow": 300, "old_book": 0, "lockpick": 4,
}


func _build_items() -> bool:
	var C := ItemData.Category
	var W := ItemData.WorldShape
	var items: Array[ItemData] = [
		# os nomes internos (ids) continuam os mesmos; o conteúdo agora é medieval
		_item("can_beans", "Pão", "Pão de centeio, um pouco duro. Sustenta bem.",
			C.FOOD, 0.45, 4, W.CYLINDER, Vector3(0.16, 0.08, 0.16), Color(0.66, 0.46, 0.25),
			{"use_verb": "Comer", "restore_food": 35.0, "restore_water": 2.0}),
		_item("cereal_bar", "Carne seca", "Tira de carne salgada e seca ao sol. Leve e dura semanas.",
			C.FOOD, 0.1, 6, W.BOX, Vector3(0.14, 0.02, 0.05), Color(0.38, 0.16, 0.1),
			{"use_verb": "Comer", "restore_food": 18.0}),
		_item("water_bottle", "Odre de água", "Bolsa de couro com água fresca do riacho.",
			C.DRINK, 0.6, 3, W.BAG, Vector3(0.14, 0.24, 0.1), Color(0.4, 0.27, 0.15),
			{"use_verb": "Beber", "restore_water": 40.0}),
		_item("soda_can", "Maçã", "Maçã vermelha e suculenta. Mata a sede e dá um pouco de energia.",
			C.FOOD, 0.2, 6, W.CYLINDER, Vector3(0.08, 0.08, 0.08), Color(0.62, 0.12, 0.08),
			{"use_verb": "Comer", "restore_water": 18.0, "restore_food": 8.0, "restore_stamina": 20.0}),
		_item("bandage", "Atadura de linho", "Faixa de linho limpa para estancar ferimentos.",
			C.MEDICAL, 0.05, 6, W.BOX, Vector3(0.1, 0.05, 0.1), Color(0.82, 0.78, 0.68),
			{"use_verb": "Usar", "restore_health": 15.0}),
		_item("backpack", "Bolsa de viagem", "Bolsa de couro com alças. Aumenta muito o que você consegue carregar.",
			C.BACKPACK, 1.2, 1, W.BAG, Vector3(0.36, 0.46, 0.2), Color(0.33, 0.22, 0.13),
			{"equip_slot": ItemData.Slot.BACK, "capacity_bonus": 16.0, "max_durability": 100.0}),
		_item("cheese", "Queijo", "Roda pequena de queijo curado. Mata a fome e dura muito.",
			C.FOOD, 0.3, 4, W.CYLINDER, Vector3(0.14, 0.06, 0.14), Color(0.92, 0.78, 0.36),
			{"use_verb": "Comer", "restore_food": 26.0, "restore_stamina": 10.0}),
		_item("meat_pie", "Torta de carne", "Torta de massa grossa recheada de carne e cebola. Refeição de verdade.",
			C.FOOD, 0.5, 3, W.CYLINDER, Vector3(0.2, 0.06, 0.2), Color(0.7, 0.45, 0.2),
			{"use_verb": "Comer", "restore_food": 55.0, "restore_health": 8.0}),
		_item("mead", "Hidromel", "Vinho de mel da taverna. Esquenta o corpo e devolve o fôlego.",
			C.FOOD, 0.6, 3, W.CYLINDER, Vector3(0.09, 0.22, 0.09), Color(0.75, 0.55, 0.2),
			{"use_verb": "Beber", "restore_water": 30.0, "restore_stamina": 35.0}),
		_item("stew", "Ensopado", "Tigela de ensopado quente de carne e raízes. A melhor refeição da estrada.",
			C.FOOD, 0.6, 3, W.CYLINDER, Vector3(0.18, 0.08, 0.18), Color(0.55, 0.3, 0.15),
			{"use_verb": "Comer", "restore_food": 60.0, "restore_health": 12.0}),
		_item("venison", "Carne de caça", "Carne de cervo. Enche a barriga; vende bem nas vilas.",
			C.FOOD, 0.8, 5, W.BOX, Vector3(0.2, 0.08, 0.14), Color(0.55, 0.18, 0.15),
			{"use_verb": "Comer", "restore_food": 32.0}),
		_item("deer_hide", "Pele de cervo", "Couro cru de cervo. O alfaiate paga bem.",
			C.MISC, 1.5, 5, W.BOX, Vector3(0.4, 0.04, 0.3), Color(0.55, 0.38, 0.22)),
		_item("wolf_pelt", "Pele de lobo", "Pelagem grossa de lobo. Troféu de caçador; vale bom dinheiro.",
			C.MISC, 1.8, 5, W.BOX, Vector3(0.45, 0.05, 0.3), Color(0.45, 0.44, 0.42)),
		_item("bread", "Pão", "Pão redondo da padaria, ainda morno. Barato e enche bem.",
			C.FOOD, 0.3, 6, W.CYLINDER, Vector3(0.18, 0.08, 0.18), Color(0.78, 0.55, 0.28),
			{"use_verb": "Comer", "restore_food": 22.0, "restore_stamina": 6.0}),
		_item("wheat", "Feixe de trigo", "Trigo colhido e amarrado. Para o contrato da colheita.",
			C.MISC, 0.6, 10, W.CYLINDER, Vector3(0.12, 0.5, 0.12), Color(0.85, 0.7, 0.32)),
		_item("stolen_goods", "Fardo de tecidos", "Fardo de tecidos roubado da feira. Devolva no quadro de avisos.",
			C.MISC, 2.0, 1, W.BOX, Vector3(0.5, 0.3, 0.35), Color(0.55, 0.3, 0.45)),
		_item("coin", "Moedas", "Moedas de prata de Valdoria. Compram comida, roupas e armas nas vilas.",
			C.MISC, 0.0, 9999, W.CYLINDER, Vector3(0.1, 0.035, 0.1), Color(0.86, 0.7, 0.3)),
		_item("leather_armor", "Armadura de couro", "Couro fervido e rebitado sobre o gibão. Segura um quarto do dano.",
			C.CLOTHING, 4.0, 1, W.BOX, Vector3(0.45, 0.12, 0.35), Color(0.45, 0.28, 0.16),
			{"equip_slot": ItemData.Slot.BODY, "armor": 0.25, "capacity_bonus": 1.0, "warmth": 0.3}),
		_item("chainmail", "Cota de malha", "Milhares de anéis de ferro. Pesada, mas segura quase metade do dano.",
			C.CLOTHING, 9.0, 1, W.BOX, Vector3(0.45, 0.12, 0.35), Color(0.62, 0.64, 0.66),
			{"equip_slot": ItemData.Slot.BODY, "armor": 0.42, "warmth": 0.12}),
		_item("steel_sword", "Espada de aço", "Aço temperado de Valdoria: mais dano e não perde o fio tão fácil.",
			C.WEAPON, 1.5, 1, W.BOX, Vector3(0.08, 0.06, 1.0), Color(0.75, 0.77, 0.8),
			{"equip_slot": ItemData.Slot.MELEE, "weapon_kind": ItemData.WeaponKind.MELEE, "damage": 36.0,
			"attack_range": 2.0, "attack_stamina": 11.0, "attack_cooldown": 0.5, "max_durability": 900.0,
			"world_rotation": Vector3(0, 0, 90), "model_from": "sword"}),
		_item("iron_shield", "Escudo de ferro", "Escudo redondo forrado de ferro. Defende gastando menos fôlego.",
			C.WEAPON, 5.0, 1, W.BOX, Vector3(0.7, 0.1, 0.7), Color(0.5, 0.5, 0.52),
			{"equip_slot": ItemData.Slot.SHIELD, "armor": 0.35, "world_rotation": Vector3(-90, 0, 0),
			"model_from": "shield"}),
		_item("war_bow", "Arco de guerra", "Arco de chifre e tendão: atira mais forte e mais longe.",
			C.WEAPON, 1.2, 1, W.BOX, Vector3(0.06, 0.2, 1.45), Color(0.3, 0.18, 0.08),
			{"equip_slot": ItemData.Slot.RANGED, "weapon_kind": ItemData.WeaponKind.BOW, "damage": 62.0,
			"attack_range": 150.0, "attack_cooldown": 0.85, "magazine_size": 1, "ammo_item": &"arrow",
			"max_durability": 500.0, "world_rotation": Vector3(90, 0, 0), "model_from": "bow"}),
		_item("jacket", "Gibão acolchoado", "Gibão de linho em camadas costuradas. Amortece golpes e aquece.",
			C.CLOTHING, 1.5, 1, W.BOX, Vector3(0.45, 0.08, 0.35), Color(0.36, 0.29, 0.2),
			{"equip_slot": ItemData.Slot.BODY, "capacity_bonus": 4.0, "max_durability": 100.0, "warmth": 0.35}),
		_item("cloak", "Capa de lã", "Capa comprida de lã grossa presa nos ombros. Esquenta muito no frio e na neve, e balança com o vento.",
			C.CLOTHING, 1.4, 1, W.BOX, Vector3(0.5, 0.06, 0.4), Color(0.24, 0.3, 0.22),
			{"equip_slot": ItemData.Slot.CLOAK, "warmth": 0.55, "max_durability": 200.0}),
		_item("ale", "Cerveja", "Caneca de cerveja escura da taverna, com espuma. Refresca e anima.",
			C.DRINK, 0.6, 3, W.CYLINDER, Vector3(0.09, 0.12, 0.09), Color(0.55, 0.34, 0.1),
			{"use_verb": "Beber", "restore_water": 28.0, "restore_stamina": 20.0, "restore_food": 4.0}),
		_item("room_key", "Chave do quarto", "Chave de ferro da hospedaria. Abre o quarto alugado até o meio-dia.",
			C.MISC, 0.05, 1, W.BOX, Vector3(0.08, 0.02, 0.03), Color(0.55, 0.5, 0.42)),
		_item("sword", "Espada", "Espada de mão com guarda reta. Rápida, equilibrada, mortal nas mãos certas.",
			C.WEAPON, 1.3, 1, W.BOX, Vector3(0.04, 0.22, 0.95), Color(0.6, 0.6, 0.62),
			{"equip_slot": ItemData.Slot.MELEE, "weapon_kind": ItemData.WeaponKind.MELEE, "damage": 26.0,
			"attack_range": 1.9, "attack_stamina": 11.0, "attack_cooldown": 0.5, "max_durability": 400.0,
			"world_rotation": Vector3(90, 20, 0)}),
		_item("shield", "Escudo redondo", "Escudo de tábuas com aro e umbo de ferro. Defende e apara golpes.",
			C.WEAPON, 3.5, 1, W.BOX, Vector3(0.76, 0.1, 0.76), Color(0.42, 0.3, 0.18),
			{"equip_slot": ItemData.Slot.SHIELD, "max_durability": 300.0, "world_rotation": Vector3(-90, 0, 0)}),
		_item("bow", "Arco longo", "Arco de teixo com empunhadura de couro. Mire com calma e solte: a flecha cai com a distância.",
			C.WEAPON, 1.0, 1, W.BOX, Vector3(0.06, 0.2, 1.45), Color(0.42, 0.24, 0.1),
			{"equip_slot": ItemData.Slot.RANGED, "weapon_kind": ItemData.WeaponKind.BOW, "damage": 42.0,
			"attack_range": 120.0, "attack_cooldown": 0.85, "magazine_size": 1, "ammo_item": &"arrow",
			"max_durability": 300.0, "world_rotation": Vector3(90, 0, 0)}),
		_item("father_bow", "Arco do seu pai", "O arco de teixo do seu pai, com a empunhadura gasta pela mão dele. Um pouco mais forte que o arco longo comum.",
			C.WEAPON, 1.0, 1, W.BOX, Vector3(0.06, 0.2, 1.45), Color(0.38, 0.22, 0.1),
			{"model_from": "bow", "equip_slot": ItemData.Slot.RANGED, "weapon_kind": ItemData.WeaponKind.BOW, "damage": 48.0,
			"attack_range": 125.0, "attack_cooldown": 0.8, "magazine_size": 1, "ammo_item": &"arrow",
			"max_durability": 420.0, "world_rotation": Vector3(90, 0, 0)}),
		_item("father_letter", "Carta do seu pai", "A carta que estava no baú do alçapão, com a letra apertada do seu pai.",
			C.MISC, 0.01, 1, W.BOX, Vector3(0.2, 0.01, 0.27), Color(0.9, 0.85, 0.72), {"use_verb": "Ler"}),
		_item("carrot", "Cenoura", "Doce e crocante. Cavalo nenhum resiste (e você também pode comer).",
			C.FOOD, 0.08, 20, W.BOX, Vector3(0.04, 0.04, 0.18), Color(0.95, 0.5, 0.12), {"use_verb": "Comer", "restore_food": 4.0}),
		_item("seed_wheat", "Sementes de trigo", "Um saco planta um canteiro inteiro: 4 feixes de trigo em 30 horas.",
			C.MISC, 0.1, 20, W.BAG, Vector3(0.12, 0.16, 0.08), Color(0.72, 0.6, 0.35)),
		_item("seed_carrot", "Sementes de cenoura", "Um saco planta um canteiro inteiro: 8 cenouras em 20 horas.",
			C.MISC, 0.1, 20, W.BAG, Vector3(0.12, 0.16, 0.08), Color(0.8, 0.5, 0.25)),
		_item("seed_oats", "Sementes de aveia", "Um saco planta um canteiro inteiro: 2 sacos de aveia em 26 horas.",
			C.MISC, 0.1, 20, W.BAG, Vector3(0.12, 0.16, 0.08), Color(0.75, 0.7, 0.5)),
		_item("egg", "Ovo", "Ovo fresco do galinheiro. Melhor cozido, mas cru também mata a fome.",
			C.FOOD, 0.06, 12, W.CYLINDER, Vector3(0.05, 0.07, 0.05), Color(0.95, 0.9, 0.8), {"use_verb": "Comer", "restore_food": 6.0}),
		_item("milk", "Jarra de leite", "Leite das vacas do curral, ainda morno.",
			C.DRINK, 0.7, 4, W.CYLINDER, Vector3(0.1, 0.2, 0.1), Color(0.96, 0.95, 0.9),
			{"use_verb": "Beber", "restore_water": 30.0, "restore_food": 8.0}),
		_item("oats", "Saco de aveia", "Ração de cavalo: mata a fome dele de verdade (dê em Cuidar, perto do cavalo).",
			C.MISC, 0.5, 10, W.BOX, Vector3(0.22, 0.3, 0.16), Color(0.78, 0.68, 0.45)),
		_item("horse_brush", "Escova de cavalo", "Cerdas duras de crina. Escovar com ela limpa muito mais e o cavalo adora.",
			C.MISC, 0.2, 1, W.BOX, Vector3(0.16, 0.06, 0.08), Color(0.5, 0.32, 0.18)),
		_item("saddle_leather", "Sela de couro", "Couro curtido, bem moldada: o cavalo galopa mais solto (+velocidade, +fôlego).",
			C.MISC, 4.0, 1, W.BOX, Vector3(0.6, 0.25, 0.5), Color(0.3, 0.17, 0.09)),
		_item("saddle_travel", "Sela de viagem", "Larga e com alforjes: o cavalo aguenta muito mais estrada (+fôlego).",
			C.MISC, 5.0, 1, W.BOX, Vector3(0.7, 0.3, 0.55), Color(0.38, 0.25, 0.14)),
		_item("blanket_red", "Manta vermelha", "Manta de lã para pôr debaixo da sela.", C.MISC, 1.0, 1, W.BOX,
			Vector3(0.5, 0.05, 0.4), Color(0.6, 0.12, 0.1)),
		_item("blanket_blue", "Manta azul", "Manta de lã para pôr debaixo da sela.", C.MISC, 1.0, 1, W.BOX,
			Vector3(0.5, 0.05, 0.4), Color(0.15, 0.25, 0.55)),
		_item("blanket_green", "Manta verde", "Manta de lã para pôr debaixo da sela.", C.MISC, 1.0, 1, W.BOX,
			Vector3(0.5, 0.05, 0.4), Color(0.18, 0.38, 0.2)),
		_item("barding_leather", "Barda de couro", "Proteção de couro para o pescoço e o peito do cavalo: ele se assusta menos e protege o cavaleiro.",
			C.MISC, 8.0, 1, W.BOX, Vector3(0.6, 0.4, 0.5), Color(0.35, 0.22, 0.12)),
		_item("barding_iron", "Barda de ferro", "Placas de ferro sobre couro: o cavalo quase não se assusta e o cavaleiro fica bem protegido (um pouco mais lento).",
			C.MISC, 14.0, 1, W.BOX, Vector3(0.6, 0.4, 0.5), Color(0.55, 0.56, 0.58)),
		_item("arrow", "Flechas", "Flechas com ponta de ferro e penas. Dá para recolher as que não quebram.",
			C.AMMO, 0.04, 30, W.BOX, Vector3(0.02, 0.02, 0.8), Color(0.62, 0.48, 0.3),
			{"world_rotation": Vector3(90, 0, 0)}),
		_item("axe", "Machado", "Machado de lenhador. Corta árvores e é uma arma brutal, mas pesada.",
			C.WEAPON, 1.8, 1, W.BOX, Vector3(0.05, 0.25, 0.75), Color(0.55, 0.38, 0.22),
			{"equip_slot": ItemData.Slot.MELEE, "weapon_kind": ItemData.WeaponKind.MELEE, "damage": 34.0,
			"attack_range": 1.6, "attack_stamina": 16.0, "attack_cooldown": 0.7, "max_durability": 160.0,
			"chop_power": 1.0, "world_rotation": Vector3(90, 10, 0)}),
		_item("firewood", "Lenha", "Madeira de árvore cortada. Três lenhas fazem uma fogueira; uma mantém o fogo aceso.",
			C.MISC, 1.0, 10, W.BOX, Vector3(0.42, 0.13, 0.13), Color(0.5, 0.35, 0.2),
			{"world_rotation": Vector3(0, 30, 0)}),
		# ---- caça: carnes, couros e troféus
		_item("boar_meat", "Carne de javali", "Carne crua, gorda e escura. Crua alimenta pouco; assada na fogueira vira um banquete.",
			C.FOOD, 0.9, 6, W.BOX, Vector3(0.2, 0.09, 0.15), Color(0.5, 0.16, 0.14),
			{"use_verb": "Comer crua", "restore_food": 14.0}),
		_item("boar_hide", "Couro de javali", "Couro cru, grosso e cerdoso. Curtido vira couro de armadura.",
			C.MISC, 1.8, 5, W.BOX, Vector3(0.42, 0.05, 0.3), Color(0.25, 0.2, 0.16)),
		_item("bones", "Ossos", "Ossos limpos de caça. Viram ponta de flecha, cabo de faca e cola de osso.",
			C.MISC, 0.2, 20, W.BOX, Vector3(0.2, 0.04, 0.04), Color(0.85, 0.82, 0.72)),
		_item("antlers", "Galhada de cervo", "Chifres de um cervo macho. Arqueiros fazem arcos de chifre; vale bem na feira.",
			C.MISC, 0.8, 6, W.BOX, Vector3(0.4, 0.3, 0.1), Color(0.72, 0.62, 0.48)),
		_item("tusks", "Presas de javali", "Par de presas curvas. Troféu de caçador e reforço de escudo.",
			C.MISC, 0.3, 10, W.BOX, Vector3(0.14, 0.04, 0.04), Color(0.92, 0.88, 0.78)),
		_item("fangs", "Presas de lobo", "Dentes de lobo. Os caçadores pagam por elas como prova da caçada.",
			C.MISC, 0.1, 20, W.BOX, Vector3(0.06, 0.02, 0.02), Color(0.92, 0.9, 0.84)),
		_item("leather", "Couro curtido", "Couro limpo, curtido na fumaça. Faz e conserta roupas, armaduras e laços.",
			C.MISC, 1.0, 10, W.BOX, Vector3(0.36, 0.03, 0.26), Color(0.48, 0.3, 0.17)),
		_item("herbs", "Ervas do campo", "Tomilho, sálvia e camomila. Fazem chá e temperam a comida.",
			C.MISC, 0.05, 12, W.BOX, Vector3(0.1, 0.06, 0.06), Color(0.4, 0.55, 0.3)),
		_item("white_stag_pelt", "Pele do Cervo Branco", "Pele branca, macia e quente como nenhuma outra. Dizem que quem a veste anda entre os bichos sem ser notado.",
			C.MISC, 2.0, 1, W.BOX, Vector3(0.5, 0.05, 0.36), Color(0.95, 0.95, 0.93)),
		_item("iron_tusk", "Presa de Ferro", "A presa do javali lendário: dura como metal. Um ferreiro sabe o que fazer com ela.",
			C.MISC, 0.8, 1, W.BOX, Vector3(0.3, 0.06, 0.06), Color(0.55, 0.55, 0.52)),
		_item("elder_pelt", "Pelagem do Lobo Ancião", "Pelagem negra, longa e grossa. Mais quente que três capas de lã.",
			C.MISC, 2.4, 1, W.BOX, Vector3(0.55, 0.06, 0.38), Color(0.12, 0.12, 0.13)),
		# ---- roupas e equipamento feitos com a caça
		_item("fur_cloak", "Capa de pele de lobo", "Capa de peles de lobo costuradas sobre couro. Esquenta muito; o vento não atravessa.",
			C.CLOTHING, 2.2, 1, W.BOX, Vector3(0.5, 0.07, 0.4), Color(0.42, 0.4, 0.37),
			{"equip_slot": ItemData.Slot.CLOAK, "warmth": 0.75, "max_durability": 260.0, "armor": 0.04}),
		_item("stag_mantle", "Manto do Cervo Branco", "Manto da pele do Cervo Branco. Quente, leve — e os bichos do mato quase não percebem quem o veste.",
			C.CLOTHING, 1.6, 1, W.BOX, Vector3(0.5, 0.06, 0.4), Color(0.92, 0.92, 0.9),
			{"equip_slot": ItemData.Slot.CLOAK, "warmth": 0.8, "max_durability": 400.0}),
		_item("elder_cloak", "Capa do Lobo Ancião", "Capa negra da pelagem do Lobo Ancião. A mais quente do reino; os lobos sentem o cheiro do líder e hesitam.",
			C.CLOTHING, 2.6, 1, W.BOX, Vector3(0.55, 0.07, 0.42), Color(0.12, 0.12, 0.13),
			{"equip_slot": ItemData.Slot.CLOAK, "warmth": 0.95, "armor": 0.08, "max_durability": 450.0}),
		_item("jacket_fur", "Gibão forrado de pele", "Gibão acolchoado forrado de pele por dentro. Aguenta a neve de Alvaneve.",
			C.CLOTHING, 2.2, 1, W.BOX, Vector3(0.45, 0.09, 0.35), Color(0.4, 0.33, 0.24),
			{"equip_slot": ItemData.Slot.BODY, "capacity_bonus": 4.0, "max_durability": 140.0, "warmth": 0.6, "armor": 0.08}),
		_item("leather_armor_plus", "Armadura de couro reforçada", "Couro de javali curtido e placas de osso sobre o couro fervido. Mais dura que a comum.",
			C.CLOTHING, 5.0, 1, W.BOX, Vector3(0.45, 0.12, 0.35), Color(0.38, 0.25, 0.15),
			{"equip_slot": ItemData.Slot.BODY, "armor": 0.32, "capacity_bonus": 1.0, "warmth": 0.32, "max_durability": 220.0}),
		_item("iron_tusk_shield", "Escudo Presa-de-Ferro", "Escudo forrado com o couro e a presa do javali lendário. Quase nada atravessa.",
			C.WEAPON, 4.5, 1, W.BOX, Vector3(0.76, 0.1, 0.76), Color(0.3, 0.26, 0.22),
			{"equip_slot": ItemData.Slot.SHIELD, "armor": 0.5, "max_durability": 600.0, "world_rotation": Vector3(-90, 0, 0),
			"model_from": "shield"}),
		_item("horn_bow", "Arco de chifre", "Arco curto de chifre de cervo e tendão. Forte como o de guerra, leve como o longo.",
			C.WEAPON, 1.0, 1, W.BOX, Vector3(0.06, 0.2, 1.3), Color(0.6, 0.5, 0.36),
			{"equip_slot": ItemData.Slot.RANGED, "weapon_kind": ItemData.WeaponKind.BOW, "damage": 54.0,
			"attack_range": 135.0, "attack_cooldown": 0.8, "magazine_size": 1, "ammo_item": &"arrow",
			"max_durability": 420.0, "world_rotation": Vector3(90, 0, 0), "model_from": "bow"}),
		_item("arrow_broad", "Flechas de caça", "Ponta larga de osso: abre ferida que sangra. O bicho ferido deixa rastro de sangue.",
			C.AMMO, 0.05, 30, W.BOX, Vector3(0.02, 0.02, 0.8), Color(0.75, 0.66, 0.5),
			{"world_rotation": Vector3(90, 0, 0), "model_from": "arrow"}),
		_item("arrow_bodkin", "Flechas perfurantes", "Ponta fina de aço temperado: atravessa escudo e cota de malha.",
			C.AMMO, 0.05, 30, W.BOX, Vector3(0.02, 0.02, 0.8), Color(0.5, 0.52, 0.55),
			{"world_rotation": Vector3(90, 0, 0), "model_from": "arrow"}),
		_item("fishing_rod", "Vara de pesca", "Vara de bambu com molinete, linha, anzol e boia. Na beira da água, \"Pescar\".",
			C.TOOL, 1.0, 1, W.BOX, Vector3(1.2, 0.04, 0.04), Color(0.55, 0.42, 0.24),
			{"use_verb": "Pescar"}),
		_item("bait", "Minhocas (isca)", "Lata de minhocas. Com isca o peixe morde quase duas vezes mais rápido.",
			C.MISC, 0.02, 30, W.BOX, Vector3(0.08, 0.06, 0.08), Color(0.45, 0.3, 0.25)),
		_item("trout", "Truta", "Peixe de rio, de carne rosada. Assada na fogueira é uma delícia.",
			C.FOOD, 0.6, 5, W.BOX, Vector3(0.3, 0.06, 0.08), Color(0.55, 0.52, 0.42), {"use_verb": "Comer cru", "restore_food": 8.0}),
		_item("salmon", "Salmão", "Peixe grande que sobe o rio. Raro e bem pago.",
			C.FOOD, 1.6, 3, W.BOX, Vector3(0.5, 0.1, 0.12), Color(0.75, 0.55, 0.45), {"use_verb": "Comer cru", "restore_food": 12.0}),
		_item("carp", "Carpa", "Peixe de lago e de brejo, gordo e dourado.",
			C.FOOD, 1.0, 5, W.BOX, Vector3(0.38, 0.1, 0.12), Color(0.6, 0.48, 0.22), {"use_verb": "Comer cru", "restore_food": 9.0}),
		_item("perch", "Perca", "Peixe pequeno de listras. Fácil de pescar.",
			C.FOOD, 0.4, 8, W.BOX, Vector3(0.22, 0.06, 0.07), Color(0.5, 0.55, 0.3), {"use_verb": "Comer cru", "restore_food": 6.0}),
		_item("pike", "Lúcio", "Predador dos lagos, cheio de dentes. Briga muito na linha.",
			C.FOOD, 1.8, 3, W.BOX, Vector3(0.6, 0.08, 0.1), Color(0.38, 0.45, 0.28), {"use_verb": "Comer cru", "restore_food": 12.0}),
		_item("seabass", "Robalo", "Peixe do mar, de carne branca. Os mercadores da costa pagam bem.",
			C.FOOD, 1.2, 4, W.BOX, Vector3(0.45, 0.1, 0.12), Color(0.7, 0.72, 0.75), {"use_verb": "Comer cru", "restore_food": 10.0}),
		_item("mackerel", "Cavala", "Peixe do mar, azulado e listrado.",
			C.FOOD, 0.6, 6, W.BOX, Vector3(0.3, 0.06, 0.08), Color(0.35, 0.5, 0.55), {"use_verb": "Comer cru", "restore_food": 7.0}),
		_item("king_catfish", "Bagre-Rei", "O peixe lendário do Lago do Norte: barbatanas como remos, bigodes de um palmo. Vale uma fortuna na casa de caça.",
			C.MISC, 4.0, 1, W.BOX, Vector3(1.2, 0.25, 0.3), Color(0.25, 0.24, 0.2)),
		_item("roast_fish", "Peixe assado", "Peixe assado no espeto, casquinha dourada.",
			C.FOOD, 0.5, 5, W.BOX, Vector3(0.3, 0.06, 0.08), Color(0.55, 0.38, 0.18),
			{"use_verb": "Comer", "restore_food": 30.0, "buff": "farto", "buff_time": 360.0}),
		_item("hunting_map", "Mapa de caça", "Mapa do caçador-mor de Valdoria: onde vivem os cervos, javalis e lobos, os bons pontos de pesca e os lugares dos bichos lendários.",
			C.TOOL, 0.1, 1, W.BOX, Vector3(0.25, 0.02, 0.2), Color(0.8, 0.72, 0.55), {"use_verb": "Abrir o mapa"}),
		_item("snare", "Armadilha de laço", "Laço de couro preso numa estaca. Arme no rastro dos bichos; com carne de isca, eles vêm.",
			C.TOOL, 0.6, 5, W.BOX, Vector3(0.3, 0.06, 0.06), Color(0.45, 0.32, 0.2),
			{"use_verb": "Armar"}),
		_item("camp_kit", "Kit de acampamento", "Barraca de lona, estacas, marreta, panela e espeto. Monte seu acampamento onde a noite pegar.",
			C.TOOL, 3.0, 1, W.BAG, Vector3(0.5, 0.3, 0.3), Color(0.5, 0.44, 0.3),
			{"use_verb": "Montar acampamento"}),
		# ---- comida de fogueira (bônus que duram)
		_item("roast_venison", "Lombo de cervo assado", "Assado no espeto, com sal e ervas. Enche e deixa a pessoa forte por um bom tempo.",
			C.FOOD, 0.6, 4, W.BOX, Vector3(0.2, 0.08, 0.14), Color(0.45, 0.25, 0.12),
			{"use_verb": "Comer", "restore_food": 55.0, "restore_health": 8.0, "buff": "farto", "buff_time": 900.0}),
		_item("roast_boar", "Pernil de javali assado", "Gordo, tostado por fora e suculento. Ninguém sente fome depois dele.",
			C.FOOD, 0.8, 4, W.BOX, Vector3(0.24, 0.1, 0.16), Color(0.5, 0.28, 0.12),
			{"use_verb": "Comer", "restore_food": 68.0, "restore_health": 10.0, "buff": "farto", "buff_time": 1200.0}),
		_item("burnt_meat", "Carne queimada", "Passou do ponto no espeto: preta por fora, seca por dentro. Mata a fome, mas sem gosto nenhum.",
			C.FOOD, 0.3, 4, W.BOX, Vector3(0.14, 0.07, 0.1), Color(0.1, 0.07, 0.05),
			{"use_verb": "Comer", "restore_food": 18.0}),
		_item("hunter_stew", "Ensopado do caçador", "Carne, pão e ervas na panela. Esquenta por dentro: o frio pega bem menos.",
			C.FOOD, 0.7, 3, W.CYLINDER, Vector3(0.18, 0.08, 0.18), Color(0.5, 0.28, 0.14),
			{"use_verb": "Comer", "restore_food": 70.0, "restore_health": 15.0, "restore_water": 10.0, "buff": "aquecido", "buff_time": 1200.0}),
		_item("herbal_tea", "Chá de ervas", "Ervas fervidas na panela. Acalma, firma a mão e faz as feridas fecharem mais rápido.",
			C.DRINK, 0.4, 3, W.CYLINDER, Vector3(0.09, 0.1, 0.09), Color(0.55, 0.48, 0.2),
			{"use_verb": "Beber", "restore_water": 35.0, "restore_stamina": 25.0, "buff": "vigor", "buff_time": 600.0}),
		# ---- ruínas e masmorras
		_item("old_key", "Chave antiga", "Chave de bronze esverdeado. Abre alguma porta antiga por perto.",
			C.MISC, 0.1, 5, W.BOX, Vector3(0.1, 0.02, 0.03), Color(0.45, 0.55, 0.4)),
		_item("lockpick", "Gazua", "Ferro torto para abrir fechaduras. Quebra fácil.",
			C.TOOL, 0.02, 10, W.BOX, Vector3(0.08, 0.01, 0.01), Color(0.45, 0.45, 0.47)),
		_item("old_book", "Livro antigo", "Páginas amareladas, letra de outra época.",
			C.MISC, 0.5, 10, W.BOX, Vector3(0.18, 0.05, 0.24), Color(0.4, 0.22, 0.14)),
		_item("relic_crown", "Coroa de Varn", "A coroa de ferro e ouro do último rei de Varn. O lorde de Valdoria daria muito por ela.",
			C.MISC, 1.2, 1, W.CYLINDER, Vector3(0.2, 0.08, 0.2), Color(0.85, 0.7, 0.3)),
		_item("relic_seal", "Selo dos Monges", "Selo de prata da ordem que guardava as catacumbas. Os monges de Valdoria pagam bem.",
			C.MISC, 0.4, 1, W.CYLINDER, Vector3(0.1, 0.03, 0.1), Color(0.8, 0.8, 0.82)),
		_item("relic_tablet", "Tábua de Aurenos", "Pedra com a escrita do povo antigo de Aurenos. Os sábios querem decifrá-la.",
			C.MISC, 3.0, 1, W.BOX, Vector3(0.3, 0.05, 0.4), Color(0.6, 0.58, 0.5)),
		_item("relic_idol", "Ídolo de Âmbar", "Estatueta de âmbar com um inseto preso dentro. Venerada pelas tribos de Kharun.",
			C.MISC, 0.8, 1, W.BOX, Vector3(0.1, 0.2, 0.1), Color(0.95, 0.6, 0.2)),
		_item("ancient_blade", "Lâmina de Aurenos", "Espada de bronze escuro que não enferruja. Leve e afiada como no dia em que foi forjada.",
			C.WEAPON, 1.2, 1, W.BOX, Vector3(0.04, 0.22, 0.95), Color(0.55, 0.45, 0.3),
			{"equip_slot": ItemData.Slot.MELEE, "weapon_kind": ItemData.WeaponKind.MELEE, "damage": 40.0,
			"attack_range": 2.0, "attack_stamina": 9.0, "attack_cooldown": 0.45, "max_durability": 1400.0,
			"world_rotation": Vector3(90, 20, 0), "model_from": "sword"}),
		_item("ancient_mail", "Cota dos Guardiões", "Malha de anéis de bronze dos guardiões antigos. Protege como aço e pesa metade.",
			C.CLOTHING, 5.0, 1, W.BOX, Vector3(0.45, 0.12, 0.35), Color(0.6, 0.5, 0.32),
			{"equip_slot": ItemData.Slot.BODY, "armor": 0.45, "warmth": 0.15, "max_durability": 700.0}),
		_item("aurenos_bow", "Arco dos Vigias", "Arco longo de madeira negra dos vigias de Aurenos. Atira longe e certeiro.",
			C.WEAPON, 1.1, 1, W.BOX, Vector3(0.06, 0.2, 1.5), Color(0.15, 0.12, 0.1),
			{"equip_slot": ItemData.Slot.RANGED, "weapon_kind": ItemData.WeaponKind.BOW, "damage": 66.0,
			"attack_range": 160.0, "attack_cooldown": 0.8, "magazine_size": 1, "ammo_item": &"arrow",
			"max_durability": 700.0, "world_rotation": Vector3(90, 0, 0), "model_from": "bow"}),
	]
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


## Dragão de montaria: colisão nivelada (pé + corpo), modelo num pivô que arfa/inclina no voo,
## área "Montar" ao lado do ombro esquerdo.
func _build_dragon() -> Node:
	var d := _node(CharacterBody3D, "Dragon", null, "res://scripts/dragon/dragon.gd") as CharacterBody3D
	d.collision_layer = 32
	d.collision_mask = LAYER_WORLD | LAYER_ENEMY | 32
	var foot := SphereShape3D.new()
	foot.radius = 0.55
	var fcol := _node(CollisionShape3D, "FootShape", d) as CollisionShape3D
	fcol.shape = foot
	fcol.position = Vector3(0, 0.55, -0.3)
	var body := CapsuleShape3D.new()
	body.radius = 0.85
	body.height = 5.6
	var bcol := _node(CollisionShape3D, "BodyShape", d) as CollisionShape3D
	bcol.shape = body
	bcol.position = Vector3(0, 2.15, -0.4)
	bcol.rotation_degrees.x = 90.0
	var pivot := _node(Node3D, "Pivot", d) as Node3D
	pivot.position = Vector3(0, 2.1, -0.5)
	var model := (load("res://assets/models/dragon/dragon.glb") as PackedScene).instantiate(
		PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	model.name = "Model"
	pivot.add_child(model)
	model.position = Vector3(0, -2.1, 0.5)
	var mount := _node(Area3D, "MountArea", d, "res://scripts/dragon/dragon_mount.gd") as Area3D
	mount.position = Vector3(-1.75, 1.0, -2.2)
	var sphere := SphereShape3D.new()
	sphere.radius = 1.3
	(_node(CollisionShape3D, "Shape", mount) as CollisionShape3D).shape = sphere
	return d


## Acampamento de bandidos: fogueira, duas barracas de lona, toras para sentar e um baú.
func _build_camp(root: Node, spot: Vector3, node_name: String) -> Node3D:
	var camp := _node(Node3D, node_name, root, "res://scripts/ai/bandit_camp.gd") as Node3D
	camp.position = spot
	if spot != CAMP_SPOT:
		# acampamentos longe: baú com o que roubaram na estrada
		wp.chest(camp, Vector3(-1.2, 0, -4.4), 0.3, 1, "Baú dos bandidos")
	for i in 3:
		var m := _node(Marker3D, "Spawn%d" % i, camp) as Marker3D
		m.position = [Vector3(2.0, 0, 1.0), Vector3(-2.2, 0, 0.6), Vector3(0.4, 0, -2.4)][i]
	var fire := _node(StaticBody3D, "Campfire", camp, "res://scripts/world/campfire.gd") as Node3D
	fire.set("endless", true)
	var wood: Material = wg.materials["wood"]
	var dark: Material = wg.materials["wood_dark"]
	for i in 3:
		var a := i * TAU / 3.0 + 0.4
		var lg := _block(camp, "Log%d" % i, Vector3(1.6, 0.32, 0.32), Vector3(cos(a) * 2.0, 0.16, sin(a) * 2.0),
			wood, LAYER_WORLD, Vector3(0, -rad_to_deg(a) + 90.0, 0))
		lg.name = "Log%d" % i
	var canvas := StandardMaterial3D.new()
	canvas.albedo_color = Color(0.55, 0.47, 0.36)
	canvas.roughness = 0.95
	canvas.cull_mode = BaseMaterial3D.CULL_DISABLED
	for t in [[Vector3(-4.2, 0, -2.6), 30.0], [Vector3(3.6, 0, -3.4), -25.0]]:
		var tent := PrismMesh.new()
		tent.size = Vector3(2.4, 1.7, 2.8)
		var ti := _mesh(camp, "Tent", tent, canvas, (t[0] as Vector3) + Vector3(0, 0.85, 0))
		ti.rotation_degrees.y = t[1]
		var body := _node(StaticBody3D, "TentBody", camp) as StaticBody3D
		body.position = (t[0] as Vector3) + Vector3(0, 0.6, 0)
		body.rotation_degrees.y = t[1]
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.8, 1.2, 2.8)
		(_node(CollisionShape3D, "Shape", body) as CollisionShape3D).shape = bs
	_block(camp, "Crate", Vector3(0.9, 0.6, 0.6), Vector3(4.6, 0.3, 0.8), dark, LAYER_WORLD, Vector3(0, 20, 0))
	_block(camp, "Barrel", Vector3(0.55, 0.85, 0.55), Vector3(-4.6, 0.42, 1.2), dark)
	return camp


func _build_loot(root: Node) -> void:
	var loot := _node(Node3D, "Loot", root)
	# Dentro da casa
	_pickup(loot, "water_bottle", Vector3(1.5, 0.85, -15.6))
	_pickup(loot, "can_beans", Vector3(2.1, 0.85, -15.5), 2)
	_pickup(loot, "bandage", Vector3(-3.0, 0.1, -12.6), 2)
	_pickup(loot, "jacket", Vector3(-1.6, 0.1, -16.0))
	# Perto do carro abandonado
	_pickup(loot, "backpack", Vector3(-10.3, 0.0, 2.4))
	_pickup(loot, "water_bottle", Vector3(-9.6, 0.0, 6.5))
	# Caixotes e plataforma
	_pickup(loot, "cereal_bar", Vector3(5.0, 1.0, 3.0), 3)
	_pickup(loot, "soda_can", Vector3(12.5, 1.5, -4.5))
	_pickup(loot, "can_beans", Vector3(11.3, 1.5, -5.2))
	# Na estrada
	_pickup(loot, "soda_can", Vector3(-12.6, 0.02, -8.0))
	# Armas
	_pickup(loot, "sword", Vector3(6.6, 0.04, 4.8))
	_pickup(loot, "shield", Vector3(10.4, 0.06, 1.0))
	_pickup(loot, "axe", Vector3(-15.0, 0.03, 13.0))
	_pickup(loot, "bow", Vector3(8.6, 0.05, 6.4))
	_pickup(loot, "arrow", Vector3(9.4, 0.05, 6.9), 20)
	_pickup(loot, "arrow", CAMP_SPOT + Vector3(4.4, 0.65, 0.8), 12)
	_pickup(loot, "sword", Vector3(2.5, 0.87, -15.3))
	_build_targets(root)


func _build_targets(root: Node) -> void:
	var targets := _node(Node3D, "PracticeTargets", root)
	var wood := Color(0.34, 0.26, 0.18)
	# Placa de tiro: postes + placa com anéis
	var board := _node(StaticBody3D, "ShootingTarget", targets, "res://scripts/world/practice_target.gd") as StaticBody3D
	board.position = Vector3(14, 0, 13)
	board.rotation_degrees.y = -70
	board.collision_layer = LAYER_WORLD
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(0.9, 0.9, 0.08)
	var bcol := _node(CollisionShape3D, "Collision", board) as CollisionShape3D
	bcol.shape = bshape
	bcol.position.y = 1.35
	var bvis := _node(Node3D, "Visual", board) as Node3D
	bvis.position.y = 0.9
	var plate := BoxMesh.new()
	plate.size = Vector3(0.9, 0.9, 0.05)
	_mesh(bvis, "Board", plate, Color(0.82, 0.78, 0.66), Vector3(0, 0.45, 0))
	for i in 3:
		var ring := CylinderMesh.new()
		ring.top_radius = 0.36 - i * 0.12
		ring.bottom_radius = ring.top_radius
		ring.height = 0.006 * (i + 1)
		var mi := _mesh(bvis, "Ring%d" % i, ring, Color(0.55, 0.12, 0.1) if i % 2 == 0 else Color(0.82, 0.78, 0.66),
			Vector3(0, 0.45, 0.026))
		mi.rotation_degrees.x = 90
	for sx in [-0.38, 0.38]:
		var post := BoxMesh.new()
		post.size = Vector3(0.07, 1.4, 0.07)
		_mesh(board, "Post%d" % int(sx * 10), post, wood, Vector3(sx, 0.7, -0.05))
	# Boneco de pancada: saco pendurado num poste
	var dummy := _node(StaticBody3D, "TrainingDummy", targets, "res://scripts/world/practice_target.gd") as StaticBody3D
	dummy.position = Vector3(3.5, 0, 9.5)
	dummy.collision_layer = LAYER_WORLD
	dummy.set("swing_degrees", 22.0)
	var dshape := CapsuleShape3D.new()
	dshape.radius = 0.25
	dshape.height = 1.2
	var dcol := _node(CollisionShape3D, "Collision", dummy) as CollisionShape3D
	dcol.shape = dshape
	dcol.position.y = 1.1
	var dvis := _node(Node3D, "Visual", dummy) as Node3D
	dvis.position.y = 1.85
	var sack := CapsuleMesh.new()
	sack.radius = 0.24
	sack.height = 1.0
	_mesh(dvis, "Sack", sack, Color(0.45, 0.38, 0.26), Vector3(0, -0.75, 0))
	var rope := CylinderMesh.new()
	rope.top_radius = 0.015
	rope.bottom_radius = 0.015
	rope.height = 0.25
	_mesh(dvis, "Rope", rope, Color(0.3, 0.25, 0.18), Vector3(0, -0.12, 0))
	var pole := BoxMesh.new()
	pole.size = Vector3(0.08, 2.0, 0.08)
	_mesh(dummy, "Pole", pole, wood, Vector3(0, 1.0, -0.5))
	var arm := BoxMesh.new()
	arm.size = Vector3(0.06, 0.06, 0.6)
	_mesh(dummy, "Arm", arm, wood, Vector3(0, 1.95, -0.22))
