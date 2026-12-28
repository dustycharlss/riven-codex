## 40x40 colour-blind-safe palette chip: mid colour + unique 2-bit pattern + short name (spec §10).
class_name SwatchTile
extends Button

var stops: Array = []
var pattern := "solid"
var short_name := "":
	set(v):
		short_name = v
		_fit_label()
		queue_redraw()
const LABEL_PAD := 4.0   # px each side of the label
var selected := false
const FRAME_PATHS := ["res://assets/ui/swatch_frame_40_normal.png", "res://assets/ui/swatch_frame_40_hover.png",
	"res://assets/ui/swatch_frame_40_selected.png"]
static var FRAMES: Array:   # batch 9 HD: through HD.tex (2x art when present)
	get:
		return FRAME_PATHS.map(func(p: String) -> Texture2D: return HD.tex(p))

func _init() -> void:
	custom_minimum_size = Vector2(40, 40)
	focus_mode = Control.FOCUS_ALL
	clip_contents = true

## Width the full label needs (never under the 40 px base tile).
func label_width() -> float:
	if short_name == "":
		return 0.0
	return get_theme_default_font().get_string_size(short_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x

func _fit_label() -> void:
	custom_minimum_size = Vector2(maxf(40.0, ceilf(label_width() + LABEL_PAD * 2.0)), 40.0)

func _draw() -> void:
	if stops.size() < 4:
		return
	# Squid's swatch frame (refine step 4) as the tile's background, the colour on top inside its 3 px border:
	# brass when selected, one value step on hover, steady
	var fr: Texture2D = FRAMES[2] if selected else (FRAMES[1] if is_hovered() else FRAMES[0])
	draw_texture_rect(fr, Rect2(Vector2.ZERO, size), false)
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
	draw_string(font, Vector2(LABEL_PAD, size.y - 3), short_name, HORIZONTAL_ALIGNMENT_CENTER, size.x - LABEL_PAD * 2.0, 8, Color(0.9, 0.9, 0.95))
