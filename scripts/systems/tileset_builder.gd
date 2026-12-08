## Builds the runtime TileSet from Squid's 32 px atlases (assets/tiles/riven_tiles_32.png for terrain,
## assets/house/house_32.png for plank walls). Each block id in data/blocks.json owns atlas column `id`;
## rows are variants: 0 = fill A, 1 = fill B, 2 = top exposed (grass cap / stone lip / leaf / ice top);
## trunk only: 3 = base, 4 = crown (inside leaves), 5 = snag (no leaves touching). All ids use Squid's art now.
class_name TilesetBuilder
extends RefCounted

const T := 32
const BACKWALL_EARTH := 12
const BACKWALL_STONE := 13
const BACKWALL_FROST := 14   # dug back wall per biome (Squid refine step 2): frost soil
const BACKWALL_ASH := 15     # Cutstone / ash soil
const BACKWALL_ICE := 16     # behind dug ice
const RUIN_COL := 17         # not a block id: Cutstone-biome surface ruins drawn in the user's tan cobble (visual only)
const ATLAS_COUNT := 25   # batch 10: + mixed transition ids 21-24
const VARIANTS := 10         # rows 0-5 as before; 6-9 = Squid's refine variants (EXTRA)
const TERRAIN := "res://assets/tiles/riven_tiles_32.png"
const HOUSE := "res://assets/house/house_32.png"
const PALEFEN := "res://assets/tiles/palefen_32.png"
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
	14: [["t", 6, 31], ["t", 7, 31], ["t", 6, 31]],  # dug back wall, Frost: bg/frost_soil_a, _b
	15: [["t", 0, 32], ["t", 1, 32], ["t", 0, 32]],  # dug back wall, Cutstone: bg/ash_a, _b
	16: [["t", 2, 32], ["t", 2, 32], ["t", 2, 32]],  # dug back wall behind ice: bg/ice_a
	17: [["t", 0, 37], ["t", 1, 37], ["t", 2, 37]],  # RUIN_COL: the user's tan cobble ruin/fill_a, fill_b, edge_n (rows 37-39)
	18: [["p", 0, 0], ["p", 1, 0], ["p", 2, 0]],     # fen grass
	19: [["p", 0, 1], ["p", 1, 1], ["p", 2, 1]],     # fen peat
	20: [["p", 0, 2], ["p", 1, 2], ["p", 2, 2]],     # palegleam ore
	# batch 10 mixed transition tiles: the dominant material's cells here (fallback / icons); the world draws them through
	# terrain_art (dominant terrain set) plus the minority blobs on the chunk blend layer (BlendTiles)
	21: [["t", 0, 0], ["t", 1, 0], ["t", 0, 0]],     # dirt_stone: forest fill
	22: [["t", 0, 3], ["t", 1, 3], ["t", 2, 3]],     # stone_dirt: cave fill
	23: [["p", 0, 1], ["p", 1, 1], ["p", 2, 1]],     # peat_stone: fen peat
	24: [["t", 0, 3], ["t", 1, 3], ["t", 2, 3]],     # stone_peat: cave fill
}
## Squid's refine variants (REFINE_STEP2.md, new rows 29-32 of riven_tiles_32) composed into atlas rows 6-9:
## id -> {atlas row: [sheet, col, row]}. FILL_ROWS / TOP_ROWS below say which rows the position hash picks from.
const EXTRA := {
	# the user's repaint (2026-11-30 13:05) replaced forest / cave rows 0-5: dirt / grass / stone variants come from
	# their sheet too (plain fill slots foot_45_r / _l, the edge_n cap), not Squid's row-29 refine cells
	1: {6: ["t", 4, 2], 7: ["t", 5, 2]},                         # forest/foot_45_r, foot_45_l (plain fill in the user's sheet)
	2: {8: ["t", 2, 0], 9: ["t", 2, 0]},                         # forest/edge_n (one grass cap in the user's sheet)
	3: {6: ["t", 4, 5], 7: ["t", 5, 5], 8: ["t", 2, 3]},         # cave/foot_45_r, foot_45_l, edge_n
	5: {6: ["t", 1, 31]},                                         # trunk/mid_c
	6: {6: ["t", 1, 30]},                                         # leaves/fill_c
	8: {6: ["t", 4, 5], 7: ["t", 5, 5]},                         # bedrock: the user's cave fill (darkened)
	9: {6: ["t", 3, 30], 7: ["t", 4, 30]},                       # ice/fill_c, fill_d
	11: {6: ["t", 7, 29], 8: ["t", 0, 30]},                      # ash_soil/fill_c, edge_n_b
	12: {6: ["t", 2, 31], 7: ["t", 3, 31], 8: ["t", 3, 32]},     # bg/forest_soil_b, _c, forest_roots_b
	13: {6: ["t", 4, 31], 7: ["t", 5, 31]},                      # bg/cave_rock_c, _d
}
const HAS_TOP := [2, 3, 6, 9, 10, 11, 18, 19, 20]   # ids whose row 2 differs (only used when the cell above is open)

static func build() -> TileSet:
	var tex: Texture2D = atlas_texture()
	if RenderFX.features().normals and has_normals():
		var ct := CanvasTexture.new()   # Squid's _n.png sheets composed into the same layout as the diffuse atlas
		ct.diffuse_texture = tex
		ct.normal_texture = atlas_texture(true)
		ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tex = ct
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
	# batch 9 HD: the padded runtime texture is rebuilt from the image's real pixels in 1x region coords, which scrambles a
	# 2x (size-overridden) atlas; nearest filtering + the whole-pixel camera need no padding.
	src.use_texture_padding = HD.hd_path(TERRAIN) == "" and HD.hd_path(HOUSE) == "" and HD.hd_path(PALEFEN) == ""
	ts.add_source(src, 0)
	var h := T / 2.0
	var square := PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)])
	for id in ATLAS_COUNT:
		for v in VARIANTS:
			var c := Vector2i(id, v)
			src.create_tile(c)
			if (id < GameData.blocks.size() and GameData.is_solid(id)) or id == RUIN_COL:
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
		var t: Texture2D = RenderFX.load_lit(String(info.png))
		var ws := TileSetAtlasSource.new()
		ws.texture = t if t else ImageTexture.create_from_image(Image.create(T * 8, T * 8, false, Image.FORMAT_RGBA8))
		ws.texture_region_size = Vector2i(T, T)
		ws.use_texture_padding = HD.hd_path(String(info.png)) == ""   # batch 9 HD: see source 0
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
	BlendTiles.add_transition_sources(ts, square)   # batch 10: Squid's mixed transition sheets (2x drop only)
	return ts

## Squid's frost decor (riven_tiles_32 rows 20-28, README "Frost decor"): source 3 is the terrain sheet itself, one tile
## per named cell. Collision from the json: missing / "full" = square, "poly" = its polygon, "none" = passable
## (water, icicles, shrub, rime rock). All static: no animation, no sparkle.
const SRC_FROST := 3
const FROST_ROW0 := 20
## Source 3 stays frost-only: rows 29-32 also hold forest / cave / bg refine variants (composed into source 0 instead).
const FROST_PREFIXES := ["snow_grass/", "snow_dirt/", "pond/", "prop/frost/", "twig/", "fen_pool/", "prop/palefen/"]   # twig/ = Squid canopy decor (row 36); fen_pool/ + prop/palefen/ = Pale Fen decor (rows 49-51)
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
			var fname := String(t.get("name", ""))
			if int(ac[1]) >= FROST_ROW0 and FROST_PREFIXES.any(func(pf: String) -> bool: return fname.begins_with(pf)):
				_frost[String(t.get("name", ""))] = {"coord": Vector2i(int(ac[0]), int(ac[1])), "collision": String(t.get("collision", "full")), "poly": t.get("poly", []), "friction": float((t.get("custom", {}) as Dictionary).get("friction", 1.0))}
	return _frost

static func frost_coord(name: String) -> Vector2i:
	return (frost_info().get(name, {}) as Dictionary).get("coord", Vector2i(-1, -1))

static func _add_frost_source(ts: TileSet, square: PackedVector2Array) -> void:
	var t: Texture2D = RenderFX.load_lit(TERRAIN)
	var fs := TileSetAtlasSource.new()
	fs.texture = t if t else ImageTexture.create_from_image(Image.create(T * 8, T * 29, false, Image.FORMAT_RGBA8))
	fs.texture_region_size = Vector2i(T, T)
	fs.use_texture_padding = HD.hd_path(TERRAIN) == ""   # batch 9 HD: padding rebuilds a 2x sheet in 1x coords (scrambles)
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
	# Squid's peered terrain pieces (edges, outer / inner corners, 1-wide pieces) on the same sheet source
	for tn: String in terrain_pieces():
		for bits: int in terrain_pieces()[tn]:
			for c: Vector2i in terrain_pieces()[tn][bits]:
				if fs.has_tile(c):
					continue
				fs.create_tile(c)
				var td := fs.get_tile_data(c, 0)
				if tn == "leaves":
					if bits & 1 == 0:   # canopy top (north open): stand on it, jump up through it (one-way, player only)
						td.add_collision_polygon(1)
						td.set_collision_polygon_points(1, 0, square)
						td.set_collision_polygon_one_way(1, 0, true)
				elif String(_terr_col.get(c, "full")) != "none":
					td.add_collision_polygon(0)
					td.set_collision_polygon_points(0, 0, square)
	_add_slope_tiles(fs)


static func _add_slope_tiles(fs: TileSetAtlasSource) -> void:
	for family: String in Hammer.COORDS:
		var slots: Dictionary = Hammer.COORDS[family]
		for shape: String in slots:
			var c: Vector2i = slots[shape]
			if not fs.has_tile(c):
				fs.create_tile(c)
			var td := fs.get_tile_data(c, 0)
			if td.get_collision_polygons_count(0) == 0:
				td.add_collision_polygon(0)
			td.set_collision_polygon_points(0, 0, Hammer.poly(shape))


# ------------------------------------------------------------------ auto-tiling (Squid's terrain_set_0 peering)
## Peering bits: sides N1 E2 S4 W8, corners NE16 SE32 SW64 NW128 (a corner only counts when both its sides connect).
const PEER_BITS := {"top_side": 1, "right_side": 2, "bottom_side": 4, "left_side": 8, "top_right_corner": 16,
	"bottom_right_corner": 32, "bottom_left_corner": 64, "top_left_corner": 128}
const PEER_DIRS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, -1), Vector2i(1, 1),
	Vector2i(-1, 1), Vector2i(-1, -1)]
## Every terrain on the sheet now has all 16 side patterns (Squid's gapfix added forest / cave col_* / row_* / single,
## rows 33-34), so the old side fallback is gone: a missing pattern only falls through to the plain fill.
const SALT_TERRAIN := 104
static var _terr: Dictionary = {}       # terrain name -> {peering bits: [coords, variants in sheet order]}
static var _terr_col: Dictionary = {}   # coord -> json collision

static func terrain_pieces() -> Dictionary:
	if not _terr.is_empty():
		return _terr
	var path := TERRAIN.get_basename() + ".json"
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(v) != TYPE_DICTIONARY:
		return _terr
	var names: Dictionary = ((v as Dictionary).get("terrain_set_0", {}) as Dictionary).get("terrains", {})
	for t: Dictionary in (v as Dictionary).get("tiles", []):
		if t.get("terrain") == null:
			continue   # slopes / feet / props: not auto-tiled
		var tn := String(t.get("name", "")).get_slice("/", 0)
		if not names.has(tn):
			continue
		var bits := 0
		for pn: String in t.get("peering", []):
			bits |= int(PEER_BITS.get(pn, 0))
		var ac: Array = t.get("atlas_coords", [0, 0])
		var c := Vector2i(int(ac[0]), int(ac[1]))
		if not _terr.has(tn):
			_terr[tn] = {}
		if not (_terr[tn] as Dictionary).has(bits):
			_terr[tn][bits] = []
		(_terr[tn][bits] as Array).append(c)
		_terr_col[c] = String(t.get("collision", "full"))
	return _terr

## Drop corner bits whose two sides are not both connected (Godot's MATCH_CORNERS_AND_SIDES convention).
static func normalize_peering(bits: int) -> int:
	var b := bits & 15
	var corner_sides := {16: 1 | 2, 32: 2 | 4, 64: 4 | 8, 128: 8 | 1}
	for cb: int in corner_sides:
		if bits & cb and (bits & int(corner_sides[cb])) == int(corner_sides[cb]):
			b |= cb
	return b

static func _popcount(x: int) -> int:
	var n := 0
	while x:
		n += x & 1
		x >>= 1
	return n

## The sheet coord (source SRC_FROST) for a terrain cell with these neighbour bits: the exact peering match, else the
## closest corner set with the same sides, else the side fallback; variants with equal peering are position-hashed.
static func terrain_piece(terrain: String, bits: int, cell: Vector2i) -> Vector2i:
	var tp: Dictionary = terrain_pieces().get(terrain, {})
	if tp.is_empty():
		return Vector2i(-1, -1)
	var b := normalize_peering(bits)
	if not tp.has(b):
		var best := -1
		var best_d := 99
		for k: int in tp:
			if (k & 15) == (b & 15):
				var d := _popcount(k ^ b)
				if d < best_d or (d == best_d and k < best):
					best = k
					best_d = d
		if best < 0:
			best = 255 if tp.has(255) else int(tp.keys()[0])
		b = best
	var list: Array = tp[b]
	return list[RenderFX.pick(cell, list.size(), SALT_TERRAIN)]

## Name of a sheet coord ("leaves/edge_s_b"), for tests and shots.
static func sheet_name(c: Vector2i) -> String:
	var path := TERRAIN.get_basename() + ".json"
	if not _names.is_empty():
		return String(_names.get(c, ""))
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(v) == TYPE_DICTIONARY:
		for t: Dictionary in (v as Dictionary).get("tiles", []):
			var ac: Array = t.get("atlas_coords", [0, 0])
			_names[Vector2i(int(ac[0]), int(ac[1]))] = String(t.get("name", ""))
	return String(_names.get(c, ""))
static var _names: Dictionary = {}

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
	if mask == 15:   # fill_a / fill_b / fill_c (refine row) by position hash
		var fills: Array = ["fill_a", "fill_b", "fill_c"].filter(func(f: String) -> bool: return (info.pieces as Dictionary).has(f))
		if not fills.is_empty():
			nm = String(fills[RenderFX.pick(cell, fills.size(), SALT_WALL)])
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

## Re-point the built TileSet's sources at lit (normal-mapped) or flat textures for the current tier.
static func apply_tier(ts: TileSet) -> void:
	var normals: bool = RenderFX.features().normals
	var s0 := ts.get_source(0) as TileSetAtlasSource
	var diffuse := RenderFX.flat(s0.texture)
	if normals and has_normals():
		if not s0.texture is CanvasTexture:
			var ct := CanvasTexture.new()
			ct.diffuse_texture = diffuse
			ct.normal_texture = atlas_texture(true)
			ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			s0.texture = ct
	else:
		s0.texture = diffuse
	for sid: int in [SRC_PLANK, SRC_STONE, SRC_FROST]:
		if not ts.has_source(sid):
			continue
		var src := ts.get_source(sid) as TileSetAtlasSource
		var path := TERRAIN if sid == SRC_FROST else String(wall_info(sid).png)
		var flat := RenderFX.flat(src.texture)
		src.texture = RenderFX.lit(flat, path) if normals else flat

# ------------------------------------------------------------------ emissive (Squid's <sheet>_e.png, L8 masks)
static func emissive_path(path: String) -> String:
	return path.get_basename() + "_e.png"

## TileSet for the emissive layer: same sources / coords as build(), each texture a CanvasTexture (diffuse + the _e mask
## as its specular map, which world_grade_emissive / emissive.gdshader turn into alpha). Only cells with emissive
## pixels exist, so the layer stays sparse. World draws it unshaded over the terrain: ore glints read in dark caves.
static var _em_ts: TileSet
static func emissive_tileset() -> TileSet:
	if _em_ts != null:
		return _em_ts
	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	_add_em_source(ts, 0, atlas_image(), atlas_image(false, true))
	for sid: int in [SRC_PLANK, SRC_STONE]:
		var png := String(wall_info(sid).png)
		_add_em_source(ts, sid, _sheet(png), _sheet(emissive_path(png)))
	_add_em_source(ts, SRC_FROST, _sheet(TERRAIN), _sheet(emissive_path(TERRAIN)), true)
	_em_ts = ts
	return ts

## Cells (x, y) of a mask that hold any emissive pixel (native byte counts per cell row: fast enough at load).
static func emissive_cells(mask: Image) -> Dictionary:
	var out := {}
	if mask == null:
		return out
	var m := mask.duplicate() as Image
	m.convert(Image.FORMAT_L8)
	var data := m.get_data()
	var w := m.get_width()
	for cy in m.get_height() / T:
		for cx in w / T:
			for yy in T:
				var start := (cy * T + yy) * w + cx * T
				if data.slice(start, start + T).count(0) < T:
					out[Vector2i(cx, cy)] = true
					break
	return out

static func _add_em_source(ts: TileSet, sid: int, dif: Image, mask: Image, frost_only := false) -> void:
	var src := TileSetAtlasSource.new()
	src.texture_region_size = Vector2i(T, T)
	var ct := CanvasTexture.new()
	ct.diffuse_texture = ImageTexture.create_from_image(dif if dif != null else Image.create(T, T, false, Image.FORMAT_RGBA8))
	if mask != null:
		var mm := mask.duplicate() as Image
		mm.convert(Image.FORMAT_RGBA8)   # L8 grey -> rgb; the shader reads .r
		ct.specular_texture = ImageTexture.create_from_image(mm)
	ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	src.texture = ct
	ts.add_source(src, sid)
	if mask == null or dif == null or mask.get_size() != dif.get_size():
		return
	if HD.hd_path(TERRAIN) != "":   # batch 9 HD: the 2x art has no _e (ore / glowcaps are not emissive); no glint cells
		return
	var allowed := {}
	terrain_pieces()
	if frost_only:   # the sheet source: frost decor + the auto-tiled terrain pieces
		for nm: String in frost_info():
			allowed[(_frost[nm] as Dictionary).coord] = true
		for c: Vector2i in _terr_col:
			allowed[c] = true
	for c: Vector2i in emissive_cells(mask):
		if not frost_only or allowed.has(c):
			src.create_tile(c)

static func is_emissive(sid: int, c: Vector2i) -> bool:
	var ts := emissive_tileset()
	return ts.has_source(sid) and (ts.get_source(sid) as TileSetAtlasSource).has_tile(c)

## True when Squid shipped a normal map for either sheet behind the composed atlas.
static func has_normals() -> bool:
	return ResourceLoader.exists(RenderFX.normal_path(TERRAIN)) or ResourceLoader.exists(RenderFX.normal_path(HOUSE))

const FLAT_NORMAL := Color(0.5, 0.5, 1.0, 1.0)

## Batch 9 HD: the composed atlas as a texture. With a 2x terrain sheet (assets/hd/tiles/riven_tiles_32[_n].png, same
## layout), the 1x composition is upscaled 2x nearest and every terrain-sheet cell is re-blitted from the 2x sheet; the
## texture keeps the 1x size (size override) so the TileSet grid, regions and collision stay in 32 px tiles.
## A 2x diffuse without a 2x normal sheet gets a flat 2x normal atlas (the 1x one would still line up, but stays 1x).
static func atlas_texture(normals := false) -> Texture2D:
	var img := atlas_image(normals)
	var src_paths := {"t": TERRAIN, "h": HOUSE, "p": PALEFEN}
	var hd2 := {}   # sheet kind -> 2x image (terrain, house, palefen; batch 9 full adds h / p)
	for kind: String in src_paths:
		var sp: String = RenderFX.normal_path(src_paths[kind]) if normals else src_paths[kind]
		var hp := HD.hd_path(sp)
		if hp != "":
			hd2[kind] = _sheet(hp)
	if hd2.is_empty():
		return ImageTexture.create_from_image(img)
	var k := HD.art_scale()
	var big := img.duplicate() as Image
	big.resize(img.get_width() * k, img.get_height() * k, Image.INTERPOLATE_NEAREST)
	var T2 := T * k
	for id in ATLAS_COUNT:
		for v in VARIANTS:
			var m: Array = MAP.get(id, [])
			var cell: Array = m[v] if v < m.size() else (EXTRA.get(id, {}) as Dictionary).get(v, [])
			if cell.is_empty() or not hd2.has(String(cell[0])):
				continue
			var sh2: Image = hd2[String(cell[0])]
			var dst := Vector2i(id * T2, v * T2)
			big.blit_rect(sh2, Rect2i(int(cell[1]) * T2, int(cell[2]) * T2, T2, T2), dst)
			if id == WorldGen.BEDROCK and not normals:
				for y in T2:
					for x in T2:
						big.set_pixelv(dst + Vector2i(x, y), big.get_pixelv(dst + Vector2i(x, y)).darkened(0.55))
	var it := ImageTexture.create_from_image(big)
	it.set_size_override(img.get_size())
	return it


## The composed terrain atlas; normals = true composes the matching _n.png sheets (flat normal where a sheet or a
## procedural cell has none), so the CanvasTexture's two images line up cell for cell.
static func atlas_image(normals := false, emissive := false) -> Image:
	var img := Image.create(T * ATLAS_COUNT, T * VARIANTS, false, Image.FORMAT_RGBA8)
	if normals:
		img.fill(FLAT_NORMAL)
	var sheets := {"t": _sheet(TERRAIN), "h": _sheet(HOUSE), "p": _sheet(PALEFEN)}
	if normals:
		sheets = {"t": _sheet(RenderFX.normal_path(TERRAIN)), "h": _sheet(RenderFX.normal_path(HOUSE)), "p": _sheet(RenderFX.normal_path(PALEFEN))}
	elif emissive:   # the _e masks composed in the same layout (black = not emissive)
		sheets = {"t": _sheet(emissive_path(TERRAIN)), "h": _sheet(emissive_path(HOUSE)), "p": null}
		img.fill(Color.BLACK)
		normals = true   # same skip rules as the normal atlas: no bedrock darkening, no procedural paint
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for id in ATLAS_COUNT:
		for v in VARIANTS:
			var dst := Vector2i(id * T, v * T)
			var m: Array = MAP.get(id, [])
			var cell: Array = m[v] if v < m.size() else (EXTRA.get(id, {}) as Dictionary).get(v, [])
			var sh: Image = sheets.get(String(cell[0])) if not cell.is_empty() else null
			if sh != null:
				img.blit_rect(sh, Rect2i(int(cell[1]) * T, int(cell[2]) * T, T, T), dst)
				if id == WorldGen.BEDROCK and not normals:
					for y in T:
						for x in T:
							img.set_pixelv(dst + Vector2i(x, y), img.get_pixelv(dst + Vector2i(x, y)).darkened(0.55))
			elif not normals and v < 6:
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
	return Vector2i(5, int(TRUNK_MID_ROWS[RenderFX.pick(cell, TRUNK_MID_ROWS.size(), SALT_TRUNK)]))

## Atlas coord for block `id` at `cell`, given whether the cell above is open (not solid; for leaves: not leaves).
## A surface-ruin cutstone cell in the user's tan cobble: edge_n when open above, else fill_a / fill_b by position hash.
static func ruin_coord(cell: Vector2i, open_above: bool) -> Vector2i:
	return Vector2i(RUIN_COL, 2 if open_above else RenderFX.pick(cell, 2, RUIN_COL))

static func coord_for(id: int, cell: Vector2i, open_above: bool) -> Vector2i:
	if open_above and id in HAS_TOP:
		var tops: Array = TOP_ROWS.get(id, [2])
		return Vector2i(id, int(tops[RenderFX.pick(cell, tops.size(), id + 50)]))
	var rows: Array = FILL_ROWS.get(id, [0, 1])
	return Vector2i(id, int(rows[RenderFX.pick(cell, rows.size(), id)]))

## Squid's refine plan (STYLE_RULES §7) appends variants on NEW rows (fill c / d, extra edge_n caps): list those rows
## here per id when a batch lands; ids and existing coords never move. Default: fill a / b on rows 0-1, top on row 2.
const FILL_ROWS := {1: [0, 1, 6, 7], 3: [0, 1, 6, 7], 6: [0, 1, 6], 8: [0, 1, 6, 7], 9: [0, 1, 6, 7], 11: [0, 1, 6],
	12: [0, 1, 6, 7, 8], 13: [0, 1, 6, 7]}
const TOP_ROWS := {2: [2, 8, 9], 3: [2, 8], 11: [2, 8]}
const TRUNK_MID_ROWS := [0, 1, 6]

## Fill variants per id (atlas rows 0..n-1, picked by RenderFX.pos_hash so neighbours don't stripe or checker).
const SALT_WALL := 101
const SALT_TRUNK := 102
const SALT_POOL := 103
static func fill_variants(id: int) -> int:
	return (FILL_ROWS.get(id, [0, 1]) as Array).size()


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
