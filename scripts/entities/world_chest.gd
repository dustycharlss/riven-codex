## A worldgen Gulth chest (WorldGen.chests): sits on its floor cell, closed until the hero opens it (E / touch USE),
## then stays open for good (World.opened_chests). Art: Squid's house chest (closed / open) as the placeholder until
## the biome chest set lands; steady, no glow, no motion.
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
	if _sheet == null and ResourceLoader.exists("res://assets/house/house_32.png"):
		_sheet = load("res://assets/house/house_32.png")
	if _sheet:
		draw_texture_rect_region(_sheet, Rect2(Vector2.ZERO, Vector2(32, 32)), Rect2(Vector2((4 if opened else 3) * 32, 2 * 32), Vector2(32, 32)))
	else:
		draw_rect(Rect2(4, 12, 24, 20), Color8(120, 82, 46))
		draw_rect(Rect2(4, 18, 24, 2), Gulth.COL)

func set_opened(v: bool) -> void:
	opened = v
	queue_redraw()
