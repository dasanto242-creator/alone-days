"""Prévia de um bicho (.glb): perfil e 3/4, parado e em movimento, num PNG só.

Uso: ~/blender-venv/bin/python tools/character/preview_animal.py <bicho.glb> <saida.png> [anim1,anim2]
"""
import math
import os
import sys

import bpy
from mathutils import Vector

src, out = sys.argv[1], sys.argv[2]
anims = (sys.argv[3] if len(sys.argv) > 3 else "idle,gallop").split(",")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"][0]
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO"
sc.display.shading.color_type = "TEXTURE"
sc.display.shading.show_shadows = True
sc.render.resolution_x, sc.render.resolution_y = 480, 360
world = bpy.data.worlds.new("W")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.6, 0.66, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.8
sc.world = world
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 3.5
sun.rotation_euler = (math.radians(50), 0, math.radians(30))
sc.collection.objects.link(sun)
bpy.ops.mesh.primitive_plane_add(size=20)
ground = bpy.context.active_object
gm = bpy.data.materials.new("G")
gm.diffuse_color = (0.35, 0.33, 0.28, 1)
ground.data.materials.append(gm)
# tamanho do bicho
mins = Vector((1e9, 1e9, 1e9))
maxs = Vector((-1e9, -1e9, -1e9))
for o in sc.objects:
    if o.type == "MESH" and o != ground:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            mins = Vector(map(min, mins, w))
            maxs = Vector(map(max, maxs, w))
center = (mins + maxs) * 0.5
size = (maxs - mins).length
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.lens = 50
sc.collection.objects.link(cam)
sc.camera = cam
tiles = []
for ai, an in enumerate(anims):
    act = bpy.data.actions.get(an) or next((a for a in bpy.data.actions if a.name.startswith(an)), None)
    if act:
        arm.animation_data_create()
        arm.animation_data.action = act
        f0, f1 = act.frame_range
        sc.frame_set(int(f0 + (f1 - f0) * 0.3))
    for vi, (az, el) in enumerate(((90, 8), (35, 18))):
        d = size * 1.25
        a = math.radians(az)
        e = math.radians(el)
        cam.location = center + Vector((math.cos(a) * math.cos(e), -math.sin(a) * math.cos(e) * 0 + math.sin(a) * math.cos(e), math.sin(e))) * d
        direction = center - cam.location
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        path = f"/tmp/_pa_{ai}_{vi}.png"
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        tiles.append(path)
# junta num quadro só
import numpy as np  # noqa: E402
imgs = []
for p in tiles:
    im = bpy.data.images.load(p)
    a = np.array(im.pixels[:]).reshape(im.size[1], im.size[0], 4)
    imgs.append(a[::-1])
rows = [np.concatenate(imgs[i:i + 2], axis=1) for i in range(0, len(imgs), 2)]
full = np.concatenate(rows, axis=0)
h, w = full.shape[:2]
img = bpy.data.images.new("out", w, h)
img.pixels = full[::-1].ravel()
img.filepath_raw = out
img.file_format = "PNG"
img.save()
print("PREVIEW", out)
