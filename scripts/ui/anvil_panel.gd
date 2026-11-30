## The Tinker's Anvil (tier-2 gear, data/gear.json station "anvil"): the bench panel with one Gear tab.
class_name AnvilPanel
extends BenchPanel

func _ready() -> void:
	super._ready()
	for t: String in _tab_btns:
		(_tab_btns[t] as Button).visible = t == "gear"
	(_tab_btns["gear"] as Button).position.x = 14.0
	for c: Control in [_minus, _plus, _qty_lbl]:
		c.visible = false   # gear is made one at a time

func gear_station() -> String:
	return "anvil"

func open_anvil() -> void:
	hand_only = false
	_title.text = "Tinker's Anvil"
	tab = "gear"
	for t: String in _tab_btns:
		(_tab_btns[t] as Button).visible = t == "gear"
	open_panel()

func header() -> String:
	var inv: Dictionary = main.player.inventory
	return "rime %d  resin %d  cutstone %d  ember %d  wood %d  Gulth %d" % [int(inv.get("rime_shard", 0)), int(inv.get("ember_resin", 0)), int(inv.get("cutstone", 0)), int(inv.get("ember_ore", 0)), int(inv.get("wood", 0)), int(inv.get("ash_coin", 0))]
