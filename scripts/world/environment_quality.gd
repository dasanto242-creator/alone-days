extends WorldEnvironment
## Efeitos de tela conforme o perfil gráfico: o brilho (glow) e o ajuste de cor custam passadas
## extras na tela inteira — no celular só no Alto.


## Luz estável: SEM adaptação automática do olho. Ela media o que estava na tela, então abaixar a
## câmera (mais chão, menos céu) mudava o brilho do mundo inteiro e cada baforada/clarão na frente
## da câmera fazia a imagem "pulsar" (04/12, reclamação do jogador). Agora o brilho só depende da
## luz do lugar: exposição fixa um pouco mais alta (o dia não fica escuro) e, dentro de casa, um
## reforço suave decidido pelo JOGO (entrou numa construção), nunca pelo enquadramento.
const DAY_EXPOSURE := 1.3
const INDOOR_BOOST := 1.45
const BOOST_SPEED := 0.8     # por segundo (entrar/sair leva ~0,6 s)

var _ca: CameraAttributesPractical
var _player: Node3D


func _ready() -> void:
	_ca = camera_attributes as CameraAttributesPractical
	if _ca == null:
		_ca = CameraAttributesPractical.new()
		camera_attributes = _ca
	_ca.auto_exposure_enabled = false
	_ca.exposure_multiplier = 1.0
	if environment:
		environment.tonemap_exposure = DAY_EXPOSURE
	Events.quality_changed.connect(_apply)
	_apply(GameSettings.quality)


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	var want := INDOOR_BOOST if bool(_player.get_meta("indoor", false)) else 1.0
	_ca.exposure_multiplier = move_toward(_ca.exposure_multiplier, want, delta * BOOST_SPEED)


func _apply(level: int) -> void:
	if environment == null:
		return
	environment.glow_enabled = level >= GameSettings.Quality.HIGH
	# contraste/saturação vão no mesmo passo do tonemap (quase de graça): ligados em todos os
	# perfis — sem eles o Baixo ficava acinzentado e "apagado" de dia
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.08
	environment.adjustment_saturation = 1.1
	environment.fog_aerial_perspective = 0.55 if level >= GameSettings.Quality.HIGH else 0.0
	# Alto/Ultra: o sol "acende" a névoa na direção dele (nascer e pôr do sol com brilho no ar)
	environment.fog_sun_scatter = [0.0, 0.08, 0.2, 0.28][level]
	# Ultra: brilho mais suave e espalhado (luz do sol na água e nas nuvens)
	if level >= GameSettings.Quality.ULTRA:
		environment.glow_bloom = 0.06
		environment.glow_intensity = 0.7
	else:
		environment.glow_bloom = 0.0
		environment.glow_intensity = 0.55
