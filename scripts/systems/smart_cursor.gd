## Milestone 1: smart-cursor mode for touch / thumb play (Settings.smart_cursor, toggled from the touch HUD).
##  mining  the next diggable block along the movement / aim direction, within reach
##  torch   the nearest valid dark floor / wall slot within reach, by RaidDirector's own torch rules
class_name SmartCursor
extends RefCounted

const NONE := Vector2i(-1, -1)
const DARK_TILES := 4    # a slot this close to a placed light is not dark

static func on(p: Player) -> bool:
	return Settings.smart_cursor and p != null and p.world != null and not p.use_mouse_aim

static func holding_torch(p: Player) -> bool:
	return Torches.is_item(p.selected_item) and int(p.inventory.get(Torches.ITEM, 0)) > 0

## Aim: held up / down, else the movement axis, else facing.
static func aim(p: Player) -> Vector2i:
	if p._held("move_up"):
		return Vector2i(0, -1)
	if p._held("move_down"):
		return Vector2i(0, 1)
	var ax := p._axis()
	return Vector2i(int(signf(ax)) if ax != 0.0 else p.facing, 0)

static func diggable(p: Player, c: Vector2i) -> bool:
	var w := p.world
	if c.x < 0 or c.y < 0 or c.x >= w.gen.width or c.y >= w.gen.height or not p.in_reach(c):
		return false
	var t := w.get_tile(c)
	return t != WorldGen.AIR and String(MinePicks.cell_state(w, c, p.pick_power()).state) == "mineable"

## The next block to dig along `d`: the nearest one on the body's line first, then one row / column off it.
static func mine_cell(p: Player, d := Vector2i.ZERO) -> Vector2i:
	if d == Vector2i.ZERO:
		d = aim(p)
	var feet := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
	var head := World.to_cell(p.global_position + Vector2(0, -Player.SIZE.y * 0.5 + 2))
	var r := int(ceil(p.mine_reach()))
	# keep digging the block already started while it still lies along the aim
	var cur := p.mine_cell
	if p.mine_t > 0.0 and cur.x >= 0 and diggable(p, cur):
		var rel := cur - feet
		if rel.x * d.x + rel.y * d.y > 0:
			return cur
	var lanes: Array = []
	var primary := 1
	if d.x != 0:   # a 2-tall tunnel ahead: the feet row and the row above it
		lanes = [feet, feet + Vector2i(0, -1), feet + Vector2i(0, -2), feet + Vector2i(0, 1)]
		primary = 2
	else:
		var base := head if d.y < 0 else feet
		lanes = [base, base + Vector2i(p.facing, 0), base - Vector2i(p.facing, 0)]
	for pass_i in 2:
		for step in range(1, r + 1):
			for i in lanes.size():
				if (pass_i == 0) != (i < primary):
					continue
				var c: Vector2i = (lanes[i] as Vector2i) + d * step
				if diggable(p, c):
					return c
	# Nothing can be mined this way: show the nearest locked block so the reason is visible.
	for pass_i in 2:
		for step in range(1, r + 1):
			for i in lanes.size():
				if (pass_i == 0) != (i < primary):
					continue
				var c: Vector2i = (lanes[i] as Vector2i) + d * step
				if p.in_reach(c) and MinePicks.is_locked(MinePicks.cell_state(p.world, c, p.pick_power())):
					return c
	return NONE

## True when a torch could be placed at `c` right now (the same checks as RaidDirector.place_light).
static func torch_ok(rd: RaidDirector, c: Vector2i) -> bool:
	var w := rd.world
	if c.x < 1 or c.y < 1 or c.x >= w.gen.width - 1 or c.y >= w.gen.height - 1 or rd.state == "active":
		return false
	var k := rd.torch_variant(c)
	if k == "":
		return false
	var sz := RaidPiece.size_for(k)
	for dy in sz.y:
		var cc := c + Vector2i(0, -dy)
		if w.is_solid_cell(cc) or w.gen.pool.has(cc) or BaseBuild.has_fixture(w, cc):
			return false
		for pc: Variant in rd.all_pieces():
			if pc is RaidPiece and is_instance_valid(pc) and not (pc as RaidPiece).removed and (pc as RaidPiece).rect().grow(-1).has_point(World.cell_center(cc)):
				return false
	return true

static func is_dark(rd: RaidDirector, c: Vector2i) -> bool:
	for pc: Variant in rd.all_pieces():
		if pc is RaidPiece and is_instance_valid(pc) and not (pc as RaidPiece).removed:
			var k := (pc as RaidPiece).kind
			if (k in Housing.LIGHT_KINDS or FurnitureSets.is_lamp(k)) and Vector2((pc as RaidPiece).cell - c).length() < DARK_TILES:
				return false
	return true

static func torch_cell(p: Player) -> Vector2i:
	var rd := Torches._raids(p)
	if rd == null:
		return NONE
	var me := World.to_cell(p.global_position)
	var r := int(ceil(p.mine_reach()))
	var best := NONE
	var bd := INF
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := me + Vector2i(dx, dy)
			if not p.in_reach(c) or not torch_ok(rd, c) or not is_dark(rd, c):
				continue
			var dist := World.cell_center(c).distance_to(p.global_position) + (0.5 if dx * p.facing < 0 else 0.0)
			if dx == 0:
				dist += World.TILE * 1.5   # beside the hero rather than behind them, so the reticle stays in view
			if dist < bd:
				bd = dist
				best = c
	return best

## What the smart cursor points at: {"mode": "mine" | "torch", "cell": Vector2i}.
static func target(p: Player) -> Dictionary:
	if holding_torch(p):
		return {"mode": "torch", "cell": torch_cell(p)}
	return {"mode": "mine", "cell": mine_cell(p)}
