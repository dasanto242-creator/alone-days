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
	DiscoverySite.discovered_count = 0
	CatchLog.reset()
	FishingRig.reset_to_starter()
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
	# dentro da caminhonete/barco: o jogo carrega com você do lado de fora (corpo dentro do
	# veículo empurrava o carro longe ao carregar)
	if p.vehicle != null:
		pos = p.vehicle.exit_position() + Vector3.UP * 0.05
	elif p.boat != null:
		var shore := p.boat.shore_exit()
		pos = shore + Vector3.UP * 0.05 if shore != Vector3.INF else p.boat.stand_transform().origin + Vector3.UP * 0.1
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
		},
		"time": {},
		"rep": {"towns": Reputation.towns.duplicate(true), "factions": Reputation.factions.duplicate(true),
			"deeds": Reputation.deeds.duplicate(true), "stolen": Reputation.stolen.duplicate(true),
			"titles": Reputation._titles.duplicate(true)},
		"quests": {"reputation": Quests.reputation.duplicate(true), "active": _plain(Quests.active)},
		"fishing": {"log": CatchLog.to_dict(), "rig": FishingRig.to_dict()},
		"objects": _collect_objects(tree),
	}
	if WorldTime.instance:
		d["time"] = {"hour": WorldTime.instance.hour, "day": WorldTime.instance.day, "weather": WorldTime.instance.weather}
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
	for n in tree.get_nodes_in_group("hunting_maps_world"):
		out[String(root.get_path_to(n))] = {"taken": true}
	# v0.7: quem sabe se salvar sozinho (cavalos, casas...)
	for n in tree.get_nodes_in_group("saveable"):
		if n.has_method("save_state") and root.is_ancestor_of(n):
			var st: Dictionary = n.call("save_state")
			if not st.is_empty():
				# objetos que mudam de pai (o cooler vai para a caçamba) salvam por um nome fixo
				var key := "#" + String(n.get_meta("save_key")) if n.has_meta("save_key") else String(root.get_path_to(n))
				out[key] = {"state": st}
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
		var p := _player()
		if p:
			starter_kit(p)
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
	var fd: Dictionary = d.get("fishing", {})
	CatchLog.from_dict(fd.get("log", {}))
	FishingRig.from_dict(fd.get("rig", {}))
	# coisas do mapa
	var objs: Dictionary = d.get("objects", {})
	var keyed := {}
	for n in tree.get_nodes_in_group("saveable"):
		if (n as Node).has_meta("save_key"):
			keyed["#" + String(n.get_meta("save_key"))] = n
	for path in objs:
		var n: Node = keyed.get(path) if String(path).begins_with("#") else root.get_node_or_null(NodePath(path))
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
		var slot := int(pd.get("wield", -1))
		if slot >= 0:
			wh.set_wielded(slot, false)
	var cam := tree.get_first_node_in_group("camera_rig")
	if cam and cam.has_method("snap_to_target"):
		cam.call("snap_to_target")
	# contrato
	var q: Dictionary = d.get("quests", {})
	Quests.reputation = q.get("reputation", {})
	var act: Dictionary = q.get("active", {})
	if not act.is_empty():
		Quests.accept(act)
	# acampamento
	if d.has("camp"):
		var cd: Dictionary = d["camp"]
		TravelCamp.restore(p, cd.get("xf", Transform3D()), bool(cd.get("lit", false)), bool(cd.get("hidden", false)))
	Reputation.changed.emit()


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
	elif s.get("taken", false):
		n.queue_free()


## Jogo novo: o pescador começa com a vara telescópica nas costas, molinete, linha, anzóis,
## boias, minhocas, massa e um pouco de dinheiro. A caminhonete e o cooler já estão no rancho.
static func starter_kit(p: PlayerController) -> void:
	var inv := p.inventory
	inv.add_item(&"coin", 300)
	for e in [[&"rod_tele", 1], [&"reel_1000", 1], [&"line_mono25", 1], [&"hook_m", 10], [&"hook_s", 10],
			[&"float_cork", 3], [&"sinker", 5], [&"worm", 20], [&"dough", 20], [&"water_bottle", 2], [&"can_beans", 1]]:
		inv.add_item(e[0], e[1], 100.0)
	var ri := inv.index_of(&"rod_tele")
	if ri >= 0:
		inv.equip(ri)
	FishingRig.reset_to_starter()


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
