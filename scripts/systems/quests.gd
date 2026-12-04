## Townsfolk quests and the daily catch (docs/design/QUESTS.md). State lives on World.quest_state (save key "quests").
## Each giver has one active quest at a time and cycles its list in order; every quest repeats. Original names.
class_name Quests
extends RefCounted

const DATA := "res://data/quests.json"
const GIVERS := ["peddler", "salvewright", "versebroker", "wortstill", "latchwright"]
static var _cache: Dictionary = {}

static func data() -> Dictionary:
	if _cache.is_empty():
		var t := FileAccess.get_file_as_string(DATA)
		var v: Variant = JSON.parse_string(t) if t != "" else {}
		_cache = v if typeof(v) == TYPE_DICTIONARY else {}
	return _cache

static func list_for(giver: String) -> Array:
	return data().get("givers", {}).get(giver, [])

## The giver's row in the save: {idx, count, base, done}.
static func row(w: World, giver: String) -> Dictionary:
	if not w.quest_state.has(giver):
		w.quest_state[giver] = {"idx": 0, "count": 0, "base": -1, "done": 0}
	return w.quest_state[giver]

static func current(w: World, giver: String) -> Dictionary:
	var l := list_for(giver)
	if l.is_empty():
		return {}
	return l[int(row(w, giver).idx) % l.size()]

## Peddler is always at camp; the others count once they have a home in town.
static func present(w: World, giver: String) -> bool:
	return giver == "peddler" or w.trader_homes.has(giver)

static func room_count(w: World) -> int:
	var n := 0
	for r: Dictionary in FurnitureSets.listed_rooms(w, Vector2i(-1, -1)):
		if bool(r.get("ok", false)) or bool(r.get("pending", false)):
			n += 1
	return n

static func progress(w: World, giver: String, inv: Dictionary) -> int:
	var q := current(w, giver)
	var r := row(w, giver)
	match String(q.get("kind", "")):
		"bring":
			return int(inv.get(String(q.target), 0))
		"build":
			if int(r.base) < 0:
				r.base = room_count(w)
			return maxi(room_count(w) - int(r.base), 0)
		_:
			return int(r.count)

static func is_ready(w: World, giver: String, inv: Dictionary) -> bool:
	var q := current(w, giver)
	return not q.is_empty() and present(w, giver) and progress(w, giver, inv) >= int(q.get("n", 1))

static func note_kill(w: World, kind: String) -> void:
	_note(w, "beat", kind)

static func note_mined(w: World, item: String) -> void:
	_note(w, "mine", item)

static func _note(w: World, kind: String, target: String) -> void:
	if w == null:
		return
	for g: String in GIVERS:
		var q := current(w, g)
		if String(q.get("kind", "")) == kind and String(q.get("target", "")) == target:
			var r := row(w, g)
			r.count = mini(int(r.count) + 1, int(q.get("n", 1)))

static func _pay(inv: Dictionary, q: Dictionary) -> String:
	var bits: Array = []
	var coin := int(q.get("coin", 0))
	if coin > 0:
		inv["ash_coin"] = int(inv.get("ash_coin", 0)) + coin
		bits.append("%d ash coin" % coin)
	var it := String(q.get("item", ""))
	if it != "":
		var n := int(q.get("item_n", 1))
		inv[it] = int(inv.get(it, 0)) + n
		bits.append(("%d %s" % [n, item_name(it)]) if n > 1 else item_name(it))
	return ", ".join(bits)

## Hand in the giver's quest. Returns the reward line, or "" when it isn't ready.
static func turn_in(w: World, giver: String, inv: Dictionary) -> String:
	if not is_ready(w, giver, inv):
		return ""
	var q := current(w, giver)
	if String(q.kind) == "bring":
		var t := String(q.target)
		inv[t] = int(inv[t]) - int(q.n)
		if int(inv[t]) <= 0:
			inv.erase(t)
	var paid := _pay(inv, q)
	var r := row(w, giver)
	r.idx = int(r.idx) + 1
	r.count = 0
	r.base = -1
	r.done = int(r.done) + 1
	return paid

## Daily catch: one fish id per world day, the same for everyone on that day.
static func daily_fish(w: World) -> String:
	var l: Array = data().get("daily", {}).get("fish", [])
	if l.is_empty():
		return ""
	return String(l[posmod(int(w.day_index) + int(w.gen.seed_value if w.gen else 0), l.size())])

static func daily_done(w: World) -> bool:
	return int(w.quest_state.get("daily_day", -1)) == int(w.day_index)

static func daily_ready(w: World, inv: Dictionary) -> bool:
	return not daily_done(w) and int(inv.get(daily_fish(w), 0)) >= int(data().get("daily", {}).get("n", 1))

static func daily_turn_in(w: World, inv: Dictionary) -> String:
	if not daily_ready(w, inv):
		return ""
	var d: Dictionary = data().get("daily", {})
	var f := daily_fish(w)
	inv[f] = int(inv[f]) - int(d.get("n", 1))
	if int(inv[f]) <= 0:
		inv.erase(f)
	w.quest_state["daily_day"] = int(w.day_index)
	w.quest_state["daily_done"] = int(w.quest_state.get("daily_done", 0)) + 1
	return _pay(inv, d)

static func item_name(id: String) -> String:
	if id == "room":
		return "room"
	if id == "ash_coin":
		return "ash coin"
	if BaseBuild.is_item(id):
		return BaseBuild.name_of(id)
	if Companions.is_item(id):
		return Companions.name_of(id)
	if Fishing.is_item(id):
		return Fishing.name_of(id)
	if GameData.enemies.has(id):
		return String(GameData.enemies[id].get("name", id))
	return id.replace("_", " ").capitalize()

static func goal_line(w: World, giver: String, inv: Dictionary) -> String:
	var q := current(w, giver)
	if q.is_empty():
		return ""
	var n := int(q.get("n", 1))
	var verb: String = {"bring": "Bring", "mine": "Mine", "beat": "Beat", "build": "Build"}.get(String(q.kind), "Do")
	var what := item_name(String(q.target))
	return "%s %d %s (%d/%d)" % [verb, n, what, mini(progress(w, giver, inv), n), n]

static func reward_line(q: Dictionary) -> String:
	var bits: Array = ["%d coin" % int(q.get("coin", 0))]
	if String(q.get("item", "")) != "":
		var n := int(q.get("item_n", 1))
		bits.append(("%d %s" % [n, item_name(String(q.item))]) if n > 1 else item_name(String(q.item)))
	return " + ".join(bits)
