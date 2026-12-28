## Fishing (batch 4): Rillrod + Glowgrub, biome catch tables, still wait, no flash or minigame.
class_name Fishing
extends RefCounted

const DATA := "res://data/fishing.json"
const LINE_COL := Color8(90, 100, 92)
const NOTE_S := 5.0
const BLIGHT_REACH := 4

static var _cache: Dictionary = {}

static func data() -> Dictionary:
	if _cache.is_empty():
		var t := FileAccess.get_file_as_string(DATA)
		var v: Variant = JSON.parse_string(t) if t != "" else {}
		_cache = v if typeof(v) == TYPE_DICTIONARY else {}
	return _cache

static func items() -> Dictionary:
	return data().get("items", {})

static func def(id: String) -> Dictionary:
	return items().get(id, {})

static func is_item(id: String) -> bool:
	return items().has(id)

static func is_rod(id: String) -> bool:
	return String(def(id).get("kind", "")) == "rod"

static func is_bait(id: String) -> bool:
	return String(def(id).get("kind", "")) == "bait"

static func rod_id() -> String:
	return String(data().get("rod", "rillrod"))

static func rare_bait_id() -> String:
	return String(data().get("rare_bait", "lodegrub"))

static func bait_id() -> String:
	return String(data().get("bait", "glowgrub"))

static func name_of(id: String) -> String:
	return String(def(id).get("name", id.replace("_", " ").capitalize()))

static func is_super_rare(id: String) -> bool:
	return String(def(id).get("rarity", "")) == "super_rare"

static func super_rare_of(table: String) -> String:
	return String(data().get("tables", {}).get(table, {}).get("super_rare", ""))

static func weather_catch(kind: String) -> String:
	match kind:
		"rain":
			return "dripfin"
		"snow":
			return "stillwhisk"
		"storm":
			return "squallscale"
		_:
			return ""

static func is_weather_catch(id: String) -> bool:
	return id in ["dripfin", "stillwhisk", "squallscale"]

static func source_line(id: String) -> String:
	if is_weather_catch(id):
		var wx := String(def(id).get("weather", ""))
		return "Caught in %s" % (Weather.name_of(wx) if wx != "" else "weather")
	if not is_super_rare(id):
		return ""
	var places := {
		"forest": "still forest water",
		"cave": "still cave water",
		"frost": "still frost water",
		"cinderblight": "still Cinderblight water",
	}
	var place := String(places.get(String(def(id).get("table", "")), "still water"))
	return "Found in %s (super rare)" % place

static func catch_note(id: String) -> String:
	if is_super_rare(id):
		return "Super rare: %s." % name_of(id)
	return name_of(id) + "."

static func icon_colors(id: String) -> Array:
	return def(id).get("icon", ["#6b5a48", "#c9a66b"])

static func sell_price(id: String) -> int:
	return int(def(id).get("sell", -1))

static func craft_of(id: String) -> Dictionary:
	return def(id).get("craft", {})

## Water kind for a fishable cell: forest, cave, frost, or cinderblight.
static func table_of(w: World, c: Vector2i) -> String:
	if w == null or w.gen == null:
		return "forest"
	if _near_blight(w, c):
		return "cinderblight"
	if w.gen.biome_at(c.x) == WorldGen.Biome.PALEFEN:
		return "palefen"
	if w.gen.biome_at(c.x) == WorldGen.Biome.FROST or _pool_water(w, c):
		return "frost"
	if c.y >= w.surface_y(c.x) + 3:
		return "cave"
	return "forest"

static func _pool_water(w: World, c: Vector2i) -> bool:
	var role := String(w.gen.pool.get(c, ""))
	return role.begins_with("water") or role.begins_with("sheet")

static func _near_blight(w: World, c: Vector2i) -> bool:
	for dy in range(-BLIGHT_REACH, BLIGHT_REACH + 1):
		for dx in range(-BLIGHT_REACH, BLIGHT_REACH + 1):
			if w.blight.has(w.herb_key(c + Vector2i(dx, dy))):
				return true
	return false

static func _column_basin(w: World, c: Vector2i) -> bool:
	if c.x < 1 or c.y < 2 or c.x >= w.gen.width - 1 or c.y >= w.gen.height - 1:
		return false
	if w.is_solid_cell(c) or not w.is_solid_cell(c + Vector2i(0, 1)):
		return false
	if w.is_solid_cell(c + Vector2i(0, -1)):
		return false
	if w.has_back_wall(c) or w.house_back.has(c):
		return false
	if not w.gen.poi_cells.is_empty() and w.gen.poi_cells.has(c):
		return false   # Milestone 1: underground rooms stay dry, so their props read
	return true

static func _span(w: World, c: Vector2i) -> int:
	if not _column_basin(w, c):
		return 0
	var x := c.x
	while x > 0 and _column_basin(w, Vector2i(x - 1, c.y)):
		x -= 1
	var n := 0
	while x < w.gen.width and _column_basin(w, Vector2i(x, c.y)):
		n += 1
		x += 1
	return n

static func _open_sky(w: World, c: Vector2i) -> bool:
	for y in range(c.y - 1, maxi(0, c.y - 12), -1):
		if w.is_solid_cell(Vector2i(c.x, y)):
			return false
	return true

static func _has_ceiling(w: World, c: Vector2i) -> bool:
	for y in range(c.y - 2, maxi(0, c.y - 8), -1):
		if w.is_solid_cell(Vector2i(c.x, y)):
			return true
	return false

static func is_fishable(w: World, c: Vector2i) -> bool:
	if w == null or w.gen == null:
		return false
	if _pool_water(w, c):
		return true
	if _span(w, c) < 3:
		return false
	if _open_sky(w, c):
		return true
	return _has_ceiling(w, c)

## Pixel-identical still-water overlay for herb_fx. Caches by view cell + tile/back-wall stamp;
## walks each basin span once instead of calling is_fishable on every window cell.
static func paint_still_water(w: World, canvas: CanvasItem, origin: Vector2) -> void:
	if w == null or canvas == null or w.gen == null:
		return
	var oc := w.to_cell(origin)
	if oc != w._fish_water_cell or w._fish_water_stamp_at != w._fish_water_stamp:
		_rebuild_still_water(w, oc)
	for rec: Dictionary in w._fish_water_cache:
		var wc: Vector2i = rec.cell
		var r := Rect2(Vector2(wc * World.TILE), Vector2(World.TILE, World.TILE))
		canvas.draw_rect(r, rec.col)
		if rec.lip:
			canvas.draw_rect(Rect2(r.position, Vector2(World.TILE, 1)), rec.lip_col)

static func _still_water_colors(kind: String) -> Array:
	if kind == "cave":
		return [Color8(48, 56, 72, 220), Color8(80, 90, 104)]
	if kind == "cinderblight":
		return [Color8(88, 52, 40, 210), Color8(120, 80, 64)]
	if kind == "frost":
		return [Color8(72, 96, 112, 210), Color8(110, 130, 140)]
	return [Color8(58, 78, 88, 210), Color8(90, 110, 120)]

static func _basin_open(w: World, c: Vector2i) -> bool:
	# Same rule as is_fishable for a non-pool basin cell, assuming the row span is already known to be >= 3.
	if _open_sky(w, c):
		return true
	return _has_ceiling(w, c)

static func _rebuild_still_water(w: World, oc: Vector2i) -> void:
	var cache: Array = []
	var x0 := oc.x - 16
	var x1 := oc.x + 16
	var y0 := oc.y - 10
	var y1 := oc.y + 8
	for y in range(y0, y1):
		var x := x0
		while x < x1:
			var wc := Vector2i(x, y)
			if not _column_basin(w, wc):
				x += 1
				continue
			if _pool_water(w, wc):
				x += 1
				continue
			var span := _span(w, wc)
			# Walk to the right edge of this span so the next iteration starts past it.
			var run_end := x
			while run_end < x1 and _column_basin(w, Vector2i(run_end, y)) and not _pool_water(w, Vector2i(run_end, y)):
				run_end += 1
			if span >= 3:
				for xx in range(x, run_end):
					var c2 := Vector2i(xx, y)
					if not _basin_open(w, c2):
						continue
					var cols: Array = _still_water_colors(table_of(w, c2))
					var above := c2 + Vector2i(0, -1)
					# Same lip rule as before: a 1 px surface lip when the cell above is not fishable.
					var lip := not is_fishable(w, above)
					cache.append({"cell": c2, "col": cols[0], "lip": lip, "lip_col": cols[1]})
			x = run_end if run_end > x else x + 1
	w._fish_water_cache = cache
	w._fish_water_cell = oc
	w._fish_water_stamp_at = w._fish_water_stamp

## The pre-cache window scan, kept so tests can prove the painter is pixel-identical.
static func naive_still_water(w: World, oc: Vector2i) -> Array:
	var cache: Array = []
	if w == null or w.gen == null:
		return cache
	for y in range(oc.y - 10, oc.y + 8):
		for x in range(oc.x - 16, oc.x + 16):
			var wc := Vector2i(x, y)
			if not is_fishable(w, wc) or _pool_water(w, wc):
				continue
			var cols: Array = _still_water_colors(table_of(w, wc))
			var lip := not is_fishable(w, wc + Vector2i(0, -1))
			cache.append({"cell": wc, "col": cols[0], "lip": lip, "lip_col": cols[1]})
	return cache

static func still_water_matches_naive(w: World, oc: Vector2i) -> bool:
	_rebuild_still_water(w, oc)
	var a: Array = w._fish_water_cache
	var b: Array = naive_still_water(w, oc)
	if a.size() != b.size():
		return false
	for i in a.size():
		var x: Dictionary = a[i]
		var y: Dictionary = b[i]
		if x.cell != y.cell or x.lip != y.lip or x.col != y.col or x.lip_col != y.lip_col:
			return false
	return true

## The aimed cell, or a neighbouring fishable tile if the player is on the shore.
static func target_at(w: World, c: Vector2i) -> Vector2i:
	if is_fishable(w, c):
		return c
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if is_fishable(w, c + d):
			return c + d
	return Vector2i(-1, -1)

static func in_reach(p, c: Vector2i) -> bool:
	if p == null or p.world == null:
		return false
	var reach := int(data().get("reach_tiles", 3)) * World.TILE + 8.0
	return (World.cell_center(c) - p.global_position).length() <= reach

## Seeded roll. Returns an item id, or "" for a miss.
static func roll(w: World, c: Vector2i, used_bait: bool, rng: RandomNumberGenerator, luck := 0.0, lode := false) -> String:
	var table := String(table_of(w, c))
	var t: Dictionary = data().get("tables", {}).get(table, {})
	var odds: Dictionary = data().get("odds", {}).get("lode" if lode else ("bait" if used_bait else "plain"), {})
	var u := rng.randf()
	if u < float(odds.get("nothing", 0.08)):
		return ""
	u -= float(odds.get("nothing", 0.08))
	var wx := String(w.sky_weather) if w != null else "clear"
	if wx == "rain" and w != null and w.gen != null and w.gen.biome_at(c.x) == WorldGen.Biome.FROST:
		wx = "snow"
	var wid := weather_catch(wx)
	if wid != "" and u < 0.22:
		return wid
	if wid != "":
		u -= 0.22
	var sr := float(odds.get("super_rare", 0.0))
	if u < sr:
		var sid := String(t.get("super_rare", ""))
		return sid if sid != "" else String(t.get("common", ""))
	u -= sr
	if u < float(odds.get("rare", 0.01)) + luck * 0.25:
		var rares: Array = data().get("rares", [])
		if rares.is_empty():
			return String(t.get("common", ""))
		return String(rares[rng.randi_range(0, rares.size() - 1)])
	u -= float(odds.get("rare", 0.01)) + luck * 0.25
	if u < float(odds.get("uncommon", 0.25)) + luck:
		return String(t.get("uncommon", t.get("common", "")))
	return String(t.get("common", ""))

static func try_start(p, aim: Vector2i) -> bool:
	if p == null or p.world == null:
		return false
	if bool(p.fishing):
		return true
	if not is_rod(String(p.selected_item)):
		return false
	var c := target_at(p.world, aim)
	if c.x < 0 or not in_reach(p, c):
		p.feedback.emit("Nothing to fish", Color("#aaaaaa"), p.global_position + Vector2(0, -26))
		return true
	p.fishing = true
	p.fish_cell = c
	# the rare quest bait (Lodegrub) goes on first, then the everyday Glowgrub
	var bid := rare_bait_id() if int(p.inventory.get(rare_bait_id(), 0)) > 0 else bait_id()
	p.set_meta("fish_lode", bid == rare_bait_id())
	p.fish_used_bait = int(p.inventory.get(bid, 0)) > 0
	if p.fish_used_bait:
		p.inventory[bid] = int(p.inventory[bid]) - 1
		if int(p.inventory[bid]) <= 0:
			p.inventory.erase(bid)
		p.pack()
	var rng := _rng(p, c)
	var lo := float(data().get("wait_min", 2.4))
	var hi := float(data().get("wait_max", 3.8))
	p.fish_wait = lerpf(lo, hi, rng.randf())
	p.fish_t = 0.0
	_line(p, true)
	var main: Node = p.get_tree().get_first_node_in_group("main")
	if main and main.get("hud"):
		main.hud.show_note("Fishing.", NOTE_S)
	return true

static func tick(p, delta: float) -> void:
	if p == null or not bool(p.fishing):
		return
	if _should_cancel(p):
		_end(p, "The line came in.", false)
		return
	p.fish_t += delta
	_line(p, true)
	if p.fish_t + 0.0001 < float(p.fish_wait):
		return
	var rng := _rng(p, p.fish_cell)
	# consume the wait roll already used in try_start by reseeding the same and skipping one float
	rng.randf()
	var got := roll(p.world, p.fish_cell, bool(p.fish_used_bait), rng, p.g("fish_luck"), bool(p.get_meta("fish_lode", false)))
	if got == "":
		_end(p, "Nothing this time.", false)
		return
	if GameData.cards.has(got):
		if p.character:
			p.character.grant_card(got, 1)
	else:
		p.add_item(got, 1)
		Farming.maybe_seed_from_catch(p, table_of(p.world, p.fish_cell), got)
		Achievements.bump(p, "fish")
		if is_super_rare(got):
			Achievements.bump(p, "rare_fish")
	p.pack()
	var col := Color(String(icon_colors(got)[0])) if icon_colors(got).size() > 0 else Color("#c8b46a")
	p.feedback.emit(name_of(got), col, p.global_position + Vector2(0, -26))
	if Sfx.play("pack_pickup") < 0:
		Sfx.play("ui_click")
	var page := SpellLoot.fishing_page(p, rng)   # Milestone 1: a rare / utility page can come up with the catch
	_end(p, catch_note(got) + ("" if page == "" else " Also: %s." % SpellLoot.page_name(page)), true)

static func _should_cancel(p) -> bool:
	if p.state != p.S.FREE:
		return true
	if p.grapple_on:
		return true
	if absf(p.velocity.x) > 8.0 or p.velocity.y < -20.0:
		return true
	if not in_reach(p, p.fish_cell) or not is_fishable(p.world, p.fish_cell):
		return true
	return false

static func _end(p, note: String, _caught: bool) -> void:
	p.fishing = false
	p.fish_t = 0.0
	p.fish_wait = 0.0
	p.fish_cell = Vector2i(-1, -1)
	p.fish_used_bait = false
	_line(p, false)
	var main: Node = p.get_tree().get_first_node_in_group("main") if p.get_tree() else null
	if main and main.get("hud") and note != "":
		main.hud.show_note(note, NOTE_S)

static func _rng(p, c: Vector2i) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	var day := 0
	var main: Node = p.get_tree().get_first_node_in_group("main") if p.get_tree() else null
	if main and main.get("clock"):
		day = int(main.clock.day_index)
	var seed := 1
	if p.world and p.world.gen:
		seed = p.world.gen.settings.stream_seed("fishing")
	rng.seed = seed + c.x * 131 + c.y * 17 + day * 7919
	return rng

static func _line(p, on: bool) -> void:
	var l: Line2D = p.get_node_or_null("FishLine")
	if not on:
		if l:
			l.queue_free()
		return
	if l == null:
		l = Line2D.new()
		l.name = "FishLine"
		l.width = 1.0
		l.default_color = LINE_COL
		l.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		l.z_index = 6
		p.add_child(l)
	var dest: Vector2 = World.cell_center(p.fish_cell) - p.global_position
	# a still line from the hands to the water surface; no bounce
	l.points = PackedVector2Array([Vector2(p.facing * 10, -10), dest])
