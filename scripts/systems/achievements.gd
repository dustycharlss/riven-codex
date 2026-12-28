## Achievements and the Bestiary (batch 8 step d). Both live on the character (they travel between worlds) and save with it:
##   CharacterData.achievements  id -> true
##   CharacterData.ach_stats     counter -> int (kills, parries, crafts, ...)
##   CharacterData.bestiary      kind -> {"seen": 1, "kills": n}
## data/achievements.json (40 of them), data/bestiary.json (lore + spawn areas; drops come from data/enemies.json).
## Counters come from a few one-line hooks (kills, crafts, harvests, cooks, catches, quests, trades) and a 0.5 s poll that also
## syncs the player's session stats, notices foes on screen (a sighting), and checks the rest. No per-frame cost.
class_name Achievements
extends RefCounted

const DATA := "res://data/achievements.json"
const BEST := "res://data/bestiary.json"
## Display order of the Bestiary pages: the surface first, then each biome, then the three bosses.
const ORDER := ["cinderhide", "pitchurn", "keywarden", "glasschoir", "rillskulk", "rimegnat", "galescour", "fenling", "reedskulk", "brumemite", "rootwarden", "embercantor", "rimelock", "veilwick", "lodekeeper"]
const SYNC := {"parries": "parries", "dodges": "dodges", "casts": "casts", "blocks_mined": "blocks_mined", "blocks_placed": "blocks_placed"}
const SEE_X := 300.0
const SEE_Y := 170.0
static var _a: Array = []
static var _b: Dictionary = {}

static func list() -> Array:
	if _a.is_empty():
		var t := FileAccess.get_file_as_string(DATA)
		var v: Variant = JSON.parse_string(t) if t != "" else {}
		if v is Dictionary and (v as Dictionary).get("list") is Array:
			_a = (v as Dictionary).list
	return _a

static func lore() -> Dictionary:
	if _b.is_empty():
		var t := FileAccess.get_file_as_string(BEST)
		var v: Variant = JSON.parse_string(t) if t != "" else {}
		if v is Dictionary and (v as Dictionary).get("entries") is Dictionary:
			_b = (v as Dictionary).entries
	return _b

static func kinds() -> Array:
	return ORDER

static func kind_name(kind: String) -> String:
	return String(GameData.enemies.get(kind, {}).get("name", kind))

## "Ash coin 2-5, Ember ore 0-1" from the foe's drop table.
static func drops_line(kind: String) -> String:
	var d: Dictionary = GameData.enemies.get(kind, {}).get("drops", {})
	var bits: Array = []
	for item: String in d.keys():
		var r: Array = d[item]
		bits.append("%s %s" % [Gulth.label(item), str(int(r[0])) if int(r[0]) == int(r[1]) else "%d-%d" % [int(r[0]), int(r[1])]])
	return ", ".join(bits)

# --- character access -----------------------------------------------------------------------------------------------
static func _main_of(n: Node) -> Node:
	return n.get_tree().get_first_node_in_group("main") if n and n.is_inside_tree() else null

static func char_of(main: Node) -> CharacterData:
	return main.player.character if main and main.get("player") and main.player and main.player.get("character") else null

## One counter up by n. `n` may be a Node (finds main) or the main node itself.
static func bump(from: Node, key: String, n := 1) -> void:
	var main: Node = from if from and from.is_in_group("main") else _main_of(from)
	var ch := char_of(main)
	if ch == null:
		return
	ch.ach_stats[key] = int(ch.ach_stats.get(key, 0)) + n

static func on_kill(from: Node, kind: String) -> void:
	var main := _main_of(from)
	var ch := char_of(main)
	if ch == null:
		return
	ch.ach_stats["kills"] = int(ch.ach_stats.get("kills", 0)) + 1
	var row := bestiary_row(ch, kind)
	row["seen"] = 1
	row["kills"] = int(row.get("kills", 0)) + 1

static func bestiary_row(ch: CharacterData, kind: String) -> Dictionary:
	if not ch.bestiary.has(kind):
		ch.bestiary[kind] = {"seen": 0, "kills": 0}
	return ch.bestiary[kind]

static func seen(ch: CharacterData, kind: String) -> bool:
	return ch != null and int((ch.bestiary.get(kind, {}) as Dictionary).get("seen", 0)) > 0

static func kills_of(ch: CharacterData, kind: String) -> int:
	return int((ch.bestiary.get(kind, {}) as Dictionary).get("kills", 0)) if ch != null else 0

static func seen_count(ch: CharacterData) -> int:
	var n := 0
	for k: String in ORDER:
		if seen(ch, k):
			n += 1
	return n

static func slain_count(ch: CharacterData) -> int:
	var n := 0
	for k: String in ORDER:
		if kills_of(ch, k) > 0:
			n += 1
	return n

# --- achievements -------------------------------------------------------------------------------------------------
static func earned(ch: CharacterData, id: String) -> bool:
	return ch != null and bool(ch.achievements.get(id, false))

static func earned_count(ch: CharacterData) -> int:
	var n := 0
	for a: Dictionary in list():
		if earned(ch, String(a.id)):
			n += 1
	return n

## [current, goal] for one achievement (current is clamped to the goal).
static func progress(ch: CharacterData, main: Node, a: Dictionary) -> Vector2i:
	var n := int(a.get("n", 1))
	var cur := 0
	match String(a.kind):
		"stat":
			cur = int(ch.ach_stats.get(String(a.key), 0))
		"boss":
			cur = 1 if ch.bosses_beaten.has(String(a.key)) else 0
		"bosses":
			cur = ch.bosses_beaten.size()
		"slain_all":
			var ks: PackedStringArray = String(a.key).split(",")
			n = ks.size()
			for k: String in ks:
				if kills_of(ch, k) > 0:
					cur += 1
		"seen":
			n = ORDER.size() if n >= 99 else n
			cur = seen_count(ch)
		"slain":
			n = ORDER.size() if n >= 99 else n
			cur = slain_count(ch)
		"recipes":
			cur = ch.gear_recipes.size()
		"worn":
			for s: String in ch.gear.keys():
				if String(ch.gear[s]) != "":
					cur += 1
		"homes":
			cur = main.world.trader_homes.size() if main and main.get("world") and main.world else 0
		"biomes":
			var u := {}
			for w: String in ch.visited_biomes.keys():
				for b: Variant in ch.visited_biomes[w]:
					u[int(b)] = true
			cur = u.size()
		"playtime":
			cur = int(ch.playtime_s)
		"companion":
			cur = 1 if ch.companion_id != "" else 0
		"mount":
			cur = 1 if ch.mounted_id != "" else 0
	return Vector2i(mini(cur, n), n)

## Short counter text for a row: "12 / 25", or "Done".
static func progress_text(ch: CharacterData, main: Node, a: Dictionary) -> String:
	if earned(ch, String(a.id)):
		return "Done"
	var p := progress(ch, main, a)
	if String(a.kind) == "playtime":
		return "%d / %d min" % [p.x / 60, p.y / 60]
	return "%d / %d" % [p.x, p.y]

## Every 0.5 s from Main: sync the session counters, note foes on screen, award what is now met. Returns the new ids.
static func poll(main: Node) -> Array:
	var ch := char_of(main)
	if ch == null:
		return []
	var p: Player = main.player
	var last: Dictionary = p.get_meta("ach_sync", {})
	for k: String in SYNC.keys():
		var now := int(p.stats.get(SYNC[k], 0))
		var d := now - int(last.get(k, 0))
		if d > 0:
			ch.ach_stats[k] = int(ch.ach_stats.get(k, 0)) + d
		last[k] = now
	p.set_meta("ach_sync", last)
	for e: Node in main.get_tree().get_nodes_in_group("enemies"):
		if not (e is Enemy):
			continue
		var kind := String((e as Enemy).kind)
		if not ORDER.has(kind) or seen(ch, kind):
			continue
		var off: Vector2 = (e as Enemy).global_position - p.global_position
		if absf(off.x) <= SEE_X and absf(off.y) <= SEE_Y:
			bestiary_row(ch, kind)["seen"] = 1
			_toast(main, "Bestiary: " + kind_name(kind))
	var out: Array = []
	for a: Dictionary in list():
		var id := String(a.id)
		if earned(ch, id):
			continue
		var pr := progress(ch, main, a)
		if pr.x >= pr.y:
			ch.achievements[id] = true
			out.append(id)
			_toast(main, "Achievement: " + String(a.name))
	return out

static func _toast(main: Node, text: String) -> void:
	if main and main.get("ach_toast") and main.ach_toast:
		main.ach_toast.push(text)
