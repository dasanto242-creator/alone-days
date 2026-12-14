class_name WorldMapMarkers
extends RefCounted
## Ícones do mapa (minimapa e mapa inteiro): caminhonete, cooler, acampamento, pedido e jogador.


## Lista de marcadores: {kind, pos, always (aparece mesmo longe, na borda do minimapa)}.
static func collect(tree: SceneTree) -> Array:
	var out := []
	# caminhonete (sempre no mapa: é por ela que o pescador volta)
	for v in tree.get_nodes_in_group("vehicles"):
		if v.get("driver") == null:
			out.append({"kind": "truck", "pos": (v as Node3D).global_position, "always": true})
	# cooler largado no chão (longe da caminhonete)
	for c in tree.get_nodes_in_group("coolers"):
		if not c.get("in_truck") and not c.get("carried"):
			out.append({"kind": "cooler", "pos": (c as Node3D).global_position, "always": true})
	for q in tree.get_nodes_in_group("quest_markers"):
		out.append({"kind": "quest", "pos": (q as Node3D).global_position, "always": true})
	# bichos avistados do mirante (marcados por alguns segundos)
	var now := Time.get_ticks_msec()
	for a in tree.get_nodes_in_group("animals"):
		if int(a.get_meta("spotted_until", 0)) > now and not a.is_dead():
			out.append({"kind": "animal_" + String(a.get("species")), "pos": (a as Node3D).global_position, "always": false})
	# acampamento de viagem montado
	if is_instance_valid(TravelCamp.current):
		out.append({"kind": "tent", "pos": TravelCamp.current.global_position, "always": true})
	return out


static func draw_icon(ci: CanvasItem, kind: String, at: Vector2, s: float) -> void:
	var shadow := Color(0, 0, 0, 0.55)
	match kind:
		"truck":
			ci.draw_rect(Rect2(at - Vector2(7, 4) * s, Vector2(14, 8) * s), Color(0.12, 0.1, 0.1))
			ci.draw_rect(Rect2(at - Vector2(6, 3) * s, Vector2(12, 6) * s), Color(0.75, 0.18, 0.14))
			ci.draw_rect(Rect2(at + Vector2(-6, -3) * s, Vector2(5, 6) * s), Color(0.55, 0.12, 0.1))
		"cooler":
			ci.draw_rect(Rect2(at - Vector2(5, 3.5) * s, Vector2(10, 7) * s), Color(0.1, 0.1, 0.12))
			ci.draw_rect(Rect2(at - Vector2(4, 2.5) * s, Vector2(8, 5) * s), Color(0.92, 0.92, 0.95))
			ci.draw_rect(Rect2(at - Vector2(4, 2.5) * s, Vector2(8, 1.6) * s), Color(0.2, 0.45, 0.8))
		"horse":
			ci.draw_circle(at, 6.5 * s, shadow)
			ci.draw_circle(at, 5.0 * s, Color(0.78, 0.55, 0.3))
			ci.draw_circle(at + Vector2(2.4, -2.4) * s, 2.2 * s, Color(0.78, 0.55, 0.3))
		"dragon":
			var pts := PackedVector2Array([at + Vector2(0, -8) * s, at + Vector2(9, 4) * s, at + Vector2(0, 1) * s,
				at + Vector2(-9, 4) * s])
			ci.draw_colored_polygon(pts, Color(0.8, 0.25, 0.18))
			ci.draw_polyline(pts + PackedVector2Array([pts[0]]), shadow, 1.5)
		"camp":
			var tri := PackedVector2Array([at + Vector2(0, -8) * s, at + Vector2(8, 6) * s, at + Vector2(-8, 6) * s])
			ci.draw_colored_polygon(tri, Color(0.85, 0.3, 0.2))
			ci.draw_polyline(tri + PackedVector2Array([tri[0]]), shadow, 1.5)
			ci.draw_line(at + Vector2(0, -2) * s, at + Vector2(0, 6) * s, shadow, 1.5)
		"quest":
			var dm := PackedVector2Array([at + Vector2(0, -9) * s, at + Vector2(7, 0) * s, at + Vector2(0, 9) * s,
				at + Vector2(-7, 0) * s])
			ci.draw_colored_polygon(dm, Color(1.0, 0.85, 0.25))
			ci.draw_polyline(dm + PackedVector2Array([dm[0]]), shadow, 2.0)
		"enemy":
			ci.draw_circle(at, 5.0 * s, shadow)
			ci.draw_circle(at, 3.6 * s, Color(0.95, 0.2, 0.15))
		"animal_deer", "animal_boar", "animal_wolf":
			var col: Color = {"animal_deer": Color(0.85, 0.65, 0.35), "animal_boar": Color(0.55, 0.42, 0.32),
				"animal_wolf": Color(0.78, 0.78, 0.8)}[kind]
			ci.draw_circle(at, 5.5 * s, shadow)
			ci.draw_circle(at, 4.0 * s, col)
			if kind == "animal_deer":
				ci.draw_line(at + Vector2(-2, -3) * s, at + Vector2(-4, -8) * s, col, 1.5 * s)
				ci.draw_line(at + Vector2(2, -3) * s, at + Vector2(4, -8) * s, col, 1.5 * s)
		"tent":
			var tri := PackedVector2Array([at + Vector2(0, -8) * s, at + Vector2(8, 6) * s, at + Vector2(-8, 6) * s])
			ci.draw_colored_polygon(tri, Color(0.86, 0.78, 0.55))
			ci.draw_polyline(tri + PackedVector2Array([tri[0]]), shadow, 1.5)
			ci.draw_line(at + Vector2(0, -8) * s, at + Vector2(0, 6) * s, Color(0.4, 0.3, 0.2), 1.5)


## Seta do jogador (dir = direção na tela).
static func draw_player(ci: CanvasItem, at: Vector2, dir: Vector2, s := 1.0) -> void:
	var d := dir.normalized() if dir.length() > 0.001 else Vector2(0, -1)
	var side := Vector2(-d.y, d.x)
	var pts := PackedVector2Array([at + d * 10.0 * s, at - d * 6.0 * s + side * 7.0 * s, at - d * 2.5 * s,
		at - d * 6.0 * s - side * 7.0 * s])
	ci.draw_colored_polygon(pts, Color(0.98, 0.95, 0.85))
	ci.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.1, 0.1, 0.1, 0.9), 2.0)
