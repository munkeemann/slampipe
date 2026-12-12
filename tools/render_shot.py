"""Renders a scene exported by tools/scene_shot.gd from its camera, in background Blender (no window).

blender -b --factory-startup --python tools/render_shot.py -- <scene.glb> <scene.json> <out.png>

Rebuilds the game's lights from the json (sun, floodlight spots, little omnis; as in the game only the sun casts
shadows) and the night: with an "env" (ArenaView.shot_info) the camera sees the arena's sky panorama while the scene
is lit by the old flat night fill, every material gets the game's fog (Godot's formula: exponential with distance,
plus height fog below env.fog.height, mixed toward the fog colour), the far plane is the game's, and the meshes the game
draws without a shadow cast none here either. Emissive materials come through glTF. Not reproduced: glow/bloom, decals
(the ball's shadow), labels, particles.
A json "crosshair" colour (scene_shot --cam=player) draws the player's plain crosshair up the middle of the picture
("crosshair_up": the fraction of the way to the top, PlayerCam.reticle_frac).
"""
import bpy, json, math, os, re, sys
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


env = info.get("env") or {}
no_shadow = set(env.get("no_shadow", []))
for o in list(bpy.data.objects):
    if o.type in ("CAMERA", "LIGHT"):
        bpy.data.objects.remove(o, do_unlink=True)
    elif o.name.startswith("Floodlamp") or re.sub(r"\.\d{3}$", "", o.name) in no_shadow:
        # glTF has no cast-shadow flag: what the game draws without a shadow casts none here (the haze sheets would
        # shade the whole city, the light masts would stripe the pitch).
        o.visible_shadow = False
scene = bpy.context.scene
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
cam.location = conv(info["cam_pos"])
cam.rotation_euler = (conv(info["cam_look"]) - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.sensor_fit = "VERTICAL"
cam.data.angle = info["fov"] * math.pi / 180.0
cam.data.clip_start = 0.1
cam.data.clip_end = max(500.0, float(env.get("far", 500.0)))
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

# Night sky and a little fill, like the game's ambient light. With the arena's sky picture the camera sees that
# (turned to match Godot's panorama: Godot's u = atan2(x, z), Blender's mirrored and a quarter turn round) while the
# fill still does the lighting.
w = bpy.data.worlds.new("night")
w.use_nodes = True
wt = w.node_tree
bg = next(n for n in wt.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value = (0.02, 0.025, 0.05, 1.0)
bg.inputs[1].default_value = 3.0
sky_path = env.get("sky", "")
if sky_path and os.path.exists(sky_path):
    wout = next(n for n in wt.nodes if n.type == "OUTPUT_WORLD")
    coord = wt.nodes.new("ShaderNodeTexCoord")
    mp = wt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (1.0, -1.0, 1.0)
    mp.inputs["Rotation"].default_value = (0.0, 0.0, math.pi / 2.0)
    etex = wt.nodes.new("ShaderNodeTexEnvironment")
    etex.image = bpy.data.images.load(sky_path)
    sky_bg = wt.nodes.new("ShaderNodeBackground")
    sky_bg.inputs[1].default_value = 1.0
    lp = wt.nodes.new("ShaderNodeLightPath")
    mix = wt.nodes.new("ShaderNodeMixShader")
    wt.links.new(coord.outputs["Generated"], mp.inputs["Vector"])
    wt.links.new(mp.outputs["Vector"], etex.inputs["Vector"])
    wt.links.new(etex.outputs["Color"], sky_bg.inputs["Color"])
    wt.links.new(lp.outputs["Is Camera Ray"], mix.inputs[0])
    wt.links.new(bg.outputs[0], mix.inputs[1])
    wt.links.new(sky_bg.outputs[0], mix.inputs[2])
    wt.links.new(mix.outputs[0], wout.inputs["Surface"])
scene.world = w


def alpha_of(nt):
    """The material's alpha: a socket to link from, a number, or None (opaque)."""
    for n in nt.nodes:
        if n.type == "BSDF_PRINCIPLED":
            a = n.inputs["Alpha"]
            if a.is_linked:
                return a.links[0].from_socket
            return a.default_value if a.default_value < 0.999 else None
    for n in nt.nodes:
        if n.type == "MIX_SHADER" and any(l.from_node.type == "BSDF_TRANSPARENT" for i in n.inputs[1:] for l in i.links):
            f = n.inputs[0]
            return f.links[0].from_socket if f.is_linked else f.default_value
    return None


fog = env.get("fog")
if fog:
    # Godot: amount = max(1 - exp(-distance * density), 1 - exp(min(0, (y - height) * height_density))), and the
    # colour goes that far toward the fog colour (emission and all). glTF y is Blender z.
    fog_col = lin(fog["color"]) + (1.0,)
    for mat in bpy.data.materials:
        if not mat.use_nodes:
            continue
        nt = mat.node_tree
        outs = [n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"]
        mout = next((n for n in outs if n.is_active_output), outs[0] if outs else None)
        if mout is None or not mout.inputs["Surface"].is_linked:
            continue
        src = mout.inputs["Surface"].links[0].from_socket

        def math_node(op, a, b):
            m = nt.nodes.new("ShaderNodeMath")
            m.operation = op
            for k, v in enumerate((a, b)):
                if v is None:
                    continue
                if isinstance(v, (int, float)):
                    m.inputs[k].default_value = v
                else:
                    nt.links.new(v, m.inputs[k])
            return m.outputs[0]

        geo = nt.nodes.new("ShaderNodeNewGeometry")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(geo.outputs["Position"], sep.inputs[0])
        camd = nt.nodes.new("ShaderNodeCameraData")
        d_fog = math_node("SUBTRACT", 1.0, math_node("EXPONENT", math_node("MULTIPLY", camd.outputs["View Distance"],
                                                                              -float(fog["density"])), None))
        y_fog = math_node("SUBTRACT", 1.0, math_node("EXPONENT", math_node("MINIMUM", math_node(
            "MULTIPLY", math_node("SUBTRACT", sep.outputs["Z"], float(fog["height"])), float(fog["height_density"])),
            0.0), None))
        amount = math_node("MAXIMUM", d_fog, y_fog)
        em = nt.nodes.new("ShaderNodeEmission")
        em.inputs["Color"].default_value = fog_col
        em.inputs["Strength"].default_value = 1.0
        fog_shader = em.outputs[0]
        alpha = alpha_of(nt)
        if alpha is not None:
            # See-through stays see-through: the fog only covers as much as the surface does.
            tr = nt.nodes.new("ShaderNodeBsdfTransparent")
            fm = nt.nodes.new("ShaderNodeMixShader")
            if isinstance(alpha, (int, float)):
                fm.inputs[0].default_value = alpha
            else:
                nt.links.new(alpha, fm.inputs[0])
            nt.links.new(tr.outputs[0], fm.inputs[1])
            nt.links.new(em.outputs[0], fm.inputs[2])
            fog_shader = fm.outputs[0]
        mix = nt.nodes.new("ShaderNodeMixShader")
        nt.links.new(amount, mix.inputs[0])
        nt.links.new(src, mix.inputs[1])
        nt.links.new(fog_shader, mix.inputs[2])
        nt.links.new(mix.outputs[0], mout.inputs["Surface"])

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
