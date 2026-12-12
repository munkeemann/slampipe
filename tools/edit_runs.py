"""Turns Meshy's run into each robot's own run: run in Blender, headless.

    blender -b --factory-startup --python tools/edit_runs.py -- <dir with <name>_run.glb> [--only=vector] [--same]

Meshy gave all three robots the same jog. This bakes it at SAMPLES steps round its cycle and reshapes it, bone by bone,
into a run that suits the robot, then writes it next to Meshy's file as <name>_run_<style>.glb (same skeleton, same
mesh, one looping action; the hips stay over the same spot). tools/build_rigs.py reads those (its RUN map).
  vector (the medium, `dasher`) -> vector_run_sprint.glb: a sprinter. The chest leans forward, the knee drives high and
      the shin hangs under it, the foot lands toe first and the back leg pushes off long; the arms pump hard and
      opposite to the legs, elbows at about a right angle, hands from the hip up to the chin.
  sentinel (the heavy, `crusher`) -> sentinel_run_lumber.glb: a lumber. Each footfall lands heavy: the knee gives and
      the body drops onto it. Legs a little apart, the feet kept low; the shoulders swing round against the legs and
      roll down onto the landing side, the arms swing wide and loose, elbows trailing.
--same writes the bake untouched (<name>_run_same.glb), to check the round trip.

Everything is in the armature's space (Blender: +x the robot's left, -y its front, +z up). Phase 0 is the left thigh
at its furthest forward, as RobotGait starts its cycles; the right leg is half a cycle on. The edits are the ones the
game can show (RobotGait reads the clip back into RobotView's pose channels): the chest's lean, turn and roll at
Spine02 (its roll levelled on average: Meshy's run leans to one side); each thigh swung out to a set angle (SPLAY) and
the hip, knee and ankle pitched (LEG, KNEE, FOOT); the hips' height (BOB). The sprint's hips then move up or down so
the foot on the ground in Meshy's clip still is; the lumber's hips follow a set rise and drop while both feet stay put
and the legs fold under them (the knee gives). The arms are laid out fresh in the chest's frame: an upper arm
direction and an elbow bend.
"""
import bpy
import math
import os
import sys

from mathutils import Matrix, Quaternion, Vector

SAMPLES = 32
MODEL_H = 1.9   # build_rigs.py's
X = Vector((1, 0, 0))
FRONT = Vector((0, -1, 0))
UP = Vector((0, 0, 1))

STYLES = {
	"vector": {
		"name": "sprint",
		"lean": 0.14,               # the chest pitched forward at the waist (radians)
		"twist": 0.0,               # extra turn of the shoulders against the legs (+: left shoulder back at phase 0)
		"tilt": 0.0,                # the shoulders' roll down onto the landing foot
		# legs: (amount, centre phase, half width) bumps of the left leg's pitches; the right one is half a cycle on.
		"thigh": [(-0.38, 0.0, 0.24), (0.12, 0.47, 0.14)],      # -: forward (the knee drive), +: back (push off)
		"knee": [(0.34, 0.0, 0.24), (0.22, 0.78, 0.16), (-0.12, 0.2, 0.1)],   # +: more bent
		"foot": [(0.32, 0.22, 0.16), (0.18, 0.5, 0.12), (0.12, 0.0, 0.5)],   # +: toes down
		"splay": -0.08,             # the thighs swung out from rest to this (-: in, under the body)
		# arms: pitch = mid + amp cos(2pi(phase - lag)) (+ back), elbow bend, abduction, the hands in toward the middle
		"arm_mid": 0.0, "arm_amp": 0.75, "arm_lag": 0.02,
		"elb_mid": 1.6, "elb_amp": 0.15, "elb_lag": 0.02,       # 90 degrees: a little more open behind, shut in front
		"abduct": 0.1, "inward": 0.28,
	},
	"sentinel": {
		"name": "lumber",
		"lean": 0.06,
		"twist": 0.34,
		"tilt": 0.1,
		"thigh": [],
		"knee": [(-0.55, 0.78, 0.2)],                           # the heel doesn't kick up behind
		"foot": [],
		"splay": 0.06,
		# the hips: Meshy's rise and fall x bob, and on each footfall a drop (size-1 metres) over drop_in of a cycle,
		# back up over drop_out; both feet stay where they were and the legs fold under it (the knee gives).
		"plant": True, "bob": 0.5, "drop": 0.12, "drop_in": 0.07, "drop_out": 0.3,
		"arm_mid": 0.25, "arm_amp": 0.42, "arm_lag": 0.07,      # the shoulders' turn carries them round too
		"elb_mid": 0.7, "elb_amp": -0.4, "elb_lag": 0.16,       # loose: the forearm trails the swing
		"abduct": 0.5, "inward": 0.18,
	},
}


def bump(phase, centre, width):
	"""A smooth bump of height 1 at centre, 0 beyond width (phases wrap)."""
	d = (phase - centre + 0.5) % 1.0 - 0.5
	return 0.5 * (1.0 + math.cos(math.pi * d / width)) if abs(d) < width else 0.0


def bumps(spec, phase):
	return sum(a * bump(phase, c, w) for a, c, w in spec)


def load(src):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=src)
	arm = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
	for o in list(bpy.context.scene.objects):
		if o.type == "MESH" and o.parent != arm and not any(m.type == "ARMATURE" for m in o.modifiers):
			bpy.data.objects.remove(o)   # Meshy leaves a stray icosphere in its rigs
	return arm


def update():
	bpy.context.view_layer.update()


def turn(arm, bone, q, pivot=None):
	"""Turns the bone (and everything on it) by q about pivot (its head), in armature space."""
	pb = arm.pose.bones[bone]
	p = pb.head.copy() if pivot is None else pivot
	pb.matrix = Matrix.Translation(p) @ q.to_matrix().to_4x4() @ Matrix.Translation(-p) @ pb.matrix
	update()


def aim(arm, bone, child, d):
	"""Turns the bone about its head so its child's head lies along d from it."""
	pb = arm.pose.bones[bone]
	cur = arm.pose.bones[child].head - pb.head
	turn(arm, bone, cur.normalized().rotation_difference(d.normalized()))


def head(arm, bone):
	return arm.pose.bones[bone].head.copy()


def pitch(d):
	"""How far a segment points forward of straight down (radians)."""
	return math.atan2(-d.y, -d.z)


def chest_frame(arm):
	l, r = head(arm, "LeftArm"), head(arm, "RightArm")
	x = (l - r).normalized()
	up = (l + r) * 0.5 - head(arm, "Spine02")
	up = (up - x * up.dot(x)).normalized()
	return x, up, x.cross(up)   # left, up, front


def shoulder_roll(arm):
	"""How far the shoulder line tips up to the left (radians)."""
	d = head(arm, "LeftArm") - head(arm, "RightArm")
	return math.asin(max(-1.0, min(1.0, d.z / d.length)))


def clearance(arm, rest_h):
	"""How high each foot is off the ground: the lower of its ankle and its ball over their rest heights."""
	out = []
	for s in ("Left", "Right"):
		out.append(min(head(arm, s + "Foot").z - rest_h[s + "Foot"], head(arm, s + "ToeBase").z - rest_h[s + "ToeBase"]))
	return out


def plant(arm, side, target):
	"""Pitches the side's thigh and shin (about the hip and knee) so its ankle comes to target, the foot keeping its
	turn in the world. Exact in the side-on plane; across, the leg keeps what it had."""
	foot = arm.pose.bones[side + "Foot"]
	keep = foot.matrix.to_quaternion()

	def ang(v):   # forward of straight down, side on
		return math.atan2(-v.y, -v.z)

	h, k, a = head(arm, side + "UpLeg"), head(arm, side + "Leg"), head(arm, side + "Foot")
	l1 = math.hypot((k - h).y, (k - h).z)
	l2 = math.hypot((a - k).y, (a - k).z)
	d = target - h
	dist = min(math.hypot(d.y, d.z), l1 + l2 - 1e-3)
	inner = math.acos(max(-1.0, min(1.0, (l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist))))
	turn(arm, side + "UpLeg", Quaternion(X, -(ang(d) + inner - ang(k - h))))
	k, a = head(arm, side + "Leg"), head(arm, side + "Foot")
	turn(arm, side + "Leg", Quaternion(X, -(ang(target - k) - ang(a - k))))
	turn(arm, side + "Foot", keep @ foot.matrix.to_quaternion().inverted())


def lay_arm(arm, side, st, ph):
	"""Lays the side's arm out in the chest's frame at the phase (its own leg's: the arm swings opposite to it)."""
	x, up, front = chest_frame(arm)
	s = 1.0 if side == "Left" else -1.0
	th = st["arm_mid"] + st["arm_amp"] * math.cos(2 * math.pi * (ph - st["arm_lag"]))   # +: back
	elb = st["elb_mid"] + st["elb_amp"] * math.cos(2 * math.pi * (ph - st["elb_lag"]))
	ab = st["abduct"]
	d = -up * math.cos(th) - front * math.sin(th)
	d = (d * math.cos(ab) + x * s * math.sin(ab)).normalized()
	n = d.cross(x).normalized()            # square to the upper arm, toward the front
	f = d * math.cos(elb) + n * math.sin(elb)
	fwd = max(0.0, -math.sin(th - st["arm_mid"]) / max(st["arm_amp"], 0.01))   # 0 behind .. 1 at the front
	f = (f - x * s * st["inward"] * fwd).normalized()
	aim(arm, side + "Arm", side + "ForeArm", d)
	aim(arm, side + "ForeArm", side + "Hand", f)


def splay(arm, rest, side):
	"""How far the side's thigh is swung out from rest (+: away from the other leg), as RobotGait reads it: from the
	thigh's sideways part, which its pitch keeps."""
	d = (head(arm, side + "Leg") - head(arm, side + "UpLeg")).normalized()
	r = rest[side]
	big = math.hypot(r.x, r.z)
	s = math.atan2(-r.z, r.x) - math.acos(max(-1.0, min(1.0, d.x / big)))
	return s if side == "Left" else -s


def set_splay(arm, rest, side, to):
	"""Swings the side's thigh out (or in) to `to` from rest, its pitch kept, as RobotView puts a thigh: turned out
	about the front axis from rest, then pitched. The foot keeps its turn in the world (flat stays flat)."""
	foot = arm.pose.bones[side + "Foot"]
	keep = foot.matrix.to_quaternion()
	sgn = 1.0 if side == "Left" else -1.0
	r = rest[side]
	d = (head(arm, side + "Leg") - head(arm, side + "UpLeg")).normalized()
	was = Quaternion(FRONT, sgn * splay(arm, rest, side)) @ r
	p = math.atan2(d.z, d.y) - math.atan2(was.z, was.y)
	want = Quaternion(X, p) @ (Quaternion(FRONT, sgn * to) @ r)
	turn(arm, side + "UpLeg", d.rotation_difference(want))
	turn(arm, side + "Foot", keep @ foot.matrix.to_quaternion().inverted())


def edit(arm, st, phase, rest):
	"""Reshapes the pose on arm (Meshy's at that step) into the style's: everything but the hips' height."""
	# The chest: lean, twist round against the legs, roll onto the landing side.
	tw = st["twist"] * math.cos(2 * math.pi * phase)
	tilt = -st["tilt"] * math.cos(2 * math.pi * (phase - 0.3))
	q = Quaternion(UP, tw) @ Quaternion(FRONT, tilt) @ Quaternion(X, st["lean"])
	turn(arm, "Spine02", q)
	# The legs: pitch at the hip, knee and ankle; splayed out at the hip, the foot rolled back flat.
	for side, ph in (("Left", phase), ("Right", (phase + 0.5) % 1.0)):
		s = 1.0 if side == "Left" else -1.0
		th = bumps(st["thigh"], ph)
		kn = bumps(st["knee"], ph)
		ft = bumps(st["foot"], ph)
		if st["splay"] is not None:
			set_splay(arm, rest, side, st["splay"])
		turn(arm, side + "UpLeg", Quaternion(X, th))
		turn(arm, side + "Leg", Quaternion(X, kn))
		turn(arm, side + "Foot", Quaternion(X, ft))
	for side, ph in (("Left", phase), ("Right", (phase + 0.5) % 1.0)):
		lay_arm(arm, side, st, ph)


def periodic_fill(vals, known):
	"""Linear in-between (round the loop) for the steps not known."""
	n = len(vals)
	ks = [i for i in range(n) if known[i]]
	if not ks:
		return [0.0] * n
	out = list(vals)
	for i in range(n):
		if known[i]:
			continue
		a = max((k for k in ks if k < i), default=ks[-1] - n)
		b = min((k for k in ks if k > i), default=ks[0] + n)
		t = (i - a) / (b - a)
		out[i] = vals[a % n] * (1 - t) + vals[b % n] * t
	return out


def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	src_dir = next(a for a in argv if not a.startswith("--"))
	only = next((a.split("=", 1)[1] for a in argv if a.startswith("--only=")), None)
	same = "--same" in argv
	for name, st in STYLES.items():
		if only and name != only:
			continue
		arm = load(os.path.join(src_dir, name + "_run.glb"))
		act = arm.animation_data.action
		f0, f1 = act.frame_range
		seconds = (f1 - f0) / (bpy.context.scene.render.fps / bpy.context.scene.render.fps_base)
		names = [pb.name for pb in arm.pose.bones]
		# Meshy's pose at each step: every bone's basis.
		base = []
		for i in range(SAMPLES):
			f = f0 + (f1 - f0) * i / SAMPLES
			bpy.context.scene.frame_set(int(math.floor(f)), subframe=f - math.floor(f))
			update()
			base.append({n: arm.pose.bones[n].matrix_basis.copy() for n in names})
		arm.animation_data.action = None
		for pb in arm.pose.bones:
			pb.matrix_basis = Matrix.Identity(4)
		update()
		rest_h = {n: head(arm, n).z for n in ("LeftFoot", "LeftToeBase", "RightFoot", "RightToeBase")}
		thighs = {f: (head(arm, f + "Leg") - head(arm, f + "UpLeg")).normalized() for f in ("Left", "Right")}
		rest_roll = shoulder_roll(arm)
		body = max((o for o in bpy.context.scene.objects if o.type == "MESH"), key=lambda o: len(o.data.polygons))
		zs = [v.co.z for v in body.data.vertices]   # the mesh at rest, in the armature's units
		unit = MODEL_H / (max(zs) - min(zs))         # size-1 metres an armature unit, as build_rigs.py scales it

		def put(pose):
			for n in names:
				arm.pose.bones[n].matrix_basis = pose[n]
			update()

		# Phase 0: the left thigh at its furthest forward.
		fw = []
		for i in range(SAMPLES):
			put(base[i])
			fw.append(pitch(head(arm, "LeftLeg") - head(arm, "LeftUpLeg")))
		i0 = max(range(SAMPLES), key=lambda i: fw[i])
		# The reshaped poses (hips not yet moved), and each foot's clearance before and after.
		new, c0, c1, tilts = [], [], [], []
		for i in range(SAMPLES):
			put(base[i])
			c0.append(clearance(arm, rest_h))
			if not same:
				edit(arm, st, ((i - i0) / SAMPLES) % 1.0, thighs)
			c1.append(clearance(arm, rest_h))
			new.append({n: arm.pose.bones[n].matrix_basis.copy() for n in names})
			tilts.append(shoulder_roll(arm))
		# Hips up or down so a foot on the ground in Meshy's clip stays there; in between (both feet up) eased across.
		lo = min(min(c) for c in c0)
		down = [min(c) < lo + 1.5 for c in c0]   # armature units (Meshy's cm): within 1.5 of the lowest
		shift = [min(c0[i]) - min(c1[i]) for i in range(SAMPLES)]
		shift = periodic_fill(shift, down) if not same else [0.0] * SAMPLES
		for i in range(SAMPLES):   # never through the floor
			shift[i] = max(shift[i], lo - min(c1[i]))
		sm = [0.25 * shift[i - 1] + 0.5 * shift[i] + 0.25 * shift[(i + 1) % SAMPLES] for i in range(SAMPLES)]
		shift = [max(sm[i], lo - min(c1[i])) for i in range(SAMPLES)]
		if st.get("plant") and not same:
			# Meshy's rise and fall, less of it, and a drop as each foot comes down (the first step of each spell on
			# the ground, within 3 units of the lowest).
			hz = []
			for i in range(SAMPLES):
				put(base[i])
				hz.append(head(arm, "Hips").z)
			mean = sum(hz) / SAMPLES
			on = [[c[f] < lo + 3.0 for c in c0] for f in range(2)]
			lands = [i for f in range(2) for i in range(SAMPLES) if on[f][i] and not on[f][i - 1]]
			shift = []
			for i in range(SAMPLES):
				since = min(((i - t) % SAMPLES) / SAMPLES for t in lands)
				if since < st["drop_in"]:
					p = math.sin(0.5 * math.pi * since / st["drop_in"])
				else:
					p = max(0.0, 0.5 * (1 + math.cos(math.pi * (since - st["drop_in"]) / st["drop_out"]))) \
						if since < st["drop_in"] + st["drop_out"] else 0.0
				shift.append((st["bob"] - 1.0) * (hz[i] - mean) - st["drop"] / unit * p)
			print("LANDS", sorted(lands))
		# Key it: one key a step, and the first again at the end so it loops.
		scene = bpy.context.scene
		scene.render.fps = 50
		scene.render.fps_base = 50.0 * seconds / SAMPLES
		out_act = bpy.data.actions.new(name + "_run_" + ("same" if same else st["name"]))
		arm.animation_data.action = out_act
		for i in range(SAMPLES + 1):
			put(new[i % SAMPLES])
			if not same:   # Meshy's run leans to one side: the shoulders roll about level, on average
				turn(arm, "Spine02", Quaternion(chest_frame(arm)[2], -(sum(tilts) / SAMPLES - rest_roll)))
			feet = {f: head(arm, f + "Foot") for f in ("Left", "Right")}
			hp = arm.pose.bones["Hips"]
			hp.matrix = Matrix.Translation(UP * shift[i % SAMPLES]) @ hp.matrix
			update()
			if st.get("plant") and not same:
				for f, at in feet.items():
					plant(arm, f, at)
			for n in names:
				pb = arm.pose.bones[n]
				pb.keyframe_insert("location", frame=i + 1)
				pb.keyframe_insert("rotation_quaternion", frame=i + 1)
		scene.frame_start = 1
		scene.frame_end = SAMPLES + 1
		print("EDIT %s: phase 0 at step %d, hips moved %.1f..%.1f (armature units), %d steps on the ground" % (
				name, i0, min(shift), max(shift), sum(down)))
		for o in scene.objects:
			o.select_set(o.type in ("ARMATURE", "MESH"))
		bpy.context.view_layer.objects.active = arm
		path = os.path.join(src_dir, "%s_run_%s.glb" % (name, "same" if same else st["name"]))
		bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=True,
				export_animation_mode="ACTIVE_ACTIONS", export_force_sampling=True, export_frame_range=True,
				export_skins=True, export_yup=True, export_apply=False)
		print("WROTE", path, os.path.getsize(path))


main()
