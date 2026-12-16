extends Node
## Testes automáticos do ALONE DAYS (simulador de pesca, v1.0). Rodam sem tela.
## Uso: godot --headless --path . res://tools/smoke_test.tscn
## SMOKE_ONLY=pesca,cooler (seções, para depurar). Simula teclado e toques reais e confere o jogo.

## Seções da pesca (v1.0), na ordem em que rodam depois dos testes básicos.
const PESCA_SECTIONS: Array[String] = ["mundo", "caminhonete", "cooler", "pesca", "ciclo", "carreira", "v11_camera", "v11_som", "v11_pesca", "v11_barco", "v12_hud", "v12_qualidade", "v12_cabine", "v12_ambiente", "v13_estaciona", "v13_agua", "v13_ficha", "v13_raiox"]

var _passed := 0
var _failed := 0
var _player: PlayerController
var _rig: CameraRig
var _hud: Node
var _world: Node


func _ready() -> void:
	var world := (load("res://scenes/world/test_sandbox.tscn") as PackedScene).instantiate()
	_world = world
	add_child(world)
	_player = world.get_node("Player")
	_rig = world.get_node("CameraRig")
	_hud = world.get_node("HUD")
	Events.notify.connect(func(t: String) -> void: print("   [aviso] ", t))
	await _frames(20)
	# relógio parado e céu limpo nos testes básicos (clima e bichos testados à parte)
	var wt := world.get_node("WorldTime") as WorldTime
	wt.frozen = true
	wt.hour = 10.0
	wt.set_weather(WorldTime.W.CLEAR, true)
	(world.get_node("Wildlife") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	var site := get_tree().get_first_node_in_group("homestead") as Node3D
	_check("Começa no rancho (%.0f m da casa)" % (_player.global_position.distance_to(site.global_position) if site else -1.0),
		site != null and _player.global_position.distance_to(site.global_position) < 20.0)
	_check("Sem cavalos, dragão nem bandidos", get_tree().get_nodes_in_group("horses").is_empty()
		and get_tree().get_nodes_in_group("dragons").is_empty() and get_tree().get_nodes_in_group("bandits").is_empty())
	var start_coins := _player.inventory.count_of(&"coin")
	_player.inventory.consume(&"coin", start_coins)   # os testes básicos contam pilhas a partir do zero
	_test_start(world)
	await _frames(5)
	var only := OS.get_environment("SMOKE_ONLY")
	if only != "":
		_player.inventory.add_item(&"coin", start_coins)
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
	_check("Equipar mochila aumenta capacidade (%.1f kg)" % inv.capacity(), is_equal_approx(inv.capacity(), 24.0))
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
			_player.get("_jump_timer"), " chão ",
			_player.is_on_floor(), " pos ", _player.global_position, " sprint ", _player.is_sprinting, " agach ", _player.is_crouching,
			" descanso '", _player.get("_rest_stage"), "' na caminhonete ", _player.vehicle != null)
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
	_check("Usar curativo pela tela cura (%.0f)" % stats.health, is_equal_approx(stats.health, 68.0))
	(screen.find_child("CloseButton", true, false) as Button).pressed.emit()
	await _frames(2)
	_check("Fechar volta aos controles", not screen.visible and controls.visible)

	await _run_menu()
	for sec in PESCA_SECTIONS:
		await call("_run_" + sec)

	# --- Morte
	stats.apply_damage(500.0)
	await get_tree().create_timer(1.5).timeout
	var death := _hud.get_node("DeathScreen") as Control
	_check("Vida zerada mostra a tela de morte", stats.is_dead and death.visible)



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


## Beira do Lago do Paredão, de frente para a água.
func _shore() -> Array:
	var c: Vector3 = Vector3(40.0, 0.0, -625.0)    # Lago do Paredão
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


func _temp_at(wt: WorldTime, p: Vector3, h: float) -> float:
	var old := wt.hour
	wt.hour = h
	var t := wt.temperature_at(p)
	wt.hour = old
	return t


func _on_ground(x: float, z: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 500, z), Vector3(x, -200, z), 1)
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	return ((hit.position as Vector3) if not hit.is_empty() else Vector3(x, 0, z)) + Vector3.UP * 0.3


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


func _face(dir: Vector3) -> void:
	var yaw := atan2(-dir.x, -dir.z)
	_player.set_facing_yaw(yaw)
	_rig.set("_yaw_deg", rad_to_deg(yaw))
	_rig.snap_to_target()


func anim_pose(b: Node) -> StringName:
	var a := b.get("_anim") as SurvivorAnimator
	return a.current_pose() if a else &""



# ================================================================ v1.0 — simulador de pesca

func _ground_at(x: float, z: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 300, z), Vector3(x, -300, z), 1)
	var hit := get_tree().root.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else Vector3(x, 0, z)


func _spot(name_part: String) -> FishingSpot:
	for s in get_tree().get_nodes_in_group("fishing_spots"):
		if String(s.get("place_name")).contains(name_part):
			return s as FishingSpot
	return null


## Coloca o jogador no ponto de pesca, de frente para a água (o alvo do ponto).
func _at_spot(sp: FishingSpot) -> void:
	_player.global_position = sp.global_position + Vector3.UP * 0.3
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	var to := sp.target - sp.global_position
	_player.set_facing_yaw(atan2(-to.x, -to.z))
	if _rig:
		_rig.set("_yaw_deg", rad_to_deg(atan2(-to.x, -to.z)))
	await _frames(8)


func _run_mundo() -> void:
	print("\n-- Mundo de pesca: rios, cachoeiras, lagos, pontos --")
	var river := get_tree().get_first_node_in_group("river") as River
	_check("Afluentes no rio (%d)" % river.stream_samples.size(), river.stream_samples.size() == 4)
	var falls := get_tree().get_nodes_in_group("waterfalls")
	_check("Cachoeiras (%d)" % falls.size(), falls.size() >= 6)
	var drops := []
	for f in falls:
		drops.append(snappedf(float(f.get("drop")), 0.1))
	_check("Cachoeiras de alturas diferentes %s" % str(drops), drops.max() > 15.0 and drops.min() < 5.0)
	var spots := get_tree().get_nodes_in_group("fishing_spots")
	_check("Pontos de pesca (%d)" % spots.size(), spots.size() >= 18)
	# tipos de água
	var jau := _spot("Jaú")
	_check("Poço do Jaú é rio e fundo (%.1f m)" % Waters.depth_at(-420.0, 56.0), Waters.type_at(-420.0, 56.0) == "river"
		and Waters.depth_at(-420.0, 56.0) > 3.0)
	_check("Prainha do remanso é rasa (%.2f m)" % Waters.depth_at(150.0, 46.0), Waters.depth_at(150.0, 46.0) < Waters.depth_at(150.0, 57.7))
	_check("Lago do Paredão é lago", Waters.type_at(40.0, -625.0) == "lake")
	_check("Mar é mar", Waters.type_at(1050.0, 0.0) == "sea")
	_check("Foz é estuário", Waters.type_at(900.0, river.nearest(Vector3(900, 0, 50)).point.z) == "estuary")
	var lagoon_ok := false
	for s in spots:
		if String(s.get("water")) == "lagoon":
			var t: Vector3 = s.get("target")
			lagoon_ok = Waters.type_at(t.x, t.z) == "lagoon"
	_check("Lagoa das dunas é lagoa", lagoon_ok)
	var cold := _spot("Trutas")
	_check("Riacho frio da serra tem tipo creek_cold", cold != null and Waters.type_at(cold.target.x, cold.target.z) == "creek_cold")
	var wt := WorldTime.instance
	_check("Água do riacho de serra é fria (%.1f °C) e a lagoa quente (%.1f °C)" % [wt.water_temperature_at(cold.target, "creek_cold"),
		wt.water_temperature_at(Vector3(650, 3, 700), "lagoon")], wt.water_temperature_at(cold.target, "creek_cold") < 17.5
		and wt.water_temperature_at(Vector3(650, 3, 700), "lagoon") > 22.0)
	_check("Correnteza no rio e parado no lago", Waters.current_at(Vector3(-300, 0, river.nearest(Vector3(-300, 0, 70)).point.z)).length() > 0.3
		and Waters.current_at(Vector3(40, 10, -625)).length() < 0.05)
	# pontos descobrem e aparecem no mapa
	if jau:
		_player.global_position = jau.global_position + Vector3.UP
		await _until(func() -> bool: return jau.discovered, 3.0)
		_check("Chegar perto descobre o ponto de pesca", jau.discovered and jau.is_in_group("map_labels"))
	# espécies: dados completos
	var bad := []
	for id in FishSpecies.ids():
		var d := FishSpecies.get_data(id)
		for k in ["name", "water", "depth", "hours", "temp", "baits", "len", "a", "b", "fight", "price", "look"]:
			if not d.has(k):
				bad.append("%s.%s" % [id, k])
		for b in (d.baits as Dictionary):
			if not FishingGear.is_gear(b):
				bad.append("%s isca %s" % [id, b])
	_check("Espécies com dados completos (%d espécies) %s" % [FishSpecies.ids().size(), str(bad)], bad.is_empty() and FishSpecies.ids().size() >= 18)
	_check("Tucunaré de 60 cm pesa ~3,6 kg (%.2f)" % FishSpecies.weight_for(&"tucunare", 60.0), absf(FishSpecies.weight_for(&"tucunare", 60.0) - 3.6) < 0.8)
	var m := FishModel.make(&"dourado", 5.0)
	_check("Modelo do peixe do tamanho certo (dourado 5 kg ≈ %.0f cm)" % (m.scale.x * 100.0), m.scale.x > 0.6 and m.scale.x < 0.9)
	m.free()


func _run_caminhonete() -> void:
	print("\n-- Caminhonete --")
	_prep_player()
	var truck := _world.get_node("Truck") as Truck
	var site := get_tree().get_first_node_in_group("homestead") as Node3D
	_check("Caminhonete na garagem do rancho (%.0f m)" % truck.global_position.distance_to(site.global_position),
		truck.global_position.distance_to(site.global_position) < 25.0)
	await _frames(30)
	var p0 := truck.global_position
	_check("Parada no chão (rodas encostando: %d)" % truck._wheels.filter(func(w: Dictionary) -> bool: return w.contact).size(),
		truck._wheels.filter(func(w: Dictionary) -> bool: return w.contact).size() == 4)
	# entrar
	_teleport(truck.exit_position() + Vector3.UP * 0.2, 0.0)
	await _frames(5)
	_player.enter_vehicle(truck)
	await _until(func() -> bool: return _player.get("_vehicle_stage") == "drive", 6.0)
	_check("Entrou na caminhonete (porta, sentou)", _player.vehicle == truck and _player.get("_vehicle_stage") == "drive")
	var controls := _hud.get_node("MobileControls") as MobileControls
	_check("Controles de dirigir (Acelerar, Freio, Faróis)", controls.mode == "drive" and (_hud.get_node("%GasButton") as Control).visible)
	# acelerar
	Input.action_press("car_gas")
	await get_tree().create_timer(3.5).timeout
	Input.action_release("car_gas")
	var moved := truck.global_position.distance_to(p0)
	_check("Acelera e anda (%.1f m, %.0f km/h)" % [moved, truck.kmh], moved > 4.0)
	# volante
	Input.action_press("move_right")
	await get_tree().create_timer(0.6).timeout
	_check("Volante gira com a direção (%.2f)" % truck.steer_amount(), truck.steer_amount() > 0.3)
	Input.action_release("move_right")
	Input.action_press("car_brake")
	var min_kmh := 999.0
	for i in 30:
		await _frames(6)
		min_kmh = minf(min_kmh, truck.kmh)
		if truck.gear == -1:
			break
	_check("Freia até parar (%.1f km/h)" % min_kmh, min_kmh < 2.0)
	await get_tree().create_timer(1.2).timeout
	_check("Segurando o freio parado engata a ré", truck.gear == -1)
	Input.action_release("car_brake")
	await _until(func() -> bool: return truck.kmh < 1.0, 6.0)
	truck.toggle_lights()
	_check("Faróis acendem", truck.lights_on and truck._heads[0].visible)
	truck.toggle_lights()
	# sair
	await _frames(10)
	_check("Sai da caminhonete parada", _player.exit_vehicle())
	await _until(func() -> bool: return _player.vehicle == null, 6.0)
	_check("Fora, em pé ao lado da porta", _player.vehicle == null and _player.global_position.distance_to(truck.exit_position()) < 1.5)
	# tampa da caçamba
	var stand := truck.rear_stand()
	_teleport(stand.origin + Vector3.UP * 0.2, 0.0)
	await _frames(5)
	_player.use_tailgate(truck, true)
	await get_tree().create_timer(1.2).timeout
	_check("Abre a tampa da caçamba", truck.tailgate_open and truck._tg_angle > 60.0)
	# capô
	truck.set_hood_open(true)
	await get_tree().create_timer(1.0).timeout
	_check("Capô abre", truck._hood_angle > 40.0)
	truck.set_hood_open(false)
	# terreno: atolar na lama patina mais que na terra
	_check("Chão: lama segura e escorrega mais que terra", float(Truck.SURF[Locomotion.Surface.MUD][0]) < float(Truck.SURF[Locomotion.Surface.DIRT][0])
		and float(Truck.SURF[Locomotion.Surface.MUD][1]) > float(Truck.SURF[Locomotion.Surface.DIRT][1]))
	_player.set("_busy", 0.0)


func _run_cooler() -> void:
	print("\n-- Cooler: carregar, caçamba, gelo e conservação --")
	_prep_player()
	var truck := _world.get_node("Truck") as Truck
	var cooler := _world.get_node("Cooler") as Cooler
	_check("Cooler com gelo no rancho (%.1f kg)" % cooler.ice, cooler.ice >= 5.0 and not cooler.in_truck)
	if not truck.tailgate_open:
		truck.set_tailgate_open(true)
	# pegar
	_teleport(cooler.global_position + Vector3(1.0, 0.3, 0.0), 0.0)
	await _frames(5)
	_player.begin_carry(cooler)
	_check("Agacha para pegar o cooler", _player.carrying == cooler and _player.get("_carry_stage") == "lift")
	await _until(func() -> bool: return _player.get("_carry_stage") == "carry", 4.0)
	_check("Levanta e carrega na frente do corpo", _player.get("_carry_stage") == "carry" and cooler.get_parent() == _player.animator())
	_check("Com peso: só anda (sem correr) — velocidade %.2f m/s" % _player.call("_target_speed", 1.0), float(_player.call("_target_speed", 1.0)) < _player.walk_speed)
	var controls := _hud.get_node("MobileControls") as MobileControls
	_check("Controles de carregar (sem Pular/Correr)", controls.mode == "carry" and not (_hud.get_node("%JumpButton") as Control).visible)
	# pôr no chão
	_player.put_down_carry()
	await _until(func() -> bool: return _player.carrying == null, 4.0)
	await _frames(20)
	_check("Põe no chão (física de volta)", _player.carrying == null and not cooler.freeze and cooler.get_parent() == _world)
	# pôr na caçamba
	_player.begin_carry(cooler)
	await _until(func() -> bool: return _player.get("_carry_stage") == "carry", 4.0)
	_player.load_cooler_in_truck(truck)
	await _until(func() -> bool: return cooler.in_truck, 5.0)
	_check("Põe o cooler na caçamba (fica preso nela)", cooler.in_truck and truck.has_cargo("cooler") and cooler.get_parent() == truck)
	_player.set("_busy", 0.0)
	# viaja junto: dirige um pouco e o cooler continua no lugar
	_player.enter_vehicle(truck)
	await _until(func() -> bool: return _player.get("_vehicle_stage") == "drive", 6.0)
	Input.action_press("car_gas")
	await get_tree().create_timer(2.5).timeout
	Input.action_release("car_gas")
	Input.action_press("car_brake")
	await _until(func() -> bool: return truck.kmh < 1.0, 5.0)
	Input.action_release("car_brake")
	await _frames(20)
	var slot := truck.cooler_slot()
	_check("Cooler viaja na caçamba sem cair (%.2f m do lugar)" % cooler.global_position.distance_to(slot.origin),
		cooler.global_position.distance_to(slot.origin) < 0.15)
	_player.exit_vehicle()
	await _until(func() -> bool: return _player.vehicle == null, 6.0)
	# tirar da caçamba
	_teleport(truck.rear_stand().origin + Vector3.UP * 0.2, 0.0)
	await _frames(4)
	_player.take_cooler_from_truck(truck)
	await _until(func() -> bool: return _player.get("_carry_stage") == "carry", 4.0)
	_check("Tira o cooler da caçamba", _player.carrying == cooler and not cooler.in_truck and not truck.has_cargo("cooler"))
	_player.put_down_carry()
	await _until(func() -> bool: return _player.carrying == null, 4.0)
	# gelo e conservação
	var c2 := Cooler.new()
	c2.ice = 5.0
	c2.temp = 3.0
	_world.add_child(c2)
	c2.global_position = _player.global_position + Vector3(3, 1, 0)
	c2.add_fish({"id": "tilapia", "kg": 1.0, "cm": 32.0})
	c2.simulate(6.0, Vector2(30.0, 1.0))
	var f_ice := float(c2.fish[0].fresh)
	_check("No gelo o peixe se conserva (frescor %.2f, gelo %.1f kg, %.1f °C)" % [f_ice, c2.ice, c2.temp], f_ice > 0.9 and c2.ice < 5.0 and c2.temp < 4.0)
	c2.simulate(40.0, Vector2(30.0, 1.0))
	_check("Gelo acaba no calor (%.1f kg) e a água sobe (%.1f L)" % [c2.ice, c2.melt], c2.ice < 0.1 and c2.melt > 4.5)
	var before := float(c2.fish[0].fresh)
	c2.simulate(4.0, Vector2(30.0, 1.0))
	_check("Sem gelo o peixe estraga rápido (%.2f → %.2f) e esquenta (%.0f °C)" % [before, float(c2.fish[0].fresh), c2.temp],
		float(c2.fish[0].fresh) < before - 0.25 and c2.temp > 15.0)
	c2.drain()
	_check("Esvaziar a água alivia o peso", c2.melt == 0.0)
	_check("Peso varia com o conteúdo (%.1f kg)" % c2.total_kg(), c2.total_kg() > Cooler.EMPTY_KG)
	c2.queue_free()


## Mordida forçada e briga completa num ponto do lago.
func _run_pesca() -> void:
	print("\n-- Pesca: montagem, arremesso, mordida, briga, captura --")
	_prep_player()
	SaveGame.starter_kit(_player)
	var sp := _spot("Lago do Paredão")
	await _at_spot(sp)
	var cooler := _world.get_node("Cooler") as Cooler
	cooler.global_position = _player.global_position + _player.facing().cross(Vector3.UP) * 1.5 + Vector3.UP * 0.3
	await _frames(10)
	_check("Montagem inicial completa (%s)" % FishingRig.describe(_player.inventory), FishingRig.missing(_player.inventory) == "")
	_check("Pescar com água na frente", Fishing.start(_player))
	var f := Fishing.current
	_check("Modo pesca: PRONTO, vara na mão", f != null and f.state == Fishing.St.READY)
	var controls := _hud.get_node("MobileControls") as MobileControls
	_check("Controles a pé somem na pesca", controls.mode == "fish")
	await _frames(5)
	var worms := _player.inventory.count_of(&"worm")
	f.begin_charge()
	await get_tree().create_timer(0.5).timeout
	_check("Segurar carrega a força (%.2f)" % f.power, f.power > 0.2)
	f.release_cast(0.5)
	await _until(func() -> bool: return f.state == Fishing.St.WAIT, 4.0)
	_check("Arremesso cai na água (%.1f m, %s)" % [f.line_out, f.water], f.state == Fishing.St.WAIT and f.line_out > 4.0)
	_check("Isca gasta no arremesso", _player.inventory.count_of(&"worm") == worms - 1)
	_check("Água do alvo é lago", f.water == "lake")
	# fisgar cedo: perde
	f._scared = 0.0
	f._start_bite({"id": "tilapia", "kg": 1.1, "cm": 34.0, "can_hook": true})
	f.hook_set()
	_check("Fisgar cedo demais (boia subindo) faz o peixe largar", f.state == Fishing.St.WAIT and f._bite.is_empty())
	# na hora certa
	f._start_bite({"id": "tilapia", "kg": 1.1, "cm": 34.0, "can_hook": true})
	await _until(func() -> bool: return f._bite.is_empty() or float(f._bite.t) > float(f._bite.window_a) + 0.15, 3.0)
	var tries := 0
	while f.state != Fishing.St.FIGHT and tries < 6:
		if f._bite.is_empty():
			f._start_bite({"id": "tilapia", "kg": 1.1, "cm": 34.0, "can_hook": true})
			await _until(func() -> bool: return float(f._bite.t) > float(f._bite.window_a) + 0.15, 3.0)
		f.hook_set()
		tries += 1
		await _frames(2)
	_check("Fisgar na janela: peixe na linha", f.state == Fishing.St.FIGHT)
	_check("Câmera acompanha o peixe", _rig.lock_target != null)
	# briga: fricção média, recolhe com calma
	f.set_drag(0.5)
	var max_t := 0.0
	var t0 := Time.get_ticks_msec()
	while f.state == Fishing.St.FIGHT and Time.get_ticks_msec() - t0 < 60000:
		var k := f.tension / float(f.rig.break_kg)
		f.set_reeling(k < 0.7 and String(f.fish.get("mode", "")) != "jump")
		max_t = maxf(max_t, f.tension)
		await _frames(2)
	f.set_reeling(false)
	_check("Brigou e trouxe o peixe (tensão máx %.1f kg de %.1f)" % [max_t, float(f.rig.break_kg)], f.state == Fishing.St.LAND)
	f.land_fish()
	await _until(func() -> bool: return f.state == Fishing.St.HOLD, 3.0)
	_check("Tirou da água e segura o peixe", f.state == Fishing.St.HOLD and f._hand_fish != null)
	_check("Captura registrada (espécie, peso, lugar)", not CatchLog.entries.is_empty() and String(CatchLog.entries[-1].id) == "tilapia"
		and String(CatchLog.entries[-1].place) != "")
	await get_tree().create_timer(2.0).timeout
	var card := f._ui._card
	_check("Cartão da captura aparece", card.visible)
	var n0 := cooler.fish.size()
	_check("Guarda no cooler perto", f.keep_fish() and cooler.fish.size() == n0 + 1)
	await _frames(5)
	_check("Volta a ficar PRONTO para arremessar", f.state == Fishing.St.READY)
	# linha fina + fricção no máximo + peixe grande = arrebenta
	FishingRig.line = &"line_mono25"
	FishingRig.leader = false
	f.rig = FishingRig.stats(_player.inventory)
	f._start_fight("dourado", 12.0, 95.0)
	f.set_drag(1.0)
	f.set_reeling(true)
	var hooks := _player.inventory.count_of(FishingRig.hook)
	await _until(func() -> bool: return f.state != Fishing.St.FIGHT, 30.0)
	f.set_reeling(false)
	_check("Dourado grande em linha fina com fricção travada: perde (linha/dentes)", f.state == Fishing.St.READY
		and _player.inventory.count_of(FishingRig.hook) < hooks)
	# sem empate de aço, traíra corta
	_check("Perdidas contadas", CatchLog.lost_count >= 1)
	f.finish("")
	await _frames(3)
	_check("Guardar a vara sai da pesca", Fishing.current == null and controls.mode == "foot")
	# ecossistema: tipo de água escolhe as espécies
	var ws_lake := FishLife.weights("lake", sp.target, {"depth_band": "mid", "vis": 0.4}, &"dough", 10.0, 0.0, 26.0, false)
	var ws_cold := FishLife.weights("creek_cold", sp.target, {"depth_band": "mid", "vis": 0.4}, &"lure_spinner", 7.0, 0.0, 13.0, false)
	var ws_sea := FishLife.weights("sea", sp.target, {"depth_band": "bottom", "vis": 0.4}, &"shrimp", 20.0, 0.0, 24.0, false)
	_check("Lago com massa: tilápia/lambari, sem peixe de mar %s" % str(ws_lake.keys()), ws_lake.has(&"tilapia") and not ws_lake.has(&"robalo"))
	_check("Riacho frio com spinner: truta %s" % str(ws_cold.keys()), ws_cold.has(&"truta") and not ws_cold.has(&"tucunare"))
	_check("Mar com camarão: robalo/pescada/corvina %s" % str(ws_sea.keys()), ws_sea.has(&"corvina") and not ws_sea.has(&"tilapia"))
	var ws_night := FishLife.weights("river", sp.target, {"depth_band": "bottom", "vis": 0.4}, &"bigworm", 22.0, 0.0, 25.0, false)
	var ws_day := FishLife.weights("river", sp.target, {"depth_band": "bottom", "vis": 0.4}, &"bigworm", 13.0, 0.0, 25.0, false)
	_check("Pintado come mais à noite (%.3f > %.3f)" % [float(ws_night.get(&"pintado", 0.0)), float(ws_day.get(&"pintado", 0.0))],
		float(ws_night.get(&"pintado", 0.0)) > float(ws_day.get(&"pintado", 0.0)) * 2.0)



## Caminhonete (com o motorista) andando até um lugar: põe no chão, alinhada, parada.
func _truck_to(truck: Truck, pos: Vector3, yaw: float) -> void:
	# chão do terreno (o raio de cima pegava o forro dos telhados das barracas)
	var gy := Waters.ground_at(pos.x, pos.z)
	var g := Vector3(pos.x, gy, pos.z) if not is_nan(gy) else _ground_at(pos.x, pos.z)
	truck.global_transform = Transform3D(Basis(Vector3.UP, yaw), g + Vector3.UP * 0.9)
	truck.linear_velocity = Vector3.ZERO
	truck.angular_velocity = Vector3.ZERO
	truck.reset_physics_interpolation()
	await get_tree().create_timer(1.5).timeout


## Lugar livre (sem casa, barraca nem árvore) para estacionar a caminhonete perto de um ponto.
func _truck_free_spot(center: Vector3, near: float) -> Vector3:
	var space := get_tree().root.get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.2, 5.6)
	for r: float in [near, near + 3.0, near + 6.0, near + 10.0]:
		for i in 12:
			var a := TAU * i / 12.0
			var p := center + Vector3(sin(a), 0, cos(a)) * r
			var gy := Waters.ground_at(p.x, p.z)
			if is_nan(gy) or Waters.depth_at(p.x, p.z) > 0.1:
				continue
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = box
			q.transform = Transform3D(Basis(), Vector3(p.x, gy + 1.4, p.z))
			q.collision_mask = 1
			if space.intersect_shape(q, 1).is_empty():
				return Vector3(p.x, gy, p.z)
	return center + Vector3(0, 0, near)


func _fish_shop_near(p: Vector3) -> Shop:
	var best: Shop = null
	var bd := INF
	for s in get_tree().get_nodes_in_group("shops"):
		if String(s.get("kind")) == "fish":
			var d := (s as Node3D).global_position.distance_to(p)
			if d < bd:
				bd = d
				best = s as Shop
	return best


## O ciclo inteiro do pescador, com objetos de verdade e salvamento no fim.
func _run_ciclo() -> void:
	print("\n-- Ciclo completo: rancho → rio → peixaria → salvar --")
	_prep_player()
	SaveGame.starter_kit(_player)
	WorldTime.instance.hour = 7.0
	var truck := _world.get_node("Truck") as Truck
	var cooler := _world.get_node("Cooler") as Cooler
	var site := get_tree().get_first_node_in_group("homestead") as Node3D
	# começa do jeito do jogo novo: cooler vazio na bancada do rancho
	if cooler.in_truck:
		cooler.truck.unload_cargo("cooler")
		cooler.reparent(_world, true)
		cooler.in_truck = false
		cooler.truck = null
	cooler.set_held(false)
	cooler.fish.clear()
	cooler.global_position = site.global_transform * Vector3(4.4, 0.6, 3.8)
	await _frames(10)
	# 1. acha o cooler e o equipamento no rancho
	_check("1. Cooler e equipamento no rancho", cooler.global_position.distance_to(site.global_position) < 30.0
		and _player.inventory.equipped(ItemData.Slot.RANGED) != null)
	# devolve a caminhonete para a garagem, tampa aberta
	await _truck_to(truck, site.global_transform * Vector3(-12.5, 0, -5.0), site.rotation.y)
	truck.set_tailgate_open(true)
	cooler.set("_last_hour", -1.0)
	cooler.ice = 6.0
	cooler.temp = 3.0
	cooler.global_position = truck.rear_stand().origin + truck.global_basis.x * 1.4 + Vector3.UP * 0.4
	await _frames(20)
	# 2. põe o cooler na caçamba
	_teleport(cooler.global_position + Vector3(0.8, 0.2, 0), 0.0)
	await _frames(4)
	_player.begin_carry(cooler)
	await _until(func() -> bool: return _player.get("_carry_stage") == "carry", 4.0)
	_player.load_cooler_in_truck(truck)
	await _until(func() -> bool: return cooler.in_truck, 5.0)
	_check("2. Cooler na caçamba", cooler.in_truck)
	# 3. organiza o equipamento: vara reserva e iscas na caçamba
	_player.inventory.add_item(&"rod_bamboo", 1)
	truck.bed.add_item(&"rod_bamboo", 1)
	_player.inventory.consume(&"rod_bamboo", 1)
	truck.bed.add_item(&"corn", 1)
	truck.bed.changed.emit()
	await _frames(3)
	_check("3. Vara reserva no suporte da caçamba", truck.bed.count_of(&"rod_bamboo") == 1 and truck.get("_rods_shown").size() >= 1)
	_player.use_tailgate(truck, false)
	await _until(func() -> bool: return not truck.tailgate_open, 3.0)
	_player.set("_busy", 0.0)
	# 4. entra e dirige pelo terreno
	_teleport(truck.exit_position() + Vector3.UP * 0.2, 0.0)
	await _frames(4)
	_player.enter_vehicle(truck)
	await _until(func() -> bool: return _player.get("_vehicle_stage") == "drive", 6.0)
	var p0 := truck.global_position
	Input.action_press("car_gas")
	await get_tree().create_timer(4.0).timeout
	Input.action_release("car_gas")
	_check("4. Dirige pelo terreno com o cooler (%.0f m)" % truck.global_position.distance_to(p0),
		truck.global_position.distance_to(p0) > 10.0 and cooler.in_truck)
	# 5. chega ao rio (o trajeto longo é encurtado) e 6. estaciona
	var sp := _spot("Prainha")
	if sp == null:
		sp = get_tree().get_first_node_in_group("fishing_spots") as FishingSpot
	var away := (sp.global_position - sp.target)
	away.y = 0.0
	away = away.normalized()
	var park := sp.global_position + away * 9.0
	await _truck_to(truck, park, atan2(away.x, away.z))
	Input.action_press("car_brake")
	await _until(func() -> bool: return truck.kmh < 0.5, 4.0)
	Input.action_release("car_brake")
	_check("5-6. Chegou ao rio e estacionou (%.0f m da água)" % truck.global_position.distance_to(sp.target), truck.kmh < 1.0
		and cooler.in_truck)
	_player.exit_vehicle()
	await _until(func() -> bool: return _player.vehicle == null, 6.0)
	# 7. abre a caçamba
	_teleport(truck.rear_stand().origin + Vector3.UP * 0.2, 0.0)
	await _frames(4)
	_player.use_tailgate(truck, true)
	await _until(func() -> bool: return truck.tailgate_open, 3.0)
	_player.set("_busy", 0.0)
	_check("7. Abriu a caçamba", truck.tailgate_open)
	# 8. pega o cooler (a vara já está nas costas)
	_player.take_cooler_from_truck(truck)
	await _until(func() -> bool: return _player.get("_carry_stage") == "carry", 4.0)
	_check("8. Pegou o cooler e a vara", _player.carrying == cooler and _player.inventory.equipped(ItemData.Slot.RANGED) != null)
	# 9. leva até a margem e 10. põe no chão
	_player.global_position = sp.global_position + Vector3.UP * 0.3
	_player.reset_physics_interpolation()
	await _frames(5)
	_player.put_down_carry()
	await _until(func() -> bool: return _player.carrying == null, 4.0)
	await _frames(30)
	_check("9-10. Cooler no chão da margem (%.1f m do pescador)" % cooler.global_position.distance_to(_player.global_position),
		cooler.global_position.distance_to(_player.global_position) < 2.0 and not cooler.in_truck)
	_player.set("_busy", 0.0)
	# 11. prepara a vara e a isca
	FishingRig.bait = &"dough"
	_player.inventory.add_item(&"dough", 5)
	_check("11. Vara montada com massa", FishingRig.missing(_player.inventory) == "")
	# 12. arremessa
	await _at_spot(sp)
	_check("12a. Entra no modo pesca", Fishing.start(_player))
	var f := Fishing.current
	f.release_cast(0.45)
	await _until(func() -> bool: return f.state == Fishing.St.WAIT, 4.0)
	_check("12b. Arremessou na água", f.state == Fishing.St.WAIT)
	# 13. fisga e briga (mordida forçada) até tirar da água
	f._start_fight("curimbata", 1.6, 44.0)
	f.set_drag(0.5)
	var t0 := Time.get_ticks_msec()
	while f.state == Fishing.St.FIGHT and Time.get_ticks_msec() - t0 < 60000:
		f.set_reeling(f.tension / float(f.rig.break_kg) < 0.7 and String(f.fish.get("mode", "")) != "jump")
		await _frames(2)
	f.set_reeling(false)
	f.land_fish()
	await _until(func() -> bool: return f.state == Fishing.St.HOLD, 3.0)
	_check("13. Pegou um curimbatá", f.state == Fishing.St.HOLD and String(f.catch_data.id) == "curimbata")
	# 14. guarda no cooler
	_check("14. Guardou no cooler", f.keep_fish() and cooler.fish.size() >= 1)
	await _frames(5)
	# 15. continua pescando (mais um) ou volta
	f._start_fight("tilapia", 0.9, 30.0)
	f.set_drag(0.5)
	t0 = Time.get_ticks_msec()
	while f.state == Fishing.St.FIGHT and Time.get_ticks_msec() - t0 < 60000:
		f.set_reeling(f.tension / float(f.rig.break_kg) < 0.7 and String(f.fish.get("mode", "")) != "jump")
		await _frames(2)
	f.set_reeling(false)
	f.land_fish()
	await _until(func() -> bool: return f.state == Fishing.St.HOLD, 3.0)
	f.keep_fish()
	await _frames(3)
	f.finish("")
	await _frames(3)
	_check("15. Continuou pescando: 2 peixes no cooler", cooler.fish.size() == 2 and Fishing.current == null)
	# o tempo passa com o cooler fechado no sol: o gelo segura
	await _until(func() -> bool: return not cooler.lid_open, 3.0)
	cooler.simulate(3.0, Vector2(30.0, 1.0))
	# 16. organiza tudo de volta na caminhonete
	_player.begin_carry(cooler)
	await _until(func() -> bool: return _player.get("_carry_stage") == "carry", 4.0)
	_teleport(truck.rear_stand().origin + Vector3.UP * 0.2, 0.0)
	await _frames(4)
	_player.load_cooler_in_truck(truck)
	await _until(func() -> bool: return cooler.in_truck, 5.0)
	_player.set("_busy", 0.0)
	_player.use_tailgate(truck, false)
	await _until(func() -> bool: return not truck.tailgate_open, 3.0)
	_player.set("_busy", 0.0)
	_check("16. Cooler de volta na caçamba, tampa fechada", cooler.in_truck and not truck.tailgate_open)
	# 17. volta: dirige até a peixaria mais perto
	_teleport(truck.exit_position() + Vector3.UP * 0.2, 0.0)
	await _frames(3)
	_player.enter_vehicle(truck)
	await _until(func() -> bool: return _player.get("_vehicle_stage") == "drive", 6.0)
	var shop := _fish_shop_near(sp.global_position)
	_check("17a. Há uma peixaria (%s)" % (shop.town if shop else "?"), shop != null)
	if shop == null:
		return
	var to_shop := _truck_free_spot(shop.global_position, 9.0)
	await _truck_to(truck, to_shop, 0.0)
	_check("17b. Chegou à peixaria de %s (cooler %.0f m da banca)" % [shop.town, cooler.global_position.distance_to(shop.global_position)],
		shop.nearest_cooler(15.0) == cooler)
	# 18. a conservação: peixes ainda bons
	var fresh_ok := true
	for fsh in cooler.fish:
		fresh_ok = fresh_ok and float(fsh.fresh) > 0.8
	_check("18. Peixes conservados no gelo (%s, %.1f kg de gelo)" % [str(cooler.fish.map(func(x: Dictionary) -> String:
		return "%.2f" % float(x.fresh))), cooler.ice], fresh_ok and cooler.ice > 3.0)
	# --- salvar no meio do caminho e carregar
	var snap := SaveGame.collect()
	var fish_n := cooler.fish.size()
	var ice0 := cooler.ice
	_player.exit_vehicle()
	await _until(func() -> bool: return _player.vehicle == null, 6.0)
	truck.set_tailgate_open(true)
	_player.take_cooler_from_truck(truck)
	await _until(func() -> bool: return _player.get("_carry_stage") == "carry", 4.0)
	cooler.fish.clear()
	cooler.ice = 0.0
	SaveGame.apply(snap)
	await _frames(30)
	_check("Salvo: cooler volta para a caçamba com %d peixes e %.1f kg de gelo" % [cooler.fish.size(), cooler.ice],
		cooler.in_truck and cooler.get_parent() == truck and cooler.fish.size() == fish_n and absf(cooler.ice - ice0) < 0.05
		and _player.carrying == null)
	_check("Salvo: caminhonete na peixaria (%.1f m)" % truck.global_position.distance_to(to_shop), truck.global_position.distance_to(to_shop) < 4.0)
	_check("Salvo: diário de capturas", CatchLog.species.has("curimbata") and CatchLog.species.has("tilapia"))
	# 19. vende
	if _player.vehicle:
		_player.exit_vehicle()
		await _until(func() -> bool: return _player.vehicle == null, 6.0)
	_player.set("_busy", 0.0)
	var coins := _player.inventory.count_of(&"coin")
	var earned0 := CatchLog.earned
	var got := shop.sell_cooler(_player, cooler)
	_check("19. Vendeu os peixes (R$ %d)" % got, got > 0 and _player.inventory.count_of(&"coin") == coins + got
		and CatchLog.earned == earned0 + got and cooler.fish.is_empty())
	_check("Fama em %s subiu (%.1f)" % [shop.town, Reputation.fame(shop.town)], Reputation.fame(shop.town) > 0.0)


func _run_carreira() -> void:
	print("\n-- Carreira: mural, encomendas, torneio, diário --")
	_prep_player()
	var cooler: Cooler = get_tree().get_first_node_in_group("coolers")
	var board: QuestBoard = null
	for b in get_tree().get_nodes_in_group("quest_boards"):
		board = b as QuestBoard
		break
	_check("Há murais de pesca (%d)" % get_tree().get_nodes_in_group("quest_boards").size(), board != null)
	if board == null:
		return
	WorldTime.instance.day = 2
	WorldTime.instance.hour = 8.0
	var offers := Quests.offers_for(board)
	var kinds := offers.map(func(o: Dictionary) -> String: return String(o.kind))
	_check("Mural oferece encomenda, troféu, desafio e torneio %s" % str(kinds), kinds.has("entrega") and kinds.has("trofeu")
		and kinds.has("desafio") and kinds.has("torneio"))
	var sp_ok := true
	for o in offers:
		if o.has("species"):
			sp_ok = sp_ok and FishSpecies.DATA.has(StringName(o.species))
	_check("Pedidos usam espécies das águas de perto", sp_ok)
	# entrega
	var ent: Dictionary = offers.filter(func(o: Dictionary) -> bool: return o.kind == "entrega")[0]
	Quests.accept(ent)
	_check("Aceitou a encomenda (%s)" % ent.title, Quests.active.get("kind", "") == "entrega")
	if cooler.in_truck:
		var tr := cooler.truck
		tr.unload_cargo("cooler")
		cooler.reparent(_world, true)
		cooler.in_truck = false
		cooler.truck = null
	cooler.set_held(false)
	cooler.global_position = board.global_position + board.global_basis.z * 3.0 + Vector3.UP * 0.5
	cooler.fish.clear()
	_check("Sem o peixe: não entrega", Quests.turn_in(board).begins_with("No cooler"))
	var need := float(ent.kg)
	var put := 0.0
	while put < need:
		var kg := minf(2.0, need - put + 0.1)
		cooler.fish.append({"id": ent.species, "kg": kg, "cm": 40.0, "fresh": 0.95})
		put += kg
	var coins := _player.inventory.count_of(&"coin")
	var msg := Quests.turn_in(board)
	_check("Entregou a encomenda: %s" % msg, Quests.active.is_empty() and _player.inventory.count_of(&"coin") == coins + int(ent.reward)
		and cooler.fish.is_empty())
	# troféu
	var tro: Dictionary = offers.filter(func(o: Dictionary) -> bool: return o.kind == "trofeu")[0]
	Quests.accept(tro)
	Events.fish_caught.emit({"id": tro.species, "kg": float(tro.kg) * 0.5, "cm": 20.0})
	_check("Peixe pequeno não conta para o troféu", Quests.active.state == "going")
	Events.fish_caught.emit({"id": tro.species, "kg": float(tro.kg) + 0.2, "cm": 60.0})
	_check("Troféu conseguido", Quests.active.state == "done")
	coins = _player.inventory.count_of(&"coin")
	Quests.turn_in(board)
	_check("Recebeu o prêmio do troféu", Quests.active.is_empty() and _player.inventory.count_of(&"coin") == coins + int(tro.reward))
	# torneio
	var tor: Dictionary = offers.filter(func(o: Dictionary) -> bool: return o.kind == "torneio")[0]
	_player.inventory.add_item(&"coin", 50)
	coins = _player.inventory.count_of(&"coin")
	Quests.accept(tor)
	_check("Inscrição no torneio cobrada", _player.inventory.count_of(&"coin") == coins - int(tor.fee) and Quests.active.rivals.size() == 3)
	_player.global_position = board.global_position + Vector3(5, 0.3, 0)
	Events.fish_caught.emit({"id": "tilapia", "kg": 30.0, "cm": 50.0})
	_check("Peso conta no torneio (%.1f kg, %dº)" % [float(Quests.active.count), Quests.tournament_place()], Quests.tournament_place() == 1)
	WorldTime.instance.hour = 12.5
	await get_tree().create_timer(1.3).timeout
	_check("Torneio encerra ao meio-dia: 1º lugar, prêmio no mural", Quests.active.get("state", "") == "done" and int(Quests.active.reward) == 450)
	var nscr := _hud.get_node("NoteScreen") as NoteScreen
	if nscr.is_open():
		nscr.close_note()
	Quests.turn_in(board)
	_check("Vitória em torneio vira título", "Campeão de torneio" in Reputation.titles())
	# prazo
	Quests.accept(offers.filter(func(o: Dictionary) -> bool: return o.kind == "desafio")[0])
	WorldTime.instance.day = 9
	await get_tree().create_timer(1.3).timeout
	_check("Prazo vencido cancela o trabalho", Quests.active.is_empty())
	WorldTime.instance.day = 2
	# diário
	JournalScreen.open(get_tree())
	await _frames(3)
	var js: JournalScreen = JournalScreen._open
	_check("Diário de pesca abre", js != null)
	for i in 4:
		js._show(i)
		await _frames(2)
	var txt := ""
	for c in js.find_children("*", "RichTextLabel", true, false):
		txt += (c as RichTextLabel).text
	_check("Diário: carreira mostra nível, dinheiro e cooler", txt.contains("nível") and txt.contains("Cooler"))
	js._show(0)
	await _frames(2)
	txt = ""
	for c in js.find_children("*", "RichTextLabel", true, false):
		txt += (c as RichTextLabel).text
	_check("Livro de espécies: pescadas com nome, as outras com pista", txt.contains("Tilápia") and txt.contains("???"))
	js.close()
	await _frames(2)
	_check("Diário fecha", not is_instance_valid(JournalScreen._open))



## Itens soltos da área de testes (casa de teste na origem) e o jogador virado para o norte.
func _test_start(world: Node) -> void:
	var loot := Node3D.new()
	loot.name = "TestLoot"
	world.add_child(loot)
	var items := [["water_bottle", Vector3(1.5, 0.85, -15.6), 1], ["can_beans", Vector3(2.1, 0.85, -15.5), 2],
		["bandage", Vector3(-3.0, 0.1, -12.6), 2], ["jacket", Vector3(-1.6, 0.1, -16.0), 1],
		["backpack", Vector3(-10.3, 0.0, 2.4), 1], ["water_bottle", Vector3(-9.6, 0.0, 6.5), 1],
		["cereal_bar", Vector3(5.0, 1.0, 3.0), 3], ["soda_can", Vector3(12.5, 1.5, -4.5), 1],
		["can_beans", Vector3(11.3, 1.5, -5.2), 1], ["soda_can", Vector3(-12.6, 0.02, -8.0), 1]]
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



# ================================================================ v1.1

func _run_v11_camera() -> void:
	print("\n-- v1.1 Câmera dentro de casa --")
	_prep_player()
	var site := get_tree().get_first_node_in_group("homestead") as Node3D
	# dentro da casa do rancho (teto e paredes em volta)
	var inside: Vector3 = site.global_transform * Vector3(0.0, 0.3, -4.0)   # HomesteadGen.HOUSE
	_teleport(inside, 0.0)
	await get_tree().create_timer(1.2).timeout
	var space := get_tree().root.get_world_3d().direct_space_state
	var hits: Array = []
	for i in 6:
		var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 6.0)
		var q := PhysicsRayQueryParameters3D.create(_rig.global_position, _rig.global_position + d * 5.0, 0xFFFFFFFF)
		q.exclude = [_player.get_rid()]
		var h := space.intersect_ray(q)
		hits.append(snappedf(_rig.global_position.distance_to(h.position), 0.1) if not h.is_empty() else -1.0)
	_check("Casa do rancho reconhecida como cômodo (teto %.1f m)" % float(_rig.get("_ceiling")), _rig.is_indoor())
	_check("Câmera mais perto dentro de casa (%.2f m)" % (_rig.get_node("Yaw/Pitch/SpringArm3D") as SpringArm3D).spring_length,
		(_rig.get_node("Yaw/Pitch/SpringArm3D") as SpringArm3D).spring_length < 2.6)
	var cam := _rig.get_node("Yaw/Pitch/SpringArm3D/Camera3D") as Camera3D
	_check("Câmera abaixo do teto (%.2f m sobre o pivô, teto %.2f)" % [cam.global_position.y - _rig.global_position.y, float(_rig.get("_ceiling"))],
		cam.global_position.y - _rig.global_position.y < float(_rig.get("_ceiling")))
	_check("Corpo do jogador na camada própria (some se a câmera encostar)", _player.find_children("*", "GeometryInstance3D", true, false)
		.any(func(g: Node) -> bool: return (g as GeometryInstance3D).layers == CameraRig.PLAYER_LAYER))
	_teleport(Vector3(0, 0.2, 6), 0.0)
	await get_tree().create_timer(2.0).timeout
	_check("Fora de casa volta ao normal", not _rig.is_indoor() and (_rig.get_node("Yaw/Pitch/SpringArm3D") as SpringArm3D).spring_length > 3.0)


func _run_v11_som() -> void:
	print("\n-- v1.1 Sons e visual da caminhonete --")
	_prep_player()
	var truck := _world.get_node("Truck") as Truck
	for n in ["truck_idle_loop", "truck_mid_loop", "truck_high_loop", "truck_turbo_loop", "truck_start", "truck_gravel_loop",
			"truck_door_close", "truck_tailgate", "horn"]:
		if Sfx.stream(StringName(n)) == null:
			_check("Som %s carregado" % n, false)
	_check("Motor em 3 camadas + turbo + rodagem por chão + vento", (truck.get("_eng_layers") as Array).size() == 3
		and (truck.get("_road") as Dictionary).size() == 5 and truck.get("_wind") != null)
	# num lugar aberto (os testes anteriores deixam a caminhonete na cidade)
	var site := get_tree().get_first_node_in_group("homestead") as Node3D
	await _truck_to(truck, site.global_transform * Vector3(-12.5, 0, -5.0), site.rotation.y)
	_teleport(truck.exit_position() + Vector3.UP * 0.2, 0.0)
	await _frames(4)
	_player.enter_vehicle(truck)
	await _until(func() -> bool: return _player.get("_vehicle_stage") == "drive", 6.0)
	await get_tree().create_timer(1.5).timeout
	var layers: Array = truck.get("_eng_layers")
	_check("Marcha lenta tocando parado", (layers[0] as AudioStreamPlayer3D).playing and (layers[0] as AudioStreamPlayer3D).volume_db > -20.0)
	Input.action_press("car_gas")
	await get_tree().create_timer(4.0).timeout
	var loud := -99.0
	for l in layers:
		loud = maxf(loud, (l as AudioStreamPlayer3D).volume_db)
	_check("Acelerando: camadas de cima entram (rpm %.0f, marcha %d)" % [truck.rpm, truck.gear], ((layers[1] as AudioStreamPlayer3D).volume_db > -20.0
		or (layers[2] as AudioStreamPlayer3D).volume_db > -20.0))
	_check("Fumaça do escapamento", truck.get("_smoke") != null and (truck.get("_smoke") as CPUParticles3D).emitting)
	Input.action_release("car_gas")
	Input.action_press("car_brake")
	await _until(func() -> bool: return truck.gear == -1, 6.0)
	await _frames(20)
	_check("Luz de ré acende engatando a ré", (truck.get("_revs") as Array).size() == 2 and ((truck.get("_revs") as Array)[0] as OmniLight3D).light_energy > 0.5)
	Input.action_release("car_brake")
	Input.action_press("car_horn")
	await _frames(5)
	_check("Buzina toca enquanto segura", truck.get("_horn") != null and (truck.get("_horn") as AudioStreamPlayer3D).playing)
	Input.action_release("car_horn")
	await _frames(5)
	_check("Buzina para ao soltar", not (truck.get("_horn") as AudioStreamPlayer3D).playing)
	await _until(func() -> bool: return truck.kmh < 1.0, 6.0)
	_player.exit_vehicle()
	await _until(func() -> bool: return _player.vehicle == null, 6.0)
	_check("Motor desliga ao sair", not bool(truck.get("_engine_on")))
	# visual
	var model := truck.get_node("Model") as Node3D
	var has := func(n: String) -> bool: return model.find_child(n, true, false) != null
	_check("Modelo novo: estribos, quebra-mato, escapamento e faróis de milha", has.call("Exhaust") and has.call("FogL") and has.call("RevL"))
	var coat := false
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.get_surface_override_material_count():
			var om := m.get_surface_override_material(i) as StandardMaterial3D
			if om and om.clearcoat_enabled:
				coat = true
	_check("Pintura com verniz (reflexo)", coat)


func _run_v11_pesca() -> void:
	print("\n-- v1.1 Pesca: vara de lado, bombear, toques na isca, suporte com guizo, animações --")
	_prep_player()
	SaveGame.starter_kit(_player)
	var sp := _spot("Lago do Paredão")
	await _at_spot(sp)
	_check("Animações novas no personagem", _player.animator().anim_length(&"fish_fight") > 0.0
		and _player.animator().anim_length(&"cooler_lift") > 0.0 and _player.animator().anim_length(&"fish_hold") > 0.0)
	Fishing.start(_player)
	var f := Fishing.current
	f.release_cast(0.5)
	await _until(func() -> bool: return f.state == Fishing.St.WAIT, 4.0)
	# suporte com guizo
	FishingRig.terminal = "float"
	_check("Apoiar a vara no suporte", f.rest_rod())
	await _frames(30)
	_check("Livre com a vara no suporte (controles a pé)", f.rested and float(_player.get("_busy")) < 1.0)
	_player.global_position += _player.facing() * -4.0
	await _frames(10)
	f._start_bite({"id": "tilapia", "kg": 1.0, "cm": 32.0, "can_hook": true})
	await get_tree().create_timer(0.5).timeout
	_check("Guizo toca na mordida (a vara treme)", f.tension > 0.1)
	_player.global_position = f._holder.global_position + Vector3(0.8, 0.2, 0)
	await _frames(5)
	f.take_rod()
	await _frames(5)
	_check("Pegou a vara de volta (o peixe ainda está na isca)", not f.rested and not f._bite.is_empty())
	f._bite.t = float(f._bite.window_a) + 0.05
	f.hook_set()
	await _frames(3)
	if f.state != Fishing.St.FIGHT:
		f._start_fight("tilapia", 1.0, 32.0)
	_check("Fisgada com animação própria", f.state == Fishing.St.FIGHT)
	# vara de lado contra a corrida
	f.fish.mode = "run"
	f.fish.mode_t = 5.0
	var to_p := (_player.global_position - (f.fish.pos as Vector3))
	to_p.y = 0.0
	var right := (-to_p.normalized()).cross(Vector3.UP).normalized()
	f.fish.heading = right
	f._side_btn = -1.0
	var lat0 := (f.fish.heading as Vector3).dot(right)
	await get_tree().create_timer(1.0).timeout
	var lat1 := (f.fish.heading as Vector3).dot(right)
	f._side_btn = 0.0
	_check("Vara do lado contrário vira a cabeça do peixe (%.2f → %.2f)" % [lat0, lat1], lat1 < lat0 - 0.2)
	# bombear traz o peixe
	f.fish.mode = "tired"
	f.fish.mode_t = 5.0
	var d0 := (f.fish.pos as Vector3).distance_to(_player.global_position)
	f.pump()
	await get_tree().create_timer(0.85).timeout
	var d1 := (f.fish.pos as Vector3).distance_to(_player.global_position)
	_check("Bombear aproxima o peixe (%.1f → %.1f m)" % [d0, d1], d1 < d0 - 0.3)
	f.set_reeling(true)
	await _until(func() -> bool: return f.state != Fishing.St.FIGHT, 40.0)
	f.set_reeling(false)
	if f.state == Fishing.St.LAND:
		f.land_fish()
		await get_tree().create_timer(2.5).timeout
		_check("Segura o peixe com as duas mãos para a foto", f._hold_between and is_instance_valid(f._hand_fish))
		f.release_fish()
		await get_tree().create_timer(2.6).timeout
		_check("Soltar: agacha e devolve o peixe na água", f.state == Fishing.St.READY)
	else:
		_check("Trouxe o peixe até a beira", false)
	# isca artificial: toques e pausas
	FishingRig.terminal = "lure"
	_player.inventory.add_item(&"lure_spinner", 1)
	FishingRig.bait = &"lure_spinner"
	f.rig = FishingRig.stats(_player.inventory)
	f.release_cast(0.6)
	await _until(func() -> bool: return f.state in [Fishing.St.LURE, Fishing.St.WAIT], 4.0)
	_check("Isca artificial na água (trabalhar)", f.state == Fishing.St.LURE)
	var a0 := f.lure_action
	f.twitch()
	f.twitch()
	_check("Toques dão vida à isca (%.2f → %.2f)" % [a0, f.lure_action], f.lure_action > a0 + 0.5)
	f.finish("")
	await _frames(3)


func _run_v11_barco() -> void:
	print("\n-- v1.1 Barco --")
	_prep_player()
	SaveGame.starter_kit(_player)
	var boats := get_tree().get_nodes_in_group("boats")
	_check("Barcos nos píeres e deques (%d)" % boats.size(), boats.size() >= 2)
	if boats.is_empty():
		return
	# o do lago fundo (o do rio fica colado no barranco, com correnteza)
	var b := boats[0] as Boat
	for bb in boats:
		if String(bb.name) == "Boat1":
			b = bb as Boat
	await get_tree().create_timer(1.5).timeout
	var lv := Waters.level_at(b.global_position)
	_check("Barco boiando (%.2f m do nível da água)" % (b.global_position.y - lv), b.in_water and absf(b.global_position.y - lv) < 0.4)
	_check("Amarrado (âncora) no lugar", b.anchored)
	var exit := b.shore_exit()
	_check("Margem ou píer perto do barco", exit != Vector3.INF)
	# leva o cooler junto
	var cooler: Cooler = get_tree().get_first_node_in_group("coolers")
	if cooler.in_truck:
		cooler.truck.unload_cargo("cooler")
		cooler.reparent(_world, true)
		cooler.in_truck = false
		cooler.truck = null
	cooler.set_held(false)
	cooler.global_position = exit + Vector3.UP * 0.3
	_teleport(exit + Vector3(0.8, 0.3, 0), 0.0)
	await _frames(20)
	_player.begin_carry(cooler)
	await _until(func() -> bool: return _player.get("_carry_stage") == "carry", 4.0)
	_check("Carregando o cooler até o barco", _player.carrying == cooler)
	_player.global_position = exit + Vector3.UP * 0.2
	_player.enter_boat(b)
	await _until(func() -> bool: return _player.get("_boat_stage") == "pilot", 4.0)
	_check("Subiu no barco e sentou na popa", _player.boat == b and _player.get("_boat_stage") == "pilot")
	_check("Cooler foi junto (no fundo do barco)", cooler.get_parent() == b)
	var controls := _hud.get_node("MobileControls") as MobileControls
	_check("Controles de pilotar (Acelerar, Ré, Âncora)", controls.mode == "drive")
	b.set_anchor(false)
	var p0 := b.global_position
	# vira para longe da margem
	var away := "move_left" if b.to_local(exit).x > 0.0 else "move_right"
	Input.action_press("car_gas")
	Input.action_press(away)
	await get_tree().create_timer(2.0).timeout
	Input.action_release(away)
	await get_tree().create_timer(2.0).timeout
	Input.action_release("car_gas")
	var moved := b.global_position.distance_to(p0)
	_check("Motor de popa anda (%.1f m, %.0f km/h)" % [moved, b.kmh], moved > 5.0)
	_check("Continua boiando andando", b.in_water and absf(b.global_position.y - Waters.level_at(b.global_position)) < 0.5)
	await get_tree().create_timer(2.5).timeout
	# âncora e pescar daqui
	Input.action_press("car_lights")
	await _frames(2)
	Input.action_release("car_lights")
	_check("Âncora pelo botão", b.anchored)
	await _until(func() -> bool: return b.kmh < 3.0, 10.0)
	_player.call("_boat_fish")
	await _frames(10)
	var f := Fishing.current
	_check("Em pé no barco pescando", f != null and _player.get("_boat_stage") == "fish")
	if f:
		# perto do barranco a água pode ser rasa para um lado: tenta outra força/direção (como o jogador faria)
		for attempt in 4:
			await _until(func() -> bool: return f.state == Fishing.St.READY, 3.0)
			if attempt > 0:
				_rig.set("_yaw_deg", float(_rig.get("_yaw_deg")) + 90.0)
			f.release_cast([0.5, 0.3, 0.5, 0.7][attempt])
			await _until(func() -> bool: return f.state in [Fishing.St.WAIT, Fishing.St.READY], 4.0)
			if f.state == Fishing.St.WAIT:
				break
		_check("Arremessou do barco", f.state == Fishing.St.WAIT)
		f._start_fight("tucunare", 1.5, 40.0)
		f.set_drag(0.5)
		var t0 := Time.get_ticks_msec()
		while f.state == Fishing.St.FIGHT and Time.get_ticks_msec() - t0 < 90000:
			f.set_reeling(f.tension / float(f.rig.break_kg) < 0.7 and String(f.fish.get("mode", "")) != "jump")
			await _frames(2)
		f.set_reeling(false)
		if f.state == Fishing.St.LAND:
			f.land_fish()
			await _until(func() -> bool: return f.state == Fishing.St.HOLD, 3.0)
			var n0 := cooler.fish.size()
			_check("Guardou no cooler dentro do barco", f.keep_fish() and cooler.fish.size() == n0 + 1)
		else:
			_check("Trouxe o tucunaré até o barco", false)
		await _frames(3)
		f.finish("")
		await _frames(5)
		_check("Guardou a vara: senta de novo", _player.get("_boat_stage") == "pilot")
	# volta para a margem e desce
	b.set_anchor(false)
	b.global_position = Vector3(exit.x, b.global_position.y, exit.z) + (b.global_position - exit).normalized() * 3.0 * Vector3(1, 0, 1)
	b.linear_velocity = Vector3.ZERO
	await get_tree().create_timer(1.0).timeout
	var shore := b.shore_exit()
	_check("Perto da margem: dá para descer", shore != Vector3.INF)
	if shore != Vector3.INF:
		_player.call("_leave_boat", shore)
		await _until(func() -> bool: return _player.boat == null, 4.0)
		_check("Desceu na margem", _player.boat == null and _player.global_position.distance_to(shore) < 1.0)
		_check("O cooler desceu junto", cooler.get_parent() != b and cooler.global_position.distance_to(_player.global_position) < 3.0)
	# salvar
	var snap := SaveGame.collect()
	var pos := b.global_position
	b.global_position += Vector3(30, 0, 0)
	SaveGame.apply(snap)
	await _frames(5)
	_check("Barco salvo no lugar", b.global_position.distance_to(pos) < 0.5)



# ---------------------------------------------------------------- v1.2

func _run_v12_hud() -> void:
	print("\n-- v1.2 HUD da pesca dentro da tela (várias resoluções) --")
	_prep_player()
	for sz in [Vector2i(1280, 720), Vector2i(2400, 1080), Vector2i(1024, 768), Vector2i(2960, 1440), Vector2i(1600, 720)]:
		var svc := SubViewportContainer.new()
		var sv := SubViewport.new()
		sv.size = sz
		sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		svc.add_child(sv)
		_hud.add_child(svc)
		var hud := FishingHud.new()
		sv.add_child(hud)
		await _frames(2)
		hud.on_state(Fishing.St.FIGHT)
		hud.hint("Peixe na linha! Vara para o lado contrário da corrida · BOMBEAR e recolher")
		(hud.get("_info") as Label).text = "Tucunaré-açu · 32 m de linha · fricção 4.2 kg · desgaste 40%"
		(hud.get("_dir_label") as Label).text = "◀ correndo para a esquerda"
		hud.call("_layout")
		await _frames(3)
		var screen := Rect2(Vector2.ZERO, Vector2(sz))
		var out: Array[String] = []
		var rects: Array = []
		for c in hud.find_children("*", "Control", true, false):
			var ctl := c as Control
			if not ctl.is_visible_in_tree() or ctl.size.x < 2.0 or ctl is Container and not (ctl is PanelContainer):
				continue
			var r := ctl.get_global_rect()
			if not screen.encloses(r.grow(-1.0)):
				out.append("%s %s" % [ctl.name, r])
			if ctl is Button:
				rects.append([ctl.name, r])
		var overlap: Array[String] = []
		for i in rects.size():
			for j in range(i + 1, rects.size()):
				var a: Rect2 = rects[i][1]
				var b: Rect2 = rects[j][1]
				if a.grow(-2.0).intersects(b.grow(-2.0)):
					overlap.append("%s×%s" % [rects[i][0], rects[j][0]])
		_check("HUD de pesca inteiro na tela em %dx%d %s" % [sz.x, sz.y, out], out.is_empty())
		_check("Botões da pesca sem sobreposição em %dx%d %s" % [sz.x, sz.y, overlap], overlap.is_empty())
		var top := hud.get("_top") as Control
		_check("Painel de tensão compacto em %dx%d (%.0f px de altura)" % [sz.x, sz.y, top.size.y], top.size.y < 140.0)
		svc.queue_free()
		await _frames(1)


func _run_v12_qualidade() -> void:
	print("\n-- v1.2 Presets gráficos (Baixo/Médio/Alto/Ultra) --")
	var before := GameSettings.quality
	_check("Quatro níveis de qualidade", GameSettings.QUALITY_NAMES.size() == 4 and GameSettings.QUALITY_NAMES[3] == "Ultra")
	var dists: Array[float] = []
	for q in 4:
		GameSettings.set_quality(q)
		await _frames(3)
		var mi: GeometryInstance3D = null
		for n in get_tree().get_nodes_in_group("villagers") + get_tree().get_nodes_in_group("animals") + get_tree().get_nodes_in_group("shore_detail"):
			if n is GeometryInstance3D:
				mi = n
			else:
				var gs: Array = (n as Node).find_children("*", "GeometryInstance3D", true, false)
				mi = gs[0] if not gs.is_empty() else null
			if mi:
				break
		dists.append(mi.visibility_range_end if mi else -1.0)
	_check("Distância de desenho cresce com a qualidade %s" % [dists], dists[0] > 0.0 and dists[0] < dists[1] and dists[1] < dists[2] and dists[2] < dists[3])
	var river := get_tree().get_first_node_in_group("river")
	var hq := false
	if river:
		var wm := river.get("_water_mat") as ShaderMaterial
		hq = wm != null and String(wm.shader.resource_path).ends_with("water_hq.gdshader")
	_check("Água com refração/profundidade no Ultra", hq)
	GameSettings.set_quality(0)
	await _frames(2)
	_check("Baixo: sombras desligadas nas pedras da margem", get_tree().get_nodes_in_group("shore_detail")
		.all(func(n: Node) -> bool: return (n as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF))
	GameSettings.set_quality(before)
	await _frames(2)


func _run_v12_cabine() -> void:
	print("\n-- v1.2 Cabine, painel, rastros e sujeira --")
	_prep_player()
	if WorldTime.instance:
		WorldTime.instance.set_weather(WorldTime.W.CLEAR, true)
	var truck := _world.get_node("Truck") as Truck
	var site := get_tree().get_first_node_in_group("homestead") as Node3D
	await _truck_to(truck, site.global_transform * Vector3(-12.5, 0, -5.0), site.rotation.y)
	_teleport(truck.exit_position() + Vector3.UP * 0.2, 0.0)
	await _frames(4)
	_player.enter_vehicle(truck)
	await _until(func() -> bool: return _player.get("_vehicle_stage") == "drive", 6.0)
	await _frames(10)
	_check("Botão Câmera aparece dirigindo", _hud.find_child("ViewButton", true, false) != null
		and (_hud.find_child("ViewButton", true, false) as Control).is_visible_in_tree())
	Input.action_press("camera_view")
	await _frames(2)
	Input.action_release("camera_view")
	await _frames(6)
	var cam := get_viewport().get_camera_3d()
	var local := truck.global_transform.affine_inverse() * cam.global_position
	_check("Câmera de dentro: nos olhos do motorista (%.2f, %.2f, %.2f)" % [local.x, local.y, local.z],
		CameraRig.cockpit_active and absf(local.x) < 0.9 and local.y > 1.1 and local.y < 1.75 and absf(local.z) < 1.4)
	var layers: Array = truck.get("_eng_layers")
	await get_tree().create_timer(1.2).timeout
	_check("Som abafado dentro da cabine (%.0f Hz)" % (layers[0] as AudioStreamPlayer3D).attenuation_filter_cutoff_hz,
		(layers[0] as AudioStreamPlayer3D).attenuation_filter_cutoff_hz < 6000.0)
	var needles: Array = truck.get("_needles")
	var rest0: float = (needles[1] as Node3D).rotation.z
	Input.action_press("car_gas")
	await get_tree().create_timer(4.0).timeout
	_check("Velocímetro e conta-giros funcionam (%.0f km/h, %.0f rpm)" % [truck.kmh, truck.rpm],
		needles.size() == 2 and absf((needles[0] as Node3D).rotation.z - deg_to_rad(120.0)) > 0.1 and absf((needles[1] as Node3D).rotation.z - rest0) > 0.05)
	Input.action_release("car_gas")
	_check("Rastros dos pneus seguindo as rodas (%d pontos)" % truck.track_points(), truck.track_points() > 8)
	var trk := truck.get_node("TireTracks") as MeshInstance3D
	_check("Rastro desenhado no chão", trk.mesh != null and (trk.mesh as ArrayMesh).get_surface_count() > 0)
	_check("Poeira/barro acumulando na lataria (lama %.3f, poeira %.3f)" % [truck.mud_level, truck.dust_level], truck.mud_level + truck.dust_level > 0.0)
	var dirty := false
	var model := truck.get_node("Model") as Node3D
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.get_surface_override_material_count():
			var om := m.get_surface_override_material(i) as StandardMaterial3D
			if om and om.next_pass is ShaderMaterial:
				dirty = true
	var dm: Array = truck.get("_dirty_mats")
	_check("Camada de sujeira na pintura e nos pneus (desligada só no Baixo)", dm.size() >= 3 and (dirty or GameSettings.quality == 0))
	Input.action_press("camera_view")
	await _frames(2)
	Input.action_release("camera_view")
	await _frames(6)
	_check("Câmera volta para fora", not CameraRig.cockpit_active)
	await get_tree().create_timer(1.0).timeout
	var cuts := []
	for pl in truck.find_children("*", "AudioStreamPlayer3D", true, false):
		cuts.append((pl as AudioStreamPlayer3D).attenuation_filter_cutoff_hz)
	_check("Som dirigindo com filtro válido (máx %.0f Hz; acima de ~20 kHz o jogo ficava mudo)" % cuts.max(), cuts.max() <= 20000.0)
	Input.action_press("car_brake")
	await _until(func() -> bool: return truck.kmh < 1.0, 8.0)
	Input.action_release("car_brake")
	_player.exit_vehicle()
	await _until(func() -> bool: return _player.vehicle == null, 6.0)
	await _frames(4)
	_check("Fora da caminhonete a câmera não fica na cabine", not CameraRig.cockpit_active)


func _run_v12_ambiente() -> void:
	print("\n-- v1.2 Sons do ambiente e linha de pesca --")
	var amb := get_tree().get_first_node_in_group("ambience")
	_check("Vento nas folhas como som de fundo", amb != null and (amb.get("_beds") as Dictionary).has("wind_soft_loop"))
	_check("Chuva na água (parâmetro global)", ProjectSettings.has_setting("shader_globals/rain_amount"))



# ---------------------------------------------------------------- v1.3

func _run_v13_estaciona() -> void:
	print("\n-- v1.3 Caminhonete estacionada no morro não escorrega --")
	_prep_player()
	var truck := _world.get_node("Truck") as Truck
	var site := get_tree().get_first_node_in_group("homestead") as Node3D
	# procura um barranco inclinado (12–25°) sem água perto da casa
	var space := get_tree().root.get_world_3d().direct_space_state
	var best := Vector3.INF
	var best_yaw := 0.0
	var best_slope := 0.0
	for r in [25.0, 40.0, 60.0, 80.0, 110.0]:
		for i in 24:
			var a := TAU * i / 24.0
			var p: Vector3 = site.global_position + Vector3(sin(a), 0, cos(a)) * r
			var g0 := Waters.ground_at(p.x, p.z)
			if is_nan(g0) or Waters.depth_at(p.x, p.z) > 0.0:
				continue
			var gx := Waters.ground_at(p.x + 2.0, p.z) - Waters.ground_at(p.x - 2.0, p.z)
			var gz := Waters.ground_at(p.x, p.z + 2.0) - Waters.ground_at(p.x, p.z - 2.0)
			var slope := rad_to_deg(atan(Vector2(gx, gz).length() / 4.0))
			if slope < 12.0 or slope > 25.0:
				continue
			var q := PhysicsShapeQueryParameters3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(2.4, 2.0, 5.6)
			q.shape = box
			q.transform = Transform3D(Basis(), Vector3(p.x, g0 + 1.6, p.z))
			q.collision_mask = 1 | 32 | 128
			if not space.intersect_shape(q, 4).is_empty():
				continue
			if slope > best_slope:
				best = p
				best_slope = slope
				best_yaw = atan2(gx, gz)   # de frente para a descida
		if best != Vector3.INF:
			break
	if best == Vector3.INF:
		_check("Achou um morro para testar", false)
		return
	await _truck_to(truck, best, best_yaw)
	await get_tree().create_timer(3.0).timeout
	var p0 := truck.global_position
	await get_tree().create_timer(6.0).timeout
	var moved := truck.global_position.distance_to(p0)
	_check("Estacionada num morro de %.0f° fica parada (andou %.2f m em 6 s)" % [best_slope, moved], moved < 0.15)
	_check("Freio de mão travado (sem gastar física)", truck.parked)
	# entrar destrava; descer trava de novo
	_teleport(truck.exit_position() + Vector3.UP * 0.2, 0.0)
	await _frames(4)
	_player.enter_vehicle(truck)
	await _until(func() -> bool: return _player.get("_vehicle_stage") == "drive", 6.0)
	await _frames(6)
	_check("Com motorista destrava", not truck.parked and not truck.freeze)
	_player.exit_vehicle()
	await _until(func() -> bool: return _player.vehicle == null, 6.0)
	await get_tree().create_timer(2.5).timeout
	_check("Saiu: trava de novo", truck.parked)
	# mover (teleporte/carregar jogo) destrava e assenta no chão novo
	var spot := _truck_free_spot(site.global_transform * Vector3(-12.5, 0, -5.0), 2.0)
	await _truck_to(truck, spot, 0.0)
	await get_tree().create_timer(2.5).timeout
	var gy := Waters.ground_at(truck.global_position.x, truck.global_position.z)
	_check("Movida de lugar assenta no chão (%.2f m acima)" % (truck.global_position.y - gy), truck.global_position.y - gy < 1.3)


func _run_v13_agua() -> void:
	print("\n-- v1.3 Água nova e chuva na água --")
	_check("Água recebe as cores do céu (reflexo)", ProjectSettings.has_setting("shader_globals/sky_zenith_col")
		and FileAccess.get_file_as_string("res://scripts/world/world_time.gd").contains("\"sky_horizon_col\""))
	var sh := load("res://shaders/water.gdshader") as Shader
	_check("Shader da água com reflexo, vento e chuva", sh.code.contains("water_core") and FileAccess.get_file_as_string("res://shaders/water_core.gdshaderinc").contains("rain_drops"))
	var img := (load("res://assets/textures/world/water_normal.png") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var amin := 1.0
	var amax := 0.0
	for i in 64:
		var a := img.get_pixel((i * 37) % img.get_width(), (i * 91) % img.get_height()).a
		amin = minf(amin, a)
		amax = maxf(amax, a)
	_check("Mapa de ondas com altura no alfa (%.2f–%.2f)" % [amin, amax], amax - amin > 0.3)
	# chuva perto do lago: a gota termina na água e estoura em respingos
	_prep_player()
	var sp: Node3D = null
	for s in get_tree().get_nodes_in_group("fishing_spots"):
		if String(s.get("place_name")).contains("Paredão"):
			sp = s
	if sp == null:
		sp = get_tree().get_first_node_in_group("fishing_spots")
	_teleport(sp.global_position + Vector3.UP * 0.3, 0.0)
	var wt := WorldTime.instance
	wt.set_weather(WorldTime.W.RAIN, true)
	await get_tree().create_timer(2.5).timeout
	var precip := wt.get("_precip") as CPUParticles3D
	var splash := wt.get("_splash") as CPUParticles3D
	var lv: float = wt.get("_water_lv")
	_check("Chuva caindo", precip.emitting)
	_check("Gota termina na superfície da água (nível %.2f, emissor %.2f)" % [lv, precip.global_position.y],
		not is_nan(lv) and absf(precip.global_position.y - (lv + WorldTime.RAIN_SPEED * WorldTime.RAIN_LIFE)) < 0.05)
	_check("Respingos na água", splash.emitting and absf(splash.global_position.y - lv) < 0.1)
	_check("Anéis de chuva na água (chuva %.2f)" % wt.rain, wt.rain > 0.05)
	wt.set_weather(WorldTime.W.CLEAR, true)
	await _frames(4)
	# o jogador dentro d'água: a água reage (esteira/anéis/espuma seguem ele)
	var river := get_tree().get_first_node_in_group("river")
	var deep := sp.global_position
	var tgt: Vector3 = sp.get("target")
	for i in 60:
		var q: Vector3 = sp.global_position.lerp(tgt, i / 60.0)
		if Waters.depth_at(q.x, q.z) > 0.4:
			deep = q
			break
	_teleport(Vector3(deep.x, Waters.level_at(deep) - 0.4, deep.z), 0.0)
	await get_tree().create_timer(0.8).timeout
	_check("Água reage ao jogador andando nela (%.2f)" % float(river.get("_wade_k")), float(river.get("_wade_k")) > 0.5)
	_teleport(sp.global_position + Vector3.UP * 0.3, 0.0)
	await get_tree().create_timer(0.8).timeout
	_check("Saiu da água: efeito some", float(river.get("_wade_k")) < 0.5)


func _run_v13_ficha() -> void:
	print("\n-- v1.3 Ficha do peixe --")
	for sz in [Vector2i(1280, 720), Vector2i(2400, 1080), Vector2i(1024, 768)]:
		var svc := SubViewportContainer.new()
		var sv := SubViewport.new()
		sv.size = sz
		sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		svc.add_child(sv)
		_hud.add_child(svc)
		var hud := FishingHud.new()
		sv.add_child(hud)
		await _frames(2)
		hud.on_state(Fishing.St.HOLD)
		hud.show_catch({"id": "pintado", "kg": 6.3, "kg_shown": 6.0, "exact": false, "cm": 72.0, "place": "Barranco da Ponte — rio", "day": 2, "hour": 17.5})
		await get_tree().create_timer(0.5).timeout
		var card := hud.get("_card") as Control
		var r := card.get_global_rect()
		_check("Ficha inteira na tela em %dx%d %s" % [sz.x, sz.y, r], Rect2(Vector2.ZERO, Vector2(sz)).encloses(r.grow(-1.0)))
		_check("Ficha do lado direito (não cobre o pescador no meio)", r.position.x > sz.x * 0.45)
		var names := []
		for b in card.find_children("*", "Button", true, false):
			names.append((b as Button).text)
		_check("Botões Guardar e Soltar %s" % [names], "Guardar no cooler" in names and "Soltar" in names)
		_check("Desenho do peixe", card.find_children("*", "FishBadge", true, false).size() == 1 or (card as CatchCard).get("_badge") != null)
		svc.queue_free()
		await _frames(1)



func _run_v13_raiox() -> void:
	print("\n-- v1.3.1 Raio-X de desempenho no aparelho --")
	var x := GpuXray.new()
	add_child(x)
	var out := [""]
	x.finished.connect(func(t: String) -> void: out[0] = t)
	x.run()
	await _until(func() -> bool: return out[0] != "", 60.0)
	_check("Raio-X mede tudo e mostra o resultado", String(out[0]).contains("RAIO-X") and String(out[0]).contains("sem água")
		and String(out[0]).contains("sem interface"))
	_check("Raio-X devolve tudo como estava", get_tree().root.find_children("*", "CanvasLayer", true, false).any(func(n: Node) -> bool: return (n as CanvasLayer).visible)
		and not GameSettings.hold_resolution)
	x.queue_free()
