class_name GroundCover
extends Node3D
## Capim alto e flores dos campos abertos, criado em volta do jogador em células de 16 m
## (7 x 7 células): onde o mapa dos biomas marca "campo", nasce capim balançando ao vento
## (forte na ventania/tempestade). Célula que fica longe é reaproveitada mais à frente.
## A altura do chão vem do próprio mapa de altura da colisão do terreno.

const CELL := 16.0
const RING := 3
const PER_CELL := 120
const MESH := "res://assets/models/nature/meadow_clump.res"
const FLOWER := "res://assets/models/nature/meadow_flower.res"

var _hm: PackedFloat32Array
var _hm_w := 0
var _cells := {}            # Vector2i -> MultiMeshInstance3D
var _pool: Array = []
var _mesh: Mesh
var _flower: Mesh
var _player: Node3D
var _tick := 0.0
var _per := PER_CELL


func _ready() -> void:
	add_to_group("ground_cover")
	_mesh = load(MESH) if ResourceLoader.exists(MESH) else null
	_flower = load(FLOWER) if ResourceLoader.exists(FLOWER) else null
	_per = [28, 70, PER_CELL, PER_CELL][GameSettings.quality]


func _find_heightmap() -> void:
	var col := get_tree().root.find_child("HeightMap", true, false) as CollisionShape3D
	if col and col.shape is HeightMapShape3D:
		_hm = (col.shape as HeightMapShape3D).map_data
		_hm_w = (col.shape as HeightMapShape3D).map_width


func height_at(x: float, z: float) -> float:
	if _hm_w == 0:
		return 0.0
	# mapa de alturas com 2 m por ponto cobrindo o mundo inteiro (metade = _hm_w - 1 metros)
	var fx := clampf((x + (_hm_w - 1)) / 2.0, 0.0, _hm_w - 1.001)
	var fz := clampf((z + (_hm_w - 1)) / 2.0, 0.0, _hm_w - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var a := lerpf(_hm[j * _hm_w + i], _hm[j * _hm_w + i + 1], tx)
	var b := lerpf(_hm[(j + 1) * _hm_w + i], _hm[(j + 1) * _hm_w + i + 1], tx)
	return lerpf(a, b, tz)


func _process(delta: float) -> void:
	Prof.begin(&"ground_cover")
	_process_impl(delta)
	Prof.end(&"ground_cover")


func _process_impl(delta: float) -> void:
	if _mesh == null:
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.3
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
		_find_heightmap()
		return
	var p := _player.global_position
	if p.y < -50.0:
		visible = false
		return
	visible = true
	var c := Vector2i(int(floor(p.x / CELL)), int(floor(p.z / CELL)))
	for k in _cells.keys():
		if absi(k.x - c.x) > RING or absi(k.y - c.y) > RING:
			var mmi: MultiMeshInstance3D = _cells[k]
			mmi.visible = false
			_pool.append(mmi)
			_cells.erase(k)
	var made := 0
	for dz in range(-RING, RING + 1):
		for dx in range(-RING, RING + 1):
			var k := Vector2i(c.x + dx, c.y + dz)
			if _cells.has(k):
				continue
			_cells[k] = _fill(k)
			made += 1
			if made >= 4:
				return   # poucas por vez (sem engasgo)


func _fill(k: Vector2i) -> MultiMeshInstance3D:
	Prof.begin(&"ground_cover.fill")
	var r := _fill_x(k)
	Prof.end(&"ground_cover.fill")
	return r


func _fill_x(k: Vector2i) -> MultiMeshInstance3D:
	var mmi: MultiMeshInstance3D
	if _pool.is_empty():
		mmi = MultiMeshInstance3D.new()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 52.0
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _mesh
		mm.instance_count = PER_CELL
		mmi.multimesh = mm
		add_child(mmi)
	else:
		mmi = _pool.pop_back()
	mmi.visible = true
	var mm := mmi.multimesh
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k)
	var x0 := k.x * CELL
	var z0 := k.y * CELL
	var n := 0
	var center := Biomes.sample(x0 + CELL * 0.5, z0 + CELL * 0.5)
	if center.a > 0.04 or Biomes.sample(x0, z0).a > 0.04:
		for i in _per * 2:
			if n >= _per:
				break
			var x := x0 + rng.randf() * CELL
			var z := z0 + rng.randf() * CELL
			var bs := Biomes.sample(x, z)
			# capim verde não nasce na areia (no máximo tufos secos e raros na borda do deserto)
			var dens := bs.a * (1.0 - smoothstep(0.15, 0.55, bs.r))
			if rng.randf() > dens * 1.4:
				continue
			var s := rng.randf_range(0.8, 1.5)
			var tint := rng.randf_range(0.85, 1.1)
			var dry := Biomes.sample(x, z).r
			mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(1.1, 1.7), s)),
				Vector3(x, height_at(x, z) - 0.04, z)))
			mm.set_instance_color(n, Color(tint * (1.0 + dry * 0.5), tint, tint * (0.9 - dry * 0.3)))
			n += 1
	mm.visible_instance_count = n
	return mmi
