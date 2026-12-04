class_name SpringProp
extends Node3D
## Peça pendurada que balança com o movimento (bolsinha do cinto, cantil): um pêndulo com mola
## e amortecimento, preso num osso. Quando o corpo acelera, freia, pula ou gira, a peça fica para
## trás e volta balançando — movimento secundário de verdade, sem animação feita à mão.

var bone := -1
var offset := Vector3.ZERO
var stiffness := 38.0
var damping := 5.5
var _skel: Skeleton3D
var _body: Node3D
var _swing := Vector2.ZERO        # inclinação (frente/trás, lado)
var _swing_v := Vector2.ZERO
var _last := Vector3.ZERO
var _last_v := Vector3.ZERO
var _mesh: MeshInstance3D


static func attach(body: Node3D, skel: Skeleton3D, bone_name: String, off: Vector3, mesh_node: MeshInstance3D) -> SpringProp:
	var s := SpringProp.new()
	s.name = "Spring_" + mesh_node.name
	s._skel = skel
	s._body = body
	s.bone = skel.find_bone(bone_name)
	s.offset = off
	s._mesh = mesh_node
	body.add_child(s)
	s.add_child(mesh_node)
	mesh_node.position = Vector3(0, -0.07, 0)
	return s


func _ready() -> void:
	top_level = true


func _process(delta: float) -> void:
	if bone < 0 or not is_instance_valid(_skel) or delta <= 0.0:
		return
	# deitado a bolsinha ficaria atravessando o colchão: some enquanto deita/levanta
	if _body.has_method("current_pose"):
		var lying: bool = _body.current_pose() == &"lie_idle" or _body.current_use() in [&"lie_down", &"get_up"]
		visible = not lying
	var bx := _skel.global_transform * _skel.get_bone_global_pose(bone)
	var yaw := Basis(Vector3.UP, _body.global_rotation.y)
	var at := bx.origin + yaw * offset
	var v := (at - _last) / delta
	var acc := (v - _last_v) / delta
	_last = at
	_last_v = v
	if acc.length() > 80.0:
		acc = acc.normalized() * 80.0   # teletransporte/primeiro quadro: ignora
	# aceleração no referencial do corpo: a peça vai para o lado contrário
	var local := yaw.inverse() * acc
	var force := Vector2(local.z, -local.x) * 0.035
	_swing_v += (force - _swing * stiffness - _swing_v * damping) * delta
	_swing += _swing_v * delta
	_swing = _swing.limit_length(0.9)
	global_transform = Transform3D(yaw * Basis(Vector3.RIGHT, _swing.x) * Basis(Vector3.FORWARD, _swing.y), at)
