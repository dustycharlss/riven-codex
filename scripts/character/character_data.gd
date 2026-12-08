## A persistent character (Terraria-style split): identity, appearance (string variant ids),
## origin, per-character difficulty, card collection + deck, inventory, house binding.
## Travels between worlds; never stores world tiles. Schema: docs/design/CHARACTER_CREATOR.md §7.2.
class_name CharacterData
extends Resource

const SAVE_VERSION := 1
const SLOTS := ["body", "head", "face", "eyes", "hair", "facial_hair", "top", "bottom", "boots", "cape", "accent"]
const PALETTES := ["skin", "hair", "iris", "cloth_top", "cloth_bottom", "boots", "cape", "accent"]

@export var id := ""                 # UUID v4; save filename key
@export var created_at := ""
@export var updated_at := ""
@export var char_name := "Wanderer"
@export var pronouns := {"id": "they", "subject": "they", "object": "them", "possessive": "their", "possessive_pronoun": "theirs", "reflexive": "themself"}
@export var voice := "reed"
@export var origin := "emberborn"
@export var difficulty := "standard"  # standard | hard | relentless (player-side; world tier is separate)
@export var appearance := {}          # slot -> variant id (String), "palette" -> {group: swatch id}
@export var modifiers := {}           # origin stat leans (max_hp, spell_damage, run_speed, ...)
@export var deck: Array = []          # ordered card ids, 1..100 (free deckbuilding)
@export var collection := {}          # card id -> owned count (includes copies in the deck)
@export var inventory := {}
@export var selected_item := "dirt"
@export var pack_slots: Array = []   # Pack layout (40 slots) of `inventory`; old saves migrate in order
@export var hot_sel := 0
@export var play_stats := {}
var house = null              # {"world_id": uuid, "cell": {"x":, "y":}} or null
var last_world_id = null
var spawn = null
@export var playtime_s := 0.0
@export var worlds_visited: Array = []
## Gear (data/gear.json): slot -> gear id ("" = empty), learned Peddler recipes, bosses this character has beaten.
## Old saves have none of these keys and load with every slot empty (Gear.empty()).
@export var gear := {}
@export var gear_mods := {}   # slot -> {affix: id} for reforged worn pieces
@export var well_fed := {}    # {id, t, dur, fx}: one cooked-food slot, separate from StatusSet
@export var can_charges := 8  # Rillcan uses remaining (refills at water)
@export var gear_recipes: Array = []
@export var bosses_beaten: Array = []
@export var visited_biomes: Dictionary = {}   # world_id -> [WorldGen.Biome ints] (Pathfinder Compass "nearest unexplored")
@export var pet_cosmetic := ""   # quest-reward pet cosmetic id, or empty
@export var companion_id := ""   # active cosmetic pet id, or empty (old saves)
@export var mounted_id := ""     # active mount id, or empty (old saves)
## Achievements and the Bestiary (batch 8 d, Achievements): id -> true, counter -> int, kind -> {seen, kills}. Old saves load empty.
@export var achievements := {}
@export var ach_stats := {}
@export var bestiary := {}

func _init() -> void:
	id = new_uuid()
	created_at = Time.get_datetime_string_from_system(true) + "Z"
	updated_at = created_at
	appearance = default_appearance()
	gear = Gear.empty()
	gear_mods = {}

static func new_uuid() -> String:
	var b := PackedByteArray()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 16:
		b.append(rng.randi() & 0xff)
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	var h := b.hex_encode()
	return "%s-%s-%s-%s-%s" % [h.substr(0, 8), h.substr(8, 4), h.substr(12, 4), h.substr(16, 4), h.substr(20, 12)]

static func default_appearance() -> Dictionary:
	var d: Dictionary = HeroLayers.opts().get("defaults", {}).get("appearance", {})
	if d.is_empty():
		d = {"body": "standard", "head": "oval", "face": "soft", "eyes": "almond", "hair": "windswept", "facial_hair": "none",
			"top": "adept_coat", "bottom": "trail_wrap", "boots": "buckle_boots", "cape": "page_cloak", "accent": "none",
			"palette": {"skin": "warm_beige", "hair": "ink", "iris": "storm", "cloth_top": "page", "cloth_bottom": "trail", "boots": "umber", "cape": "page", "accent": "gold"}}
	return d.duplicate(true)

static func from_origin(origin_id: String, p_name := "Wanderer") -> CharacterData:
	var c := CharacterData.new()
	c.char_name = p_name
	c.set_origin(origin_id, true)
	return c

## Resets deck/collection/kit (and optionally the origin outfit) to the origin's starting set.
func set_origin(origin_id: String, apply_outfit := true) -> void:
	var o: Dictionary = GameData.origins.get(origin_id, GameData.origins.values()[0])
	origin = origin_id if GameData.origins.has(origin_id) else String(GameData.origins.keys()[0])
	deck = (o.get("deck", GameData.starter_deck) as Array).duplicate()
	collection = {}
	for cid in deck:
		collection[cid] = int(collection.get(cid, 0)) + 1
	for cid in o.get("collection", []):
		collection[cid] = int(collection.get(cid, 0)) + 1
	inventory = (HeroLayers.opts().get("starting_inventory", {}) as Dictionary).duplicate()
	for k in (o.get("items", {}) as Dictionary).keys():
		inventory[k] = int(inventory.get(k, 0)) + int(o.items[k])
	modifiers = (o.get("modifiers", {}) as Dictionary).duplicate()
	if apply_outfit:
		var fit: Dictionary = o.get("outfit", {})
		for k in fit.keys():
			if k == "palette":
				for g in fit.palette.keys():
					appearance.palette[g] = fit.palette[g]
			else:
				appearance[k] = fit[k]

func max_hp() -> int:
	if modifiers.has("max_hp"):
		return int(modifiers.max_hp)
	var o: Dictionary = GameData.origins.get(origin, {})
	return int(o.get("stats", {}).get("max_hp", 100))

func mod(key: String, fallback := 0.0) -> float:
	return float(modifiers.get(key, fallback))

func difficulty_def() -> Dictionary:
	return GameData.difficulties.get(difficulty, GameData.difficulties.get("standard", {}))

func copies_in_deck(card_id: String) -> int:
	return deck.count(card_id)

## Add an owned card to the deck. Returns "" on success or a reason.
func add_to_deck(card_id: String) -> String:
	if copies_in_deck(card_id) >= int(collection.get(card_id, 0)):
		return "You don't own another %s" % card_id
	var next := deck.duplicate()
	next.append(card_id)
	var err := Deck.validate(next)
	if err == "":
		deck = next
	return err

func remove_from_deck(card_id: String) -> String:
	var i := deck.find(card_id)
	if i < 0:
		return "%s is not in the deck" % card_id
	var next := deck.duplicate()
	next.remove_at(i)
	var err := Deck.validate(next)
	if err == "":
		deck = next
	return err

func grant_card(card_id: String, n := 1) -> void:
	collection[card_id] = int(collection.get(card_id, 0)) + n

func bind_house(world_id: String, cell: Vector2i) -> void:
	house = {"world_id": world_id, "cell": {"x": cell.x, "y": cell.y}}

## Name rules (§4.1). Returns "" if valid, else a one-line reason.
static func name_error(n: String) -> String:
	var rules: Dictionary = HeroLayers.opts().get("name_rules", {})
	var t := n.strip_edges()
	if t.length() < int(rules.get("min_length", 1)):
		return "Name too short"
	if t.length() > int(rules.get("max_length", 20)):
		return "Name too long"
	if t != n:
		return "No leading or trailing spaces"
	if "  " in n:
		return "No double spaces"
	var re := RegEx.new()
	re.compile("^[\\p{L}\\p{M}\\p{N}](?:[\\p{L}\\p{M}\\p{N}'\\- ]*[\\p{L}\\p{M}\\p{N}])?$")
	if re.search(n) == null:
		return "Can't use that character"
	return ""

func to_dict() -> Dictionary:
	return {
		"save_version": SAVE_VERSION, "schema": 1, "id": id, "created_at": created_at, "updated_at": updated_at,
		"identity": {"name": char_name, "pronouns": pronouns, "voice": voice},
		"appearance": appearance, "origin": origin, "difficulty": difficulty, "modifiers": modifiers,
		"deck": deck, "collection": collection, "inventory": inventory, "selected_item": selected_item, "pack_slots": Pack.to_save(pack_slots), "hot_sel": hot_sel,
		"play_stats": play_stats, "house": house, "last_world_id": last_world_id, "spawn": spawn,
		"playtime_s": playtime_s, "worlds_visited": worlds_visited,
		"gear": gear, "gear_mods": gear_mods, "gear_recipes": gear_recipes, "bosses_beaten": bosses_beaten, "visited_biomes": visited_biomes,
		"companion_id": companion_id, "mounted_id": mounted_id, "pet_cosmetic": pet_cosmetic,
		"well_fed": well_fed.duplicate(true), "can_charges": can_charges,
		"achievements": achievements.duplicate(true), "ach_stats": ach_stats.duplicate(true), "bestiary": bestiary.duplicate(true),
	}

static func from_dict(d: Dictionary) -> CharacterData:
	var c := CharacterData.new()
	c.id = String(d.get("id", c.id))
	c.created_at = String(d.get("created_at", c.created_at))
	c.updated_at = String(d.get("updated_at", c.updated_at))
	var ident: Dictionary = d.get("identity", {})
	c.char_name = String(ident.get("name", d.get("name", "Wanderer")))
	if ident.has("pronouns"):
		c.pronouns = (ident.pronouns as Dictionary).duplicate()
	c.voice = String(ident.get("voice", "reed"))
	c.origin = String(d.get("origin", d.get("origin_id", "emberborn")))
	var diff := String(d.get("difficulty", "standard"))
	c.difficulty = diff if GameData.difficulties.has(diff) else "standard"
	# appearance: string variant ids (no int casts). Unknown/legacy ints fall back to defaults.
	var ap: Dictionary = d.get("appearance", {})
	for k in ap.keys():
		if k == "palette" and typeof(ap[k]) == TYPE_DICTIONARY:
			for g in ap[k].keys():
				c.appearance.palette[g] = String(ap[k][g])
		elif typeof(ap[k]) == TYPE_STRING and k in SLOTS:
			c.appearance[k] = ap[k]
	c.modifiers = (d.get("modifiers", {}) as Dictionary).duplicate()
	var raw_deck: Array = d.get("deck", [])
	c.deck = []
	for x in raw_deck:
		if GameData.cards.has(String(x)):
			c.deck.append(String(x))
		else:
			push_warning("CharacterData: dropped unknown card id '%s'" % x)
	if c.deck.is_empty():
		c.deck = (GameData.origins.get(c.origin, {}).get("deck", GameData.starter_deck) as Array).duplicate()
	if c.deck.size() > int(GameData.rule("deck_max", 100)):
		c.deck.resize(int(GameData.rule("deck_max", 100)))
	c.collection = {}
	var col: Dictionary = d.get("collection", {})
	for k in col.keys():
		c.collection[k] = int(col[k])
	for k in c.deck:
		c.collection[k] = maxi(int(c.collection.get(k, 0)), c.deck.count(k))
	c.inventory = {}
	var inv: Dictionary = d.get("inventory", {})
	for k in inv.keys():
		c.inventory[k] = maxi(int(inv[k]), 0)
	c.selected_item = String(d.get("selected_item", "dirt"))
	c.play_stats = d.get("play_stats", {})
	c.house = d.get("house", null)
	c.last_world_id = d.get("last_world_id", null)
	c.spawn = d.get("spawn", null)
	c.playtime_s = float(d.get("playtime_s", 0.0))
	c.worlds_visited = d.get("worlds_visited", [])
	# gear migration: unknown ids and bad slots are dropped (back to the pack if the id is real), a repeated trinket
	# keeps its first copy
	c.gear = Gear.empty()
	c.gear_mods = {}
	var g: Dictionary = d.get("gear", {}) if typeof(d.get("gear", {})) == TYPE_DICTIONARY else {}
	var seen := {}
	var parked: Array = []   # accessories that were saved in a trinket slot (pre-batch-7)
	for slot: String in Gear.SLOTS:
		var gid := String(g.get(slot, ""))
		if gid == "" or not Gear.is_gear(gid):
			continue
		if String(Gear.def(gid).slot) != Gear.slot_kind(slot) or seen.has(gid):
			if String(Gear.def(gid).slot) == "accessory" and Gear.slot_kind(slot) == "trinket" and not seen.has(gid):
				parked.append(gid)
				seen[gid] = true
				continue
			c.inventory[gid] = int(c.inventory.get(gid, 0)) + 1
			continue
		seen[gid] = true
		c.gear[slot] = gid
	for gid2: String in parked:
		var placed := false
		for i in range(1, Gear.accessory_slots(c) + 1):
			var aslot := "accessory_%d" % i
			if String(c.gear.get(aslot, "")) == "":
				c.gear[aslot] = gid2
				placed = true
				break
		if not placed:
			c.inventory[gid2] = int(c.inventory.get(gid2, 0)) + 1
	var raw_mods: Variant = d.get("gear_mods", {})
	if raw_mods is Dictionary:
		for mslot: String in raw_mods:
			if not Gear.SLOTS.has(mslot) or String(c.gear.get(mslot, "")) == "":
				continue
			var md: Variant = raw_mods[mslot]
			if md is Dictionary and Reforge.is_affix(String((md as Dictionary).get("affix", ""))):
				c.gear_mods[mslot] = {"affix": String((md as Dictionary).affix)}
	c.gear_recipes = []
	for r in d.get("gear_recipes", []):
		if Gear.is_gear(String(r)) and not c.gear_recipes.has(String(r)):
			c.gear_recipes.append(String(r))
	c.bosses_beaten = (d.get("bosses_beaten", []) as Array).duplicate()
	var vb: Variant = d.get("visited_biomes", {})
	if vb is Dictionary:
		for k in vb:
			if vb[k] is Array:
				c.visited_biomes[String(k)] = (vb[k] as Array).map(func(b): return int(b))
	c.pack_slots = Pack.from_save(d.get("pack_slots", []), c.inventory)   # old saves: the pack fills the grid in order
	c.hot_sel = clampi(int(d.get("hot_sel", 0)), 0, Pack.HOT - 1)
	c.pet_cosmetic = String(d.get("pet_cosmetic", ""))
	if not Companions.is_cosmetic(c.pet_cosmetic):
		c.pet_cosmetic = ""
	c.companion_id = String(d.get("companion_id", ""))
	if not Companions.is_pet(c.companion_id):
		c.companion_id = ""
	c.mounted_id = String(d.get("mounted_id", ""))
	if not Companions.is_mount(c.mounted_id):
		c.mounted_id = ""
	var wf: Variant = d.get("well_fed", {})
	c.well_fed = (wf as Dictionary).duplicate(true) if wf is Dictionary else {}
	c.can_charges = clampi(int(d.get("can_charges", 8)), 0, Farming.CAN_USES)
	var ac: Variant = d.get("achievements", {})
	if ac is Dictionary:
		for k: String in ac:
			if bool(ac[k]):
				c.achievements[k] = true
	var ast: Variant = d.get("ach_stats", {})
	if ast is Dictionary:
		for k: String in ast:
			c.ach_stats[k] = maxi(int(ast[k]), 0)
	var bs: Variant = d.get("bestiary", {})
	if bs is Dictionary:
		for k: String in bs:
			if bs[k] is Dictionary:
				c.bestiary[k] = {"seen": clampi(int((bs[k] as Dictionary).get("seen", 0)), 0, 1), "kills": maxi(int((bs[k] as Dictionary).get("kills", 0)), 0)}
	return c
