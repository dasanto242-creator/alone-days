class_name CineActor
extends Node3D
## Ator das cenas: um modelo humano (pai, menino, Tomé, bandido, herói) que toca animações com
## mistura, anda até um ponto seguindo o chão, vira para alguém, olha (cabeça), fala (mandíbula
## sincronizada com as sílabas da fala), faz expressões (piscar, sorrir, dor...) e segura
## objetos nas mãos (arco, espada, tocha, lenha).
## O nó olha para -Z (como o jogador); o modelo dentro fica girado 180°.

const MODELS := {
	"villager": "res://assets/models/villager/villager.glb",
	"child": "res://assets/models/child/child.glb",
	"bandit": "res://assets/models/bandit/bandit.glb",
	"hero": "res://assets/models/survivor/survivor.glb",
}
## Animações que repetem.
const LOOPS := [&"idle", &"walk", &"run", &"sprint", &"sit_idle", &"sit_talk", &"sit_eat", &"sad_idle", &"crouch_idle",
	&"lie_idle", &"hold_bow", &"hold_sword", &"hold_item", &"stir_pot", &"warm_hands", &"carry_crate", &"talk_gesture",
	&"crouch_walk", &"sit_rest", &"idle_cold", &"idle_rain", &"horse_ride", &"ride", &"brush_horse", &"kneel_work",
	&"fish_idle", &"sit_ground", &"map_read", &"rub_hands", &"hold_melee", &"catch_breath"]

var model: Node3D
var anim: AnimationPlayer
var skel: Skeleton3D
var face: FaceExpressions
var rig: CineRigMod
var look: NpcLook
## Altura fixa do chão (NAN = segue o terreno por raio).
var floor_y := NAN
var walk_speed := 1.35

var _cur := &""
var _walk_to := Vector3.INF
var _walk_anim := &"walk"
var _stop_anim := &"idle"
var _yaw_to := NAN
var _talk: PackedFloat32Array = PackedFloat32Array()
var _talk_t := 0.0
var _talk_rate := 1.0
var _hands := {}


static func make(kind: String, look_seed := 0, region := "timber", child := false) -> CineActor:
	var a := CineActor.new()
	a.name = kind.capitalize()
	var path: String = MODELS.get(kind, MODELS["villager"])
	a.model = (load(path) as PackedScene).instantiate() as Node3D
	a.model.name = "Model"
	a.model.rotation.y = PI
	a.add_child(a.model)
	a.anim = a.model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	a.skel = a.model.find_child("Skeleton3D", true, false) as Skeleton3D
	if kind in ["villager", "bandit"]:
		borrow_anims(a.anim)
	for n: StringName in LOOPS:
		if a.anim.has_animation(n):
			a.anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	if look_seed != 0 and kind in ["villager", "child"]:
		a.look = NpcLook.apply(a.model, look_seed, region, child)
	for n in ["Backpack", "Holster", "Jacket", "Beanie"]:
		var m := a.model.find_child(n, true, false) as Node3D
		if m and (kind in ["child", "villager"] or (kind == "hero" and n in ["Backpack", "Holster"])):
			m.visible = false
	a.face = FaceExpressions.new()
	a.face.name = "Face"
	a.add_child(a.face)
	a.face.setup(a.model)
	if a.skel:
		a.rig = CineRigMod.new()
		a.rig.name = "CineRig"
		a.skel.add_child(a.rig)
		for g in a.model.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).extra_cull_margin = 1.0
	a.play(&"idle", 0.0)
	return a


## Moradores e bandidos foram exportados com menos animações que o herói (mesmo esqueleto, mesmos
## caminhos): pega emprestadas as que faltam (rachar lenha, ajoelhar, escovar cavalo, ler...).
static func borrow_anims(ap: AnimationPlayer) -> void:
	var lib := ap.get_animation_library(&"")
	if lib == null or lib.has_meta("borrowed"):
		return
	lib.set_meta("borrowed", true)
	var src := (load(MODELS["hero"]) as PackedScene).instantiate()
	var sap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for n in sap.get_animation_list():
		if not lib.has_animation(n):
			lib.add_animation(n, sap.get_animation(n))
	src.free()


## Toca a animação (mistura com a anterior). Devolve a duração (s) já com a velocidade.
func play(n: StringName, blend := 0.3, speed := 1.0) -> float:
	if not anim.has_animation(n):
		push_warning("CineActor: sem animação " + String(n))
		return 0.0
	anim.play(n, blend, speed)
	_cur = n
	return anim.get_animation(n).length / maxf(speed, 0.01)


## Toca uma vez e volta para `then` (se dado) quando acabar.
func play_then(n: StringName, then := &"idle", blend := 0.25, speed := 1.0) -> float:
	var d := play(n, blend, speed)
	if then != &"":
		var me := self
		get_tree().create_timer(maxf(d - 0.2, 0.05), false).timeout.connect(func() -> void:
			if is_instance_valid(me) and me._cur == n:
				me.play(then, 0.3))
	return d


func current() -> StringName:
	return _cur


## Anda até `to` (no chão) e para tocando `stop`.
func walk_to(to: Vector3, speed := 1.35, walk_anim := &"walk", stop := &"idle") -> void:
	_walk_to = to
	walk_speed = speed
	_walk_anim = walk_anim
	_stop_anim = stop
	play(walk_anim, 0.3, clampf(speed / (1.35 if walk_anim == &"walk" else 3.6), 0.6, 1.8))


func is_walking() -> bool:
	return _walk_to != Vector3.INF


## Tempo para chegar andando (s).
func eta(to: Vector3, speed := 1.35) -> float:
	return Vector2(to.x - global_position.x, to.z - global_position.z).length() / speed


func face_to(p: Vector3, instant := false) -> void:
	var d := p - global_position
	if Vector2(d.x, d.z).length() < 0.01:
		return
	var yaw := atan2(-d.x, -d.z)
	if instant:
		rotation.y = yaw
		_yaw_to = NAN
	else:
		_yaw_to = yaw


func place(p: Vector3, yaw: float) -> void:
	_walk_to = Vector3.INF
	global_position = p
	rotation.y = yaw
	_snap()


## Olhar (só a cabeça). target: Vector3 ou Node3D (olha para a cabeça dele). weight 0 para soltar.
func look_at_target(target: Variant, weight := 1.0) -> void:
	if rig == null:
		return
	rig.look_weight = weight
	if target is Node3D:
		set_meta("look_node", target)
	else:
		if has_meta("look_node"):
			remove_meta("look_node")
		if target is Vector3:
			rig.look_target = target


## Da cabeça para o quadril (deitado: ao longo do corpo).
func body_dir() -> Vector3:
	if skel:
		var i := skel.find_bone("spine05")
		if i < 0:
			i = 0
		var hip := skel.global_transform * skel.get_bone_global_pose(i).origin
		return (hip - head_pos()).normalized()
	return Vector3.DOWN


## Para onde o ator está virado (no chão, normalizado).
func facing() -> Vector3:
	var f := -global_basis.z
	f.y = 0.0
	return f.normalized()


func head_pos() -> Vector3:
	if skel:
		var i := skel.find_bone("head")
		if i >= 0:
			return skel.global_transform * skel.get_bone_global_pose(i).origin + Vector3.UP * 0.08
	return global_position + Vector3.UP * 1.65


## Fala: abre e fecha a boca no ritmo das sílabas do texto durante `dur` segundos.
func talk(text: String, dur: float) -> void:
	var env := PackedFloat32Array()
	var vowels := "aeiouáéíóúâêôãõà"
	var t := text.to_lower()
	for i in t.length():
		var c := t[i]
		if vowels.contains(c):
			env.append(0.55 + 0.45 * float((i * 7919) % 11) / 10.0)
		elif c == " ":
			env.append(0.08)
		elif c in [",", ".", "!", "?", "…", ";", ":"]:
			env.append(0.0)
			env.append(0.0)
		else:
			env.append(0.18)
	_talk = env
	_talk_t = 0.0
	_talk_rate = env.size() / maxf(dur, 0.3)


func express(n: StringName, amount := 1.0, hold := 0.8) -> void:
	if face:
		face.express(n, amount, hold)


func mood(n: StringName, amount: float) -> void:
	if face:
		face.set_base(n, amount)


## Põe um objeto num encaixe do modelo: "R"/"L" (mãos), "Hip_L", "Back_Bow", "Back_Pack",
## "Quiver" (os mesmos encaixes que as armas do jogador usam), com um ajuste local.
func hold(prop: Node3D, where := "R", offset := Transform3D()) -> void:
	drop(where)
	var sock_name: String = {"R": "Socket_Hand_R", "L": "Socket_Hand_L"}.get(where, "Socket_" + where)
	var sock := model.find_child(sock_name, true, false) as Node3D
	if sock == null:
		push_warning("CineActor: sem encaixe " + sock_name)
		return
	sock.add_child(prop)
	prop.transform = offset
	for g in prop.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hands[where] = prop


func held(where := "R") -> Node3D:
	var n: Variant = _hands.get(where)
	return n if n is Node3D and is_instance_valid(n) else null


func drop(where := "R") -> void:
	if _hands.has(where):
		var n: Node = _hands[where]
		if is_instance_valid(n):
			n.queue_free()
		_hands.erase(where)


func _snap() -> void:
	if not is_nan(floor_y):
		global_position.y = floor_y
		return
	if not is_inside_tree():
		return
	var from := global_position + Vector3.UP * 3.0
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 8.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		global_position.y = (hit.position as Vector3).y


func _process(delta: float) -> void:
	if _walk_to != Vector3.INF:
		var d := _walk_to - global_position
		d.y = 0.0
		var dist := d.length()
		if dist < 0.06:
			_walk_to = Vector3.INF
			play(_stop_anim, 0.35)
		else:
			var step := minf(walk_speed * delta, dist)
			global_position += d / dist * step
			_yaw_to = atan2(-d.x, -d.z)
			_snap()
	if not is_nan(_yaw_to):
		rotation.y = lerp_angle(rotation.y, _yaw_to, 1.0 - exp(-7.0 * delta))
		if absf(angle_difference(rotation.y, _yaw_to)) < 0.01:
			_yaw_to = NAN
	if rig:
		if has_meta("look_node"):
			var n: Node3D = get_meta("look_node")
			if is_instance_valid(n):
				rig.look_target = (n as CineActor).head_pos() if n is CineActor else n.global_position
		if not _talk.is_empty():
			_talk_t += delta * _talk_rate
			var i := int(_talk_t)
			var want := 0.0
			if i < _talk.size():
				want = _talk[i]
			else:
				_talk = PackedFloat32Array()
			rig.jaw_open = lerpf(rig.jaw_open, want, 1.0 - exp(-22.0 * delta))
		else:
			rig.jaw_open = lerpf(rig.jaw_open, 0.0, 1.0 - exp(-12.0 * delta))
