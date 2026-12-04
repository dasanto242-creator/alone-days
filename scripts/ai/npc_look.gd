class_name NpcLook
## Aparência de cada morador: rosto (geometria), corpo, pele, cabelo, barba e marcas.
##
## O modelo do morador traz "formas" (blend shapes) feitas dos alvos anatômicos do MakeHuman:
## formato do rosto, nariz, boca, queixo, sobrancelha, olhos, orelhas, idade, traços de origem
## e peso do corpo. Aqui cada morador recebe uma mistura sorteada a partir de uma semente fixa
## (o mesmo morador tem sempre o mesmo rosto) e coerente com a região:
##   costa: pele morena de sol, cabelo escuro;   deserto: pele oliva a escura, barbas;
##   vilas de madeira/pedra: pele clara a morena, cabelos castanhos, loiros e ruivos.
## As misturas têm limites (nada de rosto deformado) e os pares esquerda/direita são simétricos.

const FACE_SHAPES := [&"face_round", &"face_long", &"face_square", &"face_narrow"]
const NOSES := [&"nose_big", &"nose_small", &"nose_hook", &"nose_wide"]

# tons de pele (multiplicam a pele clara do modelo)
const SKIN := {
	"fair": Color(1.02, 0.95, 0.92), "light": Color(0.98, 0.93, 0.88), "tan": Color(0.88, 0.77, 0.66),
	"olive": Color(0.8, 0.7, 0.55), "brown": Color(0.64, 0.5, 0.39), "dark": Color(0.46, 0.34, 0.27),
}
const HAIR := {
	"black": Color(0.09, 0.08, 0.07), "dark": Color(0.2, 0.14, 0.09), "brown": Color(0.36, 0.24, 0.14),
	"auburn": Color(0.5, 0.22, 0.1), "blond": Color(0.86, 0.7, 0.42), "ash": Color(0.62, 0.55, 0.46),
	"grey": Color(0.66, 0.65, 0.63), "white": Color(0.95, 0.94, 0.92),
}
# região -> [tons de pele com peso], [cabelos com peso], traço africano, traço asiático
const REGIONS := {
	"timber": [{"fair": 3, "light": 5, "tan": 3, "olive": 1, "brown": 1},
		{"dark": 3, "brown": 5, "auburn": 2, "blond": 3, "black": 1, "ash": 2}, 0.15, 0.1],
	"stone": [{"fair": 4, "light": 4, "tan": 2, "olive": 1},
		{"dark": 4, "brown": 4, "black": 2, "blond": 2, "ash": 2, "auburn": 1}, 0.1, 0.1],
	"coast": [{"light": 2, "tan": 5, "olive": 4, "brown": 2},
		{"black": 4, "dark": 5, "brown": 3, "ash": 1}, 0.25, 0.1],
	"desert": [{"tan": 2, "olive": 4, "brown": 5, "dark": 3},
		{"black": 7, "dark": 4, "brown": 1}, 0.45, 0.15],
	# terra da neve (Alvaneve): pele clara e corada do frio, cabelos claros e ruivos
	"snow": [{"fair": 6, "light": 4, "tan": 1},
		{"blond": 4, "ash": 3, "auburn": 2, "brown": 3, "dark": 1}, 0.02, 0.08],
	"city": [{"fair": 2, "light": 4, "tan": 3, "olive": 2, "brown": 2, "dark": 1},
		{"black": 3, "dark": 4, "brown": 4, "blond": 2, "auburn": 1, "ash": 1}, 0.3, 0.2],
}

var age := 0.4          # 0 = jovem, 1 = idoso
var skin_name := ""
var hair_name := ""


## Aplica a aparência no modelo (nó com Body, HairShort... dentro). child = criança.
static func apply(model: Node, look_seed: int, region: String, child := false, guard := false) -> NpcLook:
	var me := NpcLook.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = look_seed
	var reg: Array = REGIONS.get(region, REGIONS["city"])
	me.age = 0.05 if child else clampf(pow(rng.randf(), 1.3) * 1.05, 0.0, 1.0)
	me.skin_name = _pick(rng, reg[0])
	me.hair_name = _pick(rng, reg[1])
	if me.age > 0.82:
		me.hair_name = "white" if rng.randf() < 0.6 else "grey"
	elif me.age > 0.62 and rng.randf() < 0.6:
		me.hair_name = "grey"
	var w := {}
	# rosto: um formato principal e um pouco de outro
	var f1: StringName = FACE_SHAPES[rng.randi() % 4]
	var f2: StringName = FACE_SHAPES[rng.randi() % 4]
	w[f1] = rng.randf_range(0.3, 0.85)
	if f2 != f1:
		w[f2] = rng.randf_range(0.0, 0.3)
	if rng.randf() < 0.8:
		w[NOSES[rng.randi() % 4]] = rng.randf_range(0.2, 0.9)
	if rng.randf() < 0.25:
		w[NOSES[rng.randi() % 4]] = rng.randf_range(0.1, 0.35)
	w[&"lips_full" if rng.randf() < 0.5 else &"lips_thin"] = rng.randf_range(0.0, 0.75)
	w[&"chin_strong" if rng.randf() < 0.55 else &"chin_weak"] = rng.randf_range(0.0, 0.8)
	w[&"brow_heavy"] = rng.randf_range(0.0, 0.7)
	w[&"cheekbones"] = rng.randf_range(0.0, 0.7)
	w[&"eyes_big" if rng.randf() < 0.5 else &"eyes_narrow"] = rng.randf_range(0.0, 0.55)
	if rng.randf() < 0.3:
		w[&"ears_big"] = rng.randf_range(0.2, 0.65)
	w[&"old"] = clampf((me.age - 0.35) * 1.5, 0.0, 1.0)
	# traços de origem (coerentes com o tom de pele sorteado)
	var dark_skin: float = {"fair": 0.0, "light": 0.05, "tan": 0.25, "olive": 0.4, "brown": 0.7, "dark": 1.0}[me.skin_name]
	w[&"eth_afr"] = clampf(rng.randf_range(0.0, float(reg[2]) * 2.0) * dark_skin, 0.0, 0.8)
	w[&"eth_asi"] = clampf(rng.randf_range(-0.2, float(reg[3]) * 2.5), 0.0, 0.6)
	# corpo: mais pesado ou mais magro
	var body := rng.randf()
	if body < 0.3:
		w[&"heavy"] = rng.randf_range(0.2, 0.85) * (0.4 if child else 1.0)
	elif body < 0.55:
		w[&"thin"] = rng.randf_range(0.2, 0.7)
	# pelos e marcas
	var hair_mesh := ""
	var r := rng.randf()
	var bald_k := 0.08 + me.age * 0.35
	if child:
		hair_mesh = "HairShort" if r < 0.6 else "HairLong"
	elif r < bald_k:
		hair_mesh = ""
	elif r < bald_k + 0.25:
		hair_mesh = "HairLong"
	else:
		hair_mesh = "HairShort"
	var face_hair := ""
	if not child and me.age > 0.12:
		var b := rng.randf()
		var beard_k := 0.75 if region == "desert" else 0.5
		if b < beard_k * 0.45:
			face_hair = "Beard"
		elif b < beard_k * 0.65:
			face_hair = "BeardLong" if me.age > 0.35 else "Beard"
		elif b < beard_k:
			face_hair = "Mustache"
	var scar := not child and rng.randf() < (0.3 if guard else 0.07)
	var cap := not child and hair_mesh != "HairLong" and rng.randf() < 0.3
	if region == "snow":
		cap = true    # no frio todo mundo de gorro de lã ou de pele (crianças também)
	var skin_c: Color = SKIN[me.skin_name] * rng.randf_range(0.96, 1.04)
	skin_c.a = 1.0
	var hair_c: Color = HAIR[me.hair_name].lerp(HAIR["grey"], clampf((me.age - 0.5) * 0.8, 0.0, 0.5) * rng.randf())
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		_shape(mi, w)
		match String(mi.name):
			"Body":
				_tint(mi, skin_c)
			"HairShort", "HairLong", "Beard", "BeardLong", "Mustache":
				var on := String(mi.name) == hair_mesh or String(mi.name) == face_hair
				mi.visible = on
				if on:
					_tint(mi, hair_c if String(mi.name) in ["HairShort", "HairLong"] else hair_c.darkened(0.08))
					if String(mi.name) == "HairLong":
						_sway_hair(mi, rng.randf() * TAU)
			"Scar":
				mi.visible = scar
			"Beanie":
				mi.visible = cap
				if cap and region == "snow":
					var wool: Array = [Color(0.45, 0.32, 0.22), Color(0.62, 0.58, 0.52), Color(0.5, 0.16, 0.12),
						Color(0.22, 0.26, 0.35), Color(0.8, 0.76, 0.68)]
					_tint(mi, wool[rng.randi() % wool.size()])
	return me


## Cabelo comprido com balanço (vento e movimento): troca o material por um que mexe os fios
## abaixo das orelhas, mantendo a cor/textura do original.
static func _sway_hair(mi: MeshInstance3D, phase: float) -> void:
	for s in mi.mesh.get_surface_count():
		var m := mi.get_active_material(s) as StandardMaterial3D
		if m == null:
			continue
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/hair_sway.gdshader")
		sm.set_shader_parameter(&"albedo_color", m.albedo_color)
		if m.albedo_texture:
			sm.set_shader_parameter(&"albedo_tex", m.albedo_texture)
			sm.set_shader_parameter(&"use_tex", true)
		sm.set_shader_parameter(&"roughness", m.roughness)
		sm.set_shader_parameter(&"phase", phase)
		mi.set_surface_override_material(s, sm)


static func _pick(rng: RandomNumberGenerator, table: Dictionary) -> String:
	var total := 0
	for k in table:
		total += int(table[k])
	var r := rng.randi_range(1, total)
	for k in table:
		r -= int(table[k])
		if r <= 0:
			return k
	return table.keys()[0]


static func _shape(mi: MeshInstance3D, w: Dictionary) -> void:
	if mi.mesh == null or mi.mesh.get_blend_shape_count() == 0:
		return
	for k in w:
		var i := mi.find_blend_shape_by_name(k)
		if i >= 0:
			mi.set_blend_shape_value(i, float(w[k]))


static func _tint(mi: MeshInstance3D, c: Color) -> void:
	for s in mi.mesh.get_surface_count():
		var m := mi.get_active_material(s) as StandardMaterial3D
		if m == null:
			continue
		var d := m.duplicate() as StandardMaterial3D
		d.albedo_color = c
		mi.set_surface_override_material(s, d)
