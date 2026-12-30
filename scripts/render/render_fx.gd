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

const BIOME_LUTS := ["ashwood", "cutstone", "frost", "caves", "palefen"]   # rows 0-2 follow WorldGen.Biome 0-2; 3 = caves; 4 = Pale Fen (residual weight)
const CAVE_GRADE_FROM := 3   # cells below the column's surface where the caves grade starts / is full
const CAVE_GRADE_FULL := 8
## The caves LUT ("indigo shadows") at full strength read bluer than Squid's cave previews (frost_cave B/R 1.45 vs
## 1.28); 0.4 keeps its glow-moss lift with less indigo.
const CAVE_GRADE_STRENGTH := 0.4
const LUT_SIZE := 16
const UI_CAP := 246.0 / 255.0   # Reduced Motion / Comfort only: every screen pixel, text and HUD included

static var comfort_on := false   # mirrored from Settings.reduce_motion

## True while the optional Reduced Motion / Comfort mode is on.
static func comfort() -> bool:
	return comfort_on

## A label's font colour, remembered so toggling comfort mode can re-cap or restore it.
static func set_font_col(l: Control, c: Color) -> void:
	l.set_meta("ui_col", c)
	l.add_theme_color_override("font_color", ui_col(c))

## A UI / text colour held at the cap in comfort mode: the brightest channel scaled down to 246, hue kept (alpha untouched).
static func ui_col(c: Color) -> Color:
	if not comfort():
		return c
	return capped(c)

static func capped(c: Color) -> Color:
	var m := maxf(c.r, maxf(c.g, c.b))
	if m <= UI_CAP:
		return c
	var k := UI_CAP / m
	return Color(c.r * k, c.g * k, c.b * k, c.a)

## Every colour item of a theme held at the cap (Godot's default theme draws pressed / hover-pressed button text and
## selections at pure white). Returns how many it changed.
static func cap_theme(th: Theme) -> int:
	if th == null:
		return 0
	var orig: Dictionary = th.get_meta("cap_orig", {})
	for k: Array in orig:   # back to the uncapped colours first, so toggling off restores them
		th.set_color(k[0], k[1], orig[k])
	orig = {}
	if comfort():
		for t in th.get_color_type_list():
			for c in th.get_color_list(t):
				var v := th.get_color(c, t)
				var w := capped(v)
				if w != v:
					orig[[c, t]] = v
					th.set_color(c, t, w)
	th.set_meta("cap_orig", orig)
	return orig.size()

## Re-apply (or lift) the theme cap on every theme in use.
static func refresh_themes(tree: SceneTree) -> void:
	cap_theme(ThemeDB.get_default_theme())
	cap_theme(ThemeDB.get_project_theme())
	if tree == null or tree.root == null:
		return
	var seen := {}
	var stack: Array = [tree.root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control and n.has_meta("ui_col"):
			(n as Control).add_theme_color_override("font_color", ui_col(n.get_meta("ui_col")))
		if n is CanvasItem:
			(n as CanvasItem).queue_redraw()
		if n is Control and (n as Control).theme != null and not seen.has((n as Control).theme):
			seen[(n as Control).theme] = true
			cap_theme((n as Control).theme)
		stack.append_array(n.get_children())
const FRAME_BUDGET_MS := 16.7                          # 60 fps target on phones
const FALLBACK_MS := 22.0                              # avg over FALLBACK_WINDOW_S above this -> low tier (once)
const FALLBACK_WINDOW_S := 5.0
## Chaz (item 3): with Squid's normal maps in, the top-left key light is ~0.8 (#ffeecc, height 0.6) over a cooler,
## lower day ambient (Squid's #8088ad idea), so lit faces read and shadow sides fall back. Without normal maps it stays
## the old soft 0.14 over the full ambient (flat art would just wash out).
const SUN_ENERGY_FLAT := 0.14
const SUN_ENERGY_LIT := 0.8
const SUN_COLOR := Color(1.0, 0.933, 0.8)
const SUN_HEIGHT := 0.6
const SUN_AMBIENT := Color(0.56, 0.58, 0.70)   # day ambient multiplier while the full sun is up (lerped by sun strength)
## PointLight2D height over normal-mapped art (px). At the default 0 a light skims flat faces (N.L = 0) and the
## refined fills go dark; at 2.5 tiles flat faces keep most of the light and bevels still read.
const POINT_LIGHT_HEIGHT := 160.0
const HIGHLIGHT_CAP := 246                      # Squid's light budget: no non-flame pixel above this on screen

## CPU reference of shaders/highlight_cap.gdshader (tests): the brightest channel eased into [knee, cap], hue kept.
const CAP_KNEE := 0.86
static func cap_color(c: Color) -> Color:
	var cap := HIGHLIGHT_CAP / 255.0
	var m := maxf(c.r, maxf(c.g, c.b))
	if m <= CAP_KNEE:
		return c
	var t := (m - CAP_KNEE) / (1.0 - CAP_KNEE)
	var y := minf(CAP_KNEE + (cap - CAP_KNEE) * (1.0 - (1.0 - t) * (1.0 - t)), cap)
	return Color(c.r * y / m, c.g * y / m, c.b * y / m, c.a)

## The sun's full energy for this build: 0.8 once the terrain has normal maps, else the soft 0.14.
static func sun_energy() -> float:
	return SUN_ENERGY_LIT if TilesetBuilder.has_normals() else SUN_ENERGY_FLAT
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

static var _arg_tier := "?"
static func tier() -> String:
	if force_tier != "":
		return force_tier
	if _arg_tier == "?":   # scripted shots / perf: --gfx=full|mobile|low
		_arg_tier = ""
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("--gfx="):
				_arg_tier = String(a).substr(6)
	if _arg_tier != "":
		return _arg_tier
	match String(Settings.gfx_quality):
		"low": return "low"
		"full": return "full"
	if is_mobile_platform():
		return "low" if auto_low else "mobile"
	return "full"

static func features(t := "") -> Dictionary:
	var tt := tier() if t == "" else t
	var rich: bool = tt != "low"
	var calm := comfort()
	return {"tier": tt, "normals": rich, "bloom": rich and not calm, "lut": rich, "sun": rich, "emissive": rich, "cap": calm}   # the 246 cap only in Reduced Motion / Comfort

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
	if HD.hits.has(path):   # a 2x diffuse takes only a 2x normal map (the 1x one would misalign); none = flat
		if HD.hd_path(np) == "":
			return tex
	var key := path
	if not _lit_cache.has(key):
		var ct := CanvasTexture.new()
		ct.diffuse_texture = tex
		ct.normal_texture = HD.tex(np) if HD.hits.has(path) else load(np)
		ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ct.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		_lit_cache[key] = ct
	return _lit_cache[key]

## Emissive mask path for an art file: foo.png -> foo_e.png (8-bit L, 255 = emissive; Squid's embers, kilns, lanterns,
## spell cores, hero accent runes).
static func emissive_path(path: String) -> String:
	return path.get_basename() + "_e.png" if path != "" else ""

static var _em_cache: Dictionary = {}
static var _em_mat: ShaderMaterial

## A CanvasTexture of the art (diffuse) with its _e mask as the specular texture, for the unshaded emissive pass
## (`emissive.gdshader`: alpha *= the mask), or null when there is no mask or the tier skips emissive.
static func load_emissive(path: String) -> Texture2D:
	if path == "" or not features().emissive:
		return null
	if not _em_cache.has(path):
		var ep := emissive_path(path)
		var ct: CanvasTexture = null
		# batch 9 HD: 2x art without a 2x mask has no glow (Squid's clean art ships no _e); never a 1x glow over 2x art
		var off2x := HD.hd_path(path) != "" and HD.hd_path(ep) == ""
		if ResourceLoader.exists(path) and ResourceLoader.exists(ep) and not off2x:
			ct = CanvasTexture.new()
			var hd := HD.hd_path(path) != "" and HD.hd_path(ep) != ""   # 2x art pairs only with a 2x mask
			ct.diffuse_texture = HD.tex(path) if hd else load(path)
			ct.specular_texture = HD.tex(ep) if hd else load(ep)
			ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ct.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		_em_cache[path] = ct
	return _em_cache[path]

## Emissive strength: full by default; Reduced Motion / Comfort keeps the glow but softens it under the 246 cap.
const EMISSIVE_COMFORT := 0.7
static func emissive_mod() -> Color:
	return Color(1, 1, 1, EMISSIVE_COMFORT) if comfort() else Color.WHITE

## The shared unshaded material for character emissive passes (steady: no time input).
static func emissive_material() -> ShaderMaterial:
	if _em_mat == null:
		_em_mat = ShaderMaterial.new()
		_em_mat.shader = load("res://shaders/emissive.gdshader")
	return _em_mat

## Load an art file through lit() (sprite loaders use this).
static func load_lit(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return lit(HD.tex(path), path)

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

## Per-column biome weights (R = Ashwood, G = Cutstone, B = Frost), softened over BLEND_COLS so a border cross-fades;
## A = the column's surface row / 255 (the shader blends to the caves LUT by depth below it).
const BLEND_COLS := 6
static func biome_weights(gen: WorldGen) -> Image:
	var w := gen.width
	var img := Image.create(w, 1, false, Image.FORMAT_RGBA8)
	for x in w:
		var acc := [0.0, 0.0, 0.0]
		var n := 0
		for dx in range(-BLEND_COLS, BLEND_COLS + 1):
			var xx := clampi(x + dx, 0, w - 1)
			var b := int(gen.biome[xx])
			if b >= 0 and b <= 2:   # Pale Fen is the residual 1-(R+G+B); do not fold it into Frost
				acc[b] += 1.0
			n += 1
		img.set_pixel(x, 0, Color(acc[0] / n, acc[1] / n, acc[2] / n, clampf(gen.surface[x] / 255.0, 0.0, 1.0)))
	return img

static func any_real_lut() -> bool:
	for b: String in BIOME_LUTS:
		if ResourceLoader.exists("res://assets/luts/%s.png" % b):
			return true
	return false

## The world grade material, or null when the tier skips it. palefen=true compiles in the residual
## LUT (row 4) used only on chunks that overlap a Pale Fen blend; other chunks use the cheaper path.
static func grade_material(gen: WorldGen, emissive := false, palefen := false) -> ShaderMaterial:
	if not features().lut:
		return null
	var m := ShaderMaterial.new()
	if palefen:
		m.shader = preload("res://shaders/world_grade_emissive_palefen.gdshader") if emissive else preload("res://shaders/world_grade_palefen.gdshader")
	else:
		m.shader = preload("res://shaders/world_grade_emissive.gdshader") if emissive else preload("res://shaders/world_grade.gdshader")
	m.set_shader_parameter("lut_atlas", ImageTexture.create_from_image(lut_atlas()))
	m.set_shader_parameter("biome_map", ImageTexture.create_from_image(biome_weights(gen)))
	m.set_shader_parameter("world_px_width", float(gen.width * World.TILE))
	m.set_shader_parameter("lut_rows", float(BIOME_LUTS.size()))
	m.set_shader_parameter("strength", 1.0)
	m.set_shader_parameter("tile_px", float(World.TILE))
	m.set_shader_parameter("cave_from", float(CAVE_GRADE_FROM))
	m.set_shader_parameter("cave_full", float(CAVE_GRADE_FULL))
	m.set_shader_parameter("cave_strength", CAVE_GRADE_STRENGTH)
	return m

# ------------------------------------------------------------------ bloom (emissive masks only)
const BLOOM_ALPHA := 0.42
## Emissive mask for a light kind: Squid's `<light art>_e.png` when present, else a small soft flame-sized disc.
static func emissive_mask(kind: String) -> Texture2D:
	var p := "res://assets/house/lights/%s_e.png" % kind
	if ResourceLoader.exists(p):
		return HD.tex(p)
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

## Squid's house _e mask for a light piece: the piece's own art (house_32 decor/<kind>_0, _1) kept only where
## house_32_e.png is lit, one texture per flame frame, plus the art rect's centre from the painted (foot) cell centre
## (pieces are bottom-anchored). {} when the sheet has no such piece or no mask (then the soft disc is used).
static var _flame_halos: Dictionary = {}
static func flame_halo(kind: String) -> Dictionary:
	if _flame_halos.has(kind):
		return _flame_halos[kind]
	var out := {}
	var base := "res://assets/house/house_32"
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(base + ".json")) if FileAccess.file_exists(base + ".json") else null
	var dif := TilesetBuilder._sheet(base + ".png")
	var msk := TilesetBuilder._sheet(base + "_e.png")
	if typeof(v) == TYPE_DICTIONARY and dif != null and msk != null and dif.get_size() == msk.get_size():
		var by_name := {}
		for t: Dictionary in (v as Dictionary).get("tiles", []):
			by_name[String(t.get("name", ""))] = t
		var frames: Array = []
		var size := Vector2i(1, 1)
		for nm: String in ["decor/%s_0" % kind, "decor/%s_1" % kind, "decor/%s" % kind]:
			if not by_name.has(nm) or (nm == "decor/%s" % kind and not frames.is_empty()):
				continue
			var t: Dictionary = by_name[nm]
			var ac: Array = t.get("atlas_coords", [0, 0])
			var sz: Array = t.get("size_in_atlas", [1, 1])
			size = Vector2i(int(sz[0]), int(sz[1]))
			var r := Rect2i(int(ac[0]) * 32, int(ac[1]) * 32, size.x * 32, size.y * 32)
			var img := dif.get_region(r)
			var m := msk.get_region(r)
			var lit := false
			for y in img.get_height():
				for x in img.get_width():
					var a := m.get_pixel(x, y).r
					var c := img.get_pixel(x, y)
					if a > 0.0 and c.a > 0.0:
						lit = true
					img.set_pixel(x, y, Color(c.r, c.g, c.b, c.a * a))
			if lit:
				frames.append(ImageTexture.create_from_image(img))
		if not frames.is_empty():
			out = {"frames": frames, "centre": Vector2((size.x - 1) * 16.0, -(size.y - 1) * 16.0)}
	_flame_halos[kind] = out
	return out

## A steady additive halo over the emissive part of a light (hidden at Bloom 0 or on the low tier): the flame's own
## pixels through Squid's house _e mask (so it never spills past the flame), else the soft disc.
static func make_halo(kind: String, at: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.name = "Bloom"
	var fh := flame_halo(kind)
	s.texture = (fh.frames as Array)[0] if not fh.is_empty() else emissive_mask(kind)
	if not fh.is_empty():
		s.set_meta("frames", fh.frames)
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
	var on: bool = bool(features().bloom) and Settings.bloom_amt() > 0.01
	s.visible = on
	s.modulate = Color(1, 1, 1, BLOOM_ALPHA * Settings.bloom_amt())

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

# ------------------------------------------------------------------ Layer 6 soft bloom halos
const SOFT_HALO_ALPHA := 0.20
static var _soft_halo: Texture2D

## Shared soft radial halo. Smooth falloff, no hard edge, generated once.
static func soft_halo_texture() -> Texture2D:
	if _soft_halo == null:
		var size := 64
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		for y in size:
			for x in size:
				var p := (Vector2(x + 0.5, y + 0.5) / float(size)) * 2.0 - Vector2.ONE
				var r := minf(p.length(), 1.0)
				var a := pow(1.0 - r * r, 2.0)
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_soft_halo = ImageTexture.create_from_image(img)
	return _soft_halo

static func make_soft_halo(tint: Color, diameter: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.name = "SoftBloom"
	s.texture = soft_halo_texture()
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var tex_size := float(s.texture.get_width())
	s.scale = Vector2.ONE * (diameter / tex_size)
	s.modulate = tint
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	s.material = mat
	s.add_to_group("soft_bloom_halos")
	apply_soft_halo(s)
	return s

static func apply_soft_halo(s: Sprite2D) -> void:
	var on: bool = bool(features().bloom) and Settings.bloom_amt() > 0.01
	var parent := s.get_parent()
	if parent is PointLight2D:
		on = on and (parent as PointLight2D).enabled and (parent as CanvasItem).visible
	s.visible = on
	var tint := s.modulate
	tint.a = SOFT_HALO_ALPHA * Settings.bloom_amt()
	s.modulate = tint
