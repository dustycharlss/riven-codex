## Latchwright reforging (batch 7): one affix on a piece of gear (wearables, trinkets, accessories).
## Preview is free; Confirm spends Gulth (and ember resin on tier 2) and writes the affix onto that instance.
## Comfort: steady before/after text, no pulse or flash. Mods live on the worn slot or on the pack stack.
class_name Reforge
extends RefCounted

const AFFIXES := {
	"keen": {"name": "Keen", "stat": "+10% mining speed", "fx": {"mine_speed": 0.1}},
	"bracing": {"name": "Bracing", "stat": "+1 armor", "fx": {"armor": 1}},
	"swift": {"name": "Swift", "stat": "+5% run speed", "fx": {"run_speed": 0.05}},
	"gleaming": {"name": "Gleaming", "stat": "+2 tiles of light", "fx": {"lamp_tiles": 2}},
	"surefooted": {"name": "Surefooted", "stat": "+1 parry frame", "fx": {"parry_frames": 1}},
	"barbed": {"name": "Barbed", "stat": "+2 thorns", "fx": {"thorns": 2}},
	"longreach": {"name": "Longreach", "stat": "+1 tile of reach", "fx": {"reach_tiles": 1}},
	"charged": {"name": "Charged", "stat": "+5% charge gain", "fx": {"charge_gain": 0.05}},
	"drawing": {"name": "Drawing", "stat": "Pulls drops from 2 tiles", "fx": {"magnet_tiles": 2}},
	"softlanding": {"name": "Softlanding", "stat": "No fall damage up to 6 tiles", "fx": {"safe_fall_tiles": 6}},
}

static func ids() -> Array:
	var out: Array = AFFIXES.keys()
	out.sort()
	return out

static func def(id: String) -> Dictionary:
	return AFFIXES.get(id, {})

static func is_affix(id: String) -> bool:
	return AFFIXES.has(id)

static func fx_of(id: String) -> Dictionary:
	return def(id).get("fx", {})

static func line(id: String) -> String:
	if not is_affix(id):
		return ""
	var d := def(id)
	return "%s — %s" % [String(d.name), String(d.stat)]

static func can_item(id: String) -> bool:
	return Gear.is_gear(id)

static func cost_coins(id: String) -> int:
	var tier := int(Gear.def(id).get("tier", 1))
	return 20 + 10 * tier

static func cost_resin(id: String) -> int:
	return 1 if int(Gear.def(id).get("tier", 1)) >= 2 else 0

static func cost_text(id: String) -> String:
	var parts: Array = ["%d %s" % [cost_coins(id), Gulth.NAME]]
	if cost_resin(id) > 0:
		parts.append("%d %s" % [cost_resin(id), Gulth.label("ember_resin")])
	return " · ".join(parts)

static func why_not(main: Node, id: String) -> String:
	if main == null or main.player == null or not can_item(id):
		return "Not a piece the Latchwright can reforge"
	if main.raids and main.raids.state == "active":
		return "Not during a raid"
	var p: Player = main.player
	if int(p.inventory.get("ash_coin", 0)) < cost_coins(id):
		return "Need %s" % cost_text(id)
	if cost_resin(id) > 0 and int(p.inventory.get("ember_resin", 0)) < cost_resin(id):
		return "Need %s" % cost_text(id)
	return ""

static func roll(rng: RandomNumberGenerator, avoid := "") -> String:
	var pool: Array = ids().filter(func(a): return a != avoid)
	if pool.is_empty():
		pool = ids()
	return String(pool[rng.randi_range(0, pool.size() - 1)])

## Current affix id on a worn slot or a pack stack ("" if none).
static func affix_of(mods: Dictionary) -> String:
	var a := String(mods.get("affix", ""))
	return a if is_affix(a) else ""

static func apply_pay(main: Node, id: String) -> String:
	var why := why_not(main, id)
	var p: Player = main.player
	if why != "":
		return why
	p.inventory["ash_coin"] = int(p.inventory.get("ash_coin", 0)) - cost_coins(id)
	if int(p.inventory["ash_coin"]) <= 0:
		p.inventory.erase("ash_coin")
	var r := cost_resin(id)
	if r > 0:
		p.inventory["ember_resin"] = int(p.inventory.get("ember_resin", 0)) - r
		if int(p.inventory["ember_resin"]) <= 0:
			p.inventory.erase("ember_resin")
	return ""
