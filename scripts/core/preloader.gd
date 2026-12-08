extends Node
## Carrega em segundo plano (threads) tudo o que o mundo cria depois que o jogo já começou:
## moradores, bandidos, animais, carroça, cavalo, sons e músicas. Antes, cada `load()` disso
## acontecia na hora em que a coisa aparecia (manada de cervos: ~0,3 s; música nova: ~0,3 s).
##
## Também faz o "aquecimento" na abertura: desenha por alguns quadros, atrás da tela de
## carregamento, um de cada personagem, animal e efeito (chuva, areia, raio, sangue, água...),
## para o celular compilar os shaders ali e não no meio do jogo.

const SCENES := [
	"res://scenes/characters/villager.tscn",
	"res://scenes/characters/bandit.tscn",
	"res://scenes/characters/deer.tscn",
	"res://scenes/characters/wolf.tscn",
	"res://scenes/world/wagon.tscn",
	"res://assets/models/horse/horse.glb",
	"res://scenes/world/item_pickup.tscn",
	"res://scripts/world/rider.gd",
	"res://scripts/world/temp_camp.gd",
	"res://scripts/ai/bandit_camp.gd",
	"res://scripts/world/loot_chest.gd",
	"res://scripts/world/shop.gd",
]
const AUDIO_DIR := "res://assets/audio/sfx"
const WARMUP_FRAMES := 14

var _cache := {}
var _pending: Array[String] = []
var warmed := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# gerando as cenas (tools/build_scenes): carregar em paralelo os mesmos modelos que o gerador
	# abre na hora pode travar os dois (o carregador espera o outro); ali não precisa aquecer nada
	for a in OS.get_cmdline_args():
		if a.contains("tools/build_scenes"):
			set_process(false)
			return
	var paths: Array[String] = []
	paths.append_array(SCENES)
	for f in DirAccess.get_files_at(AUDIO_DIR):
		f = f.trim_suffix(".import").trim_suffix(".remap")
		if f.ends_with(".wav") or f.ends_with(".ogg"):
			var p := AUDIO_DIR.path_join(f)
			if not paths.has(p):
				paths.append(p)
	for p in paths:
		if ResourceLoader.exists(p) and ResourceLoader.load_threaded_request(p, "", true) == OK:
			_pending.append(p)
	get_tree().process_frame.connect(_maybe_warmup, CONNECT_ONE_SHOT)


func _process(_delta: float) -> void:
	for i in range(_pending.size() - 1, -1, -1):
		var p := _pending[i]
		var st := ResourceLoader.load_threaded_get_status(p)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_cache[p] = ResourceLoader.load_threaded_get(p)
			_pending.remove_at(i)
		elif st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_pending.remove_at(i)
	if _pending.is_empty():
		set_process(false)


## O recurso já carregado (ou espera terminar / carrega agora).
func get_res(path: String) -> Resource:
	if _cache.has(path):
		return _cache[path]
	var r: Resource
	if _pending.has(path):
		r = ResourceLoader.load_threaded_get(path)
		_pending.erase(path)
	else:
		r = load(path)
	_cache[path] = r
	return r


## Chamado pela tela de carregamento depois de abrir o mundo (vindo do menu).
func warm_world() -> void:
	warmed = false
	var scene := get_tree().current_scene
	if scene == null:
		warmed = true
		return
	await _warmup(scene)


func _maybe_warmup() -> void:
	var scene := get_tree().current_scene
	# só no jogo de verdade (testes e ferramentas carregam o mundo do jeito deles)
	if scene == null or scene.scene_file_path != SaveGame.WORLD_SCENE or not _real_game():
		warmed = true
		return
	await _warmup(scene)


## O mundo aberto pelo jogo (menu/tela de carregamento, ou direto sem menu), não por testes.
func _real_game() -> bool:
	for a in OS.get_cmdline_args():
		if a.contains("tools/"):
			return false
	return true


func _warmup(scene: Node) -> void:
	var cam := get_viewport().get_camera_3d()
	for k in 3:
		if cam:
			break
		await get_tree().process_frame
		cam = get_viewport().get_camera_3d()
	var layer := CanvasLayer.new()
	layer.layer = 120
	if is_instance_valid(LoadingScreen.active):
		layer.visible = false   # a tela de carregamento já cobre tudo
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var lbl := Label.new()
	lbl.text = "Preparando o mundo..."
	lbl.set_anchors_preset(Control.PRESET_CENTER)
	lbl.add_theme_font_size_override("font_size", 30)
	lbl.position -= Vector2(150, 20)
	layer.add_child(lbl)
	scene.add_child(layer)
	if cam == null:
		layer.queue_free()
		warmed = true
		return
	var holder := Node3D.new()
	holder.name = "Warmup"
	cam.add_child(holder)
	holder.position = Vector3(0, -1.0, -5.0)
	var x := -3.0
	for p in ["res://scenes/characters/villager.tscn", "res://scenes/characters/bandit.tscn",
			"res://scenes/characters/deer.tscn", "res://scenes/characters/wolf.tscn", "res://scenes/characters/boar.tscn",
			"res://scenes/world/wagon.tscn", "res://assets/models/horse/horse.glb",
			"res://scenes/world/item_pickup.tscn"]:
		var ps := get_res(p) as PackedScene
		if ps == null:
			continue
		var n := ps.instantiate()
		n.process_mode = Node.PROCESS_MODE_DISABLED
		if n is CollisionObject3D:
			(n as CollisionObject3D).collision_layer = 0
			(n as CollisionObject3D).collision_mask = 0
		holder.add_child(n)
		(n as Node3D).position = Vector3(x, 0, -randf() * 2.0)
		x += 1.2
	# efeitos criados em código: clima, água, sangue, faíscas
	if WorldTime.instance:
		WorldTime.instance.warmup_fx(true)
	var fx_at := cam.global_transform * Vector3(0, -0.5, -4.0)
	WaterFX.spawn(scene, fx_at, "land")
	WaterFX.spawn(scene, fx_at, "arrow")
	BloodEffect.spawn(scene, fx_at, Vector3.UP)
	SparkEffect.spawn(scene, fx_at, Vector3.UP, true)
	for k in WARMUP_FRAMES:
		await get_tree().process_frame
	if WorldTime.instance:
		WorldTime.instance.warmup_fx(false)
	holder.queue_free()
	var tw := layer.create_tween()
	tw.tween_property(bg, "modulate:a", 0.0, 0.35)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.25)
	tw.tween_callback(layer.queue_free)
	warmed = true
