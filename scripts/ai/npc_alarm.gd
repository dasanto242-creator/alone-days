class_name NpcAlarm
extends RefCounted
## Como um morador reage ao perigo (v0.9). Antes ele só fugia uns segundos; agora:
##
##   SUSTO      percebe (luta perto, bandido/lobo chegando, alguém correndo para ele de espada):
##              para o que fazia, leva um susto (startle), cara de medo e uma fala curta.
##   ABRIGO     se a casa (porta) está a menos de 70 m, corre para ela e se esconde lá dentro.
##   ENCOLHIDO  perigo colado (menos de 4,5 m) e ninguém para protegê-lo: agacha cobrindo a cabeça.
##   FUGA       sem casa por perto: corre para longe do perigo.
##   ALÍVIO     12 s sem perigo: sai de casa / levanta, solta o ar ("Ufa..."), sorriso fraco.
##   CURIOSO    às vezes vai olhar onde foi a confusão, comenta e volta à rotina.
## Criança sempre corre para casa; vendedor atrás do balcão se encolhe.
## Barato: só pensa junto com o morador (a cada ~0,5 s); escondido não anda nem anima.

enum State { NONE, SHELTER, HIDDEN, COWER, FLEE, RELIEF, CURIOUS }
const STATE_NAMES := ["normal", "abrigo", "escondido", "encolhido", "fuga", "alívio", "curioso"]
const CALM_S := 12.0

var v: Node3D                     ## o Villager
var state: int = State.NONE
var danger_pos := Vector3.INF
var speed := 3.4
var reactions := 0
var _last_danger_ms := -100000
var _t := 0.0
var _door := Vector3.INF
var _layer := 0


func _init(villager: Node3D) -> void:
	v = villager


func active() -> bool:
	return state != State.NONE


func hidden() -> bool:
	return state == State.HIDDEN


func calm_for() -> float:
	return (Time.get_ticks_msec() - _last_danger_ms) / 1000.0


## Algo perigoso em `at`. kind: "luta", "bandido", "lobo", "arma", "dragao".
func danger(at: Vector3, kind: String) -> void:
	_last_danger_ms = Time.get_ticks_msec()
	danger_pos = at
	if state in [State.SHELTER, State.HIDDEN, State.COWER, State.FLEE]:
		return
	reactions += 1
	var role: int = v.get("role")
	var d := v.global_position.distance_to(at)
	var anim: SurvivorAnimator = v.get("_anim")
	if anim:
		anim.set_pose(&"")
		anim.play_use(&"startle")
		if anim.face:
			anim.face.express(&"brows_up", 1.0, 1.4)
			anim.face.express(&"pain", 0.55, 1.2)
	var lines := {"luta": ["Briga! Briga!", "Meu Deus!", "Saiam da frente!"],
		"bandido": ["Bandidos!", "Corram, são bandidos!", "Socorro!"],
		"lobo": ["Lobo! Lobo!", "Cuidado, um lobo!"],
		"dragao": ["O dragão!", "Pra dentro, todo mundo!"],
		"arma": ["Socorro!", "Ele tá armado!"]}
	if randf() < 0.7:
		Speech.say(v, (lines.get(kind, ["Socorro!"]) as Array).pick_random(), 2.2)
	_door = _shelter_door()
	if role == 1:                                   # vendedor: encolhe atrás do balcão
		_enter(State.COWER)
	elif d < 4.5 and role != 4 and randf() < 0.6:   # perigo colado (criança corre)
		_enter(State.COWER)
	elif _door != Vector3.INF and _door.distance_to(v.global_position) < 70.0:
		_enter(State.SHELTER)
	else:
		_enter(State.FLEE)


func _enter(s: int) -> void:
	state = s
	_t = 0.0
	var anim: SurvivorAnimator = v.get("_anim")
	match s:
		State.COWER:
			if anim:
				anim.set_pose(&"cower")
		State.HIDDEN:
			v.visible = false
			_layer = int(v.get("collision_layer"))
			v.set("collision_layer", 0)
		_:
			if anim and anim.current_pose() == &"cower":
				anim.set_pose(&"")


func _shelter_door() -> Vector3:
	var hd: Vector3 = v.get("home_door")
	if hd != Vector3.INF:
		return hd
	var st: Node3D = v.get("settlement")
	if st and st.get("spots") is Dictionary:
		var homes: Variant = (st.get("spots") as Dictionary).get("homes")
		if homes is PackedVector3Array:
			var best := INF
			var door := Vector3.INF
			for h in homes as PackedVector3Array:
				var g := st.to_global(h)
				var d := g.distance_to(v.global_position)
				if d < best:
					best = d
					door = g
			return door
	return Vector3.INF


## Pensa junto com o morador.
func think() -> void:
	if state == State.NONE:
		return
	# entrou na rotina de casa (família) enquanto estava assustado: a casa já é o abrigo
	if v.has_method("_sheltered_home") and v.call("_sheltered_home"):
		if state == State.HIDDEN:
			v.visible = true
			v.set("collision_layer", _layer)
		if state == State.COWER:
			var a: SurvivorAnimator = v.get("_anim")
			if a and a.current_pose() == &"cower":
				a.set_pose(&"")
		state = State.NONE
		return
	var calm := calm_for() > CALM_S
	match state:
		State.HIDDEN, State.COWER, State.FLEE:
			if calm:
				_relief()
		State.SHELTER:
			if calm and _t > 3.0:
				_relief()


func _relief() -> void:
	if state == State.HIDDEN:
		v.visible = true
		v.set("collision_layer", _layer)
		v.global_position = _door + (v.global_position - _door).normalized() * 0.2
	_enter(State.RELIEF)
	var anim: SurvivorAnimator = v.get("_anim")
	if anim:
		anim.set_pose(&"")
		anim.play_use(&"relief")
		if anim.face:
			anim.face.express(&"smile", 0.45, 2.0)
	if randf() < 0.6:
		Speech.say(v, ["Ufa... passou.", "Graças aos céus.", "Que susto...", "Acabou?"].pick_random(), 2.4)


## Para onde andar (chamado no lugar da rotina enquanto dura). Devolve a direção.
func steer(delta: float) -> Vector3:
	_t += delta
	var pos := v.global_position
	match state:
		State.SHELTER:
			speed = 3.6
			var to := _door - pos
			to.y = 0.0
			if to.length() < 0.9:
				_enter(State.HIDDEN)
				return Vector3.ZERO
			if _t > 25.0:                  # não chegou (preso): encolhe onde está
				_enter(State.COWER)
				return Vector3.ZERO
			return to.normalized()
		State.FLEE:
			speed = 3.5
			var away := pos - danger_pos
			away.y = 0.0
			if away.length() > 35.0:
				return Vector3.ZERO
			return away.normalized() if away.length() > 0.1 else Vector3.FORWARD
		State.COWER, State.HIDDEN:
			speed = 0.0
			if state == State.COWER and _t > 7.0 and calm_for() > 4.0 and _door != Vector3.INF:
				_enter(State.SHELTER)       # deu uma brecha: corre para casa
			return Vector3.ZERO
		State.RELIEF:
			speed = 1.2
			if _t > 2.6:
				if danger_pos != Vector3.INF and randf() < 0.35 and danger_pos.distance_to(pos) < 40.0:
					_enter(State.CURIOUS)
				else:
					state = State.NONE
			return Vector3.ZERO
		State.CURIOUS:
			speed = 1.3
			var to := danger_pos - pos
			to.y = 0.0
			if to.length() > 3.0 and _t < 14.0:
				return to.normalized()
			var anim: SurvivorAnimator = v.get("_anim")
			if _t < 18.0:
				if anim and anim.face and int(_t * 2.0) % 4 == 0:
					anim.face.express(&"brows_up", 0.5, 0.5)
				if _t > 14.0 and _t - delta <= 14.0 or (to.length() <= 3.0 and not v.has_meta("commented")):
					v.set_meta("commented", true)
					Speech.say(v, ["Que confusão...", "Alguém se machucou?", "Olha só o estrago."].pick_random(), 2.4)
				return Vector3.ZERO
			v.remove_meta("commented")
			state = State.NONE
			return Vector3.ZERO
	return Vector3.ZERO


func state_name() -> String:
	return STATE_NAMES[state]
