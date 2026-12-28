## Milestone 1: exploration utility cards (data/cards.json "utility": true).
##  ore_pulse    marks ore tiles within a small radius for a few seconds (MilestoneFx draws a steady, dim outline)
##  stone_bridge 3-5 temporary stone tiles ahead of the player; never overwrites a block, never on a house / raid lane
##  short_blink  a short step in the aim direction, collision-checked, with a brief cooldown; the camera just follows
class_name UtilitySpells
extends RefCounted

const ORES := [WorldGen.EMBER_ORE, WorldGen.PALEGLEAM]
const BRIDGE_TILE := WorldGen.STONE
const BRIDGE_MIN := 3
const BRIDGE_MAX := 5
const BLINK_STEP := 2.0
const LANE_ABOVE := 6    # rows above the surface kept clear on a raid lane
const LANE_BELOW := 4    # rows below the surface kept clear on a raid lane

static func is_utility(id: String) -> bool:
	return bool(GameData.cards.get(id, {}).get("utility", false))

static func is_ore(id: int) -> bool:
	return id in ORES

# --- Ore Pulse ---------------------------------------------------------------------------------------------------
static func ore_cells(w: World, at: Vector2i, radius: int) -> Array:
	var out: Array = []
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if dx * dx + dy * dy > radius * radius:
				continue
			var c := at + Vector2i(dx, dy)
			if is_ore(w.get_t_safe(c)):
				out.append(c)
	return out

static func ore_pulse(p: Player, c: Dictionary, cue: bool) -> Array:
	var r := int(c.get("cue_radius", 8) if cue else c.get("radius", 6))
	var dur := float(c.get("cue_duration", 9.0) if cue else c.get("duration", 6.0))
	var cells := ore_cells(p.world, World.to_cell(p.global_position), r)
	MilestoneFx.of(p.world).show_ore(cells, dur)
	var msg := "Ore Pulse: %d" % cells.size() if not cells.is_empty() else "No ore nearby"
	p.feedback.emit(msg, Color(String(c.get("color", "#c8a86a"))), p.global_position + Vector2(0, -28))
	return cells

# --- Stone Bridge ------------------------------------------------------------------------------------------------
static func _raids(p: Player) -> RaidDirector:
	var n: Node = p.get_parent()
	if n and n.get("raids"):
		return n.raids as RaidDirector
	return null

## True when `c` lies on the starter house lot or a raid approach lane (lot +/- the raider spawn distance).
static func on_house_lane(w: World, c: Vector2i) -> bool:
	var h := w.gen.find_structure("house")
	if h.is_empty():
		return false
	var x0 := int(h.x0) - 4 - RaidDirector.SPAWN_MAX - 2
	var x1 := int(h.x0) + int(h.w) - 1 + 4 + RaidDirector.SPAWN_MAX + 2
	if c.x < x0 or c.x > x1:
		return false
	var s := int(w.gen.surface[clampi(c.x, 0, w.gen.width - 1)])
	var top := mini(s, int(h.floor)) - LANE_ABOVE
	var bot := maxi(s, int(h.floor)) + LANE_BELOW
	return c.y >= top and c.y <= bot

static func in_arena(w: World, c: Vector2i) -> bool:
	for st: Dictionary in w.gen.structures:
		if not String(st.type) in ["nave", "cistern", "stillvault"]:
			continue
		if c.x >= int(st.get("x0", 0)) - 1 and c.x <= int(st.get("x1", -1)) + 1 \
				and c.y <= int(st.get("floor_y", 0)) + 1 and c.y >= int(st.get("floor_y", 0)) - int(st.get("clear", 12)) - 1:
			return true
	return false

## "" when a bridge tile may go at `c`, else why not.
static func bridge_block(p: Player, c: Vector2i) -> String:
	var w := p.world
	if c.x < 1 or c.y < 1 or c.x >= w.gen.width - 1 or c.y >= w.gen.height - 1:
		return "edge"
	if w.get_tile(c) != WorldGen.AIR or w.temp_tiles.has(c):
		return "occupied"
	if on_house_lane(w, c) or w.house_cells.has(c) or w.house_back.has(c):
		return "house"
	if w.back_walls.has(c):
		return "room"
	if in_arena(w, c) or w.arena_tiles.has(c):
		return "arena"
	if w.gen.pool.has(c) or BaseBuild.has_fixture(w, c) or w.strands.has(c) or w.plots.has(Farming.key_of(c)) \
			or w.plots.has(Farming.key_of(c + Vector2i(0, 1))) or w.herb_id(c) != "" or c == w.latchwright_at():
		return "fixture"
	var r := Rect2(Vector2(c * World.TILE), Vector2(World.TILE, World.TILE))
	if r.intersects(p.hurtbox()):
		return "player"
	var rd := _raids(p)
	if rd:
		for pc: Variant in rd.all_pieces():
			if pc is RaidPiece and is_instance_valid(pc) and not (pc as RaidPiece).removed and (pc as RaidPiece).rect().grow(-1).intersects(r):
				return "piece"
	if p.is_inside_tree():
		for n: Node in p.get_tree().get_nodes_in_group("world_chests"):
			if (n as WorldChest).cell == c:
				return "chest"
		for n2: Node in p.get_tree().get_nodes_in_group(PoiProp.GROUP):
			if (n2 as PoiProp).covers(c):
				return "poi"
		for e: Node in p.get_tree().get_nodes_in_group("enemies"):
			if e is Enemy and not (e as Enemy).is_dead() and (e as Enemy).hurtbox().intersects(r):
				return "enemy"
		for t: Node in p.get_tree().get_nodes_in_group("traders"):
			if t is TraderNPC and (t as TraderNPC).interact_box().intersects(r):
				return "trader"
	return ""

## The cells a bridge would fill: the row under the player's feet, starting one tile ahead. Existing floor is skipped;
## a forbidden cell ends the run.
static func bridge_cells(p: Player, length: int) -> Array:
	var n := clampi(length, BRIDGE_MIN, BRIDGE_MAX)
	var feet := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
	var row := feet.y + 1
	var out: Array = []
	var x := feet.x + p.facing
	for i in n + 2:
		var c := Vector2i(x + p.facing * i, row)
		var why := bridge_block(p, c)
		if why == "":
			out.append(c)
			if out.size() >= n:
				break
		elif why == "occupied" and out.is_empty():
			continue   # the ledge you stand on: start at the gap
		else:
			break
	return out

static func stone_bridge(p: Player, c: Dictionary, cue: bool) -> Array:
	var n := int(c.get("cue_length", 5) if cue else c.get("length", 4))
	var dur := float(c.get("cue_duration", 18.0) if cue else c.get("duration", 12.0))
	var placed: Array = []
	for cell: Vector2i in bridge_cells(p, n):
		var had: Variant = p.world.edits.get(cell, null)
		if p.world.set_temp_tile(cell, BRIDGE_TILE, dur):
			p.world.temp_tiles[cell]["bridge"] = true
			p.world.temp_tiles[cell]["edit"] = had
			placed.append(cell)
	if placed.is_empty():
		p.feedback.emit("No room for a bridge", Color("#aaaaaa"), p.global_position + Vector2(0, -26))
	else:
		Sfx.play("pack_place")
		MilestoneFx.of(p.world).refresh_bridges()
	return placed

# --- Short Blink -------------------------------------------------------------------------------------------------
static func blink_dir(p: Player) -> Vector2:
	var ax := p._axis()
	var up := p._held("move_up")
	var dn := p._held("move_down")
	var d := Vector2(signf(ax) if ax != 0.0 else 0.0, -1.0 if up else (1.0 if dn else 0.0))
	if d == Vector2.ZERO:
		d = Vector2(p.facing, 0)
	return d.normalized()

## True when the player's body at `at` would overlap solid ground, a closed door or the world edge.
static func body_blocked(p: Player, at: Vector2) -> bool:
	var w := p.world
	var half := Player.SIZE * 0.5 - Vector2(0.5, 0.5)
	var r := Rect2(at - half, half * 2.0)
	var a := World.to_cell(r.position)
	var b := World.to_cell(r.end)
	if a.x < 1 or b.x >= w.gen.width - 1 or a.y < 1 or b.y >= w.gen.height - 1:
		return true
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			if w.is_solid_cell(Vector2i(x, y)):
				return true
	var rd := _raids(p)
	if rd:
		for pc: Variant in rd.all_pieces():
			if pc is RaidPiece and is_instance_valid(pc) and (pc as RaidPiece).blocks() and (pc as RaidPiece).rect().intersects(r):
				return true
	return false

## Where a blink from the player's spot ends: the farthest clear point along `dir`, never passing through a wall.
static func blink_dest(p: Player, dir: Vector2, dist: float) -> Vector2:
	var start := p.global_position
	var dest := start
	var t := BLINK_STEP
	while t <= dist + 0.001:
		var at := start + dir * t
		if body_blocked(p, at):
			break
		dest = at
		t += BLINK_STEP
	return dest

static func short_blink(p: Player, c: Dictionary, cue: bool) -> Vector2:
	if p.blink_cd > 0.0:
		p.feedback.emit("Blink cooling down", Color("#aaaaaa"), p.global_position + Vector2(0, -26))
		return p.global_position
	var dist := float(c.get("cue_distance", 80) if cue else c.get("distance", 64))
	var dest := blink_dest(p, blink_dir(p), dist)
	p.global_position = dest
	p.velocity = Vector2(0.0, minf(p.velocity.y, 0.0))
	p.fall_peak_y = dest.y
	p.blink_cd = float(c.get("cooldown", 1.5))
	return dest
