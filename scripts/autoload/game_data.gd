## Loads data-driven definitions (cards, enemies, blocks) from res://data/*.json.
extends Node

var cards: Dictionary = {}
var card_rules: Dictionary = {}
var starter_deck: Array = []
var loot_pages: Array = []   # step 6: variety pages foes can drop
var combos: Dictionary = {}   # Milestone 1: 2-card elemental combos (SpellCombos)
var explore_loot: Dictionary = {}   # Milestone 1: rare / utility pages from exploration (SpellLoot)
var spawn_tables: Dictionary = {}
var enemies: Dictionary = {}
var blocks: Array = []          # index = tile id
var placeable: Dictionary = {}  # item id -> tile id
var origins: Dictionary = {}
var difficulties: Dictionary = {}
var defences: Dictionary = {}
var gear: Dictionary = {}     # data/gear.json: wearables + trinkets (Gear)
var tools: Dictionary = {}    # data/tools.json: mining picks (Tools)
var slice: Dictionary = {}     # data/slice.json: SLICE_GAPS.md blocks (clock, weather, breach, pack-up, bench, shop, trader)   # data/defences.json: raid rules + structures + the three defences (HOUSE_RAIDS.md)

func _ready() -> void:
	reload()
	RenderFX.cap_theme(ThemeDB.get_default_theme())   # comfort: no UI text / selection above 246
	RenderFX.cap_theme(ThemeDB.get_project_theme())

func reload() -> void:
	var c := _load_json("res://data/cards.json")
	cards = c.get("cards", {})
	card_rules = c.get("rules", {})
	starter_deck = c.get("starter_deck", [])
	loot_pages = c.get("loot_pages", [])
	combos = c.get("combos", {})
	explore_loot = c.get("explore_loot", {})
	var ed := _load_json("res://data/enemies.json")
	enemies = ed.get("enemies", {})
	spawn_tables = ed.get("spawn_tables", {})
	var b := _load_json("res://data/blocks.json")
	var raw: Array = b.get("blocks", [])
	var mx := 0
	for e in raw:
		mx = maxi(mx, int(e.get("id", 0)))
	blocks = []
	blocks.resize(mx + 1)
	for i in mx + 1:
		blocks[i] = {}
	for e in raw:
		blocks[int(e.id)] = e
	placeable = b.get("placeable", {})
	var o := _load_json("res://data/origins.json")
	origins = o.get("origins", {})
	difficulties = o.get("difficulties", {})
	defences = _load_json("res://data/defences.json")
	slice = _load_json("res://data/slice.json")
	gear = _load_json("res://data/gear.json")
	tools = _load_json("res://data/tools.json")

func block(id: int) -> Dictionary:
	if id >= 0 and id < blocks.size() and typeof(blocks[id]) == TYPE_DICTIONARY:
		return blocks[id]
	return {}

func is_solid(id: int) -> bool:
	return bool(block(id).get("solid", false))

func rule(key: String, fallback: Variant = null) -> Variant:
	return card_rules.get(key, fallback)

func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("GameData: cannot open %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GameData: bad JSON in %s" % path)
		return {}
	return parsed
