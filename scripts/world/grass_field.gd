extends Node3D
## Grama, flores (pedaços de MultiMesh de 12 m com distância máxima de desenho).
## Baixo = 55% dos tufos até 17 m · Médio = 80% até 24 m · Alto = tudo até 30 m.
## Os tufos encolhem perto do limite (no shader), então não "pipocam".


func _ready() -> void:
	Events.quality_changed.connect(_apply)
	_apply(GameSettings.quality)


func _apply(level: int) -> void:
	var frac: float = [0.55, 0.8, 1.0, 1.0][level]
	var fade_start: float = [9.0, 14.0, 18.0, 26.0][level]
	var fade_end: float = [17.0, 24.0, 30.0, 42.0][level]
	var mat_done := {}
	for cell in get_children():
		for c in cell.get_children():
			var mmi := c as MultiMeshInstance3D
			if mmi == null:
				continue
			mmi.multimesh.visible_instance_count = int(mmi.multimesh.instance_count * frac)
			mmi.visibility_range_end = fade_end + 3.0
			var mat := mmi.multimesh.mesh.surface_get_material(0) as ShaderMaterial
			if mat and not mat_done.has(mat):
				mat_done[mat] = true
				mat.set_shader_parameter("fade_start", fade_start)
				mat.set_shader_parameter("fade_end", fade_end)
