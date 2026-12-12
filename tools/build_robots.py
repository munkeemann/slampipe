"""Builds the robots' game models from their Meshy models: run in Blender, headless.

    blender -b --factory-startup --python tools/build_robots.py -- <dir with <name>_meshy.glb> [--only=sentinel]
        [--debug=<dir>]   also renders each robot's parts in flat colours, front and side, to check the cut

For each robot (SPEC: sentinel = the heavy, `crusher`; vector = the medium, `dasher`; relay = the light, `hopper`):
  1. scales the Meshy model to MODEL_H tall (size-1 units: RobotView scales it by the role's size), feet on the ground,
     the hips over the origin, facing -Y (Blender's front; +Z in Godot);
  2. cuts it at the joints into the parts RobotView moves (PARTS; a hand rides on its forearm but flies off on its own): every loose piece of the Meshy mesh goes whole to
     the part whose bone it is nearest (by area), a big piece that spans a joint is split face by face;
  3. puts each part's origin on its pivot (body at the feet, chest at the waist, arms at the shoulders, forearms at the
     elbows, legs at the hips, shins at the knees) and turns the arms from the A-pose to hang straight down from the
     shoulder (RobotView's arms point down at rest; it rolls them out by the role's rest_roll);
  4. writes assets/robots/<role>.glb: the parts as flat nodes, each with its origin at its box's centre (a part that
     blows off spins about its middle), positions in model space; empties pivot_<part> on each part's pivot, tip_l /
     tip_r at the middle of the hands (scaled by the hand's radius) and jet_0.. at the jet nozzles' mouths (the flames come out of them, down); and its
     textures: <role>_0.jpg (the orange team, Meshy's own), <role>_1.jpg (teal: the
     orange recoloured), <role>_glow_0.png / _1.png (only the glowing bits: visors, eyes, lamps).
"""
import bmesh
import bpy
import colorsys
import math
import os
import sys

from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "robots")
MODEL_H = 1.9
TEX = 1024

# Joints of the left side (+x is the robot's left), read off the model scaled to MODEL_H, feet at 0, its box centred:
# the right side mirrors them. waist: the chest's pivot height. radius: how thick each bone counts as, for the cut.
# chest_to: chest pieces go up to here (the head, ears, jets ride on the chest). hips_y: moved to 0.
SPEC = {
	"sentinel": {"role": "crusher", "hips_y": 0.0, "waist": 1.12,
		"shoulder": (0.40, 0.0, 1.58), "elbow": (0.63, -0.05, 1.28), "wrist": (0.72, -0.2, 0.88), "tip": (0.76, -0.33, 0.70),
		"hip": (0.20, 0.0, 0.98), "knee": (0.33, 0.0, 0.60), "ankle": (0.37, 0.05, 0.18), "toe": (0.37, -0.30, 0.05),
		"radius": {"chest": 0.36, "body": 0.2, "arm": 0.1, "fore": 0.16, "leg": 0.15, "shin": 0.15}},
	"vector": {"role": "dasher", "hips_y": 0.0, "waist": 1.18, "jets": [(0.17, 0.22, 1.22), (-0.17, 0.22, 1.22)],
		"shoulder": (0.34, -0.1, 1.50), "elbow": (0.43, -0.15, 1.32), "wrist": (0.57, -0.2, 0.97), "tip": (0.58, -0.2, 0.80),
		"hip": (0.14, -0.05, 1.05), "knee": (0.22, -0.13, 0.69), "ankle": (0.24, -0.05, 0.18), "toe": (0.24, -0.35, 0.05),
		"radius": {"chest": 0.27, "body": 0.15, "arm": 0.08, "fore": 0.1, "leg": 0.11, "shin": 0.11},
		# the shoulder fins sit on the chest, not the arms
		"chest_boxes": [((0.2, -0.4, 1.58), (0.75, 0.4, 2.0)), ((-0.75, -0.4, 1.58), (-0.2, 0.4, 2.0))]},
	"relay": {"role": "hopper", "hips_y": 0.0, "waist": 0.64, "jets": [(0.0, 0.28, 1.04)],
		"shoulder": (0.36, 0.0, 1.20), "elbow": (0.58, 0.0, 1.02), "wrist": (0.76, 0.0, 0.86), "tip": (0.88, 0.0, 0.70),
		"hip": (0.30, 0.0, 0.85), "knee": (0.32, -0.02, 0.48), "ankle": (0.33, 0.05, 0.20), "toe": (0.33, -0.30, 0.05),
		"radius": {"chest": 0.32, "body": 0.12, "arm": 0.07, "fore": 0.1, "leg": 0.12, "shin": 0.1},
		# the egg is all chest: nothing of it is body
		"no_body": True},
}
PARTS = ["body", "chest", "arm_l", "fore_l", "hand_l", "arm_r", "fore_r", "hand_r", "leg_l", "shin_l", "leg_r", "shin_r"]


def mirror(p):
	return Vector((-p[0], p[1], p[2]))


def bones(s):
	"""Each part's bones: [(a, b, radius)]."""
	r = s["radius"]
	top = Vector((0, 0, MODEL_H))
	waist = Vector((0, 0, s["waist"]))
	hipc = Vector((0, 0, s["hip"][2]))
	out = {"chest": [(waist, top, r["chest"])], "body": [(hipc - Vector((0, 0, 0.12)), waist, r["body"])]}
	for side, f in (("l", Vector), ("r", mirror)):
		sh, el, wr, tp = f(s["shoulder"]), f(s["elbow"]), f(s["wrist"]), f(s["tip"])
		hp, kn, an, to = f(s["hip"]), f(s["knee"]), f(s["ankle"]), f(s["toe"])
		out["arm_" + side] = [(sh, el, r["arm"])]
		out["fore_" + side] = [(el, wr, r["fore"])]
		out["hand_" + side] = [(wr + (tp - wr) * 0.15, tp, r["fore"] * 0.8)]
		out["leg_" + side] = [(hp, kn, r["leg"])]
		out["shin_" + side] = [(kn, an, r["shin"]), (an, to, r["shin"])]
	if s.get("no_body"):
		del out["body"]
	return out


def seg_dist(p, a, b):
	ab = b - a
	t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
	return (p - (a + ab * t)).length


def nearest(p, bs, s):
	for lo, hi in s.get("chest_boxes", []):
		if all(lo[i] <= p[i] <= hi[i] for i in range(3)):
			return "chest"
	best, bd = "chest" if p.z >= s["waist"] - 0.03 else ("body" if "body" in bs else "leg_" + ("l" if p.x > 0 else "r")), 1e9
	for name, segs in bs.items():
		# the chest stops at the waist, the hips at the waist, the legs at the hips
		if name == "chest" and p.z < s["waist"] - 0.03:
			continue
		if name == "body" and p.z > s["waist"] + 0.05:
			continue
		if name.startswith(("leg_", "shin_")) and p.z > s["hip"][2] + 0.15:
			continue
		for a, b, r in segs:
			d = seg_dist(p, a, b) - r
			if d < bd:
				best, bd = name, d
	return best


def load(src, s):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=src)
	o = next(x for x in bpy.context.scene.objects if x.type == "MESH")
	for x in bpy.context.scene.objects:
		x.select_set(x == o)
	bpy.context.view_layer.objects.active = o
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	vs = [v.co for v in o.data.vertices]
	lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
	hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
	k = MODEL_H / (hi.z - lo.z)
	for v in o.data.vertices:
		v.co = Vector(((v.co.x - (lo.x + hi.x) / 2) * k, (v.co.y - (lo.y + hi.y) / 2) * k - s["hips_y"], (v.co.z - lo.z) * k))
	return o


def cut(o, s):
	"""Assigns every face a part: whole loose pieces by area, big pieces that span a joint face by face."""
	bs = bones(s)
	bm = bmesh.new()
	bm.from_mesh(o.data)
	bm.faces.ensure_lookup_table()
	part_of = [None] * len(bm.faces)
	seen = set()
	for f0 in bm.faces:
		if f0.index in seen:
			continue
		# the loose piece f0 is in
		island, stack = [], [f0]
		seen.add(f0.index)
		while stack:
			f = stack.pop()
			island.append(f)
			for e in f.edges:
				for g in e.link_faces:
					if g.index not in seen:
						seen.add(g.index)
						stack.append(g)
		votes, lo, hi = {}, Vector((1e9,) * 3), Vector((-1e9,) * 3)
		each = []
		for f in island:
			c = f.calc_center_median()
			c = Vector((c.x, c.y + 0.0, c.z))
			n = nearest(c, bs, s)
			each.append(n)
			votes[n] = votes.get(n, 0.0) + f.calc_area()
			lo = Vector(map(min, lo, c))
			hi = Vector(map(max, hi, c))
		big = (hi - lo).length > 0.45
		win = max(votes, key=votes.get)
		for f, n in zip(island, each):
			part_of[f.index] = n if big else win
	bm.free()
	return part_of


def split(o, part_of):
	"""One object per part."""
	objs = {}
	for name in PARTS:
		idx = [i for i, p in enumerate(part_of) if p == name]
		if not idx:
			continue
		bm = bmesh.new()
		bm.from_mesh(o.data)
		bm.faces.ensure_lookup_table()
		keep = set(idx)
		bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
		me = bpy.data.meshes.new(name)
		bm.to_mesh(me)
		bm.free()
		for m in o.data.materials:
			me.materials.append(m)
		ob = bpy.data.objects.new(name, me)
		bpy.context.scene.collection.objects.link(ob)
		objs[name] = ob
	bpy.data.objects.remove(o)
	return objs


def turn(objs, names, pivot, rot):
	m = Matrix.Translation(pivot) @ rot.to_matrix().to_4x4() @ Matrix.Translation(-pivot)
	for n in names:
		if n in objs:
			objs[n].data.transform(m)


def hang_arms(objs, s):
	"""From the A-pose to arms straight down: the upper arm about the shoulder, then the forearm about the elbow so the
	hand's middle (half way from the wrist to the tip) hangs under it. Returns each side's joints after, and the hand's
	middle and radius (half its width across, for how far it sits off the ball)."""
	joints = {}
	down = Vector((0, 0, -1))
	for side, f in (("l", Vector), ("r", mirror)):
		sh, el, wr, tp = f(s["shoulder"]), f(s["elbow"]), f(s["wrist"]), f(s["tip"])
		q = (el - sh).normalized().rotation_difference(down)
		turn(objs, ["arm_" + side, "fore_" + side, "hand_" + side], sh, q)
		el2 = sh + q @ (el - sh)
		wr2 = sh + q @ (wr - sh)
		tp2 = sh + q @ (tp - sh)
		hc2 = (wr2 + tp2) / 2
		q2 = (hc2 - el2).normalized().rotation_difference(down)
		turn(objs, ["fore_" + side, "hand_" + side], el2, q2)
		hc3 = el2 + q2 @ (hc2 - el2)
		half = (tp - wr).length / 2
		near = [v.co for v in objs["hand_" + side].data.vertices] if ("hand_" + side) in objs else []
		hr = 0.08
		if near:
			hr = ((max(v.x for v in near) - min(v.x for v in near)) + (max(v.y for v in near) - min(v.y for v in near))) / 4
		joints[side] = {"shoulder": sh, "elbow": el2, "tip": hc3, "hand_r": hr}
	return joints


def set_origin(ob, p):
	ob.data.transform(Matrix.Translation(-p))
	ob.location = p


def pivots(s, arms):
	out = {"body": Vector((0, 0, 0)), "chest": Vector((0, 0, s["waist"]))}
	for side, f in (("l", Vector), ("r", mirror)):
		out["arm_" + side] = arms[side]["shoulder"]
		out["fore_" + side] = arms[side]["elbow"]
		out["hand_" + side] = arms[side]["elbow"]   # the hand rides on the forearm
		out["leg_" + side] = f(s["hip"])
		out["shin_" + side] = f(s["knee"])
	return out


# --- textures ---

def textures(img_path, role):
	"""Team textures from Meshy's base colour: orange as it is, teal with the orange (and the glow's amber) turned;
	and the glow masks: only the bright warm bits (visors, eyes, lamps)."""
	img = bpy.data.images.load(img_path)
	w, h = img.size
	px = list(img.pixels[:])
	scale = TEX / w
	out = {}
	n = w * h
	teal = [0.0] * (4 * n)
	glow0 = [0.0] * (4 * n)
	glow1 = [0.0] * (4 * n)
	for i in range(n):
		r, g, b, a = px[4 * i:4 * i + 4]
		hh, ss, vv = colorsys.rgb_to_hsv(r, g, b)
		deg = hh * 360.0
		if 8.0 <= deg <= 62.0 and ss > 0.4:
			# warm: orange panels (about 25 degrees) to teal (about 180), the amber glow (about 45) to cyan
			nh = (180.0 + (deg - 25.0) * 0.4) / 360.0
			tr, tg, tb = colorsys.hsv_to_rgb(nh, ss * 0.92, vv * 0.95)
		else:
			tr, tg, tb = r, g, b
		teal[4 * i:4 * i + 4] = [tr, tg, tb, 1.0]
		is_glow = 28.0 <= deg <= 62.0 and ss > 0.45 and vv > 0.72
		if is_glow:
			glow0[4 * i:4 * i + 4] = [r, g, b, 1.0]
			glow1[4 * i:4 * i + 4] = [tr, tg, tb, 1.0]
		else:
			glow0[4 * i + 3] = 1.0
			glow1[4 * i + 3] = 1.0
	for name, data, fmt in (("%s_0.jpg" % role, px, "JPEG"), ("%s_1.jpg" % role, teal, "JPEG"),
			("%s_glow_0.png" % role, glow0, "PNG"), ("%s_glow_1.png" % role, glow1, "PNG")):
		im = bpy.data.images.new(name, w, h, alpha=False)
		im.pixels[:] = data
		if w != TEX:
			im.scale(TEX, TEX)
		im.filepath_raw = os.path.join(OUT, name)
		im.file_format = fmt
		if fmt == "JPEG":
			bpy.context.scene.render.image_settings.quality = 90
		im.save()
		out[name] = im
	return out


def debug_render(objs, path):
	cols = {"body": (0.5, 0.5, 0.5), "chest": (0.9, 0.85, 0.2), "arm_l": (0.9, 0.2, 0.2), "fore_l": (0.2, 0.8, 0.3),
		"arm_r": (0.6, 0.1, 0.6), "fore_r": (0.2, 0.5, 0.9), "hand_l": (0.1, 0.3, 0.1), "hand_r": (0.1, 0.1, 0.4), "leg_l": (0.95, 0.5, 0.1), "shin_l": (0.1, 0.9, 0.9),
		"leg_r": (0.5, 0.3, 0.1), "shin_r": (0.9, 0.4, 0.7)}
	for n, ob in objs.items():
		mat = bpy.data.materials.new("dbg_" + n)
		mat.diffuse_color = (*cols.get(n, (1, 1, 1)), 1.0)
		mat.use_nodes = True
		bsdf = next(x for x in mat.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
		bsdf.inputs[0].default_value = (*cols.get(n, (1, 1, 1)), 1.0)
		ob.data.materials.clear()
		ob.data.materials.append(mat)
	scn = bpy.context.scene
	sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
	scn.collection.objects.link(sun)
	sun.rotation_euler = (math.radians(40), 0, math.radians(20))
	sun.data.energy = 3
	w = bpy.data.worlds.new("w")
	scn.world = w
	w.use_nodes = True
	bg = next(x for x in w.node_tree.nodes if x.type == "BACKGROUND")
	bg.inputs[0].default_value = (1, 1, 1, 1)
	try:
		scn.render.engine = "BLENDER_EEVEE_NEXT"
	except TypeError:
		scn.render.engine = "BLENDER_EEVEE"
	scn.render.resolution_x = scn.render.resolution_y = 700
	scn.view_settings.view_transform = "Standard"
	for tag, loc, rot in (("front", (0, -10, 1.0), (math.radians(90), 0, 0)),
			("side", (10, 0, 1.0), (math.radians(90), 0, math.radians(90)))):
		cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
		scn.collection.objects.link(cam)
		cam.data.type = "ORTHO"
		cam.data.ortho_scale = 2.2
		cam.location = loc
		cam.rotation_euler = rot
		scn.camera = cam
		scn.render.filepath = "%s_%s.png" % (path, tag)
		bpy.ops.render.render(write_still=True)


def build(name, src_dir, debug):
	s = SPEC[name]
	role = s["role"]
	src = os.path.join(src_dir, "%s_meshy.glb" % name)
	o = load(src, s)
	img = None
	for m in o.data.materials:
		if m and m.use_nodes:
			for nd in m.node_tree.nodes:
				if nd.type == "TEX_IMAGE" and nd.image:
					img = nd.image
	part_of = cut(o, s)
	objs = split(o, part_of)
	arms = hang_arms(objs, s)
	piv = pivots(s, arms)
	for n, ob in objs.items():
		vs = [v.co for v in ob.data.vertices]
		lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
		hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
		set_origin(ob, (lo + hi) / 2)
	counts = {n: len(ob.data.polygons) for n, ob in objs.items()}
	print("BUILD %s (%s): %s" % (name, role, ", ".join("%s %d" % kv for kv in counts.items())))
	os.makedirs(OUT, exist_ok=True)
	if img is not None:
		img.filepath_raw = os.path.join(OUT, "_%s_src.png" % role)
		img.file_format = "PNG"
		img.save()
		textures(img.filepath_raw, role)
		os.remove(os.path.join(OUT, "_%s_src.png" % role))
	marks = {"tip_l": arms["l"]["tip"], "tip_r": arms["r"]["tip"]}
	for n in objs:
		if not n.startswith("hand_"):
			marks["pivot_" + n] = piv[n]
	for i, j in enumerate(s.get("jets", [])):
		marks["jet_%d" % i] = Vector(j)
	for n, at in marks.items():
		e = bpy.data.objects.new(n, None)
		bpy.context.scene.collection.objects.link(e)
		e.location = at
		if n.startswith("tip_"):
			# the hand's radius rides on the marker's scale
			e.scale = (arms[n[-1]]["hand_r"],) * 3
	print("HANDS %s: radius %.3f / %.3f, arm %.3f + %.3f" % (name, arms["l"]["hand_r"], arms["r"]["hand_r"],
		(arms["l"]["elbow"] - arms["l"]["shoulder"]).length, (arms["l"]["tip"] - arms["l"]["elbow"]).length))
	for ob in bpy.context.scene.objects:
		ob.select_set(ob.name in objs or ob.name in marks)
	bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "%s.glb" % role), export_format="GLB", use_selection=True,
		export_materials="PLACEHOLDER", export_yup=True, export_apply=False)
	print("WROTE %s.glb" % role)
	if debug:
		debug_render(objs, os.path.join(debug, name))


def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	src_dir = next(a for a in argv if not a.startswith("--"))
	only = next((a[7:] for a in argv if a.startswith("--only=")), "")
	debug = next((a[8:] for a in argv if a.startswith("--debug=")), "")
	for name in SPEC:
		if only and name != only:
			continue
		build(name, src_dir, debug)


main()
