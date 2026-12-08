## A worldgen Gulth chest (WorldGen.chests): sits on its floor cell, closed until the hero opens it (E / touch USE),
## then stays open for good (World.opened_chests). Art: Squid's biome chest set (assets/gulth/chests, closed / open per
## Cutstone / Ashwood / Frost); the house chest stays as the fallback. Steady, no glow, no motion.
class_name WorldChest
extends Node2D

var cell := Vector2i.ZERO
var data: Dictionary = {}
var opened := false
static var _sheet: Texture2D

func _ready() -> void:
	add_to_group("world_chests")
	z_index = 2
	position = Vector2(cell * World.TILE)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

static func key_of(c: Vector2i) -> String:
	return "%d,%d" % [c.x, c.y]

func rect() -> Rect2:
	return Rect2(position, Vector2(World.TILE, World.TILE))

func _draw() -> void:
	var gs := Gulth.tex(Gulth.CHESTS)
	if gs:   # Squid's biome chests: row by biome (Cutstone / Ashwood / Frost), col 0 closed, col 1 open; same footprint
		var row := int(Gulth.CHEST_ROW.get(String(data.get("biome", "cutstone")), 0))
		draw_texture_rect_region(gs, Rect2(Vector2.ZERO, Vector2(32, 32)), Rect2(Vector2((1 if opened else 0) * 32, row * 32), Vector2(32, 32)))
		return
	if _sheet == null and ResourceLoader.exists("res://assets/house/house_32.png"):
		_sheet = HD.tex("res://assets/house/house_32.png")
	if _sheet:
		draw_texture_rect_region(_sheet, Rect2(Vector2.ZERO, Vector2(32, 32)), Rect2(Vector2((4 if opened else 3) * 32, 2 * 32), Vector2(32, 32)))
	else:
		draw_rect(Rect2(4, 12, 24, 20), Color8(120, 82, 46))
		draw_rect(Rect2(4, 18, 24, 2), Gulth.COL)

func set_opened(v: bool) -> void:
	opened = v
	queue_redraw()
