"""Diversidade de rostos e corpos dos moradores (VARIANT=villager).

Cada morador do jogo é o mesmo modelo, mas com GEOMETRIA diferente: o modelo leva "formas"
(shape keys / blend shapes) feitas dos alvos anatômicos do MakeHuman (CC0) — formato do
rosto, nariz, boca, queixo, olhos, orelhas, idade, traços étnicos e peso do corpo. O jogo
mistura essas formas com pesos sorteados por morador (simetria garantida: os alvos do
MakeHuman usados aqui são simétricos ou vêm em pares esquerda/direita com o mesmo peso).

Também cria cabelos (curto, comprido), barbas (cheia, longa), bigode e cicatriz como malhas
separadas e escondidas: o jogo liga uma combinação por morador e pinta na cor sorteada.

As formas são calculadas na malha base do MakeHuman (antes da simplificação) e transferidas
para a malha final pelo vizinho mais próximo (média ponderada de 4 vizinhos), então valem
também para a roupa, o cabelo e a barba (que acompanham o rosto e o corpo).
"""
import os

import bmesh
import bpy
import numpy as np
from mathutils import Vector, kdtree

# alvo (relativo a data/targets) e peso. Pares l-/r- sempre com o mesmo peso.
FACE_KEYS = {
    "face_round": [("head/head-round.target", 0.8), ("head/head-fat-incr.target", 0.6),
                   ("cheek/l-cheek-volume-incr.target", 0.6), ("cheek/r-cheek-volume-incr.target", 0.6)],
    "face_long": [("head/head-oval.target", 0.7), ("head/head-scale-vert-incr.target", 0.45),
                  ("chin/chin-height-incr.target", 0.6)],
    "face_square": [("head/head-square.target", 0.8), ("chin/chin-width-incr.target", 0.7),
                    ("chin/chin-bones-incr.target", 0.5)],
    "face_narrow": [("head/head-scale-horiz-decr.target", 0.55), ("head/head-triangular.target", 0.5),
                    ("cheek/l-cheek-volume-decr.target", 0.5), ("cheek/r-cheek-volume-decr.target", 0.5)],
    "cheekbones": [("cheek/l-cheek-bones-incr.target", 0.8), ("cheek/r-cheek-bones-incr.target", 0.8)],
    "nose_big": [("nose/nose-scale-vert-incr.target", 0.7), ("nose/nose-scale-horiz-incr.target", 0.45),
                 ("nose/nose-scale-depth-incr.target", 0.6), ("nose/nose-volume-incr.target", 0.5)],
    "nose_small": [("nose/nose-scale-vert-decr.target", 0.6), ("nose/nose-scale-horiz-decr.target", 0.5),
                   ("nose/nose-scale-depth-decr.target", 0.5), ("nose/nose-point-up.target", 0.35)],
    "nose_hook": [("nose/nose-hump-incr.target", 0.9), ("nose/nose-point-down.target", 0.5),
                  ("nose/nose-curve-convex.target", 0.6)],
    "nose_wide": [("nose/nose-nostrils-width-incr.target", 0.8), ("nose/nose-flaring-incr.target", 0.6),
                  ("nose/nose-point-width-incr.target", 0.6)],
    "lips_full": [("mouth/mouth-upperlip-volume-incr.target", 0.8), ("mouth/mouth-lowerlip-volume-incr.target", 0.8),
                  ("mouth/mouth-scale-horiz-incr.target", 0.25)],
    "lips_thin": [("mouth/mouth-upperlip-volume-decr.target", 0.8), ("mouth/mouth-lowerlip-volume-decr.target", 0.8),
                  ("mouth/mouth-scale-horiz-decr.target", 0.2)],
    "chin_strong": [("chin/chin-prominent-incr.target", 0.8), ("chin/chin-prognathism-incr.target", 0.45),
                    ("chin/chin-width-incr.target", 0.35)],
    "chin_weak": [("chin/chin-prominent-decr.target", 0.8), ("chin/chin-prognathism-decr.target", 0.6)],
    "brow_heavy": [("forehead/forehead-nubian-incr.target", 0.7), ("eyebrows/eyebrows-trans-down.target", 0.5),
                   ("eyebrows/eyebrows-trans-forward.target", 0.5)],
    "eyes_big": [("eyes/l-eye-scale-incr.target", 0.55), ("eyes/r-eye-scale-incr.target", 0.55),
                 ("eyes/l-eye-height2-incr.target", 0.5), ("eyes/r-eye-height2-incr.target", 0.5)],
    "eyes_narrow": [("eyes/l-eye-height2-decr.target", 0.6), ("eyes/r-eye-height2-decr.target", 0.6),
                    ("eyes/l-eye-epicanthus-in.target", 0.5), ("eyes/r-eye-epicanthus-in.target", 0.5)],
    "ears_big": [("ears/l-ear-scale-incr.target", 0.7), ("ears/r-ear-scale-incr.target", 0.7),
                 ("ears/l-ear-flap-incr.target", 0.5), ("ears/r-ear-flap-incr.target", 0.5)],
    "old": [("head/head-age-incr.target", 1.0), ("eyes/l-eye-bag-incr.target", 0.8), ("eyes/r-eye-bag-incr.target", 0.8),
            ("mouth/mouth-laugh-lines-in.target", 0.8), ("cheek/l-cheek-volume-decr.target", 0.45),
            ("cheek/r-cheek-volume-decr.target", 0.45), ("neck/neck-double-incr.target", 0.35),
            ("mouth/mouth-angles-down.target", 0.35), ("eyebrows/eyebrows-angle-down.target", 0.25)],
}
# traços de origem: diferença entre os alvos de etnia do MakeHuman (só cabeça e pescoço)
ETHNIC_KEYS = {
    "eth_afr": ("macrodetails/african-male-young.target", "macrodetails/caucasian-male-young.target"),
    "eth_asi": ("macrodetails/asian-male-young.target", "macrodetails/caucasian-male-young.target"),
}
# corpo inteiro (roupa junto): mais pesado ou mais magro
BODY_KEYS = {
    "heavy": ("macrodetails/universal-male-young-averagemuscle-maxweight.target",
              "macrodetails/universal-male-young-averagemuscle-averageweight.target"),
    "thin": ("macrodetails/universal-male-young-minmuscle-minweight.target",
             "macrodetails/universal-male-young-averagemuscle-averageweight.target"),
}

HAIR_MESHES = ("HairShort", "HairLong", "Beard", "BeardLong", "Mustache", "Scar")


def _mh_to_bl(d):
    """Deslocamentos do MakeHuman (dm, Y para cima) -> Blender (m, Z para cima, frente -Y)."""
    return np.stack([d[:, 0] * 0.1, -d[:, 2] * 0.1, d[:, 1] * 0.1], axis=1)


def target_deltas(base, spec, mask=None):
    """Soma dos deslocamentos (por vértice da malha base, em metros do Blender)."""
    out = np.zeros((len(base.coords), 3))
    for rel, w in spec:
        idx, delta = base.load_target(rel)
        if len(idx):
            out[idx] += delta * w
    out = _mh_to_bl(out)
    if mask is not None:
        out *= mask[:, None]
    return out


def diff_deltas(base, a, b, mask=None):
    ia, da = base.load_target(a)
    ib, db = base.load_target(b)
    out = np.zeros((len(base.coords), 3))
    if len(ia):
        out[ia] += da
    if len(ib):
        out[ib] -= db
    out = _mh_to_bl(out)
    if mask is not None:
        out *= mask[:, None]
    return out


def head_mask(base, weights, region):
    """1 na cabeça, some suave no pescoço (traços étnicos sem mexer no resto do corpo)."""
    m = np.zeros(len(base.coords))
    for v, r in region.items():
        if r == "HEAD":
            m[v] = 1.0
        elif r == "NECK":
            m[v] = 0.5
    return m


class Transfer:
    """Leva um campo de deslocamentos da malha base para qualquer malha próxima."""

    def __init__(self, base, z_shift, verts):
        self.src = np.array([[base.coords[v][0] * 0.1, -base.coords[v][2] * 0.1, base.coords[v][1] * 0.1 + z_shift]
                             for v in verts])
        self.verts = np.array(verts)
        self.kd = kdtree.KDTree(len(verts))
        for i, p in enumerate(self.src):
            self.kd.insert(Vector(p), i)
        self.kd.balance()
        self._cache = {}

    def weights_for(self, ob):
        key = ob.name
        if key not in self._cache:
            idx, wts = [], []
            for v in ob.data.vertices:
                found = self.kd.find_n(v.co, 4)
                ii = [f[1] for f in found]
                dd = np.array([f[2] for f in found])
                w = 1.0 / (dd + 0.002) ** 2
                idx.append(ii)
                wts.append(w / w.sum())
            self._cache[key] = (np.array(idx, dtype=np.int64).reshape(-1, 4), np.array(wts).reshape(-1, 4))
        return self._cache[key]

    def apply(self, ob, field):
        idx, wts = self.weights_for(ob)
        f = field[self.verts]           # deslocamento de cada vértice-fonte
        return (f[idx] * wts[..., None]).sum(axis=1)


def add_keys(ob, transfer, fields, threshold=1e-5):
    """Cria as formas no objeto (só as que mexem nele)."""
    n = len(ob.data.vertices)
    if n == 0:
        print("  (sem vértices)", ob.name)
        return 0
    basis = np.zeros(n * 3)
    ob.data.vertices.foreach_get("co", basis)
    basis = basis.reshape(-1, 3)
    made = 0
    for name, field in fields.items():
        d = transfer.apply(ob, field)
        if np.abs(d).max() < threshold:
            continue
        if ob.data.shape_keys is None:
            ob.shape_key_add(name="Basis", from_mix=False)
        sk = ob.shape_key_add(name=name, from_mix=False)
        sk.data.foreach_set("co", (basis + d).ravel())
        made += 1
    return made


def build_fields(base, weights, region):
    mask = head_mask(base, weights, region)
    face = {k: target_deltas(base, spec) for k, spec in FACE_KEYS.items()}
    for k, (a, b) in ETHNIC_KEYS.items():
        face[k] = diff_deltas(base, a, b, mask)
    body = {k: diff_deltas(base, a, b) for k, (a, b) in BODY_KEYS.items()}
    return face, body


def eye_fields(base, mhclo_path, load_mhclo, face_fields, z_shift):
    """Os olhos seguem a mesma forma exatamente (refaz o encaixe do .mhclo com o rosto mudado)."""
    coords0, _, _ = load_mhclo(mhclo_path, base)
    c0 = np.array(coords0)
    out = {}
    for name, field in face_fields.items():
        # campo está em metros do Blender; volta para o espaço do MakeHuman para refazer o encaixe
        mh = np.stack([field[:, 0] * 10.0, field[:, 2] * 10.0, -field[:, 1] * 10.0], axis=1)
        base.coords += mh
        c1 = np.array(load_mhclo(mhclo_path, base)[0])
        base.coords -= mh
        d = c1 - c0
        out[name] = _mh_to_bl(d)
    return out


def add_eye_keys(ob, fields):
    n = len(ob.data.vertices)
    basis = np.zeros(n * 3)
    ob.data.vertices.foreach_get("co", basis)
    basis = basis.reshape(-1, 3)
    ob.shape_key_add(name="Basis", from_mix=False)
    for name, d in fields.items():
        if len(d) != n:
            continue
        sk = ob.shape_key_add(name=name, from_mix=False)
        sk.data.foreach_set("co", (basis + d).ravel())


# ---------------------------------------------------------------- cabelos e barbas

def _faces_where(base, pred):
    return [f for f in base.faces if f[2] == "body" and all(pred(v) for v in f[0])]


def _mesh_from_faces(base, sel, z_shift, weights, name, make_mesh, assign_weights, to_bl):
    used = sorted({v for f in sel for v in f[0]})
    remap = {v: i for i, v in enumerate(used)}
    verts = [to_bl(base.coords[v]) + Vector((0, 0, z_shift)) for v in used]
    faces = [[remap[v] for v in f[0]] for f in sel]
    uv_faces = [[tuple(base.uvs[t]) for t in f[1]] for f in sel]
    ob = make_mesh(name, verts, faces, uv_faces)
    assign_weights(ob, {remap[v]: weights.get(v, {"head": 1.0}) for v in used})
    return ob


def _push(ob, amount_fn):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * amount_fn(v.co)
    bm.to_mesh(ob.data)
    bm.free()


def _taper(ob, thickness, rings=3):
    """Afina a borda (o cabelo/barba "nasce" da pele em vez de ter um degrau de capacete)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    ring = {v for v in bm.verts if v.is_boundary}
    seen = set(ring)
    for r in range(rings):
        k = 1.0 - r / rings
        for v in ring:
            v.co -= v.normal * thickness * k
        nxt = set()
        for v in ring:
            for e in v.link_edges:
                o = e.other_vert(v)
                if o not in seen:
                    seen.add(o)
                    nxt.add(o)
        ring = nxt
    bm.to_mesh(ob.data)
    bm.free()


def _smooth(ob, iters, factor=0.5):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    inner = [v for v in bm.verts if not v.is_boundary]
    for _ in range(iters):
        bmesh.ops.smooth_vert(bm, verts=inner, factor=factor, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(ob.data)
    bm.free()


def build_hair(base, weights, region, skel, z_shift, j, make_mesh, assign_weights, to_bl, inflate, relax, decimate,
               solidify, drop=0.0):
    raw = {}
    for bone, pairs in skel.weights.items():
        for vi, w in pairs:
            raw.setdefault(vi, {})[bone] = w
    e = j("eye.L____head")
    co = lambda v: to_bl(base.coords[v]) + Vector((0, 0, z_shift))

    def scalp(v):
        if region.get(v) != "HEAD":
            return False
        p = co(v)
        if abs(p.x) > 0.06 and p.z < e.z + 0.04 and p.y > e.y + 0.02:
            return False       # orelhas de fora
        # linha do cabelo: alta na testa, desce pelas têmporas até acima das orelhas e na nuca
        k = min(max((p.y - (e.y - 0.01)) / 0.09, 0.0), 1.0)
        hairline = e.z + 0.078 - drop - k * 0.1 - abs(p.x) * 0.15
        return p.z > hairline

    def jaw_w(v):
        w = raw.get(v, {})
        return w.get("jaw", 0.0) + w.get("special04", 0.0) * 0.5

    def lips_w(v):
        return sum(x for b, x in raw.get(v, {}).items() if b.startswith("oris"))

    mouth_z = e.z - 0.075
    out = []
    # cabelo curto: couro cabeludo levantado 7 mm, com a linha da testa
    short = _mesh_from_faces(base, _faces_where(base, scalp), z_shift, weights, "HairShort", make_mesh,
                             assign_weights, to_bl)
    inflate(short, 0.006, 5, 0.5)
    relax(short, 14)
    _taper(short, 0.006, 3)
    out.append(short)
    # cabelo comprido: mais volume e cai pela nuca até os ombros
    long_ = _mesh_from_faces(base, _faces_where(base, scalp), z_shift, weights, "HairLong", make_mesh,
                             assign_weights, to_bl)
    inflate(long_, 0.016, 6, 0.6)
    nape_z = e.z - 0.02
    bm = bmesh.new()
    bm.from_mesh(long_.data)
    for v in bm.verts:
        if v.co.y > e.y + 0.05 and v.co.z < nape_z + 0.04:
            k = min((nape_z + 0.04 - v.co.z) / 0.06, 1.0)
            v.co.z -= 0.09 * k
            v.co.y += 0.025 * k
            v.co.x *= 1.0 + 0.15 * k
    bm.to_mesh(long_.data)
    bm.free()
    relax(long_, 12)
    _taper(long_, 0.012, 3)
    out.append(long_)

    def beard_area(v):
        if region.get(v) not in ("HEAD", "NECK"):
            return False
        p = co(v)
        if lips_w(v) > 0.3 or p.z > e.z - 0.035 or p.y > e.y + 0.05 or abs(p.x) > 0.072:
            return False
        if p.z > mouth_z + 0.012 and abs(p.x) < 0.024:
            return False       # nariz
        # até um pouco abaixo do queixo (sem descer pelo pescoço)
        return p.z > mouth_z - 0.06 - max(0.0, 0.03 - abs(p.x)) * 0.0 and (p.y < e.y + 0.01 or p.z > mouth_z - 0.035)
    beard_sel = _faces_where(base, beard_area)
    beard = _mesh_from_faces(base, beard_sel, z_shift, weights, "Beard", make_mesh, assign_weights, to_bl)
    inflate(beard, 0.006, 4, 0.5)
    relax(beard, 8)
    _taper(beard, 0.006, 2)
    out.append(beard)
    blong = _mesh_from_faces(base, beard_sel, z_shift, weights, "BeardLong", make_mesh, assign_weights, to_bl)
    inflate(blong, 0.01, 5, 0.5)
    bm = bmesh.new()
    bm.from_mesh(blong.data)
    chin_z = mouth_z - 0.03
    for v in bm.verts:
        if v.co.z < chin_z + 0.02 and abs(v.co.x) < 0.045:
            k = (1.0 - abs(v.co.x) / 0.045) * min((chin_z + 0.02 - v.co.z) / 0.03, 1.0)
            v.co.z -= 0.06 * k
            v.co.y -= 0.012 * k
    bm.to_mesh(blong.data)
    bm.free()
    relax(blong, 10)
    _taper(blong, 0.009, 2)
    out.append(blong)

    def mustache_area(v):
        if region.get(v) != "HEAD":
            return False
        p = co(v)
        return lips_w(v) < 0.5 and abs(p.x) < 0.034 and mouth_z - 0.012 < p.z < mouth_z + 0.04 and p.y < e.y - 0.03
    must = _mesh_from_faces(base, _faces_where(base, mustache_area), z_shift, weights, "Mustache", make_mesh,
                            assign_weights, to_bl)
    inflate(must, 0.0045, 2, 0.4)
    out.append(must)

    # cicatriz: faixa estreita na bochecha esquerda (acompanha a superfície da pele)
    def scar_area(v):
        if region.get(v) != "HEAD":
            return False
        p = co(v)
        t = (p.z - (e.z - 0.055)) / 0.05
        line_x = 0.045 + t * 0.012
        return p.x > 0 and 0.0 < t < 1.0 and abs(p.x - line_x) < 0.006 and p.y < e.y + 0.02
    scar_sel = _faces_where(base, scar_area)
    if scar_sel:
        scar = _mesh_from_faces(base, scar_sel, z_shift, weights, "Scar", make_mesh, assign_weights, to_bl)
        inflate(scar, 0.0012, 1, 0.3)
        out.append(scar)
    for ob in list(out):
        if len(ob.data.polygons) == 0:
            print("  (vazio, removido)", ob.name)
            bpy.data.objects.remove(ob)
            out.remove(ob)
            continue
        if len(ob.data.polygons) > 1600:
            decimate(ob, 1600.0 / len(ob.data.polygons))
    return out
