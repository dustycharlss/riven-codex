## Town NPC roster (Terraria batch 2 STEP 3). The Ashpack Peddler is the camp trader;
## three more original-named townsfolk move into queued rooms when their conditions
## are met. Happiness is a small neighbour price bonus only (no unhappy penalty),
## so a lone Peddler keeps the existing base / 3x prices.
class_name TownNpcs
extends RefCounted

const MEND := "mend_wounds"
const HAPPY_BUY := 0.9
const HAPPY_SELL := 1.1
const NEIGHBOUR_TILES := 40
const TOWN_ORDER := ["salvewright", "versebroker", "wortstill", "latchwright", "delver"]

const ROSTER := {
	"peddler": {
		"name": "Ashpack Peddler",
		"short": "Peddler",
		"art": "trader",
		"camp": true,
		"likes": "any",
	},
	"salvewright": {
		"name": "Salvewright",
		"short": "Salvewright",
		"art": "salvewright",
		"need": "needed_mend",
		"likes": "peddler",
		"arrive": "The Salvewright would take a vacant room at dawn.",
		"moved": "The Salvewright moved into your room.",
		"left": "The Salvewright left (the room broke).",
	},
	"versebroker": {
		"name": "Versebroker",
		"short": "Versebroker",
		"art": "versebroker",
		"need": "heard_nave",
		"likes": "wortstill",
		"arrive": "The Versebroker would take a vacant room at dawn.",
		"moved": "The Versebroker moved into your room.",
		"left": "The Versebroker left (the room broke).",
	},
	"wortstill": {
		"name": "Wortstill",
		"short": "Wortstill",
		"art": "wortstill",
		"need": "held_ember",
		"likes": "versebroker",
		"arrive": "The Wortstill would take a vacant room at dawn.",
		"moved": "The Wortstill moved into your room.",
		"left": "The Wortstill left (the room broke).",
	},
	"latchwright": {
		"name": "Latchwright",
		"short": "Latchwright",
		"art": "latchwright",
		"need": "latchwright_freed",
		"likes": "peddler",
		"arrive": "The Latchwright would take a vacant room at dawn.",
		"moved": "The Latchwright moved into your room.",
		"left": "The Latchwright left (the room broke).",
	},
	"delver": {   # Milestone 1: freed from the underground townsfolk chamber (Pois). Placeholder look: the Wortstill's strips, tinted.
		"name": "Delver",
		"short": "Delver",
		"art": "wortstill",
		"tint": Color(0.86, 0.78, 0.66),
		"need": "delver_rescued",
		"likes": "latchwright",
		"arrive": "The Delver would take a vacant room at dawn.",
		"moved": "The Delver moved into your room.",
		"left": "The Delver left (the room broke).",
	},
}

static func def(kind: String) -> Dictionary:
	return ROSTER[kind] if ROSTER.has(kind) else ROSTER.peddler

static func kind_of(key: String) -> String:
	return key if ROSTER.has(key) else "peddler"

static func is_town_key(key: String) -> bool:
	return ROSTER.has(key) and not bool(ROSTER[key].get("camp", false))

static func full_name(key: String) -> String:
	return String(def(kind_of(key)).name)

static func short_name(key: String) -> String:
	return String(def(kind_of(key)).short)

static func plaque(key: String) -> String:
	return "%s's room" % short_name(key)

static func art_kind(key: String) -> String:
	return String(def(kind_of(key)).get("art", "trader"))

## Placeholder tint for a townsfolk without their own strips yet (white = none).
static func tint_of(key: String) -> Color:
	return def(kind_of(key)).get("tint", Color.WHITE)

static func flag(ch: CharacterData, k: String) -> bool:
	return ch != null and bool(ch.play_stats.get(k, false))

static func set_flag(main: Node, k: String) -> void:
	if main == null or main.player == null or main.player.character == null:
		return
	var ch: CharacterData = main.player.character
	if bool(ch.play_stats.get(k, false)):
		return
	ch.play_stats[k] = true
	for kind: String in TOWN_ORDER:
		if String(ROSTER[kind].get("need", "")) != k:
			continue
		var msg := String(ROSTER[kind].get("arrive", ""))
		if msg == "":
			break
		if main.hud and main.hud.has_method("quiet"):
			main.hud.quiet(msg)
		elif main.has_method("spawn_float"):
			main.spawn_float(msg, Color("#f6d8a2"), main.player.global_position + Vector2(0, -40))
		break

static func unlocked(main: Node, kind: String) -> bool:
	var d := def(kind)
	if bool(d.get("camp", false)):
		return true
	var need := String(d.get("need", ""))
	if need == "delver_rescued":
		return main != null and main.world != null and Pois.rescued(main.world)
	if need == "latchwright_freed":
		return main != null and main.world != null and bool(main.world.latchwright_freed)
	if need == "" or main == null or main.player == null:
		return need == ""
	return flag(main.player.character, need)

static func poll(main: Node) -> void:
	if main == null or main.player == null or main.world == null or main.world.gen == null:
		return
	var p: Player = main.player
	if p.character == null:
		return
	if p.max_hp > 0.0 and p.hp <= p.max_hp * 0.5:
		set_flag(main, "needed_mend")
	if int(p.inventory.get("ember_ore", 0)) > 0:
		set_flag(main, "held_ember")
	var nv: Dictionary = main.world.gen.find_structure("nave")
	if not nv.is_empty():
		var door: Vector2i = nv.door
		var pc := World.to_cell(p.global_position)
		if absi(pc.x - door.x) + absi(pc.y - door.y) <= 16:
			set_flag(main, "heard_nave")

static func stand_of(w: World, key: String) -> Vector2i:
	var hc: Array = w.trader_homes.get(key, [])
	if hc.size() < 2:
		return Vector2i(-9999, -9999)
	return Vector2i(int(hc[0]), int(hc[1]))

static func happy(w: World, key: String) -> bool:
	if w == null or not w.trader_homes.has(key):
		return false
	var likes := String(def(kind_of(key)).get("likes", ""))
	var here := stand_of(w, key)
	for other: String in w.trader_homes.keys():
		if other == key:
			continue
		var there := stand_of(w, other)
		if absi(here.x - there.x) > NEIGHBOUR_TILES or absi(here.y - there.y) > NEIGHBOUR_TILES:
			continue
		var okind := kind_of(other)
		if likes == "any":
			return true
		if okind == likes or other == likes:
			return true
		if likes == "peddler" and not is_town_key(other):
			return true
	return false

static func eased_buy(base: int, is_happy: bool, is_comfort := false) -> int:
	if base < 0:
		return base
	var m := 1.0
	if is_happy and is_comfort:
		m = FurnitureSets.BOTH_BUY
	elif is_happy:
		m = HAPPY_BUY
	elif is_comfort:
		m = FurnitureSets.COMFORT_BUY
	else:
		return base
	return maxi(1, int(round(float(base) * m)))

static func eased_sell(base: int, is_happy: bool, is_comfort := false) -> int:
	if base < 0:
		return base
	var m := 1.0
	if is_happy and is_comfort:
		m = FurnitureSets.BOTH_SELL
	elif is_happy:
		m = HAPPY_SELL
	elif is_comfort:
		m = FurnitureSets.COMFORT_SELL
	else:
		return base
	return maxi(base, int(round(float(base) * m)))

static func mend_cost(p: Player, is_happy: bool) -> int:
	if p == null:
		return 2
	var miss := maxf(p.max_hp - p.hp, 0.0)
	var base := maxi(2, ceili(miss / 5.0))
	return eased_buy(base, is_happy)

static func will_buy(kind: String, item: String) -> bool:
	var k := kind_of(kind)
	if k == "peddler":
		return true
	if k == "wortstill":
		return item in ["ember_ore", "ember_resin", "rime_shard", "ice"]
	if k == "delver":
		return item in ["stone", "cutstone", "ember_ore", "ice"]
	if k == "latchwright":
		return item in ["ember_bar", "ember_ore", "wood", "cutstone"]
	return false

static func roll_stock(kind: String, _tier: int, rng: RandomNumberGenerator, character: CharacterData) -> Dictionary:
	var k := kind_of(kind)
	var out := {}
	if k == "salvewright":
		out[MEND] = 1
		out["torch"] = rng.randi_range(8, 16)
		out["candle"] = rng.randi_range(2, 6)
		return out
	if k == "wortstill":
		out["ember_ore"] = rng.randi_range(1, 2)
		out["ember_resin"] = rng.randi_range(1, 3)
		out["rime_shard"] = rng.randi_range(1, 3)
		out["ice"] = rng.randi_range(4, 8)
		out["candle"] = rng.randi_range(2, 4)
		return out
	if k == "delver":
		out["torch"] = rng.randi_range(10, 20)
		out["cutstone"] = rng.randi_range(6, 12)
		out["ember_ore"] = rng.randi_range(1, 3)
		return out
	if k == "latchwright":
		out["ember_bar"] = rng.randi_range(1, 3)
		out["tinker_anvil"] = 1
		out["recipe_ironbark_pick_charm"] = 1
		out["recipe_deepreach_gloves"] = 1
		return out
	return out

static func next_eligible(main: Node, w: World, traders: Array) -> String:
	var taken := {}
	for t: TraderNPC in traders:
		taken[t.camp_key] = true
		taken[kind_of(t.camp_key)] = true
	for k: String in w.trader_homes.keys():
		taken[k] = true
		taken[kind_of(k)] = true
	for k: String in TOWN_ORDER:
		if taken.has(k):
			continue
		if unlocked(main, k):
			return k
	return ""

static func spawn(main: Node, kind: String, stand: Vector2i) -> TraderNPC:
	var t := TraderNPC.new()
	t.kind = kind
	t.camp_key = kind
	t.is_town = true
	t.tier = main.world.gen.settings.tier
	var px := Vector2((stand.x + 0.5) * World.TILE, (stand.y + 1) * World.TILE)
	t.position = px
	t.home = px
	t.camp_pos = Vector2.INF
	main.add_child(t)
	return t

static func spawn_housed(main: Node) -> void:
	if main == null or main.world == null:
		return
	var w: World = main.world
	var have := {}
	for t: Node in main.get_tree().get_nodes_in_group("traders"):
		if t is TraderNPC:
			have[(t as TraderNPC).camp_key] = true
	for k: String in w.trader_homes.keys():
		if is_town_key(k) and not have.has(k):
			var hc: Array = w.trader_homes[k]
			spawn(main, k, Vector2i(int(hc[0]), int(hc[1])))

static func leave_message(key: String) -> String:
	var d := def(kind_of(key))
	var m := String(d.get("left", ""))
	return m if m != "" else "The %s left (the room broke)." % full_name(key)

static func moved_message(key: String, starter := false) -> String:
	if not is_town_key(key):
		return "The Ashpack Peddler moved into your house." if starter else "The Ashpack Peddler moved into your room."
	return String(def(key).get("moved", "The %s moved into your room." % full_name(key)))
