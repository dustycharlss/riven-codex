## PACK recipe browser (Guide-style): what makes this item, and what this item makes.
## Opened from the Inventory Recipes toggle, then a tap / click on a stack. Every target is 40 px; works on touch.
class_name RecipeGuide
extends ListPanel

var item_id := ""
var _trail: Array = []   # previous ids, for Back

func _ready() -> void:
	skin = "bench"
	super._ready()
	set_tabs(["guide"], 14)   # no tabs: one list, Back + Close already on the panel
	for b in _tab_btns.values():
		b.visible = false
	for c: Control in [_minus, _plus, _qty_lbl]:
		c.visible = false
	_confirm.text = "Open"
	var back := _button("Back", Vector2(_confirm.position.x - 104, _confirm.position.y), Vector2(96, 40))
	ListPanel.kit_compact(back, false, true)
	back.pressed.connect(go_back)
	back.tooltip_text = "Previous item"

func open_item(id: String, push := true) -> void:
	if id == "":
		return
	if push and item_id != "" and item_id != id:
		_trail.append(item_id)
	item_id = id
	_title.text = RecipeBook.display_name(id)
	tab = "gear"
	open_panel()
	refresh()

func header() -> String:
	if item_id == "":
		return "Tap an item in the pack (Recipes is on)"
	var src := RecipeBook.sources(item_id)
	var used := RecipeBook.uses(item_id)
	if src.is_empty() and used.is_empty():
		return "No recipes use or make this."
	return "Tap a row to follow it · Back returns"

func rows() -> Array:
	var out: Array = []
	if item_id == "":
		return out
	var src := RecipeBook.sources(item_id)
	if src.is_empty():
		out.append({"id": "", "name": "Not crafted", "info": "Found, dropped, or gathered", "price": "", "enabled": false, "color": "#8a6a4a"})
	for r: Dictionary in src:
		if String(r.get("station", "")) == "found":
			out.append({"id": "", "name": String(r.get("info", "Found (super rare)")),
				"info": "Not crafted", "price": "", "enabled": false, "color": "#c8a070"})
			continue
		out.append({"id": String(r.id), "name": "Made at %s" % RecipeBook.station_name(String(r.station)),
			"info": RecipeBook.display_name(String(r.id)), "price": _cost(r), "enabled": false, "color": "#c8a070"})
		for k: String in (r.craft as Dictionary).keys():
			out.append({"id": k, "name": "  %d %s" % [int(r.craft[k]), RecipeBook.display_name(k)],
				"info": "ingredient · tap to see this", "price": "", "enabled": true, "color": "#8a6a4a"})
	var used := RecipeBook.uses(item_id)
	if used.is_empty():
		out.append({"id": "", "name": "Used in nothing", "info": "", "price": "", "enabled": false, "color": "#8a6a4a"})
	else:
		out.append({"id": "", "name": "Used in", "info": "%d recipe(s)" % used.size(), "price": "", "enabled": false, "color": "#c8a070"})
		for r2: Dictionary in used:
			out.append({"id": String(r2.id), "name": RecipeBook.display_name(String(r2.id)),
				"info": "at %s · %s" % [RecipeBook.station_name(String(r2.station)), _cost(r2)], "price": "", "enabled": true, "color": "#8a6a4a"})
	return out

func _cost(r: Dictionary) -> String:
	var parts: Array = []
	for k: String in (r.craft as Dictionary).keys():
		parts.append("%d %s" % [int(r.craft[k]), RecipeBook.display_name(k)])
	return ", ".join(parts)

func _row_pressed(id: String) -> void:
	if drag_moved:
		refresh()
		return
	select(id)
	if id != "" and id != item_id:
		open_item(id, true)

func do_confirm(_t: String, id: String, _q: int) -> String:
	if id == "" or id == item_id:
		return ""
	open_item(id, true)
	return ""

func go_back() -> void:
	if _trail.is_empty():
		close_panel()
		return
	var prev: String = _trail.pop_back()
	open_item(prev, false)
