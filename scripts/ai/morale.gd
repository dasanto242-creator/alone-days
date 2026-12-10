class_name Morale
extends RefCounted
## Coragem e medo de um inimigo (v0.9). Cada bandido nasce com um temperamento e uma bravura:
##   covarde   (bravura 0,05–0,3)  foge cedo, se rende fácil
##   comum     (0,35–0,65)         luta enquanto tem chance, foge quando fica sozinho e ferido
##   veterano  (0,7–0,95)          aguenta muito; ferido fica cauteloso; quase nunca se rende
##   fanático  (chefes, monstros, guardiões de masmorra) nunca foge nem se rende
##
## A coragem (0..1) é recalculada a cada meio segundo a partir de:
##   + bravura, + aliados lutando por perto (até 3), + encurralado (luta com desespero)
##   − ferimentos, − medo (sobe quando vê aliados caindo, mais perto = mais medo; desce devagar),
##   − força do jogador (vida cheia, armadura, quantos já derrubou nesta luta)
## e vira um "modo":
##   FIGHT      luta normal
##   CAUTIOUS   mantém distância, defende mais, ataca menos; chama ajuda uma vez
##   FLEE       corre para longe (e se reagrupa quando ninguém segue)
##   SURRENDER  larga a arma, ajoelha com as mãos para cima (o jogador decide)
##   DESPERATE  fugindo e alcançado sem saída: luta com fúria (ataca mais, não defende)
## Com folga para não ficar trocando de modo a cada instante.

enum Mode { FIGHT, CAUTIOUS, FLEE, SURRENDER, DESPERATE }
const MODE_NAMES := ["luta", "cauteloso", "fuga", "rendido", "desesperado"]

var b: Node3D
var temperament := "comum"
var bravery := 0.5
var courage := 1.0
var fear := 0.0
var mode: int = Mode.FIGHT
var called_help := false
var cornered := false
## poupado pelo jogador: só quer ir embora (não volta a lutar)
var locked := false
var _t := 0.0
var _mode_t := 0.0
## desliga o sistema (testes automáticos antigos esperam o bandido lutar até o fim)
static var enabled := true
## quantos o jogador derrubou nesta luta (todos os bandidos veem a mesma conta, zera com o tempo)
static var _kills := 0
static var _kills_ms := 0


func _init(owner: Node3D) -> void:
	b = owner
	var fanatic := owner.has_meta("boss") or owner.has_meta("monster") or owner.has_meta("dungeon_foe")
	if fanatic:
		temperament = "fanático"
		bravery = 1.0
		return
	var skill: float = owner.get("skill")
	var r := randf()
	if owner.has_meta("coward") or r < 0.22:
		temperament = "covarde"
		bravery = randf_range(0.05, 0.3)
	elif r < 0.75 - skill * 0.25:
		temperament = "comum"
		bravery = randf_range(0.35, 0.65)
	else:
		temperament = "veterano"
		bravery = randf_range(0.7, 0.95)


func fanatic() -> bool:
	return temperament == "fanático"


static func player_kill() -> void:
	if Time.get_ticks_msec() - _kills_ms > 90000:
		_kills = 0
	_kills += 1
	_kills_ms = Time.get_ticks_msec()


## Viu um aliado cair a `dist` metros.
func ally_down(dist: float) -> void:
	if fanatic():
		return
	fear = minf(fear + clampf(1.0 - dist / 35.0, 0.25, 1.0) * (0.45 - bravery * 0.25), 1.0)


func allies_near(radius := 20.0) -> int:
	var n := 0
	for o in b.get_tree().get_nodes_in_group("bandits"):
		if o == b or not is_instance_valid(o) or o.is_dead():
			continue
		var m: Morale = o.get("morale")
		if m and m.mode in [Mode.FLEE, Mode.SURRENDER]:
			continue
		if (o as Node3D).global_position.distance_to(b.global_position) < radius and float(o.get("awareness")) >= 1.0:
			n += 1
	return n


## Força do jogador como os bandidos enxergam (0..1).
func player_threat(p: PlayerController) -> float:
	var hp := p.stats.health / SurvivalStats.MAX
	var armor := clampf(float(p.call("armor_value")) / 40.0, 0.0, 1.0) if p.has_method("armor_value") else 0.0
	if Time.get_ticks_msec() - _kills_ms > 90000:
		_kills = 0
	return clampf(hp * 0.45 + armor * 0.25 + minf(_kills, 4) * 0.12, 0.0, 1.0)


## Recalcula (chamar a cada quadro com delta; faz a conta a cada 0,5 s). Devolve true se mudou.
func update(delta: float, p: PlayerController, dist: float) -> bool:
	_mode_t += delta
	fear = maxf(fear - delta * (0.02 + bravery * 0.03), 0.0)
	_t -= delta
	if _t > 0.0 or fanatic() or not enabled or locked:
		return false
	_t = 0.5
	var hp := float(b.get("health")) / maxf(float(b.get("max_health")), 1.0)
	var allies := allies_near()
	courage = bravery * 0.55 + 0.3 + minf(allies, 3) * 0.12 - (1.0 - hp) * (0.75 - bravery * 0.35) - fear * 0.6 \
		- player_threat(p) * 0.25
	if temperament == "veterano":
		courage = maxf(courage, 0.32 if hp > 0.25 else courage)
	courage = clampf(courage, 0.0, 1.0)
	var want := mode
	match mode:
		Mode.FIGHT:
			if courage < 0.12 and hp < 0.4:
				want = Mode.SURRENDER if _would_surrender(allies, dist) else Mode.FLEE
			elif courage < 0.24:
				want = Mode.FLEE
			elif courage < 0.4:
				want = Mode.CAUTIOUS
		Mode.CAUTIOUS:
			if courage < 0.12 and hp < 0.4:
				want = Mode.SURRENDER if _would_surrender(allies, dist) else Mode.FLEE
			elif courage < 0.22:
				want = Mode.FLEE
			elif courage > 0.5:
				want = Mode.FIGHT
		Mode.FLEE:
			if cornered:
				want = Mode.DESPERATE
			elif courage > 0.5 and allies >= 1:
				want = Mode.CAUTIOUS          # reagrupou com os outros: volta
		Mode.DESPERATE:
			if dist > 12.0 and _mode_t > 6.0:
				want = Mode.FLEE
		Mode.SURRENDER:
			pass
	if want != mode:
		mode = want
		_mode_t = 0.0
		return true
	return false


func _would_surrender(allies: int, dist: float) -> bool:
	if temperament == "veterano":
		return randf() < 0.1
	return allies == 0 and dist < 9.0 and randf() < (0.75 if temperament == "covarde" else 0.45)


func mode_name() -> String:
	return MODE_NAMES[mode]
