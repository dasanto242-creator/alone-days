class_name Speech
extends RefCounted
## Falas curtas em cima da cabeça (v0.9): "Socorro!", "Eu me rendo!", "Ufa, passou...".
## Um balão por pessoa (o novo substitui o antigo), no máximo 4 na tela, some sozinho.

const MAX := 4
static var _live: Array = []
static var said := 0                 ## para testes
static var last_text := ""


static func say(who: Node3D, text: String, duration := 2.5) -> void:
	if who == null or not who.is_inside_tree():
		return
	_live = _live.filter(func(l: Variant) -> bool: return is_instance_valid(l))
	var old := who.get_node_or_null("SpeechLabel")
	if old:
		old.queue_free()
		_live.erase(old)
	if _live.size() >= MAX:
		(_live.pop_front() as Node).queue_free()
	var l := Label3D.new()
	l.name = "SpeechLabel"
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 30
	l.pixel_size = 0.0042
	l.outline_size = 9
	l.modulate = Color(1, 0.97, 0.9)
	l.outline_modulate = Color(0.05, 0.04, 0.03, 0.85)
	l.no_depth_test = false
	l.fixed_size = false
	l.width = 420.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = Vector3.UP * 2.15
	l.visibility_range_end = 30.0
	who.add_child(l)
	_live.append(l)
	said += 1
	last_text = text
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", 2.3, duration).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.4).set_delay(maxf(duration - 0.4, 0.1))
	tw.tween_callback(l.queue_free)
