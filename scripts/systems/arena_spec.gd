## Boss-arena dimensions, in tiles, per tile size (data/enemies.json -> embercantor.arena).
## The arena must fit one internal-resolution screen with a fixed camera (no follow, no zoom), so the
## numbers change with the tile size rather than the camera. 16 px = BOSS_01 numbers (32 x 12 clear);
## 32 px = Chaz's ~20 x 11 tiles including walls / floor / ceiling.
class_name ArenaSpec
extends RefCounted

const FALLBACK := {"inner_w": 32, "clear": 12, "platform_x": [8, 24], "platform_w": 3, "platform_top": 4, "gate_h": 4, "column_x": [8, 24], "column_w": 2, "column_h": 6, "band_tiles": 20}

static func for_tile(tile_px: int) -> Dictionary:
	var a: Dictionary = GameData.enemies.get("embercantor", {}).get("arena", {}) if GameData else {}
	var by: Dictionary = a.get("by_tile_px", {})
	return by.get(str(tile_px), FALLBACK)

static func view_px() -> Vector2:
	var a: Dictionary = GameData.enemies.get("embercantor", {}).get("arena", {})
	var v: Array = a.get("view_px", [640, 360])
	return Vector2(float(v[0]), float(v[1]))

## Whole nave (inner + 2 walls, clear + floor row + ceiling row) in px.
static func footprint_px(tile_px: int) -> Vector2:
	var s := for_tile(tile_px)
	return Vector2((int(s.inner_w) + 2) * tile_px, (int(s.clear) + 2) * tile_px)

static func fits_one_screen(tile_px: int) -> bool:
	var f := footprint_px(tile_px)
	var v := view_px()
	return f.x <= v.x and f.y <= v.y
