## Minimal HUD drawn in 640x360 base pixels: HP, Charge pips, 3-card hand with cue beat, deck counts,
## inventory/selected block, biome + seed. Cue beats live on the card chip (never screen-wide).
extends Control

var player: Player
var world: World
var seed_text := ""
var hint := true
var _font: Font

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font

var room_text := ""          # the steady room inspect line (Housing.inspect_text); "" = hidden
var room_cells := {}         # cells of the inspected room (shown while the player stays inside)
var room_anchor := Vector2i(-1, -1)
var _room_t := 0.0
var _room_was_valid := false   # room_valid plays once when the check first becomes "Valid room" (not on the 0.5 s re-check)
var saved_t := 0.0           # autosave note: a steady "Saved" in the bottom-right corner while > 0 (no fade, no blink)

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
	return it

func _process(d: float) -> void:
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
	queue_redraw()

func _text(pos: Vector2, s: String, size := 8, col := Color.WHITE) -> void:
	draw_string_outline(_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 2, Color(0, 0, 0, 0.75))
	draw_string(_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

var _chips: Dictionary = {}

## Card chip art by card id (assets/cards/chips/chip_<id>.png); frame by element in assets/cards/frames/.
func chip_texture(id: String) -> Texture2D:
	if not _chips.has(id):
		var p := "res://assets/cards/chips/chip_%s.png" % id
		_chips[id] = load(p) if ResourceLoader.exists(p) else null
	return _chips[id]

static func frame_path(id: String) -> String:
	return "res://assets/cards/frames/frame_%s.png" % String(GameData.cards.get(id, {}).get("element", "arcane"))

var _plate_sb: StyleBoxTexture
func _plate() -> StyleBoxTexture:
	if _plate_sb == null:
		_plate_sb = StyleBoxTexture.new()
		_plate_sb.texture = _ui("hud_plate_9s_24")
		for m in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			_plate_sb.set_texture_margin(m, 6)
	return _plate_sb

var _ui_cache := {}
func _ui(n: String) -> Texture2D:
	if not _ui_cache.has(n): _ui_cache[n] = load("res://assets/ui/%s.png" % n)
	return _ui_cache[n]

func _draw() -> void:
	if player == null:
		return
	var vs := get_viewport_rect().size
	# HP
	draw_texture(_ui("hud_hp_frame_104x8"), Vector2(8, 8))   # Squid step 4
	var hpw := int(round(100.0 * player.hp / player.max_hp))
	if hpw > 0: draw_texture_rect_region(_ui("hud_hp_fill_100x4"), Rect2(10, 10, hpw, 4), Rect2(0, 0, hpw, 4))
	_text(Vector2(116, 15), "%d" % int(player.hp))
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
		_text(Vector2(8, 46), "%s  ·  seed %s" % [world.biome_name_at(player.global_position), seed_text], 8, Color(0.85, 0.85, 0.9))
	# hand of 3 cards, bottom centre
	var cw := 64.0
	var ch := 40.0
	var n := d.hand.size()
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
			var col := Color(String(def.get("color", "#ffffff")))
			var afford := d.charge + 0.001 >= float(def.get("cost", 1))
			draw_rect(r, Color(0.08, 0.07, 0.1, 0.85))
			var chip := chip_texture(id)
			if chip:   # Squid's 64x40 chip art under the text, dark wash over the text side
				draw_texture_rect(chip, r, false, Color.WHITE if afford or casting else Color(0.45, 0.45, 0.45))
				for k in 6:
					draw_rect(Rect2(r.position.x + k * 7, r.position.y, 7, ch), Color(0.05, 0.04, 0.07, 0.78 - k * 0.11))
			draw_rect(Rect2(r.position, Vector2(4, ch)), col)
			var cue_now := casting and absf(player.state_t - player.cue_time()) <= player.cue_window()
			draw_texture(_ui("hud_chip_frame_64x40_cue" if cue_now else ("hud_chip_frame_64x40_normal" if afford or casting else "hud_chip_frame_64x40_dim")), r.position)   # Squid step 4: replaces the 1 px outline and the white cue flash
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
	draw_style_box(_plate(), Rect2(x0 - 58, y0 + 3, 50, 28))   # Squid's HUD plate behind deck / disc
	_text(Vector2(x0 - 54, y0 + 14), "deck %d" % d.draw_pile.size(), 8, Color(0.8, 0.8, 0.85))
	_text(Vector2(x0 - 54, y0 + 26), "disc %d" % d.discard.size(), 8, Color(0.8, 0.8, 0.85))
	if d.reshuffle_timer > 0.0:
		var p := 1.0 - d.reshuffle_timer / d.reshuffle_windup
		draw_rect(Rect2(x0, y0 - 6, (cw * n + 4 * (n - 1)) * p, 2), Color("#8fd3ff"))
	# inventory (top right)
	var items := ["dirt", "stone", "cutstone", "wood", "ember_ore", "ash_coin"]
	var ix := vs.x - 92
	for j in items.size():
		var it: String = items[j]
		var sel := it == player.selected_item
		_text(Vector2(ix, 14 + j * 10), ("> " if sel else "  ") + "%s %d" % [it, int(player.inventory.get(it, 0))], 8, Color("#ffe08a") if sel else Color(0.85, 0.85, 0.85))
	if not player.selected_item in items:   # Q / BLK picked something off the list (a back wall): show it too
		_text(Vector2(ix, 14 + items.size() * 10), "> %s %d" % [selected_label(), int(player.inventory.get(player.selected_item, 0))], 8, Color("#ffe08a"))
	if saved_t > 0.0:
		_text(Vector2(vs.x - 44, vs.y - 8), "Saved", 8, Color(0.85, 0.85, 0.85, 0.8))
	if hint and not Settings.show_touch_controls:
		_text(Vector2(8, 58), "WASD move · Space jump · J/K light/heavy · L dodge · Shift parry", 8, Color(0.8, 0.8, 0.85, 0.8))
		_text(Vector2(8, 68), "1-5 spells (press again on cue) · LMB/F mine · RMB/R place · Q block · E use · C craft · I room · B book · Esc menu", 8, Color(0.8, 0.8, 0.85, 0.8))
