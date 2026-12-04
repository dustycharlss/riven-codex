## Ashpack Peddler shop (SLICE_GAPS §7.4): Buy / Sell tabs, Gulth in the header, rows dim when unaffordable.
class_name ShopPanel
extends ListPanel

var trader: Node2D

func _ready() -> void:
	sfx_open = "shop_open"
	sfx_close = "shop_close"
	coin_header = true
	super._ready()
	set_tabs(["buy", "sell"], 14)

func open_for(t: Node2D) -> void:
	trader = t
	var key := String(t.camp_key) if t else "peddler"
	var title := TownNpcs.full_name(key)
	if main and main.world and TownNpcs.happy(main.world, key):
		title += " · at ease"
	_title.text = title
	tab = "buy"
	open_panel()

func _on_closed() -> void:
	if trader and is_instance_valid(trader):
		trader.call("shop_closed")

func coins() -> int:
	return int(main.player.inventory.get("ash_coin", 0))

func coin_count() -> int:
	return coins()

func header() -> String:
	return "%s: %d" % [Gulth.NAME, coins()]

func rows() -> Array:
	var out: Array = []
	if trader == null:
		return out
	if tab == "buy":
		var stock := Shop.stock_of(main.world, trader.camp_key)
		var keys := stock.keys()
		keys.sort_custom(func(a, b): return Shop.buy_price(a) < Shop.buy_price(b))
		for k: String in keys:
			var n := int(stock[k])
			var pr := Shop.ask_buy(main, trader.camp_key, k)
			var known: bool = (k in Shop.PAGES and Unlocks.knows(main, k)) or (Shop.is_recipe(k) and main.player.character.gear_recipes.has(k.trim_prefix("recipe_")))
			var info := "heal to full" if k == TownNpcs.MEND else ("known" if known else (Gear.stat_line(k.trim_prefix("recipe_")) if Shop.is_recipe(k) and n > 0 else "x%d" % n))
			out.append({"id": k, "name": Shop.display_name(k), "info": info, "icon_id": k.trim_prefix("recipe_"), "price": "%d G" % pr,
				"enabled": ((k == TownNpcs.MEND and main.player.hp < main.player.max_hp) or (k != TownNpcs.MEND and n > 0)) and coins() >= pr and not known, "color": _col(k)})
	else:
		var inv: Dictionary = main.player.inventory
		var keys2 := inv.keys()
		keys2.sort()
		for k: String in keys2:
			var sp := Shop.ask_sell(main, trader.camp_key, k)
			if k == "ash_coin" or sp < 0:
				continue
			out.append({"id": k, "name": Shop.display_name(k), "info": "carry %d  ·  sells %d G each" % [int(inv[k]), sp], "price": "%d G" % sp,
				"enabled": sp > 0 and int(inv[k]) > 0, "color": _col(k)})
	return out

func _col(k: String) -> String:
	if k in Shop.PAGES:
		return String(GameData.cards.get(k, {}).get("color", "#ffe08a"))
	if Shop.is_recipe(k) or Gear.is_gear(k):
		return String((Gear.def(k.trim_prefix("recipe_")).get("icon", ["#6b5a48"]) as Array)[0])
	return {"wood": "#8a5a3a", "stone": "#7c7a80", "dirt": "#6a4a32", "cutstone": "#a8a29a", "ember_ore": "#ff8a3c"}.get(k, "#6b5a48")

func _max_qty(id: String) -> int:
	if id == "":
		return 1
	if tab == "buy":
		var n := int(Shop.stock_of(main.world, trader.camp_key).get(id, 0))
		var pr := maxi(Shop.ask_buy(main, trader.camp_key, id), 1)
		return 1 if id in Shop.PAGES or Shop.is_recipe(id) or id == TownNpcs.MEND else mini(n, coins() / pr)
	return int(main.player.inventory.get(id, 0))

func do_confirm(t: String, id: String, q: int) -> String:
	return Shop.buy(main, trader.camp_key, id, q) if t == "buy" else Shop.sell(main, trader.camp_key, id, q)
