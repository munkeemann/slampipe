"""Builds the robots' skinned models and their gait from Meshy's rigging: run in Blender, headless.

    blender -b --factory-startup --python tools/build_rigs.py -- <dir with <name>_run.glb and <name>_walk.glb>
        [--only=relay] [--run=vector:vector_run] ...

Each robot's run is the file RUN names: the medium's and the heavy's are tools/edit_runs.py's reshaping of Meshy's run
(a sprint and a lumber), the light's is Meshy's own (it bounds in the game instead: RobotView._hop_pose). --run=name:file
plays another one for that robot (file: in the same dir, no .glb), e.g. --run=vector:vector_run for Meshy's jog.

Meshy rigs each robot (a 24-bone humanoid skeleton) and animates it walking and running. For each robot (sentinel =
the heavy, `crusher`; vector = the medium, `dasher`; relay = the light, `hopper`) this
  1. writes assets/robots/<role>_skin.glb: the skinned mesh and its skeleton, no animation and no images (RobotView
     puts the team's texture on it: the mesh and its UVs are the ones tools/build_robots.py cut). The armature's node
     carries the same scale and offset build_robots.py gives the cut model (MODEL_H tall, feet at 0, its box centred),
     so the two sit on top of each other;
  2. writes assets/robots/gait.json: per robot, the rest skeleton (joint positions in Godot's frame, size-1 metres:
     +x the robot's left, +y up, +z its front), the middle and radius of each hand (from the mesh the hand bone moves)
     and, for the walk and the run, the joints at SAMPLES even steps round the cycle. RobotView turns them into its pose
     channels (RobotGait).
"""
import bpy
import json
import math
import os
import sys

from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "robots")
MODEL_H = 1.9
SAMPLES = 32
ROLE = {"sentinel": "crusher", "vector": "dasher", "relay": "hopper"}
RUN = {"sentinel": "sentinel_run_lumber", "vector": "vector_run_sprint", "relay": "relay_run"}
JOINTS = ["Hips", "Spine02", "Spine", "neck", "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand", "RightShoulder",
		"RightArm", "RightForeArm", "RightHand", "LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase", "RightUpLeg",
		"RightLeg", "RightFoot", "RightToeBase"]


def godot(v):
	"""Blender (z up, -y front) to Godot (y up, +z front)."""
	return [round(v.x, 5), round(v.z, 5), round(-v.y, 5)]


def load(src):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=src)
	arm = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
	for o in list(bpy.context.scene.objects):
		if o.type == "MESH" and o.parent != arm and not any(m.type == "ARMATURE" for m in o.modifiers):
			bpy.data.objects.remove(o)   # Meshy leaves a stray icosphere in its rigs
	body = max((o for o in bpy.context.scene.objects if o.type == "MESH"), key=lambda o: len(o.data.polygons))
	for o in list(bpy.context.scene.objects):
		if o.type == "MESH" and o != body:
			bpy.data.objects.remove(o)
	return arm, body


def rest_box(arm, body):
	"""The mesh's box at rest, in world space."""
	act = arm.animation_data.action if arm.animation_data else None
	if arm.animation_data:
		arm.animation_data.action = None
	for pb in arm.pose.bones:
		pb.matrix_basis = Matrix.Identity(4)
	bpy.context.view_layer.update()
	deps = bpy.context.evaluated_depsgraph_get()
	ev = body.evaluated_get(deps)
	m = ev.to_mesh()
	vs = [ev.matrix_world @ v.co for v in m.vertices]
	ev.to_mesh_clear()
	lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
	hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
	if arm.animation_data:
		arm.animation_data.action = act
	return lo, hi


def hand_mid(arm, body, bone, norm):
	"""The middle and radius (size 1) of the mesh the hand bone moves, at rest, in its bone's rest space too."""
	g = body.vertex_groups.get(bone)
	if g is None:
		return None
	pts = []
	for v in body.data.vertices:
		for e in v.groups:
			if e.group == g.index and e.weight > 0.5:
				pts.append(body.matrix_world @ v.co)
	if not pts:
		return None
	mid = sum(pts, Vector()) / len(pts)
	lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
	hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
	r = sum((hi - lo) * 0.5) / 3.0
	b = arm.data.bones[bone]
	local = (arm.matrix_world @ b.matrix_local).inverted() @ mid
	return norm @ mid, r * norm.to_scale().x, local


def joints(arm, norm, hands):
	out = {}
	for n in JOINTS:
		pb = arm.pose.bones.get(n)
		if pb is not None:
			out[n] = godot(norm @ (arm.matrix_world @ pb.head))
	for side, n in (("hand_l", "LeftHand"), ("hand_r", "RightHand")):
		if hands.get(side) is not None:
			pb = arm.pose.bones[n]
			out[side] = godot(norm @ (arm.matrix_world @ pb.matrix @ hands[side][2]))
	return out


def clip(src, arm, norm, hands):
	"""The joints at SAMPLES steps round the clip in src (its armature's action, played on arm)."""
	before = set(bpy.data.actions)
	bpy.ops.import_scene.gltf(filepath=src)
	act = next(a for a in bpy.data.actions if a not in before)
	for o in list(bpy.context.scene.objects):   # drop the imported copy, keep its action
		if o != arm and o.parent != arm:
			bpy.data.objects.remove(o)
	arm.animation_data_create()
	arm.animation_data.action = act
	if hasattr(arm.animation_data, "action_slot") and act.slots:
		arm.animation_data.action_slot = act.slots[0]
	f0, f1 = act.frame_range
	frames = []
	hips = []
	for i in range(SAMPLES):
		f = f0 + (f1 - f0) * i / SAMPLES
		bpy.context.scene.frame_set(int(math.floor(f)), subframe=f - math.floor(f))
		bpy.context.view_layer.update()
		j = joints(arm, norm, hands)
		frames.append(j)
		hips.append(j["Hips"])
	fps = bpy.context.scene.render.fps / bpy.context.scene.render.fps_base
	print("CLIP %s frames %.1f-%.1f (%.2f s) hips x %.3f..%.3f z %.3f..%.3f y %.3f..%.3f" % (os.path.basename(src), f0, f1,
			(f1 - f0) / fps, min(h[0] for h in hips), max(h[0] for h in hips), min(h[2] for h in hips),
			max(h[2] for h in hips), min(h[1] for h in hips), max(h[1] for h in hips)))
	arm.animation_data.action = None
	for pb in arm.pose.bones:
		pb.matrix_basis = Matrix.Identity(4)
	return {"seconds": (f1 - f0) / fps, "frames": frames}


def build(name, src_dir, run):
	role = ROLE[name]
	arm, body = load(os.path.join(src_dir, name + "_run.glb"))
	act = arm.animation_data.action if arm.animation_data else None
	if arm.animation_data:
		arm.animation_data.action = None
	lo, hi = rest_box(arm, body)
	k = MODEL_H / (hi.z - lo.z)
	# The same normalising as build_robots.py's load(): box centred in x and y, feet at 0, MODEL_H tall.
	norm = Matrix.Translation(Vector((-(lo.x + hi.x) / 2 * k, -(lo.y + hi.y) / 2 * k, -lo.z * k))) @ Matrix.Scale(k, 4)
	hands = {"hand_l": hand_mid(arm, body, "LeftHand", norm), "hand_r": hand_mid(arm, body, "RightHand", norm)}
	rest = joints(arm, norm, hands)
	data = {"rest": rest, "hand_radius": [hands["hand_l"][1] if hands["hand_l"] else 0.0,
			hands["hand_r"][1] if hands["hand_r"] else 0.0], "polys": len(body.data.polygons)}
	print("BUILD %s -> %s: k %.4f, %d polys, hands r %.3f / %.3f" % (name, role, k, len(body.data.polygons),
			data["hand_radius"][0], data["hand_radius"][1]))
	if act is not None:
		bpy.data.actions.remove(act)
	data["run"] = clip(os.path.join(src_dir, run + ".glb"), arm, norm, hands)
	# An edit_runs.py run is made for every channel RobotGait reads (the chest's roll and the thighs' swing out too);
	# Meshy's own clips play without those two, as they always have.
	data["run"]["full"] = run != name + "_run"
	data["walk"] = clip(os.path.join(src_dir, name + "_walk.glb"), arm, norm, hands)
	# The skin: the armature node carries the normalising, nothing is animated and no image is written.
	for a in list(bpy.data.actions):
		bpy.data.actions.remove(a)
	if arm.animation_data:
		arm.animation_data_clear()
	for pb in arm.pose.bones:
		pb.matrix_basis = Matrix.Identity(4)
	arm.matrix_world = norm @ arm.matrix_world
	for img in list(bpy.data.images):
		bpy.data.images.remove(img)
	for o in bpy.context.scene.objects:
		o.select_set(o in (arm, body))
	bpy.context.view_layer.objects.active = arm
	path = os.path.join(OUT, role + "_skin.glb")
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False,
			export_image_format="NONE", export_skins=True, export_yup=True, export_apply=False)
	print("WROTE", path, os.path.getsize(path))
	return role, data


def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	src_dir = next((a for a in argv if not a.startswith("--")), None)
	only = next((a.split("=", 1)[1] for a in argv if a.startswith("--only=")), None)
	runs = dict(RUN)
	for a in argv:
		if a.startswith("--run="):
			name, f = a.split("=", 1)[1].split(":", 1)
			runs[name] = f
	path = os.path.join(OUT, "gait.json")
	gait = {}
	if os.path.exists(path):
		with open(path) as f:
			gait = json.load(f)
	for name in ROLE:
		if only and name != only:
			continue
		role, data = build(name, src_dir, runs[name])
		gait[role] = data
	with open(path, "w") as f:
		json.dump(gait, f, separators=(",", ":"))
	print("WROTE", path, os.path.getsize(path))


main()
