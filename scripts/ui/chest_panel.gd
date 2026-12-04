## Storage chest board: Quick-stack, take all, deposit all (docs/design/BASE_BUILD.md). No flash.
class_name ChestPanel
extends Control

const CLOSE_PX := 40.0
const BTN_H := 40.0
const VIEW := Vector2(420, 280)
const VIEW_AT := Vector2(110, 40)
const COL := Color("#d8c8a0")
const INK := Color("#3a2a1e")
const LINE := Color("#c9a66b")

var main: Node
var open := false
var box: RaidPiece = null
var _close: Button
var _stack: Button
var _take: Button
var _give: Button
var _title: Label
var _note: Label
var _font: Font

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = ThemeDB.fallback_font
	_title = Label.new()
	_title.text = "Chest"
	_title.position = VIEW_AT + Vector2(12, 8)
	_title.add_theme_font_size_override("font_size", 14)
	_title.add_theme_color_override("font_color", COL)
	add_child(_title)
	_note = Label.new()
	_note.position = VIEW_AT + Vector2(12, 28)
	_note.add_theme_font_size_override("font_size", 11)
	_note.add_theme_color_override("font_color", COL)
	add_child(_note)
	_close = _btn("Close", Vector2(VIEW_AT.x + VIEW.x - CLOSE_PX - 20.0, VIEW_AT.y + 4.0), Vector2(CLOSE_PX + 16.0, CLOSE_PX), close_board)
	_stack = _btn("Quick-stack", Vector2(VIEW_AT.x + 12.0, VIEW_AT.y + VIEW.y - BTN_H - 12.0), Vector2(120.0, BTN_H), _do_stack)
	_take = _btn("Take all", Vector2(VIEW_AT.x + 140.0, VIEW_AT.y + VIEW.y - BTN_H - 12.0), Vector2(100.0, BTN_H), _do_take)
	_give = _btn("Deposit all", Vector2(VIEW_AT.x + 248.0, VIEW_AT.y + VIEW.y - BTN_H - 12.0), Vector2(120.0, BTN_H), _do_give)

func _btn(text: String, at: Vector2, sz: Vector2, fn: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.position = at
	b.size = sz
	b.pressed.connect(fn)
	add_child(b)
	return b

func open_chest(pc: RaidPiece) -> void:
	if pc == null or pc.removed or pc.kind != "chest":
		return
	if main and main.get("pause_menu") and main.pause_menu.visible:
		return
	box = pc
	box.chest_open = true
	box.queue_redraw()
	open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh()
	if main and main.get("player") and not main.player.input_locked:
		main.player.input_locked = true
	Sfx.play("ui_click")
	queue_redraw()

func close_board() -> void:
	open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if box and is_instance_valid(box):
		box.chest_open = false
		box.queue_redraw()
	box = null
	if main and main.get("player") and (main.get("inventory_ui") == null or not main.inventory_ui.visible) and (main.get("spellbook") == null or not main.spellbook.visible) and (main.get("chart_ui") == null or not main.chart_ui.visible) and (main.get("lodging_ui") == null or not main.lodging_ui.open):
		main.player.input_locked = false
	Sfx.play("ui_click")
	if main and main.get("hud"):
		main.hud.queue_redraw()

func _p() -> Player:
	return main.player if main else null

func _refresh() -> void:
	var n := 0
	if box:
		for k: String in box.items.keys():
			n += int(box.items[k])
	_note.text = "Empty" if n <= 0 else "%d in the chest" % n
	queue_redraw()

func _do_stack() -> void:
	var p := _p()
	if p == null or box == null:
		return
	var n := BaseBuild.quick_stack(p.inventory, box.items)
	if p.has_method("pack"):
		p.pack()
	_note.text = "Stacked %d" % n if n > 0 else "Nothing to stack"
	queue_redraw()
	Sfx.play("ui_click")

func _do_take() -> void:
	var p := _p()
	if p == null or box == null:
		return
	var n := BaseBuild.take_all(p.inventory, box.items)
	if p.has_method("pack"):
		p.pack()
	_note.text = "Took %d" % n if n > 0 else "Empty"
	_refresh()
	Sfx.play("ui_click")

func _do_give() -> void:
	var p := _p()
	if p == null or box == null:
		return
	var n := BaseBuild.deposit_all(p.inventory, box.items)
	if p.has_method("pack"):
		p.pack()
	_note.text = "Deposited %d" % n if n > 0 else "Nothing to deposit"
	queue_redraw()
	Sfx.play("ui_click")

func _draw() -> void:
	if not open:
		return
	draw_rect(Rect2(VIEW_AT, VIEW), INK)
	draw_rect(Rect2(VIEW_AT, VIEW), LINE, false, 1.0)
	if box == null:
		return
	var keys: Array = box.items.keys()
	keys.sort()
	var x := VIEW_AT.x + 12.0
	var y := VIEW_AT.y + 52.0
	var col := 0
	for k: String in keys:
		var n := int(box.items[k])
		if n <= 0:
			continue
		var r := Rect2(x + col * 100.0, y, 96.0, 28.0)
		draw_rect(r, Color("#4a3a2c"))
		draw_rect(r, LINE, false, 1.0)
		var label := "%s ×%d" % [Bench.name_of(k) if not Bench.recipe(k).is_empty() else k.replace("_", " "), n]
		if _font:
			draw_string(_font, r.position + Vector2(4, 18), label, HORIZONTAL_ALIGNMENT_LEFT, 90.0, 11, COL)
		col += 1
		if col >= 4:
			col = 0
			y += 32.0
			if y > VIEW_AT.y + VIEW.y - BTN_H - 20.0:
				break
