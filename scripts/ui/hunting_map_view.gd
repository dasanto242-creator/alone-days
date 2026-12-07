class_name HuntingMapView
extends Control
## O desenho do mapa de caça (pergaminho): terreno do mundo em sépia, cidades e vilas, os
## terrenos de caça (áreas verdes com o que se caça), os lugares dos LENDÁRIOS (círculos
## vermelhos com quando aparecem e quanto vale a pele; "abatido" se já foi), os bons pontos de
## pesca (e o Bagre-Rei), a Casa de caça de Valdoria e "você está aqui".
## Usado no mapa em primeira pessoa (dentro de um SubViewport) e por cima do mapa do mundo.

const WORLD := 2304.0
const INK := Color(0.24, 0.16, 0.08)
const PAPER := Color(0.87, 0.79, 0.6)
const RED := Color(0.62, 0.1, 0.06)
const GREEN := Color(0.2, 0.38, 0.12)
const BLUE := Color(0.12, 0.3, 0.5)
const LEGEND_INFO := {
	"white_stag": ["Cervo Branco", "só ao amanhecer e ao entardecer", "Pele do Cervo Branco"],
	"iron_tusk": ["Presa-de-Ferro", "a qualquer hora, no brejo", "Presa de Ferro"],
	"elder_wolf": ["Lobo Ancião", "só à noite, nas montanhas", "Pelagem do Lobo Ancião"],
}

var player_pos := Vector3.INF
var player_dir := Vector2(0, -1)
var paper := true            # false: só os marcadores (por cima do mapa do mundo)
var _tex: Texture2D


func _ready() -> void:
	_tex = load(Minimap.MAP_PATH)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	# (a fonte decorativa não desenha dentro da textura do mapa no celular: a padrão, em negrito)
	var title_font: Font = font
	var r := Rect2(Vector2.ZERO, size)
	if paper:
		draw_rect(r, PAPER)
		# manchas e bordas mais escuras (papel velho)
		for k in 7:
			draw_rect(r.grow(-k * 6.0), Color(0.45, 0.32, 0.15, 0.05), false, 12.0)
		var inner := Rect2(Vector2(40, 96), Vector2(size.y - 140, size.y - 140))
		draw_texture_rect(_tex, inner, false, Color(1.0, 0.86, 0.62, 0.75))
		draw_rect(inner, INK, false, 3.0)
		for o: Vector2 in [Vector2.ZERO, Vector2(1, 0)]:
			draw_string(title_font, Vector2(40, 66) + o, "MAPA DE CAÇA DE VALDORIA", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, INK)
		draw_overlay(self, inner, font, 1.0)
		_legend_box(Rect2(Vector2(inner.end.x + 26, 96), Vector2(size.x - inner.end.x - 60, size.y - 140)), font, title_font)
	else:
		draw_overlay(self, r, font, 1.0)


func _to(rect: Rect2, p: Vector3) -> Vector2:
	return rect.position + Vector2((p.x + WORLD * 0.5) / WORLD, (p.z + WORLD * 0.5) / WORLD) * rect.size


func draw_overlay(ci: CanvasItem, rect: Rect2, font: Font, s: float) -> void:
	var k := rect.size.x / WORLD
	# cidades e vilas
	var tree := ci.get_tree()
	if tree:
		for st in tree.get_nodes_in_group("settlements"):
			var at := _to(rect, (st as Node3D).global_position)
			ci.draw_circle(at, 5.0 * s, INK)
			_label(ci, font, String(st.get("place_name")), at + Vector2(0, -10) * s, 17 * s, INK)
	# terrenos de caça
	for z in HuntingGrounds.ZONES:
		var at2 := _to(rect, z.at)
		var rad: float = float(z.r) * k
		ci.draw_circle(at2, rad, Color(GREEN, 0.18))
		_dashed_circle(ci, at2, rad, GREEN, 2.0 * s)
		var sp: Array = z.species
		var x0 := at2.x - (sp.size() - 1) * 9.0 * s
		for i in sp.size():
			_species_icon(ci, String(sp[i]), Vector2(x0 + i * 18.0 * s, at2.y), s)
		_label(ci, font, String(z.name), at2 + Vector2(0, rad + 16 * s), 15 * s, GREEN.darkened(0.3))
	# pesca
	for f in Fishing.SPOTS:
		var at3 := _to(rect, f[1])
		_fish_icon(ci, at3, s, BLUE)
		_label(ci, font, String(f[0]), at3 + Vector2(0, 18) * s, 13 * s, BLUE)
	var lf := _to(rect, Fishing.LEGEND.at)
	var caught := Fishing.records.has("legend")
	_dashed_circle(ci, lf, float(Fishing.LEGEND.r) * k + 6.0 * s, RED if not caught else INK, 2.5 * s)
	_label(ci, font, "Bagre-Rei" + (" (pescado)" if caught else " — use isca"), lf + Vector2(0, -float(Fishing.LEGEND.r) * k - 12 * s), 15 * s,
		RED if not caught else INK)
	# lendários
	for id in Hunting.LEGEND_SPOTS:
		var L: Dictionary = Hunting.LEGEND_SPOTS[id]
		var at4 := _to(rect, L.at)
		var rad2: float = float(L.r) * k
		var dead := Hunting.killed.has(id)
		var col := RED if not dead else INK
		ci.draw_circle(at4, rad2, Color(col, 0.12))
		_dashed_circle(ci, at4, rad2, col, 3.0 * s)
		_skull(ci, at4, s, col)
		var info: Array = LEGEND_INFO.get(id, [id, "", ""])
		_label(ci, font, String(info[0]) + (" — ABATIDO" if dead else ""), at4 + Vector2(0, -rad2 - 12 * s), 17 * s, col)
		if not dead:
			_label(ci, font, String(info[1]), at4 + Vector2(0, rad2 + 16 * s), 13 * s, col)
	# casa de caça (Valdoria)
	if tree:
		for sh in tree.get_nodes_in_group("shops"):
			if String(sh.get("kind")) == "hunter":
				var at5 := _to(rect, (sh as Node3D).global_position)
				var hp := PackedVector2Array([at5 + Vector2(-9, 2) * s, at5 + Vector2(0, -9) * s, at5 + Vector2(9, 2) * s,
					at5 + Vector2(9, 10) * s, at5 + Vector2(-9, 10) * s])
				ci.draw_colored_polygon(hp, Color(0.55, 0.3, 0.1))
				ci.draw_polyline(hp + PackedVector2Array([hp[0]]), INK, 2.0 * s)
				_label(ci, font, "Casa de caça", at5 + Vector2(0, 26) * s, 15 * s, Color(0.5, 0.25, 0.05))
	# você está aqui
	if player_pos != Vector3.INF:
		var me := _to(rect, player_pos)
		ci.draw_line(me + Vector2(-8, -8) * s, me + Vector2(8, 8) * s, RED, 4.0 * s)
		ci.draw_line(me + Vector2(-8, 8) * s, me + Vector2(8, -8) * s, RED, 4.0 * s)
		var d := player_dir.normalized() if player_dir.length() > 0.01 else Vector2(0, -1)
		ci.draw_line(me, me + d * 22.0 * s, RED, 2.5 * s)
		_label(ci, font, "você está aqui", me + Vector2(0, 26) * s, 15 * s, RED)


func _legend_box(r: Rect2, font: Font, title_font: Font) -> void:
	draw_rect(r, Color(0.4, 0.28, 0.12, 0.08))
	draw_rect(r, INK, false, 2.0)
	var y := r.position.y + 40.0
	var x := r.position.x + 18.0
	for o: Vector2 in [Vector2.ZERO, Vector2(1, 0)]:
		draw_string(title_font, Vector2(x, y) + o, "LEGENDA", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, INK)
	y += 44.0
	var rows := [
		["zone", "Terreno de caça", "mais bichos, mirante para avistar"],
		["deer", "Cervos", "campos abertos; galhada, couro"],
		["boar", "Javalis", "brejo e mata; presas, couro"],
		["wolf", "Lobos", "serras e neve, à noite; peles"],
		["legend", "Lendário", "pele/troféu: 520 a 650 moedas"],
		["fish", "Bom ponto de pesca", "rio, lago, brejo e mar"],
		["house", "Casa de caça", "paga até 85% (lendários: 100%)"],
	]
	for row in rows:
		var ic := Vector2(x + 12, y - 6)
		match String(row[0]):
			"zone":
				draw_circle(ic, 11, Color(GREEN, 0.25))
				_dashed_circle(self, ic, 11, GREEN, 2.0)
			"deer", "boar", "wolf":
				_species_icon(self, String(row[0]), ic, 1.2)
			"legend":
				_skull(self, ic, 1.1, RED)
			"fish":
				_fish_icon(self, ic, 1.1, BLUE)
			"house":
				draw_rect(Rect2(ic - Vector2(9, 4), Vector2(18, 12)), Color(0.55, 0.3, 0.1))
		draw_string(font, Vector2(x + 34, y - 6), String(row[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, INK)
		draw_string(font, Vector2(x + 34, y + 16), String(row[2]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 60, 15, INK * Color(1, 1, 1, 0.75))
		y += 62.0
	# rosa dos ventos
	var c := Vector2(r.get_center().x, r.end.y - 70.0)
	for i in 4:
		var a := i * PI * 0.5
		var tip := c + Vector2(sin(a), -cos(a)) * 42.0
		var side := Vector2(cos(a), sin(a)) * 9.0
		draw_colored_polygon(PackedVector2Array([tip, c + side, c - side]), INK if i % 2 == 0 else INK * Color(1, 1, 1, 0.55))
	draw_string(font, c + Vector2(-7, -50), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)


static func _label(ci: CanvasItem, font: Font, text: String, at: Vector2, fs: float, col: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs)).x
	var p := at - Vector2(w * 0.5, 0)
	for o: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		ci.draw_string(font, p + o * 1.5, text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs), Color(PAPER, 0.85))
	ci.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs), col)


static func _dashed_circle(ci: CanvasItem, c: Vector2, r: float, col: Color, w: float) -> void:
	var n := maxi(12, int(r / 3.0))
	for i in n:
		if i % 2 == 1:
			continue
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		ci.draw_line(c + Vector2(cos(a0), sin(a0)) * r, c + Vector2(cos(a1), sin(a1)) * r, col, w)


static func _species_icon(ci: CanvasItem, sp: String, at: Vector2, s: float) -> void:
	match sp:
		"deer":
			ci.draw_circle(at, 6.0 * s, Color(0.6, 0.38, 0.16))
			ci.draw_line(at + Vector2(-3, -4) * s, at + Vector2(-7, -12) * s, INK, 2.0 * s)
			ci.draw_line(at + Vector2(3, -4) * s, at + Vector2(7, -12) * s, INK, 2.0 * s)
			ci.draw_line(at + Vector2(-5, -9) * s, at + Vector2(-10, -9) * s, INK, 1.6 * s)
			ci.draw_line(at + Vector2(5, -9) * s, at + Vector2(10, -9) * s, INK, 1.6 * s)
		"boar":
			ci.draw_circle(at, 7.0 * s, Color(0.3, 0.22, 0.16))
			ci.draw_line(at + Vector2(-4, 3) * s, at + Vector2(-8, -3) * s, Color(0.95, 0.92, 0.8), 2.0 * s)
			ci.draw_line(at + Vector2(4, 3) * s, at + Vector2(8, -3) * s, Color(0.95, 0.92, 0.8), 2.0 * s)
		"wolf":
			ci.draw_circle(at + Vector2(0, 3) * s, 5.0 * s, Color(0.45, 0.45, 0.48))
			for i in 4:
				ci.draw_circle(at + Vector2(-6 + i * 4, -5 + absf(i - 1.5) * 2.0) * s, 2.2 * s, Color(0.45, 0.45, 0.48))


static func _fish_icon(ci: CanvasItem, at: Vector2, s: float, col: Color) -> void:
	var body := PackedVector2Array([at + Vector2(-9, 0) * s, at + Vector2(-2, -5) * s, at + Vector2(6, 0) * s,
		at + Vector2(-2, 5) * s])
	ci.draw_colored_polygon(body, col)
	ci.draw_colored_polygon(PackedVector2Array([at + Vector2(5, 0) * s, at + Vector2(11, -5) * s, at + Vector2(11, 5) * s]), col)


static func _skull(ci: CanvasItem, at: Vector2, s: float, col: Color) -> void:
	ci.draw_circle(at + Vector2(0, -2) * s, 7.0 * s, col)
	ci.draw_rect(Rect2(at + Vector2(-4, 3) * s, Vector2(8, 5) * s), col)
	ci.draw_circle(at + Vector2(-2.6, -2.5) * s, 2.0 * s, PAPER)
	ci.draw_circle(at + Vector2(2.6, -2.5) * s, 2.0 * s, PAPER)
