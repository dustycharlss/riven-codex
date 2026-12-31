## Shared menu look & component kit: Squid's 2x UI kit (TILE 9-slice, 3-layer buttons, 48 px min touch targets,
## tinted grayscale masks, <150 ms fade+slide / Comfort instant cut, focus traversal).
class_name UiKit
extends RefCounted

const MIN_TOUCH_H := 48.0
const ANIM_SEC := 0.12   # < 150 ms fade + slide; 0.0 s instant cut under Reduced Motion / Comfort

static func make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = int(round(10 * Settings.text_scale))
	th.set_constant("separation", "VBoxContainer", 6)
	th.set_constant("separation", "HBoxContainer", 8)
	th.set_constant("h_separation", "HFlowContainer", 8)
	th.set_constant("v_separation", "HFlowContainer", 8)
	return UiSkin.apply(th)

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

static func view_size(node: Node) -> Vector2:
	if node and node.is_inside_tree():
		var vs := HD.view_size(node.get_viewport())
		return Vector2(maxf(vs.x, 640.0), 360.0)
	return Vector2(640.0, 360.0)

static func center_pos(node: Node, panel_size: Vector2, bottom_reserve := 36.0) -> Vector2:
	var vs := view_size(node)
	var x := roundf((vs.x - panel_size.x) * 0.5)
	var max_y := maxf(6.0, vs.y - bottom_reserve - panel_size.y)
	var y := clampf(roundf((vs.y - panel_size.y) * 0.5), 6.0, max_y)
	return Vector2(x, y)

## 3-layer kit button (Layer 1: plate StyleBox, Layer 2: frame + tinted accent + focus glow NinePatchRects, Layer 3: icon + text).
## All buttons enforce >= 48 px min touch height; pressed sinks +1 lu (+2 px at 2x).
static func kit_button(text: String, cb: Callable, min_size := Vector2(140, MIN_TOUCH_H), wood := false, icon_id := "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_size.x, maxf(min_size.y, MIN_TOUCH_H))
	b.focus_mode = Control.FOCUS_ALL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT if icon_id != "" else HORIZONTAL_ALIGNMENT_CENTER
	if wood:
		b.theme_type_variation = &"WoodButton"
	if icon_id != "":
		var ico := UiSkin.kit_tex("icon_" + icon_id)
		if ico:
			b.icon = ico
			b.expand_icon = false
	decorate_button(b)
	b.pressed.connect(func(): Sfx.play("ui_click"))
	if cb.is_valid():
		b.pressed.connect(cb)
	return b

## Attach Layer 2 overlays (frame, tinted accent mask, focus glow mask) to a Button and track its 4 visual states.
static func decorate_button(b: Button) -> void:
	if b.get_node_or_null("_kit_frame") != null:
		return
	var frame := UiSkin.make_nine_patch("btn_frame_normal", false)
	frame.name = "_kit_frame"
	b.add_child(frame)
	var accent := UiSkin.make_nine_patch("btn_frame_accent_mask_normal", true)
	accent.name = "_kit_accent"
	b.add_child(accent)
	var glow := UiSkin.make_nine_patch("btn_focus_glow_mask", true)
	glow.name = "_kit_focus"
	glow.visible = false
	b.add_child(glow)
	var sync := func():
		if not is_instance_valid(b):
			return
		var state := "normal"
		if b.disabled:
			state = "disabled"
		elif b.button_pressed or b.is_pressed():
			state = "pressed"
		elif b.has_focus() or b.is_hovered():
			state = "focused"
		frame.texture = UiSkin.kit_tex("btn_frame_" + state)
		accent.texture = UiSkin.kit_tex("btn_frame_accent_mask_" + state)
		accent.visible = state != "disabled"
		glow.visible = (b.has_focus() or b.is_hovered()) and not b.disabled
	b.focus_entered.connect(sync)
	b.focus_exited.connect(sync)
	b.mouse_entered.connect(sync)
	b.mouse_exited.connect(sync)
	b.button_down.connect(sync)
	b.button_up.connect(sync)
	b.toggled.connect(func(_v: bool): sync.call())
	sync.call()

## Standard Button helper (upgraded to 3-layer kit button with >= 48 px touch target).
static func button(text: String, cb: Callable, min_size := Vector2(48, MIN_TOUCH_H)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func(): Sfx.play("ui_click"))
	if cb.is_valid():
		b.pressed.connect(cb)
	return b

## 48x48 close button using Squid's btn_close_* states + tinted accent mask.
static func close_button(cb: Callable) -> Button:
	var b := Button.new()
	b.text = ""
	b.custom_minimum_size = Vector2(MIN_TOUCH_H, MIN_TOUCH_H)
	b.size = Vector2(MIN_TOUCH_H, MIN_TOUCH_H)
	b.focus_mode = Control.FOCUS_ALL
	b.tooltip_text = "Close"
	var sb_n := UiSkin.kit_box("btn_close_normal", Vector4.ZERO, false)
	var sb_f := UiSkin.kit_box("btn_close_focused", Vector4.ZERO, false)
	var sb_p := UiSkin.kit_box("btn_close_pressed", Vector4.ZERO, true)
	var sb_d := UiSkin.kit_box("btn_close_disabled", Vector4.ZERO, false)
	b.add_theme_stylebox_override("normal", sb_n)
	b.add_theme_stylebox_override("hover", sb_f)
	b.add_theme_stylebox_override("pressed", sb_p)
	b.add_theme_stylebox_override("hover_pressed", sb_p)
	b.add_theme_stylebox_override("disabled", sb_d)
	b.add_theme_stylebox_override("focus", UiSkin.kit_box("selection_outline_mask_9s", Vector4.ZERO, false, true))
	var acc := TextureRect.new()
	acc.name = "_close_accent"
	acc.texture = UiSkin.kit_tex("btn_close_accent_mask")
	acc.set_anchors_preset(Control.PRESET_FULL_RECT)
	acc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	acc.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	acc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	acc.self_modulate = Settings.ui_accent_color() if Settings != null else UiSkin.BRASS_HI
	if Settings != null:
		Settings.watch_ui(acc, "accent")
	b.add_child(acc)
	b.pressed.connect(func(): Sfx.play("ui_click"))
	if cb.is_valid():
		b.pressed.connect(cb)
	return b

## Framed 9-slice TILE panel with tinted accent overlay, top title banner, and optional 48x48 close button.
static func framed_panel(panel_size: Vector2, title_text := "", on_close: Callable = Callable(), parchment := false) -> Panel:
	var p := Panel.new()
	p.size = panel_size
	p.custom_minimum_size = panel_size
	var style := UiSkin.kit_box("panel_parchment_9s" if parchment else "panel_darkstone_9s", Vector4(12, 12, 12, 12))
	p.add_theme_stylebox_override("panel", style)
	if not parchment and Settings != null:
		p.self_modulate = Settings.ui_panel_modulate()
		Settings.watch_ui(p, "panel")

	var acc := UiSkin.make_nine_patch("panel_accent_mask_9s", true)
	acc.name = "_panel_accent"
	p.add_child(acc)

	if title_text != "":
		var bw := clampf(float(title_text.length()) * 9.0 + 76.0, 148.0, panel_size.x - 110.0)
		var bh := 32.0
		var banner := UiSkin.make_nine_patch("title_banner_9s", false)
		banner.name = "_title_banner"
		banner.set_anchors_preset(Control.PRESET_TOP_LEFT)
		banner.position = Vector2(roundf((panel_size.x - bw) * 0.5), -14.0)
		banner.size = Vector2(bw, bh)
		p.add_child(banner)
		var b_acc := UiSkin.make_nine_patch("title_banner_accent_mask_9s", true)
		banner.add_child(b_acc)
		var tl := label(title_text, 12, Settings.ui_text_color(UiSkin.CREAM) if Settings != null else UiSkin.CREAM)
		tl.name = "_title_label"
		tl.set_anchors_preset(Control.PRESET_FULL_RECT)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		banner.add_child(tl)

	if on_close.is_valid():
		var cb := close_button(on_close)
		cb.name = "_close_btn"
		cb.position = Vector2(panel_size.x - MIN_TOUCH_H - 6.0, 6.0)
		p.add_child(cb)
	return p

## Kit tab button (tab_active_9s + tinted accent mask / tab_inactive_9s, TILE).
static func kit_tab(text: String, active: bool, cb: Callable, min_w := 88.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, MIN_TOUCH_H)
	b.focus_mode = Control.FOCUS_ALL
	var pad := Vector4(8, 4, 8, 4)
	var sb_act := UiSkin.kit_box("tab_active_9s", pad, false)
	var sb_inact := UiSkin.kit_box("tab_inactive_9s", pad, false)
	b.add_theme_stylebox_override("normal", sb_act if active else sb_inact)
	b.add_theme_stylebox_override("hover", sb_act)
	b.add_theme_stylebox_override("pressed", sb_act)
	b.add_theme_stylebox_override("focus", UiSkin.kit_box("selection_outline_mask_9s", Vector4.ZERO, false, true))
	var col := (Settings.ui_text_color(UiSkin.CREAM) if active else UiSkin.CREAM_S) if Settings != null else UiSkin.CREAM
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", UiSkin.CREAM)
	if active:
		var acc := UiSkin.make_nine_patch("tab_active_accent_mask_9s", true)
		acc.name = "_tab_accent"
		b.add_child(acc)
	b.pressed.connect(func(): Sfx.play("ui_click"))
	if cb.is_valid():
		b.pressed.connect(cb)
	return b

## The slider keeps its compact drawing, while its hit area covers the whole 50 px row, including the label.
class KitSlider extends HSlider:
	func hit_rect() -> Rect2:
		var root := get_parent() as Control
		if root == null:
			return Rect2(Vector2.ZERO, size)
		return Rect2(-position, Vector2(maxf(size.x, root.size.x), maxf(size.y + position.y, root.size.y)))

	func _has_point(point: Vector2) -> bool:
		return hit_rect().has_point(point)

## Textured slider with ticks, live value readout, tinted fill mask, and keyboard/controller/touch support.
## Returns Dictionary { "root": Control, "slider": HSlider, "value_label": Label }.
static func kit_slider(title: String, min_v: float, max_v: float, step_v: float, cur_v: float, fmt: Callable, on_change: Callable, width := 220.0) -> Dictionary:
	var root := Control.new()
	root.custom_minimum_size = Vector2(width, 50)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := label(title, 9, Settings.ui_text_color(UiSkin.CREAM) if Settings != null else UiSkin.CREAM)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(lbl)
	var val_lbl := label(String(fmt.call(cur_v)) if fmt.is_valid() else str(cur_v), 9, Settings.ui_accent_color() if Settings != null else UiSkin.BRASS_HI)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(val_lbl)

	var s := KitSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step_v
	s.value = cur_v
	s.focus_mode = Control.FOCUS_ALL
	s.custom_minimum_size = Vector2(width, 40)
	s.set_meta("touch_hit_expanded", true)
	s.add_theme_stylebox_override("slider", UiSkin.kit_box("slider_track_9s", Vector4(6, 5, 6, 5)))
	var fill_sb := UiSkin.kit_box("slider_fill_mask_9s", Vector4(6, 5, 6, 5), false, true)
	s.add_theme_stylebox_override("grabber_area", fill_sb)
	s.add_theme_stylebox_override("grabber_area_highlight", fill_sb)
	s.add_theme_icon_override("grabber", UiSkin.kit_tex("slider_knob_normal"))
	s.add_theme_icon_override("grabber_highlight", UiSkin.kit_tex("slider_knob_pressed"))
	if Settings != null:
		Settings.watch_ui(s, "slider", [fill_sb, val_lbl])
	s.value_changed.connect(func(v: float):
		val_lbl.text = String(fmt.call(v)) if fmt.is_valid() else str(v)
		if on_change.is_valid():
			on_change.call(v))
	root.add_child(s)
	s.position = Vector2(0, 10)
	s.size = Vector2(width, 40)
	root.add_child(top)
	top.position = Vector2.ZERO
	top.size = Vector2(width, 13)

	# Tick strip directly under the slider track, behind the knob.
	var ticks := Control.new()
	ticks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ticks.show_behind_parent = true
	ticks.position = Vector2.ZERO
	ticks.size = Vector2(width, 40)
	var minor_tex := UiSkin.kit_tex("slider_tick")
	var major_tex := UiSkin.kit_tex("slider_tick_major")
	ticks.draw.connect(func():
		var count := 9
		var pad_x := 8.0
		var span := maxf(1.0, ticks.size.x - pad_x * 2.0)
		for i in count:
			var tx := pad_x + span * (float(i) / float(count - 1))
			var is_major := (i == 0 or i == 4 or i == count - 1)
			var tex := major_tex if is_major else minor_tex
			if tex:
				var sz := Vector2(3.0, 6.0) if is_major else Vector2(2.0, 4.0)
				ticks.draw_texture_rect(tex, Rect2(Vector2(tx - sz.x * 0.5, roundf(ticks.size.y * 0.5) + 9.0), sz), false))
	s.add_child(ticks)
	root.resized.connect(func():
		top.size.x = root.size.x
		s.size.x = root.size.x
		ticks.size.x = root.size.x)
	return {"root": root, "slider": s, "value_label": val_lbl, "label": lbl}

## Menu open animation: < 150 ms fade + 8 lu slide, or instant cut under Reduced Motion / Comfort.
static func animate_open(panel: Control, target_pos: Vector2) -> void:
	if not is_instance_valid(panel):
		return
	var prev: Variant = panel.get_meta("_ui_tween") if panel.has_meta("_ui_tween") else null
	if prev is Tween and (prev as Tween).is_valid():
		(prev as Tween).kill()
	if Settings != null and Settings.comfort():
		panel.position = target_pos
		panel.modulate.a = 1.0
		panel.set_meta("_last_anim_sec", 0.0)
		return
	panel.position = target_pos + Vector2(0.0, 8.0)
	panel.modulate.a = 0.0
	var tw := panel.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(panel, "position", target_pos, ANIM_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, ANIM_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	panel.set_meta("_ui_tween", tw)
	panel.set_meta("_last_anim_sec", ANIM_SEC)

## Menu close animation: < 150 ms fade + slide, or instant cut under Reduced Motion / Comfort.
static func animate_close(panel: Control, on_done: Callable) -> void:
	if not is_instance_valid(panel):
		if on_done.is_valid():
			on_done.call()
		return
	var prev: Variant = panel.get_meta("_ui_tween") if panel.has_meta("_ui_tween") else null
	if prev is Tween and (prev as Tween).is_valid():
		(prev as Tween).kill()
	if Settings != null and Settings.comfort():
		panel.modulate.a = 1.0
		panel.set_meta("_last_anim_sec", 0.0)
		if on_done.is_valid():
			on_done.call()
		return
	var tw := panel.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(panel, "position", panel.position + Vector2(0.0, 6.0), ANIM_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(panel, "modulate:a", 0.0, ANIM_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func():
		if is_instance_valid(panel):
			panel.modulate.a = 1.0
		if on_done.is_valid():
			on_done.call())
	panel.set_meta("_ui_tween", tw)
	panel.set_meta("_last_anim_sec", ANIM_SEC)

## Wire keyboard/controller focus neighbors across a list of Controls (vertical or horizontal, wraps cleanly).
static func wire_focus_chain(items: Array, horizontal := false, wrap := true) -> void:
	var live: Array[Control] = []
	for it in items:
		if it is Control and is_instance_valid(it) and it.visible:
			if it is BaseButton and (it as BaseButton).disabled:
				continue
			it.focus_mode = Control.FOCUS_ALL
			live.append(it)
	var n := live.size()
	if n < 2:
		return
	for i in n:
		var c := live[i]
		var prev_i := (i - 1 + n) % n if wrap else maxi(0, i - 1)
		var next_i := (i + 1) % n if wrap else mini(n - 1, i + 1)
		var p_path := c.get_path_to(live[prev_i])
		var n_path := c.get_path_to(live[next_i])
		if horizontal:
			c.focus_neighbor_left = p_path
			c.focus_neighbor_right = n_path
		else:
			c.focus_neighbor_top = p_path
			c.focus_neighbor_bottom = n_path
			c.focus_previous = p_path
			c.focus_next = n_path

static func label(text: String, size := 10, col := Color("f4ebd4")) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", int(round(size * Settings.text_scale)))
	RenderFX.set_font_col(l, col)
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
