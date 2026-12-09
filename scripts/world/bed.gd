class_name Bed
extends StaticBody3D
## Cama de verdade: o personagem anda até o lado dela, senta na beirada, sobe as pernas e deita
## (animação lie_down), escolhe quanto tempo dormir e levanta (get_up). Usada nos quartos da
## hospedaria (só com o quarto alugado) e nas casas dos moradores (eles dormem nela à noite).
## A origem é o centro da cama no chão; o comprimento é o eixo X, travesseiro no lado -X; a
## pessoa deita vindo do lado -Z (âncora), como em tools/character/life_anims.py.

const ANCHOR := Vector3(-0.05, 0.0, -0.6)

@export_range(0, 2) var tier := 1          # 0 simples, 1 comum, 2 luxo (qualidade do sono)
@export var room := -1                      # quarto da hospedaria (-1 = cama de casa)
@export var inn_path: NodePath
@export var owner_name := ""

var occupant: Node3D


func _ready() -> void:
	add_to_group("beds")
	collision_layer = 128 | 4   # móvel: quem vai deitar encosta nela; os outros esbarram


func anchor_transform() -> Transform3D:
	var b := global_basis.orthonormalized()
	# a pessoa fica de costas para a cama (a frente dela é o -Z da cama, para fora)
	return Transform3D(b, global_transform * ANCHOR)


func quality() -> float:
	return [0.35, 0.65, 1.0][clampi(tier, 0, 2)]


func _inn() -> InnService:
	return get_node_or_null(inn_path) as InnService


func can_use(actor: Node) -> bool:
	var prop := get_parent() as Property
	if prop:
		return prop.owned
	if room < 0:
		return owner_name.is_empty()   # cama de morador: não é sua
	var inn := _inn()
	return inn != null and inn.has_access(room)


func get_interaction_prompt() -> String:
	if occupant != null:
		return "Ocupada"
	if get_parent() is Property and not can_use(null):
		return "Cama (casa à venda)"
	if room >= 0 and not can_use(null):
		return "Cama (quarto não alugado)"
	if room < 0 and not owner_name.is_empty():
		return "Cama de " + owner_name
	return "Deitar"


func get_interaction_name() -> String:
	return ["Cama de palha", "Cama", "Cama de dossel"][clampi(tier, 0, 2)]


func interact(actor: Node) -> void:
	if occupant != null:
		return
	if not can_use(actor):
		if get_parent() is Property:
			Events.notify.emit("Essa cama só é sua depois de comprar a casa")
		else:
			Events.notify.emit("Alugue o quarto com o dono da hospedaria" if room >= 0 else "Essa cama não é sua")
		return
	if actor.has_method("lie_in_bed"):
		actor.lie_in_bed(self)
