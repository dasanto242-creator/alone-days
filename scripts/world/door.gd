class_name Door
extends AnimatableBody3D
## Porta que abre e fecha ao interagir. A origem do corpo é a dobradiça: ele gira em torno dela
## (girar o próprio corpo mantém a colisão sincronizada com o visual).
## Contrato de objetos interativos (usado pelo PlayerController):
##   get_interaction_prompt() -> String   e   interact(actor: Node) -> void

@export var open_angle_degrees := 100.0
@export var duration := 0.45
## Porta de quarto da hospedaria: só abre com o quarto alugado (InnService).
@export var inn_path: NodePath
@export var room := -1
## Porta de casa à venda (Property): trancada até o jogador comprar.
@export var property_path: NodePath

var is_open := false
var _tween: Tween


func get_interaction_prompt() -> String:
	return "Fechar" if is_open else "Abrir"


func get_interaction_name() -> String:
	return "Porta"


func is_locked_for(actor: Node) -> bool:
	if not property_path.is_empty():
		var prop := get_node_or_null(property_path) as Property
		return prop != null and not prop.owned and actor is PlayerController
	if room < 0 or not (actor is PlayerController):
		return false
	var inn := get_node_or_null(inn_path) as InnService
	return inn != null and not inn.has_access(room)


func interact(actor: Node) -> void:
	if not is_open and is_locked_for(actor):
		Sfx.play_3d(&"door", global_position + Vector3.UP * 1.2, -12.0, 0.05)
		if not property_path.is_empty():
			Events.notify.emit("Trancada. A casa está à venda — veja a placa na frente.")
		else:
			Events.notify.emit("Trancada. Alugue o quarto com o dono da hospedaria.")
		return
	is_open = not is_open
	# o jogador empurra/puxa a porta com a mão (a porta começa a girar junto com o gesto)
	var delay := 0.0
	if actor is PlayerController:
		var p := actor as PlayerController
		if not p.is_busy() and p.vehicle == null:
			var to := global_position - p.global_position
			to.y = 0.0
			if to.length() > 0.2:
				p.face_dir(to.normalized())
			var len := p.animator().play_use(&"push_door")
			if len > 0.0:
				p.set("_busy", len * 0.6)
				delay = 0.2
	Sfx.play_3d(&"door", global_position + Vector3.UP * 1.2)
	var direction := 1.0
	if is_open and actor is Node3D:
		# Abre para o lado oposto ao jogador, para não bloquear a passagem.
		var local := to_local((actor as Node3D).global_position)
		direction = 1.0 if local.z > 0.0 else -1.0
	var target := deg_to_rad(open_angle_degrees * direction) if is_open else 0.0
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if delay > 0.0:
		_tween.tween_interval(delay)
	_tween.tween_property(self, "rotation:y", target, duration)
