class_name HomeLife
extends Node3D
## Casa de família com interior de verdade. Os moradores dela:
##   ~19h  voltam para casa: abrem a porta, entram (a porta fecha atrás);
##         um mexe a panela no fogo, depois os pratos vão para a mesa;
##   ~19h30 sentam (puxando a cadeira), comem de verdade e conversam;
##   ~21h  levantam, vão para a cama, deitam e dormem (roncam de vez em quando);
##   ~6h   acordam, levantam da cama, saem pela porta e vão para o dia deles.
## O jogador pode entrar (a porta abre), ver tudo e até sentar na cadeira livre — mas a cama é
## deles. Pontos (locais): door_out/door_in (fora/dentro da porta), stove (fogão).

@export var family := ""
@export var seats: Array[NodePath] = []
@export var beds: Array[NodePath] = []
@export var door_path: NodePath
@export var door_out := Vector3.ZERO
@export var door_in := Vector3.ZERO
@export var stove := Vector3.ZERO
@export var stove_yaw := 0.0
## Pontos de passagem dentro de casa (contorna a mesa)
@export var nav := PackedVector3Array()

var _st := {}          # id -> estado de cada morador
var _members: Array = []
var _dinner_ready := false
var _dinner_day := -1


func _ready() -> void:
	add_to_group("home_lives")


func _hour() -> float:
	return WorldTime.instance.hour if WorldTime.instance else 12.0


func _w(p: Vector3) -> Vector3:
	return to_global(p)


## A noite é dela (das 19h às 6h) ou ela já está dentro de casa.
func wants(v: Villager) -> bool:
	var h := _hour()
	var st: Dictionary = _st.get(v.get_instance_id(), {})
	return h >= 19.0 or h < 6.0 or String(st.get("stage", "")) not in ["", "out"]


func _seat(i: int) -> Seat:
	return get_node_or_null(seats[i % seats.size()]) as Seat if not seats.is_empty() else null


func _bed(i: int) -> Bed:
	return get_node_or_null(beds[i % beds.size()]) as Bed if not beds.is_empty() else null


func _door() -> Node:
	return get_node_or_null(door_path)


func _go(v: Villager, st: Dictionary, target: Vector3) -> Vector3:
	var goal := target
	if not _clear(v.global_position, target, v):
		# caminho direto bate na mesa/cama: passa por um ponto de onde se vê os dois
		var best := INF
		for p in nav:
			var w := _w(p)
			var dd := w.distance_to(v.global_position) + w.distance_to(target)
			if dd < best and _clear(v.global_position, w, v) and _clear(w, target, v):
				best = dd
				goal = w
	var to := goal - v.global_position
	to.y = 0.0
	if to.length() < 0.1:
		return Vector3.ZERO
	return to.normalized() * (clampf(to.length() / 0.5, 0.35, 1.0) if goal == target else 1.0)


func _clear(a: Vector3, b: Vector3, v: Node3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a + Vector3.UP * 0.35, b + Vector3.UP * 0.35, 1)
	q.exclude = [(v as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _arrived(v: Villager, p: Vector3, r := 0.15) -> bool:
	var d := p - v.global_position
	d.y = 0.0
	return d.length() < r


## Abre a porta se estiver fechada (o morador encosta a mão e empurra) e fecha depois.
func _use_door(v: Villager) -> void:
	var d := _door()
	if d and not bool(d.get("is_open")):
		v.anim().play_action(&"talk_gesture")
		d.interact(v)
		get_tree().create_timer(2.6, false).timeout.connect(func() -> void:
			if is_instance_valid(d) and bool(d.get("is_open")):
				d.interact(v))


func tick(v: Villager, delta: float) -> Vector3:
	var id := v.get_instance_id()
	if v not in _members:
		_members.append(v)
	var idx := _members.find(v)
	var st: Dictionary = _st.get_or_add(id, {"stage": "out", "t": 0.0})
	var a := v.anim()
	var h := _hour()
	var night := h >= 21.0 or h < 6.0
	var day := h >= 6.0 and h < 19.0
	match String(st.stage):
		"out":
			if day:
				return Vector3.ZERO
			# hora de ir para casa: até a porta
			var p := _w(door_out)
			if _arrived(v, p, 0.4):
				_use_door(v)
				v.set_furniture_collision(false)
				st.stage = "enter"
			return _go(v, st, p)
		"enter":
			var p := _w(door_in)
			if _arrived(v, p, 0.3):
				st.stage = "cook" if (idx == 0 and not night) else ("bed" if night else "wait")
				st.t = 6.0
			return _go(v, st, p)
		"cook":
			var p := _w(stove)
			if not _arrived(v, p, 0.2):
				return _go(v, st, p)
			v.turn_toward_yaw(stove_yaw + global_rotation.y, delta, 5.0)
			if a.current_pose() != &"stir_pot":
				a.set_pose(&"stir_pot")
				a.set_tool(&"ladle")
			st.t -= delta
			if st.t <= 0.0 or h >= 19.6:
				a.set_pose(&"")
				a.set_tool(&"")
				_serve_dinner()
				st.stage = "to_table"
			return Vector3.ZERO
		"wait":
			if _dinner_ready or h >= 19.6:
				st.stage = "to_table"
			return Vector3.ZERO
		"to_table":
			var s := _seat(idx)
			if s == null or night:
				st.stage = "bed"
				return Vector3.ZERO
			var at := s.anchor_transform().origin
			if _arrived(v, at, 0.08):
				v.place_at(s.anchor_transform())
				st.t = a.play_use(&"sit_down")
				a.set_pose(&"sit_idle")
				s.begin_sit(v)
				st.stage = "sitting"
			return _go(v, st, at)
		"sitting":
			v.place_at(_seat(idx).anchor_transform())
			st.t -= delta
			if st.t <= 0.0:
				st.stage = "dinner"
				st.t = 1.0
			return Vector3.ZERO
		"dinner":
			var s2 := _seat(idx)
			v.place_at(s2.anchor_transform())
			st.t -= delta
			if night and not a.is_using():
				st.t = a.play_use(&"stand_up")
				a.set_pose(&"")
				s2.begin_stand()
				st.stage = "leave_table"
				return Vector3.ZERO
			if st.t <= 0.0 and not a.is_using():
				st.t = randf_range(4.0, 8.0)
				if s2.has_food() and randf() < 0.6:
					s2.eat_sequence(a, Callable())
				elif s2.has_drink() and randf() < 0.5:
					s2.drink_sequence(a, Callable())
				else:
					a.set_pose(&"sit_talk" if randf() < 0.6 else &"sit_rest")
			return Vector3.ZERO
		"leave_table":
			v.place_at(_seat(idx).anchor_transform())
			st.t -= delta
			if st.t <= 0.0:
				st.stage = "bed"
			return Vector3.ZERO
		"bed":
			var b := _bed(idx)
			if b == null:
				st.stage = "sleep"
				return Vector3.ZERO
			var at2 := b.anchor_transform().origin
			if _arrived(v, at2, 0.08):
				v.place_at(b.anchor_transform())
				b.occupant = v
				st.t = a.play_use(&"lie_down")
				a.set_pose(&"lie_idle")
				st.stage = "lying"
			return _go(v, st, at2)
		"lying", "sleep":
			var b2 := _bed(idx)
			if b2:
				v.place_at(b2.anchor_transform())
			st.t -= delta
			if st.t <= 0.0:
				st.t = randf_range(6.0, 14.0)
				var p := get_tree().get_first_node_in_group("player") as Node3D
				if p and p.global_position.distance_to(v.global_position) < 8.0 and randf() < 0.5:
					Sfx.play_3d(&"snore", v.global_position + Vector3.UP * 0.6, -4.0)
			if day:
				st.stage = "get_up"
				st.t = a.play_use(&"get_up")
				a.set_pose(&"")
				if b2:
					b2.occupant = null
			return Vector3.ZERO
		"get_up":
			var b3 := _bed(idx)
			if b3:
				v.place_at(b3.anchor_transform())
			st.t -= delta
			if st.t <= 0.0:
				st.stage = "exit"
			return Vector3.ZERO
		"exit":
			var p := _w(door_in)
			if _arrived(v, p, 0.3):
				_use_door(v)
				st.stage = "exit2"
			return _go(v, st, p)
		"exit2":
			var p := _w(door_out) + (_w(door_out) - _w(door_in)).normalized() * 1.0
			if _arrived(v, p, 0.4):
				st.stage = "out"
				v.set_furniture_collision(true)
				_dinner_ready = false
				for i in seats.size():
					var s3 := _seat(i)
					if s3:
						for dd in s3.collect_dirty():
							(dd as Node).queue_free()
			return _go(v, st, p)
	return Vector3.ZERO


## Comida na mesa: uma tigela e uma caneca para cada lugar.
func _serve_dinner() -> void:
	var day := WorldTime.instance.day if WorldTime.instance else 0
	if _dinner_day == day:
		_dinner_ready = true
		return
	_dinner_day = day
	_dinner_ready = true
	for i in seats.size():
		var s := _seat(i)
		if s == null:
			continue
		var bowl := Props.make("bowl_stew")
		get_parent().add_child(bowl)
		bowl.global_transform = s.plate_transform()
		s.serve(bowl, &"stew", 3)
		var mug := Props.make("mug_water")
		get_parent().add_child(mug)
		mug.global_transform = s.cup_transform()
		s.serve(mug, &"water_bottle", 2)


## Coloca o morador já dentro de casa (chegou à noite: está dormindo).
func place_sleeping(v: Villager) -> void:
	if v not in _members:
		_members.append(v)
	var idx := _members.find(v)
	var b := _bed(idx)
	if b == null:
		return
	_st[v.get_instance_id()] = {"stage": "lying", "t": 2.0}
	v.set_furniture_collision(false)
	v.place_at(b.anchor_transform())
	b.occupant = v
	v.anim().set_pose(&"lie_idle", true)
