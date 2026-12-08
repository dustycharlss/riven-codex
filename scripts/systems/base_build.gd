## Spanboards, Rise Steps, the Trace Frame, multi-place, and the Haven Beacon (docs/design/BASE_BUILD.md).
class_name BaseBuild
extends RefCounted

const SHEET := "res://assets/house/base_32.png"
const LINE_MAX := 16
const COPY_MAX := 8
const BEACON_R := 16
const NAMES := {
	"spanboard": "Spanboard",
	"rise_step": "Rise Step",
	"trace_frame": "Trace Frame",
	"haven_beacon": "Haven Beacon",
	"salve_shelf": "Salve Shelf",
	"verse_lectern": "Verse Lectern",
	"wort_still": "Wort Still",
	"latch_clock": "Latch Clock",
	"pack_lantern": "Pack Lantern",
}
## Quest-reward furniture (docs/design/QUESTS.md): no recipe; only the townsfolk give these. Packs back to itself.
const TROPHY_SHEET := "res://assets/house/quest_32.png"
const TROPHIES := ["salve_shelf", "verse_lectern", "wort_still", "latch_clock", "pack_lantern"]
const FIXTURES := ["spanboard", "rise_step"]
const DEVICE_IDS := ["haven_beacon", "salve_shelf", "verse_lectern", "wort_still", "latch_clock", "pack_lantern"]
const TOOL_IDS := ["trace_frame"]

static func is_fixture(id: String) -> bool:
	return id in FIXTURES

static func is_device(id: String) -> bool:
	return id in DEVICE_IDS

static func is_tool(id: String) -> bool:
	return id in TOOL_IDS

static func is_item(id: String) -> bool:
	return is_fixture(id) or is_device(id) or is_tool(id)

static func is_build_item(id: String) -> bool:
	return is_fixture(id) or World.BACK_WALL_ITEMS.has(id) or GameData.placeable.has(id)

static func name_of(id: String) -> String:
	return String(NAMES.get(id, id))

static func size_for(id: String) -> Vector2i:
	return Vector2i(1, 2) if id == "haven_beacon" or id in TROPHIES else Vector2i(1, 1)

static func is_trophy(id: String) -> bool:
	return id in TROPHIES

static func art_region(id: String, facing := 1) -> Array:
	if id in TROPHIES:
		var tt: Texture2D = RaidPiece.strip(TROPHY_SHEET)
		return [] if tt == null else [tt, Rect2(TROPHIES.find(id) * World.TILE, 0, World.TILE, World.TILE * 2)]
	var t: Texture2D = RaidPiece.strip(SHEET)
	if t == null:
		return []
	var T := World.TILE
	match id:
		"spanboard":
			return [t, Rect2(0, 0, T, T)]
		"rise_step":
			return [t, Rect2(T if facing >= 0 else T * 2, 0, T, T)]
		"haven_beacon":
			return [t, Rect2(T * 3, 0, T, T * 2)]
		_:
			return []

static func tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(World.TILE, World.TILE)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, TilesetBuilder.LEAF_TOP_LAYER)
	ts.set_physics_layer_collision_mask(0, 0)
	var src := TileSetAtlasSource.new()
	var tex: Texture2D = HD.tex(SHEET) if ResourceLoader.exists(SHEET) else ImageTexture.create_from_image(Image.create(128, 64, false, Image.FORMAT_RGBA8))
	src.texture = tex
	src.texture_region_size = Vector2i(World.TILE, World.TILE)
	src.use_texture_padding = HD.hd_path(SHEET) == ""   # batch 9 HD: padding scrambles a 2x sheet
	ts.add_source(src, 0)
	var h := World.TILE / 2.0
	# 0: span — thin one-way slab at the top of the cell
	src.create_tile(Vector2i(0, 0))
	var plat := PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, -h + 8.0), Vector2(-h, -h + 8.0)])
	_one_way(src, Vector2i(0, 0), plat)
	# 1: rise step facing right (low left, high right)
	src.create_tile(Vector2i(1, 0))
	var sr := PackedVector2Array([Vector2(-h, h), Vector2(h, -h), Vector2(h, h)])
	_one_way(src, Vector2i(1, 0), sr)
	# 2: rise step facing left
	src.create_tile(Vector2i(2, 0))
	var sl := PackedVector2Array([Vector2(-h, -h), Vector2(h, h), Vector2(-h, h)])
	_one_way(src, Vector2i(2, 0), sl)
	return ts

static func _one_way(src: TileSetAtlasSource, atlas: Vector2i, pts: PackedVector2Array) -> void:
	var td := src.get_tile_data(atlas, 0)
	# one-way on the leaf-top layer so the player can drop through (down+jump) and enemies can stand
	td.add_collision_polygon(0)
	td.set_collision_polygon_points(0, 0, pts)
	td.set_collision_polygon_one_way(0, 0, true)

static func rebuild(w: World) -> void:
	if w == null:
		return
	if w.spans.is_empty() and w.stairs.is_empty():
		return
	ensure_map(w)
	_repaint_all(w)

static func ensure_map(w: World) -> TileMapLayer:
	if w == null:
		return null
	if w.has_meta("build_map"):
		var existing: Variant = w.get_meta("build_map")
		if existing is TileMapLayer and is_instance_valid(existing):
			return existing as TileMapLayer
	var layer := TileMapLayer.new()
	layer.name = "BuildMap"
	layer.tile_set = tileset()
	layer.z_index = 1
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	w.add_child(layer)
	w.set_meta("build_map", layer)
	_repaint_all(w)
	return layer

static func _repaint_all(w: World) -> void:
	var layer := _map(w)
	if layer == null:
		return
	layer.clear()
	for c: Vector2i in w.spans.keys():
		_paint_cell(w, c)
	for c2: Vector2i in w.stairs.keys():
		_paint_cell(w, c2)

static func _map(w: World) -> TileMapLayer:
	if w == null or not w.has_meta("build_map"):
		return null
	var v: Variant = w.get_meta("build_map")
	return v as TileMapLayer if v is TileMapLayer else null

static func _paint_cell(w: World, c: Vector2i) -> void:
	var layer := _map(w)
	if layer == null:
		return
	if w.stairs.has(c):
		var face := int(w.stairs[c])
		layer.set_cell(c, 0, Vector2i(1 if face >= 0 else 2, 0))
	elif w.spans.has(c):
		layer.set_cell(c, 0, Vector2i(0, 0))
	else:
		layer.erase_cell(c)

static func has_fixture(w: World, c: Vector2i) -> bool:
	return w != null and (w.spans.has(c) or w.stairs.has(c))

static func fixture_id(w: World, c: Vector2i) -> String:
	if w == null:
		return ""
	if w.stairs.has(c):
		return "rise_step"
	if w.spans.has(c):
		return "spanboard"
	return ""

static func can_place_fixture(w: World, c: Vector2i) -> String:
	if w == null:
		return "Nothing to place"
	if c.x < 0 or c.y < 0 or c.x >= w.gen.width or c.y >= w.gen.height:
		return "Blocked"
	if w.is_solid_cell(c) or has_fixture(w, c):
		return "Blocked"
	return ""

static func place_fixture(w: World, id: String, c: Vector2i, facing := 1) -> String:
	var why := can_place_fixture(w, c)
	if why != "":
		return why
	ensure_map(w)
	if id == "rise_step":
		w.stairs[c] = 1 if facing >= 0 else -1
	elif id == "spanboard":
		w.spans[c] = "wood"
	else:
		return "Nothing to place"
	_paint_cell(w, c)
	return ""

static func remove_fixture(w: World, c: Vector2i) -> String:
	var id := fixture_id(w, c)
	if id == "":
		return ""
	w.spans.erase(c)
	w.stairs.erase(c)
	_paint_cell(w, c)
	return id

static func _raids(p) -> RaidDirector:
	if p == null:
		return null
	var n: Node = p.get_parent()
	if n and n.get("raids"):
		return n.raids as RaidDirector
	return null

static func try_use(p, c: Vector2i) -> String:
	if p == null or p.world == null:
		return "Nothing to place"
	var id := String(p.selected_item)
	if is_device(id):
		var rd := _raids(p)
		if rd == null:
			return "Nothing to place"
		var why := rd.place_kit(id, c, p.inventory)
		if why == "" and id == "haven_beacon" and p.has_method("pack"):
			p.spawn_point = _beacon_spawn(rd, c)
		return why
	if is_fixture(id):
		if int(p.inventory.get(id, 0)) <= 0:
			return "Craft it at the bench"
		var why_f := place_fixture(p.world, id, c, int(p.facing))
		if why_f != "":
			return why_f
		p.inventory[id] = int(p.inventory[id]) - 1
		if int(p.inventory[id]) <= 0:
			p.inventory.erase(id)
		if p.has_method("pack"):
			p.pack()
		if Sfx.play("pack_place") < 0:
			Sfx.play("ui_click")
		return ""
	if is_tool(id):
		return try_trace(p, c)
	return "Nothing to place"

static func _beacon_spawn(rd: RaidDirector, cell: Vector2i) -> Vector2:
	for pc: RaidPiece in rd.all_pieces():
		if pc and pc.kind == "haven_beacon" and pc.cell == cell and not pc.removed:
			return pc.rect().get_center() - Vector2(0, 8)
	return World.cell_center(cell) - Vector2(0, 8)

## Axis-aligned line from `a` to `b`, at most LINE_MAX cells, not including `a` (already placed).
static func place_line(p, a: Vector2i, b: Vector2i) -> int:
	if p == null or p.world == null or a.x < 0 or b.x < 0:
		return 0
	var id := String(p.selected_item)
	if not is_build_item(id):
		return 0
	var dx := b.x - a.x
	var dy := b.y - a.y
	if dx == 0 and dy == 0:
		return 0
	var horiz := absi(dx) >= absi(dy)
	var n := mini(absi(dx) if horiz else absi(dy), LINE_MAX)
	var step := Vector2i(signi(dx) if horiz else 0, 0 if horiz else signi(dy))
	var placed := 0
	for i in range(1, n + 1):
		if int(p.inventory.get(id, 0)) <= 0:
			break
		var c := a + step * i
		var ok := false
		if is_fixture(id):
			ok = try_use(p, c) == ""
		elif World.BACK_WALL_ITEMS.has(id):
			ok = p.place_back_wall(c)
		else:
			ok = p.try_place(c)
		if ok:
			placed += 1
	return placed

## Cells of an axis-aligned line from a to b, inclusive, capped.
static func line_cells(a: Vector2i, b: Vector2i) -> Array:
	var out: Array = [a]
	var dx := b.x - a.x
	var dy := b.y - a.y
	if dx == 0 and dy == 0:
		return out
	var horiz := absi(dx) >= absi(dy)
	var n := mini(absi(dx) if horiz else absi(dy), LINE_MAX)
	var step := Vector2i(signi(dx) if horiz else 0, 0 if horiz else signi(dy))
	for i in range(1, n + 1):
		out.append(a + step * i)
	return out

static func try_trace(p, c: Vector2i) -> String:
	if p == null or p.world == null:
		return "Nothing to place"
	if not p.has_meta("trace_a"):
		p.set_meta("trace_a", c)
		if p.has_meta("trace_copy"):
			p.remove_meta("trace_copy")
		Sfx.play("ui_click")
		return ""
	var a: Vector2i = p.get_meta("trace_a")
	if not p.has_meta("trace_copy"):
		if a == c:
			p.remove_meta("trace_a")
			Sfx.play("ui_click")
			return "Mark cleared"
		if absi(c.x - a.x) + 1 > COPY_MAX or absi(c.y - a.y) + 1 > COPY_MAX:
			return "At most 8 by 8"
		p.set_meta("trace_copy", capture(p.world, a, c))
		Sfx.play("ui_click")
		return ""
	var copy: Dictionary = p.get_meta("trace_copy")
	var why := stamp(p, c, copy)
	if why == "":
		Sfx.play("pack_place")
		if Sfx.play("pack_place") < 0:
			Sfx.play("ui_click")
	return why

static func capture(w: World, a: Vector2i, b: Vector2i) -> Dictionary:
	var x0 := mini(a.x, b.x)
	var y0 := mini(a.y, b.y)
	var x1 := maxi(a.x, b.x)
	var y1 := maxi(a.y, b.y)
	var tiles := {}
	var backs := {}
	var fixtures := {}
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			var c := Vector2i(x, y)
			var loc := Vector2i(x - x0, y - y0)
			var t := w.get_tile(c)
			if t != WorldGen.AIR:
				tiles[loc] = t
			if w.back_walls.has(c):
				backs[loc] = String(w.back_walls[c])
			if w.stairs.has(c):
				fixtures[loc] = {"id": "rise_step", "facing": int(w.stairs[c])}
			elif w.spans.has(c):
				fixtures[loc] = {"id": "spanboard", "facing": 1}
	return {"w": x1 - x0 + 1, "h": y1 - y0 + 1, "tiles": tiles, "backs": backs, "fixtures": fixtures}

static func cost_of(copy: Dictionary) -> Dictionary:
	var need := {}
	var tiles: Dictionary = copy.get("tiles", {})
	for loc: Vector2i in tiles.keys():
		var item := _tile_item(int(tiles[loc]))
		if item != "":
			need[item] = int(need.get(item, 0)) + 1
	var backs: Dictionary = copy.get("backs", {})
	for loc2: Vector2i in backs.keys():
		var bw := "backwall_wood" if String(backs[loc2]) == "wood" else "backwall_stone"
		need[bw] = int(need.get(bw, 0)) + 1
	var fx: Dictionary = copy.get("fixtures", {})
	for loc3: Vector2i in fx.keys():
		var id := String((fx[loc3] as Dictionary).get("id", ""))
		if id != "":
			need[id] = int(need.get(id, 0)) + 1
	return need

static func _tile_item(tid: int) -> String:
	match WorldGen.base_of(tid):
		WorldGen.DIRT, WorldGen.ASH_GRASS, WorldGen.ASH_SOIL:
			return "dirt"
		WorldGen.STONE:
			return "stone"
		WorldGen.CUTSTONE:
			return "cutstone"
		WorldGen.PLANK:
			return "wood"
		WorldGen.ICE:
			return "ice"
		_:
			return ""

static func stamp(p, origin: Vector2i, copy: Dictionary) -> String:
	if p == null or p.world == null or copy.is_empty():
		return "Nothing to place"
	var need := cost_of(copy)
	for k: String in need.keys():
		if int(p.inventory.get(k, 0)) < int(need[k]):
			return "Need %d %s" % [int(need[k]), Gulth.label(k) if Gulth.label(k) != k else name_of(k) if is_item(k) else k]
	var w: World = p.world
	var tiles: Dictionary = copy.get("tiles", {})
	var backs: Dictionary = copy.get("backs", {})
	var fx: Dictionary = copy.get("fixtures", {})
	# pay first
	for k2: String in need.keys():
		p.inventory[k2] = int(p.inventory[k2]) - int(need[k2])
		if int(p.inventory[k2]) <= 0:
			p.inventory.erase(k2)
	if p.has_method("pack"):
		p.pack()
	for loc: Vector2i in tiles.keys():
		var c := origin + loc
		if c.x < 0 or c.y < 0 or c.x >= w.gen.width or c.y >= w.gen.height:
			continue
		if w.is_solid_cell(c):
			continue
		var tid := int(tiles[loc])
		w.set_tile(c, tid)
		w.built[c] = true
	for loc2: Vector2i in backs.keys():
		var c2 := origin + loc2
		if not w.has_back_wall(c2) and not w.is_solid_cell(c2):
			w.place_back_wall(c2, String(backs[loc2]))
	ensure_map(w)
	for loc3: Vector2i in fx.keys():
		var c3 := origin + loc3
		var d: Dictionary = fx[loc3]
		if can_place_fixture(w, c3) == "":
			place_fixture(w, String(d.get("id", "")), c3, int(d.get("facing", 1)))
	return ""

static func refresh_beacons(rd: RaidDirector) -> void:
	if rd == null or rd.world == null:
		return
	var cells: Array = []
	for pc in rd.all_pieces():
		if pc and is_instance_valid(pc) and not pc.removed and pc.kind == "haven_beacon":
			cells.append(pc.cell)
	rd.world.beacon_cells = cells

static func protected(w: World, c: Vector2i) -> bool:
	if w == null or w.beacon_cells.is_empty():
		return false
	for b: Vector2i in w.beacon_cells:
		if absi(c.x - b.x) <= BEACON_R and absi(c.y - b.y) <= BEACON_R:
			return true
	return false

## Move pack stacks that already have a matching stack in the chest. Returns how many items moved.
static func quick_stack(inv: Dictionary, chest: Dictionary) -> int:
	var moved := 0
	var keys: Array = inv.keys()
	for k: String in keys:
		if int(chest.get(k, 0)) > 0 and int(inv.get(k, 0)) > 0:
			var n := int(inv[k])
			chest[k] = int(chest[k]) + n
			inv.erase(k)
			moved += n
	return moved

static func take_all(inv: Dictionary, chest: Dictionary) -> int:
	var moved := 0
	var keys: Array = chest.keys()
	for k: String in keys:
		var n := int(chest[k])
		if n <= 0:
			continue
		inv[k] = int(inv.get(k, 0)) + n
		moved += n
		chest.erase(k)
	return moved

static func deposit_all(inv: Dictionary, chest: Dictionary) -> int:
	var moved := 0
	var keys: Array = inv.keys()
	for k: String in keys:
		var n := int(inv[k])
		if n <= 0:
			continue
		chest[k] = int(chest.get(k, 0)) + n
		moved += n
		inv.erase(k)
	return moved
