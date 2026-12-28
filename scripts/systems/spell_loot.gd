## Milestone 1: rare and utility spell pages from exploration (data/cards.json "explore_loot").
## Sources: cave / deep chests, the POI cabin, vault and shrine, fishing, and the Embercantor.
class_name SpellLoot
extends RefCounted

static func data() -> Dictionary:
	return GameData.explore_loot

static func source(src: String) -> Dictionary:
	return (data().get("sources", {}) as Dictionary).get(src, {})

static func pool(kind: String) -> Array:
	return (data().get(kind, []) as Array).filter(func(id: Variant) -> bool: return GameData.cards.has(String(id)))

static func chance(src: String, odds_key := "chance") -> float:
	var s := source(src)
	return float(s.get(odds_key, s.get("chance", 0.0)))

## Roll one page from `src`: "" when the roll misses. Prefers a page the hero doesn't know yet.
static func roll(src: String, rng: RandomNumberGenerator, ch: CharacterData = null, odds_key := "chance") -> String:
	var s := source(src)
	if s.is_empty() or rng.randf() >= chance(src, odds_key):
		return ""
	var util := rng.randf() < float(s.get("utility_share", 0.5))
	var first := pool("utility" if util else "rare")
	var second := pool("rare" if util else "utility")
	if bool(s.get("rare_only", false)):   # the Lodekeeper: always a rare page
		first = pool("rare")
		second = []
	for pl: Array in [first, second]:
		var fresh := pl.filter(func(id: Variant) -> bool: return ch == null or not ch.collection.has(String(id)))
		if not fresh.is_empty():
			return String(fresh[rng.randi_range(0, fresh.size() - 1)])
	var any := first if not first.is_empty() else second
	return String(any[rng.randi_range(0, any.size() - 1)]) if not any.is_empty() else ""

## A seeded roll for a fixed place in a world (chests, shrines), so the same world always hides the same page.
static func roll_at(src: String, w: World, c: Vector2i, ch: CharacterData = null) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = w.gen.settings.stream_seed("spell_loot_" + src) + c.x * 7919 + c.y * 104729
	return roll(src, rng, ch)

## Give the page. A page already known adds another copy to the collection (deckbuilding has no copy limit).
static func grant(main: Node, id: String) -> String:
	if id == "" or main == null:
		return ""
	if Unlocks.knows(main, id):
		(main.player as Player).character.grant_card(id, 1)
		return "collection"
	return Unlocks.grant_card(main, id)

static func page_name(id: String) -> String:
	return "%s page" % String(GameData.cards.get(id, {}).get("name", id))

static func fishing_key(used_bait: bool, lode: bool) -> String:
	return "lode_chance" if lode else ("bait_chance" if used_bait else "chance")

## Fishing: a bonus page that can come up with a catch (the catch tables themselves are unchanged).
static func fishing_page(p: Player, rng: RandomNumberGenerator) -> String:
	var main: Node = p.get_tree().get_first_node_in_group("main") if p.is_inside_tree() else null
	if main == null or p.character == null:
		return ""
	var n := int(p.get_meta("fish_page_n", 0)) + 1   # the catch rng repeats per cell and day; the bonus roll moves on
	p.set_meta("fish_page_n", n)
	var prng := RandomNumberGenerator.new()
	prng.seed = rng.randi() + n * 7919
	var id := roll("fishing", prng, p.character, fishing_key(bool(p.fish_used_bait), bool(p.get_meta("fish_lode", false))))
	if id != "" and grant(main, id) != "":
		return id
	return ""
