extends Node
## Salvamento automático (autoload "SaveGame").
##
## Guarda em user://save.dat (texto do Godot: aceita Vector3, dicionários, listas):
##  - jogador: lugar, direção, vida/fome/sede/fôlego, bônus, bolsa e roupas, arma na mão, flecha
##    escolhida, cavalo que estava usando (fica do lado);
##  - mundo: hora, dia e clima; reputação, títulos e feitos; contrato aceito; lendários abatidos;
##    masmorras limpas, portas abertas, alavancas, armadilhas desarmadas, enigmas; lugares
##    descobertos; o que sobrou em cada baú; acampamento montado; recordes de pesca; mapas de caça.
##
## Salva sozinho a cada minuto e nos momentos importantes (descobrir um lugar, acordar, entregar
## um contrato, derrubar um chefe ou um lendário, sair de caverna, comprar/vender, fechar o app).
## Dentro de caverna/masmorra guarda a última posição na superfície (a entrada).

const PATH := "user://save.dat"
const VERSION := 1
const WORLD_SCENE := "res://scenes/world/test_sandbox.tscn"
const INTERVAL := 60.0

## Dados para aplicar quando o mundo terminar de carregar (Continuar).
var pending: Dictionary = {}
var enabled := false          # só no jogo de verdade (testes e ferramentas não salvam sozinhos)
var playtime := 0.0
var last_saved_ms := 0
var _t := 0.0
var _surface_pos := Vector3.INF
var _surface_yaw := 0.0
var _queued := ""
var _indicator: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().set_auto_accept_quit(false)
	get_tree().set_quit_on_go_back(false)
	Events.place_discovered.connect(func(_n: String) -> void: request("descoberta"))
	Events.cave_changed.connect(func(inside: bool) -> void:
		if not inside:
			request("saiu da caverna"))


func has_save() -> bool:
	return FileAccess.file_exists(PATH)


## Resumo para o menu: dia, hora, lugar, tempo jogado.
func summary() -> Dictionary:
	var d: Variant = _read()
	return d.get("summary", {}) if d is Dictionary else {}


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


## Zera o que vive fora da cena (autoloads e variáveis estáticas) para um jogo novo.
func reset_globals() -> void:
	Reputation.reset()
	Quests.active = {}
	Quests.reputation = {}
	Hunting.killed.clear()
	Dungeons.cleared.clear()
	SymbolPillar.solved.clear()
	DiscoverySite.discovered_count = 0
	Fishing.records.clear()
	Story.reset()
	playtime = 0.0


# ---------------------------------------------------------------- ciclo

func _process(delta: float) -> void:
	if not enabled:
		return
	var p := _player()
	if p == null:
		return
	if not get_tree().paused:
		playtime += delta
	if p.global_position.y > -50.0 and not p.stats.is_dead:
		_surface_pos = p.global_position
		_surface_yaw = p.facing_yaw()
	_t += delta
	if _queued != "" and _t > 2.0:
		save_now(_queued)
		return
	if _t >= INTERVAL:
		save_now("auto")


## Pede um salvamento logo (junta vários pedidos seguidos num só).
func request(reason := "evento") -> void:
	if enabled:
		_queued = reason
		_t = maxf(_t, 1.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if enabled:
			save_now("pausa")
	elif what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and enabled:
			# botão "voltar" do Android: abre o menu de pausa em vez de fechar o jogo
			var pm := get_tree().get_first_node_in_group("pause_menu")
			if pm:
				pm.call("toggle")
				return
		if enabled:
			save_now("sair")
		get_tree().quit()


func _player() -> PlayerController:
	return get_tree().get_first_node_in_group("player") as PlayerController


# ---------------------------------------------------------------- salvar

func save_now(reason := "auto") -> bool:
	_t = 0.0
	_queued = ""
	var p := _player()
	if p == null or p.stats.is_dead:
		return false
	var data := collect()
	if data.is_empty():
		return false
	var f := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(var_to_str(data))
	f.close()
	# troca atômica: um app fechado no meio da gravação não estraga o salvamento anterior
	DirAccess.rename_absolute(ProjectSettings.globalize_path(PATH + ".tmp"), ProjectSettings.globalize_path(PATH))
	last_saved_ms = Time.get_ticks_msec()
	if reason != "sair" and reason != "pausa":
		_flash()
	return true


func collect() -> Dictionary:
	var p := _player()
	if p == null:
		return {}
	var tree := get_tree()
	var pos := p.global_position
	var yaw := p.facing_yaw()
	if pos.y < -50.0 and _surface_pos != Vector3.INF:
		pos = _surface_pos   # em caverna: volta para a entrada
		yaw = _surface_yaw
	var wh := p.get_node_or_null("Weapons") as WeaponHandler
	var st := p.stats
	var d := {
		"version": VERSION,
		"time_unix": int(Time.get_unix_time_from_system()),
		"playtime": playtime,
		"player": {
			"pos": pos, "yaw": yaw,
			"health": st.health, "food": st.food, "water": st.water, "stamina": st.stamina,
			"buffs": st.buffs.duplicate(true),
			"inv": p.inventory.to_dict(),
			"wield": wh.wielded_slot if wh else -1,
			"arrow": String(wh.arrow_id()) if wh else "arrow",
		},
		"time": {},
		"rep": {"towns": Reputation.towns.duplicate(true), "factions": Reputation.factions.duplicate(true),
			"deeds": Reputation.deeds.duplicate(true), "stolen": Reputation.stolen.duplicate(true),
			"titles": Reputation._titles.duplicate(true)},
		"quests": {"reputation": Quests.reputation.duplicate(true), "active": _plain(Quests.active)},
		"hunting": {"killed": Hunting.killed.duplicate()},
		"dungeons": {"cleared": Dungeons.cleared.duplicate(), "solved": SymbolPillar.solved.duplicate()},
		"fishing": {"records": Fishing.records.duplicate(true)},
		"objects": _collect_objects(tree),
		"story": Story.to_dict(),
	}
	if WorldTime.instance:
		d["time"] = {"hour": WorldTime.instance.hour, "day": WorldTime.instance.day, "weather": WorldTime.instance.weather}
	if p.horse:
		d["horse"] = String(tree.current_scene.get_path_to(p.horse))
	if is_instance_valid(TravelCamp.current) and TravelCamp.current.is_ready():
		var c := TravelCamp.current
		d["camp"] = {"xf": c.global_transform, "lit": c.fire_lit(), "hidden": c.hidden}
	d["summary"] = {
		"day": d["time"].get("day", 1), "hour": d["time"].get("hour", 8.0),
		"place": _place_name(pos),
		"health": st.health, "coins": p.inventory.count_of(&"coin"),
		"playtime": playtime, "when": d["time_unix"],
	}
	return d


## Nome do lugar para o resumo do menu: vila/cidade, terreno de caça ou a região.
func _place_name(p: Vector3) -> String:
	for st in get_tree().get_nodes_in_group("settlements"):
		if (st as Node3D).global_position.distance_to(p) < float(st.get("radius")) + 20.0:
			return String(st.get("place_name"))
	var z := HuntingGrounds.zone_at(p)
	if not z.is_empty():
		return String(z.name)
	return {"swamp": "Pântano", "coast": "Costa", "snow": "Terras geladas", "desert": "Deserto",
		"mountain": "Montanhas", "plains": "Campos"}.get(Biomes.region(p), "")


## Só valores que dá para gravar (tira nós e objetos).
func _plain(v: Variant) -> Variant:
	if v is Dictionary:
		var out := {}
		for k in v:
			var x: Variant = _plain(v[k])
			if x != null or v[k] == null:
				out[k] = x
		return out
	if v is Array:
		var a: Array = []
		for x in v:
			if not (x is Object):
				a.append(_plain(x))
		return a
	if v is Object:
		return null
	return v


## Estado das coisas do mapa, pelo caminho do nó na cena.
func _collect_objects(tree: SceneTree) -> Dictionary:
	var root := tree.current_scene
	var out := {}
	var gates := {}
	for r in tree.get_nodes_in_group("dungeon_rooms"):
		var gp: NodePath = r.get("gate")
		if not gp.is_empty():
			var g := (r as Node).get_node_or_null(gp)
			if g:
				gates[g] = true
	for n in tree.get_nodes_in_group("discovery_sites"):
		if n.get("discovered"):
			out[String(root.get_path_to(n))] = {"discovered": true}
	for n in tree.get_nodes_in_group("cave_doors"):
		if (n as Node).get_meta("discovered", false):
			out[String(root.get_path_to(n))] = {"discovered": true}
	for n in tree.get_nodes_in_group("loot_chests"):
		var ch := n as LootChest
		if ch and ch.get("_filled"):
			out[String(root.get_path_to(ch))] = {"filled": true, "inv": ch.inventory.to_dict(), "key": String(ch.get("key_item"))}
	for n in tree.get_nodes_in_group("dungeon_doors"):
		if n is DungeonDoor and (n as DungeonDoor).opened and not gates.has(n):
			out[String(root.get_path_to(n))] = {"opened": true}
	for n in tree.get_nodes_in_group("dungeon_levers"):
		var lv := n as DungeonLever
		if lv and (lv.pulled or not lv.hidden):
			out[String(root.get_path_to(lv))] = {"pulled": lv.pulled, "hidden": lv.hidden}
	for n in tree.get_nodes_in_group("traps"):
		var tp := n as PressureTrap
		if tp and (not tp.armed or tp.revealed):
			out[String(root.get_path_to(tp))] = {"armed": tp.armed, "revealed": tp.revealed}
	for n in tree.get_nodes_in_group("symbol_pillars"):
		if not n is SymbolPillar:
			continue
		out[String(root.get_path_to(n))] = {"face": int(n.get("face"))}
	for n in tree.get_nodes_in_group("dungeon_rooms"):
		var room := n as DungeonRoom
		var done: bool = room.get("_done")
		var cleared := Dungeons.cleared.has(String(room.get_meta("dungeon", "")))
		if done and ((room.boss as Array).is_empty() or cleared):
			out[String(root.get_path_to(room))] = {"done": true}
	for n in tree.get_nodes_in_group("hunting_maps_world"):
		out[String(root.get_path_to(n))] = {"taken": true}
	# v0.7: quem sabe se salvar sozinho (cavalos, casas...)
	for n in tree.get_nodes_in_group("saveable"):
		if n.has_method("save_state") and root.is_ancestor_of(n):
			var st: Dictionary = n.call("save_state")
			if not st.is_empty():
				out[String(root.get_path_to(n))] = {"state": st}
	return out


# ---------------------------------------------------------------- carregar

func _read() -> Variant:
	if not has_save():
		return {}
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return {}
	var v: Variant = str_to_var(f.get_as_text())
	return v if v is Dictionary else {}


## Prepara o "Continuar": lê o arquivo e deixa para aplicar quando o mundo abrir.
func prepare_continue() -> bool:
	reset_globals()
	var d: Variant = _read()
	if not (d is Dictionary) or (d as Dictionary).is_empty():
		return false
	pending = d
	return true


func prepare_new() -> void:
	reset_globals()
	pending = {"new_campaign": true}
	delete_save()


## Chamado pelo mundo já montado (antes da tela de carregamento sumir).
func apply_pending() -> void:
	enabled = true
	_t = 0.0
	if pending.is_empty():
		return
	var d := pending
	pending = {}
	if d.has("new_campaign"):
		# jogo novo: a abertura conta a história e entrega o que o pai deixou
		Story.intro_pending = true
		IntroCutscene.start(get_tree())
		return
	apply(d)


func apply(d: Dictionary) -> void:
	var tree := get_tree()
	var root := tree.current_scene
	var p := _player()
	if p == null:
		return
	playtime = float(d.get("playtime", 0.0))
	# mundo
	var tm: Dictionary = d.get("time", {})
	if WorldTime.instance and not tm.is_empty():
		WorldTime.instance.hour = float(tm.get("hour", 8.0))
		WorldTime.instance.day = int(tm.get("day", 1))
		WorldTime.instance.set_weather(int(tm.get("weather", 0)), true)
	var rep: Dictionary = d.get("rep", {})
	Reputation.towns = rep.get("towns", {})
	Reputation.factions = rep.get("factions", {})
	Reputation.deeds = rep.get("deeds", {})
	Reputation.stolen = rep.get("stolen", {})
	Reputation._titles = rep.get("titles", {})
	Hunting.killed = (d.get("hunting", {}) as Dictionary).get("killed", {})
	Dungeons.cleared = (d.get("dungeons", {}) as Dictionary).get("cleared", {})
	SymbolPillar.solved = (d.get("dungeons", {}) as Dictionary).get("solved", {})
	Fishing.records = (d.get("fishing", {}) as Dictionary).get("records", {})
	Story.load_dict(d.get("story", {}))
	# coisas do mapa
	var objs: Dictionary = d.get("objects", {})
	for path in objs:
		var n := root.get_node_or_null(NodePath(path))
		if n == null:
			continue
		_apply_object(n, objs[path])
	# jogador
	var pd: Dictionary = d.get("player", {})
	p.global_position = pd.get("pos", p.global_position)
	p.set_facing_yaw(float(pd.get("yaw", 0.0)))
	p.velocity = Vector3.ZERO
	p.set("_last_step_pos", p.global_position)
	p.set("_air_peak_y", p.global_position.y)
	var st := p.stats
	st.health = float(pd.get("health", st.health))
	st.food = float(pd.get("food", st.food))
	st.water = float(pd.get("water", st.water))
	st.stamina = float(pd.get("stamina", st.stamina))
	st.buffs = pd.get("buffs", {})
	p.inventory.load_dict(pd.get("inv", {}))
	p.inventory.changed.emit()
	p.animator().show_equipment(p.inventory)
	var wh := p.get_node_or_null("Weapons") as WeaponHandler
	if wh:
		wh.choose_arrows(StringName(pd.get("arrow", "arrow")))
		var slot := int(pd.get("wield", -1))
		if slot >= 0:
			wh.set_wielded(slot, false)
	var cam := tree.get_first_node_in_group("camera_rig")
	if cam and cam.has_method("snap_to_target"):
		cam.call("snap_to_target")
	# cavalo que estava usando: fica do lado
	if d.has("horse"):
		var h := root.get_node_or_null(NodePath(String(d["horse"]))) as Node3D
		if h:
			h.global_position = p.global_position + p.facing().cross(Vector3.UP).normalized() * -1.6
	# contrato
	var q: Dictionary = d.get("quests", {})
	Quests.reputation = q.get("reputation", {})
	var act: Dictionary = q.get("active", {})
	if not act.is_empty():
		var state := String(act.get("state", "going"))
		var count := int(act.get("count", 0))
		Quests.accept(act)
		Quests.active["state"] = state
		Quests.active["count"] = count
	# acampamento
	if d.has("camp"):
		var cd: Dictionary = d["camp"]
		TravelCamp.restore(p, cd.get("xf", Transform3D()), bool(cd.get("lit", false)), bool(cd.get("hidden", false)))
	Reputation.changed.emit()
	# história: alçapão aberto, égua selada, dragão domado...
	tree.call_group("story_refresh", "refresh_story")
	if not Story.intro_done:
		# saiu do jogo no meio da abertura: começa de novo (ela termina o que faltou)
		Story.intro_pending = true
		IntroCutscene.start(tree)


func _apply_object(n: Node, s: Dictionary) -> void:
	if s.has("state") and n.has_method("load_state"):
		n.call("load_state", s["state"])
		return
	if n is DiscoverySite:
		var ds := n as DiscoverySite
		if s.get("discovered", false) and not ds.discovered:
			ds.discovered = true
			DiscoverySite.discovered_count += 1
			ds.add_to_group("map_labels")
			ds.set_process(false)
	elif n is CaveDoor:
		if s.get("discovered", false):
			n.set_meta("discovered", true)
			n.add_to_group("map_labels")
	elif n is LootChest:
		var ch := n as LootChest
		ch.set("_filled", true)
		ch.inventory.load_dict(s.get("inv", {}))
		ch.set("key_item", String(s.get("key", "")))
	elif n is DungeonDoor:
		var dr := n as DungeonDoor
		if s.get("opened", false) and not dr.opened:
			dr.opened = true
			dr.position.y -= dr.drop
			for c in dr.find_children("*", "CollisionShape3D", true, false):
				(c as CollisionShape3D).disabled = true
	elif n is DungeonLever:
		var lv := n as DungeonLever
		if lv.hidden and not bool(s.get("hidden", true)):
			var cover := lv.get_node_or_null("Cover") as Node3D
			if cover:
				cover.position.z += 0.4
		lv.hidden = bool(s.get("hidden", lv.hidden))
		lv.pulled = bool(s.get("pulled", false))
		var handle := lv.get_node_or_null("Handle") as Node3D
		if lv.pulled and handle:
			handle.rotation_degrees.x = 70.0
	elif n is PressureTrap:
		var tp := n as PressureTrap
		if s.get("revealed", false):
			tp.reveal()
		if not s.get("armed", true):
			tp.disarm()
	elif n is SymbolPillar:
		var sp := n as SymbolPillar
		sp.face = int(s.get("face", sp.face))
		sp.rotation.y = sp.face * PI * 0.5
	elif n is DungeonRoom:
		n.set("_done", bool(s.get("done", false)))
	elif s.get("taken", false):
		n.queue_free()


# ---------------------------------------------------------------- aviso "salvando"

func _flash() -> void:
	if _indicator == null or not is_instance_valid(_indicator):
		_indicator = CanvasLayer.new()
		_indicator.layer = 90
		var l := Label.new()
		l.name = "L"
		l.text = "Salvando..."
		l.add_theme_font_size_override("font_size", 16)
		l.add_theme_color_override("font_color", Color(0.95, 0.9, 0.75))
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		l.add_theme_constant_override("outline_size", 6)
		l.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		l.position = Vector2(-150, -40)
		l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_indicator.add_child(l)
		get_tree().root.add_child(_indicator)
	var lb := _indicator.get_node("L") as Label
	lb.modulate.a = 1.0
	var tw := lb.create_tween()
	tw.tween_interval(1.2)
	tw.tween_property(lb, "modulate:a", 0.0, 0.6)
