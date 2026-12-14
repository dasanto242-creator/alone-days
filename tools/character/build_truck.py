"""Gera a CAMINHONETE do ALONE DAYS (picape cabine simples, caçamba, santo antônio) no Blender.

Uso: ~/blender-venv/bin/python tools/character/build_truck.py <saida.glb>

Peças exportadas (nós separados no glTF, usados pelo jogo em scripts/vehicles/truck.gd):
  Body          carroceria (lata, vidros, para-choques, faróis, grade, santo antônio, caçamba oca)
  Door_FL       porta do motorista (origem na dobradiça; gira no eixo vertical), com retrovisor
  Tailgate      tampa da caçamba (origem na dobradiça de baixo; abre para trás e para baixo)
  Hood          capô (origem na dobradiça perto do para-brisa)
  SteeringWheel volante (origem no centro)
  Wheel_FL/FR/RL/RR  rodas (origem no centro; giram em X)
  Interior      painel com relógios, banco inteiriço, câmbio, assoalho
  Engine        motor, radiador e bateria (aparece com o capô aberto)
  Marcadores (empties): Seat, Exit_L, CoolerSlot, RearStand, HeadL, HeadR, TailL, TailR, RodRack
Medidas em car_layout.py (as mesmas das animações de entrar/dirigir/pôr o cooler).
"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import car_layout as L  # noqa: E402
import survivor_materials as mats  # noqa: E402

OUT = sys.argv[-1] if len(sys.argv) > 1 and sys.argv[-1].endswith(".glb") else \
    os.path.join(HERE, "../../assets/models/vehicles/truck.glb")


def lin(c):
    return tuple(x ** 2.2 for x in c)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def select_only(ob):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def apply_mods(ob):
    select_only(ob)
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def extrude_profile(name, pts, x0, x1):
    """Perfil lateral (y, z) extrudado de x0 a x1."""
    bm = bmesh.new()
    vs = [bm.verts.new((x0, y, z)) for y, z in pts]
    f = bm.faces.new(vs)
    ret = bmesh.ops.extrude_face_region(bm, geom=[f])
    moved = [v for v in ret["geom"] if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=moved, vec=(x1 - x0, 0, 0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me))


def box(name, center, size, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    m = Matrix.Diagonal((*size, 1.0))
    if rot is not None:
        m = rot.to_4x4() @ m
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ m, verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me))


def lathe(name, profile, segments=24):
    """Perfil (raio, x) girado em volta do eixo X (rodas, cubos)."""
    bm = bmesh.new()
    rings = []
    for i in range(segments):
        a = 2 * math.pi * i / segments
        rings.append([bm.verts.new((x, r * math.cos(a), r * math.sin(a))) for r, x in profile])
    for i in range(segments):
        r0, r1 = rings[i], rings[(i + 1) % segments]
        for k in range(len(profile) - 1):
            try:
                bm.faces.new((r0[k], r1[k], r1[k + 1], r0[k + 1]))
            except ValueError:
                pass
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me))


def tube(name, pts, r, seg=10):
    """Tubo (santo antônio, para-choque de tubo) passando pelos pontos."""
    obs = []
    for i in range(len(pts) - 1):
        a, b = Vector(pts[i]), Vector(pts[i + 1])
        d = b - a
        ln = d.length
        c = lathe(f"{name}_{i}", [(0.0, -ln / 2 - r), (r, -ln / 2), (r, ln / 2), (0.0, ln / 2 + r)], seg)
        rot = Vector((1, 0, 0)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        c.data.transform(rot)
        c.location = (a + b) / 2
        obs.append(c)
    return join(obs, name)


def torus(name, major, minor, seg=28, sides=10):
    bm = bmesh.new()
    rings = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        ring = []
        for k in range(sides):
            b = 2 * math.pi * k / sides
            rr = major + minor * math.cos(b)
            ring.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), minor * math.sin(b))))
        rings.append(ring)
    for i in range(seg):
        for k in range(sides):
            bm.faces.new((rings[i][k], rings[(i + 1) % seg][k], rings[(i + 1) % seg][(k + 1) % sides], rings[i][(k + 1) % sides]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new(name, me))


def boolean(target, cutter, op):
    m = target.modifiers.new("Bool", "BOOLEAN")
    m.operation = op
    m.object = cutter
    m.solver = "EXACT"
    apply_mods(target)


def join(obs, name):
    obs = [o for o in obs if o is not None]
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    return ob


def set_origin(ob, point):
    p = Vector(point)
    ob.data.transform(Matrix.Translation(-(p - ob.location)))
    ob.location = p


def material(name, color, rough, metal=0.0, emission=None, alpha=1.0, strength=2.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*lin(color), 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emission:
        b.inputs["Emission Color"].default_value = (*lin(emission), 1.0)
        b.inputs["Emission Strength"].default_value = strength
    if alpha < 1.0:
        b.inputs["Alpha"].default_value = alpha
        m.surface_render_method = "BLENDED"
    return m


def arch(yc, r, zc, start_deg, end_deg, n=10):
    return [(yc + r * math.cos(math.radians(start_deg + (end_deg - start_deg) * i / n)),
             zc + r * math.sin(math.radians(start_deg + (end_deg - start_deg) * i / n))) for i in range(n + 1)]


# ---------------------------------------------------------------- carroceria

BOTTOM = 0.5


def lower_profile():
    r = L.WHEEL_RADIUS + 0.11
    zc = L.WHEEL_RADIUS
    top = [(-2.56, BOTTOM + 0.06), (-2.6, 0.82), (-2.6, L.BED_TOP), (-0.8, L.BED_TOP), (-0.76, 1.26), (1.0, 1.24),
           (2.38, 1.14), (2.52, 1.06), (2.6, 0.92), (2.62, 0.62), (2.55, BOTTOM + 0.04), (2.42, BOTTOM)]
    bottom = [(L.AXLE_FRONT + r + 0.04, BOTTOM)] + arch(L.AXLE_FRONT, r, zc, -2, 182)[1:-1] + \
        [(L.AXLE_FRONT - r - 0.04, BOTTOM), (L.AXLE_REAR + r + 0.04, BOTTOM)] + \
        arch(L.AXLE_REAR, r, zc, -2, 182)[1:-1] + [(L.AXLE_REAR - r - 0.04, BOTTOM)]
    return top + bottom


def cab_profile():
    return [(1.02, 1.22), (0.44, 1.8), (0.3, 1.84), (-0.56, 1.85), (-0.7, 1.8), (-0.76, 1.22)]


def build_body():
    w = L.WIDTH / 2
    lower = extrude_profile("Lower", lower_profile(), -w, w)
    cab = extrude_profile("Cab", cab_profile(), -0.86, 0.86)
    for v in cab.data.vertices:  # teto mais estreito que a cintura
        if v.co.z > 1.5:
            v.co.x *= 0.93
    for ob, bw in ((lower, 0.045), (cab, 0.035)):
        m = ob.modifiers.new("Bevel", "BEVEL")
        m.width = bw
        m.segments = 3
        m.limit_method = "ANGLE"
        m.angle_limit = math.radians(25)
        apply_mods(ob)
    boolean(lower, cab, "UNION")
    bpy.data.objects.remove(cab)
    body = lower
    body.name = "Body"
    # caçamba oca
    bed = box("BedHollow", (0, (L.BED_Y[0] + L.BED_Y[1]) / 2, L.BED_FLOOR + 0.5),
              (L.BED_HALF_W * 2, L.BED_Y[1] - L.BED_Y[0], 1.0))
    boolean(body, bed, "DIFFERENCE")
    bpy.data.objects.remove(bed)
    # cabine oca: caixa + cópia encolhida da parte de cima (vidros com espessura)
    inner_box = box("InnerBox", (0, 0.15, L.FLOOR + 0.28), (1.66, 1.62, 0.6))
    inner_cab = extrude_profile("InnerCab", [(0.94, 1.2), (0.4, 1.75), (0.28, 1.78), (-0.52, 1.79), (-0.64, 1.75),
                                             (-0.68, 1.2)], -0.8, 0.8)
    for v in inner_cab.data.vertices:
        if v.co.z > 1.5:
            v.co.x *= 0.93
    boolean(inner_box, inner_cab, "UNION")
    bpy.data.objects.remove(inner_cab)
    boolean(body, inner_box, "DIFFERENCE")
    bpy.data.objects.remove(inner_box)
    # cofre do motor (aparece com o capô aberto)
    bay = box("Bay", (0, 1.78, 0.98), (1.62, 1.36, 0.5))
    boolean(body, bay, "DIFFERENCE")
    bpy.data.objects.remove(bay)
    # porta do motorista
    hx, hy = L.DOOR_HINGE
    z0, z1 = L.DOOR_Z
    cut = box("DoorCut", (hx + 0.05, (hy + L.DOOR_REAR_Y) / 2, (z0 + z1) / 2), (0.4, hy - L.DOOR_REAR_Y, z1 - z0))
    door = body.copy()
    door.data = body.data.copy()
    link(door)
    door.name = "Door_FL"
    boolean(door, cut, "INTERSECT")
    cut2 = box("DoorCut2", (hx + 0.05, (hy + L.DOOR_REAR_Y) / 2, (z0 + z1) / 2),
               (0.42, hy - L.DOOR_REAR_Y + 0.012, z1 - z0 + 0.012))
    boolean(body, cut2, "DIFFERENCE")
    for c in (cut, cut2):
        bpy.data.objects.remove(c)
    # tampa da caçamba
    ty, tz = L.TAILGATE_HINGE
    tcut = box("TgCut", (0, ty - 0.02, tz + 0.25), (L.BED_HALF_W * 2 + 0.14, 0.16, 0.5))
    tail = body.copy()
    tail.data = body.data.copy()
    link(tail)
    tail.name = "Tailgate"
    boolean(tail, tcut, "INTERSECT")
    tcut2 = box("TgCut2", (0, ty - 0.02, tz + 0.25), (L.BED_HALF_W * 2 + 0.152, 0.17, 0.512))
    boolean(body, tcut2, "DIFFERENCE")
    for c in (tcut, tcut2):
        bpy.data.objects.remove(c)
    # capô
    hy2, hz2 = L.HOOD_HINGE
    hcut = box("HoodCut", (0, 1.76, 1.26), (1.7, 1.42, 0.2))
    hood = body.copy()
    hood.data = body.data.copy()
    link(hood)
    hood.name = "Hood"
    boolean(hood, hcut, "INTERSECT")
    hcut2 = box("HoodCut2", (0, 1.76, 1.26), (1.712, 1.43, 0.21))
    boolean(body, hcut2, "DIFFERENCE")
    for c in (hcut, hcut2):
        bpy.data.objects.remove(c)
    return body, door, tail, hood


def assign_body_materials(ob, paint, glass, trim):
    ob.data.materials.clear()
    for m in (paint, glass, trim):
        ob.data.materials.append(m)
    for p in ob.data.polygons:
        c = p.center
        n = p.normal
        in_cab = -0.75 < c.y < 1.0
        is_glass = in_cab and 1.32 < c.z < 1.78
        if is_glass and abs(c.x) > 0.7 and n.y > 0.3:
            is_glass = False   # coluna A
        if is_glass and abs(n.z) > 0.7:
            is_glass = False   # teto/assoalho
        if is_glass and -0.65 < c.y < -0.55 and abs(c.x) > 0.62:
            is_glass = False   # coluna B
        if is_glass:
            p.material_index = 1
        elif c.z < BOTTOM + 0.12 or (c.z < 0.75 and abs(c.y) > 2.45) or (c.z < 0.95 and n.z < -0.3) \
                or (abs(c.y) < 2.5 and c.z < 0.92 and abs(c.x) < 0.7 and n.z > 0.6):
            p.material_index = 2   # saias, caixas de roda, para-choques pretos
        else:
            p.material_index = 0
        p.use_smooth = True


def paint_material():
    """Pintura vermelho-vinho já um pouco queimada de sol, barro na parte de baixo (vira textura)."""
    mat = bpy.data.materials.new("Paint")
    nt = mats._nodes(mat)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    vec = mats._coord(nt)
    base = lin((0.46, 0.08, 0.07))
    faded = lin((0.58, 0.2, 0.16))
    col = mats._mix(nt, mats._noise(nt, vec, 1.2, 3.0, 0.5), base, faded)
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(vec, sep.inputs[0])
    # barro de estrada de terra: forte embaixo e atrás das rodas
    low = mats._math(nt, "SUBTRACT", 1.0, mats._math(nt, "MULTIPLY", sep.outputs["Z"], 1.25))
    dirt_amt = mats._math(nt, "MULTIPLY", mats._math(nt, "MAXIMUM", low, 0.0), mats._noise(nt, vec, 5.0, 6.0, 0.6))
    col = mats._mix(nt, mats._math(nt, "MULTIPLY", dirt_amt, 1.7), col, lin((0.42, 0.31, 0.2)))
    # faixa lateral clara
    band = mats._math(nt, "MULTIPLY", mats._math(nt, "GREATER_THAN", sep.outputs["Z"], 1.0),
                      mats._math(nt, "LESS_THAN", sep.outputs["Z"], 1.06))
    col = mats._mix(nt, mats._math(nt, "MULTIPLY", band, 0.85), col, lin((0.82, 0.8, 0.74)))
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.42
    return mat, nt


# ---------------------------------------------------------------- rodas, volante, interior, motor

def build_wheel(name, center, left):
    r = L.WHEEL_RADIUS
    w = L.WHEEL_WIDTH / 2
    prof = [(r * 0.6, -w), (r * 0.88, -w), (r * 0.97, -w * 0.85), (r, -w * 0.5), (r, w * 0.5),
            (r * 0.97, w * 0.85), (r * 0.88, w), (r * 0.6, w)]
    tire = lathe(name + "_t", prof, 36)
    # cravos: blocos ao redor da banda de rodagem
    lugs = []
    for i in range(18):
        a = 2 * math.pi * i / 18
        for s in (-1, 1):
            lugs.append(box(f"{name}_lug{i}{s}", (s * w * 0.42, (r + 0.008) * math.cos(a + s * 0.09), (r + 0.008) * math.sin(a + s * 0.09)),
                            (w * 0.62, 0.075, 0.03), Matrix.Rotation(a + s * 0.09, 3, "X")))
    rim = lathe(name + "_r", [(r * 0.5, w * 0.36), (r * 0.6, w * 0.32), (r * 0.6, -w * 0.6), (r * 0.5, -w * 0.6)], 30)
    hubc = lathe(name + "_h", [(0.0, w * 0.5), (r * 0.12, w * 0.5), (r * 0.16, w * 0.4), (r * 0.16, w * 0.1), (0.0, w * 0.1)], 16)
    spokes = []
    for i in range(6):
        a = 2 * math.pi * i / 6
        spokes.append(box(f"{name}_sp{i}", (w * 0.32, r * 0.33 * math.cos(a), r * 0.33 * math.sin(a)),
                          (0.05, 0.06, r * 0.36), Matrix.Rotation(a - math.pi / 2, 3, "X")))
    rim = join([rim, hubc] + spokes, name + "_r")
    nuts = [box(f"{name}_nut{i}", (w * 0.52, r * 0.15 * math.cos(2 * math.pi * i / 6), r * 0.15 * math.sin(2 * math.pi * i / 6)),
                (0.02, 0.025, 0.025)) for i in range(6)]
    for o in [tire] + lugs:
        o.data.materials.append(MAT["tire"])
    for o in [rim] + nuts:
        o.data.materials.append(MAT["rim"])
    ob = join([tire, rim] + lugs + nuts, name)
    if left:
        ob.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
    ob.location = center
    return ob


def build_steering_wheel():
    ring = torus("SW_ring", L.STEER_RADIUS, 0.018)
    hub = lathe("SW_hub", [(0.0, -0.03), (0.055, -0.03), (0.06, 0.0), (0.045, 0.025), (0.0, 0.03)], 14)
    hub.data.transform(Matrix.Rotation(math.pi / 2, 4, "Y"))
    spokes = []
    for a in (90, 210, 330):
        r = math.radians(a)
        spokes.append(box("SW_s%d" % a, (math.cos(r) * L.STEER_RADIUS * 0.5, math.sin(r) * L.STEER_RADIUS * 0.5, -0.005),
                          (L.STEER_RADIUS * 0.85, 0.038, 0.014), Matrix.Rotation(r, 3, "Z")))
    col = lathe("SW_col", [(0.024, -0.32), (0.024, -0.02)], 10)
    col.data.transform(Matrix.Rotation(math.pi / 2, 4, "Y"))
    for o in [ring, hub, col] + spokes:
        o.data.materials.append(MAT["plastic"])
    sw = join([ring, hub, col] + spokes, "SteeringWheel")
    sw.location = L.STEER_CENTER
    sw.rotation_euler = (math.radians(L.STEER_TILT_DEG), 0, 0)
    return sw


def build_interior():
    parts = []
    fz = L.FLOOR
    parts.append((box("Dash", (0, 0.76, fz + 0.5), (1.62, 0.42, 0.36)), "plastic"))
    parts.append((box("DashTop", (0, 0.66, fz + 0.7), (1.62, 0.3, 0.06), Matrix.Rotation(math.radians(-10), 3, "X")), "plastic"))
    parts.append((box("Floor", (0, 0.1, fz + 0.01), (1.62, 1.5, 0.03)), "mat"))
    sx, sy, sz = L.SEAT
    # banco inteiriço (cabine simples)
    parts.append((box("Cushion", (0, sy - 0.06, sz + 0.42), (1.5, 0.52, 0.13), Matrix.Rotation(math.radians(-6), 3, "X")), "seat"))
    parts.append((box("Back", (0, sy - 0.4, sz + 0.84), (1.5, 0.12, 0.72), Matrix.Rotation(math.radians(-14), 3, "X")), "seat"))
    for x in (sx, -sx):
        parts.append((box("Head", (x, sy - 0.5, sz + 1.3), (0.28, 0.1, 0.2), Matrix.Rotation(math.radians(-14), 3, "X")), "seat"))
    # câmbio e freio de mão
    parts.append((box("Shifter", (0.05, 0.3, fz + 0.3), (0.025, 0.025, 0.45), Matrix.Rotation(math.radians(-15), 3, "X")), "plastic"))
    parts.append((box("Knob", (0.05, 0.36, fz + 0.53), (0.05, 0.05, 0.05)), "plastic"))
    # relógios (velocímetro e conta-giros) acesos
    for x in (L.SEAT[0] - 0.09, L.SEAT[0] + 0.09):
        g = lathe("Gauge", [(0.0, 0.0), (0.065, 0.0), (0.065, 0.01)], 18)
        g.data.transform(Matrix.Rotation(math.pi / 2, 4, "Z"))
        g.location = (x, 0.555, fz + 0.62)
        g.rotation_euler = (math.radians(-80), 0, 0)
        parts.append((g, "gauge"))
    # retrovisor interno
    parts.append((box("InMirror", (0, 0.36, 1.72), (0.24, 0.02, 0.07)), "plastic"))
    for ob, m in parts:
        ob.data.materials.append(MAT[m])
    return join([o for o, _ in parts], "Interior")


def build_engine():
    parts = [(box("Block", (0, 1.7, 0.95), (0.62, 0.6, 0.42)), "engine"),
             (box("Head", (0, 1.7, 1.17), (0.5, 0.52, 0.06)), "rim"),
             (box("Radiator", (0, 2.38, 0.95), (1.2, 0.06, 0.42)), "engine"),
             (box("Battery", (0.55, 1.4, 0.92), (0.24, 0.17, 0.2)), "plastic"),
             (box("Filter", (-0.5, 1.5, 1.02), (0.3, 0.3, 0.16)), "engine")]
    for ob, m in parts:
        ob.data.materials.append(MAT[m])
    return join([o for o, _ in parts], "Engine")


def build_details():
    det = []
    w = L.WIDTH / 2
    for x in (-0.66, 0.66):
        det.append((box("HeadL", (x, 2.6, 0.96), (0.32, 0.05, 0.16)), "headlight"))
        det.append((box("Blink", (x * 1.2, 2.58, 0.83), (0.12, 0.04, 0.06)), "blinker"))
        det.append((box("TailL", (x * 1.18, -2.61, 1.08), (0.12, 0.04, 0.36)), "taillight"))
    # grade cromada
    for k in range(5):
        det.append((box("Grille%d" % k, (0, 2.62, 0.84 + k * 0.045), (0.86, 0.03, 0.018)), "chrome"))
    det.append((box("Badge", (0, 2.63, 0.96), (0.14, 0.01, 0.05)), "chrome"))
    # para-choques cromados (tubo largo)
    det.append((box("BumperF", (0, 2.66, 0.62), (1.9, 0.14, 0.2)), "chrome"))
    det.append((box("BumperR", (0, -2.66, 0.62), (1.9, 0.12, 0.17)), "chrome"))
    det.append((box("Step", (0, -2.72, 0.62), (0.4, 0.1, 0.06)), "trim"))
    det.append((box("PlateF", (0, 2.75, 0.62), (0.4, 0.015, 0.13)), "plate"))
    det.append((box("PlateR", (0, -2.66, 0.92), (0.4, 0.015, 0.13)), "plate"))
    det.append((box("MirrorR", (w + 0.16, 0.7, 1.42), (0.2, 0.06, 0.14)), "plastic"))
    det.append((box("MirrorArmR", (w + 0.06, 0.76, 1.38), (0.14, 0.03, 0.03)), "plastic"))
    det.append((box("HandleR", (w + 0.005, -0.45, 1.2), (0.03, 0.15, 0.03)), "chrome"))
    # limpadores de para-brisa e antena
    for x in (-0.38, 0.22):
        det.append((box("Wiper", (x, 0.95, 1.3), (0.5, 0.02, 0.02), Matrix.Rotation(math.radians(8), 3, "Z")), "plastic"))
    det.append((box("Antenna", (0.86, 0.96, 1.6), (0.008, 0.008, 0.7)), "plastic"))
    # assoalho da caçamba com frisos e tampa do tanque
    for k in range(6):
        det.append((box("Rib%d" % k, (-0.6 + k * 0.24, (L.BED_Y[0] + L.BED_Y[1]) / 2, L.BED_FLOOR + 0.012),
                        (0.06, L.BED_Y[1] - L.BED_Y[0] - 0.05, 0.02)), "trim"))
    det.append((box("Fuel", (-w - 0.005, -1.0, 1.05), (0.02, 0.14, 0.14)), "trim"))
    for ob, m in det:
        ob.data.materials.append(MAT[m])
    # santo antônio (arco de tubo atrás da cabine)
    by = L.BED_Y[1] - 0.12
    bar = tube("RollBar", [(-0.78, by, L.BED_TOP - 0.02), (-0.72, by - 0.02, 1.98), (0.72, by - 0.02, 1.98),
                           (0.78, by, L.BED_TOP - 0.02)], 0.035)
    brace = tube("RollBrace", [(-0.74, by - 0.02, 1.96), (-0.6, by - 0.55, L.BED_TOP - 0.02)], 0.028)
    brace2 = tube("RollBrace2", [(0.74, by - 0.02, 1.96), (0.6, by - 0.55, L.BED_TOP - 0.02)], 0.028)
    for o in (bar, brace, brace2):
        o.data.materials.append(MAT["chrome"])
    # suporte de varas na lateral esquerda da caçamba (três argolas)
    rack = []
    for k in range(3):
        rk = torus(f"Rack{k}", 0.035, 0.008, 12, 6)
        rk.rotation_euler = (0, math.pi / 2, 0)
        rk.location = (-L.BED_HALF_W + 0.04, L.BED_Y[0] + 0.3 + k * 0.55, L.BED_TOP - 0.06)
        rack.append(rk)
    for o in rack:
        o.data.materials.append(MAT["trim"])
    return join([o for o, _ in det] + [bar, brace, brace2] + rack, "Details")


def build_offroad():
    """Cara de picape de pescador de verdade: alargadores de para-lama, estribos (o pé sobe
    neles ao entrar), quebra-mato com faróis de milha, snorkel, apara-barro, rack no teto,
    escapamento, lanternas de ré e a placa Mercosul."""
    parts = []
    w = L.WIDTH / 2
    r = L.WHEEL_RADIUS
    for yc in (L.AXLE_FRONT, L.AXLE_REAR):
        for sx in (-1, 1):
            pts = [(sx * (w + 0.015), yc + (r + 0.09) * math.cos(math.radians(a)), r + (r + 0.09) * math.sin(math.radians(a)))
                   for a in range(-8, 189, 14)]
            parts.append((tube("Flare", pts, 0.045, 8), "trim"))
            # apara-barro atrás da roda
            parts.append((box("MudFlap", (sx * (L.TRACK / 2), yc - r - 0.12, 0.3), (0.3, 0.015, 0.34)), "rubber"))
    # estribos laterais (degrau): altura da animação de entrar
    for sx in (-1, 1):
        parts.append((box("Step", (sx * (w + 0.07), 0.02, L.STEP_Z), (0.2, 1.9, 0.045)), "trim"))
        for k in range(5):
            parts.append((box("StepGrip", (sx * (w + 0.07), -0.8 + k * 0.4, L.STEP_Z + 0.026), (0.17, 0.12, 0.008)), "rubber"))
        for y in (-0.7, 0.75):
            parts.append((box("StepArm", (sx * (w - 0.04), y, L.STEP_Z + 0.03), (0.24, 0.05, 0.05)), "trim"))
    # quebra-mato (tubos) e faróis de milha
    fy = 2.8
    bull = [tube("BullTop", [(-0.62, fy, 0.62), (-0.6, fy + 0.04, 1.12), (-0.4, fy + 0.07, 1.2), (0.4, fy + 0.07, 1.2),
                             (0.6, fy + 0.04, 1.12), (0.62, fy, 0.62)], 0.032, 10),
            tube("BullMid", [(-0.6, fy + 0.04, 0.9), (0.6, fy + 0.04, 0.9)], 0.026, 8)]
    for b in bull:
        parts.append((b, "chrome"))
    for x in (-0.38, 0.38):
        lamp = lathe("Fog", [(0.0, -0.06), (0.085, -0.06), (0.09, 0.0), (0.08, 0.04), (0.0, 0.045)], 18)
        lamp.data.transform(Matrix.Rotation(-math.pi / 2, 4, "X"))
        lamp.location = (x, fy + 0.11, 1.02)
        parts.append((lamp, "foglamp"))
    # snorkel no para-lama direito subindo pela coluna
    sn = tube("Snorkel", [(w + 0.02, 1.95, 1.0), (w + 0.07, 1.55, 1.1), (w + 0.08, 1.15, 1.45), (w + 0.05, 0.95, 1.86)], 0.045, 10)
    parts.append((sn, "trim"))
    parts.append((box("SnorkelHead", (w + 0.05, 1.0, 1.92), (0.12, 0.2, 0.1)), "trim"))
    # rack no teto
    for y in (-0.35, 0.55):
        parts.append((box("RoofBar", (0, y, 1.9), (1.5, 0.05, 0.03)), "trim"))
    for x in (-0.68, 0.68):
        parts.append((box("RoofRail", (x, 0.1, 1.87), (0.04, 1.2, 0.04)), "trim"))
    # escapamento saindo atrás, lado direito
    parts.append((tube("Exhaust", [(0.62, -2.2, 0.34), (0.62, -2.62, 0.33), (0.6, -2.74, 0.31)], 0.035, 10), "chrome"))
    # lanternas de ré e placa Mercosul (faixa azul)
    for x in (-0.92, 0.92):
        parts.append((box("Reverse", (x, -2.615, 0.86), (0.1, 0.03, 0.08)), "reverse"))
    parts.append((box("PlateBand", (0, -2.67, 0.97), (0.4, 0.012, 0.03)), "plateblue"))
    parts.append((box("PlateBandF", (0, 2.758, 0.675), (0.4, 0.012, 0.03)), "plateblue"))
    # luz diurna fininha em cima de cada farol
    for x in (-0.66, 0.66):
        parts.append((box("DRL", (x, 2.615, 1.055), (0.3, 0.02, 0.018)), "drl"))
    for ob, m in parts:
        ob.data.materials.append(MAT[m])
    return join([o for o, _ in parts], "Offroad")


def build_cabin_extras():
    """Interior: rádio com tela acesa, saídas de ar, pedais, para-sóis, console e forro das portas."""
    parts = []
    fz = L.FLOOR
    parts.append((box("Radio", (0.02, 0.62, fz + 0.48), (0.24, 0.04, 0.1)), "plastic"))
    parts.append((box("Screen", (0.02, 0.598, fz + 0.5), (0.16, 0.01, 0.055)), "screen"))
    for x in (-0.62, -0.2, 0.2, 0.62):
        parts.append((box("Vent", (x, 0.585, fz + 0.6), (0.14, 0.02, 0.05)), "trim"))
    for x, h in ((-0.32, 0.12), (-0.48, 0.1), (-0.58, 0.12)):
        parts.append((box("Pedal", (x, 0.5, fz + h), (0.07, 0.03, 0.09), Matrix.Rotation(math.radians(30), 3, "X")), "rubber"))
    for x in (-0.42, 0.42):
        parts.append((box("Visor", (x, 0.7, 1.76), (0.42, 0.18, 0.02), Matrix.Rotation(math.radians(-12), 3, "X")), "seat"))
    parts.append((box("Console", (0.05, 0.05, fz + 0.12), (0.22, 0.7, 0.22)), "plastic"))
    parts.append((box("Boot", (0.05, 0.3, fz + 0.24), (0.1, 0.1, 0.08)), "rubber"))
    parts.append((box("DoorPanelR", (L.WIDTH / 2 - 0.06, -0.05, 1.05), (0.03, 0.95, 0.42)), "seat"))
    parts.append((box("RearGrille", (0, -0.74, 1.55), (1.3, 0.02, 0.36)), "trim"))
    for ob, m in parts:
        ob.data.materials.append(MAT[m])
    return join([o for o, _ in parts], "CabinExtras")


MAT = {}


def main():
    reset()
    MAT.update({
        "glass": material("Glass", (0.1, 0.13, 0.15), 0.06, 0.0, alpha=0.42),
        "trim": material("Trim", (0.05, 0.05, 0.05), 0.75),
        "tire": material("Tire", (0.04, 0.04, 0.04), 0.93),
        "rim": material("Rim", (0.62, 0.62, 0.6), 0.35, 0.85),
        "chrome": material("Chrome", (0.85, 0.85, 0.86), 0.12, 1.0),
        "plastic": material("Plastic", (0.06, 0.06, 0.065), 0.6),
        "seat": material("SeatFabric", (0.2, 0.17, 0.13), 0.95),
        "mat": material("FloorMat", (0.07, 0.07, 0.07), 0.98),
        "engine": material("EngineMetal", (0.18, 0.18, 0.19), 0.55, 0.7),
        "gauge": material("Gauge", (0.1, 0.12, 0.1), 0.3, emission=(0.35, 0.6, 0.3), strength=1.0),
        "headlight": material("Headlight", (0.9, 0.9, 0.85), 0.08, emission=(0.45, 0.45, 0.4)),
        "blinker": material("Blinker", (0.9, 0.55, 0.1), 0.2, emission=(0.3, 0.15, 0.0)),
        "taillight": material("Taillight", (0.55, 0.04, 0.03), 0.2, emission=(0.3, 0.0, 0.0)),
        "plate": material("Plate", (0.88, 0.88, 0.86), 0.5),
        "plateblue": material("PlateBlue", (0.05, 0.18, 0.55), 0.5),
        "rubber": material("Rubber", (0.03, 0.03, 0.03), 0.95),
        "foglamp": material("FogLamp", (0.95, 0.9, 0.7), 0.08, emission=(0.25, 0.22, 0.12), strength=1.0),
        "reverse": material("ReverseLamp", (0.85, 0.85, 0.85), 0.1, emission=(0.08, 0.08, 0.08), strength=1.0),
        "drl": material("DRL", (0.9, 0.95, 1.0), 0.1, emission=(0.6, 0.65, 0.7), strength=2.0),
        "screen": material("RadioScreen", (0.05, 0.1, 0.15), 0.2, emission=(0.1, 0.35, 0.55), strength=1.5),
    })
    body, door, tail, hood = build_body()
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    out = {}
    for ob, size, tag in ((body, 1024, "truck_paint"), (door, 512, "truck_door"), (tail, 256, "truck_tailgate"),
                          (hood, 512, "truck_hood")):
        body_paint, nt = paint_material()
        assign_body_materials(ob, body_paint, MAT["glass"], MAT["trim"])
        select_only(ob)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="DESELECT")
        ob.active_material_index = 0
        bpy.ops.object.material_slot_select()
        bpy.ops.mesh.separate(type="SELECTED")
        bpy.ops.object.mode_set(mode="OBJECT")
        sel = [o for o in bpy.context.selected_objects if o != ob]
        if not sel:
            out[ob.name] = ob
            continue
        painted = sel[0]
        painted.data.materials.clear()
        painted.data.materials.append(body_paint)
        for poly in painted.data.polygons:
            poly.material_index = 0
        mats._smart_uv(painted)
        mats._bake(painted, nt, size, tag, 0.42)
        name = ob.name
        out[name] = join([ob, painted], name)
    body, door, tail, hood = out["Body"], out["Door_FL"], out["Tailgate"], out["Hood"]
    hx, hy = L.DOOR_HINGE
    # retrovisor e maçaneta do motorista vão na porta
    mirror = box("MirrorL", (-L.WIDTH / 2 - 0.16, 0.7, 1.42), (0.2, 0.06, 0.14))
    arm = box("MirrorArmL", (-L.WIDTH / 2 - 0.06, 0.76, 1.38), (0.14, 0.03, 0.03))
    handle = box("HandleL", (L.HANDLE_OUT[0] - 0.012, L.HANDLE_OUT[1], L.HANDLE_OUT[2]), (0.03, 0.15, 0.03))
    for o, m in ((mirror, "plastic"), (arm, "plastic"), (handle, "chrome")):
        o.data.materials.append(MAT[m])
    door = join([door, mirror, arm, handle], "Door_FL")
    set_origin(door, (hx, hy, 0.0))
    ty, tz = L.TAILGATE_HINGE
    set_origin(tail, (0.0, ty, tz))
    hy2, hz2 = L.HOOD_HINGE
    set_origin(hood, (0.0, hy2, hz2))
    details = build_details()
    offroad = build_offroad()
    body = join([body, details, offroad], "Body")
    interior = build_interior()
    interior = join([interior, build_cabin_extras()], "Interior")
    engine = build_engine()
    sw = build_steering_wheel()
    for name, y in (("F", L.AXLE_FRONT), ("R", L.AXLE_REAR)):
        for side, x in (("L", -L.TRACK / 2), ("R", L.TRACK / 2)):
            build_wheel(f"Wheel_{name}{side}", (x, y, L.WHEEL_RADIUS), side == "L")
    marks = {"Seat": L.SEAT, "Exit_L": L.EXIT, "CoolerSlot": (L.COOLER_SLOT[0], L.COOLER_SLOT[1], L.BED_FLOOR),
             "RearStand": L.REAR_STAND, "HeadL": (-0.66, 2.66, 0.96), "HeadR": (0.66, 2.66, 0.96),
             "TailL": (-0.78, -2.66, 1.08), "TailR": (0.78, -2.66, 1.08),
             "RodRack": (-L.BED_HALF_W + 0.04, -1.9, L.BED_TOP - 0.06),
             "RevL": (-0.92, -2.66, 0.86), "RevR": (0.92, -2.66, 0.86), "Exhaust": (0.6, -2.78, 0.31),
             "FogL": (-0.38, 2.95, 1.02), "FogR": (0.38, 2.95, 1.02)}
    for name, p in marks.items():
        e = bpy.data.objects.new(name, None)
        e.location = p
        link(e)
    tris = 0
    for ob in bpy.context.scene.objects:
        if ob.type == "MESH":
            t = sum(len(p.vertices) - 2 for p in ob.data.polygons)
            tris += t
            print(f"  {ob.name:14s} {t:6d}")
    print("TOTAL triângulos:", tris)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=True)
    print("Exportado:", OUT)
    del interior, engine, sw


if __name__ == "__main__":
    main()
