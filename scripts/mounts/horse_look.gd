class_name HorseLook
extends SkeletonModifier3D
## Pescoço e cabeça do cavalo viram para um ponto (perigo, dono por perto), por cima da animação.

var target := Vector3.ZERO
var weight := 0.0
var _w := 0.0
var _bones: Array[int] = []
var _fwd: Array[Vector3] = []
const SHARE := [0.25, 0.3, 0.45]


func _ready() -> void:
	var sk := get_skeleton()
	for n in ["neck2", "neck3", "head"]:
		var i := sk.find_bone(n)
		_bones.append(i)
		# a cabeça do cavalo aponta para -Z no modelo
		_fwd.append((sk.get_bone_global_rest(i).basis.inverse() * Vector3.FORWARD).normalized() if i >= 0 else Vector3.FORWARD)


func blending() -> bool:
	return _w > 0.01


func _process_modification() -> void:
	_w = lerpf(_w, weight, 0.05)
	if _w < 0.01:
		return
	var sk := get_skeleton()
	var tgt := sk.global_transform.affine_inverse() * target
	for k in _bones.size():
		var b := _bones[k]
		if b < 0:
			continue
		var g := sk.get_bone_global_pose(b)
		var fwd := (g.basis * _fwd[k]).normalized()
		var want := (tgt - g.origin)
		want.y = clampf(want.y, -want.length() * 0.4, want.length() * 0.5)
		want = want.normalized()
		var ang := minf(fwd.angle_to(want), 1.1)
		var axis := fwd.cross(want)
		if ang < 0.01 or axis.length_squared() < 0.0001:
			continue
		var ng := Basis(axis.normalized(), ang * float(SHARE[k]) * _w) * g.basis
		var parent := sk.get_bone_parent(b)
		var pb := sk.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
		sk.set_bone_pose_rotation(b, (pb.inverse() * ng).orthonormalized().get_rotation_quaternion())
