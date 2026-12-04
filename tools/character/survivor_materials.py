"""Materiais e texturas do sobrevivente: tudo procedural no Blender e "assado" (bake)
em texturas de imagem, que o glTF/Godot entendem. Nada de textura de terceiros."""
import os

import bpy
import numpy as np
from mathutils import Vector

def lin(c):
    """Cores escritas em sRGB (como num editor de imagem) -> linear (como o Blender usa)."""
    return tuple(x ** 2.2 for x in c)


SKIN = lin((0.72, 0.53, 0.42))
LIPS = lin((0.6, 0.38, 0.35))
BROWS = lin((0.17, 0.13, 0.1))
STUBBLE = lin((0.38, 0.3, 0.25))
HAIR = lin((0.13, 0.1, 0.08))

ZOMBIE = False
Z_SKIN = lin((0.5, 0.52, 0.44))      # pálida, acinzentada/esverdeada
Z_LIPS = lin((0.3, 0.22, 0.24))
BLOOD = lin((0.32, 0.03, 0.03))
BLOOD_DRY = lin((0.16, 0.04, 0.03))

Z_GARMENTS = {
    "Shirt": (lin((0.55, 0.52, 0.45)), 0.9, "cotton", 600.0, 0.8, 1024),   # camiseta que já foi branca
    "Pants": (lin((0.2, 0.24, 0.32)), 0.85, "twill", 700.0, 0.85, 1024),   # jeans
    "Boots": (lin((0.18, 0.14, 0.1)), 0.6, "leather", 120.0, 0.7, 512),
}

# Medieval: gibão acolchoado (o "Jacket"), túnica de linho, calça de lã, botas e capuz de couro,
# bolsa de viagem de couro.
GARMENTS = {
    #           cor base               rugosidade  padrão   escala  sujeira  textura
    "Jacket": (lin((0.36, 0.29, 0.2)), 0.85, "quilted", 26.0, 0.35, 1024),
    "Shirt": (lin((0.58, 0.53, 0.43)), 0.9, "cotton", 600.0, 0.25, 512),
    "Pants": (lin((0.24, 0.2, 0.16)), 0.88, "twill", 500.0, 0.4, 1024),
    "Boots": (lin((0.25, 0.16, 0.09)), 0.55, "leather", 120.0, 0.45, 1024),
    "Beanie": (lin((0.26, 0.18, 0.12)), 0.7, "leather", 150.0, 0.2, 512),
    "Backpack": (lin((0.33, 0.22, 0.13)), 0.65, "leather", 140.0, 0.4, 1024),
    "Holster": (lin((0.14, 0.11, 0.08)), 0.55, "leather", 150.0, 0.2, 256),
}
# Protagonista: peças a mais (cabelo, barba, cinto, braçadeiras, tiras das botas) e texturas
# maiores (pele 2048 com o rosto ocupando boa parte; gibão 2048).
HERO = False
HERO_EXTRA = {
    "Hair": (lin((0.15, 0.1, 0.07)), 0.62, "hair", 900.0, 0.0, 1024),
    "Beard": (lin((0.17, 0.12, 0.085)), 0.7, "hair", 1300.0, 0.0, 512),
    "Gear": (lin((0.34, 0.21, 0.11)), 0.55, "leather", 170.0, 0.3, 1024),
    "BootGear": (lin((0.27, 0.17, 0.09)), 0.55, "leather", 170.0, 0.35, 512),
}
METALS = {"GearMetal": lin((0.62, 0.58, 0.5)), "BootMetal": lin((0.55, 0.52, 0.46))}
BANDIT = False
# Bandido: gibão vermelho-escuro surrado, capuz preto, calça escura
B_GARMENTS = {
    "Jacket": (lin((0.3, 0.09, 0.07)), 0.85, "quilted", 22.0, 0.55, 1024),
    "Shirt": (lin((0.32, 0.29, 0.24)), 0.9, "cotton", 600.0, 0.5, 512),
    "Pants": (lin((0.13, 0.12, 0.11)), 0.88, "twill", 500.0, 0.55, 1024),
    "Boots": (lin((0.14, 0.1, 0.07)), 0.6, "leather", 120.0, 0.55, 512),
    "Beanie": (lin((0.08, 0.075, 0.07)), 0.9, "knit", 160.0, 0.35, 512),
    "Backpack": (lin((0.33, 0.22, 0.13)), 0.65, "leather", 140.0, 0.4, 512),
    "Holster": (lin((0.14, 0.11, 0.08)), 0.55, "leather", 150.0, 0.2, 256),
}
B_SKIN = lin((0.55, 0.39, 0.29))
VILLAGER = False
# Morador: túnica de lã clara (o jogo tinge por morador), camisa de linho, gorro de feltro
V_GARMENTS = {
    "Jacket": (lin((0.72, 0.7, 0.64)), 0.9, "twill", 420.0, 0.25, 1024),
    "Shirt": (lin((0.66, 0.62, 0.52)), 0.9, "cotton", 600.0, 0.2, 512),
    "Pants": (lin((0.3, 0.24, 0.17)), 0.88, "twill", 500.0, 0.35, 1024),
    "Boots": (lin((0.22, 0.15, 0.09)), 0.6, "leather", 120.0, 0.4, 512),
    "Beanie": (lin((0.4, 0.3, 0.2)), 0.85, "knit", 160.0, 0.2, 512),
    "Backpack": (lin((0.33, 0.22, 0.13)), 0.65, "leather", 140.0, 0.4, 512),
    "Holster": (lin((0.14, 0.11, 0.08)), 0.55, "leather", 150.0, 0.2, 256),
}
V_SKIN = lin((0.8, 0.63, 0.52))   # clara: o jogo escurece por morador (tom de pele da região)
# cabelos e barbas em cinza claro: o jogo tinge (preto, castanho, ruivo, loiro, grisalho)
V_GARMENTS["HairShort"] = (lin((0.7, 0.68, 0.66)), 0.75, "hair", 900.0, 0.0, 256)
V_GARMENTS["HairLong"] = (lin((0.7, 0.68, 0.66)), 0.75, "hair", 700.0, 0.0, 512)
V_GARMENTS["Beard"] = (lin((0.7, 0.68, 0.66)), 0.8, "hair", 1100.0, 0.0, 256)
V_GARMENTS["BeardLong"] = (lin((0.7, 0.68, 0.66)), 0.8, "hair", 900.0, 0.0, 256)
V_GARMENTS["Mustache"] = (lin((0.7, 0.68, 0.66)), 0.8, "hair", 1100.0, 0.0, 128)
V_GARMENTS["Scar"] = (lin((0.62, 0.36, 0.34)), 0.5, "cotton", 300.0, 0.0, 64)


# ---------------------------------------------------------------- pele

def paint_skin_features(body, used, base, skel, joint):
    """Pinta sobrancelhas, lábios e barba rala como cor por vértice (vira textura no bake)."""
    raw = {}
    for bone, pairs in skel.weights.items():
        for vi, w in pairs:
            raw.setdefault(vi, {})[bone] = w
    eyes = [joint("eye.L____head"), joint("eye.R____head")]
    mouth = (joint("jaw____tail") if "jaw____tail" in skel.joint_pos else eyes[0]) * 1.0
    attr = body.data.color_attributes.new("features", "FLOAT_COLOR", "POINT")
    # máscaras do rosto/corpo para a pele detalhada do protagonista:
    #   masks  r = vermelhidão (nariz, bochechas, orelhas, nós dos dedos)  g = testa (rugas)
    #          b = pés de galinha                                          a = veias (mãos/antebraços)
    #   masks2 r = barba rala   g = olheira   b = sobrancelha   a = cicatriz
    m1 = body.data.color_attributes.new("masks", "FLOAT_COLOR", "POINT")
    m2 = body.data.color_attributes.new("masks2", "FLOAT_COLOR", "POINT")
    nose_tip = (eyes[0] + eyes[1]) * 0.5 + Vector((0, -0.045, -0.042))
    # criar atributos realoca os dados: pega as referências de novo depois de criar todos
    attr = body.data.color_attributes["features"]
    m1 = body.data.color_attributes["masks"]
    m2 = body.data.color_attributes["masks2"]
    for li, vi in enumerate(used):
        co = body.data.vertices[li].co
        w = raw.get(vi, {})
        color = Vector(Z_SKIN if ZOMBIE else (B_SKIN if BANDIT else (V_SKIN if VILLAGER else SKIN)))
        lips = sum(x for b, x in w.items() if b.startswith("oris"))
        stubble = w.get("jaw", 0.0) + w.get("special04", 0.0) * 0.5
        brow = 0.0
        for e in eyes:
            dx = abs(co.x - e.x) / 0.03
            dz = (co.z - (e.z + 0.022)) / 0.009
            if co.y < e.y + 0.005 and dx < 1.0:
                brow = max(brow, max(0.0, 1.0 - dz * dz) * (1.0 - dx ** 4))
        hair = 0.0
        e0 = eyes[0]
        if w.get("head", 0.0) > 0.5 and co.z > e0.z - 0.035 and co.y > e0.y + 0.075:
            hair = min((co.y - (e0.y + 0.075)) / 0.03, 1.0)
        if HERO and w.get("head", 0.0) > 0.5 and not (abs(co.x) > 0.06 and co.z < e0.z + 0.04 and co.y > e0.y + 0.02):
            # couro cabeludo escurecido com linha do cabelo suave (as mechas cobrem por cima)
            k = min(max((co.y - (e0.y - 0.01)) / 0.09, 0.0), 1.0)
            hairline = e0.z + 0.078 - 0.016 - k * 0.1 - abs(co.x) * 0.15
            hair = max(hair, min(max((co.z - hairline + 0.004) / 0.022, 0.0), 1.0))
        if hair > 0.0:
            color = color.lerp(Vector(HAIR) * (1.25 if HERO else 1.0), hair * (0.97 if HERO else 0.9))
        if stubble > 0.25 and lips < 0.3:
            color = color.lerp(Vector(STUBBLE), min((stubble - 0.25) * 1.4, 0.45) * (0.55 if HERO else 1.0))
        if lips > 0.55:
            color = color.lerp(Vector(LIPS), min((lips - 0.55) * 1.5, 0.6))
        color = color.lerp(Vector(BROWS), min(brow * 1.2, 0.92) * (0.8 if HERO else 1.0))
        p3 = Vector((co.x, co.y, co.z))
        ec = (eyes[0] + eyes[1]) * 0.5
        head_w = w.get("head", 0.0) + w.get("jaw", 0.0) + sum(x for b, x in w.items() if b.startswith(("oris", "levator",
                                                                                              "orbicularis", "oculi", "risorius", "special")))
        hand_w = sum(x for b, x in w.items() if b.startswith(("finger", "wrist", "metacarpal")))
        fore_w = sum(x for b, x in w.items() if b.startswith("lowerarm"))
        red = 0.0
        red = max(red, max(0.0, 1.0 - (p3 - nose_tip).length / 0.025))                 # ponta do nariz
        for e in eyes:
            cheek = e + Vector((0.008 * (1 if e.x > 0 else -1), -0.012, -0.035))
            red = max(red, max(0.0, 1.0 - (p3 - cheek).length / 0.03) * 0.7)            # bochechas
            ear = Vector((0.072 * (1 if e.x > 0 else -1), e.y + 0.065, e.z - 0.01))
            red = max(red, max(0.0, 1.0 - (p3 - ear).length / 0.035) * 0.8)              # orelhas
        red = max(red, min(hand_w, 1.0) * 0.35)
        fore = 0.0
        if head_w > 0.5 and co.y < ec.y - 0.02 and ec.z + 0.03 < co.z < ec.z + 0.075:
            fore = min(1.0, (co.z - (ec.z + 0.03)) / 0.02) * max(0.0, 1.0 - abs(co.x) / 0.055)
        crow = 0.0
        for e in eyes:
            d = Vector((abs(co.x) - (abs(e.x) + 0.028), co.y - e.y, co.z - e.z))
            crow = max(crow, max(0.0, 1.0 - d.length / 0.016))
        veins = min(hand_w + fore_w * 0.8, 1.0)
        under = 0.0
        for e in eyes:
            d = Vector((co.x - e.x, (co.y - e.y) * 0.6, (co.z - (e.z - 0.016)) * 1.8))
            under = max(under, max(0.0, 1.0 - d.length / 0.02))
        scar = 0.0
        e0 = eyes[0]   # cicatriz fininha cortando a sobrancelha esquerda
        if co.y < e0.y + 0.005 and co.x > 0:
            t = (co.z - (e0.z + 0.004)) / 0.03
            if 0.0 < t < 1.0 and abs(co.x - (e0.x + 0.01 - t * 0.006)) < 0.0022:
                scar = 1.0 - abs(t - 0.5) * 1.6
        m1.data[li].color = (red, fore, crow, veins)
        m2.data[li].color = (max(0.0, min((stubble - 0.18) * 1.6, 1.0)) if lips < 0.3 else 0.0, under, brow, max(scar, 0.0))
        if ZOMBIE:
            # boca e queixo sujos de sangue, olheiras escuras, veias e hematomas
            from mathutils import noise
            mouth_w = lips + stubble * 0.8
            drip = noise.noise(Vector((co.x * 60.0, co.y * 60.0, 3.0))) * 0.5 + 0.5
            if mouth_w > 0.35:
                color = color.lerp(Vector(BLOOD), min((mouth_w - 0.35) * 1.6 * (0.5 + drip), 0.92))
            for e in eyes:
                d = (Vector((co.x, co.y, co.z)) - e).length
                if d < 0.035 and co.z < e.z:
                    color = color.lerp(lin((0.22, 0.17, 0.2)), (1 - d / 0.035) * 0.75)
            bruise = noise.noise(co * 14.0 + Vector((5.0, 1.0, 2.0)))
            if bruise > 0.35:
                color = color.lerp(lin((0.3, 0.3, 0.33)), min((bruise - 0.35) * 2.0, 0.55))
            gash = noise.noise(co * 22.0 + Vector((9.0, 4.0, 7.0)))
            if gash > 0.55:
                color = color.lerp(Vector(BLOOD_DRY), min((gash - 0.55) * 4.0, 0.9))
        attr.data[li].color = (color.x, color.y, color.z, 1.0)


# ---------------------------------------------------------------- utilidades de nós

def _nodes(mat):
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    return nt


def _coord(nt, kind="Object"):
    tc = nt.nodes.new("ShaderNodeTexCoord")
    return tc.outputs[kind]


def _noise(nt, vec, scale, detail=6.0, rough=0.55):
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = rough
    nt.links.new(vec, n.inputs["Vector"])
    return n.outputs["Fac"]


def _math(nt, op, a, b=None, clamp=False):
    m = nt.nodes.new("ShaderNodeMath")
    m.operation = op
    m.use_clamp = clamp
    for i, x in enumerate((a, b)):
        if x is None:
            continue
        if isinstance(x, (int, float)):
            m.inputs[i].default_value = x
        else:
            nt.links.new(x, m.inputs[i])
    return m.outputs[0]


def _mix(nt, fac, a, b, blend="MIX"):
    m = nt.nodes.new("ShaderNodeMix")
    m.data_type = "RGBA"
    m.blend_type = blend
    m.clamp_result = True
    for sock, val in ((m.inputs[0], fac), (m.inputs[6], a), (m.inputs[7], b)):
        if isinstance(val, (int, float)):
            sock.default_value = val
        elif isinstance(val, tuple):
            sock.default_value = (*val, 1.0) if len(val) == 3 else val
        else:
            nt.links.new(val, sock)
    return m.outputs[2]


def _wave(nt, vec, scale, axis, profile="SIN", distortion=0.0):
    w = nt.nodes.new("ShaderNodeTexWave")
    w.wave_type = "BANDS"
    w.bands_direction = axis
    w.wave_profile = profile
    w.inputs["Scale"].default_value = scale
    w.inputs["Distortion"].default_value = distortion
    nt.links.new(vec, w.inputs["Vector"])
    return w.outputs["Fac"]


def _pattern(nt, kind, scale):
    """Retorna (fator de cor 0..1, altura para relevo)."""
    vec = _coord(nt)
    if kind == "canvas":
        a = _wave(nt, vec, scale, "X")
        b = _wave(nt, vec, scale, "Z")
        h = _math(nt, "MULTIPLY", _math(nt, "ADD", a, b), 0.5)
    elif kind == "twill":
        h = _wave(nt, vec, scale, "DIAGONAL")
    elif kind == "knit":
        h = _wave(nt, vec, scale, "X", "SAW", 2.0)
    elif kind == "leather":
        h = _noise(nt, vec, scale, 8.0, 0.7)
    elif kind == "quilted" and HERO:
        # gibão do protagonista: losangos grandes (~7 cm) estufados, costura funda e fina entre eles
        a = _wave(nt, vec, 9.0, "DIAGONAL", "TRI")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(vec, sep.inputs[0])
        comb = nt.nodes.new("ShaderNodeCombineXYZ")
        nt.links.new(_math(nt, "MULTIPLY", sep.outputs["X"], -1.0), comb.inputs[0])
        nt.links.new(sep.outputs["Y"], comb.inputs[1])
        nt.links.new(sep.outputs["Z"], comb.inputs[2])
        b2 = _wave(nt, comb.outputs[0], 9.0, "DIAGONAL", "TRI")
        pill = _math(nt, "MINIMUM", a, b2)
        h = _math(nt, "POWER", _math(nt, "MINIMUM", _math(nt, "MULTIPLY", pill, 2.2), 1.0), 0.45)
    elif kind == "quilted":
        # gibão acolchoado: losangos costurados (duas diagonais) estufados entre as costuras
        a = _wave(nt, vec, scale, "DIAGONAL")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(vec, sep.inputs[0])
        comb = nt.nodes.new("ShaderNodeCombineXYZ")
        nt.links.new(_math(nt, "MULTIPLY", sep.outputs["X"], -1.0), comb.inputs[0])
        nt.links.new(sep.outputs["Y"], comb.inputs[1])
        nt.links.new(sep.outputs["Z"], comb.inputs[2])
        b2 = _wave(nt, comb.outputs[0], scale, "DIAGONAL")
        h = _math(nt, "MULTIPLY", a, b2)
    elif kind == "hair":
        # fios: ondas finas na vertical, bem distorcidas, e mechas mais claras/escuras
        strands = _wave(nt, vec, scale, "Z", "SIN", 6.0)
        locks = _noise(nt, vec, scale * 0.04, 3.0, 0.6)
        h = _math(nt, "ADD", _math(nt, "MULTIPLY", strands, 0.6), _math(nt, "MULTIPLY", locks, 0.4))
    else:  # cotton
        h = _noise(nt, vec, scale, 4.0, 0.5)
    return h, h


def _build_fabric(mat, color, roughness, kind, scale, dirt, zipper=False):
    nt = _nodes(mat)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    weave, height = _pattern(nt, kind, scale)
    vec = _coord(nt)
    # variação de cor em grande escala (desbotado) + manchas de sujeira
    fade = _noise(nt, vec, 3.0, 4.0, 0.6)
    grime = _math(nt, "GREATER_THAN", _noise(nt, vec, 7.0, 8.0, 0.65), 0.58)
    dark = tuple(c * 0.55 for c in color)
    light = tuple(min(c * 1.25 + 0.02, 1.0) for c in color)
    col = _mix(nt, fade, dark, light)
    col = _mix(nt, _math(nt, "MULTIPLY", weave, 0.22 if (HERO and kind == "quilted") else 0.08), col, (0.0, 0.0, 0.0))
    mud = lin((0.3, 0.26, 0.2))
    col = _mix(nt, _math(nt, "MULTIPLY", grime, dirt * 0.6), col, mud)
    if ZOMBIE:
        # manchas grandes de sangue seco + respingos de sangue mais vivo
        stain = _math(nt, "GREATER_THAN", _noise(nt, vec, 4.0, 6.0, 0.7), 0.64)
        splat = _math(nt, "GREATER_THAN", _noise(nt, vec, 25.0, 4.0, 0.6), 0.68)
        col = _mix(nt, _math(nt, "MULTIPLY", stain, 0.85), col, BLOOD_DRY)
        col = _mix(nt, _math(nt, "MULTIPLY", splat, 0.8), col, BLOOD)
        soot = _math(nt, "GREATER_THAN", _noise(nt, vec, 11.0, 5.0, 0.6), 0.52)
        col = _mix(nt, _math(nt, "MULTIPLY", soot, 0.5), col, lin((0.12, 0.1, 0.08)))
    if zipper:
        # zíper e vista: faixa escura vertical no centro da frente
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(vec, sep.inputs[0])
        band = _math(nt, "LESS_THAN", _math(nt, "ABSOLUTE", sep.outputs["X"]), 0.007)
        front = _math(nt, "LESS_THAN", sep.outputs["Y"], 0.0)
        col = _mix(nt, _math(nt, "MULTIPLY", band, front), col, lin((0.08, 0.08, 0.07)))
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = roughness
    # relevo: trama + rugas
    wrinkles = _noise(nt, vec, 14.0, 3.0, 0.5)
    hsum = _math(nt, "ADD", _math(nt, "MULTIPLY", height, 0.55 if (HERO and kind == "quilted") else 0.15), wrinkles)
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.25
    bump.inputs["Distance"].default_value = 0.004
    nt.links.new(hsum, bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return nt, bsdf


def _build_skin(mat):
    nt = _nodes(mat)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    attr = nt.nodes.new("ShaderNodeAttribute")
    attr.attribute_name = "features"
    vec = _coord(nt)
    blotch = _noise(nt, vec, 30.0, 4.0, 0.5)          # manchas avermelhadas
    pores = _noise(nt, vec, 900.0, 2.0, 0.5)          # poros
    blot_col = lin((0.35, 0.38, 0.4)) if ZOMBIE else lin((0.7, 0.45, 0.4))
    col = _mix(nt, _math(nt, "MULTIPLY", blotch, 0.25 if ZOMBIE else 0.08), attr.outputs["Color"], blot_col, "MIX")
    col = _mix(nt, _math(nt, "MULTIPLY", pores, 0.08), col, (0.0, 0.0, 0.0), "MIX")
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.55
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.12
    bump.inputs["Distance"].default_value = 0.001
    nt.links.new(_math(nt, "ADD", pores, _math(nt, "MULTIPLY", blotch, 0.3)), bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return nt, bsdf


def _voronoi(nt, vec, scale, feature="F1"):
    v = nt.nodes.new("ShaderNodeTexVoronoi")
    v.feature = feature
    v.inputs["Scale"].default_value = scale
    nt.links.new(vec, v.inputs["Vector"])
    return v.outputs["Distance"]


def _sep(nt, color_socket):
    s = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(color_socket, s.inputs[0])
    return s


def _build_skin_hero(mat):
    """Pele do protagonista: poros (células pequenas), textura fina, rugas da testa e pés de
    galinha, vermelhidão no nariz/bochechas/orelhas/dedos, olheira, veias nas mãos, barba rala
    em pontinhos, sobrancelha em fios, sardas e pintas raras, cicatriz fina. Rugosidade varia
    (testa e nariz mais oleosos, lábios brilhantes, barba fosca)."""
    nt = _nodes(mat)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    feat = nt.nodes.new("ShaderNodeAttribute")
    feat.attribute_name = "features"
    a1 = nt.nodes.new("ShaderNodeAttribute")
    a1.attribute_name = "masks"
    a2 = nt.nodes.new("ShaderNodeAttribute")
    a2.attribute_name = "masks2"
    m1 = _sep(nt, a1.outputs["Color"])
    m2 = _sep(nt, a2.outputs["Color"])
    alpha1 = a1.outputs["Alpha"]
    alpha2 = a2.outputs["Alpha"]
    vec = _coord(nt)
    pores = _math(nt, "SMOOTHSTEP" if False else "MULTIPLY", _voronoi(nt, vec, 1700.0), 1.0)
    pore_dark = _math(nt, "LESS_THAN", pores, 0.22)
    fine = _noise(nt, vec, 420.0, 3.0, 0.55)
    blotch = _noise(nt, vec, 28.0, 4.0, 0.5)
    # rugas: ondas horizontais (testa) e em leque (canto do olho), bem suaves
    sx = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(vec, sx.inputs[0])
    lines_fore = _wave(nt, vec, 55.0, "Z", "SIN", 4.0)
    lines_crow = _wave(nt, vec, 160.0, "Y", "SIN", 3.0)
    stub = _math(nt, "LESS_THAN", _voronoi(nt, vec, 2600.0), 0.16)
    brow_hairs = _wave(nt, vec, 520.0, "X", "SAW", 9.0)
    veins = _math(nt, "LESS_THAN", _math(nt, "ABSOLUTE", _math(nt, "SUBTRACT", _noise(nt, vec, 38.0, 3.0, 0.5), 0.5)), 0.018)
    freck = _math(nt, "LESS_THAN", _voronoi(nt, vec, 90.0), 0.035)
    col = feat.outputs["Color"]
    # manchinhas e tom irregular
    col = _mix(nt, _math(nt, "MULTIPLY", blotch, 0.1), col, lin((0.7, 0.45, 0.4)))
    # vermelhidão
    col = _mix(nt, _math(nt, "MULTIPLY", m1.outputs["Red"], 0.32), col, lin((0.72, 0.36, 0.32)))
    # olheira (um pouco mais escura e arroxeada)
    col = _mix(nt, _math(nt, "MULTIPLY", m2.outputs["Green"], 0.22), col, lin((0.42, 0.32, 0.33)))
    # veias azuladas bem discretas nas mãos e antebraços
    col = _mix(nt, _math(nt, "MULTIPLY", veins, _math(nt, "MULTIPLY", alpha1, 0.16)), col, lin((0.42, 0.45, 0.55)))
    # barba rala: pontinhos escuros onde a barba nasce
    col = _mix(nt, _math(nt, "MULTIPLY", stub, _math(nt, "MULTIPLY", m2.outputs["Red"], 0.45)), col, lin((0.14, 0.1, 0.08)))
    # sobrancelha em fios
    col = _mix(nt, _math(nt, "MULTIPLY", _math(nt, "GREATER_THAN", brow_hairs, 0.55),
                         _math(nt, "MULTIPLY", m2.outputs["Blue"], 0.85)), col, lin((0.08, 0.06, 0.045)))
    # sardas/pintas (raras)
    col = _mix(nt, _math(nt, "MULTIPLY", freck, 0.25), col, lin((0.45, 0.3, 0.22)))
    # cicatriz: risca mais clara e rosada
    col = _mix(nt, _math(nt, "MULTIPLY", alpha2, 0.7), col, lin((0.82, 0.62, 0.56)))
    # poros e textura fina escurecem um tiquinho
    col = _mix(nt, _math(nt, "MULTIPLY", pore_dark, 0.07), col, (0.0, 0.0, 0.0))
    col = _mix(nt, _math(nt, "MULTIPLY", fine, 0.05), col, (0.0, 0.0, 0.0))
    nt.links.new(col, bsdf.inputs["Base Color"])
    # rugosidade: 0,52 de base; testa/nariz 0,4; barba 0,62
    rough = _math(nt, "ADD", 0.52, _math(nt, "MULTIPLY", m2.outputs["Red"], 0.1))
    rough = _math(nt, "SUBTRACT", rough, _math(nt, "MULTIPLY", m1.outputs["Green"], 0.12))
    rough = _math(nt, "SUBTRACT", rough, _math(nt, "MULTIPLY", m1.outputs["Red"], 0.08))
    rough = _math(nt, "ADD", rough, _math(nt, "MULTIPLY", fine, 0.08))
    nt.links.new(rough, bsdf.inputs["Roughness"])
    # relevo: poros, textura fina, rugas mascaradas, cicatriz
    h = _math(nt, "ADD", _math(nt, "MULTIPLY", pore_dark, -0.3), _math(nt, "MULTIPLY", fine, 0.12))
    h = _math(nt, "ADD", h, _math(nt, "MULTIPLY", lines_fore, _math(nt, "MULTIPLY", m1.outputs["Green"], 0.7)))
    h = _math(nt, "ADD", h, _math(nt, "MULTIPLY", lines_crow, _math(nt, "MULTIPLY", m1.outputs["Blue"], 0.6)))
    h = _math(nt, "ADD", h, _math(nt, "MULTIPLY", alpha2, 0.8))
    h = _math(nt, "ADD", h, _math(nt, "MULTIPLY", veins, _math(nt, "MULTIPLY", alpha1, 0.5)))
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.12
    bump.inputs["Distance"].default_value = 0.0005
    nt.links.new(h, bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return nt, bsdf


def _hero_skin_uv(ob):
    """UV nova com o ROSTO grande: a cabeça é desembrulhada separada do resto (ilhas inteiras)
    e aumentada 2,4x antes de arrumar tudo — a cabeça ganha ~5x mais pixels na mesma textura."""
    import bmesh
    _select_only(ob)
    for uv in list(ob.data.uv_layers):
        ob.data.uv_layers.remove(uv)
    ob.data.uv_layers.new(name="UVMap")
    names = {g.index: g.name for g in ob.vertex_groups}
    headish = set()
    for v in ob.data.vertices:
        hw = sum(g.weight for g in v.groups if names[g.group] in ("head", "jaw", "neck03", "neck02"))
        if hw > 0.5:
            headish.add(v.index)
    head_faces = {p.index for p in ob.data.polygons if all(vi in headish for vi in p.vertices)}
    bpy.ops.object.mode_set(mode="EDIT")
    for want_head in (True, False):
        bm = bmesh.from_edit_mesh(ob.data)
        for f in bm.faces:
            f.select = (f.index in head_faces) == want_head
        bmesh.update_edit_mesh(ob.data)
        bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.006)
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = ob.data.uv_layers.active.data
    loops = [li for p in ob.data.polygons if p.index in head_faces for li in p.loop_indices]
    if loops:
        for i in loops:
            uv[i].uv.x = 0.5 + (uv[i].uv.x - 0.5) * 2.4
            uv[i].uv.y = 0.5 + (uv[i].uv.y - 0.5) * 2.4
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")


def _build_hair_cards(mat):
    """Mechas: textura de fios com transparência (recorte), sem bake."""
    nt = _nodes(mat)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    import hero_detail as hd
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(hd.hair_strand_texture("/tmp/alone_days_hair_strands.png"))
    tex.image.pack()
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    bsdf.inputs["Roughness"].default_value = 0.55
    mat.blend_method = "CLIP" if hasattr(mat, "blend_method") else mat.blend_method
    if hasattr(mat, "alpha_threshold"):
        mat.alpha_threshold = 0.35
    if hasattr(mat, "surface_render_method"):
        mat.surface_render_method = "DITHERED"
    mat.use_backface_culling = False


def _build_metal(mat, color):
    nt = _nodes(mat)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    bsdf.inputs["Base Color"].default_value = color + (1.0,)
    bsdf.inputs["Metallic"].default_value = 0.9
    bsdf.inputs["Roughness"].default_value = 0.38


# ---------------------------------------------------------------- bake

def _select_only(ob):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def _smart_uv(ob):
    _select_only(ob)
    for uv in list(ob.data.uv_layers):
        ob.data.uv_layers.remove(uv)
    ob.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.006)
    bpy.ops.object.mode_set(mode="OBJECT")


def _bake(ob, nt, size, name, roughness, rough_map=False):
    _select_only(ob)
    albedo = bpy.data.images.new(f"{name}_albedo", size, size)
    normal = bpy.data.images.new(f"{name}_normal", size, size)
    normal.colorspace_settings.name = "Non-Color"
    node = nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = node
    scene = bpy.context.scene
    scene.render.bake.margin = 8
    node.image = albedo
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"})
    node.image = normal
    bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT")
    rough_img = None
    if rough_map:
        rough_img = bpy.data.images.new(f"{name}_rough", size // 2, size // 2)
        rough_img.colorspace_settings.name = "Non-Color"
        node.image = rough_img
        bpy.ops.object.bake(type="ROUGHNESS")
    for img in (albedo, normal) + ((rough_img,) if rough_img else ()):
        img.pack()
    # Material final (simples, só imagens) que o glTF exporta
    mat = ob.active_material
    nt2 = _nodes(mat)
    out = nt2.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt2.nodes.new("ShaderNodeBsdfPrincipled")
    nt2.links.new(bsdf.outputs[0], out.inputs[0])
    t_alb = nt2.nodes.new("ShaderNodeTexImage")
    t_alb.image = albedo
    t_nrm = nt2.nodes.new("ShaderNodeTexImage")
    t_nrm.image = normal
    nmap = nt2.nodes.new("ShaderNodeNormalMap")
    nt2.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])
    nt2.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt2.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = roughness
    if rough_img:
        # glTF: rugosidade vai no canal verde da textura metálica/rugosa
        t_r = nt2.nodes.new("ShaderNodeTexImage")
        t_r.image = rough_img
        t_r.image.colorspace_settings.name = "Non-Color"
        sep = nt2.nodes.new("ShaderNodeSeparateColor")
        nt2.links.new(t_r.outputs["Color"], sep.inputs[0])
        nt2.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])


def apply_all(meshes, base, region):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    for ob in meshes:
        # sombreamento suave ANTES do bake: senão o mapa de relevo "grava" as facetas dos triângulos
        for poly in ob.data.polygons:
            poly.use_smooth = True
        name = ob.name
        mat = bpy.data.materials.new(name)
        ob.data.materials.clear()
        ob.data.materials.append(mat)
        if name == "Body" and HERO:
            _hero_skin_uv(ob)
            nt, _ = _build_skin_hero(mat)
            _bake(ob, nt, 2048, "skin", 0.52, rough_map=True)
        elif name == "Body":
            nt, _ = _build_skin(mat)
            _bake(ob, nt, 1024, "skin", 0.55)
        elif name == "Eyes":
            _build_eyes(mat)
        elif name == "HairCards":
            _build_hair_cards(mat)
        elif name in METALS:
            _build_metal(mat, METALS[name])
        else:
            table = Z_GARMENTS if ZOMBIE else B_GARMENTS if BANDIT else V_GARMENTS if VILLAGER else dict(GARMENTS, **HERO_EXTRA)
            color, rough, kind, scale, dirt, size = table[name]
            if HERO and name == "Jacket":
                size = 2048
            _smart_uv(ob)
            nt, _ = _build_fabric(mat, color, rough, kind, scale, dirt, zipper=False)
            _bake(ob, nt, size, name.lower(), rough)


MH_DATA = ""


def _recolored_eye():
    """Escurece a íris (a original fica avermelhada de longe) e salva uma cópia."""
    from PIL import Image
    src = os.path.join(MH_DATA, "eyes", "materials", "brown_eye.png")
    im = np.asarray(Image.open(src).convert("RGB")).astype(np.float32) / 255.0
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    iris = np.clip((r - g * 1.15) * 4.0, 0.0, 1.0)[..., None]
    target = np.array([0.22, 0.15, 0.1], dtype=np.float32) * (0.5 + im.mean(axis=2, keepdims=True))
    if ZOMBIE:
        target = np.array([0.7, 0.72, 0.68], dtype=np.float32) * (0.6 + 0.4 * im.mean(axis=2, keepdims=True))
    out = im * (1 - iris) + target * iris
    path = "/tmp/alone_days_eye_z.png" if ZOMBIE else "/tmp/alone_days_eye.png"
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(path)
    return path


def _build_eyes(mat):
    nt = _nodes(mat)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(_recolored_eye())
    tex.image.pack()
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.15
