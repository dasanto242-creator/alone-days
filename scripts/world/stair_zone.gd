class_name StairZone
extends Node3D
## Marca uma escada de verdade (v0.7). As escadas do jogo sobem por uma rampa invisível (a
## cápsula não trava nas quinas); esta zona diz ONDE ficam os degraus: o jogador usa as
## animações de escada e o FootPlanter põe cada pé em cima do degrau certo (e não na rampa).
##
## Referencial: origem no chão, no começo do primeiro degrau, no meio da largura; +Z local =
## sentido de SUBIR; X = largura. Degrau k (0..steps-1) vai de z = k*run a (k+1)*run e tem o topo
## em (k+1)*rise. Antes do primeiro: chão (0). Depois do último: patamar (steps*rise).

@export var rise := 0.18
@export var run := 0.28
@export var steps := 10
@export var width := 1.1

static var _all: Array[StairZone] = []


func _enter_tree() -> void:
	add_to_group("stair_zones")
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


## Altura do topo do degrau sob o ponto (global), ou NAN se o ponto está fora da escada.
func step_top(p: Vector3) -> float:
	var l := global_transform.affine_inverse() * p
	if absf(l.x) > width * 0.5 + 0.15 or l.z < -0.4 or l.z > steps * run + 0.4:
		return NAN
	var top := 0.0
	if l.z >= steps * run:
		top = steps * rise
	elif l.z >= 0.0:
		top = (floorf(l.z / run) + 1.0) * rise
	if absf(l.y - top) > 0.6:
		return NAN
	return global_position.y + top


## Dentro da escada (com folga na entrada e na saída)?
func contains(p: Vector3) -> bool:
	var l := global_transform.affine_inverse() * p
	if absf(l.x) > width * 0.5 + 0.1 or l.z < -0.15 or l.z > steps * run + 0.1:
		return false
	var ramp := clampf(l.z / maxf(steps * run, 0.01), 0.0, 1.0) * steps * rise
	return absf(l.y - ramp) < 0.7


## Sentido de subir (no chão, global).
func up_dir() -> Vector3:
	var d := global_basis.z
	d.y = 0.0
	return d.normalized()


## Zona onde o ponto está (ou null).
static func at(p: Vector3) -> StairZone:
	for z in _all:
		if is_instance_valid(z) and z.global_position.distance_squared_to(p) < 900.0 and z.contains(p):
			return z
	return null
