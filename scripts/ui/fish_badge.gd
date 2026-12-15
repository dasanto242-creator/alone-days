class_name FishBadge
extends Control
## Desenho de perfil do peixe (cores, formato e desenho da espécie, do mesmo jeito que o modelo 3D)
## para a ficha da captura e o caderno. Vetorial: fica nítido em qualquer tela.

var look: Dictionary = {}
var _t := 0.0


func set_species(id: StringName) -> void:
	var d := FishSpecies.get_data(id)
	look = d.get("look", {})
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	if look.is_empty():
		return
	var sh: Array = FishModel.SHAPES.get(String(look.get("shape", "slim")), FishModel.SHAPES["slim"])
	var w := size.x
	var h := size.y
	# o peixe "respira" (balança bem pouco) — vivo na mão
	var sway := sin(_t * 2.4) * 0.025
	# cabe na caixa: comprimento limitado pela largura E pela altura (peixe alto = menor)
	var r := float(sh[0]) * 1.7
	var len_px := minf(w * 0.62, h * 0.36 / r)
	var x0 := (w - len_px * 1.02) * 0.5
	var cy := h * 0.54
	var hh: float = r * len_px                            # meia-altura máxima em px
	var peak: float = sh[2]
	var ped: float = sh[3]
	var forked: bool = sh[4]
	var flat: bool = sh[5]
	var base: Color = look.get("base", Color.GRAY)
	var back: Color = look.get("back", Color.DIM_GRAY)
	var belly: Color = look.get("belly", Color.WHITE)
	var fin: Color = look.get("fin", base.darkened(0.2))
	var pattern := String(look.get("pattern", "plain"))
	var n := 22
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	for i in n + 1:
		var u := float(i) / n                     # 0 = focinho, 1 = pedúnculo do rabo
		var prof := 0.0
		if u < peak:
			prof = sin(u / peak * PI * 0.5)
			prof = pow(prof, 0.75 if not flat else 0.55)
		else:
			var k := (u - peak) / (1.0 - peak)
			prof = lerpf(1.0, ped, smoothstep(0.0, 1.0, k))
		var x := x0 + u * len_px * 0.82
		var bend := sin(u * PI) * sway * h * (u * 1.4)
		var up := hh * prof * (0.92 if flat else 1.0)
		var dn := hh * prof * (1.05 if not flat else 0.75)
		top.append(Vector2(x, cy - up + bend))
		bot.append(Vector2(x, cy + dn + bend))
	var tail_x := x0 + len_px * 0.82
	var tail_y := cy + sin(PI) * sway * h
	var tail_wag := sin(_t * 2.4 + 0.6) * h * 0.04
	# rabo
	var tl := hh * 1.15
	var tail := PackedVector2Array()
	tail.append(top[n] + Vector2(-2, 2))
	if forked:
		tail.append(Vector2(tail_x + len_px * 0.2, tail_y - tl + tail_wag))
		tail.append(Vector2(tail_x + len_px * 0.1, tail_y + tail_wag * 0.5))
		tail.append(Vector2(tail_x + len_px * 0.2, tail_y + tl + tail_wag))
	else:
		tail.append(Vector2(tail_x + len_px * 0.17, tail_y - tl * 0.85 + tail_wag))
		tail.append(Vector2(tail_x + len_px * 0.2, tail_y + tail_wag))
		tail.append(Vector2(tail_x + len_px * 0.17, tail_y + tl * 0.85 + tail_wag))
	tail.append(bot[n] + Vector2(-2, -2))
	draw_colored_polygon(tail, fin.darkened(0.1))
	# nadadeira dorsal e anal
	var dors := PackedVector2Array()
	var di := int(n * 0.32)
	var de := int(n * 0.7)
	var dh := hh * (0.75 if String(look.get("shape", "")) in ["perch", "deep"] else 0.5)
	dors.append(top[di])
	dors.append(top[di + 2] + Vector2(len_px * 0.04, -dh))
	dors.append(top[de] + Vector2(0, -dh * 0.35))
	dors.append(top[de])
	draw_colored_polygon(dors, fin)
	var anal := PackedVector2Array()
	anal.append(bot[int(n * 0.62)])
	anal.append(bot[int(n * 0.68)] + Vector2(len_px * 0.03, hh * 0.35))
	anal.append(bot[int(n * 0.8)] + Vector2(0, hh * 0.15))
	anal.append(bot[int(n * 0.8)])
	draw_colored_polygon(anal, fin.darkened(0.05))
	# corpo: costas → flanco → barriga (gradiente vertical por vértice)
	var body := PackedVector2Array()
	var cols := PackedColorArray()
	for i in n + 1:
		body.append(top[i])
		cols.append(back)
	for i in range(n, -1, -1):
		body.append(bot[i])
		cols.append(belly)
	var mid := PackedVector2Array()
	var mcols := PackedColorArray()
	for i in n + 1:
		mid.append(top[i].lerp(bot[i], 0.28))
		mcols.append(base)
	for i in range(n, -1, -1):
		mid.append(top[i].lerp(bot[i], 0.7))
		mcols.append(base.lerp(belly, 0.35))
	draw_polygon(body, cols)
	draw_polygon(mid, mcols)
	_pattern(pattern, top, bot, n, back, base)
	# brilho de escama em cima do flanco
	var gl := PackedVector2Array()
	for i in range(3, n - 4):
		gl.append(top[i].lerp(bot[i], 0.38))
	if gl.size() > 1:
		draw_polyline(gl, Color(1, 1, 1, 0.22), maxf(2.0, hh * 0.08), true)
	# peitoral
	var pec := bot[int(n * 0.22)].lerp(top[int(n * 0.22)], 0.35)
	draw_colored_polygon(PackedVector2Array([pec, pec + Vector2(len_px * 0.1, hh * 0.25), pec + Vector2(len_px * 0.05, hh * 0.42)]), fin.lightened(0.1))
	# olho e boca, barbilhões do bagre
	var head := top[2].lerp(bot[2], 0.42) + Vector2(len_px * 0.035, 0)
	var er := maxf(3.0, hh * 0.17)
	draw_circle(head, er, Color(0.95, 0.92, 0.7))
	draw_circle(head + Vector2(er * 0.15, 0), er * 0.62, Color(0.05, 0.05, 0.05))
	draw_circle(head + Vector2(-er * 0.2, -er * 0.3), er * 0.22, Color(1, 1, 1, 0.9))
	draw_line(top[0].lerp(bot[0], 0.55), top[1].lerp(bot[1], 0.62) + Vector2(4, 0), back.darkened(0.4), 2.0, true)
	if flat:
		for k in [-1.0, 1.0]:
			var m := top[0].lerp(bot[0], 0.6)
			draw_polyline(PackedVector2Array([m, m + Vector2(-len_px * 0.06, k * hh * 0.4 + 8), m + Vector2(-len_px * 0.1, k * hh * 0.9 + 14)]),
				back.darkened(0.3), 2.0, true)
	# contorno suave
	var outline := top.duplicate()
	for i in range(n, -1, -1):
		outline.append(bot[i])
	outline.append(top[0])
	draw_polyline(outline, Color(0, 0, 0, 0.35), 1.5, true)


func _pattern(p: String, top: PackedVector2Array, bot: PackedVector2Array, n: int, back: Color, base: Color) -> void:
	var dark := back.darkened(0.35)
	dark.a = 0.55
	match p:
		"bars_faint", "bars_ocellus":
			for i in range(4, n - 3, 3):
				var a := top[i].lerp(bot[i], 0.05)
				var b := top[i].lerp(bot[i], 0.7)
				draw_line(a, b, Color(dark, 0.2 if p == "bars_faint" else 0.4), maxf(2.0, (bot[i].y - top[i].y) * 0.08), true)
			if p == "bars_ocellus":
				var c := top[n - 2].lerp(bot[n - 2], 0.45)
				draw_circle(c, (bot[n - 2].y - top[n - 2].y) * 0.22, Color(0.95, 0.6, 0.15))
				draw_circle(c, (bot[n - 2].y - top[n - 2].y) * 0.14, Color(0.05, 0.05, 0.05))
		"spots_dark", "blotches", "stripes_dots":
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			var big := p == "blotches"
			for k in (14 if not big else 7):
				var i := rng.randi_range(3, n - 3)
				var c := top[i].lerp(bot[i], rng.randf_range(0.15, 0.7))
				draw_circle(c, (bot[i].y - top[i].y) * (0.05 if not big else 0.13), dark)
			if p == "stripes_dots":
				_stripe(top, bot, n, 0.4, dark)
		"stripes_dark":
			_stripe(top, bot, n, 0.32, dark)
			_stripe(top, bot, n, 0.55, dark)
		"lateral_line":
			_stripe(top, bot, n, 0.45, Color(dark, 0.4))
		"rainbow":
			_stripe(top, bot, n, 0.5, Color(0.9, 0.35, 0.45, 0.6))
		"spot_tail":
			var c2 := top[n - 1].lerp(bot[n - 1], 0.5)
			draw_circle(c2, (bot[n - 1].y - top[n - 1].y) * 0.3, Color(0.06, 0.06, 0.06, 0.85))
		"dots_three":
			for u in [0.35, 0.55, 0.75]:
				var i2 := int(n * u)
				draw_circle(top[i2].lerp(bot[i2], 0.45), (bot[i2].y - top[i2].y) * 0.09, dark)


func _stripe(top: PackedVector2Array, bot: PackedVector2Array, n: int, v: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(2, n):
		pts.append(top[i].lerp(bot[i], v))
	draw_polyline(pts, col, maxf(2.0, (bot[n / 2].y - top[n / 2].y) * 0.06), true)
