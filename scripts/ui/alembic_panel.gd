## Wortalembic: alchemy station (stillflasks and draughts). Same list panel as the bench / Emberkiln.
class_name AlembicPanel
extends BenchPanel

func _ready() -> void:
	super._ready()
	for t: String in _tab_btns:
		(_tab_btns[t] as Button).visible = t == "gear"
	(_tab_btns["gear"] as Button).position.x = 14.0
	(_tab_btns["gear"] as Button).text = "Still"

func gear_station() -> String:
	return "alembic"

func open_alembic() -> void:
	hand_only = false
	_title.text = "Wortalembic"
	tab = "gear"
	for t: String in _tab_btns:
		(_tab_btns[t] as Button).visible = t == "gear"
	open_panel()

func header() -> String:
	var inv: Dictionary = main.player.inventory
	return "flasks %d  ashsprig %d  rimefrond %d  cinderspore %d  resin %d" % [
		int(inv.get("stillflask", 0)), int(inv.get("ashsprig", 0)), int(inv.get("rimefrond", 0)),
		int(inv.get("cinderspore", 0)), int(inv.get("ember_resin", 0))]

func rows() -> Array:
	var out: Array = []
	for r: Dictionary in Bench.recipes():
		if String(r.get("station", "bench")) != "alembic":
			continue
		var id := String(r.id)
		var why := Bench.why_not(main, id)
		var have := int(main.player.inventory.get(id, 0))
		out.append({"id": id, "name": String(r.get("name", Bench.name_of(id))), "info": "pack %d" % have if have > 0 else "",
			"price": Bench.cost_text(r), "enabled": why == "", "color": "#c8b46a"})
	return out
