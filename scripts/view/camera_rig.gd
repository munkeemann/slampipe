class_name CameraRig
extends Camera3D
## Broadcast camera: high up on the -x side looking across the pitch, so orange attacks to the right (+z) and
## teal to the left. Slides along with the play and shakes on big hits. It is the view on the join screen and in
## bots-only matches; when people play, SplitScreen shows their PlayerCams instead (and mirrors this one into a
## split-screen cell nobody has). Far enough back to take in the whole width, from the near sideline to the top of the
## far glass, and low enough that the near glass's top rail crosses the shot above the far sideline, not mid-pitch.

const HEIGHT := 22.0
const BACK := -50.0
const FOV := 40.0

var focus := Vector3.ZERO
var _shake := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	fov = FOV
	near = 0.3
	far = ArenaView.VIEW_FAR   # out to the city's horizon
	current = true
	_place(0.0)


func kick(amount: float) -> void:
	_shake = maxf(_shake, amount)


## Follow a point of interest (usually the ball, nudged toward the action): as quickly as the robots run (x
## Athlete.pace), so it trails a fast break no further behind than it always did.
func follow(target: Vector3, dt: float) -> void:
	var tz := clampf(target.z * 0.85, -Arena.BACK_Z + 15.0, Arena.BACK_Z - 15.0)
	var k := 1.0 - exp(-2.5 * Athlete.pace * dt)
	focus = focus.lerp(Vector3(0.0, 1.5 + clampf(target.y, 0.0, 8.0) * 0.25, tz), k)
	_place(dt)


## Slow drift over the arena (lobby backdrop).
func drift(t: float) -> void:
	focus = Vector3(0, 2.0, sin(t * 0.15) * 18.0)
	_place(0.0)


func _place(dt: float) -> void:
	var offset := Vector3.ZERO
	if _shake > 0.0:
		offset = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * _shake * 0.5
		_shake = maxf(_shake - dt * 2.5, 0.0)
	global_position = Vector3(BACK, HEIGHT, focus.z * 0.92) + offset
	look_at(focus + offset * 0.3, Vector3.UP)


## The camera's right and forward directions flattened onto the ground (people move relative to their own PlayerCam;
## this is the fallback).
func ground_axes() -> Array[Vector3]:
	var r := global_basis.x
	var f := -global_basis.z
	r.y = 0.0
	f.y = 0.0
	return [r.normalized(), f.normalized()]
