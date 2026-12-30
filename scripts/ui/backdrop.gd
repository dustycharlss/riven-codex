## Sky + parallax backdrop. Continuous atmospheric sky, with separate high clouds, distant ridges,
## lower cumulus, treeline and ruins, and near hills. Comfort pauses cloud drift; parallax ratios stay fixed.
extends Node2D

var camera: Camera2D
var world: World
var clock: WorldClock
var weather: Weather
var cloud_offsets := PackedFloat32Array()
var mist_drift := 0.0
const MIST_PARALLAX := 0.13
const MIST_DRIFT_SPEED := 3.2
var cloud_atlas: Texture2D
var _sky: Dictionary = {}

class PaintLayer extends Node2D:
	var bg: Node2D
	var kind: String

	func _draw() -> void:
		if bg != null:
			bg._paint_layer(self, kind)

const DEPTH_ORDER := ["sky", "upper_clouds", "far_clouds", "far", "cave_far", "storm_clouds", "lower_clouds", "mist", "mid", "cave_mid", "near", "cave_near"]
const DEPTH_LAYERS := {
	"far": Vector3(0.0, 84.0, 316.0),   # atlas row, screen start, height
	"mid": Vector3(316.0, 132.0, 268.0),
	"near": Vector3(584.0, 216.0, 184.0),
}
var depth_layers: Dictionary = {}

## Squid's static sky (assets/sky). Held on the node so the textures outlive the draw call.
func sky(name: String) -> Texture2D:
	if not _sky.has(name):
		var path := "res://assets/sky/%s.png" % name
		_sky[name] = HD.tex(path)   # 2x under assets/hd when present (batch 9)
	return _sky[name]

var last_far := Color.BLACK   # the far-layer colours drawn last frame (tests: haze reaches these, nothing else)
var last_mid := Color.BLACK
const FAR_PARALLAX := 0.08
const MID_PARALLAX := 0.2
## Whole-pixel scroll offsets retained for the legacy parallax helpers.
static func far_offset(cam_x: float) -> float:
	return fposmod(floorf(cam_x * FAR_PARALLAX), 64.0)
static func ridge_x0(cam_x: float, step := 8.0) -> float:
	return -fposmod(floorf(cam_x * MID_PARALLAX), step)

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cloud_offsets.resize(SkyAtmosphere.BANDS.size())
	cloud_offsets.fill(0.0)
	cloud_atlas = load(SkyAtmosphere.ATLAS)
	for kind: String in DEPTH_ORDER:
		var layer := PaintLayer.new()
		layer.name = "Depth_" + kind
		layer.bg = self
		layer.kind = kind
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if kind == "sky" or kind == "mist" or kind in ["far", "mid", "near", "far_clouds", "storm_clouds", "lower_clouds"]:
			var mat := ShaderMaterial.new()
			var shader_path := "res://shaders/landscape_depth.gdshader"
			if kind == "sky":
				shader_path = "res://shaders/sky_gradient.gdshader"
			elif kind in ["far_clouds", "storm_clouds", "lower_clouds"]:
				shader_path = "res://shaders/cloud_depth.gdshader"
			elif kind == "mist":
				shader_path = "res://shaders/depth_mist.gdshader"
			mat.shader = load(shader_path)
			layer.material = mat
		add_child(layer)
		depth_layers[kind] = layer

func _process(d: float) -> void:
	_update_bg(d)
	cloud_offsets = SkyAtmosphere.advance(cloud_offsets, d, SkyAtmosphere.coverage(weather), Settings.comfort())
	mist_drift = advance_mist(mist_drift, d, Settings.comfort())
	_queue_layers()

func _queue_layers() -> void:
	for layer: Node2D in depth_layers.values():
		layer.queue_redraw()

# ------------------------------------------------------------------ painted parallax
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
	return ResourceLoader.exists(BG_DIR + "depth/ashwood.png")

## Whole-pixel horizontal offset of a layer (the camera is snapped too, so nothing shimmers).
static func layer_offset(cam_x: float, layer: String) -> float:
	return -fposmod(floorf(cam_x * float(BG_SCROLL[layer])), BG_W)

func layer_tex(biome: String, layer: String) -> Texture2D:
	var k := biome + "/" + layer
	if not _bg.has(k):
		var p := BG_DIR + "%s_%s.png" % [biome, layer]
		_bg[k] = HD.tex(p)
	return _bg[k]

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

func depth_tex(biome: String) -> Texture2D:
	var k := biome + "/depth"
	if not _bg.has(k):
		_bg[k] = load(BG_DIR + "depth/" + biome + ".png")
	return _bg[k]

func _view_depth() -> float:
	if world == null or camera == null:
		return 0.0
	var cam := camera.global_position
	var surf := float(world.gen.surface[clampi(int(cam.x / World.TILE), 0, world.gen.width - 1)] * World.TILE)
	return clampf((cam.y - surf) / 300.0, 0.0, 1.0)

static func landscape_haze(layer: String, depth: float) -> Vector2:
	if not Settings.haze:
		return Vector2.ZERO
	var h := Vector2.ZERO
	match layer:
		"far": h = Vector2(0.18, 0.40)
		"mid": h = Vector2(0.06, 0.28)
		"near": h = Vector2(0.0, 0.12)
	return h * (1.0 - depth)

static func advance_mist(drift: float, delta: float, comfort: bool) -> float:
	if comfort or delta <= 0.0:
		return drift
	return fposmod(drift + MIST_DRIFT_SPEED * delta, 4096.0)

func mist_color(t: float, cover: Vector2, biome: String, depth: float) -> Color:
	var night := WorldClock.night_amount(t)
	var twi := SkyAtmosphere.twilight(t)
	var c := Color("#d7c6d4").lerp(Color("#6d7ea6"), night)
	c = c.lerp(Color("#e2b39a"), twi * 0.72)
	match biome:
		"frost":
			c = c.lerp(Color("#c5d7e6"), 0.38)
		"palefen":
			c = c.lerp(Color("#b7cfc4"), 0.32)
		"cutstone":
			c = c.lerp(Color("#c9c2d2"), 0.22)
		_:
			c = c.lerp(Color("#dcc4b4"), 0.16)
	var wet := clampf(cover.x + cover.y, 0.0, 1.0)
	c = c.lerp(Color("#9aa6b6").lerp(Color("#4c5870"), night), wet * 0.45)
	c = c.lerp(Color("#1a1620"), depth * 0.55)
	return c

func _paint_mist(c: Node2D, vs: Vector2, cam: Vector2, depth: float) -> void:
	if depth >= 0.92:
		return
	var t := clock.clock_s if clock else 120.0
	var cover := SkyAtmosphere.coverage(weather)
	var biome := bg_key if bg_key != "" else "ashwood"
	var col := mist_color(t, cover, biome, depth)
	if bg_prev != "" and bg_fade < 1.0:
		col = mist_color(t, cover, bg_prev, depth).lerp(col, bg_fade)
	var opacity := 0.42 * (1.0 - depth)
	opacity *= 1.0 + 0.18 * clampf(cover.x + cover.y, 0.0, 1.0)
	var mat := c.material as ShaderMaterial
	mat.set_shader_parameter("mist_color", col)
	mat.set_shader_parameter("opacity", opacity)
	var scroll := cam.x * MIST_PARALLAX + mist_drift
	mat.set_shader_parameter("drift", scroll)
	c.draw_rect(Rect2(Vector2.ZERO, vs), Color.WHITE)

func _paint_landscape(c: Node2D, layer: String, vs: Vector2, cam: Vector2, depth: float) -> void:
	if not has_bg() or depth >= 1.0:
		return
	var t := clock.clock_s if clock else 120.0
	var cover := SkyAtmosphere.coverage(weather)
	var biome := bg_key if bg_key != "" else "ashwood"
	var body := SkyAtmosphere.landscape_color(layer, t, cover, biome)
	var transition := bg_prev != "" and bg_fade < 1.0
	if transition:
		body = SkyAtmosphere.landscape_color(layer, t, cover, bg_prev).lerp(body, bg_fade)
	var palette := SkyAtmosphere.sky_palette(t, cover)
	var horizon := palette[2].lerp(palette[1], 0.48)
	var hz := landscape_haze(layer, depth)
	var mat := c.material as ShaderMaterial
	mat.set_shader_parameter("body_color", body.lerp(Color("#0b0910"), depth * 0.65))
	mat.set_shader_parameter("haze_color", horizon)
	mat.set_shader_parameter("haze_top", hz.x)
	mat.set_shader_parameter("haze_bottom", hz.y)
	mat.set_shader_parameter("haze_start", 105.0 if layer == "far" else (165.0 if layer == "mid" else 225.0))
	mat.set_shader_parameter("haze_end", 225.0 if layer == "far" else 255.0)

	var shown := body.lerp(horizon, hz.x)
	if layer == "far":
		last_far = Color(shown, hz.x)
	elif layer == "mid":
		last_mid = Color(shown, hz.x)

	if transition:
		_draw_depth_texture(c, bg_prev, layer, vs, cam, (1.0 - depth) * (1.0 - bg_fade))
	_draw_depth_texture(c, biome, layer, vs, cam, (1.0 - depth) * (bg_fade if transition else 1.0))
	if layer == "near":
		_update_glow(vs, cam, depth)

func _draw_depth_texture(c: Node2D, biome: String, layer: String, vs: Vector2, cam: Vector2, alpha: float) -> void:
	var tex := depth_tex(biome)
	if tex == null or alpha <= 0.003:
		return
	var surf_px := cam.y
	if world:
		var cx := clampi(int(cam.x / World.TILE), 0, world.gen.width - 1)
		surf_px = float(world.gen.surface[cx] * World.TILE)
	var vy := roundf(clampf((surf_px - cam.y) * float(BG_VSCROLL[layer]), -BG_VMAX, BG_VMAX))
	var r: Vector3 = DEPTH_LAYERS[layer]
	var y := vs.y - BG_H + vy + r.y
	var x := layer_offset(cam.x, layer)
	while x < vs.x:
		c.draw_texture_rect_region(tex, Rect2(x, y, BG_W, r.z), Rect2(0, r.x, BG_W, r.z), Color(1, 1, 1, alpha))
		x += BG_W

func _paint_cave(c: Node2D, layer: String, vs: Vector2, cam: Vector2, depth: float) -> void:
	if depth <= 0.0 or not has_bg():
		return
	var tex := layer_tex("caves", layer)
	if tex == null:
		return
	var x := layer_offset(cam.x, layer)
	while x < vs.x:
		c.draw_texture(tex, Vector2(x, vs.y - BG_H), Color(1, 1, 1, depth))
		x += BG_W

## Squid's sun_disc_e (gapfix): the sun's core in the bloom pass. Additive, steady, only while Bloom is on (and the
## tier has bloom); its texture is the disc's own colours with the mask as alpha, so only the core / disc brighten.
var _sun_glow: Sprite2D
func _update_sun_glow(sun_a: float) -> void:
	var on: bool = bool(RenderFX.features().bloom) and Settings.bloom_amt() > 0.01 and sun_a > 0.01 and ResourceLoader.exists("res://assets/sky/sun_disc_e.png")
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
		move_child(_sun_glow, (depth_layers["far"] as Node).get_index())
	_sun_glow.visible = true
	_sun_glow.modulate = Color(1, 1, 1, RenderFX.BLOOM_ALPHA * Settings.bloom_amt() * sun_a)

## Glow-moss halo on the caves near layer (caves_near_e): additive, steady, Bloom-only, off on the low tier.
func _update_glow(vs: Vector2, cam: Vector2, depth: float) -> void:
	var on: bool = bool(RenderFX.features().bloom) and Settings.bloom_amt() > 0.01 and depth > 0.0 and ResourceLoader.exists(BG_DIR + "caves_near_e.png") and HD.hd_path(BG_DIR + "caves_near.png") == ""   # 2x moss is dull: no halo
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
		_glow.modulate = Color(1, 1, 1, RenderFX.BLOOM_ALPHA * Settings.bloom_amt() * depth)
		_glow.queue_redraw()

func _draw_parallax_clouds(c: Node2D, i: int, vs: Vector2, cam: Vector2, depth: float) -> void:
	if cloud_atlas == null or depth >= 0.9:
		return
	var t := clock.clock_s if clock else 120.0
	var cover := SkyAtmosphere.coverage(weather)
	var alpha := 1.0 - depth
	match i:
		0:
			alpha *= lerpf(0.78, 0.90, maxf(cover.x, cover.y))
		1:
			alpha *= 0.98
		2:
			alpha *= clampf(cover.x * 0.65 + cover.y, 0.0, 1.0)
			if not Settings.weather_visuals:
				alpha = 0.0
	if alpha <= 0.001:
		return

	var palette := SkyAtmosphere.cloud_palette(i, t, cover)
	var mat := c.material as ShaderMaterial
	mat.set_shader_parameter("light_color", palette[0])
	mat.set_shader_parameter("mid_color", palette[1])
	mat.set_shader_parameter("shadow_color", palette[2])
	mat.set_shader_parameter("opacity", alpha)

	var vertical := 0.0
	if world:
		var cx := clampi(int(cam.x / World.TILE), 0, world.gen.width - 1)
		vertical = roundf(clampf((float(world.gen.surface[cx] * World.TILE) - cam.y) * 0.02, -12.0, 12.0) * 2.0) / 2.0
	var b: Array = SkyAtmosphere.BANDS[i]
	var drift := cloud_offsets[i] if i < cloud_offsets.size() else 0.0
	var x := SkyAtmosphere.screen_offset(i, cam.x, drift)
	var y := float(b[3]) + vertical
	while x < vs.x:
		for r: Rect2 in SkyCloudRects.RECTS[i]:
			var dx := x + r.position.x
			if dx >= vs.x or dx + r.size.x <= 0.0:
				continue
			var src := Rect2(r.position + Vector2(0, float(b[1])), r.size)
			c.draw_texture_rect_region(cloud_atlas, Rect2(Vector2(dx, y + r.position.y), r.size), src)
		x += SkyAtmosphere.WIDTH

func _paint_layer(c: Node2D, kind: String) -> void:
	var vs := HD.view_size(get_viewport())
	var cam := camera.global_position if camera else Vector2.ZERO
	var depth := _view_depth()
	var t := clock.clock_s if clock else 120.0
	var night := WorldClock.night_amount(t)
	var cover := SkyAtmosphere.coverage(weather)

	match kind:
		"sky":
			var pal := SkyAtmosphere.sky_palette(t, cover)
			var mat := c.material as ShaderMaterial
			mat.set_shader_parameter("top_color", pal[0])
			mat.set_shader_parameter("mid_color", pal[1])
			mat.set_shader_parameter("horizon_color", pal[2])
			var twi := SkyAtmosphere.twilight(t)
			var glow := Color("#eee0be").lerp(Color("#68749c"), night)
			glow = glow.lerp(Color("#f0bd8c"), twi)
			mat.set_shader_parameter("glow_color", glow)
			mat.set_shader_parameter("glow_position", Vector2(488.0, 112.0 + 65.0 * twi))
			var strength := lerpf(0.18, 0.06, night) + twi * 0.20
			strength *= 1.0 - 0.65 * clampf(cover.x + cover.y, 0.0, 1.0)
			mat.set_shader_parameter("glow_strength", strength)
			mat.set_shader_parameter("cave_depth", depth)
			c.draw_rect(Rect2(Vector2.ZERO, vs), Color.WHITE)
		"upper_clouds":
			# Static sun and moon discs cross-fade over dusk and dawn.
			if depth >= 0.9 and _sun_glow:
				_sun_glow.visible = false
			if depth < 0.9:
				var a := 1.0 - depth
				var sun := sky("sun_disc")
				var moon := sky("moon_disc")
				if sun and moon:
					c.draw_texture(sun, Vector2(488, 70) - Vector2(20, 20), Color(1, 1, 1, (1.0 - night) * a))
					_update_sun_glow((1.0 - night) * a)
					c.draw_texture(moon, Vector2(150, 62) - Vector2(16, 16), Color(1, 1, 1, night * a))
				else:
					_update_sun_glow(0.0)
					c.draw_circle(Vector2(vs.x * 0.78, vs.y * 0.2), 14.0, Color(1.0, 0.92, 0.7, (1.0 - night) * a))
					c.draw_circle(Vector2(vs.x * 0.22, vs.y * 0.18), 9.0, Color(0.88, 0.9, 1.0, night * a))
		"far_clouds":
			_draw_parallax_clouds(c, 0, vs, cam, depth)
		"storm_clouds":
			_draw_parallax_clouds(c, 2, vs, cam, depth)
		"lower_clouds":
			_draw_parallax_clouds(c, 1, vs, cam, depth)
		"mist":
			_paint_mist(c, vs, cam, depth)
		"far", "mid", "near":
			_paint_landscape(c, kind, vs, cam, depth)
		"cave_far", "cave_mid", "cave_near":
			_paint_cave(c, kind.trim_prefix("cave_"), vs, cam, depth)
