extends SceneTree
## Ferramenta de desenvolvimento: grava as configurações do projeto (project.godot).
## Uso: godot --headless --path . -s tools/configure_project.gd

func _init() -> void:
	var s := ProjectSettings

	s.set_setting("application/config/name", "ALONE DAYS")
	s.set_setting("application/config/version", "0.1.0")
	s.set_setting("application/config/description", "Sobrevivência em mundo aberto para Android, terceira pessoa.")
	s.set_setting("application/config/icon", "res://icon.svg")
	s.set_setting("application/config/features", PackedStringArray(["4.7", "Mobile"]))
	# abre no menu inicial (o mundo carrega em segundo plano enquanto o jogador escolhe)
	s.set_setting("application/run/main_scene", "res://scenes/ui/main_menu.tscn")
	# abertura com o título do jogo (sem a logo da Godot), no mesmo fundo escuro do menu
	s.set_setting("application/boot_splash/bg_color", Color(0.035, 0.035, 0.04))
	s.set_setting("application/boot_splash/show_image", true)
	s.set_setting("application/boot_splash/image", "res://assets/ui/splash.png")
	s.set_setting("application/boot_splash/fullsize", true)
	s.set_setting("application/boot_splash/stretch_mode", 4)
	s.set_setting("application/boot_splash/use_filter", true)
	s.set_setting("application/boot_splash/minimum_display_time", 0)

	# Autoloads (ordem importa: Events primeiro)
	s.set_setting("autoload/Events", "*res://scripts/core/events.gd")
	s.set_setting("autoload/GameSettings", "*res://scripts/core/game_settings.gd")
	s.set_setting("autoload/Items", "*res://scripts/core/items.gd")
	s.set_setting("autoload/TouchInput", "*res://scripts/input/touch_input.gd")
	s.set_setting("autoload/Sfx", "*res://scripts/core/sfx.gd")
	s.set_setting("autoload/Spawner", "*res://scripts/core/spawner.gd")
	s.set_setting("autoload/Preloader", "*res://scripts/core/preloader.gd")
	s.set_setting("autoload/Quests", "*res://scripts/core/quests.gd")
	s.set_setting("autoload/Reputation", "*res://scripts/core/reputation.gd")
	s.set_setting("autoload/SaveGame", "*res://scripts/core/save_game.gd")

	# Tela: base 1280x720, paisagem com sensor, escala para qualquer proporção
	s.set_setting("display/window/size/viewport_width", 1280)
	s.set_setting("display/window/size/viewport_height", 720)
	s.set_setting("display/window/stretch/mode", "canvas_items")
	s.set_setting("display/window/stretch/aspect", "expand")
	s.set_setting("display/window/handheld/orientation", DisplayServer.SCREEN_SENSOR_LANDSCAPE)
	s.set_setting("display/window/energy_saving/keep_screen_on", true)

	# No PC, o mouse simula toque para testar os controles no editor
	s.set_setting("input_devices/pointing/emulate_touch_from_mouse", true)

	# Renderização para celular
	s.set_setting("rendering/renderer/rendering_method", "mobile")
	s.set_setting("rendering/renderer/rendering_method.mobile", "mobile")
	s.set_setting("rendering/rendering_device/fallback_to_opengl3", true)
	s.set_setting("rendering/textures/vram_compression/import_etc2_astc", true)
	s.set_setting("rendering/anti_aliasing/quality/msaa_3d", 0)
	# celular: sombras sem suavização cara, atlas menor, filtro anisotrópico 2x
	s.set_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality.mobile", 0)
	s.set_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality.mobile", 0)
	s.set_setting("rendering/lights_and_shadows/directional_shadow/size.mobile", 2048)
	s.set_setting("rendering/lights_and_shadows/positional_shadow/atlas_size.mobile", 1024)
	s.set_setting("rendering/textures/default_filters/anisotropic_filtering_level", 1)
	s.set_setting("rendering/anti_aliasing/quality/use_debanding", false)
	# Variáveis globais dos shaders:
	#  gfx_detail: 0 = terreno simples (celular fraco), 1 = médio, 2 = completo
	#  wind_gust: rajada do dragão (xyz = centro, w = força) e wind_gust_radius
	s.set_setting("shader_globals/gfx_detail", {"type": "float", "value": 1.0})
	s.set_setting("shader_globals/wind_gust", {"type": "vec4", "value": Vector4(0, -1000, 0, 0)})
	s.set_setting("shader_globals/wind_gust_radius", {"type": "float", "value": 20.0})
	s.set_setting("shader_globals/player_pos", {"type": "vec3", "value": Vector3.ZERO})
	# clima (WorldTime): chuva molhando o chão, neve descendo, vento forte, noite (janelas acesas)
	s.set_setting("shader_globals/wetness", {"type": "float", "value": 0.0})
	s.set_setting("shader_globals/snow_cover", {"type": "float", "value": 0.0})
	s.set_setting("shader_globals/weather_wind", {"type": "float", "value": 0.0})
	s.set_setting("shader_globals/night", {"type": "float", "value": 0.0})
	# direção e força do vento (capas, cabelos, roupa no varal, bandeiras)
	s.set_setting("shader_globals/wind_dir", {"type": "vec3", "value": Vector3(1, 0, 0)})
	s.set_setting("shader_globals/wind_strength", {"type": "float", "value": 0.15})
	# terra da neve: centro x, z e raio (igual a WorldGen.SNOW)
	s.set_setting("shader_globals/snowland", {"type": "vec4", "value": Vector4(-170.0, -985.0, 260.0, 0.0)})

	# Física
	s.set_setting("physics/3d/physics_engine", "Jolt Physics")
	s.set_setting("physics/common/physics_ticks_per_second", 60)
	s.set_setting("physics/common/physics_interpolation", true)

	# Camadas de física
	s.set_setting("layer_names/3d_physics/layer_1", "world")
	s.set_setting("layer_names/3d_physics/layer_2", "player")
	s.set_setting("layer_names/3d_physics/layer_8", "furniture")
	s.set_setting("layer_names/3d_physics/layer_3", "interactable")
	s.set_setting("layer_names/3d_physics/layer_4", "trigger")
	s.set_setting("layer_names/3d_physics/layer_5", "enemy")
	s.set_setting("layer_names/3d_physics/layer_6", "mount")

	# Ações (teclado para testar no PC; no celular os controles touch acionam as mesmas)
	_action("move_forward", [KEY_W, KEY_UP], 0.05)
	_action("move_back", [KEY_S, KEY_DOWN], 0.05)
	_action("move_left", [KEY_A, KEY_LEFT], 0.05)
	_action("move_right", [KEY_D, KEY_RIGHT], 0.05)
	_action("sprint", [KEY_SHIFT])
	_action("jump", [KEY_SPACE])
	_action("crouch", [KEY_C])
	_action("interact", [KEY_E])
	_action("interact_alt", [KEY_G])
	_action("aim", [KEY_Z])
	_action("block", [KEY_V])
	_action("dodge", [KEY_ALT])
	_action("lock_on", [KEY_T])
	_action("call_horse", [KEY_H])
	_action("dragon_flap", [KEY_SPACE])
	_action("dragon_land", [KEY_C])
	_action("dragon_roar", [KEY_R])
	_action("weapon_1", [KEY_1])
	_action("weapon_2", [KEY_2])
	_action("weapon_3", [KEY_3])
	_action("weapon_4", [KEY_4])
	_action("inventory", [KEY_TAB, KEY_I])
	_action("weapon", [KEY_Q])
	_action("attack", [KEY_F])
	_action("reload", [KEY_R])

	var err := s.save()
	print("configure_project: ", "OK" if err == OK else "ERRO %d" % err)
	quit(0 if err == OK else 1)


func _action(action_name: String, keys: Array, deadzone := 0.5) -> void:
	var events: Array = []
	for key in keys:
		var ev := InputEventKey.new()
		ev.device = -1  # qualquer teclado
		ev.physical_keycode = key
		events.append(ev)
	ProjectSettings.set_setting("input/" + action_name, {"deadzone": deadzone, "events": events})
