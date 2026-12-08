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
