## Shared menu look: dark chrome, 40x40 min targets, 2px light focus ring, text scale from Settings.
class_name UiKit
extends RefCounted

static func make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = int(round(10 * Settings.text_scale))
	var normal := _box(Color(0.10, 0.08, 0.13, 0.95), Color(0.45, 0.35, 0.3, 0.9), 1)
	var hover := _box(Color(0.16, 0.12, 0.2, 0.95), Color(0.75, 0.6, 0.45, 1), 1)
	var pressed := _box(Color(0.28, 0.18, 0.14, 1), Color(0.96, 0.82, 0.53, 1), 2)
	var focus := _box(Color(0, 0, 0, 0), Color(0.95, 0.95, 1.0, 1), 2)
	var disabled := _box(Color(0.07, 0.06, 0.08, 0.8), Color(0.25, 0.25, 0.28, 0.8), 1)
	for t in ["Button", "OptionButton", "CheckBox"]:
		th.set_stylebox("normal", t, normal)
		th.set_stylebox("hover", t, hover)
		th.set_stylebox("pressed", t, pressed)
		th.set_stylebox("hover_pressed", t, pressed)
		th.set_stylebox("focus", t, focus)
		th.set_stylebox("disabled", t, disabled)
	th.set_stylebox("normal", "LineEdit", _box(Color(0.04, 0.03, 0.06, 1), Color(0.5, 0.4, 0.35, 1), 1))
	th.set_stylebox("focus", "LineEdit", focus)
	th.set_stylebox("panel", "Panel", _box(Color(0.05, 0.04, 0.07, 0.8), Color(0.55, 0.42, 0.3, 0.8), 1))
	th.set_constant("separation", "VBoxContainer", 6)
	th.set_constant("separation", "HBoxContainer", 8)
	th.set_constant("h_separation", "HFlowContainer", 8)
	th.set_constant("v_separation", "HFlowContainer", 8)
	th.set_color("font_color", "Label", Color(0.92, 0.9, 0.95))
	th.set_color("font_disabled_color", "Button", Color(0.45, 0.45, 0.5))
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(0.7, 0.55, 0.4)
	grab.content_margin_left = 8
	grab.content_margin_right = 8
	th.set_stylebox("grabber", "VScrollBar", grab)
	th.set_stylebox("grabber_highlight", "VScrollBar", grab)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.1, 0.08, 0.12)
	track.content_margin_left = 8
	track.content_margin_right = 8
	th.set_stylebox("scroll", "VScrollBar", track)
	return preload("res://scripts/ui/ui_skin.gd").apply(th)   # Squid's refine step 4 texture skin (STYLE_RULES §10)

static func _box(bg: Color, border: Color, w: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(w)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

static func button(text: String, cb: Callable, min_size := Vector2(40, 40)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func(): Sfx.play("ui_click"))
	b.pressed.connect(cb)
	return b

static func label(text: String, size := 10, col := Color(0.92, 0.9, 0.95)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", int(round(size * Settings.text_scale)))
	l.add_theme_color_override("font_color", RenderFX.ui_col(col))
	return l

static func draw_backdrop(ci: CanvasItem, size: Vector2) -> void:
	for i in 12:
		ci.draw_rect(Rect2(0, size.y * i / 12.0, size.x, size.y / 12.0 + 1), Color("#0e0a16").lerp(Color("#2a1426"), i / 12.0))

## Save a viewport screenshot for docs (used by --shot=...).
static func save_shot(vp: Viewport, path: String) -> int:
	var img := vp.get_texture().get_image()
	if not path.begins_with("/") and not path.contains("://"):
		path = ProjectSettings.globalize_path("res://") + path
	var err := img.save_png(path)
	print("[shot] -> %s err=%d" % [path, err])
	return err

static func user_args() -> Dictionary:
	var args := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
		elif a.begins_with("--"):
			args[a.substr(2)] = true
	return args
