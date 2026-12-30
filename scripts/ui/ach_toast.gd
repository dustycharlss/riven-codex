## Achievement / Bestiary toast (batch 8 step d): a small plate at the top centre that eases in over 0.4 s, holds 3 s and eases
## out over 0.6 s (alpha only; one smooth ramp, no flash, no pulse, no motion). Several toasts queue one after another.
## Colours stay under brightness 246. Never takes input.
class_name AchToast
extends Control

const FADE_IN := 0.4
const HOLD := 3.0
const FADE_OUT := 0.6
const Y := 10.0
const H := 22.0
const INK := Color("#3a2a1e")
const LINE := Color("#c9a66b")
const COL := Color("#f1e4c4")

## Toasts wait this long after the scene starts, so they never sit on the opening view or the keyboard hint lines.
var hold_s := 10.0
var _born := 0
var queue: Array = []
var text := ""
var t := 0.0
var _font: Font

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_born = Time.get_ticks_msec()

func push(s: String) -> void:
	if s == text or queue.has(s):
		return
	queue.append(s)
	if text == "" and not held():
		_next()

func held() -> bool:
	return float(Time.get_ticks_msec() - _born) / 1000.0 < hold_s

func _next() -> void:
	if queue.is_empty():
		text = ""
		queue_redraw()
		return
	text = String(queue.pop_front())
	t = 0.0
	queue_redraw()

## 0..1 for the current time: a smooth ramp in, a plateau, a smooth ramp out.
func alpha() -> float:
	if text == "":
		return 0.0
	if t < FADE_IN:
		return smoothstep(0.0, 1.0, t / FADE_IN)
	if t < FADE_IN + HOLD:
		return 1.0
	return smoothstep(0.0, 1.0, 1.0 - (t - FADE_IN - HOLD) / FADE_OUT)

func _process(d: float) -> void:
	if text == "":
		if not queue.is_empty() and not held():
			_next()
		return
	t += d
	if t >= FADE_IN + HOLD + FADE_OUT:
		_next()
		return
	queue_redraw()

func plate() -> Rect2:
	var w := (_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x if _font else 6.0 * text.length()) + 20.0
	var y := Y
	var main := get_tree().get_first_node_in_group("main") if is_inside_tree() else null
	if main and main.get("player"):
		var p: Variant = main.player
		if (p as Node).is_inside_tree() and (p.breath_visible() or (p.burning_t > 0.0 and p.state != Player.S.DEAD)):
			y = Y + 28.0
	return Rect2(roundf(320.0 - w * 0.5), y, roundf(w), H)

func _draw() -> void:
	if text == "":
		return
	var a := alpha()
	var r := plate()
	draw_rect(r, Color(INK.r, INK.g, INK.b, 0.94 * a))
	draw_rect(r, Color(LINE.r, LINE.g, LINE.b, a), false, 1.0)
	draw_string(_font, r.position + Vector2(10, 15), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(COL.r, COL.g, COL.b, a))
