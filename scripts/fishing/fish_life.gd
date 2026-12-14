class_name FishLife
extends Node3D
## Os peixes do mundo (perto do jogador):
## - Decide as MORDIDAS: cada espécie só vive no tipo de água dela e come mais nas horas dela, na
##   temperatura certa da água, com o tempo certo (chuva anima uns, espanta outros), na
##   profundidade em que a isca está, com a isca de que gosta; linha grossa espanta peixe
##   desconfiado; anzol grande demais não entra em boca pequena (e isca/anzol grandes escolhem peixe
##   grande). Ponto de pesca bom e pouca gente batendo água ajudam. Lendário só no lugar e hora dele.
## - Mostra peixes NADANDO quando a água deixa ver (cardumes que passeiam, fogem do jogador e de
##   respingo e chegam perto da isca), com ondinhas na superfície quando comem.

static var instance: FishLife

const MAX_VISIBLE := 14
const VIS_RANGE := 26.0
## Quanto se enxerga dentro da água (m) em cada tipo.
const CLARITY := {"creek": 1.4, "creek_cold": 1.6, "pool": 1.2, "lagoon": 1.8, "lake": 0.7, "river": 0.55,
	"swamp": 0.25, "estuary": 0.4, "sea": 0.9}
## Lendário: [espécie, centro, raio, só de noite]
const LEGENDS := [[&"jau", Vector3(-420.0, 0.0, 56.0), 40.0, true]]

var enabled := true
## Pressão de pesca: quantas vezes o lugar foi "batido" (arremessos) — os peixes ficam ariscos.
var _pressure := {}
var _fish: Array = []      # [{node, id, kg, vel, home, depth, flee}]
var _tick := 0.0
var _player: Node3D
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	instance = self
	add_to_group("fish_life")
	rng.randomize()


# ---------------------------------------------------------------- mordidas

## Chance e espécie da mordida para a isca da pescaria `f` (verificado a cada `dt` s).
func roll_bite_at(f: Fishing, dt: float) -> Dictionary:
	var key := Vector2i(floori(f.target.x / 20.0), floori(f.target.z / 20.0))
	var press: float = _pressure.get(key, 0.0)
	var r := roll_bite(f, dt, press, rng)
	return r


func note_cast(at: Vector3) -> void:
	var key := Vector2i(floori(at.x / 20.0), floori(at.z / 20.0))
	_pressure[key] = minf(float(_pressure.get(key, 0.0)) + 0.06, 0.6)


## Peso de cada espécie agora, nesta água, com esta montagem. Devolve {id: peso}.
static func weights(water: String, at: Vector3, rig: Dictionary, bait: StringName, hour: float, rain: float,
		water_temp: float, near_spot: bool) -> Dictionary:
	var out := {}
	var band := String(rig.get("depth_band", "mid"))
	var depth := Waters.depth_at(at.x, at.z)
	# em água rasa a isca está perto do fundo de qualquer jeito
	var bi := {"top": 0, "mid": 1, "bottom": 2}.get(band, 1) as int
	if depth < 0.9 and bi == 1:
		bi = 2
	var slot := 0
	if hour >= 4.0 and hour < 8.0:
		slot = 0
	elif hour >= 8.0 and hour < 16.0:
		slot = 1
	elif hour >= 16.0 and hour < 19.0:
		slot = 2
	else:
		slot = 3
	for id in FishSpecies.DATA:
		var d: Dictionary = FishSpecies.DATA[id]
		var hab: float = (d.water as Dictionary).get(water, 0.0)
		if hab <= 0.0:
			continue
		if d.get("legend", false):
			continue
		var w := hab * float(d.rarity)
		w *= float((d.hours as Array)[slot])
		w *= float((d.depth as Array)[bi]) * 0.8 + 0.2
		w *= float((d.baits as Dictionary).get(bait, 0.0))
		if w <= 0.0:
			continue
		# temperatura da água: ótima no meio, cai fora da faixa
		var tr: Array = d.temp
		var tk := 1.0
		if water_temp < float(tr[0]):
			tk = clampf(1.0 - (float(tr[0]) - water_temp) / 6.0, 0.05, 1.0)
		elif water_temp > float(tr[2]):
			tk = clampf(1.0 - (water_temp - float(tr[2])) / 4.0, 0.05, 1.0)
		else:
			tk = 1.0 - absf(water_temp - float(tr[1])) / maxf(float(tr[2]) - float(tr[0]), 1.0) * 0.6
		w *= tk
		# chuva
		w *= lerpf(1.0, float(d.rain), clampf(rain, 0.0, 1.0))
		# linha visível espanta os desconfiados
		w *= 1.0 - float(d.shy) * clampf(float(rig.get("vis", 0.5)) - 0.25, 0.0, 1.0) * 0.75
		if near_spot:
			w *= 1.35
		out[id] = w
	return out


## Sorteio da mordida (estático para testes): {id, kg, cm, can_hook} ou {}.
static func roll_bite(f: Fishing, dt: float, pressure := 0.0, r: RandomNumberGenerator = null) -> Dictionary:
	if r == null:
		r = RandomNumberGenerator.new()
		r.randomize()
	var wt := WorldTime.instance
	var hour := wt.hour if wt else 10.0
	var rain := wt.rain if wt else 0.0
	var water := f.water if f.water != "" else Waters.type_at(f.target.x, f.target.z)
	var wtemp := wt.water_temperature_at(f.target, water) if wt else 25.0
	var near_spot := false
	var tree := f.get_tree()
	for s in tree.get_nodes_in_group("fishing_spots"):
		var tg: Vector3 = s.get("target")
		if tg.distance_to(f.target) < 16.0:
			near_spot = true
			break
	var ws := weights(water, f.target, f.rig, f.bait_id, hour, rain, wtemp, near_spot)
	# lendário: no poço dele, de noite, com isca grande
	for L in LEGENDS:
		var c: Vector3 = L[1]
		if Vector2(f.target.x - c.x, f.target.z - c.z).length() < float(L[2]) and (not bool(L[3]) or hour >= 19.0 or hour < 5.0):
			var dl := FishSpecies.get_data(L[0])
			var bw := float((dl.baits as Dictionary).get(f.bait_id, 0.0))
			if bw > 0.0 and int(f.rig.get("hook_size", 2)) >= 3:
				ws[L[0]] = 0.06 * bw
	var total := 0.0
	for id in ws:
		total += float(ws[id])
	if total <= 0.0:
		return {}
	# taxa: com tudo certo, ~1 mordida a cada 20 s; pressão de pesca derruba
	var rate := clampf(total, 0.0, 2.2) / 20.0 * (1.0 - pressure)
	if r.randf() > rate * dt:
		return {}
	var pick := r.randf() * total
	var chosen: StringName = &""
	for id in ws:
		pick -= float(ws[id])
		if pick <= 0.0:
			chosen = id
			break
	if chosen == &"":
		chosen = ws.keys()[0]
	var hook := int(f.rig.get("hook_size", 2))
	var d := FishSpecies.get_data(chosen)
	var bias := 1.0 + (hook - 2) * 0.35
	if f.bait_id in [&"livebait", &"bigworm", &"cutbait"]:
		bias += 0.3
	var cm := FishSpecies.roll_length(chosen, r, bias)
	var kg := FishSpecies.weight_for(chosen, cm, r.randf_range(0.9, 1.1))
	# boca pequena x anzol grande
	var can_hook := hook <= int(d.get("hook_max", 4)) + (1 if cm > float(d.len[1]) * 0.75 else 0)
	return {"id": chosen, "kg": kg, "cm": cm, "can_hook": can_hook}


# ---------------------------------------------------------------- peixes nadando

func _process(delta: float) -> void:
	if not enabled:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		return
	for k in _pressure.keys():
		_pressure[k] = maxf(float(_pressure[k]) - delta * 0.002, 0.0)
		if float(_pressure[k]) <= 0.0:
			_pressure.erase(k)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.5
		_spawn_and_cull()
	_swim(delta)


func _spawn_and_cull() -> void:
	var p := _player.global_position
	for i in range(_fish.size() - 1, -1, -1):
		var fd: Dictionary = _fish[i]
		var n: Node3D = fd.node
		if not is_instance_valid(n) or n.global_position.distance_to(p) > VIS_RANGE + 12.0:
			if is_instance_valid(n):
				n.queue_free()
			_fish.remove_at(i)
	if _fish.size() >= MAX_VISIBLE or GameSettings.quality == 0 and _fish.size() >= 6:
		return
	# procura água por perto onde dá para ver dentro
	for attempt in 4:
		var a := rng.randf() * TAU
		var dist := rng.randf_range(5.0, VIS_RANGE)
		var at := p + Vector3(cos(a), 0, sin(a)) * dist
		var depth := Waters.depth_at(at.x, at.z)
		if depth < 0.4:
			continue
		var water := Waters.type_at(at.x, at.z)
		if water == "" or float(CLARITY.get(water, 0.5)) < 0.3:
			continue
		var id := _pick_species(water)
		if id == &"":
			continue
		var d := FishSpecies.get_data(id)
		var n := clampi(int(d.get("school", 1)), 1, 5)
		for k in n:
			if _fish.size() >= MAX_VISIBLE:
				break
			var cm := FishSpecies.roll_length(id, rng, 0.8)
			var kg := FishSpecies.weight_for(id, cm)
			var node := FishModel.make(id, kg, 1.0)
			add_child(node)
			var lv := Waters.level_at(at)
			var off := Vector3(rng.randf_range(-1.5, 1.5), 0, rng.randf_range(-1.5, 1.5))
			var swim_depth := clampf(minf(depth * 0.5, float(CLARITY.get(water, 0.6)) * 0.8), 0.15, 1.6)
			node.global_position = Vector3(at.x + off.x, (lv if not is_nan(lv) else at.y) - swim_depth, at.z + off.z)
			FishModel.set_swim(node, 0.6, 6.0 + rng.randf() * 3.0)
			_fish.append({"node": node, "id": id, "kg": kg, "vel": Vector3(cos(a + PI), 0, sin(a + PI)) * 0.4,
				"home": at, "depth": swim_depth, "flee": 0.0, "eat_t": rng.randf_range(3.0, 9.0)})
		return


func _pick_species(water: String) -> StringName:
	var wt := WorldTime.instance
	var hour := wt.hour if wt else 10.0
	var slot := 0 if (hour >= 4.0 and hour < 8.0) else (1 if hour < 16.0 else (2 if hour < 19.0 else 3))
	var total := 0.0
	var ws := {}
	for id in FishSpecies.DATA:
		var d: Dictionary = FishSpecies.DATA[id]
		if d.get("legend", false):
			continue
		var w := float((d.water as Dictionary).get(water, 0.0)) * float((d.hours as Array)[slot]) * float(d.rarity)
		if w > 0.0:
			ws[id] = w
			total += w
	if total <= 0.0:
		return &""
	var pick := rng.randf() * total
	for id in ws:
		pick -= float(ws[id])
		if pick <= 0.0:
			return id
	return ws.keys()[0]


func _swim(delta: float) -> void:
	var p := _player.global_position
	var bait := Vector3.INF
	if is_instance_valid(Fishing.current) and Fishing.current.state in [Fishing.St.WAIT, Fishing.St.LURE]:
		bait = Fishing.current._bob_pos
	for fd in _fish:
		var n: Node3D = fd.node
		if not is_instance_valid(n):
			continue
		var pos := n.global_position
		var vel: Vector3 = fd.vel
		var to_home: Vector3 = (fd.home as Vector3) - pos
		to_home.y = 0.0
		# passeia em volta de casa, com voltas suaves
		var wander := Vector3(sin(Time.get_ticks_msec() * 0.0004 + pos.x), 0, cos(Time.get_ticks_msec() * 0.00037 + pos.z))
		var steer := wander * 0.25 + to_home * 0.05
		# foge do jogador que chega perto andando na beira (ou entrando na água)
		var from_p := pos - p
		from_p.y = 0.0
		var pv := (_player as CharacterBody3D).velocity.length() if _player is CharacterBody3D else 0.0
		if from_p.length() < 3.5 + pv * 0.8:
			fd.flee = 1.5
		if float(fd.flee) > 0.0:
			fd.flee = float(fd.flee) - delta
			steer += from_p.normalized() * 2.5
		# curioso com a isca: chega perto e rodeia
		if bait != Vector3.INF:
			var to_b := bait - pos
			to_b.y = 0.0
			if to_b.length() < 7.0 and float(fd.flee) <= 0.0:
				steer += to_b.normalized() * 0.6 + to_b.normalized().rotated(Vector3.UP, PI * 0.5) * 0.3
		var max_v := 2.2 if float(fd.flee) > 0.0 else 0.5
		vel = (vel + steer * delta * 2.0).limit_length(max_v)
		var nxt := pos + vel * delta
		# não sai para o raso
		if Waters.depth_at(nxt.x, nxt.z) < float(fd.depth) + 0.2:
			vel = vel.rotated(Vector3.UP, PI * 0.7) * 0.5
			nxt = pos
		var lv := Waters.level_at(nxt)
		if not is_nan(lv):
			nxt.y = lerpf(pos.y, lv - float(fd.depth), 1.0 - exp(-2.0 * delta))
		fd.vel = vel
		n.global_position = nxt
		if vel.length() > 0.05:
			n.look_at(nxt + vel, Vector3.UP)
		FishModel.set_swim(n, clampf(vel.length() * 1.3, 0.25, 1.4), 6.0 + vel.length() * 6.0)
		# de vez em quando sobe para comer algo na superfície (ondinha)
		fd.eat_t = float(fd.eat_t) - delta
		if float(fd.eat_t) <= 0.0:
			fd.eat_t = rng.randf_range(6.0, 16.0)
			var river := get_tree().get_first_node_in_group("river")
			if river and not is_nan(lv):
				river.add_ripple(Vector3(nxt.x, lv, nxt.z), 0.35)


## Respingo grande perto: os peixes visíveis fogem.
func scare(at: Vector3, radius := 6.0) -> void:
	for fd in _fish:
		var n: Node3D = fd.node
		if is_instance_valid(n) and n.global_position.distance_to(at) < radius:
			fd.flee = 2.0


func visible_count() -> int:
	return _fish.size()
