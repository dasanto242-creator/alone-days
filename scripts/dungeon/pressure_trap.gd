class_name PressureTrap
extends Area3D
## Placa de pressão no chão de um corredor: pisou, dardos saem da parede (ou lâminas do chão).
## Quem examina ("Examinar o chão", de joelhos) vê a placa e pode desarmar (trabalho com as
## mãos, alguns segundos). Agachado e devagar, dá para passar por cima sem disparar.

@export var kind := "darts"        # "darts" | "spikes"
@export var damage := 22.0

var armed := true
var revealed := false
var _cool := 0.0
var _plate: MeshInstance3D
var _info: StaticBody3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(_on_enter)
	_plate = get_node_or_null("Plate") as MeshInstance3D
	add_to_group("traps")
	# ponto para examinar/desarmar (o Area3D só detecta quem pisa)
	_info = StaticBody3D.new()
	_info.name = "Info"
	_info.collision_layer = 4
	_info.set_script(load("res://scripts/dungeon/trap_info.gd"))
	_info.set("trap", self)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.2
	cs.shape = sh
	cs.position.y = 0.4
	_info.add_child(cs)
	add_child(_info)


func _process(delta: float) -> void:
	if _cool > 0.0:
		_cool -= delta


func _on_enter(body: Node3D) -> void:
	if not armed or _cool > 0.0 or not (body is PlayerController):
		return
	var pc := body as PlayerController
	if pc.is_crouching and revealed:
		Events.notify.emit("Você passa por cima da placa com cuidado...")
		return
	_cool = 3.0
	Sfx.play_3d(&"wood_knock", global_position, 4.0)
	match kind:
		"darts":
			Events.notify.emit("Clique! Dardos saem das paredes!")
			get_tree().create_timer(0.3, false).timeout.connect(func() -> void:
				if is_instance_valid(pc) and pc.global_position.distance_to(global_position) < 2.2:
					pc.take_hit(damage, null)
					BloodEffect.spawn(pc.get_parent(), pc.global_position + Vector3.UP * 1.0, Vector3.UP)
				Sfx.play_3d(&"arrow_hit_wood", global_position + Vector3.UP, 2.0))
		"spikes":
			var sp := get_node_or_null("Spikes") as Node3D
			if sp:
				var tw := create_tween()
				tw.tween_property(sp, "position:y", 0.0, 0.08)
				tw.tween_interval(1.0)
				tw.tween_property(sp, "position:y", -0.6, 0.6)
			Events.notify.emit("Lâminas saltam do chão!")
			if pc.global_position.distance_to(global_position) < 1.8:
				pc.take_hit(damage * 1.3, null)
				BloodEffect.spawn(pc.get_parent(), pc.global_position + Vector3.UP * 0.4, Vector3.UP)


func reveal() -> void:
	if revealed:
		return
	revealed = true
	if _plate:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.6, 0.35, 0.2)
		m.emission_enabled = true
		m.emission = Color(0.4, 0.15, 0.05)
		_plate.material_override = m


func disarm() -> void:
	armed = false
	reveal()
	if _plate:
		(_plate.material_override as StandardMaterial3D).emission = Color(0, 0, 0)
		(_plate.material_override as StandardMaterial3D).albedo_color = Color(0.3, 0.3, 0.3)
