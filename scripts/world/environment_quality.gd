extends WorldEnvironment
## Efeitos de tela conforme o perfil gráfico: o brilho (glow) e o ajuste de cor custam passadas
## extras na tela inteira — no celular só no Alto.


## Adaptação do olho (exposição automática) bem contida. Sem ela, ao olhar para baixo o céu e a
## distância clara saem da tela e a imagem toda caía ~40% de brilho (nada na iluminação mudava,
## só o que estava enquadrado). Calibrada para a câmera normal (-14°) ficar IDÊNTICA a antes;
## olhando o chão ela compensa devagar, como o olho. Medido com tools/light_probe.
## 04/12: o dia estava escuro (o alvo 0,15 puxava a rua para baixo, até -20%) e dentro de casa
## a compensação era curta. Alvo 0,3, nunca escurece a rua (mín. 100) e clareia até +80% em
## lugar fechado; mais lenta, para não "pulsar" ao virar a câmera (tools/interior_probe ae).
const AE_SCALE := 0.3
const AE_MIN_SENS := 100.0
const AE_MAX_SENS := 180.0
const AE_SPEED := 0.7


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
