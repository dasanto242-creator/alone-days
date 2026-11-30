extends WorldEnvironment
## Efeitos de tela conforme o perfil gráfico: o brilho (glow) e o ajuste de cor custam passadas
## extras na tela inteira — no celular só no Alto.


func _ready() -> void:
	Events.quality_changed.connect(_apply)
	_apply(GameSettings.quality)


func _apply(level: int) -> void:
	if environment == null:
		return
	environment.glow_enabled = level == GameSettings.Quality.HIGH
	environment.adjustment_enabled = level >= GameSettings.Quality.MEDIUM
	environment.fog_aerial_perspective = 0.55 if level == GameSettings.Quality.HIGH else 0.0
