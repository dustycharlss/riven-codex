## Batch 12: the torch as a hotbar item. The pieces, light and support rules live in RaidDirector (torch_variant,
## place_light, torch_supported, take_torch) and Lights; this class only wires the place and mine buttons to them.
##  - place (R / PUT) with a torch selected: floor, then a solid wall side, then a back wall (RaidDirector.torch_variant)
##  - mine (pick on a torch): the torch comes straight back into the pack
class_name Torches
extends RefCounted

const ITEM := "torch"
const MINE_S := 0.2   # seconds of pick to lift a torch (the same quick lift as a Spanboard)

static func is_item(id: String) -> bool:
	return id == ITEM

static func _raids(p) -> RaidDirector:
	if p == null:
		return null
	var n: Node = p.get_parent()
	if n and n.get("raids"):
		return n.raids as RaidDirector
	return null

## Cells to try for a torch aimed at `c`: the cell itself, and, when that is solid wall, the empty cell on the player's side of it.
static func candidates(p, c: Vector2i) -> Array:
	var out: Array = [c]
	var w: World = p.world
	if w != null and w.is_solid_cell(c):
		var side := Vector2i(-int(p.facing), 0)
		out.append(c + side)
		out.append(c + Vector2i(0, 1))   # aimed at the ceiling: hang it below
	return out

## "" when a torch was placed, else why not.
static func try_use(p, c: Vector2i) -> String:
	var rd := _raids(p)
	if rd == null or p == null or p.world == null:
		return "Nothing to place"
	if int(p.inventory.get(ITEM, 0)) <= 0:
		return "No torch"
	var why := "Needs a floor, a wall or a back wall"
	for cc: Vector2i in candidates(p, c):
		var w: World = p.world
		if cc.x < 0 or cc.y < 0 or cc.x >= w.gen.width or cc.y >= w.gen.height:
			continue
		if rd.torch_variant(cc) == "":
			continue
		why = rd.place_kit(ITEM, cc, p.inventory)
		if why == "":
			p.stats.blocks_placed += 1
			return ""
	return why

## The torch a pick would lift right now: the one under the mouse, else the cells one step in the aim direction. (-1, -1) if none.
static func target(p) -> Vector2i:
	var rd := _raids(p)
	if rd == null or rd.room_pieces.is_empty():
		return Vector2i(-1, -1)
	if p.use_mouse_aim:
		var mc: Vector2i = p._mouse_cell()
		return mc if mc.x >= 0 and rd.torch_at(mc) != null else Vector2i(-1, -1)
	var feet := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
	var chest := World.to_cell(p.global_position + Vector2(0, -Player.SIZE.y * 0.25))
	var d: Vector2i = p._aim_dir()
	for c: Vector2i in [chest + d, feet + d]:   # the cells beside the player only, so standing at a torch never blocks digging
		if rd.torch_at(c) != null:
			return c
	return Vector2i(-1, -1)

## Lift the torch at `c` into the pack. True if one came back.
static func mine(p, c: Vector2i) -> bool:
	var rd := _raids(p)
	if rd == null:
		return false
	var pc := rd.torch_at(c)
	return pc != null and rd.take_torch(pc, p.inventory) == ""
