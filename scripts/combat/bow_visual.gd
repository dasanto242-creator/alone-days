extends Node3D
## Corda e flecha do arco (o modelo só tem a madeira).
## A corda vai das duas pontas até o ponto de encaixe: em repouso fica reta; ao puxar segue a
## mão direita (limitada ao comprimento da flecha). Com `nocked`, a flecha aparece encaixada
## na corda, apontando para a empunhadura.

const TIP := Vector3(0.0, 0.71, 0.09)       # ponta de cima (a de baixo é o espelho em Y)
const REST := Vector3(0.0, 0.0, 0.09)       # corda parada
const MAX_DRAW := 0.74

## Mão que puxa a corda (null = corda em repouso).
var pull: Node3D = null
var nocked := false

var _upper: MeshInstance3D
var _lower: MeshInstance3D
var _arrow: Node3D
var _nock := REST


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.82, 0.7)
	mat.roughness = 0.8
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0016
	cyl.bottom_radius = 0.0016
	cyl.height = 1.0
	cyl.radial_segments = 4
	cyl.rings = 1
	cyl.material = mat
	for n in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = cyl
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if n == 0:
			_upper = mi
		else:
			_lower = mi
	_arrow = (load("res://assets/models/weapons/arrow.glb") as PackedScene).instantiate() as Node3D
	add_child(_arrow)
	for g in _arrow.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.visible = false
	_update(1.0)


func _process(delta: float) -> void:
	_update(delta)


func _update(delta: float) -> void:
	var target := REST
	if pull and is_instance_valid(pull):
		target = global_transform.affine_inverse() * pull.global_position
		target.x = clampf(target.x, -0.05, 0.05)
		target.y = clampf(target.y, -0.08, 0.08)
		target.z = clampf(target.z, REST.z, REST.z + MAX_DRAW)
	# ao soltar a corda volta num estalo (quase instantâneo); ao puxar segue a mão
	var k := 1.0 if pull == null else 1.0 - exp(-40.0 * delta)
	_nock = _nock.lerp(target, k)
	_segment(_upper, TIP, _nock)
	_segment(_lower, Vector3(TIP.x, -TIP.y, TIP.z), _nock)
	_arrow.visible = nocked
	if nocked:
		var dir := (Vector3(0, 0, -0.02) - _nock).normalized()
		_arrow.transform = Transform3D(_basis_y(dir), _nock)


func _segment(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var l := maxf(d.length(), 0.001)
	mi.transform = Transform3D(_basis_y(d / l) * Basis.from_scale(Vector3(1, l, 1)), (a + b) * 0.5)


static func _basis_y(y: Vector3) -> Basis:
	var x := Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var z := x.cross(y).normalized()
	x = y.cross(z).normalized()
	return Basis(x, y, z)


## Ponto de onde a flecha sai (no mundo) — a corda/empunhadura.
func launch_point() -> Vector3:
	return global_transform * Vector3(0, 0.0, -0.03)
