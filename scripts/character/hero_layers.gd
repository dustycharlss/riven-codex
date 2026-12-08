## Paper-doll layer art. 64x64 frames, foot-plant pivot (32,56), facing right, 8 clips per layer.
## Real art: res://assets/player/layers/<slot>/<variant>/<anim>.png (horizontal strips, grayscale index:
## R 0/85/170/255 -> palette stops c0..c3). Import with tools/import_hero_art.sh.
## Squid's v1 catalogue is in the project (53 variants x 8 clips x 3 body types). Body-type fitted copies live at
## layers/<slot>/<variant>/<body_type>/<anim>.png and are tried first. Anything missing falls back to the
## procedural painter below (same format), so new slots can be prototyped before art exists.
class_name HeroLayers
extends RefCounted

const FW := 64
const FH := 64
const PIVOT := Vector2i(32, 56)
const ART_ROOT := "res://assets/player/layers"
const ANIMS := {
	"idle": {"frames": 6, "duration": 0.8, "loop": true},
	"turn": {"frames": 6, "duration": 1.8, "loop": false},
	"run": {"frames": 8, "duration": 0.56, "loop": true},
	"jump": {"frames": 6, "duration": 0.0, "loop": false},
	"dodge": {"frames": 4, "duration": 0.22, "loop": false},
	"parry": {"frames": 4, "duration": 0.13, "loop": false},
	"light_attack": {"frames": 6, "duration": 0.29, "loop": false},
	"cast": {"frames": 6, "duration": 0.45, "loop": false},
}
## Draw order back -> front (z in the spec).
const LAYER_ORDER := ["cape_back", "body", "boots", "bottom", "top", "head", "face", "eyes", "facial_hair", "hair", "cape_front", "accent"]
const O := 0
const S := 1
const B := 2
const L := 3

static var _opts: Dictionary = {}
static var _frames_cache: Dictionary = {}

static func opts() -> Dictionary:
	if _opts.is_empty():
		for path in ["res://data/creator_options.json", "res://data/character_options.json"]:
			if FileAccess.file_exists(path):
				var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
				if typeof(v) == TYPE_DICTIONARY:
					_opts = v
					break
	return _opts

static func anims() -> Dictionary:
	var a: Dictionary = opts().get("animations", {})
	return a if not a.is_empty() else ANIMS

static func slot_def(slot: String) -> Dictionary:
	return opts().get("slots", {}).get(slot, {})

static func variants(slot: String) -> Array:
	return (slot_def(slot).get("variants", []) as Array).map(func(v): return String(v.id))

static func variant_label(slot: String, vid: String) -> String:
	for v in slot_def(slot).get("variants", []):
		if v.id == vid:
			return String(v.get("label", vid))
	return vid

static func palette_group_for_layer(layer: String) -> String:
	var slot := slot_for_layer(layer)
	return String(slot_def(slot).get("palette", "skin"))

static func slot_for_layer(layer: String) -> String:
	return "cape" if layer.begins_with("cape_") else layer

static func swatches(group: String) -> Dictionary:
	return opts().get("palette_groups", {}).get(group, {}).get("swatches", {})

## Four shader stops for a swatch: authored stops4 if present, else derived from a base colour.
## Batch 9 HD: Squid's 2x palettes (index 0 = the shared ink #120c18), assets/hd/player/palettes_2x.json; {} at 1x.
static var _pal2: Variant = null
static func palettes_2x() -> Dictionary:
	if _pal2 == null:
		_pal2 = {}
		var p := "res://assets/hd/player/palettes_2x.json"
		if HD.art_scale() >= 2 and FileAccess.file_exists(p):
			var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
			if typeof(v) == TYPE_DICTIONARY:
				_pal2 = v
	return _pal2

static func stops4(group: String, swatch_id: String) -> Array:
	var p2: Array = ((palettes_2x().get("groups", {}) as Dictionary).get(group, {}) as Dictionary).get(swatch_id, [])
	if p2.size() == 4:
		return p2.map(func(h): return Color(String(h)))
	var sw: Dictionary = swatches(group).get(swatch_id, {})
	if sw.has("stops4"):
		return (sw.stops4 as Array).map(func(h): return Color(String(h)))
	return ramp(String(sw.get("base", "#888888")))

static func ramp(base_hex: String) -> Array:
	var b := Color(base_hex)
	return [b.darkened(0.72), b.darkened(0.3), b, b.lightened(0.28)]

## SpriteFrames-ready list of frame textures for one layer variant + clip.
static func frames(layer: String, variant: String, anim: String, body_type := "standard") -> Array:
	var key := "%s/%s/%s/%s" % [layer, variant, anim, body_type]
	if _frames_cache.has(key):
		return _frames_cache[key]
	var n := int(anims().get(anim, ANIMS.idle).get("frames", 6))
	var out: Array = []
	# Squid's loader rule: body-type fitted copy first, then the standard-fit spec path.
	var strip_path := "%s/%s/%s/%s/%s.png" % [ART_ROOT, layer, variant, body_type, anim]
	if not ResourceLoader.exists(strip_path):
		strip_path = "%s/%s/%s/%s.png" % [ART_ROOT, layer, variant, anim]
	if ResourceLoader.exists(strip_path):
		var strip: Texture2D = RenderFX.load_lit(strip_path)   # CanvasTexture with the _n.png normal map when present
		for i in n:
			var at := AtlasTexture.new()
			at.atlas = strip
			at.region = Rect2(i * FW, 0, FW, FH)
			out.append(at)
	else:
		for i in n:
			out.append(ImageTexture.create_from_image(paint(layer, variant, anim, i, n, body_type)))
	_frames_cache[key] = out
	return out

## Emissive pass frames for one layer variant + clip (Squid's <anim>_e.png next to the strip: the accent runes), each an
## AtlasTexture over a CanvasTexture whose specular is the mask; [] when the strip has no mask or the tier skips it.
static func emissive_frames(layer: String, variant: String, anim: String, body_type := "standard") -> Array:
	var key := "em/%s/%s/%s/%s" % [layer, variant, anim, body_type]
	if _frames_cache.has(key):
		return _frames_cache[key]
	var out: Array = []
	var strip_path := "%s/%s/%s/%s/%s.png" % [ART_ROOT, layer, variant, body_type, anim]
	if not ResourceLoader.exists(strip_path):
		strip_path = "%s/%s/%s/%s.png" % [ART_ROOT, layer, variant, anim]
	var et := RenderFX.load_emissive(strip_path)
	if et != null:
		var n := int(anims().get(anim, ANIMS.idle).get("frames", 6))
		for i in n:
			var at := AtlasTexture.new()
			at.atlas = et
			at.region = Rect2(i * FW, 0, FW, FH)
			out.append(at)
	_frames_cache[key] = out
	return out

# ---------------------------------------------------------------------------
# Procedural placeholder painter (same grayscale-index format as the real art)
# ---------------------------------------------------------------------------
static func _pose(anim: String, f: int, n: int, body_type: String) -> Dictionary:
	var h: float = {"compact": 0.88, "standard": 1.0, "tall": 1.06}.get(body_type, 1.0)
	var p := {"h": h, "bob": 0, "lean": 0, "crouch": 0, "leg_a": 0, "leg_b": 0, "arm_f": 0, "arm_b": 0, "arm_up": 0, "cape": 0}
	match anim:
		"idle":
			p.bob = [0, 0, 1, 1, 1, 0][f % 6]
			p.cape = p.bob
		"run":
			var ph := float(f) / n * TAU
			p.leg_a = int(round(sin(ph) * 4))
			p.leg_b = -p.leg_a
			p.arm_f = -p.leg_a
			p.arm_b = p.leg_a
			p.bob = 1 if f % 4 == 0 else 0
			p.lean = 1
			p.cape = 3
		"jump":
			p.crouch = [3, 0, 0, 0, 0, 2][f % 6]
			p.leg_a = [0, 2, 3, 3, 1, 0][f % 6]
			p.leg_b = -p.leg_a
			p.arm_up = [0, 3, 4, 4, 2, 0][f % 6]
			p.cape = [0, -2, -3, -3, 2, 1][f % 6]
		"dodge":
			p.crouch = [2, 5, 5, 3][f % 4]
			p.lean = [2, 4, 4, 2][f % 4]
			p.cape = 4
		"parry":
			p.arm_up = [2, 5, 6, 6][f % 4]
			p.crouch = 1
		"light_attack":
			p.arm_f = [-3, -4, 6, 7, 4, 0][f % 6]
			p.lean = [0, -1, 2, 3, 2, 0][f % 6]
		"cast":
			p.arm_up = [0, 2, 4, 4, 3, 1][f % 6]
			p.arm_f = [0, 1, 3, 3, 2, 0][f % 6]
	return p

static func paint(layer: String, variant: String, anim: String, f: int, n: int, body_type: String) -> Image:
	if anim == "turn":
		# calm authored-style yaw: horizontally compress idle frame 0 through the turn, mirror past halfway
		var base := paint(layer, variant, "idle", 0, 6, body_type)
		var k := cos(PI * float(f) / float(n - 1))
		var out := Image.create(FW, FH, false, Image.FORMAT_RGBA8)
		out.fill(Color(0, 0, 0, 0))
		for x in FW:
			var sx := int(round(PIVOT.x + (x - PIVOT.x) / maxf(absf(k), 0.18) * signf(k if k != 0.0 else 1.0)))
			if sx < 0 or sx >= FW:
				continue
			for y in FH:
				out.set_pixel(x, y, base.get_pixel(sx, y))
		return out
	var img := Image.create(FW, FH, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var p := _pose(anim, f, n, body_type)
	var h: float = p.h
	var foot := PIVOT.y - 1
	var hip := foot - int(16 * h) + int(p.crouch)
	var shoulder := hip - int(15 * h) + int(p.bob)
	var head_c := shoulder - int(8 * h)
	var cx := PIVOT.x + int(p.lean)
	var broad := 1 if body_type == "tall" else 0
	var outline := true
	match layer:
		"body":
			# legs
			_rect(img, PIVOT.x - 5 + int(p.leg_b), hip, 4, foot - hip + 1, B)
			_rect(img, PIVOT.x + 1 + int(p.leg_a), hip, 4, foot - hip + 1, B)
			# torso
			_rect(img, cx - 6 - broad, shoulder, 12 + broad * 2, hip - shoulder + 2, B)
			# arms (back, front)
			_arm(img, cx - 8 - broad, shoulder + 1, int(p.arm_b), int(p.arm_up), h)
			_arm(img, cx + 6 + broad, shoulder + 1, int(p.arm_f), int(p.arm_up), h)
			# neck
			_rect(img, cx - 2, shoulder - 3, 4, 3, S, false)
		"head":
			var w: int = {"round": 12, "oval": 11, "square": 12, "long": 10}.get(variant, 11)
			var hh: int = {"round": 12, "oval": 13, "square": 12, "long": 15}.get(variant, 13)
			_rect(img, cx - w / 2, head_c - hh / 2, w, hh, B)
			if variant == "round" or variant == "oval":
				for c in [Vector2i(cx - w / 2, head_c - hh / 2), Vector2i(cx + w / 2 - 1, head_c - hh / 2)]:
					img.set_pixel(c.x, c.y, Color(0, 0, 0, 0))
		"face":
			outline = false
			var jaw: int = {"soft": 0, "sharp": 1, "broad": -1, "narrow": 2}.get(variant, 0)
			_px(img, cx + 4, head_c + 1, S)          # nose
			_px(img, cx + 5, head_c + 1, S)
			_rect(img, cx + 1, head_c + 4, 3, 1, S, false)  # mouth
			if jaw > 0:
				_rect(img, cx - 4, head_c + 5, 2, 1, S, false)
			if jaw < 0:
				_rect(img, cx - 5, head_c + 2, 1, 3, L, false)
		"eyes":
			outline = false
			var ew: int = {"almond": 3, "round": 2, "lidded": 3, "narrow": 3}.get(variant, 3)
			var eh: int = {"almond": 2, "round": 3, "lidded": 1, "narrow": 1}.get(variant, 2)
			var blink := anim == "idle" and f == 4
			_rect(img, cx + 1, head_c - 2, ew, 1 if blink else eh, O if blink else B, false)
			if not blink:
				_px(img, cx + 1 + ew - 1, head_c - 2, L)
		"hair":
			var top := head_c - 7 - (1 if variant == "windswept" else 0)
			match variant:
				"close_crop":
					_rect(img, cx - 6, top + 1, 12, 3, S, false)
				"short_crop":
					_rect(img, cx - 6, top, 12, 4, B)
					_rect(img, cx - 6, top + 3, 3, 4, B)
				"windswept":
					_rect(img, cx - 7, top, 13, 4, B)
					_rect(img, cx - 10 - int(p.cape) / 2, top + 2, 5, 3, S, false)
					_rect(img, cx - 7, top + 3, 3, 5, B)
				"long_straight":
					_rect(img, cx - 6, top, 12, 4, B)
					_rect(img, cx - 8, top + 2, 4, 16, B)
				"long_wave":
					_rect(img, cx - 7, top, 13, 4, B)
					for i in 5:
						_rect(img, cx - 8 - (i % 2), top + 3 + i * 3, 4, 3, B if i % 2 == 0 else S, false)
				"bun":
					_rect(img, cx - 6, top + 1, 12, 3, B)
					_rect(img, cx - 9, top - 1, 4, 4, B)
				"undercut":
					_rect(img, cx - 3, top - 1, 9, 4, B)
					_rect(img, cx - 6, top + 3, 3, 3, S, false)
				"braid":
					_rect(img, cx - 6, top, 12, 4, B)
					for i in 6:
						_rect(img, cx - 8, top + 4 + i * 2, 3, 2, B if i % 2 == 0 else S, false)
		"facial_hair":
			match variant:
				"none":
					return img
				"stubble":
					outline = false
					for i in 4:
						_px(img, cx - 1 + i * 2, head_c + 5, S)
				"short_beard":
					_rect(img, cx - 4, head_c + 3, 9, 3, B)
				"full_beard":
					_rect(img, cx - 5, head_c + 2, 11, 6, B)
				"moustache":
					outline = false
					_rect(img, cx + 1, head_c + 3, 5, 1, B, false)
		"top":
			var tail: int = {"adept_coat": 10, "rime_coat": 12, "scorched_wrap": 3, "wind_harness": 0, "sleeveless_tunic": 5, "layered_vest": 2}.get(variant, 4)
			_rect(img, cx - 7 - broad, shoulder - 1, 14 + broad * 2, hip - shoulder + 2 + tail, B)
			if variant != "sleeveless_tunic" and variant != "wind_harness":
				_arm(img, cx + 6 + broad, shoulder, int(p.arm_f), int(p.arm_up), h * 0.7, B)
			if variant == "wind_harness":
				for i in range(0, hip - shoulder, 3):
					_px(img, cx - 5 + i / 2, shoulder + i, L)
			if variant == "layered_vest":
				_rect(img, cx - 8, shoulder - 1, 4, 3, L, false)
				_rect(img, cx + 4, shoulder - 1, 4, 3, L, false)
			_rect(img, cx - 7 - broad, hip - 1, 14 + broad * 2, 1, O, false)   # belt
		"bottom":
			if variant == "split_skirt":
				_rect(img, PIVOT.x - 7, hip, 14, int(9 * h), B)
			else:
				var leg_len: int = {"trail_wrap": 12, "ash_ties": 10, "pale_trousers": 13, "stride_wraps": 9}.get(variant, 12)
				_rect(img, PIVOT.x - 5 + int(p.leg_b), hip, 4, leg_len, B)
				_rect(img, PIVOT.x + 1 + int(p.leg_a), hip, 4, leg_len, B)
				_rect(img, PIVOT.x - 5, hip, 10, 3, S, false)
		"boots":
			var bh: int = {"buckle_boots": 6, "ember_soles": 4, "frost_treads": 7, "light_treads": 3}.get(variant, 5)
			_rect(img, PIVOT.x - 6 + int(p.leg_b), foot - bh + 1, 5, bh, B)
			_rect(img, PIVOT.x + 1 + int(p.leg_a), foot - bh + 1, 6, bh, B)
			if variant == "buckle_boots":
				_px(img, PIVOT.x + 3 + int(p.leg_a), foot - 3, L)
		"cape_back":
			if variant == "none":
				return img
			var clen: int = {"page_cloak": 26, "cinder_mantle": 22, "glass_cape": 30, "gale_cape": 24}.get(variant, 24)
			var sway := int(p.cape)
			for i in clen:
				var w2 := 6 + i / 5
				_rect(img, cx - 6 - w2 / 2 - (sway * i) / clen, shoulder + i, w2, 1, S if i % 6 < 3 else B, false)
			if variant == "cinder_mantle":
				for i in range(4, clen, 5):
					_px(img, cx - 8 - (sway * i) / clen, shoulder + i, L)
		"cape_front":
			outline = false
			if variant == "none":
				return img
			_rect(img, cx - 5, shoulder - 1, 10, 2, B, false)
			_px(img, cx + 3, shoulder, L)
		"accent":
			outline = false
			match variant:
				"none":
					return img
				"chest_rune":
					var c := Vector2i(cx, shoulder + 6)
					for d in [Vector2i(0, -2), Vector2i(1, -1), Vector2i(2, 0), Vector2i(1, 1), Vector2i(0, 2), Vector2i(-1, 1), Vector2i(-2, 0), Vector2i(-1, -1)]:
						_px(img, c.x + d.x, c.y + d.y, L)
					_px(img, c.x, c.y, B)
				"arm_rune":
					_rect(img, cx + 7 + broad, shoulder + 5, 2, 4, L, false)
				"eye_glow":
					_rect(img, cx + 2, head_c - 2, 3, 1, L, false)
	if outline:
		_outline(img)
	return img

static func _arm(img: Image, x: int, y: int, swing: int, up: int, h: float, shade := B) -> void:
	var ln := int(13 * h)
	if up > 0:
		_rect(img, x + swing / 2, y - up, 3, ln - up, shade)
	else:
		_rect(img, x + swing / 2, y, 3, ln, shade)
		if swing > 3:
			_rect(img, x + 2, y + ln / 2, swing, 3, shade)   # extended strike

static func _px(img: Image, x: int, y: int, i: int) -> void:
	if x >= 0 and y >= 0 and x < FW and y < FH:
		var v := i / 3.0
		img.set_pixel(x, y, Color(v, v, v, 1.0))

static func _rect(img: Image, x: int, y: int, w: int, h: int, i: int, shade := true) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			var idx := i
			if shade and i == B and w > 2:
				if xx == x:
					idx = S
				elif xx == x + w - 1:
					idx = L
			_px(img, xx, yy, idx)

static func _outline(img: Image) -> void:
	var used := img.get_used_rect()
	if used.size == Vector2i.ZERO:
		return
	var src := img.duplicate()
	var r := used.grow(1).intersection(Rect2i(0, 0, FW, FH))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if src.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < FW and ny < FH and src.get_pixel(nx, ny).a > 0.0 and src.get_pixel(nx, ny).r > 0.05:
					_px(img, x, y, O)
					break

static func clear_cache() -> void:
	_frames_cache.clear()
