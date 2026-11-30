## Motion-sickness-safe camera (GDD: Camera — a hard constraint).
## Slow exponential follow, gentle look-ahead with a long blend, vertical dead zone while airborne,
## no zoom, no punch-in, no freeze. Shake exists only as a slider (Settings.camera_shake, default 0).
class_name CameraRig
extends Camera2D

var target: Node2D
var look_ahead := 0.0
const LOOK_AHEAD_PX := 40.0
const LOOK_BLEND := 0.9        # per-second blend toward look-ahead (long)
const VERTICAL_DEADZONE := 28.0
var _shake := 0.0
## Fixed framing (boss arena): the camera eases to a fixed point and stops following. No zoom, ever —
## the arena is sized in tiles to fit the internal resolution instead.
var fixed := false
var fixed_point := Vector2.ZERO

func lock_to(p: Vector2) -> void:
	fixed = true
	fixed_point = p
	look_ahead = 0.0

func unlock() -> void:
	fixed = false

func _ready() -> void:
	position_smoothing_enabled = false
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	zoom = Vector2.ONE

func snap_to_target() -> void:
	if target:
		global_position = target.global_position
		look_ahead = 0.0

func set_world_limits(size: Vector2) -> void:
	limit_left = 0
	limit_top = 0
	limit_right = int(size.x)
	limit_bottom = int(size.y)

func add_shake(amount: float) -> void:
	_shake = maxf(_shake, amount * Settings.camera_shake)

func _physics_process(delta: float) -> void:
	if target == null:
		return
	if fixed:   # same slow exponential ease as the follow, just toward the arena centre
		var kf := 1.0 - exp(-Settings.camera_follow_speed * delta)
		global_position = global_position.lerp(fixed_point, kf)
		offset = Vector2.ZERO
		zoom = Vector2.ONE
		return
	var facing := 0.0
	if "facing" in target:
		facing = float(target.facing)
	var moving := absf(target.velocity.x) > 20.0 if "velocity" in target else false
	var want_ahead := facing * LOOK_AHEAD_PX if moving else look_ahead * 0.98
	look_ahead = lerpf(look_ahead, want_ahead, 1.0 - exp(-LOOK_BLEND * delta))
	var k := 1.0 - exp(-Settings.camera_follow_speed * delta)
	var goal := target.global_position + Vector2(look_ahead, -16)
	var nx := lerpf(global_position.x, goal.x, k)
	var ny := global_position.y
	var grounded: bool = target.is_on_floor() if target.has_method("is_on_floor") else true
	var dy := goal.y - global_position.y
	if grounded or absf(dy) > VERTICAL_DEADZONE:
		ny = lerpf(global_position.y, goal.y, k * 0.7)   # vertical re-centres slower; never snaps
	global_position = Vector2(nx, ny)
	if _shake > 0.0:
		offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * 3.0
		_shake = maxf(_shake - delta * 2.0, 0.0)
	else:
		offset = Vector2.ZERO
