extends Node
## Teste do caminho de verdade do jogo: abertura no menu, "Novo jogo", tela de carregamento,
## mundo pronto, salvar, "Menu inicial" (pausa), "Continuar" e o jogador volta onde estava.
## Uso: godot --headless --path . res://tools/menu_flow_test.tscn

var _ok := 0
var _fail := 0


func _ready() -> void:
	SaveGame.delete_save()
	# o teste fica fora da cena (as trocas de cena não o apagam)
	var m := (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(m)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = m
	await get_tree().create_timer(1.0).timeout
	var menu := get_tree().current_scene
	_check("Abre no menu inicial", menu is MainMenu)
	_check("Sem salvamento: sem \"Continuar\"", menu.find_child("ContinueButton", true, false) == null)
	var t0 := Time.get_ticks_msec()
	(menu.find_child("NewGameButton", true, false) as Button).pressed.emit()
	await get_tree().create_timer(0.3).timeout
	_check("Tela de carregamento por cima", is_instance_valid(LoadingScreen.active))
	while is_instance_valid(LoadingScreen.active) and Time.get_ticks_msec() - t0 < 240000:
		await get_tree().create_timer(1.0).timeout
		printerr("   carregando... ", (Time.get_ticks_msec() - t0) / 1000, " s ", LoadingScreen.active.get("_label").text if is_instance_valid(LoadingScreen.active) else "")
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	var p := get_tree().get_first_node_in_group("player") as PlayerController
	_check("Mundo carregado (%.1f s)" % secs, p != null and not is_instance_valid(LoadingScreen.active))
	# jogo novo: a abertura começa sozinha; pular devolve o controle
	var intro := get_tree().current_scene.get_node_or_null("IntroCutscene") as IntroCutscene
	_check("Jogo novo começa com a abertura", intro != null and Story.intro_pending)
	if intro:
		await get_tree().create_timer(1.5).timeout
		intro.request_skip()
		var ts := Time.get_ticks_msec()
		while is_instance_valid(intro) and not intro.done and Time.get_ticks_msec() - ts < 15000:
			await get_tree().create_timer(0.2).timeout
		await get_tree().create_timer(0.5).timeout
	_check("Pulou a abertura: jogável, com o arco do pai", p != null and p.visible and Story.intro_done
		and p.inventory.equipped(ItemData.Slot.RANGED) != null and p.inventory.equipped(ItemData.Slot.RANGED).item_id == &"father_bow")
	_check("Salvamento automático ligado no jogo", SaveGame.enabled)
	if p == null:
		_end()
		return
	await get_tree().create_timer(1.0).timeout
	p.global_position += Vector3(6, 0.5, 4)
	p.inventory.add_item(&"coin", 33)
	await get_tree().create_timer(0.5).timeout
	var where := p.global_position
	var coins := p.inventory.count_of(&"coin")
	var pm := get_tree().get_first_node_in_group("pause_menu") as PauseMenu
	pm.open()
	await get_tree().create_timer(0.2).timeout
	pm.call("_to_menu")
	await get_tree().create_timer(1.5).timeout
	menu = get_tree().current_scene
	_check("Menu inicial pela pausa (salvou antes)", menu is MainMenu and SaveGame.has_save())
	var cont := menu.find_child("ContinueButton", true, false) as Button
	_check("\"Continuar\" com o resumo (%s)" % (cont.text.replace("\n", " | ") if cont else "-"), cont != null and cont.text.contains("Dia"))
	cont.pressed.emit()
	t0 = Time.get_ticks_msec()
	await get_tree().create_timer(0.3).timeout
	while is_instance_valid(LoadingScreen.active) and Time.get_ticks_msec() - t0 < 240000:
		await get_tree().create_timer(0.25).timeout
	p = get_tree().get_first_node_in_group("player") as PlayerController
	_check("Continuar: volta no mesmo lugar (%.2f m)" % (p.global_position.distance_to(where) if p else -1.0),
		p != null and p.global_position.distance_to(where) < 1.5)
	_check("Continuar: mesmas moedas", p != null and p.inventory.count_of(&"coin") == coins)
	SaveGame.delete_save()
	_end()


func _check(d: String, ok: bool) -> void:
	if ok:
		_ok += 1
		printerr("  [OK]    ", d)
	else:
		_fail += 1
		printerr("  [FALHA] ", d)


func _end() -> void:
	printerr("\n==== MENU: %d ok, %d falhas ====" % [_ok, _fail])
	get_tree().quit(0 if _fail == 0 else 1)
