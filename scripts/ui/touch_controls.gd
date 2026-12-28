## Touch controls for phones (Chaz step 6), laid out on the 640x360 internal frame. Every button is a TouchScreenButton
## that fires the same input action as the keyboard / pad, so gameplay keeps one input path, and Godot tracks each
## finger by index (move + jump + attack at once).
##  - Left thumb: a floating stick (Squid's stick_base / stick_knob) rests at (84, 276) and jumps to wherever the thumb
##    lands in the left 40 % (right 40 % left-handed). Knob clamps at 34 px; 18 % dead zone; horizontal = move_left /
##    move_right, down = move_down (crouch / aim down, fast fall, Down+Jump drops through leaves), up = move_up (aim up).
##    Settings swap it for Squid's d-pad (stretched on its 32 px margins, 40 px hit cells).
##  - Right thumb: an arc round JUMP (64 px): ATK / CAST / USE inside, HVY / DODGE / PARRY outside, all 52 px frames,
##    8 px apart on their hit areas (tested). CAST plays the card tapped in the hand (tap-to-select, never drag).
##  - Top right row (Squid, y 24): LOOK (inspect room) / CRAFT / PACK (opens the pack grid) / MENU, 40 px each. The
##    hotbar (top left, y 36-76) takes taps before the stick.
##  - Tap a tile in reach: mines it (keeps going until it breaks) or places the selected item; the tile cursor snaps
##    there (steady warm off-white). USE with nothing to use mines the aimed tile (auto-aim: nearest tile ahead).
##  - Comfort: steady states (pressed = Squid's steady brass ring, glyph 1 px lower), 55 % opacity, nearest filter,
##    round frames at native size (the "Large" option grows the hit areas only, +15 %), left-handed mirror, nothing
##    above 246, the camera never reacts to touch. Nothing redraws per frame unless the stick / d-pad changes.
##  - Shows on touch devices and on any touch; hides when a key or a pad is used.
## Use / Mine: the user's own pickaxe (assets/touch/user_pickaxe, 12:27), Squid's in squid_fallback/.
## Art: assets/touch/single (Squid), all 7 action buttons incl. DODGE / PARRY / HVY (atlas row y 292, 2026-11-30 10:13).
## The plum / brass placeholder disc remains only as a fallback for a missing file.
extends CanvasLayer

const JUMP_PX := 64.0
const BTN_PX := 52.0
const SMALL_PX := 40.0
const DPAD_PX := 40.0          # d-pad hit cell
const DPAD_DRAW := 128.0       # Squid's 96 px d-pad stretched on its 32 px margins
const DPAD_OFF := 44.0
const GAP := 8.0
const DEAD_ZONE := 0.18
const STICK_R := 34.0          # knob clamp = full deflection (Squid)
const STICK_REST := Vector2(84, 262)   # Squid: (84, 276); 14 px up so the 96 px base clears the deck / disc plate
const JUMP_C := Vector2(600, 320)
const DPAD_C := Vector2(76, 248)        # d-pad centre: its 128 px drawing ends at x 140 / y 312, clear of the first card and the deck plate
const MENU_Y := 24.0
const MENU_X := {"inspect_room": 472.0, "hand_craft": 520.0, "inventory": 568.0, "pause": 616.0}
const SMART_C := Vector2(472, 72)   # Milestone 1: smart-cursor toggle under LOOK, clear of the minimap and raid pip (never mirrored)
const STICK_ZONE := 0.40
const AXIS_ON := 0.38          # a direction is held when its share of the (out-of-dead-zone) push is over this
const OPACITY_DEFAULT := 0.55
const PLUM := Color("#2a1d30")
const PLUM_RIM := Color("#6b4f5e")
const BRASS := Color("#c9a66b")
const CREAM := Color("#f1e4c4")
const ART := "res://assets/touch/single/"
const ART_FALLBACK := "res://assets/touch/squid_fallback/"   # Squid's Use art, kept when the user's pickaxe took its slot
## action -> [label, kind, Squid art id ("" = placeholder)]
const SPEC := {
	"jump": ["JUMP", "jump", "btn_jump"], "light": ["ATK", "btn", "btn_attack"], "cast": ["CAST", "btn", "btn_cast"],
	"use": ["USE", "btn", "btn_use"], "dodge": ["DODGE", "btn", "btn_dodge"], "parry": ["PARRY", "btn", "btn_parry"], "heavy": ["HVY", "btn", "btn_heavy"],
	"pause": ["MENU", "small", "btn_pause"], "inventory": ["PACK", "small", "btn_inventory"],
	"hand_craft": ["CRAFT", "small", "btn_craft"], "inspect_room": ["LOOK", "small", "btn_inspect"],
	"smart_cursor": ["SMART", "small", "btn_smart"],
	"move_left": ["", "dpad", ""], "move_right": ["", "dpad", ""], "move_up": ["", "dpad", ""], "move_down": ["", "dpad", ""],
}
## Right-thumb cluster (Chaz review of 50d734e): tucked into the bottom-right corner, centres as offsets from JUMP_C,
## mirrored left-handed. Solved (circle hit areas at both sizes, 1.0 and Large 1.15) so every button keeps 8 px to its
## neighbours, the hand row and every card hit area, the menu row and the pack plate; nothing reaches left of x 445 or
## above y 144 (the old arc put HVY over the hand and DODGE / PARRY into the play space).
const CLUSTER := {
	"light": Vector2(-74, -11), "cast": Vector2(-60, -78), "use": Vector2(8, -75),
	"heavy": Vector2(-125, -56), "dodge": Vector2(-60, -146), "parry": Vector2(8, -143),
}

var root: Node2D
var _buttons: Dictionary = {}    # key -> TouchScreenButton
var _tex_cache: Dictionary = {}
var stick := {"index": -1, "origin": STICK_REST, "pos": STICK_REST, "vec": Vector2.ZERO}
var _stick_held: Dictionary = {}  # action -> true (pressed by the stick)
var _pad_gfx: Node2D              # stick or d-pad art (redrawn on change only)
var card_sel := 0                # the hand slot CAST plays (tap a card to pick it)
var _taps: Dictionary = {}       # finger index -> "world" / "card" / "plate" (fingers we consumed)
var _layout_key := ""
var hidden_by_device := false    # a key / pad was used: hide until the next touch

func _ready() -> void:
	layer = 50
	HD.layer(self)
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Node2D.new()
	root.name = "TouchRoot"
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(root)
	_pad_gfx = Node2D.new()
	_pad_gfx.name = "Pad"
	_pad_gfx.draw.connect(_draw_pad)
	root.add_child(_pad_gfx)
	for k: String in SPEC:
		_make(k)
	get_viewport().size_changed.connect(relayout)
	relayout()
	visible = Settings.show_touch_controls

## Squid's piece (held in a static cache so a texture drawn by _draw outlives the call), or null.
static var _art: Dictionary = {}
static func art(id: String, pressed: bool) -> Texture2D:
	var path := ART + "%s_%s.png" % [id, "pressed" if pressed else "normal"]
	if not _art.has(path):
		var fb := ART_FALLBACK + path.get_file()
		_art[path] = (HD.tex(path) if ResourceLoader.exists(path) else HD.tex(fb)) if id != "" else null
	return _art[path]

func _base_px(kind: String) -> float:
	return {"jump": JUMP_PX, "btn": BTN_PX, "small": SMALL_PX, "dpad": DPAD_PX}[kind]

## Placeholder (no Squid art yet): plum disc, 1 px plum rim; pressed = steady 2 px brass ring. No glow, no gradient.
func _placeholder(size: int, pressed: bool) -> Texture2D:
	var ck := "%d_%s" % [size, pressed]
	if _tex_cache.has(ck):
		return _tex_cache[ck]
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	var rim := 2.0 if pressed else 1.0
	for y in size:
		for x in size:
			var d := size * 0.5 - (Vector2(x + 0.5, y + 0.5) - c).length()
			if d >= 0.0:
				img.set_pixel(x, y, (BRASS if pressed else PLUM_RIM) if d < rim else PLUM)
	var t := ImageTexture.create_from_image(img)
	_tex_cache[ck] = t
	return t

func _make(key: String) -> void:
	var b := TouchScreenButton.new()
	b.name = "T_" + key
	b.action = "" if key in ["cast", "use", "smart_cursor"] else key
	b.passby_press = SPEC[key][1] == "dpad"
	var kind: String = SPEC[key][1]
	if kind != "dpad":
		var id: String = SPEC[key][2]
		var px := int(_base_px(kind))
		b.texture_normal = art(id, false) if id != "" else _placeholder(px, false)
		b.texture_pressed = art(id, true) if id != "" else _placeholder(px, true)
		if id == "":
			var l := Label.new()
			l.name = "Label"
			l.text = SPEC[key][0]
			l.size = Vector2(px, px)
			l.add_theme_color_override("font_color", CREAM)
			l.add_theme_font_size_override("font_size", 8)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(l)
	if key == "cast":
		b.pressed.connect(_cast_down)
		b.released.connect(_cast_up)
	elif key == "smart_cursor":
		b.pressed.connect(toggle_smart)
	elif key == "use":
		b.pressed.connect(_use_down)
		b.released.connect(_use_up)
	if kind == "dpad":
		b.pressed.connect(_pad_gfx.queue_redraw)
		b.released.connect(_pad_gfx.queue_redraw)
	root.add_child(b)
	_buttons[key] = b

## Hit rects (640x360 frame) of every control for the given settings: the layout the tests check. Art is drawn at
## native size centred on each rect; `scale` (Large = 1.15) grows the hit areas only.
static func layout_rects(vs: Vector2, scale: float, left: bool, dpad: bool) -> Dictionary:
	var out := {}
	var j := JUMP_PX * scale
	var bb := BTN_PX * scale
	var jc := JUMP_C + (vs - Vector2(640, 360))
	out["jump"] = Rect2(jc - Vector2(j, j) * 0.5, Vector2(j, j))
	for k: String in CLUSTER:
		out[k] = Rect2(jc + CLUSTER[k] - Vector2(bb, bb) * 0.5, Vector2(bb, bb))
	for k: String in MENU_X:
		out[k] = Rect2(Vector2(float(MENU_X[k]) + vs.x - 640.0, MENU_Y) - Vector2(SMALL_PX, SMALL_PX) * 0.5, Vector2(SMALL_PX, SMALL_PX))
	out["smart_cursor"] = Rect2(Vector2(SMART_C.x + vs.x - 640.0, SMART_C.y) - Vector2(SMALL_PX, SMALL_PX) * 0.5, Vector2(SMALL_PX, SMALL_PX))
	if dpad:
		var dc := DPAD_C + Vector2(0, vs.y - 360.0)
		var h := Vector2(DPAD_PX, DPAD_PX) * 0.5
		out["move_up"] = Rect2(dc + Vector2(0, -DPAD_OFF) - h, h * 2.0)
		out["move_down"] = Rect2(dc + Vector2(0, DPAD_OFF) - h, h * 2.0)
		out["move_left"] = Rect2(dc + Vector2(-DPAD_OFF, 0) - h, h * 2.0)
		out["move_right"] = Rect2(dc + Vector2(DPAD_OFF, 0) - h, h * 2.0)
	if left:   # mirror the thumb controls; the menu row stays top right
		for k: String in out.keys():
			if not MENU_X.has(k) and k != "smart_cursor":
				var r: Rect2 = out[k]
				out[k] = Rect2(Vector2(vs.x - r.end.x, r.position.y), r.size)
	return out

static func is_round(key: String) -> bool:
	return SPEC.has(key) and SPEC[key][1] in ["jump", "btn"]

## Current view in old units (640x360 on 16:9; wider on 20:9 phones with stretch aspect "expand").
func _vs() -> Vector2:
	return HD.view_size(get_viewport()) if is_inside_tree() else Vector2(640, 360)

func relayout() -> void:
	var vs := _vs()
	_pad_gfx.queue_redraw()
	var rects := layout_rects(vs, Settings.touch_scale, Settings.touch_left_handed, Settings.touch_dpad)
	for k: String in _buttons:
		var b: TouchScreenButton = _buttons[k]
		if not rects.has(k):
			b.set_meta("off", true)
			b.visible = false
			continue
		b.remove_meta("off")
		var r: Rect2 = rects[k]
		b.set_meta("hit", r)
		var art_size := b.texture_normal.get_size() if b.texture_normal else r.size
		b.position = (r.get_center() - art_size * 0.5).round()
		var sh: Shape2D
		if is_round(k):
			sh = CircleShape2D.new()
			(sh as CircleShape2D).radius = r.size.x * 0.5
		else:
			sh = RectangleShape2D.new()
			(sh as RectangleShape2D).size = r.size
		b.shape = sh
		b.shape_centered = b.texture_normal != null
		if b.texture_normal == null:   # d-pad cells: invisible hit areas over the one d-pad drawing
			b.position = r.position + r.size * 0.5
			b.shape_centered = false
		b.shape_visible = false
	root.modulate = Color(1, 1, 1, Settings.touch_opacity)
	_layout_key = _settings_key()
	_pad_gfx.queue_redraw()

func _settings_key() -> String:
	return "%s_%s_%s_%s" % [Settings.touch_scale, Settings.touch_left_handed, Settings.touch_dpad, Settings.touch_opacity]

func button(action: String) -> TouchScreenButton:
	if _buttons.has(action):
		return _buttons[action]
	for k: String in _buttons:
		if (_buttons[k] as TouchScreenButton).action == action:
			return _buttons[k]
	return null

## A control's hit rect on the 640x360 frame (Rect2() if it is off for these settings).
func button_rect(key: String) -> Rect2:
	var b: TouchScreenButton = _buttons.get(key)
	if b == null or b.has_meta("off") or not b.has_meta("hit"):
		return Rect2()
	return b.get_meta("hit")

func _main() -> Node:
	return get_tree().get_first_node_in_group("main") if is_inside_tree() else null

func _player() -> Player:
	var m := _main()
	return m.get("player") if m else null

# --- CAST / USE -------------------------------------------------------------------------------------------------
var _cast_action := ""
func _cast_down() -> void:
	var p := _player()
	if p == null or p.deck.hand.is_empty():
		return
	card_sel = clampi(card_sel, 0, p.deck.hand.size() - 1)
	_cast_action = "spell_%d" % (card_sel + 1)
	Input.action_press(_cast_action)

func _cast_up() -> void:
	if _cast_action != "":
		Input.action_release(_cast_action)
	_cast_action = ""

var _use_action := ""
func _use_down() -> void:
	var m := _main()
	var p := _player()
	if p == null:
		return
	if m and m.has_method("can_interact") and bool(m.can_interact()):
		_use_action = "interact"
		Input.action_press("interact")
	else:
		p.touch_mine_aimed()

func _use_up() -> void:
	if _use_action != "":
		Input.action_release(_use_action)
	_use_action = ""

## Milestone 1: flip smart-cursor mode. The button shows a steady brass "on" frame while it is on.
func toggle_smart() -> void:
	Settings.smart_cursor = not Settings.smart_cursor
	if Settings.persist_enabled():
		Settings.save_cfg()
	_sync_smart()
	var p := _player()
	if p:
		p.use_mouse_aim = false
		p.feedback.emit("Smart cursor %s" % ("on" if Settings.smart_cursor else "off"), BRASS, p.global_position + Vector2(0, -30))

var _smart_shown := false
func _sync_smart() -> void:
	var b: TouchScreenButton = _buttons.get("smart_cursor")
	if b == null:
		return
	_smart_shown = Settings.smart_cursor
	var id := "btn_smart_on" if _smart_shown else "btn_smart"
	b.texture_normal = art(id, false)
	b.texture_pressed = art(id, true)

## Tap a card in the hand: it becomes the one CAST plays (steady brass frame on the chip).
func select_card(i: int) -> void:
	card_sel = i
	var m := _main()
	if m and m.get("hud"):
		m.hud.set("touch_sel", i)

# --- fingers ---------------------------------------------------------------------------------------------------
func _on_button(pos: Vector2) -> bool:
	for k: String in _buttons:
		var b: TouchScreenButton = _buttons[k]
		if b.visible and not b.has_meta("off"):
			var r := button_rect(k)
			if (r.get_center().distance_to(pos) <= r.size.x * 0.5) if is_round(k) else r.has_point(pos):
				return true
	return false

func _in_stick_zone(pos: Vector2) -> bool:
	var w := _vs().x
	return (pos.x >= w * (1.0 - STICK_ZONE)) if Settings.touch_left_handed else (pos.x <= w * STICK_ZONE)

func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton \
			or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		if visible and Settings.show_touch_controls and not (event is InputEventKey and (event as InputEventKey).keycode == KEY_NONE):
			hidden_by_device = true
			_release_stick()
			visible = false
		return
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	if hidden_by_device and Settings.show_touch_controls:
		hidden_by_device = false
		visible = true
	if not visible:
		return
	var p := _player()
	if p == null or p.input_locked:
		return
	var pos: Vector2 = event.position / HD.s()   # viewport px -> old units (the layer is scaled by HD.s())
	var idx: int = event.index
	if event is InputEventScreenTouch:
		if (event as InputEventScreenTouch).pressed:
			if _on_button(pos):
				return
			var m := _main()
			var hud: Node = m.get("hud") if m else null
			if hud and hud.has_method("chip_at"):
				var ci: int = hud.chip_at(pos)
				if ci >= 0:
					select_card(ci)
					_taps[idx] = "card"
					return
			if hud and hud.has_method("hot_at"):
				var hi: int = hud.hot_at(pos)
				if hi >= 0:
					p.hot_select(hi)   # tap a hotbar slot: it is what PUT places
					_taps[idx] = "hotbar"
					return
			if not Settings.touch_dpad and _in_stick_zone(pos) and stick.index < 0:
				stick.index = idx
				stick.origin = stick_origin(pos, _vs().x)
				stick.pos = pos
				stick.vec = Vector2.ZERO
				_pad_gfx.queue_redraw()
				return
			_taps[idx] = "world"
			p.touch_tap(_world_cell(pos))
		else:
			if idx == stick.index:
				_release_stick()
			_taps.erase(idx)
	elif idx == stick.index:
		stick.pos = pos
		_update_stick()

func _world_cell(screen: Vector2) -> Vector2i:
	return World.to_cell(get_viewport().get_canvas_transform().affine_inverse() * (screen * HD.s()))

## The stick's held directions for a push vector (px from where the thumb landed): [left, right, up, down].
static func stick_dirs(d: Vector2) -> Array:
	var v := d / STICK_R
	if v.length() > 1.0:
		v = v.normalized()
	if v.length() < DEAD_ZONE:
		return [false, false, false, false]
	var n := v.normalized()
	return [n.x < -AXIS_ON, n.x > AXIS_ON, n.y < -AXIS_ON, n.y > AXIS_ON]

func _update_stick() -> void:
	stick.vec = stick.pos - stick.origin
	var dirs := stick_dirs(stick.vec)
	var acts := ["move_left", "move_right", "move_up", "move_down"]
	for i in 4:
		_set_stick(acts[i], bool(dirs[i]))
	_pad_gfx.queue_redraw()

func _set_stick(a: String, on: bool) -> void:
	if on and not _stick_held.has(a):
		_stick_held[a] = true
		Input.action_press(a)
	elif not on and _stick_held.has(a):
		_stick_held.erase(a)
		Input.action_release(a)

func _release_stick() -> void:
	for a: String in _stick_held.keys():
		Input.action_release(a)
	_stick_held.clear()
	stick.index = -1
	stick.vec = Vector2.ZERO
	_pad_gfx.queue_redraw()

## The floating base appears under the thumb but never lower than its rest row, so the 96 px base never covers the
## card row or the deck / discard readout (whole base stays on screen too).
static func stick_origin(pos: Vector2, view_w := 640.0) -> Vector2:
	return Vector2(clampf(pos.x, 48.0, view_w - 48.0), clampf(pos.y, 64.0, STICK_REST.y))

func _rest() -> Vector2:
	return Vector2(_vs().x - STICK_REST.x, STICK_REST.y) if Settings.touch_left_handed else STICK_REST

## Stick (Squid's base + knob, native size; pressed state while a thumb holds it) or the d-pad (stretched on its
## 32 px margins, the pressed arm's own piece). Steady: redrawn only when the thumb moves or a cell changes.
var _dpad_sb: Dictionary = {}
func _draw_pad() -> void:
	if Settings.touch_dpad:
		var st := "normal"
		for d: String in ["up", "down", "left", "right"]:
			var b: TouchScreenButton = _buttons.get("move_" + d)
			if b and b.is_pressed():
				st = "pressed_" + d
		if not _dpad_sb.has(st):
			var sb := StyleBoxTexture.new()
			sb.texture = HD.tex(ART + "dpad_%s.png" % st)
			for m in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				sb.set_texture_margin(m, 32)
			_dpad_sb[st] = sb
		var c := Vector2(_vs().x - DPAD_C.x, DPAD_C.y) if Settings.touch_left_handed else DPAD_C
		if (_dpad_sb[st] as StyleBoxTexture).texture:
			_pad_gfx.draw_style_box(_dpad_sb[st], Rect2(c - Vector2(DPAD_DRAW, DPAD_DRAW) * 0.5, Vector2(DPAD_DRAW, DPAD_DRAW)))
		return
	var held: bool = int(stick.index) >= 0
	var o: Vector2 = stick.origin if held else _rest()
	var base := art("stick_base", held)
	if base:
		_pad_gfx.draw_texture(base, (o - base.get_size() * 0.5).round())
	var k: Vector2 = stick.vec if held else Vector2.ZERO
	if k.length() > STICK_R:
		k = k.normalized() * STICK_R
	var knob := art("stick_knob", held)
	if knob:
		_pad_gfx.draw_texture(knob, (o + k - knob.get_size() * 0.5).round())

## Visibility: USE always (it mines when nothing is in reach to use); everything hides while a panel / menu holds the
## input so a hidden button can't leak a press into the game. Re-lays out when a touch setting changes.
func _process(_d: float) -> void:
	if not visible:
		return
	if _settings_key() != _layout_key:
		relayout()
	if _smart_shown != Settings.smart_cursor:
		_sync_smart()
	var pl := _player()
	var locked := pl != null and pl.input_locked
	for k: String in _buttons:
		var n: TouchScreenButton = _buttons[k]
		var want := not locked and not n.has_meta("off")
		if n.visible != want:
			n.visible = want
	if _pad_gfx.visible == locked:
		_pad_gfx.visible = not locked
	if locked and stick.index >= 0:
		_release_stick()
	if pl:
		var hs: int = pl.deck.hand.size()
		if hs > 0 and card_sel >= hs:
			select_card(hs - 1)
