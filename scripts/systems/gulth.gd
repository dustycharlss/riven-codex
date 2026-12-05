## Gulth (Chaz / user 2026-11-30 11:41): the gold currency. It replaced ash_coin everywhere the player reads it; the
## item id stays "ash_coin" so every save, recipe, stock list and test keeps working 1:1 (no migration step needed).
class_name Gulth
extends RefCounted

const ID := "ash_coin"
const NAME := "Gulth"
const COL := Color8(242, 209, 107)      # coin gold (<= 246 per channel)
const GLINT := Color8(246, 238, 200)    # one steady highlight pixel: never blinks, never moves
# Squid's Gulth batch (assets/gulth, 2026-11-30 11:48). The world coin shows the still face frame only (comfort: nothing
# animates; Squid's 3-frame spin is the reduce-motion `still_frame` 0 for good).
const ICON := "res://assets/gulth/icons/single/gulth.png"
const HUD16 := "res://assets/gulth/hud/hud_gulth_16.png"
const HUD12 := "res://assets/gulth/hud/hud_gulth_12.png"
const PICKUP := "res://assets/gulth/world/gulth_pickup_16.png"
const CHESTS := "res://assets/gulth/chests/chests_32.png"
const CHEST_ROW := {"cutstone": 0, "ashwood": 1, "frost": 2}   # chests_32.png rows; col 0 closed, col 1 open

static var _tex: Dictionary = {}
static func tex(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex[path]

## Player-facing name for a material id in costs / messages ("ash_coin" -> "Gulth", else the id with spaces).
static func label(id: String) -> String:
	if id == ID:
		return NAME
	if Gear.is_gear(id) or id in Gear.MATERIALS:
		return Gear.name_of(id)
	if Fishing.is_item(id):
		return Fishing.name_of(id)
	if Farming.is_item(id):
		return Farming.name_of(id)
	if Summons.is_staff(id):
		return Summons.name_of(id)
	return id.replace("_", " ")

static func count(p: Player) -> int:
	return int(p.inventory.get(ID, 0)) if p else 0
