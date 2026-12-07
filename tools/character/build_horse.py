"""Gera o CAVALO de montaria do ALONE DAYS no Blender, por código.

Uso: ~/blender-venv/bin/python tools/character/build_horse.py <saida.glb>

- Corpo por cortes transversais (garupa, barril, peito, pescoço, cabeça), pernas com as
  articulações de verdade (ombro, cotovelo, joelho/carpo, boleto, quartela, casco; atrás:
  soldra e jarrete), orelhas, olhos, crina, topete e cauda de mechas de pelo.
- Arreio: manta, sela com pito, cilha, loros e estribos, cabeçada, freio e rédeas.
- Pelagem baia (corpo castanho-avermelhado, crina, cauda e canelas pretas) assada em textura.
- Animações (30 fps): idle (respira, mexe orelhas e cauda, descansa uma pata), graze (pasta),
  walk (4 tempos), trot (2 tempos, diagonais), canter (3 tempos), gallop (4 tempos com
  suspensão), rear (empina e relincha).
Medidas em horse_layout.py. Usa as ferramentas de geometria/esqueleto do build_dragon.py.
"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_dragon as DG  # noqa: E402
import horse_layout as L  # noqa: E402
import survivor_materials as mats  # noqa: E402

OUT = sys.argv[-1] if len(sys.argv) > 1 and sys.argv[-1].endswith(".glb") else \
    os.path.join(HERE, "../../assets/models/horse/horse.glb")
FAST = os.environ.get("FAST") == "1"
# Variantes (mesmo esqueleto e animações, escala aplicada no jogo):
#  deer = cervo (sem arreio, pelagem parda com barriga/anca claras, chifres, rabinho branco)
#  wolf = lobo (sem arreio, cinza com barriga clara, cabeça baixa, rabo peludo, orelhas pontudas)
#  boar = javali (cabeça baixa, pelo grosso marrom-acinzentado quase preto, crina de cerdas no
#         dorso, presas curvas saindo do focinho, rabinho fino; atarracado: a escala no jogo encurta
#         as pernas e o pescoço)
VARIANT = os.environ.get("VARIANT", "horse")
# cervo, lobo e javali têm anatomia própria em tamanho real (mesmos nomes de ossos do cavalo)
if VARIANT in ("deer", "wolf", "boar"):
    import importlib
    L = importlib.import_module(VARIANT + "_layout")
OWN = hasattr(L, "S")
GS = getattr(L, "S", 1.0)                 # escala das passadas e deslocamentos das animações
TEX = os.path.join(HERE, "../../assets/textures/world")
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
V = DG.V
qa = DG.qa
smooth = DG.smooth
lin = DG.lin


def sx(p, side):
    return Vector((p[0] * side, p[1], p[2]))


# ================================================================ esqueleto

def define_bones():
    B = []
    B.append(("root", V(L.ROOT), V(L.SPINE[1]), None, False))
    B.append(("spine2", V(L.SPINE[1]), V(L.SPINE[2]), "root", True))
    B.append(("chest", V(L.SPINE[2]), V(L.CHEST), "spine2", True))
    prev = "chest"
    for i in range(3):
        B.append((f"neck{i + 1}", V(L.NECK[i]), V(L.NECK[i + 1]), prev, True))
        prev = f"neck{i + 1}"
    B.append(("head", V(L.NECK[3]), V(L.HEAD_TAIL), prev, True))
    for side, s in ((1, "R"), (-1, "L")):
        e = sx(L.EAR, side)
        el, ew, eo = getattr(L, "EAR_SIZE", (0.15, 0.035, 0.17))
        B.append((f"ear.{s}", e, e + Vector((eo * el * side, -0.13 * el, el)), "head", False))
    prev = "root"
    for i in range(4):
        B.append((f"tail{i + 1}", V(L.TAIL[i]), V(L.TAIL[i + 1]), prev, i > 0))
        prev = f"tail{i + 1}"
    for side, s in ((1, "R"), (-1, "L")):
        f = [sx(p, side) for p in L.FRONT]
        B.append((f"scapula.{s}", f[0], f[1], "chest", False))
        B.append((f"humerus.{s}", f[1], f[2], f"scapula.{s}", True))
        B.append((f"radius.{s}", f[2], f[3], f"humerus.{s}", True))
        B.append((f"cannonf.{s}", f[3], f[4], f"radius.{s}", True))
        B.append((f"pasternf.{s}", f[4], f[5], f"cannonf.{s}", True))
        h = [sx(p, side) for p in L.HIND]
        B.append((f"femur.{s}", h[0], h[1], "root", False))
        B.append((f"tibia.{s}", h[1], h[2], f"femur.{s}", True))
        B.append((f"cannonh.{s}", h[2], h[3], f"tibia.{s}", True))
        B.append((f"pasternh.{s}", h[3], h[4], f"cannonh.{s}", True))
    DG.BONES.clear()
    DG.BONES.extend(B)


def build_armature():
    define_bones()
    data = bpy.data.armatures.new("HorseRig")
    arm = bpy.data.objects.new("Horse", data)
    bpy.context.scene.collection.objects.link(arm)
    mats._select_only(arm)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, h, t, parent, conn in DG.BONES:
        b = data.edit_bones.new(name)
        b.head, b.tail = h, t
        if parent:
            b.parent = data.edit_bones[parent]
            b.use_connect = conn
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


# ================================================================ malha

def center_samples(step):
    # javali: tronco de barril (mais largo e mais fundo); o resto das variantes usa o do cavalo
    fw, fh = (1.38, 1.22) if VARIANT == "boar" and not OWN else (1.0, 1.0)
    return DG.sample_keys([(V((0.0, k[0], k[1])), [k[2] * fw, k[3] * fh, k[4], k[5]]) for k in L.CENTER], step)


def body_top(y):
    s = center_samples(0.04)
    best = min(s, key=lambda e: abs(e[0].y - y))
    return best[0].z + best[1][1], best[1][0], best[0].z


def build_parts():
    parts = {"skin": [], "hoof": [], "eye": [], "hair": [], "leather": [], "cloth": [], "iron": []}
    parts["skin"].append(DG.loft("Trunk", center_samples(0.06), 24, Z))
    lk = 1.55 if VARIANT == "boar" and not OWN else 1.0   # pernas grossas e curtas do javali
    fr_r = getattr(L, "FRONT_R", tuple(r * lk for r in (0.1, 0.14, 0.11, 0.08, 0.055, 0.045, 0.042)))
    hi_r = getattr(L, "HIND_R", tuple(r * lk for r in (0.21, 0.22, 0.15, 0.1, 0.065, 0.047, 0.042)))
    th_p = getattr(L, "THIGH", [(0.12, -0.78, 1.36), (0.2, -0.62, 1.14), (0.2, -0.5, 0.92)])
    th_r = getattr(L, "THIGH_R", tuple(r * lk for r in (0.14, 0.14, 0.09)))
    hoof_r = getattr(L, "HOOF_R", (0.05, 0.065))
    hoof_h = getattr(L, "HOOF_H", 0.085)
    for side, s in ((1, "R"), (-1, "L")):
        f = [sx(p, side) for p in L.FRONT]
        mid_fore = f[2].lerp(f[3], 0.45)
        parts["skin"].append(DG.tube(f"Front{s}", [f[0] + Vector((-0.03 * side, 0.02, -0.08)), f[1], f[2], mid_fore, f[3], f[4],
                                                   f[4].lerp(f[5], 0.6)],
                                     list(fr_r), 12, Y, step=0.05 * GS, flat=0.95))
        h = [sx(p, side) for p in L.HIND]
        top = Vector((h[0].x * 0.8, h[0].y - 0.06, h[0].z + 0.1)) if OWN else sx((0.17, -0.55, 1.45), side)
        parts["skin"].append(DG.tube(f"Hind{s}", [top, h[0], h[1], h[1].lerp(h[2], 0.5), h[2], h[3], h[3].lerp(h[4], 0.6)],
                                     list(hi_r), 12, Y, step=0.05 * GS, flat=0.95))
        # coxa/nádega: músculo grande unindo a perna à garupa
        parts["skin"].append(DG.tube(f"Thigh{s}", [sx(q, side) for q in th_p], list(th_r), 12, Y, step=0.06 * GS))
        for name, (fetlock, hoof) in (("F", (f[4], f[5])), ("H", (h[3], h[4]))):
            if getattr(L, "PAW", False):
                # pata de lobo: almofada achatada com os dedos para a frente
                parts["hoof"].append(DG.tube(f"Hoof{name}{s}", [hoof + Vector((0, -0.01, hoof_h)), hoof + Vector((0, 0.025, 0.012)),
                                                                hoof + Vector((0, 0.05, 0.008))],
                                             [hoof_r[0], hoof_r[1], 0.01], 10, Y, step=1e9, flat=0.6))
            else:
                parts["hoof"].append(DG.tube(f"Hoof{name}{s}", [hoof + Vector((0, 0.0, hoof_h)), hoof + Vector((0, 0.3 * hoof_h, 0.0))],
                                             list(hoof_r), 12, Z, step=1e9))
        # orelha
        e = sx(L.EAR, side)
        if OWN:
            el, ew, eo = L.EAR_SIZE
            parts["skin"].append(DG.tube(f"Ear{s}", [e, e + Vector((eo * 0.5 * el * side, -0.07 * el, 0.5 * el)),
                                                     e + Vector((eo * el * side, -0.13 * el, el))],
                                         [ew, ew * 0.9, 0.003], 8, Y, step=1e9, flat=0.45))
        else:
            ek = 1.5 if VARIANT in ("deer", "wolf") else (1.15 if VARIANT == "boar" else 1.0)
            parts["skin"].append(DG.tube(f"Ear{s}", [e, e + Vector((0.02 * side * ek, -0.012, 0.08 * ek)),
                                                     e + Vector((0.04 * side * ek, -0.02, 0.15 * ek))],
                                         [0.035 * ek, 0.03 * ek, 0.004], 8, Y, step=1e9, flat=0.5))
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=getattr(L, "EYE_R", 0.026),
                                             location=sx(getattr(L, "EYE", (0.093, 1.43, 1.995)), side))
        eye = bpy.context.active_object
        eye.name = f"Eye{s}"
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        parts["eye"].append(eye)
    if VARIANT == "horse":
        parts["hair"].extend(build_mane_tail())
        tack = build_tack()
        for k in tack:
            parts[k].extend(tack[k])
    else:
        parts["hair"].extend(build_variant_hair())
    if VARIANT == "deer":
        parts["hoof"].extend(build_antlers())
    if VARIANT == "boar":
        parts["hoof"].extend(build_tusks())
    return parts


def build_tusks():
    """Presas do javali: saem do canto da boca, curvam para fora, para cima e para trás."""
    out = []
    for side in (1, -1):
        tb = getattr(L, "TUSK_BASE", (0.045, 1.56, 1.6))
        base = Vector((tb[0] * side, tb[1], tb[2]))
        pts = [base]
        d = Vector((0.5 * side, 0.25, 0.75)).normalized()
        p = base
        for i in range(4):
            d = (d + Vector((0.05 * side, -0.25, 0.0))).normalized()
            p = p + d * 0.03
            pts.append(p)
        out.append(DG.tube(f"Tusk{'R' if side > 0 else 'L'}", pts, [0.016, 0.014, 0.011, 0.007, 0.002], 6, Y, step=1e9))
    return out


def build_variant_hair():
    out = []
    roots, dirs, lens, wids = [], [], [], []
    if VARIANT == "boar":
        # crina de cerdas grossas da nuca até a garupa (arrepia quando ele carrega)
        for i in range(30):
            t = i / 29
            y = (0.66 - t * 1.1) if OWN else (1.35 - t * 2.1)
            top, w, cz = body_top(y)
            for k in range(2):
                roots.append(Vector((0.03 * (k - 0.5), y, top - 0.03)))
                dirs.append(Vector((0.3 * (k - 0.5), -0.35, 0.9)))
                # cerdas mais compridas na corcova dos ombros
                lens.append((0.08 + 0.07 * math.sin(min(t * 1.6, 1.0) * math.pi * 0.5) * (1 - t * 0.6)) if OWN
                            else 0.16 + 0.06 * math.sin(t * math.pi))
                wids.append(0.07 if OWN else 0.1)
        out.append(_cards("Mane", roots, dirs, lens, wids, Vector((1, 0, 0))))
        roots, dirs, lens, wids = [], [], [], []
        for k in range(5):
            a = 2 * math.pi * k / 5
            tr = getattr(L, "TAIL", [(0, -0.92, 1.4)])[0]
            roots.append(Vector((math.cos(a) * 0.015, tr[1] - 0.04, tr[2] - 0.08 + math.sin(a) * 0.01)) if OWN else
                         Vector((math.cos(a) * 0.015, -0.92, 1.4 + math.sin(a) * 0.01)))
            dirs.append(Vector((math.cos(a) * 0.05, -0.2, -0.9)))
            lens.append(getattr(L, "TAIL_LEN", 0.26))
            wids.append(0.05)
        out.append(_cards("Tail", roots, dirs, lens, wids, Vector((1, 0, 0))))
    elif VARIANT == "wolf":
        # rabo peludo e grosso
        for k in range(22):
            a = 2 * math.pi * k / 22
            tr = L.TAIL[0] if OWN else (0, -0.92, 1.38)
            roots.append(Vector((math.cos(a) * 0.05, tr[1] - 0.03 * math.sin(a), tr[2] + math.sin(a) * 0.04)))
            dirs.append(Vector((math.cos(a) * 0.3, -0.45, -0.85)))
            lens.append(getattr(L, "TAIL_LEN", 0.7) + 0.05 * math.sin(k * 1.3))
            wids.append(0.12 if OWN else 0.18)
        out.append(_cards("Tail", roots, dirs, lens, wids, lambda i: Vector((math.cos(2 * math.pi * i / 22 + 1.57), 0, 0.2))))
        # juba curta no pescoço (rufo)
        roots, dirs, lens, wids = [], [], [], []
        for i in range(16):
            t = i / 15
            y = (0.7 - t * 0.3) if OWN else (1.3 - t * 0.5)
            top, w, cz = body_top(y)
            if OWN:
                # rufo do lobo: pelo mais comprido nas laterais e embaixo do pescoço, deitado para trás
                for k in range(4):
                    a = math.radians(-20 + k * 40)
                    side = 1 if k % 2 == 0 else -1
                    roots.append(Vector((side * w * 0.9 * math.cos(a * 0.5), y, cz + (top - cz) * math.sin(a))))
                    dirs.append(Vector((side * 0.35, -0.9, -0.15)))
                    lens.append(0.09)
                    wids.append(0.08)
                continue
            for k in range(3):
                roots.append(Vector((0.04 * (k - 1), y, top - 0.02)))
                dirs.append(Vector((0.6 * (k - 1), -0.4, 0.3)))
                lens.append(0.16)
                wids.append(0.14)
        out.append(_cards("Mane", roots, dirs, lens, wids, Vector((0, 1, 0))))
    else:
        for k in range(8):
            a = 2 * math.pi * k / 8
            tr = L.TAIL[0] if OWN else (0, -0.92, 1.4)
            roots.append(Vector((math.cos(a) * 0.025, tr[1], tr[2] + math.sin(a) * 0.02)))
            # rabinho do cervo: curto, empinado quando alerta (por baixo é branco)
            dirs.append(Vector((math.cos(a) * 0.15, -0.6, -0.4)) if OWN else Vector((math.cos(a) * 0.1, -0.5, -0.5)))
            lens.append(getattr(L, "TAIL_LEN", 0.2))
            wids.append(0.09)
        out.append(_cards("Tail", roots, dirs, lens, wids, lambda i: Vector((math.cos(2 * math.pi * i / 8 + 1.57), 0, 0.2))))
    return out


def build_antlers():
    """Galhada do cervo: dois troncos curvos com 3 pontas cada (presos na cabeça)."""
    out = []
    for side in (1, -1):
        ab = getattr(L, "ANTLER_BASE", (0.07, 1.32, 2.12))
        ak = getattr(L, "ANTLER_K", 1.0)
        base = Vector((ab[0] * side, ab[1], ab[2]))
        pts = [base]
        d = Vector((0.18 * side, -0.12, 0.45)).normalized()
        p = base
        for i in range(5):
            d = (d + Vector((0.06 * side, -0.05, -0.04))).normalized()
            p = p + d * 0.12 * ak
            pts.append(p)
        out.append(DG.tube(f"AntlerM{'R' if side > 0 else 'L'}", pts, [0.035, 0.03, 0.026, 0.02, 0.014, 0.006], 6, Y,
                           step=1e9))
        for j, (i, dd) in enumerate(((1, (0.05 * side, 0.3, 0.25)), (3, (0.1 * side, 0.15, 0.35)), (4, (0.02 * side, -0.1, 0.3)))):
            q0 = pts[i]
            q1 = q0 + Vector(dd) * ak
            out.append(DG.tube(f"AntlerT{j}{'R' if side > 0 else 'L'}", [q0, q0.lerp(q1, 0.5), q1], [0.018, 0.012, 0.004], 5, Y,
                               step=1e9))
    return out


def _cards(name, roots, dirs, lengths, widths, side_vec):
    """Mechas de pelo: tiras finas (2 seções) com a textura de fios (alfa)."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    for i, (r, d, ln, w) in enumerate(zip(roots, dirs, lengths, widths)):
        d = d.normalized()
        sv = side_vec(i) if callable(side_vec) else side_vec
        sv = (sv - d * sv.dot(d)).normalized()
        u0 = (i * 0.37) % 0.7
        pts = [r, r + d * ln * 0.5 + Vector((0, 0, -0.04 * ln)), r + d * ln + Vector((0, 0, -0.12 * ln))]
        vs = []
        for k, p in enumerate(pts):
            ww = w * (1.0 - 0.35 * k / 2)
            vs.append((bm.verts.new(p - sv * ww * 0.5), bm.verts.new(p + sv * ww * 0.5), k / 2))
        for k in range(2):
            a0, a1, t0 = vs[k]
            b0, b1, t1 = vs[k + 1]
            f = bm.faces.new((a0, a1, b1, b0))
            for loop, (uu, vv) in zip(f.loops, ((u0, t0), (u0 + 0.3, t0), (u0 + 0.3, t1), (u0, t1))):
                loop[uv].uv = (uu, 1.0 - vv * 0.98)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def build_mane_tail():
    out = []
    # crina: da nuca até a cernelha, caindo para o lado direito
    roots, dirs, lens, wids = [], [], [], []
    n = 22
    for i in range(n):
        t = i / (n - 1)
        y = 1.32 - t * 0.48
        top, w, cz = body_top(y)
        for k in range(3):
            roots.append(Vector((0.015 * (k - 1), y, top - 0.01)))
            dirs.append(Vector((0.4 + 0.25 * k, -0.25, -0.8)))
            lens.append(0.24 + 0.08 * math.sin(t * 9 + k) + 0.06 * t)
            wids.append(0.1)
    out.append(_cards("Mane", roots, dirs, lens, wids, Vector((0, 1, 0))))
    # topete na testa
    out.append(_cards("Forelock", [Vector((0.0, 1.34, 2.1)), Vector((0.02, 1.34, 2.1))],
                      [Vector((0.05, 0.5, -0.8)), Vector((-0.05, 0.55, -0.8))], [0.16, 0.14], [0.08, 0.07], Vector((1, 0, 0))))
    # cauda: mechas da raiz até perto do jarrete, em leque
    roots, dirs, lens, wids = [], [], [], []
    for k in range(14):
        a = 2 * math.pi * k / 14
        roots.append(Vector((math.cos(a) * 0.035, -0.92 - 0.02 * math.sin(a), 1.38 + math.sin(a) * 0.03)))
        dirs.append(Vector((math.cos(a) * 0.12, -0.32, -1.0)))
        lens.append(0.82 + 0.1 * math.sin(k * 1.7))
        wids.append(0.1)
    out.append(_cards("Tail", roots, dirs, lens, wids, lambda i: Vector((math.cos(2 * math.pi * i / 14 + 1.57), 0, 0.2))))
    return out


def build_tack():
    t = {"leather": [], "cloth": [], "iron": []}
    # manta sob a sela (pano grosso) e sela de couro
    for name, y0, y1, lift, ext, key in (("Blanket", 0.04, 0.7, 0.012, 1.15, "cloth"), ("Saddle", L.SADDLE_Y[0], L.SADDLE_Y[1], 0.05, 0.92, "leather")):
        bm = bmesh.new()
        nx, ny = 12, 10
        grid = []
        for j in range(ny + 1):
            y = y0 + (y1 - y0) * j / ny
            top, w, cz = body_top(y)
            row = []
            for i in range(nx + 1):
                u = -1 + 2 * i / nx
                ang = u * 1.05 * ext
                x = math.sin(ang) * w * 1.03
                z = cz + math.cos(ang) * (top - cz) * 1.02 + lift
                if name == "Saddle":
                    jj = j / ny
                    z += (0.09 * math.exp(-(jj - 1.0) ** 2 * 30) + 0.07 * math.exp(-jj ** 2 * 30)) * (1 - abs(u) ** 2)
                row.append(bm.verts.new((x, y, z)))
            grid.append(row)
        for j in range(ny):
            for i in range(nx):
                bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        sol = ob.modifiers.new("s", "SOLIDIFY")
        sol.thickness = 0.03 if name == "Saddle" else 0.012
        sol.offset = 1
        mats._select_only(ob)
        bpy.ops.object.modifier_apply(modifier="s")
        for p in ob.data.polygons:
            p.use_smooth = True
        t[key].append(ob)
    top, w, cz = body_top(L.HORN[1])
    t["leather"].append(DG.tube("Horn", [Vector((0, L.HORN[1] - 0.03, top + 0.08)), Vector((0, L.HORN[1], top + 0.16)),
                                         Vector((0, L.HORN[1] - 0.01, top + 0.2))], [0.03, 0.025, 0.038], 8, Y, step=1e9))
    # cilha em volta da barriga
    gy = 0.42
    top, w, cz = body_top(gy)
    ring = []
    for k in range(29):
        a = 2 * math.pi * k / 28
        ring.append(Vector((math.cos(a) * w * 1.06, gy, cz + math.sin(a) * (top - cz) * (1.06 if math.sin(a) > 0 else 1.18))))
    t["leather"].append(DG.tube("Girth", ring, [0.03] * 29, 6, Y, step=1e9, flat=0.25, cap0=False, cap1=False))
    # loros e estribos
    sy, sz = L.STIRRUP
    for side in (1, -1):
        top, w, cz = body_top(sy)
        hang = Vector((side * (w + 0.03), sy, cz + 0.12))
        foot = Vector((side * L.STIRRUP_X, sy, sz + 0.13))
        t["leather"].append(DG.tube(f"Leather{side}", [hang, hang.lerp(foot, 0.5) + Vector((side * 0.01, 0, 0)), foot],
                                    [0.018, 0.018, 0.018], 5, Y, step=1e9, flat=0.25))
        st = Vector((side * L.STIRRUP_X, sy, sz))
        arc = [st + Vector((0, math.cos(a) * 0.07, 0.06 + math.sin(a) * 0.07)) for a in
               [math.pi * (k / 8) for k in range(9)]]
        t["iron"].append(DG.tube(f"StirrupArc{side}", [arc[0] + Vector((0, 0, -0.06))] + arc + [arc[-1] + Vector((0, 0, -0.06))],
                                 [0.012] * 11, 6, X, step=1e9))
        t["iron"].append(DG.tube(f"StirrupTread{side}", [st + Vector((0, -0.07, 0.0)), st + Vector((0, 0.07, 0.0))],
                                 [0.018, 0.018], 6, Z, step=1e9, flat=0.3))
    # cabeçada: focinheira, faceira, testeira; freio e rédeas até o pito
    head_c = [(1.56, 1.69, 0.075, 0.08), (1.38, 2.02, 0.11, 0.11)]
    for name, (y, z, w, h) in zip(("Noseband", "Browband"), head_c):
        ring = [Vector((math.cos(a) * w * 1.08, y, z + math.sin(a) * h * 1.08)) for a in
                [2 * math.pi * k / 20 for k in range(21)]]
        t["leather"].append(DG.tube(name, ring, [0.012] * 21, 5, Y, step=1e9, flat=0.4, cap0=False, cap1=False))
    for side in (1, -1):
        t["leather"].append(DG.tube(f"Cheek{side}", [Vector((side * 0.088, 1.37, 2.06)), Vector((side * 0.085, 1.47, 1.86)),
                                                     Vector((side * 0.07, 1.6, 1.64))], [0.011] * 3, 5, Y, step=1e9, flat=0.4))
        bit = Vector((side * 0.07, 1.6, 1.64))
        t["iron"].append(DG.tube(f"Bit{side}", [bit + Vector((side * 0.01, 0, 0.025)), bit + Vector((side * 0.012, 0, -0.025))],
                                 [0.012, 0.012], 6, Y, step=1e9))
        horn = Vector((side * 0.04, L.HORN[1] + 0.06, L.HORN[2] + 0.05))
        mid = bit.lerp(horn, 0.5) + Vector((side * 0.06, 0, -0.16))
        t["leather"].append(DG.tube(f"Rein{side}", [bit, bit.lerp(mid, 0.5) + Vector((side * 0.02, 0, -0.03)), mid,
                                                    mid.lerp(horn, 0.5) + Vector((0, 0, -0.03)), horn],
                                    [0.009] * 5, 5, Z, step=0.08, flat=0.5))
    return t


# ================================================================ pesos

AXIAL = ["root", "spine2", "chest", "neck1", "neck2", "neck3", "head", "tail1"]


def skin(parts):
    w = DG.weight
    for ob in parts["skin"]:
        n = ob.name
        s = n[-1]
        if n == "Trunk":
            w(ob, AXIAL, 4.0, 3)
        elif n.startswith("Front"):
            w(ob, ["chest", f"scapula.{s}", f"humerus.{s}", f"radius.{s}", f"cannonf.{s}", f"pasternf.{s}"], 4.0, 2,
              bias={"chest": 2.0})
        elif n.startswith("Hind"):
            w(ob, ["root", f"femur.{s}", f"tibia.{s}", f"cannonh.{s}", f"pasternh.{s}"], 4.0, 2, bias={"root": 2.4})
        elif n.startswith("Thigh"):
            if OWN:
                # bicho pequeno: a raiz do rabo fica colada na coxa; o rabo não pode puxar a coxa
                w(ob, ["root", f"femur.{s}"], 4.0, 2, bias={"root": 1.4})
            else:
                w(ob, ["root", f"femur.{s}", "tail1"], 4.0, 2, bias={"root": 1.2, "tail1": 2.5})
        elif n.startswith("Ear"):
            w(ob, [f"ear.{s}"], anchor=ob.data.vertices[0].co.copy())
    for ob in parts["hoof"]:
        s = ob.name[-1]
        if ob.name.startswith("Antler"):
            w(ob, ["head"], anchor=(0, 1.4, 2.0))
            continue
        bone = ("pasternf." if ob.name[4] == "F" else "pasternh.") + s
        w(ob, [bone], anchor=ob.data.vertices[0].co.copy())
    for ob in parts["eye"]:
        w(ob, ["head"], anchor=(0, 1.45, 2.0))
    for ob in parts["hair"]:
        if ob.name == "Tail":
            w(ob, ["tail1", "tail2", "tail3", "tail4"], 3.0, 2)
        elif ob.name == "Forelock":
            w(ob, ["head"], anchor=(0, 1.35, 2.1))
        else:
            w(ob, ["chest", "neck1", "neck2", "neck3", "head"], 4.0, 2)
    for ob in parts["leather"] + parts["cloth"] + parts["iron"]:
        n = ob.name
        if n.startswith(("Noseband", "Browband", "Cheek", "Bit")):
            w(ob, ["head"], anchor=(0, 1.5, 1.9))
        elif n.startswith("Rein"):
            # rédea: do freio (cabeça) até o pito (sela), peso proporcional à posição
            gh = ob.vertex_groups.new(name="head")
            gs = ob.vertex_groups.new(name="spine2")
            for v in ob.data.vertices:
                t = min(max((v.co.y - (L.HORN[1] + 0.06)) / (1.6 - (L.HORN[1] + 0.06)), 0.0), 1.0)
                gh.add([v.index], t, "REPLACE")
                gs.add([v.index], 1.0 - t, "REPLACE")
        else:
            w(ob, ["spine2"], anchor=(0, 0.3, 1.6))


# ================================================================ materiais

def coat_material():
    mat = bpy.data.materials.new("HorseCoat")
    nt = mats._nodes(mat)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    vec = mats._coord(nt)
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(vec, sep.inputs[0])
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    nsep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Normal"], nsep.inputs[0])
    # baio: castanho-avermelhado, mais escuro no dorso, canelas, focinho e pontas das orelhas pretos
    base = lin((0.4, 0.2, 0.09))
    dark = lin((0.22, 0.1, 0.05))
    black = lin((0.035, 0.03, 0.028))
    if VARIANT == "deer":
        base, dark, black = lin((0.46, 0.31, 0.18)), lin((0.3, 0.19, 0.1)), lin((0.2, 0.14, 0.09))
    elif VARIANT == "wolf":
        base, dark, black = lin((0.46, 0.42, 0.36)), lin((0.24, 0.22, 0.2)), lin((0.14, 0.13, 0.12))
    elif VARIANT == "boar":
        base, dark, black = lin((0.36, 0.29, 0.22)), lin((0.2, 0.16, 0.12)), lin((0.12, 0.1, 0.085))
    dapple = mats._noise(nt, vec, 6.0, 3.0, 0.5)
    big = mats._noise(nt, vec, 1.2, 3.0, 0.5)
    col = mats._mix(nt, mats._math(nt, "MULTIPLY", big, 0.6), dark, base)
    col = mats._mix(nt, mats._math(nt, "MULTIPLY", dapple, 0.18), col, lin((0.5, 0.27, 0.13)))
    dorsal = mats._math(nt, "MULTIPLY", mats._math(nt, "SUBTRACT", nsep.outputs["Z"], 0.55), 2.0, clamp=True)
    col = mats._mix(nt, mats._math(nt, "MULTIPLY", dorsal, 0.45), col, dark)
    cz = getattr(L, "COAT", {"muzzle_y": 1.52, "ear_z": 2.17, "leg_z": 0.48, "rump_y": -0.78})
    legs = mats._math(nt, "SUBTRACT", 1.0, mats._math(nt, "MULTIPLY", mats._math(nt, "SUBTRACT", sep.outputs["Z"], cz["leg_z"]), 6.0 / GS, clamp=True))
    col = mats._mix(nt, legs, col, black)
    muzzle = mats._math(nt, "MULTIPLY", mats._math(nt, "SUBTRACT", sep.outputs["Y"], cz["muzzle_y"]), 9.0 / GS, clamp=True)
    col = mats._mix(nt, mats._math(nt, "MULTIPLY", muzzle, 0.85), col, lin((0.08, 0.06, 0.05)))
    ears = mats._math(nt, "MULTIPLY", mats._math(nt, "SUBTRACT", sep.outputs["Z"], cz["ear_z"]), 12.0 / GS, clamp=True)
    col = mats._mix(nt, ears, col, black)
    if VARIANT in ("deer", "wolf"):
        # barriga e anca claras (cervo: anca branca; lobo: peito e barriga creme)
        belly = mats._math(nt, "MULTIPLY", mats._math(nt, "SUBTRACT", -0.2, nsep.outputs["Z"]), 3.0, clamp=True)
        light = lin((0.86, 0.82, 0.74)) if VARIANT == "deer" else lin((0.75, 0.72, 0.66))
        col = mats._mix(nt, belly, col, light)
        rump = mats._math(nt, "MULTIPLY", mats._math(nt, "SUBTRACT", cz["rump_y"], sep.outputs["Y"]), 8.0 / GS, clamp=True)
        if VARIANT == "deer":
            col = mats._mix(nt, rump, col, light)
    nt.links.new(col, bsdf.inputs["Base Color"])
    hair = mats._wave(nt, vec, 900.0, "Z", distortion=4.0)
    muscle = mats._noise(nt, vec, 4.0, 2.0, 0.4)
    h = mats._math(nt, "ADD", mats._math(nt, "MULTIPLY", hair, 0.05), muscle)
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    bump.inputs["Distance"].default_value = 0.02
    nt.links.new(h, bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = 0.5
    return mat, nt


def variant_hair_material():
    m = hair_material()
    bsdf = m.node_tree.nodes["Principled BSDF"]
    img = [n for n in m.node_tree.nodes if n.type == "TEX_IMAGE"][0]
    mix = m.node_tree.nodes.new("ShaderNodeMixRGB")
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1.0
    nt = m.node_tree
    nt.links.new(img.outputs["Color"], mix.inputs[1])
    tint = (3.0, 2.8, 2.5, 1) if VARIANT == "wolf" else ((1.1, 0.95, 0.8, 1) if VARIANT == "boar" else (3.0, 2.4, 1.9, 1))
    mix.inputs[2].default_value = tint
    nt.links.new(mix.outputs[0], bsdf.inputs["Base Color"])
    return m


def hair_material():
    mat = bpy.data.materials.new("HorseHair")
    mat.use_nodes = True
    if hasattr(mat, "blend_method"):
        mat.blend_method = "CLIP"
    mat.use_backface_culling = False
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    img = nt.nodes.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(os.path.join(TEX, "horse_hair.png"))
    nt.links.new(img.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(img.outputs["Alpha"], bsdf.inputs["Alpha"])
    bsdf.inputs["Roughness"].default_value = 0.55
    return mat


# ================================================================ animação

GAITS = {
    "walk": dict(cycle=1.1, speed=1.7, duty=0.62, off={"LH": 0.0, "LF": 0.25, "RH": 0.5, "RF": 0.75}, lift_f=0.13,
                 lift_h=0.1, fold_f=0.75, fold_h=0.6, bounce=0.014, bounce_n=2, pitch=0.8, head=4.0, head_n=2,
                 spine=1.2, tail=3.0, reach=0.0),
    "trot": dict(cycle=0.7, speed=3.6, duty=0.42, off={"LF": 0.0, "RH": 0.0, "RF": 0.5, "LH": 0.5}, lift_f=0.2,
                 lift_h=0.15, fold_f=1.0, fold_h=0.8, bounce=0.05, bounce_n=2, pitch=1.0, head=2.0, head_n=2,
                 spine=1.0, tail=4.0, reach=0.04),
    "canter": dict(cycle=0.62, speed=6.5, duty=0.36, off={"LH": 0.0, "RH": 0.2, "LF": 0.2, "RF": 0.36}, lift_f=0.24,
                   lift_h=0.17, fold_f=1.0, fold_h=0.85, bounce=0.06, bounce_n=1, pitch=6.0, head=8.0, head_n=1,
                   spine=3.0, tail=7.0, reach=0.08),
    "gallop": dict(cycle=0.46, speed=12.0, duty=0.26, off={"LH": 0.0, "RH": 0.1, "LF": 0.38, "RF": 0.5}, lift_f=0.3,
                   lift_h=0.22, fold_f=1.0, fold_h=0.95, bounce=0.07, bounce_n=1, pitch=5.0, head=12.0, head_n=1,
                   spine=8.0, tail=10.0, reach=0.14),
}


def neck_pose(p, pitch=0.0, yaw=0.0, head_pitch=0.0):
    """pitch > 0: levanta o pescoço; head_pitch > 0: aponta o focinho para cima."""
    if OWN:
        pass                   # a anatomia própria já tem a postura do pescoço
    elif VARIANT == "wolf":
        pitch -= 42.0          # lobo: pescoço quase na horizontal, cabeça à frente
        head_pitch += 26.0
    elif VARIANT == "boar":
        pitch -= 55.0          # javali: cabeça baixa, focinho rente ao chão
        head_pitch += 18.0
    for i, wgt in ((1, 0.45), (2, 0.33), (3, 0.22)):
        p.fk(f"neck{i}", qa(Z, yaw * wgt) @ qa(X, pitch * wgt))
    p.fk("head", qa(X, head_pitch - pitch * 0.25))


def ears(p, t, alert=0.0):
    for s, side in (("R", 1), ("L", -1)):
        flick = 18 * max(0.0, math.sin(2 * math.pi * (t * 0.37 + (0.0 if s == "R" else 0.43)))) ** 12
        p.fk(f"ear.{s}", qa(Z, side * (10 + flick)) @ qa(X, -8 + alert * 12 - flick * 0.4))


def tail_pose(p, t, sway=0.0, lift=0.0, speed=1.0):
    for i in range(1, 5):
        k = i / 4
        p.fk(f"tail{i}", qa(Z, sway * k * math.sin(2 * math.pi * (t * speed - 0.08 * i))) @ qa(X, lift * (1.2 - k)))


def front_leg(p, s, hoof, fold, scap=0.0):
    side = 1 if s == "R" else -1
    p.fk(f"scapula.{s}", qa(X, scap))
    pl = (p.r.tail[f"pasternf.{s}"] - p.r.head[f"pasternf.{s}"])
    cl = (p.r.tail[f"cannonf.{s}"] - p.r.head[f"cannonf.{s}"])
    dp = Quaternion(X, math.radians(-115 * fold)) @ pl
    dc = Quaternion(X, math.radians(-85 * fold)) @ cl
    fet = hoof - dp
    knee = fet - dc
    p.ik2(f"humerus.{s}", f"radius.{s}", knee, p.get("root") @ Vector((0.05 * side, -1.0, -0.2)))
    p.aim(f"cannonf.{s}", fet - p.pos(f"cannonf.{s}"))
    p.aim(f"pasternf.{s}", hoof - p.pos(f"pasternf.{s}"))


def hind_leg(p, s, hoof, fold):
    side = 1 if s == "R" else -1
    pl = (p.r.tail[f"pasternh.{s}"] - p.r.head[f"pasternh.{s}"])
    cl = (p.r.tail[f"cannonh.{s}"] - p.r.head[f"cannonh.{s}"])
    dp = Quaternion(X, math.radians(-100 * fold)) @ pl
    dc = Quaternion(X, math.radians(-38 * fold)) @ cl
    fet = hoof - dp
    hock = fet - dc
    p.ik2(f"femur.{s}", f"tibia.{s}", hock, p.get("root") @ Vector((0.08 * side, 1.0, 0.1)))
    p.aim(f"cannonh.{s}", fet - p.pos(f"cannonh.{s}"))
    p.aim(f"pasternh.{s}", hoof - p.pos(f"pasternh.{s}"))


def hoof_rest(s, front):
    if front:
        return sx(L.FRONT[5], 1 if s == "R" else -1)
    return sx(L.HIND[4], 1 if s == "R" else -1)


def gait_pose(rig, g, ph):
    p = DG.Pose(rig)
    stance = g["speed"] * g["duty"] * g["cycle"] * GS
    bounce = -g["bounce"] * GS * math.cos(2 * math.pi * g["bounce_n"] * (ph - g["duty"] * 0.5))
    pitch = g["pitch"] * math.sin(2 * math.pi * (ph - 0.15))
    p.root_off = Vector((0, 0, bounce - 0.01))
    p.W["root"] = qa(X, pitch)
    p.fk("spine2", qa(X, g["spine"] * math.sin(2 * math.pi * (ph + 0.1))))
    p.fk("chest", qa(X, -g["spine"] * 0.6 * math.sin(2 * math.pi * (ph + 0.1))))
    nod = g["head"] * math.sin(2 * math.pi * g["head_n"] * (ph - 0.1))
    neck_pose(p, pitch=-4 - g["head"] * 0.3 + nod, head_pitch=-nod * 0.3)
    ears(p, ph * g["cycle"], alert=0.6)
    tail_pose(p, ph, sway=g["tail"], lift=-6 - g["spine"] * 1.5, speed=1.0)
    for key in ("LF", "RF", "LH", "RH"):
        s = key[0]
        front = key[1] == "F"
        q = (ph - g["off"][key]) % 1.0
        base = hoof_rest("R" if s == "R" else "L", front)
        center = base.y + (g["reach"] if front else -g["reach"]) * GS
        if q < g["duty"]:
            u = q / g["duty"]
            y = center + stance * (0.5 - u)
            z = 0.0
            fold = 0.0
        else:
            u = (q - g["duty"]) / (1 - g["duty"])
            y = center - stance * 0.5 + stance * smooth(u)
            lift = g["lift_f"] if front else g["lift_h"]
            z = lift * GS * math.sin(math.pi * u) ** 0.8
            fold = (g["fold_f"] if front else g["fold_h"]) * math.sin(math.pi * min(u * 1.15, 1.0))
        hoof = Vector((base.x, y, z))
        if front:
            front_leg(p, "R" if s == "R" else "L", hoof, fold, scap=-6 * math.sin(2 * math.pi * q))
        else:
            hind_leg(p, "R" if s == "R" else "L", hoof, fold)
    return p


def stand_pose(rig, t, graze=0.0, rest_leg=0.0, look=0.0):
    p = DG.Pose(rig)
    br = math.sin(2 * math.pi * t / 4.0)
    p.root_off = Vector((0.01 * math.sin(2 * math.pi * t / 5.0), 0, -0.012 + 0.004 * br - 0.05 * graze)) * GS
    p.W["root"] = qa(X, -4.0 * graze) @ qa(Y, 0.8 * math.sin(2 * math.pi * t / 5.0))
    p.fk("spine2", qa(X, 0.3 * br))
    p.fk("chest", qa(X, -0.3 * br))
    # pastando: o pescoço desce quase todo pela base (cernelha) e o focinho aponta para o chão
    gp = -getattr(L, "GRAZE_PITCH", -119.0)
    neck_pose(p, pitch=-6 - gp * graze + 1.5 * br, yaw=look * (1 - graze), head_pitch=48 * graze * (gp / 119.0))
    ears(p, t, alert=0.3 * (1 - graze))
    tail_pose(p, t, sway=6 + 10 * max(0.0, math.sin(2 * math.pi * t / 5.0 * 2)) ** 4, lift=-4, speed=0.6)
    for s in ("R", "L"):
        fr = hoof_rest(s, True)
        if graze > 0 and s == "L":
            fr = fr + Vector((0, 0.18 * graze * GS, 0))
        front_leg(p, s, fr, 0.0)
        hr = hoof_rest(s, False)
        fold = 0.0
        if s == "R" and rest_leg > 0:
            # pata de trás descansando: ponta do casco no chão, quadril desse lado baixa
            hr = hr + Vector((0, 0.08 * rest_leg, 0.04 * rest_leg)) * GS
            fold = 0.22 * rest_leg
        hind_leg(p, s, hr, fold)
    return p


def rear_pose(rig, t, f, frames):
    k_up = smooth(min(f / 18, 1.0)) * (1 - smooth(max((f - 44) / 18, 0.0)))
    p = DG.Pose(rig)
    p.root_off = Vector((0, -0.25 * k_up, 0.12 * k_up)) * GS
    p.W["root"] = qa(X, 48 * k_up)
    p.fk("spine2", qa(X, -6 * k_up))
    p.fk("chest", qa(X, -8 * k_up))
    neck_pose(p, pitch=20 * k_up - 4, head_pitch=25 * k_up)
    ears(p, t, alert=1.0)
    tail_pose(p, t, sway=12 * k_up, lift=10 * k_up, speed=1.5)
    for s, side in (("R", 1), ("L", -1)):
        paw = math.sin(2 * math.pi * (t * 2.2 + (0.0 if s == "R" else 0.5)))
        fr = hoof_rest(s, True)
        air = p.body(Vector((fr.x, fr.y - 0.25 * GS, (0.55 + 0.12 * paw) * GS)))
        hoof = fr.lerp(air, k_up)
        front_leg(p, s, hoof, 0.9 * k_up * (0.75 + 0.25 * paw))
        hr = hoof_rest(s, False) + Vector((0, 0.3 * k_up * GS, 0))
        hind_leg(p, s, hr, 0.0)
    return p


def create_animations(rig):
    bake = DG.bake_action
    bake(rig, "idle", 150, lambda t, f: stand_pose(rig, t, rest_leg=smooth(min(max((math.sin(2 * math.pi * f / 150) + 0.2), 0), 1)),
                                                   look=8 * math.sin(2 * math.pi * f / 150)), 3)
    bake(rig, "graze", 120, lambda t, f: stand_pose(rig, t, graze=1.0 - 0.06 * max(0.0, math.sin(2 * math.pi * f / 40)) ** 2), 3)
    for name, g in GAITS.items():
        frames = round(g["cycle"] * DG.FPS)
        bake(rig, name, frames, lambda t, f, g=g, frames=frames: gait_pose(rig, g, f / frames), 1)
    bake(rig, "rear", 66, lambda t, f: rear_pose(rig, t, f, 66), 1)
    rig.arm.animation_data.action = None


# ================================================================ montagem

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = DG.FPS
    arm = build_armature()
    parts = build_parts()
    skin(parts)
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    body = DG.join(parts["skin"], "HorseBody")
    body.data.materials.clear()
    coat, nt = coat_material()
    body.data.materials.append(coat)
    if not FAST:
        mats._smart_uv(body)
        mats._bake(body, nt, 1024 if VARIANT != "horse" else 2048, "horse_coat" if VARIANT == "horse" else VARIANT + "_coat", 0.5)
    groups = [body]
    for key, mat in (("hoof", DG.simple_material("Hoof", (0.12, 0.1, 0.09), 0.5)),
                     ("eye", DG.simple_material("HorseEye", (0.04, 0.025, 0.02), 0.05)),
                     ("hair", hair_material() if VARIANT == "horse" else variant_hair_material()),
                     ("leather", DG.simple_material("Tack", (0.27, 0.15, 0.08), 0.6)),
                     ("cloth", DG.simple_material("Blanket", (0.36, 0.1, 0.08), 0.9)),
                     ("iron", DG.simple_material("TackIron", (0.45, 0.45, 0.46), 0.4))):
        if not parts[key]:
            continue
        ob = DG.join(parts[key], "Horse" + key.capitalize())
        if key != "hair":
            ob.data.materials.clear()
            ob.data.materials.append(mat)
        else:
            ob.data.materials.clear()
            ob.data.materials.append(mat)
        groups.append(ob)
    for ob in groups:
        ob.parent = arm
        mod = ob.modifiers.new("Armature", "ARMATURE")
        mod.object = arm
    rig = DG.Rig(arm)
    create_animations(rig)
    tris = 0
    for ob in groups:
        t = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        tris += t
        print(f"  {ob.name:14s} {t:6d}")
    print("TOTAL triângulos:", tris)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=OUT, export_format="GLB", export_apply=False, export_animations=True,
        export_skins=True, export_yup=True, export_texcoords=True, export_normals=True,
        export_image_format="AUTO", export_animation_mode="ACTIONS")
    print("Exportado:", OUT)


if __name__ == "__main__":
    main()
