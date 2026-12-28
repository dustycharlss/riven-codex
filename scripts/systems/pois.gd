## Milestone 1: underground points of interest (gen 13+). Four room templates carved into solid rock beside an
## existing cave floor, joined to it by a 2-tall doorway.
##  cabin   ruined cabin with a loot chest
##  shrine  spell shrine with a guaranteed spell page
##  vault   trapped vault: a steady trap telegraph on the floor, higher-tier loot
##  rescue  a trapped townsfolk (the Delver) who joins the town roster once freed
## Safety: a room only ever replaces solid natural ground (existing cave air is never filled), stays inside one biome
## band with a margin, and keeps clear of the house, spawn, arenas, water, props and other chests.
class_name Pois
extends RefCounted

const KINDS := ["cabin", "shrine", "vault", "rescue"]
const NAMES := {"cabin": "Ruined cabin", "shrine": "Spell shrine", "vault": "Trapped vault", "rescue": "Townsfolk chamber"}
const W := 8            # interior width
const H := 3            # interior height
const MARGIN := 2       # biome margin around the footprint
const GAP := 16         # columns between two rooms
const DOOR_H := 2
const SAMPLE := 12
const MAX_AIR := 22     # cave air cells a footprint may already hold (all kept as air)
const RESCUE_KIND := "delver"
const NATURAL := [WorldGen.DIRT, WorldGen.STONE, WorldGen.CUTSTONE, WorldGen.EMBER_ORE, WorldGen.ASH_SOIL, WorldGen.FEN_PEAT,
	WorldGen.PALEGLEAM, WorldGen.ICE, WorldGen.DIRT_STONE, WorldGen.STONE_DIRT, WorldGen.PEAT_STONE, WorldGen.STONE_PEAT]

static func biome_key(g: WorldGen, x: int) -> int:
	var k := g.biome_at(x) * 4
	if g.frost.size() > x and g.frost[x] == 1:
		k += 1
	if g.palefen.size() > x and g.palefen[x] == 1:
		k += 2
	return k

static func same_biome(g: WorldGen, x0: int, x1: int) -> bool:
	var k := biome_key(g, x0)
	for x in range(x0, x1 + 1):
		if biome_key(g, x) != k:
			return false
	return true

static func _reserved_cols(g: WorldGen) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(g.width)
	for x in g.width:
		out[x] = 1 if _reserved(g, x) else 0
	return out

static func _reserved(g: WorldGen, x: int) -> bool:
	if g.ice_clear(x) or absi(x - g.spawn_cell.x) < 24:
		return true
	for st: Dictionary in g.structures:
		if String(st.type) in ["nave", "cistern", "stillvault"] and x >= int(st.get("x0", 0)) - 6 and x <= int(st.get("x1", -1)) + 6:
			return true
	return false

## Footprint of a room entered from cave floor `door` going `dir`: Rect2i over the shell (walls included).
static func footprint(door: Vector2i, dir: int) -> Rect2i:
	var x0 := door.x + 1 if dir > 0 else door.x - (W + 2)
	return Rect2i(x0, door.y - H, W + 2, H + 2)

## The cells a room's props stand on: [far (chest / shrine / townsfolk), mid, near].
static func spots(door: Vector2i, dir: int) -> Array:
	var f := footprint(door, dir)
	var ix0 := f.position.x + 1
	var ix1 := ix0 + W - 1
	var far := ix1 - 1 if dir > 0 else ix0 + 1
	var near := ix0 + 1 if dir > 0 else ix1 - 1
	return [Vector2i(far, door.y), Vector2i(ix0 + int(W / 2.0), door.y), Vector2i(near, door.y)]

## A room fits where its footprint is natural ground and cave air. Cave air already inside is kept as air (never
## filled); the prop cells and the doorway need a solid floor.
static func fits(g: WorldGen, door: Vector2i, dir: int, busy: Dictionary, cols: PackedByteArray) -> bool:
	var f := footprint(door, dir)
	if f.position.x - MARGIN < 2 or f.end.x + MARGIN >= g.width - 2 or f.end.y >= g.height - 3:
		return false
	for o: Dictionary in g.pois:
		if (o.rect as Rect2i).grow(int(GAP / 2.0)).intersects(f):
			return false
	var lo := mini(f.position.x, door.x) - MARGIN
	var hi := maxi(f.end.x - 1, door.x) + MARGIN
	if not same_biome(g, lo, hi):
		return false
	for x in range(lo, hi + 1):
		if cols[x] == 1 or f.position.y < int(g.surface[x]) + 6:
			return false
	for dy in DOOR_H:
		var c := door + Vector2i(0, -dy)
		if g.get_t(c.x, c.y) != WorldGen.AIR or busy.has(c):
			return false
	if not g.get_t(door.x, door.y + 1) in WorldGen.CHEST_FLOOR:
		return false
	var sp := spots(door, dir)
	for c2: Vector2i in [sp[0], sp[1], (sp[1] as Vector2i) + Vector2i(dir, 0), door + Vector2i(dir, 0)]:
		if g.get_t(c2.x, c2.y + 1) == WorldGen.AIR:
			return false
	var air := 0
	for y in range(f.position.y, f.end.y):
		for x in range(f.position.x, f.end.x):
			var t := g.get_t(x, y)
			if t == WorldGen.AIR:
				air += 1
				if air > MAX_AIR:
					return false
			elif not t in NATURAL:
				return false
			if busy.has(Vector2i(x, y)):
				return false
	return true

static func _busy(g: WorldGen) -> Dictionary:
	var b := {}
	for d: Dictionary in [g.pool, g.pool_join, g.frost_props, g.palefen_props, g.herb_props, g.blight_cells]:
		for c: Variant in d.keys():
			if c is Vector2i:
				b[c] = true
				b[c + Vector2i(0, 1)] = true
	for c2: Variant in g.starter_vein:
		b[c2] = true
	var keep: Array = g.chests.map(func(ch: Dictionary) -> Vector2i: return ch.cell)
	if g.latchwright_cell.x >= 0:
		keep.append(g.latchwright_cell)
	for cc: Vector2i in keep:
		for dx in range(-2, 3):
			for dy in range(-2, 3):
				b[cc + Vector2i(dx, dy)] = true
	return b

## Cave floor cells with ground on one side: candidates for a doorway.
static func _doors(g: WorldGen, cols: PackedByteArray) -> Array:
	var out: Array = []
	var wd := g.width
	for x in range(14, wd - 14):
		if cols[x] == 1:
			continue
		for y in range(int(g.surface[x]) + 10, g.height - 4):
			var i := y * wd + x
			if g.tiles[i] != WorldGen.AIR or g.tiles[i - wd] != WorldGen.AIR or g.tiles[i + wd] == WorldGen.AIR:
				continue
			for dir: int in [1, -1]:
				if g.tiles[i + dir] != WorldGen.AIR and g.tiles[i - dir] == WorldGen.AIR:
					out.append([Vector2i(x, y), dir])
	return out

static func place(g: WorldGen, rng: RandomNumberGenerator) -> void:
	g.pois.clear()
	g.poi_chests.clear()
	g.poi_cells.clear()
	var cols := _reserved_cols(g)
	var doors := _doors(g, cols)
	if doors.is_empty():
		return
	var busy := _busy(g)
	for i in range(doors.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = doors[i]
		doors[i] = doors[j]
		doors[j] = t
	var order := KINDS.duplicate()
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t2: Variant = order[i]
		order[i] = order[j]
		order[j] = t2
	for kind: String in order:
		var pick: Array = []
		for pass_i in 2:
			var seen := 0
			var best := MAX_AIR + 1
			for d: Array in doors:   # of the first few that fit, take the one set deepest in solid rock
				var c: Vector2i = d[0]
				if pass_i == 0 and kind == "vault" and c.y < int(g.height * 0.6):
					continue
				if fits(g, c, int(d[1]), busy, cols):
					var n := _air_in(g, footprint(c, int(d[1])))
					if n < best:
						best = n
						pick = d
					seen += 1
					if seen >= SAMPLE:
						break
			if not pick.is_empty() or kind != "vault":
				break
		if pick.is_empty():
			continue
		_carve(g, kind, pick[0], int(pick[1]), rng)

static func _air_in(g: WorldGen, f: Rect2i) -> int:
	var n := 0
	for y in range(f.position.y, f.end.y):
		for x in range(f.position.x, f.end.x):
			if g.get_t(x, y) == WorldGen.AIR:
				n += 1
	return n

static func _carve(g: WorldGen, kind: String, door: Vector2i, dir: int, rng: RandomNumberGenerator) -> void:
	var f := footprint(door, dir)
	var floor_y := door.y + 1
	var shell := WorldGen.PLANK if kind == "cabin" else (WorldGen.CUTSTONE if kind in ["shrine", "vault"] else WorldGen.PLANK)
	for y in range(f.position.y, f.end.y):
		for x in range(f.position.x, f.end.x):
			if g.get_t(x, y) == WorldGen.AIR:
				continue   # existing cave air stays open
			var edge := x == f.position.x or x == f.end.x - 1 or y == f.position.y or y == f.end.y - 1
			if not edge:
				g.set_t(x, y, WorldGen.AIR)
			elif kind == "cabin" and y == f.position.y and rng.randf() < 0.3:
				pass   # a broken roof: the rock above shows through
			elif kind == "rescue" and y != floor_y:
				pass   # a dug-out chamber: only the floor is laid
			else:
				g.set_t(x, y, shell)
	var dx := door.x + dir
	for k in DOOR_H:
		g.set_t(dx, door.y - k, WorldGen.AIR)
	var sp := spots(door, dir)
	var poi := {"kind": kind, "door": door, "dir": dir, "rect": f, "floor": floor_y, "cell": sp[0], "mid": sp[1], "near": sp[2]}
	match kind:
		"cabin":
			g.poi_chests.append(_chest(g, poi.cell, "cabin", rng))
		"vault":
			poi["trap"] = [sp[1], (sp[1] as Vector2i) + Vector2i(dir, 0)]
			g.poi_chests.append(_chest(g, poi.cell, "vault", rng))
	for y2 in range(f.position.y, f.end.y):
		for x2 in range(f.position.x, f.end.x):
			g.poi_cells[Vector2i(x2, y2)] = kind
	g.pois.append(poi)

static func _chest(g: WorldGen, c: Vector2i, kind: String, rng: RandomNumberGenerator) -> Dictionary:
	var b := "frost" if g.frost.size() > c.x and g.frost[c.x] == 1 else String(WorldGen.BIOME_NAMES[g.biome[c.x]]).to_lower()
	var loot := {"gulth": 0, "items": {}, "recipe": "", "card": ""}
	if kind == "vault":
		loot.gulth = rng.randi_range(90, 130)
		loot.items = {"ember_bar": rng.randi_range(2, 4), "ember_ore": rng.randi_range(3, 6)}
		var rp := Gear.trader_pool()
		if not rp.is_empty():
			loot.recipe = String(rp[rng.randi_range(0, rp.size() - 1)])
	else:
		loot.gulth = rng.randi_range(25, 45)
		loot.items = {"wood": rng.randi_range(4, 8), "torch": rng.randi_range(3, 6)}
	return {"cell": c, "kind": kind, "biome": b, "loot": loot}

static func key_of(poi: Dictionary) -> String:
	return "poi:%s:%s" % [String(poi.kind), WorldChest.key_of(poi.cell)]

static func done(w: World, poi: Dictionary) -> bool:
	return w.opened_chests.has(key_of(poi))

static func find(g: WorldGen, kind: String) -> Dictionary:
	for p: Dictionary in g.pois:
		if String(p.kind) == kind:
			return p
	return {}

static func rescued(w: World) -> bool:
	if w == null or w.gen == null:
		return false
	var r := find(w.gen, "rescue")
	return not r.is_empty() and done(w, r)
