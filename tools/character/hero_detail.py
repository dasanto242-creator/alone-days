"""Detalhes do PROTAGONISTA (VARIANT vazio): cabelo de verdade (mechas em cartões com fios),
barba curta, cinto com fivela e bolsa, braçadeiras de couro, tiras e fivelas nas botas.

Tudo gerado por código a partir da malha do MakeHuman já vestida (sem modelos de terceiros).
As peças novas recebem pesos do osso mais próximo da roupa/pele de baixo, então acompanham o
corpo nas animações sem atravessar.
"""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Vector, kdtree


# ---------------------------------------------------------------- textura dos fios (cartões)

def hair_strand_texture(path, size=512, seed=3, color=(0.16, 0.11, 0.075), strands=170):
    """Fios de cabelo com transparência: centenas de linhas finas, mais grossas na raiz,
    afinando e rareando na ponta; tons um pouco diferentes por fio. RGBA (alfa = fio)."""
    from PIL import Image, ImageDraw
    rng = np.random.default_rng(seed)
    w = h = size
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    base = np.array(color)
    for i in range(strands):
        x0 = rng.uniform(0, w)
        length = rng.uniform(0.55, 1.0) * h
        wave = rng.uniform(-6, 6)
        tone = np.clip(base * rng.uniform(0.7, 1.5) + rng.uniform(-0.02, 0.03), 0, 1)
        col = tuple(int(c * 255) for c in tone)
        pts = []
        steps = 14
        for s in range(steps + 1):
            t = s / steps
            y = t * length
            x = x0 + wave * math.sin(t * math.pi * rng.uniform(0.6, 1.4)) + rng.normal(0, 0.4)
            pts.append((x, y))
        for s in range(steps):
            t = s / steps
            a = int(255 * (1.0 - t ** 1.6) * rng.uniform(0.8, 1.0))
            width = max(1, int(round(3.0 * (1.0 - t * 0.75))))
            d.line([pts[s], pts[s + 1]], fill=col + (a,), width=width)
    img.save(path)
    return path


# ---------------------------------------------------------------- utilidades

def _nearest_weights(src_ob):
    """Pesos de osso por vértice do objeto fonte + árvore para achar o mais perto."""
    kd = kdtree.KDTree(len(src_ob.data.vertices))
    for v in src_ob.data.vertices:
        kd.insert(src_ob.matrix_world @ v.co, v.index)
    kd.balance()
    names = {g.index: g.name for g in src_ob.vertex_groups}
    wts = []
    for v in src_ob.data.vertices:
        wts.append({names[g.group]: g.weight for g in v.groups if g.weight > 0.01})
    return kd, wts


def _copy_weights(ob, kd, wts, fallback="head"):
    for v in ob.data.vertices:
        _, idx, _ = kd.find(v.co)
        wd = wts[idx] if idx is not None and wts[idx] else {fallback: 1.0}
        total = sum(wd.values()) or 1.0
        for bone, w in wd.items():
            vg = ob.vertex_groups.get(bone) or ob.vertex_groups.new(name=bone)
            vg.add([v.index], w / total, "REPLACE")


def _new_mesh(name, verts, faces, uvs=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    if uvs is not None:
        layer = me.uv_layers.new(name="UVMap")
        for poly in me.polygons:
            for li, vi in zip(poly.loop_indices, poly.vertices):
                layer.data[li].uv = uvs[vi]
    me.validate()
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ---------------------------------------------------------------- cabelo em mechas

def hair_cards(scalp, eye, n_cards=420, seed=7):
    """Mechas sobre o couro cabeludo: cartões de 3 segmentos, penteados para trás e para os
    lados, curvando com a cabeça e caindo um pouco na nuca. Pesos copiados do couro cabeludo."""
    rng = np.random.default_rng(seed)
    me = scalp.data
    me.calc_loop_triangles()
    tris = [t for t in me.loop_triangles]
    areas = np.array([t.area for t in tris])
    probs = areas / areas.sum()
    verts, faces, uvs = [], [], []
    up = Vector((0, 0, 1))
    center = Vector((0.0, eye.y + 0.05, eye.z + 0.02))   # centro da cabeça (aproximado)
    for k in range(n_cards):
        t = tris[int(rng.choice(len(tris), p=probs))]
        # ponto aleatório no triângulo
        a, b = rng.random(2)
        if a + b > 1:
            a, b = 1 - a, 1 - b
        p0 = Vector(me.vertices[t.vertices[0]].co)
        p1 = Vector(me.vertices[t.vertices[1]].co)
        p2 = Vector(me.vertices[t.vertices[2]].co)
        root = p0 + (p1 - p0) * a + (p2 - p0) * b
        n = (root - center).normalized().lerp(Vector(t.normal), 0.5).normalized()
        # penteado: da testa para trás, e nas laterais para trás e para baixo
        side = root.x
        comb = Vector((side * 2.5, 1.0, -0.35 - abs(side) * 4.0))
        if root.y > eye.y + 0.07:            # nuca: cai para baixo
            comb = Vector((side * 1.5, 0.35, -1.0))
        comb = (comb - n * comb.dot(n)).normalized()
        across = n.cross(comb).normalized()
        length = rng.uniform(0.05, 0.095) * (0.75 if root.y < eye.y + 0.0 else 1.0)
        width = rng.uniform(0.014, 0.024)
        lift0 = 0.0035
        segs = 3
        base_i = len(verts)
        for s in range(segs + 1):
            u = s / segs
            # curva acompanhando a cabeça: vai empurrando para dentro conforme avança
            pos = root + comb * (length * u) + n * (lift0 + 0.003 * u - 0.012 * u * u)
            pos += Vector((0, 0, -0.012 * u * u))           # peso: pende um pouco
            wdt = width * (1.0 - 0.35 * u)
            verts.append(pos - across * wdt * 0.5)
            verts.append(pos + across * wdt * 0.5)
            uvs.append((0.0 + (k % 4) * 0.25, 1.0 - u))
            uvs.append((0.25 + (k % 4) * 0.25, 1.0 - u))
        for s in range(segs):
            i = base_i + s * 2
            faces.append((i, i + 1, i + 3, i + 2))
    ob = _new_mesh("HairCards", verts, faces, uvs)
    kd, wts = _nearest_weights(scalp)
    _copy_weights(ob, kd, wts)
    return ob


# ---------------------------------------------------------------- faixas em volta do corpo

def _ring_profile(src, center, axis, halfwidth, nbins=48, max_r=0.4):
    """Raio da superfície de `src` em volta de um eixo, numa fatia (para cinto/tiras)."""
    axis = axis.normalized()
    ref = Vector((0, -1, 0))
    if abs(ref.dot(axis)) > 0.9:
        ref = Vector((1, 0, 0))
    e1 = (ref - axis * ref.dot(axis)).normalized()
    e2 = axis.cross(e1)
    radii = [0.0] * nbins
    for v in src.data.vertices:
        d = v.co - center
        h = d.dot(axis)
        if abs(h) > halfwidth:
            continue
        x, y = d.dot(e1), d.dot(e2)
        if math.hypot(x, y) > max_r:
            continue      # outra perna, braço pendurado...
        ang = math.atan2(y, x)
        bi = int((ang + math.pi) / (2 * math.pi) * nbins) % nbins
        radii[bi] = max(radii[bi], math.hypot(x, y))
    # buracos (sem vértice naquela direção): interpola dos vizinhos
    for _ in range(nbins):
        for i in range(nbins):
            if radii[i] == 0.0:
                a, b = radii[i - 1], radii[(i + 1) % nbins]
                if a > 0 or b > 0:
                    radii[i] = max(a, b)
    sm = [(radii[i - 1] + 2 * radii[i] + radii[(i + 1) % nbins]) / 4 for i in range(nbins)]
    return sm, e1, e2


def band(name, src, center, axis, height, thickness, offset, nbins=48, max_r=0.4):
    """Faixa (cinto, tira, braçadeira) justa em volta de `src`, com espessura de verdade."""
    radii, e1, e2 = _ring_profile(src, center, axis, height * 0.8, nbins, max_r)
    axis = axis.normalized()
    verts, faces = [], []
    for i in range(nbins):
        ang = -math.pi + (i + 0.5) / nbins * 2 * math.pi
        d = e1 * math.cos(ang) + e2 * math.sin(ang)
        r = radii[i] + offset
        for hh in (-height * 0.5, height * 0.5):
            verts.append(center + axis * hh + d * r)
            verts.append(center + axis * hh + d * (r + thickness))
    # cada coluna: [baixo-dentro, baixo-fora, cima-dentro, cima-fora]
    for i in range(nbins):
        a = i * 4
        b = ((i + 1) % nbins) * 4
        faces.append((a + 1, b + 1, b + 3, a + 3))   # fora
        faces.append((a + 2, b + 2, b + 0, a + 0))   # dentro
        faces.append((a + 3, b + 3, b + 2, a + 2))   # cima
        faces.append((a + 0, b + 0, b + 1, a + 1))   # baixo
    ob = _new_mesh(name, verts, faces)
    kd, wts = _nearest_weights(src)
    _copy_weights(ob, kd, wts, "root")
    return ob, radii, e1, e2


def _box(verts, faces, c, sx, sy, sz, rot=None):
    i = len(verts)
    for dx in (-1, 1):
        for dy in (-1, 1):
            for dz in (-1, 1):
                v = Vector((dx * sx, dy * sy, dz * sz))
                if rot is not None:
                    v = rot @ v
                verts.append(c + v)
    q = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    for f in q:
        faces.append(tuple(i + k for k in f))


def buckle(name, center, normal, up, w=0.05, h=0.045, t=0.006, bar=0.008):
    """Fivela: moldura retangular de metal (4 barras) + pino, virada para `normal`."""
    normal = normal.normalized()
    right = up.cross(normal).normalized()
    up = normal.cross(right).normalized()
    from mathutils import Matrix
    rot = Matrix((right, up, normal)).transposed()
    verts, faces = [], []
    for sy in (-1, 1):
        _box(verts, faces, center + up * sy * (h * 0.5 - bar * 0.5), w * 0.5, bar * 0.5, t * 0.5, rot)
    for sx in (-1, 1):
        _box(verts, faces, center + right * sx * (w * 0.5 - bar * 0.5), bar * 0.5, h * 0.5, t * 0.5, rot)
    _box(verts, faces, center + normal * t * 0.4, bar * 0.35, h * 0.42, t * 0.4, rot)   # pino
    return _new_mesh(name, verts, faces)


def pouch(name, center, normal, up, w=0.12, h=0.13, d=0.05):
    """Bolsa de couro no cinto: corpo arredondado (caixa chanfrada) e aba por cima."""
    normal = normal.normalized()
    right = up.cross(normal).normalized()
    up = normal.cross(right).normalized()
    from mathutils import Matrix
    rot = Matrix((right, up, normal)).transposed()
    verts, faces = [], []
    _box(verts, faces, center, w * 0.5, h * 0.5, d * 0.5, rot)
    _box(verts, faces, center + up * h * 0.3 + normal * d * 0.52, w * 0.52, h * 0.24, 0.006, rot)   # aba
    ob = _new_mesh(name, verts, faces)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.008, segments=2, affect="EDGES")
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def bracer_faces(region, base, skel_j, side):
    """Faces do antebraço (do punho até o meio) para a braçadeira de couro."""
    s = side
    elbow = skel_j(f"lowerarm01.{s}____head")
    wrist = skel_j(f"wrist.{s}____head")
    axis = wrist - elbow
    ln = axis.length

    def f(fv, co):
        for v in fv:
            if region.get(v) != "FOREARM":
                return False
            t = (co(v) - elbow).dot(axis) / (ln * ln)
            if t < 0.5 or t > 0.9:
                return False
        return True
    return f


def merge_into(target, obs):
    """Junta objetos em um (mesmo material) — menos chamadas de desenho no celular."""
    if not obs:
        return target
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in obs + [target]:
        o.select_set(True)
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.join()
    return target
