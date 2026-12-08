## Batch 10 (hd-preview): Terraria-style merge edges and mixed transition tiles (docs/design/batch10_blend_progress.md).
##
## Merge edges: every natural ground cell has a blend type (ash_grass, snow, dirt, ... ore) with a priority rank (lower rank
## = higher priority: grass > snow > dirt > ash soil / peat > stone > cutstone > fen stone > ice > ores). A cell gets
## a ragged lip of each higher-priority neighbour type, built from that type's overlay pieces (edge / outer / inner, three
## variants) and chosen by the 8-neighbour mask. The 47 normalised masks per type are composed once into one atlas row per
## variant, so a cell is one tile on a per-chunk overlay TileMapLayer (two layers: the best and second-best neighbour type).
## Painted when a chunk loads and on World._repaint (set_tile repaints the cell + its 8 neighbours): no per-frame work.
## The overlay layers have no collision; the fg tiles and their collision are unchanged.
##
## Mixed tiles (gen 12, ids 21-24): drawn from Squid's transition sets (host terrain + an interlocking band of the other
## material, same silhouette / peering as the host) when installed; otherwise as the dominant material's terrain.
##
## Art: Squid's blend drop (assets/hd/tiles/blend/, blend_manifest.json) at art scale 2 when installed; else our placeholder
## sheets (tools/blend_placeholders.py, placeholder_manifest.json), which also are the 1x art.
class_name BlendTiles
extends RefCounted

const T := 32
const DIR := "res://assets/tiles/blend/"
const SQUID_MANIFEST := "res://assets/hd/tiles/blend/blend_manifest.json"
const PLACEHOLDER_MANIFEST := DIR + "placeholder_manifest.json"
const PIECES := ["edge_n", "edge_e", "edge_s", "edge_w", "outer_nw", "outer_ne", "outer_se", "outer_sw",
	"inner_nw", "inner_ne", "inner_se", "inner_sw"]
const VARIANTS := ["a", "b", "c"]
const SALT := 241
const SALT_MIX := 247
const ORE_TYPES := ["ember_ore", "aether_ore", "palegleam"]
const SRC_TRANS0 := 20   # main tileset: transition sheets are sources 20, 21, ...
const PEER_DIRS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, -1), Vector2i(1, 1),
	Vector2i(-1, 1), Vector2i(-1, -1)]

static var enabled := true          # shots / tests flip this for the "before" look (World repaints)
static var source_kind := ""        # "squid" | "placeholder" | "" (none)
static var _man: Dictionary = {}
static var _ts: TileSet
static var _src: Dictionary = {}    # overlay type -> blend tileset source id
static var _rank: Dictionary = {}   # type -> rank
static var _over: Dictionary = {}   # type -> {lower type: true}; empty = every lower-ranked type
static var _vcount: Dictionary = {} # type -> variants in its overlay atlas
static var _masks: Array = []       # blob index -> normalised mask (47)
static var _idx: PackedInt32Array   # any 8-bit mask -> blob index (-1 = nothing to draw)
static var _trans: Dictionary = {}  # transition set name -> {"src": int, "bits": {bits: [Vector2i]}}
static var _trans_built := false

static func reset() -> void:
	_man = {}
	_ts = null
	_src = {}
	_rank = {}
	_over = {}
	_vcount = {}
	_trans = {}
	_trans_built = false
	source_kind = ""

# ------------------------------------------------------------------ manifest + masks
static func manifest() -> Dictionary:
	if not _man.is_empty():
		return _man
	var p := SQUID_MANIFEST if HD.art_scale() >= 2 and FileAccess.file_exists(SQUID_MANIFEST) else PLACEHOLDER_MANIFEST
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null
	_man = v if typeof(v) == TYPE_DICTIONARY else {"overlays": []}
	source_kind = ("squid" if p == SQUID_MANIFEST else "placeholder") if typeof(v) == TYPE_DICTIONARY else ""
	for o: Dictionary in _man.get("overlays", []):
		var t := String(o.get("type", ""))
		_rank[t] = int(o.get("rank", 50))
		var d := {}
		for lo: Variant in o.get("draws_over", []):
			d[String(lo)] = true
		_over[t] = d
	for ot: String in ORE_TYPES:
		_rank[ot] = int(_man.get("ore_rank", 10))
	_build_masks()
	return _man

static func norm(bits: int) -> int:
	var b := bits & 15
	for cb: int in [16, 32, 64, 128]:
		var sides: int = {16: 1 | 2, 32: 2 | 4, 64: 4 | 8, 128: 8 | 1}[cb]
		if bits & cb and (bits & sides) == 0:
			b |= cb   # a corner lip only where neither of its sides already has one
	return b

static func _build_masks() -> void:
	if not _masks.is_empty():
		return
	var seen := {}
	for m in range(1, 256):
		var n := norm(m)
		if n != 0 and not seen.has(n):
			seen[n] = true
	_masks = seen.keys()
	_masks.sort()
	_idx = PackedInt32Array()
	_idx.resize(256)
	for m in 256:
		var n := norm(m)
		_idx[m] = _masks.find(n) if n != 0 else -1

static func blob_count() -> int:
	_build_masks()
	return _masks.size()

## The overlay pieces a normalised mask is made of: an inner piece per pair of adjacent set sides, an edge for every other
## set side, an outer piece for every kept corner.
static func pieces_for(m: int) -> Array:
	var out: Array = []
	var covered := 0
	for pr: Array in [["inner_nw", 8 | 1], ["inner_ne", 1 | 2], ["inner_se", 2 | 4], ["inner_sw", 4 | 8]]:
		if (m & int(pr[1])) == int(pr[1]):
			out.append(pr[0])
			covered |= int(pr[1])
	for sd: Array in [[1, "edge_n"], [2, "edge_e"], [4, "edge_s"], [8, "edge_w"]]:
		if m & int(sd[0]) and not covered & int(sd[0]):
			out.append(sd[1])
	for cc: Array in [[16, "outer_ne"], [32, "outer_se"], [64, "outer_sw"], [128, "outer_nw"]]:
		if m & int(cc[0]):
			out.append(cc[1])
	return out

static func rank(t: String) -> int:
	manifest()
	return int(_rank.get(t, 99))

static func draws_over(hi: String, lo: String) -> bool:
	var d: Dictionary = _over.get(hi, {})
	return d.is_empty() or d.has(lo)

# ------------------------------------------------------------------ overlay tileset (composed once)
static func _piece_coords(o: Dictionary) -> Dictionary:
	var out := {}   # "edge_n@a" -> Vector2i
	for c: Dictionary in o.get("cells", []):
		var ac: Array = c.get("atlas_coords", [0, 0])
		out["%s@%s" % [String(c.get("piece", "")), String(c.get("variant", "a"))]] = Vector2i(int(ac[0]), int(ac[1]))
	if out.is_empty():
		for pi in PIECES.size():
			for vi in VARIANTS.size():
				out["%s@%s" % [PIECES[pi], VARIANTS[vi]]] = Vector2i(pi, vi)
	return out

static func _img(path: String) -> Image:
	var t: Texture2D = HD.tex(path)
	if t == null:
		return null
	var img := t.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img

static func _compose(sheet: Image, pc: Dictionary, nv: int, k: int) -> Image:
	var S := T * k
	var out := Image.create(_masks.size() * S, nv * S, false, Image.FORMAT_RGBA8)
	for i in _masks.size():
		for vi in nv:
			for pn: String in pieces_for(int(_masks[i])):
				var co: Vector2i = pc.get("%s@%s" % [pn, VARIANTS[vi]], Vector2i(-1, -1))
				if co.x < 0:
					continue
				out.blend_rect(sheet, Rect2i(co * S, Vector2i(S, S)), Vector2i(i * S, vi * S))
	return out

static func tileset() -> TileSet:
	if _ts != null:
		return _ts
	manifest()
	_ts = TileSet.new()
	_ts.tile_size = Vector2i(T, T)
	var sid := 0
	for o: Dictionary in _man.get("overlays", []):
		var typ := String(o.get("type", ""))
		var path := DIR + "overlay_%s_32.png" % typ
		var sheet := _img(path)
		if sheet == null:
			continue
		var pc := _piece_coords(o)
		var nv := 0
		for vi in VARIANTS.size():
			if pc.has("edge_n@%s" % VARIANTS[vi]):
				nv = vi + 1
		var k := maxi(1, int(round(sheet.get_height() / float(T * maxi(nv, 1)))))
		var dif := _compose(sheet, pc, nv, k)
		var it := ImageTexture.create_from_image(dif)
		if k > 1:
			it.set_size_override(Vector2i(_masks.size() * T, nv * T))
		var tex: Texture2D = it
		var nsheet := _img(RenderFX.normal_path(path)) if RenderFX.features().normals else null
		if nsheet != null and nsheet.get_size() == sheet.get_size():
			var nt := ImageTexture.create_from_image(_compose(nsheet, pc, nv, k))
			if k > 1:
				nt.set_size_override(Vector2i(_masks.size() * T, nv * T))
			var ct := CanvasTexture.new()
			ct.diffuse_texture = it
			ct.normal_texture = nt
			ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			tex = ct
		var src := TileSetAtlasSource.new()
		src.texture = tex
		src.texture_region_size = Vector2i(T, T)
		src.use_texture_padding = k == 1
		for i in _masks.size():
			for vi in nv:
				src.create_tile(Vector2i(i, vi))
		_ts.add_source(src, sid)
		_src[typ] = sid
		_vcount[typ] = nv
		sid += 1
	return _ts

static func has_overlay(t: String) -> bool:
	tileset()
	return _src.has(t)

# ------------------------------------------------------------------ cell types
## The blend type of a world cell, "" = takes no part (air, wood, leaves, built walls, the house, slopes, holes, ruins,
## pools, the arena). Mixed tiles count as their host (dominant) material.
static func type_of(w: World, c: Vector2i, id: int) -> String:
	if id == WorldGen.AIR or id == WorldGen.TRUNK or id == WorldGen.LEAVES or id == WorldGen.PLANK or (id >= 12 and id <= 17):
		return ""
	if w.slopes.has(c) or w.house_cells.has(c) or w.house_floor.has(c) or w.holes.has(c):
		return ""
	var b := WorldGen.base_of(id)
	var near_top := c.x >= 0 and c.x < w.gen.width and c.y <= int(w.gen.surface[c.x]) + 1
	match b:
		WorldGen.ASH_GRASS:
			return "snow" if near_top and w.snow_top(c) else "ash_grass"
		WorldGen.FEN_GRASS:
			return "fen_grass"
		WorldGen.DIRT:
			if near_top and w.snow_top(c):
				return "snow"
			return "snow_dirt" if w.frost_column(c.x) else "dirt"
		WorldGen.ASH_SOIL:
			return "snow" if near_top and w.snow_top(c) else "ash_soil"
		WorldGen.FEN_PEAT:
			return "fen_peat"
		WorldGen.STONE, WorldGen.BEDROCK:
			if w.gen.pool_join.has(c):
				return ""
			return "fen_stone" if w.palefen_stone_near_surface(c) else "stone"
		WorldGen.CUTSTONE:
			if w.built.has(c) or w.arena_tiles.has(c) or w.wall_src(c) != 0 or w.is_ruin_cell(c):
				return ""
			return "cutstone"
		WorldGen.ICE:
			return "" if w.gen.pool.has(c) else "ice"
		WorldGen.EMBER_ORE:
			return "ember_ore"
		WorldGen.PALEGLEAM:
			return "palegleam"
	return ""

static func _type_at(w: World, c: Vector2i, cache: Dictionary) -> String:
	if cache.has(c):
		return cache[c]
	var t := type_of(w, c, w.gen.get_t(c.x, c.y)) if c.x >= 0 and c.y >= 0 and c.x < w.gen.width and c.y < w.gen.height else ""
	cache[c] = t
	return t

## [type, bits] of the two best higher-priority neighbour types of `c` (rank order), for tests and painting.
static func lips(w: World, c: Vector2i, cache: Dictionary = {}) -> Array:
	tileset()
	var me := _type_at(w, c, cache)
	if me == "":
		return []
	var r := rank(me)
	var cand := {}
	for i in 8:
		var t := _type_at(w, c + (PEER_DIRS[i] as Vector2i), cache)
		# equal rank never overlays; ores never overlay; host rock never lips its own ore (Squid NOTES-blend)
		if t == "" or t == me or not _src.has(t) or rank(t) >= r or not draws_over(t, me):
			continue
		if me in ORE_TYPES and t in ["stone", "fen_stone"]:
			continue
		cand[t] = int(cand.get(t, 0)) | (1 << i)
	# skip the vertical overlays (N / S / NE / NW / SE / SW) on a seam a transition pair already covers
	var skip_v := _transition_seam(w, c, me)
	var ks: Array = cand.keys()
	# highest priority (lowest rank) last for z-order: sort ascending then reverse when painting
	ks.sort_custom(func(a: String, b: String) -> bool: return rank(a) < rank(b) or (rank(a) == rank(b) and a < b))
	var out: Array = []
	for t: String in ks:
		var bits := int(cand[t])
		if skip_v:
			bits &= ~(1 | 4 | 16 | 32 | 64 | 128)   # keep only E / W
		if norm(bits) != 0:
			out.append([t, norm(bits)])
		if out.size() == 2:
			break
	out.reverse()   # paint lowest-priority of the two first, highest last (steering + NOTES §5)
	return out

## True when this cell is one half of a mixed transition pair stacked with its mate (upper over lower). The vertical
## overlays are then skipped: the transition art already covers the N / S seam (NOTES-blend §5).
static func _transition_seam(w: World, c: Vector2i, me: String) -> bool:
	var id := w.gen.get_t(c.x, c.y)
	if not WorldGen.MIXED.has(id):
		return false
	var up := w.gen.get_t(c.x, c.y - 1)
	var dn := w.gen.get_t(c.x, c.y + 1)
	match id:
		WorldGen.DIRT_STONE, WorldGen.PEAT_STONE:
			return WorldGen.base_of(dn) == WorldGen.STONE or dn in [WorldGen.STONE_DIRT, WorldGen.STONE_PEAT]
		WorldGen.STONE_DIRT, WorldGen.STONE_PEAT:
			return WorldGen.base_of(up) in [WorldGen.DIRT, WorldGen.FEN_PEAT] or up in [WorldGen.DIRT_STONE, WorldGen.PEAT_STONE]
	return false

static func paint(w: World, layers: Array, c: Vector2i, cache: Dictionary = {}) -> void:
	if layers.is_empty():
		return
	var ls: Array = lips(w, c, cache) if enabled else []
	for li in layers.size():
		var layer: TileMapLayer = layers[li]
		if li < ls.size():
			var t: String = ls[li][0]
			var m: int = ls[li][1]
			layer.set_cell(c, int(_src[t]), Vector2i(_idx[m], RenderFX.pick(c, int(_vcount[t]), SALT + li)))
		elif layer.get_cell_source_id(c) != -1:
			layer.erase_cell(c)

static func paint_chunk(w: World, layers: Array, k: Vector2i, size: int) -> void:
	if not enabled or layers.is_empty():
		return
	var cache := {}
	for y in range(k.y * size, mini((k.y + 1) * size, w.gen.height)):
		for x in range(k.x * size, mini((k.x + 1) * size, w.gen.width)):
			if w.gen.tiles[y * w.gen.width + x] != WorldGen.AIR:
				paint(w, layers, Vector2i(x, y), cache)

static func new_layers(z: int) -> Array:
	var out: Array = []
	for i in 2:
		var l := TileMapLayer.new()
		l.tile_set = tileset()
		l.collision_enabled = false
		l.navigation_enabled = false
		l.z_index = z
		l.name = "Blend%d" % i
		out.append(l)
	return out

# ------------------------------------------------------------------ transition tiles (mixed ids)
## The Squid transition set a mixed cell uses, by host material and biome.
static func mixed_set(w: World, c: Vector2i, id: int) -> String:
	match id:
		WorldGen.DIRT_STONE:
			return "frost_dirt_with_stone" if w.frost_column(c.x) else "dirt_with_stone"
		WorldGen.STONE_DIRT:
			return "stone_with_frost_dirt" if w.frost_column(c.x) else "stone_with_dirt"
		WorldGen.PEAT_STONE:
			return "fen_peat_with_fen_stone" if w.palefen_stone_near_surface(c) else "fen_peat_with_stone"
		WorldGen.STONE_PEAT:
			return "fen_stone_with_fen_peat" if w.palefen_stone_near_surface(c) else "stone_with_fen_peat"
	return ""

static func transitions() -> Dictionary:
	if _trans_built:
		return _trans
	_trans_built = true
	manifest()
	var i := 0
	for tr: Dictionary in _man.get("transitions", []):
		var biome := String(tr.get("biome", ""))
		var path := DIR + "transitions_%s_32.png" % biome
		var sid := SRC_TRANS0 + i
		i += 1
		if HD.tex(path) == null:
			continue
		for sn: String in (tr.get("sets", {}) as Dictionary):
			var by_base := {}   # host piece coord on the base sheet -> {variant: coord on the transition sheet}
			var all: Array = []
			for cell: Dictionary in tr.sets[sn].get("cells", []):
				var bc: Array = cell.get("base_atlas_coords", [-1, -1])
				var ac: Array = cell.get("atlas_coords", [0, 0])
				var k := Vector2i(int(bc[0]), int(bc[1]))
				if not by_base.has(k):
					by_base[k] = {}
				by_base[k][String(cell.get("variant", "a"))] = Vector2i(int(ac[0]), int(ac[1]))
				all.append(Vector2i(int(ac[0]), int(ac[1])))
			_trans[sn] = {"src": sid, "base": by_base, "all": all, "path": path}
	return _trans

## Adds the installed transition sheets to the world TileSet as their own atlas sources (NOT terrain_set_0 cells), with
## full-square collision like the host terrain pieces.
static func add_transition_sources(ts: TileSet, square: PackedVector2Array) -> void:
	var done := {}
	for sn: String in transitions():
		var e: Dictionary = _trans[sn]
		var sid := int(e.src)
		var src: TileSetAtlasSource
		if done.has(sid):
			src = done[sid]
		else:
			src = TileSetAtlasSource.new()
			src.texture = RenderFX.lit(HD.tex(String(e.path)), String(e.path))
			src.texture_region_size = Vector2i(T, T)
			src.use_texture_padding = false
			ts.add_source(src, sid)
			done[sid] = src
		for co: Vector2i in e.all:
			if src.has_tile(co):
				continue
			src.create_tile(co)
			var td := src.get_tile_data(co, 0)
			td.add_collision_polygon(0)
			td.set_collision_polygon_points(0, 0, square)

## [source, coord] for a mixed cell whose host terrain piece is `host` (a coord on the base sheet), or [] (no transition art
## for that piece: draw the host terrain). Variant a / b is picked per column so a stacked pair shares its letter.
static func mixed_piece(set_name: String, host: Vector2i, c: Vector2i) -> Array:
	var e: Dictionary = transitions().get(set_name, {})
	if e.is_empty() or not (e.base as Dictionary).has(host):
		return []
	var vs: Dictionary = e.base[host]
	var keys: Array = vs.keys()
	keys.sort()
	var v: String = keys[RenderFX.pick(Vector2i(c.x, 0), keys.size(), SALT_MIX)]
	return [int(e.src), vs[v]]
