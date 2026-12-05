## Buff draughts mixed at the Wortalembic (Terraria batch 2 STEP 4). Herbs are worldgen props;
## drinking applies a timed StatusSet buff (existing bars: they only shorten).
class_name Draughts
extends RefCounted

const HERBS := ["ashsprig", "rimefrond", "cinderspore"]
const DEFS := {
	"reedpace": {"name": "Reedpace Draught", "buff": "haste", "duration": 30.0},
	"shellbrew": {"name": "Shellbrew", "buff": "shell", "duration": 30.0},
	"mendwort": {"name": "Mendwort Tea", "buff": "regen", "duration": 20.0},
	"veinlight": {"name": "Veinlight Tincture", "buff": "veinlight", "duration": 45.0},
	"hymnbrew": {"name": "Hymnbrew", "buff": "empower", "duration": 20.0},
	"mossstep": {"name": "Mossstep Draught", "buff": "mossstep", "duration": 45.0},
	"gloamsee": {"name": "Gloamsee Tincture", "buff": "gloamsee", "duration": 60.0},
}
const HERB_NAMES := {
	"ashsprig": "Ashsprig",
	"rimefrond": "Rimefrond",
	"cinderspore": "Cinderspore",
	"veilfrond": "Veilfrond",
	"stillflask": "Stillflask",
}
const VEIN_COLOR := Color8(200, 180, 106)   # #c8b46a, cap 246
const VEIN_RANGE := 24
const COL := {
	"ashsprig": Color8(122, 138, 70),
	"rimefrond": Color8(170, 210, 230),
	"cinderspore": Color8(170, 86, 44),
	"veilfrond": Color8(110, 140, 100),
}

static func is_draught(id: String) -> bool:
	return DEFS.has(id)

static func is_herb(id: String) -> bool:
	return id in HERBS

static func def(id: String) -> Dictionary:
	return DEFS.get(id, {})

static func name_of(id: String) -> String:
	if DEFS.has(id):
		return String(DEFS[id].name)
	return String(HERB_NAMES.get(id, id.replace("_", " ").capitalize()))

## Drink the selected draught. "" on success. Does not reference Player by type (avoids a class cycle).
static func drink(p) -> String:
	if p == null:
		return "Nothing to drink"
	var id := String(p.selected_item)
	if not is_draught(id):
		return "Nothing to drink"
	if int(p.inventory.get(id, 0)) <= 0:
		return "You don't have that"
	var d: Dictionary = DEFS[id]
	p.inventory[id] = int(p.inventory[id]) - 1
	if int(p.inventory[id]) <= 0:
		p.inventory.erase(id)
	p.status.apply(String(d.buff), float(d.duration))
	if p.has_method("pack"):
		p.pack()
	if Sfx.play("shop_buy") < 0:
		Sfx.play("ui_click")
	return ""
