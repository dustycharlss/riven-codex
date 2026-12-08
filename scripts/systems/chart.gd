## Waychart (docs/design/CHART.md): discovered-only map, incremental stamps, waymarks. No full redraws.
class_name Chart
extends RefCounted

const REVEAL_R := 14
const MINI := 56
const MAX_MARKS := 16

const COL_AIR := Color8(70, 82, 96)
const COL_DIRT := Color8(98, 74, 48)
const COL_GRASS := Color8(70, 96, 52)
const COL_STONE := Color8(80, 84, 92)
const COL_CUT := Color8(120, 110, 96)
const COL_ICE := Color8(140, 168, 180)
const COL_ORE := Color8(180, 80, 40)
const COL_WOOD := Color8(120, 90, 56)
const COL_SOIL := Color8(86, 64, 44)
const COL_PLANT := Color8(64, 90, 56)
const COL_PLAYER := Color8(230, 210, 160)
const COL_MARK := Color8(196, 88, 72)
const COL_FRAME := Color8(40, 44, 52)

static var prof_on := false
static var prof_reveal_us := 0
static var prof_commit_us := 0
static var prof_draw_us := 0
static var prof_reveals := 0
static var prof_reveal_work := 0
static var prof_commits := 0
static var prof_marks := 0
static var prof_hud_us := 0
static var prof_hud_draws := 0

static func prof_reset() -> void:
	prof_reveal_us = 0
	prof_commit_us = 0
	prof_draw_us = 0
	prof_reveals = 0
	prof_reveal_work = 0
	prof_commits = 0
	prof_marks = 0
	prof_hud_us = 0
	prof_hud_draws = 0

static func prof_dict() -> Dictionary:
	return {
		"reveal_ms": snappedf(prof_reveal_us / 1000.0, 0.01),
		"commit_ms": snappedf(prof_commit_us / 1000.0, 0.01),
		"draw_ms": snappedf(prof_draw_us / 1000.0, 0.01),
		"reveals": prof_reveals,
		"reveal_work": prof_reveal_work,
		"commits": prof_commits,
		"marks": prof_marks,
		"hud_ms": snappedf(prof_hud_us / 1000.0, 0.01),
		"hud_draws": prof_hud_draws,
	}

static func ensure(w: World) -> void:
	if w == null or w.gen == null:
		return
	var n: int = w.gen.width * w.gen.height
	var need := int((n + 7) / 8)
	if w.chart_bits.size() != need:
		w.chart_bits.resize(need)
		w.chart_bits.fill(0)
	if w.chart_img == null or w.chart_img.get_width() != w.gen.width or w.chart_img.get_height() != w.gen.height:
		w.chart_img = Image.create(w.gen.width, w.gen.height, false, Image.FORMAT_RGBA8)
		w.chart_img.fill(Color(0, 0, 0, 0))
		_rebuild_image(w)
	if w.chart_mini == null or w.chart_mini.get_width() != MINI:
		w.chart_mini = Image.create(MINI, MINI, false, Image.FORMAT_RGBA8)
		w.chart_mini.fill(Color(0, 0, 0, 0))
		w.chart_mini_tex = ImageTexture.create_from_image(w.chart_mini)
		w.chart_mini_dirty = true

static func seen(w: World, c: Vector2i) -> bool:
	if w == null or w.gen == null:
		return false
	if c.x < 0 or c.y < 0 or c.x >= w.gen.width or c.y >= w.gen.height:
		return false
	if w.chart_bits.is_empty():
		return false
	var i := c.y * w.gen.width + c.x
	return (w.chart_bits[i >> 3] & (1 << (i & 7))) != 0

static func _mark(w: World, c: Vector2i) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= w.gen.width or c.y >= w.gen.height:
		return false
	var i := c.y * w.gen.width + c.x
	var b := i >> 3
	var m := 1 << (i & 7)
	if (w.chart_bits[b] & m) != 0:
		return false
	w.chart_bits[b] = w.chart_bits[b] | m
	_stamp_pixel(w, c)
	return true

static func _stamp_pixel(w: World, c: Vector2i) -> void:
	if w.chart_img == null:
		return
	w.chart_img.set_pixel(c.x, c.y, color_of(w, c))
	w.chart_dirty = true

static func color_of(w: World, c: Vector2i) -> Color:
	var id := WorldGen.base_of(w.get_tile(c) if w.has_method("get_tile") else 0)   # batch 10: mixed tiles chart as their dominant material
	match id:
		WorldGen.AIR:
			return COL_AIR
		WorldGen.DIRT:
			return COL_DIRT
		WorldGen.ASH_GRASS:
			return COL_GRASS
		WorldGen.STONE, WorldGen.BEDROCK:
			return COL_STONE
		WorldGen.CUTSTONE:
			return COL_CUT
		WorldGen.ICE:
			return COL_ICE
		WorldGen.EMBER_ORE:
			return COL_ORE
		WorldGen.PLANK, WorldGen.TRUNK:
			return COL_WOOD
		WorldGen.ASH_SOIL:
			return COL_SOIL
		WorldGen.LEAVES:
			return COL_PLANT
		_:
			return COL_STONE

static func reveal_at(w: World, origin: Vector2, radius := REVEAL_R) -> int:
	if w == null or w.gen == null:
		return 0
	var t0 := Time.get_ticks_usec() if prof_on else 0
	ensure(w)
	var oc := World.to_cell(origin)
	if oc == w.chart_last and radius == REVEAL_R:
		if w.chart_mini_dirty:
			sync_mini(w, origin)
		if prof_on:
			prof_reveals += 1
			prof_reveal_us += Time.get_ticks_usec() - t0
		return 0
	var last := w.chart_last
	w.chart_last = oc
	var n := 0
	if last.x < -99990 or radius != REVEAL_R:
		n = _stamp_square(w, oc, radius)
	else:
		n = _stamp_delta(w, oc, last, radius)
	if n > 0 and prof_on:
		prof_marks += n
	sync_mini(w, origin)
	if prof_on:
		prof_reveals += 1
		if n > 0 or last.x < -99990:
			prof_reveal_work += 1
		prof_reveal_us += Time.get_ticks_usec() - t0
	return n

static func on_tile_changed(w: World, c: Vector2i) -> void:
	if w == null or not seen(w, c) or w.chart_img == null:
		return
	_stamp_pixel(w, c)
	var half := MINI / 2
	var d := c - w.chart_mini_at
	if absi(d.x) < half and absi(d.y) < half:
		w.chart_mini_dirty = true

## Upload the full world chart. Only needed when the Waychart panel is open.
static func sync_full(w: World) -> void:
	if w == null or w.chart_img == null:
		return
	if not w.chart_dirty and w.chart_tex != null:
		return
	var t0 := Time.get_ticks_usec() if prof_on else 0
	if w.chart_tex == null:
		w.chart_tex = ImageTexture.create_from_image(w.chart_img)
	else:
		w.chart_tex.update(w.chart_img)
	w.chart_dirty = false
	w.chart_rev += 1
	if prof_on:
		prof_commits += 1
		prof_commit_us += Time.get_ticks_usec() - t0

## 56×56 window around the player. Cheap blit; the HUD never samples the full world texture.
static func sync_mini(w: World, origin: Vector2) -> void:
	if w == null or w.chart_img == null:
		return
	ensure(w)
	var pc := World.to_cell(origin)
	if not w.chart_mini_dirty and pc == w.chart_mini_at and w.chart_mini_tex != null:
		return
	var t0 := Time.get_ticks_usec() if prof_on else 0
	w.chart_mini.fill(Color(0, 0, 0, 0))
	var half := MINI / 2
	var src := Rect2i(pc.x - half, pc.y - half, MINI, MINI)
	var world_r := Rect2i(0, 0, w.gen.width, w.gen.height)
	var clip := src.intersection(world_r)
	if clip.size.x > 0 and clip.size.y > 0:
		w.chart_mini.blit_rect(w.chart_img, clip, Vector2i(clip.position) - Vector2i(src.position))
	if w.chart_mini_tex == null:
		w.chart_mini_tex = ImageTexture.create_from_image(w.chart_mini)
	else:
		w.chart_mini_tex.update(w.chart_mini)
	w.chart_mini_at = pc
	w.chart_mini_dirty = false
	if prof_on:
		prof_commits += 1
		prof_commit_us += Time.get_ticks_usec() - t0

static func _stamp_square(w: World, oc: Vector2i, radius: int) -> int:
	var n := 0
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if _mark(w, oc + Vector2i(dx, dy)):
				n += 1
	return n

## Cells in the new square that were not in the previous square (any step size).
static func _stamp_delta(w: World, oc: Vector2i, last: Vector2i, radius: int) -> int:
	var x0 := oc.x - radius
	var x1 := oc.x + radius
	var y0 := oc.y - radius
	var y1 := oc.y + radius
	var ox0 := last.x - radius
	var ox1 := last.x + radius
	var oy0 := last.y - radius
	var oy1 := last.y + radius
	if x1 < ox0 or x0 > ox1 or y1 < oy0 or y0 > oy1:
		return _stamp_square(w, oc, radius)
	var n := 0
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			if x < ox0 or x > ox1 or y < oy0 or y > oy1:
				if _mark(w, Vector2i(x, y)):
					n += 1
	return n

static func _rebuild_image(w: World) -> void:
	if w.chart_img == null or w.chart_bits.is_empty():
		return
	for y in w.gen.height:
		for x in w.gen.width:
			if seen(w, Vector2i(x, y)):
				w.chart_img.set_pixel(x, y, color_of(w, Vector2i(x, y)))
	w.chart_dirty = true
	w.chart_mini_dirty = true

static func toggle_mark(w: World, c: Vector2i) -> bool:
	if w == null or not seen(w, c):
		return false
	var i := w.waymarks.find(c)
	if i >= 0:
		w.waymarks.remove_at(i)
		return false
	if w.waymarks.size() >= MAX_MARKS:
		w.waymarks.remove_at(0)
	w.waymarks.append(c)
	return true

static func bits_to_b64(w: World) -> String:
	if w == null or w.chart_bits.is_empty():
		return ""
	return Marshalls.raw_to_base64(w.chart_bits)

static func bits_from_b64(w: World, s: String) -> void:
	if w == null:
		return
	ensure(w)
	if s == "":
		return
	var raw := Marshalls.base64_to_raw(s)
	if raw.size() == w.chart_bits.size():
		w.chart_bits = raw
	_rebuild_image(w)

static func mini_rect(vs := Vector2(640, 360)) -> Rect2:
	return Rect2(vs.x - MINI - 8.0, 48.0, MINI, MINI)
