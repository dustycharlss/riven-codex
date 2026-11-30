## Lit pixel-art rendering support (Squid's art pass drops straight in; pivots + atlas coords unchanged).
##  - Per-tile variants by a deterministic position hash (pick()).
##  - Normal maps: lit(tex, path) wraps a texture in a CanvasTexture with `<path>_n.png` as its normal map when that
##    file exists (flat fallback = the plain texture). Filter is always nearest.
##  - Per-biome grade (shaders/world_grade.gdshader): one 16^3 LUT strip per biome (assets/luts/<biome>.png, 256x16),
##    identity when missing, blended across biome borders by a soft per-column weight map.
##  - Emissive-only bloom halos (Lights), a soft top-left DirectionalLight2D on the surface, haze on far parallax only.
##  - Tiers: "full" (desktop), "mobile" (phones / mobile web: same features), "low" (no normal maps, bloom or LUT).
##    Settings.gfx_quality "auto" picks full / mobile and drops a phone to low once if it runs over budget.
## Comfort: nothing here animates. Grades, halos and haze are static; the sun light eases with the sky (seconds).
class_name RenderFX
extends RefCounted

const BIOME_LUTS := ["ashwood", "cutstone", "frost"]   # LUT rows follow WorldGen.Biome order
const LUT_SIZE := 16
const FRAME_BUDGET_MS := 16.7                          # 60 fps target on phones
const FALLBACK_MS := 22.0                              # avg over FALLBACK_WINDOW_S above this -> low tier (once)
const FALLBACK_WINDOW_S := 5.0
const SUN_ENERGY := 0.14                               # soft: a touch of top-left light, never a flash
const SUN_COLOR := Color(1.0, 0.93, 0.82)
const SUN_HEIGHT := 0.55
const SUN_ROTATION := -PI * 0.25  # DirectionalLight2D shines along +Y; -PI/4 turns that to down-right = light from the top left

static var auto_low := false      # set by the perf watchdog (auto tier on a phone that ran over budget)
static var force_tier := ""       # tests / perf runs: "full" | "mobile" | "low"
static var _lit_cache: Dictionary = {}

# ------------------------------------------------------------------ variants
## 32-bit integer mix of a cell (and a salt per use), stable across runs and platforms.
static func pos_hash(c: Vector2i, salt := 0) -> int:
	var h := (c.x * 374761393 + c.y * 668265263 + salt * 1274126177) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1103515245) & 0xFFFFFFFF
	return (h ^ (h >> 16)) & 0x7FFFFFFF

## Variant index 0..n-1 for a cell.
static func pick(c: Vector2i, n: int, salt := 0) -> int:
	return 0 if n <= 1 else pos_hash(c, salt) % n

# ------------------------------------------------------------------ tiers
static func is_mobile_platform() -> bool:
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		return true
	return OS.has_feature("web") and (OS.has_feature("web_android") or OS.has_feature("web_ios"))

static func tier() -> String:
	if force_tier != "":
		return force_tier
	match String(Settings.gfx_quality):
		"low": return "low"
		"full": return "full"
	if is_mobile_platform():
		return "low" if auto_low else "mobile"
	return "full"

static func features(t := "") -> Dictionary:
	var tt := tier() if t == "" else t
	var rich: bool = tt != "low"
	return {"tier": tt, "normals": rich, "bloom": rich, "lut": rich, "sun": rich}

# ------------------------------------------------------------------ normal maps
## Normal map path for an art file: foo.png -> foo_n.png.
static func normal_path(path: String) -> String:
	return path.get_basename() + "_n.png" if path != "" else ""

## The texture to draw: a CanvasTexture (diffuse + Squid's _n.png normal map, nearest) when a normal map exists and
## the tier allows it, else the plain texture (flat fallback: lights still work, just without relief).
static func lit(tex: Texture2D, path: String) -> Texture2D:
	if tex == null or not features().normals:
		return tex
	var np := normal_path(path)
	if np == "" or not ResourceLoader.exists(np):
		return tex
	var key := path
	if not _lit_cache.has(key):
		var ct := CanvasTexture.new()
		ct.diffuse_texture = tex
		ct.normal_texture = load(np)
		ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ct.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		_lit_cache[key] = ct
	return _lit_cache[key]

## Load an art file through lit() (sprite loaders use this).
static func load_lit(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return lit(load(path), path)

## The plain diffuse texture behind lit() (low tier swaps back to these).
static func flat(t: Texture2D) -> Texture2D:
	return (t as CanvasTexture).diffuse_texture if t is CanvasTexture else t

# ------------------------------------------------------------------ biome grade (LUT)
## Identity LUT strip: LUT_SIZE slices of LUT_SIZE x LUT_SIZE side by side (256 x 16): x = b*16 + r, y = g.
static var _identity: Image
static func identity_lut() -> Image:
	if _identity != null:
		return _identity
	var n := LUT_SIZE
	var img := Image.create(n * n, n, false, Image.FORMAT_RGBA8)
	for b in n:
		for g in n:
			for r in n:
				img.set_pixel(b * n + r, g, Color(r / float(n - 1), g / float(n - 1), b / float(n - 1), 1.0))
	_identity = img
	return img

## The biome's LUT strip (assets/luts/<biome>.png, 256x16) or identity. True in [1] when it is a real grade.
static func biome_lut(biome: String) -> Array:
	var p := "res://assets/luts/%s.png" % biome
	if ResourceLoader.exists(p):
		var img: Image = (load(p) as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		if img.get_width() == LUT_SIZE * LUT_SIZE and img.get_height() == LUT_SIZE:
			return [img, true]
	return [identity_lut(), false]

## All biome LUTs stacked (rows of LUT_SIZE px, WorldGen.Biome order).
static func lut_atlas() -> Image:
	var n := LUT_SIZE
	var atlas := Image.create(n * n, n * BIOME_LUTS.size(), false, Image.FORMAT_RGBA8)
	for i in BIOME_LUTS.size():
		atlas.blit_rect(biome_lut(BIOME_LUTS[i])[0], Rect2i(0, 0, n * n, n), Vector2i(0, i * n))
	return atlas

## CPU reference of the shader's lookup (tests): bilinear in r / g inside a slice, linear between b slices.
static func lut_apply(lut: Image, c: Color, row := 0) -> Color:
	var n := LUT_SIZE
	var bf := c.b * (n - 1)
	var b0 := floori(bf)
	var b1 := mini(b0 + 1, n - 1)
	var c0 := _bilerp(lut, b0 * n, row * n, c.r * (n - 1), c.g * (n - 1))
	var c1 := _bilerp(lut, b1 * n, row * n, c.r * (n - 1), c.g * (n - 1))
	return c0.lerp(c1, bf - b0)

static func _bilerp(img: Image, ox: int, oy: int, x: float, y: float) -> Color:
	var x0 := floori(x)
	var y0 := floori(y)
	var x1 := mini(x0 + 1, LUT_SIZE - 1)
	var y1 := mini(y0 + 1, LUT_SIZE - 1)
	var top := img.get_pixel(ox + x0, oy + y0).lerp(img.get_pixel(ox + x1, oy + y0), x - x0)
	var bot := img.get_pixel(ox + x0, oy + y1).lerp(img.get_pixel(ox + x1, oy + y1), x - x0)
	return top.lerp(bot, y - y0)

## Per-column biome weights (R = Ashwood, G = Cutstone, B = Frost), softened over BLEND_COLS so a border cross-fades.
const BLEND_COLS := 6
static func biome_weights(gen: WorldGen) -> Image:
	var w := gen.width
	var img := Image.create(w, 1, false, Image.FORMAT_RGBA8)
	for x in w:
		var acc := [0.0, 0.0, 0.0]
		var n := 0
		for dx in range(-BLEND_COLS, BLEND_COLS + 1):
			var xx := clampi(x + dx, 0, w - 1)
			acc[clampi(int(gen.biome[xx]), 0, 2)] += 1.0
			n += 1
		img.set_pixel(x, 0, Color(acc[0] / n, acc[1] / n, acc[2] / n, 1.0))
	return img

static func any_real_lut() -> bool:
	for b: String in BIOME_LUTS:
		if ResourceLoader.exists("res://assets/luts/%s.png" % b):
			return true
	return false

## The world grade material (shared by every chunk layer), or null when the tier skips it.
static func grade_material(gen: WorldGen) -> ShaderMaterial:
	if not features().lut:
		return null
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/world_grade.gdshader")
	m.set_shader_parameter("lut_atlas", ImageTexture.create_from_image(lut_atlas()))
	m.set_shader_parameter("biome_map", ImageTexture.create_from_image(biome_weights(gen)))
	m.set_shader_parameter("world_px_width", float(gen.width * World.TILE))
	m.set_shader_parameter("lut_rows", float(BIOME_LUTS.size()))
	m.set_shader_parameter("strength", 1.0)
	return m

# ------------------------------------------------------------------ bloom (emissive masks only)
const BLOOM_ALPHA := 0.42
## Emissive mask for a light kind: Squid's `<light art>_e.png` when present, else a small soft flame-sized disc.
static func emissive_mask(kind: String) -> Texture2D:
	var p := "res://assets/house/lights/%s_e.png" % kind
	if ResourceLoader.exists(p):
		return load(p)
	if not _lit_cache.has("_halo"):
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.86, 0.6, 1.0))
		g.set_color(1, Color(1.0, 0.6, 0.3, 0.0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 32
		gt.height = 32
		_lit_cache["_halo"] = gt
	return _lit_cache["_halo"]

## A steady additive halo over the emissive part of a light (hidden at Bloom 0 or on the low tier).
static func make_halo(kind: String, at: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.name = "Bloom"
	s.texture = emissive_mask(kind)
	s.position = at
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	s.material = mat
	s.add_to_group("bloom_halos")
	apply_halo(s)
	return s

static func apply_halo(s: Sprite2D) -> void:
	var on: bool = bool(features().bloom) and Settings.bloom > 0.01
	s.visible = on
	s.modulate = Color(1, 1, 1, BLOOM_ALPHA * clampf(Settings.bloom, 0.0, 1.0))

# ------------------------------------------------------------------ haze (far parallax only)
const HAZE_FAR := 0.35    # far ruins
const HAZE_MID := 0.16    # burnt hills
static func haze_amount(layer: String) -> float:
	if not Settings.haze:
		return 0.0
	match layer:
		"far": return HAZE_FAR
		"mid": return HAZE_MID
	return 0.0   # the world and anything near never gets haze

# ------------------------------------------------------------------ pixel snapping
static func snap(v: Vector2) -> Vector2:
	return v.round()
