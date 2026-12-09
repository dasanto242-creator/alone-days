class_name FootPlanter
extends SkeletonModifier3D
## Pés no chão de verdade (cinemática inversa nas pernas).
##
## A animação foi feita num chão plano. Em ladeira, escada, pedra ou duna, um pé ficava
## flutuando e o outro entrando no chão. Este modificador roda depois da animação: procura o
## chão embaixo de cada pé, abaixa o quadril o quanto o pé mais baixo precisa e manda a perna
## (TwoBoneIK3D: coxa -> canela -> pé) até o ponto certo, com o pé deitado na inclinação do chão.
## Liga e desliga suave (pulo, queda, montaria, golpes e corrida muito rápida = desligado).

const FEET := ["foot.L", "foot.R"]
const THIGHS := ["upperleg01.L", "upperleg01.R"]
const KNEES := ["lowerleg01.L", "lowerleg01.R"]
const MAX_UP := 0.42       # o pé sobe no máximo isto (degrau)
const MAX_DOWN := 0.28     # e o quadril desce no máximo isto

var weight_target := 0.0
## Escada sob o personagem (StairZone) e a inclinação que a animação atual já traz (escada):
## cada pé vai para o topo do degrau dele, não para a rampa invisível de colisão.
var stair: StairZone
var anim_slope := 0.0
var ground_normal := Vector3.UP     # inclinação média do chão sob os pés
var _w := 0.0
var _ik: TwoBoneIK3D
var _targets: Array[Node3D] = []
var _poles: Array[Node3D] = []
var _feet: Array[int] = []
var _thighs: Array[int] = []
var _knees: Array[int] = []
var forward_node: Node3D        # nó cuja frente (-Z) é a frente do personagem
var _root := -1
var _hip := 0.0
var _off := [0.0, 0.0]
var _ready_ok := false
var _last_us := 0


static func attach(skel: Skeleton3D, forward: Node3D = null) -> FootPlanter:
	var fp := FootPlanter.new()
	fp.forward_node = forward
	fp.name = "FootPlanter"
	skel.add_child(fp)
	fp._setup(skel)
	return fp


func _setup(skel: Skeleton3D) -> void:
	_root = skel.find_bone("root")
	for f in FEET:
		_feet.append(skel.find_bone(f))
	for i in 2:
		_thighs.append(skel.find_bone(THIGHS[i]))
		_knees.append(skel.find_bone(KNEES[i]))
	if _root < 0 or _feet.has(-1):
		return
	_ik = TwoBoneIK3D.new()
	_ik.name = "LegIK"
	skel.add_child(_ik)
	_ik.setting_count = 2
	for i in 2:
		var t := Node3D.new()
		t.name = "FootTarget%d" % i
		var p := Node3D.new()
		p.name = "KneePole%d" % i
		add_child(t)
		add_child(p)
		t.top_level = true
		p.top_level = true
		_targets.append(t)
		_poles.append(p)
		_ik.set_root_bone_name(i, THIGHS[i])
		_ik.set_middle_bone_name(i, KNEES[i])
		_ik.set_end_bone_name(i, FEET[i])
		_ik.set_target_node(i, _ik.get_path_to(t))
		_ik.set_pole_node(i, _ik.get_path_to(p))
	_ik.influence = 0.0
	_ready_ok = true


func _process_modification() -> void:
	if not _ready_ok:
		return
	var now := Time.get_ticks_usec()
	var dt := clampf((now - _last_us) / 1000000.0, 0.0, 0.1) if _last_us > 0 else 0.016
	_last_us = now
	_w = move_toward(_w, weight_target, dt * 5.0)
	_ik.influence = _w
	if _w <= 0.001:
		_hip = 0.0
		return
	var skel := get_skeleton()
	var xf := skel.global_transform
	var up := xf.basis.y.normalized()
	var base_y := xf.origin.y                 # sola do personagem (origem do modelo)
	var space := skel.get_world_3d().direct_space_state
	var offs := [0.0, 0.0]
	var normals := [Vector3.UP, Vector3.UP]
	var gpos: Array[Vector3] = []
	var fwd0 := (-forward_node.global_basis.z if forward_node else -xf.basis.z)
	fwd0.y = 0.0
	fwd0 = fwd0.normalized()
	for i in 2:
		var fx := xf * skel.get_bone_global_pose(_feet[i])
		gpos.append(fx.origin)
		var lift := fx.origin.y - base_y     # o quanto a animação levanta o pé
		if stair and is_instance_valid(stair):
			# a animação de escada já sobe o pé da frente: tira essa parte e usa o degrau de verdade
			lift -= anim_slope * (fx.origin - xf.origin).dot(fwd0)
			var top := stair.step_top(fx.origin)
			if not is_nan(top):
				offs[i] = clampf(top + lift - fx.origin.y, -MAX_DOWN - 0.1, MAX_UP)
				continue
		var q := PhysicsRayQueryParameters3D.create(fx.origin + Vector3.UP * (0.55 - lift), fx.origin + Vector3.DOWN * (MAX_DOWN + 0.5), 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var want := (hit.position as Vector3).y + lift
		offs[i] = clampf(want - fx.origin.y, -MAX_DOWN - 0.1, MAX_UP)
		var n: Vector3 = hit.normal
		normals[i] = n if n.y > 0.55 else Vector3.UP
	for i in 2:
		_off[i] = lerpf(_off[i], offs[i], 1.0 - exp(-dt * 18.0))
	ground_normal = ground_normal.lerp(((normals[0] as Vector3) + (normals[1] as Vector3)).normalized(), 1.0 - exp(-dt * 6.0))
	# quadril desce o que o pé mais baixo precisar (o outro dobra o joelho)
	var hip_target := clampf(minf(minf(_off[0], _off[1]), 0.0), -MAX_DOWN, 0.0)
	_hip = lerpf(_hip, hip_target, 1.0 - exp(-dt * 12.0))
	var rp := skel.get_bone_pose_position(_root)
	var local_down := (xf.basis.inverse() * Vector3(0, _hip * _w, 0))
	skel.set_bone_pose_position(_root, rp + local_down)
	# frente do personagem: vem do nó que gira o corpo (o esqueleto do modelo está virado 180°
	# dentro dele, então o -Z do esqueleto aponta para TRÁS — era isso que fazia o joelho dobrar
	# ao contrário e a perna sair torta)
	var fwd := (-forward_node.global_basis.z if forward_node else -xf.basis.z).normalized()
	for i in 2:
		var fx := xf * skel.get_bone_global_pose(_feet[i])   # já com o quadril abaixado
		var target := Vector3(gpos[i].x, gpos[i].y + _off[i], gpos[i].z)
		var tilt := Quaternion(up, (normals[i] as Vector3).normalized())
		_targets[i].global_transform = Transform3D(Basis(tilt) * fx.basis, target)
		# o joelho continua dobrando para o mesmo lado da animação: o polo fica na direção em que
		# a animação já dobra o joelho (só usa a frente do corpo se a perna estiver esticada)
		var hip := (xf * skel.get_bone_global_pose(_thighs[i])).origin
		var knee := (xf * skel.get_bone_global_pose(_knees[i])).origin
		var bend := knee - (hip + fx.origin) * 0.5
		var dir := bend.normalized() if bend.length() > 0.025 else fwd
		if dir.dot(fwd) < 0.0:
			dir = (dir - fwd * dir.dot(fwd) * 2.0).normalized()   # nunca para trás
		_poles[i].global_position = knee + dir * 0.6
