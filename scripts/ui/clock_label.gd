extends Label
## Relógio e clima embaixo do minimapa ("Dia 2 · 14:30 · chuva").


func _process(_delta: float) -> void:
	if Engine.get_process_frames() % 15 != 0:
		return
	var wt := WorldTime.instance
	if wt == null:
		text = ""
		return
	text = "%s · %s" % [wt.clock_text(), wt.weather_name()]
