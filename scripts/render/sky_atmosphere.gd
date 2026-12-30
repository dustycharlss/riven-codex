## Visual Layer 2: shared sky, weather and ambient colours. Reads weather; never changes weather or gameplay.
class_name SkyAtmosphere
extends RefCounted

const ATLAS := "res://assets/sky/clouds_layer2.png"
const WIDTH := 640.0
const RIM_ROW := 288.0
## name, atlas y, height, screen y, parallax, drift in logical px/s
const BANDS := [
	["high", 0.0, 72.0, 2.0, 0.025, 1.6],
	["low", 72.0, 96.0, 48.0, 0.050, 3.0],
	["storm", 168.0, 120.0, -3.0, 0.075, 4.6],
]

const DUSK_STARTS := [0, 45, 73, 86, 106, 130, 160, 190, 282]
const DUSK_COLORS := ["#2a2446", "#3a2d52", "#4e3658", "#664058", "#7e4c56", "#965a52", "#ae6c50", "#c4824e", "#d49a5a"]
const WARM_ALPHA := [0.10, 0.18, 0.27, 0.36, 0.44]

static func twilight(t: float) -> float:
	var p := WorldClock.phase_at(t)
	if p != "dusk" and p != "dawn":
		return 0.0
	return sin(PI * WorldClock.night_amount(t))

## x = overcast, y = storm. Rain and the Relentless overcast / ash haze are overcast.
static func coverage(wx: Weather) -> Vector2:
	if wx == null or not Settings.weather_enabled:
		return Vector2.ZERO
	var storm := clampf(wx.sky_weight("storm"), 0.0, 1.0)
	var over := clampf(wx.sky_weight("rain") + wx.weight("overcast") + wx.weight("ash_haze"), 0.0, 1.0)
	return Vector2(over * (1.0 - storm), storm)

static func state_at(t: float, cover: Vector2) -> String:
	if cover.y >= 0.5:
		return "storm"
	if cover.x >= 0.5:
		return "overcast"
	if WorldClock.night_amount(t) >= 0.5:
		return "night"
	if WorldClock.phase_at(t) in ["dusk", "dawn"]:
		return "dusk"
	return "clear"

## Multipliers only reduce ambient channels, preserving the existing surface-light cap.
static func ambient_multiplier(t: float, cover: Vector2, depth := 0.0) -> Color:
	var night := WorldClock.night_amount(t)
	var clear := Color(1.0, 0.99, 0.96).lerp(Color(0.88, 0.95, 1.0), night)
	clear = clear * Color.WHITE.lerp(Color(0.76, 0.87, 1.0), twilight(t))
	var overcast := Color(0.88, 0.92, 0.98)
	var storm := Color(0.93, 0.96, 1.0)
	# Less additional darkening when the existing storm tint and night already overlap.
	var dark := clear * Color.WHITE.lerp(overcast, cover.x)
	var storm_mix := storm.lerp(Color(0.96, 0.98, 1.0), night * 0.5)
	dark = dark * Color.WHITE.lerp(storm_mix, cover.y)
	dark.a = 1.0
	return Color.WHITE.lerp(dark, 1.0 - clampf(depth, 0.0, 1.0))

static func ambient(t: float, cover: Vector2, base: Color, depth := 0.0) -> Color:
	var m := ambient_multiplier(t, cover, depth)
	var c := Color(base.r * m.r, base.g * m.g, base.b * m.b, base.a)
	# Keep the surface readable in combined night and storm weather, without exceeding the original light.
	var floor_c := Color(0.36, 0.40, 0.46)
	var surface := 1.0 - clampf(depth, 0.0, 1.0)
	c.r = lerpf(c.r, maxf(c.r, minf(base.r, floor_c.r)), surface)
	c.g = lerpf(c.g, maxf(c.g, minf(base.g, floor_c.g)), surface)
	c.b = lerpf(c.b, maxf(c.b, minf(base.b, floor_c.b)), surface)
	return c

static func advance(offsets: PackedFloat32Array, delta: float, cover: Vector2, comfort: bool) -> PackedFloat32Array:
	var out := offsets.duplicate()
	if out.size() != BANDS.size():
		out.resize(BANDS.size())
		out.fill(0.0)
	if comfort or delta <= 0.0:
		return out
	var wind := 1.0 + 0.35 * cover.x + 0.65 * cover.y
	for i in BANDS.size():
		var speed := minf(8.0, float(BANDS[i][5]) * wind)
		out[i] = fposmod(out[i] + speed * delta, WIDTH)
	return out

static func screen_offset(i: int, camera_x: float, drift: float) -> float:
	# Keep parallax constant so toggling Comfort never makes the clouds jump.
	var parallax := float(BANDS[i][4])
	# Move clouds to the right as time advances and to the left as the camera moves right.
	var x := fposmod(drift - camera_x * parallax, WIDTH)
	x = roundf(x * 2.0) / 2.0   # one screen pixel at 1280x720
	if x > 0.0:
		x -= WIDTH
	return x
