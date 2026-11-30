## Gulth (Chaz / user 2026-11-30 11:41): the gold currency. It replaced ash_coin everywhere the player reads it; the
## item id stays "ash_coin" so every save, recipe, stock list and test keeps working 1:1 (no migration step needed).
class_name Gulth
extends RefCounted

const ID := "ash_coin"
const NAME := "Gulth"
const COL := Color8(242, 209, 107)      # coin gold (<= 246 per channel)
const GLINT := Color8(246, 238, 200)    # one steady highlight pixel: never blinks, never moves

## Player-facing name for a material id in costs / messages ("ash_coin" -> "Gulth", else the id with spaces).
static func label(id: String) -> String:
	if id == ID:
		return NAME
	if Gear.is_gear(id) or id in Gear.MATERIALS:
		return Gear.name_of(id)
	return id.replace("_", " ")

static func count(p: Player) -> int:
	return int(p.inventory.get(ID, 0)) if p else 0
