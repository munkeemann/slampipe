class_name Intent
extends RefCounted
## What an athlete wants to do this tick, from a person's controller or a bot. Presses last one tick.

var move := Vector3.ZERO       # wanted direction on the ground plane (y = 0), length 0..1
var sprint := false
var shoot := false             # held: charge a throw; let go to throw. In the air near the ring it dunks.
var jump := false              # pressed this tick
var pass_ball := false         # pressed this tick
var tackle := false            # pressed this tick (juke instead while carrying)
var ability := false           # pressed this tick: the robot type's special (see Athlete.ROLES)
var pass_dir := Vector3.ZERO   # optional aim for a pass; falls back to move, then facing


func clear() -> void:
	move = Vector3.ZERO
	sprint = false
	shoot = false
	jump = false
	pass_ball = false
	tackle = false
	ability = false
	pass_dir = Vector3.ZERO
