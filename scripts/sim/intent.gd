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
