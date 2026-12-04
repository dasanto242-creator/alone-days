"""Prévia rápida de animações (sem gerar o modelo inteiro de novo nem abrir o Godot).

Na primeira vez monta o personagem sem animações e guarda em /tmp/prev_rig.blend (~2 min);
depois só carrega, gera as animações pedidas e fotografa alguns quadros de frente e de lado.

Uso:
  ANIMS=rub_hands,wipe_face FRAMES=6 ~/blender-venv/bin/python tools/character/preview_anims.py /tmp/prev
Saída: /tmp/prev/<anim>.png (folha com os quadros: linha de cima de frente, de baixo de lado).
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
OUT_DIR = sys.argv[-1] if len(sys.argv) > 1 and not sys.argv[-1].endswith(".py") else "/tmp/prev"
os.environ["PREVIEW_ONLY"] = "1"
sys.argv = [sys.argv[0], os.environ.get("MH_DATA", "/tmp/mh/makehuman/data"), "/tmp/prev_dummy.glb"]

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

BLEND = os.environ.get("PREV_BLEND", "/tmp/prev_rig.blend")


def load():
    if os.path.exists(BLEND):
        bpy.ops.wm.open_mainfile(filepath=BLEND)
        return
    import build_survivor as bs
    bs.export = lambda p: bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    bs.build()


def camera(name, loc, target):
    cam = bpy.data.objects.get(name)
    if cam is None:
        cam = bpy.data.objects.new(name, bpy.data.cameras.new(name))
        bpy.context.scene.collection.objects.link(cam)
    cam.location = loc
    d = Vector(target) - Vector(loc)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 50
    return cam


def main():
    load()
    import survivor_anims as sa
    import life_anims as la
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    bpy.context.view_layer.objects.active = arm
    bpy.context.scene.render.fps = sa.FPS if hasattr(sa, "FPS") else 30
    rig = sa.Rig(arm)
    names = [n for n in os.environ.get("ANIMS", "idle").split(",") if n]
    nframes = int(os.environ.get("FRAMES", "6"))
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    sc.render.resolution_x = 360
    sc.render.resolution_y = 460
    sc.render.film_transparent = False
    sc.world = sc.world or bpy.data.worlds.new("w")
    zoom = os.environ.get("ZOOM") == "1"
    tz = float(os.environ.get("TZ", "1.45")) if zoom else 1.0
    dist = float(os.environ.get("DIST", "1.6")) if zoom else 3.6
    front = camera("CamFront", (0.35, -dist, tz + 0.1), (0.0, 0.0, tz))
    side = camera("CamSide", (dist, -0.35, tz + 0.1), (0.0, 0.0, tz))
    os.makedirs(OUT_DIR, exist_ok=True)
    from PIL import Image
    for n in names:
        extra = None
        if os.environ.get("EXTRA"):
            import importlib.util
            spec = importlib.util.spec_from_file_location("extra_anims", os.environ["EXTRA"])
            extra = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(extra)
        fn = getattr(la, n, None) or getattr(sa, n, None) or (getattr(extra, n, None) if extra else None)
        if fn is None:
            print("não achei", n)
            continue
        fn(rig)
        act = bpy.data.actions.get(n)
        arm.animation_data.action = act
        f0, f1 = act.frame_range
        frames = [round(f0 + (f1 - f0) * i / max(nframes - 1, 1)) for i in range(nframes)]
        tiles = []
        for cam in (front, side):
            sc.camera = cam
            for f in frames:
                sc.frame_set(int(f))
                path = os.path.join(OUT_DIR, f"_{n}_{cam.name}_{f}.png")
                sc.render.filepath = path
                bpy.ops.render.render(write_still=True)
                tiles.append(Image.open(path).convert("RGB"))
        w, h = tiles[0].size
        sheet = Image.new("RGB", (w * len(frames), h * 2), (40, 40, 40))
        for i, t in enumerate(tiles):
            sheet.paste(t, ((i % len(frames)) * w, (i // len(frames)) * h))
        sheet.save(os.path.join(OUT_DIR, f"{n}.png"))
        print("PREVIEW", n, frames)


main()
