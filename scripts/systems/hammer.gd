## Bevel Mallet: cycles slopes and half-blocks on placed and natural solid tiles (docs/design/HAMMER.md).
class_name Hammer
extends RefCounted

const ID := "bevel_mallet"
const TILE := 32.0

## Cycle: full block, then 45° slopes, then low half-ramps, then back to full.
const SHAPES := ["slope45_r", "slope45_l", "slope21_r_lo", "slope21_l_lo"]

## Tile-local collision (origin top-left, y down).
const POLYS := {
	"slope45_r": [Vector2(0, TILE), Vector2(TILE, TILE), Vector2(TILE, 0)],
	"slope45_l": [Vector2(0, 0), Vector2(0, TILE), Vector2(TILE, TILE)],
	"slope21_r_lo": [Vector2(0, TILE), Vector2(TILE, TILE), Vector2(TILE, 14), Vector2(0, TILE)],
	"slope21_l_lo": [Vector2(0, 14), Vector2(0, TILE), Vector2(TILE, TILE), Vector2(0, TILE)],
}

## Existing atlas slots on the terrain sheet (forest / cave / ruin).
const COORDS := {
	"forest": {"slope45_r": Vector2i(6, 1), "slope45_l": Vector2i(7, 1), "slope21_r_lo": Vector2i(0, 2), "slope21_l_lo": Vector2i(3, 2)},
	"cave": {"slope45_r": Vector2i(6, 4), "slope45_l": Vector2i(7, 4), "slope21_r_lo": Vector2i(0, 5), "slope21_l_lo": Vector2i(3, 5)},
	"ruin": {"slope45_r": Vector2i(6, 38), "slope45_l": Vector2i(7, 38), "slope21_r_lo": Vector2i(0, 39), "slope21_l_lo": Vector2i(3, 39)},
}

static func is_mallet(id: String) -> bool:
	return id == ID

static func name_of(id := ID) -> String:
	return "Bevel Mallet" if id == ID else id

static func family_of(tile_id: int) -> String:
	match WorldGen.base_of(tile_id):   # batch 10: a mixed tile bevels as its dominant material
		WorldGen.DIRT, WorldGen.ASH_GRASS, WorldGen.ASH_SOIL, WorldGen.PLANK:
			return "forest"
		WorldGen.STONE, WorldGen.EMBER_ORE, WorldGen.BEDROCK:
			return "cave"
		WorldGen.CUTSTONE:
			return "ruin"
		_:
			return ""

static func coord(family: String, shape: String) -> Vector2i:
	return (COORDS.get(family, {}) as Dictionary).get(shape, Vector2i(-1, -1))

static func poly(shape: String) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p: Vector2 in POLYS.get(shape, []):
		pts.append(p)
	return pts

static func try_shape(p, c: Vector2i) -> bool:
	if p == null or p.world == null:
		return false
	if not is_mallet(String(p.selected_item)):
		return false
	if not p.in_reach(c):
		p.feedback.emit("Too far", Color("#aaaaaa"), p.global_position + Vector2(0, -26))
		return true
	var id: int = int(p.world.get_tile(c))
	if id == WorldGen.AIR or not GameData.is_solid(id):
		p.feedback.emit("Nothing to shape", Color("#aaaaaa"), p.global_position + Vector2(0, -26))
		return true
	if family_of(id) == "":
		p.feedback.emit("The Bevel Mallet can't shape this", Color("#aaaaaa"), p.global_position + Vector2(0, -26))
		return true
	var cur := String(p.world.slopes.get(c, ""))
	var i := SHAPES.find(cur)
	var nxt := ""
	if i < 0:
		nxt = String(SHAPES[0])
	elif i < SHAPES.size() - 1:
		nxt = String(SHAPES[i + 1])
	p.world.set_slope(c, nxt)
	if Sfx.play("ui_click") < 0:
		Sfx.play("pack_pickup")
	return true
