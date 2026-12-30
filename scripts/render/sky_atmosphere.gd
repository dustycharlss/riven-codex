## Visual Layer 2: shared sky, weather and ambient colours. Reads weather; never changes weather or gameplay.
class_name SkyAtmosphere
extends RefCounted

const ATLAS := "res://assets/sky/clouds_layer2.png"
const WIDTH := 640.0
## name, atlas y, height, screen y, parallax, drift in logical px/s
const BANDS := [
	["distant", 0.0, 72.0, 59.0, 0.035, 0.7],
	["closer", 72.0, 96.0, 2.0, 0.130, 2.6],
	["storm", 168.0, 120.0, -3.0, 0.100, 4.6],
]

## Light, midtone and cool shadow for each cloud band.
static func cloud_palette(band: int, t: float, cover: Vector2) -> PackedColorArray:
	var night := WorldClock.night_amount(t)
	var twi := smoothstep(0.0, 1.0, twilight(t))
	var colors: Array[Color] = []
	if band == 2:
		colors = [Color("#a9aeb9"), Color("#626d80"), Color("#3d485e")]
		var dark: Array[Color] = [Color("#59617e"), Color("#343b55"), Color("#252b43")]
		var dusk: Array[Color] = [Color("#b58e96"), Color("#6d5c76"), Color("#48415f")]
		for i in 3:
			colors[i] = colors[i].lerp(dark[i], night).lerp(dusk[i], twi * 0.8)
	else:
		colors = [Color("#fff0d2"), Color("#d4dce0"), Color("#91a5bf")]
		var dark: Array[Color] = [Color("#8b98ba"), Color("#4c5679"), Color("#303957")]
		var dusk: Array[Color] = [Color("#e9b08b"), Color("#ae839e"), Color("#70618d")]
		for i in 3:
			colors[i] = colors[i].lerp(dark[i], night).lerp(dusk[i], twi * 0.92)

		var wet := clampf(cover.x + cover.y, 0.0, 1.0)
		var weather: Array[Color] = [
			Color("#b8bec7").lerp(Color("#626b86"), night),
			Color("#858f9f").lerp(Color("#414a65"), night),
			Color("#626e83").lerp(Color("#2c344e"), night)]
		for i in 3:
			colors[i] = colors[i].lerp(weather[i], wet * 0.7)

		if band == 0:
			var sky := sky_palette(t, cover)
			var haze := sky[1].lerp(sky[2], 0.38)
			var pale := haze.lerp(colors[0], 0.25)
			colors[0] = colors[0].lerp(pale, 0.38)
			colors[1] = colors[1].lerp(haze, 0.42)
			colors[2] = colors[2].lerp(haze, 0.50)
	return PackedColorArray(colors)

## Three colours for the continuous sky gradient: zenith, middle sky, horizon.
static func sky_palette(t: float, cover: Vector2) -> PackedColorArray:
	var night := WorldClock.night_amount(t)
	var twi := smoothstep(0.0, 1.0, twilight(t))
	var day := [Color("#426f9f"), Color("#78a4c2"), Color("#d5c5ad")]
	var dark := [Color("#0d1228"), Color("#1a2240"), Color("#343c5c")]
	var dusk := [Color("#292b59"), Color("#946487"), Color("#eab087")]
	if WorldClock.phase_at(t) == "dawn":
		dusk = [Color("#30365f"), Color("#9a708f"), Color("#edb9a0")]
	var overcast := [Color("#526071"), Color("#707e8c"), Color("#929da5")]
	var storm := [Color("#2e384d"), Color("#465268"), Color("#687487")]
	var out := PackedColorArray()
	for i in 3:
		var c: Color = (day[i] as Color).lerp(dark[i], night)
		c = c.lerp(dusk[i], twi * 0.96)
		var oc: Color = (overcast[i] as Color).lerp((dark[i] as Color).lerp(Color("#30384e"), 0.35), night)
		var sc: Color = (storm[i] as Color).lerp((dark[i] as Color).darkened(0.12), night)
		c = c.lerp(oc, clampf(cover.x, 0.0, 1.0) * 0.88)
		c = c.lerp(sc, clampf(cover.y, 0.0, 1.0) * 0.92)
		out.append(c)
	return out

## Landscape colours receive their haze once, in the landscape shader.
static func landscape_color(layer: String, t: float, cover: Vector2, biome := "ashwood") -> Color:
	var night := WorldClock.night_amount(t)
	var twi := smoothstep(0.0, 1.0, twilight(t))
	var day := Color("#6d8eaf")
	var dark := Color("#293451")
	var dusk := Color("#746b9b")
	if layer == "mid":
		day = Color("#4d687e")
		dark = Color("#1c233c")
		dusk = Color("#443650")
	elif layer == "near":
		day = Color("#354e60")
		dark = Color("#13182c")
		dusk = Color("#3d304e")
	var c := day.lerp(dark, night).lerp(dusk, twi * 0.9)
	match biome:
		"frost":
			c = c.lerp(Color("#b2c8d9").lerp(dark, night), 0.18)
		"palefen":
			c = c.lerp(Color("#547d78").lerp(dark, night), 0.20)
		"ashwood":
			c = c.lerp(Color("#687e78").lerp(dark, night), 0.10)
	var wet := clampf(cover.x + cover.y, 0.0, 1.0)
	c = c.lerp(Color("#3e4b60").lerp(dark, night), wet * (0.18 + 0.20 * cover.y))
	return c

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
