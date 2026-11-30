## Inventory (V, touch PACK): the pack, the gear you carry and the six worn slots, in the shared ListPanel frame
## (tabs 72x40, rows 44 px, Confirm 96x40, Close 40x40: every target >= 40 px). Tap / click a row: its steady stat
## line shows in the row and in the right column (no flash, no motion); hover shows the same text as a tooltip.
## Confirm = Select (pack) / Equip (gear) / Take off (worn). The compass row adds one 96x40 toggle for its arrow.
class_name InventoryPanel
extends ListPanel

const SLOT_LABEL := {"head": "Head", "body": "Body", "feet": "Feet", "trinket_1": "Trinket 1", "trinket_2": "Trinket 2", "trinket_3": "Trinket 3"}
var _compass_btn: Button

func _ready() -> void:
	skin = "bench"
	super._ready()
	set_tabs(["worn", "gear", "pack"], 14)
	_title.text = "Inventory"
	for c: Control in [_minus, _plus, _qty_lbl]:
		c.visible = false   # one of each: no quantity here
	_compass_btn = _button("", Vector2(COL_X + 2, PANEL.y - 96), Vector2(96, 40))
	_compass_btn.add_theme_font_size_override("font_size", 8)
	_compass_btn.pressed.connect(_toggle_compass)
	_compass_btn.visible = false

func open_inventory(t := "worn") -> void:
	tab = t
	open_panel()

func header() -> String:
	var ch: CharacterData = main.player.character
	return "Trinket slots %d / 3%s" % [Gear.trinket_slots(ch), "" if Gear.boss_beaten(ch) else "  ·  the 3rd opens after the first boss"]

func rows() -> Array:
	var out: Array = []
	var p: Player = main.player
	var ch: CharacterData = p.character
	match tab:
		"worn":
			for slot: String in Gear.SLOTS:
				var id := String(ch.gear.get(slot, ""))
				var open := Gear.slot_open(ch, slot)
				var nm := "%s: %s" % [SLOT_LABEL[slot], Gear.name_of(id) if id != "" else ("locked" if not open else "empty")]
				var info := Gear.stat_line(id) if id != "" else ("Opens after the first boss" if not open else "Equip from the Gear tab")
				out.append({"id": slot, "name": nm, "info": info, "price": "", "enabled": id != "" and open, "icon_id": id, "color": _col(id)})
		"gear":
			var keys := p.inventory.keys().filter(func(k): return Gear.is_gear(String(k)) and int(p.inventory[k]) > 0)
			keys.sort()
			for id: String in keys:
				var why := _equip_why(id)
				out.append({"id": id, "name": "%s x%d" % [Gear.name_of(id), int(p.inventory[id])], "info": Gear.stat_line(id) if why == "" else why,
					"price": String(Gear.def(id).slot).capitalize(), "enabled": why == "", "color": _col(id)})
		_:
			var keys2 := p.inventory.keys().filter(func(k): return not Gear.is_gear(String(k)) and int(p.inventory[k]) > 0)
			keys2.sort()
			for id: String in keys2:
				out.append({"id": id, "name": Gear.name_of(id) if id in Gear.MATERIALS else String(id).capitalize(), "info": ("selected" if id == p.selected_item else "x%d" % int(p.inventory[id])),
					"price": "x%d" % int(p.inventory[id]), "enabled": _selectable(id), "color": _col(id)})
	return out

## Worn tab: Squid's 48 px slot frames (assets/ui/equip: empty / filled / selected / locked, steady) with the piece's
## 32 px icon at icon_rect (8, 8); those rows are 52 px tall. Other tabs keep the shared 44 px rows.
func _row_button(r: Dictionary) -> Button:
	var b := super._row_button(r)
	if tab != "worn":
		return b
	var slot := String(r.id)
	var id := String(r.get("icon_id", ""))
	var state := "locked" if not Gear.slot_open(main.player.character, slot) else ("selected" if slot == sel else ("filled" if id != "" else "empty"))
	var frame_t := ui_tex("res://assets/ui/equip/slot_%s_48_%s.png" % [slot, state])
	if frame_t == null:
		return b
	b.custom_minimum_size = Vector2(ROW_W, 52)
	for c: Node in b.get_children():
		if c is Label:
			(c as Label).position += Vector2(12, 4)
			(c as Label).size.x -= 12
			(c as Label).clip_text = true
		elif c is Control and (c as Control).position == Vector2(6, 6):
			c.queue_free()   # the shared 32 px icon slot: replaced by the frame + icon below
	var fr := _icon_rect(frame_t, Vector2(48, 48))
	fr.position = Vector2(4, 2)
	b.add_child(fr)
	var it := icon_tex(id)
	if it:
		var ic := _icon_rect(it, Vector2(32, 32))
		ic.position = Vector2(12, 10)
		b.add_child(ic)
	return b

func _col(id: String) -> String:
	if Gear.is_gear(id):
		return String((Gear.def(id).get("icon", ["#6b5a48"]) as Array)[0])
	var m: Dictionary = GameData.gear.get("materials", {}).get(id, {})
	return String((m.get("icon", ["#6b5a48"]) as Array)[0])

func _selectable(id: String) -> bool:
	return GameData.placeable.has(id) or World.BACK_WALL_ITEMS.has(id) or (main.raids != null and id in RaidDirector.KITS)

## Why `id` can't go on right now ("" = it can).
func _equip_why(id: String) -> String:
	var ch: CharacterData = main.player.character
	if String(Gear.def(id).slot) == "trinket":
		if Gear.is_worn(ch, id):
			return "Already wearing one (no doubles)"
		var free := false
		for i in range(1, Gear.trinket_slots(ch) + 1):
			free = free or String(ch.gear.get("trinket_%d" % i, "")) == ""
		if not free:
			return "Trinket slots full: take one off first"
	return ""

func select(id: String) -> void:
	super.select(id)
	var gid := id if Gear.is_gear(id) else String(main.player.character.gear.get(id, ""))
	msg = Gear.stat_line(gid) if gid != "" else ""
	refresh()

func refresh() -> void:
	super.refresh()
	if not visible:
		return
	_confirm.text = {"worn": "Take off", "gear": "Equip"}.get(tab, "Select")
	var p: Player = main.player
	var cmp := tab == "worn" and Gear.is_worn(p.character, "pathfinder_compass")
	_compass_btn.visible = cmp
	if cmp:
		_compass_btn.text = "Arrow: %s" % Settings.compass_mode

func do_confirm(t: String, id: String, _q: int) -> String:
	var p: Player = main.player
	match t:
		"worn":
			var e := Gear.unequip(p, id)
			return e if e != "" else "Took it off: it is in your pack."
		"gear":
			var e2 := Gear.equip(p, id)
			if e2 == "":
				sel = ""
				return "Wearing %s. %s" % [Gear.name_of(id), Gear.stat_line(id)]
			return e2
		_:
			p.selected_item = id
			return "Selected %s." % id
	return ""

func _toggle_compass() -> void:
	var order := ["home", "biome", "off"]
	Settings.compass_mode = order[(order.find(Settings.compass_mode) + 1) % order.size()]
	Settings.save_cfg()
	refresh()
