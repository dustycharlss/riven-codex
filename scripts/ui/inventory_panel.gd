## Inventory (V, touch PACK): a Terraria-style pack grid (user steer 2026-11-30 11:14; replaces the Worn / Gear / Pack
## tabs). 640x360 layout, every target 40x40 or bigger, steady states only (no flash, no motion, the camera never moves):
##  - the hotbar row (slots 0-7) stays where it is on the HUD (x 8, y 36) and the 4 backpack rows open under it;
##  - right of the grid: Head / Body / Feet and the trinket column (Squid's 48 px equip frames, 9-sliced to 40),
##    Sort, Split, the trash slot and the held stack;
##  - far right: a small crafting list of what the stations in reach can make right now (hand always; the bench / the
##    Emberkiln / the Tinker's Anvil within 4 tiles); tap a row to make one;
##  - Recipes (40 px, next to Close): arm it, then tap / click a stack to open the recipe browser (what makes it,
##    what it makes). Long-press stays Split. Works on phone touch.
##  - the info line along the bottom (y 258-298) stays clear of the card hand (y 312).
## Moving: tap a stack to pick it into the cursor, tap a slot to place / merge / swap (never a drag); hold a stack
## (0.45 s) or arm Split and tap to take half; double-tap a gear piece to wear it. Desktop: click, Shift+click quick
## move (hotbar <-> backpack, gear goes on), right-click takes half. Stacks: 999, gear 1 (Pack).
class_name InventoryPanel
extends Control

const SLOT := 48.0
const PITCH := 48.0
const GRID := Vector2(4, 28)
const PLATE := Rect2(0, 14, 640, 294)
const EQUIP_X := 392.0
const TRINK_X := 440.0
const CRAFT_X := 492.0
const CRAFT_W := 144.0
const CRAFT_ROWS := 3
const INFO := Rect2(10, 272, 620, 30)
const LONG_PRESS := 0.45
const DOUBLE_TAP_MS := 350
const SLOT_LABEL := {"head": "Head", "body": "Body", "feet": "Feet", "trinket_1": "Trinket 1", "trinket_2": "Trinket 2", "trinket_3": "Trinket 3", "accessory_1": "Accessory 1", "accessory_2": "Accessory 2"}
const EQUIP_POS := {"head": Vector2(EQUIP_X, 76), "body": Vector2(EQUIP_X, 124), "feet": Vector2(EQUIP_X, 172),
	"trinket_1": Vector2(TRINK_X, 76), "trinket_2": Vector2(TRINK_X, 124), "trinket_3": Vector2(TRINK_X, 172),
	"accessory_1": Vector2(TRINK_X, 76), "accessory_2": Vector2(TRINK_X, 124)}

var main: Node
var msg := ""
var split_armed := false
var recipes_armed := false
var recipe_guide: RecipeGuide
var closed_frame := -1
var craft_page := 0
var slot_btns: Array = []        # Button x Pack.SIZE
var equip_btns := {}             # slot -> Button
var craft_btns: Array = []
var sort_btn: Button
var split_btn: Button
var trash_btn: Button
var held_btn: Button
var close_btn: Button
var up_btn: Button
var down_btn: Button
var compass_btn: Button       # the Pathfinder Compass arrow (home / new biome / off): shows while it is worn
var recipes_btn: Button       # arm to inspect a stack in the recipe browser
var col_btn: Button           # switch the right column between trinkets and accessories
var acc_page := false
var _info: Label
var _craft_lbl: Label
var _page_lbl: Label
var gulth_lbl: Label           # "Gulth 143": the purse, steady, bottom right of the plate
var _bg: Panel
var _press_i := -1
var _press_t := 0.0
var _press_done := false
var _last_tap_i := -1
var _last_tap_ms := -100000
var _last_pick_gear := false
var _sig := 0
static var _sb_cache := {}

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bg = Panel.new()
	_bg.position = PLATE.position
	_bg.size = PLATE.size
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kit_sb := UiSkin.kit_box("panel_darkstone_9s", Vector4(12, 12, 12, 12))
	_bg.add_theme_stylebox_override("panel", kit_sb)
	var acc := UiSkin.make_nine_patch("panel_accent_mask_9s", true)
	acc.name = "_panel_accent"
	_bg.add_child(acc)
	var bw := 196.0
	var banner := UiSkin.make_nine_patch("title_banner_9s", false)
	banner.set_anchors_preset(Control.PRESET_TOP_LEFT)
	banner.position = Vector2((PLATE.size.x - bw) * 0.5, -14.0)
	banner.size = Vector2(bw, 26.0)
	_bg.add_child(banner)
	banner.add_child(UiSkin.make_nine_patch("title_banner_accent_mask_9s", true))
	var btl := UiKit.label("INVENTORY & CRAFTING", 10, UiSkin.CREAM)
	btl.set_anchors_preset(Control.PRESET_FULL_RECT)
	btl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.add_child(btl)
	if Settings != null:
		_bg.self_modulate = Settings.ui_panel_modulate()
		Settings.watch_ui(_bg, "panel")
	add_child(_bg)
	for i in Pack.SIZE:
		var b := _slot_button(slot_pos(i))
		b.gui_input.connect(_slot_input.bind(i))
		b.pressed.connect(func(): tap_slot(i))   # keyboard / pad (ui_accept); mouse + taps go through _slot_input
		slot_btns.append(b)
	for s: String in Gear.SLOTS:
		var eb := _slot_button(EQUIP_POS[s])
		eb.tooltip_text = SLOT_LABEL[s]
		eb.gui_input.connect(_equip_input.bind(s))
		eb.pressed.connect(func(): tap_equip(s))
		equip_btns[s] = eb
	sort_btn = _text_button("Sort", Vector2(EQUIP_X, 28), Vector2(48, 48), sort_pack)
	split_btn = _text_button("Split", Vector2(TRINK_X, 28), Vector2(48, 48), toggle_split)
	recipes_btn = _text_button("Info", Vector2(CRAFT_X, 28), Vector2(48, 48), toggle_recipes)
	recipes_btn.add_theme_font_size_override("font_size", 9)
	recipes_btn.tooltip_text = "Recipe browser: arm, then tap a stack to see what makes it and what it makes"
	col_btn = _text_button("Acc", Vector2(CRAFT_X + 48, 28), Vector2(48, 48), toggle_col)
	col_btn.add_theme_font_size_override("font_size", 8)
	col_btn.tooltip_text = "Accessory slots"
	close_btn = UiKit.close_button(close_panel)
	close_btn.position = Vector2(CRAFT_X + 96, 28)
	add_child(close_btn)
	trash_btn = _slot_button(Vector2(EQUIP_X, 220))
	trash_btn.tooltip_text = "Trash: drop the held stack here (tap again to take it back)"
	trash_btn.gui_input.connect(_misc_input.bind("trash"))
	trash_btn.pressed.connect(tap_trash)
	held_btn = _slot_button(Vector2(TRINK_X, 220))
	held_btn.tooltip_text = "Held stack: tap to put it back in the pack"
	held_btn.gui_input.connect(_misc_input.bind("held"))
	held_btn.pressed.connect(put_back)
	_craft_lbl = _label(Vector2(436, 268), 8, Color8(246, 224, 168))   # 246 cap (comfort rule)
	_craft_lbl.size = Vector2(188, 14)
	_craft_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_craft_lbl.clip_text = true
	for r in CRAFT_ROWS:
		var cb := _text_button("", Vector2(CRAFT_X, 76 + r * PITCH), Vector2(CRAFT_W, 48), func(): craft_row(r))
		cb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		cb.add_theme_font_size_override("font_size", 8)
		cb.expand_icon = false
		craft_btns.append(cb)
	up_btn = _text_button("", Vector2(CRAFT_X, 220), Vector2(48, 48), func(): page(-1))
	down_btn = _text_button("", Vector2(CRAFT_X + 48, 220), Vector2(48, 48), func(): page(1))
	up_btn.icon = ListPanel.ui_tex("arrow_left_16_normal")
	down_btn.icon = ListPanel.ui_tex("arrow_right_16_normal")
	for b2: Button in [up_btn, down_btn]:
		b2.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if up_btn.icon == null: up_btn.text = "<"
	if down_btn.icon == null: down_btn.text = ">"
	compass_btn = _text_button("", Vector2(CRAFT_X + 96, 220), Vector2(48, 48), toggle_compass)
	compass_btn.add_theme_font_size_override("font_size", 8)
	compass_btn.tooltip_text = "Pathfinder Compass arrow: home / new biome / off"
	_page_lbl = _label(Vector2(CRAFT_X + 104, 237), 8, Color(0.85, 0.82, 0.76))
	_page_lbl.size = Vector2(40, 14)
	_page_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info = _label(INFO.position, 8, Color(0.95, 0.88, 0.74))
	_info.size = Vector2(420, 32)
	gulth_lbl = _label(Vector2(538, 280), 8, Color8(242, 209, 107))
	gulth_lbl.size = Vector2(86, 14)
	gulth_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD
	recipe_guide = RecipeGuide.new()
	recipe_guide.main = main
	add_child(recipe_guide)
	_info.clip_text = true

static func slot_pos(i: int) -> Vector2:
	return GRID + Vector2((i % Pack.COLS) * PITCH, (i / Pack.COLS) * PITCH)

static func slot_rect(i: int) -> Rect2:
	return Rect2(slot_pos(i), Vector2(SLOT, SLOT))

func _label(at: Vector2, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.position = at
	l.add_theme_font_size_override("font_size", fs)
	RenderFX.set_font_col(l, col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _text_button(t: String, at: Vector2, sz: Vector2, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.position = at
	b.size = sz
	b.custom_minimum_size = sz
	b.add_theme_font_size_override("font_size", 9)
	b.focus_mode = Control.FOCUS_ALL
	ListPanel.kit_compact(b)
	b.pressed.connect(cb)
	add_child(b)
	return b

## Squid's 48 px equip frame 9-sliced (8 px margins) to the 40 px slot; generic grid slots use the plain body frame.
static func frame(slot: String, state: String) -> StyleBox:
	var k := slot + "_" + state
	if not _sb_cache.has(k):
		var t := ListPanel.ui_tex("res://assets/ui/equip/slot_%s_48_%s.png" % [slot, state])
		if t == null:
			var f := StyleBoxFlat.new()
			f.bg_color = Color(0.12, 0.09, 0.13, 0.95)
			f.border_color = Color("#c9a66b") if state == "selected" else Color("#6b4f5e")
			f.set_border_width_all(2 if state == "selected" else 1)
			_sb_cache[k] = f
		else:
			var sb := StyleBoxTexture.new()
			sb.texture = t
			for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				sb.set_texture_margin(side, 8)
			_sb_cache[k] = sb
	return _sb_cache[k]

func _slot_button(at: Vector2) -> Button:
	var b := Button.new()
	b.position = at
	b.size = Vector2(SLOT, SLOT)
	b.custom_minimum_size = Vector2(SLOT, SLOT)
	b.focus_mode = Control.FOCUS_ALL
	b.button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT
	var ic := TextureRect.new()
	ic.name = "Icon"
	ic.position = Vector2(8, 8)
	ic.size = Vector2(32, 32)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	var n := Label.new()
	n.name = "Count"
	n.position = Vector2(2, 33)
	n.size = Vector2(44, 12)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	n.add_theme_font_size_override("font_size", 8)
	n.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88))
	n.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	n.add_theme_constant_override("outline_size", 2)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(n)
	var g := Label.new()
	g.name = "Text"
	g.position = Vector2(2, 2)
	g.size = Vector2(44, 44)
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	g.autowrap_mode = TextServer.AUTOWRAP_WORD
	g.add_theme_font_size_override("font_size", 7)
	g.add_theme_color_override("font_color", Color(0.85, 0.8, 0.72))
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(g)
	add_child(b)
	return b

func _paint(b: Button, slot_kind: String, state: String, id: String, n: int, text := "") -> void:
	var sb := frame(slot_kind, state)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, sb if st != "focus" else ListPanel._sbt("focus_ring", 6) if ListPanel._sbt("focus_ring", 6) else StyleBoxEmpty.new())
	var ic: TextureRect = b.get_node("Icon")
	ic.texture = ListPanel.icon_tex(id) if id != "" else null
	(b.get_node("Count") as Label).text = str(n) if n > 1 else ""
	var tl: Label = b.get_node("Text")
	tl.text = text if text != "" else (Pack.sort_key(id).get_slice("_", 2).left(6) if id != "" and ic.texture == null else "")
	b.tooltip_text = (_name(id) + ("  ·  " + Gear.stat_line(id) if Gear.is_gear(id) else "")) if id != "" else b.tooltip_text

# --- open / close ----------------------------------------------------------------------------------------------
func is_open() -> bool:
	return visible

func panel_rect() -> Rect2:
	return Rect2(_bg.position, _bg.size) if _bg else PLATE

func open_inventory(_t := "") -> void:
	open_panel()

var _open_frame := -1
func open_panel() -> void:
	visible = true
	_open_frame = Engine.get_process_frames()   # the V / PACK press that opened it must not also close it
	msg = ""
	split_armed = false
	recipes_armed = false
	craft_page = 0
	if recipe_guide:
		recipe_guide.main = main
	if main and main.player:
		main.player.input_locked = true
	Sfx.play("ui_click")
	refresh()
	UiKit.animate_open(self, Vector2.ZERO)
	if is_inside_tree() and not slot_btns.is_empty():
		(slot_btns[0] as Control).grab_focus()

func close_panel() -> void:
	if not visible:
		return
	recipes_armed = false
	if recipe_guide and recipe_guide.visible:
		recipe_guide.close_panel()
	put_back()
	visible = false
	closed_frame = Engine.get_process_frames()
	_press_i = -1
	if main and main.player:
		main.player.input_locked = false
		main.player.hot_select(main.player.hot_sel)
	Sfx.play("ui_click")

func _process(d: float) -> void:
	if not visible:
		return
	if _press_i >= 0 and not _press_done:
		_press_t += d
		if _press_t >= LONG_PRESS:   # long-press: half the stack (steady: nothing pulses while you hold)
			_press_done = true
			half_slot(_press_i)
	if (Input.is_action_just_pressed("ui_cancel") or Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("inventory")) and Engine.get_process_frames() != _open_frame:
		close_panel()
		return
	var p := _p()
	var sig := hash([p.inventory, p.cursor, p.trash, p.character.gear if p.character else {}])
	if sig != _sig:
		refresh()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not PLATE.has_point(event.position):
		close_panel()   # tap / click outside the plate closes, like the other panels
		accept_event()

func _p() -> Player:
	return main.player

# --- input on a slot -------------------------------------------------------------------------------------------
## A finger and a mouse button are one input here: a touch counts as a left press; the mouse events Godot emulates
## from that same touch (device -1) are skipped so one tap never acts twice.
func _as_button(ev: InputEvent) -> InputEventMouseButton:
	if ev is InputEventScreenTouch:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = (ev as InputEventScreenTouch).pressed
		mb.position = (ev as InputEventScreenTouch).position
		return mb
	if ev is InputEventMouseButton and ev.device != InputEvent.DEVICE_ID_EMULATION:
		return ev as InputEventMouseButton
	return null

func _slot_input(ev: InputEvent, i: int) -> void:
	var mb := _as_button(ev)
	if mb == null:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			if mb.shift_pressed:
				quick_move(i)
			else:
				_press_i = i
				_press_t = 0.0
				_press_done = false
		else:
			if _press_i == i and not _press_done:
				tap_slot(i)
			_press_i = -1
		accept_event_on(slot_btns[i])
	elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		half_slot(i)
		accept_event_on(slot_btns[i])

func _equip_input(ev: InputEvent, s: String) -> void:
	var mb := _as_button(ev)
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if not mb.pressed:
			tap_equip(s)
		accept_event_on(equip_btns[s])

func _misc_input(ev: InputEvent, what: String) -> void:
	var mb := _as_button(ev)
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if not mb.pressed:
			if what == "trash":
				tap_trash()
			else:
				put_back()
		accept_event_on(trash_btn if what == "trash" else held_btn)

func accept_event_on(c: Control) -> void:
	c.accept_event()

# --- moves -----------------------------------------------------------------------------------------------------
func _name(id: String) -> String:
	if id == Gulth.ID:
		return Gulth.NAME
	if Gear.is_gear(id) or id in Gear.MATERIALS or MinePicks.is_pick(id):
		return Gear.name_of(id)
	return Bench.name_of(id) if not Bench.recipe(id).is_empty() else id.replace("_", " ").capitalize()

func _done(sl: Array) -> void:
	var p := _p()
	Pack.sync(p.inventory, sl, p.cursor)
	if not p.cursor.is_empty():
		Sfx.play("ui_click")
	p.hot_select(p.hot_sel)
	refresh()

## Tap / click: pick up, place, merge (up to the stack cap) or swap. A second tap on the same gear piece within
## 0.35 s (double-tap) puts it back and wears it.
func tap_slot(i: int) -> void:
	var p := _p()
	var sl := p.pack()
	var now := Time.get_ticks_msec()
	var dbl := _last_tap_i == i and now - _last_tap_ms <= DOUBLE_TAP_MS
	_last_tap_i = i
	_last_tap_ms = now
	if recipes_armed:
		var look: Dictionary = sl[i] if not sl[i].is_empty() else p.cursor
		if not look.is_empty():
			open_recipe(String(look.id))
		return
	if split_armed:
		split_armed = false
		half_slot(i)
		return
	var s: Dictionary = sl[i]
	var cur: Dictionary = p.cursor
	if dbl and _last_pick_gear and s.is_empty() and not cur.is_empty() and Gear.is_gear(String(cur.id)):
		sl[i] = cur.duplicate()
		p.cursor = {}
		_last_pick_gear = false
		quick_equip(i)
		return
	_last_pick_gear = false
	if cur.is_empty():
		if s.is_empty():
			return
		p.cursor = s.duplicate()
		sl[i] = {}
		_last_pick_gear = Gear.is_gear(String(s.id))
		msg = _describe(String(s.id))
	elif s.is_empty():
		sl[i] = cur.duplicate()
		p.cursor = {}
		msg = ""
	elif String(s.id) == String(cur.id):
		var room := Pack.cap(String(s.id)) - int(s.n)
		var mv := mini(room, int(cur.n))
		sl[i] = {"id": s.id, "n": int(s.n) + mv}
		p.cursor = {} if int(cur.n) - mv <= 0 else {"id": cur.id, "n": int(cur.n) - mv}
		msg = "Stack full (%d)" % Pack.cap(String(s.id)) if mv < int(cur.n) else ""
	else:
		sl[i] = cur.duplicate()
		p.cursor = s.duplicate()
		msg = _describe(String(s.id))
	_done(sl)

## Long-press / right-click / Split: take half the stack (rounded down; a single item comes whole).
func half_slot(i: int) -> void:
	var p := _p()
	var sl := p.pack()
	var s: Dictionary = sl[i]
	if s.is_empty():
		return
	var n := int(s.n)
	var take := maxi(n / 2, 1)
	if p.cursor.is_empty():
		p.cursor = {"id": s.id, "n": take}
	elif String(p.cursor.id) == String(s.id):
		take = mini(take, Pack.cap(String(s.id)) - int(p.cursor.n))
		if take <= 0:
			return
		p.cursor = {"id": s.id, "n": int(p.cursor.n) + take}
	else:
		return
	sl[i] = {} if n - take <= 0 else {"id": s.id, "n": n - take}
	msg = "Took %d %s" % [take, _name(String(s.id))]
	_done(sl)

## Shift+click: gear goes on; anything else moves between the hotbar row and the backpack rows (merging first).
func quick_move(i: int) -> void:
	var p := _p()
	var sl := p.pack()
	var s: Dictionary = sl[i]
	if s.is_empty():
		return
	if Gear.is_gear(String(s.id)):
		quick_equip(i)
		return
	var rng := range(Pack.HOT, Pack.SIZE) if i < Pack.HOT else range(0, Pack.HOT)
	var left := int(s.n)
	var c := Pack.cap(String(s.id))
	for j: int in rng:
		var t: Dictionary = sl[j]
		if left > 0 and not t.is_empty() and String(t.id) == String(s.id) and int(t.n) < c:
			var mv := mini(left, c - int(t.n))
			sl[j] = {"id": t.id, "n": int(t.n) + mv}
			left -= mv
	for j: int in rng:
		if left > 0 and (sl[j] as Dictionary).is_empty():
			sl[j] = {"id": s.id, "n": mini(left, c)}
			left -= mini(left, c)
	sl[i] = {} if left <= 0 else {"id": s.id, "n": left}
	_done(sl)

## Double-tap / Shift+click a gear piece: wear it; what it replaces lands in the same slot.
func quick_equip(i: int) -> void:
	var p := _p()
	var sl := p.pack()
	var s: Dictionary = sl[i]
	if s.is_empty() or not Gear.is_gear(String(s.id)):
		return
	var id := String(s.id)
	var kind := String(Gear.def(id).slot)
	var old := String(p.character.gear.get(kind, "")) if kind not in ["trinket", "accessory"] else ""
	var e := Gear.equip(p, id, Pack.mods_of(s))
	if e != "":
		msg = e
		refresh()
		return
	Pack.sync(p.inventory, sl, p.cursor, i)
	if old != "" and (sl[i] as Dictionary).is_empty():
		for j in Pack.SIZE:
			var t: Dictionary = sl[j]
			if j != i and not t.is_empty() and String(t.id) == old:
				sl[i] = t
				sl[j] = {}
				break
	msg = "Wearing %s. %s" % [Gear.name_of(id), Gear.stat_line(id)]
	_done(sl)

## Tap a worn slot: with gear in hand, wear it there (swap); with an empty hand, take the piece off into the pack.
func tap_equip(slot: String) -> void:
	var p := _p()
	var ch := p.character
	if ch == null:
		return
	if not Gear.slot_open(ch, slot):
		msg = "Opens after the first boss"
		refresh()
		return
	var cur: Dictionary = p.cursor
	if not cur.is_empty():
		var id := String(cur.id)
		if not Gear.is_gear(id) or Gear.slot_kind(slot) != String(Gear.def(id).slot):
			msg = "%s doesn't go there" % _name(id)
			refresh()
			return
		var was := String(ch.gear.get(slot, ""))
		var kind := Gear.slot_kind(slot)
		if kind in ["trinket", "accessory"] and was != "":
			Gear.unequip(p, slot)
		var held_mods: Dictionary = Pack.mods_of(cur)
		p.cursor = {}
		var e := Gear.equip(p, id, held_mods) if kind not in ["trinket", "accessory"] else Gear.equip_in(p, id, slot, held_mods)
		msg = e if e != "" else "Wearing %s. %s" % [Gear.name_of(id), Gear.stat_line(id, held_mods)]
		_done(p.pack())
		return
	var worn := String(ch.gear.get(slot, ""))
	if worn == "":
		msg = "%s: empty. Tap a piece, then this slot (or double-tap the piece)." % SLOT_LABEL[slot]
		refresh()
		return
	var e2 := Gear.unequip(p, slot)
	msg = e2 if e2 != "" else "Took off %s: it is in your pack." % Gear.name_of(worn)
	_done(p.pack())

func _equip_trinket(p: Player, id: String, slot: String) -> String:
	if Gear.is_worn(p.character, id):
		return "Already wearing one (no doubles)"
	if int(p.inventory.get(id, 0)) <= 0:
		return "Not in your pack"
	p.inventory[id] = int(p.inventory[id]) - 1
	if int(p.inventory[id]) <= 0:
		p.inventory.erase(id)
	p.character.gear[slot] = id
	p.gear_changed()
	return ""

## Trash: the held stack goes in (and out of the pack); tap with an empty hand to take the last one back.
func tap_trash() -> void:
	var p := _p()
	if not p.cursor.is_empty():
		var id := String(p.cursor.id)
		var n := int(p.cursor.n)
		p.inventory[id] = int(p.inventory.get(id, 0)) - n
		if int(p.inventory[id]) <= 0:
			p.inventory.erase(id)
		p.trash = {"id": id, "n": n}
		p.cursor = {}
		msg = "Trashed %d %s (tap the trash to take it back)" % [n, _name(id)]
	elif not p.trash.is_empty():
		var t: Dictionary = p.trash
		p.trash = {}
		p.inventory[String(t.id)] = int(p.inventory.get(String(t.id), 0)) + int(t.n)
		p.cursor = t.duplicate()
		msg = "Took back %d %s" % [int(t.n), _name(String(t.id))]
	_done(p.pack())

## The held stack back into the pack (its slot fills like a pickup: same stacks first, then the first empty slot).
func put_back() -> void:
	if recipes_armed and not _p().cursor.is_empty():
		open_recipe(String(_p().cursor.id))
		return
	var p := _p() if main else null
	if p == null or p.cursor.is_empty():
		return
	p.cursor = {}
	_done(p.pack())

func sort_pack() -> void:
	var p := _p()
	var sl := p.pack()
	Pack.sort_backpack(sl)
	msg = "Sorted the backpack (the hotbar stays as you set it)"
	_done(sl)

func toggle_compass() -> void:
	var order := ["home", "biome", "off"]
	Settings.compass_mode = order[(order.find(Settings.compass_mode) + 1) % order.size()]
	Settings.save_cfg()
	msg = "Compass arrow: %s" % {"home": "home", "biome": "nearest new biome", "off": "off"}[Settings.compass_mode]
	refresh()

func toggle_split() -> void:
	split_armed = not split_armed
	if split_armed:
		recipes_armed = false
	msg = "Split: tap a stack to take half" if split_armed else ""
	refresh()

func toggle_col() -> void:
	acc_page = not acc_page
	refresh()

func toggle_recipes() -> void:
	recipes_armed = not recipes_armed
	if recipes_armed:
		split_armed = false
	msg = "Recipes: tap a stack to see what makes it and what it makes" if recipes_armed else ""
	refresh()

func open_recipe(id: String) -> void:
	if id == "" or recipe_guide == null:
		return
	recipe_guide.main = main
	recipe_guide.open_item(id, true)
	recipes_armed = false
	msg = ""
	refresh()

# --- crafting --------------------------------------------------------------------------------------------------
## Stations in reach: your hands always, a bench / the Tinker's Anvil within 4 tiles.
func stations() -> Array:
	var out := ["hand"]
	var p := _p()
	if main.get("raids") == null or main.raids == null:
		return out
	for pc: Variant in main.raids.all_pieces():
		if pc == null or (pc as RaidPiece).removed:
			continue
		var rp := pc as RaidPiece
		if rp.kind in ["crafting_bench", "tinker_anvil", "emberkiln", "wortalembic", "ashhearth"] and rp.rect().get_center().distance_to(p.global_position) <= 4.0 * World.TILE:
			var st: String = String({"crafting_bench": "bench", "emberkiln": "kiln", "tinker_anvil": "anvil", "wortalembic": "alembic", "ashhearth": "hearth"}.get(rp.kind, ""))
			if not out.has(st):
				out.append(st)
	return out

## What you can make right now at the stations in reach: [{id, kind: bench | gear, station}].
func craftable() -> Array:
	var out: Array = []
	var st := stations()
	for r: Dictionary in Bench.recipes():
		var id := String(r.id)
		var need := Bench.station(id)
		if not st.has(need):
			continue
		if Bench.why_not(main, id) == "":
			out.append({"id": id, "kind": "bench", "station": need})
	var seen := {}
	for s: String in st:
		for gid: String in Gear.recipes_at(s):
			if not seen.has(gid) and Gear.why_not(main, gid, s) == "":
				seen[gid] = true
				out.append({"id": gid, "kind": "gear", "station": s})
		for tid: String in MinePicks.recipes_at(s):
			if not seen.has(tid) and MinePicks.why_not(main, tid, s) == "":
				seen[tid] = true
				out.append({"id": tid, "kind": "tool", "station": s})
	return out

func craft_row(r: int) -> void:
	var list := craftable()
	var k := craft_page * CRAFT_ROWS + r
	if k >= list.size():
		return
	var e: Dictionary = list[k]
	var why := ""
	match String(e.kind):
		"gear":
			why = Gear.craft(main, String(e.id), String(e.station))
		"tool":
			why = MinePicks.craft(main, String(e.id), String(e.station))
		_:
			why = Bench.craft(main, String(e.id), 1)
	if why == "":
		msg = "Made %s" % _name(String(e.id))
	else:
		msg = why
	_done(_p().pack())

func page(d: int) -> void:
	var n := craftable().size()
	var pages := maxi(int(ceil(float(n) / CRAFT_ROWS)), 1)
	craft_page = clampi(craft_page + d, 0, pages - 1)
	refresh()

# --- paint -----------------------------------------------------------------------------------------------------
func _describe(id: String) -> String:
	return "%s%s" % [_name(id), ("  ·  " + Gear.stat_line(id) + "  ·  double-tap to wear") if Gear.is_gear(id) else (("  ·  " + MinePicks.stat_line(id)) if MinePicks.is_pick(id) else "")]

func refresh() -> void:
	if main == null or main.player == null:
		return
	var p := _p()
	var sl := p.pack()
	_sig = hash([p.inventory, p.cursor, p.trash, p.character.gear if p.character else {}])
	if not visible:
		return
	for i in Pack.SIZE:
		var s: Dictionary = sl[i]
		var sel := i < Pack.HOT and i == p.hot_sel
		_paint(slot_btns[i], "body", "selected" if sel else "filled", "" if s.is_empty() else String(s.id), 0 if s.is_empty() else int(s.n))
	var ch := p.character
	for s2: String in Gear.SLOTS:
		var id := String(ch.gear.get(s2, "")) if ch else ""
		var open := ch != null and Gear.slot_open(ch, s2)
		var state := "locked" if not open else ("filled" if id != "" else "empty")
		var mods: Dictionary = ch.gear_mods.get(s2, {}) if ch else {}
		(equip_btns[s2] as Button).tooltip_text = SLOT_LABEL[s2] + (": " + Gear.name_of(id) + "  ·  " + Gear.stat_line(id, mods) if id != "" else (" (opens after the first boss)" if not open else ": empty"))
		(equip_btns[s2] as Button).visible = (s2.begins_with("accessory") and acc_page) or (s2.begins_with("trinket") and not acc_page) or (not s2.begins_with("accessory") and not s2.begins_with("trinket"))
		_paint(equip_btns[s2], s2, state, id, 0)
	col_btn.text = "Tri" if acc_page else "Acc"
	col_btn.tooltip_text = "Trinket slots" if acc_page else "Accessory slots"
	_paint(trash_btn, "body", "filled", "" if p.trash.is_empty() else String(p.trash.id), 0 if p.trash.is_empty() else int(p.trash.n), "" if not p.trash.is_empty() else "Trash")
	_paint(held_btn, "body", "selected" if not p.cursor.is_empty() else "filled", "" if p.cursor.is_empty() else String(p.cursor.id), 0 if p.cursor.is_empty() else int(p.cursor.n), "" if not p.cursor.is_empty() else "Held")
	split_btn.add_theme_color_override("font_color", Color8(246, 224, 138) if split_armed else Color(0.9, 0.88, 0.82))
	split_btn.add_theme_stylebox_override("normal", UiSkin.kit_box("btn_plate_stone_focused" if split_armed else "btn_plate_stone_normal", Vector4(3, 2, 3, 2)))
	recipes_btn.add_theme_color_override("font_color", Color8(246, 224, 138) if recipes_armed else Color(0.9, 0.88, 0.82))
	recipes_btn.add_theme_stylebox_override("normal", UiSkin.kit_box("btn_plate_stone_focused" if recipes_armed else "btn_plate_stone_normal", Vector4(3, 2, 3, 2)))
	compass_btn.visible = ch != null and Gear.is_worn(ch, "pathfinder_compass")
	compass_btn.text = "Arrow\n%s" % {"home": "home", "biome": "new", "off": "off"}.get(Settings.compass_mode, "off")
	# crafting list
	var st := stations()
	_craft_lbl.text = "Craft · " + " + ".join(st.map(func(x): return {"hand": "hand", "bench": "bench", "kiln": "kiln", "anvil": "anvil"}.get(x, x)))
	var list := craftable()
	var pages := maxi(int(ceil(float(list.size()) / CRAFT_ROWS)), 1)
	craft_page = clampi(craft_page, 0, pages - 1)
	for r in CRAFT_ROWS:
		var k := craft_page * CRAFT_ROWS + r
		var cb: Button = craft_btns[r]
		cb.visible = k < list.size()
		if cb.visible:
			var e: Dictionary = list[k]
			var id2 := String(e.id)
			var cost := Gear.cost_text(id2) if e.kind == "gear" else (MinePicks.cost_text(id2) if e.kind == "tool" else Bench.cost_text(Bench.recipe(id2)))
			cb.text = "%s\n%s" % [_name(id2), cost]
			cb.icon = ListPanel.icon_tex(id2)
			cb.tooltip_text = (Gear.stat_line(id2) if e.kind == "gear" else (MinePicks.stat_line(id2) if e.kind == "tool" else _name(id2))) + "  ·  " + cost
	_page_lbl.text = "%d / %d" % [craft_page + 1, pages] if list.size() > 0 else "nothing yet"
	# The compass occupies the same corner when worn; keep the page number visible beside the crafting station.
	_page_lbl.position = Vector2(CRAFT_X + 104, 237)
	if compass_btn.visible:
		_craft_lbl.text += "  ·  " + _page_lbl.text
	_page_lbl.visible = not compass_btn.visible
	up_btn.disabled = craft_page <= 0
	down_btn.disabled = craft_page >= pages - 1
	var hint := "Tap a stack, then a slot (place / swap) · hold or Split = half · double-tap gear to wear" if Settings.show_touch_controls else "Click a stack, then a slot · Shift+click quick move · right-click half · double-click gear to wear"
	_info.text = msg if msg != "" else hint
	gulth_lbl.text = "%s %d" % [Gulth.NAME, Gulth.count(p)]
