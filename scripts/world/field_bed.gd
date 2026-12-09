class_name FieldBed
extends StaticBody3D
## Canteiro da fazenda (v0.8): terra arada onde se planta um saco de sementes. A lavoura cresce
## com as horas do jogo (LandPlot cuida do tempo) e aparece crescendo; madura, dá para colher.

var crop := ""
var growth := 0.0
var _mm: MultiMeshInstance3D
var _mat: StandardMaterial3D
var _shown := ""

const LEN := 4.6
const WID := 1.7
static var _stalk: Mesh
static var _leaf: Mesh


func _plot() -> LandPlot:
	return get_parent().get_parent() as LandPlot


func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	refresh()


func _ensure_mesh() -> void:
	if _mm:
		return
	if _stalk == null:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.035, 1.0, 0.035)
		_stalk = bm
		var lm := PrismMesh.new()
		lm.size = Vector3(0.16, 1.0, 0.03)
		_leaf = lm
	_mat = StandardMaterial3D.new()
	_mat.roughness = 0.95
	_mm = MultiMeshInstance3D.new()
	_mm.name = "Crop"
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm.visibility_range_end = 70.0
	_mm.material_override = _mat
	_mm.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_mm)


func _build(kind: String) -> void:
	_ensure_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.physics_interpolation_quality = MultiMesh.INTERP_QUALITY_FAST
	mm.mesh = _stalk if kind == "seed_wheat" or kind == "seed_oats" else _leaf
	var rows := 4
	var per := 14 if mm.mesh == _stalk else 9
	mm.instance_count = rows * per * (3 if mm.mesh == _stalk else 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	var i := 0
	for r in rows:
		for k in per:
			for j in (3 if mm.mesh == _stalk else 2):
				var x := (r - (rows - 1) * 0.5) * (WID / rows) + rng.randf_range(-0.06, 0.06)
				var z := (k - (per - 1) * 0.5) * (LEN / per) + rng.randf_range(-0.08, 0.08)
				var h := rng.randf_range(0.75, 1.0)
				var b := Basis(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.18, 0.18))
				b = b.scaled(Vector3(1, h, 1))
				mm.set_instance_transform(i, Transform3D(b, Vector3(x, 0.5 * h, z)))
				i += 1
	_mm.multimesh = mm


## Atualiza o que se vê (altura e cor da lavoura).
func refresh() -> void:
	if crop == "":
		if _mm:
			_mm.visible = false
		return
	if _shown != crop:
		_shown = crop
		_build(crop)
	_mm.visible = true
	var g := clampf(growth, 0.0, 1.0)
	var top := {"seed_wheat": 0.95, "seed_oats": 0.8, "seed_carrot": 0.35}[crop] as float
	_mm.scale = Vector3(1, maxf(0.06, top * (0.12 + 0.88 * g)), 1)
	_mm.position.y = 0.1
	var young := Color(0.33, 0.55, 0.2)
	var ripe: Color = {"seed_wheat": Color(0.86, 0.7, 0.3), "seed_oats": Color(0.78, 0.74, 0.48), "seed_carrot": Color(0.25, 0.5, 0.16)}[crop]
	_mat.albedo_color = young.lerp(ripe, smoothstep(0.55, 1.0, g))
	var tops := get_node_or_null("Tops") as Node3D
	if tops:
		tops.visible = crop == "seed_carrot" and g >= 1.0


func crop_name() -> String:
	return String(LandPlot.CROPS[crop][3]) if crop != "" else ""


func get_interaction_prompt() -> String:
	var p := _plot()
	if p == null or not p.owned:
		return "Canteiro (terreno à venda)"
	if crop == "":
		return "Plantar"
	if growth >= 1.0:
		return "Colher %s" % crop_name().to_lower()
	return "%s · %d%%" % [crop_name(), roundi(growth * 100.0)]


func get_interaction_name() -> String:
	return "Canteiro"


func interact(actor: Node) -> void:
	var p := _plot()
	if p == null or not p.owned:
		Events.notify.emit("Não é seu: o terreno está à venda (placa no portão)")
		return
	var inv: Inventory = actor.get("inventory")
	if crop == "":
		var opts: Array = []
		for s: String in LandPlot.CROPS:
			var n := inv.count_of(StringName(s)) if inv else 0
			opts.append({"text": "Plantar %s (%d sacos)" % [String(LandPlot.CROPS[s][3]).to_lower(), n], "disabled": n <= 0,
				"hint": "%d h para crescer" % int(LandPlot.CROPS[s][2]), "cb": plant.bind(actor, s)})
		opts.append({"text": "Fechar"})
		ChoicePanel.show_choices("Canteiro vazio — compre sacos de sementes no livro da fazenda ou na mercearia", opts, true)
		return
	if growth < 1.0:
		Events.notify.emit("%s crescendo: %d%% (falta umas %d h)" % [crop_name(), roundi(growth * 100.0),
			ceili((1.0 - growth) * float(LandPlot.CROPS[crop][2]) / (1.35 if p.has("well") else 1.0))])
		return
	harvest(actor)


func _gesture(actor: Node) -> void:
	if actor is PlayerController:
		var pc := actor as PlayerController
		var to := global_position - pc.global_position
		to.y = 0.0
		if to.length() > 0.2:
			pc.face_dir(to.normalized())
		var len := pc.animator().play_use(&"pickup")
		pc.set("_busy", maxf(len * 0.7, 0.5))


func plant(actor: Node, seed: String) -> bool:
	var inv: Inventory = actor.get("inventory")
	if crop != "" or inv == null or inv.count_of(StringName(seed)) <= 0:
		return false
	inv.consume(StringName(seed), 1)
	crop = seed
	growth = 0.0
	_gesture(actor)
	Sfx.play_3d(&"step_mud", global_position, -2.0)
	refresh()
	SaveGame.request()
	return true


func harvest(actor: Node) -> int:
	if crop == "" or growth < 1.0:
		return 0
	var c: Array = LandPlot.CROPS[crop]
	var inv: Inventory = actor.get("inventory")
	var got := inv.add_item(StringName(c[0]), int(c[1])) if inv else 0
	if got <= 0:
		Events.notify.emit("Sem espaço na mochila")
		return 0
	Events.notify.emit("Colheu %d × %s" % [got, Items.get_item(StringName(c[0])).display_name])
	crop = ""
	growth = 0.0
	_gesture(actor)
	refresh()
	SaveGame.request()
	return got
