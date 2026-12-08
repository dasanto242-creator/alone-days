"""Gera os MONSTROS das masmorras do ALONE DAYS no Blender, por código, com texturas próprias.

Uso (a partir de /tmp, como os outros geradores):
  VARIANT=skeleton ~/blender-venv/bin/python tools/character/build_monster.py <bandit.glb> <saida.glb>
  VARIANT=golem    ~/blender-venv/bin/python tools/character/build_monster.py <bandit.glb> <saida.glb>
  VARIANT=crawler  ~/blender-venv/bin/python tools/character/build_monster.py <wolf.glb>   <saida.glb>

Como funciona: importa o modelo-base (bandido = esqueleto humano com as 123 animações de luta;
lobo = quadrúpede com o andar/galope), apaga o corpo e monta peças rígidas presas em cada osso
(cada vértice com peso 1 no seu osso). Assim o monstro herda TODAS as animações do corpo-base —
golpes, defesa, esquiva, queda, morte — sem retargeting.

- skeleton: guerreiro morto-vivo — crânio com mandíbula e dentes, olhos azuis acesos, coluna
  de vértebras, caixa de costelas, pélvis, ossos dos braços (rádio e ulna), mãos de falanges,
  fêmur/tíbia/fíbula; elmo e ombreira de ferro enferrujado, cinto e trapo.
- golem: guardião de pedra — blocos de rocha arredondados (superelipsoides tortos) com veios
  de runa laranja acesos (textura de emissão), olhos em fenda, punhos de pedra.
- crawler: fera das profundezas — carapaça segmentada de placas, espinhos nas costas, cauda
  com ferrão, patas finas com garras, cabeça com mandíbulas e seis olhos vermelhos.
Texturas (osso, ferro enferrujado, trapo, pedra com musgo, runas, quitina) são pintadas aqui
com numpy/PIL e embutidas no .glb.
"""
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw, ImageFilter

VARIANT = os.environ.get("VARIANT", "skeleton")
SRC, OUT = sys.argv[1], sys.argv[2]
rng = random.Random({"skeleton": 7, "golem": 11, "crawler": 23}.get(VARIANT, 1))
nrng = np.random.default_rng({"skeleton": 7, "golem": 11, "crawler": 23}.get(VARIANT, 1))

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=SRC)
ARM = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
for o in [o for o in bpy.data.objects if o.type == "MESH"]:
    bpy.data.objects.remove(o)
MW = ARM.matrix_world
B = {b.name: (MW @ b.head_local, MW @ b.tail_local) for b in ARM.data.bones}
TEX_DIR = "/tmp/monster_tex"
os.makedirs(TEX_DIR, exist_ok=True)


def H(n):
    return B[n][0].copy()


def T(n):
    return B[n][1].copy()


def lerp(a, b, t):
    return a + (b - a) * t


# ---------------------------------------------------------------- texturas

def fractal(n, octaves=5, base=4, persistence=0.55, seed=0):
    r = np.random.default_rng(seed)
    out = np.zeros((n, n), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        g = base * (2 ** o)
        small = (r.random((g, g)) * 255).astype(np.uint8)
        big = np.asarray(Image.fromarray(small).resize((n, n), Image.BICUBIC), np.float32) / 255.0
        out += big * amp
        tot += amp
        amp *= persistence
    return out / tot


def cracks(n, count, width, seed, length=(20, 80)):
    r = random.Random(seed)
    img = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(img)
    for _ in range(count):
        x, y = r.uniform(0, n), r.uniform(0, n)
        a = r.uniform(0, math.tau)
        for _s in range(r.randint(*length) // 4):
            a += r.uniform(-0.7, 0.7)
            nx, ny = x + math.cos(a) * 4, y + math.sin(a) * 4
            d.line((x, y, nx, ny), fill=255, width=width)
            if r.random() < 0.06:   # ramifica
                bx, by = nx, ny
                ba = a + r.choice((-1, 1)) * r.uniform(0.6, 1.2)
                for _b in range(r.randint(2, 6)):
                    ex, ey = bx + math.cos(ba) * 4, by + math.sin(ba) * 4
                    d.line((bx, by, ex, ey), fill=180, width=max(1, width - 1))
                    bx, by = ex, ey
            x, y = nx % n, ny % n
    return np.asarray(img.filter(ImageFilter.GaussianBlur(0.6)), np.float32) / 255.0


def voronoi_edges(n, cells, seed):
    r = np.random.default_rng(seed)
    pts = r.random((cells, 2)) * n
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    d = np.full((n, n), 1e9, np.float32)
    d2 = np.full((n, n), 1e9, np.float32)
    for ox in (-n, 0, n):
        for oy in (-n, 0, n):
            for p in pts:
                dist = np.hypot(xx - (p[0] + ox), yy - (p[1] + oy))
                nd2 = np.where(dist < d, d, np.minimum(d2, dist))
                d = np.minimum(d, dist)
                d2 = nd2
    return np.clip((d2 - d) / (n / cells ** 0.5 * 0.35), 0.0, 1.0)   # 0 na borda das placas


def save_rgb(name, arr):
    path = os.path.join(TEX_DIR, name + ".png")
    Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8)).save(path)
    return path


def tex_bone():
    n = 512
    f = fractal(n, 6, 4, 0.55, 1)
    stain = fractal(n, 4, 3, 0.6, 2)
    cr = cracks(n, 70, 1, 3, (12, 60))
    pores = fractal(n, 2, 96, 0.5, 4)
    base = np.array([0.74, 0.68, 0.54])
    dirt = np.array([0.46, 0.37, 0.25])
    c = base[None, None, :] * (0.82 + 0.28 * f[..., None])
    c = lerp(c, dirt[None, None, :], np.clip((stain - 0.52) * 2.2, 0, 0.75)[..., None])
    c *= (1.0 - 0.55 * cr)[..., None]
    c *= (0.93 + 0.1 * pores)[..., None]
    return save_rgb("bone_albedo", c)


def tex_rust():
    n = 512
    f = fractal(n, 6, 4, 0.6, 11)
    rust = fractal(n, 5, 3, 0.6, 12)
    pit = fractal(n, 2, 64, 0.5, 13)
    iron = np.array([0.27, 0.26, 0.25])
    rc = np.array([0.48, 0.24, 0.1])
    c = iron[None, None, :] * (0.8 + 0.35 * f[..., None])
    k = np.clip((rust - 0.45) * 3.0, 0, 1)[..., None]
    c = lerp(c, rc[None, None, :] * (0.75 + 0.4 * pit[..., None]), k)
    return save_rgb("rust_albedo", c)


def tex_rag():
    n = 256
    f = fractal(n, 5, 4, 0.6, 21)
    yy, xx = np.mgrid[0:n, 0:n]
    weave = 0.5 + 0.5 * np.sin(xx * 1.6) * np.sin(yy * 1.6)
    c = np.array([0.2, 0.16, 0.12])[None, None, :] * (0.7 + 0.45 * f[..., None]) * (0.9 + 0.12 * weave[..., None])
    return save_rgb("rag_albedo", c)


def tex_stone():
    n = 512
    f = fractal(n, 6, 4, 0.58, 31)
    big = fractal(n, 3, 2, 0.6, 32)
    moss = fractal(n, 5, 3, 0.55, 33)
    cr = cracks(n, 55, 2, 34, (16, 90))
    c = np.array([0.43, 0.42, 0.39])[None, None, :] * (0.65 + 0.55 * f[..., None]) * (0.85 + 0.25 * big[..., None])
    mk = np.clip((moss - 0.56) * 3.5, 0, 0.85)[..., None]
    c = lerp(c, np.array([0.2, 0.3, 0.13])[None, None, :] * (0.7 + 0.5 * f[..., None]), mk)
    c *= (1.0 - 0.6 * cr)[..., None]
    return save_rgb("stone_albedo", c)


def tex_runes():
    """Veios de runa: linhas retas que dobram em ângulo (glifos) e rachaduras, laranja aceso."""
    n = 512
    r = random.Random(41)
    img = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(img)
    for _ in range(26):
        x, y = r.uniform(0, n), r.uniform(0, n)
        for _s in range(r.randint(3, 7)):
            a = r.choice((0, 45, 90, 135, 180, 225, 270, 315)) * math.pi / 180
            ln = r.uniform(10, 34)
            nx, ny = x + math.cos(a) * ln, y + math.sin(a) * ln
            d.line((x, y, nx, ny), fill=255, width=2)
            if r.random() < 0.3:
                d.ellipse((nx - 3, ny - 3, nx + 3, ny + 3), outline=255, width=1)
            x, y = nx, ny
    g = np.asarray(img.filter(ImageFilter.GaussianBlur(1.6)), np.float32) / 255.0
    core = np.asarray(img, np.float32) / 255.0
    v = np.clip(g * 1.6 + core * 0.6, 0, 1)
    c = np.stack([v * 1.0, v * 0.5, v * 0.12], -1)
    return save_rgb("rune_emission", c)


def tex_chitin():
    n = 384
    plates = voronoi_edges(n, 34, 51)
    f = fractal(n, 6, 4, 0.55, 52)
    veins = cracks(n, 40, 1, 53, (10, 50))
    base = np.array([0.11, 0.08, 0.13])
    sheen = np.array([0.3, 0.2, 0.36])
    c = lerp(base[None, None, :], sheen[None, None, :], (f * 0.8)[..., None] * plates[..., None])
    c = lerp(c, np.array([0.03, 0.02, 0.03])[None, None, :], (1.0 - np.clip(plates * 4.0, 0, 1))[..., None] * 0.9)
    c = lerp(c, np.array([0.45, 0.08, 0.1])[None, None, :], (veins * 0.6)[..., None])
    return save_rgb("chitin_albedo", c)


def material(name, albedo=None, color=(1, 1, 1), rough=0.8, metal=0.0, emission=None, emit_strength=0.0,
             emit_color=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metal
    p.inputs["Base Color"].default_value = (*color, 1)
    if albedo:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(albedo)
        nt.links.new(t.outputs["Color"], p.inputs["Base Color"])
    if emission:
        e = nt.nodes.new("ShaderNodeTexImage")
        e.image = bpy.data.images.load(emission)
        nt.links.new(e.outputs["Color"], p.inputs["Emission Color"])
        p.inputs["Emission Strength"].default_value = emit_strength
    elif emit_color:
        p.inputs["Emission Color"].default_value = (*emit_color, 1)
        p.inputs["Emission Strength"].default_value = emit_strength
    return m


# ---------------------------------------------------------------- geometria

class Part:
    """Acumula peças de uma malha (um material); cada vértice preso a um osso."""

    def __init__(self, name, mat, uv_scale=3.0, smooth=True):
        self.name, self.mat, self.uv_scale, self.smooth = name, mat, uv_scale, smooth
        self.v, self.f, self.bone = [], [], []

    def add(self, verts, faces, bone):
        o = len(self.v)
        self.v += verts
        self.bone += [bone] * len(verts)
        self.f += [tuple(i + o for i in fc) for fc in faces]

    def build(self):
        if not self.v:
            return None
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([tuple(v) for v in self.v], [], self.f)
        me.validate()
        me.update()
        uv = me.uv_layers.new(name="UVMap")
        s = self.uv_scale
        for poly in me.polygons:
            nx, ny, nz = (abs(c) for c in poly.normal)
            for li in poly.loop_indices:
                co = me.vertices[me.loops[li].vertex_index].co
                if nz >= nx and nz >= ny:
                    u, w = co.x, co.y
                elif nx >= ny:
                    u, w = co.y, co.z
                else:
                    u, w = co.x, co.z
                uv.data[li].uv = (u * s, w * s)
        for poly in me.polygons:
            poly.use_smooth = self.smooth
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob.data.materials.append(self.mat)
        groups = {}
        for i, bn in enumerate(self.bone):
            g = groups.get(bn)
            if g is None:
                g = ob.vertex_groups.new(name=bn)
                groups[bn] = g
            g.add([i], 1.0, "REPLACE")
        ob.parent = ARM
        mod = ob.modifiers.new("Armature", "ARMATURE")
        mod.object = ARM
        return ob


def frame(axis):
    axis = axis.normalized()
    ref = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))
    x = ref.cross(axis).normalized()
    y = axis.cross(x).normalized()
    return x, y


def tube(part, bone, pts, radii, seg=8, caps=True, jitter=0.0):
    """Tubo ao longo de uma linha de pontos (raio em cada ponto)."""
    verts, faces = [], []
    n = len(pts)
    for i, p in enumerate(pts):
        a = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
        x, y = frame(a)
        r = radii[i]
        for k in range(seg):
            t = k / seg * math.tau
            rr = r * (1.0 + (rng.uniform(-jitter, jitter) if jitter else 0.0))
            verts.append(p + (x * math.cos(t) + y * math.sin(t)) * rr)
    for i in range(n - 1):
        for k in range(seg):
            a, b = i * seg + k, i * seg + (k + 1) % seg
            faces.append((a, b, b + seg, a + seg))
    if caps:
        c0 = len(verts)
        verts.append(pts[0].copy())
        c1 = len(verts)
        verts.append(pts[-1].copy())
        for k in range(seg):
            faces.append((c0, (k + 1) % seg, k))
            faces.append((c1, (n - 1) * seg + k, (n - 1) * seg + (k + 1) % seg))
    part.add(verts, faces, bone)


def blob(part, bone, center, radii, basis=None, seg=12, rings=8, half=False, box=0.0, jitter=0.0, seed=0):
    """Elipsoide (ou superelipsoide `box` > 0 = mais quadrado), opcionalmente torto (`jitter`)."""
    basis = basis or Matrix.Identity(3)
    r = random.Random(seed)
    verts, faces = [], []
    rows = []
    for i in range(0, (rings // 2 if half else rings) + 1):
        phi = math.pi * i / rings          # 0 = topo
        row = []
        for k in range(seg):
            th = math.tau * k / seg
            x, y, z = math.sin(phi) * math.cos(th), math.sin(phi) * math.sin(th), math.cos(phi)
            if box > 0.0:
                e = 1.0 - box
                x = math.copysign(abs(x) ** e, x)
                y = math.copysign(abs(y) ** e, y)
                z = math.copysign(abs(z) ** e, z)
            j = 1.0 + (r.uniform(-jitter, jitter) if jitter else 0.0)
            v = Vector((x * radii[0], y * radii[1], z * radii[2])) * j
            row.append(len(verts))
            verts.append(center + basis @ v)
            if i in (0, rings):
                break
        rows.append(row)
    for a, b in zip(rows[:-1], rows[1:]):
        if len(a) == 1:
            for k in range(seg):
                faces.append((a[0], b[k], b[(k + 1) % seg]))
        elif len(b) == 1:
            for k in range(seg):
                faces.append((a[k], b[0], a[(k + 1) % seg]))
        else:
            for k in range(seg):
                faces.append((a[k], b[k], b[(k + 1) % seg], a[(k + 1) % seg]))
    part.add(verts, faces, bone)


def cone(part, bone, base, tip, r, seg=6):
    x, y = frame(tip - base)
    verts = [base + (x * math.cos(math.tau * k / seg) + y * math.sin(math.tau * k / seg)) * r for k in range(seg)]
    verts.append(tip)
    verts.append(base.copy())
    faces = [(k, (k + 1) % seg, seg) for k in range(seg)] + [((k + 1) % seg, k, seg + 1) for k in range(seg)]
    part.add(verts, faces, bone)


def bone_basis(a, b, up=Vector((0, 0, 1))):
    """Base com Z ao longo de a->b (para peças compridas: blocos de pedra nos membros)."""
    z = (b - a).normalized()
    x = up.cross(z)
    if x.length < 1e-4:
        x = Vector((1, 0, 0))
    x.normalize()
    y = z.cross(x).normalized()
    return Matrix((x, y, z)).transposed()


def limb_bone(part, bone, a, b, r, knob=1.5, seg=8):
    """Osso comprido: haste fina com cabeças arredondadas nas pontas."""
    ax = b - a
    tube(part, bone, [lerp(a, b, t) for t in (0.08, 0.3, 0.7, 0.92)], [r * 1.3, r, r, r * 1.3], seg)
    blob(part, bone, lerp(a, b, 0.05), (r * knob,) * 3, seg=8, rings=6)
    blob(part, bone, lerp(a, b, 0.95), (r * knob,) * 3, seg=8, rings=6)


F = Vector((0, -1, 0))   # frente do humano (a ponta do pé aponta para -Y)
UP = Vector((0, 0, 1))


# ---------------------------------------------------------------- esqueleto

def build_skeleton():
    bone_m = material("Bone", tex_bone(), rough=0.72)
    iron_m = material("RustIron", tex_rust(), rough=0.62, metal=0.55)
    rag_m = material("Rag", tex_rag(), rough=0.95)
    eye_m = material("EyeGlow", color=(0.3, 0.6, 1.0), emit_color=(0.35, 0.65, 1.0), emit_strength=3.0, rough=0.4)
    hole_m = material("Socket", color=(0.03, 0.025, 0.02), rough=1.0)
    bone = Part("Body", bone_m, 3.5)
    holes = Part("Sockets", hole_m, 1.0)
    iron = Part("Armor", iron_m, 3.0)
    rag = Part("Rag", rag_m, 2.5)
    eyes = Part("EyeGlow", eye_m, 1.0)
    # crânio
    blob(bone, "head", Vector((0, -0.035, 1.705)), (0.078, 0.098, 0.092), seg=16, rings=12)
    blob(bone, "head", Vector((0, -0.1, 1.655)), (0.055, 0.045, 0.05), seg=12, rings=8)           # maxila
    blob(bone, "head", Vector((0, -0.118, 1.695)), (0.06, 0.018, 0.018), seg=10, rings=6)          # sobrancelha
    for s in (-1, 1):
        blob(bone, "head", Vector((s * 0.062, -0.075, 1.665)), (0.022, 0.035, 0.014), seg=8, rings=6)  # malar
        # órbita funda e escura, com a brasa azul lá dentro
        blob(holes, "head", Vector((s * 0.031, -0.124, 1.676)), (0.025, 0.014, 0.023), seg=10, rings=7)
        eyes.add(*_sphere(Vector((s * 0.031, -0.134, 1.674)), 0.0105), "head")
    blob(holes, "head", Vector((0, -0.141, 1.645)), (0.012, 0.009, 0.017), seg=8, rings=6)   # cavidade do nariz
    for i in range(6):
        x = (i - 2.5) * 0.013
        blob(bone, "head", Vector((x, -0.135 + abs(x) * 0.5, 1.622)), (0.006, 0.005, 0.011), seg=6, rings=4)
        blob(bone, "jaw", Vector((x, -0.13 + abs(x) * 0.5, 1.6)), (0.006, 0.005, 0.01), seg=6, rings=4)
    # mandíbula: arco em U
    pts = [Vector((math.sin(t) * 0.052, -0.04 - math.cos(t) * 0.075, 1.598 - 0.01 * math.cos(t)))
           for t in np.linspace(-1.35, 1.35, 9)]
    tube(bone, "jaw", pts, [0.011] * len(pts), 6)
    for s in (-1, 1):
        tube(bone, "jaw", [Vector((s * 0.05, -0.04, 1.598)), Vector((s * 0.052, -0.02, 1.64))], [0.01, 0.008], 6)
    # pescoço e coluna
    for nb in ("neck01", "neck02", "neck03"):
        tube(bone, nb, [H(nb), T(nb)], [0.02, 0.02], 7)
        blob(bone, nb, lerp(H(nb), T(nb), 0.5), (0.03, 0.026, 0.012), seg=8, rings=5)
    for sb in ("spine05", "spine04", "spine03", "spine02", "spine01"):
        a, b = H(sb), T(sb)
        tube(bone, sb, [a, b], [0.024, 0.024], 7)
        n = max(2, int((b - a).length / 0.04))
        for i in range(n):
            p = lerp(a, b, (i + 0.5) / n)
            blob(bone, sb, p, (0.032, 0.028, 0.012), seg=8, rings=5)
            tube(bone, sb, [p + Vector((0, 0.02, 0)), p + Vector((0, 0.055, -0.012))], [0.009, 0.005], 5)
    # costelas
    for i in range(7):
        z0 = 1.42 - i * 0.034
        w = [0.1, 0.12, 0.13, 0.135, 0.13, 0.125, 0.115][i]
        d = [0.075, 0.085, 0.09, 0.095, 0.095, 0.09, 0.085][i]
        cy = 0.0
        bn = "spine01" if z0 > 1.3 else "spine02"
        for s in (-1, 1):
            pts = []
            for a in np.linspace(0.12, math.pi * (0.86 if i < 5 else 0.7), 11):
                pts.append(Vector((s * w * math.sin(a), cy + d * math.cos(a) + 0.03, z0 - 0.05 * a / math.pi)))
            tube(bone, bn, pts, [0.0105] * len(pts), 6, caps=True)
    tube(bone, "spine01", [Vector((0, -0.075, 1.425)), Vector((0, -0.088, 1.31)), Vector((0, -0.08, 1.24))],
         [0.016, 0.019, 0.012], 6)   # esterno
    # cintura escapular
    for s, side in ((1, "L"), (-1, "R")):
        tube(bone, "clavicle." + side, [H("clavicle." + side) + Vector((0, -0.04, 0)), T("clavicle." + side),
                                        T("shoulder01." + side)], [0.012, 0.013, 0.015], 6)
        blob(bone, "clavicle." + side, Vector((s * 0.1, 0.06, 1.36)), (0.055, 0.012, 0.065), seg=8, rings=6)
    # pélvis
    for s in (-1, 1):
        blob(bone, "root", Vector((s * 0.085, 0.0, 0.975)), (0.06, 0.03, 0.06), seg=10, rings=7)
    blob(bone, "root", Vector((0, 0.04, 0.95)), (0.04, 0.03, 0.06), seg=8, rings=6)
    tube(bone, "root", [Vector((math.sin(t) * 0.085, -0.02 - math.cos(t) * 0.045, 0.9)) for t in np.linspace(-1.2, 1.2, 7)],
         [0.014] * 7, 6, caps=True)
    # braços
    for side in ("L", "R"):
        s = 1 if side == "L" else -1
        limb_bone(bone, "upperarm01." + side, H("upperarm01." + side), T("upperarm01." + side), 0.02)
        limb_bone(bone, "upperarm02." + side, H("upperarm02." + side), T("upperarm02." + side), 0.018)
        for o in (-0.011, 0.011):
            off = Vector((0, 0, o))
            limb_bone(bone, "lowerarm01." + side, H("lowerarm01." + side) + off, T("lowerarm01." + side) + off, 0.01, 1.3)
            limb_bone(bone, "lowerarm02." + side, H("lowerarm02." + side) + off, T("lowerarm02." + side) + off, 0.01, 1.3)
        blob(bone, "wrist." + side, H("wrist." + side), (0.024, 0.024, 0.016), seg=8, rings=6)
        for fi in range(1, 6):
            fb = "finger%d-1.%s" % (fi, side)
            if fb not in B:
                continue
            tube(bone, "wrist." + side, [H("wrist." + side), H(fb)], [0.006, 0.006], 5)
            for j in (1, 2, 3):
                nb = "finger%d-%d.%s" % (fi, j, side)
                if nb in B:
                    tube(bone, nb, [H(nb), T(nb)], [0.0062 - j * 0.0008] * 2, 5)
                    blob(bone, nb, H(nb), (0.0075,) * 3, seg=6, rings=4)
    # pernas
    for side in ("L", "R"):
        s = 1 if side == "L" else -1
        blob(bone, "upperleg01." + side, H("upperleg01." + side), (0.032,) * 3, seg=8, rings=6)
        limb_bone(bone, "upperleg01." + side, H("upperleg01." + side), T("upperleg01." + side), 0.024)
        limb_bone(bone, "upperleg02." + side, H("upperleg02." + side), T("upperleg02." + side), 0.023, 1.6)
        blob(bone, "lowerleg01." + side, H("lowerleg01." + side) + Vector((0, -0.035, 0.01)), (0.022, 0.012, 0.026),
             seg=8, rings=6)   # patela
        limb_bone(bone, "lowerleg01." + side, H("lowerleg01." + side), T("lowerleg01." + side), 0.019)
        limb_bone(bone, "lowerleg02." + side, H("lowerleg02." + side), T("lowerleg02." + side), 0.017, 1.6)
        fo = Vector((s * 0.022, 0.012, 0))
        tube(bone, "lowerleg01." + side, [H("lowerleg01." + side) + fo, T("lowerleg01." + side) + fo], [0.009] * 2, 5)
        tube(bone, "lowerleg02." + side, [H("lowerleg02." + side) + fo, T("lowerleg02." + side) + fo], [0.009] * 2, 5)
        a, b = H("foot." + side), T("foot." + side)
        blob(bone, "foot." + side, a + Vector((0, 0.02, -0.035)), (0.032, 0.05, 0.026), seg=8, rings=6)   # calcanhar/tarso
        for k in range(4):
            o = Vector((s * (k - 1.5) * 0.017, 0, 0))
            tube(bone, "foot." + side, [a + Vector((0, -0.03, -0.045)) + o * 0.6, b + o + Vector((0, 0, 0.012))],
                 [0.0075, 0.006], 5)
    # elmo de ferro enferrujado (meia cúpula + nasal) e ombreira esquerda
    blob(iron, "head", Vector((0, -0.035, 1.715)), (0.092, 0.11, 0.098), seg=16, rings=12, half=True)
    tube(iron, "head", [Vector((0, -0.142, 1.72)), Vector((0, -0.142, 1.665))], [0.008, 0.007], 5)
    tube(iron, "head", [Vector((math.sin(t) * 0.093, -0.035 - math.cos(t) * 0.11, 1.716)) for t in np.linspace(-math.pi, math.pi, 25)],
         [0.008] * 25, 5, caps=False)
    sh = T("shoulder01.L")
    blob(iron, "upperarm01.L", sh + Vector((0.015, 0.0, 0.025)), (0.075, 0.085, 0.06), seg=12, rings=8, half=True)
    # cinto e trapo
    tube(iron, "root", [Vector((math.sin(t) * 0.15, 0.01 - math.cos(t) * 0.11, 0.955)) for t in np.linspace(-math.pi, math.pi, 21)],
         [0.014] * 21, 6, caps=False)
    for y0, dirn in ((-0.115, -1), (0.115, 1)):
        w = 0.07
        verts, faces = [], []
        for i in range(5):
            z = 0.95 - i * 0.07
            jag = (rng.uniform(-0.02, 0.02) if i == 4 else 0.0)
            verts += [Vector((-w + jag, y0 + dirn * i * 0.012, z)), Vector((w + jag, y0 + dirn * i * 0.012, z + jag))]
        for i in range(4):
            a = i * 2
            faces.append((a, a + 1, a + 3, a + 2))
            faces.append((a, a + 2, a + 3, a + 1))
        rag.add(verts, faces, "root")
    for p in (bone, iron, rag, eyes, holes):
        p.build()


def _sphere(c, r, seg=8, rings=6):
    tmp = Part("tmp", None)
    blob(tmp, "x", c, (r, r, r), seg=seg, rings=rings)
    return tmp.v, tmp.f


# ---------------------------------------------------------------- golem

def build_golem():
    stone_m = material("Stone", tex_stone(), rough=0.92, emission=tex_runes(), emit_strength=3.0)
    eye_m = material("EyeGlow", color=(1.0, 0.6, 0.2), emit_color=(1.0, 0.55, 0.15), emit_strength=4.0)
    st = Part("Body", stone_m, 2.2)
    eyes = Part("EyeGlow", eye_m, 1.0)
    sd = [0]

    def rock(bone, c, size, basis=None, box=0.42, jit=0.13):
        sd[0] += 1
        blob(st, bone, c, size, basis, seg=9, rings=6, box=box, jitter=jit, seed=sd[0])

    rock("root", Vector((0, 0.01, 0.96)), (0.17, 0.11, 0.085))
    rock("spine05", Vector((0, 0.01, 1.05)), (0.13, 0.095, 0.06))
    rock("spine04", Vector((0, 0.0, 1.11)), (0.15, 0.1, 0.05))
    rock("spine02", Vector((0, 0.01, 1.23)), (0.21, 0.135, 0.1))
    rock("spine01", Vector((0, 0.0, 1.39)), (0.27, 0.15, 0.1))
    rock("spine01", Vector((0, -0.1, 1.33)), (0.15, 0.05, 0.1), box=0.4)     # placa do peito
    rock("head", Vector((0, -0.045, 1.625)), (0.095, 0.1, 0.09), box=0.6)
    rock("head", Vector((0, -0.12, 1.66)), (0.1, 0.03, 0.025), box=0.5)       # testa saliente
    for s in (-1, 1):
        eyes.add(*_box(Vector((s * 0.042, -0.148, 1.632)), (0.026, 0.008, 0.009)), "head")
    for side in ("L", "R"):
        s = 1 if side == "L" else -1
        rock("shoulder01." + side, T("shoulder01." + side) + Vector((s * 0.03, 0, 0.03)), (0.12, 0.12, 0.11), box=0.35)
        for nb, th in (("upperarm01." + side, 0.085), ("upperarm02." + side, 0.08),
                       ("lowerarm01." + side, 0.088), ("lowerarm02." + side, 0.095)):
            a, b = H(nb), T(nb)
            rock(nb, lerp(a, b, 0.5), (th, th * 0.9, (b - a).length * 0.62), bone_basis(a, b))
        rock("wrist." + side, H("wrist." + side) + (T("wrist." + side) - H("wrist." + side)).normalized() * 0.06,
             (0.1, 0.095, 0.1), box=0.45)
        for nb, th in (("upperleg01." + side, 0.1), ("upperleg02." + side, 0.095),
                       ("lowerleg01." + side, 0.085), ("lowerleg02." + side, 0.08)):
            a, b = H(nb), T(nb)
            rock(nb, lerp(a, b, 0.5), (th, th * 0.95, (b - a).length * 0.6), bone_basis(a, b))
        a, b = H("foot." + side), T("foot." + side)
        rock("foot." + side, lerp(a, b, 0.45) + Vector((0, 0, -0.02)), (0.075, 0.13, 0.05), box=0.6)
    # cristais de runa acesos: ombros e costas
    for side, s in (("L", 1), ("R", -1)):
        top = T("shoulder01." + side) + Vector((s * 0.03, 0.02, 0.12))
        for k, (dx, dy, h) in enumerate(((0.0, 0.0, 0.16), (s * 0.05, 0.04, 0.11), (-s * 0.03, 0.05, 0.09))):
            base = top + Vector((dx, dy, -0.02))
            cone(eyes, "shoulder01." + side, base, base + Vector((s * 0.04, 0.02, h)), 0.028 - k * 0.004, seg=5)
    for k in range(4):
        base = Vector((0.06 * (k % 2 * 2 - 1), 0.13, 1.25 + k * 0.05))
        cone(eyes, "spine01" if base.z > 1.3 else "spine02", base, base + Vector((0, 0.1 + 0.02 * k, 0.07)), 0.025, seg=5)
    for p in (st, eyes):
        p.build()


def _box(c, half):
    v = [c + Vector((x * half[0], y * half[1], z * half[2])) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    return v, f


# ---------------------------------------------------------------- fera rastejante (lobo)

def build_crawler():
    ch_m = material("Chitin", tex_chitin(), rough=0.38, metal=0.15)
    eye_m = material("EyeGlow", color=(1.0, 0.15, 0.08), emit_color=(1.0, 0.12, 0.05), emit_strength=4.0)
    ch = Part("Body", ch_m, 2.6)
    eyes = Part("EyeGlow", eye_m, 1.0)
    UPv = Vector((0, 0, 1))
    # corpo: placas ao longo da espinha (traseira -> peito), achatadas e largas
    spine = [("root", H("root") + Vector((0, -0.22, 0.0)), 0.1),
             ("root", H("root") + Vector((0, -0.05, 0.02)), 0.13),
             ("root", T("root") + Vector((0, 0.02, 0.02)), 0.14),
             ("spine2", lerp(H("spine2"), T("spine2"), 0.2), 0.15),
             ("spine2", lerp(H("spine2"), T("spine2"), 0.6), 0.16),
             ("chest", lerp(H("chest"), T("chest"), 0.3), 0.15),
             ("chest", T("chest"), 0.13)]
    for i, (bn, p, r) in enumerate(spine):
        blob(ch, bn, p, (r * 0.95, 0.09, r * 0.72), seg=12, rings=8, box=0.25)
        # espinho dorsal
        cone(ch, bn, p + UPv * r * 0.6, p + UPv * (r * 0.6 + 0.09 + 0.03 * (i % 2)) + Vector((0, -0.05, 0)), 0.022)
        for s in (-1, 1):   # espinhos laterais menores
            cone(ch, bn, p + Vector((s * r * 0.8, 0, r * 0.2)), p + Vector((s * (r * 0.8 + 0.06), -0.03, r * 0.45)), 0.013)
    # pescoço e cabeça
    for nb in ("neck1", "neck2", "neck3"):
        blob(ch, nb, lerp(H(nb), T(nb), 0.5), (0.075, 0.055, 0.065), seg=10, rings=7, box=0.2)
    hc = lerp(H("head"), T("head"), 0.4)
    blob(ch, "head", hc, (0.085, 0.11, 0.06), seg=12, rings=8, box=0.3)
    blob(ch, "head", hc + Vector((0, 0.08, 0.035)), (0.06, 0.05, 0.03), seg=10, rings=6)  # crista
    for s in (-1, 1):
        # mandíbulas curvas
        base = hc + Vector((s * 0.05, 0.09, -0.03))
        pts = [base, base + Vector((s * 0.03, 0.06, -0.01)), base + Vector((s * 0.01, 0.12, -0.02)),
               base + Vector((-s * 0.025, 0.15, -0.03))]
        tube(ch, "head", pts, [0.016, 0.013, 0.009, 0.003], 6)
        for k, (ox, oy, oz) in enumerate(((0.035, 0.1, 0.03), (0.055, 0.075, 0.04), (0.06, 0.045, 0.02))):
            eyes.add(*_sphere(hc + Vector((s * ox, oy, oz)), 0.012 - k * 0.002), "head")
    # patas: finas e compridas, com garra no fim
    for leg in (("scapula", "humerus", "radius", "cannonf", "pasternf"), ("femur", "tibia", "cannonh", "pasternh")):
        for side in ("L", "R"):
            for j, nb in enumerate(leg):
                b = nb + "." + side
                a, t = H(b), T(b)
                r0 = [0.05, 0.04, 0.03, 0.022, 0.016][j if len(leg) == 5 else j + 1]
                tube(ch, b, [a, lerp(a, t, 0.5), t], [r0, r0 * 0.85, r0 * 0.7], 7, jitter=0.05)
                blob(ch, b, a, (r0 * 1.15,) * 3, seg=8, rings=6)
            tip = T(leg[-1] + "." + side)
            d = (tip - H(leg[-1] + "." + side)).normalized()
            for k in (-1, 0, 1):
                cone(ch, leg[-1] + "." + side, tip + Vector((k * 0.015, 0, 0.01)), tip + d * 0.07 + Vector((k * 0.025, 0, -0.03)), 0.008)
    # cauda segmentada com ferrão
    for i, nb in enumerate(("tail1", "tail2", "tail3", "tail4")):
        r = 0.06 - i * 0.011
        blob(ch, nb, lerp(H(nb), T(nb), 0.5), (r, r * 1.2, r), seg=10, rings=6, box=0.25)
    t4 = T("tail4")
    cone(ch, "tail4", t4, t4 + (t4 - H("tail4")).normalized() * 0.16, 0.025)
    for p in (ch, eyes):
        p.build()


{"skeleton": build_skeleton, "golem": build_golem, "crawler": build_crawler}[VARIANT]()

for o in list(bpy.data.objects):
    if o.type == "MESH" and o.parent is None:
        bpy.data.objects.remove(o)
bpy.ops.export_scene.gltf(
    filepath=OUT, export_format="GLB", export_apply=False, export_animations=True,
    export_skins=True, export_yup=True, export_texcoords=True, export_normals=True,
    export_image_format="AUTO", export_animation_mode="ACTIONS")
print("Exportado:", OUT, "partes:", [o.name for o in bpy.data.objects if o.type == "MESH"],
      "ações:", len(bpy.data.actions))
