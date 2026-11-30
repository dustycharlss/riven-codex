## 40x40 colour-blind-safe palette chip: mid colour + unique 2-bit pattern + short name (spec §10).
class_name SwatchTile
extends Button

var stops: Array = []
var pattern := "solid"
var short_name := ""
var selected := false

func _init() -> void:
	custom_minimum_size = Vector2(40, 40)
	focus_mode = Control.FOCUS_ALL
	clip_contents = true

func _draw() -> void:
	if stops.size() < 4:
		return
	var r := Rect2(Vector2(3, 3), size - Vector2(6, 14))
	draw_rect(r, stops[2])
	var dark: Color = stops[0]
	var light: Color = stops[3]
	for y in range(int(r.position.y), int(r.end.y)):
		for x in range(int(r.position.x), int(r.end.x)):
			var lx := x - int(r.position.x)
			var ly := y - int(r.position.y)
			var on := false
			var use_light := false
			match pattern:
				"dots": on = lx % 6 == 2 and ly % 6 == 2
				"stripes": on = (lx + ly) % 6 == 0
				"cross_hatch", "crosshatch": on = (lx + ly) % 6 == 0 or (lx - ly + 60) % 6 == 0
				"diamond": on = (absi(lx % 8 - 4) + absi(ly % 8 - 4)) == 3
				"plus": on = (lx % 8 == 4 and ly % 8 > 1 and ly % 8 < 7) or (ly % 8 == 4 and lx % 8 > 1 and lx % 8 < 7)
				"bars": on = lx % 5 == 0
				"check":
					on = ((lx / 4) + (ly / 4)) % 2 == 0
					use_light = true
			if on:
				draw_rect(Rect2(x, y, 1, 1), light if use_light else dark)
	var font := get_theme_default_font()
	draw_string(font, Vector2(3, size.y - 3), short_name, HORIZONTAL_ALIGNMENT_LEFT, size.x - 6, 8, Color(0.9, 0.9, 0.95))
	if selected:
		draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), Color(1, 0.9, 0.6), false, 2.0)
