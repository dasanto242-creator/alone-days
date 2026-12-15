class_name SunLight
extends DirectionalLight3D
## Sol da cena. Ajusta as sombras conforme o perfil gráfico:
## Baixo = sombras só bem perto · Médio = 1 divisão, 28 m · Alto = 2 divisões, 50 m.


func _ready() -> void:
	Events.quality_changed.connect(_apply)
	_apply(GameSettings.quality)


func _apply(level: int) -> void:
	# Baixo: sombra só perto (personagens, casa), sem divisões e atlas pequeno;
	# Médio: 28 m; Alto: 2 divisões até 50 m.
	shadow_enabled = true
	match level:
		GameSettings.Quality.LOW:
			directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			directional_shadow_max_distance = 16.0
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
		GameSettings.Quality.MEDIUM:
			directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			directional_shadow_max_distance = 28.0
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
		GameSettings.Quality.HIGH:
			directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			directional_shadow_max_distance = 50.0
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
		_:
			# Ultra: 4 divisões até 90 m (árvores do outro lado do rio também fazem sombra)
			directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			directional_shadow_max_distance = 90.0
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
