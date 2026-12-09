class_name CineRigMod
extends SkeletonModifier3D
## Por cima da animação: abre a mandíbula (fala) e vira cabeça/pescoço para um ponto (olhar).
## O eixo "para frente" da cabeça é medido na pose de descanso (o rosto olha para +Z do modelo).

## 0..1: quanto a boca está aberta agora (quem fala controla).
var jaw_open := 0.0
## Ponto (global) para onde olhar e o peso (0 = só a animação).
var look_target := Vector3.ZERO
var look_weight := 0.0
## Ângulo máximo que a cabeça + pescoço viram (rad).
var max_turn := 1.05

var _jaw := -1
var _head := -1
var _neck := -1
var _head_fwd := Vector3.BACK
var _neck_fwd := Vector3.BACK
var _jaw_axis := Vector3.RIGHT
var _w := 0.0


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_jaw = sk.find_bone("jaw")
	_head = sk.find_bone("head")
	_neck = sk.find_bone("neck02")
	if _neck < 0:
		_neck = sk.find_bone("neck01")
	if _head >= 0:
		_head_fwd = (sk.get_bone_global_rest(_head).basis.inverse() * Vector3.BACK).normalized()
	if _neck >= 0:
		_neck_fwd = (sk.get_bone_global_rest(_neck).basis.inverse() * Vector3.BACK).normalized()
	if _jaw >= 0:
		# abrir = girar em volta do eixo lateral do modelo (X), visto no espaço do osso
		_jaw_axis = (sk.get_bone_global_rest(_jaw).basis.inverse() * Vector3.RIGHT).normalized()


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_w = lerpf(_w, look_weight, 0.12)
	if _w > 0.01 and _head >= 0:
		var tgt := sk.global_transform.affine_inverse() * look_target
		if _neck >= 0:
			_turn(sk, _neck, _neck_fwd, tgt, 0.4 * _w)
		_turn(sk, _head, _head_fwd, tgt, 0.75 * _w)
	if _jaw >= 0 and jaw_open > 0.002:
		var r := sk.get_bone_pose_rotation(_jaw)
		sk.set_bone_pose_rotation(_jaw, r * Quaternion(_jaw_axis, jaw_open * 0.3))


func _turn(sk: Skeleton3D, bone: int, fwd_local: Vector3, tgt: Vector3, w: float) -> void:
	var g := sk.get_bone_global_pose(bone)
	var fwd := (g.basis * fwd_local).normalized()
	var want := (tgt - g.origin).normalized()
	if want.length_squared() < 0.5:
		return
	var ang := fwd.angle_to(want)
	if ang < 0.001:
		return
	var axis := fwd.cross(want).normalized()
	if axis.length_squared() < 0.5:
		return
	var turn := Basis(axis, minf(ang, max_turn) * w)
	var ng := turn * g.basis
	var parent := sk.get_bone_parent(bone)
	var pb := sk.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	var local := (pb.inverse() * ng).orthonormalized()
	sk.set_bone_pose_rotation(bone, local.get_rotation_quaternion())
