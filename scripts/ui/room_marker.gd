## A small steady plaque under the ceiling of a room a trader lives in (Housing): "Peddler's room".
## Drawn in world space, no motion, no glow, no flashing.
class_name RoomMarker
extends Node2D

var text := "Peddler's room"
var camp_key := ""

func _ready() -> void:
	z_index = 3
	add_to_group("room_markers")

func _draw() -> void:
	var f := ThemeDB.fallback_font
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	var r := Rect2(-tw * 0.5 - 6, 0, tw + 12, 13)
	draw_line(Vector2(r.position.x + 4, 0), Vector2(r.position.x + 4, -3), Color("#6b4a2e"), 1.0)   # two hanging cords
	draw_line(Vector2(r.end.x - 4, 0), Vector2(r.end.x - 4, -3), Color("#6b4a2e"), 1.0)
	draw_rect(r, Color("#3a2a1e"))
	draw_rect(r, Color("#c9a66b"), false, 1.0)
	draw_string(f, Vector2(r.position.x + 6, 10), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#ffe0a8"))

## Pixel spot for a room's plaque: the underside of the ceiling above the stand cell (centred on the cell).
static func spot(w: World, stand: Vector2i) -> Vector2:
	var y := stand.y
	while y > 0 and not GameData.is_solid(w.gen.get_t(stand.x, y - 1)) and stand.y - y < 12:
		y -= 1
	return Vector2((stand.x + 0.5) * World.TILE, y * World.TILE + 3)
