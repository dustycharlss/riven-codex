## Crafting bench menu (SLICE_GAPS §6): Defence / House / Page tabs, one confirm, same panel as the shop.
class_name BenchPanel
extends ListPanel

func _ready() -> void:
	skin = "bench"
	super._ready()
	set_tabs(["defence", "house", "page"], 96)

func open_bench() -> void:
	_title.text = "Bench"
	tab = "defence"
	open_panel()

func header() -> String:
	var inv: Dictionary = main.player.inventory
	return "wood %d  stone %d  cutstone %d  ember %d  dirt %d  coin %d" % [int(inv.get("wood", 0)), int(inv.get("stone", 0)), int(inv.get("cutstone", 0)), int(inv.get("ember_ore", 0)), int(inv.get("dirt", 0)), int(inv.get("ash_coin", 0))]

func rows() -> Array:
	var out: Array = []
	for r: Dictionary in Bench.recipes():
		if String(r.tab) != tab:
			continue
		var why := Bench.why_not(main, String(r.id))
		var have := int(main.player.inventory.get(String(r.id), 0))
		out.append({"id": r.id, "name": Bench.name_of(String(r.id)), "info": "known" if why == "Known" else ("pack %d" % have if have > 0 else ""),
			"price": Bench.cost_text(r), "enabled": why == "", "color": "#ffe08a" if tab == "page" else "#8a6a4a"})
	return out

func _max_qty(id: String) -> int:
	if id == "" or Bench.recipe(id).has("unlocks"):
		return 1
	var n := 1
	while n < 20 and Bench.why_not(main, id, n + 1) == "":
		n += 1
	return n

func do_confirm(_t: String, id: String, q: int) -> String:
	var e := Bench.craft(main, id, q)
	return e if e != "" else "Crafted %s x%d — place it with G (H cycles)." % [Bench.name_of(id), q if not Bench.recipe(id).has("unlocks") else 1]
