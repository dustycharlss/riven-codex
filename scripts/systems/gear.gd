## Wearables + trinkets + accessories (data/gear.json). Three wearable slots (head / body / feet), two
## trinket slots (a third after the first boss), and two accessory slots. Equipped gear lives on the CharacterData (`gear`), owned-but-unworn
## pieces sit in the pack (inventory, item id = gear id). The same trinket can't be worn twice. Effects (`fx`) are
## summed into one dictionary the Player, Deck and HUD read; raiders and raid paths never see any of it.
## Recipes: tier 1 by hand or at the bench, tier 2 at the Tinker's Anvil; "trader" recipes must be learned from the
## Peddler first (2 seeded per dawn), "requires" needs that item owned (kept).
class_name Gear
extends RefCounted

const WEAR := ["head", "body", "feet"]
const SLOTS := ["head", "body", "feet", "trinket_1", "trinket_2", "trinket_3", "accessory_1", "accessory_2"]
const MATERIALS := ["rime_shard", "ember_resin"]

static func items() -> Dictionary:
	return GameData.gear.get("items", {})

static func def(id: String) -> Dictionary:
	return items().get(id, {})

static func is_gear(id: String) -> bool:
	return items().has(id)

static func name_of(id: String) -> String:
	if is_gear(id):
		return String(def(id).name)
	if id.begins_with("recipe_") and is_gear(id.trim_prefix("recipe_")):
		return "%s recipe" % name_of(id.trim_prefix("recipe_"))
	if MinePicks.is_pick(id):
		return MinePicks.name_of(id)
	var m: Dictionary = GameData.gear.get("materials", {}).get(id, {})
	return String(m.get("name", id.capitalize()))

static func stat_line(id: String, mods: Dictionary = {}) -> String:
	var s := String(def(id).get("stat", ""))
	var st := set_text(id)
	var aff := Reforge.line(Reforge.affix_of(mods))
	var parts: Array = []
	if s != "":
		parts.append(s)
	if st != "":
		parts.append(st)
	if aff != "":
		parts.append(aff)
	return "  ·  ".join(parts)

# --- armor sets (batch 6) ---------------------------------------------------------------------------------------
static func sets() -> Dictionary:
	return GameData.gear.get("sets", {})

static func set_of(id: String) -> String:
	return String(def(id).get("set", ""))

## Tooltip line for a set piece: "Ashiron set (3 pieces): Bulwark — +2 armor · +15% mining speed".
static func set_text(id: String) -> String:
	var sid := set_of(id)
	if sid == "" or not sets().has(sid):
		return ""
	var s: Dictionary = sets()[sid]
	return "%s set (%d pieces): %s — %s" % [String(s.name), (s.pieces as Array).size(), String(s.bonus), String(s.stat)]

static func set_active(ch: CharacterData, sid: String) -> bool:
	if ch == null or not sets().has(sid):
		return false
	for pid: String in sets()[sid].pieces:
		if not is_worn(ch, pid):
			return false
	return true

static func active_sets(ch: CharacterData) -> Array:
	var out: Array = []
	for sid: String in sets():
		if set_active(ch, sid):
			out.append(sid)
	return out

static func slot_kind(slot: String) -> String:
	if slot.begins_with("trinket"):
		return "trinket"
	if slot.begins_with("accessory"):
		return "accessory"
	return slot

## A fresh equipment table (old saves migrate to this: every slot empty).
static func empty() -> Dictionary:
	return {"head": "", "body": "", "feet": "", "trinket_1": "", "trinket_2": "", "trinket_3": "", "accessory_1": "", "accessory_2": ""}

static func trinket_slots(ch: CharacterData) -> int:
	var g: Dictionary = GameData.gear
	if ch != null and boss_beaten(ch):
		return int(g.get("trinket_slots_after_boss", 3))
	return int(g.get("trinket_slots", 2))

## The first boss (Embercantor) is down: the character's own record, or it learned Downbeat (old saves).
static func boss_beaten(ch: CharacterData) -> bool:
	return ch != null and (ch.bosses_beaten.has("embercantor") or ch.collection.has("downbeat"))

static func accessory_slots(_ch: CharacterData) -> int:
	return int(GameData.gear.get("accessory_slots", 2))

static func slot_open(ch: CharacterData, slot: String) -> bool:
	var k := slot_kind(slot)
	if k == "trinket":
		return int(slot.trim_prefix("trinket_")) <= trinket_slots(ch)
	if k == "accessory":
		return int(slot.trim_prefix("accessory_")) <= accessory_slots(ch)
	return true

static func worn(ch: CharacterData) -> Array:
	var out: Array = []
	if ch == null:
		return out
	for s: String in SLOTS:
		var id := String(ch.gear.get(s, ""))
		if id != "" and slot_open(ch, s):
			out.append(id)
	return out

static func is_worn(ch: CharacterData, id: String) -> bool:
	return worn(ch).has(id)

## Summed effects of everything worn (numbers add, flags OR).
static func fx(ch: CharacterData) -> Dictionary:
	var out := {}
	for id: String in worn(ch):
		var f: Dictionary = def(id).get("fx", {})
		for k: String in f:
			if typeof(f[k]) == TYPE_BOOL:
				out[k] = bool(out.get(k, false)) or bool(f[k])
			else:
				out[k] = float(out.get(k, 0.0)) + float(f[k])
	for sid: String in active_sets(ch):
		var sf: Dictionary = sets()[sid].get("fx", {})
		for k2: String in sf:
			if typeof(sf[k2]) == TYPE_BOOL:
				out[k2] = bool(out.get(k2, false)) or bool(sf[k2])
			else:
				out[k2] = float(out.get(k2, 0.0)) + float(sf[k2])
	if typeof(ch.gear_mods) == TYPE_DICTIONARY:
		for slot: String in SLOTS:
			if String(ch.gear.get(slot, "")) == "" or not slot_open(ch, slot):
				continue
			var aff := Reforge.affix_of(ch.gear_mods.get(slot, {}))
			if aff == "":
				continue
			var af: Dictionary = Reforge.fx_of(aff)
			for k3: String in af:
				if typeof(af[k3]) == TYPE_BOOL:
					out[k3] = bool(out.get(k3, false)) or bool(af[k3])
				else:
					out[k3] = float(out.get(k3, 0.0)) + float(af[k3])
	return out

## Put `id` from the pack on. Wearables swap with what is in their slot (it goes back to the pack); a trinket or
## accessory takes the first free open slot of its kind. `mods` is a reforge affix carried with the instance. "" or why not.
static func equip(p: Player, id: String, mods: Dictionary = {}) -> String:
	var ch := p.character
	if ch == null or not is_gear(id):
		return "Not wearable"
	if int(p.inventory.get(id, 0)) <= 0:
		return "Not in your pack"
	if mods.is_empty():
		mods = Pack.peek_mods(p.pack(), id)
	var kind := String(def(id).slot)
	var slot := ""
	if kind == "trinket" or kind == "accessory":
		if is_worn(ch, id):
			return "Already wearing one"
		var n := trinket_slots(ch) if kind == "trinket" else accessory_slots(ch)
		for i in range(1, n + 1):
			var s := "%s_%d" % [kind, i]
			if String(ch.gear.get(s, "")) == "":
				slot = s
				break
		if slot == "":
			return "Trinket slots full" if kind == "trinket" else "Accessory slots full"
	else:
		slot = kind
		var old := String(ch.gear.get(slot, ""))
		if old != "":
			var old_mods: Dictionary = (ch.gear_mods.get(slot, {}) as Dictionary).duplicate(true) if ch.gear_mods.has(slot) else {}
			ch.gear_mods.erase(slot)
			p.add_item(old, 1)
			if not old_mods.is_empty():
				p.pack()
				Pack.stamp_mods(p.slots, old, old_mods)
	p.pack()
	var spend := Pack.find_stack(p.slots, id, mods)
	p.inventory[id] = int(p.inventory[id]) - 1
	if int(p.inventory[id]) <= 0:
		p.inventory.erase(id)
	p.pack(spend)
	ch.gear[slot] = id
	if mods.is_empty():
		ch.gear_mods.erase(slot)
	else:
		ch.gear_mods[slot] = mods.duplicate(true)
	p.gear_changed()
	return ""

static func unequip(p: Player, slot: String) -> String:
	var ch := p.character
	if ch == null or String(ch.gear.get(slot, "")) == "":
		return "Nothing there"
	var id := String(ch.gear[slot])
	var mods: Dictionary = (ch.gear_mods.get(slot, {}) as Dictionary).duplicate(true) if ch.gear_mods.has(slot) else {}
	ch.gear[slot] = ""
	ch.gear_mods.erase(slot)
	p.add_item(id, 1)
	if not mods.is_empty():
		p.pack()
		Pack.stamp_mods(p.slots, id, mods)
	p.gear_changed()
	return ""

## Wear `id` in a specific trinket or accessory slot (inventory already holds it). Used by the pack UI.
static func equip_in(p: Player, id: String, slot: String, mods: Dictionary = {}) -> String:
	var ch := p.character
	if ch == null or not is_gear(id):
		return "Not wearable"
	if slot_kind(slot) != String(def(id).slot):
		return "That doesn't go there"
	if not slot_open(ch, slot):
		return "Opens after the first boss" if slot_kind(slot) == "trinket" else "Slot closed"
	if is_worn(ch, id) and String(ch.gear.get(slot, "")) != id:
		return "Already wearing one"
	if int(p.inventory.get(id, 0)) <= 0:
		return "Not in your pack"
	if mods.is_empty():
		mods = Pack.peek_mods(p.pack(), id)
	p.pack()
	var spend := Pack.find_stack(p.slots, id, mods)
	p.inventory[id] = int(p.inventory[id]) - 1
	if int(p.inventory[id]) <= 0:
		p.inventory.erase(id)
	p.pack(spend)
	ch.gear[slot] = id
	if mods.is_empty():
		ch.gear_mods.erase(slot)
	else:
		ch.gear_mods[slot] = mods.duplicate(true)
	p.gear_changed()
	return ""

## Paper-doll overlays for the worn wearables: [{layer, variant, stops (4 Colors), slot, id}] (Squid's wearables batch:
## assets/player/layers/<layer>/<variant>, palette = the 4x1 swatch in assets/player/palettes/gear, mirrored in gear.json).
static func overlays(ch: CharacterData) -> Array:
	var out: Array = []
	if ch == null:
		return out
	for slot: String in WEAR:
		var id := String(ch.gear.get(slot, ""))
		if id == "":
			continue
		var d := def(id)
		var stops: Array = (d.get("palette", ["#222222", "#555555", "#888888", "#bbbbbb"]) as Array).map(func(h): return Color(String(h)))
		var p2: Dictionary = HeroLayers.palettes_2x()
		var g2: Array = (p2.get("gear", {}) as Dictionary).get(id, [])
		for ov: Array in d.get("overlay", []):
			var v2: Array = (p2.get("variants", {}) as Dictionary).get(String(ov[1]), g2)   # batch 9 HD: ink-0 swatch per piece
			var st: Array = v2.map(func(h): return Color(String(h))) if v2.size() == 4 else stops
			out.append({"layer": String(ov[0]), "variant": String(ov[1]), "stops": st, "slot": slot, "id": id, "hides": d.get("hides", [])})
	return out

# --- recipes ----------------------------------------------------------------------------------------------------
## Keeper's Satchel: one roll per harvested tile (chance 0..1 from Gear.fx "bonus_drop"); seeded rng = reproducible.
static func bonus_drop(rng: RandomNumberGenerator, chance: float) -> bool:
	return chance > 0.0 and rng.randf() < chance

static func station(id: String) -> String:
	return String(def(id).get("station", "bench"))

static func known(ch: CharacterData, id: String) -> bool:
	return not bool(def(id).get("trader", false)) or (ch != null and ch.gear_recipes.has(id))

static func owns(p: Player, id: String) -> bool:
	return int(p.inventory.get(id, 0)) > 0 or (p.character != null and is_worn(p.character, id))

## Recipes a station shows: hand = hand only, bench = hand + bench, anvil = anvil only.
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

## "" if `id` can be made at station `st` now, else why not.
static func why_not(main: Node, id: String, st: String) -> String:
	if not is_gear(id):
		return "Unknown recipe"
	if main.raids and main.raids.state == "active":
		return "Not during a raid"
	if not recipes_at(st).has(id):
		return "Needs the Tinker's Anvil" if station(id) == "anvil" else ("Needs the Emberkiln" if station(id) == "kiln" else "Needs a bench")
	var p: Player = main.player
	if not known(p.character, id):
		return "Recipe unknown (the Peddler sells it)"
	var req := String(def(id).get("requires", ""))
	if req != "" and not owns(p, req):
		return "Needs %s" % name_of(req)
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

# --- the Peddler's recipes (2 seeded per dawn) ----------------------------------------------------------------
static func trader_pool() -> Array:
	var out: Array = []
	for id: String in items():
		if bool(def(id).get("trader", false)):
			out.append(id)
	out.sort()
	return out

static func recipe_price(id: String) -> int:
	return int(GameData.gear.get("recipe_price", {}).get(id, 30))

## Two recipe ids for this roll (seeded), skipping ones the visitor already knows when it can.
static func roll_recipes(rng: RandomNumberGenerator, ch: CharacterData) -> Array:
	var pool := trader_pool().filter(func(id): return ch == null or not ch.gear_recipes.has(id))
	if pool.size() < 2:
		pool = trader_pool()
	var out: Array = []
	while out.size() < 2 and not pool.is_empty():
		out.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return out
