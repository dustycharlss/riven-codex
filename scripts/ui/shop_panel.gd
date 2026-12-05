## Ashpack Peddler shop (SLICE_GAPS §7.4): Buy / Sell tabs, Gulth in the header, rows dim when unaffordable.
## Latchwright also has a Reforge tab: pick a piece, read the before/after affix, Confirm pays and applies it.
class_name ShopPanel
extends ListPanel

var trader: Node2D
var _preview := ""
var _before: Label
var _after: Label

func _ready() -> void:
	sfx_open = "shop_open"
	sfx_close = "shop_close"
	coin_header = true
	super._ready()
	set_tabs(["buy", "sell"], 14)
	_before = _label(Vector2(COL_X, 58), 8, Color("#f1e4c4"))
	_before.size = Vector2(COL_W, 52)
	_before.autowrap_mode = TextServer.AUTOWRAP_WORD
	_before.clip_text = true
	_after = _label(Vector2(COL_X, 114), 8, Color8(246, 224, 168))
	_after.size = Vector2(COL_W, 52)
	_after.autowrap_mode = TextServer.AUTOWRAP_WORD
	_after.clip_text = true
	_before.visible = false
	_after.visible = false

func open_for(t: Node2D) -> void:
	trader = t
	var key := String(t.camp_key) if t else "peddler"
	var title := TownNpcs.full_name(key)
	if main and main.world and TownNpcs.happy(main.world, key):
		title += " · at ease"
	_title.text = title
	var is_latch := TownNpcs.kind_of(key) == "latchwright"
	if is_latch:
		ensure_tab("reforge")
	set_tab_visible("reforge", is_latch)
	if not is_latch and tab == "reforge":
		tab = "buy"
	else:
		tab = "buy"
	_preview = ""
	sel = ""
	open_panel()

func _on_closed() -> void:
	if trader and is_instance_valid(trader):
		trader.call("shop_closed")
	_preview = ""

func coins() -> int:
	return int(main.player.inventory.get("ash_coin", 0))

func coin_count() -> int:
	return coins()

func header() -> String:
	return "%s: %d" % [Gulth.NAME, coins()]

func confirm_label() -> String:
	return "Reforge" if tab == "reforge" else "Confirm"

func select_tab(t: String) -> void:
	_preview = ""
	super.select_tab(t)

func select(id: String) -> void:
	super.select(id)
	if tab == "reforge" and id != "":
		_roll_preview(id)

func _roll_preview(row_id: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_roll_preview_rng(row_id, rng)

func preview_with(rng: RandomNumberGenerator) -> String:
	if sel == "":
		_preview = ""
		return ""
	_roll_preview_rng(sel, rng)
	refresh()
	return _preview

func _roll_preview_rng(row_id: String, rng: RandomNumberGenerator) -> void:
	var rec := _reforge_target(row_id)
	if rec.is_empty():
		_preview = ""
		return
	_preview = Reforge.roll(rng, Reforge.affix_of(rec.get("mods", {})))

## `{id, mods, wear (slot or ""), pack (index or -1)}` for a reforge row id.
func _reforge_target(row_id: String) -> Dictionary:
	if main == null or main.player == null or main.player.character == null:
		return {}
	var p: Player = main.player
	var ch: CharacterData = p.character
	if row_id.begins_with("wear:"):
		var slot := row_id.trim_prefix("wear:")
		var id := String(ch.gear.get(slot, ""))
		if id == "" or not Reforge.can_item(id):
			return {}
		return {"id": id, "mods": ch.gear_mods.get(slot, {}), "wear": slot, "pack": -1}
	if row_id.begins_with("pack:"):
		var i := int(row_id.trim_prefix("pack:"))
		var sl := p.pack()
		if i < 0 or i >= sl.size() or (sl[i] as Dictionary).is_empty():
			return {}
		var s: Dictionary = sl[i]
		var id2 := String(s.id)
		if not Reforge.can_item(id2):
			return {}
		return {"id": id2, "mods": Pack.mods_of(s), "wear": "", "pack": i}
	return {}

func rows() -> Array:
	var out: Array = []
	if trader == null:
		return out
	if tab == "reforge":
		return _reforge_rows()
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

func _reforge_rows() -> Array:
	var out: Array = []
	var p: Player = main.player
	var ch: CharacterData = p.character
	for slot: String in Gear.SLOTS:
		var id := String(ch.gear.get(slot, ""))
		if id == "" or not Reforge.can_item(id) or not Gear.slot_open(ch, slot):
			continue
		var why := Reforge.why_not(main, id)
		var mods: Dictionary = ch.gear_mods.get(slot, {})
		var now := Reforge.line(Reforge.affix_of(mods))
		out.append({"id": "wear:%s" % slot, "name": Gear.name_of(id), "info": ("Worn · " + now) if now != "" else "Worn · no affix",
			"icon_id": id, "price": Reforge.cost_text(id), "enabled": why == "", "color": _col(id)})
	var sl := p.pack()
	for i in sl.size():
		var s: Dictionary = sl[i]
		if s.is_empty() or not Reforge.can_item(String(s.id)):
			continue
		var id2 := String(s.id)
		var why2 := Reforge.why_not(main, id2)
		var now2 := Reforge.line(Reforge.affix_of(Pack.mods_of(s)))
		out.append({"id": "pack:%d" % i, "name": Gear.name_of(id2), "info": now2 if now2 != "" else "In pack · no affix",
			"icon_id": id2, "price": Reforge.cost_text(id2), "enabled": why2 == "", "color": _col(id2)})
	return out

func refresh() -> void:
	var is_rf := tab == "reforge"
	_minus.visible = not is_rf
	_plus.visible = not is_rf
	_qty_lbl.visible = not is_rf
	_before.visible = is_rf
	_after.visible = is_rf
	if is_rf:
		_msg_lbl.position = Vector2(COL_X, 166)
		_msg_lbl.size = Vector2(COL_W, 14)
		var rec := _reforge_target(sel)
		if rec.is_empty():
			_before.text = "Pick a piece"
			_after.text = ""
		else:
			var now := Reforge.line(Reforge.affix_of(rec.get("mods", {})))
			_before.text = "Before\n" + (now if now != "" else "No affix")
			_after.text = "After\n" + (Reforge.line(_preview) if _preview != "" else "—")
			if msg == "":
				var why := Reforge.why_not(main, String(rec.id))
				if why != "":
					msg = why
		_msg_lbl.visible = msg != ""
	else:
		_msg_lbl.position = Vector2(COL_X, 120)
		_msg_lbl.size = Vector2(COL_W, 56)
		_msg_lbl.visible = true
		_before.text = ""
		_after.text = ""
	super.refresh()

func _col(k: String) -> String:
	if k in Shop.PAGES:
		return String(GameData.cards.get(k, {}).get("color", "#ffe08a"))
	if Shop.is_recipe(k) or Gear.is_gear(k):
		return String((Gear.def(k.trim_prefix("recipe_")).get("icon", ["#6b5a48"]) as Array)[0])
	return {"wood": "#8a5a3a", "stone": "#7c7a80", "dirt": "#6a4a32", "cutstone": "#a8a29a", "ember_ore": "#ff8a3c"}.get(k, "#6b5a48")

func _max_qty(id: String) -> int:
	if id == "" or tab == "reforge":
		return 1
	if tab == "buy":
		var n := int(Shop.stock_of(main.world, trader.camp_key).get(id, 0))
		var pr := maxi(Shop.ask_buy(main, trader.camp_key, id), 1)
		return 1 if id in Shop.PAGES or Shop.is_recipe(id) or id == TownNpcs.MEND else mini(n, coins() / pr)
	return int(main.player.inventory.get(id, 0))

func do_confirm(t: String, id: String, q: int) -> String:
	if t == "reforge":
		return _do_reforge(id)
	return Shop.buy(main, trader.camp_key, id, q) if t == "buy" else Shop.sell(main, trader.camp_key, id, q)

func _do_reforge(row_id: String) -> String:
	var rec := _reforge_target(row_id)
	if rec.is_empty() or _preview == "" or not Reforge.is_affix(_preview):
		return "Pick a piece"
	var id := String(rec.id)
	var err := Reforge.apply_pay(main, id)
	if err != "":
		return err
	var mods := {"affix": _preview}
	var wear := String(rec.get("wear", ""))
	if wear != "":
		main.player.character.gear_mods[wear] = mods
		main.player.gear_changed()
	else:
		var i := int(rec.get("pack", -1))
		var sl: Array = main.player.pack()
		if i >= 0 and i < sl.size() and not (sl[i] as Dictionary).is_empty() and String((sl[i] as Dictionary).id) == id:
			sl[i] = Pack.with_mods(id, int((sl[i] as Dictionary).n), mods)
	if Sfx.play("craft_succeed") < 0:
		Sfx.play("ui_click")
	var applied := _preview
	_preview = ""
	_roll_preview(row_id)   # a fresh free preview of the next roll
	return "Reforged: %s" % Reforge.line(applied)
