"""Modelos 3D das armas e munição do ALONE DAYS, gerados por código no Blender.

Uso: ~/blender-venv/bin/python tools/character/build_weapons.py <pasta de saída dos .glb> <pasta dos ícones>

Convenção de cada arma (no Blender): origem = centro da empunhadura (onde a mão fecha),
+Z = eixo do polegar (o cabo atravessa o punho nessa direção; taco/chave crescem para +Z),
+Y = frente (cano da pistola). No Godot isso vira: +Y = polegar, -Z = frente.
"""
import math
import os
import sys

import bpy  # precisa vir antes de bmesh/mathutils
import bmesh
from mathutils import Matrix, Vector

OUT = sys.argv[-2] if len(sys.argv) > 2 else "assets/models/weapons"
ICONS = sys.argv[-1] if len(sys.argv) > 2 else "assets/icons/items"


def lin(c):
    return tuple(x ** 2.2 for x in c)


def material(name, color, rough, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*lin(color), 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return m


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


class Builder:
    """Junta várias peças (cada uma com seu material) num único objeto."""

    def __init__(self, name):
        self.bm = bmesh.new()
        self.name = name
        self.mats = []

    def _mat_index(self, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        return self.mats.index(mat)

    def _finish_part(self, verts, mat, bevel=0.0, segments=2):
        idx = self._mat_index(mat)
        faces = {f for v in verts for f in v.link_faces}
        for f in faces:
            f.material_index = idx
            f.smooth = True
        if bevel > 0:
            edges = list({e for v in verts for e in v.link_edges})
            bmesh.ops.bevel(self.bm, geom=edges, offset=bevel, segments=segments, affect="EDGES", profile=0.5)

    def box(self, center, size, mat, bevel=0.002, rot=None):
        geom = bmesh.ops.create_cube(self.bm, size=1.0)
        vs = geom["verts"]
        r = rot if rot is not None else Matrix.Identity(3)
        for v in vs:
            local = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
            v.co = r @ local + Vector(center)
        self._finish_part(vs, mat, bevel)
        return vs

    def lathe(self, profile, mat, segments=16, axis_rot=None, offset=Vector(), cap=True):
        """profile: lista de (raio, z). Gira em torno de Z."""
        rings = []
        for r, z in profile:
            ring = []
            for i in range(segments):
                a = 2 * math.pi * i / segments
                co = Vector((r * math.cos(a), r * math.sin(a), z))
                if axis_rot is not None:
                    co = axis_rot @ co
                ring.append(self.bm.verts.new(co + offset))
            rings.append(ring)
        allv = [v for ring in rings for v in ring]
        for a, b in zip(rings, rings[1:]):
            for i in range(segments):
                j = (i + 1) % segments
                self.bm.faces.new((a[i], a[j], b[j], b[i]))
        for ring, flip in ((rings[0], True), (rings[-1], False)) if cap else ():
            f = self.bm.faces.new(list(reversed(ring)) if flip else ring)
        self.bm.normal_update()
        self._finish_part(allv, mat)
        return allv

    def cylinder(self, center, radius, depth, mat, axis="Z", segments=12):
        rot = {"Z": Matrix.Identity(3), "X": Matrix.Rotation(math.pi / 2, 3, "Y"),
               "Y": Matrix.Rotation(math.pi / 2, 3, "X")}[axis]
        return self.lathe([(radius, -depth / 2), (radius, depth / 2)], mat, segments, rot, Vector(center))

    def build(self):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


# ---------------------------------------------------------------- armas

def baseball_bat():
    wood = material("Madeira", (0.62, 0.45, 0.28), 0.55)
    tape = material("Fita", (0.08, 0.08, 0.08), 0.9)
    dark = material("MadeiraEscura", (0.35, 0.22, 0.13), 0.6)
    b = Builder("BaseballBat")
    # pomo (knob), cabo com fita, afunilamento e corpo do taco
    b.lathe([(0.0, -0.085), (0.02, -0.084), (0.028, -0.078), (0.026, -0.07), (0.014, -0.064)], dark, 20)
    b.lathe([(0.0135, -0.066), (0.0135, 0.16)], tape, 16)
    b.lathe([(0.0128, 0.155), (0.0132, 0.25), (0.017, 0.36), (0.026, 0.46), (0.032, 0.55), (0.034, 0.65),
             (0.0335, 0.73), (0.03, 0.755), (0.02, 0.763), (0.0, 0.765)], wood, 20)
    # marcas de uso (manchas escuras) feitas como anéis finos
    for z in (0.52, 0.61):
        b.lathe([(0.0342, z), (0.0342, z + 0.006)], dark, 20)
    ob = b.build()
    ob.data.transform(Matrix.Translation((0, 0, -0.1)))  # origem = mão direita; a esquerda fica 9 cm abaixo
    return ob


def pipe_wrench():
    red = material("PinturaVermelha", (0.55, 0.08, 0.06), 0.45, 0.2)
    steel = material("Aco", (0.45, 0.45, 0.47), 0.4, 0.95)
    dark_steel = material("AcoEscuro", (0.2, 0.2, 0.21), 0.5, 0.9)
    b = Builder("PipeWrench")
    # cabo em perfil "I"
    b.box((0, 0, 0.08), (0.02, 0.034, 0.3), red, 0.004)
    b.box((0, 0, 0.08), (0.032, 0.01, 0.3), red, 0.003)
    b.cylinder((0, 0, -0.06), 0.007, 0.034, dark_steel, "X")  # furo de pendurar
    # corpo da cabeça (moldura de aço)
    b.box((0, 0.004, 0.27), (0.042, 0.05, 0.09), steel, 0.004)
    # mandíbula fixa (inferior) com dentes
    b.box((0, 0.05, 0.3), (0.036, 0.075, 0.03), dark_steel, 0.004)
    for i in range(6):
        b.box((0, 0.024 + i * 0.01, 0.318), (0.035, 0.005, 0.008), steel, 0.0)
    # mandíbula móvel em gancho (superior) com dentes
    b.box((0, -0.008, 0.35), (0.03, 0.022, 0.09), dark_steel, 0.004)
    b.box((0, 0.042, 0.388), (0.034, 0.08, 0.028), dark_steel, 0.004)
    for i in range(6):
        b.box((0, 0.024 + i * 0.01, 0.37), (0.033, 0.005, 0.008), steel, 0.0)
    # porca de ajuste serrilhada
    b.lathe([(0.0, 0.252), (0.024, 0.253), (0.026, 0.26), (0.026, 0.282), (0.024, 0.289), (0.0, 0.29)],
            steel, 24, offset=Vector((0, -0.024, 0)))
    for i in range(12):
        a = 2 * math.pi * i / 12
        b.box((math.cos(a) * 0.026, -0.024 + math.sin(a) * 0.026, 0.271), (0.004, 0.004, 0.03), steel, 0.0)
    ob = b.build()
    ob.data.transform(Matrix.Translation((0, 0, -0.11)))
    return ob


def pistol():
    poly = material("Polimero", (0.07, 0.07, 0.075), 0.65)
    slide_m = material("Ferrolho", (0.12, 0.12, 0.13), 0.35, 0.85)
    metal = material("MetalEscuro", (0.25, 0.25, 0.26), 0.4, 0.9)
    b = Builder("Pistol")
    tilt = Matrix.Rotation(math.radians(-16), 3, "X")  # empunhadura inclinada para trás
    # empunhadura com textura (faixas), base do carregador
    b.box((0, -0.004, -0.01), (0.03, 0.046, 0.105), poly, 0.006, tilt)
    b.box((0, -0.02, -0.066), (0.032, 0.05, 0.01), metal, 0.002, tilt)
    # armação (frame) e guarda-mato
    b.box((0, 0.052, 0.055), (0.028, 0.15, 0.022), poly, 0.004)
    b.box((0, 0.058, 0.022), (0.022, 0.006, 0.042), poly, 0.002)     # frente do guarda-mato
    b.box((0, 0.035, 0.003), (0.022, 0.05, 0.006), poly, 0.002)      # base do guarda-mato
    b.box((0, 0.024, 0.028), (0.006, 0.006, 0.022), metal, 0.001)    # gatilho
    # ferrolho (slide) com serrilhado traseiro e janela de ejeção
    b.box((0, 0.05, 0.083), (0.026, 0.19, 0.034), slide_m, 0.003)
    for i in range(6):
        b.box((0, -0.03 + i * 0.006, 0.083), (0.0265, 0.002, 0.028), metal, 0.0)
    b.box((-0.0125, 0.07, 0.088), (0.003, 0.04, 0.014), metal, 0.0)
    b.cylinder((0, 0.146, 0.08), 0.0065, 0.006, metal, "Y")          # boca do cano
    # miras
    b.box((0, 0.135, 0.103), (0.004, 0.006, 0.006), metal, 0.0)
    b.box((0, -0.035, 0.103), (0.018, 0.006, 0.007), metal, 0.0)
    ob = b.build()
    muzzle = bpy.data.objects.new("Muzzle", None)
    muzzle.location = (0, 0.152, 0.08)
    muzzle.parent = ob
    bpy.context.scene.collection.objects.link(muzzle)
    return ob


def axe():
    """Machado de lenhador: cabo de madeira curvado, cabeça de aço com fio voltado para +Y (frente)."""
    wood = material("CaboMachado", (0.55, 0.38, 0.22), 0.6)
    grip = material("CaboEscuro", (0.32, 0.2, 0.11), 0.7)
    steel = material("CabecaMachado", (0.3, 0.3, 0.31), 0.45, 0.9)
    edge = material("FioMachado", (0.7, 0.7, 0.72), 0.25, 1.0)
    rust = material("Ferrugem", (0.35, 0.18, 0.08), 0.8, 0.3)
    b = Builder("Axe")
    # cabo: engrossa na ponta de baixo (pomo) e sob a cabeça
    b.lathe([(0.0, -0.13), (0.019, -0.128), (0.021, -0.11), (0.016, -0.09), (0.015, 0.1)], grip, 14)
    b.lathe([(0.015, 0.095), (0.0155, 0.3), (0.017, 0.45), (0.019, 0.52), (0.019, 0.6), (0.0, 0.602)], wood, 14)
    # cabeça: olho (encaixe no cabo) + lâmina que alarga até o fio
    b.box((0, -0.005, 0.55), (0.034, 0.05, 0.075), steel, 0.004)
    b.box((0, -0.045, 0.55), (0.03, 0.04, 0.05), steel, 0.003)       # costas (martelo)
    pts = [(0.02, 0.0), (0.075, -0.03), (0.13, -0.055), (0.135, 0.075), (0.075, 0.05), (0.02, 0.035)]
    verts = []
    for side in (-1, 1):
        for y, dz in pts:
            th = 0.012 if y < 0.1 else 0.004  # afina em direção ao fio
            verts.append(b.bm.verts.new((side * th, y, 0.55 + dz)))
    n = len(pts)
    b.bm.faces.new(verts[:n])
    b.bm.faces.new(list(reversed(verts[n:])))
    for i in range(n):
        j = (i + 1) % n
        b.bm.faces.new((verts[i], verts[j], verts[n + j], verts[n + i]))
    b._finish_part(verts, steel)
    b.box((0, 0.136, 0.56), (0.006, 0.012, 0.125), edge, 0.001)     # fio afiado e brilhante
    b.box((0.0125, 0.06, 0.55), (0.001, 0.03, 0.03), rust, 0.0)     # mancha de ferrugem
    ob = b.build()
    ob.data.transform(Matrix.Translation((0, 0, -0.02)))  # origem = mão direita, perto do pomo
    return ob


def _log(b, center, length, radius, rot, bark, grain, seed, segments=9):
    """Tora irregular (casca + topos com veio), deitada ao longo de `rot` @ Z."""
    import random
    rnd = random.Random(seed)
    prof = []
    n = 6
    for i in range(n + 1):
        z = -length / 2 + length * i / n
        prof.append((radius * (0.9 + 0.12 * rnd.random()), z))
    verts = b.lathe(prof, bark, segments, rot, Vector(center))
    # topos com a madeira clara (material próprio)
    for f in {f for v in verts for f in v.link_faces}:
        if len(f.verts) == segments:
            f.material_index = b._mat_index(grain)
    return verts


def firewood():
    """Lenha: tora rachada ao meio, com casca escura e madeira clara aparecendo."""
    bark = material("Casca", (0.24, 0.17, 0.11), 0.95)
    grain = material("MadeiraClara", (0.72, 0.56, 0.36), 0.85)
    b = Builder("Firewood")
    _log(b, (0, 0, 0.0), 0.42, 0.065, Matrix.Rotation(math.pi / 2, 3, "Y"), bark, grain, 3)
    # rachadura: uma lasca clara por cima (face cortada da tora)
    b.box((0, 0, 0.058), (0.39, 0.075, 0.012), grain, 0.003)
    ob = b.build()
    ob.data.transform(Matrix.Translation((0, 0, 0.065)))
    return ob


def campfire():
    """Fogueira: anel de pedras, cama de carvão/brasa e toras em pirâmide (origem no chão, no centro)."""
    import random
    rnd = random.Random(7)
    stone = material("Pedra", (0.38, 0.37, 0.35), 0.9)
    stone2 = material("PedraEscura", (0.26, 0.25, 0.24), 0.95)
    soot = material("Fuligem", (0.05, 0.045, 0.04), 1.0)
    coal = material("Brasa", (0.08, 0.04, 0.02), 0.9)
    bark = material("CascaQueimada", (0.12, 0.08, 0.05), 0.95)
    grain = material("MadeiraQueimada", (0.35, 0.22, 0.12), 0.9)
    b = Builder("Campfire")
    # cinza/fuligem no chão
    b.lathe([(0.0, 0.004), (0.42, 0.006), (0.44, 0.0)], soot, 18)
    # carvão em brasa no meio (montinho)
    b.lathe([(0.0, 0.07), (0.12, 0.06), (0.24, 0.025), (0.27, 0.0)], coal, 14)
    # anel de pedras arredondadas e irregulares
    n = 11
    for i in range(n):
        a = 2 * math.pi * i / n + rnd.uniform(-0.1, 0.1)
        r = 0.5 + rnd.uniform(-0.03, 0.03)
        w, d, h = rnd.uniform(0.07, 0.1), rnd.uniform(0.055, 0.08), rnd.uniform(0.07, 0.11)
        scale = Matrix.Diagonal((w, d, 1.0))
        rot = Matrix.Rotation(a + rnd.uniform(-0.5, 0.5), 3, "Z") @ Matrix.Rotation(rnd.uniform(-0.25, 0.25), 3, "X")
        prof = [(0.0, -0.01), (0.85, 0.0), (1.0, h * 0.35), (0.8, h * 0.8), (0.35, h), (0.0, h * 1.02)]
        b.lathe(prof, stone if i % 3 else stone2, 7, rot @ scale, Vector((r * math.cos(a), r * math.sin(a), 0.0)))
    # toras em pirâmide (tipi): pé no chão por fora, ponta queimada encostando no centro
    for i in range(5):
        a = 2 * math.pi * i / 5 + 0.3
        base = Vector((0.32 * math.cos(a), 0.32 * math.sin(a), 0.03))
        top = Vector((0.03 * math.cos(a), 0.03 * math.sin(a), 0.38))
        d = (top - base)
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix()
        _log(b, (base + top) / 2, d.length + 0.06, 0.042, rot, bark, grain, 11 + i, 8)
    return b.build()


def ammo_box():
    card = material("Papelao", (0.42, 0.3, 0.16), 0.85)
    print_m = material("Faixa", (0.6, 0.55, 0.35), 0.8)
    b = Builder("AmmoBox")
    b.box((0, 0, 0.02), (0.08, 0.055, 0.04), card, 0.002)
    b.box((0, -0.0276, 0.02), (0.06, 0.001, 0.016), print_m, 0.0)
    return b.build()


def sword():
    """Espada de mão (arming sword): pomo, punho de couro, guarda reta, lâmina de 76 cm com sulco.
    Origem = centro do punho; +Z = lâmina; +Y = um dos fios (frente do golpe)."""
    steel = material("Lamina", (0.62, 0.63, 0.66), 0.22, 1.0)
    dark_steel = material("AcoEscuro", (0.25, 0.25, 0.27), 0.4, 1.0)
    leather = material("PunhoCouro", (0.22, 0.13, 0.07), 0.75)
    brass = material("Latao", (0.55, 0.42, 0.2), 0.35, 1.0)
    b = Builder("Sword")
    b.lathe([(0.0, -0.105), (0.02, -0.1), (0.026, -0.088), (0.022, -0.072), (0.011, -0.066)], brass, 16)  # pomo
    b.lathe([(0.013, -0.068), (0.0145, -0.04), (0.0155, 0.0), (0.0145, 0.04), (0.013, 0.062)], leather, 12)  # punho
    for k in range(5):  # tiras de couro enroladas (relevo)
        b.lathe([(0.0158, -0.05 + k * 0.025), (0.0165, -0.045 + k * 0.025), (0.0158, -0.04 + k * 0.025)], leather, 12)
    b.box((0, 0, 0.072), (0.024, 0.22, 0.02), dark_steel, 0.004)          # guarda
    b.box((0, 0.11, 0.075), (0.026, 0.02, 0.028), dark_steel, 0.006)
    b.box((0, -0.11, 0.075), (0.026, 0.02, 0.028), dark_steel, 0.006)
    # lâmina: losango achatado que afina até a ponta
    rows = []
    n_rows = 9
    for i in range(n_rows + 1):
        t = i / n_rows
        z = 0.082 + t * 0.76
        half_w = 0.024 * (1 - t) ** 0.6 + 0.0015 if i < n_rows else 0.0005
        th = 0.0045 * (1 - t * 0.7)
        if i == n_rows:
            z += 0.015
        ring = [b.bm.verts.new((0, half_w, z)), b.bm.verts.new((th, 0, z)),
                b.bm.verts.new((0, -half_w, z)), b.bm.verts.new((-th, 0, z))]
        rows.append(ring)
    verts = [v for r in rows for v in r]
    for a, c in zip(rows, rows[1:]):
        for k in range(4):
            j = (k + 1) % 4
            b.bm.faces.new((a[k], a[j], c[j], c[k]))
    b.bm.faces.new(list(reversed(rows[0])))
    b.bm.faces.new(rows[-1])
    b._finish_part(verts, steel)
    for f in {f for v in verts for f in v.link_faces}:
        f.smooth = False
    b.box((0.0042, 0, 0.32), (0.0012, 0.006, 0.42), dark_steel, 0.0)      # sulco (fuller) dos dois lados
    b.box((-0.0042, 0, 0.32), (0.0012, 0.006, 0.42), dark_steel, 0.0)
    return b.build()


def shield():
    """Escudo redondo de madeira (tábuas), aro e umbo de ferro, alças de couro atrás.
    Origem = antebraço (alças); +Y = frente do escudo; +Z = direção da mão."""
    wood = material("TabuasEscudo", (0.42, 0.3, 0.18), 0.75)
    paint = material("PinturaEscudo", (0.42, 0.12, 0.08), 0.8)
    iron = material("FerroEscudo", (0.22, 0.22, 0.23), 0.5, 0.9)
    leather = material("AlcaCouro", (0.2, 0.12, 0.07), 0.8)
    b = Builder("Shield")
    face_y = 0.075
    rot = Matrix.Rotation(-math.pi / 2, 3, "X")   # lathe em Z -> disco virado para +Y
    r = 0.38
    geom = bmesh.ops.create_cone(b.bm, cap_ends=True, cap_tris=True, segments=36, radius1=r, radius2=r, depth=0.018)
    disc = geom["verts"]
    rot_disc = Matrix.Rotation(-math.pi / 2, 3, "X")
    for v in disc:
        v.co = rot_disc @ v.co + Vector((0, face_y - 0.003, 0))
    b._finish_part(disc, wood)
    # faixa pintada (cruz de cor) e juntas das tábuas
    b.box((0, face_y + 0.0065, 0), (r * 1.9, 0.002, 0.14), paint, 0.0)
    b.box((0, face_y + 0.0065, 0), (0.14, 0.002, r * 1.9), paint, 0.0)
    for k in (-0.21, -0.07, 0.07, 0.21):
        b.box((k, face_y + 0.0072, 0), (0.006, 0.002, 2 * math.sqrt(max(r * r - k * k, 0.0)) * 0.96), wood, 0.0)
    # aro de ferro
    b.lathe([(r - 0.012, -0.016), (r + 0.006, -0.016), (r + 0.008, 0.0), (r + 0.004, 0.006), (r - 0.012, 0.006)],
            iron, 40, rot, Vector((0, face_y, 0)), cap=False)
    # umbo (domo central) e rebites
    b.lathe([(0.0, 0.0), (0.085, 0.0), (0.082, 0.012), (0.07, 0.04), (0.045, 0.062), (0.0, 0.07)], iron, 20, rot,
            Vector((0, face_y + 0.004, 0)))
    for k in range(10):
        a = 2 * math.pi * k / 10
        b.lathe([(0.0, 0.0), (0.009, 0.0), (0.006, 0.006), (0.0, 0.008)], iron, 8, rot,
                Vector((math.cos(a) * (r - 0.035), face_y + 0.006, math.sin(a) * (r - 0.035))))
    # alças atrás (antebraço passa por elas) e o pegador
    b.box((0, face_y - 0.03, 0.0), (0.16, 0.012, 0.035), leather, 0.004)
    b.box((0, face_y - 0.03, 0.17), (0.05, 0.03, 0.03), leather, 0.004)
    b.box((0, 0.02, -0.08), (0.12, 0.012, 0.045), leather, 0.004)
    b.box((0.07, 0.045, -0.08), (0.012, 0.05, 0.045), leather, 0.002)
    b.box((-0.07, 0.045, -0.08), (0.012, 0.05, 0.045), leather, 0.002)
    ob = b.build()
    for poly in ob.data.polygons:   # faces planas da frente/trás sem suavização (sombreado limpo)
        if abs(poly.normal.y) > 0.9:
            poly.use_smooth = False
    return ob


def _stave(b, mat, z0, z1, n, y_of, w_of, t_of):
    """Peça alongada no eixo Z com seção arredondada (8 lados)."""
    rows = []
    for i in range(n + 1):
        z = z0 + (z1 - z0) * i / n
        y, w, t = y_of(z), w_of(z), t_of(z)
        ring = []
        for k in range(8):
            a = 2 * math.pi * k / 8
            ring.append(b.bm.verts.new((math.cos(a) * w, y + math.sin(a) * t, z)))
        rows.append(ring)
    verts = [v for r in rows for v in r]
    for ra, rb in zip(rows, rows[1:]):
        for k in range(8):
            j = (k + 1) % 8
            b.bm.faces.new((ra[k], ra[j], rb[j], rb[k]))
    b.bm.faces.new(list(reversed(rows[0])))
    b.bm.faces.new(rows[-1])
    b._finish_part(verts, mat)
    return verts


BOW_HALF = 0.72          # meio comprimento do arco (m)
BOW_TIP_Y = -0.13        # pontas recuadas para o lado de quem atira (a corda passa por elas)


def bow_y(z):
    u = min(abs(z) / BOW_HALF, 1.0)
    y = BOW_TIP_Y * u ** 1.6
    if u > 0.9:  # pontas levemente recurvadas para a frente
        y += 0.05 * ((u - 0.9) / 0.1) ** 2
    return y


def bow():
    """Arco longo de madeira (teixo), empunhadura de couro e pontas de chifre.
    Origem = empunhadura; +Z = braço de cima; +Y = frente (lado do alvo); a corda fica em -Y
    e é desenhada no jogo (estica até a mão ao puxar)."""
    wood = material("ArcoTeixo", (0.42, 0.24, 0.1), 0.55)
    leather = material("ArcoCouro", (0.16, 0.09, 0.05), 0.8)
    horn = material("ArcoChifre", (0.82, 0.76, 0.62), 0.4)
    b = Builder("Bow")
    _stave(b, wood, -BOW_HALF, BOW_HALF, 28, bow_y,
           lambda z: 0.0135 - 0.0075 * min(abs(z) / BOW_HALF, 1.0),
           lambda z: 0.0125 - 0.006 * min(abs(z) / BOW_HALF, 1.0))
    b.lathe([(0.0, -0.075), (0.017, -0.07), (0.019, -0.04), (0.02, 0.0), (0.019, 0.04), (0.017, 0.07), (0.0, 0.075)],
            leather, 12)
    for sgn in (1, -1):
        z = sgn * (BOW_HALF - 0.01)
        b.lathe([(0.0, -0.025), (0.0085, -0.018), (0.009, 0.0), (0.006, 0.018), (0.0, 0.026)], horn, 8,
                offset=Vector((0, bow_y(z), z)))
    return b.build()


def _arrow_parts(b, steel, shaft_mat, feather, base=Vector(), length=0.76):
    """Flecha ao longo de +Z a partir de `base` (fim com o encaixe da corda)."""
    b.cylinder(base + Vector((0, 0, length * 0.5)), 0.0042, length, shaft_mat, "Z", 6)
    b.lathe([(0.0047, 0.0), (0.0052, 0.012), (0.0045, 0.02)], shaft_mat, 6, offset=base)
    tip = base + Vector((0, 0, length))
    verts = [b.bm.verts.new(tip + Vector(v)) for v in
             ((0, 0, 0.075), (0.016, 0, 0.012), (0, 0.0025, 0.015), (-0.016, 0, 0.012), (0, -0.0025, 0.015),
              (0, 0, -0.004))]
    for f in ((0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1), (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4)):
        b.bm.faces.new([verts[i] for i in f])
    b._finish_part(verts, steel)
    for k in range(3):  # três penas
        a = 2 * math.pi * k / 3
        rot = Matrix.Rotation(a, 3, "Z")
        b.box(base + rot @ Vector((0.009, 0, 0.09)), (0.011, 0.0012, 0.1), feather, 0.0, rot)


def arrow():
    """Flecha: haste de madeira, ponta de ferro, três penas. Origem = encaixe da corda, +Z = ponta."""
    steel = material("PontaFerro", (0.3, 0.3, 0.32), 0.4, 1.0)
    shaft = material("Haste", (0.62, 0.48, 0.3), 0.7)
    feather = material("Pena", (0.75, 0.72, 0.66), 0.85)
    b = Builder("Arrow")
    _arrow_parts(b, steel, shaft, feather)
    return b.build()


def quiver():
    """Aljava de couro com 8 flechas. Origem = presilha no cinto; +Z = boca (as penas saem por ela)."""
    leather = material("AljavaCouro", (0.3, 0.17, 0.08), 0.8)
    strap = material("AljavaTira", (0.15, 0.09, 0.05), 0.85)
    shaft = material("Haste", (0.62, 0.48, 0.3), 0.7)
    feather = material("Pena", (0.75, 0.72, 0.66), 0.85)
    b = Builder("Quiver")
    b.lathe([(0.0, -0.3), (0.045, -0.298), (0.052, -0.28), (0.056, 0.0), (0.062, 0.2), (0.064, 0.215)], leather, 14,
            cap=False)
    for z in (-0.2, 0.12):
        b.lathe([(0.059, z - 0.012), (0.061, z), (0.059, z + 0.012)], strap, 14, cap=False)
    pts = [(0.02, 0.01), (-0.018, 0.02), (0.0, -0.022), (0.03, -0.015), (-0.03, -0.01), (0.012, 0.032),
           (-0.012, 0.0), (0.028, 0.028)]
    for i, (x, y) in enumerate(pts):
        base = Vector((x, y, 0.29 + (i % 3) * 0.015))
        b.cylinder(base + Vector((0, 0, -0.17)), 0.0042, 0.34, shaft, "Z", 6)
        for k in range(3):
            a = 2 * math.pi * k / 3 + i
            rot = Matrix.Rotation(a, 3, "Z")
            b.box(base + rot @ Vector((0.009, 0, -0.06)), (0.011, 0.0012, 0.1), feather, 0.0, rot)
    return b.build()


# ---------------------------------------------------------------- exportação e ícones

def export(ob, path):
    for o in bpy.context.scene.objects:
        o.select_set(o == ob or o.parent == ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True)
    print("Exportado:", path)


def render_icon(ob, path, view):
    """Renderiza um ícone 128x128 com fundo transparente e contorno claro (estilo da HUD)."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.render.film_transparent = True
    scene.render.resolution_x = 128
    scene.render.resolution_y = 128
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.4
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.8, 0.8, 0.78, 1)
    scene.world = world
    bbox = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    center = sum(bbox, Vector()) / 8
    size = max((max(c[i] for c in bbox) - min(c[i] for c in bbox)) for i in range(3))
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = size * 1.15
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    direction = Vector(view).normalized()
    cam.location = center + direction * 2.0
    cam.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 3.0
    sun = bpy.data.objects.new("Sun", sun_data)
    sun.rotation_euler = (0.6, 0.3, 0.8)
    scene.collection.objects.link(sun)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    for o in (cam, sun):
        bpy.data.objects.remove(o)


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(ICONS, exist_ok=True)
    items = [
        ("baseball_bat", baseball_bat, (1.0, -0.2, 0.15)),
        ("pipe_wrench", pipe_wrench, (1.0, 0.2, 0.1)),
        ("pistol", pistol, (1.0, 0.0, 0.05)),
        ("ammo_9mm", ammo_box, (0.6, -0.8, 0.6)),
        ("axe", axe, (1.0, -0.2, 0.15)),
        ("firewood", firewood, (0.8, -0.6, 0.6)),
        ("campfire", campfire, (0.8, -0.8, 0.9)),
        ("sword", sword, (1.0, -0.2, 0.15)),
        ("shield", shield, (0.25, 1.0, 0.2)),
        ("bow", bow, (1.0, 0.0, 0.0)),
        ("arrow", arrow, (1.0, 0.0, 0.0)),
        ("quiver", quiver, (1.0, -0.3, 0.2)),
    ]
    only = os.environ.get("ONLY")
    for name, fn, view in items:
        if only and name not in only.split(","):
            continue
        reset()
        ob = fn()
        tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        print(f"{name}: {tris} triângulos")
        export(ob, os.path.join(OUT, f"{name}.glb"))
        if name in ("baseball_bat", "pipe_wrench", "axe", "sword", "arrow"):
            ob.rotation_euler = (math.radians(-50), 0, 0)  # na diagonal, fica melhor no ícone
            bpy.context.view_layer.update()
        render_icon(ob, os.path.abspath(os.path.join(ICONS, f"{name}.png")), view)


if __name__ == "__main__":
    main()
