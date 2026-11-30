## Builds the runtime TileSet from Squid's 32 px atlases (assets/tiles/riven_tiles_32.png for terrain,
## assets/house/house_32.png for plank walls). Each block id in data/blocks.json owns atlas column `id`;
## rows are variants: 0 = fill A, 1 = fill B, 2 = top exposed (grass cap / stone lip / leaf / ice top);
## trunk only: 3 = base, 4 = crown (inside leaves), 5 = snag (no leaves touching). All ids use Squid's art now.
class_name TilesetBuilder
extends RefCounted

const T := 32
const BACKWALL_EARTH := 12
const BACKWALL_STONE := 13
const ATLAS_COUNT := 14
const VARIANTS := 6
const TERRAIN := "res://assets/tiles/riven_tiles_32.png"
const HOUSE := "res://assets/house/house_32.png"
## id -> [fill A, fill B, top] as [sheet, col, row] (sheet "t" terrain / "h" house); null = procedural.
const MAP := {
	1: [["t", 0, 0], ["t", 1, 0], ["t", 0, 0]],      # dirt: forest fill (dug tops stay plain)
	2: [["t", 2, 0], ["t", 2, 0], ["t", 2, 0]],      # ash grass: forest edge_n (grass cap)
	3: [["t", 0, 3], ["t", 1, 3], ["t", 2, 3]],      # stone: cave fill / cave lip
	4: [["t", 7, 6], ["t", 7, 6], ["t", 7, 6]],      # cutstone: block/cut_plain
	5: [["t", 1, 10], ["t", 2, 10], ["t", 3, 10], ["t", 0, 10], ["t", 5, 10], ["t", 4, 10]],   # trunk: mid_a, mid_b, top, base, crown, snag
	6: [["t", 0, 14], ["t", 1, 14], ["t", 2, 14]],   # leaves (passable): fill_a, fill_b, edge_n
	9: [["t", 0, 17], ["t", 1, 17], ["t", 2, 17]],   # ice: fill_a, fill_b, edge_n
	7: [["t", 0, 6], ["t", 1, 6], ["t", 0, 6]],      # ember ore
	8: [["t", 0, 3], ["t", 1, 3], ["t", 0, 3]],      # bedrock: cave fill, darkened below
	10: [["h", 0, 0], ["h", 1, 0], ["h", 2, 0]],     # plank: house wall set
	11: [["t", 0, 11], ["t", 1, 11], ["t", 2, 11]],  # ash soil: fill_a, fill_b, edge_n
	12: [["t", 1, 7], ["t", 0, 7], ["t", 1, 7]],     # back wall earth: bg/forest_soil
	13: [["t", 4, 7], ["t", 5, 7], ["t", 4, 7]],     # back wall stone: bg/cave_rock
}
const HAS_TOP := [2, 3, 6, 9, 10, 11]   # ids whose row 2 differs (only used when the cell above is open)

static func build() -> TileSet:
	var tex := ImageTexture.create_from_image(atlas_image())
	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, 1)
	ts.set_physics_layer_collision_mask(0, 0)
	ts.add_physics_layer()   # 1: one-way leaf tops (only the player collides; down + jump drops through)
	ts.set_physics_layer_collision_layer(1, LEAF_TOP_LAYER)
	ts.set_physics_layer_collision_mask(1, 0)
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(T, T)
	ts.add_source(src, 0)
	var h := T / 2.0
	var square := PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)])
	for id in ATLAS_COUNT:
		for v in VARIANTS:
			var c := Vector2i(id, v)
			src.create_tile(c)
			if id < GameData.blocks.size() and GameData.is_solid(id):
				var td := src.get_tile_data(c, 0)
				td.add_collision_polygon(0)
				td.set_collision_polygon_points(0, 0, square)
			elif id == LEAVES_ID and v == 2:   # leaves edge_n (the canopy top): stand on it, jump up through it
				var tdl := src.get_tile_data(c, 0)
				tdl.add_collision_polygon(1)
				tdl.set_collision_polygon_points(1, 0, square)
				tdl.set_collision_polygon_one_way(1, 0, true)
	# Squid's wall sets: source 1 = plank (house_32), source 2 = stone (stone_32). Only 1x1 wall / lintel / hole
	# cells are tiles; doors and furniture are RaidPiece sprites. Holes have no collision.
	for sid: int in [SRC_PLANK, SRC_STONE]:
		var info := wall_info(sid)
		var t: Texture2D = load(String(info.png)) if ResourceLoader.exists(String(info.png)) else null
		var ws := TileSetAtlasSource.new()
		ws.texture = t if t else ImageTexture.create_from_image(Image.create(T * 8, T * 8, false, Image.FORMAT_RGBA8))
		ws.texture_region_size = Vector2i(T, T)
		ts.add_source(ws, sid)
		for c: Vector2i in info.solid:
			ws.create_tile(c)
			var td := ws.get_tile_data(c, 0)
			td.add_collision_polygon(0)
			td.set_collision_polygon_points(0, 0, square)
		for c: Vector2i in info.holes:
			ws.create_tile(c)
		for c: Vector2i in (info.back as Dictionary).values():
			ws.create_tile(c)
	_add_frost_source(ts, square)
	return ts

## Squid's frost decor (riven_tiles_32 rows 20-28, README "Frost decor"): source 3 is the terrain sheet itself, one tile
## per named cell. Collision from the json: missing / "full" = square, "poly" = its polygon, "none" = passable
## (water, icicles, shrub, rime rock). All static: no animation, no sparkle.
const SRC_FROST := 3
const FROST_ROW0 := 20
static var _frost: Dictionary = {}

## name ("snow_grass/edge_n", "pond/surface_l", "prop/frost/shrub", ...) -> {coord: Vector2i, collision, poly}
static func frost_info() -> Dictionary:
	if not _frost.is_empty():
		return _frost
	var path := TERRAIN.get_basename() + ".json"
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(v) == TYPE_DICTIONARY:
		for t: Dictionary in (v as Dictionary).get("tiles", []):
			var ac: Array = t.get("atlas_coords", [0, 0])
			if int(ac[1]) >= FROST_ROW0:
				_frost[String(t.get("name", ""))] = {"coord": Vector2i(int(ac[0]), int(ac[1])), "collision": String(t.get("collision", "full")), "poly": t.get("poly", []), "friction": float((t.get("custom", {}) as Dictionary).get("friction", 1.0))}
	return _frost

static func frost_coord(name: String) -> Vector2i:
	return (frost_info().get(name, {}) as Dictionary).get("coord", Vector2i(-1, -1))

static func _add_frost_source(ts: TileSet, square: PackedVector2Array) -> void:
	var t: Texture2D = load(TERRAIN) if ResourceLoader.exists(TERRAIN) else null
	var fs := TileSetAtlasSource.new()
	fs.texture = t if t else ImageTexture.create_from_image(Image.create(T * 8, T * 29, false, Image.FORMAT_RGBA8))
	fs.texture_region_size = Vector2i(T, T)
	ts.add_source(fs, SRC_FROST)
	for nm: String in frost_info():
		var fi: Dictionary = _frost[nm]
		var c: Vector2i = fi.coord
		if fs.has_tile(c):
			continue
		fs.create_tile(c)
		var col := String(fi.collision)
		if col == "none":
			continue
		var td := fs.get_tile_data(c, 0)
		td.add_collision_polygon(0)
		if col == "poly":
			var pts := PackedVector2Array()
			for pp: Array in fi.poly:
				pts.append(Vector2(float(pp[0]), float(pp[1])))
			td.set_collision_polygon_points(0, 0, pts)
		else:
			td.set_collision_polygon_points(0, 0, square)

const LEAVES_ID := 6
const LEAF_TOP_LAYER := 8   # physics bit for one-way leaf tops (1 world, 2 player, 4 enemies)
const SRC_PLANK := 1
const SRC_STONE := 2
## Wall-piece names in Squid's order; N1 E2 S4 W8 side mask -> piece (stone/README.md).
const MASK_PIECE := {15: "fill_a", 14: "edge_n", 11: "edge_s", 7: "edge_w", 13: "edge_e", 6: "outer_nw", 12: "outer_ne",
	3: "outer_sw", 9: "outer_se", 4: "col_top", 5: "col_mid", 1: "col_bot", 2: "row_l", 10: "row_mid", 8: "row_r", 0: "single"}
const FRAME := {6: "frame_nw", 12: "frame_ne", 3: "frame_sw", 9: "frame_se"}
static var _info: Dictionary = {}

## {png, pieces: name -> coord, lintel, hole: {top: {mask: coord}, bottom: {...}}, solid: [coords], holes: [coords], back: name -> coord}
static func wall_info(sid: int) -> Dictionary:
	if _info.has(sid):
		return _info[sid]
	var base := "res://assets/house/house_32" if sid == SRC_PLANK else "res://assets/stone/stone_32"
	var d: Dictionary = {}
	if FileAccess.file_exists(base + ".json"):
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
		d = v if typeof(v) == TYPE_DICTIONARY else {}
	var pref := "wall/" if sid == SRC_PLANK else "stone_wall/"
	var out := {"png": base + ".png", "pieces": {}, "lintel": Vector2i(-1, -1), "hole": {"top": {}, "bottom": {}}, "solid": [], "holes": [], "back": {}}
	for tdict: Dictionary in d.get("tiles", []):
		var nm := String(tdict.get("name", ""))
		var ac: Array = tdict.get("atlas_coords", [0, 0])
		var c := Vector2i(int(ac[0]), int(ac[1]))
		if nm.begins_with(pref):
			var piece := nm.substr(pref.length())
			if piece.begins_with("lintel"):
				out.lintel = c
			out.pieces[piece] = c
			out.solid.append(c)
		elif nm.begins_with("wall_hole/") or nm.begins_with("stone_hole/"):
			out.holes.append(c)
		elif nm.begins_with("backwall/"):
			out.back[nm.substr(9)] = c
	var hl: Dictionary = d.get("hole_lookup", {})
	for role: String in ["top", "bottom"]:
		var m: Dictionary = hl.get(role, {})
		for k: String in m.keys():
			out.hole[role][int(k)] = Vector2i(int(m[k][0]), int(m[k][1]))
	_info[sid] = out
	return out

## Wall piece for a side mask (diagonals ignored: 15 alternates fill_a / fill_b by cell).
## `open_diag`: for corner masks the inner diagonal is not wall (a 1-thick room frame): use frame_* (Squid, 8x5 house).
static func wall_piece(sid: int, mask: int, cell: Vector2i, open_diag := false) -> Vector2i:
	var info := wall_info(sid)
	var nm := String(MASK_PIECE.get(mask, "single"))
	if open_diag and FRAME.has(mask) and (info.pieces as Dictionary).has(FRAME[mask]):
		nm = FRAME[mask]
	if mask == 15 and ((cell.x * 7 + cell.y * 13) & 1) == 1:
		nm = "fill_b"
	return info.pieces.get(nm, Vector2i(0, 0))

static func hole_piece(sid: int, role: String, mask: int) -> Vector2i:
	var h: Dictionary = wall_info(sid).hole.get(role, {})
	var keep := 11 if role == "top" else 14   # top uses N/E/W, bottom uses S/E/W
	return h.get(mask & keep, h.get(0, Vector2i(0, 0)))

static func _sheet(path: String) -> Image:
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	if t == null:
		return null
	var img := t.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img

static func atlas_image() -> Image:
	var img := Image.create(T * ATLAS_COUNT, T * VARIANTS, false, Image.FORMAT_RGBA8)
	var sheets := {"t": _sheet(TERRAIN), "h": _sheet(HOUSE)}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for id in ATLAS_COUNT:
		for v in VARIANTS:
			var dst := Vector2i(id * T, v * T)
			var m: Array = MAP.get(id, [])
			var sh: Image = sheets.get(String(m[v][0])) if v < m.size() else null
			if sh != null:
				img.blit_rect(sh, Rect2i(int(m[v][1]) * T, int(m[v][2]) * T, T, T), dst)
				if id == WorldGen.BEDROCK:
					for y in T:
						for x in T:
							img.set_pixelv(dst + Vector2i(x, y), img.get_pixelv(dst + Vector2i(x, y)).darkened(0.55))
			else:
				_paint(img, id, rng, dst)
	return img

const TRUNK_TOP := 2    # variant rows of block 5 (MAP order: mid_a, mid_b, top, base, crown, snag)
const TRUNK_BASE := 3
const TRUNK_CROWN := 4
const TRUNK_SNAG := 5

## Trunk art: base when the cell below isn't trunk, crown at the top inside leaves, snag at a bare top, else mid.
## Trunk cell art (Squid): base where the cell below isn't trunk; the top cell is crown inside the canopy (leaves at
## its side), top under a canopy (leaves only above), snag with no leaves touching; mid_a / mid_b otherwise.
static func trunk_coord(cell: Vector2i, below_trunk: bool, above_trunk: bool, leaves_side: bool, leaves_above := false) -> Vector2i:
	if not below_trunk:
		return Vector2i(5, TRUNK_BASE)
	if not above_trunk:
		if leaves_side:
			return Vector2i(5, TRUNK_CROWN)
		return Vector2i(5, TRUNK_TOP if leaves_above else TRUNK_SNAG)
	return Vector2i(5, (cell.x * 7 + cell.y * 13) & 1)

## Atlas coord for block `id` at `cell`, given whether the cell above is open (not solid; for leaves: not leaves).
static func coord_for(id: int, cell: Vector2i, open_above: bool) -> Vector2i:
	if open_above and id in HAS_TOP:
		return Vector2i(id, 2)
	return Vector2i(id, (cell.x * 7 + cell.y * 13) & 1)

static func _col(id: int) -> Color:
	match id:
		BACKWALL_EARTH: return Color("#2a1f1c")
		BACKWALL_STONE: return Color("#26262d")
	var b: Dictionary = GameData.block(id)
	return Color(b.get("color", "#ff00ff"))

## Procedural 32 px fallback (air, leaves, ice, and anything without atlas art).
static func _paint(img: Image, id: int, rng: RandomNumberGenerator, o: Vector2i) -> void:
	if id == 0:
		img.fill_rect(Rect2i(o.x, o.y, T, T), Color(0, 0, 0, 0))
		return
	var base := _col(id)
	for y in T:
		for x in T:
			var c := base
			var n := rng.randf()
			if n < 0.18:
				c = base.darkened(0.18)
			elif n > 0.9:
				c = base.lightened(0.12)
			match id:
				6: # burnt canopy: ragged alpha in 2 px clumps
					var n2 := float(((x / 2) * 31 + (y / 2) * 17 + id) % 23) / 23.0
					if n2 < 0.22:
						c = Color(0, 0, 0, 0)
					elif n2 > 0.85:
						c = Color("#a3532d")
				9: # ice: shine diagonal
					c = Color(base, 0.85)
					if (x + y) % 18 == 0:
						c = Color(1, 1, 1, 0.95)
			img.set_pixel(o.x + x, o.y + y, c)
