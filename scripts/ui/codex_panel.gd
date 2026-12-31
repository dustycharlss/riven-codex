## Achievements and Bestiary, unified with Squid's 2x UI kit (panel_darkstone_9s TILE,
## panel_parchment_9s detail page, title_banner_9s, 48x48 close button, <150 ms fade / Comfort instant cut).
class_name CodexPanel
extends Control

const VIEW := Vector2(520, 310)
const COL := Color("#f8eed6")
const DIM := Color("#beaa8a")
const GOLD := Color("#dfb464")
const INK := Color("#1c1420")
const SEPIA := Color("#3a2c22")
const ROW := Color("#231c2c")
const ROW_ON := Color("#32283d")
const LINE := Color("#dfb464")
const ROWS := 5
const ROW_H := 40.0
const LIST_W := 148.0

var main: Node
var open := false
var tab := "ach"           # ach | best
var page := 0
var sel := ""              # selected bestiary kind
var controls: Dictionary = {}
var _btns: Array = []
var _font: Font
var _panel_sb: StyleBoxTexture
var _accent_sb: StyleBoxTexture
var _parch_sb: StyleBoxTexture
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
	_parch_sb = UiSkin.kit_box("panel_parchment_9s", Vector4(12, 12, 12, 12))
	_banner_sb = UiSkin.kit_box("title_banner_9s", Vector4(12, 4, 12, 4))
	_banner_acc_sb = UiSkin.kit_box("title_banner_accent_mask_9s", Vector4(12, 4, 12, 4), false, true)
	if Settings != null:
		var on_cx := func():
			if not is_instance_valid(self): return
			theme = UiKit.make_theme()
			if _accent_sb: _accent_sb.modulate_color = Settings.ui_accent_color()
			if _banner_acc_sb: _banner_acc_sb.modulate_color = Settings.ui_accent_color()
			queue_redraw()
		Settings.ui_theme_changed.connect(on_cx)
		tree_exiting.connect(func():
			if Settings.ui_theme_changed.is_connected(on_cx):
				Settings.ui_theme_changed.disconnect(on_cx))

func _view_at() -> Vector2:
	return UiKit.center_pos(self, VIEW, 34.0)

func panel_rect() -> Rect2:
	return Rect2(_view_at(), VIEW)

func open_panel(which := "ach") -> void:
	if main and main.get("pause_menu") and main.pause_menu.is_open():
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
	UiKit.animate_open(self, Vector2.ZERO)

func close_panel() -> void:
	open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if main and main.get("player") and (main.get("inventory_ui") == null or not main.inventory_ui.visible) and (main.get("spellbook") == null or not main.spellbook.visible):
		main.player.input_locked = false

func _ch() -> CharacterData:
	return Achievements.char_of(main)

func page_count() -> int:
	var n := Achievements.list().size() if tab == "ach" else Achievements.kinds().size()
	return maxi(ceili(float(n) / float(ROWS)), 1)

func _add_btn(name: String, b: Button, at: Vector2, sz: Vector2) -> Button:
	b.position = at
	b.size = sz
	b.custom_minimum_size = sz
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
	var va := _view_at()
	var x := va.x + 14.0
	var ty := va.y + 18.0
	var focus_list: Array = []

	var ta := UiKit.kit_tab("Achievements", tab == "ach", func(): _set_tab("ach"), 120.0)
	_add_btn("tab_ach", ta, Vector2(x, ty), Vector2(120, 40))
	var tb := UiKit.kit_tab("Bestiary", tab == "best", func(): _set_tab("best"), 96.0)
	_add_btn("tab_best", tb, Vector2(x + 124.0, ty), Vector2(96, 40))
	focus_list.append(ta)
	focus_list.append(tb)

	var cb := UiKit.close_button(close_panel)
	_add_btn("close", cb, Vector2(va.x + VIEW.x - UiKit.MIN_TOUCH_H - 8.0, va.y + 8.0), Vector2(UiKit.MIN_TOUCH_H, UiKit.MIN_TOUCH_H))

	var py := va.y + VIEW.y - UiKit.MIN_TOUCH_H - 6.0
	var pv := UiKit.kit_button("Prev", func(): _page(-1), Vector2(84, UiKit.MIN_TOUCH_H))
	pv.disabled = page <= 0
	_add_btn("prev", pv, Vector2(x, py), Vector2(84, UiKit.MIN_TOUCH_H))
	var nx := UiKit.kit_button("Next", func(): _page(1), Vector2(84, UiKit.MIN_TOUCH_H))
	nx.disabled = page >= page_count() - 1
	_add_btn("next", nx, Vector2(x + 90.0, py), Vector2(84, UiKit.MIN_TOUCH_H))

	var top_y := va.y + 62.0
	if tab == "best":
		var ks: Array = Achievements.kinds()
		var ch := _ch()
		for i in ROWS:
			var idx := page * ROWS + i
			if idx >= ks.size():
				break
			var kind := String(ks[idx])
			var known := Achievements.seen(ch, kind)
			var b := Button.new()
			b.text = Achievements.kind_name(kind) if known else "???"
			b.focus_mode = Control.FOCUS_ALL
			b.clip_text = true
			b.add_theme_font_size_override("font_size", 9)
			UiKit.decorate_button(b)
			b.pressed.connect(func():
				Sfx.play("ui_click")
				_pick(kind))
			_add_btn("kind_" + kind, b, Vector2(x, top_y + ROW_H * float(i)), Vector2(LIST_W, 40))
			focus_list.append(b)
		if sel == "" and ks.size() > 0:
			sel = String(ks[page * ROWS])

	if not pv.disabled: focus_list.append(pv)
	if not nx.disabled: focus_list.append(nx)
	focus_list.append(cb)
	UiKit.wire_focus_chain(focus_list, false, true)
	if not focus_list.is_empty() and is_inside_tree():
		(focus_list[0] as Control).grab_focus()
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
	var vs := UiKit.view_size(self)
	var va := _view_at()
	var acc := Settings.ui_accent_color() if Settings != null else GOLD
	var tc := Settings.ui_text_color(COL) if Settings != null else COL
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.05, 0.04, 0.06, 0.55))

	# Darkstone 9-slice TILE panel + tinted accent mask
	if _panel_sb:
		_panel_sb.modulate_color = Settings.ui_panel_modulate() if Settings != null else Color.WHITE
		draw_style_box(_panel_sb, Rect2(va, VIEW))
	if _accent_sb:
		_accent_sb.modulate_color = acc
		draw_style_box(_accent_sb, Rect2(va, VIEW))

	# Centered title banner on top edge
	var title := "BESTIARY" if tab == "best" else "ACHIEVEMENTS"
	var bw := 176.0
	var br := Rect2(va.x + (VIEW.x - bw) * 0.5, va.y - 12.0, bw, 28.0)
	if _banner_sb:
		draw_style_box(_banner_sb, br)
	if _banner_acc_sb:
		_banner_acc_sb.modulate_color = acc
		draw_style_box(_banner_acc_sb, br)
	draw_string(_font, br.position + Vector2(0, 19), title, HORIZONTAL_ALIGNMENT_CENTER, bw, 11, tc)

	var ch := _ch()
	if ch == null:
		return
	var py := va.y + VIEW.y - UiKit.MIN_TOUCH_H - 6.0
	var pg := "Page %d / %d" % [page + 1, page_count()]
	draw_string(_font, Vector2(va.x + 196.0, py + 28.0), pg, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, DIM)
	if tab == "ach":
		var total := Achievements.list().size()
		draw_string(_font, Vector2(va.x + 286.0, py + 28.0), "%d of %d earned" % [Achievements.earned_count(ch), total], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, acc)
		_draw_achievements(ch, va, acc, tc)
	else:
		draw_string(_font, Vector2(va.x + 286.0, py + 28.0), "%d seen, %d defeated" % [Achievements.seen_count(ch), Achievements.slain_count(ch)], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, acc)
		_draw_bestiary(ch, va, acc)

func _draw_achievements(ch: CharacterData, va: Vector2, acc: Color, tc: Color) -> void:
	var list: Array = Achievements.list()
	var top_y := va.y + 62.0
	for i in ROWS:
		var idx := page * ROWS + i
		if idx >= list.size():
			break
		var a: Dictionary = list[idx]
		var done := Achievements.earned(ch, String(a.id))
		var rr := Rect2(va.x + 14.0, top_y + ROW_H * float(i), VIEW.x - 28.0, 36.0)
		draw_rect(rr, ROW_ON if done else ROW)
		draw_rect(rr, acc if done else Color(acc.r, acc.g, acc.b, 0.35), false, 1.0)
		var c := tc if done else DIM
		draw_string(_font, rr.position + Vector2(30, 14), String(a.name), HORIZONTAL_ALIGNMENT_LEFT, 300, 10, acc if done else c)
		draw_string(_font, rr.position + Vector2(30, 28), String(a.desc), HORIZONTAL_ALIGNMENT_LEFT, rr.size.x - 120.0, 8, c)
		var pt := Achievements.progress_text(ch, main, a)
		draw_string(_font, rr.position + Vector2(rr.size.x - 86.0, 22), pt, HORIZONTAL_ALIGNMENT_RIGHT, 78, 9, acc if done else DIM)
		var bx := rr.position + Vector2(8, 11)
		draw_rect(Rect2(bx, Vector2(14, 14)), acc if done else DIM, false, 1.0)
		if done:
			draw_polyline(PackedVector2Array([bx + Vector2(3, 7), bx + Vector2(6, 10), bx + Vector2(11, 4)]), acc, 2.0)

func _draw_bestiary(ch: CharacterData, va: Vector2, acc: Color) -> void:
	var ks: Array = Achievements.kinds()
	var x := va.x + 14.0
	var top_y := va.y + 62.0
	for i in ROWS:
		var idx := page * ROWS + i
		if idx >= ks.size():
			break
		if String(ks[idx]) == sel:
			draw_rect(Rect2(x - 2.0, top_y + ROW_H * float(i) - 1.0, LIST_W + 4.0, 42.0), acc, false, 1.5)
	if sel == "":
		return
	var known := Achievements.seen(ch, sel)
	var dx := x + LIST_W + 12.0
	var dw := VIEW.x - (dx - va.x) - 14.0
	var dr := Rect2(dx, top_y, dw, 194.0)
	# Warm vellum parchment detail card (TILE 9-slice, dark ink typography per Squid's kit guide)
	if _parch_sb:
		draw_style_box(_parch_sb, dr)
	else:
		draw_rect(dr, Color("#e8d8b0"))
	if not known:
		draw_string(_font, Vector2(dx + 14.0, top_y + 26.0), "Not seen yet", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
		draw_multiline_string(_font, Vector2(dx + 14.0, top_y + 46.0), "This page fills in the first time you meet it, in the world or the arena.", HORIZONTAL_ALIGNMENT_LEFT, dw - 28.0, 9, 4, SEPIA)
		return
	var info: Dictionary = Achievements.lore().get(sel, {})
	var y := top_y + 24.0
	draw_string(_font, Vector2(dx + 14.0, y), Achievements.kind_name(sel), HORIZONTAL_ALIGNMENT_LEFT, dw - 104.0, 12, INK)
	var kills := Achievements.kills_of(ch, sel)
	draw_string(_font, Vector2(dx + 14.0, y + 14.0), "Defeated %d" % kills if kills > 0 else "Not defeated yet", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, SEPIA)
	_draw_portrait(Rect2(dr.end.x - 88.0, top_y + 10.0, 76.0, 58.0))
	var w := dw - 104.0
	var lore := String(info.get("lore", ""))
	draw_multiline_string(_font, Vector2(dx + 14.0, y + 32.0), lore, HORIZONTAL_ALIGNMENT_LEFT, w, 9, 4, SEPIA)
	var lore_h := _font.get_multiline_string_size(lore, HORIZONTAL_ALIGNMENT_LEFT, w, 9, 4)
	var by := maxf(y + 32.0 + lore_h.y + 8.0, top_y + 84.0)
	draw_string(_font, Vector2(dx + 14.0, by), "FOUND IN", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, INK)
	draw_multiline_string(_font, Vector2(dx + 14.0, by + 12.0), String(info.get("areas", "")), HORIZONTAL_ALIGNMENT_LEFT, dw - 28.0, 9, 2, SEPIA)
	draw_string(_font, Vector2(dx + 14.0, by + 40.0), "DROPS", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, INK)
	var drops := Achievements.drops_line(sel) if kills > 0 else "Defeat one to learn what it leaves."
	draw_multiline_string(_font, Vector2(dx + 14.0, by + 52.0), drops, HORIZONTAL_ALIGNMENT_LEFT, dw - 28.0, 9, 3, SEPIA)

func _draw_portrait(box: Rect2) -> void:
	var art := CreatureArt.for_kind(sel)
	if art == null:
		return
	var t: Texture2D = art.texture("idle")
	if t == null:
		return
	var fs := art.frame_size
	var s := minf(box.size.x / fs.x, box.size.y / fs.y)
	s = floorf(s) if s >= 1.0 else s
	var sz := fs * s
	var at := box.position + Vector2(box.size.x - sz.x, box.size.y - sz.y) * 0.5
	draw_texture_rect_region(t, Rect2(at.round(), sz.round()), Rect2(Vector2.ZERO, fs))

func _unhandled_input(e: InputEvent) -> void:
	if not is_inside_tree() or not open:
		return
	if e.is_action_pressed("ui_cancel") and not e.is_echo():
		get_viewport().set_input_as_handled()
		close_panel()
