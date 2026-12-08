## Achievements and Bestiary (batch 8 step d), opened from the pause menu. One 500x316 plate at (70, 22) with two tabs.
## Achievements: 5 rows a page (40 achievements, 8 pages). Bestiary: a 5-button list on the left (13 foes, 3 pages) and the
## selected foe on the right: art, lore, where it spawns, drops (after the first kill) and kills. Every button is >= 40 px tall.
## Steady plate, no flash, no motion, nothing scrolls or spills at 640x360. Paging uses Prev / Next.
class_name CodexPanel
extends Control

const VIEW := Vector2(500, 316)
const VIEW_AT := Vector2(70, 22)
const COL := Color("#d8c8a0")
const DIM := Color("#9a8a6a")
const GOLD := Color("#e6c98a")
const INK := Color("#3a2a1e")
const ROW := Color("#4a3a2c")
const ROW_ON := Color("#5a4a34")
const LINE := Color("#c9a66b")
const ROWS := 5
const ROW_H := 44.0
const TOP := 72.0          # first row y (screen)
const LIST_W := 140.0
const DETAIL_X := 230.0    # screen x of the Bestiary detail column
const DETAIL_W := 320.0

var main: Node
var open := false
var tab := "ach"           # ach | best
var page := 0
var sel := ""              # selected bestiary kind
var controls: Dictionary = {}
var _btns: Array = []
var _font: Font

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = ThemeDB.fallback_font

func open_panel(which := "ach") -> void:
	if main and main.get("pause_menu") and main.pause_menu.visible:
		return
	open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	tab = which
	page = 0
	sel = ""
	refresh()
	if main and main.get("player") and not main.player.input_locked:
		main.player.input_locked = true

func close_panel() -> void:
	open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if main and main.get("player") and (main.get("inventory_ui") == null or not main.inventory_ui.visible) and (main.get("spellbook") == null or not main.spellbook.visible) and (main.get("chart_ui") == null or not main.chart_ui.visible):
		main.player.input_locked = false

func _ch() -> CharacterData:
	return Achievements.char_of(main)

func page_count() -> int:
	var n := Achievements.list().size() if tab == "ach" else Achievements.kinds().size()
	return maxi(ceili(float(n) / float(ROWS)), 1)

func _button(name: String, text: String, at: Vector2, sz: Vector2, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.position = at
	b.size = sz
	b.pressed.connect(cb)
	add_child(b)
	_btns.append(b)
	controls[name] = b
	return b

func refresh() -> void:
	for b: Button in _btns:
		remove_child(b)
		b.queue_free()
	_btns = []
	controls = {}
	page = clampi(page, 0, page_count() - 1)
	var x := VIEW_AT.x + 10.0
	var ty := VIEW_AT.y + 4.0
	var ta := _button("tab_ach", "Achievements", Vector2(x, ty), Vector2(124, 40), func(): _set_tab("ach"))
	var tb := _button("tab_best", "Bestiary", Vector2(x + 128.0, ty), Vector2(90, 40), func(): _set_tab("best"))
	for tbn: Array in [[ta, "ach"], [tb, "best"]]:   # flat tabs; the open one is plated and underlined in _draw, in gold text
		var tbtn: Button = tbn[0]
		var on: bool = tab == String(tbn[1])
		tbtn.flat = true
		for cn: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			tbtn.add_theme_color_override(cn, GOLD if on else COL)
	_button("close", "Close", Vector2(VIEW_AT.x + VIEW.x - 66.0, ty), Vector2(56, 40), close_panel)
	var py := VIEW_AT.y + VIEW.y - 44.0
	var pv := _button("prev", "Prev", Vector2(x, py), Vector2(76, 40), func(): _page(-1))
	var nx := _button("next", "Next", Vector2(x + 82.0, py), Vector2(76, 40), func(): _page(1))
	pv.disabled = page <= 0
	nx.disabled = page >= page_count() - 1
	if tab == "best":
		var ks: Array = Achievements.kinds()
		var ch := _ch()
		for i in ROWS:
			var idx := page * ROWS + i
			if idx >= ks.size():
				break
			var kind := String(ks[idx])
			var known := Achievements.seen(ch, kind)
			var b := _button("kind_" + kind, Achievements.kind_name(kind) if known else "???", Vector2(x, TOP + ROW_H * float(i)), Vector2(LIST_W, 40), func(): _pick(kind))
			b.disabled = false
			b.clip_text = true
			b.add_theme_font_size_override("font_size", 10)
		if sel == "" and ks.size() > 0:
			sel = String(ks[page * ROWS])
	queue_redraw()

func _set_tab(t: String) -> void:
	tab = t
	page = 0
	sel = ""
	refresh()

func _page(d: int) -> void:
	page = clampi(page + d, 0, page_count() - 1)
	if tab == "best":
		sel = String(Achievements.kinds()[page * ROWS])
	refresh()

func _pick(kind: String) -> void:
	sel = kind
	queue_redraw()

func _draw() -> void:
	if not open:
		return
	draw_rect(Rect2(Vector2.ZERO, Vector2(640, 360)), Color(0.05, 0.04, 0.04, 0.45))
	draw_rect(Rect2(VIEW_AT, VIEW), INK)
	draw_rect(Rect2(VIEW_AT, VIEW), LINE, false, 1.0)
	var ch := _ch()
	if ch == null:
		return
	var tx := VIEW_AT.x + 10.0 + (0.0 if tab == "ach" else 128.0)
	var tw := 124.0 if tab == "ach" else 90.0
	draw_rect(Rect2(tx, VIEW_AT.y + 4.0, tw, 40.0), ROW_ON)
	draw_rect(Rect2(tx, VIEW_AT.y + 42.0, tw, 2.0), GOLD)
	var py := VIEW_AT.y + VIEW.y - 44.0
	var pg := "Page %d / %d" % [page + 1, page_count()]
	draw_string(_font, Vector2(VIEW_AT.x + 176.0, py + 24.0), pg, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, DIM)
	if tab == "ach":
		var total := Achievements.list().size()
		draw_string(_font, Vector2(VIEW_AT.x + 270.0, py + 24.0), "%d of %d earned" % [Achievements.earned_count(ch), total], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, GOLD)
		_draw_achievements(ch)
	else:
		draw_string(_font, Vector2(VIEW_AT.x + 270.0, py + 24.0), "%d seen, %d defeated" % [Achievements.seen_count(ch), Achievements.slain_count(ch)], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, GOLD)
		_draw_bestiary(ch)

func _draw_achievements(ch: CharacterData) -> void:
	var list: Array = Achievements.list()
	for i in ROWS:
		var idx := page * ROWS + i
		if idx >= list.size():
			break
		var a: Dictionary = list[idx]
		var done := Achievements.earned(ch, String(a.id))
		var rr := Rect2(VIEW_AT.x + 10.0, TOP + ROW_H * float(i), VIEW.x - 20.0, 40.0)
		draw_rect(rr, ROW_ON if done else ROW)
		draw_rect(rr, LINE if done else Color(LINE.r, LINE.g, LINE.b, 0.45), false, 1.0)
		var c := COL if done else DIM
		draw_string(_font, rr.position + Vector2(30, 16), String(a.name), HORIZONTAL_ALIGNMENT_LEFT, 300, 11, GOLD if done else c)
		draw_string(_font, rr.position + Vector2(30, 31), String(a.desc), HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 120.0, 9, c)
		var pt := Achievements.progress_text(ch, main, a)
		draw_string(_font, rr.position + Vector2(rr.size.x - 86.0, 24), pt, HORIZONTAL_ALIGNMENT_RIGHT, 78, 10, GOLD if done else DIM)
		# a drawn check mark (done) or an empty box (not yet)
		var bx := rr.position + Vector2(8, 12)
		draw_rect(Rect2(bx, Vector2(14, 14)), LINE if done else DIM, false, 1.0)
		if done:
			draw_polyline(PackedVector2Array([bx + Vector2(3, 7), bx + Vector2(6, 10), bx + Vector2(11, 4)]), GOLD, 2.0)

func _draw_bestiary(ch: CharacterData) -> void:
	var ks: Array = Achievements.kinds()
	var x := VIEW_AT.x + 10.0
	for i in ROWS:
		var idx := page * ROWS + i
		if idx >= ks.size():
			break
		if String(ks[idx]) == sel:
			draw_rect(Rect2(x - 3.0, TOP + ROW_H * float(i) - 2.0, LIST_W + 6.0, 44.0), LINE, false, 1.0)
	if sel == "":
		return
	var known := Achievements.seen(ch, sel)
	var dx := DETAIL_X
	var info: Dictionary = Achievements.lore().get(sel, {})
	var dr := Rect2(dx - 6.0, TOP - 2.0, 6.0 + VIEW.x - (dx - VIEW_AT.x) - 10.0, 222.0)
	draw_rect(dr, ROW)
	draw_rect(dr, Color(LINE.r, LINE.g, LINE.b, 0.45), false, 1.0)
	if not known:
		draw_string(_font, Vector2(dx + 6.0, TOP + 22.0), "Not seen yet", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, DIM)
		draw_multiline_string(_font, Vector2(dx + 6.0, TOP + 42.0), "This page fills in the first time you meet it, in the world or the arena.", HORIZONTAL_ALIGNMENT_LEFT, DETAIL_W - 24.0, 10, 4, DIM)
		return
	var y := TOP + 18.0
	draw_string(_font, Vector2(dx + 6.0, y), Achievements.kind_name(sel), HORIZONTAL_ALIGNMENT_LEFT, DETAIL_W - 100.0, 13, GOLD)
	var kills := Achievements.kills_of(ch, sel)
	draw_string(_font, Vector2(dx + 6.0, y + 16.0), "Defeated %d" % kills if kills > 0 else "Not defeated yet", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, DIM)
	_draw_portrait(Rect2(dr.end.x - 86.0, TOP + 4.0, 80.0, 64.0))
	var w := DETAIL_W - 100.0
	var lore := String(info.get("lore", ""))
	draw_multiline_string(_font, Vector2(dx + 6.0, y + 36.0), lore, HORIZONTAL_ALIGNMENT_LEFT, w, 10, 5, COL)
	var lore_h := _font.get_multiline_string_size(lore, HORIZONTAL_ALIGNMENT_LEFT, w, 10, 5)
	var by := maxf(y + 36.0 + lore_h.y + 6.0, TOP + 82.0)
	draw_string(_font, Vector2(dx + 6.0, by), "Found in", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, DIM)
	draw_multiline_string(_font, Vector2(dx + 6.0, by + 13.0), String(info.get("areas", "")), HORIZONTAL_ALIGNMENT_LEFT, DETAIL_W - 24.0, 10, 2, COL)
	draw_string(_font, Vector2(dx + 6.0, by + 46.0), "Drops", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, DIM)
	var drops := Achievements.drops_line(sel) if kills > 0 else "Defeat one to learn what it leaves."
	draw_multiline_string(_font, Vector2(dx + 6.0, by + 59.0), drops, HORIZONTAL_ALIGNMENT_LEFT, DETAIL_W - 24.0, 10, 3, COL if kills > 0 else DIM)

func _draw_portrait(box: Rect2) -> void:
	var art := CreatureArt.for_kind(sel)
	if art == null:
		return
	var t: Texture2D = art.texture("idle")
	if t == null:
		return
	var fs := art.frame_size
	var s := minf(box.size.x / fs.x, box.size.y / fs.y)
	s = floorf(s) if s >= 1.0 else s   # whole-number scale keeps the pixels crisp
	var sz := fs * s
	var at := box.position + Vector2(box.size.x - sz.x, box.size.y - sz.y) * 0.5
	draw_texture_rect_region(t, Rect2(at.round(), sz.round()), Rect2(Vector2.ZERO, fs))

func _unhandled_input(e: InputEvent) -> void:
	if not is_inside_tree() or not open:
		return
	if e.is_action_pressed("ui_cancel") and not e.is_echo():
		get_viewport().set_input_as_handled()
		close_panel()
