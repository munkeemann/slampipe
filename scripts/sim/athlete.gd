class_name Athlete
extends RefCounted
## One player: running on the halfpipe surface, flying, and the timed states (the melee moves, knocked down, getting
## up, dunking). Match decides contact, the ball and the rules.
##
## Melee (the tackle button): without the ball each class has a defensive move, with it an offensive one.
##   heavy:  TACKLE (an area tackle: hits everyone round him)        TRUCK: head down, a 5 m charge that bumps defenders aside
##   medium: SHOULDER (state TACKLE: the same lunge; bumps hard, and   DASH: a short burst, faster than a sprint
##           knocks the ball loose if it lands on the ball's side)
##   light:  SWIPE (a steal: takes the ball if it's in reach on the   SPIN: a 360 spin that swings the run round and puts
##           near side; a miss leaves the light off balance)                the ball in the other hand
## A carrier holds the ball in one hand (ball_side); Match moves it to the hand on the side the robot is cutting toward
## (judged by which way up or down the court it runs) after a second (a cross-over in front of the body), and the spin
## switches it at once.
##
## On the ground an athlete slides over Arena's surface: pos sits on the ground and vel lies along it (so running up
## a mound and off its lip needs no physics engine). In the air it is a point under gravity. pos is always the feet.

enum State { RUN, TACKLE, SPIN, DOWN, GETUP, DUNK, SWIPE, DASH, TRUCK, BLOCK }

const GRAVITY := 24.0
# The pace (12 Dec). The user: "The game feels a little slow. Let's keep everyone's ratios the same, but increase total
# speed ... I think we need more of a ramp between stand still and top speed." The baseline was the NBA's: at the combine
# a prospect sprints three-quarters of the court (22.9 m) from a standstill in about 3.2 s, and tracked players reach
# their top speed (7.6-9.2 m/s) about 2 s into a sprint. Every speed along the ground and every deceleration below is
# its old value (the game before 12 Dec: pace 1) x pace; the times of the moves whose ground is a design rule (the
# dash's 4.5 m, the truck's 5 m charge, the tackle's and the shoulder's reach, the swipe's step) are / pace: the same
# ground, sooner. The robots' own multipliers (ROLES) are the ratios and stay. Up and down stays: GRAVITY, JUMP_V,
# JET_UP, the hole's height. set_pace sets the lot for a match (Match.speed_scale and the rest, from the Developer
# settings): read them like constants. Off the ground the old pace goes on (see AIR_ACCEL), so jumps, launches off
# the lip and dunks reach as far as they did.
# At PACE 1.45 with RAMP_TIME 1.75 the medium sprints the 66.4 m between the mounds' feet from a standstill in 4.7 s
# (6.05 s before), the heavy in 5.8 (7.4), the light in 3.85 (4.9) (tools/pace_check.gd).
const PACE := 1.45
const PACED := {                # x pace (m/s, m/s/s, rad/s)
	"RUN_SPEED": 8.0, "SPRINT_SPEED": 11.5, "BRAKE": 22.0, "GRIP": 34.0,
	"TACKLE_SPEED": 15.5, "TACKLE_AIR_SPEED": 11.0, "TACKLE_LUNGE": 3.0, "TACKLE_MIN": 6.5,
	"SHOULDER_LUNGE": 5.5, "SHOULDER_SPEED": 17.0, "SWIPE_KICK": 2.5, "SWIPE_MIN": 3.0, "SWIPE_MAX": 13.0,
	"SPIN_OUT": 6.5, "SPIN_MIN": 3.0, "DASH_SPEED": 18.0, "DASH_TURN": 0.7, "TRUCK_SPEED": 8.6, "TRUCK_TURN": 1.05,
	"BOOST_SPEED": 15.5, "BLOCK_KICK": 3.0, "BLOCK_MIN": 4.0, "BLOCK_MAX": 12.0,
}
const QUICKER := {              # / pace (s): the same ground covered sooner
	"TACKLE_TIME": 0.28, "SHOULDER_TIME": 0.42, "SWIPE_TIME": 0.2, "DASH_TIME": 0.25, "TRUCK_TIME": 0.6,
	"BLOCK_TIME": 0.3,
}
static var pace := PACE
static var RUN_SPEED: float
static var SPRINT_SPEED: float
# Momentum: weight sets how quickly a robot gets going (ACCEL), stops (BRAKE) and kills its sideways speed when it
# changes direction (GRIP). Each is scaled per class (ROLES accel, brake, grip). BRAKE and GRIP go with the pace, so a
# stop or a cut takes as long as it did (a heavy about a second to stop, and runs wide round a corner; a light cuts
# nearly square).
# ACCEL is the push at a standstill (x accel), and it falls off as the robot nears its top speed: the ramp. Any speed v
# below the top (legs_top: the sprint's, the boost's) builds at ACCEL x accel x (1 - v / top), never less than
# RAMP_FLOOR of the push, so the last tenth comes at a steady push and it gets there: 90% of the top in RAMP_TIME for
# the medium (set_pace makes ACCEL so), its whole top 1 / ln 10 of that later; the heavy and the light push in the same
# ratios as before (ROLES accel), so they get going in the same ratios too: 0.72 : 0.55 : 0.47 s to the top before,
# 2.3 : 1.75 : 1.5 s to 90% now. The first step pushes about as hard as it always did (the medium 22 m/s/s, 21
# before). With the ramp off (accel_curve) it's the old even push, ACCEL_FLAT x pace, to the top in half a second.
const RAMP_TIME := 1.75
const RAMP_FLOOR := 0.1
const ACCEL_FLAT := 26.0
static var ramp_time := RAMP_TIME
static var accel_curve := true
static var ACCEL: float
static var BRAKE: float
static var GRIP: float
const STICK_MIN := 0.2          # a stick (Intent.move) pushed this far has a way (Match.stick_dir); less is the middle
const STICK_EASE := 0.15        # a push this much less firm than the one remembered doesn't replace it (note_stick)
const RAMP_GRAVITY := 0.5      # share of gravity felt along a ramp while riding it (grippy boots)
# No grip near the top of a mound: from GRIP_FADE (45 degrees) the boots lose hold, and past NO_GRIP (57) you can't
# push, brake or turn at all - you only get up there on the speed you brought, then slide back. Walking up slowly you
# stall well short of the lip (a heavy about 0.75 m below it, a light 0.2 m); a heavy carrying the ball at full tilt
# only just gets off the lip (0.6 m over it), a light flies 2 m above it.
# The mounds play as they did before the pace went up (mound_fix 1): on a mound every push along the ground (the climb,
# braking, grip, the downhill pull) is the old one x pace squared, the old even push (ACCEL_FLAT) up it, so a robot
# runs the same path up it as before, pace times quicker; and leaving the ground (off the lip, a jump) it keeps
# 1 / pace of its speed (air_div), so it flies as before. The climb's push fades in over the mound's foot (up to
# MOUND_BLEND of steepness), so running across the foot doesn't get a robot going quicker. mound_fix 0: no help, the
# faster robots fly higher.
const GRIP_FADE := 0.707
const NO_GRIP := 0.839
const MOUND_BLEND := 0.25
static var mound_fix := 1.0
# Off the ground the game goes at the old pace: a jump, a launch off the lip or a drop off the deck keeps 1 / air_div()
# of the speed it had (pace, to the power mound_fix), and the air's steering (AIR_ACCEL, up to air_top()) is the old one,
# so a jump is as long and a dunk reaches as far as before from the same run-up (tools/dunk_reach.gd). Landing on a
# mound it's pace times quicker again (the old game there, quicker); landing on the flat it builds its speed back up
# along the ground (a jump at a sprint costs the robot its run).
const AIR_ACCEL := 7.0
const JUMP_V := 8.5
static var TACKLE_SPEED: float
static var TACKLE_AIR_SPEED: float
# A tackle lunges on top of the run-up: the speed you were already carrying its way, plus TACKLE_LUNGE, between
# TACKLE_MIN (from a standstill) and TACKLE_SPEED. Standing tackles bump; sprinting ones flatten.
static var TACKLE_LUNGE: float
static var TACKLE_MIN: float
static var TACKLE_TIME: float
# The medium's shoulder lunges further: a bigger, faster kick for longer, so thrown from 4 m behind a carrier running
# flat out (about 10 m/s, x pace) it still gets there (the tackle's lunge ran out short of them from 3 m).
static var SHOULDER_LUNGE: float
static var SHOULDER_TIME: float
static var SHOULDER_SPEED: float
const TACKLE_COOLDOWN := 1.3
const MISS_RECOVER := 0.45     # sluggish after a whiffed tackle
# The light's swipe: a quick reach at the ball with a small step on top of the run-up. Its reach is Match.SWIPE_REACH.
static var SWIPE_TIME: float
static var SWIPE_KICK: float
static var SWIPE_MIN: float
static var SWIPE_MAX: float
const SWIPE_COOLDOWN := 1.0
const SWIPE_MISS := 0.5        # off balance after a whiff (a swipe at nothing, or at the body side)
# The light's spin: a 360 away from its ball hand (ball in the right hand: it spins to its left, counter-clockwise seen
# from above), a change of direction like a real one: it plants (slows to SPIN_PLANT of its speed), turns its run
# that way, up to SPIN_SWING toward the stick (SPIN_DEFAULT when the stick points the other way or nowhere), and
# bursts out the new way faster than it came in (SPIN_BURST, at least SPIN_OUT). Its time is a whole turn of the
# body (and the moment it leaves open), not a distance: it stays, and the spin carries pace times further.
const SPIN_TIME := 0.35
const SPIN_SWING := 2.356      # 135 degrees
const SPIN_DEFAULT := 1.047    # 60 degrees
const SPIN_PLANT := 0.5
const SPIN_BURST := 1.12
static var SPIN_OUT: float     # m/s out of a spin from a standstill
static var SPIN_MIN: float     # and the slowest it ever goes through one
const SPIN_COOLDOWN := 1.3
# The medium's dash: a short burst along the stick, faster than a sprint, nearly straight.
static var DASH_TIME: float
static var DASH_SPEED: float   # x DASH_TIME = 4.5 m
static var DASH_TURN: float    # rad/s (about 40 degrees a second at pace 1) of steering during it: 10 degrees in all
const DASH_COOLDOWN := 1.5
# The heavy's truck: head down, a charge of about 5 m that turns slowly; the ball can't be stripped from him.
static var TRUCK_TIME: float
static var TRUCK_SPEED: float  # (his sprint is 9.4, 8.0 carrying, at pace 1) x TRUCK_TIME = 5.2 m
static var TRUCK_TURN: float   # rad/s: 60 degrees a second at pace 1, 36 degrees in all
const TRUCK_COOLDOWN := 2.0
const TRUCK_SLOW := 0.9        # speed kept through each defender he runs into
# A lead block (Match.lead_blocks: the melee button without the ball while your team has it, state BLOCK): a short
# lunge on top of the run-up; touching an opponent ties the two together (lock_t, Match._lead_blocks). A miss leaves
# you a little off balance. Like the swipe, its speeds go with the pace (PACED) and its time is QUICKER.
static var BLOCK_TIME: float
static var BLOCK_KICK: float
static var BLOCK_MIN: float
static var BLOCK_MAX: float
const BLOCK_COOLDOWN := 1.3
const BLOCK_MISS := 0.35
const BURST_ACCEL := 2.0      # a pick-six burst (Match.pick_burst) speeds up acceleration this x its top-speed gain
# The ball hand.
const HAND_SIDE := 0.45        # x size: how far to the side of the body the carried ball sits
const HAND_FWD := 0.3         # x size: and how far in front
const HAND_UP := 1.15          # x size: at hand height (a throw leaves from here, centred: throw_point())
## How each robot is DRAWN carrying the ball (carry_point; the sim's ball stays at hand(), the same for all, so the
## steal and strip rules are untouched): (side, forward, up), x size, from its feet. "tuck": a running back, the ball
## tight against the ribs (both hands over it in front of the chest in a TRUCK: "cover"); "cradle": the same carry,
## looser and further from the body; "palm": out at the hip, the hand on top, a basketball palmed. It shows how hard
## each is to rob (Match: TUCKED, HOLDS_ON, the paint).
const CARRY := {"tuck": Vector3(0.72, 0.22, 1.1), "cover": Vector3(0.14, 0.8, 0.98), "cradle": Vector3(0.64, 0.46, 1.15),
		"palm": Vector3(0.84, 0.3, 0.88)}
const WINDMILL_TIME := 0.45    # a locked-in dunk's windmill, carry to cocked over the head (drawn: windmill_point)
const SWAP_TIME := 0.2         # a cross-over: the ball moves across in front of the body
const WIND_TIME := 0.12        # winding up a throw brings the ball to the throwing position in this long
const DOWN_TIME := 0.9         # in bits after a big hit
const GETUP_TIME := 0.45       # flying back together
const GETUP_SHIELD := 0.6      # can't be flattened again straight after standing up
const STAMINA_DRAIN := 0.32
const STAMINA_REGEN := 0.22
const CARRY_SPEED := 0.85       # the ball slows you: it flies faster than anyone can carry it
const CARRY_DRAIN := 1.4        # and sprinting with it tires you sooner
const CHARGE_MAX := 1.4        # a bot's throw held this long goes anyway
const POWER_TIME := 0.75       # a person's throw: holding shoot this long is full power; held on, the power falls back
							   # at the same rate, and at the bottom (FAKE_TIME) the wind-up is called off: a fake
const FAKE_TIME := 2.0 * POWER_TIME
static var BOOST_SPEED: float
const BOOST_TIME := 1.6        # an ability's time, not a distance: stays, and the boost carries pace times further
const JET_UP := 10.0
const JET_FORWARD := 4.0       # in the air, so at the old pace

## Robot types, as the user sees them (basketball): the heavy is the centre (Shaq: owns the paint at both ends), the
## medium the star wing (Kobe / LeBron: the slasher and dunker, too fast for bigs, too big for guards), the light the
## point guard (Iverson: speed, handles, quick hands; attacking the rim is a prayer). Each has its own build and one
## active ability (Intent.ability):
##   crusher: heavy, hits hardest, hardest to flatten. SLAM: ground pound that blows apart opponents close by.
##   dasher:  medium, jumps highest. JET: a thrust in mid-air (once per jump), up and forward: hang time at the rim.
##   hopper:  light, fastest. BOOST: rockets for a moment (faster, quicker to turn): the open court.
## (11 Dec: the user swapped the leap and the rockets between the medium and the light.)
## defence / offence: the melee button's move without / with the ball (see the top).
const ROLES := {
	"crusher": {"size": 1.2, "speed": 0.82, "sprint": 1.0, "accel": 0.5, "brake": 0.42, "grip": 0.45, "turn": 8.0,
			"power": 1.6, "jump": 0.9, "stamina": 1.0, "anchor": true, "tuck": 0.15, "carry": "tuck",
			"arm": 18.0, "aoe": true, "ability": "slam", "cooldown": 12.0, "defence": "tackle", "offence": "truck"},
	"dasher": {"size": 1.0, "speed": 1.0, "sprint": 1.0, "accel": 0.8, "brake": 0.75, "grip": 0.75, "turn": 12.0,
			"power": 1.0, "jump": 1.15, "stamina": 1.0,
			"arm": 23.0, "aoe": false, "tuck": 0.45, "carry": "cradle", "ability": "jet", "cooldown": 3.0, "defence": "shoulder", "offence": "dash"},
	"hopper": {"size": 0.85, "speed": 1.12, "sprint": 1.1, "accel": 1.15, "brake": 1.25, "grip": 1.2, "turn": 16.0,
			"power": 0.65, "jump": 1.0, "stamina": 1.7, "release": 0.55, "pass": 1.3, "tuck": 0.0, "carry": "palm",
			"arm": 20.0, "aoe": false, "ability": "boost", "cooldown": 7.0, "defence": "swipe", "offence": "spin"},
}

var id := 0
var team := 0
var label := ""
var role := "dasher"
var ability := "boost"
var ability_cooldown := 7.0
var size := 1.0
var speed_mult := 1.0
var accel_mult := 1.0
var brake_mult := 1.0
var grip_mult := 1.0
var turn_rate := 14.0
var sprint_mult := 1.0             # extra on top of speed_mult when sprinting (the light's legs)
var stamina_mult := 1.0            # how long a full tank of sprint lasts, x STAMINA_DRAIN's (the light's lungs)
var arm := 23.0                    # fastest throw, m/s: how far you can throw (the medium's arm)
var aoe_tackle := false            # tackles hit everyone round you at once (the heavy's shoulders)
var anchor := false                # owns the paint (the heavy): see Match.anchored
var carry := "cradle"              # how it carries the ball (CARRY)
var dunk_lock := -1.0              # a person's dunk locked in mid-air (Match.dunk_path): seconds since; -1 when not
var tuck := 0.0                    # how well it keeps the ball from a smaller robot's swipe (see Match.TUCKED)
var power_time := POWER_TIME       # a person's throw reaches full power in this long (the light's quick release)
var pass_pace := 1.0               # passes fly this much faster (the light's quick passes: flatter, sooner there)
var defence := "shoulder"          # the melee move without the ball: tackle / shoulder / swipe
var offence := "dash"              # and with it: truck / dash / spin
var power := 1.0
var jump_mult := 1.0
var human := false
var intent := Intent.new()

var grounded := true
var pos := Vector3.ZERO
var prev_pos := Vector3.ZERO
var vel := Vector3.ZERO
var facing := Vector3(0, 0, 1)     # horizontal heading
var up := Vector3.UP               # body up: the surface normal on the ground, easing to world up in the air

var state := State.RUN
var timer := 0.0
var tackle_cd := 0.0
var grab_cd := 0.0
var shield := 0.0
var stagger := 0.0
var stamina := 1.0
var winded := false
var has_ball := false
var charge := -1.0                 # seconds a throw has been held; -1 when not charging (a person's power: Match.throw_power)
var throw_pass := false            # a person's wind-up is a directional pass (Intent.dir_pass, off the hoop when pressed)
# A person's stick, remembered for directional passing (Intent.dir_pass; note_stick, Match.pass_stick): the firmest
# push of the last moment, so a stick let go with the throw (back in the middle, or springing past it) still counts.
var stick_way := Vector3.ZERO      # which way it was pushed (flat, unit, world: Intent.move's way) ...
var stick_firm := 0.0              # ... how far (0..1) ...
var stick_age := 9.0               # ... and how long ago (s; stops counting at 9)
var benched := false               # practice (Sandbox) keeps this robot out of play: never a directional pass's mark
var air_time := 0.0
var dunk_side := 0
var dunk_t := 0.0
var dunk_from := Vector3.ZERO
var tackle_dir := Vector3.ZERO
var hit_someone := false
var ability_cd := 0.0              # seconds until the ability can be used again
var ability_t := 0.0               # seconds the ability's effect has left (boost; slam/jet flash for the view)
var jet_used := false              # jet (the medium's): spent until the next landing
var shoot_was := false             # shoot was held last tick (a person's throw goes on the press)
var rim_t := 0.0                  # sliding round the hole's rim: grip doesn't cancel it
var call_t := 0.0                 # a person calling for the ball: teammates pass to them while this runs
var play_call := ""                # the set play this person called last (Match: intent.call, when it counted) ...
var play_calls := 0                # ... and how many they've called: the playbook (Bot.book) answers each new one
var boost_dir := Vector3.ZERO      # a person's boost keeps going this way while the stick is let go
var ball_side := 1.0               # the hand the ball is in: +1 right, -1 left
var hand_t := 0.0                  # how long the wanted hand (Match.wanted_hand) has differed from ball_side
var swap_t := 0.0                  # a cross-over: seconds left of the ball moving across into ball_side's hand
var move_dir := Vector3.ZERO       # spin, dash, truck: the way the move carries you (flat, unit)
var move_goal := Vector3.ZERO      # spin: the way the run swings round to
var move_speed := 0.0              # spin, dash, truck: how fast
var move_from := 0.0               # dash: the speed before it (it hands back no more than this, or a sprint)
var spin_side := 1.0               # spin: +1 turns counter-clockwise seen from above (to its left: the ball was right)
var spin_in := 0.0                 # spin: the speed it came in at
var spin_out := 0.0                # and goes out at
var truck_hits: Array[int] = []    # truck: who it has run into already
var whiffed := false               # a swipe just ran out with nothing (Match reads and clears it)
# Contact rules (Match: sacks, lead blocks, pick-six bursts; off, these stay at rest).
var lock_t := 0.0                  # s left tied up in a lead block (both robots of the pair; Match runs it)
var lock_with := -1                # who with (athlete id), -1 when not
var lock_lead := false             # the blocker of the pair (the other is the defender he tied up)
var burst_t := 0.0                 # s left of a pick-six burst (an interception): top speed x burst_k
var burst_k := 1.0
var inv_t := 0.0                   # s left invincible: picked the ball up out of the inbound chute (Match.inv_time)
var inv_max := 0.0                 # how long that was in all (the view's shield fades over it)
var in_ring := false               # the inbounding team, inside the open chute's ring: can't be hit, can't hit (Match)


## The pace for a match (Match.speed_scale, accel_ramp, accel_curve, mound_fix: the Developer settings; every new
## Match starts at the defaults): every PACED number x p, every QUICKER time / p, and ACCEL for the ramp (RAMP_TIME).
static func set_pace(p: float = PACE, ramp: float = RAMP_TIME, curve: bool = true, fix: float = 1.0) -> void:
	pace = maxf(p, 0.1)
	ramp_time = maxf(ramp, 0.05)
	accel_curve = curve
	mound_fix = clampf(fix, 0.0, 1.0)
	var me: Object = Athlete   # the script: its static variables by name
	for k in PACED:
		me.set(k, PACED[k] * pace)
	for k in QUICKER:
		me.set(k, QUICKER[k] / pace)
	# The medium gets to 90% of its sprint in ramp_time: from a standstill v = top (1 - e^(-kt)) with k = push / top.
	var med: Dictionary = ROLES.dasher
	ACCEL = log(10.0) * SPRINT_SPEED * med.sprint * med.speed / (ramp_time * med.accel) if curve else ACCEL_FLAT * pace


static func _static_init() -> void:
	set_pace()


## Leaving the ground a robot keeps 1 / this of its speed: the old pace goes on in the air (see AIR_ACCEL).
static func air_div() -> float:
	return pow(pace, mound_fix)


## How fast a sprint from v0 along the flat goes on: [seconds, metres] when it has run d metres or for t seconds,
## whichever comes first, pushing at `push` (ACCEL x accel) up the ramp toward `top` (the legs' top), no faster than
## `cap` (what it's asking for), as _move_ground does it, in ticks of 1/60 s.
static func sprint_run(push: float, top: float, v0: float, d: float, t: float, cap: float = INF) -> Vector2:
	var dt := 1.0 / 60.0
	var lim := minf(top, cap)
	var v := minf(v0, lim)
	var x := 0.0
	var s := 0.0
	while x < d and s < t - 0.0001:
		var a := push * (maxf(1.0 - v / top, RAMP_FLOOR) if accel_curve else 1.0)
		v = minf(v + a * dt, lim)
		x += v * dt
		s += dt
	return Vector2(s, x)


## How far a robot of this role sprints from a standstill in t seconds, fresh and without the ball (the tip-off ring).
static func sprint_dist(r: String, t: float) -> float:
	var d: Dictionary = ROLES[r]
	return sprint_run(ACCEL * d.accel, SPRINT_SPEED * d.sprint * d.speed, 0.0, INF, t).y


func set_role(r: String) -> void:
	role = r
	var d: Dictionary = ROLES[r]
	size = d.size
	speed_mult = d.speed
	accel_mult = d.accel
	brake_mult = d.brake
	grip_mult = d.grip
	turn_rate = d.turn
	sprint_mult = d.sprint
	stamina_mult = d.stamina
	arm = d.arm
	aoe_tackle = d.aoe
	anchor = d.get("anchor", false)
	power_time = d.get("release", POWER_TIME)
	tuck = d.get("tuck", 0.0)
	carry = d.get("carry", "cradle")
	pass_pace = d.get("pass", 1.0)
	defence = d.defence
	offence = d.offence
	power = d.power
	jump_mult = d.jump
	ability = d.ability
	ability_cooldown = d.cooldown


func spawn(at_x: float, at_z: float, face: Vector3) -> void:
	grounded = true
	pos = Arena.ground_point(at_x, at_z)
	prev_pos = pos
	vel = Vector3.ZERO
	facing = face
	up = Arena.ground_normal(at_x, at_z)
	state = State.RUN
	timer = 0.0
	tackle_cd = 0.0
	grab_cd = 0.0
	shield = 0.0
	stagger = 0.0
	stamina = 1.0
	winded = false
	has_ball = false
	charge = -1.0
	air_time = 0.0
	ball_side = 1.0
	hand_t = 0.0
	swap_t = 0.0
	whiffed = false
	lock_t = 0.0
	lock_with = -1
	lock_lead = false
	burst_t = 0.0
	inv_t = 0.0
	inv_max = 0.0
	in_ring = false


func radius() -> float:
	return 0.45 * size


func height() -> float:
	return 1.9 * size


func center() -> Vector3:
	return pos + up * (0.95 * size)


## The body's forward, along the surface it stands on.
func _fwd() -> Vector3:
	var fwd := (facing - up * facing.dot(up)).normalized()
	if fwd.length_squared() < 0.01:
		fwd = facing
	return fwd


## The body's right, along the surface (a robot facing +z has its right at -x).
func right() -> Vector3:
	var r := _fwd().cross(up)
	return r.normalized() if r.length_squared() > 1e-6 else Vector3(-facing.z, 0, facing.x)


## Where a carried ball sits: in the hand on ball_side's side, a little in front. During a cross-over it swings
## across in front of the body, out a little and down.
func hand() -> Vector3:
	return _hand_at(Vector3(HAND_SIDE, HAND_FWD, HAND_UP))


## Where the views draw the carried ball (CARRY, by how this robot carries it); while winding up, dunking or without the
## ball, where the sim has it.
func carry_point() -> Vector3:
	if not has_ball or charge >= 0.0 or state == State.DUNK:
		return ball_point()
	if dunk_lock >= 0.0:
		return windmill_point()
	return _hand_at(CARRY[carry_now()])


## A locked-in dunk's windmill, drawn: the ball swings from the carry down, back and up over the top on a straight arm
## (WINDMILL_TIME), then waits cocked over the head (where the dunk takes it from) until the dunk starts.
func windmill_point() -> Vector3:
	var s := ball_side if ball_side != 0.0 else 1.0
	var u := up.normalized() if up.length_squared() > 0.0001 else Vector3.UP
	var f := clampf(dunk_lock / WINDMILL_TIME, 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f)
	var th := lerpf(0.5, -PI - 0.6, f)   # 0 straight down from the shoulder, - round the back
	var shoulder := pos + u * (1.45 * size) + right() * (0.5 * s * size)
	return shoulder + (-u * cos(th) + _fwd() * sin(th)) * (0.72 * size)


## The carrying hand, c = (side, forward, up) x size from the feet, with the cross-over and the spin.
func _hand_at(c: Vector3) -> Vector3:
	var s := ball_side
	var k := 0.0
	if swap_t > 0.0:
		var f := 1.0 - swap_t / SWAP_TIME
		s = lerpf(-ball_side, ball_side, f * f * (3.0 - 2.0 * f))
		k = sin(PI * f)
	var off := up * ((c.z - 0.12 * k) * size) + _fwd() * ((c.y + 0.25 * k) * size) + right() * (c.x * s * size)
	if state == State.SPIN:
		off = off.rotated(up.normalized(), spin_angle())   # the ball goes round with the body
	return pos + off


## How it carries the ball right now (CARRY): a tucking robot covers it with both hands in a truck.
func carry_now() -> String:
	return "cover" if carry == "tuck" and state == State.TRUCK else carry


## How far round a spin the body is (radians about its up, + counter-clockwise seen from above); 0 when not spinning.
func spin_angle() -> float:
	if state != State.SPIN:
		return 0.0
	return spin_side * TAU * clampf(1.0 - timer / SPIN_TIME, 0.0, 1.0)


## Where a throw leaves from: out in front of the chest, centred (every throw's maths starts here).
func throw_point() -> Vector3:
	return pos + up * (HAND_UP * size) + _fwd() * (0.55 * size)


## Where a held ball is now: in the hand, or on its way to the throwing position while a throw winds up.
func ball_point() -> Vector3:
	if charge >= 0.0:
		var k := clampf(charge / WIND_TIME, 0.0, 1.0)
		return hand().lerp(throw_point(), k * k * (3.0 - 2.0 * k))
	return hand()


## Held this long a person's wind-up runs back down to nothing and is called off: a fake.
func fake_time() -> float:
	return 2.0 * power_time


func is_down() -> bool:
	return state == State.DOWN or state == State.GETUP


func can_be_hit() -> bool:
	return not is_down() and shield <= 0.0


func can_grab() -> bool:
	return not is_down() and state != State.DUNK and grab_cd <= 0.0


## Lunging at someone: a tackle, a shoulder or a swipe.
func lunging() -> bool:
	return state == State.TACKLE or state == State.SWIPE


## Carried along by a move of its own: spin, dash, truck.
func driving() -> bool:
	return state == State.SPIN or state == State.DASH or state == State.TRUCK


func boosting() -> bool:
	return ability == "boost" and ability_t > 0.0


## How far this robot slides before it stops if it lets go now.
func stop_dist() -> float:
	var v := vel.length()
	return v * v / (2.0 * BRAKE * brake_mult)


## The top speed this robot's legs have now: a sprint's (fresh), or the boost's; CARRY_SPEED of it with the ball. The
## ramp's push falls off toward it (_move_ground).
func legs_top() -> float:
	var sp := BOOST_SPEED if boosting() else SPRINT_SPEED * sprint_mult * speed_mult
	return sp * (CARRY_SPEED if has_ball else 1.0)


## How long a sprint from how it moves now takes to cover d metres of flat (fresh legs: no tiring on the way).
func sprint_eta(d: float, v0: float) -> float:
	var top := SPRINT_SPEED * sprint_mult * speed_mult * (CARRY_SPEED if has_ball else 1.0)
	var r := sprint_run(ACCEL * accel_mult, top, v0, d, 30.0)
	return r.x + maxf(d - r.y, 0.0) / top


## The push along the ground at speed v toward the top (ACCEL; with the ramp on, falling off near legs_top).
func push_at(v: float) -> float:
	var a := ACCEL * accel_mult
	if accel_curve:
		a *= maxf(1.0 - v / maxf(legs_top(), 0.1), RAMP_FLOOR)
	return a


## How far (flat) this robot will have gone in t s if it keeps running the way it's going. Running straight and still
## speeding up toward what its stick asks for, it keeps speeding up the ramp (with the ramp a receiver who has just
## set off is still getting quicker when the ball gets there); otherwise (turning, easing off, standing, in the air,
## down or in a move) on as it goes now. Lead passes go by this (Match._lead_pass, Ball._home, Bot's lobs).
func run_ahead(t: float) -> Vector3:
	var flat := Vector3(vel.x, 0, vel.z)
	if t <= 0.0:
		return Vector3.ZERO
	var sp := flat.length()
	var want := Vector3(intent.move.x, 0, intent.move.z)
	if not grounded or state != State.RUN or sp < 0.5 or want.length_squared() < 0.04:
		return flat * t
	var dir := flat / sp
	var ask := want.dot(dir)
	if ask < 0.95 * want.length():
		return flat * t   # turning: no guess at the ramp
	var target := minf(ask, 1.0) * top_speed()
	if sp >= target:
		return flat * t
	return dir * sprint_run(ACCEL * accel_mult * (1.6 if boosting() else 1.0), legs_top(), sp, INF, t, target).y


## What leaving the ground divides this robot's speed by: air_div(), or 1 knocked down (it slides at the old pace).
func _air_k() -> float:
	return 1.0 if is_down() else air_div()


## The fastest the air's steering takes it: the top speed at the old pace (see AIR_ACCEL).
func air_top() -> float:
	return top_speed() / air_div()


func top_speed() -> float:
	var sp := (SPRINT_SPEED * sprint_mult if intent.sprint and not winded else RUN_SPEED) * speed_mult
	if boosting():
		sp = BOOST_SPEED
	if has_ball:
		sp *= CARRY_SPEED
	if burst_t > 0.0:
		sp *= burst_k   # a pick-six burst (Match.pick_burst)
	return sp


# --- actions (Match calls these after its own checks) ---

func jump() -> void:
	vel = vel / air_div() + Arena.ground_normal(pos.x, pos.z) * (JUMP_V * jump_mult)   # the air goes at the old pace
	_leave_ground()


## On the ground: the robot's speed set to go `speed` along the ground the way a horizontal dir points.
func set_ground_vel(dir: Vector3, speed: float) -> void:
	vel = along_ground(dir) * speed


## A horizontal direction turned to lie along the ground here (up or down a slope as needed), unit length.
func along_ground(dir: Vector3) -> Vector3:
	var n := Arena.ground_normal(pos.x, pos.z)
	var d := Vector3(dir.x, 0, dir.z)
	var t := d - n * d.dot(n)
	return t.normalized() if t.length_squared() > 1e-8 else Vector3.ZERO


## Put a robot down on its feet at (x, z), standing still.
func place(at_x: float, at_z: float) -> void:
	grounded = true
	pos = Arena.ground_point(at_x, at_z)
	vel = Vector3.ZERO
	up = Arena.ground_normal(at_x, at_z)


## Shift a robot sideways (overlap pushes): along the ground while it's on it.
func nudge(push: Vector3) -> void:
	if grounded:
		pos = Arena.ground_point(pos.x + push.x, pos.z + push.z)
	else:
		pos += push


func start_tackle(dir: Vector3) -> void:
	state = State.TACKLE
	timer = lunge_time()
	tackle_cd = TACKLE_COOLDOWN
	tackle_dir = dir
	facing = dir
	hit_someone = false
	charge = -1.0
	var sp := lunge_speed(dir)
	if grounded:
		set_ground_vel(dir, sp)
	else:
		vel.x = dir.x * sp
		vel.z = dir.z * sp
		vel.y = maxf(vel.y, 1.5)


## How long this robot's tackle lunge lasts: the medium's shoulder longer than the heavy's tackle.
func lunge_time() -> float:
	return SHOULDER_TIME if defence == "shoulder" else TACKLE_TIME


## How fast a tackle thrown this way would lunge: the run-up plus a kick (the shoulder's bigger). The lunge swings
## your speed round to the way you throw it, keeping all of it straight ahead and still 60% of it thrown square to
## your running (so a tackle aimed a little off your line still lands hard); thrown back the way you came it starts
## from nothing.
func lunge_speed(dir: Vector3) -> float:
	var kick := SHOULDER_LUNGE if defence == "shoulder" else TACKLE_LUNGE
	var flat := Vector3(vel.x, 0, vel.z)
	var run := 0.0
	if flat.length() > 0.01:
		var c := flat.normalized().dot(dir)
		run = flat.length() * (0.6 + 0.4 * c) if c > 0.0 else flat.length() * 0.6 * (1.0 + c)
	if grounded:
		return clampf(run + kick, TACKLE_MIN, SHOULDER_SPEED if defence == "shoulder" else TACKLE_SPEED)
	return clampf(run + kick * 0.6, TACKLE_MIN * 0.8, TACKLE_AIR_SPEED)


## The run-up's share along dir (the lunge's swing: all of it straight ahead, 60% thrown square).
func _run_along(dir: Vector3) -> float:
	var flat := Vector3(vel.x, 0, vel.z)
	if flat.length() <= 0.01:
		return 0.0
	var c := flat.normalized().dot(dir)
	return flat.length() * (0.6 + 0.4 * c) if c > 0.0 else flat.length() * 0.6 * (1.0 + c)


## The light's swipe at the ball: a quick reach the way dir points, with a little step on top of the run-up.
func start_swipe(dir: Vector3) -> void:
	state = State.SWIPE
	timer = SWIPE_TIME
	tackle_cd = SWIPE_COOLDOWN
	tackle_dir = dir
	facing = dir
	hit_someone = false
	whiffed = false
	charge = -1.0
	var sp := clampf(_run_along(dir) + SWIPE_KICK, SWIPE_MIN, SWIPE_MAX)
	if grounded:
		set_ground_vel(dir, sp)
	else:
		vel.x = dir.x * sp * 0.7
		vel.z = dir.z * sp * 0.7


## The light's spin (see SPIN_TIME): turns away from the ball hand it has now (Match switches the hand after) and
## swings the run that way toward dir.
func start_spin(dir: Vector3) -> void:
	state = State.SPIN
	timer = SPIN_TIME
	tackle_cd = SPIN_COOLDOWN
	charge = -1.0
	var flat := Vector3(vel.x, 0, vel.z)
	var cur := flat.normalized() if flat.length() > 0.5 else Vector3(facing.x, 0, facing.z).normalized()
	var d := Vector3(dir.x, 0, dir.z)
	d = d.normalized() if d.length_squared() > 1e-6 else cur
	# Ball in the right hand (+1): spin to the left, the + way round. Then how far the stick is round that way.
	spin_side = ball_side if ball_side != 0.0 else (1.0 if id % 2 == 0 else -1.0)
	var ang := wrapf(cur.signed_angle_to(d, Vector3.UP) * spin_side, -0.35, TAU - 0.35)
	var swing := clampf(ang, 0.0, SPIN_SWING) if ang > 0.17 and ang < SPIN_SWING + 0.6 else SPIN_DEFAULT
	move_dir = cur
	move_goal = cur.rotated(Vector3.UP, swing * spin_side)
	spin_in = maxf(flat.length(), SPIN_MIN)
	var cap := SPRINT_SPEED * sprint_mult * speed_mult * 1.15
	spin_out = minf(maxf(flat.length() * SPIN_BURST, SPIN_OUT), maxf(cap, flat.length()))
	move_speed = spin_in


func start_dash(dir: Vector3) -> void:
	state = State.DASH
	timer = DASH_TIME
	tackle_cd = DASH_COOLDOWN
	charge = -1.0
	move_from = Vector3(vel.x, 0, vel.z).length()
	move_dir = dir
	move_speed = DASH_SPEED
	facing = dir
	if grounded:
		set_ground_vel(dir, DASH_SPEED)
	else:
		move_speed = DASH_SPEED * 0.6
		vel.x = dir.x * move_speed
		vel.z = dir.z * move_speed


## The heavy's truck (on the ground): charges dir at TRUCK_SPEED (or the run-up's speed that way, if more).
func start_truck(dir: Vector3) -> void:
	state = State.TRUCK
	timer = TRUCK_TIME
	tackle_cd = TRUCK_COOLDOWN
	charge = -1.0
	move_dir = dir
	move_speed = maxf(TRUCK_SPEED, Vector3(vel.x, 0, vel.z).dot(dir))
	facing = dir
	truck_hits.clear()
	set_ground_vel(dir, move_speed)


## A lead block (Match._block): a short lunge the way dir points, on top of the run-up.
func start_block(dir: Vector3) -> void:
	state = State.BLOCK
	timer = BLOCK_TIME
	tackle_cd = BLOCK_COOLDOWN
	tackle_dir = dir
	facing = dir
	hit_someone = false
	charge = -1.0
	var sp := block_speed(dir)
	if grounded:
		set_ground_vel(dir, sp)
	else:
		vel.x = dir.x * sp * 0.7
		vel.z = dir.z * sp * 0.7


## How fast a lead block thrown this way lunges: the run-up its way plus a small kick.
func block_speed(dir: Vector3) -> float:
	return clampf(_run_along(dir) + BLOCK_KICK, BLOCK_MIN, BLOCK_MAX)


## A big hit: off your feet, flung along dir, down for a second.
func knock_down(dir: Vector3, impact: float) -> void:
	state = State.DOWN
	timer = DOWN_TIME
	charge = -1.0
	vel = vel * 0.25 + dir * clampf(impact * 0.55, 4.0, 10.0) + Vector3.UP * clampf(impact * 0.35, 3.0, 6.0)
	_leave_ground()


## A glancing hit: shoved and slowed, but still on your feet.
func shove(dir: Vector3, impact: float) -> void:
	stagger = 0.45
	var push := clampf(impact * 0.5, 1.5, 5.0) / sqrt(power)   # heavier robots budge less
	if grounded:
		vel += along_ground(dir) * push
	else:
		vel += dir * push


## The tackler after contact: a big hit carries on through, a weak one bounces off.
func after_hit(hard: bool) -> void:
	hit_someone = true
	state = State.RUN
	timer = 0.0
	if hard:
		stagger = 0.15
		vel *= 0.4
	else:
		stagger = 0.5
		vel *= -0.15


## The medium after its shoulder lands: on through a strip (after the ball), else stopped short by the bump.
func after_bump(stripped: bool) -> void:
	hit_someone = true
	state = State.RUN
	timer = 0.0
	stagger = 0.15 if stripped else 0.25
	vel *= 0.45 if stripped else 0.3


func _leave_ground() -> void:
	grounded = false
	air_time = 0.0


# --- per tick ---

## Remembers a person's stick for directional passing (stick_way / firm / age; only with Intent.dir_pass on, so
## bots' robots never change these): a push at least STICK_MIN far is kept if it's about as firm as the one kept
## (within STICK_EASE) or that one is older than Match.DIR_STICK_GRACE; a weaker one soon after a firm push (the stick
## springing back past the middle as it's let go) isn't. Called every tick, after Match reads it for this tick's throw.
func note_stick(dt: float) -> void:
	if not intent.dir_pass:
		return
	stick_age = minf(stick_age + dt, 9.0)
	var d := Vector3(intent.move.x, 0, intent.move.z)
	var l := minf(d.length(), 1.0)
	if l >= STICK_MIN and (stick_age >= Match.DIR_STICK_GRACE or l >= stick_firm - STICK_EASE):
		stick_way = d.normalized()
		stick_firm = l
		stick_age = 0.0


func tick(dt: float) -> void:
	note_stick(dt)
	tackle_cd = maxf(tackle_cd - dt, 0.0)
	swap_t = maxf(swap_t - dt, 0.0)
	call_t = maxf(call_t - dt, 0.0)
	rim_t = maxf(rim_t - dt, 0.0)
	grab_cd = maxf(grab_cd - dt, 0.0)
	shield = maxf(shield - dt, 0.0)
	stagger = maxf(stagger - dt, 0.0)
	ability_cd = maxf(ability_cd - dt, 0.0)
	ability_t = maxf(ability_t - dt, 0.0)
	burst_t = maxf(burst_t - dt, 0.0)
	if ability_t <= 0.0:
		boost_dir = Vector3.ZERO
	if state != State.RUN and state != State.DUNK:
		timer -= dt
		if timer <= 0.0:
			match state:
				State.TACKLE:
					state = State.RUN
					stagger = MISS_RECOVER
				State.SWIPE:
					state = State.RUN
					stagger = SWIPE_MISS
					whiffed = true
				State.BLOCK:
					state = State.RUN
					stagger = BLOCK_MISS
				State.SPIN, State.TRUCK:
					state = State.RUN
				State.DASH:
					state = State.RUN
					# Back to normal: no faster than before it or a sprint.
					var flat := Vector3(vel.x, 0, vel.z)
					var keep := maxf(move_from, (SPRINT_SPEED * sprint_mult * speed_mult) * (CARRY_SPEED if has_ball else 1.0))
					if flat.length() > keep:
						vel = vel * (keep / flat.length())
				State.DOWN:
					state = State.GETUP
					timer = GETUP_TIME
				State.GETUP:
					state = State.RUN
					shield = GETUP_SHIELD
	var sprinting := intent.sprint and state == State.RUN and intent.move.length() > 0.2 and not winded and not boosting()
	var drain := STAMINA_DRAIN / stamina_mult * (CARRY_DRAIN if has_ball else 1.0)
	stamina = clampf(stamina + (-drain if sprinting else STAMINA_REGEN) * dt, 0.0, 1.0)
	if stamina <= 0.0:
		winded = true
	elif winded and stamina > 0.35:
		winded = false
	if state == State.DUNK:
		return  # Match moves a dunking athlete along the dunk path
	if grounded:
		_move_ground(dt)
	else:
		_move_air(dt)


func _control() -> float:
	if state != State.RUN or lock_t > 0.0:   # (tied up in a lead block: Match moves the pair)
		return 0.0
	return 0.35 if stagger > 0.0 else 1.0


func _turn_to(dir: Vector3, rate: float, dt: float) -> void:
	var d := Vector3(dir.x, 0, dir.z)
	if d.length_squared() < 0.0001:
		return
	d = d.normalized()
	var f := Vector3(facing.x, 0, facing.z).normalized()
	var ang := f.signed_angle_to(d, Vector3.UP)
	var stepped := clampf(ang, -rate * dt, rate * dt)
	facing = f.rotated(Vector3.UP, stepped)


## Which way to face: the way a person aims while they wind up a throw, else the way the robot moves.
func _face(want: Vector3) -> Vector3:
	if charge >= 0.0 and intent.aim.length_squared() > 0.5:
		return intent.aim
	return want


func _move_ground(dt: float) -> void:
	var want := intent.move
	if boosting() and boost_dir != Vector3.ZERO and want.length_squared() < 0.04:
		want = boost_dir
	var ctl := _control()
	var n := Arena.ground_normal(pos.x, pos.z)
	var steep := sqrt(maxf(1.0 - n.y * n.y, 0.0))
	var hold := clampf((NO_GRIP - steep) / (NO_GRIP - GRIP_FADE), 0.0, 1.0)
	ctl *= hold
	# Up a mound, the old pace's pushes (see MOUND_BLEND): the climb's push fades in over the foot (mix), the downhill
	# pull, the brake and the grip are the old ones x pace squared all over it (so the slide back out is as it was).
	# Knocked down, a robot slides at the old pace everywhere (flung at the old speeds: knock_down).
	var on_ramp := mound_fix if steep > 0.0001 and not is_down() else 0.0
	var mix := on_ramp * clampf(steep / MOUND_BLEND, 0.0, 1.0)
	var climb := lerpf(1.0, pace, on_ramp)   # x the brake and the grip (already x pace): the old ones x pace squared
	var v := vel - n * vel.dot(n)
	if charge >= 0.0 and intent.aim.length_squared() > 0.5 and not (ctl > 0.0 and want.length_squared() > 0.01):
		_turn_to(intent.aim, 14.0, dt)   # standing and winding up: turn to the aim
	if driving():
		v = along_ground(_steer(dt)) * move_speed
	elif ctl > 0.0 and want.length_squared() > 0.01:
		# Speed along the way you want to go builds at the ramp's push (push_at: ACCEL, falling off near the top), or
		# drops at BRAKE if you're going faster than you want, or backwards; speed across it bleeds off at GRIP. Heavier
		# robots have less of all three: they carry on. On a slope "the way you want to go" is the stick's direction
		# laid along the ground, and up a mound the push is the old even one, pace squared (see MOUND_BLEND).
		var boost := 1.6 if boosting() else 1.0
		if burst_t > 0.0:
			boost = maxf(boost, 1.0 + (burst_k - 1.0) * BURST_ACCEL)   # a pick-six burst gets going quicker too
		var dir := along_ground(want)
		var target := minf(Vector2(want.x, want.z).length(), 1.0) * top_speed()
		var par := v.dot(dir)
		var perp := v - dir * par
		var rate := BRAKE * brake_mult * climb
		if par >= 0.0 and par < target:
			rate = lerpf(push_at(par), ACCEL_FLAT * accel_mult * pace * pace, mix) * boost
		par = move_toward(par, target, rate * ctl * dt)
		if rim_t <= 0.0:
			perp = perp.move_toward(Vector3.ZERO, GRIP * grip_mult * boost * climb * ctl * dt)
		v = dir * par + perp
		_turn_to(_face(want), turn_rate * boost, dt)
	else:
		var brake := BRAKE * brake_mult
		match state:
			State.TACKLE, State.SWIPE, State.BLOCK:
				brake = 3.0 * pace * pace   # a lunge slows as it did, quicker: the same ground (QUICKER)
			State.DOWN, State.GETUP:
				brake = 16.0                # (knocked down: flung at the old speeds, Athlete.knock_down)
		if lock_t > 0.0:
			brake = 0.0                  # a locked pair slides as Match drives it
		brake *= (1.0 - steep) * hold * climb    # no grip to stand still on the steep part
		v = v.move_toward(Vector3.ZERO, brake * dt)
	# Downhill pull on a slope: gravity's share along the ground (up a mound, the old one x pace squared).
	var g_share := (1.0 if is_down() else RAMP_GRAVITY) * lerpf(1.0, pace * pace, on_ramp)
	v -= (Vector3.UP - n * n.y) * GRAVITY * g_share * dt
	var r_before := Arena.mound_r(pos.x, pos.z)
	var np := pos + v * dt
	var lim := Arena.HALF_WID - radius()
	if absf(np.x) > lim:
		np.x = signf(np.x) * lim
		v.x = 0.0
	var back := Arena.BACK_Z - radius()
	if absf(np.z) > back:
		np.z = signf(np.z) * back
		v.z = 0.0
	var r_after := Arena.mound_r(np.x, np.z)
	if r_before > Arena.DECK_R and r_after <= Arena.DECK_R:
		var lip := _lip_point(pos, np, r_before, r_after)
		var od := Arena.out_dir(lip.x, lip.z)
		var up_ramp := -od * cos(Arena.RAMP_MAX) + Vector3.UP * sin(Arena.RAMP_MAX)
		var va := v / _air_k()   # into the air: the old pace
		if va.dot(up_ramp) > Arena.LAUNCH_MIN:
			# Over the lip fast: off it, up and in over the deck, at the lip's 60 degrees.
			var n_lip := od * sin(Arena.RAMP_MAX) + Vector3.UP * cos(Arena.RAMP_MAX)
			pos = lip
			vel = (va - n_lip * va.dot(n_lip)).normalized() * va.length()
			up = n_lip
			_leave_ground()
			return
	elif r_before <= Arena.DECK_R and r_after > Arena.DECK_R:
		# Off the edge of the deck: drop onto the ramp.
		pos = _lip_point(pos, np, r_before, r_after)
		vel = Vector3(v.x, 0.0, v.z) / _air_k()
		_leave_ground()
		return
	pos = Arena.ground_point(np.x, np.z)
	if Arena.on_deck(pos.x, pos.z):
		v = _keep_out_of_hole(v)
		if not Arena.on_deck(pos.x, pos.z):
			# Pushed off the thin lip by the beam: drop back onto the ramp.
			vel = Vector3(v.x, 0.0, v.z) / _air_k()
			_leave_ground()
			return
	n = Arena.ground_normal(pos.x, pos.z)
	# Keep the speed as the ground bends under it.
	var sp := v.length()
	v -= n * v.dot(n)
	vel = v.normalized() * sp if v.length_squared() > 1e-10 else Vector3.ZERO
	up = n


## Where a step from a to b crosses the lip (the deck's edge), on the deck's height.
static func _lip_point(a: Vector3, b: Vector3, ra: float, rb: float) -> Vector3:
	var f := clampf((ra - Arena.DECK_R) / (ra - rb), 0.0, 1.0) if absf(ra - rb) > 1e-6 else 0.0
	var p := a.lerp(b, f)
	return Vector3(p.x, Arena.RAMP_H, p.z)


## How close a robot's middle can get to the beam's axis: the beam plus the robot's own radius.
func beam_clear() -> float:
	return Arena.BEAM_R + radius()


## Robots can't stand in the hole or the beam over it: pushed back out. Returns the velocity, turned along the edge.
func _keep_out_of_hole(v: Vector3) -> Vector3:
	var c := Arena.hole_center(Arena.side_of(pos.z))
	var off := Vector2(pos.x - c.x, pos.z - c.z)
	var need := beam_clear()
	if off.length() >= need:
		return v
	# Off-centre a touch so a robot walking straight at it slides round the rim instead of sticking.
	if absf(off.x) < 0.3:
		off.x = 0.3 * (signf(pos.x) if absf(pos.x) > 0.001 else (1.0 if id % 2 == 0 else -1.0))
	off = off.normalized() * need
	pos = Vector3(c.x + off.x, Arena.RAMP_H, c.z + off.y)
	# The speed into the hole turns along its edge, so a robot pushing at it slides round the rim (and grip doesn't
	# fight that slide for a moment).
	var radial := off.normalized()
	var v2 := Vector2(v.x, v.z)
	var into := v2.dot(radial)
	if into < 0.0:
		var tangent := Vector2(-radial.y, radial.x)
		if tangent.x * off.x < 0.0:
			tangent = -tangent
		v2 += -radial * into + tangent * -into * 0.8
		rim_t = 0.15
	return Vector3(v2.x, v.y, v2.y)


## Spin, dash, truck: turns move_dir toward where the move wants to go (the spin to its goal, the dash and the truck
## slowly toward the stick) and faces it. Returns move_dir.
func _steer(dt: float) -> Vector3:
	var goal := move_goal
	var rate := SPIN_SWING / (SPIN_TIME * 0.6)
	if state == State.SPIN:
		# Plant, then burst out: down to SPIN_PLANT of the way in by 40% of the spin, up to the way out by the end.
		var f := clampf(1.0 - timer / SPIN_TIME, 0.0, 1.0)
		var low := maxf(spin_in * SPIN_PLANT, SPIN_MIN)
		move_speed = lerpf(spin_in, low, f / 0.4) if f < 0.4 else lerpf(low, spin_out, (f - 0.4) / 0.6)
	if state != State.SPIN:
		goal = Vector3(intent.move.x, 0, intent.move.z)
		rate = DASH_TURN if state == State.DASH else TRUCK_TURN
	if goal.length_squared() > 0.01 and move_dir.length_squared() > 0.01:
		var ang := move_dir.signed_angle_to(goal.normalized(), Vector3.UP)
		move_dir = move_dir.rotated(Vector3.UP, clampf(ang, -rate * dt, rate * dt)).normalized()
	if move_dir.length_squared() > 0.01:
		facing = move_dir
	return move_dir


func _move_air(dt: float) -> void:
	air_time += dt
	vel.y -= GRAVITY * dt
	if state == State.SPIN:
		var h := Vector3(vel.x, 0, vel.z).length()
		var d := _steer(dt)
		vel.x = d.x * h
		vel.z = d.z * h
	var want := intent.move
	if _control() > 0.0 and want.length_squared() > 0.01:
		var h := Vector3(vel.x, 0, vel.z)
		var cap := maxf(air_top(), h.length())
		h += Vector3(want.x, 0, want.z) * AIR_ACCEL * dt
		if h.length() > cap:
			h = h.normalized() * cap
		vel.x = h.x
		vel.z = h.z
		_turn_to(_face(want), 6.0, dt)
	pos += vel * dt
	var lim := Arena.HALF_WID - radius()
	if absf(pos.x) > lim:
		pos.x = signf(pos.x) * lim
		vel.x = -vel.x * 0.3
	var back := Arena.BACK_Z - radius()
	if absf(pos.z) > back:
		pos.z = signf(pos.z) * back
		vel.z = 0.0
	if pos.y > Arena.CEILING - height():
		pos.y = Arena.CEILING - height()
		vel.y = minf(vel.y, 0.0)
	up = up.slerp(Vector3.UP, clampf(5.0 * dt, 0.0, 1.0)).normalized()
	_keep_out_of_beam()
	var c := Arena.clearance(pos, 0.0)
	var cn: Vector3 = c.n
	if c.gap < 0.0 and cn.y > 0.3 and vel.dot(cn) < 0.5:
		_land(c.at)
		if Arena.on_mound(pos.x, pos.z) and not is_down():
			vel *= air_div()   # back down on a mound: the old game there again, pace times quicker (MOUND_BLEND)


## In the air at deck height or above, the beam over the hole is a wall: pushed back out, the speed into it gone (a
## launch off the lip carries you up beside it, not over the hole).
func _keep_out_of_beam() -> void:
	if pos.y < Arena.HOLE_Y - 0.05 or pos.y > Arena.BEAM_TOP:
		return
	var c := Arena.hole_center(Arena.side_of(pos.z))
	var off := Vector2(pos.x - c.x, pos.z - c.z)
	var need := beam_clear()
	if off.length() >= need:
		return
	if off.length() < 0.001:
		off = Vector2(0, -Arena.side_of(pos.z))
	var out := off.normalized()
	pos.x = c.x + out.x * need
	pos.z = c.z + out.y * need
	var into := vel.x * out.x + vel.z * out.y
	if into < 0.0:
		vel.x -= out.x * into * 1.15
		vel.z -= out.y * into * 1.15


func _land(at: Vector3) -> void:
	grounded = true
	pos = Arena.ground_point(at.x, at.z)
	var n := Arena.ground_normal(pos.x, pos.z)
	vel -= n * vel.dot(n)
	up = n
	air_time = 0.0
	jet_used = false
	if state == State.TACKLE:
		timer = minf(timer, 0.08)
