## Relentless overlay (SLICE_GAPS §5): clear / overcast / ash_haze, 20 s cross-fades, calm visuals.
## Sky weather (batch 6): rain, snow (frost columns) and storms for every difficulty, with a forecast hint.
## Storms have no lightning, no flashes, no camera move, no shake. Darkening ramps over SKY_FADE_S (2.5 s).
## Reduce motion or the weather-visuals toggle hides particles. Comfort "Weather" off keeps the sky clear.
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
var world: World
var rain_fx: RainFX

# Sky weather (rain / snow / storm). Independent of the Relentless overlay.
const SKY_STATES := ["clear", "rain", "storm"]
const SKY_FADE_S := 2.5
const FORECAST_S := 45.0
const RAIN_MAX := 10
const SNOW_MAX := 8
const STORM_MAX := 14
const RAIN_FALL := 32.0
const SNOW_FALL := 18.0
const STORM_FALL := 40.0
const STORM_DRIFT := 10.0
const MIST_MAX := 8
const MIST_FALL := 16.0
const MIST_DRIFT := 8.0
const CRITTER_MAX := 2

var sky_state := "clear"
var sky_prev := "clear"
var sky_t := 0.0
var sky_duration := 300.0
var sky_fade := 1.0
var sky_next := "rain"
var drops: Array = []    # [Vector2 pos, float speed, float drift]
var _critters: Array = []
var _critter_cd := 0.0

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
	visible = true
	sky_state = "clear"
	sky_prev = "clear"
	sky_fade = 1.0
	sky_next = "rain"
	_roll_sky_duration()
	_rebuild_drops()
	_clear_critters()
	_sync_world()

func _roll_duration() -> void:
	var r: Array = cfg().get(state + "_s", [240, 480])
	duration = rng.randf_range(float(r[0]), float(r[1]))
	state_t = 0.0

func _roll_sky_duration() -> void:
	var lo := 180.0
	var hi := 360.0
	if sky_state == "rain":
		lo = 120.0
		hi = 240.0
	elif sky_state == "storm":
		lo = 90.0
		hi = 150.0
	sky_duration = rng.randf_range(lo, hi)
	sky_t = 0.0
	sky_next = _pick_sky_next()

func _pick_sky_next() -> String:
	if sky_state == "clear":
		return "storm" if rng.randf() < 0.28 else "rain"
	return "clear"

func set_state(s: String, instant := false) -> void:
	prev = state
	state = s
	fade = 1.0 if instant else 0.0
	_roll_duration()

## Force a sky state (tests, shots, the official stress storm). instant skips the 2.5 s fade.
func set_sky(s: String, instant := false) -> void:
	if s == "snow":
		s = "rain"
	if s not in SKY_STATES:
		s = "clear"
	sky_prev = sky_state
	sky_state = s
	sky_fade = 1.0 if instant else 0.0
	_roll_sky_duration()
	_rebuild_drops()
	_sync_world()
	if rain_fx != null and is_instance_valid(rain_fx):
		rain_fx.sync()
	queue_redraw()

func _physics_process(delta: float) -> void:
	if active and Settings.weather_enabled:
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
	elif Sfx.wx_level > 0.0:
		Sfx.set_weather_bed(0.0)
	_tick_sky(delta)
	queue_redraw()

func _tick_sky(delta: float) -> void:
	if not Settings.weather_enabled:
		if sky_state != "clear" or sky_prev != "clear":
			set_sky("clear", true)
		_clear_critters()
		_sync_world()
		return
	sky_t += delta
	sky_fade = minf(sky_fade + delta / SKY_FADE_S, 1.0)
	if sky_t >= sky_duration:
		set_sky(sky_next)
	_tick_drops(delta)
	_tick_critters(delta)
	_sync_world()

func _sync_world() -> void:
	if world:
		world.sky_weather = sky_state if Settings.weather_enabled else "clear"

func weight(s: String) -> float:
	var w := 0.0
	if state == s:
		w += fade
	if prev == s:
		w += 1.0 - fade
	return w if active and Settings.weather_enabled else 0.0

func sky_weight(s: String) -> float:
	if not Settings.weather_enabled:
		return 0.0
	var w := 0.0
	if sky_state == s:
		w += sky_fade
	if sky_prev == s:
		w += 1.0 - sky_fade
	return w

## Global precip (rain / storm / clear). Snow is rain in a frost column — see kind_at().
func precip() -> String:
	if not Settings.weather_enabled:
		return "clear"
	var r := sky_weight("rain")
	var s := sky_weight("storm")
	if s >= r and s > 0.05:
		return "storm"
	if r > 0.05:
		return "rain"
	return "clear"

func kind_at(w: World, c: Vector2i) -> String:
	var p := precip()
	if p == "rain" or p == "storm":
		if w != null and w.gen != null and w.gen.biome_at(c.x) == WorldGen.Biome.FROST:
			return "snow"
		if w != null and w.gen != null and w.gen.biome_at(c.x) == WorldGen.Biome.PALEFEN:
			return "mist"
	return p

func kind_around_player() -> String:
	if world == null or not is_inside_tree():
		return precip()
	var main_n := get_parent()
	while main_n and main_n.get("player") == null:
		main_n = main_n.get_parent()
	var p = main_n.get("player") if main_n else null
	if p == null:
		return precip()
	return kind_at(world, World.to_cell(p.global_position))

static func name_of(kind: String) -> String:
	match kind:
		"rain":
			return "Rain"
		"snow":
			return "Snow"
		"storm":
			return "Storm"
		"mist":
			return "Mist"
		_:
			return ""

## Short HUD forecast (appended to the biome line). Empty when clear and nothing is due.
func forecast_text() -> String:
	if not Settings.weather_enabled:
		return ""
	var now := kind_around_player()
	if now != "clear":
		return name_of(now)
	if sky_duration - sky_t <= FORECAST_S and sky_next != "clear":
		var due := sky_next
		if due == "rain" and world != null:
			var main_n := get_parent()
			while main_n and main_n.get("player") == null:
				main_n = main_n.get_parent()
			var p = main_n.get("player") if main_n else null
			if p and kind_at(world, World.to_cell(p.global_position)) == "clear":
				if world.gen:
					var bx := world.gen.biome_at(World.to_cell(p.global_position).x)
					if bx == WorldGen.Biome.FROST:
						due = "snow"
					elif bx == WorldGen.Biome.PALEFEN:
						due = "mist"
		return "%s due" % name_of(due)
	return ""

## Multiplier applied to the surface light (CanvasModulate): overcast greys, haze warms slightly, storms darken.
func tint() -> Color:
	var c := Color.WHITE
	if active and Settings.weather_enabled:
		var oc := Color.WHITE.lerp(Color(String(cfg().get("overcast_tint_day", "#d8d4ce"))), weight("overcast"))
		var hz := Color.WHITE.lerp(Color(0.93, 0.9, 0.86), weight("ash_haze"))
		c = oc * hz
	# Sky tints only darken (never raise a channel). Storm is the strongest.
	var rain_t := Color(0.88, 0.90, 0.92)
	var snow_t := Color(0.90, 0.92, 0.94)
	var storm_t := Color(0.58, 0.60, 0.66)
	var k := kind_around_player() if world != null else precip()
	var rw := sky_weight("rain")
	var sw := sky_weight("storm")
	if k == "snow":
		c = c.lerp(c * snow_t, rw)
	elif k == "mist":
		c = c.lerp(c * Color(0.88, 0.92, 0.86), rw)
	else:
		c = c.lerp(c * rain_t, rw)
	c = c.lerp(c * storm_t, sw)
	# Darkening only. Never raise a channel; never cap clear-white (Standard starts at Color.WHITE).
	c.r = minf(c.r, 1.0)
	c.g = minf(c.g, 1.0)
	c.b = minf(c.b, 1.0)
	return c

func visuals_on() -> bool:
	return active and not Settings.reduce_motion and Settings.weather_visuals

func precip_visuals_on() -> bool:
	return Settings.weather_enabled and not Settings.reduce_motion and Settings.weather_visuals and precip() != "clear"

const TEX_DIR := "res://assets/weather/"
static var _tex: Dictionary = {}

## Squid's weather layers (cached: a texture drawn in _draw must outlive the frame).
static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		var path := TEX_DIR + name + ".png"
		_tex[name] = HD.tex(path)
	return _tex[name]

static func clear_cache() -> void:
	_tex.clear()

## Cloud sheets are drawn by the sky backdrop (above the sky, below the world); they stay on under Reduce motion
## but stop drifting. Motes are motion, so Reduce motion hides them.
func clouds_on() -> bool:
	return active and Settings.weather_visuals and Settings.weather_enabled

func cloud_offset(speed_px_s: float) -> float:
	if Settings.reduce_motion:
		return 0.0
	return floorf(cloud_x * speed_px_s / maxf(float(cfg().get("cloud_drift_px_s", 8)), 0.01))   # whole-pixel steps

func _drop_caps() -> Vector3:
	# x = count, y = fall px/s, z = drift px/s
	var k := kind_around_player()
	if k == "snow":
		return Vector3(SNOW_MAX, SNOW_FALL, 4.0)
	if k == "mist":
		return Vector3(MIST_MAX, MIST_FALL, MIST_DRIFT)
	if k == "storm":
		return Vector3(STORM_MAX, STORM_FALL, STORM_DRIFT)
	return Vector3(RAIN_MAX, RAIN_FALL, 2.0)

func _rebuild_drops() -> void:
	drops.clear()
	var cap := _drop_caps()
	var n := int(cap.x)
	for i in n:
		drops.append([Vector2(rng.randf_range(0, 640), rng.randf_range(-20, 360)), cap.y, cap.z])

func _tick_drops(delta: float) -> void:
	if precip() == "clear":
		return
	var cap := _drop_caps()
	while drops.size() < int(cap.x):
		drops.append([Vector2(rng.randf_range(0, 640), rng.randf_range(-40, 0)), cap.y, cap.z])
	while drops.size() > int(cap.x):
		drops.pop_back()
	for d in drops:
		d[1] = cap.y
		d[2] = cap.z
		d[0] += Vector2(float(d[2]), float(d[1])) * delta
		if d[0].y > 370.0 or d[0].x > 660.0 or d[0].x < -20.0:
			d[0] = Vector2(rng.randf_range(-10, 640), -8.0)

func _tick_critters(delta: float) -> void:
	_prune_critters()
	var k := kind_around_player()
	var want := critter_id(k)
	if want == "":
		_critter_cd = 0.0
		if not _critters.is_empty() and sky_fade >= 1.0 and precip() == "clear":
			_clear_critters()
		return
	_critter_cd -= delta
	if _critters.size() >= CRITTER_MAX or _critter_cd > 0.0:
		return
	_critter_cd = rng.randf_range(4.0, 8.0)
	_spawn_critter(want)

static func critter_id(kind: String) -> String:
	match kind:
		"rain":
			return "puddleskip"
		"snow":
			return "stillmoth"
		_:
			return ""

static func foe_id(kind: String) -> String:
	match kind:
		"rain":
			return "rillskulk"
		"snow":
			return "rimegnat"
		"storm":
			return "galescour"
		_:
			return ""

static func is_foe(id: String) -> bool:
	return id in ["rillskulk", "rimegnat", "galescour"]

static func is_critter(id: String) -> bool:
	return id in ["puddleskip", "stillmoth"]

func _spawn_critter(id: String) -> void:
	if world == null or not is_inside_tree():
		return
	var main_n := get_tree().get_first_node_in_group("main")
	if main_n == null:
		main_n = get_parent()
		while main_n and main_n.get("player") == null:
			main_n = main_n.get_parent()
	if main_n == null or main_n.get("player") == null:
		return
	var p = main_n.player
	var cr := WeatherCritter.new()
	cr.kind = id
	cr.world = world
	var side := 1 if rng.randf() < 0.5 else -1
	var pc := World.to_cell(p.global_position).x + side * rng.randi_range(4, 9)
	pc = clampi(pc, 2, world.gen.width - 3)
	var sy := world.surface_y(pc)
	cr.position = Vector2((pc + 0.5) * World.TILE, sy * World.TILE - 6)
	main_n.add_child(cr)
	_critters.append(cr)

func _prune_critters() -> void:
	var kept: Array = []
	for c in _critters:
		if c != null and is_instance_valid(c):
			kept.append(c)
	_critters = kept

func _clear_critters() -> void:
	for c in _critters:
		if c != null and is_instance_valid(c):
			c.queue_free()
	_critters.clear()

## Veil + motes, screen space over the world. Rain / snow / storm falls are drawn here too (no lightning).
func _draw() -> void:
	var vs := Vector2(640, 360)
	if active and Settings.weather_enabled:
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
		if visuals_on() and hw > 0.0:
			var sheet := tex("ash_motes")
			for i in motes.size():
				var m: Array = motes[i]
				var sway := 4.0 * sin(float(m[1]) + state_t * TAU / 6.5)
				var at := Vector2(floorf(m[0].x + sway), floorf(m[0].y))
				if sheet:   # one fixed 4x4 cell per mote, never swapped (no flicker)
					draw_texture_rect_region(sheet, Rect2(at, Vector2(4, 4)), Rect2(Vector2((i % 4) * 4, 0), Vector2(4, 4)), Color(1, 1, 1, hw))
				else:
					draw_rect(Rect2(at, Vector2(2, 2)), Color(0.86, 0.82, 0.78, 0.55 * hw))
	if not precip_visuals_on():
		return
	var k := kind_around_player()
	var a := clampf(sky_weight("rain") + sky_weight("storm"), 0.0, 1.0) * 0.85
	for d in drops:
		var at: Vector2 = Vector2(floorf(d[0].x), floorf(d[0].y))
		if k == "snow":
			draw_rect(Rect2(at, Vector2(2, 2)), Color(0.86, 0.88, 0.90, a))
		elif k == "mist":
			draw_rect(Rect2(at, Vector2(3, 3)), Color(0.80, 0.86, 0.78, a * 0.85))
		elif rain_fx == null or not is_instance_valid(rain_fx):
			if k == "storm":
				draw_rect(Rect2(at, Vector2(2, 6)), Color(0.58, 0.64, 0.70, a))
			else:
				draw_rect(Rect2(at, Vector2(2, 5)), Color(0.70, 0.76, 0.82, a))

func to_dict() -> Dictionary:
	return {
		"state": state, "state_t": state_t, "duration": duration,
		"sky_state": sky_state, "sky_t": sky_t, "sky_duration": sky_duration, "sky_next": sky_next,
	}

func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	if d.has("state"):
		state = String(d.get("state", "clear"))
		prev = state
		state_t = float(d.get("state_t", 0.0))
		duration = float(d.get("duration", 300.0))
		fade = 1.0
	if d.has("sky_state"):
		var s := String(d.get("sky_state", "clear"))
		if s == "snow":
			s = "rain"
		if s not in SKY_STATES:
			s = "clear"
		sky_state = s
		sky_prev = s
		sky_t = float(d.get("sky_t", 0.0))
		sky_duration = float(d.get("sky_duration", 300.0))
		sky_next = String(d.get("sky_next", _pick_sky_next()))
		if sky_next not in SKY_STATES:
			sky_next = _pick_sky_next()
		sky_fade = 1.0
		_rebuild_drops()
	_sync_world()
