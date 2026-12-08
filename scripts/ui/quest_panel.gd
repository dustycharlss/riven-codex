## Quest Board: each townsfolk ask plus the daily catch, with a Turn in button per row (docs/design/QUESTS.md).
## Steady plate, no flash, no motion. Buttons are 40 px tall.
class_name QuestPanel
extends Control

const BTN := Vector2(76, 40)
const ROW_H := 44.0
const VIEW := Vector2(500, 316)
const VIEW_AT := Vector2(70, 22)
const COL := Color("#d8c8a0")
const DIM := Color("#9a8a6a")
const INK := Color("#3a2a1e")
const LINE := Color("#c9a66b")

var main: Node
var open := false
var _close: Button
var _font: Font
var _rows: Array = []   # {giver, title, goal, reward, ready, present}
var _btns: Array = []

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = ThemeDB.fallback_font
	_close = Button.new()
	_close.text = "Close"
	_close.focus_mode = Control.FOCUS_NONE
	_close.position = Vector2(VIEW_AT.x + VIEW.x - 66.0, VIEW_AT.y + 4.0)
	_close.size = Vector2(56, 40)
	_close.pressed.connect(close_board)
	add_child(_close)

func open_board() -> void:
	if main and main.get("pause_menu") and main.pause_menu.visible:
		return
	open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	refresh()
	if main and main.get("player") and not main.player.input_locked:
		main.player.input_locked = true

func close_board() -> void:
	open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if main and main.get("player") and (main.get("inventory_ui") == null or not main.inventory_ui.visible) and (main.get("spellbook") == null or not main.spellbook.visible) and (main.get("chart_ui") == null or not main.chart_ui.visible):
		main.player.input_locked = false

func _inv() -> Dictionary:
	return main.player.inventory if main and main.get("player") else {}

func refresh() -> void:
	_rows = []
	for b: Button in _btns:
		b.queue_free()
	_btns = []
	if main == null or main.world == null:
		queue_redraw()
		return
	var w: World = main.world
	var inv := _inv()
	var f := Quests.daily_fish(w)
	var dd: Dictionary = Quests.data().get("daily", {})
	_rows.append({"giver": "daily", "title": "Daily catch", "present": true,
		"goal": ("Done for today. A new fish at dawn." if Quests.daily_done(w) else "Bring 1 %s (%d/1)" % [Quests.item_name(f), mini(int(inv.get(f, 0)), 1)]),
		"reward": Quests.reward_line(dd), "ready": Quests.daily_ready(w, inv)})
	for g: String in Quests.GIVERS:
		var here := Quests.present(w, g)
		_rows.append({"giver": g, "title": TownNpcs.short_name(g), "present": here,
			"goal": Quests.goal_line(w, g, inv) if here else "Not in town yet: give them a room",
			"reward": Quests.reward_line(Quests.current(w, g)), "ready": Quests.is_ready(w, g, inv)})
	var y := VIEW_AT.y + 50.0
	for r: Dictionary in _rows:
		var b := Button.new()
		b.text = "Turn in"
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(VIEW_AT.x + VIEW.x - BTN.x - 14.0, y)
		b.size = BTN
		b.disabled = not bool(r.ready)
		var giver := String(r.giver)
		b.pressed.connect(func(): turn_in(giver))
		add_child(b)
		_btns.append(b)
		y += ROW_H
	queue_redraw()

func turn_in(giver: String) -> String:
	if main == null or main.world == null:
		return ""
	var inv := _inv()
	var got := Quests.daily_turn_in(main.world, inv) if giver == "daily" else Quests.turn_in(main.world, giver, inv)
	if got != "":
		Achievements.bump(main, "quests")
		if main.player.has_method("pack"):
			main.player.pack()
		if main.get("hud"):
			main.hud.show_note("Quest done: " + got + ".", 5.0)
		if Sfx.play("ui_click") < 0:
			Sfx.play("pack_pickup")
	refresh()
	return got

func _draw() -> void:
	if not open:
		return
	draw_rect(Rect2(Vector2.ZERO, Vector2(640, 360)), Color(0.05, 0.04, 0.04, 0.45))
	draw_rect(Rect2(VIEW_AT, VIEW), INK)
	draw_rect(Rect2(VIEW_AT, VIEW), LINE, false, 1.0)
	draw_string(_font, VIEW_AT + Vector2(14, 28), "Quest Board", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, COL)
	var y := VIEW_AT.y + 50.0
	for r: Dictionary in _rows:
		var rr := Rect2(VIEW_AT.x + 10.0, y, VIEW.x - 20.0, ROW_H - 4.0)
		draw_rect(rr, Color("#4a3a2c"))
		draw_rect(rr, LINE, false, 1.0)
		var c := COL if bool(r.present) else DIM
		draw_string(_font, rr.position + Vector2(8, 15), "%s: %s" % [r.title, r.goal], HORIZONTAL_ALIGNMENT_LEFT, VIEW.x - BTN.x - 50.0, 11, c)
		draw_string(_font, rr.position + Vector2(8, 32), "Reward: " + String(r.reward), HORIZONTAL_ALIGNMENT_LEFT, VIEW.x - BTN.x - 50.0, 10, DIM)
		y += ROW_H

func _unhandled_input(e: InputEvent) -> void:
	if not is_inside_tree() or not open:
		return
	if e.is_action_pressed("ui_cancel") and not e.is_echo():
		get_viewport().set_input_as_handled()
		close_board()
