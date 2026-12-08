## Batch 9 HD preview (branch hd-preview only): the engine renders at 1280x720 and draws the 640x360 game at 2x.
## Project settings:
##   riven/render/canvas_scale  (2)  internal pixels per world / UI unit. The viewport is 640x360 * this.
##   riven/render/art_scale     (2)  2 = use assets/hd/<path> (2x pixel size) when present; 1 = 1x art only.
## World units, UI layouts, speeds, hitboxes and the camera stay in the old 640x360 units: the camera zoom equals
## canvas_scale (a render scale, not a zoom: the same tiles are on screen) and every CanvasLayer is scaled by it.
## A 2x texture gets a size override of half its pixels, so every draw call, region, 9-slice margin and atlas grid keeps
## its 1x numbers while all 2x pixels show. A 1x file with no 2x version is drawn as before, nearest-neighbour (2x2 blocks).
class_name HD
extends RefCounted

const HD_ROOT := "res://assets/hd/"
static var _s := -1.0
static var _art := -1
static var _cache: Dictionary = {}
static var hits: Dictionary = {}   # 1x path -> true when a 2x file replaced it (tests / the progress doc)

static func s() -> float:
	if _s < 0.0:
		_s = float(ProjectSettings.get_setting("riven/render/canvas_scale", 1.0))
	return _s

static func art_scale() -> int:
	if _art < 0:
		_art = int(ProjectSettings.get_setting("riven/render/art_scale", 1))
	return _art

static func zoom() -> Vector2:
	return Vector2(s(), s())

## Scale a CanvasLayer so its children lay out in old units.
static func layer(cl: CanvasLayer) -> CanvasLayer:
	cl.scale = zoom()
	return cl

## A full-screen root Control (frontend, character creator: scenes without a CanvasLayer): lay it out in old units and
## scale it by s(), so menus fill the 1280x720 screen exactly as they filled 640x360.
static func root_ui(c: Control) -> void:
	if s() <= 1.0:
		return
	c.set_anchors_preset(Control.PRESET_TOP_LEFT)
	c.position = Vector2.ZERO
	c.scale = zoom()
	c.size = view_size(c.get_viewport())

## The visible size in old units (640x360 on a 16:9 screen).
static func view_size(vp: Viewport) -> Vector2:
	return vp.get_visible_rect().size / s()

## Batch 9 full: 2x glow masks from the first redraw pass that no longer match Squid's art (no _e at 2x). Kept on disk (no
## deletions without the user's OK) but never loaded.
const STALE := ["res://assets/hd/house/house_32_e.png", "res://assets/hd/stone/stone_32_e.png",
	"res://assets/hd/defences/defences_32_e.png", "res://assets/hd/bg/caves_near_e.png"]

## The 2x path for a 1x art path, or "" when there is none / art_scale is 1.
static func hd_path(path: String) -> String:
	if art_scale() < 2 or not path.begins_with("res://assets/") or path.begins_with(HD_ROOT):
		return ""
	var p := HD_ROOT + path.trim_prefix("res://assets/")
	if p in STALE:
		return ""
	return p if ResourceLoader.exists(p) else ""

## load() for art: the 2x version (sized as 1x) when present, else the 1x file.
static func tex(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	var out: Texture2D = null
	var hp := hd_path(path)
	if hp != "":
		var t2: Texture2D = ResourceLoader.load(hp, "", ResourceLoader.CACHE_MODE_IGNORE)
		var base: Texture2D = load(path) if ResourceLoader.exists(path) else null
		var img := t2.get_image()
		if img and img.is_compressed():
			img.decompress()
		var it := ImageTexture.create_from_image(img)
		var want := base.get_size() if base else t2.get_size() / float(art_scale())
		it.set_size_override(Vector2i(want))
		it.resource_path = hp   # batch 9 full: callers / tests that check the art's file name still see it (assets/hd/<same path>)
		out = it
		hits[path] = true
	elif ResourceLoader.exists(path):
		out = load(path)
	_cache[path] = out
	return out

static func clear_cache() -> void:
	_cache.clear()
	hits.clear()
