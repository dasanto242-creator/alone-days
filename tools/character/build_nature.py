"""Gera a vegetação e as pedras do ALONE DAYS no Blender, por código.

Uso: ~/blender-venv/bin/python tools/character/build_nature.py <pasta de saída>

Saídas (assets/models/nature/):
  pine_a.glb, pine_b.glb  pinheiros: tronco (material "Bark") + galhos em cartões de agulhas
                          (material "Needles", usa a textura com transparência no jogo)
  pine_far.png            imagem do pinheiro (para os de longe: 2 cartões cruzados)
  rock_a.glb, rock_b.glb  pedras (material "Rock")
Os materiais de verdade (texturas, vento) são aplicados no Godot (tools/build_scenes.gd).
"""
import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector, noise

OUT = sys.argv[-1] if len(sys.argv) > 1 and not sys.argv[-1].endswith(".py") else \
    os.path.join(os.path.dirname(__file__), "../../assets/models/nature")
TEX = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/textures/world")


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def material(name, color):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*color, 1.0)
    return m


def trunk_mesh(bm, height, r0, r1, seg=10, rings=9, lean=0.0, seed=0):
    rnd = random.Random(seed)
    uv = bm.loops.layers.uv.verify()
    verts = []
    for j in range(rings + 1):
        t = j / rings
        z = height * t
        r = r0 + (r1 - r0) * (t ** 0.8)
        if j == 0:
            r *= 1.35   # base alargada (raízes)
        off = Vector((lean * t * t, 0.15 * math.sin(t * 5 + seed) * t, 0))
        ring = []
        for k in range(seg + 1):
            a = 2 * math.pi * k / seg
            rr = r * (1 + 0.06 * noise.noise(Vector((math.cos(a) * 2, math.sin(a) * 2, z * 0.7 + seed))))
            ring.append(bm.verts.new((off.x + math.cos(a) * rr, off.y + math.sin(a) * rr, z)))
        verts.append(ring)
    for j in range(rings):
        for k in range(seg):
            f = bm.faces.new((verts[j][k], verts[j][k + 1], verts[j + 1][k + 1], verts[j + 1][k]))
            f.material_index = 0
            f.smooth = True
            for loop, (uu, vv) in zip(f.loops, ((k / seg, j / rings), ((k + 1) / seg, j / rings),
                                                ((k + 1) / seg, (j + 1) / rings), (k / seg, (j + 1) / rings))):
                loop[uv].uv = (uu * 2.0, vv * height / 1.6)
    return lambda t: Vector((lean * t * t, 0.15 * math.sin(t * 5 + seed) * t, height * t))


def card(bm, base, direction, length, width, droop, roll, uv, idx=1):
    """Galho: cartão curvado (3 seções) de base até a ponta, com a textura de agulhas."""
    d = direction.normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-4:
        side = Vector((1, 0, 0))
    side.normalize()
    side = Matrix.Rotation(roll, 3, d) @ side
    rows = []
    for i in range(4):
        t = i / 3
        p = base + d * length * t + Vector((0, 0, -droop * length * t * t))
        w = width * (0.35 + 0.65 * math.sin(math.pi * min(t * 1.15, 1.0)) + 0.1 * (1 - t))
        rows.append((bm.verts.new(p - side * w * 0.5), bm.verts.new(p + side * w * 0.5), t))
    for i in range(3):
        a0, a1, t0 = rows[i]
        b0, b1, t1 = rows[i + 1]
        f = bm.faces.new((a0, a1, b1, b0))
        f.material_index = idx
        f.smooth = True
        for loop, (uu, vv) in zip(f.loops, ((0, t0), (1, t0), (1, t1), (0, t1))):
            loop[uv].uv = (uu, 0.03 + vv * 0.93)


def pine(name, height, seed, whorls, spread):
    rnd = random.Random(seed)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    axis = trunk_mesh(bm, height, 0.27 * height / 9.0, 0.03, seg=9, rings=8, lean=rnd.uniform(-0.3, 0.3), seed=seed)
    start = 0.2
    for w in range(whorls):
        t = start + (1 - start) * (w / whorls) ** 0.92
        center = axis(t)
        n = 7 if t < 0.55 else 6 if t < 0.8 else 4
        rot0 = rnd.uniform(0, 2 * math.pi)
        length = spread * (1.06 - t) ** 0.85 + 0.35
        for b in range(n):
            a = rot0 + 2 * math.pi * b / n + rnd.uniform(-0.3, 0.3)
            d = Vector((math.cos(a), math.sin(a), rnd.uniform(-0.05, 0.25)))
            ln = length * rnd.uniform(0.85, 1.12)
            base = center + Vector((math.cos(a), math.sin(a), 0)) * 0.05
            card(bm, base, d, ln, ln * 1.1, 0.28, 0.0, uv)
            card(bm, base + Vector((0, 0, 0.05)), d, ln * 0.92, ln * 0.6, 0.22, math.pi * 0.5, uv)
    # ponta (broto) com dois cartões verticais
    top = axis(1.0)
    for a in (0.0, math.pi * 0.5):
        d = Vector((0, 0, 1))
        s = Vector((math.cos(a), math.sin(a), 0))
        v0 = bm.verts.new(top - s * 0.45 + Vector((0, 0, -0.9)))
        v1 = bm.verts.new(top + s * 0.45 + Vector((0, 0, -0.9)))
        v2 = bm.verts.new(top + s * 0.06 + Vector((0, 0, 0.5)))
        v3 = bm.verts.new(top - s * 0.06 + Vector((0, 0, 0.5)))
        f = bm.faces.new((v0, v1, v2, v3))
        f.material_index = 1
        for loop, (uu, vv) in zip(f.loops, ((0, 0.03), (1, 0.03), (0.6, 0.96), (0.4, 0.96))):
            loop[uv].uv = (uu, vv)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    ob.data.materials.append(MATS["Bark"])
    ob.data.materials.append(MATS["Needles"])
    return ob


def tube(bm, pts, radii, seg=7, uvs=1.0):
    """Galho/tronco: tubo pela lista de pontos, com raio em cada ponto (material 0)."""
    uv = bm.loops.layers.uv.verify()
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = d.cross(Vector((0, 0, 1)))
        if side.length < 1e-3:
            side = Vector((1, 0, 0))
        side.normalize()
        up = side.cross(d).normalized()
        ring = []
        for k in range(seg + 1):
            a = 2 * math.pi * k / seg
            ring.append(bm.verts.new(p + (side * math.cos(a) + up * math.sin(a)) * radii[i]))
        rings.append(ring)
    for i in range(len(pts) - 1):
        for k in range(seg):
            f = bm.faces.new((rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k]))
            f.material_index = 0
            f.smooth = True
            for loop, (uu, vv) in zip(f.loops, ((k / seg, i), ((k + 1) / seg, i), ((k + 1) / seg, i + 1), (k / seg, i + 1))):
                loop[uv].uv = (uu * 2.0, vv * uvs)


def _branch(bm, rnd, base, d, length, r0, depth, tips, droop=0.0):
    n = 4
    pts, radii = [], []
    p = base.copy()
    dd = d.normalized()
    for i in range(n + 1):
        t = i / n
        pts.append(p.copy())
        radii.append(r0 * (1 - 0.65 * t) + 0.004)
        dd = (dd + Vector((rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), rnd.uniform(-0.1, 0.15) - droop))).normalized()
        p = p + dd * (length / n)
    tube(bm, pts, radii, seg=6 if depth > 0 else 5)
    if depth > 0:
        for k in range(rnd.randint(2, 3)):
            t = rnd.uniform(0.45, 0.9)
            i = int(t * n)
            nd = (dd + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(0.1, 0.7)))).normalized()
            _branch(bm, rnd, pts[i], nd, length * rnd.uniform(0.5, 0.7), radii[i] * 0.8, depth - 1, tips, droop)
    else:
        tips.append((pts[-1], dd))


def leaf_cluster(bm, center, size, rnd, idx=1):
    """Três cartões cruzados com a textura de folhas (copa redonda e cheia)."""
    uv = bm.loops.layers.uv.verify()
    for k in range(3):
        a = k * math.pi / 3 + rnd.uniform(-0.3, 0.3)
        tilt = rnd.uniform(-0.5, 0.5)
        sd = Vector((math.cos(a), math.sin(a), 0)) * size
        up = Vector((-math.sin(a) * tilt, math.cos(a) * tilt, 1.0)).normalized() * size
        if k == 2:
            sd = Vector((math.cos(a), math.sin(a), 0)) * size
            up = Vector((-math.sin(a), math.cos(a), 0.15)).normalized() * size   # deitado
        vs = [bm.verts.new(center - sd - up), bm.verts.new(center + sd - up), bm.verts.new(center + sd + up),
              bm.verts.new(center - sd + up)]
        f = bm.faces.new(vs)
        f.material_index = idx
        for loop, (uu, vv) in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
            loop[uv].uv = (uu, vv)


def oak(name, height, seed):
    rnd = random.Random(seed)
    bm = bmesh.new()
    axis = trunk_mesh(bm, height * 0.45, 0.32 * height / 10.0, 0.16 * height / 10.0, seg=10, rings=6,
                      lean=rnd.uniform(-0.3, 0.3), seed=seed)
    tips = []
    top = axis(1.0)
    for k in range(5):
        a = k * 2 * math.pi / 5 + rnd.uniform(-0.3, 0.3)
        d = Vector((math.cos(a), math.sin(a), rnd.uniform(0.6, 1.1)))
        _branch(bm, rnd, top - Vector((0, 0, rnd.uniform(0, 0.8))), d, height * 0.32, 0.13 * height / 10.0, 2, tips)
    _branch(bm, rnd, top, Vector((0, 0, 1)), height * 0.4, 0.12 * height / 10.0, 2, tips)
    for p, d in tips:
        leaf_cluster(bm, p + d * 0.3, rnd.uniform(1.0, 1.5) * height / 10.0, rnd)
    for k in range(10):   # miolo da copa (enche os buracos)
        c = top + Vector((rnd.uniform(-1, 1) * height * 0.22, rnd.uniform(-1, 1) * height * 0.22, rnd.uniform(0.15, 0.45) * height))
        leaf_cluster(bm, c, rnd.uniform(1.4, 1.9) * height / 10.0, rnd)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    ob.data.materials.append(MATS["Bark"])
    ob.data.materials.append(MATS["Leaves"])
    return ob


def dead_tree(name, height, seed):
    """Árvore morta do pântano: tronco torto, galhos secos retorcidos, sem folhas."""
    rnd = random.Random(seed)
    bm = bmesh.new()
    axis = trunk_mesh(bm, height * 0.6, 0.3 * height / 9.0, 0.08, seg=9, rings=7, lean=rnd.uniform(-0.8, 0.8), seed=seed)
    tips = []
    for k in range(6):
        t = rnd.uniform(0.35, 1.0)
        a = rnd.uniform(0, 2 * math.pi)
        d = Vector((math.cos(a), math.sin(a), rnd.uniform(0.0, 0.8)))
        _branch(bm, rnd, axis(t), d, height * rnd.uniform(0.2, 0.38), 0.07 * height / 9.0 * (1.2 - t * 0.5), 1, tips,
                droop=0.08)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    ob.data.materials.append(MATS["DeadBark"])
    return ob


def palm(name, height, seed):
    rnd = random.Random(seed)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    lean = rnd.uniform(0.8, 1.8)
    pts, radii = [], []
    for i in range(9):
        t = i / 8
        pts.append(Vector((lean * t * t, 0, height * t)))
        radii.append(0.2 - 0.07 * t + (0.04 if i % 2 == 0 else 0.0))   # anéis do tronco
    tube(bm, pts, radii, seg=8, uvs=0.6)
    top = pts[-1]
    for k in range(11):
        a = k * 2 * math.pi / 11 + rnd.uniform(-0.15, 0.15)
        d = Vector((math.cos(a), math.sin(a), rnd.uniform(0.15, 0.5)))
        card(bm, top, d, rnd.uniform(2.6, 3.4), 1.3, rnd.uniform(0.35, 0.55), 0.0, uv, idx=1)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    ob.data.materials.append(MATS["Bark"])
    ob.data.materials.append(MATS["Fronds"])
    return ob


def spire(name, seed, height):
    """Agulha de pedra do deserto: coluna erodida em camadas, mais grossa no pé e no topo."""
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=1.0, depth=1.0)
    ob = bpy.context.active_object
    ob.name = name
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.subdivide(number_cuts=14)
    bpy.ops.object.mode_set(mode="OBJECT")
    off = Vector((seed * 2.1, seed * 3.3, 0))
    for v in ob.data.vertices:
        z = v.co.z + 0.5
        r = 1.0 - 0.45 * math.sin(math.pi * min(z * 1.15, 1.0)) * (1 - z * 0.3)
        layer = 0.08 * math.sin(z * 38.0 + seed) + 0.06 * noise.noise(v.co * 3.0 + off)
        r *= 1.0 + layer + 0.25 * noise.fractal(v.co * 1.3 + off, 0.6, 2.0, 3)
        ang = math.atan2(v.co.y, v.co.x)
        v.co = Vector((math.cos(ang) * r, math.sin(ang) * r, z * height))
    for poly in ob.data.polygons:
        poly.use_smooth = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15)
    bpy.ops.object.mode_set(mode="OBJECT")
    ob.data.materials.append(MATS["Rock"])
    return ob


def rock(name, seed, size):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=1.0)
    ob = bpy.context.active_object
    ob.name = name
    me = ob.data
    off = Vector((seed * 3.1, seed * 1.7, seed * 2.3))
    for v in me.vertices:
        p = v.co
        n1 = noise.fractal(p * 0.9 + off, 0.6, 2.0, 4)
        n2 = noise.ridged_multi_fractal(p * 1.7 + off, 0.8, 2.0, 3, 1.0, 2.0)
        r = 1.0 + 0.32 * n1 + 0.08 * n2
        q = p * r
        q.z = q.z * 0.62 if q.z > 0 else q.z * 0.35   # achatada, enterrada
        v.co = Vector((q.x * size[0], q.y * size[1], q.z * size[2]))
    for poly in me.polygons:
        poly.use_smooth = True
    bpy.ops.object.shade_auto_smooth(angle=math.radians(50))
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15)
    bpy.ops.object.mode_set(mode="OBJECT")
    ob.data.materials.append(MATS["Rock"])
    return ob


def export(ob, path):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_materials="PLACEHOLDER")
    print("Exportado:", path)


def render_far(ob, path):
    """Imagem lateral do pinheiro com fundo transparente (para os cartões de longe)."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "CYCLES"
    if scene.render.engine == "CYCLES":
        scene.cycles.samples = 16
        scene.cycles.device = "CPU"
    scene.render.film_transparent = True
    scene.render.resolution_x = 256
    scene.render.resolution_y = 512
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    # materiais com as texturas de verdade para o render
    for mname, tex, alpha in (("Bark", "bark_albedo.png", False), ("Needles", "pine_needles.png", True)):
        m = MATS[mname]
        nt = m.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        img = nt.nodes.new("ShaderNodeTexImage")
        img.image = bpy.data.images.load(os.path.join(TEX, tex))
        nt.links.new(img.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha:
            nt.links.new(img.outputs["Alpha"], bsdf.inputs["Alpha"])
            m.blend_method = "CLIP" if hasattr(m, "blend_method") else m.blend_method
        bsdf.inputs["Roughness"].default_value = 0.8
    h = ob.dimensions.z
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = h * 1.04
    cam = link(bpy.data.objects.new("cam", cam_data))
    cam.location = (0, -30, h * 0.5)
    cam.rotation_euler = (math.radians(90), 0, 0)
    scene.camera = cam
    sun = link(bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.6, 0.65, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    scene.world = world
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("Imagem:", path, "altura", h)


MATS = {}


def main():
    reset()
    os.makedirs(OUT, exist_ok=True)
    MATS["Bark"] = material("Bark", (0.25, 0.18, 0.12))
    MATS["Needles"] = material("Needles", (0.12, 0.2, 0.09))
    MATS["Rock"] = material("Rock", (0.45, 0.44, 0.42))
    MATS["Leaves"] = material("Leaves", (0.15, 0.25, 0.08))
    MATS["DeadBark"] = material("DeadBark", (0.3, 0.27, 0.22))
    MATS["Fronds"] = material("Fronds", (0.2, 0.3, 0.1))
    if os.environ.get("ONLY") == "biomes":
        for ob, fn in ((oak("OakA", 10.0, 5), "oak_a.glb"), (oak("OakB", 8.0, 9), "oak_b.glb"),
                       (dead_tree("DeadA", 9.0, 4), "dead_a.glb"), (dead_tree("DeadB", 7.0, 12), "dead_b.glb"),
                       (palm("PalmA", 7.5, 3), "palm_a.glb"), (spire("SpireA", 1, 14.0), "spire_a.glb"),
                       (spire("SpireB", 2, 22.0), "spire_b.glb")):
            t = sum(len(p.vertices) - 2 for p in ob.data.polygons)
            print(f"  {ob.name}: {t} triângulos")
            export(ob, os.path.join(OUT, fn))
        return
    a = pine("PineA", 9.5, 3, 13, 2.5)
    b = pine("PineB", 12.5, 7, 15, 2.2)
    for ob in (a, b):
        t = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        print(f"  {ob.name}: {t} triângulos")
    export(a, os.path.join(OUT, "pine_a.glb"))
    export(b, os.path.join(OUT, "pine_b.glb"))
    r1 = rock("RockA", 1, (1.0, 0.8, 0.8))
    r2 = rock("RockB", 2, (1.4, 1.0, 1.1))
    export(r1, os.path.join(OUT, "rock_a.glb"))
    export(r2, os.path.join(OUT, "rock_b.glb"))
    for ob in (r1, r2, b):
        ob.hide_render = True
    render_far(a, os.path.join(OUT, "pine_far.png"))


if __name__ == "__main__":
    main()
