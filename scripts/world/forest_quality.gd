extends Node3D
## Floresta: distância de desenho dos pinheiros 3D e dos de longe conforme a qualidade gráfica.
## Baixo: pinheiros 3D até 34 m; Médio: 55 m; Alto: 100 m (só o Alto projeta sombra das árvores).


func _ready() -> void:
	add_child(TreePhysics.new())   # árvores reagindo ao dragão
	Events.quality_changed.connect(_apply)
	_apply(GameSettings.quality)


func _apply(level: int) -> void:
	var near: float = [34.0, 55.0, 100.0, 140.0][level]
	var far: float = [300.0, 600.0, 1100.0, 1400.0][level]
	var groups: Array = []
	for chunk in get_children():
		if chunk.name == "Near":
			groups.append_array(chunk.get_children())
		else:
			groups.append(chunk)
	for chunk in groups:
		for c in chunk.get_children():
			var mmi := c as MultiMeshInstance3D
			if mmi == null:
				continue
			if c.name.begins_with("Pines") or c.name.begins_with("Oaks") or c.name.begins_with("Dead"):
				mmi.visibility_range_end = near * (1.2 if c.name.begins_with("Oaks") else (2.0 if c.name.begins_with("Dead") else 1.0))
				# sombra dos pinheiros só no Alto (é a parte mais cara da sombra)
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if level >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif c.name == "Far" or c.name == "FarOak":
				mmi.visibility_range_begin = near * (1.2 if c.name == "FarOak" else 1.0) - 10.0
				mmi.visibility_range_end = far
			elif c.name.begins_with("Rocks"):
				mmi.visibility_range_end = far * 0.45
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if level >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
