extends SceneTree
## Dev tool (headless, no window): plays a bot match up to a moment, poses the views there and exports the scene as
## a GLB plus a JSON (camera, lights) for tools/render_shot.py to render in background Blender.
##   Godot_console --headless --path . --script res://tools/scene_shot.gd -- <out_dir> [--shot=dunk|hit|slam|play|attack
##       |sandbox|hand|spin|strip|truck|steal|dash|windmill|lineup|run|carry|hold|blowup|block|sack|kickoff|kick
##       |jumpball|defcall|chute|inbound|oop|oopfin|blockdrill]
##       [--seed=3] [--cam=game|close|player] [--who=1] [--after=0.2] [--name=<file name, no extension>]
## dunk: the first dunk, partway through. hit: just after the first hard hit (bits in the air). slam: a crusher's
## ground pound. play: --after seconds into the match. attack: --who carrying the ball within 18 m of the hole.
## tipoff: --after seconds after the opening drop (the ball coming down, everyone running in under it); --cam=close
## is a low camera off to the side of the centre circle, looking up enough to have the ball and the ring of robots.
## --cam=player: athlete --who's third-person camera (scripts/view/player_cam.gd), as its player would see it: it
## turns like a person would (the way the robot runs; at the hole while carrying the ball), the dunk, hit and slam
## shots wait for a moment --who is in, and the render gets the plain crosshair where the game draws it (up the middle).
## sandbox: --who alone with the ball --back=22 m out from the hole it attacks, aiming a held, full-power throw (the
## pitch that drops it in, else the one that flies furthest; --pitch=deg forces one), with the sandbox guides: the arc
## and the reach line.
## The melee moves, staged (no bots; the others stand off on a far deck unless they're in it), with --cam=close a camera
## picked for each: hand: the orange medium running angled to its left, the ball crossed over to its left hand (best
## with --cam=player: from behind). spin: the light mid-spin past a defender. strip: a medium's shoulder just after it
## knocks the ball out of a carrier's hand. truck: the heavy trucking, just before he runs into a light. steal: a light's swipe taking
## the ball. dash: the medium mid-dash. windmill: a person's locked-in dunk, --after s into the windmill. lineup: --who's
## team side by side in the middle of the court, facing the camera, --who holding the ball (to see the robots and a carry).
## run: --who's team running across the camera in a row, seen side on and centred on --who, --after s after they set
## off (their gait).
## carry: --who alone running across the camera with the ball, close and side on from the ball's side, --after s in.
## hold: --who alone with the ball in its --hand=right|left hand, --move=stand|run|sprint up the court, --after s in; with
## --cam=close a --view=side|front|back|top camera on the ball's side (back: low over the shoulder), or --cam=player.
## blowup: --who alone, blown apart by a hard hit; --after s later (in bits up to Athlete.DOWN_TIME, flying back
## together for GETUP_TIME after that, then whole again).
## block: a lead block (Match.lead_blocks) on a drive: orange's light carries up the court behind orange's heavy, who
## blocks the teal defender coming at it (--who if it's teal's, else the medium), --after s after it takes hold (the
## pair tied up; teal's light gets a PANCAKE instead: flattened). sack: teal's medium winding up a throw, orange's
## medium's shoulder from behind it: --after s after the SACK, the ball popping loose out of the wind-up.
## replay: the replay after a goal (scripts/view/replay.gd), from its own camera: the bots play, every tick goes on
## the replay's tape, and Replay.DELAY after goal --goal=N (the Nth; --kind=dunk|throw picks only those) the replay
## starts and runs to --tau seconds from the ball going in (-2.2: the normal-speed follow; -0.2: the slow motion
## beside the hole). The live robots and ball are hidden as in the game: the picture is the replay's own.
## kickoff: the first kickoff after a score (Match: "the kickoff"), --after s after both teams lined up: the scorers
## along the kick line with the scorer on the centre spot holding the ball, the receivers deep in their half, and the
## two lines on the floor. kick: --after s after that kickoff's kick, the ball in the air. --cam=close for either: high
## up the side, looking down the receivers' half.
## jumpball: a long lob from orange's guard coming down at centre court onto orange's Vector, teal's Vector and teal's
## light (Match.jump_balls): each jumps to meet it at the top of its jump (orange's on time, teal's Vector a touch
## early, the light late), and the picture is the moment before the first hand gets to it; --cam=close is low and off
## to the side, looking up at the ball over the three of them. It says how the contest then goes.
## defcall: a defensive call (Match.DEF_CALLS): teal's guard brings the ball up, orange's guard (a person) calls BLITZ
## without the ball, and --after s later (docs/renders/def_call.png: --after=0.9) orange's two bots are on their way at
## the carrier, the Sentinel out of its paint too; --cam=close is high off to the side, looking down on all three.
## chute: the inbound chute after a score (Match: "the inbound chute"): orange has just scored at teal's end; --after s
## after the hatch opens (docs/renders/chute.png: --after=0.55) the ball is coming up out of it, teal's Vector waiting
## beside it to take it, orange's Vector and Relay pressing at the ring's edge. inbound: teal's Vector has picked it up
## and is running it up the floor, invincible (the shield), orange's Vector pressing right on it: --after s after the
## pick-up (docs/renders/inbound.png: --after=0.5), its lunge just come off the shield. --cam=close: low off to the
## side of the hatch looking across it (chute), side on to the carrier and the presser (inbound).
## The practice drills (scripts/drill.gd), played by their bots with --who as the person (scripted like the tests),
## with the drill's guides (the cutter's path, the lob, its catch ring, the reach ring at the rim); --cam=close for a
## camera picked for each. oop: you throw (--who 2, the Relay; the Vector cuts): --at=cut (--after s after the LOB is
## answered: the cut and the lob that meets it) or --at=catch (--after s after the Vector catches it up in the air);
## --rim=1 adds the Sentinel at the rim. oopfin: you finish (--who 1, the Vector; the Relay lobs): --after s after the
## lob leaves his hand (at=lob) or after your catch (at=catch). blockdrill: --who 0 (the Sentinel) defending its hole
## against the drill's attacks: --after s after the first stop of --wave=drive|shot|dunk|oop (any if not given), or
## with --at=start --after s into that wave's first attack.

const DT := 1.0 / 60.0
const DRILL_SHOTS := ["oop", "oopfin", "blockdrill"]
const MELEE_SHOTS := ["hand", "spin", "strip", "truck", "steal", "dash", "windmill", "lineup", "run", "carry",
		"hold", "blowup", "block", "sack", "jumpball", "defcall", "chute", "inbound"]


## Steps the match (no bots) for `ticks`, calling each(i) first, keeping the views and the player camera along.
## Stops early when until(i) says so. Returns the tick it stopped on.
func _stage(m: Match, views: Array[RobotView], ballv: BallView, pc: PlayerCam, who: int, ticks: int, each: Callable,
		until: Callable) -> int:
	for i in ticks:
		each.call(i)
		m.step(DT)
		for j in views.size():
			views[j].sync(m.athletes[j], 1.0, DT)
		ballv.sync(m.ball, 1.0, DT)
		if pc != null:
			pc.auto_look(m.athletes[who], DT)
			pc.follow(m.athletes[who], 1.0, DT)
		var evs := m.take_events()
		if until.call(i, evs):
			return i
	return ticks


## A melee shot, staged. Returns {focus, cam_pos, cam_look, note}.
var _after_s := 0.25   # --after, for the staged shots that use it (windmill)
var _flags := {}       # every flag, for the staged shots that have their own


func _melee_pose(m: Match, shot: String, views: Array[RobotView], ballv: BallView, pc: PlayerCam, who: int) -> Dictionary:
	m.phase = Match.Phase.PLAY
	var bx := [-18.0, -14.0, -10.0, 10.0, 14.0, 18.0]
	for o in m.athletes:
		o.spawn(bx[o.id], Arena.LIP_Z + 2.5, Vector3(0, 0, -1))
	var none := func(_i: int, _e: Array) -> bool: return false
	var out := {}
	match shot:
		"hand":
			# Orange attacks +z, its left is +x: running up and to the left, the ball crosses to the left hand.
			var me := m.athletes[1]
			me.spawn(-4.0, -12.0, Vector3(0, 0, 1))
			m.give_ball(me)
			m.athletes[4].spawn(6.0, 4.0, Vector3(0, 0, -1))
			m.athletes[5].spawn(-1.0, 8.0, Vector3(0, 0, -1))
			m.athletes[2].spawn(-10.0, 2.0, Vector3(0, 0, 1))
			if pc != null:
				pc.reset_behind(me)
			var dir := Vector3(0.55, 0, 0.83).normalized()
			_stage(m, views, ballv, pc, 1, 120, func(_i):
				me.intent.move = dir
				m.athletes[4].intent.move = (me.pos - m.athletes[4].pos).normalized() * 0.3
				m.athletes[5].intent.move = (me.pos - m.athletes[5].pos).normalized() * 0.3
				m.athletes[2].intent.move = Vector3(0, 0, 0.6), none)
			var f := me.facing
			var left := -me.right()
			out = {"focus": me.pos, "cam_pos": me.pos - f * 4.6 + left * 1.6 + Vector3.UP * 2.3,
					"cam_look": me.pos + f * 1.5 + Vector3.UP * 1.0,
					"note": "ball in the %s hand" % ("right" if me.ball_side > 0.0 else "left")}
		"spin":
			var me := m.athletes[2]
			var d := m.athletes[4]
			me.spawn(0.0, -10.0, Vector3(0, 0, 1))
			m.give_ball(me)
			_stage(m, views, ballv, pc, 2, 40, func(_i):
				me.intent.move = Vector3(0, 0, 1)
				me.intent.sprint = true, none)
			d.spawn(me.pos.x - 1.6, me.pos.z + 3.2, Vector3(0, 0, -1))
			var press := {"done": false}
			_stage(m, views, ballv, pc, 2, 40, func(i):
				me.intent.move = Vector3(0.7, 0, 0.7).normalized() if i > 0 else Vector3(0.7, 0, 0.7).normalized()
				me.intent.sprint = true
				me.intent.tackle = i == 0
				d.intent.move = (me.pos - d.pos).normalized() * 0.6,
				func(_i, _e): return me.state == Athlete.State.SPIN and absf(me.spin_angle()) >= PI * 0.7)
			var f := Vector3(0, 0, 1)
			out = {"focus": me.pos, "cam_pos": me.pos + Vector3(4.6, 2.2, 2.4), "cam_look": me.pos + Vector3(0, 0.8, 0.4),
					"note": "spin %.0f deg, ball now in the %s hand" % [rad_to_deg(absf(me.spin_angle())),
					"right" if me.ball_side > 0.0 else "left"]}
		"strip", "steal":
			# A teal medium carries across (+x): teal's right is +x, so the ball rides in its right hand, at +z.
			var c := m.athletes[4]
			var t := m.athletes[1] if shot == "strip" else m.athletes[2]
			c.spawn(-6.0, 0.0, Vector3(1, 0, 0))
			m.give_ball(c)
			_stage(m, views, ballv, pc, 4, 50, func(_i): c.intent.move = Vector3(1, 0, 0), none)
			var bp := m.held_ball(c)
			t.spawn(bp.x + 1.2, bp.z + 2.4, Vector3(0, 0, -1))
			var dir := Vector3(bp.x + c.vel.x * 0.15 - t.pos.x, 0, bp.z - t.pos.z).normalized()
			t.vel = dir * (8.0 if shot == "strip" else 6.0)
			t.facing = dir
			var box := {"at": -1}
			var want := "strip" if shot == "strip" else "steal"
			_stage(m, views, ballv, pc, 4, 60, func(i):
				c.intent.move = Vector3(1, 0, 0)
				t.intent.move = dir
				t.intent.tackle = i == 0,
				func(i, evs):
					for e in evs:
						if e.type == want and box.at < 0:
							box.at = i
					return box.at >= 0 and i >= box.at + (12 if shot == "strip" else 1))
			# From ahead of the carrier and off to the side the hit came from: the ball flies out across the frame.
			var mid := (c.pos + t.pos) * 0.5
			out = {"focus": mid, "cam_pos": mid + Vector3(6.4, 2.3, 2.6), "cam_look": mid + Vector3(-0.4, 0.9, -0.6),
					"note": "%s %s" % [shot, "happened" if box.at >= 0 else "DID NOT HAPPEN"]}
		"truck":
			var me := m.athletes[0]
			var l := m.athletes[5]
			me.spawn(0.0, -12.0, Vector3(0, 0, 1))
			m.give_ball(me)
			_stage(m, views, ballv, pc, 0, 30, func(_i): me.intent.move = Vector3(0, 0, 1), none)
			l.spawn(0.35, me.pos.z + 3.6, Vector3(0, 0, -1))
			var box := {"at": -1}
			_stage(m, views, ballv, pc, 0, 60, func(i):
				me.intent.move = Vector3(0, 0, 1)
				me.intent.tackle = i == 0,
				func(i, _evs):
					# The moment before contact: head down, the light square in his way.
					var gap := Vector2(l.pos.x - me.pos.x, l.pos.z - me.pos.z).length() - me.radius() - l.radius()
					if gap < 0.45 and box.at < 0:
						box.at = i
					return box.at >= 0)
			out = {"focus": me.pos, "cam_pos": me.pos + Vector3(-7.4, 2.0, 3.6), "cam_look": me.pos + Vector3(0, 1.0, 1.2),
					"note": "truck %s" % ("about to hit" if box.at >= 0 else "NEVER GOT THERE")}
		"dash":
			var me := m.athletes[1]
			me.spawn(0.0, -10.0, Vector3(0, 0, 1))
			m.give_ball(me)
			_stage(m, views, ballv, pc, 1, 40, func(_i):
				me.intent.move = Vector3(0, 0, 1)
				me.intent.sprint = true, none)
			_stage(m, views, ballv, pc, 1, 30, func(i):
				me.intent.move = Vector3(-0.6, 0, 0.8).normalized()
				me.intent.tackle = i == 0,
				func(i, _e): return i >= 8)
			out = {"focus": me.pos, "cam_pos": me.pos + Vector3(-5.0, 2.2, 3.0), "cam_look": me.pos + Vector3(0, 1.0, 0.5),
					"note": "dash, %.1f m/s" % Vector2(me.vel.x, me.vel.z).length()}
		"windmill":
			# The orange medium jumps for the +z hole 4.5 m out, presses throw just after take-off (a person's dunk
			# locks in), caught --after s into the windmill.
			var me := m.athletes[1]
			var c := Arena.hole_center(1)
			me.spawn(0.0, c.z - 26.5, Vector3(0, 0, 1))
			m.give_ball(me)
			var box := {"took": -1}
			_stage(m, views, ballv, pc, 1, 400, func(i):
				var to := Vector3(c.x - me.pos.x, 0, c.z - me.pos.z)
				me.intent.move = to.normalized()
				me.intent.aim = (c + Vector3(0, 2, 0) - me.pos).normalized()
				me.intent.sprint = me.grounded
				me.intent.jump = box.took < 0 and me.grounded and to.length() <= 4.5
				if me.intent.jump:
					box.took = i
				me.intent.shoot = box.took >= 0 and i == box.took + 2,
				func(_i, _e): return me.dunk_lock >= _after_s or me.state == Athlete.State.DUNK)
			out = {"focus": me.pos, "cam_pos": me.pos + Vector3(-6.0, 0.6, 1.5), "cam_look": me.pos + Vector3(0, 1.4, 0.6),
					"note": "windmill %.2f s in, %s" % [me.dunk_lock, "locked" if me.dunk_lock >= 0.0 else "NOT LOCKED"]}
		"lineup":
			var t0 := 0 if who < 3 else 3
			var me := m.athletes[who]
			for k in 3:
				m.athletes[t0 + k].spawn(-2.4 + 2.4 * k, 0.0, Vector3(0, 0, 1))
			m.give_ball(me)
			_stage(m, views, ballv, pc, who, 90, func(_i): pass, none)
			var mid := Vector3(0, 0, 0)
			out = {"focus": mid, "cam_pos": mid + Vector3(2.6, 1.7, 7.4), "cam_look": mid + Vector3(0, 1.05, 0),
					"note": "%s holds the ball (%s)" % [me.role, me.carry_now()]}
		"run":
			var t0 := 0 if who < 3 else 3
			for k in 3:
				m.athletes[t0 + k].spawn(-16.0 + 4.0 * k, 0.0, Vector3(1, 0, 0))
			_stage(m, views, ballv, pc, who, maxi(1, int(_after_s / DT)), func(_i):
				for k in 3:
					m.athletes[t0 + k].intent.move = Vector3(1, 0, 0), none)
			var mid := m.athletes[who].pos
			out = {"focus": mid, "cam_pos": mid + Vector3(0, 1.1, 10.5), "cam_look": mid + Vector3(0, 1.0, 0),
					"note": "running %.2f s, speeds %.1f %.1f %.1f" % [_after_s, m.athletes[t0].vel.length(),
					m.athletes[t0 + 1].vel.length(), m.athletes[t0 + 2].vel.length()]}
		"carry":
			# --who alone running across the camera (+x) with the ball, seen side on from its right (the ball's hand),
			# --after s after it sets off.
			var me := m.athletes[who]
			me.spawn(-14.0, 0.0, Vector3(1, 0, 0))
			m.give_ball(me)
			_stage(m, views, ballv, pc, who, maxi(1, int(_after_s / DT)), func(_i): me.intent.move = Vector3(1, 0, 0),
					none)
			var at := me.pos
			out = {"focus": at, "cam_pos": at + Vector3(0, 1.0, 5.2), "cam_look": at + Vector3(0, 0.95, 0),
					"note": "%s carrying (%s, %s hand) %.2f s, %.1f m/s, hand middle %.2f m from the ball centre" % [me.role,
					me.carry_now(), "right" if me.ball_side > 0.0 else "left", _after_s,
					Vector2(me.vel.x, me.vel.z).length(),
					views[who].hand_tip(views[who].holding_side()).distance_to(ballv.global_position)]}
		"hold":
			# --who alone with the ball in its --hand=right|left hand, --move=stand|run|sprint up the court (+z) for --after
			# s. --cam=close: --view=side (from the ball's side, default), front (three-quarter from in front on the ball's
			# side), back (low over the shoulder on the ball's side) or top; --cam=player: its own camera.
			var me := m.athletes[who]
			var side := -1.0 if _flags.get("hand", "right") == "left" else 1.0
			var move: String = _flags.get("move", "stand")
			me.spawn(0.0, -24.0, Vector3(0, 0, 1))
			m.give_ball(me)
			me.ball_side = side
			if pc != null:
				pc.reset_behind(me)
			_stage(m, views, ballv, pc, who, maxi(1, int(_after_s / DT)), func(_i):
				me.ball_side = side
				me.intent.move = Vector3.ZERO if move == "stand" else Vector3(0, 0, 1)
				me.intent.sprint = move == "sprint", none)
			var at := me.pos
			var f := me.facing
			var r := me.right() * side   # toward the ball's side
			var view: String = _flags.get("view", "side")
			var k := me.size
			var cp := at + (r * 4.2 + f * 0.3 + Vector3.UP * 1.3) * k
			var cl := at + (r * 0.35 + f * 0.2 + Vector3.UP * 1.0) * k
			match view:
				"front":
					cp = at + (f * 3.2 + r * 2.6 + Vector3.UP * 1.7) * k
				"back":
					cp = at + (-f * 2.6 + r * 1.6 + Vector3.UP * 2.0) * k
				"top":
					cp = at + (r * 1.8 + f * 0.4 + Vector3.UP * 4.2) * k
			var v := views[who]
			var hs := v.holding_side()
			out = {"focus": at, "cam_pos": cp, "cam_look": cl, "fov": 42.0,
					"note": "%s holding (%s) in the %s hand, %s %.2f s at %.1f m/s; drawn in the %s hand, its middle %.2f m from the ball centre" % [
					me.role, me.carry_now(), "right" if me.ball_side > 0.0 else "left", move, _after_s,
					Vector2(me.vel.x, me.vel.z).length(), "right" if hs > 0.0 else ("left" if hs < 0.0 else "NO"),
					v.hand_tip(hs if hs != 0.0 else side).distance_to(ballv.global_position)]}
		"blowup":
			# --who alone in the middle, blown apart by a big hit (flung toward +x) at the start; --after s later its
			# parts are in the air (Athlete.DOWN_TIME), flying home (GETUP_TIME after that) or back together.
			var me := m.athletes[who]
			me.spawn(0.0, 0.0, Vector3(0, 0, 1))
			_stage(m, views, ballv, pc, who, 20, func(_i): pass, none)
			me.knock_down(Vector3(1, 0, 0), Match.HARD_HIT)
			_stage(m, views, ballv, pc, who, maxi(1, int(_after_s / DT)), func(_i): pass, none)
			var v := views[who]
			var shown := 0
			for i in v.piece_count():
				if v.piece_node(i).is_visible_in_tree():
					shown += 1
			# In bits: between where it was hit and where it landed (the parts fly all round). Whole: on it, closer.
			var at := Vector3(me.pos.x * 0.5, 0, 0) if v.is_exploded() else Vector3(me.pos.x, 0, me.pos.z)
			var back := Vector3(0.6, 2.6, 8.5) if v.is_exploded() else Vector3(1.2, 1.4, 5.0)
			out = {"focus": at, "cam_pos": at + back, "cam_look": at + Vector3(0, 0.7 if v.is_exploded() else 0.9, 0),
					"note": "%s %.2f s after the hit: %s, skin %s, %d of %d parts showing" % [me.role, _after_s,
					Athlete.State.keys()[me.state], "showing" if v._skin != null and v._skin.is_visible_in_tree()
					else "hidden", shown, v.piece_count()]}
		"jumpball":
			out = _jump_ball_pose(m, views, ballv, pc)
		"defcall":
			out = _def_call_pose(m, views, ballv, pc)
		"chute", "inbound":
			out = _chute_pose(m, shot, views, ballv, pc)
		"block":
			var car := m.athletes[2]
			var bk := m.athletes[0]
			var df := m.athletes[who if who >= 3 else 4]
			# (A long run-up: the heavy needs about 2 s of it to come in at a pancake's speed, Match.PANCAKE_SPEED x pace.)
			car.spawn(-0.4, -25.0, Vector3(0, 0, 1))
			m.give_ball(car)
			bk.spawn(0.0, -20.5, Vector3(0, 0, 1))
			df.spawn(0.2, 2.0, Vector3(0, 0, -1))
			var box := {"at": -1, "pressed": false, "pancake": false}
			_stage(m, views, ballv, pc, bk.id, 240, func(i):
				car.intent.move = Vector3(0, 0, 1) if i > 70 else Vector3.ZERO   # (the light gets going quicker: it waits,
				car.intent.sprint = false                                         # so its blocker stays out in front)
				bk.intent.move = Vector3(0, 0, 1)
				bk.intent.sprint = true
				df.intent.move = Vector3(car.pos.x - df.pos.x, 0, car.pos.z - df.pos.z).normalized()
				df.intent.sprint = true
				var gap := Vector2(df.pos.x - bk.pos.x, df.pos.z - bk.pos.z).length() - bk.radius() - df.radius()
				bk.intent.tackle = not box.pressed and gap < 2.2
				if bk.intent.tackle:
					box.pressed = true,
				func(i, evs):
					for e in evs:
						if e.type in ["lead_block", "pancake"] and box.at < 0:
							box.at = i
							box.pancake = e.type == "pancake"
					return box.at >= 0 and i >= box.at + maxi(1, int(_after_s / DT)))
			var mid := (bk.pos + df.pos) * 0.5
			out = {"focus": mid, "cam_pos": mid + Vector3(6.2, 1.9, 1.2), "cam_look": mid + Vector3(0, 0.9, -0.6),
					"note": "%s on the %s %s, %.2f s in (lock %.2f s left, %s)" % [bk.role, df.role,
					("PANCAKE" if box.pancake else "BLOCK") if box.at >= 0 else "NEVER TOUCHED", _after_s, df.lock_t,
					Athlete.State.keys()[df.state]]}
		"sack":
			var c := m.athletes[4]
			var t := m.athletes[1]
			c.spawn(0.0, 6.0, Vector3(0, 0, -1))
			m.give_ball(c)
			_stage(m, views, ballv, pc, 4, 14, func(_i): c.intent.shoot = true, none)
			var bp := m.held_ball(c)
			var off := Vector3(bp.x - c.pos.x, 0, bp.z - c.pos.z).normalized()
			t.spawn(c.pos.x - off.x * 2.3, c.pos.z - off.z * 2.3, off)
			var dir := Vector3(bp.x - t.pos.x, 0, bp.z - t.pos.z).normalized()
			t.vel = dir * Athlete.SPRINT_SPEED
			t.facing = dir
			var box := {"at": -1}
			_stage(m, views, ballv, pc, 4, 90, func(i):
				c.intent.shoot = c.has_ball
				t.intent.move = dir
				t.intent.tackle = i == 0,
				func(i, evs):
					for e in evs:
						if e.type == "sack" and box.at < 0:
							box.at = i
					return box.at >= 0 and i >= box.at + maxi(1, int(_after_s / DT)))
			var mid := (c.pos + t.pos) * 0.5
			out = {"focus": mid, "cam_pos": mid + Vector3(-5.6, 2.0, -2.4), "cam_look": mid + Vector3(0.3, 1.2, 0.4),
					"note": "sack %s, %.2f s after: ball %.1f m up, the carrier %s (stagger %.2f s)" % [
					"happened" if box.at >= 0 else "DID NOT HAPPEN", _after_s, m.ball.pos.y,
					Athlete.State.keys()[c.state], c.stagger]}
	print("MELEE %s: %s" % [shot, out.get("note", "")])
	return out


## The jumpball shot (the header): staged to the moment before the contest; how it then goes is played out on a copy
## of the match's state afterwards (Match.jump_score) and said in the note.
func _jump_ball_pose(m: Match, views: Array[RobotView], ballv: BallView, pc: PlayerCam) -> Dictionary:
	m.jump_balls = true
	var by := m.athletes[2]
	by.spawn(0.6, -17.0, Vector3(0, 0, 1))
	var jumpers := {1: [Vector3(-0.55, 0, 0.2), 0.0], 4: [Vector3(0.5, 0, -0.25), 0.07], 5: [Vector3(0.25, 0, 1.25), -0.12]}
	for id in jumpers:
		var p: Vector3 = jumpers[id][0]
		m.athletes[id].spawn(p.x, p.z, Vector3(0, 0, -1) if m.athletes[id].team == 1 else Vector3(0, 0, 1))
	var b := m.ball
	b.holder = null
	b.tipoff = false
	b.kind = "pass"
	b.thrower = by
	b.pass_target = null
	b.at_hole = false
	b.flight = 0.0
	b.pos = Vector3(0.6, 3.0, -16.0)
	b.prev_pos = b.pos
	var meet := Vector3(0.0, 4.9, 0.0)
	var t := 1.5
	b.vel = Vector3((meet.x - b.pos.x) / t, (meet.y - b.pos.y + 0.5 * Ball.GRAVITY * t * t) / t, (meet.z - b.pos.z) / t)
	var due := func(r: Athlete) -> float:
		var jv := Athlete.JUMP_V * r.jump_mult
		var reach := r.pos.y + jv * jv / (2.0 * Athlete.GRAVITY) + r.height() + 0.3 + 0.8
		var disc := b.vel.y * b.vel.y + 2.0 * Ball.GRAVITY * (b.pos.y - reach)
		if disc < 0.0 or b.vel.y > 0.0 and b.pos.y < reach:
			return INF
		return maxf((b.vel.y + sqrt(disc)) / Ball.GRAVITY, 0.0) - jv / Athlete.GRAVITY
	_stage(m, views, ballv, pc, 1, 200, func(_i):
		for id in jumpers:
			var r: Athlete = m.athletes[id]
			r.intent.jump = r.grounded and r.air_time == 0.0 and due.call(r) <= float(jumpers[id][1]),
		func(_i, _e):
			var near := INF
			for id in jumpers:
				near = minf(near, m._dist_to_body(m.athletes[id], b.pos))
			return b.vel.y < 0.0 and near < Match.GRAB_REACH + 0.35)
	var lines := []
	for id in jumpers:
		var r: Athlete = m.athletes[id]
		lines.append("%s %s %s, %.2f m up" % [Match.team_name(r.team).to_lower(), r.role,
				"in the air" if not r.grounded else "on the ground", r.pos.y])
	# Then: on a few more ticks (the views stay as posed: that's the picture), who gets it.
	var bkeep := [b.pos, b.vel]
	var res := "nobody yet"
	for i in 30:
		for id in jumpers:
			m.athletes[id].intent.jump = false
		m.step(DT)
		var jb: Dictionary = {}
		for e in m.take_events():
			if e.type == "jump_ball":
				jb = e
		if not jb.is_empty():
			var sc := []
			for x in jb.scores:
				sc.append("%s %.0f" % [m.athletes[x.who].label if m.athletes[x.who].label != "" else str(x.who), x.score])
			res = "JUMP BALL %s (%s)" % ["tipped" if jb.tipped else "won by athlete %d" % jb.who, ", ".join(sc)]
			break
	var mid := Vector3(0.0, 0, 0.3)
	return {"focus": mid, "cam_pos": mid + Vector3(7.2, 1.6, 3.2), "cam_look": mid + Vector3(0, 3.4, 0),
			"note": "ball %.2f m up, coming down at %.1f m/s; %s. Next: %s" % [bkeep[0].y, -bkeep[1].y, "; ".join(lines), res]}


## The defcall shot (the header): orange's guard, a person, calls BLITZ (the 1 key: Match.DEF_CALLS) with teal's
## guard bringing the ball up, and orange's two bots (Bot, "defensive calls") play it for --after s.
func _def_call_pose(m: Match, views: Array[RobotView], ballv: BallView, pc: PlayerCam) -> Dictionary:
	var me := m.athletes[2]
	me.human = true
	me.spawn(4.0, -15.0, Vector3(0, 0, 1))
	var car := m.athletes[5]
	car.spawn(-1.0, -9.0, Vector3(0, 0, -1))
	m.give_ball(car)
	m.athletes[3].spawn(8.0, -24.0, Vector3(0, 0, -1))
	m.athletes[4].spawn(-10.0, -20.0, Vector3(0, 0, -1))
	m.athletes[0].spawn(1.0, -33.0, Vector3(0, 0, 1))
	m.athletes[1].spawn(9.0, -19.0, Vector3(0, 0, 1))
	var bots: Array[Bot] = [Bot.new(m.athletes[0], m, 1.0, 301), Bot.new(m.athletes[1], m, 1.0, 302)]
	for bt in bots:
		bt.playbook = false
	var flat := func(a: Vector3, b: Vector3) -> float: return Vector2(a.x - b.x, a.z - b.z).length()
	var start := [flat.call(m.athletes[0].pos, car.pos), flat.call(m.athletes[1].pos, car.pos)]
	var secs := _after_s
	var box := {"called": -1}
	_stage(m, views, ballv, pc, 0, maxi(1, int(secs / DT)), func(i):
		me.intent.clear()
		me.intent.def_calls = true
		me.intent.call = "lob" if i == 0 else ""
		for t in [3, 4, 5]:
			m.athletes[t].intent.clear()
		car.intent.move = Vector3(0.15, 0, -1).normalized()   # (bringing it up, not in a hurry)
		for bt in bots:
			bt.update(DT),
		func(i, evs):
			for e in evs:
				if e.type == "def_call" and box.called < 0:
					box.called = i
			return false)
	var mid := (m.athletes[0].pos + m.athletes[1].pos + car.pos) / 3.0
	return {"focus": mid, "cam_pos": mid + Vector3(13.0, 8.5, -6.0), "cam_look": mid + Vector3(0, 0.5, 0),
			"note": "%s at tick %d; %.2f s on: the Sentinel (%s) %.1f -> %.1f m from the carrier, %.1f m from its hole; the Vector (%s) %.1f -> %.1f m" % [
			("DEF " + String(m.defence[0]).to_upper()) if box.called >= 0 else "NO CALL", box.called, secs,
			bots[0].doing, start[0], flat.call(m.athletes[0].pos, car.pos), flat.call(m.athletes[0].pos, Arena.hole_center(-1)),
			bots[1].doing, start[1], flat.call(m.athletes[1].pos, car.pos)]}


## The inbound chute (see the top): orange scored at teal's end, nobody moved; the hatch opens and the ball comes up.
func _chute_pose(m: Match, shot: String, views: Array[RobotView], ballv: BallView, pc: PlayerCam) -> Dictionary:
	var at := m.chute_spot(1)   # teal defends +z
	var pk := m.athletes[4]     # teal's Vector takes it
	var pr := m.athletes[1]     # orange's Vector presses
	pk.spawn(at.x + 0.3, at.z + 1.1, Vector3(0, 0, -1))
	m.athletes[5].spawn(at.x + 7.0, at.z - 8.0, Vector3(0, 0, -1))
	m.athletes[3].spawn(at.x - 8.0, at.z - 4.0, Vector3(0, 0, -1))
	pr.spawn(at.x - 0.6, at.z - (Match.CHUTE_RING + pr.radius() + 0.3), Vector3(0, 0, 1))
	m.athletes[2].spawn(at.x + 4.0, at.z - 5.0, Vector3(0, 0, 1))
	m.athletes[0].spawn(at.x - 3.0, at.z - 14.0, Vector3(0, 0, 1))
	m.score = [2, 0]
	m.restart_team = 1
	m._chute_open()
	m.take_events()
	var box := {"pick": -1, "bounce": -1, "lunge": false}
	var secs := _after_s
	var settle := func(_i):
		for a in m.athletes:
			a.intent.clear()
	if shot == "chute":
		_stage(m, views, ballv, pc, 4, maxi(1, int(secs / DT)), settle, func(_i, _e): return false)
	else:
		# Up it comes; teal's Vector steps in and takes it, then runs it up the floor (-z) round the press; orange's
		# Vector comes at it and lunges (the shield turns it away).
		_stage(m, views, ballv, pc, 4, int((m.chute_rise + 2.0) / DT), func(i):
			for a in m.athletes:
				a.intent.clear()
			if m.ball.chute == "up" and not pk.has_ball:
				pk.intent.move = Vector3(at.x - pk.pos.x, 0, at.z - pk.pos.z).normalized()
			elif pk.has_ball:
				pk.intent.move = Vector3(0.35, 0, -1).normalized()
				var to := pk.pos - pr.pos
				pr.intent.move = Vector3(to.x, 0, to.z).normalized()
				pr.intent.sprint = true
				if not box.lunge and Vector2(to.x, to.z).length() < 2.4:
					pr.intent.tackle = true
					box.lunge = true,
			func(i, evs):
				for e in evs:
					if e.type == "inbound":
						box.pick = i
					if e.type == "shielded" and box.bounce < 0:
						box.bounce = i
				return box.pick >= 0 and i >= box.pick + int(secs / DT))
	var mid := (pk.pos + pr.pos) * 0.5 if shot == "inbound" else at
	var cam_off := Vector3(-7.5, 3.2, -5.5) if shot == "chute" else Vector3(7.0, 2.6, 2.0)   # (the press side on)
	return {"focus": mid, "cam_pos": mid + cam_off, "cam_look": mid + Vector3(0, 1.0, 0),
			"note": "%s: ball %s %.2f m up (chute %s, %.2f s), %s, Vector %.1f m from the hatch; the presser %.1f m off it%s" % [
			shot, m.ball.pos.snapped(Vector3.ONE * 0.01), m.ball.pos.y, m.ball.chute, m.ball.chute_t,
			("picked up at tick %d, invincible %.2f s more" % [box.pick, pk.inv_t]) if box.pick >= 0 else "not taken",
			Vector2(pk.pos.x - at.x, pk.pos.z - at.z).length(), Vector2(pk.pos.x - pr.pos.x, pk.pos.z - pr.pos.z).length(),
			(", its lunge came off the shield at tick %d" % box.bounce) if box.bounce >= 0 else ""]}


## The sandbox shot: the others off on the far deck, `who` with the ball `back` m from the hole, the camera's pitch
## picked so a full-power held throw drops in (the middle of the pitches that do), else flies furthest. Returns the arc.
func _sandbox_pose(m: Match, who: int, back: float, views: Array[RobotView], ballv: BallView, pc: PlayerCam,
		force_pitch: float) -> Dictionary:
	var me := m.athletes[who]
	var side := Match.attack_side(me.team)
	var c := Arena.hole_center(side)
	m.phase = Match.Phase.PLAY
	var bx := [-18.0, -14.0, 10.0, 14.0, 18.0]
	var k := 0
	for o in m.athletes:
		if o != me:
			o.spawn(bx[k], -side * (Arena.LIP_Z + 2.5), Vector3(0, 0, side))
			k += 1
	me.spawn(0.0, c.z - side * back, Vector3(0, 0, side))
	m.give_ball(me)
	for i in 30:
		m.step(DT)
		for j in views.size():
			views[j].sync(m.athletes[j], 1.0, DT)
		ballv.sync(m.ball, 1.0, DT)
	m.take_events()
	me.charge = me.power_time
	pc.reset_behind(me)
	var ins: Array[float] = []
	var far_p := PlayerCam.PITCH_START
	var far := -INF
	for i in 120:
		var p := lerpf(PlayerCam.PITCH_START, PlayerCam.PITCH_MAX, i / 119.0)
		Sandbox.look_at_hole(pc, me, p)
		var arc := Sandbox.arc_for(m, me)
		if arc.in:
			ins.append(p)
		if (arc.end as Vector3).z * side > far:
			far = (arc.end as Vector3).z * side
			far_p = p
	var pick: float = ins[ins.size() / 2] if not ins.is_empty() else far_p
	Sandbox.look_at_hole(pc, me, force_pitch if not is_nan(force_pitch) else pick)
	for j in views.size():
		views[j].sync(m.athletes[j], 1.0, DT)
	ballv.sync(m.ball, 1.0, DT)
	var arc := Sandbox.arc_for(m, me)
	print("SANDBOX %s %.1f m out, reach %.1f m: the arc %s (%d dots, ends %.1f m from the hole)" % [me.role, back,
			Sandbox.reach_of(m.arm_of(me), me.size), "goes IN" if arc.in else "falls short", arc.points.size(),
			Vector2((arc.end as Vector3).x - c.x, (arc.end as Vector3).z - c.z).length()])
	return arc


## The sandbox guides as plain meshes glTF can carry: the reach line and the arc's dots, glowing a little.
func _add_guides(world: Node3D, me: Athlete, arc: Dictionary, arm: float) -> void:
	var line := MeshInstance3D.new()
	line.name = "ReachLine"
	line.mesh = Sandbox.range_mesh(arm, me.size, Match.attack_side(me.team))
	line.mesh.surface_set_material(0, _glow(Sandbox.RANGE_COLOR))   # glTF carries surface materials, not overrides
	world.add_child(line)
	var dot := SphereMesh.new()
	dot.radius = Sandbox.ARC_DOT * 1.6
	dot.height = Sandbox.ARC_DOT * 3.2
	dot.radial_segments = 8
	dot.rings = 4
	var src := dot.get_mesh_arrays()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = arc.points
	for i in range(2, pts.size(), 2):
		for j in (src[Mesh.ARRAY_INDEX] as PackedInt32Array):
			st.set_normal(src[Mesh.ARRAY_NORMAL][j])
			st.add_vertex((src[Mesh.ARRAY_VERTEX][j] as Vector3) + (pts[i] as Vector3))
	var dots := MeshInstance3D.new()
	dots.name = "Arc"
	dots.mesh = st.commit()
	dots.mesh.surface_set_material(0, _glow(Sandbox.ARC_IN if arc.in else Sandbox.ARC_COLOR))
	world.add_child(dots)


func _glow(c: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = 1.5
	return mat


func _init() -> void:
	await process_frame
	var out := "user://shots"
	var flags := {"shot": "dunk", "seed": "3", "cam": "game", "after": "0.2", "who": "1"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var kv := a.substr(2).split("=", true, 1)
			flags[kv[0]] = kv[1]
		elif not a.begins_with("--"):
			out = a
	DirAccess.make_dir_recursive_absolute(out)
	_flags = flags
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var arena := ArenaView.new()
	world.add_child(arena)
	var cam := CameraRig.new()
	world.add_child(cam)
	var ballv := BallView.new()
	world.add_child(ballv)
	var m := Match.new(int(flags.seed))
	var bots: Array[Bot] = []
	for a in m.athletes:
		bots.append(Bot.new(a, m, 0.6, int(flags.seed)))
	var views: Array[RobotView] = []
	for a in m.athletes:
		var rv := RobotView.new()
		world.add_child(rv)
		rv.setup(a.role, a.team, "P1" if a.id == 1 else "")
		views.append(rv)
	var who := int(flags.who)
	var player: bool = flags.cam == "player"
	var pc: PlayerCam = null
	if player:
		pc = PlayerCam.new()
		pc.athlete_id = who
		root.add_child(pc)   # not under World: the export leaves it out
		pc.fit_aspect(16.0 / 9.0)
		pc.reset_behind(m.athletes[who])
	await process_frame
	var shot: String = flags.shot
	var after := float(flags.after)
	_after_s = after
	var rp: Replay = null
	var rp_goal := {}
	var rp_wait := -1
	var rp_n := 0
	if shot == "replay":
		rp = Replay.new()
		world.add_child(rp)
		rp.begin({1: "P1"})
	var found := -1.0
	var focus := Vector3.ZERO
	var ticks := 0
	var guide := {}
	var staged := {}
	if shot == "sandbox":
		guide = _sandbox_pose(m, who, float(flags.get("back", "22")), views, ballv, pc,
				deg_to_rad(float(flags.pitch)) if flags.has("pitch") else NAN)
		found = m.time
		focus = m.athletes[who].pos
	elif shot in MELEE_SHOTS:
		staged = _melee_pose(m, shot, views, ballv, pc, who)
		found = m.time
		focus = staged.focus
	elif shot in DRILL_SHOTS:
		staged = _drill_pose(m, shot, bots, views, ballv, pc, who, flags)
		if staged.is_empty():
			quit(1)
			return
		found = m.time
		focus = staged.focus
	while shot != "sandbox" and not shot in MELEE_SHOTS and not shot in DRILL_SHOTS and ticks < int(300.0 / DT):
		for b in bots:
			b.update(DT)
		m.step(DT)
		ticks += 1
		for i in views.size():
			views[i].sync(m.athletes[i], 1.0, DT)
		ballv.sync(m.ball, 1.0, DT)
		cam.follow(m.ball.pos, DT)
		if pc != null:
			pc.auto_look(m.athletes[who], DT)
			pc.follow(m.athletes[who], 1.0, DT)
		var evs := m.take_events()
		if rp != null:
			rp.record(m, evs, ballv.spin_quat())
			if rp_wait > 0:
				rp_wait -= 1
				if rp_wait == 0:
					found = m.time
					focus = m.ball.pos
					break
			for e in evs:
				if e.type == "goal" and rp_wait < 0 and found < 0.0 and (flags.get("kind", "any") in ["any", e.kind]):
					rp_n += 1
					if rp_n >= int(flags.get("goal", "1")):
						rp_goal = e
						rp_wait = ceili(Replay.DELAY / DT - 0.001)
			continue
		for e in evs:
			if e.type == "kickoff" and pc != null:
				pc.reset_behind(m.athletes[who])
			if shot == "tipoff" and e.type == "tipoff_drop" and found < 0.0:
				found = m.time
				focus = e.land
			if found < 0.0 and ((shot == "kickoff" and e.type == "kick_lineup") or (shot == "kick" and e.type == "kick")):
				found = m.time
				focus = Vector3(0, 0, Match.attack_side(e.team) * 13.0)
			if found >= 0.0:
				continue
			var hit: bool = e.type == "hit" and e.hard
			if player and e.get("who", -2) != who and e.get("by", -2) != who and e.get("on", -2) != who:
				continue
			if (shot == "dunk" and e.type == "dunk_start") or (shot == "hit" and hit and not e.get("slam", false)) \
					or (shot == "slam" and hit and e.get("slam", false)):
				found = m.time
				var actor: int = e.get("who", e.get("on", 0))
				focus = m.athletes[actor].pos
		if shot == "play" and m.time >= after:
			found = m.time
			focus = m.ball.pos
			break
		var me := m.athletes[who]
		if shot == "attack" and found < 0.0 and me.has_ball and m.phase == Match.Phase.PLAY \
				and Arena.hole_center(Match.attack_side(me.team)).distance_to(me.pos) < 18.0:
			found = m.time
			focus = me.pos
		if found >= 0.0 and m.time >= found + after:
			break
	if found < 0.0:
		print("SHOT none: no %s happened" % shot)
		quit(1)
		return
	var cam_pos := cam.global_position
	var cam_look := cam.focus
	var fov := cam.fov
	if rp != null:
		# The game hides the live robots and ball and plays the tape on the replay's own views and camera.
		for v in views:
			v.visible = false
		ballv.visible = false
		rp.start(rp_goal)
		var tau := float(flags.get("tau", "-2.2"))
		var n := 0
		while rp.tau() < tau - 1e-6 and not rp.over() and n < 60 * 30:
			rp.advance(DT)
			n += 1
		cam_pos = rp.cam.global_position
		cam_look = cam_pos - rp.cam.global_basis.z * 10.0
		fov = rp.cam.fov
		var g := rp_goal
		print("REPLAY of the %s by athlete %d (%s) at %.2f s: %.2f s from the ball going in, %.2fx, %.2f s into the replay, camera %s fov %.1f, %.1f m from the hole" % [
				g.kind, g.by, Match.team_name(g.team), float(rp.times().goal), rp.tau(), rp.speed(), n * DT, cam_pos.snapped(Vector3.ONE * 0.01),
				fov, cam_pos.distance_to(Arena.hole_center(Match.attack_side(g.team)))])
	elif pc != null:
		cam_pos = pc.global_position
		cam_look = cam_pos - pc.global_basis.z * 10.0   # the view; the aim is reticle_frac up the picture
		fov = pc.fov
	elif flags.cam == "close" and not staged.is_empty():
		cam_pos = staged.cam_pos
		cam_look = staged.cam_look
		fov = staged.get("fov", fov)
	elif flags.cam == "close" and (shot == "kickoff" or shot == "kick"):
		# High up the side glass behind the kicking team, looking over them down the receivers' half.
		var ks := signf(focus.z)
		cam_pos = Vector3(-19.0, 15.0, -ks * 12.0)
		cam_look = Vector3(2.0, 0.0 if shot == "kickoff" else 3.0, ks * 13.0)
		fov = 58.0
		print("KICKOFF %s: ball at %s (%s), kicking team %d, formations %s / %s" % [shot, m.ball.pos.snapped(Vector3.ONE * 0.01),
				m.ball.kick, m.ball.kick_team, m.kick_form(0), m.kick_form(1)])
	elif flags.cam == "close" and shot == "tipoff":
		# Low, out past the ring on the side, looking up at the middle of the drop.
		cam_pos = focus + Vector3(-13.0, 1.3, -4.0)
		cam_look = focus + Vector3(0, 6.5, 0)
		fov = 64.0
		print("TIPOFF ball at %s (%.1f m up), %s" % [m.ball.pos, m.ball.pos.y, "falling" if m.ball.tipoff else "touched"])
	elif flags.cam == "close":
		var sg := signf(focus.z) if absf(focus.z) > 1.0 else 1.0
		cam_pos = focus + Vector3(-11.0, 5.5, -sg * 7.0)
		cam_look = focus + Vector3(0, 1.5, 0)
	# glTF export writes a MultiMesh as one copy of its mesh at the origin (a stray box on the centre spot): bake any
	# MultiMesh's instances into one real mesh, with their colours (the arena has none now; this keeps a future one
	# right in the render, if it keeps its layout in "xforms" / "colors" metadata).
	for n in world.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		var mm := mmi.multimesh
		var src := mm.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
		var idxs: PackedInt32Array = src[Mesh.ARRAY_INDEX]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Headless the renderer is a dummy that hands back blank instances, so read the layout the arena kept.
		var xforms: Array = mmi.get_meta("xforms", [])
		var cols: Array = mmi.get_meta("colors", [])
		for i in xforms.size():
			var t: Transform3D = xforms[i]
			var c: Color = cols[i] if i < cols.size() else Color.WHITE
			for j in idxs:
				st.set_color(c)
				st.set_normal((t.basis * norms[j]).normalized())
				st.add_vertex(t * verts[j])
		if mmi.material_override:
			st.set_material(mmi.material_override)
		var baked := MeshInstance3D.new()
		baked.name = mmi.name + "_baked"
		baked.mesh = st.commit()
		baked.transform = mmi.transform
		mmi.get_parent().add_child(baked)
		mmi.get_parent().remove_child(mmi)
		mmi.free()
	_bake_skins(world)
	if shot == "sandbox":
		_add_guides(world, m.athletes[who], guide, m.arm_of(m.athletes[who]))
	if shot in DRILL_SHOTS:
		_add_drill_guides(world, m, m.athletes[who], staged.guide)
	# What glTF can't carry: drop decals, labels and particles from the export.
	for n in world.find_children("*", "", true, false):
		if n is Decal or n is Label3D or n is CPUParticles3D or n is GPUParticles3D:
			n.get_parent().remove_child(n)
			n.free()
	# Nodes placed in world space (top_level: a blown-apart robot's pieces, effect rings) would get their parent's
	# transform a second time in glTF, which has no such flag: hang them straight off the world root where they are.
	for n in world.find_children("*", "Node3D", true, false):
		var n3 := n as Node3D
		if n3.top_level and n3.get_parent() != world and n3.is_visible_in_tree():
			var g := n3.global_transform
			n3.get_parent().remove_child(n3)
			world.add_child(n3)
			n3.top_level = false
			n3.global_transform = g
	var env := ArenaView.shot_info(world)
	var lights := []
	for n in world.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		if not l.is_visible_in_tree():
			continue
		var d := {"pos": [l.global_position.x, l.global_position.y, l.global_position.z],
			"color": [l.light_color.r, l.light_color.g, l.light_color.b], "energy": l.light_energy}
		if l is DirectionalLight3D:
			var f := -l.global_basis.z
			d["type"] = "sun"
			d["dir"] = [f.x, f.y, f.z]
		elif l is SpotLight3D:
			var f := -l.global_basis.z
			d["type"] = "spot"
			d["dir"] = [f.x, f.y, f.z]
			d["range"] = (l as SpotLight3D).spot_range
			d["angle"] = (l as SpotLight3D).spot_angle
		else:
			d["type"] = "omni"
			d["range"] = (l as OmniLight3D).omni_range
		lights.append(d)
		l.get_parent().remove_child(l)
		l.free()
	var doc := GLTFDocument.new()
	doc.visibility_mode = GLTFDocument.VISIBILITY_MODE_EXCLUDE
	var state := GLTFState.new()
	var err := doc.append_from_scene(world, state)
	var name := "%s_%s" % [shot, flags.cam]
	if rp != null:
		name = "replay_%s" % flags.get("name", "t%+.1f" % float(flags.get("tau", "-2.2")))
	elif flags.has("name"):
		name = flags.name
	var path := out.path_join(name + ".glb")
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	var info := {"cam_pos": [cam_pos.x, cam_pos.y, cam_pos.z], "cam_look": [cam_look.x, cam_look.y, cam_look.z],
		"fov": fov, "lights": lights, "time": m.time, "score": m.score, "env": env}
	var aim := {}
	if pc != null:
		var me := m.athletes[who]
		me.intent.aim = pc.aim_dir()   # where its crosshair points (printed below, not drawn)
		me.intent.aim_from = cam_pos
		aim = m.aim_info(me)
		info["crosshair"] = [CrossHair.WHITE.r, CrossHair.WHITE.g, CrossHair.WHITE.b]
		info["crosshair_up"] = pc.reticle_frac()
	var f := FileAccess.open(out.path_join(name + ".json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()
	print("SHOT %s at %.2f s -> %s err=%d" % [shot, m.time, path, err])
	if pc != null:
		var a := m.athletes[who]
		print("PLAYER CAM athlete %d (%s %s): at %s looking %s, yaw %.0f pitch %.0f deg, fov %.1f, %.2f m from its head, boom %.1f/%.1f, crosshair %s" % [
				who, Match.team_name(a.team), a.role, cam_pos, pc.aim_dir(), rad_to_deg(pc.yaw), rad_to_deg(pc.pitch), fov,
				cam_pos.distance_to(pc.head_point(a)), pc.boom_out(), pc.boom_full(), str(aim)])
		print("  (the aim info is for judging the framing only: the game shows a plain crosshair)")
	quit()


## The robots' skins (meshes bent by a skeleton) as they're posed now, as plain meshes in world space: glTF would carry
## the skin in its rest pose, and headless there's no renderer to bake it, so each vertex is skinned here (its bones'
## poses x their bind poses, weighted).
func _bake_skins(world: Node3D) -> void:
	for n in world.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.skin == null or not mi.is_visible_in_tree():
			continue
		var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if skel == null:
			continue
		skel.force_update_all_bone_transforms()
		var mats: Array[Transform3D] = []
		for b in mi.skin.get_bind_count():
			var bone := mi.skin.get_bind_bone(b)
			if bone < 0:
				bone = skel.find_bone(mi.skin.get_bind_name(b))
			mats.append(skel.global_transform * skel.get_bone_global_pose(bone) * mi.skin.get_bind_pose(b))
		var out := ArrayMesh.new()
		for si in mi.mesh.get_surface_count():
			var arrs := mi.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL]
			var bones: PackedInt32Array = arrs[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrs[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / maxi(1, verts.size())
			var pv := PackedVector3Array()
			var pn := PackedVector3Array()
			pv.resize(verts.size())
			pn.resize(verts.size())
			for i in verts.size():
				var at := Vector3.ZERO
				var nn := Vector3.ZERO
				for w in per:
					var k := i * per + w
					var t := mats[bones[k]]
					at += (t * verts[i]) * weights[k]
					nn += (t.basis * norms[i]) * weights[k]
				pv[i] = at
				pn[i] = nn.normalized()
			var keep := []
			keep.resize(Mesh.ARRAY_MAX)
			keep[Mesh.ARRAY_VERTEX] = pv
			keep[Mesh.ARRAY_NORMAL] = pn
			keep[Mesh.ARRAY_TEX_UV] = arrs[Mesh.ARRAY_TEX_UV]
			keep[Mesh.ARRAY_INDEX] = arrs[Mesh.ARRAY_INDEX]
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, keep)
			out.surface_set_material(si, mi.material_override if mi.material_override else mi.mesh.surface_get_material(si))
		var baked := MeshInstance3D.new()
		baked.name = String(mi.name) + "_posed"
		baked.mesh = out
		world.add_child(baked)
		mi.visible = false



# --- the practice drills (scripts/drill.gd) ---

## A drill shot: the drill run by its bots with `who` as the person, scripted like tests/run_tests.gd's _drills, up to
## the moment the flags pick. Returns {focus, cam_pos, cam_look, guide}, or {} if the moment never came.
func _drill_pose(m: Match, shot: String, bots: Array[Bot], views: Array[RobotView], ballv: BallView, pc: PlayerCam,
		who: int, flags: Dictionary) -> Dictionary:
	var me := m.athletes[who]
	me.human = true
	m.phase = Match.Phase.PLAY
	var map := {}
	for b in bots:
		if b.me != me:
			map[b.me.id] = b
	var d := Drill.new(m, me, map, null)
	d.rim = flags.get("rim", "0") == "1"
	var at_s: String = flags.get("at", {"oop": "cut", "oopfin": "lob", "blockdrill": "stop"}[shot])
	var wave: String = flags.get("wave", "")
	d.start("block" if shot == "blockdrill" else "oop", {"oop": "throw", "oopfin": "finish"}.get(shot, ""))
	var after := _after_s
	var hole := Arena.hole_center(Match.attack_side(me.team))
	var st := {"down": false, "gone": false, "called": false, "mark": -1.0, "guide": {}, "tries": 0}
	var stop_at := -1.0
	for i in int(60.0 / DT):
		m.hold_clock()
		var t: float = d.rep.get("t", 0.0)
		me.intent.call = ""
		me.intent.shoot = false
		me.intent.tackle = false
		me.intent.move = Vector3.ZERO
		if shot == "oop":
			var c := d.partner
			_aim(me, c.center())
			if me.has_ball:
				var p: Dictionary = Bot.book(m).play[me.team]
				if not st.called and t > 0.5:
					me.intent.call = "lob"
					st.called = true
				if not st.down and not p.is_empty() and Bot._hole_d(c.pos, Match.attack_side(me.team)) < 14.0:
					st.down = true
				if st.down and me.intent.pass_time > 0.0 and me.charge > 0.1:
					st.gone = true
				me.intent.shoot = st.down and not st.gone
		elif shot == "oopfin":
			me.intent.call = "lob" if t > 0.3 and t < 0.35 else ""
			var to := Vector3(hole.x - me.pos.x, 0, hole.z - me.pos.z)
			if t > 0.5 and d.rep.get("state", "") != "wait":
				me.intent.move = to.normalized()
			me.intent.sprint = true
			_aim(me, hole + Vector3(0, 1, 0))
			me.intent.shoot = me.has_ball and m.can_dunk(me)
		else:
			var h := m.ball.holder
			if h != null and h.team != me.team and Bot._hole_d(h.pos, -Match.attack_side(me.team)) < 16.0:
				var to := Vector3(h.pos.x - me.pos.x, 0, h.pos.z - me.pos.z)
				me.intent.move = to.normalized()
				me.intent.sprint = true
				me.intent.tackle = to.length() < 2.2
		for b in bots:
			if b.me != me and d.runs(b.me):
				b.update(DT)
		d.before_step(DT)
		m.step(DT)
		for e in m.take_events():
			if e.type == "catch":
				e["air"] = not m.athletes[e.who].grounded
			d.on_event(e)
			if st.mark >= 0.0:
				continue
			if shot == "oop" and at_s == "cut" and e.type == "call_start" and int(e.team) == me.team:
				st.mark = m.time
			elif shot == "oop" and at_s == "catch" and e.type == "catch" and e.who == d.partner.id:
				st.mark = m.time
			elif shot == "oopfin" and at_s == "lob" and e.type == "pass" and e.who == d.partner.id and e.to == me.id:
				st.mark = m.time
			elif shot == "oopfin" and at_s == "catch" and e.type == "catch" and e.who == me.id:
				st.mark = m.time
		d.after_step(DT)
		if shot == "blockdrill" and st.mark < 0.0:
			if at_s == "start" and d.rep.get("wave", "") == (wave if wave != "" else "drive") and t < 0.05 and t > 0.0:
				st.mark = m.time
			elif at_s != "start" and int(d.tally.total.tries) > st.tries:
				st.tries = int(d.tally.total.tries)
				var last_made: bool = int(d.tally.b_streak) > 0
				if last_made and (wave == "" or d.rep.get("wave", "") == wave):
					st.mark = m.time
					stop_at = m.time
					print("DRILL stop: %s (%s) on the %s wave, level %d" % [d.word, d.rep.get("how", ""), d.rep.wave,
							d.tally.level])
		for j in views.size():
			views[j].sync(m.athletes[j], 1.0, DT)
		ballv.sync(m.ball, 1.0, DT)
		if pc != null:
			pc.auto_look(me, DT)
			pc.follow(me, 1.0, DT)
		var g := d.guide()
		if not (g.lob as Array).is_empty() or not (g.path as Array).is_empty():
			st.guide = g.duplicate()
		if st.mark >= 0.0 and m.time >= st.mark + after - 1e-6:
			break
	if st.mark < 0.0:
		print("SHOT none: the drill's %s moment never came (%s)" % [at_s, d.summary()])
		return {}
	var gd: Dictionary = d.guide().duplicate()
	if (gd.path as Array).is_empty() and (gd.lob as Array).is_empty() and shot != "blockdrill":
		gd = st.guide   # (the guides as last drawn: a flying ball keeps only its own)
	var focus := me.pos
	var cam_pos: Vector3
	var cam_look: Vector3
	var s := float(Match.attack_side(me.team))
	if shot == "blockdrill":
		var h := m.ball.holder
		var bp := m.ball.pos if h == null else h.pos
		focus = (me.pos + bp) * 0.5
		cam_pos = focus + Vector3(-12.0, 6.5, s * 6.0)
		cam_look = focus + Vector3(0, 1.2, 0)
	else:
		var f := d.partner if shot == "oop" else me
		var th := me if shot == "oop" else d.partner
		focus = (f.pos + th.pos) * 0.5
		var span := f.pos.distance_to(th.pos)
		cam_pos = focus + Vector3(-9.0 - span * 0.6, 5.0 + span * 0.15, -s * (3.0 + span * 0.3))
		cam_look = focus + Vector3(0, 2.5, 0)
	for a in m.athletes:
		print("  %d %s %s at %s%s%s" % [a.id, Match.team_name(a.team), a.role, a.pos.snapped(Vector3.ONE * 0.1),
				" benched" if a.benched else "", " DOWN" if a.is_down() else ""])
	print("DRILL %s at %s +%.2f s: %s; word '%s'; guides: %d path dots, %d lob dots, catch ring %s, reach ring %s" % [
			shot, at_s, after, d.summary(), d.word, (gd.path as Array).size(), (gd.lob as Array).size(),
			gd.at != Vector3.INF, gd.ring])
	return {"focus": focus, "cam_pos": cam_pos, "cam_look": cam_look, "guide": gd}


func _aim(a: Athlete, at: Vector3) -> void:
	var flat := Vector3(at.x - a.pos.x, 0, at.z - a.pos.z).normalized()
	var from := a.pos - flat * 6.0 + Vector3.UP * 2.5
	a.intent.aim = (at - from).normalized()
	a.intent.aim_from = from


## The drill's guides as plain meshes glTF can carry (Sandbox._draw_drill's): the cutter's path, the lob, its catch
## ring and the reach ring at the rim.
func _add_drill_guides(world: Node3D, m: Match, me: Athlete, gd: Dictionary) -> void:
	for pair in [["Cut", gd.get("path", []), Sandbox.DRILL_PATH, Sandbox.ARC_DOT * 1.3],
			["Lob", gd.get("lob", []), Sandbox.ARC_COLOR, Sandbox.ARC_DOT * 1.6]]:
		var pts: Array = pair[1]
		if pts.size() < 2:
			continue
		var dot := SphereMesh.new()
		dot.radius = pair[3]
		dot.height = pair[3] * 2.0
		dot.radial_segments = 8
		dot.rings = 4
		var src := dot.get_mesh_arrays()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(0, pts.size(), 2):
			for j in (src[Mesh.ARRAY_INDEX] as PackedInt32Array):
				st.set_normal(src[Mesh.ARRAY_NORMAL][j])
				st.add_vertex((src[Mesh.ARRAY_VERTEX][j] as Vector3) + (pts[i] as Vector3))
		var mi := MeshInstance3D.new()
		mi.name = pair[0]
		mi.mesh = st.commit()
		mi.mesh.surface_set_material(0, _glow(pair[2]))
		world.add_child(mi)
	var rings := []
	if gd.get("at", Vector3.INF) != Vector3.INF:
		rings.append(["Catch", gd.at, 0.75, 0.08, Sandbox.ARC_IN])
	if gd.get("ring", false):
		var c := Arena.hole_center(Match.attack_side(me.team))
		rings.append(["Reach", Vector3(c.x, Arena.HOLE_Y, c.z), Match.DUNK_REACH, 0.06, Sandbox.RANGE_COLOR])
	for r in rings:
		var t := TorusMesh.new()
		t.inner_radius = r[2] - r[3]
		t.outer_radius = r[2] + r[3]
		t.rings = 48
		t.ring_segments = 8
		var mi := MeshInstance3D.new()
		mi.name = r[0]
		var arr := t.get_mesh_arrays()
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		am.surface_set_material(0, _glow(r[4]))
		mi.mesh = am
		mi.position = r[1]
		world.add_child(mi)
