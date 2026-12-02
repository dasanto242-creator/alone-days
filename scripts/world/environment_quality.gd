extends WorldEnvironment
## Efeitos de tela conforme o perfil gráfico: o brilho (glow) e o ajuste de cor custam passadas
## extras na tela inteira — no celular só no Alto.


## Adaptação do olho (exposição automática) bem contida. Sem ela, ao olhar para baixo o céu e a
## distância clara saem da tela e a imagem toda caía ~40% de brilho (nada na iluminação mudava,
## só o que estava enquadrado). Calibrada para a câmera normal (-14°) ficar IDÊNTICA a antes;
## olhando o chão ela compensa até +30% devagar, como o olho. Medido com tools/light_probe.
const AE_SCALE := 0.15
const AE_MIN_SENS := 80.0
const AE_MAX_SENS := 130.0
const AE_SPEED := 1.2


func _ready() -> void:
	if camera_attributes == null:
		var ca := CameraAttributesPractical.new()
		ca.auto_exposure_enabled = true
		ca.auto_exposure_scale = AE_SCALE
		ca.auto_exposure_min_sensitivity = AE_MIN_SENS
		ca.auto_exposure_max_sensitivity = AE_MAX_SENS
		ca.auto_exposure_speed = AE_SPEED
		camera_attributes = ca
	Events.quality_changed.connect(_apply)
	_apply(GameSettings.quality)


func _apply(level: int) -> void:
	if environment == null:
		return
	environment.glow_enabled = level == GameSettings.Quality.HIGH
	environment.adjustment_enabled = level >= GameSettings.Quality.MEDIUM
	environment.fog_aerial_perspective = 0.55 if level == GameSettings.Quality.HIGH else 0.0
