## Loads Squid's creature strips (assets/enemies/<id>/ or assets/boss/<id>/) + <id>.json meta, and picks frames
## by state time (enemies/README.md): WINDUP spreads seg.windup over the windup time, HOLD stays on tell_frame,
## ACTIVE / RECOVERY spread their segments. Loops/once anims use fps. Art is facing right; pivot = floor point.
class_name CreatureArt
extends RefCounted

const ROOTS := ["res://assets/enemies/", "res://assets/boss/", "res://assets/npc/", "res://assets/minions/"]
const GLYPH_DIR := "res://assets/enemies/glyphs/"
static var _cache: Dictionary = {}

var id := ""
var dir := ""
var meta: Dictionary = {}
var frame_size := Vector2(64, 64)
var pivot := Vector2(32, 60)
var tex: Dictionary = {}          # anim/fx name -> Texture2D
var em: Dictionary = {}           # anim/fx name -> emissive CanvasTexture (diffuse + _e mask) or null
## Shots (--clean) read this: CanvasItem instance id -> [[_e path, src rect, local transform of the drawn rect], ...]
## for the emissive pixels drawn in the last frame, so the 246 check can allow exactly the ember / core pixels.
static var em_log: Dictionary = {}
static var log_em := false

static func for_kind(kind: String) -> CreatureArt:
	if _cache.has(kind):
		return _cache[kind]
	var a: CreatureArt = null
	for r in ROOTS:
		var mp: String = "%s%s/%s.json" % [r, kind, kind]
		if FileAccess.file_exists(mp):
			a = CreatureArt.new()
			a.id = kind
			a.dir = "%s%s/" % [r, kind]
			var f := FileAccess.open(mp, FileAccess.READ)
			a.meta = JSON.parse_string(f.get_as_text())
			var fs: Array = a.meta.get("frame_size", [64, 64])
			a.frame_size = Vector2(float(fs[0]), float(fs[1]))
			var pv: Array = a.meta.get("pivot", [32, 60])
			a.pivot = Vector2(float(pv[0]), float(pv[1]))
			break
	_cache[kind] = a
	return a

## Tallest opaque art above the floor pivot across `anims` (px), e.g. the Keywarden vs the 64 px door.
static func max_art_height(kind: String, anims: Array) -> float:
	var a := for_kind(kind)
	if a == null:
		return -1.0
	var best := 0.0
	for n: String in anims:
		var t := a.texture(n)
		if t == null:
			continue
		var img := RenderFX.flat(t).get_image()
		if img.is_compressed():
			img.decompress()
		var k := float(img.get_height()) / maxf(t.get_size().y, 1.0)   # 2 for HD (2x pixels, 1x size)
		var top := -1
		for y in mini(int(a.pivot.y * k), img.get_height()):
			for x in img.get_width():
				if img.get_pixel(x, y).a > 0.1:
					top = y
					break
			if top >= 0:
				break
		if top >= 0:
			best = maxf(best, a.pivot.y - float(top) / k)
	return best

static var _glyphs: Dictionary = {}

## Cached: a texture drawn in _draw must outlive the frame (an unreferenced load() is freed and renders white).
static func glyph(name: String) -> Texture2D:
	if _glyphs.has(name):
		return _glyphs[name]
	var p := "%sglyph_%s.png" % [GLYPH_DIR, name]
	if name.ends_with(".png"):
		p = GLYPH_DIR + name
	var t: Texture2D = HD.tex(p)
	_glyphs[name] = t
	return t

func texture(name: String) -> Texture2D:
	if tex.has(name):
		return tex[name]
	var p := dir + (name if name.ends_with(".png") else name + ".png")
	var t: Texture2D = RenderFX.load_lit(p)   # Squid's <name>_n.png normal map when present, else flat
	tex[name] = t
	return t

## The emissive pass texture for a strip (Squid's <name>_e.png), or null.
func emissive(name: String) -> Texture2D:
	if not em.has(name):
		em[name] = RenderFX.load_emissive(dir + (name if name.ends_with(".png") else name + ".png"))
	return em[name]

func anim(name: String) -> Dictionary:
	return meta.get("anims", {}).get(name, {})

func has_anim(name: String) -> bool:
	return meta.get("anims", {}).has(name) and texture(name) != null

func fx(name: String) -> Dictionary:
	return meta.get("fx", {}).get(name, {})

## Frame index for a looping / once clip played for `t` seconds.
func clip_frame(name: String, t: float) -> int:
	var a := anim(name)
	var n := int(a.get("frames", 1))
	var fps := float(a.get("fps", 8.0))
	var i := maxi(int(floor(t * fps)), 0)
	if bool(a.get("loop", false)):
		return i % maxi(n, 1)
	return mini(i, n - 1)

## Frame index for an attack strip in a combat phase ("windup"/"hold"/"active"/"recovery").
func attack_frame(name: String, phase: String, t: float, dur: float) -> int:
	var a := anim(name)
	var seg: Dictionary = a.get("seg", {})
	if phase == "hold":
		return int(a.get("tell_frame", a.get("hold", 0)))
	var frames: Array = seg.get(phase, [0])
	if frames.is_empty():
		return 0
	var k := clampi(int(floor(t / maxf(dur, 0.001) * frames.size())), 0, frames.size() - 1)
	return int(frames[k])

## Draw frame `i` of strip `name` so the pivot lands on `at` (local), mirrored when facing < 0.
func draw_frame(ci: CanvasItem, name: String, i: int, at: Vector2, facing: int, mod := Color.WHITE, fsize := Vector2.ZERO, piv := Vector2(-1, -1)) -> void:
	var t := texture(name)
	if t == null:
		return
	var fs := frame_size if fsize == Vector2.ZERO else fsize
	var pv := pivot if piv.x < 0.0 else piv
	var src := Rect2(Vector2(i * fs.x, 0), fs)
	if facing >= 0:
		ci.draw_texture_rect_region(t, Rect2(at - pv, fs), src, mod)
	else:
		# mirror around the pivot with a flipped transform (a negative-width rect keeps its left edge and drew
		# west-facing art one frame width to the right of the body)
		ci.draw_set_transform(at, 0.0, Vector2(-1, 1))
		ci.draw_texture_rect_region(t, Rect2(-pv, fs), src, mod)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_emissive(ci, name, src, at, pv, fs, facing, mod)

## The unshaded emissive pass: a child canvas item of `ci` (drawn right after it, so on top) with the shared emissive
## material, cleared on the first draw_frame of each frame. Steady: same frame, same pixels, no time input.
func _draw_emissive(ci: CanvasItem, name: String, src: Rect2, at: Vector2, pv: Vector2, fs: Vector2, facing: int, mod: Color) -> void:
	var et := emissive(name) if RenderFX.features().emissive else null
	if et == null and not ci.has_meta("_em_rid"):
		return
	var rid := _em_item(ci)
	var f := Engine.get_process_frames()
	if int(ci.get_meta("_em_f", -1)) != f:
		ci.set_meta("_em_f", f)
		RenderingServer.canvas_item_clear(rid)
		em_log.erase(ci.get_instance_id())
	if et == null:
		return
	var xf := Transform2D(0.0, Vector2(float(signi(facing) if facing != 0 else 1), 1.0), 0.0, at)
	RenderingServer.canvas_item_add_set_transform(rid, xf)
	RenderingServer.canvas_item_add_texture_rect_region(rid, Rect2(-pv, fs), et.get_rid(), src, mod * RenderFX.emissive_mod())
	RenderingServer.canvas_item_add_set_transform(rid, Transform2D.IDENTITY)
	if log_em:
		var ent: Array = em_log.get(ci.get_instance_id(), [])
		ent.append([RenderFX.emissive_path(dir + (name if name.ends_with(".png") else name + ".png")), src,
			xf * Transform2D(0.0, -pv)])
		em_log[ci.get_instance_id()] = ent

## Drop a canvas item's emissive pass (a prop that no longer draws its creature).
static func clear_emissive(ci: CanvasItem) -> void:
	if ci.has_meta("_em_rid"):
		RenderingServer.canvas_item_clear(ci.get_meta("_em_rid"))
		em_log.erase(ci.get_instance_id())

static func _em_item(ci: CanvasItem) -> RID:
	if ci.has_meta("_em_rid"):
		return ci.get_meta("_em_rid")
	var rid := RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(rid, ci.get_canvas_item())
	RenderingServer.canvas_item_set_material(rid, RenderFX.emissive_material().get_rid())
	RenderingServer.canvas_item_set_default_texture_filter(rid, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
	ci.set_meta("_em_rid", rid)
	ci.tree_exiting.connect(func() -> void:
		RenderingServer.free_rid(rid)
		ci.remove_meta("_em_rid")
		ci.remove_meta("_em_f")
		em_log.erase(ci.get_instance_id()), CONNECT_ONE_SHOT)
	return rid

## Anchor in local space from a pivot-relative art anchor (+x = facing, -y = up).
static func anchor(at: Vector2, a: Array, facing: int) -> Vector2:
	return at + Vector2(float(a[0]) * float(facing), float(a[1]))

static func clear_cache() -> void:
	_cache.clear()
	em_log.clear()
	_glyphs.clear()
