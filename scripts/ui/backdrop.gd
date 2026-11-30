## Dusk parallax backdrop drawn procedurally (placeholder for HD-2D painted layers).
## Parallax factors are low so the background drifts slowly (motion-comfort).
extends Node2D

var camera: Camera2D
var world: World
var clock: WorldClock
var weather: Weather
var _sky: Dictionary = {}

## Squid's static sky (assets/sky). Held on the node so the textures outlive the draw call.
func sky(name: String) -> Texture2D:
	if not _sky.has(name):
		var path := "res://assets/sky/%s.png" % name
		_sky[name] = load(path) if ResourceLoader.exists(path) else null
	return _sky[name]

func _tile_x(t: Texture2D, y: float, a: float, vs: Vector2) -> void:
	if a <= 0.001:
		return
	var x := 0.0
	while x < vs.x:
		draw_texture(t, Vector2(x, y), Color(1, 1, 1, a))
		x += t.get_width()
var _hills: PackedFloat32Array
var last_far := Color.BLACK   # the far-layer colours drawn last frame (tests: haze reaches these, nothing else)
var last_mid := Color.BLACK
const FAR_PARALLAX := 0.08
const MID_PARALLAX := 0.2
## Whole-pixel scroll offsets for the far ruins / hill ridge (the camera is snapped too, so nothing shimmers).
static func far_offset(cam_x: float) -> float:
	return fposmod(floorf(cam_x * FAR_PARALLAX), 64.0)
static func ridge_x0(cam_x: float, step := 8.0) -> float:
	return -fposmod(floorf(cam_x * MID_PARALLAX), step)

func _ready() -> void:
	var n := FastNoiseLite.new()
	n.seed = 99
	n.frequency = 0.01
	_hills.resize(2048)
	for i in 2048:
		_hills[i] = n.get_noise_1d(i)

func _process(_d: float) -> void:
	queue_redraw()

func _draw() -> void:
	var vs := get_viewport_rect().size
	var cam := camera.global_position if camera else Vector2.ZERO
	var depth := 0.0
	if world:
		var surf := float(world.gen.surface[clampi(int(cam.x / World.TILE), 0, world.gen.width - 1)] * World.TILE)
		depth = clampf((cam.y - surf) / 300.0, 0.0, 1.0)
	# sky bands: violet -> ember horizon
	var top := Color("#1c1430").lerp(Color("#07060a"), depth)
	var bot := Color("#b0533a").lerp(Color("#120d10"), depth)
	var night := WorldClock.night_amount(clock.clock_s) if clock else 0.0
	var day_top := Color("#5a6f96")
	var day_bot := Color("#d9a27a")
	top = day_top.lerp(top, night).lerp(Color("#07060a"), depth)
	bot = day_bot.lerp(bot, night).lerp(Color("#120d10"), depth)
	var day_band := sky("sky_day_band")
	var night_band := sky("sky_night_band")
	if day_band and night_band:
		# linear cross-fade of two static bands (sky.json): no easing, nothing moves
		_tile_x(day_band, 0.0, 1.0, vs)
		_tile_x(night_band, 0.0, night, vs)
		if depth > 0.0:
			draw_rect(Rect2(Vector2.ZERO, vs), Color(0.03, 0.02, 0.04, depth))
	else:
		var bands := 12
		for i in bands:
			var t := float(i) / bands
			draw_rect(Rect2(0, vs.y * t, vs.x, vs.y / bands + 1), top.lerp(bot, t * t))
	# static sun / moon discs cross-fade over the 60 s dusk / dawn (no twinkle, no movement)
	if depth < 0.9:
		var a := 1.0 - depth
		var sun := sky("sun_disc")
		var moon := sky("moon_disc")
		if sun and moon:
			draw_texture(sun, Vector2(488, 70) - Vector2(20, 20), Color(1, 1, 1, (1.0 - night) * a))
			draw_texture(moon, Vector2(150, 62) - Vector2(16, 16), Color(1, 1, 1, night * a))
		else:
			draw_circle(Vector2(vs.x * 0.78, vs.y * 0.2), 14.0, Color(1.0, 0.92, 0.7, (1.0 - night) * a))
			draw_circle(Vector2(vs.x * 0.22, vs.y * 0.18), 9.0, Color(0.88, 0.9, 1.0, night * a))
	# Relentless overcast sheets: above the sky, below the world; tinted by the clock colour themselves
	if weather and weather.clouds_on() and depth < 0.9:
		var ow := weather.weight("overcast") * (1.0 - depth)
		if ow > 0.0:
			var mod := WorldClock.surface_color(clock.clock_s) if clock else Color.WHITE
			for layer: Array in [["overcast_far", 4.0, 20.0], ["overcast_near", 8.0, 0.0]]:
				var t2 := Weather.tex(String(layer[0]))
				if t2 == null:
					continue
				var w := float(t2.get_width())
				var ox := fposmod(weather.cloud_offset(float(layer[1])), w)
				var x := -ox
				while x < vs.x:
					draw_texture(t2, Vector2(x, float(layer[2])), Color(mod.r, mod.g, mod.b, ow))
					x += w
	# far ruins (0.08 parallax). Offsets are whole pixels (no sub-pixel shimmer); haze lifts only these far layers
	# toward the horizon colour (Settings.haze, comfort toggle) — static, nothing moves or pulses.
	var horizon := top.lerp(bot, 0.55)   # aerial perspective: the far layers drift toward the sky between band and horizon
	var far := Color("#2a1d2e").lerp(Color("#0a080c"), depth)
	far = far.lerp(horizon, RenderFX.haze_amount("far") * (1.0 - depth))
	last_far = far
	var px_far := floorf(cam.x * FAR_PARALLAX)
	var off := far_offset(cam.x)
	for i in range(-1, int(vs.x / 64.0) + 2):
		var x := i * 64.0 - off
		var seed_i := int(floor(px_far / 64.0)) + i
		var h := 40.0 + float(absi(seed_i * 37) % 50)
		draw_rect(Rect2(x, roundf(vs.y * 0.62 - h), 18, h + vs.y), far)
		if seed_i % 3 == 0:
			draw_rect(Rect2(x + 4, roundf(vs.y * 0.62 - h - 10), 10, 10), far)   # bell tower cap
	# burnt hills (0.2 parallax): the ridge scrolls with the camera in whole pixels (it used to resample in place)
	var mid := Color("#1f1518").lerp(Color("#050405"), depth)
	mid = mid.lerp(horizon, RenderFX.haze_amount("mid") * (1.0 - depth))
	last_mid = mid
	var step := 8.0
	var base_y := roundf(vs.y * 0.72 - (cam.y - 1100.0) * 0.05)
	var px_mid := floorf(cam.x * MID_PARALLAX)
	var k0 := int(floor(px_mid / step))
	var sx := ridge_x0(cam.x, step)
	var pts := PackedVector2Array()
	pts.append(Vector2(0, vs.y))
	var k := 0
	while sx + k * step <= vs.x + step:
		pts.append(Vector2(sx + k * step, roundf(base_y + _hills[(k0 + k) & 2047] * 40.0)))
		k += 1
	pts.append(Vector2(vs.x, vs.y))
	draw_colored_polygon(pts, mid)
