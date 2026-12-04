## Emberkiln: smelting station (ember bars, Emberlock Pick). Same list panel as the bench / Tinker's Anvil.
class_name KilnPanel
extends BenchPanel

func _ready() -> void:
	super._ready()
	for t: String in _tab_btns:
		(_tab_btns[t] as Button).visible = t == "gear"
	(_tab_btns["gear"] as Button).position.x = 14.0
	(_tab_btns["gear"] as Button).text = "Kiln"

func gear_station() -> String:
	return "kiln"

func open_kiln() -> void:
	hand_only = false
	_title.text = "Emberkiln"
	tab = "gear"
	for t: String in _tab_btns:
		(_tab_btns[t] as Button).visible = t == "gear"
	open_panel()

func header() -> String:
	var inv: Dictionary = main.player.inventory
	return "ember ore %d  bars %d  cutstone %d  wood %d  Gulth %d" % [int(inv.get("ember_ore", 0)), int(inv.get("ember_bar", 0)), int(inv.get("cutstone", 0)), int(inv.get("wood", 0)), int(inv.get("ash_coin", 0))]

func rows() -> Array:
	var out: Array = []
	for r: Dictionary in Bench.recipes():
		if String(r.get("station", "bench")) != "kiln":
			continue
		var id := String(r.id)
		var why := Bench.why_not(main, id)
		var have := int(main.player.inventory.get(id, 0))
		out.append({"id": id, "name": String(r.get("name", Bench.name_of(id))), "info": "pack %d" % have if have > 0 else "",
			"price": Bench.cost_text(r), "enabled": why == "", "color": "#c2552b"})
	out.append_array(gear_rows())
	return out
