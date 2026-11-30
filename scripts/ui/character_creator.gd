## Character Creator (docs/design/CHARACTER_CREATOR.md). One Control with four tabs, live preview,
## locks, Randomize (hold 0.8 s = full random), Undo (30), Back (discard prompt), Confirm (validate+save).
## Shots: godot --path . res://scenes/menus/character_creator.tscn -- --shot=1 --tab=appearance --out=docs/shots/creator.png
extends Control

const TABS := ["Appearance", "Identity", "Origin", "Difficulty"]
const APPEARANCE_SLOTS := ["body", "head", "face", "eyes", "hair", "facial_hair", "top", "bottom", "boots", "cape", "accent"]
const SLOT_PALETTE := {"body": "skin", "eyes": "iris", "hair": "hair", "top": "cloth_top", "bottom": "cloth_bottom", "boots": "boots", "cape": "cape", "accent": "accent"}

var character: CharacterData
var editing_existing := false
var tab := "Appearance"
var undo_stack: Array = []
var locks: Dictionary = {}          # slot / palette group / "origin" -> true
var dirty := false
var preview: CreatorPreview
var name_edit: LineEdit
var name_error: Label
var options_box: VBoxContainer
var scroll: ScrollContainer
var tab_buttons: Dictionary = {}
var undo_btn: Button
var confirm_btn: Button
var discard_dialog: ConfirmationDialog
var _rand_down_at := -1.0
var args: Dictionary = {}

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.make_theme()
	args = UiKit.user_args()
	if Session.character and Session.get_meta("edit_character", false):
		character = CharacterData.from_dict(Session.character.to_dict())
		editing_existing = true
	else:
		character = CharacterData.from_origin("emberborn", "")
		character.char_name = ""
	if args.has("shot"):
		character.char_name = "Wren Ashby"
	_build()
	tab = String(args.get("tab", "appearance")).capitalize()
	if not tab in TABS:
		tab = "Appearance"
	_show_tab(tab)
	_refresh_preview()
	_validate()
	if args.has("shot"):
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		UiKit.save_shot(get_viewport(), String(args.get("out", "docs/shots/creator.png")))
		get_tree().quit()

func _draw() -> void:
	UiKit.draw_backdrop(self, size)

# ------------------------------------------------------------------ layout
func _build() -> void:
	# name row (always visible)
	var nl := UiKit.label("Name")
	nl.position = Vector2(8, 10)
	add_child(nl)
	name_edit = LineEdit.new()
	name_edit.position = Vector2(44, 4)
	name_edit.size = Vector2(160, 40)   # every target 40 px tall (touch)
	name_edit.max_length = 20
	name_edit.placeholder_text = "Your name"
	name_edit.text = character.char_name
	name_edit.virtual_keyboard_enabled = true
	name_edit.text_changed.connect(func(t):
		character.char_name = t
		dirty = true
		_validate())
	add_child(name_edit)
	var ts := UiKit.button("Aa", _cycle_text_scale, Vector2(40, 40))
	ts.position = Vector2(210, 4)
	ts.tooltip_text = "Text size"
	add_child(ts)
	name_error = UiKit.label("", 8, Color("#ffb3a0"))
	name_error.position = Vector2(12, 48)   # top of the preview pane, under the 40 px name box
	name_error.z_index = 1
	add_child(name_error)
	# tabs (outlined when active, not colour-only)
	var tabs := HBoxContainer.new()
	tabs.position = Vector2(262, 4)
	add_child(tabs)
	for t in TABS:
		var b := UiKit.button(t, func(): _show_tab(t), Vector2(84, 40))
		tabs.add_child(b)
		tab_buttons[t] = b
	# preview pane
	var pane := Panel.new()
	pane.position = Vector2(8, 46)
	pane.size = Vector2(244, 272)
	pane.clip_contents = true
	add_child(pane)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.stretch_shrink = 1
	svc.size = Vector2(256, 320)
	svc.position = Vector2(-6, -90)
	svc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane.add_child(svc)
	var sv := SubViewport.new()
	sv.size = Vector2i(128, 160)
	sv.disable_3d = true
	sv.transparent_bg = false
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	sv.snap_2d_transforms_to_pixel = true
	svc.add_child(sv)
	svc.stretch_shrink = 1
	svc.scale = Vector2(1, 1)
	preview = CreatorPreview.new()
	sv.add_child(preview)
	# 128x160 rendered, shown 2x: stretch the container to 256x320
	svc.stretch = false
	sv.size = Vector2i(128, 160)
	svc.size = Vector2(128, 160)
	svc.scale = Vector2(2, 2)
	var chips := HBoxContainer.new()
	chips.position = Vector2(8, 226)
	pane.add_child(chips)
	for p in ["Idle", "Turn", "Run", "Cast"]:
		chips.add_child(UiKit.button(p, func(): preview.play_pose(p.to_lower()), Vector2(46, 40)))
	var rm := CheckBox.new()
	rm.text = "Reduce motion"
	rm.button_pressed = Settings.reduce_motion
	rm.position = Vector2(138, 2)
	rm.custom_minimum_size = Vector2(102, 40)
	rm.add_theme_font_size_override("font_size", 8)
	rm.toggled.connect(func(on): Settings.reduce_motion = on)
	pane.add_child(rm)
	# options pane
	scroll = ScrollContainer.new()
	scroll.position = Vector2(262, 46)
	scroll.size = Vector2(370, 272)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	options_box = VBoxContainer.new()
	options_box.custom_minimum_size = Vector2(350, 0)
	scroll.add_child(options_box)
	# footer: Randomize/Undo left, Back/Confirm right, big gap between
	var rnd := UiKit.button("Randomize", func(): pass, Vector2(88, 40))
	rnd.position = Vector2(8, 319)
	rnd.button_down.connect(func(): _rand_down_at = Time.get_ticks_msec() / 1000.0)
	rnd.button_up.connect(func():
		var held := Time.get_ticks_msec() / 1000.0 - _rand_down_at
		randomize_all(held >= 0.8))
	rnd.tooltip_text = "Hold 0.8 s for full random (also voice + difficulty)"
	add_child(rnd)
	undo_btn = UiKit.button("Undo", _undo, Vector2(64, 40))
	undo_btn.position = Vector2(104, 319)
	add_child(undo_btn)
	var back := UiKit.button("Back", _back, Vector2(64, 40))
	back.position = Vector2(452, 319)
	add_child(back)
	confirm_btn = UiKit.button("Confirm", _confirm, Vector2(100, 40))
	confirm_btn.position = Vector2(532, 319)
	confirm_btn.add_theme_font_size_override("font_size", int(12 * Settings.text_scale))
	add_child(confirm_btn)
	discard_dialog = ConfirmationDialog.new()
	discard_dialog.dialog_text = "Discard this character?"
	discard_dialog.confirmed.connect(_leave)
	add_child(discard_dialog)
	_update_undo()

func _cycle_text_scale() -> void:
	var steps := [0.85, 1.0, 1.25, 1.5]
	Settings.text_scale = steps[(steps.find(Settings.text_scale) + 1) % steps.size()]
	theme = UiKit.make_theme()
	_show_tab(tab)

func _show_tab(t: String) -> void:
	tab = t
	for k in tab_buttons.keys():
		var b: Button = tab_buttons[k]
		b.add_theme_stylebox_override("normal", UiKit._box(Color(0.2, 0.14, 0.12, 1), Color(1, 0.9, 0.65), 2) if k == t else UiKit._box(Color(0.10, 0.08, 0.13, 0.95), Color(0.45, 0.35, 0.3, 0.9), 1))
	for c in options_box.get_children():
		c.queue_free()
	match t:
		"Appearance": _build_appearance()
		"Identity": _build_identity()
		"Origin": _build_origin()
		"Difficulty": _build_difficulty()
	scroll.scroll_vertical = 0

func _section(title: String, lock_key := "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_child(UiKit.label(title, 10, Color("#ffd9a0")))
	if lock_key != "":
		var lk := UiKit.button("Locked" if locks.get(lock_key, false) else "Lock", func(): pass, Vector2(56, 40))
		lk.toggle_mode = true
		lk.button_pressed = locks.get(lock_key, false)
		lk.add_theme_font_size_override("font_size", 8)
		lk.toggled.connect(func(on):
			locks[lock_key] = on
			lk.text = "Locked" if on else "Lock")
		row.add_child(lk)
	options_box.add_child(row)
	return row

func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.custom_minimum_size = Vector2(350, 0)
	options_box.add_child(f)
	return f

func _build_appearance() -> void:
	for slot in APPEARANCE_SLOTS:
		_section(String(HeroLayers.slot_def(slot).get("label", slot.capitalize())), slot)
		var f := _flow()
		for vid in HeroLayers.variants(slot):
			var b := UiKit.button(HeroLayers.variant_label(slot, vid), func(): _set_slot(slot, vid), Vector2(40, 40))
			b.add_theme_font_size_override("font_size", 8)
			if String(character.appearance.get(slot, "")) == vid:
				b.add_theme_stylebox_override("normal", UiKit._box(Color(0.22, 0.15, 0.12, 1), Color(1, 0.9, 0.65), 2))
			f.add_child(b)
		if SLOT_PALETTE.has(slot):
			_palette_row(SLOT_PALETTE[slot])

func _palette_row(group: String) -> void:
	var hidden: Array = HeroLayers.opts().get("accessibility", {}).get("safe_palettes_hides", [])
	var row := _section("   %s colour" % group.replace("_", " ").capitalize(), "pal:" + group)
	row.modulate = Color(0.9, 0.9, 0.95)
	var f := _flow()
	var cur := String(character.appearance.palette.get(group, ""))
	var sw: Dictionary = HeroLayers.swatches(group)
	for sid in sw.keys():
		var tile := SwatchTile.new()
		tile.stops = HeroLayers.stops4(group, sid)
		tile.pattern = String(sw[sid].get("pattern", "solid"))
		tile.short_name = String(sw[sid].get("label", sid)).substr(0, 7)
		tile.selected = sid == cur
		tile.tooltip_text = String(sw[sid].get("label", sid)) + ("" if not ("%s.%s" % [group, sid]) in hidden else " (not CVD-safe)")
		tile.pressed.connect(func(): _set_palette(group, sid))
		f.add_child(tile)

func _build_identity() -> void:
	_section("Pronouns")
	var f := _flow()
	var cur := String(character.pronouns.get("id", "they"))
	for p in HeroLayers.opts().get("pronouns", []):
		var pid := String(p.id)
		if pid == "custom":
			continue   # one Custom button (below): it starts from the current pronouns instead of blanks
		var b := UiKit.button(String(p.get("label", pid)), func(): _set_pronouns(p), Vector2(60, 40))
		if pid == cur:
			b.add_theme_stylebox_override("normal", UiKit._box(Color(0.22, 0.15, 0.12, 1), Color(1, 0.9, 0.65), 2))
		f.add_child(b)
	var custom := UiKit.button("Custom", func(): _set_pronouns({"id": "custom", "subject": character.pronouns.get("subject", ""), "object": character.pronouns.get("object", ""), "possessive": character.pronouns.get("possessive", ""), "possessive_pronoun": character.pronouns.get("possessive_pronoun", ""), "reflexive": character.pronouns.get("reflexive", "")}), Vector2(60, 40))
	if cur == "custom":
		custom.add_theme_stylebox_override("normal", UiKit._box(Color(0.22, 0.15, 0.12, 1), Color(1, 0.9, 0.65), 2))
	f.add_child(custom)
	if cur == "custom":
		for k in ["subject", "object", "possessive", "possessive_pronoun", "reflexive"]:
			var r := HBoxContainer.new()
			var l := UiKit.label(k.replace("_", " "))
			l.custom_minimum_size = Vector2(120, 0)
			r.add_child(l)
			var e := LineEdit.new()
			e.max_length = 16
			e.custom_minimum_size = Vector2(160, 40)
			e.text = String(character.pronouns.get(k, ""))
			e.text_changed.connect(func(t):
				character.pronouns[k] = t
				dirty = true
				_validate())
			r.add_child(e)
			options_box.add_child(r)
	_section("Voice (placeholder, plays nothing yet)")
	var vf := _flow()
	for v in HeroLayers.opts().get("voices", []):
		var vid := String(v.id)
		var b := UiKit.button(String(v.label), func():
			_push_undo()
			character.voice = vid
			_show_tab("Identity"), Vector2(70, 40))
		b.tooltip_text = String(v.get("note", ""))
		if vid == character.voice:
			b.add_theme_stylebox_override("normal", UiKit._box(Color(0.22, 0.15, 0.12, 1), Color(1, 0.9, 0.65), 2))
		vf.add_child(b)

func _build_origin() -> void:
	_section("Origin — starting deck, kit and outfit (not a class)", "origin")
	for oid in GameData.origins.keys():
		var o: Dictionary = GameData.origins[oid]
		var counts := {}
		for c in o.get("deck", []):
			counts[c] = int(counts.get(c, 0)) + 1
		var parts: Array = []
		for c in counts.keys():
			parts.append("%dx %s" % [counts[c], GameData.cards.get(c, {}).get("name", c)])
		var mods: Dictionary = o.get("modifiers", {})
		var lean := []
		for k in mods.keys():
			if k != "max_hp":
				lean.append("%s %+d%%" % [k.replace("_", " "), int(round(float(mods[k]) * 100))])
		var b := Button.new()
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(350, 64)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD
		b.text = "%s  ·  %s lean  ·  HP %d  %s\n%s\nDeck: %s" % [o.name, o.get("lean", ""), int(o.get("stats", {}).get("max_hp", 100)), ("· " + ", ".join(lean)) if lean.size() > 0 else "", o.get("blurb", ""), ", ".join(parts)]
		b.add_theme_font_size_override("font_size", int(8 * Settings.text_scale))
		if oid == character.origin:
			b.add_theme_stylebox_override("normal", UiKit._box(Color(0.22, 0.15, 0.12, 1), Color(1, 0.9, 0.65), 2))
		b.pressed.connect(func():
			_push_undo()
			character.set_origin(oid, true)
			_refresh_preview()
			_show_tab("Origin"))
		options_box.add_child(b)
	options_box.add_child(UiKit.label("After creation you can add or remove any owned card (deck 1-100).", 8, Color(0.75, 0.75, 0.8)))

func _build_difficulty() -> void:
	var expl := UiKit.label("Worlds have their own tier (Settled / Wild / Riven), set when they are made. This only changes how hard the world is on this character. Loot always follows the world's tier.", 9, Color(0.85, 0.85, 0.9))
	expl.autowrap_mode = TextServer.AUTOWRAP_WORD
	expl.custom_minimum_size = Vector2(350, 0)
	options_box.add_child(expl)
	for did in GameData.difficulties.keys():
		var d: Dictionary = GameData.difficulties[did]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(350, 52)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD
		b.text = "%s  ·  damage taken x%.2f · mercy %.2fs · start Charge %d\n%s" % [d.get("label", did), float(d.get("incoming_damage", 1)), float(d.get("mercy_time", 0.5)), int(d.get("charge_start", 3)), d.get("blurb", "")]
		b.add_theme_font_size_override("font_size", int(8 * Settings.text_scale))
		if did == character.difficulty:
			b.add_theme_stylebox_override("normal", UiKit._box(Color(0.22, 0.15, 0.12, 1), Color(1, 0.9, 0.65), 2))
		b.pressed.connect(func():
			_push_undo()
			character.difficulty = did
			_show_tab("Difficulty"))
		options_box.add_child(b)
	var ks := CheckBox.new()
	ks.text = "Assist: Keepsake (keep everything on death)"
	ks.button_pressed = Settings.assist_keepsake
	ks.custom_minimum_size = Vector2(0, 40)   # 40 px touch target
	ks.toggled.connect(func(on): Settings.assist_keepsake = on)
	options_box.add_child(ks)

# ------------------------------------------------------------------ edits
func _set_slot(slot: String, vid: String) -> void:
	_push_undo()
	character.appearance[slot] = vid
	_refresh_preview()
	var sv := scroll.scroll_vertical
	_show_tab(tab)
	await get_tree().process_frame
	scroll.scroll_vertical = sv

func _set_palette(group: String, sid: String) -> void:
	_push_undo()
	character.appearance.palette[group] = sid
	_refresh_preview()
	var sv := scroll.scroll_vertical
	_show_tab(tab)
	await get_tree().process_frame
	scroll.scroll_vertical = sv

func _set_pronouns(p: Dictionary) -> void:
	_push_undo()
	character.pronouns = {"id": p.id, "subject": p.get("subject", ""), "object": p.get("object", ""), "possessive": p.get("possessive", ""), "possessive_pronoun": p.get("possessive_pronoun", ""), "reflexive": p.get("reflexive", "")}
	_show_tab("Identity")
	_validate()

const RANDOM_NAMES := ["Ash", "Wren", "Corvin", "Tamsin", "Ember", "Rook", "Sable", "Idris", "Mara", "Fen", "Kestrel", "Juno"]

func randomize_all(full := false) -> void:
	_push_undo()
	if name_edit and name_edit.text.strip_edges().length() < 2:   # phones: a name without the keyboard
		name_edit.text = String(RANDOM_NAMES[randi() % RANDOM_NAMES.size()])
		character.char_name = name_edit.text
		_validate()
	if not locks.get("origin", false):
		var keys: Array = GameData.origins.keys()
		character.set_origin(keys[randi() % keys.size()], true)
	for slot in APPEARANCE_SLOTS:
		if not locks.get(slot, false):
			var vs := HeroLayers.variants(slot)
			character.appearance[slot] = vs[randi() % vs.size()]
	for group in CharacterData.PALETTES:
		if not locks.get("pal:" + group, false):
			var keys: Array = HeroLayers.swatches(group).keys()
			if keys.size() > 0:
				character.appearance.palette[group] = keys[randi() % keys.size()]
	if full:
		var voices: Array = HeroLayers.opts().get("voices", [])
		character.voice = String(voices[randi() % voices.size()].id)
		var diffs: Array = GameData.difficulties.keys()
		character.difficulty = diffs[randi() % diffs.size()]
	_refresh_preview()
	_show_tab(tab)

func _push_undo() -> void:
	undo_stack.append(character.to_dict())
	if undo_stack.size() > 30:
		undo_stack.pop_front()
	dirty = true
	_update_undo()

func _undo() -> void:
	if undo_stack.is_empty():
		return
	var keep_id := character.id
	character = CharacterData.from_dict(undo_stack.pop_back())
	character.id = keep_id
	name_edit.text = character.char_name
	_refresh_preview()
	_show_tab(tab)
	_update_undo()
	_validate()

func _update_undo() -> void:
	if undo_btn:
		undo_btn.disabled = undo_stack.is_empty()

func _refresh_preview() -> void:
	if preview and preview.doll:
		preview.doll.apply(character.appearance)

func validation_error() -> String:
	var e := CharacterData.name_error(character.char_name)
	if e != "":
		return e
	if Saves.is_name_taken(character.char_name, character.id):
		return "Name already used"
	if String(character.pronouns.get("id", "")) == "custom":
		for k in ["subject", "object", "possessive", "possessive_pronoun", "reflexive"]:
			if String(character.pronouns.get(k, "")).strip_edges() == "":
				return "Fill in every custom pronoun"
	return Deck.validate(character.deck)

func _validate() -> void:
	var e := validation_error()
	name_error.text = e
	if confirm_btn:
		confirm_btn.disabled = e != ""

func _confirm() -> void:
	if validation_error() != "":
		return
	Saves.save_character(character)
	Session.character = character
	Session.set_meta("select_id", character.id)
	Session.set_meta("edit_character", false)
	get_tree().change_scene_to_file("res://scenes/frontend.tscn")

func _back() -> void:
	if dirty:
		discard_dialog.popup_centered()
	else:
		_leave()

func _leave() -> void:
	Session.set_meta("edit_character", false)
	get_tree().change_scene_to_file("res://scenes/frontend.tscn")
