## Ashpack Peddler economy (SLICE_GAPS §7). Currency: Gulth (item id ash_coin, see Gulth). Gulth pass (11:41): the
## Peddler BUYS at a base price (shop.base: wood 1, stone 1, cutstone 2, ember ore 4, ice 2, rime / resin 6; dirt 0 =
## won't buy) and SELLS at about 3x that (shop.markup). Anything else he stocks sells back at a third of his price
## (floor); pages, kits, cards and uniques can't be sold. Stock per world tier, rolled at
## world creation and raised to a fresh roll at each dawn. Shelves live in World.shop_state (world save).
class_name Shop
extends RefCounted

const PAGES := ["cinder_snap", "gale_lift", "glass_bind", "ember_fan", "quicken", "frost_lance", "hex_needle", "star_fall", "war_hymn"]   # step 6: variety pages early

static func cfg() -> Dictionary:
	return GameData.slice.get("shop", {})

static func is_recipe(item: String) -> bool:
	return item.begins_with("recipe_") and Gear.is_gear(item.trim_prefix("recipe_"))

static func buy_price(item: String) -> int:
	if is_recipe(item):
		return Gear.recipe_price(item.trim_prefix("recipe_"))
	return int(cfg().get("buy", {}).get(item, -1))

## -1 = the Peddler will not buy it; 0 = buys for nothing (shown dim).
static func sell_price(item: String) -> int:
	if is_recipe(item) or item in cfg().get("no_sell", []) or item.begins_with("card_") or RaidDirector.is_unique(item):
		return -1
	var base: Dictionary = cfg().get("base", {})
	if base.has(item):
		return int(base[item]) if int(base[item]) > 0 else -1
	if item == Gulth.ID:
		return -1
	var b := buy_price(item)
	if b < 0:
		return -1
	return int(floor(b / float(cfg().get("markup", 3))))

static func display_name(item: String) -> String:
	if item in PAGES:
		return "%s page" % String(GameData.cards.get(item, {}).get("name", item))
	if item == "stone_door_kit":
		return "Stone door kit"
	if is_recipe(item) or Gear.is_gear(item) or item in Gear.MATERIALS:
		return Gear.name_of(item)
	if item == Gulth.ID:
		return Gulth.NAME
	return item.capitalize()

static func roll(tier: int, rng: RandomNumberGenerator, character: CharacterData) -> Dictionary:
	var t: Dictionary = cfg().get("stock_" + RaidDirector.tier_key(tier), {})
	var out := {}
	for k: String in t.keys():
		var r: Array = t[k]
		var n := 0
		if r.size() > 2 and String(r[2]) == "p50":
			n = 1 if rng.randf() < 0.5 else 0
		else:
			n = rng.randi_range(int(r[0]), int(r[1]))
		if k in PAGES and character and character.collection.has(k):
			n = 0   # a page the visitor already owns leaves the slot empty this cycle
		out[k] = n
	for id: String in Gear.roll_recipes(rng, character):   # gear: 2 seeded trinket recipes per roll (drawn last: the
		out["recipe_" + id] = 1                         # older shelves keep their exact seeded counts)
	return out

static func ensure_stock(w: World, key: String, tier: int, p_seed: int, character: CharacterData) -> void:
	if w.shop_state.has(key):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed * 7919 + key.hash()
	w.shop_state[key] = {"stock": roll(tier, rng, character), "restocks": 0}

## Dawn restock: materials rise to max(current, new roll); a page / kit slot only refills if it is empty.
static func restock(w: World, key: String, tier: int, p_seed: int, character: CharacterData) -> void:
	ensure_stock(w, key, tier, p_seed, character)
	var st: Dictionary = w.shop_state[key]
	st.restocks = int(st.get("restocks", 0)) + 1
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed * 7919 + key.hash() + int(st.restocks) * 104729
	var fresh := roll(tier, rng, character)
	var stock: Dictionary = st.stock
	for k: String in stock.keys():
		if is_recipe(k):
			stock.erase(k)   # dawn: the two recipe slots are replaced, not topped up
	for k: String in fresh.keys():
		if is_recipe(k):
			stock[k] = fresh[k]
		elif k in PAGES or k == "stone_door_kit":
			if int(stock.get(k, 0)) <= 0:
				stock[k] = fresh[k]
		else:
			stock[k] = maxi(int(stock.get(k, 0)), int(fresh[k]))

static func stock_of(w: World, key: String) -> Dictionary:
	return (w.shop_state.get(key, {}) as Dictionary).get("stock", {})

static func buy(main: Node, key: String, item: String, qty: int) -> String:
	var p: Player = main.player
	var stock := stock_of(main.world, key)
	var price := buy_price(item)
	if price < 0 or int(stock.get(item, 0)) < qty or qty <= 0:
		return "Out of stock"
	if item in PAGES or is_recipe(item):
		qty = 1
		if (item in PAGES and Unlocks.knows(main, item)) or (is_recipe(item) and p.character.gear_recipes.has(item.trim_prefix("recipe_"))):
			return "Already known"
	var cost := price * qty
	if int(p.inventory.get("ash_coin", 0)) < cost:
		return "Need %d %s" % [cost, Gulth.NAME]
	p.inventory["ash_coin"] = int(p.inventory["ash_coin"]) - cost
	stock[item] = int(stock[item]) - qty
	if item in PAGES:
		Unlocks.grant_card(main, item)
	elif is_recipe(item):
		p.character.gear_recipes.append(item.trim_prefix("recipe_"))   # learned: shows at its station
	elif item == "stone_door_kit":
		p.add_item("stone_door", qty)   # the crafted stone door (placeable kit)
	else:
		p.add_item(item, qty)
	if Sfx.play("shop_buy") < 0:
		Sfx.play("ui_click")
	return ""

static func sell(main: Node, key: String, item: String, qty: int) -> String:
	var p: Player = main.player
	var price := sell_price(item)
	if price <= 0:
		return "The Peddler won't buy that"
	if int(p.inventory.get(item, 0)) < qty or qty <= 0:
		return "You don't have that many"
	p.inventory[item] = int(p.inventory[item]) - qty
	if int(p.inventory[item]) <= 0:
		p.inventory.erase(item)
	p.add_item("ash_coin", price * qty)
	var stock := stock_of(main.world, key)
	stock[item] = int(stock.get(item, 0)) + qty
	if Sfx.play("shop_sell") < 0:
		Sfx.play("ui_click")
	return ""
