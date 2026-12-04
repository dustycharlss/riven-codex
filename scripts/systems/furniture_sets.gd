## Themed furniture sets, prefab house plans, and room comfort (docs/design/FURNITURE_SETS.md).
class_name FurnitureSets
extends RefCounted

const PIECES := ["chair", "table", "bed", "lamp", "door", "banner"]
const SETS := {
	"rillwood": {"name": "Rillwood", "station": "bench"},
	"emberhearth": {"name": "Emberhearth", "station": "kiln"},
	"rimecrest": {"name": "Rimecrest", "station": "bench"},
	"cutarch": {"name": "Cutarch", "station": "anvil"},
}
const SET_ORDER := ["rillwood", "emberhearth", "rimecrest", "cutarch"]
const PLANS := {
	"dwelling_plan": {"name": "Dwelling Plan", "kind": "cottage"},
	"stall_plan": {"name": "Stall Plan", "kind": "stall"},
	"spire_plan": {"name": "Spire Plan", "kind": "spire"},
}
const COMFORT_BUY := 0.95
const COMFORT_SELL := 1.05
const BOTH_BUY := 0.85
const BOTH_SELL := 1.15
const SHEET := "res://assets/house/sets_32.png"

static func is_piece(id: String) -> bool:
	var u := id.rfind("_")
	if u <= 0:
		return false
	return SETS.has(id.substr(0, u)) and PIECES.has(id.substr(u + 1))

static func is_plan(id: String) -> bool:
	return PLANS.has(id)

static func is_item(id: String) -> bool:
	return is_piece(id) or is_plan(id)

static func is_lamp(id: String) -> bool:
	return is_piece(id) and id.ends_with("_lamp")

static func is_bed(id: String) -> bool:
	return is_piece(id) and id.ends_with("_bed")

static func is_door(id: String) -> bool:
	return is_piece(id) and id.ends_with("_door")

static func set_of(id: String) -> String:
	var u := id.rfind("_")
	if u <= 0:
		return ""
	var s := id.substr(0, u)
	return s if SETS.has(s) else ""

static func piece_of(id: String) -> String:
	var u := id.rfind("_")
	if u <= 0:
		return ""
	var p := id.substr(u + 1)
	return p if PIECES.has(p) else ""

static func item_id(set_id: String, piece: String) -> String:
	return "%s_%s" % [set_id, piece]

static func name_of(id: String) -> String:
	if PLANS.has(id):
		return String(PLANS[id]["name"])
	var s := set_of(id)
	var p := piece_of(id)
	if s != "" and p != "":
		return "%s %s" % [String(SETS[s]["name"]), p.capitalize()]
	return id

static func all_piece_ids() -> Array:
	var out: Array = []
	for s: String in SET_ORDER:
		for p: String in PIECES:
			out.append(item_id(s, p))
	return out

static func size_for(id: String) -> Vector2i:
	var p := piece_of(id)
	match p:
		"table", "bed":
			return Vector2i(2, 1)
		"door", "banner":
			return Vector2i(1, 2)
		_:
			return Vector2i(1, 1)

## Atlas region [col, row] of the top-left tile for this piece (32 px cells on sets_32.png).
static func atlas_cell(id: String) -> Vector2i:
	var si := SET_ORDER.find(set_of(id))
	if si < 0:
		return Vector2i(-1, -1)
	var row := si * 2
	match piece_of(id):
		"chair":
			return Vector2i(0, row)
		"table":
			return Vector2i(1, row)
		"bed":
			return Vector2i(3, row)
		"lamp":
			return Vector2i(5, row)
		"door":
			return Vector2i(6, row)
		"banner":
			return Vector2i(7, row)
		_:
			return Vector2i(-1, -1)

static func art_region(id: String, state := "intact") -> Array:
	var ac := atlas_cell(id)
	if ac.x < 0:
		return []
	var t: Texture2D = RaidPiece.strip(SHEET)
	if t == null:
		return []
	var sz := size_for(id)
	var T := World.TILE
	var w := sz.x * T
	if state == "open" and piece_of(id) == "door":
		w = 6.0
	return [t, Rect2(ac.x * T, ac.y * T, w, sz.y * T)]

static func _piece_in_room(pc: RaidPiece, cells: Array) -> bool:
	var air := {}
	for c: Vector2i in cells:
		air[c] = true
	for dx in pc.size_tiles.x:
		for dy in pc.size_tiles.y:
			var c := pc.cell + Vector2i(dx, -dy)
			if air.has(c):
				return true
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if air.has(c + d):
					return true
	return false

static func comfort_set(w: World, cells: Array) -> String:
	if w == null or cells.is_empty():
		return ""
	var have := {}   # set -> {piece: true}
	var tree := w.get_tree() if w.is_inside_tree() else null
	if tree == null:
		return ""
	for n: Node in tree.get_nodes_in_group("raid_pieces"):
		var pc := n as RaidPiece
		if pc == null or pc.removed or pc.is_queued_for_deletion():
			continue
		if not is_piece(pc.kind):
			continue
		if not _piece_in_room(pc, cells):
			continue
		var s := set_of(pc.kind)
		if not have.has(s):
			have[s] = {}
		have[s][piece_of(pc.kind)] = true
	for s: String in SET_ORDER:
		if not have.has(s):
			continue
		var ok := true
		for p: String in PIECES:
			if not have[s].has(p):
				ok = false
				break
		if ok:
			return s
	return ""

static func comfort_name(w: World, cells: Array) -> String:
	var s := comfort_set(w, cells)
	return String(SETS[s]["name"]) if s != "" else ""

static func _raids(p) -> RaidDirector:
	if p == null:
		return null
	var n: Node = p.get_parent()
	if n and n.get("raids"):
		return n.raids as RaidDirector
	return null

static func try_use(p, c: Vector2i) -> String:
	if p == null:
		return "Nothing to place"
	var id := String(p.selected_item)
	if is_plan(id):
		return try_plan(p, c, id)
	if not is_piece(id):
		return "Nothing to place"
	var rd := _raids(p)
	if rd == null:
		return "Nothing to place"
	return rd.place_kit(id, c, p.inventory)

## Off the starter lot, carve a valid enclosed house with a door, a lamp and full back walls.
static func try_plan(p, cell: Vector2i, plan_id: String) -> String:
	if p == null or p.world == null or not PLANS.has(plan_id):
		return "Nothing to place"
	if int(p.inventory.get(plan_id, 0)) <= 0:
		return "Craft it at the bench"
	var rd := _raids(p)
	if rd == null:
		return "Nothing to place"
	if rd.state == "active":
		return "Not during a raid"
	var why := place_plan(rd, cell, plan_id)
	if why != "":
		return why
	p.inventory[plan_id] = int(p.inventory.get(plan_id, 0)) - 1
	if int(p.inventory[plan_id]) <= 0:
		p.inventory.erase(plan_id)
	if p.has_method("pack"):
		p.pack()
	if Sfx.play("pack_place") < 0:
		Sfx.play("ui_click")
	return ""

## Footprint: [width, height] including walls; door on the left wall, foot on the floor row (height-1).
static func plan_size(plan_id: String) -> Vector2i:
	match String(PLANS.get(plan_id, {}).get("kind", "")):
		"stall":
			return Vector2i(10, 5)
		"spire":
			return Vector2i(6, 9)
		_:
			return Vector2i(8, 6)

static func place_plan(rd: RaidDirector, door_cell: Vector2i, plan_id: String) -> String:
	var w: World = rd.world
	var sz := plan_size(plan_id)
	var x0 := door_cell.x
	var door_foot := door_cell
	var y_floor := door_foot.y + 1
	var top := y_floor - (sz.y - 1)
	if top < 1 or x0 < 1 or x0 + sz.x >= w.gen.width - 1 or y_floor >= w.gen.height - 1:
		return "No room for a house here"
	for dx in sz.x:
		for dy in sz.y:
			var c := Vector2i(x0 + dx, top + dy)
			if rd.on_lot(c):
				return "Keep the starter house clear"
			for pc: RaidPiece in rd.all_pieces():
				if not pc.removed and pc.rect().grow(-1).has_point(World.cell_center(c)):
					return "Occupied"
	# carve: outer plank (ceiling, walls, floor), inner air
	for dx in sz.x:
		for dy in sz.y:
			var c := Vector2i(x0 + dx, top + dy)
			var edge := dx == 0 or dx == sz.x - 1 or dy == 0 or dy == sz.y - 1
			w.set_tile(c, WorldGen.PLANK if edge else WorldGen.AIR)
			w.built[c] = true
	# 2-tall doorway in the left wall; floor under the foot stays solid, wall above stays solid
	w.set_tile(Vector2i(x0, door_foot.y), WorldGen.AIR)
	w.set_tile(Vector2i(x0, door_foot.y - 1), WorldGen.AIR)
	w.built[Vector2i(x0, door_foot.y)] = true
	w.built[Vector2i(x0, door_foot.y - 1)] = true
	for dx in range(1, sz.x - 1):
		for dy in range(1, sz.y - 1):
			var c := Vector2i(x0 + dx, top + dy)
			if w.get_tile(c) == WorldGen.AIR:
				w.place_back_wall(c, "wood")
	var dwhy := rd.place_room_piece("rillwood_door", Vector2i(x0, door_foot.y))
	if dwhy != "":
		return dwhy
	var lamp_cell := Vector2i(x0 + 2, door_foot.y)
	var lwhy := rd.place_room_piece("rillwood_lamp", lamp_cell)
	if lwhy != "":
		return lwhy
	var inside := Vector2i(x0 + 2, door_foot.y)
	var r: Dictionary = Housing.check(w, inside)
	if not bool(r.ok):
		return String(r.reason)
	return ""

## Rooms the lodging board lists: homes, queued rooms, and the room at `stand`.
static func listed_rooms(w: World, stand: Vector2i) -> Array:
	var out: Array = []
	var seen := {}
	if w == null:
		return out
	for k: String in w.trader_homes.keys():
		var hc: Array = w.trader_homes[k]
		var r: Dictionary = Housing.check(w, Vector2i(int(hc[0]), int(hc[1])))
		_add_listing(out, seen, r, k, false)
	for pc: Array in w.housing_pending:
		var r2: Dictionary = Housing.check(w, Vector2i(int(pc[0]), int(pc[1])))
		_add_listing(out, seen, r2, "", true)
	if stand.x >= 0:
		var r3: Dictionary = Housing.check(w, stand)
		if bool(r3.ok) or not (r3.get("cells", []) as Array).is_empty():
			var occ := String(Housing.occupant(w, r3.get("cells", [])))
			_add_listing(out, seen, r3, occ, false)
	return out

static func _add_listing(out: Array, seen: Dictionary, r: Dictionary, occupant: String, pending: bool) -> void:
	var cells: Array = r.get("cells", [])
	if cells.is_empty():
		return
	var sig := _sig(cells)
	if seen.has(sig):
		return
	seen[sig] = true
	out.append({
		"ok": bool(r.ok),
		"reason": String(r.reason),
		"occupant": occupant,
		"pending": pending,
		"comfort": String(r.get("comfort_name", "")),
		"stand": r.get("stand", Vector2i(-1, -1)),
	})

static func _sig(cells: Array) -> String:
	var xs: Array = []
	for c: Vector2i in cells:
		xs.append("%d,%d" % [c.x, c.y])
	xs.sort()
	return ",".join(xs)
