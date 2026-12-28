## Crafting bench recipes (SLICE_GAPS §6, data/slice.json bench_recipes). Defences and house pieces become a
## placeable kit in the pack (item id = recipe id; place with G, cycle with H). Card pages are once per character
## and go through Unlocks (collection + deck under 100). Materials are live drop ids + ash_coin for pages.
class_name Bench
extends RefCounted

static func recipes() -> Array:
	return GameData.slice.get("bench_recipes", [])

static func recipe(id: String) -> Dictionary:
	for r: Dictionary in recipes():
		if r.id == id:
			return r
	return {}

static func name_of(id: String) -> String:
	var r := recipe(id)
	if r.has("unlocks"):
		return "%s (%s)" % [id.capitalize(), String(GameData.cards.get(String(r.unlocks), {}).get("name", r.unlocks))]
	if r.has("name"):
		return String(r.name)
	return id.capitalize()

static func cost_text(r: Dictionary) -> String:
	var parts: Array = []
	for k: String in (r.get("craft", {}) as Dictionary).keys():
		parts.append("%d %s" % [int(r.craft[k]), Gulth.label(k)])
	var y := yield_of(String(r.get("id", "")))
	return ", ".join(parts) + (" → %d" % y if y > 1 else "")

## Items one craft makes (torch 3, back walls 4; default 1).
static func yield_of(id: String) -> int:
	return maxi(int(recipe(id).get("yield", 1)), 1)

## Hand recipes need no bench (C / pause "Craft"): torch, wood back wall.
static func station(id: String) -> String:
	var r := recipe(id)
	if bool(r.get("hand", false)):
		return "hand"
	return String(r.get("station", "bench"))

static func is_hand(id: String) -> bool:
	return bool(recipe(id).get("hand", false))

static func hand_recipes() -> Array:
	return recipes().filter(func(r: Dictionary) -> bool: return bool(r.get("hand", false)))

## "" if craftable `qty` times, else why not.
static func why_not(main: Node, id: String, qty := 1) -> String:
	var r := recipe(id)
	if r.is_empty():
		return "Unknown recipe"
	if main.raids and main.raids.state == "active":
		return "Not during a raid"
	if bool(r.get("once_per_character", false)) and Unlocks.knows(main, String(r.unlocks)):
		return "Known"
	var boss := String(r.get("requires_boss", ""))
	if boss != "" and not BossSummons.beaten(main.player.character, boss):
		return "Needs %s beaten" % Achievements.kind_name(boss)
	var inv: Dictionary = main.player.inventory
	for k: String in (r.get("craft", {}) as Dictionary).keys():
		if int(inv.get(k, 0)) < int(r.craft[k]) * qty:
			return "Need %d %s" % [int(r.craft[k]) * qty, Gulth.label(k)]
	return ""

static func craft(main: Node, id: String, qty := 1) -> String:
	var r := recipe(id)
	if r.has("unlocks"):
		qty = 1
	var why := why_not(main, id, qty)
	if why != "":
		if Sfx.play("craft_fail") < 0:
			Sfx.play("ui_click")
		return why
	var inv: Dictionary = main.player.inventory
	for k: String in (r.craft as Dictionary).keys():
		inv[k] = int(inv[k]) - int(r.craft[k]) * qty
		if int(inv[k]) <= 0:
			inv.erase(k)
	if r.has("unlocks"):
		Unlocks.grant_card(main, String(r.unlocks))
	else:
		main.player.add_item(id, qty * yield_of(id))
	Achievements.bump(main, "crafts")
	if Sfx.play("craft_succeed") < 0:
		Sfx.play("ui_click")   # Beans' craft_succeed pending
	return ""
