"""Render a .glb of the robots (from tools/robot_check.gd --glb=...) to a PNG: plain backdrop, sun, one camera.
Background mode only, never a window:
    blender.exe -b --python tools/robot_render.py -- in.glb out.png [--far]
--far puts the camera 35 m away and high, like the game camera, to judge what reads at play size.
"""
import math
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
src, dst = argv[0], argv[1]
far = "--far" in argv

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
scene = bpy.context.scene

lo = Vector((1e9, 1e9, 1e9))
hi = Vector((-1e9, -1e9, -1e9))
for o in scene.objects:
    if o.type != "MESH":
        continue
    for corner in o.bound_box:
        w = o.matrix_world @ Vector(corner)
        lo = Vector((min(lo.x, w.x), min(lo.y, w.y), min(lo.z, w.z)))
        hi = Vector((max(hi.x, w.x), max(hi.y, w.y), max(hi.z, w.z)))
center = (lo + hi) * 0.5
center.z = max(center.z, 1.0)

# Ground and sky.
bpy.ops.mesh.primitive_plane_add(size=400, location=(center.x, center.y, -0.003))
ground = bpy.context.object
gm = bpy.data.materials.new("Ground")
gm.use_nodes = True
bsdf = next(n for n in gm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
bsdf.inputs["Base Color"].default_value = (0.30, 0.32, 0.35, 1.0)
bsdf.inputs["Roughness"].default_value = 0.85
ground.data.materials.append(gm)

world = bpy.data.worlds.new("Sky")
scene.world = world
world.use_nodes = True
bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value = (0.62, 0.66, 0.72, 1.0)
bg.inputs[1].default_value = 0.7

sun_data = bpy.data.lights.new("Sun", "SUN")
sun_data.energy = 3.2
sun_data.angle = math.radians(6)
sun = bpy.data.objects.new("Sun", sun_data)
scene.collection.objects.link(sun)
sun.rotation_euler = (math.radians(48), 0.0, math.radians(-30))

# Camera. Godot +Z (where the robots face) is Blender -Y after the glTF import.
cam_data = bpy.data.cameras.new("Cam")
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
if far:
    cam_data.lens = 50.0
    direction = Vector((0.2, -1.0, 0.75)).normalized()
    dist = 35.0
else:
    cam_data.lens = 40.0
    direction = Vector((0.42, -1.0, 0.38)).normalized()
    radius = (hi - lo).length * 0.5
    fov = 2.0 * math.atan(18.0 / cam_data.lens)
    dist = radius / math.sin(fov * 0.5) * 0.95
cam.location = center + direction * dist
cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()

engines = [i.identifier for i in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
for name in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE", "CYCLES"):
    if name in engines:
        scene.render.engine = name
        break
if scene.render.engine == "CYCLES":
    scene.cycles.samples = 48
    scene.cycles.device = "CPU"
try:
    scene.view_settings.view_transform = "Standard"
except TypeError:
    pass
scene.render.resolution_x = 1600
scene.render.resolution_y = 900
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.filepath = dst
bpy.ops.render.render(write_still=True)
print("rendered", dst, "with", scene.render.engine)
