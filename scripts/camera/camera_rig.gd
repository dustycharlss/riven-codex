## Follow camera. Exponential follow, look-ahead, vertical dead zone while airborne, no zoom.
## With Reduced Motion / Comfort on the follow is slow and capped at MAX_FOLLOW_SPEED and shake is off.
class_name CameraRig
extends Camera2D

var target: Node2D
var look_ahead := 0.0
const LOOK_AHEAD_PX := 40.0
const LOOK_BLEND := 0.9        # per-second blend toward look-ahead (long)
const VERTICAL_DEADZONE := 28.0
const MAX_FOLLOW_SPEED := 150.0  # comfort mode only: never faster than a run (Player.RUN_SPEED)
var _shake := 0.0
## Directional hit kick: KICK_PX along the strike, eased back to 0 over KICK_TIME. Off in Reduced Motion / Comfort.
const KICK_PX := 3.0
const KICK_TIME := 0.1
var _kick := Vector2.ZERO
var _kick_t := 0.0
var _kick_frame := -1
var _shake_rng := RandomNumberGenerator.new()   # own stream: shake never shifts gameplay rolls
## Fixed framing (boss arena): the camera eases to a fixed point and stops following. No zoom, ever —
## the arena is sized in tiles to fit the internal resolution instead.
var fixed := false
var fixed_point := Vector2.ZERO
## Pixel snap: the follow runs on a float `exact` position and the camera sits on the nearest whole pixel, so the
## world, sprites and parallax never shimmer between texels. A position set from outside (snap_to_target, tests)
## is adopted as the new exact position.
var exact := Vector2.ZERO
var _placed := Vector2.INF

func _cur() -> Vector2:
	return exact if global_position == _placed else global_position

## Settle: once less than SETTLE_PX of ease is left on an axis, land on the goal in one step instead of creeping the
## last pixel (which reads as a slow 1 px tick-tick-tick on a snapped camera).
const SETTLE_PX := 1.0
static func settle(cur: float, next: float, goal: float) -> float:
	return goal if absf(goal - cur) < SETTLE_PX else next   # the landing hop is < 1 px, so the snapped camera moves <= 1 px

func _place(p: Vector2) -> void:
	exact = p
	global_position = RenderFX.snap(p)
	_placed = global_position

func lock_to(p: Vector2) -> void:
	fixed = true
	fixed_point = p
	look_ahead = 0.0

func unlock() -> void:
	fixed = false

func _ready() -> void:
	position_smoothing_enabled = false
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	zoom = HD.zoom()   # a render scale (batch 9 HD): the same tiles on screen as zoom 1 at 640x360

func snap_to_target() -> void:
	if target:
		global_position = target.global_position
		look_ahead = 0.0

func set_world_limits(size: Vector2) -> void:
	limit_left = 0
	limit_top = 0
	limit_right = int(size.x)
	limit_bottom = int(size.y)

func add_kick(dir: Vector2) -> void:
	if Settings.reduce_motion or dir == Vector2.ZERO:
		return
	_kick = dir.normalized() * KICK_PX
	_kick_t = KICK_TIME
	_kick_frame = Engine.get_physics_frames()

func kick_offset() -> Vector2:
	if Settings.reduce_motion or _kick_t <= 0.0:
		return Vector2.ZERO
	var k := _kick_t / KICK_TIME
	return (_kick * k * k).round()   # ease-out back to rest

func add_shake(amount: float) -> void:
	_shake = maxf(_shake, amount * Settings.shake_amt())

func _physics_process(delta: float) -> void:
	if target == null:
		return
	if fixed:   # same slow exponential ease as the follow, just toward the arena centre
		var kf := 1.0 - exp(-Settings.follow_speed() * delta)
		var cf := _cur()
		var nf := cf.lerp(fixed_point, kf)
		_place(Vector2(settle(cf.x, nf.x, fixed_point.x), settle(cf.y, nf.y, fixed_point.y)))
		_step_shake(delta)
		zoom = HD.zoom()   # a render scale (batch 9 HD): the same tiles on screen as zoom 1 at 640x360
		return
	var facing := 0.0
	if "facing" in target:
		facing = float(target.facing)
	var moving := absf(target.velocity.x) > 20.0 if "velocity" in target else false
	var want_ahead := facing * LOOK_AHEAD_PX if moving else look_ahead * 0.98
	look_ahead = lerpf(look_ahead, want_ahead, 1.0 - exp(-LOOK_BLEND * delta))
	if not moving and absf(look_ahead) < SETTLE_PX:
		look_ahead = 0.0   # the decaying look-ahead would otherwise nudge the goal across a pixel now and then
	var k := 1.0 - exp(-Settings.follow_speed() * delta)
	var goal := target.global_position + Vector2(look_ahead, -16)
	var cur := _cur()
	var nx := settle(cur.x, lerpf(cur.x, goal.x, k), goal.x)
	var ny := cur.y
	var grounded: bool = target.is_on_floor() if target.has_method("is_on_floor") else true
	var dy := goal.y - cur.y
	if grounded or absf(dy) > VERTICAL_DEADZONE:
		ny = settle(cur.y, lerpf(cur.y, goal.y, k * 0.7), goal.y)   # vertical re-centres slower; settles in the last px
	# Comfort-mode speed cap: the follow never outruns a run, so a Grapple Vine pull or a dodge does not yank the frame.
	var next := Vector2(nx, ny)
	var step := next - cur
	var max_step := MAX_FOLLOW_SPEED * delta
	if Settings.comfort() and step.length() > max_step and max_step > 0.0:
		next = cur + step.normalized() * max_step
	_place(next)
	zoom = HD.zoom()   # a render scale (batch 9 HD): the same tiles on screen as zoom 1 at 640x360
	_step_shake(delta)

func _step_shake(delta: float) -> void:
	if Settings.shake_amt() <= 0.0:
		_shake = 0.0
	var shake_off := Vector2.ZERO
	if _shake > 0.0:
		shake_off = (Vector2(_shake_rng.randf_range(-1, 1), _shake_rng.randf_range(-1, 1)) * _shake * 3.0).round()
		_shake = maxf(_shake - delta * 8.0, 0.0)
	if _kick_t > 0.0 and Engine.get_physics_frames() != _kick_frame:   # full 3 px on the contact frame
		_kick_t = maxf(_kick_t - delta, 0.0)
	offset = shake_off + kick_offset()
