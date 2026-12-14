class_name Waterfall
extends Node3D
## Uma cachoeira do mapa (gerada em tools/world_gen.gd): som da queda (mais alto quanto maior a
## queda), névoa subindo do pé, borrifo no ar e ondas constantes no poço. Só trabalha com a
## câmera perto (celular). Também serve para a pesca e o mapa: nome, altura e onde fica o poço.

@export var fall_name := ""
@export var drop := 5.0

var foot := Vector3.ZERO
var _sound: AudioStreamPlayer3D
var _mist: CPUParticles3D
var _spray: CPUParticles3D
var _tick := 0.0
var _near := false


func _ready() -> void:
	add_to_group("waterfalls")
	var f := get_node_or_null("Foot") as Node3D
	foot = f.global_position if f else global_position
	var k := clampf(drop / 10.0, 0.25, 1.6)
	_sound = AudioStreamPlayer3D.new()
	_sound.stream = load("res://assets/audio/sfx/waterfall_loop.wav")
	_sound.max_distance = 50.0 + 70.0 * k
	_sound.unit_size = 6.0 + 9.0 * k
	_sound.volume_db = -4.0 + 6.0 * k
	_sound.autoplay = true
	add_child(_sound)
	_sound.global_position = foot + Vector3(0, 1.5, 0)
	_mist = _particles(int(10 + 18 * k), 3.0, Vector2.ONE * (1.4 + 1.2 * k), Color(0.92, 0.95, 0.97, 0.16), 0.5, 1.5 + k)
	_mist.emission_box_extents = Vector3(1.5 + 2.0 * k, 0.3, 1.2 + k)
	_mist.gravity = Vector3(0, 0.12, 0)
	add_child(_mist)
	_mist.global_position = foot + Vector3(0, 0.3, 0)
	# borrifo: gotículas que saltam do pé (mais rápidas, caem de volta)
	_spray = _particles(int(8 + 10 * k), 1.0, Vector2.ONE * 0.25, Color(0.95, 0.97, 1.0, 0.5), 1.5, 3.0 + k)
	_spray.emission_box_extents = Vector3(1.0 + k, 0.2, 0.6)
	_spray.gravity = Vector3(0, -6.0, 0)
	add_child(_spray)
	_spray.global_position = foot + Vector3(0, 0.15, 0)


func _particles(amount: int, life: float, size: Vector2, col: Color, vmin: float, vmax: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = col
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = g
	mat.albedo_texture = tex
	quad.material = mat
	p.mesh = quad
	p.amount = maxi(amount, 4)
	p.lifetime = life
	p.direction = Vector3(0, 1, 0.3)
	p.spread = 55.0
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.8
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	p.emitting = false
	return p


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.3
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var d := cam.global_position.distance_to(foot)
	var near := d < 130.0
	if near != _near:
		_near = near
		_mist.emitting = near
		_spray.emitting = d < 60.0
	if near:
		_spray.emitting = d < 60.0
		var river := get_tree().get_first_node_in_group("river")
		if river:
			river.add_ripple(foot + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)), 1.0 + minf(drop * 0.08, 0.8))
