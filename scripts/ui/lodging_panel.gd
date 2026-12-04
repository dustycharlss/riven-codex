## Lodging Board: known rooms and who lives where (docs/design/FURNITURE_SETS.md). No flash.
class_name LodgingPanel
extends Control

const CLOSE_PX := 40.0
const ROW_H := 40.0
const VIEW := Vector2(420, 260)
const VIEW_AT := Vector2(110, 50)
const COL := Color("#d8c8a0")
const INK := Color("#3a2a1e")
const LINE := Color("#c9a66b")

var main: Node
var open := false
var _close: Button
var _title: Label
var _font: Font
var _rows: Array = []

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = ThemeDB.fallback_font
	_title = Label.new()
	_title.text = "Lodging Board"
	_title.position = VIEW_AT + Vector2(12, 8)
	_title.add_theme_font_size_override("font_size", 14)
	_title.add_theme_color_override("font_color", COL)
	add_child(_title)
	_close = Button.new()
	_close.text = "Close"
	_close.focus_mode = Control.FOCUS_NONE
	_close.position = Vector2(VIEW_AT.x + VIEW.x - CLOSE_PX - 20.0, VIEW_AT.y + 4.0)
	_close.size = Vector2(CLOSE_PX + 16.0, CLOSE_PX)
	_close.pressed.connect(close_board)
	add_child(_close)

func toggle() -> void:
	if open:
		close_board()
	else:
		open_board()

func open_board() -> void:
	if main and main.get("pause_menu") and main.pause_menu.visible:
		return
	open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh()
	if main and main.get("player") and not main.player.input_locked:
		main.player.input_locked = true
	queue_redraw()

func close_board() -> void:
	open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if main and main.get("player") and (main.get("inventory_ui") == null or not main.inventory_ui.visible) and (main.get("spellbook") == null or not main.spellbook.visible) and (main.get("chart_ui") == null or not main.chart_ui.visible):
		main.player.input_locked = false
	if main and main.get("hud"):
		main.hud.queue_redraw()

func _refresh() -> void:
	_rows = []
	if main == null or main.world == null:
		return
	var stand := Vector2i(-1, -1)
	if main.player:
		stand = World.to_cell(main.player.global_position)
	_rows = FurnitureSets.listed_rooms(main.world, stand)

func _line(row: Dictionary) -> String:
	var who := String(row.get("occupant", ""))
	var comfort := String(row.get("comfort", ""))
	var pending := bool(row.get("pending", false))
	var ok := bool(row.get("ok", false))
	var bits: Array = []
	if who != "":
		bits.append(TownNpcs.short_name(who) + " lives here")
	elif pending:
		bits.append("Queued for dawn")
	elif ok:
		bits.append("Vacant")
	else:
		bits.append(String(row.get("reason", "Room")))
	if comfort != "":
		bits.append(comfort + " comfort")
	return " · ".join(bits)

func _draw() -> void:
	if not open:
		return
	draw_rect(Rect2(Vector2.ZERO, Vector2(640, 360)), Color(0.05, 0.04, 0.04, 0.45))
	draw_rect(Rect2(VIEW_AT, VIEW), INK)
	draw_rect(Rect2(VIEW_AT, VIEW), LINE, false, 1.0)
	if _rows.is_empty():
		draw_string(_font, VIEW_AT + Vector2(16, 64), "No rooms listed yet. Check a room, or stand in one.", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL)
		return
	var y := VIEW_AT.y + 48.0
	for row: Dictionary in _rows:
		if y + ROW_H > VIEW_AT.y + VIEW.y - 8.0:
			break
		var rr := Rect2(VIEW_AT.x + 10.0, y, VIEW.x - 20.0, ROW_H - 4.0)
		draw_rect(rr, Color("#4a3a2c"))
		draw_rect(rr, LINE, false, 1.0)
		draw_string(_font, rr.position + Vector2(8, 24), _line(row), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL)
		y += ROW_H

func _unhandled_input(e: InputEvent) -> void:
	if not is_inside_tree() or not open:
		return
	if e.is_action_pressed("ui_cancel") and not e.is_echo():
		get_viewport().set_input_as_handled()
		close_board()
