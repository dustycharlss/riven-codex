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
	if w.chart_tex == null:
		w.chart_tex = ImageTexture.create_from_image(w.chart_img)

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
	var id := w.get_tile(c) if w.has_method("get_tile") else 0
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
	ensure(w)
	var oc := World.to_cell(origin)
	if oc == w.chart_last and radius == REVEAL_R:
		return 0
	w.chart_last = oc
	var n := 0
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if _mark(w, oc + Vector2i(dx, dy)):
				n += 1
	if n > 0:
		_commit(w)
	return n

static func on_tile_changed(w: World, c: Vector2i) -> void:
	if w == null or not seen(w, c) or w.chart_img == null:
		return
	_stamp_pixel(w, c)
	_commit(w)

static func _commit(w: World) -> void:
	if not w.chart_dirty or w.chart_img == null:
		return
	if w.chart_tex == null:
		w.chart_tex = ImageTexture.create_from_image(w.chart_img)
	else:
		w.chart_tex.update(w.chart_img)
	w.chart_dirty = false
	w.chart_rev += 1

static func _rebuild_image(w: World) -> void:
	if w.chart_img == null or w.chart_bits.is_empty():
		return
	for y in w.gen.height:
		for x in w.gen.width:
			if seen(w, Vector2i(x, y)):
				w.chart_img.set_pixel(x, y, color_of(w, Vector2i(x, y)))
	w.chart_dirty = true
	_commit(w)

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
