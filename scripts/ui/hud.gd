## Minimal HUD drawn in 640x360 base pixels: HP, Charge pips, 3-card hand with cue beat, deck counts,
## inventory plate + selected item, biome (seed + tier moved to the pause menu title in step 5). Cue beats live on the card chip (never screen-wide).
extends Control

var player: Player
var world: World
var seed_text := ""
var hint := true
## Keyboard hint lines (Chaz review of 50d734e): shown for the first 20 s of a session and again on F1, then a steady
## 1 s linear fade to hidden (no flashing); they stay in Pause > Help: controls.
const HINT_SHOW := 20.0
const HINT_FADE := 1.0
var hint_t := 0.0

func hint_alpha() -> float:
	if not hint or touch_on():
		return 0.0
	return clampf((HINT_SHOW + HINT_FADE - hint_t) / HINT_FADE, 0.0, 1.0)

func show_hints() -> void:
	hint_t = 0.0
	queue_redraw()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).keycode == KEY_F1:
		show_hints()
var _font: Font

var _chart_btn: Button

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_to_group("hud")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_chart_btn = Button.new()
	_chart_btn.focus_mode = Control.FOCUS_NONE
	_chart_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_chart_btn.flat = true
	_chart_btn.position = Chart.mini_rect().position
	_chart_btn.size = Chart.mini_rect().size
	var empty := StyleBoxEmpty.new()
	_chart_btn.add_theme_stylebox_override("normal", empty)
	_chart_btn.add_theme_stylebox_override("hover", empty)
	_chart_btn.add_theme_stylebox_override("pressed", empty)
	_chart_btn.add_theme_stylebox_override("focus", empty)
	_chart_btn.pressed.connect(_open_chart)
	add_child(_chart_btn)

var room_text := ""          # the steady room inspect line (Housing.inspect_text); "" = hidden
var room_cells := {}         # cells of the inspected room (shown while the player stays inside)
var room_anchor := Vector2i(-1, -1)
var _room_t := 0.0
var _room_was_valid := false   # room_valid plays once when the check first becomes "Valid room" (not on the 0.5 s re-check)
var note_text := ""           # one steady plate note (e.g. the old-world chest note): shown whole for note_t s, then gone
var note_t := 0.0
const NOTE_Y := 124.0
var saved_t := 0.0           # autosave note: a steady "Saved" in the bottom-right corner while > 0 (no fade, no blink)
var _draw_stamp := ""

## Show the inspect check for the room at `cell`. It stays on, steady (no blink, no fade), while the player is in
## that room, and re-checks every 0.5 s so it updates as walls / doors / lights go in. Leaving the room hides it.
func room_check(text: String, cell: Vector2i) -> void:
	room_text = text
	_room_sound(text)
	room_anchor = cell
	room_cells.clear()
	if world:
		for c: Vector2i in Housing.check(world, cell).cells:
			room_cells[c] = true
	_room_t = 0.5

## Beans' soft room_valid tone: only on the change to "Valid room"; nothing for an invalid room.
func _room_sound(text: String) -> void:
	var ok := text.begins_with("Valid room")
	if ok and not _room_was_valid:
		Sfx.cue("room_valid")
	_room_was_valid = ok

## Short name for the selected pack item ("backwall_wood" -> "wood back wall").
func selected_label() -> String:
	var it := String(player.selected_item)
	if it.begins_with("backwall_"):
		return it.trim_prefix("backwall_") + " back wall"
	if FurnitureSets.is_item(it):
		return FurnitureSets.name_of(it)
	if Wiring.is_item(it):
		return Wiring.name_of(it)
	if BaseBuild.is_item(it):
		return BaseBuild.name_of(it)
	if Companions.is_item(it):
		return Companions.name_of(it)
	if Fishing.is_item(it):
		return Fishing.name_of(it)
	if Farming.is_item(it):
		return Farming.name_of(it)
	if Summons.is_staff(it):
		return Summons.name_of(it)
	return it

const NOTE_COL := Color("#f1e4c4")
## A steady note on a plate, centred under the hotbar: no fade, no motion, no flash; it simply goes after `secs`.
func show_note(text: String, secs := 6.0) -> void:
	note_text = text
	note_t = secs
	queue_redraw()

func note_rect(vs := Vector2(640, 360)) -> Rect2:
	var w := (_font.get_string_size(note_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x if _font else 6.0 * note_text.length()) + 16.0
	return Rect2(roundf(vs.x * 0.5 - w * 0.5), NOTE_Y, roundf(w), 18)

func _process(d: float) -> void:
	note_biome()
	if hint_t < HINT_SHOW + HINT_FADE:
		hint_t += d
		if hint_t >= HINT_SHOW:
			queue_redraw()   # the 1 s fade (and the final clear)
	if note_t > 0.0:
		note_t = maxf(note_t - d, 0.0)
		if note_t == 0.0:
			note_text = ""
			queue_redraw()
	if saved_t > 0.0:
		saved_t = maxf(saved_t - d, 0.0)
		if saved_t == 0.0:
			queue_redraw()
	if room_text != "" and player and world:
		var pc := World.to_cell(player.global_position + Vector2(0, -8))
		var inside := room_cells.has(pc) if not room_cells.is_empty() else pc.distance_to(room_anchor) <= 3.0
		if not inside:
			room_text = ""
			_room_was_valid = false
		else:
			_room_t -= d
			if _room_t <= 0.0:
				_room_t = 0.5
				if not room_cells.is_empty() and room_cells.has(pc):
					room_anchor = pc
				var r := Housing.check(world, room_anchor)
				room_text = Housing.inspect_text(world, room_anchor)
				_room_sound(room_text)
				room_cells.clear()
				for c: Vector2i in r.cells:
					room_cells[c] = true
	var stamp := _hud_stamp()
	if stamp != _draw_stamp:
		_draw_stamp = stamp
		queue_redraw()

const OUTLINE_PX := 2   # outline_size: 1 px of dark edge each side
func _text(pos: Vector2, s: String, size := 8, col := Color.WHITE, fade := 1.0) -> void:
	draw_string_outline(_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, OUTLINE_PX, Color(0, 0, 0, 0.75 * fade))
	draw_string(_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, RenderFX.ui_col(col))

## On a plate: no outline, the plate is the contrast (and one draw per line instead of two).
func _plain(pos: Vector2, s: String, size := 8, col := Color.WHITE) -> void:
	draw_string(_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, RenderFX.ui_col(col))

## Squid's inventory plate (previews/step4/hud_mock_after): hud_plate_9s_24 (2 px border) behind the pack list, top
## right, sized to its text (3 px inset, 9 px lines) so it sits on no more of the play area than the old floating
## list did (footprint test). Widths are cached per line string: no per-frame text measuring once the pack is steady.
const INV_ITEMS := ["dirt", "stone", "cutstone", "wood", "ember_ore", "ash_coin"]
const INV_LINE := 9.0
const INV_PAD := 3.0
const INV_TOP := 5.0
var _w_cache := {}
func _str_w(s: String, size := 8) -> float:
	if not _w_cache.has(s):
		if _w_cache.size() > 256:
			_w_cache.clear()
		_w_cache[s] = _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return _w_cache[s]

func inventory_lines() -> Array:
	var out: Array = []
	for it: String in INV_ITEMS:
		out.append(("> " if it == player.selected_item else "  ") + "%s %d" % [it, int(player.inventory.get(it, 0))])
	return out

## Q / BLK picked something off the list (a back wall): one outlined line under the plate ("" = none).
func extra_line() -> String:
	if player.selected_item in INV_ITEMS:
		return ""
	return "> %s %d" % [selected_label(), int(player.inventory.get(player.selected_item, 0))]

## Terraria-style hotbar (user steer 2026-11-30 11:14; replaces the top-right pack plate): Pack.HOT slots of 40x40
## (the tap target), 4 px apart, top left under HP / CHARGE (x 8-356, y 36-76): clear of the touch menu row (x >= 452),
## the card hand (y >= 312) and both thumb clusters in either hand. Closed it is light on the scene: a steady 1 px ring
## per slot, the item's 32 px icon and its count; the selected slot gets a steady 2 px brass frame. Nothing animates.
## Opening the pack (V / PACK) draws the same row in place as the top of the grid.
const HOT_X := 8.0
const HOT_Y := 36.0
const HOT_PX := 40.0
const HOT_GAP := 4.0
const UNDER_HOT := 90.0   # baseline of the biome line, under the hotbar
func hot_rect(i: int) -> Rect2:
	return Rect2(HOT_X + i * (HOT_PX + HOT_GAP), HOT_Y, HOT_PX, HOT_PX)

func hotbar_rect() -> Rect2:
	return Rect2(HOT_X, HOT_Y, Pack.HOT * (HOT_PX + HOT_GAP) - HOT_GAP, HOT_PX)

## Hotbar slot under a screen point (640x360), or -1 (none while the pack is open: the grid takes the taps).
func hot_at(pos: Vector2) -> int:
	if player == null or _pack_open():
		return -1
	for i in Pack.HOT:
		if hot_rect(i).has_point(pos):
			return i
	return -1

func _pack_open() -> bool:
	var m := get_tree().get_first_node_in_group("main") if is_inside_tree() else null
	var iu: Variant = m.get("inventory_ui") if m else null
	return iu != null and (iu as Control).visible

## Touch (step 6): Squid's menu row sits top right at y 4-44 (the hotbar stays clear of it in both hands).
func touch_on() -> bool:
	var m := get_tree().get_first_node_in_group("main") if is_inside_tree() else null
	var t: Variant = m.get("touch") if m else null
	return t != null and (t as CanvasLayer).visible

## Every rect the HUD draws on (640x360 px): text lines at their glyph box (+1 px outline each side), bars, plates,
## chips. `legacy` = the pre-step-5 floating inventory list (x = width - 92, 10 px lines, outlined) for the test.
func footprint_rects(vs: Vector2, legacy := false) -> Array:
	var out: Array = []
	if player == null:
		return out
	var asc := _font.get_ascent(8)
	var desc := _font.get_descent(8)
	var o := OUTLINE_PX * 0.5
	var line := func(pos: Vector2, s: String, outlined: bool) -> Rect2:
		var oo := o if outlined else 0.0
		return Rect2(pos.x - oo, pos.y - asc - oo, _str_w(s) + oo * 2.0, asc + desc + oo * 2.0)
	out.append(Rect2(8, 8, 104, 8))
	out.append(line.call(Vector2(116, 15), "%d" % int(player.hp), true))
	out.append(Rect2(9, 21, int(player.deck.charge_max) * 12, 11))
	out.append(line.call(Vector2(76, 29), "CHARGE", true))
	if world:
		var bl := biome_line()
		out.append(line.call(Vector2(8, 46 if legacy else UNDER_HOT), "%s  ·  seed %s" % [bl, seed_text] if legacy else bl, true))
	var d := player.deck
	var n := d.hand.size()
	var x0 := vs.x * 0.5 - (chip_w(n) * n + 4 * (n - 1)) * 0.5
	var y0 := vs.y - 48.0
	out.append(Rect2(x0, y0, chip_w(n) * n + 4 * (n - 1), 40))
	out.append(deck_plate_rect(vs))
	if legacy:
		var lines: Array = inventory_lines()
		if extra_line() != "":
			lines.append(extra_line())
		for j in lines.size():
			out.append(line.call(Vector2(vs.x - 92, 14 + j * 10), lines[j], true))
	else:
		for i in Pack.HOT:
			out.append(hot_rect(i))
		out.append(gulth_rect())
		out.append(Chart.mini_rect(vs))
	if hint_alpha() > 0.0:
		out.append(line.call(Vector2(8, HINT_Y), HINT_1, true))
		out.append(line.call(Vector2(8, HINT_Y + 10), HINT_2, true))
	return out

## Deck / discard readout plate: left of the hand; right of it when the left-handed touch cluster takes the bottom-left
## corner (Chaz review of 50d734e: ATK sat over the counts).
func deck_plate_rect(vs := Vector2(640, 360)) -> Rect2:
	var n: int = player.deck.hand.size() if player and player.deck else 5
	var x0 := vs.x * 0.5 - (chip_w(n) * n + 4 * (n - 1)) * 0.5
	var y0 := vs.y - 48.0
	if touch_on() and Settings.touch_left_handed:
		return Rect2(x0 + (chip_w(n) + 4.0) * n + 4.0, y0 + 3, 50, 28)
	return Rect2(x0 - 58, y0 + 3, 50, 28)

## --- gear (step 7) ---
## Pathfinder Compass: where its arrow points (Settings.compass_mode home | biome | off), or Vector2.INF for no arrow.
## "biome" = the nearest column of a biome this character hasn't stood in on this world (CharacterData.visited_biomes).
func compass_target() -> Vector2:
	if player == null or world == null or not player.has_fx("compass") or Settings.compass_mode == "off":
		return Vector2.INF
	if Settings.compass_mode == "home":
		return player.spawn_point
	var seen: Array = player.character.visited_biomes.get(world_key(), [])
	var cx := int(floor(player.global_position.x / World.TILE))
	var w: int = world.gen.width
	for dx in range(0, w, 4):
		for sx: int in ([cx + dx, cx - dx] if dx > 0 else [cx]):
			if sx >= 0 and sx < w and not seen.has(world.gen.biome_at(sx)):
				return Vector2(sx * World.TILE + World.TILE * 0.5, player.global_position.y)
	return Vector2.INF

func world_key() -> String:
	return String(world.gen.settings.world_id) if world and world.gen and world.gen.settings else ""

## Mark the biome under the hero as visited (once per biome per world; cheap: one int compare most frames).
func _hud_stamp() -> String:
	if player == null:
		return ""
	var d: Deck = player.deck
	var charge := snappedf(d.charge, 0.05) if d else 0.0
	var hand := ",".join(d.hand) if d else ""
	var biome := biome_line()
	var hint := snappedf(hint_alpha(), 0.05)
	var st := ""
	if not player.status.fx.is_empty():
		for id: String in player.status.fx.keys():
			var rec: Dictionary = player.status.fx[id]
			st += id + str(int(float(rec.get("t", 0.0)) * 4.0))
	if player.well_fed:
		st += "fed" + String(player.well_fed.get("id", "")) + str(int(float(player.well_fed.get("t", 0.0)) * 4.0))
	var compass := ""
	var cp := compass_pos()
	if cp != Vector2.INF:
		compass = "%d,%d" % [int(round(cp.x)), int(round(cp.y))]
	var coins := int(player.inventory.get("ash_coin", 0)) if player.inventory else 0
	var sel := String(player.selected_item)
	var casting := 0.0
	if player.state == Player.S.CAST:
		casting = snappedf(player.state_t, 0.05)
	var liquid_stamp := "|%s|%d|%s" % [player.breath_visible(), int(ceil(player.breath * 10.0)), player.burning_t > 0.0]
	return liquid_stamp + "%d|%.2f|%s|%s|%s|%s|%.2f|%.1f|%s|%s|%d|%s|%.2f|%d|%s|%s" % [
		int(round(player.hp)), charge, hand, biome, room_text, note_text, saved_t, hint, st, compass,
		coins, sel, casting, touch_sel, seed_text, _chart_stamp()]

func _chart_stamp() -> String:
	if world == null or player == null:
		return ""
	var c := World.to_cell(player.global_position)
	return "%d,%d|%d|%d" % [c.x, c.y, world.chart_rev, world.waymarks.size()]

func biome_line() -> String:
	var bl := world.biome_name_at(player.global_position) if world and player else ""
	var tree := get_tree()
	if tree:
		var m := tree.get_first_node_in_group("main")
		if m and m.get("weather"):
			var fc := String(m.weather.forecast_text())
			if fc != "":
				return "%s  ·  %s" % [bl, fc]
	return bl

func note_biome() -> void:
	if player == null or world == null or world.gen == null or player.character == null:
		return
	var b: int = world.gen.biome_at(int(floor(player.global_position.x / World.TILE)))
	var k := world_key()
	var seen: Array = player.character.visited_biomes.get(k, [])
	if not seen.has(b):
		seen.append(b)
		player.character.visited_biomes[k] = seen

## Where the compass arrow sits: on the screen edge toward the target (steady; the camera never reacts), or INF.
func compass_pos(vs := Vector2(640, 360)) -> Vector2:
	var t := compass_target()
	if t == Vector2.INF:
		return Vector2.INF
	var dv := t - player.global_position
	if dv.length() < World.TILE * 3:
		return Vector2.INF   # already there
	var c := vs * 0.5
	var dir := dv.normalized()
	var half := c - Vector2(22, 70)   # clear of the top plates and the hand row
	var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	return c + dir * k

func _draw_compass(vs: Vector2) -> void:
	var at := compass_pos(vs)
	if at == Vector2.INF:
		return
	var dir := (compass_target() - player.global_position).normalized()
	var side := dir.orthogonal()
	var col := Color("#c9a66b")   # brass, steady
	draw_circle(at, 9.0, Color(0.08, 0.06, 0.09, 0.7))
	draw_colored_polygon(PackedVector2Array([at + dir * 7.0, at - dir * 4.0 + side * 5.0, at - dir * 1.5, at - dir * 4.0 - side * 5.0]), col)
	_plain(at + Vector2(-12, 19), "home" if Settings.compass_mode == "home" else "new", 7, Color(0.85, 0.8, 0.7))

## Worn trinkets as small steady icons right of the biome name (Squid's 32 px icons scaled, or the placeholder square).
func trinket_icon_rects() -> Array:
	var out: Array = []
	if player == null or player.character == null or world == null:
		return out
	var x := 8.0 + _font.get_string_size(biome_line(), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x + 8.0
	for slot: String in ["trinket_1", "trinket_2", "trinket_3"]:
		var id := String(player.character.gear.get(slot, ""))
		if id != "":
			out.append({"id": id, "rect": Rect2(x, UNDER_HOT - 9.0, 11, 11)})
			x += 14.0
	return out

func _draw_trinkets() -> void:
	for t: Dictionary in trinket_icon_rects():
		var r: Rect2 = t.rect
		var tex := ListPanel.icon_tex(String(t.id))
		if tex:
			draw_texture_rect(tex, r, false)
		else:
			var ic: Array = Gear.def(String(t.id)).get("icon", ["#6b5a48", "#c9a66b"])
			draw_rect(r, Color(String(ic[0])))
			draw_rect(r, Color(String(ic[1])), false, 1.0)

## Chip width: 64 px up to 5 cards; Scribe's Clasp's 6th card narrows them to 52 so the hand keeps its footprint
## (5x64+4x4 = 336 vs 6x52+5x4 = 332) and the touch cluster / deck plate never overlap it. Still >= 40 px wide.
static func chip_w(n: int) -> float:
	return 64.0 if n <= 5 else 52.0

var _chip_sb: Dictionary = {}
func _chip_frame(name: String, r: Rect2) -> void:
	if is_equal_approx(r.size.x, 64.0):
		draw_texture(_ui(name), r.position)
		return
	if not _chip_sb.has(name):   # 9-slice the 64x40 frame for narrow chips (6 px corners)
		var sb := StyleBoxTexture.new()
		sb.texture = _ui(name)
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			sb.set_texture_margin(side, 6)
		_chip_sb[name] = sb
	draw_style_box(_chip_sb[name], r)

## Touch (step 6): the hand slot CAST plays (tap a chip), drawn as a steady brass frame; -1 = none.
var touch_sel := 0
func chip_rect(i: int, vs := Vector2(640, 360)) -> Rect2:
	var n: int = player.deck.hand.size() if player else 0
	var x0 := vs.x * 0.5 - (chip_w(n) * n + 4 * (n - 1)) * 0.5
	return Rect2(x0 + i * (chip_w(n) + 4.0), vs.y - 48.0, chip_w(n), 40.0)

## Hand slot under a screen point (640x360), or -1.
func chip_at(pos: Vector2) -> int:
	if player == null:
		return -1
	for i in player.deck.hand.size():
		if chip_rect(i).has_point(pos):
			return i
	return -1

const HINT_Y := 102.0   # under the hotbar and the biome line
const HINT_1 := "WASD move · Space jump · J/K light/heavy · L dodge · Shift parry"
const HINT_2 := "1-5 spells (press again on cue) · LMB/F mine · RMB/R place · wheel/[ ] hotbar · V pack · E use · C craft · I room · N chart · Esc menu"

## Area (px) of the union of the footprint rects inside the view.
func footprint_area(vs: Vector2, legacy := false) -> int:
	var w := int(vs.x)
	var h := int(vs.y)
	var bits := PackedByteArray()
	bits.resize(w * h)
	var n := 0
	for r: Rect2 in footprint_rects(vs, legacy):
		var ri := Rect2i(Vector2i(floori(r.position.x), floori(r.position.y)), Vector2i(ceili(r.end.x) - floori(r.position.x), ceili(r.end.y) - floori(r.position.y)))
		ri = ri.intersection(Rect2i(0, 0, w, h))
		for y in range(ri.position.y, ri.end.y):
			for x in range(ri.position.x, ri.end.x):
				if bits[y * w + x] == 0:
					bits[y * w + x] = 1
					n += 1
	return n

var _chips: Dictionary = {}

## Card chip art by card id (assets/cards/chips/chip_<id>.png); frame by element in assets/cards/frames/.
func chip_texture(id: String) -> Texture2D:
	if not _chips.has(id):
		var p := "res://assets/cards/chips/chip_%s.png" % id
		_chips[id] = HD.tex(p)
	return _chips[id]

static func frame_path(id: String) -> String:
	return "res://assets/cards/frames/frame_%s.png" % String(GameData.cards.get(id, {}).get("element", "arcane"))

## Chaz (step 6): the plate is a steady, uniform 82 % (80-85 band), no blur, same size (40 px targets first).
## Squid's hud_plate_9s_24 ships a 100 % border round a 78 % fill; every painted pixel is set to PLATE_ALPHA once
## (built on first use, then cached: no per-frame cost).
const PLATE_ALPHA := 0.82
var _plate_sb: StyleBoxTexture
static func plate_texture(src: Texture2D) -> Texture2D:
	if src == null:
		return null
	var img := src.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				img.set_pixel(x, y, Color(c.r, c.g, c.b, PLATE_ALPHA))
	return ImageTexture.create_from_image(img)

func _plate() -> StyleBoxTexture:
	if _plate_sb == null:
		_plate_sb = StyleBoxTexture.new()
		_plate_sb.texture = plate_texture(_ui("hud_plate_9s_24"))
		for m in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			_plate_sb.set_texture_margin(m, 6)
	return _plate_sb

var _ui_cache := {}
func _ui(n: String) -> Texture2D:
	if not _ui_cache.has(n): _ui_cache[n] = HD.tex("res://assets/ui/%s.png" % n)
	return _ui_cache[n]

func _draw() -> void:
	if player == null:
		return
	var _hud_t0 := Time.get_ticks_usec() if Chart.prof_on else 0
	var vs := HD.view_size(get_viewport())
	# HP
	draw_texture(_ui("hud_hp_frame_104x8"), Vector2(8, 8))   # Squid step 4
	var hpw := int(round(100.0 * player.hp / player.max_hp))
	if hpw > 0: draw_texture_rect_region(_ui("hud_hp_fill_100x4"), Rect2(10, 10, hpw, 4), Rect2(0, 0, hpw, 4))
	_text(Vector2(116, 15), "%d" % int(player.hp))
	# step 6: the hero's buffs, steady icons with a shortening timer bar, right of CHARGE
	if not player.status.fx.is_empty():
		StatusSet.draw_row(self, player.status.fx, Vector2(124, 20), _font, 12.0)
	# Well fed: its own reserved plate, never folded into StatusSet (food + a draught can both be on).
	if player.well_fed:
		var fed: Dictionary = player.well_fed
		var fid := String(fed.get("id", ""))
		var at := Vector2(200, 8)
		var box := Rect2(at, Vector2(40, 16))
		draw_rect(box, Color(0.08, 0.07, 0.06, 0.85))
		draw_rect(box, Color8(168, 132, 72), false, 1.0)
		var tex: Texture2D = ListPanel.icon_tex(fid)
		if tex:
			draw_texture_rect(tex, Rect2(at + Vector2(2, 0), Vector2(16, 16)), false)
		else:
			_text(at + Vector2(2, 12), "Fed")
		var tleft := float(fed.get("t", 0.0))
		var dur := maxf(float(fed.get("dur", 1.0)), 0.001)
		var bw := int(round(20.0 * clampf(tleft / dur, 0.0, 1.0)))
		if bw > 0:
			draw_rect(Rect2(at.x + 18, at.y + 11, bw, 3), Color8(200, 156, 80))
	# Charge pips (diamonds; filled = usable)
	var d := player.deck
	for i in int(d.charge_max):
		var c := Vector2(14 + i * 12, 26)
		var full := d.charge >= i + 1 - 0.001
		var part := clampf(d.charge - i, 0.0, 1.0)
		draw_texture(_ui("hud_charge_full_11" if full else "hud_charge_empty_11"), c - Vector2(5, 5))   # Squid step 4
		if not full and part > 0.0:
			draw_rect(Rect2(c.x - 1, c.y + 3 - part * 6, 2, part * 6), Color("#f2d27e"))
	_text(Vector2(76, 29), "CHARGE")
	# room inspect check: one steady line, top centre
	if room_text != "":
		var ok := room_text.begins_with("Valid")
		var tw := _font.get_string_size(room_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		var box := Rect2(vs.x * 0.5 - tw * 0.5 - 10, 8, tw + 20, 18)
		draw_rect(box, Color(0.08, 0.07, 0.09, 0.85))
		draw_rect(box, Color("#9fe0a0") if ok else Color("#e8b27a"), false, 1.0)
		_text(Vector2(box.position.x + 10, 21), room_text, 9, Color("#c9f5c4") if ok else Color("#ffd8a8"))
	# biome / seed
	if world:
		_text(Vector2(8, UNDER_HOT), biome_line(), 8, Color(0.85, 0.85, 0.9))   # seed + tier: pause menu title; forecast sits here
	_draw_trinkets()
	_draw_compass(vs)
	# hand of 3 cards, bottom centre
	var n := d.hand.size()
	var cw := chip_w(n)
	var ch := 40.0
	var x0 := vs.x * 0.5 - (cw * n + 4 * (n - 1)) * 0.5
	var y0 := vs.y - ch - 8
	for i in d.hand.size():
		var r := Rect2(x0 + i * (cw + 4), y0, cw, ch)
		var id: String = d.hand[i]
		var casting := player.state == Player.S.CAST and player.cast_slot == i
		if casting:
			id = player.cast_id
		if id == "":
			draw_rect(r, Color(0.1, 0.1, 0.12, 0.6))
			draw_rect(r, Color(0.4, 0.4, 0.45, 0.6), false, 1.0)
			_text(r.position + Vector2(4, 22), "drawing..." if d.reshuffle_timer > 0 else "empty", 8, Color(0.6, 0.6, 0.65))
		else:
			var def: Dictionary = GameData.cards.get(id, {})
			var col := RenderFX.ui_col(Color(String(def.get("color", "#ffffff"))))
			var afford := d.charge + 0.001 >= float(def.get("cost", 1))
			draw_rect(r, Color(0.08, 0.07, 0.1, 0.85))
			var chip := chip_texture(id)
			if chip:   # Squid's 64x40 chip art under the text, dark wash over the text side
				draw_texture_rect(chip, r, false, Color.WHITE if afford or casting else Color(0.45, 0.45, 0.45))
				for k in 6:
					draw_rect(Rect2(r.position.x + k * 7, r.position.y, 7, ch), Color(0.05, 0.04, 0.07, 0.78 - k * 0.11))
			draw_rect(Rect2(r.position, Vector2(4, ch)), col)
			var cue_now := casting and absf(player.state_t - player.cue_time()) <= player.cue_window()
			_chip_frame("hud_chip_frame_64x40_cue" if cue_now else ("hud_chip_frame_64x40_normal" if afford or casting else "hud_chip_frame_64x40_dim"), r)   # Squid step 4: replaces the 1 px outline and the white cue flash
			_text(r.position + Vector2(7, 11), String(def.get("name", id)), 8, Color("#f1e4c4") if afford or casting else Color(0.6, 0.6, 0.6))
			_text(r.position + Vector2(7, 22), String(def.get("tag", "")), 8, col)
			for k in int(def.get("cost", 1)):
				draw_texture(_ui("hud_pip_cost_6"), Vector2(r.position.x + cw - 9 - k * 6, r.position.y + 3))
			_text(r.position + Vector2(7, 35), "[%d]" % (i + 1), 8, Color(0.75, 0.75, 0.8))
			if casting:
				# cue beat on the chip: a bar that fills to the cue mark
				var t := player.state_t / player.cast_time()
				var cue_x := player.cue_time() / player.cast_time()
				draw_rect(Rect2(r.position.x + 24, r.end.y - 6, (cw - 28) * t, 3), Color("#f1e4c4"))   # cast progress: cream (§10)
				draw_rect(Rect2(r.position.x + 24 + (cw - 28) * cue_x - 1, r.end.y - 8, 3, 7), Color("#f2d27e"))
	if Settings.show_touch_controls and touch_sel >= 0 and touch_sel < n:
		draw_rect(chip_rect(touch_sel, vs).grow(1.0), Color("#c9a66b"), false, 2.0)   # CAST plays this one: steady brass
	var dp := deck_plate_rect(vs)
	draw_style_box(_plate(), dp)   # Squid's HUD plate behind deck / disc
	_plain(dp.position + Vector2(4, 11), "deck %d" % d.draw_pile.size(), 8, Color(0.8, 0.8, 0.85))
	_plain(dp.position + Vector2(4, 23), "disc %d" % d.discard.size(), 8, Color(0.8, 0.8, 0.85))
	if d.reshuffle_timer > 0.0:
		var p := 1.0 - d.reshuffle_timer / d.reshuffle_windup
		draw_rect(Rect2(x0, y0 - 6, (cw * n + 4 * (n - 1)) * p, 2), RenderFX.ui_col(Color("#8fd3ff")))
	if not _pack_open():
		_draw_hotbar()
		_draw_gulth()
	if note_text != "":
		var nr := note_rect(vs)
		draw_rect(nr, Color(0.08, 0.06, 0.1, 0.9))
		draw_rect(nr, Color("#c9a66b"), false, 1.0)
		_plain(nr.position + Vector2(8, 13), note_text, 8, NOTE_COL)
	if saved_t > 0.0:
		_text(Vector2(vs.x - 44, vs.y - 8), "Saved", 8, Color(0.85, 0.85, 0.85, 0.8))
	var ha := hint_alpha()
	if ha > 0.0:
		_text(Vector2(8, HINT_Y), HINT_1, 8, Color(0.8, 0.8, 0.85, 0.8 * ha), ha)
		_text(Vector2(8, HINT_Y + 10), HINT_2, 8, Color(0.8, 0.8, 0.85, 0.8 * ha), ha)
	_draw_chart(vs)
	if player.breath_visible() or (player.burning_t > 0.0 and player.state != Player.S.DEAD):
		_draw_liquid_hud()
	if Chart.prof_on:
		Chart.prof_hud_draws += 1
		Chart.prof_hud_us += Time.get_ticks_usec() - _hud_t0

const HOT_RING := Color(0.07, 0.05, 0.08, 0.85)
const HOT_RING_IN := Color(0.79, 0.65, 0.42, 0.35)
const HOT_BRASS := Color("#c9a66b")
## Batch 9 HD: Squid's hud_slot_80_* (2x art, no 1x twin; installed as assets/hd/ui/hud_slot_40_*.png). At 1x the
## code-drawn rings stay.
const HOT_FRAME := "res://assets/ui/hud_slot_40_normal.png"
const HOT_FRAME_SEL := "res://assets/ui/hud_slot_40_selected.png"
func _draw_hotbar() -> void:
	var sl: Array = player.pack()
	for i in Pack.HOT:
		var r := hot_rect(i)
		var sel := i == player.hot_sel
		# batch 9 HD: Squid's 80 px slot frames (2x only) on the selected slot and on filled slots; empty slots keep the thin
		# ring so the hide-HUD cover stays under Chaz's limit (88,564 px at 2x; all 8 frames measured 88,799).
		var ft := HD.tex(HOT_FRAME_SEL if sel else HOT_FRAME) if sel or not (sl[i] as Dictionary).is_empty() else null
		if ft:
			draw_texture_rect(ft, r, false)
		elif sel:
			draw_rect(r.grow(-1.0), HOT_BRASS, false, 2.0)   # steady brass frame (same brass as the touch card pick)
		else:
			draw_rect(r.grow(-0.5), HOT_RING, false, 1.0)
		var s: Dictionary = sl[i]
		if s.is_empty():
			continue
		var tex := ListPanel.icon_tex(String(s.id))
		if tex:
			draw_texture_rect(tex, Rect2(r.position + Vector2(4, 4), Vector2(32, 32)), false)
		else:
			_plain(r.position + Vector2(4, 22), String(s.id).left(5), 8, Color(0.9, 0.88, 0.82))
		if int(s.n) > 1:
			var t := str(int(s.n))
			_text(Vector2(r.end.x - 2.0 - _str_w(t), r.end.y - 3.0), t, 8, Color(0.95, 0.93, 0.88))

## Gulth counter (11:41): a coin and the count, right of the hotbar (x 364, y 46-58), steady; clear of the touch menu
## row (x >= 452, y <= 44) in both hands. The pack grid shows its own count while it is open.
const GULTH_AT := Vector2(370, 52)
func gulth_rect() -> Rect2:
	return Rect2(GULTH_AT - Vector2(5, 6), Vector2(12 + _str_w(str(Gulth.count(player))) + 2, 12))

func _draw_gulth() -> void:
	var ht := Gulth.tex(Gulth.HUD12)
	if ht:   # Squid's 12 px HUD coin (full ink ring), centred where the drawn disc was
		draw_texture(ht, GULTH_AT - Vector2(6, 6))
	else:
		draw_circle(GULTH_AT, 4.0, Color8(150, 112, 40))
		draw_circle(GULTH_AT, 3.0, Gulth.COL)
		draw_rect(Rect2(GULTH_AT + Vector2(-2, -2), Vector2(1, 1)), Gulth.GLINT)
	_text(GULTH_AT + Vector2(7, 4), str(Gulth.count(player)), 8, Color(0.95, 0.9, 0.72))

func _open_chart() -> void:
	var m := get_tree().get_first_node_in_group("main") if is_inside_tree() else null
	if m and m.get("chart_ui"):
		m.chart_ui.toggle()

func _draw_chart(vs: Vector2) -> void:
	if world == null or player == null:
		return
	var t0 := Time.get_ticks_usec() if Chart.prof_on else 0
	Chart.sync_mini(world, player.global_position)
	var r := Chart.mini_rect(vs)
	draw_rect(r.grow(1.0), Chart.COL_FRAME)
	draw_rect(r, Color(0.05, 0.06, 0.08, 0.92))
	var half := Chart.MINI / 2
	if world.chart_mini_tex:
		draw_texture(world.chart_mini_tex, r.position)
	draw_rect(Rect2(r.position + Vector2(half, half), Vector2.ONE), Chart.COL_PLAYER)
	var pc := World.to_cell(player.global_position)
	for m: Vector2i in world.waymarks:
		var mx := m.x - pc.x + half
		var my := m.y - pc.y + half
		if mx < 0 or my < 0 or mx >= Chart.MINI or my >= Chart.MINI:
			continue
		draw_rect(Rect2(r.position + Vector2(mx, my), Vector2.ONE), Chart.COL_MARK)
	if Chart.prof_on:
		Chart.prof_draw_us += Time.get_ticks_usec() - t0

const BREATH_RECT := Rect2(246, 5, 112, 27)
func _draw_liquid_hud() -> void:
	var r := BREATH_RECT
	draw_rect(r, Color(0.05, 0.07, 0.11, 0.92))
	if player.breath_visible():
		var frac := clampf(player.breath / Player.BREATH_MAX, 0.0, 1.0)
		var col := Color("#79d8f5") if frac > 0.3 else Color("#ff8a70")
		draw_rect(r, col, false, 1.0)
		draw_arc(r.position + Vector2(10, 9), 3.5, 0, TAU, 12, col, 1.0)
		draw_rect(Rect2(r.position + Vector2(15, 4), Vector2(2, 2)), col)
		var label := "Drowning!" if player.breath <= 0.0 else "Breath  %ds" % int(ceil(player.breath))
		_text(r.position + Vector2(21, 12), label, 10, Color("#f4fbff"))
		draw_rect(Rect2(r.position + Vector2(5, 17), Vector2(r.size.x - 10, 6)), Color("#172332"))
		draw_rect(Rect2(r.position + Vector2(5, 17), Vector2(roundf((r.size.x - 10) * frac), 6)), col)
	else:
		draw_rect(r, Color("#ff9a3c"), false, 1.0)
		_text(r.position + Vector2(8, 17), "Burning in lava", 10, Color("#ffc27a"))
