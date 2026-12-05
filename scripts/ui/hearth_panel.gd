class_name HearthPanel
extends BenchPanel
## Ashhearth: cooking station. Same list panel as the bench / Wortalembic. Food buffs
## land in a separate well-fed slot (draughts stay on StatusSet).

func _ready() -> void:
	super._ready()
	for t: String in _tab_btns:
		(_tab_btns[t] as Button).visible = t == "gear"
	(_tab_btns["gear"] as Button).position.x = 14.0
	(_tab_btns["gear"] as Button).text = "Cook"


func gear_station() -> String:
	return "hearth"


func open_hearth() -> void:
	hand_only = false
	_title.text = "Ashhearth"
	tab = "gear"
	for t: String in _tab_btns:
		(_tab_btns[t] as Button).visible = t == "gear"
	open_panel()


func header() -> String:
	var inv: Dictionary = main.player.inventory
	return "embergrain %d  rimeleek %d  cinderpod %d  veilshoot %d  siltgrain %d" % [
		int(inv.get("embergrain", 0)), int(inv.get("rimeleek", 0)), int(inv.get("cinderpod", 0)),
		int(inv.get("veilshoot", 0)), int(inv.get("siltgrain", 0))]


func rows() -> Array:
	var out: Array = []
	for r: Dictionary in Bench.recipes():
		if String(r.get("station", "bench")) != "hearth":
			continue
		var id := String(r.id)
		var why := Bench.why_not(main, id)
		var have := int(main.player.inventory.get(id, 0))
		var line := String(Farming.food(id).get("line", ""))
		out.append({
			"id": id,
			"name": String(r.get("name", Bench.name_of(id))),
			"info": line if line != "" else ("pack %d" % have if have > 0 else ""),
			"price": Bench.cost_text(r),
			"enabled": why == "",
			"color": "#c8b46a",
		})
	return out


func confirm_label() -> String:
	return "Cook"


func _max_qty(id: String) -> int:
	if id == "" or not Farming.is_food(id):
		return 1
	var n := 1
	while n < 20 and Bench.why_not(main, id, n + 1) == "":
		n += 1
	return n
