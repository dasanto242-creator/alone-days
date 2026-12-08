class_name HitFlash
extends RefCounted
## Clarão no corpo de quem leva o golpe: uma camada por cima das malhas (material_overlay) que
## acende e apaga em ~0,15 s. Branco = acerto, dourado = postura quebrada, vermelho = crítico.


static func flash(root: Node, color := Color(1, 1, 1), duration := 0.16, strength := 0.7) -> void:
	if root == null or not is_instance_valid(root) or not root.is_inside_tree():
		return
	var meshes: Array = root.get_meta("_flash_meshes", [])
	if meshes.is_empty():
		for g in root.find_children("*", "GeometryInstance3D", true, false):
			if g is MeshInstance3D and not String(g.name).begins_with("EyeGlow"):
				meshes.append(g)
		root.set_meta("_flash_meshes", meshes)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r, color.g, color.b, strength)
	for g in meshes:
		if is_instance_valid(g):
			(g as GeometryInstance3D).material_overlay = m
	var tw := root.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, duration).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		for g in meshes:
			if is_instance_valid(g) and (g as GeometryInstance3D).material_overlay == m:
				(g as GeometryInstance3D).material_overlay = null)
