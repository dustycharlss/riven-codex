## Relentless-only weather overlay (SLICE_GAPS §5): clear / overcast / ash_haze, 20 s cross-fades, calm visuals.
## Overcast: soft cloud sheets drifting <= 8 px/s at <= 0.35 opacity. Ash haze: <= 0.20 veil + <= 8 motes at <= 12 px/s.
## No lightning, no flashes, no camera move, no combat modifiers. Reduce motion or the weather toggle (F6) hides
## sheets / motes and keeps only the colour lerp.
class_name Weather
extends Node2D

var active := false
var state := "clear"
var prev := "clear"
var state_t := 0.0
var duration := 300.0
var fade := 1.0          # 0..1 blend from prev -> state
var rng := RandomNumberGenerator.new()
var motes: Array = []    # [Vector2 pos, float phase]
var cloud_x := 0.0

static func cfg() -> Dictionary:
	return GameData.slice.get("relentless_weather", {})

func setup(difficulty: String, p_seed: int) -> void:
	active = difficulty == "relentless"
	rng.seed = p_seed * 13 + 5
	state = "clear"
	prev = "clear"
	fade = 1.0
	_roll_duration()
	motes.clear()
	for i in int(cfg().get("mote_max", 8)):
		motes.append([Vector2(rng.randf_range(0, 640), rng.randf_range(0, 360)), rng.randf() * TAU])
	visible = active

func _roll_duration() -> void:
	var r: Array = cfg().get(state + "_s", [240, 480])
	duration = rng.randf_range(float(r[0]), float(r[1]))
	state_t = 0.0

func set_state(s: String, instant := false) -> void:
	prev = state
	state = s
	fade = 1.0 if instant else 0.0
	_roll_duration()

func _physics_process(delta: float) -> void:
	if not active:
		if Sfx.wx_level > 0.0:
			Sfx.set_weather_bed(0.0)
		return
	Sfx.set_weather_bed(weight("overcast") + weight("ash_haze"))
	state_t += delta
	fade = minf(fade + delta / float(cfg().get("fade_s", 20)), 1.0)
	if state_t >= duration:
		var states: Array = cfg().get("states", ["clear", "overcast", "ash_haze"])
		var nxt := String(states[(states.find(state) + 1) % states.size()])
		set_state(nxt)
	cloud_x += float(cfg().get("cloud_drift_px_s", 8)) * delta
	var sp := float(cfg().get("mote_speed_px_s", 12))
	for m in motes:
		m[0] += Vector2(sp * 0.5, sp * 0.85) * delta   # slow diagonal sift, well under 12 px/s per axis
		if m[0].y > 370.0:
			m[0] = Vector2(rng.randf_range(-20, 640), -8.0)
		if m[0].x > 650.0:
			m[0].x = -8.0
	queue_redraw()

func weight(s: String) -> float:
	var w := 0.0
	if state == s:
		w += fade
	if prev == s:
		w += 1.0 - fade
	return w if active else 0.0

## Multiplier applied to the surface light (CanvasModulate): overcast greys, haze warms slightly.
func tint() -> Color:
	if not active:
		return Color.WHITE
	var oc := Color.WHITE.lerp(Color(String(cfg().get("overcast_tint_day", "#d8d4ce"))), weight("overcast"))
	var hz := Color.WHITE.lerp(Color(0.93, 0.9, 0.86), weight("ash_haze"))
	return oc * hz

func visuals_on() -> bool:
	return active and not Settings.reduce_motion and Settings.weather_visuals

const TEX_DIR := "res://assets/weather/"
static var _tex: Dictionary = {}

## Squid's weather layers (cached: a texture drawn in _draw must outlive the frame).
static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		var path := TEX_DIR + name + ".png"
		_tex[name] = load(path) if ResourceLoader.exists(path) else null
	return _tex[name]

static func clear_cache() -> void:
	_tex.clear()

## Cloud sheets are drawn by the sky backdrop (above the sky, below the world); they stay on under Reduce motion
## but stop drifting. Motes are motion, so Reduce motion hides them.
func clouds_on() -> bool:
	return active and Settings.weather_visuals

func cloud_offset(speed_px_s: float) -> float:
	if Settings.reduce_motion:
		return 0.0
	return floorf(cloud_x * speed_px_s / maxf(float(cfg().get("cloud_drift_px_s", 8)), 0.01))   # whole-pixel steps

## Veil + motes, screen space over the world.
func _draw() -> void:
	if not active:
		return
	var vs := Vector2(640, 360)
	var hw := weight("ash_haze")
	if hw > 0.0:   # warm-grey veil (kept even with reduce motion: it is a colour, not a motion)
		var veil := tex("ash_haze_veil")
		if veil:
			var x := 0.0
			while x < vs.x:
				draw_texture(veil, Vector2(x, 0), Color(1, 1, 1, hw))
				x += veil.get_width()
		else:
			draw_rect(Rect2(Vector2.ZERO, vs), Color(0.55, 0.5, 0.47, float(cfg().get("haze_veil_opacity", 0.2)) * hw))
	if not visuals_on() or hw <= 0.0:
		return
	var sheet := tex("ash_motes")
	for i in motes.size():
		var m: Array = motes[i]
		var sway := 4.0 * sin(float(m[1]) + state_t * TAU / 6.5)
		var at := Vector2(floorf(m[0].x + sway), floorf(m[0].y))
		if sheet:   # one fixed 4x4 cell per mote, never swapped (no flicker)
			draw_texture_rect_region(sheet, Rect2(at, Vector2(4, 4)), Rect2(Vector2((i % 4) * 4, 0), Vector2(4, 4)), Color(1, 1, 1, hw))
		else:
			draw_rect(Rect2(at, Vector2(2, 2)), Color(0.86, 0.82, 0.78, 0.55 * hw))

func to_dict() -> Dictionary:
	return {"state": state, "state_t": state_t, "duration": duration}
