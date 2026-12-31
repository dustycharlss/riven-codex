## Shared 360x232 list panel (+ tabs on its top edge) for the Peddler shop and the crafting bench (SLICE_GAPS §6 / §7.4).
## 640x360 viewport: tabs 72x40, rows 44 px, steppers 40x40, Confirm 96x40, Close X 40x40 (all targets >= 40 px).
## Touch / mouse use the same Buttons; keyboard: interact or cancel closes. No camera move, no shake, no flash.
class_name ListPanel
extends Control

var main: Node
var tabs: Array = []
var tab := ""
var sel := ""
var qty := 1
var msg := ""
var closed_frame := -1
var _panel: Panel
var _title: Label
var _header: Label
var _tab_btns: Dictionary = {}
var _list: VBoxContainer
var _qty_lbl: Label
var _msg_lbl: Label
var _confirm: Button
var _rows: Array = []
## Squid's step-4 shop layout: a 360x232 frame with the tabs and Close riding its top edge (26 px above it), rows
## 222x44 on the left (4 visible), a 100 px right column for the coin count, steppers, quantity and Confirm.
## Footprint 360x258 at (140, 32): smaller than the old 360x260 panel, so it never covers more of the play area.
const PANEL := Vector2(360, 244)
const PANEL_POS := Vector2(140, 62)
const TAB_Y := -32.0
const LIST_Y := 42.0
const LIST_W := 238.0
const ROW_W := 224.0
const COL_X := 252.0
const COL_W := 100.0
var _coin: HBoxContainer
var _coin_icon: TextureRect
var _coin_lbl: Label
var _close: Button
var _minus: Button
var _plus: Button
var coin_header := false   # shop: the header is the coin count, shown in the right column

var skin := "shop"           # Squid's frame set: shop_* or bench_* (assets/ui)
static var _ui: Dictionary = {}
const ICON_ALIAS := {"ash_coin": "res://assets/gulth/icons/single/gulth.png", "tab_sell": "res://assets/gulth/icons/single/tab_sell.png", "tab_buy": "res://assets/gulth/icons/single/tab_buy.png", "cinder_snap": "ember_page", "gale_lift": "gale_page", "glass_bind": "glass_page", "stone_door": "stone_door_kit"}   # stone_wall has its own icon (Squid, 32 px)

static func ui_tex(name: String) -> Texture2D:
	if not _ui.has(name):
		var path := name if name.begins_with("res://") else "res://assets/ui/%s.png" % name
		_ui[name] = HD.tex(path)
	return _ui[name]

static func icon_tex(id: String) -> Texture2D:
	if id == "":
		return null
	var a := String(ICON_ALIAS.get(id, id))
	return ui_tex(a if a.begins_with("res://") else "res://assets/icons/%s.png" % a)

static func clear_cache() -> void:
	_ui.clear()

static func _sbt(name: String, m: int, mb := -1) -> StyleBoxTexture:
	var t := ui_tex(name)
	if t == null:
		return null
	var sb := StyleBoxTexture.new()
	sb.texture = t
	sb.texture_margin_left = m
	sb.texture_margin_top = m
	sb.texture_margin_right = m
	sb.texture_margin_bottom = m if mb < 0 else mb
	return sb

## Apply Squid's 9-slice frames to a button (normal / hover / pressed / disabled); keeps Godot defaults if missing.
## Hover is Squid's step-4 `_hover` piece (one value step, steady): `<base>_hover` for buttons, or `hover_name`.
static func skin_button(b: Button, base: String, m: int, pressed_name := "", disabled_name := "", hover_name := "") -> void:
	var n := _sbt(base + "_normal" if pressed_name == "" else base, m)
	if n == null:
		return
	b.add_theme_stylebox_override("normal", n)
	var hv := _sbt(hover_name if hover_name != "" else (base + "_hover" if pressed_name == "" else ""), m) if (hover_name != "" or pressed_name == "") else null
	b.add_theme_stylebox_override("hover", hv if hv else n)
	var pr := _sbt(pressed_name if pressed_name != "" else base + "_pressed", m)
	if pr:
		b.add_theme_stylebox_override("pressed", pr)
		b.add_theme_stylebox_override("hover_pressed", pr)
	var di := _sbt(disabled_name if disabled_name != "" else base + "_disabled", m)
	if di:
		b.add_theme_stylebox_override("disabled", di)
	var fr := _sbt("focus_ring", 6)
	b.add_theme_stylebox_override("focus", fr if fr else StyleBoxEmpty.new())

static func kit_compact(b: Button, selected := false, wood := false) -> void:
	var mat := "wood" if wood else "stone"
	var pad := Vector4(3, 2, 3, 2)
	b.add_theme_stylebox_override("normal", UiSkin.kit_box("btn_plate_%s_%s" % [mat, "focused" if selected else "normal"], pad))
	b.add_theme_stylebox_override("hover", UiSkin.kit_box("btn_plate_%s_focused" % mat, pad))
	b.add_theme_stylebox_override("pressed", UiSkin.kit_box("btn_plate_%s_pressed" % mat, pad, true))
	b.add_theme_stylebox_override("hover_pressed", UiSkin.kit_box("btn_plate_%s_pressed" % mat, pad, true))
	b.add_theme_stylebox_override("disabled", UiSkin.kit_box("btn_plate_%s_disabled" % mat, pad))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	UiKit.decorate_button(b)

static func kit_list_tab(b: Button) -> void:
	var pad := Vector4(4, 4, 4, 4)
	var idle := UiSkin.kit_box("tab_inactive_9s", pad)
	var active := UiSkin.kit_box("tab_active_9s", pad)
	b.add_theme_stylebox_override("normal", idle)
	b.add_theme_stylebox_override("disabled", idle)
	for st in ["hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, active)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", UiSkin.CREAM_S)
	b.add_theme_color_override("font_pressed_color", UiSkin.CREAM)
	var acc := UiSkin.make_nine_patch("tab_active_accent_mask_9s", true)
	acc.name = "_tab_accent"
	b.add_child(acc)
	acc.visible = b.button_pressed

var sfx_open := "ui_click"
var sfx_close := "ui_click"

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = UiKit.make_theme()
	_panel = Panel.new()
	_panel.position = PANEL_POS
	_panel.size = PANEL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.07, 0.09, 0.94)
	sb.border_color = Color("#c9a66b")
	sb.set_border_width_all(1)
	var kit_sb := UiSkin.kit_box("panel_darkstone_9s", Vector4(12, 12, 12, 12))
	_panel.add_theme_stylebox_override("panel", kit_sb)
	var acc := UiSkin.make_nine_patch("panel_accent_mask_9s", true)
	acc.name = "_panel_accent"
	_panel.add_child(acc)
	if Settings != null:
		_panel.self_modulate = Settings.ui_panel_modulate()
		Settings.watch_ui(_panel, "panel")
	add_child(_panel)
	# Squid's step-4 layout (previews/step4/hud_mock_after): tabs + Close sit on the frame's top edge, the title under
	# them, rows on the left, the steppers / quantity / Confirm in a right column.
	_title = _label(Vector2(12, 14), 10, Color("#f6d8a2"))
	_header = _label(Vector2(12, 28), 8, Color(0.9, 0.88, 0.82))   # own row under the tabs (never clipped by them)
	_header.size = Vector2(PANEL.x - 24, 12)
	_header.clip_text = true
	_coin = HBoxContainer.new()   # shop: coin icon + count, top of the right column (Squid's mock)
	_coin.position = Vector2(COL_X, 14)
	_coin.size = Vector2(COL_W, 16)
	_coin.alignment = BoxContainer.ALIGNMENT_CENTER
	_coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coin.visible = false
	_coin_icon = _icon_rect(ui_tex(Gulth.HUD16), Vector2(16, 16))
	_coin.add_child(_coin_icon)
	_coin_lbl = Label.new()
	_coin_lbl.add_theme_font_size_override("font_size", 10)
	_coin_lbl.add_theme_color_override("font_color", Color("#f1e4c4"))
	_coin.add_child(_coin_lbl)
	_panel.add_child(_coin)
	var close := UiKit.close_button(close_panel)
	close.position = Vector2(PANEL.x - UiKit.MIN_TOUCH_H - 4, TAB_Y - 4)
	_panel.add_child(close)
	_close = close
	var sc := ScrollContainer.new()
	_scroll = sc
	sc.position = Vector2(8, LIST_Y)
	sc.size = Vector2(LIST_W, 48 * 4)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true   # keyboard / pad focus walks the rows and the list follows
	_panel.add_child(sc)
	_list = VBoxContainer.new()
	_list.custom_minimum_size = Vector2(ROW_W, 0)
	_list.add_theme_constant_override("separation", 0)
	sc.add_child(_list)
	var minus := _button("", Vector2(COL_X + 1, 48), Vector2(48, 48))
	minus.icon = ui_tex("glyph_minus")
	minus.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	minus.pressed.connect(func(): _tap_step(-1))
	minus.button_down.connect(func(): _hold(-1))
	minus.button_up.connect(func(): _hold(0))
	var plus := _button("", Vector2(COL_X + 51, 48), Vector2(48, 48))
	plus.icon = ui_tex("glyph_plus")
	plus.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plus.pressed.connect(func(): _tap_step(1))
	plus.button_down.connect(func(): _hold(1))
	plus.button_up.connect(func(): _hold(0))
	if minus.icon == null: minus.text = "-"
	if plus.icon == null: plus.text = "+"
	_minus = minus
	_plus = plus
	_qty_lbl = _label(Vector2(COL_X, 102), 11, Color.WHITE)
	_qty_lbl.size = Vector2(COL_W, 14)
	_qty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg_lbl = _label(Vector2(COL_X, 120), 8, Color(0.95, 0.85, 0.7))
	_msg_lbl.size = Vector2(COL_W, 56)
	_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_msg_lbl.clip_text = true
	_confirm = UiKit.kit_button("Confirm", confirm, Vector2(96, UiKit.MIN_TOUCH_H))
	_confirm.position = Vector2(COL_X + 2, PANEL.y - UiKit.MIN_TOUCH_H - 12)
	_confirm.size = Vector2(96, UiKit.MIN_TOUCH_H)
	_panel.add_child(_confirm)

## Everything the panel puts on screen (frame + tabs / Close on its top edge), in 640x360 pixels.
func footprint() -> Rect2:
	var pos := _panel.position if _panel else PANEL_POS
	return Rect2(pos + Vector2(0, TAB_Y), Vector2(PANEL.x, PANEL.y - TAB_Y))

func panel_rect() -> Rect2:
	return Rect2(_panel.position, _panel.size) if _panel else Rect2(PANEL_POS, PANEL)

func _icon_rect(t: Texture2D, sz: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = t
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = sz
	tr.size = sz
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr

func _label(at: Vector2, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.position = at
	l.add_theme_font_size_override("font_size", fs)
	RenderFX.set_font_col(l, col)
	_panel.add_child(l)
	return l

func _button(text: String, at: Vector2, sz: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.position = at
	b.size = sz
	b.custom_minimum_size = sz
	b.add_theme_font_size_override("font_size", 10)
	b.focus_mode = Control.FOCUS_ALL
	if sz == Vector2(48, 48) or sz == Vector2(40, 40) or sz == Vector2(96, 40):
		kit_compact(b)
	_panel.add_child(b)
	return b

var _tab_x0 := 14.0

func set_tabs(names: Array, x0: float) -> void:
	tabs = names
	_tab_x0 = x0
	for i in names.size():
		var t := String(names[i])
		var b := _button(t.capitalize(), Vector2(x0 + i * 74, TAB_Y), Vector2(72, 48))
		b.toggle_mode = true
		kit_list_tab(b)
		var ti := icon_tex("tab_" + t)
		if ti:
			b.icon = ti
			b.add_theme_font_size_override("font_size", 8)
			b.add_theme_constant_override("h_separation", 0)
		b.pressed.connect(func(): select_tab(t))
		_tab_btns[t] = b
	tab = String(names[0])


func ensure_tab(t: String) -> void:
	if _tab_btns.has(t):
		return
	var i := tabs.size()
	tabs.append(t)
	var b := _button(t.capitalize(), Vector2(_tab_x0 + i * 74, TAB_Y), Vector2(72, 48))
	b.toggle_mode = true
	kit_list_tab(b)
	var ti := icon_tex("tab_" + t)
	if ti:
		b.icon = ti
		b.add_theme_font_size_override("font_size", 8)
		b.add_theme_constant_override("h_separation", 0)
	b.pressed.connect(func(): select_tab(t))
	_tab_btns[t] = b

func set_tab_visible(t: String, on: bool) -> void:
	if not _tab_btns.has(t):
		return
	(_tab_btns[t] as Button).visible = on
	if not on and tab == t and not tabs.is_empty():
		select_tab(String(tabs[0]))

func is_open() -> bool:
	return visible

func open_panel() -> void:
	visible = true
	if _panel:
		var vs := UiKit.view_size(self)
		var target := Vector2(roundf((vs.x - PANEL.x) * 0.5), PANEL_POS.y)
		_panel.position = target
		UiKit.animate_open(_panel, target)
	msg = ""
	qty = 1
	sel = ""
	if main and main.player:
		main.player.input_locked = true
	if Sfx.play(sfx_open) < 0:
		Sfx.play("ui_click")
	refresh()
	if is_inside_tree() and get_viewport().gui_get_focus_owner() != null:
		get_viewport().gui_release_focus()   # mouse / touch users see no focus ring until a key or the pad moves it

func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed_frame = Engine.get_process_frames()
	if main and main.player:
		main.player.input_locked = false
	if Sfx.play(sfx_close) < 0:
		Sfx.play("ui_click")
	_on_closed()

func _on_closed() -> void:
	pass

func select_tab(t: String) -> void:
	tab = t
	sel = ""
	qty = 1
	refresh()

func select(id: String) -> void:
	sel = id
	qty = 1
	refresh()

func _step(d: int) -> void:
	qty = clampi(qty + d, 1, maxi(_max_qty(sel), 1))
	refresh()

func confirm() -> void:
	if sel == "":
		return
	msg = do_confirm(tab, sel, qty)
	if msg == "":
		msg = "Done."
	qty = clampi(qty, 1, maxi(_max_qty(sel), 1))
	refresh()

# --- override points ---
func rows() -> Array:   # [{id, name, info, price, enabled}]
	return []

func header() -> String:
	return ""

func do_confirm(_t: String, _id: String, _q: int) -> String:
	return ""

func _max_qty(_id: String) -> int:
	return 1

func row(id: String) -> Dictionary:
	for r: Dictionary in rows():
		if r.id == id:
			return r
	return {}

func refresh() -> void:
	if not visible:
		return
	var h := header()
	_header.text = "" if coin_header else h
	_coin.visible = coin_header
	if coin_header:
		_coin_lbl.text = "%d" % coin_count()
	for t in _tab_btns.keys():
		var tab_b := _tab_btns[t] as Button
		tab_b.button_pressed = t == tab
		var tab_acc := tab_b.get_node_or_null("_tab_accent") as CanvasItem
		if tab_acc:
			tab_acc.visible = t == tab
	var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var focus_id := String(fo.get_meta("row_id", "")) if fo and fo.has_meta("row_id") else ""
	for c in _list.get_children():
		c.queue_free()
	_rows.clear()
	for r: Dictionary in rows():
		var b := _row_button(r)
		_list.add_child(b)
		_rows.append(b)
		if focus_id != "" and String(r.id) == focus_id:
			b.grab_focus()
	var r2 := row(sel)
	_confirm.disabled = sel == "" or r2.is_empty() or not bool(r2.get("enabled", false))
	_confirm.text = confirm_label()
	_qty_lbl.text = "%d" % qty
	_msg_lbl.text = msg

## Shop override: the coin count shown in the right column when coin_header is on.
func coin_count() -> int:
	return 0

func confirm_label() -> String:
	return "Confirm"

## One 44 px row (Squid's row_44 frames): 32 px icon, name over a dim info line, price on the right (coin icon +
## number for "N c" prices, else plain text). Labels ignore the mouse: the whole row is the tap target.
func _row_button(r: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(ROW_W, 48)
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_ALL
	b.button_pressed = r.id == sel
	b.set_meta("row_id", String(r.id))
	b.modulate = Color.WHITE if bool(r.enabled) else Color(0.55, 0.55, 0.58)
	kit_compact(b)
	b.tooltip_text = "%s  %s  %s" % [r.name, r.info, r.price]
	var itex := icon_tex(String(r.get("icon_id", r.id)))
	var icon: Control
	if itex:   # Squid's 32x32 icons (assets/icons)
		icon = _icon_rect(itex, Vector2(32, 32))
	else:
		var cr := ColorRect.new()   # placeholder slot (no icon drawn yet)
		cr.color = Color(String(r.get("color", "#6b5a48")))
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon = cr
	icon.position = Vector2(6, 8)
	icon.size = Vector2(32, 32)
	b.add_child(icon)
	var price := String(r.price)
	var coin := price.ends_with(" c") and price.trim_suffix(" c").is_valid_int()
	var pw := 44.0 if coin else 78.0
	var nm := _row_label(String(r.name), Vector2(46, 10), Vector2(ROW_W - 52 - pw, 14), 10, Color("#f1e4c4"))
	b.add_child(nm)
	b.add_child(_row_label(String(r.info), Vector2(46, 27), Vector2(ROW_W - 52 - pw, 12), 8, Color(0.72, 0.7, 0.66)))
	var pl := _row_label(price.trim_suffix(" c") if coin else price, Vector2(ROW_W - pw - 8, 17), Vector2(pw, 14), 10 if coin else 8, Color("#f1e4c4"))
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if coin:   # coin icon left of the number (Squid's mock)
		pl.size.x = pw - 18
		pl.position.x = ROW_W - pw + 10
		var ci := _icon_rect(ui_tex(Gulth.HUD16), Vector2(16, 16))
		ci.position = Vector2(ROW_W - pw - 8, 17)
		b.add_child(ci)
	b.add_child(pl)
	var id := String(r.id)
	b.pressed.connect(func(): _row_pressed(id))
	return b

func _row_label(text: String, at: Vector2, sz: Vector2, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.position = at
	l.size = sz
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_size_override("font_size", fs)
	RenderFX.set_font_col(l, col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## Keyboard / pad: the first ui_up / ui_down / ui_left / ui_right (or Tab) puts focus on the first row; from there
## Godot's focus walk moves through the rows, tabs, steppers, Confirm and Close, and ui_accept presses.
func focus_first() -> void:
	if not _rows.is_empty():
		(_rows[0] as Button).grab_focus()
	elif _tab_btns.size() > 0:
		(_tab_btns.values()[0] as Button).grab_focus()
	else:
		_close.grab_focus()

func _process(d: float) -> void:
	if not visible:
		_hold_dir = 0
		return
	if _hold_dir != 0:   # press and hold - / +: repeats after 0.4 s, every 0.08 s (steady, no acceleration)
		_hold_t += d
		while _hold_t >= HOLD_DELAY:
			_hold_t -= HOLD_REPEAT
			_held_repeats += 1
			_step(_hold_dir)
	if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("ui_cancel"):
		close_panel()

# --- touch: drag the list to scroll; hold - / + to repeat ---
const DRAG_START_PX := 6.0
const HOLD_DELAY := 0.4
const HOLD_REPEAT := 0.08
var _scroll: ScrollContainer
var _drag_idx := -1
var _drag_y0 := 0.0
var _drag_from := 0
var drag_moved := false   # this touch scrolled the list: its release must not pick a row
var _hold_dir := 0
var _hold_t := 0.0

var _held_repeats := 0

func _hold(dir: int) -> void:
	_hold_dir = dir
	_hold_t = 0.0
	if dir != 0:
		_held_repeats = 0

## A tap steps once; the release after a held repeat doesn't add one more.
func _tap_step(dir: int) -> void:
	if _held_repeats == 0:
		_step(dir)
	_held_repeats = 0

func _row_pressed(id: String) -> void:
	if drag_moved:
		refresh()   # undo the toggle the drag's release gave the row
		return
	select(id)

func _input(event: InputEvent) -> void:
	if not visible or _scroll == null:
		return
	if not (event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag):
		for a: String in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_focus_next"]:
			if event.is_action_pressed(a):
				var fo := get_viewport().gui_get_focus_owner()
				if fo == null or not is_ancestor_of(fo):
					focus_first()
					get_viewport().set_input_as_handled()
				return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _drag_idx < 0 and _scroll.get_global_rect().has_point(st.position):
			_drag_idx = st.index
			_drag_y0 = st.position.y
			_drag_from = _scroll.scroll_vertical
			drag_moved = false
		elif not st.pressed and st.index == _drag_idx:
			_drag_idx = -1
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _drag_idx:
			var dy := sd.position.y - _drag_y0
			if absf(dy) >= DRAG_START_PX:
				drag_moved = true
			if drag_moved:
				_scroll.scroll_vertical = _drag_from - int(dy)
				get_viewport().set_input_as_handled()

func scroll_pos() -> int:
	return _scroll.scroll_vertical if _scroll else 0

func scroll_max() -> int:
	if _scroll == null:
		return 0
	var vb := _scroll.get_v_scroll_bar()
	return int(maxf(vb.max_value - vb.page, 0.0))

func _gui_input(event: InputEvent) -> void:
	# tap / click outside the panel closes it
	if event is InputEventMouseButton and event.pressed and not footprint().has_point(event.position):
		close_panel()
		accept_event()
