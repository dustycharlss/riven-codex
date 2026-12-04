## Full Waychart panel. Opened from the minimap or the chart action (N). Discovered tiles only; no flash.
class_name ChartPanel
extends Control

const VIEW := Vector2(520, 260)
const VIEW_AT := Vector2(60, 42)
const CLOSE_PX := 40.0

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

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = ThemeDB.fallback_font
	_close = Button.new()
	_close.text = "Close"
	_close.focus_mode = Control.FOCUS_NONE
	_close.position = Vector2(640.0 - CLOSE_PX - 12.0, 8.0)
	_close.size = Vector2(CLOSE_PX + 16.0, CLOSE_PX)
	_close.pressed.connect(close_chart)
	add_child(_close)
	_title = Label.new()
	_title.text = "Waychart"
	_title.position = Vector2(16, 12)
	_title.add_theme_font_size_override("font_size", 14)
	_title.add_theme_color_override("font_color", Color("#d8c8a0"))
	add_child(_title)

func toggle() -> void:
	if open:
		close_chart()
	else:
		open_chart()

func open_chart() -> void:
	if main and main.get("pause_menu") and main.pause_menu.visible:
		return
	open = true
	visible = true
	if main and main.world:
		Chart.sync_full(main.world)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_pan = Vector2.ZERO
	if main and main.get("player") and not main.player.input_locked:
		main.player.input_locked = true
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
	var size := Vector2(w.gen.width, w.gen.height) * s
	return VIEW_AT + (VIEW - size) * 0.5 + _pan

func _clamp_pan(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, -80.0, 80.0), clampf(p.y, -80.0, 80.0))

func _tap(pos: Vector2) -> void:
	var w: World = main.world if main else null
	if w == null:
		return
	var s := _scale(w)
	if s <= 0.0:
		return
	var hit := 20.0  # 40 px target, half-radius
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
	var w: World = main.world
	Chart.ensure(w)
	Chart.sync_full(w)
	draw_rect(Rect2(Vector2.ZERO, Vector2(640, 360)), Color(0.05, 0.05, 0.07, 0.82))
	draw_rect(Rect2(VIEW_AT - Vector2(2, 2), VIEW + Vector2(4, 4)), Color("#2a2c32"))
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
