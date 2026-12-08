## Batch 11 (hd-preview): you can only see 1-2 tiles into solid ground (Dustin: "you can't see more than a layer or two
## into the walls").
##
## Distance of a solid tile = Chebyshev (8-neighbour) distance to the nearest non-solid tile (air, open cave, pool water, a
## trunk or leaf, a back-wall-only cell: background walls are NOT solid for this, so a dug cell always opens the ground
## around it). Level: 1 (touches open space) fully visible, 2 dimmed, 3 or more near-black (the underground's darkness).
## The world edge counts as solid (bedrock), so it never lights the ground along it.
##
## Cached per chunk on a collision-free overlay TileMapLayer (one dim tile, one dark tile, a flat colour so it needs no 2x art
## and works at 1x and 2x), painted once when the chunk loads. World.set_tile recomputes the 5x5 block around the changed
## cell (levels are capped at 3, so only cells within 2 tiles of a change can move). Changes are instant (no fade, nothing
## animated, no per-frame work: this class has no _process).
class_name DarkWalls
extends RefCounted

const T := 32
const DARK_COL := Color8(8, 6, 12)   # cap 246; reads as the unlit underground
const DIM_ALPHA := 0.5
const Z := 1                         # above the terrain, blend lips and glints (z 0); below every actor (z >= 2)

static var enabled := true           # shots flip this for the "before" look
static var _solid := PackedByteArray()
static var _ts: TileSet

static func reset() -> void:
	_solid = PackedByteArray()
	_ts = null

static func _table() -> PackedByteArray:
	if _solid.is_empty():
		var n := maxi(GameData.blocks.size(), 64)
		_solid.resize(n)
		for i in n:
			_solid[i] = 1 if (i < GameData.blocks.size() and GameData.is_solid(i)) else 0
	return _solid

static func solid_tile(gen: WorldGen, x: int, y: int) -> bool:
	var tb := _table()
	var id := gen.get_t(x, y)
	return id < tb.size() and tb[id] == 1

## 0 = not solid, 1 visible, 2 dim, 3 dark. Reference implementation (tests compare the chunk pass against it).
static func level_at(gen: WorldGen, x: int, y: int) -> int:
	if not solid_tile(gen, x, y):
		return 0
	for r in [1, 2]:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) == r and not solid_tile(gen, x + dx, y + dy):
					return r
	return 3

## Levels for a rect of cells (row-major, w x h) with two separable dilation passes: much cheaper than 25 reads per cell.
static func levels_rect(gen: WorldGen, x0: int, y0: int, w: int, h: int) -> PackedByteArray:
	var tb := _table()
	var W := w + 4
	var H := h + 4
	var open := PackedByteArray()
	open.resize(W * H)
	for yy in H:
		var gy := y0 - 2 + yy
		for xx in W:
			var id := gen.get_t(x0 - 2 + xx, gy)
			open[yy * W + xx] = 0 if (id < tb.size() and tb[id] == 1) else 1
	var d1 := _dilate(open, W, H, 1)
	var d2 := _dilate(open, W, H, 2)
	var out := PackedByteArray()
	out.resize(w * h)
	for yy in h:
		for xx in w:
			var i := (yy + 2) * W + xx + 2
			var lv := 0
			if open[i] == 0:
				lv = 1 if d1[i] == 1 else (2 if d2[i] == 1 else 3)
			out[yy * w + xx] = lv
	return out

static func _dilate(m: PackedByteArray, W: int, H: int, r: int) -> PackedByteArray:
	var a := PackedByteArray()
	a.resize(W * H)
	for y in H:
		for x in W:
			var v := 0
			for dx in range(maxi(0, x - r), mini(W - 1, x + r) + 1):
				if m[y * W + dx] == 1:
					v = 1
					break
			a[y * W + x] = v
	var b := PackedByteArray()
	b.resize(W * H)
	for y in H:
		for x in W:
			var v := 0
			for dy in range(maxi(0, y - r), mini(H - 1, y + r) + 1):
				if a[dy * W + x] == 1:
					v = 1
					break
			b[y * W + x] = v
	return b

# ------------------------------------------------------------------ layer
static func tileset() -> TileSet:
	if _ts != null:
		return _ts
	var img := Image.create(T * 2, T, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 0, T, T), Color(DARK_COL, DIM_ALPHA))
	img.fill_rect(Rect2i(T, 0, T, T), Color(DARK_COL, 1.0))
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(img)
	src.texture_region_size = Vector2i(T, T)
	src.create_tile(Vector2i(0, 0))
	src.create_tile(Vector2i(1, 0))
	_ts = TileSet.new()
	_ts.tile_size = Vector2i(T, T)
	_ts.add_source(src, 0)
	return _ts

static func new_layer() -> TileMapLayer:
	var l := TileMapLayer.new()
	l.tile_set = tileset()
	l.collision_enabled = false
	l.navigation_enabled = false
	l.z_index = Z
	l.name = "Dark"
	l.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return l

static func set_level(layer: TileMapLayer, c: Vector2i, lv: int) -> void:
	if lv >= 2 and enabled:
		layer.set_cell(c, 0, Vector2i(lv - 2, 0))
	elif layer.get_cell_source_id(c) != -1:
		layer.erase_cell(c)

static func paint_chunk(w: World, layer: TileMapLayer, k: Vector2i, size: int) -> void:
	if not enabled:
		return
	var x0 := k.x * size
	var y0 := k.y * size
	var cw := mini(size, w.gen.width - x0)
	var ch := mini(size, w.gen.height - y0)
	var lv := levels_rect(w.gen, x0, y0, cw, ch)
	for yy in ch:
		for xx in cw:
			var l := lv[yy * cw + xx]
			if l >= 2:
				layer.set_cell(Vector2i(x0 + xx, y0 + yy), 0, Vector2i(l - 2, 0))

## Recompute the 5x5 block around a changed cell on whichever chunks are loaded.
static func update(w: World, c: Vector2i) -> void:
	if not enabled:
		return
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var cc := c + Vector2i(dx, dy)
			if cc.x < 0 or cc.y < 0 or cc.x >= w.gen.width or cc.y >= w.gen.height:
				continue
			var key := Vector2i(floori(float(cc.x) / World.CHUNK), floori(float(cc.y) / World.CHUNK))
			if w.chunks.has(key) and w.chunks[key].get("dk") != null:
				set_level(w.chunks[key].dk, cc, level_at(w.gen, cc.x, cc.y))

## What the dark layer shows at `c` for a loaded chunk: 1 visible, 2 dim, 3 dark (0 = not solid); -1 = chunk not loaded.
static func shown_level(w: World, c: Vector2i) -> int:
	var key := Vector2i(floori(float(c.x) / World.CHUNK), floori(float(c.y) / World.CHUNK))
	if not w.chunks.has(key) or w.chunks[key].get("dk") == null:
		return -1
	var layer: TileMapLayer = w.chunks[key].dk
	if layer.get_cell_source_id(c) == -1:
		return 1 if solid_tile(w.gen, c.x, c.y) else 0
	return 2 + layer.get_cell_atlas_coords(c).x
