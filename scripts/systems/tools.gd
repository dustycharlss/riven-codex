## Mining tools (data/tools.json). Five original picks, Splinter through Cantor, plus the found Stilliron Pick (power 100).
## The best pick in the pack is used when you mine; a block with min_pick above that power is refused
## (steady "Needs a stronger pick." note). Recipes use the same stations as gear (hand / bench / anvil).
class_name MinePicks
extends RefCounted

const NEED_MSG := "Needs a stronger pick."
const BASE_POWER := 35   # Splinter: same seconds-per-block as the pre-tier hardness values

static func items() -> Dictionary:
	return GameData.tools.get("items", {})

static func def(id: String) -> Dictionary:
	return items().get(id, {})

static func is_pick(id: String) -> bool:
	return items().has(id)

static func name_of(id: String) -> String:
	return String(def(id).get("name", id.capitalize()))

static func stat_line(id: String) -> String:
	return String(def(id).get("stat", ""))

static func power_of(id: String) -> int:
	return int(def(id).get("power", 0))

static func station(id: String) -> String:
	return String(def(id).get("station", "bench"))

## Highest pick_power among picks in `inv` (0 = bare hands).
static func best_power(inv: Dictionary) -> int:
	var best := 0
	for id: String in inv:
		if int(inv[id]) > 0:
			best = maxi(best, power_of(id))
	return best

static func best_id(inv: Dictionary) -> String:
	var best := ""
	var pwr := 0
	for id: String in inv:
		if int(inv[id]) > 0 and power_of(id) >= pwr:
			pwr = power_of(id)
			best = id
	return best

## "" if this tile can be mined with `power`, else the steady refusal line (or "Unbreakable").
static func why_not_mine(tile_id: int, power: int) -> String:
	var b: Dictionary = GameData.block(tile_id)
	if float(b.get("hardness", 0.5)) < 0.0:
		return "Unbreakable"
	if int(b.get("min_pick", 0)) > power:
		return NEED_MSG
	return ""

## The lowest-tier pick that can mine this tile.
static func required_pick(tile_id: int) -> String:
	var need := int(GameData.block(tile_id).get("min_pick", 0))
	var best := ""
	var best_power := 100000
	for id: String in items():
		var pw := power_of(id)
		if pw >= need and pw < best_power:
			best = id
			best_power = pw
	return best

## Shared cursor / mining rules for the normal cursor, smart cursor and touch taps.
static func cell_state(w: World, c: Vector2i, power: int) -> Dictionary:
	if w == null or w.gen == null or c.x < 0 or c.y < 0 or c.x >= w.gen.width or c.y >= w.gen.height:
		return {"state": "empty", "hint": ""}
	var id := w.get_tile(c)
	if id == WorldGen.AIR:
		return {"state": "empty", "hint": ""}
	var b: Dictionary = GameData.block(id)
	if float(b.get("hardness", 0.5)) < 0.0:
		return {"state": "unbreakable", "hint": "Unbreakable"}
	if w.arena_tiles.has(c):
		return {"state": "protected", "hint": "Protected"}
	if (w.house_cells.has(c) or w.house_floor.has(c)) and not w.built.has(c):
		return {"state": "protected", "hint": "Protected: house"}
	if int(b.get("min_pick", 0)) > power:
		var pick := required_pick(id)
		return {"state": "tier_locked", "hint": "Requires " + name_of(pick) if pick != "" else NEED_MSG}
	return {"state": "mineable", "hint": ""}

static func is_locked(info: Dictionary) -> bool:
	return String(info.get("state", "")) in ["unbreakable", "protected", "tier_locked"]

## Progressive crack segments; empty unless the tile is mineable and mining has started.
static func crack_lines(info: Dictionary, progress: float) -> Array:
	if String(info.get("state", "")) != "mineable" or progress <= 0.0:
		return []
	var stages := [
		[Vector2(16, 15), Vector2(13, 10), Vector2(15, 5)],
		[Vector2(16, 15), Vector2(21, 18), Vector2(24, 25), Vector2(28, 28)],
		[Vector2(16, 15), Vector2(10, 17), Vector2(6, 23), Vector2(2, 24)],
		[Vector2(13, 10), Vector2(7, 8), Vector2(3, 4)],
		[Vector2(21, 18), Vector2(27, 14), Vector2(30, 9)],
		[Vector2(16, 15), Vector2(15, 23), Vector2(18, 30)],
		[Vector2(15, 5), Vector2(21, 2)],
		[Vector2(10, 17), Vector2(4, 13)],
	]
	var n := clampi(1 + int(floor(clampf(progress, 0.0, 1.0) * 7.999)), 1, stages.size())
	return stages.slice(0, n)

## Seconds-per-block multiplier vs the old bare/Splinter timing: power 35 = 1.0; higher is faster.
static func rate(power: int, min_pick: int) -> float:
	if min_pick > 0:
		return float(maxi(power, 1)) / float(BASE_POWER)
	# soft blocks: bare hands keep the old hardness; a pick still speeds them up
	return 1.0 if power <= 0 else float(power) / float(BASE_POWER)

static func recipes_at(st: String) -> Array:
	var out: Array = []
	for id: String in items():
		var s := station(id)
		if (st == "anvil" and s == "anvil") or (st == "kiln" and s == "kiln") or (st == "bench" and s in ["hand", "bench"]) or (st == "hand" and s == "hand"):
			out.append(id)
	return out

static func cost_text(id: String) -> String:
	var parts: Array = []
	var c: Dictionary = def(id).get("craft", {})
	for k: String in c:
		parts.append("%d %s" % [int(c[k]), Gulth.label(k)])
	return ", ".join(parts)

static func why_not(main: Node, id: String, st: String) -> String:
	if not is_pick(id):
		return "Unknown recipe"
	if main.raids and main.raids.state == "active":
		return "Not during a raid"
	if not recipes_at(st).has(id):
		return "Needs the Tinker's Anvil" if station(id) == "anvil" else ("Needs an Emberkiln" if station(id) == "kiln" else "Needs a bench")
	var boss := String(def(id).get("requires_boss", ""))
	if boss != "" and (main.player == null or not Gear.boss_beaten(main.player.character)):
		return "Needs the Embercantor beaten"
	var p: Player = main.player
	var c: Dictionary = def(id).get("craft", {})
	for k: String in c:
		if int(p.inventory.get(k, 0)) < int(c[k]):
			return "Need %d %s" % [int(c[k]), Gulth.label(k)]
	return ""

static func craft(main: Node, id: String, st: String) -> String:
	var why := why_not(main, id, st)
	if why != "":
		if Sfx.play("craft_fail") < 0:
			Sfx.play("ui_click")
		return why
	var p: Player = main.player
	var c: Dictionary = def(id).get("craft", {})
	for k: String in c:
		p.inventory[k] = int(p.inventory[k]) - int(c[k])
		if int(p.inventory[k]) <= 0:
			p.inventory.erase(k)
	p.add_item(id, 1)
	Achievements.bump(main, "crafts")
	if Sfx.play("craft_succeed") < 0:
		Sfx.play("ui_click")
	return ""
