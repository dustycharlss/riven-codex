## Full Waychart panel, unified with Squid's 2x UI kit (panel_darkstone_9s TILE, title_banner_9s,
## panel_inset_9s map frame, 48x48 close button, dynamic centering, <150 ms fade / Comfort instant cut).
class_name ChartPanel
extends Control

const PANEL_SIZE := Vector2(560, 304)
const VIEW := Vector2(520, 244)
const VIEW_AT := Vector2(60, 42)
const CLOSE_PX := 48.0

var main: Node
var open := false
var _pan := Vector2.ZERO
var _drag := false
var _from := Vector2.ZERO
var _start_pan := Vector2.ZERO
var _travel := 0.0
var _close: Button
var _title: Label
var _font: Font
var _panel_sb: StyleBoxTexture
var _accent_sb: StyleBoxTexture
var _inset_sb: StyleBoxTexture
var _banner_sb: StyleBoxTexture
var _banner_acc_sb: StyleBoxTexture

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiKit.make_theme()
	visible = false
	_font = ThemeDB.fallback_font
	_panel_sb = UiSkin.kit_box("panel_darkstone_9s", Vector4(12, 12, 12, 12))
	_accent_sb = UiSkin.kit_box("panel_accent_mask_9s", Vector4(12, 12, 12, 12), false, true)
	_inset_sb = UiSkin.kit_box("panel_inset_9s", Vector4(8, 8, 8, 8))
	_banner_sb = UiSkin.kit_box("title_banner_9s", Vector4(12, 4, 12, 4))
	_banner_acc_sb = UiSkin.kit_box("title_banner_accent_mask_9s", Vector4(12, 4, 12, 4), false, true)
	_close = UiKit.close_button(close_chart)
	add_child(_close)
	_title = Label.new()
	_title.visible = false
	add_child(_title)
	if Settings != null:
		var on_ch := func():
			if not is_instance_valid(self): return
			theme = UiKit.make_theme()
			if _accent_sb: _accent_sb.modulate_color = Settings.ui_accent_color()
			if _banner_acc_sb: _banner_acc_sb.modulate_color = Settings.ui_accent_color()
			queue_redraw()
		Settings.ui_theme_changed.connect(on_ch)
		tree_exiting.connect(func():
			if Settings.ui_theme_changed.is_connected(on_ch):
				Settings.ui_theme_changed.disconnect(on_ch))

func _panel_at() -> Vector2:
	return UiKit.center_pos(self, PANEL_SIZE, 34.0)

func _view_rect() -> Rect2:
	var pa := _panel_at()
	return Rect2(pa + Vector2((PANEL_SIZE.x - VIEW.x) * 0.5, 44.0), VIEW)

func panel_rect() -> Rect2:
	return Rect2(_panel_at(), PANEL_SIZE)

func toggle() -> void:
	if open:
		close_chart()
	else:
		open_chart()

func open_chart() -> void:
	if main and main.get("pause_menu") and main.pause_menu.is_open():
		return
	open = true
	visible = true
	var pa := _panel_at()
	_close.position = Vector2(pa.x + PANEL_SIZE.x - CLOSE_PX - 8.0, pa.y + 6.0)
	if main and main.world:
		Chart.sync_full(main.world)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_pan = Vector2.ZERO
	if main and main.get("player") and not main.player.input_locked:
		main.player.input_locked = true
	UiKit.animate_open(self, Vector2.ZERO)
	if is_inside_tree():
		_close.grab_focus()
	queue_redraw()

func close_chart() -> void:
	open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag = false
	if main and main.get("player") and (main.get("inventory_ui") == null or not main.inventory_ui.visible) and (main.get("spellbook") == null or not main.spellbook.visible):
		main.player.input_locked = false
	if main and main.get("hud"):
		main.hud.queue_redraw()

func _unhandled_input(e: InputEvent) -> void:
	if not is_inside_tree():
		return
	if e.is_action_pressed("chart") and not e.is_echo():
		get_viewport().set_input_as_handled()
		if open:
			close_chart()
		elif main and main.get("player") and not main.player.input_locked:
			open_chart()
		accept_event()
	if open and e.is_action_pressed("ui_cancel") and not e.is_echo():
		get_viewport().set_input_as_handled()
		close_chart()

func _gui_input(e: InputEvent) -> void:
	if not open:
		return
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var ev := e as InputEventMouseButton
		if ev.pressed:
			_drag = true
			_from = ev.position
			_start_pan = _pan
			_travel = 0.0
		else:
			if _drag and _travel < 8.0:
				_tap(ev.position)
			_drag = false
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		var evm := e as InputEventMouseMotion
		var d: Vector2 = evm.position - _from
		_travel += d.length()
		_pan = _clamp_pan(_start_pan + d)
		queue_redraw()
		accept_event()
	elif e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			_drag = true
			_from = t.position
			_start_pan = _pan
			_travel = 0.0
		else:
			if _drag and _travel < 8.0:
				_tap(t.position)
			_drag = false
		accept_event()
	elif e is InputEventScreenDrag and _drag:
		var dg := e as InputEventScreenDrag
		_travel += dg.relative.length()
		_pan = _clamp_pan(_start_pan + (dg.position - _from))
		queue_redraw()
		accept_event()

func _scale(w: World) -> float:
	return minf(VIEW.x / float(w.gen.width), VIEW.y / float(w.gen.height))

func _origin(w: World) -> Vector2:
	var s := _scale(w)
	var sz := Vector2(w.gen.width, w.gen.height) * s
	var vr := _view_rect()
	return vr.position + (VIEW - sz) * 0.5 + _pan

func _clamp_pan(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, -80.0, 80.0), clampf(p.y, -80.0, 80.0))

func _tap(pos: Vector2) -> void:
	var w: World = main.world if main else null
	if w == null:
		return
	var s := _scale(w)
	if s <= 0.0:
		return
	var hit := 20.0
	var best := Vector2i(-1, -1)
	var best_d := hit * hit
	var o := _origin(w)
	for m: Vector2i in w.waymarks:
		var sp := o + Vector2(m.x + 0.5, m.y + 0.5) * s
		var d := pos.distance_squared_to(sp)
		if d <= best_d:
			best_d = d
			best = m
	if best.x >= 0:
		Chart.toggle_mark(w, best)
		queue_redraw()
		if main and main.get("hud"):
			main.hud.queue_redraw()
		return
	var c := Vector2i(int(floor((pos.x - o.x) / s)), int(floor((pos.y - o.y) / s)))
	if Chart.toggle_mark(w, c):
		queue_redraw()
	elif w.waymarks.has(c):
		queue_redraw()
	if main and main.get("hud"):
		main.hud.queue_redraw()

func _draw() -> void:
	if not open or main == null or main.world == null:
		return
	var vs := UiKit.view_size(self)
	var pa := _panel_at()
	var vr := _view_rect()
	var acc := Settings.ui_accent_color() if Settings != null else UiSkin.BRASS_HI
	var tc := Settings.ui_text_color(UiSkin.CREAM) if Settings != null else UiSkin.CREAM
	var w: World = main.world
	Chart.ensure(w)
	Chart.sync_full(w)
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.05, 0.04, 0.06, 0.65))

	if _panel_sb:
		_panel_sb.modulate_color = Settings.ui_panel_modulate() if Settings != null else Color.WHITE
		draw_style_box(_panel_sb, Rect2(pa, PANEL_SIZE))
	if _accent_sb:
		_accent_sb.modulate_color = acc
		draw_style_box(_accent_sb, Rect2(pa, PANEL_SIZE))

	var bw := 196.0
	var br := Rect2(pa.x + (PANEL_SIZE.x - bw) * 0.5, pa.y - 12.0, bw, 28.0)
	if _banner_sb:
		draw_style_box(_banner_sb, br)
	if _banner_acc_sb:
		_banner_acc_sb.modulate_color = acc
		draw_style_box(_banner_acc_sb, br)
	draw_string(_font, br.position + Vector2(0, 19), "WAYCHART MAP", HORIZONTAL_ALIGNMENT_CENTER, bw, 11, tc)

	if _inset_sb:
		draw_style_box(_inset_sb, Rect2(vr.position - Vector2(4, 4), vr.size + Vector2(8, 8)))
	draw_string(_font, pa + Vector2(20, 32), "Drag to pan · Tap to place or remove a waymark", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UiSkin.CREAM_S)

	var s := _scale(w)
	var o := _origin(w)
	if w.chart_tex:
		draw_texture_rect(w.chart_tex, Rect2(o, Vector2(w.gen.width, w.gen.height) * s), false)
	if main.player:
		var pc := World.to_cell(main.player.global_position)
		var p := o + Vector2(pc.x + 0.5, pc.y + 0.5) * s
		var r := maxf(2.0, s)
		draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), Chart.COL_PLAYER)
	for m: Vector2i in w.waymarks:
		var mp := o + Vector2(m.x + 0.5, m.y + 0.5) * s
		var pr := maxf(3.0, s)
		draw_rect(Rect2(mp - Vector2(pr, pr), Vector2(pr, pr) * 2.0), Chart.COL_MARK)
