## Achievement / Bestiary toast: styled with Squid's toast_frame_9s + tinted toast_accent_mask_9s.
## Eases in over 0.4 s, holds 3 s, eases out over 0.6 s. Queues strictly BELOW any open menu panel
## (bottom-right) so it never covers panel titles or controls. Never takes input.
class_name AchToast
extends Control

const FADE_IN := 0.4
const HOLD := 3.0
const FADE_OUT := 0.6
const Y := 10.0
const H := 26.0
const INK := Color("#3a2a1e")
const LINE := Color("#c9a66b")
const COL := Color("#f8eed6")

## Toasts wait this long after the scene starts, so they never sit on the opening view or the keyboard hint lines.
var hold_s := 10.0
var _born := 0
var queue: Array = []
var text := ""
var t := 0.0
var _font: Font
var _frame_sb: StyleBoxTexture
var _accent_sb: StyleBoxTexture

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_born = Time.get_ticks_msec()
	_frame_sb = UiSkin.kit_box("toast_frame_9s", Vector4(10, 4, 10, 4))
	_accent_sb = UiSkin.kit_box("toast_accent_mask_9s", Vector4(10, 4, 10, 4), false, true)
	if Settings != null:
		var on_tt := func():
			if not is_instance_valid(self): return
			if _accent_sb:
				_accent_sb.modulate_color = Settings.ui_accent_color()
				queue_redraw()
		Settings.ui_theme_changed.connect(on_tt)
		tree_exiting.connect(func():
			if Settings.ui_theme_changed.is_connected(on_tt):
				Settings.ui_theme_changed.disconnect(on_tt))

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

## Returns the bounding Rect2 of any currently open UI panel (in 1x logical UI units), or empty Rect2 when none is open.
func active_panel_rect() -> Rect2:
	var main := get_tree().get_first_node_in_group("main") if is_inside_tree() else null
	if main == null:
		return Rect2()
	var best := Rect2()
	var names := ["pause_menu", "inventory_ui", "codex_ui", "spellbook", "chart_ui", "shop", "bench_ui", "anvil_ui", "kiln_ui", "alembic_ui", "hearth_ui", "lodging_ui", "quest_ui", "chest_ui"]
	for nm: String in names:
		var node: Variant = main.get(nm)
		if node is Control and (node as Control).visible:
			var r := Rect2()
			if (node as Control).has_method("panel_rect"):
				r = (node as Control).call("panel_rect")
			elif (node as Control).get("_panel") is Control:
				var p: Control = (node as Control).get("_panel")
				r = Rect2(p.position, p.size)
			else:
				r = Rect2(Vector2(60, 20), Vector2(520, 300))
			if r.size.x > 0.0 and r.size.y > 0.0:
				best = r if best.size == Vector2.ZERO else best.merge(r)
	return best

func plate() -> Rect2:
	var vs := UiKit.view_size(self)
	var w := minf(vs.x - 16.0, (_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x if _font else 6.0 * text.length()) + 28.0)
	w = maxf(w, 120.0)
	var open_r := active_panel_rect()
	if open_r.size.x > 0.0 and open_r.size.y > 0.0:
		# Queue strictly BELOW any open panel (bottom-right), never overlapping it
		var x := clampf(open_r.end.x - w, 8.0, vs.x - w - 8.0)
		var y := open_r.end.y + 4.0
		if y + H > vs.y - 2.0:
			# If panel reaches very near bottom, try placing to the right of panel at bottom, else clamp just below panel
			if open_r.end.x + 6.0 + w <= vs.x - 4.0:
				x = open_r.end.x + 6.0
				y = vs.y - H - 6.0
			else:
				y = open_r.end.y + 2.0
		return Rect2(roundf(x), roundf(y), roundf(w), H)
	var y := Y
	var main := get_tree().get_first_node_in_group("main") if is_inside_tree() else null
	if main and main.get("player"):
		var p: Variant = main.player
		if (p as Node).is_inside_tree() and (p.breath_visible() or (p.burning_t > 0.0 and p.state != Player.S.DEAD)):
			y = Y + 28.0
	return Rect2(roundf(vs.x * 0.5 - w * 0.5), y, roundf(w), H)

func _draw() -> void:
	if text == "":
		return
	var a := alpha()
	var r := plate()
	if _frame_sb:
		var pm := Settings.ui_panel_modulate() if Settings != null else Color.WHITE
		_frame_sb.modulate_color = Color(pm.r, pm.g, pm.b, a)
		draw_style_box(_frame_sb, r)
	else:
		draw_rect(r, Color(INK.r, INK.g, INK.b, 0.94 * a))
	if _accent_sb:
		var acc := Settings.ui_accent_color() if Settings != null else LINE
		_accent_sb.modulate_color = Color(acc.r, acc.g, acc.b, a)
		draw_style_box(_accent_sb, r)
	var tc := Settings.ui_text_color(COL) if Settings != null else COL
	draw_string(_font, r.position + Vector2(14, 17), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(tc.r, tc.g, tc.b, a))
