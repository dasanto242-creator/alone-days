class_name TavernService
extends Node3D
## O atendimento da taverna, de ponta a ponta:
##   1. alguém senta (jogador ou freguês) -> o garçom percebe (olha), vai até a mesa;
##   2. anota o pedido (tabuinha na mão) e mostra o cardápio ao jogador (ou o freguês escolhe);
##   3. vai ao fogão (mexe o caldeirão com a concha) e/ou ao balcão (enche a caneca na jarra);
##   4. pega a bandeja com os pedidos EM CIMA dela e leva até a mesa;
##   5. põe cada copo/prato no lugar certo da mesa (é o mesmo objeto que a pessoa pega e bebe);
##   6. depois recolhe a louça suja, passa o pano na mesa e volta para o balcão.
## Fregueses: chegam pela porta no horário deles, puxam a cadeira, sentam, conversam, jogam
## cartas, bebem de verdade o que o garçom trouxe, riem, brindam; tarde da noite alguns dormem
## debruçados; no fim vão embora. Quanto mais tarde, mais gente (até a meia-noite).
## Os pontos (balcão, fogão, corredor, porta) vêm de tools/world_places.gd (locais).

const PORTIONS := 3
const WAITER_SPEED := 1.45

@export var town := ""
@export var seats: Array[NodePath] = []
@export var counter_point := Vector3.ZERO
@export var counter_yaw := 0.0
@export var kitchen_point := Vector3.ZERO
@export var kitchen_yaw := 0.0
@export var waiter_home := Vector3.ZERO
@export var waiter_yaw := 0.0
@export var door_point := Vector3.ZERO
@export var aisle := PackedVector3Array()
@export var menu: Array[StringName] = [&"ale", &"soda_can", &"stew", &"meat_pie", &"bread", &"coffee", &"water_bottle"]

var _seats: Array[Seat] = []
var _tasks: Array = []               # [{kind, seat, who, items}]
var _cur := {}                        # tarefa atual do garçom
var _waiter: Villager
var _npc := {}                        # id do morador -> estado (fregueses)
var _idle_t := 4.0
var _player_menu_open := false


func _ready() -> void:
	add_to_group("tavern_services")
	for p in seats:
		var s := get_node_or_null(p) as Seat
		if s:
			_seats.append(s)


static func nearest(tree: SceneTree, p: Vector3, max_d := 30.0) -> TavernService:
	var best: TavernService = null
	var bd := max_d
	for n in tree.get_nodes_in_group("tavern_services"):
		var d := (n as Node3D).global_position.distance_to(p)
		if d < bd:
			bd = d
			best = n as TavernService
	return best


func all_seats() -> Array[Seat]:
	return _seats


func has_waiter() -> bool:
	return _waiter != null and is_instance_valid(_waiter) and not _waiter.is_dead()


func busy_with(seat: Seat) -> bool:
	if not _cur.is_empty() and _cur.seat == seat:
		return true
	for t: Dictionary in _tasks:
		if t.seat == seat:
			return true
	return false


# ---------------------------------------------------------------- pedidos

## Alguém sentou e não tem nada na mesa: o garçom vai até lá (depois de "perceber").
func customer_seated(seat: Seat, who: Node3D) -> void:
	if busy_with(seat) or seat.has_drink() or seat.has_food():
		return
	var t := {"kind": "order", "seat": seat, "who": who, "delay": randf_range(1.5, 3.5)}
	# o forasteiro (jogador) é atendido antes dos fregueses de sempre
	if who is PlayerController:
		_tasks.push_front(t)
	else:
		_tasks.append(t)


func call_waiter(seat: Seat, who: Node3D) -> bool:
	if busy_with(seat):
		Events.notify.emit("O garçom já vem.")
		return false
	if not has_waiter():
		Events.notify.emit("Não tem ninguém servindo agora.")
		return false
	_tasks.push_front({"kind": "order", "seat": seat, "who": who, "delay": 0.3})
	return true


func _menu_options(seat: Seat, who: Node3D) -> Array:
	var inv: Inventory = who.get("inventory")
	var coins := inv.count_of(&"coin") if inv else 0
	var opts: Array = []
	for id in menu:
		var d := Items.get_item(id)
		if d == null:
			continue
		var price := maxi(d.price, 1)
		opts.append({"text": "%s — %d moedas" % [d.display_name, price], "cb": _ordered.bind(seat, who, id),
			"disabled": coins < price})
	opts.append({"text": "Nada por enquanto", "cb": _ordered.bind(seat, who, &"")})
	return opts


func _ordered(seat: Seat, who: Node3D, id: StringName) -> void:
	_player_menu_open = false
	if _cur.is_empty() or _cur.seat != seat:
		return
	if id == &"":
		_say("Quando quiser, é só chamar.")
		_cur.stage = "back"
		_cur.items = []
		return
	var d := Items.get_item(id)
	var inv: Inventory = who.get("inventory")
	if inv == null or inv.count_of(&"coin") < d.price:
		_say("Sem moedas, sem pedido, amigo.")
		_cur.stage = "back"
		return
	inv.consume(&"coin", maxi(d.price, 1))
	Sfx.play_3d(&"coin", seat.global_position + Vector3.UP, -8.0)
	_cur.items = [id]
	_say(["Já trago!", "É pra já.", "Sai num instante.", "Boa escolha."].pick_random())
	_cur.stage = "confirm"
	_cur.t = 0.9
	if _waiter:
		_waiter.anim().play_action(&"talk_gesture")


func _npc_choice() -> Array:
	var items: Array = [[&"ale", &"soda_can", &"ale", &"water_bottle"].pick_random()]
	if randf() < 0.45:
		items.append([&"stew", &"bread", &"meat_pie", &"cheese"].pick_random())
	return items


# ---------------------------------------------------------------- cérebro do garçom

func register_waiter(v: Villager) -> void:
	_waiter = v


func _say(line: String) -> void:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p and _waiter and p.global_position.distance_to(_waiter.global_position) < 12.0:
		Events.notify.emit("\"%s\"" % line)


func _w(p: Vector3) -> Vector3:
	return to_global(p)


## Anda pelo corredor (pontos do corredor quando o caminho direto bate em mesa/cadeira).
func _walk(v: Villager, st: Dictionary, target: Vector3) -> Vector3:
	if not st.has("path") or st.get("goal", Vector3.INF).distance_to(target) > 0.05:
		st.goal = target
		st.path = _plan(v.global_position, target, v)
		st.stuck_t = 0.0
		st.tries = 0
	# empacou (cadeira, alguém no caminho): refaz pelo corredor; se ainda assim, pula o ponto
	var moved: float = v.global_position.distance_to(st.get("last_pos", v.global_position))
	st.last_pos = v.global_position
	st.stuck_t = (float(st.get("stuck_t", 0.0)) + get_physics_process_delta_time()) if moved < 0.004 else 0.0
	if float(st.stuck_t) > 0.8 and not (st.path as Array).is_empty():
		st.stuck_t = 0.0
		st.tries = int(st.get("tries", 0)) + 1
		if int(st.tries) == 1:
			st.path = _plan(v.global_position, target, v, true)
		elif (st.path as Array).size() > 1:
			(st.path as Array).pop_front()
		else:
			v.set_furniture_collision(false)   # último recurso: passa rente às cadeiras
			if int(st.tries) >= 3:
				# alguém parado no caminho (freguês em pé): pede licença e passa por ele
				if not v.has_meta("squeezing"):
					v.set_meta("squeezing", v.collision_mask)
				v.collision_mask &= ~64

	var path: Array = st.path
	var off := target - v.global_position
	off.y = 0.0
	if path.is_empty() and off.length() > 0.35:
		path = _plan(v.global_position, target, v, int(st.get("tries", 0)) > 0)   # foi empurrado: refaz
		st.path = path
	if path.is_empty() and v.has_meta("squeezing"):
		v.collision_mask = int(v.get_meta("squeezing"))
		v.remove_meta("squeezing")
	while not path.is_empty():
		var nxt: Vector3 = path[0]
		var tt := nxt - v.global_position
		tt.y = 0.0
		var last := path.size() == 1
		if tt.length() < (0.12 if last else 0.45):
			path.pop_front()
			continue
		if int(st.get("tries", 0)) >= 6 and off_len(target, v) < 5.0:
			# preso num canto de mesa a um passo do destino: escorrega rente até lá (só o último passo)
			v.global_position += tt.normalized() * minf(0.9 * get_physics_process_delta_time(), tt.length())
		return tt.normalized() * (clampf(tt.length() / 0.5, 0.35, 1.0) if last else 1.0)
	return Vector3.ZERO


func off_len(target: Vector3, v: Node3D) -> float:
	return Vector2(target.x - v.global_position.x, target.z - v.global_position.z).length()


func _plan(from: Vector3, to: Vector3, v: Node3D, force_aisle := false) -> Array:
	if aisle.is_empty() or (not force_aisle and _clear(from, to, v)):
		return [to]
	_build_graph(v)
	# entra no corredor pelo ponto visível mais perto e sai pelo ponto visível mais perto do destino
	var a := _nearest_visible(from, v)
	var b := _nearest_visible(to, v)
	if a < 0 or b < 0:
		return [to]
	# Dijkstra pequeno (uns 15 pontos)
	var n := aisle.size()
	var dist := PackedFloat32Array()
	var prev := PackedInt32Array()
	var done := PackedByteArray()
	dist.resize(n)
	prev.resize(n)
	done.resize(n)
	for i in n:
		dist[i] = INF
		prev[i] = -1
	dist[a] = 0.0
	for _k in n:
		var u := -1
		for i in n:
			if done[i] == 0 and dist[i] < INF and (u < 0 or dist[i] < dist[u]):
				u = i
		if u < 0 or u == b:
			break
		done[u] = 1
		for e: Vector2 in _graph[u]:
			var j := int(e.x)
			if dist[u] + e.y < dist[j]:
				dist[j] = dist[u] + e.y
				prev[j] = u
	var out: Array = [to]
	var c := b
	while c >= 0:
		out.push_front(_w(aisle[c]))
		c = prev[c]
	return out


var _graph: Array = []


func _build_graph(v: Node3D) -> void:
	if not _graph.is_empty():
		return
	for i in aisle.size():
		var edges: Array = []
		for j in aisle.size():
			if i != j and _clear(_w(aisle[i]), _w(aisle[j]), v):
				edges.append(Vector2(j, aisle[i].distance_to(aisle[j])))
		_graph.append(edges)


func _nearest_visible(p: Vector3, v: Node3D) -> int:
	var best := -1
	var bd := INF
	for i in aisle.size():
		var q := _w(aisle[i])
		var d := q.distance_to(p)
		if d < bd and _clear(p, q, v):
			bd = d
			best = i
	if best < 0:
		for i in aisle.size():
			var d := _w(aisle[i]).distance_to(p)
			if d < bd:
				bd = d
				best = i
	return best


var _probe_shape: SphereShape3D


## Caminho livre para alguém do tamanho de uma pessoa (esfera na altura das mesas/cadeiras).
func _clear(a: Vector3, b: Vector3, v: Node3D) -> bool:
	if _probe_shape == null:
		_probe_shape = SphereShape3D.new()
		_probe_shape.radius = 0.26
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _probe_shape
	q.collision_mask = 1 | 128
	q.transform = Transform3D(Basis(), a + Vector3.UP * 0.55)
	var d := b - a
	d.y = 0.0
	q.motion = d
	if v is CollisionObject3D:
		q.exclude = [(v as CollisionObject3D).get_rid()]
	var space := get_world_3d().direct_space_state
	if not space.intersect_shape(q, 1).is_empty():
		return true   # já encostado em algo no começo: não conta como bloqueio do trajeto
	var r := space.cast_motion(q)
	return r.size() == 0 or r[0] >= 0.999


func _arrived(v: Villager, p: Vector3, r := 0.16) -> bool:
	var d := p - v.global_position
	d.y = 0.0
	return d.length() < r


func waiter_tick(v: Villager, delta: float) -> Vector3:
	_waiter = v
	var a := v.anim()
	if not _cur.has("seat"):
		_cur = {}
	# o tempo de "perceber" corre para todos, mesmo com o garçom ocupado
	for t: Dictionary in _tasks:
		t.delay = float(t.get("delay", 0.0)) - delta
	if _cur.is_empty():
		# próxima tarefa: o jogador primeiro, depois pedidos na ordem, limpeza depois
		var pick := -1
		for i in _tasks.size():
			var t: Dictionary = _tasks[i]
			if t.delay <= 0.0 and is_instance_valid(t.seat):
				if t.get("who") is PlayerController:
					pick = i
					break
				if pick < 0:
					pick = i
		if pick >= 0:
			_cur = _tasks[pick]
			_tasks.remove_at(pick)
			_cur.stage = "notice"
			_cur.t = 0.9
		if _cur.is_empty():
			return _idle(v, delta)
	var seat: Seat = _cur.seat
	if not is_instance_valid(seat):
		_finish(v)
		return Vector3.ZERO
	var who: Node3D = _cur.get("who")
	match _cur.stage:
		"notice":
			# percebe quem chegou: para o que fazia e olha
			a.set_pose(&"")
			a.set_tool(&"")
			if who and is_instance_valid(who):
				a.look_at_point(who.global_position + Vector3.UP * 1.3)
				v.turn_toward(who.global_position, delta, 4.0)
			_cur.t -= delta
			if _cur.t <= 0.0:
				_cur.stage = "go_order" if _cur.kind == "order" else "go_clean"
			return Vector3.ZERO
		"go_order":
			if _cur.kind == "order" and (who == null or not is_instance_valid(who) or seat.occupant != who):
				_finish(v)
				return Vector3.ZERO
			var sp := seat.serve_point()
			if _arrived(v, sp):
				_cur.stage = "take_order"
				_cur.t = a.play_use(&"waiter_order")
				a.set_tool(&"slate")
				_say(["Boa noite! O que vai ser?", "Bem-vindo! O que posso trazer?", "Pois não?"].pick_random() \
					if (WorldTime.instance and WorldTime.instance.hour >= 18.0) else
					["Bom dia! O que vai querer?", "Bem-vindo! O que posso trazer?", "Pois não?"].pick_random())
				if who is PlayerController:
					_player_menu_open = true
					ChoicePanel.show_choices("Cardápio da taverna", _menu_options(seat, who), true)
				else:
					_cur.items = _npc_choice()
			return _walk(v, _cur, sp)
		"take_order":
			v.turn_toward(seat.global_position, delta, 5.0)
			if who:
				a.look_at_point(who.global_position + Vector3.UP * 1.25)
			_cur.t -= delta
			if who is PlayerController:
				# espera o jogador escolher (se ele levantar, desiste)
				if seat.occupant != who:
					ChoicePanel.close()
					_player_menu_open = false
					_finish(v)
				elif _cur.t < -40.0:
					ChoicePanel.close()
					_ordered(seat, who, &"")
				return Vector3.ZERO
			if _cur.t <= 0.0:
				_cur.stage = "confirm"
				_cur.t = 0.4
			return Vector3.ZERO
		"confirm":
			_cur.t -= delta
			if _cur.t <= 0.0:
				a.set_tool(&"")
				seat.order_pending = true
				var food := false
				for id in _cur.items:
					food = food or not Props.is_drink(id)
				_cur.stage = "go_kitchen" if food else "go_counter"
			return Vector3.ZERO
		"go_kitchen":
			var kp := _w(kitchen_point)
			if _arrived(v, kp):
				_cur.stage = "cook"
				_cur.t = 3.6
				a.set_pose(&"stir_pot")
				a.set_tool(&"ladle")
			return _walk(v, _cur, kp)
		"cook":
			v.turn_toward_yaw(kitchen_yaw + global_rotation.y, delta, 6.0)
			_cur.t -= delta
			if _cur.t <= 0.0:
				a.set_pose(&"")
				a.set_tool(&"")
				var drink := false
				for id in _cur.items:
					drink = drink or Props.is_drink(id)
				_cur.stage = "go_counter" if drink else "load"
			return Vector3.ZERO
		"go_counter":
			var cp := _w(counter_point)
			if _arrived(v, cp):
				_cur.stage = "pour"
				_cur.t = a.play_use(&"pour_drink")
				a.set_tool(&"jug")
				_cur.mug = Props.make("mug")
				var lh := a.hand_socket("L")
				if lh:
					lh.add_child(_cur.mug)
					(_cur.mug as Node3D).position = Vector3(0, 0.02, -0.03)
				get_tree().create_timer(0.8, false).timeout.connect(func() -> void:
					Sfx.play_3d(&"pour", v.global_position + Vector3.UP * 1.1, -8.0))
			return _walk(v, _cur, cp)
		"pour":
			v.turn_toward_yaw(counter_yaw + global_rotation.y, delta, 6.0)
			_cur.t -= delta
			if _cur.t <= 0.0:
				a.set_tool(&"")
				if _cur.has("mug") and is_instance_valid(_cur.mug):
					(_cur.mug as Node).queue_free()
				_cur.stage = "load"
			return Vector3.ZERO
		"load":
			# pratos e copos em cima da bandeja (são esses mesmos objetos que vão para a mesa)
			a.set_carry_pose(&"hold_tray")
			a.set_tool(&"tray")
			var tray := a.tool_node()
			var dishes: Array = []
			var k := 0
			for id in _cur.items:
				var d := Props.make(Props.dish_for(id))
				d.set_meta("portions_total", PORTIONS)
				tray.add_child(d)
				d.position = Vector3(-0.1 + k * 0.2, 0.012, 0.0)
				dishes.append([d, id])
				k += 1
			_cur.dishes = dishes
			_cur.stage = "deliver"
			return Vector3.ZERO
		"deliver":
			if seat.occupant == null or (who and seat.occupant != who):
				# o freguês foi embora: volta com a bandeja
				_cur.stage = "back"
				return Vector3.ZERO
			var sp := seat.serve_point()
			if _arrived(v, sp):
				_cur.stage = "place"
				_cur.t = a.play_use(&"place_on_table")
				get_tree().create_timer(0.85, false).timeout.connect(_put_on_table.bind(seat))
			return _walk(v, _cur, sp)
		"place":
			v.turn_toward(seat.cup_transform().origin, delta, 6.0)
			_cur.t -= delta
			if _cur.t <= 0.0:
				_say(["Aproveite!", "Bom proveito.", "Qualquer coisa, me chame."].pick_random())
				_cur.stage = "back"
			return Vector3.ZERO
		"go_clean":
			var sp2 := seat.serve_point()
			if not seat.is_dirty():
				_finish(v)
				return Vector3.ZERO
			if _arrived(v, sp2):
				_cur.stage = "wipe"
				_cur.t = 3.2 if seat.occupant == null else 0.6
				a.set_pose(&"wipe_table" if seat.occupant == null else &"")
				a.set_tool(&"rag" if seat.occupant == null else &"")
				if seat.occupant == null:
					Sfx.play_3d(&"sweep", seat.table_world() + Vector3.UP * 0.8, -12.0)
			return _walk(v, _cur, sp2)
		"wipe":
			v.turn_toward(seat.table_world(), delta, 5.0)
			_cur.t -= delta
			if _cur.t <= 0.0:
				a.set_pose(&"")
				a.set_tool(&"")
				var dirty := seat.collect_dirty()
				a.play_use(&"pickup")
				a.set_carry_pose(&"hold_tray")
				a.set_tool(&"tray")
				var k := 0
				for d: Node3D in dirty:
					d.reparent(a.tool_node(), false)
					d.transform = Transform3D(Basis(), Vector3(-0.1 + k * 0.2, 0.012, 0))
					k += 1
				_cur.stage = "back"
			return Vector3.ZERO
		"back":
			var cp2 := _w(counter_point)
			if _arrived(v, cp2, 0.3):
				a.set_carry_pose(&"")
				a.set_tool(&"")
				a.play_use(&"pickup")
				_finish(v)
				return Vector3.ZERO
			return _walk(v, _cur, cp2)
	return Vector3.ZERO


func _put_on_table(seat: Seat) -> void:
	if _cur.is_empty() or not _cur.has("dishes") or not is_instance_valid(seat):
		return
	for pair in _cur.dishes:
		var d: Node3D = pair[0]
		if is_instance_valid(d):
			seat.serve(d, pair[1], PORTIONS)
			d.set_meta("portions_total", PORTIONS)
			Sfx.play_3d(&"mug_down" if Props.is_drink(pair[1]) else &"plate_down", d.global_position, -8.0)
	_cur.dishes = []


func _finish(v: Villager) -> void:
	_cur = {}
	_idle_t = randf_range(2.0, 5.0)
	var a := v.anim()
	a.set_pose(&"")
	a.set_tool(&"")
	a.set_carry_pose(&"")


## Sem pedido: espera perto do balcão olhando o salão, conversa com o taverneiro, passa o pano
## nas mesas sujas e varre o chão de manhã.
func _idle(v: Villager, delta: float) -> Vector3:
	var a := v.anim()
	_idle_t -= delta
	var st: Dictionary = _npc.get_or_add(v.get_instance_id(), {})
	var goal: Vector3 = st.get("idle_goal", _w(waiter_home))
	if _idle_t <= 0.0:
		_idle_t = randf_range(8.0, 16.0)
		a.set_pose(&"")
		a.set_tool(&"")
		# mesa suja e livre? limpa
		for s in _seats:
			if s.is_dirty() and s.occupant == null and not busy_with(s):
				_tasks.append({"kind": "clean", "seat": s, "who": null, "delay": 0.0})
				return Vector3.ZERO
		var h := WorldTime.instance.hour if WorldTime.instance else 12.0
		if h >= 7.0 and h < 11.0 and randf() < 0.5:
			# varre um canto do salão
			goal = _w(aisle[randi() % aisle.size()]) if not aisle.is_empty() else _w(waiter_home)
			st.sweep = true
		else:
			goal = _w(waiter_home)
			st.sweep = false
			if randf() < 0.4:
				a.play_action(&"talk_gesture")
		st.idle_goal = goal
		st.erase("path")
	# mesas com louça suja e alguém ainda sentado: recolhe quando passar
	for s in _seats:
		if s.is_dirty() and not busy_with(s) and s.occupant != null and not s.has_drink() and not s.has_food():
			_tasks.append({"kind": "clean", "seat": s, "who": s.occupant, "delay": 2.0})
			break
	if _arrived(v, goal, 0.3):
		if st.get("sweep", false):
			if a.current_pose() != &"sweep":
				a.set_pose(&"sweep")
				a.set_tool(&"broom")
		else:
			v.turn_toward_yaw(waiter_yaw + global_rotation.y, delta, 3.0)
		return Vector3.ZERO
	if a.current_pose() != &"":
		a.set_pose(&"")
		a.set_tool(&"")
	return _walk(v, st, goal)


# ---------------------------------------------------------------- fregueses

## Horário de cada freguês (pela semente): uns chegam no almoço, outros à noite.
func patron_hours(v: Villager) -> Vector2:
	if v.has_meta("hours"):
		return v.get_meta("hours")
	var k := absi(v.look_seed) % 4
	return [Vector2(11.5, 15.0), Vector2(17.0, 23.5), Vector2(18.5, 25.0), Vector2(19.5, 26.5)][k]


func patron_present(v: Villager) -> bool:
	var h := WorldTime.instance.hour if WorldTime.instance else 20.0
	var hr := patron_hours(v)
	return (h >= hr.x and h < hr.y) or (h + 24.0 >= hr.x and h + 24.0 < hr.y)


func patron_tick(v: Villager, delta: float) -> Vector3:
	var a := v.anim()
	var id := v.get_instance_id()
	var st: Dictionary = _npc.get_or_add(id, {"stage": "enter", "t": 0.0})
	var seat: Seat = st.get("seat")
	match st.stage:
		"enter":
			# acha uma cadeira livre (de preferência numa mesa onde já tem gente: conversar)
			var best: Seat = null
			var score := -INF
			for s in _seats:
				if not s.is_free(v):
					continue
				var sc := randf()
				for o in _seats:
					if o != s and o.occupant != null and o.table_world().distance_to(s.table_world()) < 0.2:
						sc += 1.0
				if sc > score:
					score = sc
					best = s
			if best == null:
				# lotado: fica em pé perto do balcão bebendo
				st.stage = "stand"
				return Vector3.ZERO
			best.reserved_by = v
			st.seat = best
			st.stage = "approach"
			return Vector3.ZERO
		"approach":
			if not patron_present(v):
				seat.reserved_by = null
				st.stage = "leave"
				return Vector3.ZERO
			var at := seat.anchor_transform().origin
			if v.global_position.distance_to(at) < 1.0:
				v.set_furniture_collision(false)
			if _arrived(v, at, 0.08):
				v.place_at(seat.anchor_transform())
				st.stage = "sitting"
				st.t = a.play_use(&"sit_down")
				a.set_pose(&"sit_idle")
				seat.begin_sit(v)
				return Vector3.ZERO
			return _walk(v, st, at)
		"sitting":
			v.place_at(seat.anchor_transform())
			st.t -= delta
			if st.t <= 0.0:
				st.stage = "seated"
				st.t = randf_range(2.0, 5.0)
				customer_seated(seat, v)
			return Vector3.ZERO
		"seated":
			v.place_at(seat.anchor_transform())
			st.t -= delta
			if not patron_present(v) and not a.is_using():
				st.stage = "standing"
				st.t = a.play_use(&"stand_up")
				a.set_pose(&"")
				seat.begin_stand()
				return Vector3.ZERO
			if st.t <= 0.0 and not a.is_using():
				st.t = randf_range(5.0, 12.0)
				_patron_activity(v, seat, st)
			return Vector3.ZERO
		"standing":
			v.place_at(seat.anchor_transform())
			st.t -= delta
			if st.t <= 0.0:
				st.stage = "leave"
				v.set_furniture_collision(true)
			return Vector3.ZERO
		"stand":
			var cp := _w(counter_point) + global_basis * Vector3(randf_range(-0.6, 0.6), 0, 0.9)
			if not patron_present(v):
				st.stage = "leave"
			if not st.has("spot"):
				st.spot = cp
			if _arrived(v, st.spot, 0.3):
				st.t = float(st.get("t", 0.0)) - delta
				if st.t <= 0.0:
					st.t = randf_range(8.0, 16.0)
					a.play_use(&"drink")
				return Vector3.ZERO
			return _walk(v, st, st.spot)
		"leave":
			var dp := _w(door_point)
			if _arrived(v, dp, 0.5):
				_npc.erase(id)
				v.leave_scene()
			return _walk(v, st, dp)
	return Vector3.ZERO


func _patron_activity(v: Villager, seat: Seat, st: Dictionary) -> void:
	var a := v.anim()
	var h := WorldTime.instance.hour if WorldTime.instance else 20.0
	var late := h >= 23.0 or h < 4.0
	if late and absi(v.look_seed) % 3 == 0:
		if a.current_pose() != &"sit_sleep":
			a.set_pose(&"sit_sleep")
		if randf() < 0.5:
			Sfx.play_3d(&"snore", v.global_position + Vector3.UP, -6.0)
		return
	if seat.has_drink() and randf() < 0.5:
		a.set_pose(&"sit_idle")
		seat.drink_sequence(a, Callable())
		return
	if seat.has_food() and randf() < 0.5:
		a.set_pose(&"sit_idle")
		seat.eat_sequence(a, Callable())
		return
	if not seat.has_drink() and not seat.order_pending and not busy_with(seat) and randf() < 0.5:
		customer_seated(seat, v)
	# companhia na mesa: conversa, cartas, risada, brinde
	var mates := 0
	for o in _seats:
		if o != seat and o.occupant != null and o.table_world().distance_to(seat.table_world()) < 0.2:
			mates += 1
	var r := randf()
	if mates > 0 and r < 0.45:
		a.set_pose(&"sit_talk")
		if randf() < 0.3:
			Sfx.play_3d(&"crowd_laugh", v.global_position + Vector3.UP * 1.2, -8.0)
			a.play_action(&"talk_gesture")
	elif mates > 0 and r < 0.65:
		a.set_pose(&"sit_cards")
	elif r < 0.75 and h >= 19.0:
		a.play_action(&"cheer")
		Sfx.play_3d(&"cheers", v.global_position + Vector3.UP * 1.2, -8.0)
	elif r < 0.9:
		a.set_pose(&"sit_rest")
	else:
		a.set_pose(&"sit_idle")


## Mesas sujas, quem está sentado, horário: resumo para os testes.
func debug_state() -> Dictionary:
	return {"tasks": _tasks.size(), "cur": _cur.get("stage", ""), "patrons": _npc.size(),
		"tries": _cur.get("tries", -1), "path": _cur.get("path", []), "stuck": _cur.get("stuck_t", -1.0),
		"mask": _waiter.collision_mask if _waiter else -1}
