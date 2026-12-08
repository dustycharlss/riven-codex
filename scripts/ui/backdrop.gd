## Sky + parallax backdrop. Squid's per-biome layers (assets/bg/<biome>_{far,mid,near}.png, 640x360, wrap horizontally,
## no baked haze) when present, else the old procedural ruins / hills. Comfort: slow fixed scroll (far 0.08, mid 0.2,
## near 0.3 — capped below Squid's 0.4 suggestion for the user), whole-pixel offsets, a 2 s cross-fade between biomes,
## haze drawn in code on far / mid only (Settings.haze), nothing animates.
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
		_sky[name] = HD.tex(path)   # 2x under assets/hd when present (batch 9)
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

func _process(d: float) -> void:
	_update_bg(d)
	queue_redraw()

# ------------------------------------------------------------------ painted parallax (refine step 2)
const BG_DIR := "res://assets/bg/"
const BG_W := 640.0
const BG_H := 360.0
const BG_SCROLL := {"far": 0.08, "mid": 0.2, "near": 0.3}   # near: Squid suggested 0.4; capped at 0.3 for comfort
const BG_VSCROLL := {"far": 0.03, "mid": 0.06, "near": 0.1}  # gentle vertical drift, clamped to +-BG_VMAX
const BG_VMAX := 40.0
const BG_FADE_S := 2.0
const NEAR_GLOW := Color(0.37, 0.71, 0.6)   # glow-moss (caves_near_e) halo tint, Bloom only
var bg_key := ""          # current surface biome set
var bg_prev := ""         # the set fading out
var bg_fade := 1.0        # 0 -> 1 over BG_FADE_S
var _bg: Dictionary = {}  # "biome/layer" -> Texture2D (only the sets in use stay loaded)
var _sil: Dictionary = {} # "biome/layer" -> white silhouette (same alpha) for the code haze
var _glow: Node2D

static func biome_key(bio: int) -> String:
	match bio:
		WorldGen.Biome.CUTSTONE: return "cutstone"
		WorldGen.Biome.FROST: return "frost"
		WorldGen.Biome.PALEFEN:   # batch 9 HD: Squid's new Pale Fen backdrop exists at 2x only
			if HD.hd_path(BG_DIR + "palefen_far.png") != "":
				return "palefen"
	return "ashwood"

func has_bg() -> bool:
	return ResourceLoader.exists(BG_DIR + "ashwood_far.png")

## Whole-pixel horizontal offset of a layer (the camera is snapped too, so nothing shimmers).
static func layer_offset(cam_x: float, layer: String) -> float:
	return -fposmod(floorf(cam_x * float(BG_SCROLL[layer])), BG_W)

func layer_tex(biome: String, layer: String) -> Texture2D:
	var k := biome + "/" + layer
	if not _bg.has(k):
		var p := BG_DIR + "%s_%s.png" % [biome, layer]
		_bg[k] = HD.tex(p)
	return _bg[k]

func _silhouette(biome: String, layer: String) -> Texture2D:
	var k := biome + "/" + layer
	if not _sil.has(k):
		var t := layer_tex(biome, layer)
		if t == null:
			_sil[k] = null
		else:
			var img := t.get_image()
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			img.adjust_bcs(1000.0, 1.0, 0.0)   # rgb -> white (Squid's art has no pure black), alpha untouched
			_sil[k] = ImageTexture.create_from_image(img)
	return _sil[k]

## Biome sets currently held in memory (tests: only the sets on screen stay loaded).
func loaded_sets() -> Array:
	var out: Array = []
	for k: String in _bg.keys():
		var b := k.get_slice("/", 0)
		if not b in out:
			out.append(b)
	return out

func _update_bg(d: float) -> void:
	if world == null or camera == null or not has_bg():
		return
	var cx := clampi(int(camera.global_position.x / World.TILE), 0, world.gen.width - 1)
	var want := biome_key(world.gen.biome_at(cx))
	if bg_key == "":
		bg_key = want
	elif want != bg_key:
		bg_prev = bg_key
		bg_key = want
		bg_fade = 0.0
	if bg_fade < 1.0:
		bg_fade = minf(bg_fade + d / BG_FADE_S, 1.0)
		if bg_fade >= 1.0:
			bg_prev = ""
	var keep := [bg_key, bg_prev, "caves"]
	for k: String in _bg.keys():
		if not k.get_slice("/", 0) in keep:
			_bg.erase(k)
			_sil.erase(k)

func _draw_layer(biome: String, layer: String, vs: Vector2, cam: Vector2, surf_px: float, mod: Color, haze: float, horizon: Color) -> void:
	var t := layer_tex(biome, layer)
	if t == null or mod.a <= 0.003:
		return
	var vy := 0.0 if biome == "caves" else roundf(clampf((surf_px - cam.y) * float(BG_VSCROLL[layer]), -BG_VMAX, BG_VMAX))
	var y := vs.y - BG_H + vy
	var x := layer_offset(cam.x, layer)
	var sil := _silhouette(biome, layer) if haze > 0.001 else null
	while x < vs.x:
		draw_texture(t, Vector2(x, y), mod)
		if sil:   # code haze: lerp toward the horizon colour where the layer is opaque (toggle-able, static)
			draw_texture(sil, Vector2(x, y), Color(horizon.r, horizon.g, horizon.b, haze * mod.a))
		x += BG_W

func _draw_bg_layers(vs: Vector2, cam: Vector2, depth: float, horizon: Color) -> void:
	var cx := clampi(int(cam.x / World.TILE), 0, world.gen.width - 1)
	var surf_px := float(world.gen.surface[cx] * World.TILE)
	var day := WorldClock.surface_color(clock.clock_s) if clock else Color.WHITE
	var surf_a := 1.0 - depth
	last_far = Color(0, 0, 0, 0)
	for layer: String in ["far", "mid", "near"]:
		var hz := RenderFX.haze_amount(layer) * (1.0 - depth)
		if bg_prev != "" and bg_fade < 1.0:
			_draw_layer(bg_prev, layer, vs, cam, surf_px, Color(day.r, day.g, day.b, surf_a * (1.0 - bg_fade)), hz, horizon)
		_draw_layer(bg_key, layer, vs, cam, surf_px, Color(day.r, day.g, day.b, surf_a * (bg_fade if bg_prev != "" else 1.0)), hz, horizon)
		if depth > 0.0:
			_draw_layer("caves", layer, vs, cam, surf_px, Color(1, 1, 1, depth), RenderFX.haze_amount(layer) * 0.5 * depth, Color(0.1, 0.09, 0.14))
		if layer == "far":
			last_far = Color(horizon, hz)
		elif layer == "mid":
			last_mid = Color(horizon, hz)
	_update_glow(vs, cam, depth)

## Squid's sun_disc_e (gapfix): the sun's core in the bloom pass. Additive, steady, only while Bloom is on (and the
## tier has bloom); its texture is the disc's own colours with the mask as alpha, so only the core / disc brighten.
var _sun_glow: Sprite2D
func _update_sun_glow(sun_a: float) -> void:
	var on: bool = bool(RenderFX.features().bloom) and Settings.bloom > 0.01 and sun_a > 0.01 and ResourceLoader.exists("res://assets/sky/sun_disc_e.png")
	if not on:
		if _sun_glow:
			_sun_glow.visible = false
		return
	if _sun_glow == null:
		var src := sky("sun_disc").get_image()
		var em := HD.tex("res://assets/sky/sun_disc_e.png").get_image()   # batch 9 HD: same scale as sky("sun_disc")
		if src.is_compressed(): src.decompress()
		if em.is_compressed(): em.decompress()
		src.convert(Image.FORMAT_RGBA8)
		for y in src.get_height():
			for x in src.get_width():
				var c := src.get_pixel(x, y)
				src.set_pixel(x, y, Color(c.r, c.g, c.b, em.get_pixel(x, y).r * c.a))
		_sun_glow = Sprite2D.new()
		_sun_glow.name = "SunGlow"
		_sun_glow.texture = ImageTexture.create_from_image(src)
		_sun_glow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_sun_glow.position = Vector2(488, 70)
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_sun_glow.material = m
		add_child(_sun_glow)
	_sun_glow.visible = true
	_sun_glow.modulate = Color(1, 1, 1, RenderFX.BLOOM_ALPHA * clampf(Settings.bloom, 0.0, 1.0) * sun_a)

## Glow-moss halo on the caves near layer (caves_near_e): additive, steady, Bloom-only, off on the low tier.
func _update_glow(vs: Vector2, cam: Vector2, depth: float) -> void:
	var on: bool = bool(RenderFX.features().bloom) and Settings.bloom > 0.01 and depth > 0.0 and ResourceLoader.exists(BG_DIR + "caves_near_e.png") and HD.hd_path(BG_DIR + "caves_near.png") == ""   # 2x moss is dull: no halo
	if _glow == null:
		_glow = Node2D.new()
		_glow.name = "NearGlow"
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_glow.material = m
		_glow.draw.connect(func():
			var t: Texture2D = layer_tex("caves", "near_e")
			if t == null:
				return
			var gx := layer_offset(camera.global_position.x if camera else 0.0, "near")
			var gvs := HD.view_size(get_viewport())
			while gx < gvs.x:
				_glow.draw_texture(t, Vector2(gx, gvs.y - BG_H), Color(NEAR_GLOW, 1.0))
				gx += BG_W)
		add_child(_glow)
	_glow.visible = on
	if on:
		_glow.modulate = Color(1, 1, 1, RenderFX.BLOOM_ALPHA * clampf(Settings.bloom, 0.0, 1.0) * depth)
		_glow.queue_redraw()

func _draw() -> void:
	var vs := HD.view_size(get_viewport())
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
	if depth >= 0.9 and _sun_glow:
		_sun_glow.visible = false
	if depth < 0.9:
		var a := 1.0 - depth
		var sun := sky("sun_disc")
		var moon := sky("moon_disc")
		if sun and moon:
			draw_texture(sun, Vector2(488, 70) - Vector2(20, 20), Color(1, 1, 1, (1.0 - night) * a))
			_update_sun_glow((1.0 - night) * a)
			draw_texture(moon, Vector2(150, 62) - Vector2(16, 16), Color(1, 1, 1, night * a))
		else:
			_update_sun_glow(0.0)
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
	if has_bg():
		_draw_bg_layers(vs, cam, depth, top.lerp(bot, 0.55))
		return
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
