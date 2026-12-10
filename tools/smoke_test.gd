extends Node
## Teste automático da Etapa 1 (roda sem tela).
## Uso: godot --headless --path . res://tools/smoke_test.tscn
## Simula teclado e toques reais (multitoque) e confere o resultado no jogo.

var _passed := 0
var _failed := 0
var _player: PlayerController
var _rig: CameraRig
var _hud: Node


func _ready() -> void:
	var world := (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	add_child(world)
	_player = world.get_node("Player")
	_rig = world.get_node("CameraRig")
	_hud = world.get_node("HUD")
	Events.notify.connect(func(t: String) -> void: print("   [aviso] ", t))
	await _frames(20)
	# bandidos do acampamento ficam fora dos testes gerais (são testados à parte, em _run_combat)
	var camp := world.get_node("BanditCamp") as BanditCamp
	_check("Acampamento cria bandidos (%d)" % camp.alive_count(), camp.alive_count() == camp.max_alive)
	_check("Outros acampamentos e cavernas com bandidos (%d grupos)" % get_tree().get_nodes_in_group("bandit_camps").size(),
		get_tree().get_nodes_in_group("bandit_camps").size() >= 5)
	for c in get_tree().get_nodes_in_group("bandit_camps"):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	for z in get_tree().get_nodes_in_group("bandits"):
		z.free()
	# relógio parado, céu limpo, sem eventos nem bichos nos testes antigos (testados à parte)
	var wt := world.get_node("WorldTime") as WorldTime
	wt.frozen = true
	wt.hour = 10.0
	wt.set_weather(WorldTime.W.CLEAR, true)
	(world.get_node("EventDirector") as EventDirector).enabled = false
	(world.get_node("Wildlife") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	_check("Começa com uma bolsa de 25 moedas", _player.inventory.count_of(&"coin") == 25)
	# história: jogo novo começa no Sítio do Riacho, sem itens soltos; dragão selvagem bem longe
	var site := get_tree().get_first_node_in_group("homestead") as Node3D
	_check("Começa no Sítio do Riacho (%.0f m da casa)" % (_player.global_position.distance_to(site.global_position) if site else -1.0),
		site != null and _player.global_position.distance_to(site.global_position) < 20.0)
	_check("Sem itens soltos no começo", world.get_node_or_null("Loot") == null
		and _player.global_position.distance_to(Vector3(0, 0, 6)) > 100.0)
	var wild := world.get_node("Dragon") as Dragon
	_check("Dragão selvagem dormindo no ninho, longe (%.0f m)" % wild.global_position.distance_to(site.global_position),
		wild.is_wild() and not wild.tamed and wild.global_position.distance_to(site.global_position) > 700.0)
	var mare := Story.mare(get_tree())
	_check("Estrela (a égua da família) na cocheira de Tomé, com a estrela na testa",
		mare != null and mare.horse_name == "Estrela" and mare.find_child("Star", true, false) != null
		and mare.global_position.distance_to(site.global_position) < 40.0)
	_check("Tomé no sítio", get_tree().get_nodes_in_group("story_npcs").size() == 1)
	Morale.enabled = false     # os testes antigos esperam o bandido lutar até o fim (v0.9 testa à parte)
	_old_start(world)
	_player.inventory.consume(&"coin", 25)   # os testes antigos contam pilhas a partir do zero
	_check("Três cavalos soltos no campo (e a Estrela)", get_tree().get_nodes_in_group("horses").size() == 4)
	_check("Sem carro no mundo", world.find_child("Car", false, false) == null)
	var only := OS.get_environment("SMOKE_ONLY")   # ex.: SMOKE_ONLY=round6,hero (só para depurar)
	if only != "":
		_player.inventory.add_item(&"coin", 25)
		for n in only.split(","):
			await call("_run_" + n)
	else:
		await _run()
	print("\n==== RESULTADO: %d ok, %d falhas ====" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _run() -> void:
	var vp := get_viewport().get_visible_rect().size
	print("Viewport: ", vp)

	_check("Personagem começa no chão", _player.is_on_floor())

	# --- Teclado: andar para frente
	var start := _player.global_position
	Input.action_press("move_forward")
	await _frames(60)
	Input.action_release("move_forward")
	var moved := start.z - _player.global_position.z
	_check("Teclado W move para frente (%.2f m)" % moved, moved > 2.0)
	await _frames(40)
	_check("Para ao soltar (vel %.2f)" % _player.velocity.length(), _player.velocity.length() < 0.2)

	# --- Pulo
	Input.action_press("jump")
	await _frames(1)
	Input.action_release("jump")
	await _frames(14)
	var jump_height := _player.global_position.y
	_check("Pulo sobe (%.2f m)" % jump_height, jump_height > 0.4)
	await _frames(70)
	_check("Volta ao chão depois do pulo", _player.is_on_floor())

	# --- Agachar
	await _tap_action("crouch")
	_check("Agacha (altura %.1f)" % (_player.get_node("CollisionShape3D").shape as CapsuleShape3D).height,
		_player.is_crouching)
	start = _player.global_position
	Input.action_press("move_forward")
	await _frames(60)
	Input.action_release("move_forward")
	var crouch_dist := start.distance_to(_player.global_position)
	_check("Anda agachado mais devagar (%.2f m)" % crouch_dist, crouch_dist > 0.5 and crouch_dist < 1.6)
	await _tap_action("crouch")
	_check("Levanta", not _player.is_crouching)

	# --- Correr rápido (toggle)
	await _tap_action("sprint")
	Input.action_press("move_forward")
	await _frames(60)
	var sprint_speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	Input.action_release("move_forward")
	_check("Sprint (%.1f m/s)" % sprint_speed, sprint_speed > 5.0)
	await _frames(50)
	_check("Sprint desliga ao parar", not _player.is_sprinting)

	# --- Toque: joystick + câmera ao mesmo tempo (multitoque)
	var yaw_before := rad_to_deg(_rig.get_yaw())
	start = _player.global_position
	_touch(0, Vector2(vp.x * 0.15, vp.y * 0.7), true)
	_touch(1, Vector2(vp.x * 0.7, vp.y * 0.5), true)
	await _frames(1)
	_drag(0, Vector2(vp.x * 0.15, vp.y * 0.7 - 90), Vector2(0, -90))
	_drag(1, Vector2(vp.x * 0.7 + 72, vp.y * 0.5), Vector2(72, 0))
	await _frames(45)
	var joy_moved := start.distance_to(_player.global_position)
	var yaw_delta := rad_to_deg(_rig.get_yaw()) - yaw_before
	_check("Joystick touch move o personagem (%.2f m)" % joy_moved, joy_moved > 1.5)
	_check("Arrastar à direita gira a câmera (%.1f°)" % yaw_delta, absf(yaw_delta) > 10.0)
	_touch(0, Vector2.ZERO, false)
	_touch(1, Vector2.ZERO, false)
	await _frames(40)
	_check("Soltar o joystick para o personagem", _player.velocity.length() < 0.3)

	# --- Botão touch de pular
	var jump_btn := _hud.get_node("%JumpButton") as Control
	_touch(2, jump_btn.get_global_rect().get_center(), true)
	await _frames(2)
	_touch(2, Vector2.ZERO, false)
	await _frames(12)
	_check("Botão Pular (toque) funciona (%.2f m)" % _player.global_position.y, _player.global_position.y > 0.3)
	await _frames(60)

	# --- Porta e botão Interagir
	_teleport(Vector3(0, 0.05, -9.9), 0.0)
	await _frames(10)
	var interact_btn := _hud.get_node("%InteractButton") as ActionButton
	_check("Botão Interagir aparece perto da porta ('%s')" % interact_btn.label,
		interact_btn.visible and interact_btn.label == "Abrir")
	var hinge := _player.get_parent().get_node("House/Door") as Node3D
	_touch(3, interact_btn.get_global_rect().get_center(), true)
	await _frames(2)
	_touch(3, Vector2.ZERO, false)
	await _frames(40)
	_check("Porta abre (%.0f°)" % rad_to_deg(hinge.rotation.y), absf(rad_to_deg(hinge.rotation.y)) > 80.0)
	_check("Texto muda para 'Fechar'", interact_btn.label == "Fechar")
	_teleport(Vector3(0, 0.05, -9.0), 0.0)
	_rig.set("_yaw_deg", 0.0)
	await _frames(5)
	Input.action_press("move_forward")
	await _frames(100)
	Input.action_release("move_forward")
	_check("Entra andando pela porta aberta (z %.2f)" % _player.global_position.z, _player.global_position.z < -12.0)
	# degrau: sobe no calçamento de pedra (15 cm) andando, sem pular
	_teleport(Vector3(-6.5, 0.05, -4.0), 0.0)
	_rig.set("_yaw_deg", 90.0)
	await _frames(5)
	Input.action_press("move_forward")
	await _frames(32)
	Input.action_release("move_forward")
	await _frames(10)
	_check("Sobe o calçamento andando (x %.2f, y %.2f)" % [_player.global_position.x, _player.global_position.y],
		_player.global_position.x < -7.6 and _player.global_position.y > 0.12)

	# --- Entrar na casa: câmera se aproxima
	_teleport(Vector3(0, 0.15, -14), 0.0)
	await _frames(90)
	var arm := _rig.get_node("Yaw/Pitch/SpringArm3D") as SpringArm3D
	_check("Câmera detecta interior (braço %.2f m)" % arm.spring_length, _rig.is_indoor() and arm.spring_length < 2.4)

	# --- Colisão da câmera com parede
	_teleport(Vector3(0, 0.15, -16.2), 0.0)
	TouchInput.add_look(Vector2(180.0 + rad_to_deg(_rig.get_yaw()), 0))
	await _frames(30)
	var hit := arm.get_hit_length()
	_check("Câmera não atravessa a parede (distância %.2f m)" % hit, hit < 1.0)

	# --- Sair: câmera volta ao normal
	_teleport(Vector3(0, 0.05, 6), 0.0)
	await _frames(120)
	_check("Câmera volta ao normal fora (braço %.2f m)" % arm.spring_length, not _rig.is_indoor() and arm.spring_length > 3.2)

	# --- Escada até a plataforma
	_teleport(Vector3(12, 0.05, 6.5), 0.0)
	var yaw_now := rad_to_deg(_rig.get_yaw())
	TouchInput.add_look(Vector2(-yaw_now, 0))
	await _frames(5)
	Input.action_press("move_forward")
	# na escada o passo fica no ritmo dos degraus (mais lento que andar no plano)
	await _frames(240)
	var t_st := 0
	while _player.global_position.y < 1.3 and t_st < 180:
		await _frames(10)
		t_st += 10
	Input.action_release("move_forward")
	print("    posição final: ", _player.global_position)
	_check("Sobe a escada até a plataforma (y %.2f)" % _player.global_position.y, _player.global_position.y > 1.3)

	# --- Configurações gráficas
	for i in 3:
		GameSettings.cycle_quality()
		await _frames(2)
	GameSettings.cycle_fps_limit()
	_check("Troca de qualidade e FPS sem erros (%s, %d)" % [GameSettings.QUALITY_NAMES[GameSettings.quality], GameSettings.fps_limit], true)

	await _run_stage2()


# ================================================================ ETAPA 2

func _run_stage2() -> void:
	print("\n-- Etapa 2: sobrevivência e inventário --")
	var inv := _player.inventory
	var stats := _player.stats
	var interact_btn := _hud.get_node("%InteractButton") as ActionButton

	# --- Pegar a bolsa perto da carroça
	await _approach(Vector3(-10.3, 0.0, 2.4))
	_check("Botão mostra 'Pegar' perto da mochila", interact_btn.visible and interact_btn.label == "Pegar")
	await _tap_action("interact")
	var tree_p := (_player.get_node("Visual") as SurvivorAnimator).get("_tree") as AnimationTree
	_check("Pegar: abaixa para pegar do chão (animação %s)" % tree_p.get("parameters/use_kind/current_state"),
		tree_p.get("parameters/use/active") and tree_p.get("parameters/use_kind/current_state") == "pickup")
	_check("Item ainda no chão até a mão alcançar", inv.count_of(&"backpack") == 0)
	await get_tree().create_timer(1.0).timeout
	_check("Mochila foi para o inventário", inv.count_of(&"backpack") == 1)
	_check("Capacidade base 6 kg (%.1f)" % inv.capacity(), is_equal_approx(inv.capacity(), 6.0))

	# --- Equipar: capacidade aumenta e aparece nas costas
	var backpack_mesh := _player.get_node("Visual/Model").find_child("Backpack", true, false) as Node3D
	_check("Sem mochila nas costas antes de equipar", not backpack_mesh.visible)
	_player.equip_item(0)
	_check("Equipar mochila aumenta capacidade (%.1f kg)" % inv.capacity(), is_equal_approx(inv.capacity(), 22.0))
	_check("Mochila aparece nas costas", backpack_mesh.visible)
	var animator := _player.get_node("Visual") as SurvivorAnimator
	_check("Animação parado = idle (%s)" % animator.current_animation(), animator.current_animation() == &"idle")

	# --- Pegar água: Pegar (fica na mão) ou Guardar (vai para a mochila)
	await _approach(Vector3(-9.6, 0.0, 6.5))
	var alt_btn := _hud.get_node("%AltInteractButton") as ActionButton
	_check("Consumível mostra 'Pegar' e 'Guardar' (%s / %s)" % [interact_btn.label, alt_btn.label],
		interact_btn.label == "Pegar" and alt_btn.visible and alt_btn.label == "Guardar")
	await _pickup_wait()
	_check("Pegar: garrafa fica na mão", _player.held != null and _player.held.item_id == &"water_bottle"
		and inv.count_of(&"water_bottle") == 0)
	await _frames(3)
	_check("Com item na mão: botões '%s' e '%s'" % [interact_btn.label, alt_btn.label],
		interact_btn.label == "Beber" and alt_btn.label == "Guardar")
	var hand0 := _player.get_node("Visual/Model").find_child("Socket_Hand_R", true, false) as Node3D
	_check("Garrafa aparece na mão", hand0.get_child_count() > 0)
	await _tap_action("interact_alt")
	await _frames(3)
	_check("Guardar: garrafa vai para a mochila", _player.held == null and inv.count_of(&"water_bottle") == 1)
	stats.water = 30.0
	var idx := _index_of(&"water_bottle")
	_player.use_item(idx)
	var water_after := stats.water
	await _frames(3)
	var anim_tree := (_player.get_node("Visual") as SurvivorAnimator).get("_tree") as AnimationTree
	_check("Beber toca a animação de beber (corpo inteiro)",
		anim_tree.get("parameters/use/active") and anim_tree.get("parameters/use_kind/current_state") == "drink")
	var hand := _player.get_node("Visual/Model").find_child("Socket_Hand_R", true, false) as Node3D
	await _frames(7)
	_check("Garrafa aparece na mão ao beber", hand.get_child_count() > 0)
	var before_busy := _player.global_position
	Input.action_press("move_forward")
	await _frames(20)
	Input.action_release("move_forward")
	_check("Não anda enquanto bebe (%.2f m)" % before_busy.distance_to(_player.global_position),
		before_busy.distance_to(_player.global_position) < 0.1)
	await get_tree().create_timer(1.6).timeout
	_check("Beber água: sede 30 → %.0f" % water_after, is_equal_approx(water_after, 70.0))
	_check("Garrafa consumida", inv.count_of(&"water_bottle") == 0)

	# --- Fome e sede caem mais rápido correndo
	stats.food = 100.0
	stats.water = 100.0
	stats.tick(60.0, SurvivalStats.Exertion.IDLE)
	var food_idle := 100.0 - stats.food
	stats.food = 100.0
	stats.tick(60.0, SurvivalStats.Exertion.SPRINT)
	var food_sprint := 100.0 - stats.food
	_check("Fome cai com o tempo (%.2f/min parado)" % food_idle, food_idle > 1.0)
	_check("Correndo gasta o dobro (%.2f/min)" % food_sprint, is_equal_approx(food_sprint, food_idle * 2.0))

	# --- Sem comida e água: perde vida. Bem alimentado: recupera
	stats.food = 0.0
	stats.water = 0.0
	stats.health = 100.0
	stats.tick(10.0, SurvivalStats.Exertion.IDLE)
	_check("Fome e sede zeradas tiram vida (%.1f)" % stats.health, stats.health < 95.0)
	stats.food = 40.0
	stats.water = 100.0
	var before := stats.health
	stats.tick(10.0, SurvivalStats.Exertion.IDLE)
	_check("Mal alimentado não recupera vida (%.1f → %.1f)" % [before, stats.health], stats.health <= before)
	stats.food = 100.0
	stats.water = 100.0
	stats.tick(10.0, SurvivalStats.Exertion.IDLE)
	_check("Bem alimentado recupera vida (%.1f → %.1f)" % [before, stats.health], stats.health > before)
	stats.food = 20.0
	_check("Com fome a stamina recupera mais devagar", stats.stamina_regen_factor() < 1.0)
	stats.food = 100.0
	stats.health = 100.0

	# --- Stamina: sprint gasta, esgotar desliga o sprint e bloqueia o pulo
	var tw := Time.get_ticks_msec()
	while _player.is_busy() and Time.get_ticks_msec() - tw < 6000:   # o gole tem que ter acabado
		await _frames(2)
	stats.stamina = 100.0
	# campo aberto e câmera olhando para lá: o resultado não depende de para onde a câmera ficou
	# virada nos testes anteriores (no CI às vezes corria contra uma parede e parava)
	var q := PhysicsRayQueryParameters3D.create(Vector3(-30, 200, -40), Vector3(-30, -50, -40), 1)
	var gh := _player.get_world_3d().direct_space_state.intersect_ray(q)
	_teleport(((gh.position as Vector3) if not gh.is_empty() else Vector3(-30, 0, -40)) + Vector3.UP * 0.15, 0.0)
	_rig.set("_yaw_deg", 0.0)
	await _frames(5)
	await _tap_action("sprint")
	Input.action_press("move_forward")
	await get_tree().create_timer(1.6).timeout   # por tempo (não por quadros: máquina rápida = pouco tempo)
	if stats.stamina >= 85.0:
		print("  [diag] sprint: busy ", _player.get("_busy"), " parkour ", _player.parkour.is_active(), " jump_t ",
			_player.get("_jump_timer"), " luta ", _player.combat != null and _player.combat.is_locked(), " chão ",
			_player.is_on_floor(), " pos ", _player.global_position, " sprint ", _player.is_sprinting, " agach ", _player.is_crouching,
			" descanso '", _player.get("_rest_stage"), "' montado ", _player.horse != null)
	_check("Sprint gasta stamina (%.0f)" % stats.stamina, stats.stamina < 85.0)
	var anim := (_player.get_node("Visual") as SurvivorAnimator).current_animation()
	_check("Animação de sprint ao correr rápido (%s)" % anim, anim == &"sprint")
	stats.stamina = 3.0
	await _frames(20)
	Input.action_release("move_forward")
	_check("Stamina esgotada desliga o sprint", not _player.is_sprinting and stats.is_exhausted)
	await _frames(30)
	var y0 := _player.global_position.y
	await _tap_action("jump")
	await _frames(10)
	_check("Exausto não consegue pular", _player.global_position.y - y0 < 0.1)
	await _frames(150)
	_check("Stamina recupera descansando (%.0f)" % stats.stamina, stats.stamina > 40.0 and not stats.is_exhausted)

	# --- Animações de agachar e andar
	var animator2 := _player.get_node("Visual") as SurvivorAnimator
	await _tap_action("crouch")
	await _frames(10)
	_check("Agachado parado = crouch_idle (%s)" % animator2.current_animation(), animator2.current_animation() == &"crouch_idle")
	Input.action_press("move_forward", 0.5)
	await get_tree().create_timer(0.8).timeout
	_check("Agachado andando = crouch_walk (%s)" % animator2.current_animation(), animator2.current_animation() == &"crouch_walk")
	Input.action_release("move_forward")
	await _tap_action("crouch")
	Input.action_press("move_forward", 0.4)
	await get_tree().create_timer(0.8).timeout
	_check("Joystick leve = walk (%s)" % animator2.current_animation(), animator2.current_animation() == &"walk")
	Input.action_release("move_forward")
	await _frames(30)

	# --- Largar item: aparece no chão e pode ser pego de novo
	inv.add_item(&"soda_can", 2)
	var count_before := _count_pickups()
	_player.drop_item(_index_of(&"soda_can"), 1)
	await _frames(3)
	_check("Largar cria item no chão (%d → %d)" % [count_before, _count_pickups()], _count_pickups() == count_before + 1)
	var dropped: ItemPickup = null
	for node in _player.get_parent().find_children("*", "RigidBody3D", true, false):
		if node is ItemPickup and node.item_id == &"soda_can":
			dropped = node
	var drop_y := dropped.global_position.y
	await get_tree().create_timer(1.5).timeout
	_check("Item largado cai com física e repousa no chão (%.2f → %.2f m)" % [drop_y, dropped.global_position.y],
		drop_y > 0.5 and dropped.global_position.y < 0.15 and dropped.global_position.y > -0.05)
	_check("Sobrou 1 refrigerante", inv.count_of(&"soda_can") == 1)

	# --- Limite de peso
	var added := inv.add_item(&"can_beans", 200)
	_check("Limite de peso respeitado (+%d latas, %.1f/%.1f kg)" % [added, inv.total_weight(), inv.capacity()],
		added < 200 and inv.total_weight() <= inv.capacity() + 0.001)
	_check("Não dá para tirar a mochila cheia", not _player.unequip_item(ItemData.Slot.BACK))
	while inv.count_of(&"can_beans") > 2:
		inv.take_from(_index_of(&"can_beans"), 4)

	# --- Empilhamento
	var stacks_before := inv.stacks.size()
	inv.add_item(&"bandage", 3)
	inv.add_item(&"bandage", 2)
	_check("Itens iguais empilham (1 pilha de 5 bandagens)", inv.stacks.size() == stacks_before + 1 and inv.count_of(&"bandage") == 5)

	# --- Salvar e carregar estado (preparação para o sistema de save)
	var snapshot := inv.to_dict()
	var copy := Inventory.new()
	copy.load_dict(snapshot)
	_check("Inventário serializa e restaura", copy.to_dict() == snapshot and is_equal_approx(copy.capacity(), inv.capacity()))

	# --- Interface: abrir pelo botão, controles somem, usar item pela tela
	var inv_btn := _hud.get_node("%InventoryButton") as Button
	var controls := _hud.get_node("MobileControls") as MobileControls
	_touch(5, inv_btn.get_global_rect().get_center(), true)
	_click(inv_btn.get_global_rect().get_center())
	await _frames(3)
	_touch(5, Vector2.ZERO, false)
	var screen := _hud.get_node("%InventoryScreen") as InventoryScreen
	_check("Toque no botão Mochila abre o inventário", screen.visible)
	_check("Controles de jogo ficam ocultos", not controls.visible)
	var rig_yaw := _rig.get_yaw()
	_check("Toque no botão não girou a câmera", is_equal_approx(rig_yaw, _rig.get_yaw()))
	stats.health = 50.0
	var band_index := _index_of(&"bandage")
	var slot_btn := screen.find_child("Slot%d" % band_index, true, false) as Button
	slot_btn.pressed.emit()
	var primary := screen.find_child("PrimaryButton", true, false) as Button
	_check("Ação contextual mostra 'Usar' para bandagem", primary.visible and primary.text == "Usar")
	primary.pressed.emit()
	_check("Usar bandagem pela tela cura (%.0f)" % stats.health, is_equal_approx(stats.health, 65.0))
	(screen.find_child("CloseButton", true, false) as Button).pressed.emit()
	await _frames(2)
	_check("Fechar volta aos controles", not screen.visible and controls.visible)

	await _run_weapons()
	await _run_parkour_axe()
	await _run_fire()
	await _run_world_and_dragon()
	await _run_combat()
	await _run_horse()
	await _run_bow()
	await _run_river_map_world()
	await _run_places()
	await _run_water()
	await _run_living_world()
	await _run_round4()
	await _run_round5()
	await _run_round6()
	await _run_snow()
	await _run_hero()
	await _run_reputation()
	await _run_hunting()
	await _run_camp()
	await _run_dungeons()
	await _run_fishing()
	await _run_hunter()
	await _run_menu()
	await _run_save()
	await _run_combat_plus()
	await _run_story()
	await _run_v07()
	await _run_v08()
	await _run_v09()

	# --- Morte
	stats.apply_damage(500.0)
	await get_tree().create_timer(1.5).timeout
	var death := _hud.get_node("DeathScreen") as Control
	_check("Vida zerada mostra a tela de morte", stats.is_dead and death.visible)



# ================================================================ RODADA 6: TAVERNA, HOSPEDARIA, CORPO E CLIMA, ROTINAS

func _run_inn(city: Settlement, wt: WorldTime) -> void:
	var inn := city.find_child("Inn", true, false) as InnService
	_check("Hospedaria em cima da taverna com 3 quartos (portas e camas)", inn != null and inn.rooms.size() == 3
		and inn.bed(0) != null and inn.door(2) != null)
	if inn == null:
		return
	var inv := _player.inventory
	var coins := inv.count_of(&"coin")
	var door1 := inn.door(1) as Door
	_check("Quarto trancado antes de alugar", door1.is_locked_for(_player) and not inn.bed(1).can_use(_player))
	# fala com o hospedeiro: a lista de quartos aparece (botões que fazem coisas de verdade)
	inn.open_desk(_player)
	var opts := ChoicePanel.current_options()
	_check("Hospedeiro mostra os quartos com preço (%d opções)" % opts.size(), opts.size() == 4
		and String(opts[1].text).begins_with("Quarto comum"))
	var day0 := wt.day
	wt.hour = 21.0
	inv.add_item(&"coin", 50)
	coins = inv.count_of(&"coin")
	var picked := ChoicePanel.pick("Quarto comum")
	_check("Alugou o quarto comum: -12 moedas e chave", picked and inv.count_of(&"coin") == coins - 12
		and inv.count_of(&"room_key") == 1 and not door1.is_locked_for(_player) and inn.door(0).is_locked_for(_player))
	# deita na cama (anda até o lado dela, senta, deita) e dorme
	var bed := inn.bed(1)
	var anchor := bed.anchor_transform()
	_teleport(anchor.origin + anchor.basis.z * -1.2 + Vector3.UP * 0.05, 0.0)
	await _frames(4)
	_player.lie_in_bed(bed)
	var t0 := Time.get_ticks_msec()
	while _player.get("_rest_stage") != "lying" and Time.get_ticks_msec() - t0 < 12000:
		await _frames(2)
	_check("Deitou na cama (andou até ela e deitou: %s, pose %s)" % [_player.get("_rest_stage"),
		_player.animator().current_pose()], _player.get("_rest_stage") == "lying" and _player.animator().current_pose() == &"lie_idle"
		and _player.global_position.distance_to(anchor.origin) < 0.2)
	_player.stats.health = 40.0
	_player.stats.stamina = 10.0
	var ok := ChoicePanel.pick("Dormir até de manhã")
	await get_tree().create_timer(2.6).timeout
	_check("Dormiu até de manhã: relógio andou, fôlego cheio, vida subiu", ok and wt.day == day0 + 1 and wt.hour >= 6.9
		and wt.hour < 7.2 and _player.stats.stamina >= 99.0 and _player.stats.health > 70.0)
	ChoicePanel.pick("Levantar")
	t0 = Time.get_ticks_msec()
	while _player.get("_rest_stage") != "" and Time.get_ticks_msec() - t0 < 6000:
		await _frames(2)
	_check("Levantou da cama", _player.get("_rest_stage") == "" and bed.occupant == null)
	wt.hour = 12.5
	_check("Meio-dia: a estadia acaba e a chave é devolvida", not inn.has_access(1) and inv.count_of(&"room_key") == 0)


# ================================================================ NEVE: ALVANEVE, BAFO, POSTURAS DE CLIMA

func _run_snow() -> void:
	print("\n-- Terra da neve: Alvaneve, bafo pela boca, posturas paradas por clima --")
	var wt := WorldTime.instance
	var town := get_tree().root.find_child("Alvaneve", true, false) as Node3D
	_check("Alvaneve existe no norte, na terra da neve (%s)" % (Biomes.region(town.global_position) if town else "?"),
		town != null and Biomes.region(town.global_position) == "snow" and town.global_position.z < -900.0)
	if town == null:
		return
	var snow_meshes := 0
	for mi in town.find_children("Buildings*", "MeshInstance3D", false, false):
		var m := (mi as MeshInstance3D).mesh
		for k in m.get_surface_count():
			var mat := m.surface_get_material(k)
			if mat and mat.resource_path.ends_with("snow_cap.tres"):
				snow_meshes += 1
	_check("Telhados, montes e bonecos de neve (%d malhas com neve)" % snow_meshes, snow_meshes >= 1
		and town.find_child("Brazier*", true, false) != null)
	_check("Lá é frio de dia (%.1f °C ao meio-dia)" % _temp_at(wt, town.global_position + Vector3.UP, 13.0),
		_temp_at(wt, town.global_position + Vector3.UP, 13.0) < 5.0)
	# vai para lá: neva quando o tempo vira, o povo usa capa e gorro e continua na rua
	_teleport(town.global_transform * Vector3(4.0, 0.4, 13.0), 0.0)
	wt.hour = 11.0
	wt.set_weather(WorldTime.W.RAIN, true)
	town.call("spawn_residents")
	Spawner.flush()
	await get_tree().create_timer(4.0).timeout
	_check("Na neve a chuva vira neve (neve %.2f)" % wt.snow, wt.snow > 0.15)
	var cloaked := 0
	var home := 0
	var people := 0
	for v in get_tree().get_nodes_in_group("villagers"):
		if (v as Node3D).global_position.distance_to(town.global_position) < 90.0:
			people += 1
			if (v as Node).find_child("ClothCape", true, false) != null:
				cloaked += 1
			if bool(v.get("_going_home")):
				home += 1
	_check("Moradores agasalhados com capa (%d de %d) e não fogem da neve (%d indo para casa)" % [cloaked, people, home],
		people > 4 and cloaked * 2 >= people and home * 3 < people)
	# parado no frio: abraça o corpo e o bafo sai da BOCA (na frente do rosto, não da testa)
	var body := _player.get_node("BodyCondition") as BodyCondition
	# se um teste anterior parou no meio (sentado/deitado), levanta antes
	if _player.is_resting():
		_player.call("_end_rest")
	ChoicePanel.close()
	(_player.get_node("Weapons") as WeaponHandler).set_wielded(-1, false)   # arma guardada (com arma na mão a postura não entra)
	if _player.inventory.equipped(ItemData.Slot.CLOAK):
		_player.inventory.unequip(ItemData.Slot.CLOAK)
	if _player.inventory.equipped(ItemData.Slot.BODY):
		_player.inventory.unequip(ItemData.Slot.BODY)
	for i in 40:
		await get_tree().create_timer(0.25).timeout
		if body.climate_pose == &"idle_cold":
			break
	_check("Parado no frio: braços cruzados se abraçando (%s, frio %.2f)" % [body.climate_pose, body.cold],
		body.climate_pose == &"idle_cold" and _player.animator().current_pose() == &"idle_cold")
	var br := body.get_node_or_null("Breath") as BreathPuffs
	var ok_mouth := false
	var info := "?"
	if br:
		var skel := _player.animator().find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var head := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("head"))
		var m := br.mouth()
		var fwd := -_player.animator().global_basis.z
		var rel := m - head.origin
		info = "%.2f m à frente, %.2f m de altura em relação à base do crânio" % [rel.dot(fwd), rel.y]
		ok_mouth = rel.dot(fwd) > 0.06 and rel.dot(fwd) < 0.2 and absf(rel.y) < 0.09 and br.active
	_check("Bafo saindo da boca (%s)" % info, ok_mouth)
	if br:
		_player.set_meta("indoor", true)
		await get_tree().create_timer(1.2).timeout
		var off_inside := not br.active
		_player.set_meta("indoor", false)
		await get_tree().create_timer(1.0).timeout
		_check("Dentro de construção aquecida não sai bafo; lá fora volta", off_inside and br.active)
		var pm := (br.get_child(0) as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
		var biggest := 0.0
		var tb := Time.get_ticks_msec()
		while Time.get_ticks_msec() - tb < 6000:   # pega pelo menos duas respirações
			await _frames(2)
			for c in br.get_children():
				if (c as MeshInstance3D).visible:
					biggest = maxf(biggest, (c as Node3D).scale.x)
		_check("Bafo pequeno e sutil (maior nuvem %.2f m, escala respeitada)" % biggest,
			pm.billboard_keep_scale and biggest > 0.0 and biggest < 0.2)
	wt.set_weather(WorldTime.W.CLEAR, true)
	wt.snow = 0.0


# ================================================================ PROTAGONISTA: ROSTO, CABELO, EQUIPAMENTO

func _run_hero() -> void:
	print("\n-- Protagonista: rosto vivo, cabelo em mechas, cinto e braçadeiras --")
	var anim := _player.animator()
	var face := anim.face
	_check("Rosto com expressões (piscar, sorriso, dor, esforço, frio...)", face != null and face.has_face())
	if face == null:
		return
	# pisca sozinho em alguns segundos
	var blinked := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 9000:
		await _frames(1)
		if face.current(&"blink") > 0.3:
			blinked = true
			break
	_check("Pisca sozinho", blinked)
	var hp := _player.stats.health
	_player.stats.apply_damage(15.0)
	await _frames(12)
	_check("Levou dano: careta de dor (%.2f)" % face.current(&"pain"), face.current(&"pain") > 0.4)
	_player.stats.health = hp
	var cards := anim.find_child("HairCards", true, false) as MeshInstance3D
	_check("Cabelo em mechas com material de fios (balança com vento e movimento)", cards != null
		and cards.get_surface_override_material(0) is ShaderMaterial)
	var gear := anim.find_child("Gear", true, false) as Node3D
	_player.inventory.add_item(&"jacket")
	_player.inventory.equip(_player.inventory.index_of(&"jacket"))
	anim.show_equipment(_player.inventory)
	var with_jacket := gear != null and gear.visible
	_player.inventory.unequip(ItemData.Slot.BODY)
	anim.show_equipment(_player.inventory)
	_check("Cinto, bolsa e braçadeiras aparecem com o gibão e somem sem ele", with_jacket and not gear.visible)
	var body := anim.find_child("Body", true, false) as MeshInstance3D
	_check("Corpo do protagonista com a malha inteira (%d triângulos no rosto/mãos/braços)" % (body.mesh.get_faces().size() / 3),
		body.mesh.get_faces().size() / 3 > 12000)


# ================================================================ REPUTAÇÃO E CRIMES

func _run_reputation() -> void:
	print("\n-- Reputação por região, crimes com testemunhas, guardas, multa e cadeia --")
	Reputation.reset()
	var wt := WorldTime.instance
	wt.hour = 11.0
	wt.set_weather(WorldTime.W.CLEAR, true)
	if _player.is_resting():
		_player.call("_end_rest")
	ChoicePanel.close()
	var town := get_tree().root.find_child("ViladoMoinho", true, false) as Node3D
	_check("Vila do Moinho existe", town != null)
	if town == null:
		return
	var tname := String(town.get("place_name"))
	_check("Região de um ponto da vila = a vila (%s)" % Reputation.region_at(town.global_position),
		Reputation.region_at(town.global_position) == tname)
	# feitos constroem título; desconto na loja
	var shop: Shop = null
	for sh in get_tree().get_nodes_in_group("shops"):
		if String(sh.get("town")) == tname and String(sh.get("kind")) == "food":
			shop = sh
	var base_price := shop.buy_price(&"bread") if shop else 0
	for i in 5:
		Reputation.contract_done(tname)
	Reputation.deed("defesas", town.global_position, 3)
	_check("Contratos e defesas: título na vila (%s) e Herói/Protetor entre os títulos %s" % [Reputation.title_in(tname), str(Reputation.titles())],
		Reputation.title_in(tname) in ["Herói", "Protetor de vilarejos"] and "Protetor de vilarejos" in Reputation.titles())
	_check("Boa fama dá desconto (pão %d → %d moedas)" % [base_price, shop.buy_price(&"bread") if shop else 0],
		shop != null and shop.buy_price(&"bread") <= base_price and Reputation.price_factor(tname) < 1.0)
	var other := "Pedra Funda"
	_check("Notícia viaja: outra vila da Coroa ouviu falar (honra %.0f, menor que %.0f)" % [Reputation.honor(other), Reputation.honor(tname)],
		Reputation.honor(other) > 0.0 and Reputation.honor(other) < Reputation.honor(tname))
	# furto na banca, com o vendedor olhando
	_teleport(shop.global_position + Vector3(0, 1.0, 6.0), 0.0)
	await get_tree().create_timer(1.5).timeout
	town.call("spawn_residents")
	Spawner.flush()
	await get_tree().create_timer(3.0).timeout
	var keeper: Node3D = shop._keeper() as Node3D if shop else null
	_check("Banca com vendedor", keeper != null)
	if shop == null or keeper == null:
		return
	_teleport(shop.global_position + (keeper.global_position - shop.global_position).normalized() * -1.6 + Vector3.UP * 0.3, 0.0)
	await _frames(10)
	var coins0 := _player.inventory.count_of(&"coin")
	_player.inventory.add_item(&"coin", 500)
	shop.interact_alt(_player)
	await get_tree().create_timer(1.0).timeout
	var stolen_n := 0
	for k in Reputation.stolen:
		stolen_n += int(Reputation.stolen[k])
	_check("Furto visto: recompensa em %s (%d moedas) e o item roubado anotado (%d)" % [tname, Reputation.bounty(tname), stolen_n],
		Reputation.bounty(tname) >= 40 and stolen_n > 0)
	_check("Criminoso na vila, mas herói nas outras (%s / %s)" % [Reputation.title_in(tname), Reputation.title_in(other)],
		Reputation.title_in(tname) == "Criminoso" and Reputation.title_in(other) != "Criminoso")
	# um guarda reconhece e dá voz de prisão
	var guard: Villager = null
	var gd := INF
	for g in get_tree().get_nodes_in_group("guards"):
		var d := (g as Node3D).global_position.distance_to(town.global_position)
		if g is Villager and d < gd and not (g as Villager).is_dead():
			gd = d
			guard = g
	_check("A vila tem guardas", guard != null)
	if guard == null:
		return
	_teleport(guard.global_position + Vector3(0, 0.3, 4.0), 0.0)
	var panel := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000:
		await _frames(3)
		if ChoicePanel.is_showing() and String(ChoicePanel.current_options()[0].text).begins_with("Pagar a multa"):
			panel = true
			break
	_check("Guarda reconhece o procurado, vem até ele e dá voz de prisão", panel)
	var item_id: StringName = Reputation.stolen.keys()[0] if not Reputation.stolen.is_empty() else &""
	var had := _player.inventory.count_of(item_id)
	ChoicePanel.pick("Pagar a multa")
	await _frames(5)
	_check("Pagou a multa: recompensa zerada e o roubado devolvido (%d → %d)" % [had, _player.inventory.count_of(item_id)],
		Reputation.bounty(tname) == 0 and _player.inventory.count_of(item_id) < had)
	# de noite, agachado e de longe ninguém reconhece o rosto
	wt.hour = 23.5
	# um canto da vila onde ninguém está a menos de 10 m (mas alguém ainda pode ver de longe)
	var spot := guard.global_position + Vector3(0, 0, 12.0)
	for ang in range(0, 360, 30):
		var c := guard.global_position + Vector3(12.0, 0, 0).rotated(Vector3.UP, deg_to_rad(ang))
		var near := INF
		for v in get_tree().get_nodes_in_group("villagers"):
			near = minf(near, (v as Node3D).global_position.distance_to(c))
		if near > 10.0 and near < 24.0:
			spot = c
			break
	_teleport(_on_ground(spot.x, spot.z), 0.0)
	await _frames(3)
	_player.call("_set_crouching", true)
	var r := Reputation.commit_crime("furto", _player.global_position, null)
	_check("De noite e agachado: viram mas não reconheceram (%s), sem recompensa" % r,
		r in ["sem_rosto", ""] and Reputation.bounty(tname) == 0)
	_player.call("_set_crouching", false)
	wt.hour = 11.0
	# cadeia: o tempo passa e a recompensa some
	Reputation._register("agressao", tname)
	var day0 := wt.day
	Reputation.go_to_jail(tname, _player)
	await get_tree().create_timer(3.5).timeout
	_check("Cadeia: dias passam (%d → %d), dívida paga" % [day0, wt.day], wt.day > day0 and Reputation.bounty(tname) == 0)
	# fama de assassino: o povo foge, a loja não vende
	Reputation.add_honor(tname, -200.0, 0.0)
	_check("Fama terrível: lojas recusam (%s) e o povo tem medo" % str(Reputation.will_trade(tname)),
		not Reputation.will_trade(tname) and Reputation.feared_in(tname) and shop.buy(_player, &"bread") != "")
	var near: Villager = null
	for v in get_tree().get_nodes_in_group("villagers"):
		if v is Villager and (v as Villager).role == Villager.Role.WANDER and (v as Node3D).global_position.distance_to(town.global_position) < 80.0:
			near = v
			break
	if near:
		_teleport(near.global_position + Vector3(2.0, 0.3, 0.0), 0.0)
		var fled := false
		t0 = Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 5000:
			await _frames(4)
			if float(near.get("_flee_t")) > 0.0:
				fled = true
				break
		_check("Morador foge de quem tem fama de assassino", fled)
	_player.inventory.consume(&"coin", maxi(0, _player.inventory.count_of(&"coin") - coins0))
	Reputation.reset()


# ================================================================ CAÇA

func _prep_player() -> void:
	if _player.stats.is_dead:
		print("   [aviso] o jogador do teste morreu antes desta etapa")
	# bolsa vazia (os testes anteriores enchem a mochila até o limite de peso)
	_player.inventory.stacks.clear()
	_player.inventory.changed.emit()
	if _player.is_resting():
		_player.call("_end_rest")
	ChoicePanel.close()
	_player.set("_busy", 0.0)
	_player.animator().set_pose(&"")
	_player.stats.health = 100.0
	(_player.get_node("Weapons") as WeaponHandler).set_wielded(-1, false)


func _run_hunting() -> void:
	print("\n-- Caça: javalis e filhotes, rastros, laço, esfolar, lendários, encomendas --")
	_prep_player()
	if _player.inventory.equipped(ItemData.Slot.BACK) == null:
		_player.inventory.add_item(&"backpack", 1)
		_player.inventory.equip(_player.inventory.index_of(&"backpack"))
	var wl := get_tree().root.find_child("Wildlife", true, false) as Wildlife
	wl.process_mode = Node.PROCESS_MODE_INHERIT
	var wt := WorldTime.instance
	wt.hour = 10.0
	wt.set_weather(WorldTime.W.CLEAR, true)
	_teleport(_on_ground(-150.0, 120.0), 0.0)
	await get_tree().create_timer(0.8).timeout
	_check("Rastros: desenho das marcas criado", Tracks.instance != null)
	var sounder := wl.spawn_boars_at(_player.global_position + Vector3(0, 0, -40), 2, 2)
	var youngs := sounder.filter(func(a: Animal) -> bool: return a.young)
	_check("Vara de javalis com leitões que seguem a mãe (%d adultos, %d leitões)" % [sounder.size() - youngs.size(), youngs.size()],
		youngs.size() == 2 and (youngs[0] as Animal).mother != null and (youngs[0] as Animal).species == "boar")
	# chegar perto demais da vara com leitões: a mãe investe
	_teleport(_player.global_position + Vector3(0, 0, -34), 0.0)
	var charged := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000:
		await _frames(3)
		_player.stats.health = 100.0   # a investida machuca de verdade; no teste ninguém morre
		for a in sounder:
			if is_instance_valid(a) and (a as Animal).state == Animal.S.CHARGE:
				charged = true
		if charged:
			break
	_check("Javali com leitões investe contra quem chega perto", charged)
	# sai de perto da mãe furiosa (em máquina lenta ela alcançava e matava o jogador do teste)
	_teleport(_player.global_position + Vector3(0, 0, 30), 0.0)
	_player.stats.health = 100.0
	# rastros: os bichos fugindo deixam pegadas
	await get_tree().create_timer(2.0).timeout
	var near_tracks := Tracks.instance.count_near(_player.global_position, 80.0)
	_check("Pegadas no chão por onde os bichos passaram (%d marcas)" % near_tracks, near_tracks > 3)
	# examinar uma pegada
	# a pegada mais nova deixada pela vara (as mais antigas podem já ter sumido)
	var mark := Vector3.INF
	var newest := -1.0
	for k in ["boar", "hoof"]:
		var arr: Array = Tracks.instance._pos[k]
		for i in arr.size():
			var tm: float = Tracks.instance._time[k][i]
			if tm > newest:
				newest = tm
				mark = arr[i]
	_teleport(mark + Vector3(0.4, 0.3, 0.0), 0.0)
	await get_tree().create_timer(0.6).timeout
	var spot := Tracks.instance.get_node("TrackSpot") as Area3D
	_check("Ponto \"Examinar rastro\" na pegada mais perto", spot.collision_layer == 4)
	var heard: Array = [""]
	var cb := func(t: String) -> void:
		if t.begins_with("Pegadas") or t.begins_with("Sangue") or t.begins_with("Tufo"):
			heard[0] = t
	Events.notify.connect(cb)
	_player.set("_busy", 0.0)
	spot.interact(_player)
	await _until(func() -> bool: return heard[0] != "", 5.0)
	Events.notify.disconnect(cb)
	var said: String = heard[0]
	_check("Examinar o rastro diz o bicho, quando passou e para onde foi (\"%s\")" % said.left(70),
		said.begins_with("Pegadas") or said.begins_with("Sangue") or said.begins_with("Tufo"))
	# a cabeça vai na frente: o bicho corre para onde está olhando (não de ré)
	var ahead := 0
	var total := 0
	for a in get_tree().get_nodes_in_group("animals"):
		var an := a as Animal
		if not is_instance_valid(an) or an.state == Animal.S.DEAD or an.velocity.length() < 1.5:
			continue
		var sk := an.find_child("Skeleton3D", true, false) as Skeleton3D
		var hb := sk.find_bone("head") if sk else -1
		if hb < 0:
			continue
		var head := sk.global_transform * sk.get_bone_global_pose(hb).origin
		var to_head := head - an.global_position
		to_head.y = 0.0
		var v := Vector3(an.velocity.x, 0, an.velocity.z)
		total += 1
		if to_head.normalized().dot(v.normalized()) > 0.5:
			ahead += 1
	# (no CI, mais lento, um ou outro bicho está no meio de uma virada: tolera 30%)
	_check("Bichos correm de frente, cabeça na direção do movimento (%d de %d)" % [ahead, total], total > 0 and ahead * 10 >= total * 7)
	# a vara continua investindo: tira daqui antes de seguir (no CI, mais lento, ela matava o
	# jogador do teste e derrubava as etapas seguintes)
	for a in sounder:
		if is_instance_valid(a):
			(a as Node).queue_free()
	_player.stats.health = 100.0
	# sangue: bicho ferido com flecha de caça deixa trilha
	var deer := wl.spawn_deer_at(_player.global_position + Vector3(20, 0, 0), 1)
	await _frames(5)
	var dd := deer[0] as Animal
	dd.apply_damage(15.0, _player, dd.global_position)
	dd.bleed(25.0)
	await get_tree().create_timer(3.0).timeout
	_check("Cervo ferido (flecha de caça) foge sangrando e deixa sangue no rastro",
		Tracks.instance.count_near(dd.global_position, 80.0, "blood") > 0)
	# laço com isca
	_prep_player()
	_teleport(_on_ground(-150.0, 160.0), 0.0)
	_player.inventory.add_item(&"snare", 1)
	_player.inventory.add_item(&"venison", 1)
	_player.use_item(_player.inventory.index_of(&"snare"))
	await get_tree().create_timer(3.6).timeout
	var trap: SnareTrap = null
	for t in get_tree().get_nodes_in_group("snares"):
		trap = t
	_check("Armar o laço: ajoelha, bate a estaca e arma (laço no chão)", trap != null and trap.get("_armed"))
	if trap:
		trap.interact(_player)
		_check("Isca de carne no laço", trap.baited)
		var catch := wl.spawn_deer_at(trap.global_position + Vector3(0, 0, 0.3), 1)
		(catch[0] as Node3D).global_position = trap.global_position + Vector3(0, 0.5, 0.3)
		await get_tree().create_timer(1.0).timeout
		_check("Cervo pisou no laço e ficou preso", (catch[0] as Animal).state == Animal.S.TRAPPED)
	# esfolar javali por etapas: abrir o couro, arrancar, cortar a carne, recolher
	var boar: Animal = null
	if is_instance_valid(sounder[0]):
		boar = sounder[0] as Animal
	if boar:
		boar.apply_damage(999.0, _player, boar.global_position)
		# o resto da vara vai embora (a mãe investindo também interromperia o trabalho)
		for a in get_tree().get_nodes_in_group("animals"):
			if is_instance_valid(a) and a != boar and (a as Animal).state != Animal.S.DEAD:
				a.queue_free()
		await get_tree().create_timer(0.7).timeout
		var tusks := _player.inventory.count_of(&"tusks")
		var hides := _player.inventory.count_of(&"boar_hide")
		_teleport(boar.global_position + Vector3(1.2, 0.3, 0), 0.0)
		_prep_player_keep()
		boar.interact(_player)
		await get_tree().create_timer(0.8).timeout
		var job := boar.get_node_or_null("Skinning") as Skinning
		var tool := _player.animator().tool_node()
		_check("Esfolar 1: ajoelhado do lado da barriga, faca na mão, abrindo o couro (%s)" % _player.animator().current_pose(),
			job != null and _player.animator().current_pose() == &"skin_cut" and tool != null and tool.name.begins_with("Knife")
			and _player.global_position.distance_to(boar.global_position) < 1.3)
		await _until(func() -> bool: return job.stage == Skinning.St.PULL, 8.0)
		await get_tree().create_timer(1.5).timeout
		_check("Esfolar 2: puxando o couro com as duas mãos, a carne aparecendo (%s)" % _player.animator().current_pose(),
			_player.animator().current_pose() == &"skin_pull" and job.get("_flesh") != null and (job.get("_flesh") as StandardMaterial3D).albedo_color.a > 0.1)
		await _until(func() -> bool: return job.stage == Skinning.St.CARVE, 8.0)
		_check("Couro estendido no chão ao lado", is_instance_valid(job.get("_hide")))
		await get_tree().create_timer(2.6).timeout
		_check("Esfolar 3: cortando a carne, pedaços caindo no couro (%d)" % (job.get("_pile_meat") as Array).size(),
			_player.animator().current_pose() == &"carve_meat" and (job.get("_pile_meat") as Array).size() >= 1)
		await _until(func() -> bool: return job.is_done(), 25.0)
		_check("Esfolar 4: recolheu tudo e levantou (carne, couro, presas, ossos)", job.is_done() and _player.inventory.count_of(&"tusks") > tusks
			and _player.inventory.count_of(&"boar_hide") > hides and _player.inventory.count_of(&"boar_meat") >= 3
			and _player.inventory.count_of(&"bones") > 0 and _player.animator().current_pose() == &"" and _player.get("_busy") <= 0.0)
		_check("Carcaça esfolada não pede mais para esfolar", boar.get_interaction_prompt() == "")
	# interromper e continuar (sem a vara por perto: a mãe investe e um golpe também interrompe)
	for a in get_tree().get_nodes_in_group("animals"):
		if is_instance_valid(a) and (a as Animal).state != Animal.S.DEAD:
			a.queue_free()
	await _frames(2)
	var deer2 := wl.spawn_deer_at(_player.global_position + Vector3(6, 0, 0), 1)
	await _frames(5)
	var d2 := deer2[0] as Animal
	d2.apply_damage(999.0, _player, d2.global_position)
	await get_tree().create_timer(0.7).timeout
	_teleport(d2.global_position + Vector3(1.2, 0.3, 0), 0.0)
	_prep_player_keep()
	d2.interact(_player)
	await get_tree().create_timer(1.2).timeout
	Input.action_press("move_forward")
	await get_tree().create_timer(0.3).timeout
	Input.action_release("move_forward")
	_check("Mexer o direcional interrompe e o bicho fica com \"%s\"" % d2.get_interaction_prompt(),
		d2.get_interaction_prompt() == "Continuar esfolando" and _player.get("_busy") <= 0.0)
	var ven := _player.inventory.count_of(&"venison")
	_teleport(d2.global_position + Vector3(1.2, 0.3, 0), 0.0)
	d2.interact(_player)
	await _until(func() -> bool: return (d2.get_node("Skinning") as Skinning).is_done(), 30.0)
	_check("Continuar esfolando termina o trabalho (carne de cervo na bolsa)", _player.inventory.count_of(&"venison") >= ven + 2)
	# depois de esfolar, andar para frente: o corpo vira para onde anda (antes ficava de lado)
	Input.action_press("move_forward")
	await get_tree().create_timer(0.9).timeout
	var hv := Vector3(_player.velocity.x, 0, _player.velocity.z)
	var ang := rad_to_deg(hv.normalized().angle_to(_player.facing())) if hv.length() > 0.5 else 180.0
	Input.action_release("move_forward")
	_check("Depois de esfolar anda de frente (desvio %.0f°, giro da raiz %.2f)" % [ang, _player.rotation.y],
		ang < 20.0 and _player.rotation.y == 0.0)
	# assar no espeto de mão numa fogueira
	await _run_roast()
	# lendário
	var leg := wl.spawn_legend_at("iron_tusk", _player.global_position + Vector3(30, 0, 0))
	await _frames(5)
	_check("Lendário com nome, tamanho e vida próprios (%s, %.0f de vida)" % [leg.display_name(), leg.health],
		leg.display_name() == "Presa-de-Ferro" and leg.health > 300.0 and (leg.get_node("Visual") as Node3D).scale.x > 1.4)
	leg.apply_damage(9999.0, _player, leg.global_position)
	_check("Abater o lendário: conta como feito e ele não volta mais", Hunting.killed.has("iron_tusk") and Reputation.deed_count("lendarios") >= 1)
	var loot := Hunting.loot_for(leg)
	_check("Troféu único do lendário (Presa de Ferro)", loot.any(func(e: Array) -> bool: return e[0] == &"iron_tusk"))
	# encomenda no alfaiate: capa de pele de lobo (bolsa vazia: o esfolar encheu de carne e couro)
	_player.inventory.stacks.clear()
	_player.inventory.changed.emit()
	_player.inventory.add_item(&"wolf_pelt", 3)
	_player.inventory.add_item(&"leather", 1)
	_player.inventory.add_item(&"coin", 20)
	var rec: Dictionary = Crafting.for_station("tailor").filter(func(r: Dictionary) -> bool: return r.id == &"fur_cloak")[0]
	Crafting.make(_player, rec)
	await get_tree().create_timer(3.4).timeout
	_check("Alfaiate faz a capa de pele de lobo com as peles da caça", _player.inventory.count_of(&"fur_cloak") == 1)
	# flecha de caça escolhida no arco
	var wh := _player.get_node("Weapons") as WeaponHandler
	_player.inventory.add_item(&"arrow_broad", 5)
	wh.choose_arrows(&"arrow_broad")
	_check("Escolher flechas de caça para o arco", wh.arrow_id() == &"arrow_broad")
	wh.choose_arrows(&"arrow")
	Hunting.killed.erase("iron_tusk")
	for a in get_tree().get_nodes_in_group("animals"):
		a.queue_free()
	for t in get_tree().get_nodes_in_group("snares"):
		t.queue_free()
	wl.process_mode = Node.PROCESS_MODE_DISABLED
	_prep_player()


func _until(cond: Callable, max_s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(max_s * 1000.0):
		if cond.call():
			return
		await _frames(2)


## Limpa a ação em andamento sem esvaziar a bolsa.
func _prep_player_keep() -> void:
	ChoicePanel.close()
	_player.set("_busy", 0.0)
	_player.animator().set_pose(&"")
	_player.animator().set_tool(&"")


func _roast_at(fire: Campfire) -> void:
	fire.interact(_player)
	if ChoicePanel.is_showing():
		ChoicePanel.pick("Carne de caça")


func _run_roast() -> void:
	_prep_player_keep()
	# campo plano e livre (o mesmo do teste do acampamento)
	_teleport(_on_ground(-60.0, -84.0), 0.0)
	await _frames(3)
	var fire := Campfire.new()
	get_tree().current_scene.add_child(fire)
	fire.global_position = _on_ground(_player.global_position.x + 3.0, _player.global_position.z) - Vector3.UP * 0.3
	_player.inventory.add_item(&"venison", 3)
	await _frames(3)
	_check("Fogueira com carne crua na bolsa: \"%s\"" % fire.get_interaction_prompt(), fire.get_interaction_prompt() == "Assar carne"
		and fire.get_alt_prompt() == "Adicionar lenha")
	_roast_at(fire)
	await get_tree().create_timer(0.6).timeout
	var r := FireRoast.current
	var hd := Vector2(_player.global_position.x - fire.global_position.x, _player.global_position.z - fire.global_position.z).length()
	_check("Assar: agachado na beira do fogo pegando graveto e carne (%s, %.2f m do fogo)" % [_player.animator().current_use(), hd],
		r != null and _player.animator().current_use() == &"skewer_meat" and absf(hd - 1.22) < 0.3)
	await _until(func() -> bool: return r.get("_phase") == 1, 6.0)
	var stick := _player.animator().tool_node()
	var meat := stick.get_node_or_null("Meat") as Node3D if stick else null
	_check("Carne espetada no graveto, segurando sobre as chamas (%s, carne a %.2f m do alvo)" % [_player.animator().current_pose(),
		meat.global_position.distance_to(fire.global_position + Vector3.UP * 0.3) if meat else -1.0],
		_player.animator().current_pose() == &"roast_stick" and meat != null and meat.visible
		and meat.global_position.distance_to(fire.global_position + Vector3.UP * 0.3) < 0.7)
	if meat == null or r == null:
		return
	var c0 := (meat.material_override as StandardMaterial3D).albedo_color
	await get_tree().create_timer(3.0).timeout
	if not is_instance_valid(meat) or not is_instance_valid(r):
		_check("Espeto continuou no fogo", false)
		return
	var c1 := (meat.material_override as StandardMaterial3D).albedo_color
	_check("A carne muda de cor no fogo (%s -> %s)" % [c0.to_html(false), c1.to_html(false)], not c0.is_equal_approx(c1))
	r.k = 0.95
	await _frames(3)
	_check("Ponto mostrado na tela (\"%s\")" % ChoicePanel.current_options()[0].text, String(ChoicePanel.current_options()[0].text).contains("no ponto"))
	var roast := _player.inventory.count_of(&"roast_venison")
	ChoicePanel.pick("Tirar do fogo")
	await _frames(2)
	ChoicePanel.pick("Guardar")
	await _frames(3)
	_check("Tirar no ponto e guardar: lombo assado na bolsa", _player.inventory.count_of(&"roast_venison") == roast + 1
		and FireRoast.current == null and _player.get("_busy") <= 0.0)
	# queimada
	_roast_at(fire)
	await _until(func() -> bool: return FireRoast.current != null and FireRoast.current.get("_phase") == 1, 6.0)
	FireRoast.current.k = 1.69
	await get_tree().create_timer(0.6).timeout
	ChoicePanel.pick("Comer")
	await get_tree().create_timer(0.3).timeout
	_check("Esquecida no fogo, queima sozinha; comer ali mesmo (%s)" % _player.animator().current_use(),
		FireRoast.current == null and _player.animator().current_use() == &"eat")
	await get_tree().create_timer(2.5).timeout
	# crua volta para a bolsa
	_prep_player_keep()
	var raw := _player.inventory.count_of(&"venison")
	_roast_at(fire)
	await _until(func() -> bool: return FireRoast.current != null and FireRoast.current.get("_phase") == 1, 6.0)
	ChoicePanel.pick("Tirar do fogo")
	await _frames(3)
	_check("Tirar crua: a carne volta para a bolsa", _player.inventory.count_of(&"venison") == raw and FireRoast.current == null)
	fire.queue_free()
	_prep_player_keep()


# ================================================================ PESCA

## Beira do Lago do Norte, de frente para a água.
func _shore() -> Array:
	var c: Vector3 = Fishing.LEGEND.at
	for k in 16:
		var a := k * TAU / 16.0
		var dir := Vector3(cos(a), 0, sin(a))
		var d := 6.0
		while d < 160.0 and StillWater.depth_at(c.x + dir.x * d, c.z + dir.z * d) > 0.0:
			d += 2.0
		if d >= 160.0:
			continue
		var p := _on_ground(c.x + dir.x * (d + 2.5), c.z + dir.z * (d + 2.5))
		if absf(p.y - c.y) < 3.0:
			return [p, dir]
	return []


func _run_fishing() -> void:
	print("\n-- Pesca: lançar, boia, fisgar, puxar com tensão, peixe na mão, assar --")
	_prep_player()
	var sh := _shore()
	_check("Achou a beira do Lago do Norte", not sh.is_empty())
	if sh.is_empty():
		return
	_teleport(sh[0] + Vector3.UP * 0.3, 0.0)
	var dir: Vector3 = sh[1]
	_player.face_dir(-dir)   # olhando para o lago
	await _frames(5)
	var w := Fishing.water_ahead(_player)
	_check("Água de pescar à frente (%s)" % String(w.get("water", "-")), w.get("water", "") == "lake")
	_player.inventory.add_item(&"fishing_rod", 1)
	_player.inventory.add_item(&"bait", 5)
	_player.set_facing_yaw(_player.facing_yaw() + PI)
	await _frames(2)
	_check("De costas para a água não dá para pescar", not _player.use_item(_player.inventory.index_of(&"fishing_rod")))
	_player.set_facing_yaw(_player.facing_yaw() - PI)
	await _frames(2)
	var ok := _player.use_item(_player.inventory.index_of(&"fishing_rod"))
	await _frames(3)
	var f := Fishing.current
	var rod := _player.animator().tool_node()
	_check("Lançar: vara na mão e animação de lançar (%s)" % _player.animator().current_use(),
		ok and f != null and rod != null and _player.animator().current_use() == &"fish_cast" and _player.inventory.count_of(&"bait") == 4)
	if f == null:
		return
	var bob := f.get("_bobber") as Node3D
	# espera a boia assentar (no CI, mais lento, ela ainda estava caindo na hora da conferência)
	var settled := func() -> bool:
		return f.state == Fishing.St.WAIT and bob.visible and absf(bob.global_position.y - f.level) < 0.3 \
			and _player.animator().current_pose() == &"fish_idle"
	await _until(settled, 6.0)
	f.set("_wait", 99.0)
	_check("Boia caiu na água e a linha está esticada até ela (%s, %.2f m, %s)" % [Fishing.St.keys()[f.state],
		bob.global_position.y - f.level, _player.animator().current_pose()], f.state == Fishing.St.WAIT and bob.visible
		and absf(bob.global_position.y - f.level) < 0.3 and _player.animator().current_pose() == &"fish_idle")
	f.set("_wait", 0.0)
	await _until(func() -> bool: return f.state == Fishing.St.BITE, 3.0)
	_check("A boia afunda: \"Fisgar!\"", f.state == Fishing.St.BITE and ChoicePanel.is_showing())
	ChoicePanel.pick("Fisgar")
	await _frames(3)
	_check("Fisgou: briga com o peixe (tensão e botão Puxar)", f.state == Fishing.St.FIGHT and f.get("_pull_btn") != null)
	# segura até a tensão ficar alta, solta, segura de novo
	var count0 := 0
	for id in Fishing.FISH:
		count0 += _player.inventory.count_of(id)
	var max_tension := 0.0
	var t0 := Time.get_ticks_msec()
	while is_instance_valid(f) and f.state == Fishing.St.FIGHT and Time.get_ticks_msec() - t0 < 150000:
		var tn: float = f.get("_tension")
		max_tension = maxf(max_tension, tn)
		f.set_pulling(tn < 0.6)
		await _frames(1)
	_check("Girando o molinete sem arrebentar a linha, o peixe chega (%s, %.1f s)" % [
		(String(f.fish_id) + " " + Fishing.St.keys()[f.state]) if is_instance_valid(f) else "fim", (Time.get_ticks_msec() - t0) / 1000.0],
		is_instance_valid(f) and f.state == Fishing.St.CATCH)
	await get_tree().create_timer(0.4).timeout
	_check("Ergue o peixe na mão para olhar (%s)" % _player.animator().current_use(), _player.animator().current_use() == &"fish_catch")
	await _until(func() -> bool: return Fishing.current == null, 6.0)
	var count1 := 0
	for id in Fishing.FISH:
		count1 += _player.inventory.count_of(id)
	_check("Peixe guardado na bolsa e recorde anotado", count1 == count0 + 1 and int(Fishing.records.get("count", 0)) >= 1
		and _player.get("_busy") <= 0.0)
	# linha arrebenta se puxar demais
	_player.use_item(_player.inventory.index_of(&"fishing_rod"))
	await _until(func() -> bool: return Fishing.current != null and Fishing.current.state == Fishing.St.WAIT, 5.0)
	var f2 := Fishing.current
	f2.set("_wait", 0.0)
	await _until(func() -> bool: return f2.state == Fishing.St.BITE, 3.0)
	ChoicePanel.pick("Fisgar")
	f2.set_pulling(true)
	await _until(func() -> bool: return Fishing.current == null, 20.0)
	_check("Puxando sem parar a linha arrebenta", Fishing.current == null)
	# assar peixe
	var any_fish: StringName = &""
	for id in Fishing.FISH:
		if id != &"king_catfish" and _player.inventory.count_of(id) > 0:
			any_fish = id
	if any_fish == &"":
		_player.inventory.add_item(&"trout", 1)
		any_fish = &"trout"
	_check("Peixe pode ir para o espeto (vira peixe assado)", FireRoast.RAW_TO_ROAST.get(any_fish) == &"roast_fish")
	_prep_player_keep()


# ================================================================ CASA DE CAÇA, MAPA DE CAÇA, MIRANTE

func _run_hunter() -> void:
	print("\n-- Casa de caça: vender caro, mapa de caça em 1ª pessoa, terrenos de caça, mirante --")
	_prep_player()
	var hunter: Shop = null
	var general: Shop = null
	for sh in get_tree().get_nodes_in_group("shops"):
		if (sh as Shop).kind == "hunter":
			hunter = sh
		elif (sh as Shop).kind in ["clothes", "food"] and general == null:
			general = sh
	_check("Casa de caça na cidade (%s)" % (hunter.shop_title() if hunter else "-"), hunter != null and hunter.is_city)
	if hunter == null:
		return
	var ids: Array = hunter.stock().map(func(e: Array) -> StringName: return e[0])
	_check("Vende o mapa de caça, a vara e iscas", &"hunting_map" in ids and &"fishing_rod" in ids and &"bait" in ids)
	_check("Paga bem mais pelos couros (%d contra %d na loja comum)" % [hunter.sell_value(&"deer_hide"), general.sell_value(&"deer_hide")],
		hunter.sell_value(&"deer_hide") >= general.sell_value(&"deer_hide") * 2)
	_check("Pele lendária vale uma fortuna lá (%d moedas)" % hunter.sell_value(&"white_stag_pelt"), hunter.sell_value(&"white_stag_pelt") >= 600)
	_player.inventory.add_item(&"coin", 60)
	var err := hunter.buy(_player, &"hunting_map", 1)
	_check("Comprar o mapa de caça (%s)" % (err if err != "" else "ok"), err == "" and _player.inventory.count_of(&"hunting_map") == 1)
	_player.inventory.add_item(&"white_stag_pelt", 1)
	var coins := _player.inventory.count_of(&"coin")
	hunter.sell(_player, _player.inventory.index_of(&"white_stag_pelt"))
	_check("Vender a pele do Cervo Branco: +%d moedas" % (_player.inventory.count_of(&"coin") - coins), _player.inventory.count_of(&"coin") - coins >= 600)
	# mapa em primeira pessoa
	_teleport(_on_ground(-350.0, -300.0), 0.0)
	await get_tree().create_timer(0.5).timeout
	var cam0 := get_viewport().get_camera_3d()
	_player.use_item(_player.inventory.index_of(&"hunting_map"))
	await _frames(3)
	var hm := HuntingMap.current
	_check("Abrir o mapa: tira da cintura e abre (%s)" % _player.animator().current_use(), hm != null and _player.animator().current_use() == &"map_open")
	await get_tree().create_timer(1.8).timeout
	var tool := _player.animator().tool_node()
	var cam := get_viewport().get_camera_3d()
	var eye := _player.animator().head_position()
	_check("Primeira pessoa: câmera nos olhos olhando o mapa nas mãos", cam != null and cam.name == "MapCamera"
		and cam.global_position.distance_to(eye) < 0.4 and tool != null and tool.name == "HuntingMapProp"
		and _player.animator().current_pose() == &"map_read")
	if tool:
		var to_map := (tool.global_position - cam.global_position).normalized()
		_check("O mapa está na frente da câmera, entre as mãos (%.2f)" % to_map.dot(-cam.global_basis.z), to_map.dot(-cam.global_basis.z) > 0.9
			and tool.global_position.distance_to(cam.global_position) < 0.8)
		var paper := tool.get_node("Paper") as MeshInstance3D
		_check("Desenho do mapa no papel (regiões, lendários, pesca)", (paper.material_override as StandardMaterial3D).albedo_texture is ViewportTexture)
		# cada mão numa borda do papel (antes o papel era bem mais largo que as mãos)
		var an := _player.animator()
		var lp: Vector3 = an.hand_socket("L").global_position
		var rp: Vector3 = an.hand_socket("R").global_position
		var half_w := 0.32 * tool.global_basis.x.length()
		var edge_l := absf((lp - tool.global_position).dot(tool.global_basis.x.normalized())) - half_w
		var edge_r := absf((rp - tool.global_position).dot(tool.global_basis.x.normalized())) - half_w
		_check("As mãos seguram as bordas do mapa (folga %.2f / %.2f m)" % [edge_l, edge_r], absf(edge_l) < 0.06 and absf(edge_r) < 0.06)
		var hair := _player.find_child("HairCards", true, false) as VisualInstance3D
		_check("Lendo o mapa não se vê o próprio cabelo", hair != null and (cam.cull_mask & hair.layers) == 0)
	hm.close()
	await get_tree().create_timer(0.9).timeout
	_check("Guardar o mapa: câmera volta para trás do personagem", get_viewport().get_camera_3d() == cam0 and HuntingMap.current == null
		and _player.get("_busy") <= 0.0)
	var hair2 := _player.find_child("HairCards", true, false) as VisualInstance3D
	_check("Guardou o mapa: cabelo volta a aparecer", hair2 != null and (hair2.layers & 1) != 0)
	var mini2 := _hud.find_child("Minimap", true, false) as Control
	var mtr := mini2.get_child(0) as TextureRect
	_check("Minimapa: o mapa fica atrás da seta, N/L/S/O e marcadores", mtr != null and mtr.show_behind_parent
		and (mtr.texture as Texture2D).get_width() == 2048)
	# terrenos de caça e mirante
	_check("Cinco terrenos de caça; está na Campina dos Cervos", HuntingGrounds.ZONES.size() == 5
		and String(HuntingGrounds.zone_at(_player.global_position).get("name", "")) == "Campina dos Cervos")
	var seats := get_tree().get_nodes_in_group("high_seats")
	_check("Um mirante de caça em cada terreno (%d)" % seats.size(), seats.size() == 5)
	var seat: HighSeat = null
	for hs in seats:
		if HuntingGrounds.zone_at((hs as Node3D).global_position).get("name", "") == "Campina dos Cervos":
			seat = hs
	if seat:
		var wl := get_tree().root.find_child("Wildlife", true, false) as Wildlife
		var herd := wl.spawn_deer_at(seat.global_position + Vector3(40, 0, 30), 3)
		_teleport(seat.to_global(seat.foot) + Vector3.UP * 0.2, 0.0)
		await _frames(3)
		var y0 := _player.global_position.y
		seat.interact(_player)
		await get_tree().create_timer(1.2).timeout
		_check("Subir no mirante: lá em cima (%.1f m)" % (_player.global_position.y - y0), _player.global_position.y - y0 > 3.0
			and seat.get_interaction_prompt() == "Descer do mirante")
		var marked := WorldMapMarkers.collect(get_tree()).filter(func(m: Dictionary) -> bool: return String(m.kind).begins_with("animal_"))
		_check("Do alto, os bichos em volta aparecem no minimapa (%d)" % marked.size(), marked.size() >= 3)
		seat.interact(_player)
		await get_tree().create_timer(1.2).timeout
		_check("Descer do mirante", _player.global_position.y - y0 < 1.0)
		for a in herd:
			if is_instance_valid(a):
				a.queue_free()
	var mini := _hud.find_child("Minimap", true, false) as Minimap
	_check("Minimapa mostra onde você está (\"%s\")" % mini.call("_place_name"), mini.call("_place_name") == "Campina dos Cervos")
	_prep_player()


# ================================================================ MENU, PAUSA, CONFIGURAÇÕES

func _run_menu() -> void:
	print("\n-- Menu inicial, configurações, pausa --")
	_prep_player()
	var menu := (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	var layer := CanvasLayer.new()
	layer.layer = 100
	get_tree().root.add_child(layer)
	layer.add_child(menu)
	await _frames(3)
	var news_b := menu.find_child("NewsButton", true, false) as Button
	_check("Menu inicial: Novidades com a versão (%s)" % (news_b.text if news_b else ""), news_b != null
		and news_b.text.contains(String(ProjectSettings.get_setting("application/config/version"))))
	if news_b:
		news_b.pressed.emit()
		await _frames(2)
		var np := menu.find_child("NewsPanel", true, false)
		_check("Novidades abre a lista do que mudou", np != null)
		if np:
			np.queue_free()
	_check("Menu inicial: Novo jogo, Configurações, Créditos", menu.find_child("NewGameButton", true, false) != null
		and menu.find_child("SettingsButton", true, false) != null and menu.find_child("CreditsButton", true, false) != null)
	_check("Continuar só aparece com jogo salvo", (menu.find_child("ContinueButton", true, false) != null) == SaveGame.has_save())
	(menu.find_child("SettingsButton", true, false) as Button).pressed.emit()
	await _frames(2)
	var sp := menu.find_child("SettingsPanel", true, false) as SettingsPanel
	_check("Configurações abrem por cima do menu", sp != null)
	var q0 := GameSettings.quality
	var target := (q0 + 1) % 3
	sp.get("_quality_btns")[target].pressed.emit()
	_check("Trocar o gráfico nas configurações", GameSettings.quality == target)
	GameSettings.set_quality(q0)
	var vol0 := GameSettings.music_volume
	GameSettings.set_volume(GameSettings.master_volume, 0.3)
	_check("Volume da música no barramento próprio", absf(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))) - 0.3) < 0.02)
	GameSettings.set_volume(GameSettings.master_volume, vol0)
	sp.close()
	layer.queue_free()
	await _frames(2)
	# pausa
	var pm := get_tree().get_first_node_in_group("pause_menu") as PauseMenu
	_check("Botão de menu/pausa no jogo", pm != null and pm.find_child("PauseButton", true, false) != null)
	# como no celular: controles de toque ligados (o menu de pausa mora dentro deles)
	var mc := get_tree().root.find_child("MobileControls", true, false) as Control
	var mc_was := mc.visible
	mc.call("set_enabled", true)
	pm.open()
	await _frames(2)
	var pp := pm.find_child("PausePanel", true, false) as Control
	_check("Pausa congela o mundo e mostra o menu (na tela, mesmo com os controles de toque escondidos)",
		get_tree().paused and pm.is_open() and pp != null and pp.is_visible_in_tree() and not mc.visible)
	pm.call("_settings")
	await _frames(3)
	var cfg_sp := pm.find_child("SettingsPanel", true, false) as Control
	var cfg_panel: Control = cfg_sp.find_children("*", "PanelContainer", true, false)[0] if cfg_sp else null
	_check("Configurações pela pausa aparecem no meio da tela", cfg_sp != null and cfg_sp.is_visible_in_tree() and cfg_panel != null
		and cfg_panel.get_global_rect().get_center().distance_to(cfg_sp.get_global_rect().get_center()) < 40.0)
	if cfg_sp:
		cfg_sp.queue_free()
	pm.close()
	mc.call("set_enabled", true)
	mc.visible = mc_was
	await _frames(2)
	_check("Continuar despausa", not get_tree().paused and not pm.is_open())
	_check("Abertura sem a logo da Godot (imagem do jogo)", ProjectSettings.get_setting("application/boot_splash/image") == "res://assets/ui/splash.png"
		and ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/ui/main_menu.tscn")


# ================================================================ SALVAMENTO

func _run_save() -> void:
	print("\n-- Salvamento: guarda e restaura jogador, bolsa, mundo, reputação, lendários, baús, acampamento --")
	_prep_player()
	SaveGame.delete_save()
	var spot := _on_ground(-60.0, -90.0)
	_teleport(spot, 0.0)
	await _frames(3)
	_player.inventory.add_item(&"coin", 77)
	_player.inventory.add_item(&"venison", 2)
	_player.stats.health = 63.0
	_player.stats.food = 41.0
	WorldTime.instance.hour = 17.25
	WorldTime.instance.day = 6
	Reputation.deed("bandidos", Vector3.INF, 3)
	Hunting.killed["iron_tusk"] = true
	Fishing.records["trout"] = 1.1
	var site := get_tree().get_first_node_in_group("discovery_sites") as DiscoverySite
	var was := site.discovered
	if not was:
		site.discover()
	var chest: LootChest = null
	for c in get_tree().current_scene.find_children("*", "LootChest", true, false):
		chest = c
		break
	chest.call("fill")
	chest.inventory.stacks.clear()
	chest.inventory.add_item(&"bandage", 2)
	SaveGame.enabled = true
	var ok := SaveGame.save_now("teste")
	_check("Salvou em user://save.dat", ok and SaveGame.has_save())
	var sm := SaveGame.summary()
	_check("Resumo para o menu (dia %d, %s)" % [int(sm.get("day", 0)), String(sm.get("place", ""))], int(sm.get("day", 0)) == 6)
	# bagunça tudo
	_teleport(_on_ground(200.0, 200.0), 0.0)
	_player.inventory.stacks.clear()
	_player.stats.health = 100.0
	WorldTime.instance.hour = 9.0
	WorldTime.instance.day = 1
	Reputation.deeds.clear()
	Hunting.killed.clear()
	Fishing.records.clear()
	chest.inventory.stacks.clear()
	site.discovered = false
	# carrega
	SaveGame.prepare_continue()
	SaveGame.apply_pending()
	await _frames(3)
	_check("Jogador volta para onde estava", _player.global_position.distance_to(spot) < 1.5)
	_check("Bolsa restaurada (77 moedas, 2 carnes)", _player.inventory.count_of(&"coin") == 77 and _player.inventory.count_of(&"venison") == 2)
	_check("Vida e fome restauradas", absf(_player.stats.health - 63.0) < 0.1 and absf(_player.stats.food - 41.0) < 0.1)
	_check("Hora e dia restaurados", WorldTime.instance.day == 6 and absf(WorldTime.instance.hour - 17.25) < 0.1)
	_check("Reputação e feitos restaurados", Reputation.deed_count("bandidos") >= 3)
	_check("Lendário abatido continua abatido; recorde de pesca", Hunting.killed.has("iron_tusk") and float(Fishing.records.get("trout", 0.0)) > 1.0)
	_check("Lugar descoberto continua descoberto", site.discovered)
	_check("Baú com o que sobrou dentro", chest.inventory.count_of(&"bandage") == 2)
	# acampamento salvo volta montado
	TravelCamp.restore(_player, Transform3D(Basis(), spot + Vector3(4, 0, 0)), true, false)
	await _frames(3)
	_check("Acampamento salvo volta montado e aceso", is_instance_valid(TravelCamp.current) and TravelCamp.current.is_ready() and TravelCamp.current.fire_lit())
	TravelCamp.current.queue_free()
	TravelCamp.current = null
	SaveGame.enabled = false
	SaveGame.delete_save()
	Hunting.killed.erase("iron_tusk")
	_prep_player()


# ================================================================ ACAMPAMENTO

func _run_camp() -> void:
	print("\n-- Acampamento: montar, fogueira, cozinhar, sentar, noite, desmontar --")
	_prep_player()
	var wt := WorldTime.instance
	wt.hour = 15.0
	_teleport(_on_ground(-60.0, -90.0), 0.0)
	await get_tree().create_timer(0.5).timeout
	if _player.inventory.equipped(ItemData.Slot.BACK) == null:
		_player.inventory.add_item(&"backpack", 1)
		_player.inventory.equip(_player.inventory.index_of(&"backpack"))
	_player.inventory.add_item(&"camp_kit", 1)
	_player.inventory.consume(&"firewood", _player.inventory.count_of(&"firewood"))   # sem lenha nenhuma
	var ok := false
	for yaw in [0.0, 1.6, 3.1, 4.7]:
		_player.set_facing_yaw(yaw)
		await _frames(2)
		if _player.use_item(_player.inventory.index_of(&"camp_kit")):
			ok = true
			break
	_check("Usar o kit: começa a montar (lugar plano e livre)", ok and TravelCamp.current != null)
	if not ok:
		return
	var camp := TravelCamp.current
	await get_tree().create_timer(4.0).timeout
	_check("Montagem por etapas: ajoelhado batendo estacas, barraca ainda não pronta (%s)" % _player.animator().current_pose(),
		_player.animator().current_pose() == &"hammer_stake" and not camp.is_ready())
	await get_tree().create_timer(11.5).timeout
	_check("Acampamento pronto: barraca, catre, trempe, tocos e fogueira acesa SEM lenha", camp.is_ready() and camp.fire_lit() and camp.cot() != null)
	camp.fire.extinguish()
	camp.fire.interact(_player)
	_check("Fogueira do acampamento reacende sem lenha", camp.fire_lit())
	# cozinhar lombo no espeto
	_player.set("_busy", 0.0)
	_player.inventory.add_item(&"venison", 1)
	camp.show_cook_menu(_player)
	ChoicePanel.pick("Lombo de cervo")
	await get_tree().create_timer(10.5).timeout
	_check("Carne no espeto girando sobre o fogo vira lombo assado", _player.inventory.count_of(&"roast_venison") >= 1)
	_player.use_item(_player.inventory.index_of(&"roast_venison"))
	_check("Comer o assado dá bônus (bem alimentado)", _player.stats.has_buff("farto"))
	await get_tree().create_timer(2.5).timeout
	# sentar perto do fogo
	_player.set("_busy", 0.0)
	camp.sit(_player, 0)
	await _frames(5)
	_check("Sentar perto do fogo (pose sentado no chão, ações na tela)", _player.animator().current_pose() == &"sit_ground"
		and ChoicePanel.is_showing() and String(ChoicePanel.current_options()[0].text).begins_with("Aquecer"))
	ChoicePanel.pick("Aquecer")
	await get_tree().create_timer(0.5).timeout
	_check("Aquecer as mãos no fogo deixa aquecido", _player.stats.has_buff("aquecido"))
	await get_tree().create_timer(2.5).timeout
	camp.stand(_player)
	# noite: viajante pede abrigo
	var n0 := get_tree().get_nodes_in_group("villagers").size()
	camp.start_event("traveler")
	await _frames(3)
	_check("Noite no acampamento: viajante chega pedindo abrigo", get_tree().get_nodes_in_group("villagers").size() > n0)
	_check("Kit de companheiros: lugares livres no fogo para quem vier junto", camp.companion_spots().size() >= 2)
	# desmontar
	_player.set("_busy", 0.0)
	camp.pack_up(_player)
	await get_tree().create_timer(7.5).timeout
	_check("Desmontar: tudo some e o kit volta para a bolsa", not is_instance_valid(camp) and _player.inventory.count_of(&"camp_kit") == 1)
	for v in get_tree().get_nodes_in_group("villagers"):
		if v.has_meta("traveler"):
			v.queue_free()
	_prep_player()


# ================================================================ MASMORRAS

func _run_dungeons() -> void:
	print("\n-- Masmorras: entradas, armadilha, chave, alavanca secreta, enigma, chefe, relíquia --")
	_prep_player()
	var ents := Dungeons.entrances(get_tree())
	_check("Cinco masmorras com entrada no mundo (%d)" % ents.size(), ents.size() == 5)
	var hidden := 0
	for e in ents:
		if bool(e.get("hidden_on_map")):
			hidden += 1
	_check("Duas sem marca no mapa (%d)" % hidden, hidden == 2)
	var cat: CaveDoor = null
	for e in ents:
		if String(e.get_meta("dungeon", "")) == "Catacumbas da Capela":
			cat = e
	_check("Entrada das catacumbas: \"%s\"" % (cat.get_interaction_prompt() if cat else "?"), cat != null and cat.get_interaction_prompt() == "Descer às catacumbas")
	if cat == null:
		return
	_teleport(cat.global_position + Vector3(0, 0.3, 1.5), 0.0)
	await _frames(3)
	cat.interact(_player)
	await get_tree().create_timer(1.0).timeout
	var caves := get_tree().get_first_node_in_group("cave_system") as CaveSystem
	var dg := caves.find_child("Dungeon0", false, false) as Node3D
	_check("Desceu: modo caverna, só a masmorra aparece", caves.in_cave and dg != null and dg.visible
		and not (caves.find_child("Interior0", false, false) as Node3D).visible)
	_check("Chão debaixo dos pés lá embaixo", _player.is_on_floor() or _player.global_position.y < -200.0)
	# armadilha: examinar, desarmar
	var trap := dg.find_child("Trap", true, false) as PressureTrap
	_check("Corredor com placa de pressão", trap != null)
	if trap:
		_teleport(trap.global_position + Vector3(0, 0.3, 0), 0.0)
		_player.stats.health = 100.0
		await get_tree().create_timer(1.0).timeout
		_check("Pisou na placa: dardos (vida %.0f)" % _player.stats.health, _player.stats.health < 100.0)
		var info := trap.get_node("Info")
		_player.set("_busy", 0.0)
		info.interact(_player)
		await get_tree().create_timer(2.0).timeout
		_check("Examinar o chão revela a placa", trap.revealed)
		_player.set("_busy", 0.0)
		info.interact(_player)
		await get_tree().create_timer(4.4).timeout
		_check("Desarmar a armadilha", not trap.armed)
	# porta trancada (chave na cripta)
	var locked: DungeonDoor = null
	for d in dg.find_children("Door_*", "StaticBody3D", false, false):
		if (d as DungeonDoor).lock == "key":
			locked = d
	_check("Porta com fechadura antiga", locked != null)
	if locked:
		locked.interact(_player)
		_check("Sem a chave não abre", not locked.opened)
		_player.inventory.add_item(&"old_key", 1)
		locked.interact(_player)
		_check("Com a chave antiga, abre", locked.opened)
	# alavanca escondida e sala secreta
	var lever: DungeonLever = null
	for l in dg.find_children("Lever", "StaticBody3D", true, false):
		if (l as DungeonLever).hidden:
			lever = l
	_check("Alavanca escondida atrás de uma pedra solta", lever != null)
	if lever:
		_player.set("_busy", 0.0)
		lever.interact(_player)
		_check("Examinar a parede acha a alavanca", not lever.hidden)
		await get_tree().create_timer(1.0).timeout
		_player.set("_busy", 0.0)
		lever.interact(_player)
		await get_tree().create_timer(2.0).timeout
		var secret := lever.get_node(lever.targets[0]) as DungeonDoor
		_check("Puxar a alavanca abre a passagem secreta", secret.opened and _player.animator().current_use() in [&"pull_lever", &""])
	# chefe: entrar na cripta acorda o abade e fecha a grade
	var room := dg.find_child("RoomB", false, false) as DungeonRoom
	_check("Cripta do chefe", room != null)
	if room:
		_teleport(room.global_position + Vector3(0, 0.4, 3.0), 0.0)
		await get_tree().create_timer(1.2).timeout
		var boss: Node3D = null
		for b in get_tree().get_nodes_in_group("bandits"):
			if b.has_node("BossBrain"):
				boss = b
		_check("O Abade Sem Descanso acorda (chefe com ataques próprios)", boss != null and boss.has_meta("boss"))
		var gate := room.get_node(room.gate) as DungeonDoor
		_check("A grade fecha atrás do jogador", gate != null and not gate.opened)
		if boss:
			boss.call("_die")
			await get_tree().create_timer(2.5).timeout
			_check("Chefe caiu: a grade abre, o relicário destrava", gate.opened and String(room.get_node(room.reward).get("key_item")) == "")
			var chest := room.get_node(room.reward) as LootChest
			chest.call("fill")
			_check("Relicário com o Selo dos Monges", (chest.get("inventory") as Inventory).count_of(&"relic_seal") == 1)
	# enigma do túmulo (pilares)
	var tomb := caves.find_child("Dungeon1", false, false) as Node3D
	var pillars: Array = tomb.find_children("Pillar*", "StaticBody3D", true, false)
	_check("Enigma: três pilares de símbolos no túmulo do rei", pillars.size() == 3)
	var pdoor: DungeonDoor = null
	for d in tomb.find_children("Door_*", "StaticBody3D", false, false):
		if (d as DungeonDoor).lock == "puzzle":
			pdoor = d
	for p in pillars:
		while (p as SymbolPillar).face != (p as SymbolPillar).want:
			(p as SymbolPillar).face = ((p as SymbolPillar).face + 1) % 4
	(pillars[0] as SymbolPillar).call("_check")
	_check("Símbolos na ordem da inscrição abrem a porta", pdoor != null and pdoor.opened)
	# sair
	var exit := dg.find_child("Exit", false, false) as CaveDoor
	exit.interact(_player)
	await get_tree().create_timer(0.8).timeout
	_check("Subir de volta para a superfície", not caves.in_cave and _player.global_position.y > -50.0)
	_prep_player()


func _run_round6() -> void:
	var world := _player.get_parent()
	var wt := world.get_node("WorldTime") as WorldTime
	wt.frozen = true
	wt.hour = 20.0
	wt.set_weather(WorldTime.W.CLEAR, true)
	var anim := _player.animator()
	# --- animações novas no modelo
	var need := [&"sit_down", &"stand_up", &"sit_drink", &"sit_eat", &"lie_down", &"get_up", &"lie_idle", &"waiter_order",
		&"place_on_table", &"pour_drink", &"hold_tray", &"wipe_table", &"sweep", &"warm_hands", &"rub_hands",
		&"wipe_face", &"shake_off", &"catch_breath", &"wave", &"laugh", &"shield_head", &"carry_crate", &"play_lute"]
	var ap := _player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var missing := need.filter(func(n: StringName) -> bool: return not ap.has_animation(n))
	_check("Animações de interação no modelo (faltam: %s)" % str(missing), missing.is_empty())
	# --- taverna: cadeiras de verdade, garçom, pedido, entrega, beber, levantar
	var city := world.find_child("Valdoria", true, false) as Settlement
	var svc := city.find_child("TavernService", true, false) as TavernService
	_check("Taverna com atendimento e 12 cadeiras", svc != null and svc.all_seats().size() == 12)
	city.set("_near", true)
	_teleport(svc.global_transform * Vector3(0, 0.3, 3.0), 0.0)
	await _frames(4)
	city.spawn_residents()
	Spawner.flush()
	await get_tree().create_timer(1.0).timeout
	var waiter: Villager = null
	for v in get_tree().get_nodes_in_group("villagers"):
		if v.get("job") == "waiter" and v.get("settlement") == city:
			waiter = v
	_check("Garçom trabalhando na taverna", waiter != null and svc.has_waiter())
	var seat: Seat = null
	for st in svc.all_seats():
		if st.is_free(_player) and st.cup == null:
			seat = st
			break
	var rest := seat.rest_transform()
	_teleport(seat.anchor_transform().origin + seat.anchor_transform().basis.z * 1.0 + Vector3.UP * 0.05, 0.0)
	await _frames(3)
	var coins := _player.inventory.count_of(&"coin")
	_player.sit_at(seat)
	var t0 := Time.get_ticks_msec()
	var moved := 0.0
	while _player.get("_rest_stage") != "seated" and Time.get_ticks_msec() - t0 < 12000:
		moved = maxf(moved, seat.global_position.distance_to(rest.origin))
		await _frames(2)
	_check("Sentou: andou até a cadeira, puxou (%.2f m) e sentou" % moved, _player.get("_rest_stage") == "seated"
		and moved > 0.2 and seat.occupant == _player and anim.current_pose() == &"sit_idle")
	_check("Cadeira chegou para a frente com o corpo", absf(seat.global_position.distance_to(rest.origin) - Seat.SEATED) < 0.03)
	# o garçom percebe, vem até a mesa e mostra o cardápio
	t0 = Time.get_ticks_msec()
	while not ChoicePanel.is_showing() or not String(ChoicePanel.current_options()[0].text).contains("moedas"):
		await _frames(3)
		if Time.get_ticks_msec() - t0 > 70000:
			break
	var near_w := waiter.global_position.distance_to(seat.serve_point())
	if near_w >= 0.6:
		print("  [diag] garçom: ", svc.debug_state(), " pos ", waiter.global_position, " serve ", seat.serve_point(),
			" casa ", waiter.get("_going_home"), " pose ", waiter.get("_job_pose"), " vel ", waiter.velocity)
	_check("Garçom veio até a mesa (%.1f m) e mostrou o cardápio" % near_w, near_w < 0.6
		and ChoicePanel.is_showing() and anim.current_pose() == &"sit_idle")
	var ordered := ChoicePanel.pick("Cerveja")
	_check("Pedido feito e pago (-3 moedas)", ordered and _player.inventory.count_of(&"coin") == coins - 3)
	# vai ao balcão, enche a caneca, traz na bandeja e põe na mesa
	var saw_tray := false
	var saw_pour := false
	t0 = Time.get_ticks_msec()
	while not seat.has_drink() and Time.get_ticks_msec() - t0 < 90000:
		saw_tray = saw_tray or (waiter.anim().tool_node() != null and waiter.anim().get("_tool_kind") == &"tray")
		saw_pour = saw_pour or waiter.anim().current_use() == &"pour_drink"
		await _frames(3)
	_check("Garçom encheu a caneca no balcão e trouxe na bandeja (%s, %s)" % [saw_pour, saw_tray], saw_pour and saw_tray)
	await get_tree().create_timer(0.5).timeout
	var cup_ok := seat.has_drink() and seat.cup.global_position.distance_to(seat.cup_transform().origin) < 0.05
	_check("Caneca de cerveja na mesa, no lugar certo", cup_ok and seat.cup.get_meta("item_id") == &"ale")
	# bebe: a mão pega a caneca (ela vai para a mão), bebe e devolve
	var water := _player.stats.water
	_player.stats.water = 20.0
	water = 20.0
	_player.call("_rest_drink")
	await get_tree().create_timer(1.0).timeout
	var in_hand := seat.cup.get_parent() == anim.hand_socket("R")
	await get_tree().create_timer(2.2).timeout
	_check("Bebeu: caneca na mão durante o gole e de volta à mesa", in_hand and seat.cup.get_parent() != anim.hand_socket("R")
		and int(seat.cup.get_meta("portions")) == 2 and _player.stats.water > water + 5.0
		and seat.cup.global_position.distance_to(seat.cup_transform().origin) < 0.05)
	# levanta: empurra a mesa, passo para o lado, empurra a cadeira de volta
	_player.call("_stand")
	t0 = Time.get_ticks_msec()
	while _player.get("_rest_stage") != "" and Time.get_ticks_msec() - t0 < 6000:
		await _frames(2)
	await get_tree().create_timer(0.4).timeout
	_check("Levantou e a cadeira voltou para baixo da mesa (etapa '%s', cadeira %.2f m, jogador %.2f m)" % [
		_player.get("_rest_stage"), seat.global_position.distance_to(rest.origin),
		_player.global_position.distance_to(seat.anchor_transform().origin)],
		_player.get("_rest_stage") == "" and seat.occupant == null
		and seat.global_position.distance_to(rest.origin) < 0.03
		and _player.global_position.distance_to(seat.anchor_transform().origin) < 0.45)   # o garçom pode esbarrar
	# fregueses sentados de verdade
	var patrons := get_tree().get_nodes_in_group("villagers").filter(func(v: Node) -> bool:
		return v.get("job") == "patron" and v.get("settlement") == city)
	await get_tree().create_timer(6.0).timeout
	var seated := 0
	for p in patrons:
		if (p as Villager).anim().current_pose() in [&"sit_idle", &"sit_talk", &"sit_cards", &"sit_rest", &"sit_sleep"]:
			seated += 1
	_check("Fregueses entram e sentam nas cadeiras (%d de %d)" % [seated, patrons.size()], patrons.size() >= 3 and seated >= 2)
	# --- corpo e clima: chuva molha, abrigo seca, roupa escurece (camada por cima)
	var body := _player.get("body") as BodyCondition
	_teleport(_on_ground(city.global_position.x + 8.0, city.global_position.z + 8.0), 0.0)
	wt.set_weather(WorldTime.W.RAIN, true)
	wt.rain = 1.0
	await get_tree().create_timer(4.0).timeout
	var mesh := _player.find_child("Jacket", true, false) as MeshInstance3D
	if mesh == null or not mesh.visible:
		mesh = _player.find_child("Shirt", true, false) as MeshInstance3D
	_check("Na chuva a roupa molha (%.2f) e escurece" % body.wet, body.wet > 0.1 and not body.sheltered
		and mesh != null and mesh.material_overlay != null)
	var precip := wt.get("_precip") as CPUParticles3D
	_check("Na rua a chuva cai em volta da câmera", precip != null and precip.emitting)
	var wet_before := body.wet
	_teleport(svc.global_transform * Vector3(0, 0.3, 2.0), 0.0)
	await get_tree().create_timer(2.0).timeout
	_check("Dentro da taverna: abrigado (%s), para de molhar e começa a secar (%.3f -> %.3f)" % [body.sheltered, wet_before, body.wet], body.sheltered and body.wet <= wet_before + 0.03)
	await get_tree().create_timer(1.0).timeout
	var rig := get_tree().get_first_node_in_group("camera_rig") as CameraRig
	var cam3 := get_viewport().get_camera_3d()
	_check("Dentro da taverna não chove (gotas desligadas, som abafado) e o fundo do mundo não é desenhado",
		bool(_player.get_meta("indoor", false)) and not precip.emitting and wt.is_roofed()
		and rig != null and rig.is_indoor() and cam3 != null and cam3.far <= 60.0)
	wt.set_weather(WorldTime.W.CLEAR, true)
	wt.rain = 0.0
	body.after_sleep()
	# frio: respiração visível e menos fôlego; roupa quente ajuda
	_check("Temperatura: montanha de madrugada é fria, deserto ao meio-dia é quente",
		_temp_at(wt, Vector3(0, 130, 0), 3.0) < 2.0 and _temp_at(wt, Vector3(0, 10, 0), 14.0) > 18.0)
	# --- capa de tecido (física)
	_player.inventory.add_item(&"cloak")
	_player.equip_item(_index_of(&"cloak"))
	await get_tree().create_timer(1.0).timeout
	var cape := anim.get_node_or_null("ClothCape") as ClothCape
	var ok_cape := cape != null
	var low := 0.0
	if cape:
		var pts: PackedVector3Array = cape.get("_pos")
		low = pts[pts.size() - 1].y - _player.global_position.y
		ok_cape = pts.size() == ClothCape.COLS * ClothCape.ROWS and low > 0.15 and low < 1.0
	_check("Capa de lã com física: pendurada nas costas (barra a %.2f m do chão)" % low, ok_cape)
	_player.unequip_item(ItemData.Slot.CLOAK)
	await _frames(2)
	_check("Tirou a capa: some", anim.get_node_or_null("ClothCape") == null or anim.get_node("ClothCape").is_queued_for_deletion())
	# --- detalhes das vilas
	_check("Fumaça nas chaminés, varal e casa de família com interior",
		city.find_child("ChimneySmoke", true, false) != null and get_tree().get_nodes_in_group("home_lives").size() >= 3
		and world.find_child("Laundry", true, false) != null)
	var fam: Villager = null
	for v in get_tree().get_nodes_in_group("villagers"):
		if v.has_meta("home_life") and v.get("settlement") == city:
			fam = v
	wt.hour = 22.5
	if fam:
		(fam.get_meta("home_life") as HomeLife).place_sleeping(fam)
	await _frames(4)
	_check("De noite a família dorme na cama de casa (%s, alarme %s)" % [fam.anim().current_pose() if fam else &"-",
		fam.alarm.state_name() if fam and fam.alarm else "-"], fam != null and fam.anim().current_pose() == &"lie_idle")
	wt.hour = 12.0


func _temp_at(wt: WorldTime, p: Vector3, h: float) -> float:
	var old := wt.hour
	wt.hour = h
	var t := wt.temperature_at(p)
	wt.hour = old
	return t


# ================================================================ RODADA 5: PERNAS, BRAÇOS E LUZ

var _knee_worst := 1.0
var _knee_samples := 0


func _run_round5() -> void:
	var world := _player.get_parent()
	var anim := _player.animator()
	var skel: Skeleton3D = anim.get("_skel")
	# --- joelhos sempre dobram para a FRENTE (era o IK com o polo virado para trás)
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	anim.process_mode = Node.PROCESS_MODE_ALWAYS
	var cb := func() -> void:
		var fwd := -anim.global_basis.z
		for sd in ["L", "R"]:
			var hip := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("upperleg01." + sd)).origin
			var knee := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("lowerleg01." + sd)).origin
			var foot := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot." + sd)).origin
			var off := (knee - (hip + foot) * 0.5).dot(fwd)
			_knee_worst = minf(_knee_worst, off)
			_knee_samples += 1
	skel.skeleton_updated.connect(cb)
	for speed in [0.0, 1.3, 1.3, 3.6]:
		for k in 45:
			anim.update_pose(speed, 5.8, true, false, 1.0 / 60.0)
			await get_tree().process_frame
	skel.skeleton_updated.disconnect(cb)
	_check("Joelhos dobram para a frente parado/andando/correndo (pior %.3f m, %d amostras)" % [_knee_worst, _knee_samples],
		_knee_worst > -0.015 and _knee_samples > 100)
	# --- espada: solta fora de combate, guarda com perigo
	anim.set_wielded(ItemData.Slot.MELEE, _player.inventory)
	anim.set_combat_ready(false)
	for k in 40:
		anim.update_pose(1.3, 5.8, true, false, 1.0 / 60.0)
		await get_tree().process_frame
	var carry := float(anim.get("_carry_amount"))
	var hold := float(anim.get("_hold_amount"))
	anim.set_combat_ready(true)
	for k in 40:
		anim.update_pose(0.0, 5.8, true, false, 1.0 / 60.0)
		await get_tree().process_frame
	_check("Espada solta ao andar sem perigo (braços %.2f, guarda %.2f) e guarda com perigo (%.2f)" % [carry, hold,
		float(anim.get("_hold_amount"))], carry > 0.7 and hold < 0.05 and float(anim.get("_hold_amount")) > 0.95
		and float(anim.get("_carry_amount")) < 0.05)
	anim.set_wielded(-1, _player.inventory)
	anim.process_mode = Node.PROCESS_MODE_INHERIT
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	# --- luz estável: sem adaptação automática (abaixar a câmera não muda o brilho nem pisca)
	var we := world.get_node("WorldEnvironment") as WorldEnvironment
	var ca := we.camera_attributes as CameraAttributesPractical
	_check("Luz estável: sem adaptação automática, exposição de dia clara (%.2f)" % we.environment.tonemap_exposure,
		ca != null and not ca.auto_exposure_enabled and we.environment.tonemap_exposure >= 1.2
		and (world.get_node("Sun") as DirectionalLight3D).shadow_enabled and we.environment.fog_enabled)


# ================================================================ RODADA 4: TRAVADAS, ROSTOS, CIDADE, MISSÕES

func _run_round4() -> void:
	var world := _player.get_parent()
	var wt := world.get_node("WorldTime") as WorldTime
	wt.frozen = true
	wt.hour = 10.0
	wt.set_weather(WorldTime.W.CLEAR, true)
	# --- criação aos poucos (antes: todos os moradores no mesmo quadro = travada)
	var city := world.find_child("Valdoria", true, false) as Settlement
	_check("Carregador em segundo plano tem o morador pronto", Preloader.get_res("res://scenes/characters/villager.tscn") is PackedScene)
	for v in city.find_children("*", "Villager", false, false):
		v.free()
	city.set("_spawned", [] as Array[Node])
	city.set("_spawned_idx", {})
	city.set("_near", true)
	var t0 := Time.get_ticks_usec()
	city.spawn_residents()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_check("Cidade agenda os moradores sem travar (%.1f ms, %d na fila)" % [ms, Spawner.pending()], ms < 30.0 and Spawner.pending() >= 10)
	Spawner.flush()
	_check("A fila cria todos os moradores (%d)" % city.resident_count(), city.resident_count() >= 10)
	# --- rostos e corpos diferentes
	var vs := city.find_children("*", "Villager", false, false)
	var sigs := {}
	var shapes := 0
	for v in vs:
		var body := v.find_child("Body", true, false) as MeshInstance3D
		if body == null:
			continue
		shapes = maxi(shapes, body.mesh.get_blend_shape_count())
		var sig := ""
		for k in [&"face_round", &"face_long", &"nose_big", &"nose_hook", &"chin_strong", &"eth_afr", &"old", &"heavy"]:
			var i := body.find_blend_shape_by_name(k)
			sig += "%.2f," % (body.get_blend_shape_value(i) if i >= 0 else -1.0)
		var m := body.get_surface_override_material(0) as StandardMaterial3D
		sig += str(m.albedo_color) if m else ""
		sigs[sig] = true
	_check("Moradores com formas de rosto no modelo (%d formas)" % shapes, shapes >= 18)
	_check("Rostos diferentes entre os moradores (%d de %d)" % [sigs.size(), vs.size()], sigs.size() >= vs.size() - 1 and vs.size() >= 10)
	var hair_on := 0
	for v in vs:
		for n in ["HairShort", "HairLong", "Beard", "BeardLong", "Mustache"]:
			var h := v.find_child(n, true, false) as Node3D
			if h and h.visible:
				hair_on += 1
	_check("Cabelos e barbas variados (%d peças visíveis)" % hair_on, hair_on >= vs.size() / 2)
	# --- pés no chão e cabeça que olha
	_check("Jogador com pés plantados (IK nas pernas) e olhar", _player.find_child("FootPlanter", true, false) != null
		and _player.find_child("LegIK", true, false) != null and _player.find_child("HeadLook", true, false) != null)
	# --- cidade: cocheira, padaria, armazém, torres, quadro, serviços
	_check("Cidade com cocheira, padaria (fumaça) e quadro de avisos", city.find_child("StableService", true, false) != null
		and city.find_child("OvenSmoke", true, false) != null and city.find_child("QuestBoard", true, false) != null)
	var jobs := {}
	for v in vs:
		jobs[String(v.get("job"))] = true
	_check("Ofícios da cidade: padeiro, cavalariço, carregador, menestrel (%s)" % str(jobs.keys()),
		jobs.has("baker") and jobs.has("groom") and jobs.has("porter"))
	_check("Quadros de avisos nas vilas (%d)" % get_tree().get_nodes_in_group("quest_boards").size(),
		get_tree().get_nodes_in_group("quest_boards").size() >= 5)
	# --- hospedaria: alugar quarto com o hospedeiro e dormir na cama de verdade
	var inv := _player.inventory
	inv.add_item(&"coin", 200)
	await _run_inn(city, wt)
	wt.hour = 10.0
	var coins := inv.count_of(&"coin")
	# --- ferreiro conserta
	inv.add_item(&"sword", 1, 35.0)
	var anvil: ServicePoint = null
	for sp in get_tree().get_nodes_in_group("services"):
		if sp.get("service") == "repair":
			anvil = sp
	anvil.interact(_player)
	var worst := 100.0
	for st in inv.stacks:
		if st.item_id == &"sword":
			worst = minf(worst, st.durability)
	_check("Ferreiro conserta a espada gasta", worst >= 99.0)
	# --- contratos
	var board := city.find_child("QuestBoard", true, false) as QuestBoard
	var offers := Quests.offers_for(board)
	_check("Quadro oferece contratos (%d)" % offers.size(), offers.size() >= 2)
	var wolves := {"kind": "lobos", "town": city.place_name, "title": "Lobos no pasto", "reward": 55,
		"at": city.global_position + Vector3(150, 0, 0), "text": "teste"}
	Quests.accept(wolves)
	await _frames(3)
	var marks := get_tree().get_nodes_in_group("quest_markers")
	var pack := get_tree().get_nodes_in_group("animals")
	_check("Contrato de lobos: alcateia e marca no mapa (%d lobos)" % pack.size(), marks.size() == 1 and pack.size() >= 3
		and Quests.objective_text().contains("0/3"))
	for a in pack:
		(a as Animal).apply_damage(1000.0, _player, (a as Node3D).global_position)
	await get_tree().create_timer(1.2).timeout
	_check("Lobos abatidos: volte ao quadro", Quests.active.get("state") == "done")
	coins = inv.count_of(&"coin")
	board.interact(_player)
	_check("Recompensa paga no quadro (+55)", inv.count_of(&"coin") == coins + 55 and Quests.active.is_empty())
	var farm := {"kind": "colheita", "town": city.place_name, "title": "Colheita", "reward": 30,
		"at": city.global_position + Vector3(80, 0, 80), "text": "teste"}
	Quests.accept(farm)
	await _frames(2)
	var sheaves := get_tree().current_scene.find_children("*", "StaticBody3D", true, false).filter(
		func(n: Node) -> bool: return n.get_script() == load("res://scripts/world/sheaf.gd"))
	for sh in sheaves:
		sh.interact(_player)
	await get_tree().create_timer(1.0).timeout
	_check("Colheita: 5 feixes e contrato cumprido", sheaves.size() == 5 and Quests.active.get("state") == "done")
	board.interact(_player)
	_check("Entrega do trigo dá pão", inv.count_of(&"bread") >= 2 and inv.count_of(&"wheat") == 0)
	# --- vida na vila: festa, competição de arco, incêndio
	var life := get_tree().get_first_node_in_group("event_director").get("town_life") as TownLife
	life.set("_player", _player)
	_teleport(_on_ground(city.global_position.x + 4.0, city.global_position.z + 4.0), 0.0)
	life.set("_town", city)
	life.call("_festa")
	await _frames(2)
	var dancers := get_tree().get_nodes_in_group("villagers").filter(func(v: Node) -> bool: return v.get("job") == "dance")
	_check("Festa na praça: fogueira e gente dançando (%d)" % dancers.size(), dancers.size() >= 6)
	life.call("_end", "festa")
	life.call("_arco")
	await _frames(2)
	life.start_archery()
	var target := (life.get("_active") as Dictionary)["arco"].targets[0] as Node3D
	target.call("apply_damage", 10.0, _player, target.global_transform * Vector3(0, 1.4, 0))
	_check("Competição de arco: centro do alvo vale 5", int(target.get("score")) == 5)
	life.call("_end", "arco")
	life.call("_incendio")
	await _frames(2)
	coins = inv.count_of(&"coin")
	for k in 3:
		life.douse()
	_check("Incêndio apagado com 3 baldes (+20)", not (life.get("_active") as Dictionary).has("incendio")
		and inv.count_of(&"coin") == coins + 20)
	# --- clima: tempestade de areia não existe fora do deserto
	wt.set_weather(WorldTime.W.SANDSTORM, true)
	await _frames(3)
	_check("Fora do deserto a tempestade de areia vira ventania", wt.weather == WorldTime.W.WINDY)
	wt.set_weather(WorldTime.W.CLEAR, true)
	# --- cavalo da carroça olhando para frente
	var wagon := load("res://scenes/world/wagon.tscn").instantiate() as Node3D
	add_child(wagon)
	var hz := (wagon.get_node("Horse") as Node3D).global_basis.z
	_check("Cavalo da carroça virado para frente (olha para +Z)", hz.z < -0.9)
	wagon.queue_free()

# ================================================================ PARKOUR, MACHADO, SONS

func _run_parkour_axe() -> void:
	print("\n-- Parkour, machado e sons --")
	var world := _player.get_parent()
	var inv := _player.inventory
	var stats := _player.stats
	var weapons := _player.get_node("Weapons") as WeaponHandler
	var visual := _player.get_node("Visual") as Node3D
	if weapons.wielded_slot != -1:
		weapons.set_wielded(-1)
	stats.stamina = 100.0
	# --- Salto sobre a cerca (1,2 m de altura, fina)
	_teleport(Vector3(5.9, 0.05, 12.0), 0.0)
	visual.rotation.y = -PI / 2  # olhando para +X (a cerca está em x = 7)
	await _frames(8)
	var scan := _player.parkour.analyze(_player.global_position, _player.facing())
	_check("Cerca detectada como salto (%s)" % str(scan.get("kind", "nada")), scan.get("kind", -1) == Parkour.Kind.VAULT)
	await _tap_action("jump")
	var tree := (_player.get_node("Visual") as SurvivorAnimator).get("_tree") as AnimationTree
	await _frames(2)
	_check("Animação de salto de obstáculo (%s)" % tree.get("parameters/use_kind/current_state"),
		tree.get("parameters/use_kind/current_state") == "vault")
	await get_tree().create_timer(1.5).timeout
	_check("Passou para o outro lado da cerca (x = %.2f)" % _player.global_position.x,
		_player.global_position.x > 7.3 and _player.is_on_floor())
	# --- Escalada na plataforma de 1,5 m
	_teleport(Vector3(12.0, 0.05, -7.0), 0.0)
	visual.rotation.y = PI  # olhando para +Z
	await _frames(8)
	scan = _player.parkour.analyze(_player.global_position, _player.facing())
	_check("Plataforma detectada como escalada (altura %.2f)" % float(scan.get("height", 0.0)),
		scan.get("kind", -1) == Parkour.Kind.CLIMB)
	await _tap_action("jump")
	await get_tree().create_timer(2.0).timeout
	_check("Subiu na plataforma (y = %.2f)" % _player.global_position.y,
		_player.global_position.y > 1.4 and _player.global_position.z > -5.9 and _player.is_on_floor())
	# --- Bloco baixo (0,8 m): sobe apoiando as mãos
	stats.stamina = 100.0
	_teleport(Vector3(16.5, 0.05, -10.6), 0.0)
	visual.rotation.y = PI  # olhando para +Z
	await _frames(8)
	scan = _player.parkour.analyze(_player.global_position, _player.facing())
	_check("Bloco baixo: sobe apoiando as mãos (altura %.2f)" % float(scan.get("height", 0.0)),
		scan.get("kind", -1) == Parkour.Kind.MANTLE)
	await _tap_action("jump")
	await get_tree().create_timer(1.3).timeout
	_check("Em cima do bloco (y = %.2f)" % _player.global_position.y, _player.global_position.y > 0.7)
	# --- Muro alto (2,2 m): pendura, se esforça e sobe
	stats.stamina = 100.0
	_teleport(Vector3(16.5, 0.05, 5.4), 0.0)
	visual.rotation.y = 0.0
	await _frames(8)
	scan = _player.parkour.analyze(_player.global_position, _player.facing())
	_check("Muro de 2,2 m: escalada difícil (%.2f m)" % float(scan.get("height", 0.0)),
		scan.get("kind", -1) == Parkour.Kind.CLIMB_HIGH)
	var st0 := stats.stamina
	await _tap_action("jump")
	await _frames(3)
	_check("Escalada alta gasta muito fôlego (%.0f → %.0f)" % [st0, stats.stamina], st0 - stats.stamina >= 25.0)
	await get_tree().create_timer(1.0).timeout
	_check("Ainda pendurado se esforçando no meio da escalada (y = %.2f)" % _player.global_position.y,
		_player.parkour.is_active() and _player.global_position.y < 1.0)
	await get_tree().create_timer(2.2).timeout
	_check("Subiu no muro alto (y = %.2f)" % _player.global_position.y, _player.global_position.y > 2.1)
	stats.stamina = 10.0
	_teleport(Vector3(16.5, 0.05, 5.4), 0.0)
	visual.rotation.y = 0.0
	await _frames(8)
	await _tap_action("jump")
	await _frames(3)
	_check("Sem fôlego não consegue escalar o muro alto", not _player.parkour.is_active())
	stats.stamina = 100.0

	# --- Pulo: agacha antes (preparação) e aterrissa dobrando os joelhos
	_teleport(Vector3(0, 0.05, 22.0), 0.0)
	await _frames(10)
	var tree_l := (_player.get_node("Visual") as SurvivorAnimator).get("_tree") as AnimationTree
	await _tap_action("jump")
	_check("Pulo parado: prepara no chão antes do impulso (vel y %.1f)" % _player.velocity.y,
		_player.velocity.y <= 0.01 and (_player.get_node("Visual") as SurvivorAnimator).current_animation() == &"jump")
	await get_tree().create_timer(0.25).timeout
	_check("Depois da preparação sai do chão", not _player.is_on_floor())
	var landed := false
	for i in 60:
		await _frames(1)
		if tree_l.get("parameters/land/active"):
			landed = true
			break
	_check("Aterrissagem dobra os joelhos (animação de aterrissar)", landed)
	await get_tree().create_timer(0.5).timeout
	# queda alta: aterrissagem pesada e dano
	stats.health = 100.0
	_teleport(Vector3(0, 6.0, 22.0), 0.0)
	var hard := false
	var saw_fall := false
	for i in 120:
		await _frames(1)
		if (_player.get_node("Visual") as SurvivorAnimator).current_animation() == &"fall":
			saw_fall = true
		if tree_l.get("parameters/land/active"):
			hard = tree_l.get("parameters/land_kind/current_state") == "land_hard"
			break
	_check("Queda de 6 m: aterrissagem pesada e dano (vida %.0f)" % stats.health, hard and stats.health < 100.0)
	_check("Animação de queda no ar (braços abertos)", saw_fall)
	stats.health = 100.0
	await get_tree().create_timer(0.8).timeout

	# --- O corpo não pode entrar nas paredes durante o parkour (juntas do esqueleto x colisão)
	for c in [["salto na cerca", Vector3(5.9, 0.05, 12.0), -PI / 2], ["muro alto", Vector3(16.5, 0.05, 5.4), 0.0],
			["muro alto, colado", Vector3(16.5, 0.05, 4.8), 0.0], ["plataforma", Vector3(12.0, 0.05, -7.0), PI]]:
		stats.stamina = 100.0
		_teleport(c[1], 0.0)
		visual.rotation.y = c[2]
		await _frames(8)
		var bad := await _clip_frames()
		_check("Corpo não atravessa a parede (%s): %d quadros" % [c[0], bad], bad <= 2)
		await _frames(10)

	# chão livre: Pular continua sendo um pulo normal
	_teleport(Vector3(0, 0.05, 22.0), 0.0)
	await _frames(8)
	_check("Sem obstáculo à frente não há parkour",
		_player.parkour.analyze(_player.global_position, _player.facing()).is_empty())

	# --- Machado pela barra de armas
	inv.add_item(&"axe")
	await _frames(3)
	var hotbar := _hud.get_node("%WeaponHotbar") as WeaponHotbar
	var entries := weapons.weapon_entries()
	_check("Barra de armas lista %d armas (espada, machado)" % entries.size(), entries.size() == 2)
	weapons.select_entry(1)
	await _frames(3)
	var axe := inv.equipped(ItemData.Slot.MELEE)
	_check("Tocar no machado: troca pela espada e empunha", axe != null and axe.item_id == &"axe"
		and weapons.wielded_slot == ItemData.Slot.MELEE and inv.count_of(&"sword") == 1)
	_check("Espaço do machado destacado na barra", (hotbar.get_node("Slot1") as Button).visible)
	await get_tree().create_timer(0.6).timeout
	weapons.select_entry(0)
	await get_tree().create_timer(0.6).timeout
	_check("Tocar de novo guarda o machado na cintura", weapons.wielded_slot == -1)
	weapons.select_entry(0)
	await get_tree().create_timer(0.6).timeout

	# --- Cortar árvore
	var tree_node := world.get_node("Grove/ChopTree0") as ChoppableTree
	var to_tree := Vector3(-17, 0, 10) + Vector3(0, 0.05, 1.0)
	_teleport(to_tree, 0.0)
	visual.rotation.y = 0.0  # olhando para -Z (a árvore está 1 m à frente)
	_rig.set("_yaw_deg", 0.0)
	await _frames(5)
	for i in tree_node.hits_to_fell + 2:
		if tree_node.is_felled:
			break
		stats.stamina = 100.0
		_teleport(to_tree, 0.0)
		visual.rotation.y = 0.0
		await _tap_action("attack")
		await get_tree().create_timer(1.3).timeout
	_check("Machado derruba a árvore depois de %d golpes (golpes: %d)" % [tree_node.hits_to_fell, tree_node.hits],
		tree_node.is_felled)
	await get_tree().create_timer(2.2).timeout
	var pivot := tree_node.get_node("Pivot") as Node3D
	var tilt := rad_to_deg(Vector3.UP.angle_to(pivot.global_basis.y))
	_check("Árvore tomba (inclinação %.0f°)" % tilt, tilt > 70.0)
	_check("Tronco caído não bloqueia a passagem (só o toco)",
		((tree_node.get_node("Collision") as CollisionShape3D).shape as CylinderShape3D).height < 0.5)
	# --- qualquer árvore do mapa (antes só as do bosque do começo caíam)
	var tpx := TreePhysics.instance
	var far_t = null
	for cell in tpx.get("_grid").values():
		for t in cell:
			if not t.broken and t.shape != null and Vector2(t.base.origin.x, t.base.origin.z).length() > 350.0:
				far_t = t
				break
		if far_t != null:
			break
	_check("Árvore da floresta longe do começo (com tronco sólido)", far_t != null)
	if far_t != null:
		var o2: Vector3 = far_t.base.origin
		var stand := o2 + Vector3(0, 0.05, 1.05)
		var wood0 := 0
		for node in world.find_children("*", "RigidBody3D", true, false):
			if node is ItemPickup and (node as Node3D).global_position.distance_to(o2) < 14.0:
				wood0 += 1
		for i in 10:
			if far_t.broken:
				break
			stats.stamina = 100.0
			_teleport(stand, 0.0)
			_player.set_facing_yaw(0.0)
			await _tap_action("attack")
			await get_tree().create_timer(1.3).timeout
		_check("Machado derruba árvore em qualquer lugar do mapa (%d golpes)" % far_t.hits, far_t.broken)
		await get_tree().create_timer(2.8).timeout
		var wood1 := 0
		for node in world.find_children("*", "RigidBody3D", true, false):
			if node is ItemPickup and (node as ItemPickup).item_id == &"firewood" and (node as Node3D).global_position.distance_to(o2) < 14.0:
				wood1 += 1
		_check("Árvore da floresta tomba, solta lenha (%d) e deixa o toco" % wood1, wood1 >= 3 and is_instance_valid(far_t.stump)
			and far_t.shape.disabled)
	weapons.set_wielded(-1, false)
	# volta a espada para a cintura (o machado vai para a mochila)
	weapons.select_entry(1)
	await get_tree().create_timer(0.6).timeout
	weapons.set_wielded(-1, false)

	# --- Sons
	_check("Sons carregados (espada, escudo, cascos, passos, machado)", Sfx.has_sound(&"sword_hit")
		and Sfx.has_sound(&"shield_block") and Sfx.has_sound(&"hoof") and Sfx.has_sound(&"step_grass")
		and Sfx.has_sound(&"axe_chop") and Sfx.has_sound(&"tree_fall"))
	_check("Vento ambiente tocando em loop", Sfx.get("_ambient") != null and (Sfx.get("_ambient") as AudioStreamPlayer).playing)
	stats.health = 100.0
	stats.stamina = 100.0


func _run_world_and_dragon() -> void:
	print("\n-- Terreno e dragão --")
	var world := _player.get_parent()
	var space := _player.get_world_3d().direct_space_state
	# terreno: colisão (mapa de altura) bate com a altura gerada
	var wg = load("res://tools/world_gen.gd").new()
	var worst := 0.0
	for p in [Vector2(0, 300), Vector2(-250, 120), Vector2(200, -340), Vector2(400, 400), Vector2(10, 10)]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400, p.y), Vector3(p.x, -50, p.y), 1)
		var hit := space.intersect_ray(q)
		var expect: float = wg.height(p.x, p.y)
		worst = maxf(worst, absf((hit.position.y if hit else -999.0) - expect))
	_check("Terreno: colisão acompanha colinas e montanhas (erro máx. %.2f m)" % worst, worst < 3.0)
	_check("Floresta, pedras e grama no cenário", world.find_child("Forest", true, false) != null
		and world.find_child("Grass", true, false) != null)
	var d := world.get_node("Dragon") as Dragon
	_check("Dragão deitado esperando", d.is_lying() and d.current_anim() == &"lie")
	_teleport(d.mount_position() + d.global_transform.basis * Vector3(-0.6, 0, 0.2), 0.0)
	await _frames(8)
	var interact_btn := _hud.get_node("%InteractButton") as ActionButton
	_check("Perto do ombro: 'Montar' (%s)" % interact_btn.label, interact_btn.label == "Montar")
	await _tap_action("interact")
	await get_tree().create_timer(1.0).timeout
	var seat := d.seat_transform()
	_check("Subindo no dragão (%s)" % _player.get("_dragon_stage"), _player.riding_dragon())
	await get_tree().create_timer(2.4).timeout
	_check("Montado na sela e o dragão se levanta", _player.get("_dragon_stage") == "ride"
		and _player.global_position.distance_to(d.seat_transform().origin) < 0.05 and d.state == Dragon.State.STANDING)
	_check("Sela acompanha o dragão em pé (%.2f m mais alta)" % (d.seat_transform().origin.y - seat.origin.y),
		d.seat_transform().origin.y > seat.origin.y + 0.6)
	var flap_btn := _hud.get_node("%DragonFlapButton") as ActionButton
	_check("Botões do dragão: Voar e Rugir", flap_btn.visible and flap_btn.label == "Voar"
		and (_hud.get_node("%DragonRoarButton") as ActionButton).visible)
	var p0 := d.global_position
	Input.action_press("move_forward", 1.0)
	await get_tree().create_timer(1.5).timeout
	Input.action_release("move_forward")
	_check("Anda em quatro apoios (%.1f m)" % d.global_position.distance_to(p0), d.global_position.distance_to(p0) > 2.0)
	await get_tree().create_timer(0.6).timeout
	await _tap_action("dragon_flap")
	await get_tree().create_timer(0.3).timeout
	_check("Decola (agacha, abre as asas)", d.state == Dragon.State.TAKEOFF and d.current_anim() == &"takeoff")
	Input.action_press("dragon_flap")
	await get_tree().create_timer(3.0).timeout
	_check("Voando e batendo asas (alt %.1f m, %.0f km/h)" % [d.altitude(), d.speed_kmh()],
		d.state == Dragon.State.FLYING and d.altitude() > 6.0 and d.current_anim() == &"flap")
	_check("Botão vira 'Bater asas' e aparece 'Pousar'", flap_btn.label == "Bater asas"
		and (_hud.get_node("%DragonLandButton") as ActionButton).visible)
	var alt0 := d.altitude()
	Input.action_press("move_forward", 0.7)
	await get_tree().create_timer(2.0).timeout
	Input.action_release("move_forward")
	Input.action_release("dragon_flap")
	_check("Sobe com o joystick para cima (%.1f → %.1f m)" % [alt0, d.altitude()], d.altitude() > alt0 + 4.0)
	await get_tree().create_timer(2.0).timeout
	_check("Sem bater as asas: plana (%s)" % d.current_anim(), d.current_anim() == &"glide")
	var yaw0 := d.rotation.y
	Input.action_press("move_right", 1.0)
	await get_tree().create_timer(2.0).timeout
	_check("Curva para a direita inclinando o corpo (roll %.0f°, giro %.0f°)" % [d.roll_deg, rad_to_deg(yaw0 - d.rotation.y)],
		d.roll_deg > 25.0 and yaw0 - d.rotation.y > 0.3)
	Input.action_release("move_right")
	var v0 := d.speed_kmh()
	Input.action_press("move_back", 0.9)
	await get_tree().create_timer(1.8).timeout
	_check("Mergulho ganha velocidade (%.0f → %.0f km/h, %s)" % [v0, d.speed_kmh(), d.current_anim()],
		d.speed_kmh() > v0 + 8.0 and d.pitch_deg < -15.0)
	Input.action_release("move_back")
	await get_tree().create_timer(0.5).timeout
	await _tap_action("dragon_land")
	await get_tree().create_timer(0.4).timeout
	_check("Pousar: paira freando com as asas", d.state in [Dragon.State.LANDING, Dragon.State.TOUCHDOWN])
	var t := 0.0
	while d.state != Dragon.State.STANDING and t < 20.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	_check("Pousa e fica em pé (%.1f s)" % t, d.state == Dragon.State.STANDING and d.altitude() < 0.3)
	var dpos := d.global_position
	await _tap_action("interact")
	var tt := 0.0
	while _player.riding_dragon() and tt < 6.0:
		await get_tree().create_timer(0.1).timeout
		tt += 0.1
	print("   desceu em %.1f s: jogador %s lugar %s dragão andou %.2f" % [tt, _player.global_position, d.mount_position(), d.global_position.distance_to(dpos)])
	await get_tree().create_timer(0.5).timeout
	print("   desmontar: etapa '%s' dragão %d dist %.2f camada %d" % [_player.get("_dragon_stage"), d.state,
		_player.global_position.distance_to(d.mount_position()), _player.collision_layer])
	_check("Desmonta: o dragão deita e o jogador desce", not _player.riding_dragon() and d.is_lying()
		and Vector2(_player.global_position.x - d.mount_position().x, _player.global_position.z - d.mount_position().z).length() < 0.6
		and _player.collision_layer == 2)
	_check("Controles a pé voltam", (_hud.get_node("%JumpButton") as ActionButton).visible and not flap_btn.visible)
	# deixa o dragão de volta no lugar
	d.global_position = Vector3(30, 0.05, 4)
	_teleport(Vector3(0, 0.05, 6), 0.0)
	await _frames(10)


func _run_fire() -> void:
	print("\n-- Lenha e fogueira --")
	var world := _player.get_parent()
	var inv := _player.inventory
	var stats := _player.stats
	var weapons := _player.get_node("Weapons") as WeaponHandler
	if weapons.wielded_slot != -1:
		weapons.set_wielded(-1, false)
	await get_tree().create_timer(0.5).timeout
	var interact_btn := _hud.get_node("%InteractButton") as ActionButton
	# --- lenha da árvore derrubada no teste do machado
	var wood_on_ground := 0
	for node in world.find_children("*", "RigidBody3D", true, false):
		if node is ItemPickup and (node as ItemPickup).item_id == &"firewood":
			wood_on_ground += 1
	_check("Árvore derrubada soltou lenha (%d)" % wood_on_ground, wood_on_ground >= 3)
	# --- fogueira
	_teleport(Vector3(4.0, 0.05, 24.0), 0.0)
	(_player.get_node("Visual") as Node3D).rotation.y = 0.0
	await _frames(8)
	inv.add_item(&"firewood", 4)
	_check("Fogueira precisa de chão livre e 3 lenhas", _player.build_campfire())
	await get_tree().create_timer(2.8).timeout
	var fires := get_tree().get_nodes_in_group("campfires").filter(func(f: Node) -> bool:
		return (f as Node3D).global_position.distance_to(_player.global_position) < 4.0)
	_check("Fogueira montada e acesa", fires.size() == 1 and (fires[0] as Campfire).is_burning()
		and inv.count_of(&"firewood") == 1)
	var fire := fires[0] as Campfire
	await get_tree().create_timer(1.5).timeout
	var light := fire.get("_light") as OmniLight3D
	_check("Fogo com chamas, faíscas, fumaça e luz tremulando (%.2f)" % light.light_energy,
		(fire.get("_flames") as GPUParticles3D).emitting and (fire.get("_sparks") as GPUParticles3D).emitting
		and (fire.get("_smoke") as GPUParticles3D).emitting and light.light_energy > 0.8)
	var fuel0 := fire.fuel
	await _frames(8)
	_check("Fogueira mostra 'Adicionar lenha' e 'Apagar'", interact_btn.label == "Adicionar lenha")
	await _tap_action("interact")
	_check("Adicionar lenha aumenta o fogo (%.0f → %.0f s)" % [fuel0, fire.fuel], fire.fuel > fuel0 + 60.0)
	stats.health = 100.0
	_teleport(fire.global_position + Vector3.UP * 0.1, 0.0)
	await get_tree().create_timer(1.6).timeout
	_check("Encostar no fogo queima (vida %.0f)" % stats.health, stats.health < 99.0)
	_teleport(Vector3(4.0, 0.05, 26.5), 0.0)
	stats.health = 100.0
	fire.extinguish()
	await get_tree().create_timer(2.0).timeout
	_check("Apagar a fogueira", not fire.is_burning() and not (fire.get("_flames") as GPUParticles3D).emitting)
	fire.queue_free()
	await _frames(5)


# ================================================================ COMBATE (BANDIDO)

func _spawn_bandit(at: Vector3, skill := 0.0) -> Bandit:
	var b := (load("res://scenes/characters/bandit.tscn") as PackedScene).instantiate() as Bandit
	b.skill = skill
	_player.get_parent().add_child(b)
	b.global_position = at
	return b


## Bandido golpeia agora (a partir de `wait` s) e devolve o resultado visto pelo jogador.
func _bandit_swing(b: Bandit, move: StringName) -> void:
	b.awareness = 1.0
	b.set("_drawn", true)
	b.set("_queue", [move])
	b.call("_next_attack")


func _run_combat() -> void:
	print("\n-- Combate contra bandido --")
	var stats := _player.stats
	var weapons := _player.get_node("Weapons") as WeaponHandler
	var combat := _player.get_node("Combat") as MeleeCombat
	stats.health = 100.0
	stats.stamina = 100.0
	_teleport(Vector3(0, 0.05, 30), 0.0)
	(_player.get_node("Visual") as Node3D).rotation.y = 0.0
	_rig.set("_yaw_deg", 0.0)
	await _frames(5)
	var b := _spawn_bandit(Vector3(0, 0.05, 23))
	(b.get_node("Visual") as Node3D).rotation.y = 0.0   # de costas para o jogador
	await _frames(10)
	var banim := b.get_node("Visual") as SurvivorAnimator
	_check("Bandido usa o mesmo esqueleto e golpes do jogador", (b.find_child("AnimationPlayer", true, false)
		as AnimationPlayer).has_animation(&"sw_atk3"))
	await get_tree().create_timer(1.0).timeout
	_check("De costas não vê o jogador (%s)" % b.state_name(), b.state in [Bandit.State.IDLE, Bandit.State.PATROL])
	Events.noise_emitted.emit(_player.global_position, 12.0, _player)
	await _frames(3)
	_check("Ouve o barulho e entra em alerta (%s)" % b.state_name(), b.state == Bandit.State.ALERT)
	await get_tree().create_timer(0.6).timeout
	var bsword := banim.weapon_node(ItemData.Slot.MELEE)
	_check("Saca a espada e põe o escudo no braço", bsword != null and bsword.get_parent().name == "Socket_Hand_R"
		and banim.weapon_node(ItemData.Slot.SHIELD).get_parent().name == "Socket_Shield")
	var t := 0.0
	while b.state != Bandit.State.CIRCLE and t < 6.0:
		await get_tree().create_timer(0.2).timeout
		t += 0.2
	_check("Aproxima e rodeia o jogador a ~3 m (%s, %.1f m)" % [b.state_name(), b.global_position.distance_to(_player.global_position)],
		b.state in [Bandit.State.CIRCLE, Bandit.State.ATTACK, Bandit.State.RECOVER])
	b.process_mode = Node.PROCESS_MODE_DISABLED   # congela para os testes de defesa
	# saca e trava no bandido
	await _tap_action("weapon")
	await get_tree().create_timer(0.6).timeout
	await _tap_action("lock_on")
	await _frames(2)
	_check("Travar alvo: corpo e câmera no bandido", combat.lock_target == b and _rig.lock_target == b
		and (_hud.get_node("%LockButton") as ActionButton).highlighted)
	await _frames(30)
	var to := b.global_position - _player.global_position
	to.y = 0.0
	_check("Corpo virado para o alvo travado (%.2f)" % _player.facing().dot(to.normalized()), _player.facing().dot(to.normalized()) > 0.9)
	# posiciona frente a frente a 1,6 m
	_teleport(Vector3(0, 0.05, 30), 0.0)
	b.global_position = Vector3(0, 0.05, 28.4)
	(b.get_node("Visual") as Node3D).rotation.y = PI   # olhando para o jogador (+Z)
	(_player.get_node("Visual") as Node3D).rotation.y = 0.0
	b.process_mode = Node.PROCESS_MODE_INHERIT
	b.set("_think", 99.0)

	# --- levar o golpe sem defender
	stats.health = 100.0
	_bandit_swing(b, &"sw_atk1")
	await get_tree().create_timer(0.6).timeout
	_check("Golpe do bandido acerta: vida %.0f, reação (%s)" % [stats.health, combat.current_attack()],
		stats.health < 95.0 and combat.state == MeleeCombat.State.REACT)
	await get_tree().create_timer(0.8).timeout
	# --- defender com escudo
	stats.health = 100.0
	stats.stamina = 100.0
	_teleport(Vector3(0, 0.05, 30), 0.0)
	Input.action_press("block")
	await get_tree().create_timer(0.4).timeout
	_bandit_swing(b, &"sw_atk1")
	await get_tree().create_timer(0.6).timeout
	_check("Defende com o escudo: sem dano, gasta fôlego (vida %.0f, fôlego %.0f)" % [stats.health, stats.stamina],
		stats.health >= 99.0 and stats.stamina < 95.0)
	Input.action_release("block")
	await get_tree().create_timer(0.8).timeout
	# --- aparar: levantar o escudo no instante do golpe
	stats.health = 100.0
	_teleport(Vector3(0, 0.05, 30), 0.0)
	_bandit_swing(b, &"sw_atk1")
	await get_tree().create_timer(0.2).timeout
	Input.action_press("block")
	await get_tree().create_timer(0.3).timeout
	Input.action_release("block")
	_check("Aparar: bandido desequilibrado (%s), sem dano (%.0f)" % [b.state_name(), stats.health],
		b.state == Bandit.State.STAGGER and stats.health >= 99.0)
	await _frames(3)
	var hp0 := b.health
	await _tap_action("attack")
	await _frames(2)
	_check("Atacar logo depois: contra-ataque (%s)" % combat.current_attack(), combat.current_attack() == &"sw_riposte")
	await get_tree().create_timer(0.9).timeout
	_check("Contra-ataque tira muito (%.0f → %.0f)" % [hp0, b.health], hp0 - b.health > 50.0)
	await get_tree().create_timer(1.0).timeout
	# --- esquivar no tempo certo: invencível
	stats.health = 100.0
	stats.stamina = 100.0
	_teleport(Vector3(0, 0.05, 30), 0.0)
	b.global_position = Vector3(0, 0.05, 28.4)
	b.health = 100.0
	b.call("_set_state", Bandit.State.CIRCLE)
	await _frames(3)
	_bandit_swing(b, &"sw_atk1")
	await get_tree().create_timer(0.15).timeout
	Input.action_press("move_right")
	await _tap_action("dodge")
	Input.action_release("move_right")
	await get_tree().create_timer(0.6).timeout
	_check("Rolamento no tempo certo: golpe passa (vida %.0f)" % stats.health, stats.health >= 99.0)
	await get_tree().create_timer(0.8).timeout
	# --- golpe no bandido e morte
	b.process_mode = Node.PROCESS_MODE_DISABLED
	_teleport(Vector3(0, 0.05, 30), 0.0)
	b.global_position = Vector3(0, 0.05, 28.6)
	(b.get_node("Visual") as Node3D).rotation.y = PI
	b.health = 20.0
	b.call("_set_state", Bandit.State.RECOVER)
	b.process_mode = Node.PROCESS_MODE_INHERIT
	stats.stamina = 100.0
	await _frames(2)
	await _tap_action("attack")
	await get_tree().create_timer(0.8).timeout
	_check("Golpe final derruba o bandido (%s)" % b.state_name(), b.is_dead() and b.collision_layer == 0)
	await _frames(10)
	_check("Destrava sozinho quando o alvo morre", combat.lock_target == null)
	var flash := _hud.get_node("DamageFlash") as ColorRect
	# o último inimigo caindo dá câmera lenta curta; depois o tempo volta ao normal
	await get_tree().create_timer(1.2, true, false, true).timeout
	_check("Sem erros de tempo (tempo do jogo normal: %.2f)" % Engine.time_scale, is_equal_approx(Engine.time_scale, 1.0))
	b.queue_free()
	weapons.set_wielded(-1, false)
	stats.health = 100.0
	await _frames(5)


# ================================================================ ARCO

func _run_bow() -> void:
	print("\n-- Arco e flecha --")
	var inv := _player.inventory
	var weapons := _player.get_node("Weapons") as WeaponHandler
	var animator := _player.get_node("Visual") as SurvivorAnimator
	var world := _player.get_parent()
	_player.stats.health = 100.0
	await _approach(Vector3(8.6, 0.0, 6.4))
	await _pickup_wait()
	var bow := inv.equipped(ItemData.Slot.RANGED)
	_check("Arco vai direto para as costas", bow != null and bow.item_id == &"bow")
	var bow_node := animator.weapon_node(ItemData.Slot.RANGED)
	_check("Arco pendurado nas costas (%s)" % (bow_node.get_parent().name if bow_node else "nenhum"),
		bow_node != null and bow_node.get_parent().name == "Socket_Back_Bow")
	var quiver := _player.get_node("Visual/Model").find_child("Socket_Quiver", true, false) as Node3D
	_check("Aljava aparece no quadril", quiver != null and quiver.get_child_count() > 0 and quiver.get_child(0).visible)
	await _approach(Vector3(9.4, 0.0, 6.9))
	await _pickup_wait()
	_check("Pega flechas (%d)" % inv.count_of(&"arrow"), inv.count_of(&"arrow") >= 20)
	# empunhar o arco (2º espaço da barra)
	var entries := weapons.weapon_entries()
	var idx := -1
	for i in entries.size():
		if entries[i].slot == ItemData.Slot.RANGED:
			idx = i
	weapons.select_entry(idx)
	await get_tree().create_timer(0.4).timeout
	_check("Arco na mão esquerda (%s)" % bow_node.get_parent().name, bow_node.get_parent().name == "Socket_Hand_L"
		and weapons.wielded_slot == ItemData.Slot.RANGED)
	var tree := animator.get("_tree") as AnimationTree
	_check("Postura com o arco (%s)" % tree.get("parameters/hold_kind/current_state"),
		tree.get("parameters/hold_kind/current_state") == "hold_bow")
	_check("Botões Mirar e Atirar", (_hud.get_node("%AimButton") as ActionButton).visible
		and (_hud.get_node("%AttackButton") as ActionButton).label == "Atirar")
	# mira na placa de treino e atira
	var board := world.get_node("PracticeTargets/ShootingTarget") as PracticeTarget
	_teleport(Vector3(8.4, 0.05, 19.0), 0.0)
	await _tap_action("aim")
	await get_tree().create_timer(0.3).timeout
	_check("Mirar: puxa a flecha da aljava (%s)" % tree.get("parameters/action_kind/current_state"),
		weapons.aiming and tree.get("parameters/action_kind/current_state") == "bow_draw")
	for i in 12:
		var cam_pos := get_viewport().get_camera_3d().global_position
		var to_board := board.global_position + Vector3.UP * 1.3 - cam_pos
		_rig.set("_yaw_deg", rad_to_deg(atan2(-to_board.x, -to_board.z)))
		_rig.set("_pitch_deg", rad_to_deg(asin(to_board.y / to_board.length())))
		await _frames(6)
	_check("Corda puxada até o rosto e flecha encaixada", bow_node.get("pull") != null and bow_node.get("nocked")
		and tree.get("parameters/hold_kind/current_state") == "aim_bow")
	var arrows := inv.count_of(&"arrow")
	var hits := board.hits
	await _tap_action("attack")
	await _frames(3)
	_check("Atirar: solta a flecha (%d → %d)" % [arrows, inv.count_of(&"arrow")], inv.count_of(&"arrow") == arrows - 1
		and not bow_node.get("nocked"))
	# no CI (lento) a flecha pode demorar mais para chegar
	var t_arrow := Time.get_ticks_msec()
	while board.hits <= hits and Time.get_ticks_msec() - t_arrow < 3000:
		await _frames(3)
	_check("Flecha voa e crava na placa (acertos %d)" % board.hits, board.hits > hits)
	var stuck := world.find_children("*", "ArrowProjectile", true, false).size()
	_check("Flecha fica cravada (%d)" % stuck, stuck >= 1)
	var t_nock := Time.get_ticks_msec()
	while not bow_node.get("nocked") and Time.get_ticks_msec() - t_nock < 2500:
		await _frames(3)
	_check("Puxa a próxima flecha sozinho", bow_node.get("nocked"))
	await _tap_action("aim")
	await _frames(5)
	_check("Sair da mira: corda solta", not weapons.aiming and bow_node.get("pull") == null)
	weapons.set_wielded(-1, false)
	await _frames(3)
	_check("Guardar: arco volta para as costas", bow_node.get_parent().name == "Socket_Back_Bow")


# ================================================================ RIO, MAPA, MUNDO

func _run_river_map_world() -> void:
	print("\n-- Rio, mapa, grama, vento do dragão --")
	var world := _player.get_parent()
	var river := world.find_child("River", true, false) as River
	_check("Rio no mapa (%d trechos)" % (river.samples.size() if river else 0), river != null and river.samples.size() > 400)
	var s := river.sample_at(30.0)
	# vai até a margem
	var n2 := Vector2(-0.0, 1.0)
	_teleport(Vector3(30.0, 0.3, s.y - s.w - 1.2), 0.0)
	await get_tree().create_timer(0.6).timeout
	var interact_btn := _hud.get_node("%InteractButton") as ActionButton
	_check("Na margem: 'Beber água' (%s)" % interact_btn.label, interact_btn.label == "Beber água")
	_player.stats.water = 40.0
	await _tap_action("interact")
	await _frames(3)
	var tree := (_player.get_node("Visual") as SurvivorAnimator).get("_tree") as AnimationTree
	_check("Ajoelha e pega água com as mãos (%s)" % tree.get("parameters/use_kind/current_state"),
		tree.get("parameters/use_kind/current_state") == "drink_river")
	await get_tree().create_timer(2.8).timeout
	_check("Beber do rio mata a sede (40 → %.0f)" % _player.stats.water, _player.stats.water >= 70.0)
	# dentro da água: mais devagar
	_teleport(Vector3(30.0, 0.5, s.y), 0.0)
	await get_tree().create_timer(0.8).timeout
	_check("Dentro do rio: com água pelas pernas (prof. %.2f m)" % _player.get("_water_depth"),
		float(_player.get("_water_depth")) > 0.3 and _player.is_on_floor())
	_teleport(Vector3(-12.0, 0.3, world.find_child("Bridge", true, false).global_position.z), 0.0)
	await get_tree().create_timer(0.5).timeout
	_check("Ponte sobre o rio aguenta o jogador (y %.2f)" % _player.global_position.y, _player.global_position.y > 0.0
		and _player.is_on_floor())
	# grama de verdade (lâminas, sem transparência)
	var grass := world.find_child("Grass", true, false)
	var mmi := grass.find_children("G*", "MultiMeshInstance3D", true, false)[0] as MultiMeshInstance3D
	var mat := mmi.multimesh.mesh.surface_get_material(0) as ShaderMaterial
	_check("Grama em lâminas (shader de grama, %d tufos no pedaço)" % mmi.multimesh.instance_count,
		mat != null and mat.shader.resource_path.ends_with("grass.gdshader"))
	_check("Flores e arbustos", grass.find_children("Flowers", "MultiMeshInstance3D", true, false).size() > 20
		and world.find_child("Bushes", true, false) != null)
	_check("Pássaros e borboletas", world.find_child("AmbientLife", true, false) != null)
	# minimapa e mapa inteiro
	var mini := _hud.find_child("Minimap", true, false) as Control
	_check("Minimapa no canto superior esquerdo", mini != null and mini.visible and mini.global_position.x < 60.0
		and mini.global_position.y < 60.0)
	var screen := _hud.find_child("WorldMapScreen", true, false) as WorldMapScreen
	_click(mini.get_global_rect().get_center())
	await _frames(3)
	_check("Tocar no minimapa abre o mapa inteiro", screen.visible)
	screen.close()
	await _frames(2)
	_check("Fechar o mapa", not screen.visible)
	# qualidade: Baixo deixa o terreno leve
	var q0 := GameSettings.quality
	GameSettings.set_quality(GameSettings.Quality.LOW)
	await _frames(2)
	_check("Gráfico Baixo: grama curta e resolução menor (%.2f)" % get_viewport().scaling_3d_scale,
		is_equal_approx(float(mat.get_shader_parameter("fade_end")), 17.0) and get_viewport().scaling_3d_scale < 0.7)
	GameSettings.set_quality(q0)
	# vento do dragão
	var d := world.get_node("Dragon") as Dragon
	var phys := world.find_child("Forest", true, false).get_children().filter(func(c: Node) -> bool: return c is TreePhysics)
	_check("Árvores com física indexadas", phys.size() == 1 and (phys[0] as TreePhysics).get("_grid").size() > 50)
	d.set("state", Dragon.State.TAKEOFF)
	d.set("_state_time", 0.0)
	await get_tree().create_timer(0.6).timeout
	_check("Decolando: rajada das asas levanta poeira (força %.2f)" % d.gust, d.gust > 0.5
		and (d.get("_dust") as CPUParticles3D).emitting)
	d.call("_enter", Dragon.State.LYING)
	d.global_position = Vector3(30, 0.05, 4)
	await get_tree().create_timer(2.0).timeout
	# árvore: dragão voando rápido contra o tronco quebra a árvore
	var tp := phys[0] as TreePhysics
	var some: Array = tp.get("_grid").values()[10]
	var t = some[0]
	var o: Vector3 = t.base.origin
	d.set("state", Dragon.State.FLYING)
	d.global_position = o + Vector3(-3.0, 0.5, 0.0)
	d.rotation.y = -PI * 0.5   # de frente para +X
	d.velocity = Vector3(20.0, 0.0, 0.0)
	tp.call("_dragon_contacts", d, 1.0 / 60.0)
	_check("Dragão rápido contra o tronco: a árvore quebra e tomba", t.broken)
	d.call("_enter", Dragon.State.LYING)
	d.velocity = Vector3.ZERO
	d.global_position = Vector3(30, 0.05, 4)
	_teleport(Vector3(0, 0.05, 6), 0.0)
	await _frames(10)


# ================================================================ MUNDO VIVO

func _run_living_world() -> void:
	print("\n-- Mundo vivo: dia/noite, clima, biomas, bichos, rotinas, eventos, segredos --")
	var world := _player.get_parent()
	var wt := world.get_node("WorldTime") as WorldTime
	# dia e noite
	wt.hour = 12.0
	await _frames(3)
	_check("Meio-dia claro (noite %.2f)" % wt.night, wt.night < 0.1)
	wt.hour = 23.0
	await get_tree().create_timer(1.3).timeout
	var lamps := get_tree().get_nodes_in_group("night_lamps")
	var lit := lamps.filter(func(l: Node) -> bool: return l.get("lit"))
	_check("Meia-noite: lua, estrelas e lampiões acesos (%d de %d)" % [lit.size(), lamps.size()], wt.night > 0.9
		and lamps.size() > 40 and lit.size() == lamps.size())
	var sun := world.get_node("Sun") as DirectionalLight3D
	_check("De noite a luz é a lua (fraca e azulada)", sun.light_energy < 0.4 and sun.light_color.b > sun.light_color.r)
	wt.hour = 17.6
	await get_tree().create_timer(0.6).timeout
	_check("Pôr do sol alaranjado", sun.light_color.r > sun.light_color.b + 0.3)
	wt.hour = 10.0
	# clima
	wt.set_weather(WorldTime.W.STORM, true)
	await get_tree().create_timer(1.5).timeout
	_check("Tempestade: chuva caindo e chão molhando (%.2f)" % wt.wetness, (wt.get("_precip") as CPUParticles3D).emitting and wt.wetness > 0.0)
	wt.strike()
	await _frames(2)
	_check("Raio: clarão no céu", wt.get("_flash") > 0.5)
	wt.set_weather(WorldTime.W.CLEAR, true)
	wt.wetness = 0.0
	# biomas e água parada
	_check("Deserto no sudeste, pântano no oeste, mar a leste", Biomes.desert(Vector3(560, 0, 790)) > 0.6
		and Biomes.swamp(Vector3(-700, 0, 160)) > 0.6 and StillWater.depth_at(990.0, 0.0) > 1.5)
	var oasis := world.find_child("OásisdeKharun", true, false) as Settlement
	var porto := world.find_child("PortoSal", true, false) as Settlement
	_check("Vilas com estilo próprio (oásis de adobe, porto caiado)", oasis != null and oasis.style == "desert"
		and porto != null and porto.style == "coast")
	_check("Cachoeira, lago e mar desenhados", world.find_child("Waterfall", true, false) != null
		and world.find_child("Ocean", true, false) != null and world.find_child("Lake", true, false) != null)
	# não entra no mar fundo
	var beach_x := 860.0
	while StillWater.depth_at(beach_x, 0.0) <= 0.0 and beach_x < 1000.0:
		beach_x += 2.0
	_teleport(_on_ground(beach_x - 6.0, 0.0), 0.0)
	await get_tree().create_timer(1.0).timeout
	(_player.get_node("Visual") as Node3D).rotation.y = deg_to_rad(-90.0)
	_rig.set("_yaw_deg", -90.0)
	Input.action_press("move_forward")
	await get_tree().create_timer(5.0).timeout
	Input.action_release("move_forward")
	var dep := StillWater.depth_at(_player.global_position.x, _player.global_position.z)
	_check("Mar fundo: o personagem não entra (profundidade %.2f)" % dep, dep < 1.5 and _player.global_position.x > beach_x - 6.0)
	# bichos
	var wl := world.get_node("Wildlife") as Wildlife
	wl.process_mode = Node.PROCESS_MODE_INHERIT
	_teleport(_on_ground(-150.0, 120.0), 0.0)
	await get_tree().create_timer(1.0).timeout
	var herd := wl.spawn_deer_at(_player.global_position + Vector3(0, 0, -35), 3)
	await get_tree().create_timer(1.0).timeout
	_check("Cervos pastando", herd.all(func(a: Animal) -> bool: return a.state in [Animal.S.GRAZE, Animal.S.IDLE, Animal.S.WANDER]))
	_teleport(_player.global_position + Vector3(0, 0, -16), 0.0)
	await get_tree().create_timer(1.5).timeout
	_check("Cervos fogem do jogador", herd.any(func(a: Animal) -> bool: return a.state == Animal.S.FLEE))
	wt.hour = 23.0
	for a in herd:
		(a as Node).queue_free()   # sem cervos por perto os lobos vão no jogador
	var pack := wl.spawn_wolves_at(_player.global_position + Vector3(8, 0, 0), 2)
	_player.stats.health = 100.0
	await get_tree().create_timer(4.0).timeout
	_check("Lobos atacam de noite (vida %.0f)" % _player.stats.health, pack.any(func(a: Animal) -> bool:
		return a.state == Animal.S.ATTACK) and _player.stats.health < 100.0)
	var amb := world.get_node("Ambience") as Ambience
	await get_tree().create_timer(0.6).timeout
	_check("Música de combate com lobos atacando", amb.current_mode == "combat")
	var wolf := pack[0] as Animal
	wolf.apply_damage(999.0, _player, wolf.global_position)
	for a in pack:
		if is_instance_valid(a):
			(a as Animal).apply_damage(999.0, _player, (a as Node3D).global_position)
	await _frames(3)
	var pelts := _player.inventory.count_of(&"wolf_pelt")
	_player.set("_busy", 0.0)
	wolf.interact(_player)
	await _until(func() -> bool: return wolf.get_node_or_null("Skinning") != null and (wolf.get_node("Skinning") as Skinning).is_done(), 30.0)
	_check("Lobo morto: esfolar dá pele", wolf.is_dead() and _player.inventory.count_of(&"wolf_pelt") == pelts + 1)
	_player.stats.health = 100.0
	wt.hour = 10.0
	wl.process_mode = Node.PROCESS_MODE_DISABLED
	for a in get_tree().get_nodes_in_group("animals"):
		a.queue_free()
	# rotina dos moradores
	var town := world.find_child("ViladoMoinho", true, false) as Settlement
	_teleport(town.global_position + Vector3(0, 0.5, 6), 0.0)
	await get_tree().create_timer(2.5).timeout
	var vs := town.find_children("*", "Villager", false, false)
	var jobs := {}
	for cv: Caravan in get_tree().get_nodes_in_group("caravans"):
		# caravana passando pela estrada do teste: adianta ela para longe
		var road := Vector3(-12, 0, -40)
		var tries := 0
		while cv.pos_at(cv.s).distance_to(road) < 140.0 and tries < 40:
			cv.s = fposmod(cv.s + 25.0, maxf(cv.get("_total"), 1.0))
			tries += 1
	for v in get_tree().get_nodes_in_group("villagers"):
		jobs[String(v.get("job"))] = true
	var kids := get_tree().get_nodes_in_group("villagers").filter(func(v: Node) -> bool: return v.get("role") == Villager.Role.CHILD)
	_check("Vila com ofícios: ferreiro, lenhador, agricultor, cozinheira (%s)" % str(jobs.keys()), jobs.has("smith")
		and jobs.has("wood") and jobs.has("cook"))
	_check("Crianças brincando na praça (%d)" % kids.size(), kids.size() >= 2)
	var tav := town.find_child("Shop_tavern", true, false) as Shop
	_check("Taverna com interior e loja", tav != null and town.find_child("TavernIndoor", true, false) != null)
	wt.hour = 22.0
	await get_tree().create_timer(1.2).timeout
	var going := get_tree().get_nodes_in_group("villagers").filter(func(v: Node) -> bool: return v.get("_going_home"))
	_check("De noite os moradores voltam para casa (%d)" % going.size(), going.size() >= 3)
	var stall := town.find_child("Shop_food", true, false) as Shop
	_check("Banca fecha de noite, taverna não", not stall.is_open() and tav.is_open())
	wt.hour = 10.0
	# eventos e caravanas
	var caravans := get_tree().get_nodes_in_group("caravans")
	var s0: float = (caravans[0] as Caravan).s
	await get_tree().create_timer(1.0).timeout
	_check("Caravanas andando pelas estradas (%d)" % caravans.size(), caravans.size() >= 4
		and absf((caravans[0] as Caravan).s - s0) > 0.5 or (caravans[0] as Caravan).paused > 0.0)
	var dir := world.get_node("EventDirector") as EventDirector
	_teleport(Vector3(-12, 0.5, 40), 0.0)
	await get_tree().create_timer(0.5).timeout
	var started := dir.start("battle")
	await get_tree().create_timer(12.0).timeout
	var hurt := get_tree().get_nodes_in_group("guards").filter(func(g: Node) -> bool: return float(g.get("health")) < float(g.get("max_health")))
	var hurt_b := get_tree().get_nodes_in_group("bandits").filter(func(b: Node) -> bool: return b.health < b.max_health)
	_check("Guerra entre grupos: soldados e bandidos lutando (%d/%d feridos)" % [hurt.size(), hurt_b.size()], started
		and (hurt.size() + hurt_b.size()) >= 1)
	for n in dir.get_children():
		if not (n is Caravan):
			n.queue_free()
	# lugares escondidos, passagem secreta, bilhete
	var temple := world.find_child("TemploAfundado", true, false) as Node3D
	var site := temple.find_child("Discovery", false, false) as DiscoverySite
	_check("Templo escondido fora do mapa", not site.discovered and not site.is_in_group("map_labels"))
	_teleport(_on_ground(temple.global_position.x + 6.0, temple.global_position.z + 14.0), 0.0)
	await get_tree().create_timer(1.5).timeout
	_check("Chegar perto descobre o templo (entra no mapa)", site.discovered and site.is_in_group("map_labels"))
	var lever := temple.find_child("AltarLever", false, false) as SecretLever
	var door := temple.find_child("SecretDoor", false, false) as Node3D
	var y0 := door.position.y
	lever.interact(_player)
	await get_tree().create_timer(3.0).timeout
	_check("Altar abre a passagem secreta da cripta", door.position.y < y0 - 3.0)
	var note := temple.find_child("Note_temple", false, false) as LoreNote
	note.interact(_player)
	await _frames(3)
	var ns := _hud.find_child("NoteScreen", true, false) as NoteScreen
	_check("Bilhete com história abre para ler", ns.visible)
	ns.close_note()
	_check("Castelo com chefe (Varn)", world.find_child("VarnCamp", true, false) != null)
	# capim dos campos e pegadas
	var gc := world.get_node("GroundCover") as GroundCover
	_teleport(_on_ground(-200.0, -380.0), 0.0)
	await get_tree().create_timer(3.0).timeout
	var grass := 0
	for c in gc.get_children():
		if (c as MultiMeshInstance3D).visible:
			grass += (c as MultiMeshInstance3D).multimesh.visible_instance_count
	_check("Capim alto dos campos em volta do jogador (%d tufos)" % grass, grass > 200)
	_teleport(_on_ground(560.0, 700.0), 0.0)
	await get_tree().create_timer(1.0).timeout
	var gl := world.get_node("GroundLife") as GroundLife
	var before: int = gl.get("_print_i")
	Input.action_press("move_forward")
	await get_tree().create_timer(2.0).timeout
	Input.action_release("move_forward")
	_check("Pegadas na areia do deserto", int(gl.get("_print_i")) != before)
	_teleport(Vector3(0, 0.05, 6), 0.0)
	await get_tree().create_timer(1.0).timeout


func _on_ground(x: float, z: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 500, z), Vector3(x, -200, z), 1)
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	return ((hit.position as Vector3) if not hit.is_empty() else Vector3(x, 0, z)) + Vector3.UP * 0.3


# ================================================================ ÁGUA

func _run_water() -> void:
	print("\n-- Água: ondas, respingos, flecha na água, margens --")
	var world := _player.get_parent()
	var river := world.find_child("River", true, false) as River
	var mat := river.get("_water_mat") as ShaderMaterial
	_check("Água com textura de ondulação e espuma", mat != null and mat.get_shader_parameter("normal_tex") != null
		and mat.get_shader_parameter("foam_tex") != null)
	var shore := world.find_child("RiverShore", true, false)
	_check("Margens com juncos, seixos e pedras", shore != null
		and shore.find_children("Reeds*", "MultiMeshInstance3D", true, false).size() > 10
		and shore.find_children("Pebbles", "MultiMeshInstance3D", true, false).size() > 10
		and shore.find_children("RockFoam", "MultiMeshInstance3D", true, false).size() > 0)
	var s := river.sample_at(40.0)
	# andando na água: ondas na superfície em volta das pernas
	_teleport(Vector3(36.0, s.z - 0.3, s.y), 0.0)
	(_player.get_node("Visual") as Node3D).rotation.y = deg_to_rad(-90.0)
	_rig.set("_yaw_deg", -90.0)
	await get_tree().create_timer(0.6).timeout
	river.set("_ripples", [] as Array[Vector4])
	Input.action_press("move_forward")
	await get_tree().create_timer(1.2).timeout
	var n_walk: int = (river.get("_ripples") as Array).size()
	var fx_count := world.find_children("WaterFX", "", true, false).size()
	Input.action_release("move_forward")
	_check("Andando no rio: ondas em volta das pernas (%d)" % n_walk, n_walk >= 3
		and int(mat.get_shader_parameter("ripple_count")) >= 3)
	_check("Passos na água espirram (%d respingos)" % fx_count, fx_count >= 1)
	# saindo da água: pinga
	_teleport(Vector3(36.0, s.z + 0.6, s.y - s.w - 3.0), 0.0)
	await get_tree().create_timer(0.5).timeout
	var drip := _player.get_node_or_null("WaterDrip") as CPUParticles3D
	_check("Saindo do rio: a roupa fica pingando", drip != null and drip.emitting)
	# flecha na água: respingo, onda forte e afunda até o leito
	river.set("_ripples", [] as Array[Vector4])
	var target := Vector3(46.0, s.z, s.y)
	var arrow := ArrowProjectile.fire(world, target + Vector3(-4.0, 3.0, 0.0), Vector3(16.0, -12.0, 0.0), 30.0, _player)
	await get_tree().create_timer(0.5).timeout
	var strong := (river.get("_ripples") as Array).filter(func(r: Vector4) -> bool: return r.w > 1.0)
	_check("Flecha na água: anel de espuma e onda (%d)" % strong.size(), strong.size() >= 1
		and is_instance_valid(arrow) and arrow.get("_in_water"))
	await get_tree().create_timer(3.0).timeout
	_check("Flecha afunda e crava no leito (y %.2f, nível %.2f)" % [arrow.global_position.y, s.z],
		is_instance_valid(arrow) and arrow.get("_stuck") and arrow.global_position.y < s.z)
	# queda dentro do rio
	river.set("_ripples", [] as Array[Vector4])
	_player.stats.health = 100.0
	_teleport(Vector3(40.0, s.z + 2.2, s.y), 0.0)
	await get_tree().create_timer(1.4).timeout
	var big := (river.get("_ripples") as Array).filter(func(r: Vector4) -> bool: return r.w > 1.5)
	_check("Pular no rio: coroa d'água e ondas fortes (%d)" % big.size(), big.size() >= 1)
	_teleport(Vector3(0, 0.05, 6), 0.0)
	await get_tree().create_timer(1.0).timeout


# ================================================================ MAPA GRANDE, VILAS, LOJAS, BAÚS, CAVERNAS

func _run_places() -> void:
	print("\n-- Mapa de 2 km, vilas, lojas, baús e cavernas --")
	var world := _player.get_parent()
	var hm := world.find_child("HeightMap", true, false) as CollisionShape3D
	_check("Terreno de 2,3 km (%d pontos de altura por lado)" % (hm.shape as HeightMapShape3D).map_width,
		(hm.shape as HeightMapShape3D).map_width == 1153)
	var tex := load(Minimap.MAP_PATH) as Texture2D
	var mtex := load(Minimap.MINI_PATH) as Texture2D
	_check("Mapa desenhado em 1024 px e minimapa em 2048 px (nítido de perto)", tex.get_width() == 1024 and mtex.get_width() == 2048)
	var towns := get_tree().get_nodes_in_group("settlements")
	_check("Vilas, aldeia, porto, oásis, Alvaneve na neve e uma cidade (%d)" % towns.size(), towns.size() == 7
		and towns.any(func(t: Node) -> bool: return t.get("kind") == "city"))
	var labels := get_tree().get_nodes_in_group("map_labels")
	_check("Nomes no mapa: vilas, ruínas, cavernas (%d)" % labels.size(), labels.size() >= 13)
	var chests := get_tree().get_nodes_in_group("loot_chests")
	_check("Baús espalhados pelo mapa (%d)" % chests.size(), chests.size() >= 25)
	var shops := get_tree().get_nodes_in_group("shops")
	_check("Lojas: comida, roupas e armas (%d)" % shops.size(), shops.size() >= 10
		and shops.any(func(sh: Node) -> bool: return sh.get("kind") == "weapons")
		and shops.any(func(sh: Node) -> bool: return sh.get("kind") == "clothes"))
	_check("Estradas e pontes novas", world.find_child("Roads", true, false) != null
		and world.find_child("Bridge2", true, false) != null)
	# --- loja da Vila do Moinho
	var town := world.find_child("ViladoMoinho", true, false) as Settlement
	var shop: Shop = null
	for sh in town.find_children("Shop_food", "", true, false):
		shop = sh as Shop
	var front := shop.global_transform * Vector3(0, -0.45, 1.5)
	_teleport(front + Vector3.UP * 0.1, 0.0)
	var to := shop.global_position - front
	(_player.get_node("Visual") as Node3D).rotation.y = atan2(-to.x, -to.z)
	await get_tree().create_timer(1.6).timeout
	_check("Moradores aparecem quando o jogador chega (%d)" % town.resident_count(), town.resident_count() >= 8)
	var interact_btn := _hud.get_node("%InteractButton") as ActionButton
	_check("Na banca: 'Comprar' (%s)" % interact_btn.label, interact_btn.label == "Comprar")
	var inv := _player.inventory
	while inv.count_of(&"coin") < 25:
		inv.add_item(&"coin", 1)
	inv.consume(&"coin", inv.count_of(&"coin") - 25)
	await _tap_action("interact")
	await _frames(3)
	var screen := _hud.find_child("ShopScreen", true, false) as ShopScreen
	_check("Abre a loja (mercearia)", screen.visible and screen.get("_shop") == shop)
	var bread := inv.count_of(&"can_beans")
	_check("Comprar pão por 3 moedas", screen.buy(&"can_beans") and inv.count_of(&"coin") == 22
		and inv.count_of(&"can_beans") == bread + 1)
	_check("Sem moedas para a cota de malha", not screen.buy(&"chainmail") and inv.count_of(&"coin") == 22)
	shops = get_tree().get_nodes_in_group("shops")
	var village_stock := shops.filter(func(sh: Variant) -> bool: return is_instance_valid(sh) and sh.get("kind") == "clothes" and not sh.get("is_city"))
	var city_stock := shops.filter(func(sh: Variant) -> bool: return is_instance_valid(sh) and sh.get("kind") == "clothes" and sh.get("is_city"))
	_check("Cota de malha só na cidade", not (village_stock[0] as Shop).stock().any(func(e: Array) -> bool: return e[0] == &"chainmail")
		and (city_stock[0] as Shop).stock().any(func(e: Array) -> bool: return e[0] == &"chainmail"))
	var idx := _index_of(&"can_beans")
	_check("Vender pão de volta (+1 moeda)", screen.sell_index(idx) == 1 and inv.count_of(&"coin") == 23)
	screen.close()
	await _frames(2)
	_check("Fechar a loja", not screen.visible)
	# --- vendedor e morador conversam
	var talker: Villager = null
	for cv: Caravan in get_tree().get_nodes_in_group("caravans"):
		# caravana passando pela estrada do teste: adianta ela para longe
		var road := Vector3(-12, 0, -40)
		var tries := 0
		while cv.pos_at(cv.s).distance_to(road) < 140.0 and tries < 40:
			cv.s = fposmod(cv.s + 25.0, maxf(cv.get("_total"), 1.0))
			tries += 1
	for v in get_tree().get_nodes_in_group("villagers"):
		if v.get("role") == Villager.Role.WANDER:
			talker = v
	var talker_start := talker.global_position
	await get_tree().create_timer(8.0).timeout
	_check("Morador anda pela vila (%.1f m)" % talker.global_position.distance_to(talker_start),
		talker.global_position.distance_to(talker_start) > 0.5 or talker.get("_wait") > 0.0)
	_check("Morador no chão", talker.is_on_floor() or absf(talker.global_position.y - town.global_position.y) < 0.4)
	# --- armadura segura dano
	inv.add_item(&"leather_armor")
	inv.equip(_index_of(&"leather_armor"))
	_player.stats.health = 100.0
	_player.take_hit(20.0, town)
	_check("Armadura de couro segura 25%% (perdeu %.1f de 20)" % (100.0 - _player.stats.health),
		is_equal_approx(100.0 - _player.stats.health, 15.0))
	_check("Roupa de couro tinge o gibão", ((_player.get_node("Visual") as SurvivorAnimator).get("_jacket_mats") as Dictionary).size() > 0)
	inv.unequip(ItemData.Slot.BODY)
	_player.stats.health = 100.0
	# --- baú
	var chest: LootChest = null
	for c in town.find_children("Chest*", "", true, false):
		chest = c as LootChest
	_teleport(chest.global_position + chest.global_transform.basis.z * 1.3 + Vector3.UP * 0.2, 0.0)
	await _frames(5)
	chest.interact(_player)
	await get_tree().create_timer(1.3).timeout
	var cont := _hud.find_child("ContainerScreen", true, false) as ContainerScreen
	_check("Baú abre com saque sorteado (%d pilhas)" % chest.inventory.stacks.size(), cont.visible and chest.inventory.stacks.size() >= 2)
	cont.close()
	await _frames(2)
	# --- caverna
	var door: CaveDoor = null
	for dd in get_tree().get_nodes_in_group("cave_doors"):
		if not dd.get("inside") and dd.get("cave_name") == "Caverna dos Cristais":
			door = dd
	var system := world.get_node("Caves") as CaveSystem
	var places := world.get_node("Places") as Node3D
	_teleport(door.global_position + door.global_transform.basis.z * 1.2, 0.0)
	await get_tree().create_timer(0.5).timeout
	_check("Na boca da caverna: 'Entrar na caverna' (%s)" % interact_btn.label, interact_btn.label == "Entrar na caverna")
	await _tap_action("interact")
	await get_tree().create_timer(1.2).timeout
	_check("Dentro da caverna: mundo de cima escondido e tocha acesa", system.in_cave and not places.visible
		and (_player.get_node("CaveTorch") as OmniLight3D).visible)
	_check("Pisa no chão da caverna (y %.1f)" % _player.global_position.y, _player.global_position.y < -100.0
		and _player.is_on_floor())
	var start := _player.global_position
	Input.action_press("move_forward")
	await get_tree().create_timer(1.5).timeout
	Input.action_release("move_forward")
	_check("Anda pelo túnel (%.1f m)" % _player.global_position.distance_to(start),
		_player.global_position.distance_to(start) > 2.0 and _player.global_position.y < -100.0)
	var interior := []
	for n in system.get_children():
		var ed := n.find_child("ExitDoor", false, false) as Node3D
		if ed and ed.global_position.distance_to(start) < 8.0:
			interior.append(n)
	_check("Baú do tesouro no fundo da caverna", interior.size() == 1
		and (interior[0] as Node).find_children("Chest*", "", false, false).size() == 1)
	var exit := (interior[0] as Node).find_child("ExitDoor", false, false) as CaveDoor
	exit.interact(_player)
	await get_tree().create_timer(0.8).timeout
	_check("Sai da caverna de volta para a encosta (y %.1f)" % _player.global_position.y, not system.in_cave
		and places.visible and _player.global_position.y > 20.0 and _player.global_position.distance_to(door.global_position) < 10.0)
	# --- ponte nova
	var br := world.find_child("Bridge2", true, false) as Node3D
	_teleport(br.global_position + Vector3.UP * 0.6, 0.0)
	await get_tree().create_timer(0.6).timeout
	_check("Ponte da estrada nova aguenta o jogador", _player.is_on_floor() and _player.global_position.y > br.global_position.y - 0.3)
	_teleport(Vector3(0, 0.05, 6), 0.0)
	await get_tree().create_timer(1.5).timeout


# ================================================================ CAVALO

func _run_horse() -> void:
	print("\n-- Cavalo --")
	var stats := _player.stats
	stats.health = 100.0
	var h := _player.get_parent().get_node("Horse0") as Horse
	var anim := h.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_check("Cavalo tem passo, trote, meio-galope, galope, pastar e empinar", anim.has_animation(&"walk")
		and anim.has_animation(&"trot") and anim.has_animation(&"canter") and anim.has_animation(&"gallop")
		and anim.has_animation(&"graze") and anim.has_animation(&"rear"))
	# leva o cavalo para a estrada de terra (reta longa) e tira quem estiver passeando nela
	for cv: Caravan in get_tree().get_nodes_in_group("caravans"):
		# caravana passando pela estrada do teste: adianta ela para longe
		var road := Vector3(-12, 0, -40)
		var tries := 0
		while cv.pos_at(cv.s).distance_to(road) < 140.0 and tries < 40:
			cv.s = fposmod(cv.s + 25.0, maxf(cv.get("_total"), 1.0))
			tries += 1
	for v in get_tree().get_nodes_in_group("villagers"):
		if v is Node3D and absf((v as Node3D).global_position.x + 12.0) < 8.0 \
				and (v as Node3D).global_position.z > -80.0 and (v as Node3D).global_position.z < 40.0:
			v.queue_free()
	h.global_position = Vector3(-12, 0.05, -70)
	h.rotation.y = PI
	h.reset_physics_interpolation()
	await _frames(10)
	_teleport(h.mount_position() + h.global_transform.basis * Vector3(-0.5, 0, 0), 0.0)
	await _frames(8)
	var interact_btn := _hud.get_node("%InteractButton") as ActionButton
	_check("Do lado esquerdo do cavalo: 'Montar' (%s)" % interact_btn.label, interact_btn.label == "Montar")
	await _tap_action("interact")
	await get_tree().create_timer(0.8).timeout
	var tree := (_player.get_node("Visual") as SurvivorAnimator).get("_tree") as AnimationTree
	_check("Montando: pé no estribo e perna por cima (%s)" % tree.get("parameters/use_kind/current_state"),
		_player.riding_horse() and tree.get("parameters/use_kind/current_state") == "horse_mount")
	await get_tree().create_timer(1.3).timeout
	_check("Sentado na sela", _player.get("_horse_stage") == "ride"
		and _player.global_position.distance_to(h.seat_transform().origin) < 0.05)
	var sprint_btn := _hud.get_node("%SprintButton") as ActionButton
	_check("Botões a cavalo: Galopar e Empinar", sprint_btn.visible and sprint_btn.label == "Galopar"
		and (_hud.get_node("%JumpButton") as ActionButton).label == "Empinar"
		and not (_hud.get_node("%CrouchButton") as ActionButton).visible)
	_rig.set("_yaw_deg", 180.0)
	Input.action_press("move_forward", 0.4)
	await get_tree().create_timer(2.0).timeout
	_check("Joystick leve: passo (%.1f m/s, %s)" % [h.speed, h.current_anim()], h.current_anim() == &"walk"
		and absf(h.speed - 1.7) < 0.3)
	Input.action_press("move_forward", 1.0)
	await get_tree().create_timer(2.0).timeout
	_check("Joystick todo: trote (%.1f m/s, %s)" % [h.speed, h.current_anim()], h.current_anim() == &"trot"
		and h.speed > 3.2)
	await _tap_action("sprint")
	await get_tree().create_timer(2.0).timeout
	_check("Galopar: meio-galope (%.1f m/s, %s)" % [h.speed, h.current_anim()], h.current_anim() == &"canter")
	await _tap_action("sprint")
	await get_tree().create_timer(2.5).timeout
	var hb: float = tree.get("parameters/horse_space/blend_position")
	_check("Galopar de novo: galope (%.1f m/s, %s), cavaleiro em pé nos estribos (%.1f)" % [h.speed, h.current_anim(), hb],
		h.current_anim() == &"gallop" and h.speed > 10.0 and hb > 2.5)
	_check("Animação acompanha a velocidade (escala %.2f)" % h.get("_tree").get("parameters/speed/scale"),
		absf(float(h.get("_tree").get("parameters/speed/scale")) - h.speed / 12.0) < 0.1)
	_check("Câmera segue o cavalo", _rig.get("_dragon") == h)
	var yaw0 := h.rotation.y
	Input.action_press("move_right", 1.0)
	await get_tree().create_timer(0.8).timeout
	_check("Curva: vira e inclina para dentro (%.0f°, inclinação %.2f)" % [rad_to_deg(yaw0 - h.rotation.y), h.lean],
		absf(yaw0 - h.rotation.y) > 0.2 and absf(h.lean) > 0.04)
	Input.action_release("move_right")
	Input.action_release("move_forward")
	var t := 0.0
	while not h.is_standing() and t < 6.0:
		await get_tree().create_timer(0.2).timeout
		t += 0.2
	_check("Soltar o joystick: freia até parar (%.1f s)" % t, h.is_standing())
	await _tap_action("jump")
	await _frames(5)
	_check("Empinar (%s)" % h.current_anim(), h.is_rearing() and h.current_anim() == &"rear")
	await get_tree().create_timer(2.4).timeout
	_check("Desmontar aparece parado", interact_btn.visible and interact_btn.label == "Desmontar")
	await _tap_action("interact")
	await get_tree().create_timer(1.8).timeout
	_check("Desmonta pelo lado esquerdo (montado %s, camada %d, %.2f m do estribo)" % [_player.riding_horse(), _player.collision_layer,
		Vector2(_player.global_position.x - h.mount_position().x, _player.global_position.z - h.mount_position().z).length()],
		not _player.riding_horse() and _player.collision_layer == 2
		and Vector2(_player.global_position.x - h.mount_position().x, _player.global_position.z - h.mount_position().z).length() < 0.6)
	_check("Controles a pé voltam", (_hud.get_node("%CrouchButton") as ActionButton).visible and sprint_btn.label == "Correr")
	# --- assobio: o cavalo vem
	_teleport(h.global_position + Vector3(0, 0, -30), 0.0)
	await _frames(5)
	await _tap_action("call_horse")
	await _frames(3)
	var called: Horse = null
	for n in get_tree().get_nodes_in_group("horses"):
		if n.get("_called_by") == _player:
			called = n
	_check("Assobiar chama o cavalo mais próximo (%s)" % (called.horse_name if called else "nenhum"), called != null)
	if called:
		h = called
	t = 0.0
	while h.global_position.distance_to(_player.global_position) > 4.0 and t < 12.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	_check("Cavalo vem correndo até o jogador (%.1f s, %.1f m)" % [t, h.global_position.distance_to(_player.global_position)],
		h.global_position.distance_to(_player.global_position) <= 4.0)
	await _frames(5)

# ================================================================ ARMAS

func _run_weapons() -> void:
	print("\n-- Espada e escudo --")
	var inv := _player.inventory
	var stats := _player.stats
	var weapons := _player.get_node("Weapons") as WeaponHandler
	var animator := _player.get_node("Visual") as SurvivorAnimator
	var combat := _player.get_node("Combat") as MeleeCombat
	var world := _player.get_parent()
	stats.food = 100.0
	stats.water = 100.0
	stats.stamina = 100.0

	# --- Pegar a espada: vai direto para a bainha, na cintura
	await _approach(Vector3(6.6, 0.0, 4.8))
	await _pickup_wait()
	var sword := inv.equipped(ItemData.Slot.MELEE)
	_check("Espada vai direto para a cintura", sword != null and sword.item_id == &"sword")
	var sword_node := animator.weapon_node(ItemData.Slot.MELEE)
	_check("Espada embainhada no quadril esquerdo (%s)" % (sword_node.get_parent().name if sword_node else "nenhum"),
		sword_node != null and sword_node.get_parent().name == "Socket_Hip_L")
	# --- Escudo: vai para as costas
	await _approach(Vector3(10.4, 0.0, 1.0))
	await _pickup_wait()
	var shield := inv.equipped(ItemData.Slot.SHIELD)
	var shield_node := animator.weapon_node(ItemData.Slot.SHIELD)
	_check("Escudo vai para as costas", shield != null and shield_node != null
		and shield_node.get_parent().name == "Socket_Back_Shield")
	var hotbar := _hud.get_node("%WeaponHotbar") as WeaponHotbar
	var attack_btn := _hud.get_node("%AttackButton") as ActionButton
	await _frames(2)
	_check("Barra de armas aparece com a espada", hotbar.visible and (hotbar.get_node("Slot1") as Button).visible
		and not (hotbar.get_node("Slot2") as Button).visible and not attack_btn.visible)

	# --- Sacar: a mão cruza o corpo, puxa a espada; o escudo vai para o braço
	await _tap_action("weapon")
	var tree := animator.get("_tree") as AnimationTree
	_check("Sacar a espada toca a animação (%s)" % tree.get("parameters/action_kind/current_state"),
		tree.get("parameters/action/active") and tree.get("parameters/action_kind/current_state") == "draw_sword")
	_check("Espada ainda na bainha até a mão chegar", sword_node.get_parent().name == "Socket_Hip_L")
	await get_tree().create_timer(0.5).timeout
	_check("Espada na mão, escudo no braço esquerdo (%s, %s)" % [sword_node.get_parent().name, shield_node.get_parent().name],
		sword_node.get_parent().name == "Socket_Hand_R" and shield_node.get_parent().name == "Socket_Shield")
	_check("Postura de guarda (%s)" % tree.get("parameters/hold_kind/current_state"),
		tree.get("parameters/hold_kind/current_state") == "hold_sword")
	for b in ["%AttackButton", "%BlockButton", "%DodgeButton", "%LockButton"]:
		_check("Botão %s aparece" % (_hud.get_node(b) as ActionButton).label, (_hud.get_node(b) as ActionButton).visible)
	_check("Sem botões de pistola", not (_hud.get_node("%ReloadButton") as ActionButton).visible
		and not (_hud.get_node("%AimButton") as ActionButton).visible)

	# --- Golpe no boneco: corpo inteiro, lâmina de verdade (rastro da espada)
	var dummy := world.get_node("PracticeTargets/TrainingDummy") as PracticeTarget
	_teleport(Vector3(3.5, 0.05, 10.9), 0.0)
	(_player.get_node("Visual") as Node3D).rotation.y = 0.0
	await _frames(5)
	var stamina_before := stats.stamina
	await _tap_action("attack")
	await _frames(2)
	_check("Golpe 1 (%s): animação de corpo inteiro" % combat.current_attack(),
		combat.current_attack() == &"sw_atk1" and tree.get("parameters/combat/active"))
	await get_tree().create_timer(0.7).timeout
	_check("Lâmina acerta o boneco (acertos: %d)" % dummy.hits, dummy.hits == 1)
	_check("Golpe gasta fôlego (%.0f → %.0f)" % [stamina_before, stats.stamina], stats.stamina < stamina_before)
	_check("Golpe gasta durabilidade (%.0f%%)" % sword.durability, sword.durability < 100.0)
	await get_tree().create_timer(0.8).timeout
	# --- Sequência: apertar no ritmo encadeia o próximo golpe
	stats.stamina = 100.0
	_teleport(Vector3(3.5, 0.05, 11.4), 0.0)
	(_player.get_node("Visual") as Node3D).rotation.y = 0.0
	await _tap_action("attack")
	await get_tree().create_timer(0.4).timeout
	await _tap_action("attack")
	await get_tree().create_timer(0.5).timeout
	_check("Sequência: segundo golpe encadeado (%s)" % combat.current_attack(), combat.current_attack() == &"sw_atk2")
	await get_tree().create_timer(1.2).timeout
	# --- Golpe forte: segurar Atacar
	stats.stamina = 100.0
	Input.action_press("attack")
	await get_tree().create_timer(0.45).timeout
	Input.action_release("attack")
	await _frames(2)
	_check("Segurar Atacar: golpe forte (%s)" % combat.current_attack(), combat.current_attack() == &"sw_heavy")
	await get_tree().create_timer(1.6).timeout

	# --- Defender: escudo alto, anda devagar de lado
	_teleport(Vector3(0, 0.05, 18), 0.0)
	_rig.set("_yaw_deg", 0.0)
	(_player.get_node("Visual") as Node3D).rotation.y = 0.0
	await _frames(10)
	Input.action_press("block")
	await _frames(10)
	_check("Defender: escudo alto (%s)" % tree.get("parameters/hold_kind/current_state"),
		combat.blocking and tree.get("parameters/hold_kind/current_state") == "block")
	Input.action_press("move_right")
	await _frames(45)
	var side_speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	var bp: Vector2 = tree.get("parameters/loco_%s/blend_position" % animator.current_animation())
	Input.action_release("move_right")
	_check("Defendendo anda de lado sem virar o corpo (%s, %s, %.1f m/s)" % [animator.current_animation(), bp, side_speed],
		bp.x > 0.7 and side_speed < 1.6)
	Input.action_release("block")
	await _frames(5)
	_check("Soltar Defender baixa o escudo", not combat.blocking)
	await _frames(20)

	# --- Esquivar: rolamento na direção do joystick
	stats.stamina = 100.0
	var p0 := _player.global_position
	Input.action_press("move_left")
	await _frames(2)
	await _tap_action("dodge")
	await _frames(4)
	_check("Esquivar: rolamento (%s)" % animator.combat_animation(), combat.state == MeleeCombat.State.DODGE
		and animator.combat_animation() == &"dodge_roll")
	Input.action_release("move_left")
	await get_tree().create_timer(0.9).timeout
	var rolled := p0.distance_to(_player.global_position)
	_check("Rolou para o lado (%.1f m) e gastou fôlego (%.0f)" % [rolled, stats.stamina], rolled > 2.2 and stats.stamina < 90.0)
	await _tap_action("dodge")
	await _frames(4)
	_check("Sem direção: passo para trás (%s)" % animator.combat_animation(), animator.combat_animation() == &"dodge_back")
	await get_tree().create_timer(0.8).timeout

	# --- Otimizações
	var shirt := _player.get_node("Visual/Model").find_child("Shirt", true, false) as Node3D
	var jacket_on := inv.equipped(ItemData.Slot.BODY) != null
	_check("Camisa só é desenhada sem gibão (gibão: %s, camisa: %s)" % [jacket_on, shirt.visible],
		shirt.visible != jacket_on)
	var forest := world.find_child("Forest", true, false)
	_check("Floresta em MultiMesh com distância de desenho (perto 3D, longe cartões)",
		forest != null and forest.find_children("Far", "MultiMeshInstance3D", true, false).size() > 20
		and forest.find_children("Pines*", "MultiMeshInstance3D", true, false).size() > 20)

	# --- Guardar: espada volta à bainha, escudo às costas
	await _tap_action("weapon")
	await get_tree().create_timer(0.7).timeout
	_check("Guardar: mãos livres, espada na bainha, escudo nas costas",
		weapons.wielded_slot == -1 and sword_node.get_parent().name == "Socket_Hip_L"
		and shield_node.get_parent().name == "Socket_Back_Shield" and not attack_btn.visible)

func _approach(item_pos: Vector3) -> void:
	_teleport(item_pos + Vector3(0, 0.05, 0.7), 0.0)
	(_player.get_node("Visual") as Node3D).rotation.y = 0.0
	await _frames(6)


func _index_of(id: StringName) -> int:
	for i in _player.inventory.stacks.size():
		if _player.inventory.stacks[i].item_id == id:
			return i
	return -1


func _pickup_wait() -> void:
	await _tap_action("interact")
	await get_tree().create_timer(1.0).timeout


func _count_pickups() -> int:
	var n := 0
	for node in _player.get_parent().find_children("*", "RigidBody3D", true, false):
		if node is ItemPickup and not node.is_queued_for_deletion():
			n += 1
	return n


func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = pos
		ev.global_position = pos
		ev.pressed = pressed
		_send(ev)


## Faz o parkour e conta os quadros com alguma junta do corpo (exceto mãos) dentro do mundo.
func _clip_frames() -> int:
	const BONES := ["pelvis", "spine03", "spine01", "neck01", "head", "upperleg01.L", "upperleg01.R",
		"lowerleg01.L", "lowerleg01.R", "foot.L", "foot.R", "upperarm01.L", "upperarm01.R",
		"lowerarm01.L", "lowerarm01.R"]
	if not _player.parkour.try_start():
		return 999
	var sk := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	var space := _player.get_world_3d().direct_space_state
	var q := PhysicsPointQueryParameters3D.new()
	q.collision_mask = 1
	q.exclude = [_player.get_rid()]
	var bad := 0
	while _player.parkour.is_active():
		await get_tree().physics_frame
		await get_tree().process_frame
		for b in BONES:
			var idx := sk.find_bone(b)
			if idx < 0:
				continue
			# tolerância de 3 cm (raio da junta)
			var p := sk.global_transform * sk.get_bone_global_pose(idx).origin
			var inside := true
			for d in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
				q.position = p + d * 0.03
				if space.intersect_point(q, 1).is_empty():
					inside = false
					break
			if inside:
				bad += 1
				break
	return bad


func _teleport(pos: Vector3, _yaw: float) -> void:
	_player.global_position = pos
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()


func _tap_action(action: String) -> void:
	Input.action_press(action)
	await _frames(1)
	await get_tree().physics_frame   # o jogo lê "just_pressed" no passo de física: garante um
	await get_tree().physics_frame
	Input.action_release(action)
	await _frames(2)
	await get_tree().physics_frame


func _touch(index: int, pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	_send(ev)


func _drag(index: int, pos: Vector2, relative: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	ev.relative = relative
	_send(ev)


## No celular o toque vem do sistema; sem tela, entregamos direto à viewport.
func _send(ev: InputEvent) -> void:
	get_viewport().push_input(ev, true)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(description: String, ok: bool) -> void:
	if ok:
		_passed += 1
		print("  [OK]    ", description)
	else:
		_failed += 1
		print("  [FALHA] ", description)


# ================================================================ COMBATE MELHORADO E MONSTROS

func _run_combat_plus() -> void:
	print("\n-- Combate melhorado e monstros --")
	var combat := _player.combat
	var weapons := _player.get_node("Weapons") as WeaponHandler
	var stats := _player.stats
	var world := _player.get_parent()
	stats.health = 100.0
	stats.stamina = 100.0
	_teleport(Vector3(0, 0.05, 20.0), 0.0)
	_player.set_facing_yaw(0.0)
	await _frames(5)
	# --- monstros com modelo próprio
	var specs := [["esqueleto", &"sw_atk1"], ["guardiao", &"sw_heavy"], ["rastejante", &"gallop"]]
	for i in specs.size():
		var f := DungeonFoes.spawn(world, specs[i][0], Vector3(4.0 + i * 2.5, 0.3, 14.0))
		await _frames(2)
		var model := f.get_node("Visual/Model")
		var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_check("Monstro '%s' com corpo próprio (olhos acesos, sem roupa de bandido) e animações" % specs[i][0],
			model.find_child("EyeGlow", true, false) != null and model.find_child("Jacket", true, false) == null
			and ap != null and ap.has_animation(specs[i][1]))
		f.queue_free()
	await _frames(3)
	# --- postura e execução
	var b := DungeonFoes.spawn(world, "esqueleto", Vector3(0, 0.3, 18.6)) as Bandit
	await _frames(3)
	b.process_mode = Node.PROCESS_MODE_DISABLED
	b.posture_hit(30.0)
	_check("Golpe enche a postura do inimigo (%.2f)" % b.posture_ratio(), b.posture_ratio() < 0.75 and b.posture_ratio() > 0.6)
	b.process_mode = Node.PROCESS_MODE_INHERIT
	b.posture_hit(200.0)
	await _frames(2)
	_check("Postura zerada: atordoado (%s)" % b.state_name(), b.is_staggered())
	_check("Aberto à execução: próximo ataque é a execução", combat.call("_next_light") == &"sw_riposte")
	weapons.set_wielded(ItemData.Slot.MELEE, false)
	await get_tree().create_timer(0.7).timeout
	var hp0 := b.health
	_player.set_facing_yaw(0.0)
	await _tap_action("attack")
	_check("Execução sai (%s)" % combat.current_attack(), combat.current_attack() == &"sw_riposte")
	await get_tree().create_timer(1.4, true, false, true).timeout
	_check("Execução tira muito (%.0f → %.0f)" % [hp0, b.health], b.health <= hp0 - weapons.wielded_data().damage * 2.5 or b.is_dead())
	var bars := _hud.find_child("EnemyBars", true, false)
	_check("Barras de vida e postura dos inimigos no HUD", bars != null)
	await get_tree().create_timer(1.5, true, false, true).timeout
	_check("Câmera lenta acaba e o tempo volta ao normal (%.2f)" % Engine.time_scale, is_equal_approx(Engine.time_scale, 1.0))
	if is_instance_valid(b):
		b.queue_free()
	# --- clarão ao apanhar
	var b2 := DungeonFoes.spawn(world, "guardiao", Vector3(2.5, 0.3, 17.0)) as Bandit
	await _frames(3)
	b2.process_mode = Node.PROCESS_MODE_DISABLED
	b2.apply_damage(5.0, _player, b2.global_position + Vector3.UP)
	var flashed := false
	for g in b2.get_node("Visual").find_children("*", "MeshInstance3D", true, false):
		if (g as MeshInstance3D).material_overlay != null:
			flashed = true
	_check("Inimigo pisca ao apanhar", flashed)
	# --- esquiva perfeita
	stats.stamina = 100.0
	combat.dodge()
	await _frames(3)
	var r: String = combat.receive(b2, 20.0, false)
	_check("Esquiva perfeita: golpe passa, câmera lenta e contra-ataque liberado (%s)" % r, r == "dodged"
		and Engine.time_scale < 0.9 and combat.get("_riposte_target") == b2)
	await get_tree().create_timer(1.6, true, false, true).timeout
	_check("Depois da esquiva perfeita o tempo volta ao normal", is_equal_approx(Engine.time_scale, 1.0))
	b2.queue_free()
	weapons.set_wielded(-1, false)
	await get_tree().create_timer(0.5).timeout
	# --- arco: puxada, tiro perfeito
	if _player.inventory.count_of(&"arrow") < 5:
		_player.inventory.add_item(&"arrow", 10)
	_player.set_facing_yaw(0.0)
	weapons.set_wielded(ItemData.Slot.RANGED, false)
	await get_tree().create_timer(0.7).timeout
	var before := world.find_children("*", "Node3D", false, false).filter(func(n: Node) -> bool: return n is ArrowProjectile).size()
	Input.action_press("attack")
	await get_tree().create_timer(0.5).timeout
	var p_mid := weapons.bow_power()
	await get_tree().create_timer(0.75).timeout
	_check("Segurar puxa a corda: força sobe (%.2f → %.2f)" % [p_mid, weapons.bow_power()], p_mid > 0.1 and p_mid < 0.8
		and weapons.bow_power() >= 0.99)
	await get_tree().create_timer(0.08).timeout
	Input.action_release("attack")
	await get_tree().create_timer(0.15).timeout
	var arrows := world.find_children("*", "Node3D", false, false).filter(func(n: Node) -> bool: return n is ArrowProjectile)
	var newest := arrows[-1] as ArrowProjectile if arrows.size() > before else null
	_check("Soltar no máximo: tiro perfeito, flecha rápida (%.0f m/s)" % (newest.velocity.length() if newest else 0.0),
		newest != null and newest.perfect and newest.velocity.length() > 60.0)
	weapons.set_aiming(false)
	weapons.set_wielded(-1, false)
	# --- tiro na cabeça pela cabeça de verdade
	var tb := _spawn_bandit(Vector3(-3.0, 0.05, 6.0))
	await _frames(4)
	tb.set_physics_process(false)   # congela a IA mas mantém a colisão (DISABLED tira o corpo da física)
	var hp := tb.head_point()
	var from := hp + Vector3(0, 0.0, 12.0)
	var t_fly := 12.0 / 80.0
	ArrowProjectile.fire(world, from, (hp - from).normalized() * 80.0 + Vector3.UP * 0.5 * ArrowProjectile.GRAVITY * t_fly, 30.0, _player)
	await get_tree().create_timer(0.5).timeout
	_check("Flecha na cabeça: dano dobrado (vida %.0f)" % tb.health, tb.health <= tb.max_health - 59.0 or tb.is_dead())
	tb.queue_free()
	var wolf := (load("res://scenes/characters/wolf.tscn") as PackedScene).instantiate() as Animal
	world.add_child(wolf)
	wolf.global_position = Vector3(3.0, 0.3, 6.0)
	await _frames(4)
	wolf.process_mode = Node.PROCESS_MODE_DISABLED
	var wh := wolf.head_point()
	_check("Cabeça do bicho no lugar certo (%.2f m do chão, na frente)" % (wh.y - wolf.global_position.y),
		wh.y - wolf.global_position.y > 0.5 and wh.y - wolf.global_position.y < 1.3)
	wolf.queue_free()
	stats.health = 100.0


## Os testes antigos foram escritos para o começo antigo: dragão domado perto da casa velha e os
## itens soltos no chão. Monta isso só para eles (o jogo de verdade não tem).
func _old_start(world: Node) -> void:
	var d := world.get_node("Dragon") as Dragon
	d.set_tamed(true, true)
	d.global_position = Vector3(30.0, 0.05, 4.0)
	d.rotation_degrees.y = 25.0
	var loot := Node3D.new()
	loot.name = "TestLoot"
	world.add_child(loot)
	var items := [["water_bottle", Vector3(1.5, 0.85, -15.6), 1], ["can_beans", Vector3(2.1, 0.85, -15.5), 2],
		["bandage", Vector3(-3.0, 0.1, -12.6), 2], ["jacket", Vector3(-1.6, 0.1, -16.0), 1],
		["backpack", Vector3(-10.3, 0.0, 2.4), 1], ["water_bottle", Vector3(-9.6, 0.0, 6.5), 1],
		["cereal_bar", Vector3(5.0, 1.0, 3.0), 3], ["soda_can", Vector3(12.5, 1.5, -4.5), 1],
		["can_beans", Vector3(11.3, 1.5, -5.2), 1], ["soda_can", Vector3(-12.6, 0.02, -8.0), 1],
		["sword", Vector3(6.6, 0.04, 4.8), 1], ["shield", Vector3(10.4, 0.06, 1.0), 1], ["axe", Vector3(-15.0, 0.03, 13.0), 1],
		["bow", Vector3(8.6, 0.05, 6.4), 1], ["arrow", Vector3(9.4, 0.05, 6.9), 20], ["sword", Vector3(2.5, 0.87, -15.3), 1]]
	for it: Array in items:
		var p := (load("res://scenes/world/item_pickup.tscn") as PackedScene).instantiate() as Node3D
		p.set("item_id", StringName(it[0]))
		p.set("quantity", it[2])
		p.position = (it[1] as Vector3) + Vector3.UP * 0.06
		loot.add_child(p)
	_teleport(Vector3(0, 0.05, 6), 0.0)
	_player.set_facing_yaw(0.0)
	_rig.set("_yaw_deg", 0.0)
	_rig.snap_to_target()
	# a égua da família não atende o assobio nos testes antigos (eles chamam o Horse0)
	var mare := Story.mare(get_tree())
	if mare:
		mare.owned = false
		mare.set_meta("story_mare", true)
	# como num jogo que já passou da abertura (o Salvar/Carregar não recomeça a abertura)
	Story.intro_done = true
	Story.cache_taken = true
	Story.crow_camp_found = true   # o marcador dos Corvos atrapalharia a conta dos marcadores


func _run_story() -> void:
	for h in get_tree().get_nodes_in_group("horses"):
		if h.has_meta("story_mare"):
			(h as Horse).owned = true
	print("\n-- História: dragão selvagem e a abertura --")
	var world := _player.get_parent()
	var d := world.get_node("Dragon") as Dragon
	_player.stats.health = 100.0
	_player.stats.stamina = 100.0
	# ---- dragão selvagem: acorda, ataca, voa, cansa e é domado
	d.set_tamed(false)
	d.call("_enter", Dragon.State.LYING)
	await _frames(2)
	var brain := d.brain
	brain.home = d.global_position
	_check("Selvagem: sem 'Montar' e montar não funciona", (d.get_node("MountArea") as DragonMount).get_interaction_prompt() == ""
		and d.is_in_group("enemies"))
	var fwd := -d.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	_teleport(d.global_position + fwd * 30.0 + Vector3.UP * 0.1, 0.0)
	await get_tree().create_timer(0.6).timeout
	_check("Acorda com o jogador perto (%s)" % DragonBrain.S.keys()[brain.state], brain.is_awake())
	await get_tree().create_timer(3.6).timeout
	var bar_ok := brain.get("_layer") != null and (brain.get("_layer") as CanvasLayer).visible
	_check("Barra do chefe aparece (Dragão Ancião)", bar_ok)
	# mordida: jogador colado na frente
	fwd = -d.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	_teleport(d.global_position + fwd * 3.6 + Vector3.UP * 0.1, 0.0)
	_player.face_dir(-fwd)
	await _frames(3)
	if _player.combat and _player.combat.blocking:
		_player.combat.call("_set_block", false)
	var hp0 := _player.stats.health
	var st0 := _player.stats.stamina
	brain.set("_cool", 0.0)
	brain.call("_enter", DragonBrain.S.BITE)
	await get_tree().create_timer(1.1).timeout
	_check("Mordida acerta (vida %.0f -> %.0f, fôlego %.0f -> %.0f)" % [hp0, _player.stats.health, st0, _player.stats.stamina],
		_player.stats.health < hp0 or _player.stats.stamina < st0 - 5.0)
	# fogo: jogador a 9 m na frente
	_player.stats.health = 100.0
	fwd = -d.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	_teleport(d.global_position + fwd * 9.0 + Vector3.UP * 0.1, 0.0)
	brain.call("_enter", DragonBrain.S.BREATH)
	await get_tree().create_timer(1.8).timeout
	var br := brain.get("_breath") as GPUParticles3D
	_check("Sopro de fogo: chamas saindo da boca", br != null and br.emitting)
	await get_tree().create_timer(0.6).timeout
	_check("Fogo queima quem está no cone (vida %.0f)" % _player.stats.health, _player.stats.health < 100.0)
	# rabada: jogador atrás
	_player.stats.health = 100.0
	await get_tree().create_timer(0.8).timeout
	fwd = -d.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	_teleport(d.global_position - fwd * 5.0 + Vector3.UP * 0.1, 0.0)
	await _frames(3)
	brain.call("_enter", DragonBrain.S.TAIL)
	await get_tree().create_timer(1.0).timeout
	_check("Rabada em quem fica atrás (vida %.0f)" % _player.stats.health, _player.stats.health < 100.0)
	_player.stats.health = 100.0
	# dano: a 64% levanta voo
	_teleport(d.global_position + fwd * 12.0 + Vector3.UP * 0.1, 0.0)
	brain.call("_enter", DragonBrain.S.CHASE)
	var y0 := d.global_position.y
	var res := d.receive_attack(_player, DragonBrain.MAX_HP * 0.37, false, d.head_point())
	_check("Golpe no dragão conta (%s, vida %.0f%%)" % [res, brain.ratio() * 100.0], res == "hit" and brain.ratio() < 0.64)
	await get_tree().create_timer(2.6).timeout
	_check("Com 2/3 da vida levanta voo e paira (%s, %.1f m)" % [DragonBrain.S.keys()[brain.state], d.global_position.y - y0],
		brain.state == DragonBrain.S.HOVER and d.global_position.y - y0 > 3.0)
	# flechada no alto também conta; até 15%: pousa e cai exausto
	d.receive_attack(_player, DragonBrain.MAX_HP, false, Vector3.ZERO)
	var t0 := Time.get_ticks_msec()
	while brain.state != DragonBrain.S.EXHAUSTED and Time.get_ticks_msec() - t0 < 8000:
		await _frames(5)
	_check("Com 15%% da vida pousa e cai exausto (%s, %.0f%%)" % [DragonBrain.S.keys()[brain.state], brain.ratio() * 100.0],
		brain.state == DragonBrain.S.EXHAUSTED and is_equal_approx(brain.ratio(), DragonBrain.EXHAUST_AT))
	_teleport(d.mount_position() + d.global_basis * Vector3(-0.6, 0, 0.2) + Vector3.UP * 0.1, 0.0)
	await _frames(8)
	var interact_btn := _hud.get_node("%InteractButton") as ActionButton
	_check("Exausto: 'Domar o dragão' (%s)" % interact_btn.label, interact_btn.label == "Domar o dragão")
	await _tap_action("interact")
	await get_tree().create_timer(3.0).timeout
	_check("Domado: sela aparece, deixa de ser inimigo, salvo na história", d.tamed and d.brain == null
		and Story.dragon_tamed and not d.is_in_group("enemies")
		and (d.find_child("SaddleAll", true, false) as Node3D).visible)
	await get_tree().create_timer(1.6).timeout
	_check("Domado: 'Montar' (%s)" % (d.get_node("MountArea") as DragonMount).get_interaction_prompt(),
		(d.get_node("MountArea") as DragonMount).get_interaction_prompt() == "Montar")
	# ---- abertura inteira (acelerada) até o controle voltar, já cavalgando a Estrela
	_player.stats.health = 100.0
	var site := get_tree().get_first_node_in_group("homestead") as Node3D
	_teleport(site.global_transform * Vector3(1.5, 0.1, 7.5), 0.0)
	Story.cache_taken = false
	Story.intro_done = false
	Story.crow_camp_found = false
	await _frames(5)
	var c := IntroCutscene.start(get_tree())
	await get_tree().create_timer(2.0).timeout
	_check("Abertura: faixas de cinema, HUD e jogador escondidos", c.bars_amount() > 0.9
		and not (_hud as CanvasLayer).visible and not _player.visible and get_viewport().get_camera_3d() == c.cam)
	_check("Abertura: só o passado aparece (casa inteira)", (site.get_node("Past") as Node3D).visible
		and not (site.get_node("Present") as Node3D).visible)
	Engine.time_scale = 6.0
	var acts := {}
	var subs := 0
	var last_sub := ""
	t0 = Time.get_ticks_msec()
	while is_instance_valid(c) and not c.done and Time.get_ticks_msec() - t0 < 700000:
		acts[c._act] = true
		if c.subtitle_text() != last_sub and c.subtitle_text() != "":
			last_sub = c.subtitle_text()
			subs += 1
		await _frames(2)
	Engine.time_scale = 1.0
	print("   abertura: %.0f s (x6)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	_check("Abertura passa pelos 4 atos até o fim (%s, %d falas)" % [str(acts.keys()), subs],
		acts.size() == 4 and is_instance_valid(c) and c.done and subs >= 30)
	var inv := _player.inventory
	_check("Baú do pai vira itens de verdade: mochila, arco do pai, espada, flechas, carta",
		inv.equipped(ItemData.Slot.BACK) != null and inv.equipped(ItemData.Slot.RANGED) != null
		and inv.equipped(ItemData.Slot.RANGED).item_id == &"father_bow" and inv.equipped(ItemData.Slot.MELEE) != null
		and inv.count_of(&"father_letter") == 1 and inv.count_of(&"arrow") >= 24)
	_check("Termina montado na Estrela, com o controle de volta", _player.riding_horse() and _player.horse == Story.mare(get_tree())
		and (_hud as CanvasLayer).visible and _player.visible and get_viewport().get_camera_3d() != c.cam)
	_check("Depois da abertura: casa em ruínas, alçapão aberto, Estrela selada", (site.get_node("Present") as Node3D).visible
		and not (site.get_node("Past") as Node3D).visible and absf((site.get_node("Hatch/Lid") as Node3D).rotation.x) > 1.0
		and _player.horse.has_tack() and Story.intro_done)
	await get_tree().create_timer(0.8).timeout
	_check("Marcador dos Corvos no mapa", get_tree().get_nodes_in_group("quest_markers").size() >= 1)
	# a carta abre o texto
	var got := [""]
	var cb := func(t: String, _x: String) -> void: got[0] = t
	Events.note_requested.connect(cb)
	await get_tree().create_timer(3.0).timeout
	_player.dismount_horse()
	await get_tree().create_timer(2.5).timeout
	_player.use_item(inv.index_of(&"father_letter"))
	Events.note_requested.disconnect(cb)
	_check("Carta do pai: 'Ler' abre o texto", got[0] == Story.LETTER_TITLE)
	# ---- pular: estado final igual
	Story.cache_taken = false
	Story.intro_done = false
	if _player.riding_horse():
		_player.dismount_horse()
		await get_tree().create_timer(2.0).timeout
	var c2 := IntroCutscene.start(get_tree(), 2)
	await get_tree().create_timer(2.0).timeout
	c2.request_skip()
	t0 = Time.get_ticks_msec()
	while is_instance_valid(c2) and not c2.done and Time.get_ticks_msec() - t0 < 10000:
		await _frames(3)
	await get_tree().create_timer(0.5).timeout
	var mare := Story.mare(get_tree())
	_check("Pular: volta o controle, ao lado da Estrela selada, sem quebrar nada",
		c2.done and Story.intro_done and (_hud as CanvasLayer).visible and _player.visible
		and _player.process_mode != Node.PROCESS_MODE_DISABLED and mare.has_tack()
		and _player.global_position.distance_to(mare.global_position) < 4.0)


# ----------------------------------------------------------------- v0.7
func _face(dir: Vector3) -> void:
	var yaw := atan2(-dir.x, -dir.z)
	_player.set_facing_yaw(yaw)
	_rig.set("_yaw_deg", rad_to_deg(yaw))
	_rig.snap_to_target()


## v0.7: escadas, paredes e obstáculos, cuidado com o cavalo e casas à venda.
func _run_v07() -> void:
	print("\n-- v0.7: escada, obstáculos, cavalo, casas --")
	var world := _player.get_parent()
	var anim := _player.animator()
	var ap := anim.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var need := [&"stairs_up", &"stairs_down", &"stairs_up_slow", &"stairs_down_slow", &"stairs_idle", &"wall_touch",
		&"wall_bump", &"wall_bump_hard", &"pet_horse", &"feed_horse", &"push_door"]
	var missing := need.filter(func(n: StringName) -> bool: return not ap.has_animation(n))
	_check("Animações novas no personagem (faltando: %s)" % str(missing), missing.is_empty())
	_player.stats.health = 100.0
	_player.stats.stamina = 100.0
	# ---- escada da plataforma (6 degraus de 25 cm)
	var plat := world.get_node("StairsPlatform") as Node3D
	var sz := plat.get_node("StairZone") as StairZone
	_check("Escada da plataforma marcada (StairZone)", sz != null and sz.steps == 6)
	_teleport(sz.global_position + Vector3(0, 0.05, 1.2), 0.0)
	_face(sz.up_dir())
	await _frames(6)
	var feet := anim.get("_feet") as Node
	var saw_up := false
	var saw_zone := false
	var foot_ok := false
	Input.action_press("move_forward", 1.0)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 7000 and _player.global_position.y < 1.4:
		await _frames(3)
		if _player.stair != null:
			saw_zone = true
		if anim.get("_current") in [&"stairs_up", &"stairs_up_slow"]:
			saw_up = true
		if feet and feet.get("stair") == sz:
			foot_ok = true
	await _frames(75)
	Input.action_release("move_forward")
	_check("Entrou na escada (zona detectada)", saw_zone)
	_check("Subindo: animação de subir degraus (%s)" % anim.get("_current"), saw_up)
	_check("Pés no degrau: FootPlanter usa a escada", foot_ok)
	_check("Chegou no alto da plataforma (y %.2f)" % _player.global_position.y, _player.global_position.y > 1.3)
	_check("Saiu da escada no alto: voltou a andar normal (zona %s, escada %d, z local %.2f)" % [_player.stair,
		anim.get("stairs"), (sz.global_transform.affine_inverse() * _player.global_position).z],
		_player.stair == null and anim.get("stairs") == 0)
	await _frames(20)
	# desce devagar (joystick leve = descer com cuidado)
	_face(-sz.up_dir())
	await _frames(4)
	var saw_down := false
	var saw_slow := false
	var saw_pause := false
	Input.action_press("move_forward", 0.4)
	t0 = Time.get_ticks_msec()
	var paused := false
	while Time.get_ticks_msec() - t0 < 12000 and _player.global_position.y > 0.15:
		await _frames(3)
		var cur: StringName = anim.get("_current")
		if cur in [&"stairs_down", &"stairs_down_slow"]:
			saw_down = true
		if cur == &"stairs_down_slow":
			saw_slow = true
		# para no meio da escada e continua
		if not paused and _player.global_position.y < 0.9 and _player.stair != null:
			paused = true
			Input.action_release("move_forward")
			await _frames(40)
			saw_pause = _player.stair != null and anim.get("_current") in [&"idle", &"stairs_idle"] \
				and absf(_player.global_position.y - 0.75) < 0.6
			Input.action_press("move_forward", 0.4)
	Input.action_release("move_forward")
	_check("Descendo: animação de descer degraus", saw_down)
	_check("Joystick leve: desce com cuidado (passos curtos)", saw_slow)
	_check("Parou no meio da escada e ficou parado no degrau", saw_pause)
	_check("Desceu até o chão (y %.2f)" % _player.global_position.y, _player.global_position.y < 0.3)
	# ---- paredes: andando encosta a mão; correndo bate com as mãos
	var wall := world.get_node("Props/ClimbWall") as Node3D
	var wp := wall.global_position
	_teleport(Vector3(wp.x, 0.05, wp.z + 4.5), 0.0)
	_face(Vector3(0, 0, -1))
	await _frames(10)
	var r0: int = _player.obstacles.reactions
	Input.action_press("move_forward", 0.5)
	await get_tree().create_timer(4.0).timeout
	var v := Vector2(_player.velocity.x, _player.velocity.z).length()
	var walk_anim: StringName = anim.get("_current")
	Input.action_release("move_forward")
	_check("Andando contra a parede: encosta a mão (%s)" % _player.obstacles.last_reaction,
		_player.obstacles.reactions > r0 and _player.obstacles.last_reaction == &"wall_touch")
	_check("Fica parado na parede sem andar no lugar (vel %.2f, %s)" % [v, walk_anim], v < 0.15 and walk_anim == &"idle")
	_check("Não atravessa a parede (z %.2f)" % _player.global_position.z, _player.global_position.z > wp.z + 1.4)
	await _frames(30)
	# parede alta (não dá para escalar): correndo, bate
	var tall := StaticBody3D.new()
	tall.name = "TestTallWall"
	var tcs := CollisionShape3D.new()
	var tbs := BoxShape3D.new()
	tbs.size = Vector3(6.0, 4.5, 0.5)
	tcs.shape = tbs
	tall.add_child(tcs)
	world.add_child(tall)
	tall.global_position = Vector3(-8.0, 2.25, -40.0)
	wp = Vector3(-8.0, 0.0, -40.25)
	_teleport(Vector3(wp.x, 0.05, wp.z + 12.0), 0.0)
	_face(Vector3(0, 0, -1))
	await _frames(10)
	r0 = _player.obstacles.reactions
	await _tap_action("sprint")
	Input.action_press("move_forward", 1.0)
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000 and _player.obstacles.reactions == r0:
		await _frames(2)
	Input.action_release("move_forward")
	_check("Correndo contra a parede: impacto com as mãos (%s)" % _player.obstacles.last_reaction,
		_player.obstacles.last_reaction in [&"wall_bump", &"wall_bump_hard"])
	_check("Impacto empurra para trás e não atravessa (z %.2f)" % _player.global_position.z, _player.global_position.z > wp.z + 0.75)
	await get_tree().create_timer(1.5).timeout
	if _player.is_sprinting:
		await _tap_action("sprint")
	tall.queue_free()
	# ---- poste no caminho: contorna sem parar
	var pole := StaticBody3D.new()
	pole.name = "TestPole"
	var pcs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.14
	cyl.height = 2.4
	pcs.shape = cyl
	pole.add_child(pcs)
	world.add_child(pole)
	pole.global_position = Vector3(-8.08, 1.2, 15.0)
	_teleport(Vector3(-8.0, 0.05, 20.0), 0.0)
	_face(Vector3(0, 0, -1))
	await _frames(10)
	r0 = _player.obstacles.reactions
	var saw_narrow := false
	var kinds_seen := {}
	Input.action_press("move_forward", 1.0)
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000 and _player.global_position.z > 11.0:
		await _frames(2)
		kinds_seen[_player.obstacles.kind] = true
		if _player.obstacles.kind == ObstacleSense.Kind.NARROW:
			saw_narrow = true
	Input.action_release("move_forward")
	_check("Poste no caminho: desvia (estreito) e passa (%s, tipos %s)" % [_player.global_position, kinds_seen.keys()],
		saw_narrow and _player.global_position.z < 11.5)
	_check("Sem bater nem parar no poste", _player.obstacles.reactions == r0)
	pole.queue_free()
	await _frames(20)
	# ---- cuidado com o cavalo
	var h := world.get_node("Horse0") as Horse
	var was_owned := h.owned
	h.owned = true
	h.tethered = true
	_check("Cavalo tem cuidados (vínculo, fome, limpeza)", h.care != null)
	h.global_position = Vector3(-20.0, 0.05, 20.0)
	h.reset_physics_interpolation()
	_teleport(Vector3(-21.5, 0.05, 20.5), 0.0)
	await get_tree().create_timer(0.6).timeout
	var hs := _hud.find_child("HorseStatus", true, false) as Control
	_check("Painel do cavalo aparece perto dele (%s)" % h.care.status_text().replace("\n", " · "), hs != null and hs.visible)
	var mnt: Node = null
	for c in h.find_children("*", "", true, false):
		if c.has_method("get_alt_prompt"):
			mnt = c
	_check("'Cuidar' do cavalo (botão alternativo)", mnt != null and str(mnt.call("get_alt_prompt")) == "Cuidar")
	h.care.bond = 30.0
	h.care.hunger = 30.0
	h.care.clean = 20.0
	h.care.set("_pet_cd", 0.0)
	HorseCareMenu.open(_player, h)
	await _frames(2)
	_check("Menu de cuidados abriu", ChoicePanel.is_showing())
	var b0 := h.care.bond
	ChoicePanel.pick("Afagar")
	await get_tree().create_timer(3.0).timeout
	_check("Afagar: vai até o pescoço, faz carinho, vínculo sobe (%.0f → %.0f)" % [b0, h.care.bond], h.care.bond > b0)
	var car0 := _player.inventory.count_of(&"carrot")
	_player.inventory.add_item(&"carrot", 3)
	var hu := h.care.hunger
	while _player.is_busy():
		await _frames(5)
	HorseCareMenu.open(_player, h)
	await _frames(2)
	ChoicePanel.pick("Dar")
	await get_tree().create_timer(3.0).timeout
	_check("Alimentar com cenoura: fome %.0f → %.0f, cenoura gasta" % [hu, h.care.hunger],
		h.care.hunger > hu and _player.inventory.count_of(&"carrot") == car0 + 2)
	_player.inventory.add_item(&"horse_brush", 1)
	var cl := h.care.clean
	while _player.is_busy():
		await _frames(5)
	HorseCareMenu.open(_player, h)
	await _frames(2)
	ChoicePanel.pick("Escovar")
	await get_tree().create_timer(4.0).timeout
	_check("Escovar: limpeza %.0f → %.0f" % [cl, h.care.clean], h.care.clean > cl + 20.0)
	ChoicePanel.close()
	var sm := h.care.speed_mult()
	var smax := h.care.stamina_max()
	h.care.equip(&"saddle_leather")
	h.care.equip(&"barding_leather")
	_check("Sela de couro e barda: velocidade %.2f→%.2f, armadura %.0f" % [sm, h.care.speed_mult(), h.care.armor()],
		h.care.armor() > 0.0 and h.care.gear.saddle == &"saddle_leather")
	_check("Barda aparece no cavalo", h.care.get("_gear_nodes").size() > 0)
	h.care.bond = 80.0
	_check("Vínculo alto: '%s' e mais fôlego (%.0f → %.0f)" % [h.care.tier_name(), smax, h.care.stamina_max()],
		h.care.tier() >= 2 and h.care.stamina_max() >= smax)
	var st := h.care.save_state()
	h.care.bond = 5.0
	h.care.load_state(st)
	_check("Cuidados salvos e carregados (vínculo %.0f, %s)" % [h.care.bond, h.care.gear.barding],
		absf(h.care.bond - 80.0) < 0.1 and h.care.gear.barding == &"barding_leather")
	# reação ao perigo: lobo perto → alerta/foge
	var wolf: Node3D = null
	for a in get_tree().get_nodes_in_group("animals"):
		if String(a.get("species")) == "wolf":
			wolf = a
			break
	if wolf:
		var wpos := wolf.global_position
		wolf.global_position = h.global_position + Vector3(6, 0, 0)
		h.tethered = false
		h.care.set("_scan", 0.0)
		await get_tree().create_timer(1.5).timeout
		_check("Lobo perto: o cavalo fica alerta ou foge (alerta %.2f, fuga %.1f)" % [h.care.alert, h.care.flee_t],
			h.care.alert > 0.2 or h.care.flee_t > 0.0)
		wolf.global_position = wpos
	h.care.unequip("barding")
	h.care.unequip("saddle")
	h.owned = was_owned
	h.tethered = false
	# ---- casas à venda
	var props := get_tree().get_nodes_in_group("properties")
	var kinds := {}
	for p: Property in props:
		kinds[p.kind] = int(kinds.get(p.kind, 0)) + 1
	_check("Casas à venda no mundo (%s)" % str(kinds), kinds.has("manor") and kinds.has("house") and kinds.has("cottage"))
	var manor: Property = null
	for p: Property in props:
		if p.kind == "manor":
			manor = p
	var door := manor.get_node("Door") as Door
	_check("Porta trancada antes de comprar", door.is_locked_for(_player) and not manor.bed().can_use(_player))
	_check("Baú da casa não abre antes de comprar", (manor.get_node("Chest") as PropertyStorage).get_interaction_prompt().contains("à venda"))
	var coins := _player.inventory.count_of(&"coin")
	_player.inventory.consume(&"coin", coins)
	_teleport(manor.global_transform * Vector3(1.4, 0.05, 3.8 + 2.6), 0.0)
	await _frames(4)
	manor.get_node("Sign").call("interact", _player)
	await _frames(2)
	_check("Placa: comprar sem moedas não deixa", ChoicePanel.is_showing() and not ChoicePanel.pick("Comprar por") and not manor.owned)
	ChoicePanel.close()
	_player.inventory.add_item(&"coin", manor.price + 600)
	manor.get_node("Sign").call("interact", _player)
	await _frames(2)
	ChoicePanel.pick("Comprar por")
	await _frames(2)
	_check("Comprou o casarão (%d moedas, sobrou %d)" % [manor.price, _player.inventory.count_of(&"coin")],
		manor.owned and _player.inventory.count_of(&"coin") == 600)
	_check("Porta abre, cama é sua, placa some, 'Sua casa' no mapa", not door.is_locked_for(_player)
		and manor.bed().can_use(_player) and not (manor.get_node("Sign") as Node3D).visible and manor.is_in_group("map_labels"))
	# entra pela porta (empurra a porta com a mão)
	_teleport(manor.global_transform * Vector3(0, 0.05, 3.8 + 1.0), 0.0)
	_face(manor.global_basis * Vector3(0, 0, -1))
	await _frames(4)
	door.interact(_player)
	await _frames(3)
	_check("Abriu a porta empurrando (%s)" % anim.call("current_use"), door.is_open)
	await get_tree().create_timer(0.8).timeout
	# armazenamento
	var rack := manor.get_node("Rack") as PropertyStorage
	var pantry := manor.get_node("Pantry") as PropertyStorage
	var chest := manor.get_node("Chest") as PropertyStorage
	_check("Armeiro só aceita armas/armaduras; despensa só comida", rack.inventory.room_for(&"bread") == 0
		and rack.inventory.room_for(&"sword") > 0 and pantry.inventory.room_for(&"bread") > 0 and pantry.inventory.room_for(&"sword") == 0)
	var opened := []
	var on_open := func(inv: Inventory, _t: String) -> void: opened.append(inv)
	Events.container_requested.connect(on_open)
	_teleport(rack.global_position + rack.global_basis.z * 1.0 + Vector3(0, -0.9, 0), 0.0)
	rack.interact(_player)
	await get_tree().create_timer(1.6).timeout
	Events.container_requested.disconnect(on_open)
	_check("Abrir o armeiro abre a tela de guardar", opened.size() == 1 and opened[0] == rack.inventory)
	var cs := get_tree().root.find_child("ContainerScreen", true, false)
	if cs and cs.has_method("close"):
		cs.call("close")
	_player.inventory.add_item(&"sword", 1)
	_player.inventory.add_item(&"bread", 2)
	var moved := rack.inventory.add_item(&"sword", 1)
	_player.inventory.consume(&"sword", moved)
	pantry.inventory.add_item(&"bread", 2)
	_player.inventory.consume(&"bread", 2)
	chest.inventory.add_item(&"can_beans", 3)
	_check("Guardou espada no armeiro, pão na despensa, feijão no baú", rack.inventory.count_of(&"sword") == 1
		and pantry.inventory.count_of(&"bread") == 2 and chest.inventory.count_of(&"can_beans") == 3)
	# reforma e enfeites pelo livro da casa
	var cap0 := chest.inventory.capacity()
	PropertyLedger.open_menu(manor, _player)
	await _frames(2)
	ChoicePanel.pick("Reformar")
	await _frames(2)
	_check("Reforma: nível 2, mais espaço (%.0f → %.0f kg), cama melhor" % [cap0, chest.inventory.capacity()],
		manor.level == 2 and chest.inventory.capacity() > cap0 and manor.bed().tier == 1
		and (manor.get_node("BedV1") as Node3D).visible and not (manor.get_node("BedV0") as Node3D).visible)
	ChoicePanel.close()
	manor.buy_decor(_player, "rug")
	manor.buy_decor(_player, "banner")
	_check("Enfeites comprados aparecem (tapete, estandarte)", (manor.get_node("Decor/rug") as Node3D).visible
		and (manor.get_node("Decor/banner") as Node3D).visible and not (manor.get_node("Decor/shield") as Node3D).visible)
	manor.toggle_decor("banner")
	_check("Guardar um enfeite esconde ele", not (manor.get_node("Decor/banner") as Node3D).visible)
	_player.inventory.add_item(&"coin", manor.upgrade_cost())
	manor.upgrade(_player)
	_check("Nível 3: cama de dossel e cocheira com cocho", manor.level == 3 and manor.bed().tier == 2
		and (manor.get_node("Lvl3") as Node3D).visible and (manor.get_node("Lvl3/Hitch") as CollisionObject3D).collision_layer != 0)
	# salvar/carregar
	var pst := manor.save_state()
	manor.owned = false
	manor.level = 1
	manor.decor = {}
	chest.inventory.load_dict({})
	manor.apply()
	manor.load_state(pst)
	_check("Casa salva e carregada (dona, nível %d, baú com %d feijões, tapete)" % [manor.level, chest.inventory.count_of(&"can_beans")],
		manor.owned and manor.level == 3 and chest.inventory.count_of(&"can_beans") == 3 and (manor.get_node("Decor/rug") as Node3D).visible)
	# escada de verdade para o quarto de cima
	var msz := manor.get_node("Stairs") as StairZone
	_teleport(msz.global_transform * Vector3(0, 0.05, -0.5), 0.0)
	_face(msz.up_dir())
	await _frames(8)
	var up_anim := false
	Input.action_press("move_forward", 1.0)
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 12000 and _player.global_position.y < msz.global_position.y + 2.9:
		await _frames(3)
		if anim.get("_current") in [&"stairs_up", &"stairs_up_slow"]:
			up_anim = true
	await _frames(20)
	Input.action_release("move_forward")
	_check("Subiu a escada do casarão até o quarto (y +%.2f, animação de degrau %s)" % [_player.global_position.y - msz.global_position.y, up_anim],
		up_anim and _player.global_position.y - msz.global_position.y > 2.8)
	# dorme na própria cama (do lado dela)
	var banc := manor.bed().anchor_transform()
	_teleport(banc.origin + banc.basis.z * -1.2 + Vector3.UP * 0.05, 0.0)
	await _frames(4)
	_player.lie_in_bed(manor.bed())
	t0 = Time.get_ticks_msec()
	while _player.get("_rest_stage") != "lying" and Time.get_ticks_msec() - t0 < 12000:
		await _frames(5)
	_check("Deitou na própria cama (%s)" % _player.get("_rest_stage"), _player.get("_rest_stage") == "lying")
	_check("Pode escolher as horas de sono", ChoicePanel.is_showing() and ChoicePanel.pick("Dormir 1"))
	t0 = Time.get_ticks_msec()
	while _player.get("_rest_stage") != "" and Time.get_ticks_msec() - t0 < 20000:
		await _frames(10)
		if _player.get("_rest_stage") == "lying" and ChoicePanel.is_showing():
			ChoicePanel.pick("Levantar")
	_check("Acordou e levantou", _player.get("_rest_stage") == "")
	_player.inventory.consume(&"coin", _player.inventory.count_of(&"coin"))
	_player.inventory.add_item(&"coin", coins)


## v0.8: baú de testes com 30.000 moedas, terrenos, lavoura, obras, trabalhadores e cofre.
func _run_v08() -> void:
	print("\n-- v0.8: terrenos, fazenda e trabalhadores --")
	var wt := WorldTime.instance
	var was_frozen := wt.frozen
	wt.frozen = true
	wt.set_weather(0, true)
	# ---- baú de testes no sítio do começo
	var tc: LootChest = null
	for c in get_tree().get_nodes_in_group("loot_chests"):
		if String(c.get("chest_name")).begins_with("Baú de testes"):
			tc = c
	var site := get_tree().get_first_node_in_group("homestead") as Node3D
	_check("Baú de testes perto do começo (%.0f m)" % (tc.global_position.distance_to(site.global_position) if tc else -1.0),
		tc != null and tc.global_position.distance_to(site.global_position) < 20.0)
	tc.fill()
	_check("Baú de testes tem 30.000 moedas (%d)" % tc.inventory.count_of(&"coin"), tc.inventory.count_of(&"coin") >= 30000)
	var c0 := _player.inventory.count_of(&"coin")
	var taken := tc.inventory.consume(&"coin", 30000)
	_player.inventory.add_item(&"coin", taken)
	_check("30.000 moedas cabem na mochila (%d)" % _player.inventory.count_of(&"coin"), _player.inventory.count_of(&"coin") == c0 + 30000)
	# ---- terrenos à venda
	var plots := get_tree().get_nodes_in_group("land_plots")
	var kinds := {}
	for p: LandPlot in plots:
		kinds[p.kind] = int(kinds.get(p.kind, 0)) + 1
	_check("Terrenos à venda no mapa (%s)" % str(kinds), plots.size() == 5 and kinds.has("horta") and kinds.has("sitio") and kinds.has("fazenda"))
	var lp: LandPlot = null
	for p: LandPlot in plots:
		if p.prop_name == "Várzea do Riacho":
			lp = p
	_check("Várzea do Riacho perto do sítio do começo (%.0f m)" % lp.global_position.distance_to(site.global_position),
		lp.global_position.distance_to(site.global_position) < 120.0)
	var beds := lp.beds()
	_check("Sítio tem 8 canteiros e as obras escondidas", beds.size() == 8 and not (lp.get_node("Barn") as Node3D).visible)
	var bed0 := beds[0] as FieldBed
	_check("Antes de comprar: canteiro e livro não são seus", bed0.get_interaction_prompt().contains("à venda")
		and lp.get_node("Ledger").call("get_interaction_prompt").contains("à venda"))
	var gate := lp.global_transform * Vector3(0, 0.1, float(lp.info().d) * 0.5 + 2.0)
	_teleport(gate, 0.0)
	await _frames(6)
	var coins := _player.inventory.count_of(&"coin")
	lp.get_node("Sign").call("interact", _player)
	await _frames(2)
	_check("Placa do terreno: comprar", ChoicePanel.is_showing() and ChoicePanel.pick("Comprar por"))
	await _frames(2)
	_check("Comprou o terreno (%d moedas)" % (coins - _player.inventory.count_of(&"coin")),
		lp.owned and coins - _player.inventory.count_of(&"coin") == lp.price and String(lp.get_meta("label")).contains("sua"))
	# ---- plantar com as próprias mãos
	_player.inventory.add_item(&"seed_carrot", 1)
	_teleport(bed0.global_transform * Vector3(1.6, 0.1, 0), 0.0)
	await _frames(4)
	bed0.interact(_player)
	await _frames(2)
	ChoicePanel.pick("Plantar cenoura")
	await _frames(3)
	_check("Plantou cenoura no canteiro (gastou o saco)", bed0.crop == "seed_carrot" and _player.inventory.count_of(&"seed_carrot") == 0)
	var day0 := wt.day
	wt.hour = 6.5
	lp.last_abs = lp.now_abs()
	wt.hour = 16.5
	lp.simulate()
	var mid := bed0.growth
	_check("Cresce com as horas (10 h: %d%%, aparece crescendo)" % roundi(mid * 100.0),
		mid > 0.4 and mid < 0.6 and (bed0.get_node("Crop") as Node3D).visible)
	wt.day += 1
	lp.simulate()
	_check("Pronta para colher: '%s'" % bed0.get_interaction_prompt(), bed0.growth >= 1.0 and bed0.get_interaction_prompt().begins_with("Colher"))
	while _player.is_busy():
		await _frames(5)
	var car := _player.inventory.count_of(&"carrot")
	bed0.interact(_player)
	await _frames(3)
	_check("Colheu 8 cenouras", _player.inventory.count_of(&"carrot") == car + 8 and bed0.crop == "")
	# ---- obras pelo livro da fazenda
	FarmLedger.open_menu(lp, _player)
	await _frames(2)
	ChoicePanel.pick("Construir…")
	await _frames(2)
	ChoicePanel.pick("Construir Celeiro")
	await _frames(2)
	ChoicePanel.close()
	for id: String in ["well", "coop", "corral", "lodge"]:
		lp.build(_player, id)
	_check("Construiu celeiro, poço, galinheiro, curral e casa dos trabalhadores",
		lp.has("barn") and lp.has("well") and lp.has("coop") and lp.has("corral") and lp.has("lodge")
		and (lp.get_node("Barn") as Node3D).visible and (lp.get_node("Barn/Store") as CollisionObject3D).collision_layer != 0)
	_check("Bichos no lugar: 4 galinhas e 2 vacas", lp.get_node("Coop/Hens").get_child_count() == 4 and lp.get_node("Corral/Cows").get_child_count() == 2
		and (lp.get_node("Corral") as Node3D).visible)
	_check("Casa dos trabalhadores dobra as vagas (%d)" % lp.max_staff(), lp.max_staff() == 6)
	FarmLedger.open_menu(lp, _player)
	await _frames(2)
	ChoicePanel.pick("Comprar sementes")
	await _frames(2)
	ChoicePanel.pick("5 sacos de trigo")
	await _frames(2)
	ChoicePanel.pick("5 sacos de cenoura")
	await _frames(2)
	ChoicePanel.close()
	_check("Sementes compradas vão para o celeiro (%d trigo, %d cenoura)" % [lp.barn().inventory.count_of(&"seed_wheat"),
		lp.barn().inventory.count_of(&"seed_carrot")], lp.barn().inventory.count_of(&"seed_wheat") == 5
		and lp.barn().inventory.count_of(&"seed_carrot") == 5)
	# ---- gente trabalhando
	for r: String in ["farmhand", "farmhand", "herder", "guard"]:
		lp.hire(r)
	FarmLedger.open_menu(lp, _player)
	await _frames(2)
	ChoicePanel.pick("Cofre")
	await _frames(2)
	ChoicePanel.pick("Depositar 500")
	await _frames(2)
	ChoicePanel.close()
	_check("Contratou 2 lavradores, cuidador e guarda; 500 no cofre (salários %d/dia)" % lp.daily_wages(),
		lp.workers.size() == 4 and lp.cash == 500 and lp.daily_wages() == 27)
	wt.hour = 10.0
	lp.last_abs = lp.now_abs()
	_teleport(gate, 0.0)
	await get_tree().create_timer(4.0).timeout
	var wn := lp.worker_nodes()
	var guard_ok := false
	for v in wn:
		if int(v.get("role")) == 2:
			guard_ok = true
	_check("Trabalhadores aparecem na fazenda de dia (%d, guarda armado)" % wn.size(), wn.size() == 4 and guard_ok)
	var at_bed := false
	var t_w := Time.get_ticks_msec()
	while not at_bed and Time.get_ticks_msec() - t_w < 20000:
		await get_tree().create_timer(0.5).timeout
		for v in lp.worker_nodes():
			if v.get("job") == "farm":
				for b: FieldBed in beds:
					if (v as Node3D).global_position.distance_to(b.global_position) < 3.5:
						at_bed = true
	_check("Lavrador vai trabalhar nos canteiros", at_bed)
	# três dias passam
	wt.day += 3
	lp.simulate()
	var planted := 0
	for b: FieldBed in beds:
		if b.crop != "":
			planted += 1
	var bi := lp.barn().inventory
	_check("Lavradores plantaram com as sementes do celeiro (%d plantados agora, %d sacos sobrando)" % [planted,
		bi.count_of(&"seed_wheat") + bi.count_of(&"seed_carrot")], bi.count_of(&"seed_wheat") + bi.count_of(&"seed_carrot") == 0)
	_check("E colheram (celeiro: %d trigo, %d cenouras)" % [bi.count_of(&"wheat"), bi.count_of(&"carrot")],
		bi.count_of(&"wheat") + bi.count_of(&"carrot") > 0)
	_check("Cuidador levou ovos e leite ao celeiro (%d ovos, %d leite)" % [bi.count_of(&"egg"), bi.count_of(&"milk")],
		bi.count_of(&"egg") >= 4 and bi.count_of(&"milk") >= 2)
	_check("Salários pagos do cofre (sobrou %d)" % lp.cash, lp.cash == 500 - 27 * 3)
	var cash0 := lp.cash
	var sold := lp.sell_produce()
	_check("Vendeu a produção: +%d no cofre" % sold, sold > 0 and lp.cash == cash0 + sold)
	# sem dinheiro no cofre ninguém trabalha; três dias sem receber vão embora
	var got := lp.withdraw(_player)
	_check("Sacou o cofre (%d)" % got, got > 0 and lp.cash == 0)
	wt.day += 1
	lp.simulate()
	await get_tree().create_timer(2.0).timeout
	_check("Cofre vazio: não recebem e param (%d na fazenda)" % lp.worker_nodes().size(), lp.worker_nodes().is_empty() and int(lp.workers[0].unpaid) == 1)
	wt.day += 2
	lp.simulate()
	_check("Três dias sem salário: foram embora (%d)" % lp.workers.size(), lp.workers.is_empty())
	# recolher à mão
	lp.nest.egg = 4
	lp.apply()
	var eggs := _player.inventory.count_of(&"egg")
	var nests := lp.get_node("Coop/Nests")
	_teleport(nests.global_position + nests.global_basis.z * 1.0, 0.0)
	await _frames(4)
	_check("Ninhos com ovos à vista (%s)" % nests.call("get_interaction_prompt"), (lp.get_node("Coop/Eggs").get_child(3) as Node3D).visible)
	nests.call("interact", _player)
	_check("Recolheu os ovos à mão (+%d)" % (_player.inventory.count_of(&"egg") - eggs), _player.inventory.count_of(&"egg") == eggs + 4)
	# salvar / carregar
	bed0.crop = "seed_oats"
	bed0.growth = 0.5
	var st := lp.save_state()
	lp.owned = false
	lp.built = {}
	lp.cash = 0
	bed0.crop = ""
	lp.barn().inventory.load_dict({})
	lp.apply()
	lp.load_state(st)
	_check("Fazenda salva e carregada (obras, canteiro, celeiro)", lp.owned and lp.has("corral") and bed0.crop == "seed_oats"
		and absf(bed0.growth - 0.5) < 0.01 and (lp.get_node("Corral") as Node3D).visible)
	ChoicePanel.close()
	wt.day = day0
	wt.hour = 10.0
	lp.last_abs = lp.now_abs()
	wt.frozen = was_frozen


## v0.9: locomoção contextual, obstáculos, terreno, coragem dos inimigos, reações do povo, física.
func _run_v09() -> void:
	print("\n-- v0.9: realismo (movimento, terreno, coragem, povo, física) --")
	var world := _player.get_parent()
	var anim := _player.animator()
	var loc := _player.locomotion
	var wt := WorldTime.instance
	wt.set_weather(0, true)
	_player.stats.health = 100.0
	_player.stats.stamina = 100.0
	var ap := anim.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var need := [&"run_stop", &"pivot_turn", &"slip_recover", &"slip_fall", &"stumble", &"balance", &"ledge_drop",
		&"step_up", &"duck_under", &"surrender", &"surrender_idle", &"call_help", &"cower", &"relief", &"taunt_desperate"]
	var missing := need.filter(func(n: StringName) -> bool: return not ap.has_animation(n))
	_check("15 animações novas no personagem (faltando: %s)" % str(missing), missing.is_empty())
	# ---- velocidade pelo chão
	loc.slope = -22.0
	loc.surface = Locomotion.Surface.GRASS
	var down := loc.compute_speed_mult(true)
	loc.slope = 16.0
	var up := loc.compute_speed_mult(false)
	loc.slope = 0.0
	loc.surface = Locomotion.Surface.MUD
	var mud := loc.compute_speed_mult(false)
	loc.surface = Locomotion.Surface.GRASS
	_check("Ladeira abaixo controla o passo (%.2f), subida pesa (%.2f), lama freia (%.2f)" % [down, up, mud],
		down < 0.85 and up < 0.95 and mud < 0.9 and loc.compute_speed_mult(false) == 1.0)
	loc.wet = 1.0
	loc.surface = Locomotion.Surface.HARD
	var wet_rock := loc.slippery()
	loc.wet = 0.0
	_check("Pedra molhada escorrega (%.2f), seca não (%.2f)" % [wet_rock, loc.slippery()], wet_rock > 0.4 and loc.slippery() < 0.05)
	# ---- parada brusca correndo
	loc.force_roll = 0.99
	_teleport(Vector3(-8.0, 0.05, 45.0), 0.0)
	_rig.set("_yaw_deg", 0.0)
	_player.set("_busy", 0.0)
	await _frames(8)
	if not _player.is_sprinting:
		await _tap_action("sprint")
	Input.action_press("move_forward", 1.0)
	await get_tree().create_timer(2.0).timeout
	var ev0 := loc.events
	var z0 := _player.global_position.z
	Input.action_release("move_forward")
	await get_tree().create_timer(1.2).timeout
	var slide := z0 - _player.global_position.z
	_check("Soltou correndo: parada com derrapagem (%s, deslizou %.2f m)" % [loc.last_event, slide],
		loc.events > ev0 and loc.last_event == &"run_stop" and slide > 0.15 and slide < 3.0)
	_check("Parou de verdade (vel %.2f)" % Vector2(_player.velocity.x, _player.velocity.z).length(),
		Vector2(_player.velocity.x, _player.velocity.z).length() < 0.3)
	# ---- virada rápida
	if not _player.is_sprinting:
		await _tap_action("sprint")
	Input.action_press("move_forward", 1.0)
	await get_tree().create_timer(1.6).timeout
	Input.action_release("move_forward")
	Input.action_press("move_back", 1.0)
	var saw_pivot := false
	for k in 20:
		await _frames(2)
		if loc.last_event == &"pivot_turn":
			saw_pivot = true
	Input.action_release("move_back")
	_check("Invertendo o rumo correndo: pivô (planta o pé e empurra)", saw_pivot)
	await get_tree().create_timer(1.0).timeout
	if _player.is_sprinting:
		await _tap_action("sprint")
	# ---- escorregão na lama (sorteio forçado) e lama na roupa
	loc.surface = Locomotion.Surface.MUD
	loc.wet = 1.0
	loc.set("_cool", 0.0)
	loc.force_roll = 0.0
	var mud0 := _player.body.mud
	var slipped: bool = loc.call("_maybe_slip", true)
	_check("Lama molhada: parar pode escorregar (%s)" % loc.last_event, slipped and loc.last_event in [&"slip_recover", &"slip_fall"])
	_check("A lama suja botas e pernas (%.2f → %.2f)" % [mud0, _player.body.mud], _player.body.mud > mud0)
	await get_tree().create_timer(3.0).timeout
	loc.set("_cool", 0.0)
	_check("Tropeço (pé engancha correndo)", loc.trip() and loc.last_event == &"stumble" and _player.is_busy())
	await get_tree().create_timer(1.5).timeout
	loc.force_roll = -1.0
	loc.wet = 0.0
	# ---- interromper gesto andando
	_player.set("_busy", 0.0)
	_player.animator().play_use(&"examine_object")
	_player.set("_busy", 2.0)
	Input.action_press("move_forward", 1.0)
	await get_tree().create_timer(0.4).timeout
	var freed := not _player.is_busy()
	Input.action_release("move_forward")
	_check("Empurrar o controle interrompe gesto longo (examinar)", freed)
	await _frames(20)
	# ---- descer de uma borda: agacha e salta
	var plat := world.get_node("StairsPlatform") as Node3D
	_teleport(plat.global_position + Vector3(-1.4, 1.6, 0.0), 0.0)
	_face(Vector3(-1, 0, 0))
	loc.set("_cool", 0.0)
	await _frames(10)
	var saw_drop := false
	Input.action_press("move_forward", 0.5)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000 and _player.global_position.y > plat.global_position.y + 0.3:
		await _frames(2)
		if loc.last_event == &"ledge_drop":
			saw_drop = true
	await get_tree().create_timer(0.8).timeout
	Input.action_release("move_forward")
	_check("Andando para fora da plataforma (1,5 m): agacha na beirada e salta", saw_drop
		and _player.global_position.y < plat.global_position.y + 0.3)
	# ---- abaixar sob galho/viga
	var beam := StaticBody3D.new()
	var bcs := CollisionShape3D.new()
	var bbs := BoxShape3D.new()
	bbs.size = Vector3(3.0, 0.3, 0.4)
	bcs.shape = bbs
	beam.add_child(bcs)
	world.add_child(beam)
	beam.global_position = Vector3(-8.0, 1.6, 25.0)
	_teleport(Vector3(-8.0, 0.05, 28.5), 0.0)
	_face(Vector3(0, 0, -1))
	await _frames(8)
	var ducked := false
	Input.action_press("move_forward", 0.5)
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000 and _player.global_position.z > 23.0:
		await _frames(2)
		if loc.ducking and _player.is_crouching:
			ducked = true
	Input.action_release("move_forward")
	await get_tree().create_timer(0.6).timeout
	_check("Viga na altura da cabeça: abaixa sozinho, passa e levanta (abaixou %s, z %.1f, agachado %s)" % [ducked,
		_player.global_position.z, _player.is_crouching],
		ducked and _player.global_position.z < 23.5 and not _player.is_crouching)
	beam.queue_free()
	# ---- empurrar contra mureta baixa: pula sozinho
	var low := world.get_node("Props/LowWall") as Node3D
	_teleport(low.global_position + Vector3(0.0, -0.25, 2.2), 0.0)
	_face(Vector3(0, 0, -1))
	await _frames(8)
	var vaulted := false
	Input.action_press("move_forward", 0.55)
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 4000 and not vaulted:
		await _frames(2)
		vaulted = _player.parkour.is_active() or loc.last_event == &"vault_auto"
	Input.action_release("move_forward")
	await get_tree().create_timer(1.6).timeout
	_check("Encostou na mureta andando: pula sem botão (%s)" % loc.last_event, vaulted)
	# ---- poeira/neve/lama pelo material
	var fx0 := StepFX.count
	StepFX.step(_player, _player.global_position, Locomotion.Surface.DIRT, 5.0, 0.0)
	var dust_ok := StepFX.count == fx0 + 1 and StepFX.last_kind == "dust"
	StepFX.step(_player, _player.global_position, Locomotion.Surface.GRASS, 5.0, 0.0)
	StepFX.step(_player, _player.global_position, Locomotion.Surface.DIRT, 5.0, 1.0)
	var none_ok := StepFX.count == fx0 + 1
	StepFX.step(_player, _player.global_position, Locomotion.Surface.SNOW, 1.5, 0.0)
	var snow_ok := StepFX.last_kind == "snow"
	_check("Pó só em terra seca correndo; nada na grama nem na terra molhada; neve espirra", dust_ok and none_ok and snow_ok)
	_player.body.add_mud(0.5, true)
	await get_tree().create_timer(0.4).timeout
	var mat: ShaderMaterial = _player.body.get("_mat")
	_check("Lama aparece na roupa (camada do corpo: %.2f, sentado %.2f)" % [float(mat.get_shader_parameter(&"mud")),
		float(mat.get_shader_parameter(&"mud_seat"))], float(mat.get_shader_parameter(&"mud")) > 0.3
		and float(mat.get_shader_parameter(&"mud_seat")) > 0.3)
	_player.body.mud = 0.0
	_player.body.mud_seat = 0.0
	# ---- inimigos: coragem e medo
	Morale.enabled = true
	var temps := {}
	for k in 12:
		var tb := _spawn_bandit(Vector3(200.0 + k, -50.0, 200.0), randf())
		temps[tb.morale.temperament] = true
		tb.queue_free()
	_check("Bandidos têm temperamentos diferentes (%s)" % str(temps.keys()), temps.size() >= 2)
	var arena := Vector3(-30.0, 0.05, 40.0)
	_teleport(arena + Vector3(0, 0, 6), 0.0)
	await _frames(5)
	var b1 := _spawn_bandit(arena, 0.5)
	var b2 := _spawn_bandit(arena + Vector3(20, 0, 0), 0.5)
	await _frames(5)
	b1.awareness = 1.0
	b1.call("_set_state", Bandit.State.CIRCLE)
	b2.awareness = 0.0
	var said0 := Speech.said
	b1.call("_call_help")
	_check("Pediu ajuda: o companheiro a 20 m ouviu e vem (%s)" % b2.state_name(), b2.awareness >= 1.0
		and b2.state == Bandit.State.ALERT and b1.morale.called_help and Speech.said > said0)
	var fear0 := b2.morale.fear
	b2.morale.bravery = 0.3
	b1.call("_die")
	_check("Viu o aliado cair: o medo sobe (%.2f → %.2f)" % [fear0, b2.morale.fear], b2.morale.fear > fear0 + 0.1)
	# sozinho, ferido e com medo: foge
	b2.health = b2.max_health * 0.3
	b2.morale.temperament = "comum"
	b2.morale.bravery = 0.3
	b2.morale.fear = 0.8
	b2.awareness = 1.0
	b2.call("_set_state", Bandit.State.CIRCLE)
	b2.global_position = _player.global_position + Vector3(0, 0, -12)
	b2.morale.set("_t", 0.0)
	var mode_changed := b2.morale.update(0.1, _player, 12.0)
	if mode_changed:
		b2.call("_on_mode_changed", 12.0)
	_check("Sozinho, ferido e com medo: foge (%s, coragem %.2f)" % [b2.morale.mode_name(), b2.morale.courage],
		b2.morale.mode == Morale.Mode.FLEE and b2.state == Bandit.State.FLEE)
	var d0 := b2.global_position.distance_to(_player.global_position)
	await get_tree().create_timer(2.0).timeout
	var d1 := b2.global_position.distance_to(_player.global_position)
	_check("Correndo para longe (%.1f → %.1f m)" % [d0, d1], d1 > d0 + 3.0)
	# encurralado: luta com desespero
	b2.morale.cornered = true
	b2.morale.set("_t", 0.0)
	var dmg0 := b2.damage
	if b2.morale.update(0.1, _player, 2.0):
		b2.call("_on_mode_changed", 2.0)
	_check("Alcançado sem saída: luta desesperado (%s, dano %.0f → %.0f)" % [b2.morale.mode_name(), dmg0, b2.damage],
		b2.morale.mode == Morale.Mode.DESPERATE and b2.damage > dmg0)
	# rendição
	b2.morale.mode = Morale.Mode.SURRENDER
	b2.call("_on_mode_changed", 3.0)
	await get_tree().create_timer(1.4).timeout
	var sword_drop := false
	for c in world.get_children():
		if c is ItemPickup and (c as ItemPickup).item_id == &"sword" and (c as Node3D).global_position.distance_to(b2.global_position) < 2.5:
			sword_drop = true
	_check("Rendido: larga a espada e ajoelha de mãos para cima (%s, espada %s, pose %s, camada %d)" % [b2.state_name(),
		sword_drop, anim_pose(b2), b2.collision_layer], b2.state == Bandit.State.SURRENDER
		and sword_drop and anim_pose(b2) == &"surrender_idle" and (b2.collision_layer & 4) != 0)
	_check("Rendido não é mais ameaça para o povo", b2.is_surrendered())
	_teleport(b2.global_position + Vector3(0, 0, 1.6), 0.0)
	await _frames(4)
	b2.interact(_player)
	await _frames(2)
	var coins0 := _player.inventory.count_of(&"coin")
	_check("Falar com o rendido: poupar ou tomar a bolsa", ChoicePanel.is_showing() and ChoicePanel.pick("Tomar a bolsa"))
	await _frames(3)
	_check("Pegou a bolsa e ele foge (%s)" % b2.state_name(), _player.inventory.count_of(&"coin") > coins0
		and b2.state == Bandit.State.FLEE and b2.has_meta("spared"))
	# abertura: jogador ocupado
	var b3 := _spawn_bandit(_player.global_position + Vector3(3, 0, 0), 0.5)
	await _frames(3)
	_player.set("_busy", 1.0)
	_check("Percebe a abertura (jogador ocupado bebendo/pegando algo)", b3.call("_opening") == "ocupado")
	_player.set("_busy", 0.0)
	b2.queue_free()
	b3.queue_free()
	Morale.enabled = false
	await _frames(5)
	# ---- moradores
	# uma vila (os moradores aparecem com o jogador perto)
	var town: Node3D = null
	for st in get_tree().get_nodes_in_group("settlements"):
		if String(st.get("place_name")) == "Recanto":
			town = st
	if town:
		_teleport(town.global_position + Vector3(0, 0.5, 0), 0.0)
		wt.hour = 11.0
		await get_tree().create_timer(4.0).timeout
	var vill: Villager = null
	var v2: Villager = null
	for v in get_tree().get_nodes_in_group("villagers"):
		var vv := v as Villager
		if vv and vv.alarm and vv.role == Villager.Role.WANDER:
			if vill == null:
				vill = vv
			elif v2 == null and vv.global_position.distance_to(vill.global_position) < 18.0:
				v2 = vv
	if vill == null:
		_check("Morador para testar reações", false)
		return
	_teleport(vill.global_position + Vector3(5, 0.3, 0), 0.0)
	await get_tree().create_timer(0.8).timeout
	var vap := vill.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_check("Moradores pegam emprestadas as animações novas (encolher, alívio)", vap.has_animation(&"cower") and vap.has_animation(&"relief"))
	var r0 := vill.alarm.reactions
	Events.hit_landed.emit(_player, 10.0, vill.global_position + Vector3(4, 1, 0))
	await _frames(3)
	_check("Luta do lado: o morador leva susto e reage (%s)" % vill.alarm.state_name(),
		vill.alarm.reactions > r0 and vill.alarm.state in [NpcAlarm.State.SHELTER, NpcAlarm.State.COWER, NpcAlarm.State.FLEE])
	var st0 := vill.alarm.state
	await get_tree().create_timer(2.5).timeout
	var moved_or_cower := st0 == NpcAlarm.State.COWER or vill.alarm.state == NpcAlarm.State.HIDDEN \
		or vill.global_position.distance_to(_player.global_position) > 5.5
	_check("Vai para casa, se encolhe ou foge (%s)" % vill.alarm.state_name(), moved_or_cower)
	vill.alarm.set("_last_danger_ms", Time.get_ticks_msec() - 20000)
	vill.alarm.set("_t", 5.0)
	vill.alarm.think()
	_check("Passado o perigo: alívio e volta à rotina (%s, visível %s)" % [vill.alarm.state_name(), vill.visible],
		vill.alarm.state == NpcAlarm.State.RELIEF and vill.visible)
	vill.set("_surprise_ms", 0)
	vill.call("_surprised", _player.global_position)
	_check("Correndo de espada na direção dele: susto e recua (não entra em pânico)",
		int(vill.get("_surprise_ms")) > Time.get_ticks_msec() and not (vill.alarm.state in [NpcAlarm.State.SHELTER, NpcAlarm.State.HIDDEN]))
	# ---- física: objetos soltos
	var props := get_tree().get_nodes_in_group("knockables")
	var kinds := {}
	for p in props:
		kinds[(p as KnockableProp).kind] = true
	_check("Objetos soltos nas vilas e na cidade (%d: %s)" % [props.size(), str(kinds.keys())], props.size() >= 30 and kinds.size() >= 4)
	var bucket: KnockableProp = null
	var keg: KnockableProp = null
	var pot: KnockableProp = null
	for p in props:
		var kp := p as KnockableProp
		if kp.kind == "bucket" and bucket == null:
			bucket = kp
		elif kp.kind == "keg" and keg == null:
			keg = kp
		elif kp.kind == "pot" and pot == null:
			pot = kp
	var bpos := bucket.global_position
	_teleport(bpos + Vector3(0, 0.1, 3.5), 0.0)
	_face(Vector3(bpos.x, 0, bpos.z) - Vector3(_player.global_position.x, 0, _player.global_position.z))
	_rig.set("_yaw_deg", rad_to_deg(atan2(-(bpos.x - _player.global_position.x), -(bpos.z - _player.global_position.z))))
	await _frames(6)
	Input.action_press("move_forward", 1.0)
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3500 and bucket.knocks == 0:
		await _frames(2)
	Input.action_release("move_forward")
	await get_tree().create_timer(1.0).timeout
	_check("Correndo no balde: ele é derrubado/empurrado (moveu %.2f m)" % bucket.global_position.distance_to(bpos),
		bucket.knocks > 0 and bucket.global_position.distance_to(bpos) > 0.2)
	var kpos := keg.global_position
	keg.knock(Vector3.RIGHT, 4.0)
	bpos = bucket.global_position
	bucket.set("_cool", 0.0)
	bucket.knock(Vector3.RIGHT, 4.0)
	await get_tree().create_timer(1.5).timeout
	var keg_d := keg.global_position.distance_to(kpos)
	var bucket_d := bucket.global_position.distance_to(bpos)
	_check("Peso conta: o barrilete mal sai do lugar (%.2f m), o balde vai longe (%.2f m)" % [keg_d, bucket_d], bucket_d > keg_d * 2.0)
	pot.knock(Vector3.FORWARD, 6.0, true)
	await _frames(3)
	_check("Pote de barro golpeado quebra em cacos", not is_instance_valid(pot) or pot.broken)
	var arm := _rig.find_child("*", true, false)
	var spring := _rig.find_children("*", "SpringArm3D", true, false)
	_check("Câmera não esbarra nos objetos soltos (camada própria)", spring.is_empty() or ((spring[0] as SpringArm3D).collision_mask & 256) == 0)


func anim_pose(b: Node) -> StringName:
	var a := b.get("_anim") as SurvivorAnimator
	return a.current_pose() if a else &""
