"""Renders a scene exported by tools/scene_shot.gd from its camera, in background Blender (no window).

blender -b --factory-startup --python tools/render_shot.py -- <scene.glb> <scene.json> <out.png>

Rebuilds the game's lights from the json (sun, floodlight spots, little omnis; as in the game only the sun casts
shadows) and a dark night sky. Emissive materials come through glTF. Not reproduced: glow/bloom, decals (the ball's
shadow), labels, particles.
A json "crosshair" colour (scene_shot --cam=player) draws the player's plain crosshair up the middle of the picture
("crosshair_up": the fraction of the way to the top, PlayerCam.reticle_frac).
"""
import bpy, json, math, sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
glb, info_path, out = argv
info = json.load(open(info_path))
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.import_scene.gltf(filepath=glb)


def conv(v):
    """glTF y-up (x, y, z) -> Blender (x, -z, y)."""
    return Vector((v[0], -v[2], v[1]))


def lin(c):
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c[:3])


for o in list(bpy.data.objects):
    if o.type in ("CAMERA", "LIGHT"):
        bpy.data.objects.remove(o, do_unlink=True)
    elif o.name.startswith("Floodlamp"):
        # glTF has no cast-shadow flag. The game's floodlight lamps cast none (arena_view.gd): their spheres would
        # drop blobs on the pitch here, and swallow the spot inside them.
        o.visible_shadow = False
scene = bpy.context.scene
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
cam.location = conv(info["cam_pos"])
cam.rotation_euler = (conv(info["cam_look"]) - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.sensor_fit = "VERTICAL"
cam.data.angle = info["fov"] * math.pi / 180.0
cam.data.clip_end = 500
scene.camera = cam

for L in info["lights"]:
    kind = L["type"]
    if kind == "sun":
        lt = bpy.data.lights.new("sun", "SUN")
        lt.energy = math.pi * L["energy"] * 0.9
        lt.angle = math.radians(2.0)
        ob = bpy.data.objects.new("sun", lt)
        ob.rotation_euler = conv(L["dir"]).to_track_quat("-Z", "Y").to_euler()
    elif kind == "spot":
        lt = bpy.data.lights.new("spot", "SPOT")
        lt.energy = L["energy"] * 2500.0
        lt.spot_size = math.radians(L["angle"] * 2.0)
        lt.spot_blend = 0.4
        ob = bpy.data.objects.new("spot", lt)
        ob.location = conv(L["pos"])
        ob.rotation_euler = conv(L["dir"]).to_track_quat("-Z", "Y").to_euler()
    else:
        lt = bpy.data.lights.new("omni", "POINT")
        r = max(float(L["range"]), 0.5)
        lt.energy = L["energy"] * 40.0 * r
        try:
            lt.use_custom_distance = True
            lt.cutoff_distance = r * 1.5
        except AttributeError:
            pass
        ob = bpy.data.objects.new("omni", lt)
        ob.location = conv(L["pos"])
    lt.color = lin(L["color"])
    if kind != "sun":
        lt.use_shadow = False   # as in the game, where only the sun casts shadows
    scene.collection.objects.link(ob)

# Night sky and a little fill, like the game's ambient light.
w = bpy.data.worlds.new("night")
w.use_nodes = True
bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value = (0.02, 0.025, 0.05, 1.0)
bg.inputs[1].default_value = 3.0
scene.world = w

engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else ("BLENDER_EEVEE" if "BLENDER_EEVEE" in engines else engines[0])
scene.render.resolution_x = 1600
scene.render.resolution_y = 900
try:
    scene.view_settings.view_transform = "AgX"
except TypeError:
    scene.view_settings.view_transform = "Filmic"
for attr, val in (("taa_render_samples", 32), ("use_bloom", True), ("use_gtao", True)):
    if hasattr(scene.eevee, attr):
        setattr(scene.eevee, attr, val)
scene.render.filepath = out
bpy.ops.render.render(write_still=True)

if info.get("crosshair"):
    # Like scripts/view/cross_hair.gd: four ticks round a dot, dark outline under the colour.
    import numpy as np
    img = bpy.data.images.load(out)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    k = min(max(min(w / 1600.0, h / 900.0) * 1.6, 0.7), 1.2)
    cx, cy = w / 2.0, h / 2.0 + h / 2.0 * float(info.get("crosshair_up", 0.0))   # rows count up from the bottom

    def box(x0, y0, x1, y1, c):
        px[int(round(y0)):int(round(y1)), int(round(x0)):int(round(x1)), :3] = c

    def ticks(width, c):
        gap, tick, hw = 7 * k, 11 * k, width * k / 2.0
        box(cx + gap, cy - hw, cx + gap + tick, cy + hw, c)
        box(cx - gap - tick, cy - hw, cx - gap, cy + hw, c)
        box(cx - hw, cy + gap, cx + hw, cy + gap + tick, c)
        box(cx - hw, cy - gap - tick, cx + hw, cy - gap, c)
        box(cx - width * k * 0.75, cy - width * k * 0.75, cx + width * k * 0.75, cy + width * k * 0.75, c)

    ticks(5.0, (0.0, 0.0, 0.0))
    ticks(2.4, tuple(info["crosshair"][:3]))
    img.pixels = px.ravel()
    img.filepath_raw = out
    img.file_format = "PNG"
    img.save()
print("RENDERED", out)
