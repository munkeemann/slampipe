class_name Intent
extends RefCounted
## What an athlete wants to do this tick, from a person's controller or a bot. Presses last one tick.

var move := Vector3.ZERO       # wanted direction on the ground plane (y = 0), length 0..1
var sprint := false
var shoot := false             # held: charge a throw; let go to throw. In the air near the ring it dunks.
var jump := false              # pressed this tick
var pass_ball := false         # pressed this tick
var tackle := false            # the melee button, pressed this tick (Athlete.defence's move; offence's with the ball)
var ability := false           # pressed this tick: the robot type's special (see Athlete.ROLES)
var pass_dir := Vector3.ZERO   # optional aim for a pass; falls back to move, then facing
var pass_at := Vector3.ZERO    # bots: a pass to this point (the alley-oop lob, a lead pass) ...
var pass_time := 0.0           # ... arriving this many s after the throw; 0: an ordinary pass (pass_dir)
var pass_exact := false        # ... flying exactly there: no homing in on the receiver (a called alley-oop off the lip:
                               # the cutter all but stops up the mound, which homing would read as running on)
var call := ""                 # a person's set play, pressed this tick: "lob", "screen", "spread", "long" (Match.CALLS)
var play_to := -1              # a person handling the ball in a called play (the playbook, Bot.book, writes it each
                               # tick): a throw that isn't a shot goes to this teammate: through pass_at at pass_time
                               # when pass_time > 0, else a lead pass like a bot's. -1: none (the crosshair decides)
# A person's aim: the ray from their camera through the crosshair. Shots, passes, tackles and abilities go where it
# points. aim == ZERO means "not aiming" (bots): the sim then aims for them (shots at the hole, passes by pass_dir).
var aim := Vector3.ZERO        # unit world direction
var aim_from := Vector3.ZERO   # where the ray starts (the camera's position)
# A person's own control modes (Settings' Developer page: each person's, online too; Controls fills them every tick,
# bots leave them off, and off is the game as it always played). Match reads them:
#   dir_pass: a throw pressed with the crosshair off the hole they attack (outside the hoop wedge, +-wedge degrees of
#     the line to it, wider close up: Match.in_hoop_wedge) is a pass the way the stick points when it's let go (move:
#     the stick turned with the camera, so forward is where the crosshair looks): a lead pass to a teammate within
#     pass_cone degrees of that way, else a flat pass along it. The stick centred: the crosshair, as ever (but a
#     stick let go with the throw still counts, its firm push of the last Match.DIR_STICK_GRACE s: Match.pass_stick).
#   dir_tackle: the melee button's defensive move lunges the way the stick points (centred: the crosshair, as ever) and
#     gets the ball by contact: when its path reaches the ball, within contact_arc degrees either side of the lunge
#     (Match.ball_exposed), wherever the crosshair is.
var dir_pass := false
var dir_tackle := false
var wedge := 20.0              # degrees (Match.HOOP_WEDGE)
var pass_cone := 30.0          # degrees (Match.PASS_CONE)
var contact_arc := 90.0        # degrees (Match.CONTACT_ARC)
#   def_calls: without the ball, the call keys call a defence for their bot teammates (Match.DEF_CALLS: BLITZ, MAN,
#     ZONE, SPY); off, a call press on defence does nothing, as it always did.
var def_calls := false


func clear() -> void:
	move = Vector3.ZERO
	sprint = false
	shoot = false
	jump = false
	pass_ball = false
	tackle = false
	ability = false
	pass_dir = Vector3.ZERO
	pass_at = Vector3.ZERO
	pass_time = 0.0
	pass_exact = false
	call = ""
	play_to = -1
	aim = Vector3.ZERO
	aim_from = Vector3.ZERO
	dir_pass = false
	dir_tackle = false
	wedge = 20.0
	pass_cone = 30.0
	contact_arc = 90.0
	def_calls = false
