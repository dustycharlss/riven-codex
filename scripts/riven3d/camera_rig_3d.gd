## Locked-rotation 2.5D perspective Camera3D rig (P0 tech spike).
## - Zero rotation at all times (rotation == Vector3.ZERO).
## - Locked defaults (Dustin): moderate perspective (FOV 34 deg, Z = 16.0, perspective_depth = 0.7).
## - Perspective slider 0.0..1.0 maps to FOV 10..38 deg at constant visible vertical height H (~9.78 tiles).
## - Comfort override (Dustin): shake ON at full strength and NO camera-speed cap by default;
##   turning on Settings.reduce_motion (Comfort) disables shake and restores MAX_FOLLOW_SPEED cap.
class_name CameraRig3D
extends Camera3D

const TILE := 32.0
const DEFAULT_PERSPECTIVE := 0.7
const DEFAULT_FOV := 34.0
const DEFAULT_Z := 16.0
const DEFAULT_CAMERA_HEIGHT := 4.4      # metres above the previous eye-level camera at slider 0.7 (~5.31 m above the ground)
const MIN_FOV := 10.0
const MAX_FOV := 38.0
const VERTICAL_DEADZONE := 28.0 / 32.0    # 0.875 m (matches 2D CameraRig)
const MAX_FOLLOW_SPEED := 150.0 / 32.0    # 4.6875 m/s (Comfort mode only)
const LOOK_AHEAD_M := 40.0 / 32.0         # 1.25 m (disabled in Comfort mode)
const LOOK_BLEND := 0.9

## Debug-only comparison camera matching Squid's preview renders. Default off.
var debug_ab_camera := false
var target_2d: Node2D
var perspective_depth: float = DEFAULT_PERSPECTIVE
## Elevation above the framing centre at the default slider (0.7). 0 restores the old eye-level view.
@export_range(0.0, 8.0, 0.1, "suffix:m") var camera_height: float = DEFAULT_CAMERA_HEIGHT:
	set(v):
		camera_height = maxf(v, 0.0)
		if is_inside_tree():
			_apply_transform(Vector2(position.x - _base_xy.x, position.y - _last_elevation - _base_xy.y))
var _last_elevation := 0.0
## Low cave ceilings keep visible undersides: underground elevation blends down smoothly.
const CAVE_CAMERA_HEIGHT := 1.9         # underground elevation at slider 0.7, capped by camera_height
var cave_blend_provider: Callable
var _cave_blend := 0.0
var look_ahead := 0.0
var _shake := 0.0
var _shake_rng := RandomNumberGenerator.new()
var _base_xy := Vector2.ZERO
var _z_dist := DEFAULT_Z
var _world_w := 0
var _world_h := 0
var _has_limits := false

static func visible_height() -> float:
	return 2.0 * DEFAULT_Z * tan(deg_to_rad(DEFAULT_FOV * 0.5))

## Smooth power curve FOV = 10 + 28 * s^k with k = ln(24/28)/ln(0.7) (~0.432257):
## C-infinity smooth (no kink at 0.7), mapping 0.0 -> 10 deg, 0.7 -> 34 deg, 1.0 -> 38 deg.
static func fov_curve_k() -> float:
	return log((DEFAULT_FOV - MIN_FOV) / (MAX_FOV - MIN_FOV)) / log(DEFAULT_PERSPECTIVE)

static func fov_for_depth(d: float) -> float:
	var c := clampf(d, 0.0, 1.0)
	if c <= 0.0:
		return MIN_FOV
	return MIN_FOV + (MAX_FOV - MIN_FOV) * pow(c, fov_curve_k())

static func z_for_depth(d: float) -> float:
	var f := fov_for_depth(d)
	return (visible_height() * 0.5) / tan(deg_to_rad(f * 0.5))

## Follows the FOV curve: 0 at slider 0 (near-ortho), 1 at the default 0.7.
static func height_scale_for_depth(d: float) -> float:
	return (fov_for_depth(d) - MIN_FOV) / (DEFAULT_FOV - MIN_FOV)

func elevation() -> float:
	if debug_ab_camera:
		return 3.30
	return lerpf(camera_height, minf(camera_height, CAVE_CAMERA_HEIGHT), _cave_blend) * height_scale_for_depth(perspective_depth)

## Screen height of a foreground block top (Z=+0.5 to -0.5) divided by its front-face height.
func top_fraction_at(top_y: float) -> float:
	var h := position.y - top_y
	if h <= 0.0:
		return 0.0
	var front := position.z - ChunkMesher3D.Z_FRONT
	var back := position.z - ChunkMesher3D.Z_BACK
	return (h * (1.0 / front - 1.0 / back)) / (1.0 / front)

## Centre of the visible frame on Z=0 (includes shake); used for streaming and lighting.
func focus_xy() -> Vector2:
	return Vector2(position.x, position.y - _last_elevation)

func _ready() -> void:
	projection = Camera3D.PROJECTION_FRUSTUM
	keep_aspect = Camera3D.KEEP_HEIGHT
	rotation = Vector3.ZERO
	set_perspective_depth(Settings.perspective_depth if Settings != null else DEFAULT_PERSPECTIVE)

func set_debug_ab_camera(enabled: bool) -> bool:
	if enabled and not OS.is_debug_build():
		return false
	debug_ab_camera = enabled
	set_perspective_depth(perspective_depth)
	return true

func set_perspective_depth(d: float) -> void:
	perspective_depth = clampf(d, 0.0, 1.0)
	fov = fov_for_depth(perspective_depth)
	_z_dist = z_for_depth(perspective_depth)
	if debug_ab_camera:
		fov = 52.0
		_z_dist = 10.8
		near = 0.5
	else:
		near = maxf(0.2, _z_dist - 15.0)
	far = _z_dist + 96.0
	rotation = Vector3.ZERO
	_apply_transform()

func set_world_limits(width_tiles: int, height_tiles: int) -> void:
	_world_w = width_tiles
	_world_h = height_tiles
	_has_limits = width_tiles > 0 and height_tiles > 0
	_base_xy = _clamp_xy(_base_xy)
	_apply_transform()

func snap_to_2d(pos2d: Vector2) -> void:
	look_ahead = 0.0
	_base_xy = _clamp_xy(Vector2(pos2d.x / TILE, -pos2d.y / TILE + 0.5))
	if cave_blend_provider.is_valid():
		_cave_blend = float(cave_blend_provider.call(_base_xy))
	_apply_transform()

func snap_to_target() -> void:
	if target_2d != null:
		snap_to_2d(target_2d.global_position)

func add_shake(amount: float) -> void:
	var mult := Settings.shake_amt() if Settings != null else 1.0
	_shake = maxf(_shake, amount * mult)

func current_shake() -> float:
	return _shake

func _clamp_xy(xy: Vector2) -> Vector2:
	if not _has_limits:
		return xy
	var half_h := visible_height() * 0.5
	var aspect := 16.0 / 9.0
	var vp := get_viewport()
	if vp != null and vp.get_visible_rect().size.y > 0.0:
		var sz := vp.get_visible_rect().size
		aspect = sz.x / sz.y
	var half_w := half_h * aspect
	var min_x := minf(half_w, float(_world_w) * 0.5)
	var max_x := maxf(float(_world_w) - half_w, float(_world_w) * 0.5)
	var min_y := minf(-(float(_world_h) - half_h), -float(_world_h) * 0.5)
	var max_y := maxf(-half_h, -float(_world_h) * 0.5)
	return Vector2(clampf(xy.x, min_x, max_x), clampf(xy.y, min_y, max_y))

func _apply_transform(shake_off: Vector2 = Vector2.ZERO) -> void:
	if debug_ab_camera:
		_last_elevation = elevation()
		position = Vector3(_base_xy.x + shake_off.x, _base_xy.y + shake_off.y + _last_elevation, 10.8)
		rotation = Vector3(deg_to_rad(-13.0), 0.0, 0.0)
		projection = Camera3D.PROJECTION_PERSPECTIVE
		fov = 52.0
		frustum_offset = Vector2.ZERO
		return
	rotation = Vector3.ZERO
	_last_elevation = elevation()
	position = Vector3(_base_xy.x + shake_off.x, _base_xy.y + shake_off.y + _last_elevation, _z_dist)
	# Godot measures both frustum size and offset on the near plane.
	# Shifting the lens by -elevation keeps _base_xy (plus shake) at the centre of Z=0.
	var near_scale := near / _z_dist
	projection = Camera3D.PROJECTION_FRUSTUM
	size = visible_height() * near_scale
	frustum_offset = Vector2(0.0, -_last_elevation * near_scale)

func step_follow(delta: float) -> void:
	if target_2d == null:
		rotation = Vector3(deg_to_rad(-13.0), 0.0, 0.0) if debug_ab_camera else Vector3.ZERO
		return
	var comfort := Settings.comfort() if Settings != null else false
	var facing := 0.0
	if "facing" in target_2d:
		facing = float(target_2d.facing)
	var moving := absf(target_2d.velocity.x) > 20.0 if "velocity" in target_2d else false
	var want_ahead := 0.0 if comfort else (facing * LOOK_AHEAD_M if moving else look_ahead * 0.98)
	look_ahead = lerpf(look_ahead, want_ahead, 1.0 - exp(-LOOK_BLEND * delta))
	if comfort or (not moving and absf(look_ahead) < 0.03):
		look_ahead = 0.0

	var follow_spd := Settings.follow_speed() if Settings != null else Settings.FREE_FOLLOW_SPEED
	var k := 1.0 - exp(-follow_spd * delta)
	var goal := Vector2(target_2d.global_position.x / TILE + look_ahead, -target_2d.global_position.y / TILE + 0.5)
	goal = _clamp_xy(goal)

	var nx := lerpf(_base_xy.x, goal.x, k)
	var ny := _base_xy.y
	var grounded: bool = target_2d.is_on_floor() if target_2d.has_method("is_on_floor") else true
	var dy := goal.y - _base_xy.y
	if grounded or absf(dy) > VERTICAL_DEADZONE:
		ny = lerpf(_base_xy.y, goal.y, k * 0.7)

	var next := Vector2(nx, ny)
	# Comfort override: NO camera-speed cap by default. Only cap when Comfort / reduce_motion is enabled.
	if comfort:
		var step := next - _base_xy
		var max_step := MAX_FOLLOW_SPEED * delta
		if step.length() > max_step and max_step > 0.0:
			next = _base_xy + step.normalized() * max_step
	_base_xy = _clamp_xy(next)
	if cave_blend_provider.is_valid():
		var want_cave := float(cave_blend_provider.call(_base_xy))
		_cave_blend = lerpf(_cave_blend, want_cave, 1.0 - exp(-3.0 * delta))

	var shake_off := Vector2.ZERO
	var shake_mult := Settings.shake_amt() if Settings != null else 1.0
	if shake_mult <= 0.0:
		_shake = 0.0
	if _shake > 0.0:
		shake_off = Vector2(_shake_rng.randf_range(-1.0, 1.0), _shake_rng.randf_range(-1.0, 1.0)) * _shake * 0.14
		_shake = maxf(_shake - delta * 8.0, 0.0)
	_apply_transform(shake_off)

func _physics_process(delta: float) -> void:
	step_follow(delta)

## Intersect a screen ray with the locked Z=0 gameplay plane.
## Godot 4.7.2 project_ray_* ignores frustum_offset, so invert the off-axis projection directly.
func screen_to_world_z0(screen_pos: Vector2) -> Vector3:
	var rect := get_viewport().get_visible_rect()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return Vector3(_base_xy.x, _base_xy.y, 0.0)
	if debug_ab_camera:
		var origin := project_ray_origin(screen_pos)
		var dir := project_ray_normal(screen_pos)
		if absf(dir.z) > 0.0001:
			return origin + dir * (-origin.z / dir.z)
	var n := (screen_pos - rect.position) / rect.size
	var h := visible_height()
	var focus := focus_xy()
	return Vector3(focus.x + (n.x - 0.5) * h * rect.size.x / rect.size.y,
		focus.y - (n.y - 0.5) * h, 0.0)

func screen_to_tile(screen_pos: Vector2) -> Vector2i:
	var p := screen_to_world_z0(screen_pos)
	return Vector2i(floori(p.x), floori(-p.y))
