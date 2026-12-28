## Crafting bench menu (SLICE_GAPS §6): Defence / House / Page tabs, one confirm, same panel as the shop.
class_name BenchPanel
extends ListPanel

func _ready() -> void:
	skin = "bench"
	super._ready()
	set_tabs(["defence", "house", "page", "gear"], 14)

var hand_only := false   # C / pause "Craft": only the no-bench recipes (torch, wood back wall)

func open_bench() -> void:
	hand_only = false
	_title.text = "Bench"
	tab = "defence"
	for b in _tab_btns.values():
		b.visible = true
	open_panel()

## Hand crafting (Chaz): the recipes that need no bench, same panel, no tabs.
func open_hand() -> String:
	if main.raids and main.raids.state == "active":
		return "Not during a raid"
	hand_only = true
	_title.text = "Craft (no bench)"
	tab = "house"
	for b in _tab_btns.values():
		b.visible = false
	open_panel()
	return ""

func header() -> String:
	var inv: Dictionary = main.player.inventory
	return "wood %d  stone %d  cutstone %d  ember %d  dirt %d  Gulth %d" % [int(inv.get("wood", 0)), int(inv.get("stone", 0)), int(inv.get("cutstone", 0)), int(inv.get("ember_ore", 0)), int(inv.get("dirt", 0)), int(inv.get("ash_coin", 0))]

## Which gear station this panel is (Gear.recipes_at): the hand menu, the bench, or the Tinker's Anvil.
func gear_station() -> String:
	return "hand" if hand_only else "bench"

func gear_rows() -> Array:
	var out: Array = []
	var ch: CharacterData = main.player.character
	for id: String in Gear.recipes_at(gear_station()):
		var why := Gear.why_not(main, id, gear_station())
		var have := int(main.player.inventory.get(id, 0)) + (1 if Gear.is_worn(ch, id) else 0)
		var info := Gear.stat_line(id)
		if not Gear.known(ch, id):
			info = "Recipe: the Peddler sells it"
		elif why.begins_with("Needs ") and why != "Needs a bench":
			info = why
		out.append({"id": id, "name": Gear.name_of(id) + (" (have %d)" % have if have > 0 else ""), "info": info,
			"price": Gear.cost_text(id), "enabled": why == "", "color": String((Gear.def(id).get("icon", ["#6b5a48"]) as Array)[0])})
	for id2: String in MinePicks.recipes_at(gear_station()):
		var why2 := MinePicks.why_not(main, id2, gear_station())
		var have2 := int(main.player.inventory.get(id2, 0))
		var info2 := MinePicks.stat_line(id2) if why2 == "" or why2.begins_with("Need ") else why2
		out.append({"id": id2, "name": MinePicks.name_of(id2) + (" (have %d)" % have2 if have2 > 0 else ""), "info": info2,
			"price": MinePicks.cost_text(id2), "enabled": why2 == "", "color": String((MinePicks.def(id2).get("icon", ["#6b5a48"]) as Array)[0])})
	for id3: String in Summons.recipes_at(gear_station()):
		var why3 := Summons.why_not(main, id3, gear_station())
		var have3 := int(main.player.inventory.get(id3, 0))
		var info3 := String(Summons.def(id3).get("stat", "")) if why3 == "" or why3.begins_with("Need ") else why3
		out.append({"id": id3, "name": Summons.name_of(id3) + (" (have %d)" % have3 if have3 > 0 else ""), "info": info3,
			"price": Summons.cost_text(id3), "enabled": why3 == "", "color": "#8a6a4a"})
	return out

## Boss chimes made at this station, listed under the gear.
func chime_rows() -> Array:
	var out: Array = []
	for r: Dictionary in Bench.recipes():
		var id := String(r.id)
		if not BossSummons.is_chime(id) or Bench.station(id) != gear_station():
			continue
		var why := Bench.why_not(main, id)
		var have := int(main.player.inventory.get(id, 0))
		var info := why if why.begins_with("Needs ") else Bench.cost_text(r)
		out.append({"id": id, "name": Bench.name_of(id) + (" (have %d)" % have if have > 0 else ""), "info": info,
			"price": "", "enabled": why == "", "color": "#8a6a4a"})
	return out

func rows() -> Array:
	if tab == "gear":
		return gear_rows() + chime_rows()
	var out: Array = []
	for r: Dictionary in Bench.recipes():
		if (hand_only and not bool(r.get("hand", false))) or (not hand_only and String(r.tab) != tab):
			continue
		var why := Bench.why_not(main, String(r.id))
		var have := int(main.player.inventory.get(String(r.id), 0))
		var info := "known" if why == "Known" else ("pack %d" % have if have > 0 else "")
		var price := Bench.cost_text(r)
		if price.length() > 12:   # batch 12: a long cost ("1 wood, 1 stone → 4") overflows the price column; it goes on the info line, the yield stays on the right
			var y := Bench.yield_of(String(r.id))
			info = price.split(" → ")[0] + ("  ·  " + info if info != "" else "")
			price = "→ %d" % y if y > 1 else ""
		out.append({"id": r.id, "name": Bench.name_of(String(r.id)), "info": info,
			"price": price, "enabled": why == "", "color": "#ffe08a" if tab == "page" else "#8a6a4a"})
	if hand_only:   # tier-1 gear you can make by hand (data/gear.json station "hand")
		out.append_array(gear_rows())
	return out

func _max_qty(id: String) -> int:
	if id == "" or Gear.is_gear(id) or MinePicks.is_pick(id) or Summons.is_staff(id) or Bench.recipe(id).has("unlocks"):
		return 1
	var n := 1
	while n < 20 and Bench.why_not(main, id, n + 1) == "":
		n += 1
	return n

func do_confirm(_t: String, id: String, q: int) -> String:
	if MinePicks.is_pick(id):
		return MinePicks.craft(main, id, gear_station())
	if Summons.is_staff(id):
		var es := Summons.craft(main, id, gear_station())
		return es if es != "" else "Made %s — raise a minion with R / USE." % Summons.name_of(id)
	if Gear.is_gear(id):
		var eg := Gear.craft(main, id, gear_station())
		return eg if eg != "" else "Made %s — wear it from the Inventory (V / PACK)." % Gear.name_of(id)
	var e := Bench.craft(main, id, q)
	if e != "":
		return e
	var n := q * Bench.yield_of(id) if not Bench.recipe(id).has("unlocks") else 1
	if World.BACK_WALL_ITEMS.has(id):
		return "Crafted %s x%d — select it with Q, place with R (PUT)." % [Bench.name_of(id), n]
	return "Crafted %s x%d — place it with G (H cycles)." % [Bench.name_of(id), n]
