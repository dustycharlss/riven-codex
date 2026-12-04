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

static func bait_id() -> String:
	return String(data().get("bait", "glowgrub"))

static func name_of(id: String) -> String:
	return String(def(id).get("name", id.replace("_", " ").capitalize()))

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
static func roll(w: World, c: Vector2i, used_bait: bool, rng: RandomNumberGenerator) -> String:
	var table := String(table_of(w, c))
	var t: Dictionary = data().get("tables", {}).get(table, {})
	var odds: Dictionary = data().get("odds", {}).get("bait" if used_bait else "plain", {})
	var u := rng.randf()
	if u < float(odds.get("nothing", 0.08)):
		return ""
	u -= float(odds.get("nothing", 0.08))
	if u < float(odds.get("rare", 0.01)):
		var rares: Array = data().get("rares", [])
		if rares.is_empty():
			return String(t.get("common", ""))
		return String(rares[rng.randi_range(0, rares.size() - 1)])
	u -= float(odds.get("rare", 0.01))
	if u < float(odds.get("uncommon", 0.25)):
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
	p.fish_used_bait = int(p.inventory.get(bait_id(), 0)) > 0
	if p.fish_used_bait:
		p.inventory[bait_id()] = int(p.inventory[bait_id()]) - 1
		if int(p.inventory[bait_id()]) <= 0:
			p.inventory.erase(bait_id())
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
	var got := roll(p.world, p.fish_cell, bool(p.fish_used_bait), rng)
	if got == "":
		_end(p, "Nothing this time.", false)
		return
	p.add_item(got, 1)
	p.pack()
	var col := Color(String(icon_colors(got)[0])) if icon_colors(got).size() > 0 else Color("#c8b46a")
	p.feedback.emit(name_of(got), col, p.global_position + Vector2(0, -26))
	if Sfx.play("pack_pickup") < 0:
		Sfx.play("ui_click")
	_end(p, name_of(got) + ".", true)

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
