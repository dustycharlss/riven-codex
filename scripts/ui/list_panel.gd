## Shared 360x260 list panel for the Peddler shop and the crafting bench (SLICE_GAPS §6 / §7.4).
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
const PANEL := Vector2(360, 260)

var skin := "shop"           # Squid's frame set: shop_* or bench_* (assets/ui)
static var _ui: Dictionary = {}
const ICON_ALIAS := {"torch": "torch_wall", "cinder_snap": "ember_page", "gale_lift": "gale_page", "glass_bind": "glass_page", "stone_door": "stone_door_kit"}   # stone_wall has its own icon (Squid, 32 px)

static func ui_tex(name: String) -> Texture2D:
	if not _ui.has(name):
		var path := name if name.begins_with("res://") else "res://assets/ui/%s.png" % name
		_ui[name] = load(path) if ResourceLoader.exists(path) else null
	return _ui[name]

static func icon_tex(id: String) -> Texture2D:
	return ui_tex("res://assets/icons/%s.png" % String(ICON_ALIAS.get(id, id)))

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

var sfx_open := "ui_click"
var sfx_close := "ui_click"

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_panel = Panel.new()
	_panel.position = (Vector2(640, 360) - PANEL) * 0.5 - Vector2(0, 8)
	_panel.size = PANEL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.07, 0.09, 0.94)
	sb.border_color = Color("#c9a66b")
	sb.set_border_width_all(1)
	var skinned := _sbt(skin + "_panel_9s_48", 16)
	_panel.add_theme_stylebox_override("panel", skinned if skinned else sb)
	add_child(_panel)
	_title = _label(Vector2(8, 4), 11, Color("#ffe0a8"))
	_header = _label(Vector2(10, 46), 9, Color(0.9, 0.88, 0.82))   # own row under the tabs (never clipped by them)
	_header.size = Vector2(PANEL.x - 20, 14)
	_header.clip_text = true
	var close := _button("X", Vector2(PANEL.x - 44, 4), Vector2(40, 40))
	close.pressed.connect(close_panel)
	var sc := ScrollContainer.new()
	_scroll = sc
	sc.position = Vector2(8, 62)
	sc.size = Vector2(PANEL.x - 16, 44 * 3 + 6)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(sc)
	_list = VBoxContainer.new()
	_list.custom_minimum_size = Vector2(PANEL.x - 28, 0)
	_list.add_theme_constant_override("separation", 0)
	sc.add_child(_list)
	var y := PANEL.y - 46
	var minus := _button("-", Vector2(8, y), Vector2(40, 40))
	minus.pressed.connect(func(): _tap_step(-1))
	minus.button_down.connect(func(): _hold(-1))
	minus.button_up.connect(func(): _hold(0))
	_qty_lbl = _label(Vector2(52, y + 12), 11, Color.WHITE)
	var plus := _button("+", Vector2(80, y), Vector2(40, 40))
	plus.pressed.connect(func(): _tap_step(1))
	plus.button_down.connect(func(): _hold(1))
	plus.button_up.connect(func(): _hold(0))
	_confirm = _button("Confirm", Vector2(128, y), Vector2(96, 40))
	_confirm.pressed.connect(confirm)
	_msg_lbl = _label(Vector2(232, y + 4), 9, Color(0.95, 0.85, 0.7))
	_msg_lbl.size = Vector2(PANEL.x - 240, 36)
	_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD

func _label(at: Vector2, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.position = at
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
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
	if sz == Vector2(40, 40) or sz == Vector2(96, 40):
		skin_button(b, "button_%dx40" % int(sz.x), 6)
	_panel.add_child(b)
	return b

func set_tabs(names: Array, x0: float) -> void:
	tabs = names
	for i in names.size():
		var t := String(names[i])
		var b := _button(t.capitalize(), Vector2(x0 + i * 74, 4), Vector2(72, 40))
		b.toggle_mode = true
		skin_button(b, skin + "_tab_idle", 8, skin + "_tab_active", skin + "_tab_idle", skin + "_tab_hover")
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			if b.has_theme_stylebox_override(st):   # keep the 72x40 spec size with a 32 px icon inside
				var sbt: StyleBox = b.get_theme_stylebox(st).duplicate()
				sbt.content_margin_top = 4
				sbt.content_margin_bottom = 4
				sbt.content_margin_left = 6
				sbt.content_margin_right = 4
				b.add_theme_stylebox_override(st, sbt)
		var ti := icon_tex("tab_" + t)
		if ti:
			b.icon = ti
			b.add_theme_font_size_override("font_size", 8)
			b.add_theme_constant_override("h_separation", 0)
		b.pressed.connect(func(): select_tab(t))
		_tab_btns[t] = b
	tab = String(names[0])

func is_open() -> bool:
	return visible

func open_panel() -> void:
	visible = true
	msg = ""
	qty = 1
	sel = ""
	if main and main.player:
		main.player.input_locked = true
	if Sfx.play(sfx_open) < 0:
		Sfx.play("ui_click")
	refresh()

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
	_header.text = header()
	for t in _tab_btns.keys():
		(_tab_btns[t] as Button).button_pressed = t == tab
	for c in _list.get_children():
		c.queue_free()
	_rows.clear()
	for r: Dictionary in rows():
		var b := Button.new()
		b.custom_minimum_size = Vector2(PANEL.x - 28, 44)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 10)
		b.toggle_mode = true
		b.button_pressed = r.id == sel
		b.modulate = Color.WHITE if bool(r.enabled) else Color(0.55, 0.55, 0.58)
		skin_button(b, "row_44_normal", 6, "row_44_selected", "row_44_dim", "row_44_hover")
		var skinned := false
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			if b.has_theme_stylebox_override(st):
				var sbx: StyleBox = b.get_theme_stylebox(st).duplicate()
				sbx.content_margin_left = 46   # text starts right of the 32x32 icon slot
				b.add_theme_stylebox_override(st, sbx)
				skinned = true
		b.text = ("%s   %s   %s" if skinned else "        %s   %s   %s") % [r.name, r.info, r.price]
		var itex := icon_tex(String(r.id))
		var icon: Control
		if itex:   # Squid's 32x32 icons (assets/icons)
			var tr := TextureRect.new()
			tr.texture = itex
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			icon = tr
		else:
			var cr := ColorRect.new()   # placeholder slot (no icon drawn yet, e.g. stone_wall)
			cr.color = Color(String(r.get("color", "#6b5a48")))
			icon = cr
		icon.position = Vector2(6, 6)
		icon.size = Vector2(32, 32)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(icon)
		var id := String(r.id)
		b.pressed.connect(func(): _row_pressed(id))
		_list.add_child(b)
		_rows.append(b)
	var r2 := row(sel)
	_confirm.disabled = sel == "" or r2.is_empty() or not bool(r2.get("enabled", false))
	_qty_lbl.text = "%d" % qty
	_msg_lbl.text = msg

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
	if event is InputEventMouseButton and event.pressed and not Rect2(_panel.position, PANEL).has_point(event.position):
		close_panel()
		accept_event()
