class_name LandPlot
extends Node3D
## Terreno à venda para fazenda (v0.8). Montado por tools/land_gen.gd perto das vilas e da cidade.
##
## Antes de comprar: cerca, placa "Terreno à venda" e canteiros que não são seus.
## Depois: o jogador planta (sacos de sementes), a lavoura cresce com as horas do jogo e ele colhe;
## no livro da fazenda constrói (celeiro, poço, galinheiro, curral, casa dos trabalhadores,
## pomar), contrata gente (lavrador, cuidador dos bichos, guarda), põe moedas no cofre para os
## salários e vende a produção. Quem trabalha aparece de verdade na fazenda (de dia, perto).
##
## A fazenda anda mesmo longe do jogador: a cada hora do jogo a lavoura cresce, os lavradores
## colhem e replantam (sementes e colheita no celeiro), às 6 h saem os ovos, o leite e as maçãs e
## os salários são pagos do cofre. Sem pagamento ninguém trabalha; três dias sem receber, vai embora.
## Sem guarda, de noite às vezes some coisa do celeiro.

@export var kind := "horta"
@export var prop_name := "Terreno"
@export var town := ""
@export var price := 350

const KINDS := {
	"horta": {"name": "Lote de horta", "w": 18.0, "d": 16.0, "cols": 2, "rows": 2, "price": 350, "staff": 2,
		"builds": ["barn", "well", "coop"]},
	"sitio": {"name": "Sítio", "w": 26.0, "d": 20.0, "cols": 4, "rows": 2, "price": 1000, "staff": 3,
		"builds": ["barn", "well", "coop", "corral", "lodge"]},
	"fazenda": {"name": "Fazenda", "w": 32.0, "d": 28.0, "cols": 4, "rows": 3, "price": 2400, "staff": 4,
		"builds": ["barn", "well", "coop", "corral", "lodge", "orchard"]},
}
## [nome, preço, o que faz]
const BUILDS := {
	"barn": ["Celeiro", 150, "guarda sementes e colheita; sem ele os lavradores não trabalham"],
	"well": ["Poço", 120, "água para a lavoura: tudo cresce 35% mais rápido"],
	"coop": ["Galinheiro", 200, "4 galinhas: 4 ovos por dia"],
	"corral": ["Curral com vacas", 350, "2 vacas: 2 jarras de leite por dia"],
	"lodge": ["Casa dos trabalhadores", 300, "mais vagas para contratar"],
	"orchard": ["Pomar", 250, "6 macieiras: 6 maçãs a cada 2 dias"],
}
## [nome, salário por dia, o que faz]
const ROLES := {
	"farmhand": ["Lavrador", 6, "planta e colhe os canteiros (sementes e colheita no celeiro)"],
	"herder": ["Cuidador dos bichos", 5, "recolhe ovos, leite e maçãs e leva para o celeiro"],
	"guard": ["Guarda", 10, "vigia a fazenda: ninguém rouba o celeiro e enfrenta lobos e bandidos"],
}
## semente -> [colheita, quantidade, horas para crescer, nome]
const CROPS := {
	"seed_wheat": ["wheat", 4, 30.0, "Trigo"],
	"seed_carrot": ["carrot", 8, 20.0, "Cenoura"],
	"seed_oats": ["oats", 2, 26.0, "Aveia"],
}
const PRODUCE := [&"wheat", &"carrot", &"oats", &"egg", &"milk", &"soda_can"]
const NEST_CAP := {"egg": 12, "milk": 6, "soda_can": 18}
const WORKER_NAMES := ["Bento", "Rosa", "Tião", "Joana", "Mateus", "Lúcia", "Zeca", "Clara", "Dito", "Inês", "Quim", "Marta"]

var owned := false
var built := {}
## {"role": String, "name": String, "unpaid": int}
var workers: Array = []
var cash := 0
## ovos / leite / maçãs esperando alguém recolher
var nest := {"egg": 0, "milk": 0, "soda_can": 0}
## o que os lavradores plantam nos canteiros vazios
var auto_crop := "seed_wheat"
var log_lines: Array = []
var last_abs := -1.0
var _tick := 0.0
var _orchard_day := 0
var _spawned := {}     # índice do trabalhador -> villager
var _retarget := 0.0
var _player: Node3D


func _ready() -> void:
	add_to_group("saveable")
	add_to_group("land_plots")
	add_to_group("map_labels")
	set_meta("map_kind", "farm")
	apply()


func info() -> Dictionary:
	return KINDS[kind]


func title() -> String:
	return "%s (%s)" % [prop_name, info().name]


func describe() -> String:
	var k := info()
	var b: Array = []
	for id: String in k.builds:
		b.append(String(BUILDS[id][0]).to_lower())
	return "%d canteiros, até %d trabalhadores. Dá para construir: %s" % [beds().size(), max_staff(), ", ".join(b)]


func beds() -> Array:
	var out: Array = []
	var bn := get_node_or_null("Beds")
	if bn:
		for c in bn.get_children():
			if c is FieldBed:
				out.append(c)
	return out


func barn() -> PropertyStorage:
	return get_node_or_null("Barn/Store") as PropertyStorage


func has(id: String) -> bool:
	return bool(built.get(id, false))


func max_staff() -> int:
	return int(info().staff) * (2 if has("lodge") else 1)


func count_role(role: String) -> int:
	var n := 0
	for w: Dictionary in workers:
		if w.role == role:
			n += 1
	return n


func now_abs() -> float:
	var wt := WorldTime.instance
	return float(wt.day) * 24.0 + wt.hour if wt else 0.0


func note(text: String) -> void:
	log_lines.append(text)
	while log_lines.size() > 8:
		log_lines.pop_front()


# ------------------------------------------------------------------ compra, obras, gente

func buy(p: Node) -> bool:
	if owned:
		return false
	var inv: Inventory = p.get("inventory")
	if inv == null or inv.count_of(&"coin") < price:
		Events.notify.emit("Faltam moedas: %d de %d" % [inv.count_of(&"coin") if inv else 0, price])
		return false
	inv.consume(&"coin", price)
	owned = true
	last_abs = now_abs()
	Sfx.play_2d(&"coin", -4.0)
	Events.notify.emit("Comprou: %s. A terra é sua!" % title())
	note("Dia %d: terreno comprado" % (WorldTime.instance.day if WorldTime.instance else 1))
	apply()
	SaveGame.request()
	return true


func build(p: Node, id: String) -> bool:
	if not owned or has(id) or not id in info().builds:
		return false
	var cost: int = BUILDS[id][1]
	var inv: Inventory = p.get("inventory")
	if inv == null or inv.count_of(&"coin") < cost:
		Events.notify.emit("Faltam moedas para %s (%d)" % [BUILDS[id][0], cost])
		return false
	inv.consume(&"coin", cost)
	built[id] = true
	if id == "orchard":
		_orchard_day = int(now_abs() / 24.0)
	Sfx.play_3d(&"wood_knock", global_position + Vector3.UP)
	Events.notify.emit("Pronto: %s" % BUILDS[id][0])
	note("Construído: %s" % BUILDS[id][0])
	apply()
	SaveGame.request()
	return true


func hire(role: String) -> bool:
	if not owned or workers.size() >= max_staff():
		Events.notify.emit("Sem vaga: construa a casa dos trabalhadores" if not has("lodge") and "lodge" in info().builds else "Sem vaga")
		return false
	var used := {}
	for w: Dictionary in workers:
		used[w.name] = true
	var nm := "Ajudante"
	var start := absi(hash(name)) % WORKER_NAMES.size()
	for k in WORKER_NAMES.size():
		var cand: String = WORKER_NAMES[(start + k) % WORKER_NAMES.size()]
		if not used.has(cand):
			nm = cand
			break
	workers.append({"role": role, "name": nm, "unpaid": 0})
	Events.notify.emit("Contratado: %s, %s (%d moedas por dia, pagas do cofre)" % [nm, String(ROLES[role][0]).to_lower(), ROLES[role][1]])
	note("Contratado: %s (%s)" % [nm, ROLES[role][0]])
	if role == "farmhand" and not has("barn"):
		Events.notify.emit("%s precisa do celeiro para guardar sementes e colheita" % nm)
	SaveGame.request()
	return true


func fire(i: int) -> void:
	if i < 0 or i >= workers.size():
		return
	var w: Dictionary = workers[i]
	note("%s foi dispensado" % w.name)
	Events.notify.emit("%s foi dispensado" % w.name)
	workers.remove_at(i)
	_despawn_all()
	SaveGame.request()


func deposit(p: Node, amount: int) -> int:
	var inv: Inventory = p.get("inventory")
	var n := mini(amount, inv.count_of(&"coin")) if inv else 0
	if n <= 0:
		return 0
	inv.consume(&"coin", n)
	cash += n
	Sfx.play_2d(&"coin", -6.0)
	SaveGame.request()
	return n


func withdraw(p: Node) -> int:
	var inv: Inventory = p.get("inventory")
	if inv == null or cash <= 0:
		return 0
	var n := inv.add_item(&"coin", cash)
	cash -= n
	Sfx.play_2d(&"coin", -6.0)
	SaveGame.request()
	return n


func daily_wages() -> int:
	var t := 0
	for w: Dictionary in workers:
		t += int(ROLES[w.role][1])
	return t


## Vende tudo o que a fazenda produz e está no celeiro (90% do valor de loja, o atravessador leva o resto).
func sell_produce() -> int:
	var b := barn()
	if b == null:
		return 0
	var total := 0
	for id in PRODUCE:
		var n := b.inventory.count_of(id)
		if n <= 0:
			continue
		var d := Items.get_item(id)
		if d == null:
			continue
		total += maxi(1, roundi(d.price * 0.9 * n))
		b.inventory.consume(id, n)
	if total > 0:
		cash += total
		note("Venda da produção: %d moedas no cofre" % total)
		Sfx.play_2d(&"coin", -4.0)
		SaveGame.request()
	return total


## O que está pronto para recolher num ponto (galinheiro / curral / pomar) vai para a mochila.
func collect(p: Node, what: String) -> int:
	var inv: Inventory = p.get("inventory")
	var n: int = nest.get(what, 0)
	if inv == null or n <= 0:
		return 0
	var got := inv.add_item(StringName(what), n)
	nest[what] = n - got
	SaveGame.request()
	return got


# ------------------------------------------------------------------ o tempo passando

func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.5 if _spawning() else 1.5
	if owned:
		simulate()
	_update_workers(_tick)


## Avança a fazenda até a hora atual do jogo (hora em hora).
func simulate() -> void:
	var now := now_abs()
	if last_abs < 0.0:
		last_abs = now
		return
	var steps := 0
	while last_abs + 1.0 <= now and steps < 24 * 20:
		last_abs += 1.0
		steps += 1
		_hour_step(int(last_abs))
	if steps >= 24 * 20:
		last_abs = now
	if steps > 0:
		for b: FieldBed in beds():
			b.refresh()
		_refresh_nests()


func _hour_step(abs_h: int) -> void:
	var hod := posmod(abs_h, 24)
	var grow := 1.35 if has("well") else 1.0
	for b: FieldBed in beds():
		if b.crop != "" and b.growth < 1.0:
			b.growth = minf(1.0, b.growth + grow / float(CROPS[b.crop][2]))
	if hod == 6:
		_morning(abs_h)
	if hod == 2:
		_night_thief(abs_h)
	if (hod >= 7 and hod < 12) or (hod >= 13 and hod < 18):
		var hands := _active("farmhand")
		for k in hands * 2:
			if not _farm_action():
				break


func _active(role: String) -> int:
	var n := 0
	for w: Dictionary in workers:
		if w.role == role and int(w.unpaid) == 0:
			n += 1
	return n


## Um gesto de lavrador: colhe um canteiro pronto ou planta um vazio (sementes do celeiro).
func _farm_action() -> bool:
	var b := barn()
	if b == null:
		return false
	for bed: FieldBed in beds():
		if bed.crop != "" and bed.growth >= 1.0:
			var c: Array = CROPS[bed.crop]
			var got := b.inventory.add_item(StringName(c[0]), int(c[1]))
			if got <= 0:
				continue   # celeiro cheio
			bed.crop = ""
			bed.growth = 0.0
			return true
	for bed: FieldBed in beds():
		if bed.crop == "":
			var seed := auto_crop
			if b.inventory.count_of(StringName(seed)) <= 0:
				seed = ""
				for s: String in CROPS:
					if b.inventory.count_of(StringName(s)) > 0:
						seed = s
						break
			if seed == "":
				return false
			b.inventory.consume(StringName(seed), 1)
			bed.crop = seed
			bed.growth = 0.0
			return true
	return false


func _morning(abs_h: int) -> void:
	var day := int(abs_h / 24)
	# salários
	var quit: Array = []
	for i in workers.size():
		var w: Dictionary = workers[i]
		var wage: int = ROLES[w.role][1]
		if cash >= wage:
			cash -= wage
			w.unpaid = 0
		else:
			w.unpaid = int(w.unpaid) + 1
			if int(w.unpaid) == 1:
				note("Dia %d: sem moedas no cofre para pagar %s" % [day, w.name])
				_tell("%s não recebeu e não vai trabalhar (cofre vazio)" % w.name)
			if int(w.unpaid) >= 3:
				quit.append(i)
	quit.reverse()
	for i: int in quit:
		note("Dia %d: %s foi embora sem receber" % [day, workers[i].name])
		_tell("%s foi embora: três dias sem salário" % workers[i].name)
		workers.remove_at(i)
		_despawn_all()
	# bichos e pomar
	if has("coop"):
		nest.egg = mini(int(nest.egg) + 4, NEST_CAP.egg)
	if has("corral"):
		nest.milk = mini(int(nest.milk) + 2, NEST_CAP.milk)
	if has("orchard") and day - _orchard_day >= 2:
		_orchard_day = day
		nest.soda_can = mini(int(nest.soda_can) + 6, NEST_CAP.soda_can)
	# o cuidador leva tudo para o celeiro
	var b := barn()
	if _active("herder") > 0 and b:
		var moved := 0
		for k: String in nest:
			var n: int = nest[k]
			if n > 0:
				var got := b.inventory.add_item(StringName(k), n)
				nest[k] = n - got
				moved += got
		if moved > 0:
			note("Dia %d: %d itens de bichos e pomar no celeiro" % [day, moved])


func _night_thief(abs_h: int) -> void:
	var b := barn()
	if b == null or _active("guard") > 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name) + abs_h
	if rng.randf() > 0.2:
		return
	var stolen := 0
	for id in PRODUCE:
		var n := b.inventory.count_of(id)
		if n > 0:
			var take := maxi(1, n / 3)
			b.inventory.consume(id, take)
			stolen += take
	if stolen > 0:
		note("Dia %d: ladrões levaram %d coisas do celeiro de noite (contrate um guarda)" % [int(abs_h / 24), stolen])
		_tell("Roubaram %d coisas do celeiro de %s esta noite" % [stolen, prop_name])


func _tell(text: String) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player and _player.global_position.distance_to(global_position) < 120.0:
		Events.notify.emit(text)


# ------------------------------------------------------------------ o que se vê

func apply() -> void:
	var sign := get_node_or_null("Sign") as CollisionObject3D
	if sign:
		sign.visible = not owned
		sign.collision_layer = 0 if owned else (1 | 4)
	set_meta("label", (prop_name + " (sua)") if owned else (prop_name + " · à venda"))
	for id: String in BUILDS:
		var n := get_node_or_null(_build_node(id)) as Node3D
		if n == null:
			continue
		var on := owned and has(id)
		n.visible = on
		for c in n.find_children("*", "CollisionObject3D", true, false):
			var co := c as CollisionObject3D
			if not co.has_meta("layer"):
				co.set_meta("layer", co.collision_layer)
			co.collision_layer = int(co.get_meta("layer")) if on else 0
		n.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	var b := barn()
	if b:
		b.inventory.base_capacity = 400.0
	for bed: FieldBed in beds():
		bed.refresh()
	_refresh_nests()


static func _build_node(id: String) -> String:
	return {"barn": "Barn", "well": "Well", "coop": "Coop", "corral": "Corral", "lodge": "Lodge", "orchard": "Orchard"}[id]


func _refresh_nests() -> void:
	for pair: Array in [["Coop/Eggs", "egg"], ["Corral/Pails", "milk"], ["Orchard/Fruit", "soda_can"]]:
		var n := get_node_or_null(pair[0]) as Node3D
		if n:
			var k: int = nest.get(pair[1], 0)
			for i in n.get_child_count():
				(n.get_child(i) as Node3D).visible = i < k


# ------------------------------------------------------------------ gente trabalhando

func _work_hours() -> bool:
	var wt := WorldTime.instance
	if wt == null:
		return false
	return wt.hour >= 6.5 and wt.hour < 19.0 and wt.rain < 0.35


func _update_workers(dt: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	# folga: aparecem a 120 m e somem a 150 m (sem nascer/sumir na beirada)
	var d := _player.global_position.distance_to(global_position) if _player else INF
	var near := d < (150.0 if not _spawned.is_empty() else 120.0)
	if not owned or not near or not _work_hours():
		_despawn_all()
		return
	var born := 0
	for i in workers.size():
		var w: Dictionary = workers[i]
		var v: Variant = _spawned.get(i)
		if int(w.unpaid) > 0:
			if is_instance_valid(v):
				(v as Node).queue_free()
			_spawned.erase(i)
			continue
		if not is_instance_valid(v) and born == 0:
			# um por vez (montar um morador custa uns milissegundos; quatro juntos engasgavam)
			_spawned[i] = _spawn_worker(i, w)
			born += 1
	_retarget -= dt
	if _retarget <= 0.0:
		_retarget = 18.0
		for i: int in _spawned:
			var v: Variant = _spawned[i]
			if is_instance_valid(v) and i < workers.size():
				(v as Node).set("_home", _work_spot(String(workers[i].role), i))


func _spawning() -> bool:
	if not owned or _spawned.size() >= _active_count():
		return false
	return _player != null and _player.global_position.distance_to(global_position) < 120.0 and _work_hours()


func _active_count() -> int:
	var n := 0
	for w: Dictionary in workers:
		if int(w.unpaid) == 0:
			n += 1
	return n


func _despawn_all() -> void:
	for i: int in _spawned:
		var v: Variant = _spawned[i]
		if is_instance_valid(v):
			(v as Node).queue_free()
	_spawned.clear()


func _work_spot(role: String, i: int) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	match role:
		"farmhand":
			var list := beds()
			# prefere canteiro pronto para colher ou vazio
			var pick: Array = list.filter(func(b: FieldBed) -> bool: return b.crop == "" or b.growth >= 1.0)
			if pick.is_empty():
				pick = list
			if pick.is_empty():
				return global_position
			var bed: FieldBed = pick[rng.randi() % pick.size()]
			return bed.global_transform * Vector3(rng.randf_range(-0.5, 0.5), 0.05, rng.randf_range(-2.0, 2.0))
		"herder":
			var spots: Array = []
			for id: String in ["coop", "corral", "orchard"]:
				if has(id):
					var n := get_node_or_null(_build_node(id) + "/Work") as Node3D
					if n:
						spots.append(n.global_position)
			if spots.is_empty():
				var bn := get_node_or_null("Barn") as Node3D
				return (bn.global_transform * Vector3(0, 0.05, 3.2)) if bn else global_position
			return spots[rng.randi() % spots.size()] + Vector3(rng.randf_range(-0.6, 0.6), 0.05, rng.randf_range(-0.6, 0.6))
		_:
			var k := info()
			return global_transform * Vector3(rng.randf_range(-k.w * 0.35, k.w * 0.35), 0.05, rng.randf_range(-k.d * 0.35, k.d * 0.35))


func _spawn_worker(i: int, w: Dictionary) -> Node:
	var scene := Preloader.get_res("res://scenes/characters/villager.tscn") as PackedScene
	var v := scene.instantiate()
	var role: String = w.role
	v.set("role", 2 if role == "guard" else 3)   # Villager.Role.GUARD / WORKER
	v.set("job", {"farmhand": "farm", "herder": "groom", "guard": ""}[role])
	v.set("jacket_tint", {"farmhand": Color(0.62, 0.5, 0.32), "herder": Color(0.45, 0.55, 0.38), "guard": Color.WHITE}[role])
	v.set("look_seed", hash(String(w.name)) + i * 31)
	v.set("wander_radius", 10.0)
	v.set_meta("farm_worker", String(w.name))
	get_parent().add_child(v)
	# entra pelo portão (ou sai da casa dos trabalhadores)
	var from := global_transform * Vector3(0, 0.1, float(info().d) * 0.5 - 0.8)
	if has("lodge"):
		var lg := get_node_or_null("Lodge") as Node3D
		if lg:
			from = lg.global_transform * Vector3(0, 0.1, 2.2)
	(v as Node3D).global_position = from
	var spot := _work_spot(role, i)
	v.set("_home", spot)
	v.set("_target", spot)
	v.set("resident_name", String(w.name))
	return v


func worker_nodes() -> Array:
	var out: Array = []
	for i: int in _spawned:
		if is_instance_valid(_spawned[i]):
			out.append(_spawned[i])
	return out


# ------------------------------------------------------------------ salvar

func save_state() -> Dictionary:
	if not owned:
		return {}
	var bs: Array = []
	for b: FieldBed in beds():
		bs.append([b.crop, b.growth])
	return {"owned": true, "built": built.duplicate(), "workers": workers.duplicate(true), "cash": cash,
		"nest": nest.duplicate(), "auto": auto_crop, "log": log_lines.duplicate(), "last": last_abs,
		"orchard": _orchard_day, "beds": bs, "barn": barn().inventory.to_dict() if barn() else {}}


func load_state(d: Dictionary) -> void:
	owned = bool(d.get("owned", false))
	built = (d.get("built", {}) as Dictionary).duplicate()
	workers = (d.get("workers", []) as Array).duplicate(true)
	cash = int(d.get("cash", 0))
	var ns: Dictionary = d.get("nest", {})
	for k: String in nest:
		nest[k] = int(ns.get(k, 0))
	auto_crop = String(d.get("auto", "seed_wheat"))
	log_lines = (d.get("log", []) as Array).duplicate()
	last_abs = float(d.get("last", -1.0))
	_orchard_day = int(d.get("orchard", 0))
	var bs: Array = d.get("beds", [])
	var list := beds()
	for i in mini(bs.size(), list.size()):
		(list[i] as FieldBed).crop = String(bs[i][0])
		(list[i] as FieldBed).growth = float(bs[i][1])
	if barn() and d.has("barn"):
		barn().inventory.load_dict(d["barn"])
	_despawn_all()
	apply()
