class_name Animal
extends CharacterBody3D
## Bicho do mato (cervo, lobo ou javali), com o mesmo esqueleto/animações do cavalo (idle, graze,
## walk, trot, canter, gallop, rear) em outra escala.
## Cervo: pasta em grupo (com filhotes que seguem a mãe), levanta a cabeça quando ouve algo e foge
##   a galope do jogador (mais longe se ele estiver correndo, mais perto se agachado) e dos lobos;
##   de tempos em tempos vai beber água; na tempestade procura abrigo junto às árvores; descansa
##   com a cabeça baixa; a mãe fica entre o perigo e o filhote antes de fugir.
## Lobo: anda em matilha; caça cervos e javalis (persegue, derruba e fica comendo); ataca o jogador
##   de noite ou quando chega perto demais; foge ferido. Uiva de noite. Ouve barulho e vai ver.
## Javali: fuça o chão em vara (com leitões); assustado foge, mas encurralado, ferido ou com os
##   leitões por perto INVESTE (carga em linha reta, presada que derruba).
## Lendários (raros, em lugares certos, sem marca no mapa): Cervo Branco das neves de Alvaneve,
##   Presa-de-Ferro no Brejo Velho, Lobo Ancião nas montanhas à noite. Mais vida, mais ariscos,
##   rastros enormes e troféus únicos.
## Deixa rastro: pegadas a cada passo largo, sangue quando ferido, pelo no mato.
## Morto: "Esfolar" (ajoelhado, faca) dá carne, pele, ossos e troféus (galhada, presas).

enum S { IDLE, GRAZE, WANDER, ALERT, FLEE, HUNT, ATTACK, EAT, DEAD, DRINK, REST, CHARGE, TRAPPED, SHELTER }

const LEGENDS := {
	"white_stag": {"name": "Cervo Branco", "species": "deer", "health": 260.0, "scale": 1.45, "tint": Color(2.6, 2.6, 2.7)},
	"iron_tusk": {"name": "Presa-de-Ferro", "species": "boar", "health": 420.0, "scale": 1.6, "tint": Color(0.55, 0.5, 0.48), "damage": 30.0},
	"elder_wolf": {"name": "Lobo Ancião", "species": "wolf", "health": 380.0, "scale": 1.7, "tint": Color(0.3, 0.29, 0.3), "damage": 28.0},
}

@export_enum("deer", "wolf", "boar") var species := "deer"
@export var max_health := 60.0
@export var damage := 11.0
@export var rare := false          # lobo branco (maior, mais forte)
## Filhote: segue a mãe (mother), menor; não é o alvo do caçador de troféus.
@export var young := false
## "" ou um dos LEGENDS.
@export var legend := ""

var health := 60.0
var state := S.IDLE
var herd: Array = []               # outros do grupo
var home := Vector3.ZERO
var duel: Node3D                   # guarda lutando com ele
var mother: Animal
var _t := 0.0
var _target := Vector3.ZERO
var _prey: Animal
var _threat: Node3D
var _player: PlayerController
var _anim: AnimationPlayer
var _visual: Node3D
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _think := 0.0
var _bite_t := 0.0
var _speed := 0.0
var _asleep := false
var _skinned := false
var _howl_t := 0.0
var _thirst := 0.0
var _water := Vector3.INF
var _bleed := 0.0                  # segundos sangrando (flecha de caça abre ferida)
var _last_mark := Vector3.INF
var _trap: Node3D
var _charge_dir := Vector3.ZERO
var _charge_hit := false
var _hear := 1.0                   # multiplicador de audição (lendários ouvem muito mais)


func _ready() -> void:
	add_to_group("animals")
	add_to_group({"wolf": "wolves", "boar": "boars"}.get(species, "deer"))
	if not young:
		add_to_group("enemies")
	collision_layer = 16
	collision_mask = 1
	if legend != "":
		var L: Dictionary = LEGENDS[legend]
		max_health = L.health
		damage = L.get("damage", damage)
		_hear = 2.2
		add_to_group("legends")
	health = max_health
	home = global_position
	_visual = $Visual
	_anim = _visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for g in _visual.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if species != "deer" or young \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_set_state(S.GRAZE if species != "wolf" else S.WANDER)
	_howl_t = randf_range(10.0, 60.0)
	_thirst = randf_range(90.0, 260.0)
	if rare:
		_tint(Color(2.2, 2.2, 2.3))
	if legend != "":
		_tint(LEGENDS[legend].tint)
		_visual.scale = Vector3.ONE * float(LEGENDS[legend].scale)
		_tag_name()
	if young:
		_visual.scale = Vector3.ONE * 0.55
		max_health *= 0.4
		health = max_health
	Events.noise_emitted.connect(_on_noise)


func _tint(c: Color) -> void:
	for mi in _visual.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var base := m.get_active_material(i) as StandardMaterial3D
			if base:
				var mat := base.duplicate() as StandardMaterial3D
				if c.r > 2.0:
					# pelagem branca (albino/lendário): tira a cor da textura, fica só o relevo do pelo
					mat.albedo_texture = null
					mat.albedo_color = Color(0.86, 0.85, 0.8) if mat.albedo_color.v > 0.4 else Color(0.5, 0.48, 0.45)
				else:
					mat.albedo_color = c
				m.set_surface_override_material(i, mat)


## Lendário: olhos que brilham de leve no escuro (identidade própria).
func _tag_name() -> void:
	var eye := OmniLight3D.new()
	eye.light_color = Color(1.0, 0.85, 0.5) if legend == "white_stag" else Color(1.0, 0.25, 0.1)
	eye.light_energy = 0.4
	eye.omni_range = 1.2
	eye.position = Vector3(0, 1.4, 0.9) * (_visual.scale.y if _visual else 1.0)
	eye.shadow_enabled = false
	add_child(eye)


func display_name() -> String:
	if legend != "":
		return LEGENDS[legend].name
	if rare:
		return "Lobo branco"
	var n: String = {"deer": "Cervo", "wolf": "Lobo", "boar": "Javali"}[species]
	if young:
		n = {"deer": "Filhote de cervo", "wolf": "Filhote de lobo", "boar": "Leitão"}[species]
	return n


func is_dead() -> bool:
	return state == S.DEAD


func _play(anim: String, speed := 1.0) -> void:
	if _anim == null:
		return
	var name := anim
	if not _anim.has_animation(name):
		for a in _anim.get_animation_list():
			if String(a).ends_with(anim):
				name = a
				break
	if _anim.current_animation != name:
		_anim.play(name, 0.25)
	_anim.speed_scale = speed


func _set_state(s: S) -> void:
	state = s
	_t = 0.0


var _lod_every := 1       # passos de física por atualização (longe do jogador: menos)
var _lod_i := randi() % 6
var _lod_acc := 0.0
var _lod_k := 1.0


func _physics_process(delta: float) -> void:
	# longe e calmo: pensa e anda a cada 2-3 passos com o tempo somado (os terrenos de caça
	# juntam muitos bichos; cada um a 60 passos/s pesava no celular e dava engasgos)
	_lod_i += 1
	if _lod_every > 1 and _lod_i % _lod_every != 0:
		_lod_acc += delta
		return
	_lod_k = (delta + _lod_acc) / maxf(delta, 0.0001)
	delta += _lod_acc
	_lod_acc = 0.0
	Prof.begin(&"animal")
	_physics_process_impl(delta)
	Prof.end(&"animal")


## move_and_slide com o tempo somado dos passos pulados.
func _slide() -> void:
	if _lod_k <= 1.01:
		move_and_slide()
		return
	var v := velocity
	velocity = v * _lod_k
	move_and_slide()
	velocity = velocity / _lod_k


func _physics_process_impl(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as PlayerController
		if _player == null:
			return
	if state == S.DEAD:
		if not is_on_floor():
			velocity = Vector3(0, velocity.y - _gravity * delta, 0)
			_slide()
		return
	var to_p := _player.global_position - global_position
	var dist := Vector2(to_p.x, to_p.z).length()
	var busy := state in [S.HUNT, S.CHARGE, S.ATTACK, S.FLEE, S.TRAPPED] or _bleed > 0.0
	_lod_every = 1 if (dist < 38.0 or busy) else (2 if dist < 65.0 else 3)
	var asleep := dist > 95.0 and state not in [S.HUNT, S.CHARGE]
	if asleep != _asleep:
		_asleep = asleep
		if _anim:
			_anim.active = not asleep
		_visual.visible = not asleep or dist < 160.0
	if asleep:
		return
	_t += delta
	_think -= delta
	_thirst -= delta
	if _bleed > 0.0:
		_bleed -= delta
		health -= delta * 1.2
		if health <= 0.0:
			die("player")
			return
	if _think <= 0.0:
		_think = 0.3
		match species:
			"deer":
				_deer_think(dist)
			"boar":
				_boar_think(dist)
			_:
				_wolf_think(dist, delta)
		_needs_think()
	var desired := Vector3.ZERO
	var spd := 0.0
	match state:
		S.IDLE:
			_play("idle")
			if _t > randf_range(3.0, 7.0):
				_set_state(S.GRAZE if species != "wolf" else S.WANDER)
		S.GRAZE:
			_play("graze", 1.3 if species == "boar" else 1.0)
			if _t > randf_range(6.0, 14.0):
				_target = home + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(3.0, 14.0)
				if young and is_instance_valid(mother):
					_target = mother.global_position + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
				_set_state(S.WANDER)
		S.REST:
			# descansando: cabeça baixa, quase parado (ruminando)
			_play("graze", 0.15)
			if _t > randf_range(20.0, 40.0):
				_set_state(S.GRAZE if species != "wolf" else S.WANDER)
		S.WANDER:
			var tt := _target - global_position
			tt.y = 0.0
			if tt.length() < 1.0 or _t > 14.0:
				if species == "wolf":
					_target = home + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(5.0, 25.0)
					_t = 0.0
				else:
					var r := randf()
					_set_state(S.GRAZE if r < 0.6 else (S.REST if r < 0.75 else S.IDLE))
			else:
				desired = tt.normalized()
				spd = 1.2 if species != "wolf" else 2.0
		S.DRINK:
			if _water == Vector3.INF:
				_set_state(S.IDLE)
			else:
				var tt := _water - global_position
				tt.y = 0.0
				if tt.length() > 1.2 and _t < 40.0:
					desired = tt.normalized()
					spd = 1.4
				else:
					_play("graze", 0.7)
					if _t > 52.0 or (tt.length() <= 1.2 and _t > 12.0 and randf() < 0.01):
						_thirst = randf_range(200.0, 400.0)
						home = global_position
						_set_state(S.IDLE)
		S.SHELTER:
			var tt := _target - global_position
			tt.y = 0.0
			if tt.length() > 2.0:
				desired = tt.normalized()
				spd = 2.6
			else:
				_play("idle", 0.6)
				if WorldTime.instance == null or WorldTime.instance.weather != WorldTime.W.STORM:
					home = global_position
					_set_state(S.IDLE)
		S.ALERT:
			_play("idle", 1.4)
			if _threat:
				_face(_threat.global_position - global_position, delta, 6.0)
			# mãe com filhote: fica um pouco mais, entre o perigo e o filhote
			if _t > (2.2 if _has_young() else 1.0):
				_set_state(S.FLEE)
		S.FLEE:
			var away := global_position - (_threat.global_position if is_instance_valid(_threat) else global_position - Vector3.FORWARD)
			away.y = 0.0
			desired = (away.normalized() + _herd_pull() * 0.3).normalized()
			spd = (9.5 if species == "deer" else 8.0) * (1.15 if legend != "" else 1.0)
			if young:
				spd *= 0.85
			if _t > (9.0 if species == "deer" else 6.0) * (2.0 if legend != "" else 1.0):
				home = global_position
				_set_state(S.IDLE)
		S.HUNT:
			if not is_instance_valid(_prey) or (_prey.is_dead() and _prey.global_position.distance_to(global_position) < 2.0):
				_set_state(S.EAT if is_instance_valid(_prey) else S.WANDER)
			else:
				var tt := _prey.global_position - global_position
				tt.y = 0.0
				desired = tt.normalized()
				spd = 9.0
				if tt.length() < 1.8 and not _prey.is_dead():
					if _prey.species == "boar" and not _prey.young and randf() < 0.4:
						_prey._threat = self
						_prey._set_state(S.CHARGE)
					else:
						_prey.die("wolf")
		S.EAT:
			_play("graze", 1.6)
			if _t > 25.0:
				_set_state(S.WANDER)
		S.ATTACK:
			var foe: Node3D = duel if is_instance_valid(duel) else _player
			var tt := foe.global_position - global_position
			tt.y = 0.0
			var d := tt.length()
			_bite_t -= delta
			if d > 1.7:
				desired = tt.normalized()
				spd = 8.0 if d > 5.0 else 3.5
			else:
				_face(tt, delta, 8.0)
				if _bite_t <= 0.0:
					_bite_t = randf_range(1.1, 1.6) * (0.8 if legend != "" else 1.0)
					_play("rear", 2.2)
					get_tree().create_timer(0.3, false).timeout.connect(_bite.bind(foe))
			if foe == _player and (_player.stats.is_dead or dist > 40.0):
				_set_state(S.WANDER)
		S.CHARGE:
			# javali: abaixa a cabeça, corre em linha reta; passa direto se errar e vira de novo
			var foe2: Node3D = _threat if is_instance_valid(_threat) else _player
			var tt2 := foe2.global_position - global_position
			tt2.y = 0.0
			if _t < 0.6:
				_play("idle", 2.0)
				_face(tt2, delta, 10.0)
				_charge_dir = tt2.normalized()
				_charge_hit = false
			else:
				desired = _charge_dir
				spd = 11.0 if legend != "" else 9.0
				if not _charge_hit and tt2.length() < 1.6:
					_charge_hit = true
					_gore(foe2)
				if _t > 2.4:
					# depois da carga: se o perigo continua perto, carrega de novo; senão foge
					if tt2.length() < 14.0 and (health < max_health or _has_young() or legend != "") and randf() < 0.7:
						_set_state(S.CHARGE)
					else:
						_set_state(S.FLEE)
		S.TRAPPED:
			# preso no laço: se debate (empina), não sai do lugar
			_play("rear", 1.6)
			if not is_instance_valid(_trap) or _t > 45.0:
				if is_instance_valid(_trap):
					_trap.call("release")
				_trap = null
				_set_state(S.FLEE)
	# movimento e animação de andadura
	_speed = lerpf(_speed, spd, 1.0 - exp(-5.0 * delta))
	var hv := desired * _speed
	velocity.x = hv.x
	velocity.z = hv.z
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = -0.5
	_slide()
	if desired != Vector3.ZERO:
		_face(desired, delta, 5.0)
		var k: float = float({"deer": 0.62, "wolf": 0.46, "boar": 0.5}[species]) * (_visual.scale.y if legend != "" or young else 1.0)
		if _speed > 6.0:
			_play("gallop", _speed / (12.0 * k))
		elif _speed > 2.6:
			_play("trot", _speed / (3.6 * k))
		elif _speed > 0.2:
			_play("walk", _speed / (1.7 * k))
		_marks()
	elif state in [S.WANDER, S.FLEE, S.HUNT] and _anim and _anim.current_animation.ends_with("walk"):
		_play("idle")


## Pegadas (a cada passo largo), sangue (ferido) e às vezes pelo no mato.
func _marks() -> void:
	var tr := Tracks.instance
	if tr == null or young:
		return
	var p := global_position
	if _last_mark != Vector3.INF and p.distance_squared_to(_last_mark) < 2.6:
		return
	_last_mark = p
	var what := legend if legend != "" else species
	var hurt := health < max_health * 0.8
	var kind := "giant" if legend != "" else Tracks.kind_for(species)
	if StillWater.depth_at(p.x, p.z) <= 0.0:
		tr.add(kind, p, rotation.y + PI, get_instance_id(), what, hurt)
	if hurt or _bleed > 0.0:
		tr.add("blood", p + Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2)), randf() * TAU, get_instance_id(), what, true)
	if randf() < 0.04:
		tr.add("fur", p + global_basis.x * randf_range(-0.5, 0.5), randf() * TAU, get_instance_id(), what, hurt)


func _face(dir: Vector3, delta: float, rate: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	# o modelo (esqueleto do cavalo) olha para -Z: é o -Z que aponta para onde ele vai
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-rate * delta))


func _herd_pull() -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for o in herd:
		if is_instance_valid(o) and o != self and not (o as Animal).is_dead():
			c += (o as Node3D).global_position
			n += 1
	if n == 0:
		return Vector3.ZERO
	var v := c / n - global_position
	v.y = 0.0
	return v.normalized()


func _has_young() -> bool:
	for o in herd:
		if is_instance_valid(o) and (o as Animal).young and (o as Animal).mother == self and not (o as Animal).is_dead():
			return true
	return false


## Sede, chuva forte: vida própria quando nada ameaça.
func _needs_think() -> void:
	if state not in [S.IDLE, S.GRAZE, S.WANDER, S.REST]:
		return
	var wt := WorldTime.instance
	if species != "wolf" and wt and wt.weather == WorldTime.W.STORM and state != S.SHELTER:
		# tempestade: procura abrigo (mata fechada / encosta) e fica quieto
		_target = _shelter_spot()
		_set_state(S.SHELTER)
		for o in herd:
			if is_instance_valid(o) and o != self and (o as Animal).state in [S.IDLE, S.GRAZE, S.WANDER, S.REST]:
				(o as Animal)._target = _target + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
				(o as Animal)._set_state(S.SHELTER)
		return
	if _thirst <= 0.0 and not young:
		_water = _find_water()
		if _water == Vector3.INF:
			_thirst = 300.0
			return
		_set_state(S.DRINK)
		for o in herd:
			if is_instance_valid(o) and o != self and (o as Animal).state in [S.IDLE, S.GRAZE, S.WANDER, S.REST]:
				(o as Animal)._water = _water + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5))
				(o as Animal)._thirst = 0.0
				(o as Animal)._set_state(S.DRINK)
	# filhote: não se afasta da mãe
	if young and is_instance_valid(mother) and state == S.GRAZE and mother.global_position.distance_to(global_position) > 5.0:
		_target = mother.global_position + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
		_set_state(S.WANDER)


## Água por perto (lago, poça, rio): procura num anel em volta.
func _find_water() -> Vector3:
	var river := get_tree().get_first_node_in_group("river") as River
	for r: float in [25.0, 50.0, 80.0]:
		for k in 10:
			var a := k * TAU / 10.0 + randf() * 0.3
			var p := global_position + Vector3(cos(a), 0, sin(a)) * r
			var wet := StillWater.depth_at(p.x, p.z) > 0.0
			if not wet and river:
				var s := river.sample_at(p.x)
				wet = absf(p.z - s.y) < s.w
			if wet:
				# para na margem (um passo antes da água)
				var shore: Vector3 = p.lerp(global_position, 0.08)
				return shore
	return Vector3.INF


func _shelter_spot() -> Vector3:
	# mais alto e longe da estrada (encosta, mata): 30-60 m na direção que sobe
	var best := global_position
	var bh := -INF
	for k in 8:
		var a := k * TAU / 8.0
		var p := global_position + Vector3(cos(a), 0, sin(a)) * 40.0
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 200.0, p + Vector3.DOWN * 200.0, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and (hit.position as Vector3).y > bh and StillWater.depth_at(p.x, p.z) <= 0.0:
			bh = (hit.position as Vector3).y
			best = hit.position
	return best


## Barulho (passos correndo, tiro, golpe, árvore caindo): cervo escuta e foge; lobo vai ver.
func _on_noise(at: Vector3, radius: float, source: Node) -> void:
	if state in [S.DEAD, S.TRAPPED] or _asleep:
		return
	var d := at.distance_to(global_position)
	if d > radius * 3.0 * _hear:
		return
	if species == "wolf":
		if state in [S.WANDER, S.IDLE] and d > 12.0:
			_target = at
			_set_state(S.WANDER)
	elif state in [S.IDLE, S.GRAZE, S.WANDER, S.REST, S.DRINK]:
		_alarm(source as Node3D if source is Node3D else _player)


func _deer_think(dist: float) -> void:
	if state in [S.FLEE, S.TRAPPED, S.ALERT]:
		return
	var hear := 24.0
	if _player.is_sprinting or _player.horse != null:
		hear = 38.0
	if _player.is_crouching:
		hear = 11.0
	# manto do Cervo Branco: os bichos percebem bem menos
	if _player.inventory and _player.inventory.equipped(ItemData.Slot.CLOAK) \
			and _player.inventory.equipped(ItemData.Slot.CLOAK).item_id == &"stag_mantle":
		hear *= 0.6
	hear *= _hear
	if dist < hear:
		_alarm(_player)
		return
	for w in get_tree().get_nodes_in_group("wolves"):
		if not w.is_dead() and (w as Node3D).global_position.distance_to(global_position) < 30.0:
			_alarm(w)
			return


func _boar_think(dist: float) -> void:
	if state in [S.FLEE, S.CHARGE, S.TRAPPED, S.ALERT]:
		return
	var hear := 18.0 * _hear
	if _player.is_sprinting or _player.horse != null:
		hear *= 1.5
	if _player.is_crouching:
		hear *= 0.45
	var threat: Node3D = null
	if dist < hear:
		threat = _player
	else:
		for w in get_tree().get_nodes_in_group("wolves"):
			if not w.is_dead() and (w as Node3D).global_position.distance_to(global_position) < 20.0:
				threat = w
				break
	if threat == null:
		return
	_threat = threat
	var d := threat.global_position.distance_to(global_position)
	# encurralado, ferido, com leitões ou o Presa-de-Ferro: investe; senão foge
	var brave := d < 7.0 or health < max_health * 0.7 or _has_young() or legend != ""
	if brave and not young:
		_set_state(S.CHARGE)
		Sfx.play_3d(&"wolf_growl", global_position + Vector3.UP * 0.5, 2.0, 0.6)
		for o in herd:
			if is_instance_valid(o) and o != self and (o as Animal).young:
				(o as Animal)._threat = threat
				(o as Animal)._set_state(S.FLEE)
	else:
		_set_state(S.FLEE)
		for o in herd:
			if is_instance_valid(o) and o != self and (o as Animal).state not in [S.FLEE, S.DEAD, S.CHARGE]:
				(o as Animal)._threat = threat
				(o as Animal)._set_state(S.FLEE)


## Presada da carga: derruba e machuca.
func _gore(foe: Node3D) -> void:
	_play("rear", 2.6)
	var dmg := damage * 1.6
	if foe == _player:
		var r := _player.receive_attack(self, dmg, true)
		if r == "hit":
			BloodEffect.spawn(get_parent(), _player.global_position + Vector3.UP * 0.7, -global_basis.z)
			_player.velocity += _charge_dir * 6.0 + Vector3.UP * 2.5
	elif foe.has_method("duel_hit"):
		foe.duel_hit(dmg, self)
	elif foe is Animal:
		(foe as Animal).apply_damage(dmg, self, foe.global_position + Vector3.UP * 0.6)


## Assusta: avisa o grupo (todos fogem juntos) e dá o "latido" de alarme.
func _alarm(threat: Node3D) -> void:
	if state in [S.ALERT, S.FLEE, S.DEAD, S.TRAPPED, S.CHARGE]:
		return
	if species == "boar":
		_threat = threat
		_boar_think(threat.global_position.distance_to(global_position) if threat else 99.0)
		return
	_threat = threat
	_set_state(S.ALERT if (threat == _player and _player.is_crouching) or _has_young() else S.FLEE)
	if randf() < 0.5:
		Sfx.play_3d(&"deer_call", global_position + Vector3.UP, -4.0)
	for o in herd:
		if is_instance_valid(o) and o != self:
			(o as Animal)._threat = threat
			if (o as Animal).state not in [S.FLEE, S.DEAD, S.TRAPPED]:
				(o as Animal)._set_state(S.FLEE)


func _wolf_think(dist: float, _delta: float) -> void:
	var night := WorldTime.instance != null and WorldTime.instance.is_night()
	var aggro := 20.0 if night else 9.0
	if rare:
		aggro = 30.0
	if legend != "":
		aggro = 38.0 if night else 16.0
	if young:
		return
	if has_meta("feral"):
		# fera das profundezas: ataca tudo que se mexe, não caça nem uiva
		if dist < 40.0 and not _player.stats.is_dead and state != S.ATTACK:
			_engage()
		return
	# caçando mas o jogador chegou perto demais: larga a presa e vem nele
	if state in [S.HUNT, S.EAT] and dist < aggro * 0.6 and not _player.stats.is_dead and not is_instance_valid(duel):
		_engage()
		return
	if state in [S.FLEE, S.EAT, S.ATTACK, S.HUNT, S.TRAPPED]:
		if state == S.ATTACK and health < max_health * 0.3 and not rare:
			_threat = _player
			_set_state(S.FLEE)
			if legend != "":
				# o Ancião foge para voltar depois: vida volta um pouco
				health = minf(max_health, health + max_health * 0.25)
		return
	if dist < aggro and not _player.stats.is_dead:
		_engage()
		return
	if is_instance_valid(duel):
		_set_state(S.ATTACK)
		return
	# caça: cervo (ou javali/leitão) por perto
	var best: Animal = null
	var bd := 70.0
	for g in ["deer", "boars"]:
		for d in get_tree().get_nodes_in_group(g):
			var a := d as Animal
			if a.is_dead() or a.legend != "":
				continue
			var dd := a.global_position.distance_to(global_position) * (0.7 if a.young else 1.0)
			if dd < bd:
				bd = dd
				best = a
	if best:
		_prey = best
		_set_state(S.HUNT)
		for o in herd:
			if is_instance_valid(o) and o != self and (o as Animal).state in [S.WANDER, S.IDLE]:
				(o as Animal)._prey = best
				(o as Animal)._set_state(S.HUNT)
	elif night:
		_howl_t -= 0.3
		if _howl_t <= 0.0:
			_howl_t = randf_range(40.0, 90.0)
			Sfx.play_3d(&"wolf_howl", global_position + Vector3.UP, 8.0 if legend != "" else 4.0)


func _engage() -> void:
	if state == S.ATTACK:
		return
	_set_state(S.ATTACK)
	Sfx.play_3d(&"wolf_growl", global_position + Vector3.UP * 0.6, 0.0)
	for o in herd:
		if is_instance_valid(o) and o != self and not (o as Animal).young \
				and (o as Animal).state not in [S.ATTACK, S.DEAD, S.FLEE]:
			(o as Animal)._set_state(S.ATTACK)


func _bite(foe: Node3D) -> void:
	if state == S.DEAD or not is_instance_valid(foe):
		return
	if foe.global_position.distance_to(global_position) > 2.4 * (_visual.scale.x if legend != "" else 1.0):
		return
	var dmg := damage * (1.8 if rare else 1.0)
	if foe == _player:
		var result := _player.receive_attack(self, dmg, legend != "")
		if result == "hit":
			BloodEffect.spawn(get_parent(), _player.global_position + Vector3.UP * 0.9, -global_basis.z)
	elif foe.has_method("duel_hit"):
		foe.duel_hit(dmg, self)


## Preso numa armadilha de laço.
func catch_in(trap: Node3D) -> bool:
	if state in [S.DEAD, S.TRAPPED] or legend != "":
		return false
	_trap = trap
	global_position = Vector3(trap.global_position.x, global_position.y, trap.global_position.z)
	velocity = Vector3.ZERO
	_set_state(S.TRAPPED)
	if species == "deer":
		Sfx.play_3d(&"deer_call", global_position + Vector3.UP, 2.0)
	return true


# ---------------------------------------------------------------- dano, morte, esfolar

func receive_attack(attacker: Node3D, amount: float, _heavy: bool, point: Vector3) -> String:
	apply_damage(amount, attacker, point)
	return "hit"


func apply_damage(amount: float, source: Node, point: Vector3) -> void:
	if state == S.DEAD:
		return
	if legend == "iron_tusk":
		amount *= 0.7    # couro grosso como armadura
	health -= amount
	BloodEffect.spawn(get_parent(), point, Vector3.UP)
	set_meta("hud_hit_t", Time.get_ticks_msec())
	HitFlash.flash(_visual, Color(1, 1, 1), 0.15, 0.6)
	if has_meta("dungeon_foe"):
		Sfx.play_3d(&"crawler_hurt", global_position + Vector3.UP * 0.6, 0.0, 0.12)
	if health <= 0.0:
		die("player" if source == _player else "other")
		return
	if state == S.TRAPPED:
		return
	if species == "deer":
		_threat = source as Node3D if source is Node3D else _player
		_set_state(S.FLEE)
		for o in herd:
			if is_instance_valid(o) and o != self:
				(o as Animal)._threat = _threat
				(o as Animal)._set_state(S.FLEE)
	elif species == "boar":
		_threat = source as Node3D if source is Node3D else _player
		if not young:
			_set_state(S.CHARGE)
		else:
			_set_state(S.FLEE)
	else:
		if source is Node3D and source != _player and source.has_method("duel_hit"):
			duel = source
		_engage()


## Flecha de caça (ponta larga): ferida que sangra e deixa rastro de sangue.
func bleed(seconds: float) -> void:
	_bleed = maxf(_bleed, seconds)


func die(_by: String) -> void:
	if state == S.DEAD:
		return
	if _by == "player":
		Reputation.deed("lobos" if species == "wolf" else "caca", global_position)
		if legend != "":
			Reputation.deed("lendarios", global_position)
			Events.notify.emit("Você abateu o %s! A notícia vai correr por todas as vilas." % LEGENDS[legend].name)
			Hunting.legend_killed(legend)
		Hunting.on_kill(self)
	if is_instance_valid(_trap):
		_trap.call("release")
	_set_state(S.DEAD)
	remove_from_group("enemies")
	remove_from_group("deer")
	remove_from_group("wolves")
	remove_from_group("boars")
	collision_layer = 4    # vira interativo (esfolar)
	velocity = Vector3.ZERO
	if _anim:
		_play("idle", 0.0)
	# deita de lado
	var tw := create_tween()
	tw.tween_property(_visual, "rotation:z", deg_to_rad(88.0), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_visual, "position:y", 0.12 * _visual.scale.y, 0.5)
	get_tree().create_timer(600.0 if legend != "" else 240.0, false).timeout.connect(_despawn)


## A carcaça some com o tempo, mas não no meio do trabalho de quem está esfolando.
func _despawn() -> void:
	var job := get_node_or_null("Skinning") as Skinning
	if (job and job.is_working()) or _skinned:
		if not _skinned:
			get_tree().create_timer(30.0, false).timeout.connect(_despawn)
		return
	queue_free()


func get_interaction_prompt() -> String:
	if state != S.DEAD or _skinned:
		return ""
	var job := get_node_or_null("Skinning") as Skinning
	if job and job.is_working():
		return ""
	return "Continuar esfolando" if job and job.stage != Skinning.St.APPROACH else "Esfolar"


func get_interaction_name() -> String:
	if state != S.DEAD:
		return ""
	return display_name()


## Esfolar: o jogador se ajoelha do lado da barriga e faz tudo com a faca, etapa por etapa
## (Skinning): abrir o couro, arrancar, cortar a carne em pedaços e recolher. Quem não é o
## jogador (testes, NPC) pega os despojos direto.
func interact(actor: Node) -> void:
	if state != S.DEAD or _skinned:
		return
	if actor is PlayerController and actor.is_inside_tree():
		var pc := actor as PlayerController
		if pc.get("_busy") > 0.0 or pc.horse != null:
			return
		Skinning.for_animal(self).begin(pc)
		return
	var inv: Inventory = actor.get("inventory")
	if inv == null:
		return
	for e in Hunting.loot_for(self):
		inv.add_item(e[0], e[1], 100.0)
	_after_skinned()


## Depois de esfolado: a carcaça vermelha fica um tempo no chão, murcha e some.
func _after_skinned() -> void:
	_skinned = true
	collision_layer = 0
	if not is_inside_tree():
		return
	var tw := create_tween()
	tw.tween_interval(90.0)
	tw.tween_property(_visual, "scale", Vector3(_visual.scale.x, _visual.scale.y * 0.4, _visual.scale.z), 4.0)
	tw.tween_property(_visual, "position:y", _visual.position.y - 0.4, 3.0)
	tw.tween_callback(queue_free)


var _head_bone := -2
var _skel: Skeleton3D


## Ponto da cabeça (tiro na cabeça): osso "head" do modelo; sem ele, frente do corpo.
func head_point() -> Vector3:
	if _head_bone == -2:
		var sk := _visual.find_children("*", "Skeleton3D", true, false)
		_skel = sk[0] as Skeleton3D if not sk.is_empty() else null
		_head_bone = _skel.find_bone("head") if _skel else -1
	if _skel and _head_bone >= 0:
		var hb := _skel.get_bone_global_pose(_head_bone)
		return _skel.global_transform * (hb * Vector3(0, 0.06, 0))
	return global_position + Vector3.UP * 0.8 - _visual.global_basis.z * 0.5


## Raio da cabeça para o tiro na cabeça (bicho grande, cabeça grande).
func head_radius() -> float:
	return 0.17 * _visual.scale.x
