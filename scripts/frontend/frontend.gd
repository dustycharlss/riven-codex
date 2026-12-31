## Boot flow (spec §1): Title -> Character Select (New -> Creator, Load/Delete/Rename) -> World Select
## (pick a saved world or create one with its fixed tier) -> Play (scenes/main.tscn).
## main.tscn stays the direct test boot (smoke test, --skip-menu shots).
## Shots: godot --path . -- --shot=title|select|worlds --out=docs/shots/x.png
extends Control

var page: Control
var args: Dictionary = {}
var characters: Array[CharacterData] = []
var selected: CharacterData
var settings: WorldSettings
var steppers: Dictionary = {}       # key -> [minus, plus] step buttons (World Creation)
var step_labels: Dictionary = {}
var locked_keys: Dictionary = {}    # settings shown but not changeable (both arrows + label greyed)
var tab_buttons: Dictionary = {}
var world_box: Control
var tune_box: Control
var tune_p1: Control
var tune_p2: Control
var tune_page := 1
var tune_page_btns: Dictionary = {}
var new_world_label: Label
var create_tab := "world"
var embedded := false   # tests build pages inside the game scene: no music, no boot flow

var value_labels: Dictionary = {}
var preview_rect: TextureRect
var danger_label: Label
var select_doll: PaperDoll

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.make_theme()
	args = UiKit.user_args()
	if embedded:
		return
	HD.root_ui(self)   # batch 9 HD
	Sfx.set_weather_bed(0.0)
	var shot := String(args.get("shot", ""))
	if shot == "":   # screenshot runs stay silent: a real audio driver could still hold the loop's playback at quit
		Sfx.set_ambience("menu_loop")   # Beans: the -24 LUFS menu_loop is the default (menu_loop_m18 is the alternate)
	if shot == "select" or shot == "worlds" or shot == "danger_preview":
		_seed_demo_characters()
	if Session.has_meta("select_id"):
		_show_select()
	else:
		match shot:
			"select": _show_select()
			"worlds", "danger_preview":
				_show_select()
				_show_worlds()
				if shot == "danger_preview" and settings:
					settings.tier = 2 as WorldSettings.Tier
					settings.raid_frequency = 1.6
					settings.enemy_spawn_rate = 1.5
					settings.cinderblight = 2
					settings.mark_custom_if_needed()
					if selected:
						selected.difficulty = "relentless"
					_refresh_world()
			_: _show_title()
	if shot != "":
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		UiKit.save_shot(get_viewport(), String(args.get("out", "docs/shots/%s.png" % shot)))
		Sfx.clean_quit()   # stop the menu loop + drain first (no "resources still in use")

func _draw() -> void:
	UiKit.draw_backdrop(self, size)

func _new_page(title: String) -> void:
	if page:
		page.queue_free()
	page = Control.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(page)
	var t := UiKit.label(title, 16, Color("#ffd9a0"))
	t.position = Vector2(16, 8)
	page.add_child(t)
	steppers.clear()
	step_labels.clear()
	tab_buttons.clear()
	tune_page_btns.clear()
	world_box = null
	tune_box = null
	tune_p1 = null
	tune_p2 = null
	new_world_label = null
	tune_page = 1
	value_labels.clear()
	danger_label = null

func _place(c: Control, pos: Vector2) -> Control:
	c.position = pos
	page.add_child(c)
	return c

# ------------------------------------------------------------- title
## Title version line from project settings (one source of truth for bug reports).
static func version_text() -> String:
	return "v%s · Godot %d.%d" % [String(ProjectSettings.get_setting("application/config/version", "?")), Engine.get_version_info().major, Engine.get_version_info().minor]

func _show_title() -> void:
	_new_page("")
	var psize := Vector2(320, 240)
	var panel := UiKit.framed_panel(psize, "RIVEN CODEX", Callable(), false)
	var target := UiKit.center_pos(self, psize, 24.0)
	panel.position = target
	page.add_child(panel)
	UiKit.animate_open(panel, target)

	var sub := UiKit.label("OPEN-WORLD SPELL DECK ADVENTURE", 9, Settings.ui_accent_color())
	sub.position = Vector2(16, 30)
	sub.size = Vector2(psize.x - 32, 16)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(sub)

	var ver := UiKit.label(version_text(), 8, UiSkin.CREAM_S)
	ver.position = Vector2(16, 48)
	ver.size = Vector2(psize.x - 32, 14)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(ver)

	var vb := VBoxContainer.new()
	vb.position = Vector2(44, 78)
	vb.size = Vector2(psize.x - 88, 132)
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var play := UiKit.kit_button("PLAY", _show_select, Vector2(psize.x - 88, UiKit.MIN_TOUCH_H), false, "resume")
	vb.add_child(play)
	var quit := UiKit.kit_button("QUIT", func(): get_tree().quit(), Vector2(psize.x - 88, UiKit.MIN_TOUCH_H), false, "quit")
	vb.add_child(quit)
	UiKit.wire_focus_chain([play, quit], false, true)
	play.grab_focus.call_deferred()

# ------------------------------------------------------------- character select
func _show_select() -> void:
	_new_page("Choose a character")
	characters = Saves.list_characters()
	var want := String(Session.get_meta("select_id", ""))
	Session.remove_meta("select_id")
	selected = null
	for c in characters:
		if c.id == want:
			selected = c
	if selected == null and characters.size() > 0:
		selected = characters[0]
	if not Saves.recovered.is_empty():   # a save was unreadable and came back from its last good copy
		_place(UiKit.label("Recovered %d save(s) from backup." % Saves.recovered.size(), 8, Color("#ffd9a0")), Vector2(330, 22))
		Saves.recovered.clear()
	var list_panel := Panel.new()
	list_panel.size = Vector2(300, 272)
	_place(list_panel, Vector2(16, 40))
	var sc := ScrollContainer.new()
	sc.size = Vector2(292, 264)
	sc.position = Vector2(4, 4)
	list_panel.add_child(sc)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(280, 0)
	sc.add_child(vb)
	if characters.is_empty():
		vb.add_child(UiKit.label("No characters yet. Make one!", 10, Color(0.8, 0.8, 0.85)))
	for c in characters:
		var o: Dictionary = GameData.origins.get(c.origin, {})
		var b := UiKit.button("%s\n%s · %s · %d cards" % [c.char_name, o.get("name", c.origin), GameData.difficulties.get(c.difficulty, {}).get("label", c.difficulty), c.deck.size()], func():
			selected = c
			_show_select_keep(), Vector2(280, 44))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if c == selected:
			b.add_theme_stylebox_override("normal", UiKit._box(Color(0.22, 0.15, 0.12, 1), Color(1, 0.9, 0.65), 2))
		vb.add_child(b)
	# preview of the selected character
	var pv := Panel.new()
	pv.size = Vector2(300, 200)
	_place(pv, Vector2(324, 40))
	if selected:
		select_doll = PaperDoll.new()
		select_doll.position = Vector2(80, 180)
		select_doll.scale = Vector2(3, 3)
		pv.add_child(select_doll)
		select_doll.apply(selected.appearance)
		var info := UiKit.label("%s  (%s)\nOrigin: %s\nDifficulty: %s\nHP %d · deck %d · worlds %d" % [selected.char_name, selected.pronouns.get("subject", "they") + "/" + selected.pronouns.get("object", "them"), GameData.origins.get(selected.origin, {}).get("name", selected.origin), GameData.difficulties.get(selected.difficulty, {}).get("label", ""), selected.max_hp(), selected.deck.size(), selected.worlds_visited.size()], 9)
		info.position = Vector2(150, 30)
		pv.add_child(info)
	var bar := HBoxContainer.new()
	_place(bar, Vector2(324, 250))
	bar.add_child(UiKit.button("New", _new_character, Vector2(64, 40)))
	var ren := UiKit.button("Rename", _rename, Vector2(70, 40))
	ren.disabled = selected == null
	bar.add_child(ren)
	var del := UiKit.button("Delete", _delete, Vector2(64, 40))
	del.disabled = selected == null
	bar.add_child(del)
	var play := UiKit.button("Play  >", _show_worlds, Vector2(80, 40))
	play.disabled = selected == null
	_place(play, Vector2(544, 314))
	_place(UiKit.button("< Title", _show_title, Vector2(80, 40)), Vector2(16, 316))

func _show_select_keep() -> void:
	if selected:
		Session.set_meta("select_id", selected.id)
	_show_select()

func _new_character() -> void:
	Session.set_meta("edit_character", false)
	get_tree().change_scene_to_file("res://scenes/menus/character_creator.tscn")

func _delete() -> void:
	if selected == null:
		return
	var d := ConfirmationDialog.new()
	d.dialog_text = "Delete %s? This can't be undone." % selected.char_name
	d.confirmed.connect(func():
		Saves.delete_character(selected.id)
		_show_select())
	add_child(d)
	d.popup_centered()

func _rename() -> void:
	if selected == null:
		return
	var d := ConfirmationDialog.new()
	d.title = "Rename"
	var e := LineEdit.new()
	e.text = selected.char_name
	e.max_length = 20
	d.add_child(e)
	d.confirmed.connect(func():
		var err := CharacterData.name_error(e.text)
		if err == "" and not Saves.is_name_taken(e.text, selected.id):
			selected.char_name = e.text
			Saves.save_character(selected)
		_show_select_keep())
	add_child(d)
	d.popup_centered(Vector2i(240, 80))

# ------------------------------------------------------------- world select / create
const SLIDERS := [
	["Ore abundance", "ore_abundance", 0.0, 3.0, 0.1], ["Biome size", "biome_size", 0.5, 2.0, 0.05],
	["  Ashwood", "biome_density_ashwood", 0, 3, 1], ["  Cutstone", "biome_density_cutstone", 0, 3, 1], ["  Frost", "biome_density_frost", 0, 3, 1],
	["Cave density", "cave_density", 0.0, 2.0, 0.05], ["Structures", "structure_density", 0.0, 2.0, 0.05],
	["Trader camps", "trader_count", 0, 6, 1], ["Enemy spawns", "enemy_spawn_rate", 0.0, 3.0, 0.1],
	["House raids (0 = off)", "raid_frequency", 0.0, 3.0, 0.1],
]
## Second Tuning page: keeps the first page at two columns of five 40 px sliders with no spill.
const TUNE_EXTRA := [
	["  Pale Fen", "biome_density_palefen", 0, 3, 1],
]

static func all_sliders() -> Array:
	return SLIDERS + TUNE_EXTRA

func _show_worlds() -> void:
	if selected == null and not characters.is_empty():
		selected = characters[0]
	_new_page("Choose a world for %s" % (selected.char_name if selected else "?"))
	if settings == null:
		settings = WorldSettings.make(4242 if args.has("shot") else randi() % 1000000)
		settings.world_name = "World %d" % settings.seed_value
	# saved worlds
	var saved := Panel.new()
	saved.size = Vector2(190, 272)
	_place(saved, Vector2(16, 40))
	var vb := VBoxContainer.new()
	vb.position = Vector2(6, 6)
	saved.add_child(vb)
	vb.add_child(UiKit.label("Saved worlds", 10, Color("#ffd9a0")))
	var worlds := Saves.list_worlds()
	if worlds.is_empty():
		vb.add_child(UiKit.label("None yet", 9, Color(0.7, 0.7, 0.75)))
	for w in worlds.slice(0, 5):
		var st: Dictionary = w.settings
		var b := UiKit.button("%s\n%s · %s" % [st.get("world_name", "?"), st.get("size_preset", ""), WorldSettings.TIER_NAMES[int(st.get("tier", 0))]], func(): _play_saved(w.data), Vector2(176, 40))
		b.add_theme_font_size_override("font_size", 8)
		vb.add_child(b)
	# create panel: two tabs (World / Tuning) so every target is a 40 px step button and nothing scrolls at 640x360
	var cp := Panel.new()
	cp.size = Vector2(410, 272)
	_place(cp, Vector2(214, 40))
	var x := 222.0
	world_box = Control.new()
	tune_box = Control.new()
	for t in [["World", "world", x], ["Tuning", "tuning", x + 96]]:
		var tab_id: String = t[1]
		var tb := UiKit.button(t[0], func(): _set_create_tab(tab_id), Vector2(90, 40))
		tb.toggle_mode = true
		tab_buttons[tab_id] = tb
		_place(tb, Vector2(t[2], 44))
	new_world_label = UiKit.label("New world", 10, Color("#ffd9a0"))
	_place(new_world_label, Vector2(x + 200, 56))
	for box in [world_box, tune_box]:
		box.set_anchors_preset(Control.PRESET_FULL_RECT)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.add_child(box)
	tune_p1 = Control.new()
	tune_p2 = Control.new()
	for pb in [tune_p1, tune_p2]:
		pb.set_anchors_preset(Control.PRESET_FULL_RECT)
		pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tune_box.add_child(pb)
	# World tab: name / seed / dice / preview, then Size / Preset / Tier steppers beside the map preview
	_put(world_box, UiKit.label("World name", 8, Color(0.75, 0.75, 0.8)), Vector2(x, 88))
	_put(world_box, UiKit.label("Seed", 8, Color(0.75, 0.75, 0.8)), Vector2(x + 156, 88))
	var ne := LineEdit.new()
	ne.text = settings.world_name
	ne.custom_minimum_size = Vector2(150, 40)
	ne.text_changed.connect(func(t): settings.world_name = t)
	_put(world_box, ne, Vector2(x, 100))
	var se := LineEdit.new()
	se.text = str(settings.seed_value)
	se.custom_minimum_size = Vector2(90, 40)
	se.text_changed.connect(func(t): settings.seed_value = int(t) if t.is_valid_int() else t.hash() & 0x7fffffff)
	_put(world_box, se, Vector2(x + 156, 100))
	_put(world_box, UiKit.button("Dice", func():
		settings.seed_value = randi() % 1000000
		se.text = str(settings.seed_value)
		_preview(), Vector2(56, 40)), Vector2(x + 252, 100))
	_put(world_box, UiKit.button("Preview", _preview, Vector2(84, 40)), Vector2(x + 314, 100))
	var y := 146.0
	for row in [["Size", "size"], ["Preset", "preset"], ["Tier (frozen)", "tier"]]:
		var k: String = row[1]
		_stepper(world_box, row[0], k, Vector2(x, y), 120, func(d): _step_world(k, d))
		y += 42.0
	_stepper(world_box, "Hollow Wake", "hollow_wake", Vector2(x, y), 40, func(d): _step_world("hollow_wake", d))
	_stepper(world_box, "Cinderblight", "cinderblight", Vector2(x + 198, y), 40, func(d): _step_world("cinderblight", d))
	if step_labels.has("tier"):
		(step_labels["tier"] as Label).tooltip_text = "Tier is world-side: enemy HP/damage, spawns, loot. Parry windows follow character difficulty only."
	if step_labels.has("hollow_wake"):
		(step_labels["hollow_wake"] as Label).tooltip_text = "A rare night: The Hollow Wake. Default On, including for older saves."
	if step_labels.has("cinderblight"):
		(step_labels["cinderblight"] as Label).tooltip_text = "A blighted crater, default Off. Density Off, Low, Normal, or High."
	danger_label = UiKit.label("", 8, Color8(200, 188, 160))
	danger_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	danger_label.custom_minimum_size = Vector2(348, 36)
	danger_label.size = Vector2(348, 36)
	_place(danger_label, Vector2(144, 318))
	preview_rect = TextureRect.new()
	preview_rect.custom_minimum_size = Vector2(112, 128)
	preview_rect.size = Vector2(112, 128)
	preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_put(world_box, preview_rect, Vector2(x + 288, 146))
	# Tuning tab page 1: the ten world sliders as step buttons, two columns of five
	for i in SLIDERS.size():
		var sd: Array = SLIDERS[i]
		var key: String = sd[1]
		_stepper(tune_p1, String(sd[0]).strip_edges() + (" biome" if key.begins_with("biome_density") else ""), key, Vector2(x + (i / 5) * 198, 92 + (i % 5) * 44), 40, func(d): _step_slider(key, d))
	# Page 2: Pale Fen density (same 40 px row, first column). Page 1/2 buttons sit to the right of the tabs.
	var px := 416.0
	for pair in [[1, "1"], [2, "2"]]:
		var pid: int = pair[0]
		var tb := UiKit.button(String(pair[1]), func(): _set_tune_page(pid), Vector2(40, 40))
		tb.toggle_mode = true
		tb.tooltip_text = "Tuning page %d" % pid
		tune_page_btns[pid] = tb
		_put(tune_box, tb, Vector2(px, 44))
		px += 44.0
	for i in TUNE_EXTRA.size():
		var sd2: Array = TUNE_EXTRA[i]
		var key2: String = sd2[1]
		_stepper(tune_p2, String(sd2[0]).strip_edges() + (" biome" if key2.begins_with("biome_density") else ""), key2, Vector2(x + (i / 5) * 198, 92 + (i % 5) * 44), 40, func(d): _step_slider(key2, d))
	if step_labels.has("biome_density_palefen"):
		(step_labels["biome_density_palefen"] as Label).tooltip_text = "Width of the Pale Fen reach. None still places the Stillvault."
	_place(UiKit.button("< Characters", _show_select_keep, Vector2(120, 40)), Vector2(16, 316))
	_place(UiKit.button("Create & Play", _play_new, Vector2(120, 40)), Vector2(504, 316))
	_set_create_tab(String(args.get("tab", create_tab)))
	_refresh_world()
	_preview()

## Squid's step buttons (assets/ui/step_{left,right}_40x40_{normal,pressed,disabled}.png): pressed (darker, 1 px lower)
## and disabled (plum-grey) are already in the art, so nothing is modulated on top.
static func step_texture(right: bool, state: String) -> Texture2D:
	return HD.tex("res://assets/ui/step_%s_40x40_%s.png" % ["right" if right else "left", state])

## A 40x40 TextureButton stepper (KEEP_CENTERED, hover = normal) with the menus' 2 px focus ring.
func _step_button(right: bool, key: String, cb: Callable) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = step_texture(right, "normal")
	b.texture_hover = b.texture_normal
	b.texture_pressed = step_texture(right, "pressed")
	b.texture_disabled = step_texture(right, "disabled")
	b.stretch_mode = TextureButton.STRETCH_KEEP_CENTERED
	b.ignore_texture_size = false
	b.custom_minimum_size = Vector2(40, 40)
	b.focus_mode = Control.FOCUS_ALL
	b.name = "step_%s_%s" % [key, "plus" if right else "minus"]
	b.tooltip_text = "More" if right else "Less"
	b.pressed.connect(func(): Sfx.play("ui_click"))
	b.pressed.connect(func(): cb.call(1 if right else -1))
	var ring := Panel.new()   # the same 2 px light focus ring as every themed button
	ring.add_theme_stylebox_override("panel", UiKit._box(Color(0, 0, 0, 0), Color(0.95, 0.95, 1.0, 1), 2))
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.visible = false
	ring.name = "FocusRing"
	b.add_child(ring)
	b.focus_entered.connect(func(): ring.visible = true)
	b.focus_exited.connect(func(): ring.visible = false)
	return b

func _put(box: Control, c: Control, pos: Vector2) -> Control:
	c.position = pos
	box.add_child(c)
	return c

## One "label  [<] value [>]" row; the buttons are 40x40 touch targets.
## One row of Squid's mock: dark plum row, label left, then ◀ [value box] ▶ (40x40 step buttons).
func _stepper(box: Control, text: String, key: String, pos: Vector2, value_w: float, cb: Callable) -> void:
	var row := Panel.new()
	row.add_theme_stylebox_override("panel", UiKit._box(Color("#1d1622"), Color("#2e2433"), 1))
	row.position = pos + Vector2(-2, -1)
	row.size = Vector2(158 + value_w, 42)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var lab := UiKit.label(text, 8)
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab.custom_minimum_size = Vector2(66, 0)
	lab.size = Vector2(66, 40)
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_put(box, lab, pos + Vector2(2, 0))
	var minus := _step_button(false, key, cb)
	_put(box, minus, pos + Vector2(70, 0))
	var vbox := Panel.new()
	vbox.add_theme_stylebox_override("panel", UiKit._box(Color("#0e0a12"), Color("#3a2e40"), 1))
	vbox.position = pos + Vector2(111, 1)
	vbox.size = Vector2(value_w + 2, 38)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(vbox)
	var v := UiKit.label("", 9)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.custom_minimum_size = Vector2(value_w, 40)
	v.size = Vector2(value_w, 40)
	v.clip_text = true
	value_labels[key] = v
	_put(box, v, pos + Vector2(112, 0))
	var plus := _step_button(true, key, cb)
	_put(box, plus, pos + Vector2(114 + value_w, 0))
	steppers[key] = [minus, plus]
	step_labels[key] = lab

## A locked setting greys out both arrows and its label (Squid's mock); unlocking re-applies the min / max rule.
func set_stepper_locked(key: String, on: bool) -> void:
	if on:
		locked_keys[key] = true
	else:
		locked_keys.erase(key)
	_refresh_world()

## Disable the side that cannot move: at the min the left, at the max the right; locked = both. Cycling rows
## (Size / Preset / Tier) wrap, so only a lock disables them.
func _apply_step_limits() -> void:
	for key in steppers.keys():
		var lock := locked_keys.has(key)
		var at_min := false
		var at_max := false
		if key == "hollow_wake":
			at_min = not settings.hollow_wake
			at_max = settings.hollow_wake
		if key == "cinderblight":
			at_min = settings.cinderblight <= 0
			at_max = settings.cinderblight >= 3
		for sd: Array in all_sliders():
			if sd[1] == key:
				var v := float(settings.get(key))
				at_min = v <= float(sd[2]) + 0.0001
				at_max = v >= float(sd[3]) - 0.0001
		(steppers[key][0] as BaseButton).disabled = lock or at_min
		(steppers[key][1] as BaseButton).disabled = lock or at_max
		if step_labels.has(key):
			(step_labels[key] as Label).modulate = Color(1, 1, 1, 0.45) if lock else Color.WHITE
			(value_labels[key] as Label).modulate = Color(1, 1, 1, 0.45) if lock else Color.WHITE

func _set_create_tab(tab: String) -> void:
	create_tab = "tuning" if tab == "tuning" else "world"
	if world_box:
		world_box.visible = create_tab == "world"
		tune_box.visible = create_tab == "tuning"
	if new_world_label:
		new_world_label.visible = create_tab == "world"
	if create_tab == "tuning":
		_set_tune_page(1)
	for k in tab_buttons.keys():
		(tab_buttons[k] as Button).set_pressed_no_signal(k == create_tab)

func _set_tune_page(n: int) -> void:
	tune_page = 2 if n == 2 else 1
	if tune_p1:
		tune_p1.visible = tune_page == 1
		tune_p2.visible = tune_page == 2
	for k in tune_page_btns.keys():
		(tune_page_btns[k] as Button).set_pressed_no_signal(int(k) == tune_page)

## One step of a tuning value (clamped to its range, snapped to its step).
func _step_slider(key: String, d: int) -> void:
	if locked_keys.has(key):
		return
	for sd: Array in all_sliders():
		if sd[1] == key:
			var v := clampf(snappedf(float(settings.get(key)) + d * float(sd[4]), float(sd[4])), float(sd[2]), float(sd[3]))
			settings.set(key, int(v) if slider_is_int(key) else v)
	settings.mark_custom_if_needed()
	_refresh_world()

static func slider_is_int(key: String) -> bool:
	return key == "trader_count" or key.begins_with("biome_density")

static func slider_text(key: String, v: float) -> String:
	if key.begins_with("biome_density"):
		return WorldGen.DENSITY_NAMES[int(v)]
	if key == "raid_frequency" and v <= 0.0:
		return "Off"
	if key == "trader_count":
		return str(int(v))
	return ("%.2f" % v) if key in ["biome_size", "cave_density", "structure_density"] else ("%.1f" % v)

func _step_world(key: String, d: int) -> void:
	if locked_keys.has(key):
		return
	match key:
		"size":
			var keys: Array = WorldSettings.SIZE_PRESETS.keys()
			settings.apply_size(keys[posmod(keys.find(settings.size_preset) + d, keys.size())])
		"preset":
			var keys: Array = WorldSettings.CONTENT_PRESETS.keys()
			settings.apply_content(keys[posmod(keys.find(settings.content_preset) + d, keys.size())])
		"tier":
			settings.tier = posmod(settings.tier + d, 3) as WorldSettings.Tier
		"hollow_wake":
			if d > 0:
				settings.hollow_wake = true
			elif d < 0:
				settings.hollow_wake = false
		"cinderblight":
			settings.cinderblight = clampi(settings.cinderblight + d, 0, 3)
			settings.mark_custom_if_needed()
	_refresh_world()

func _refresh_world() -> void:
	value_labels["size"].text = "%s %dx%d" % [settings.size_preset, settings.width, settings.height]
	value_labels["preset"].text = settings.content_preset
	value_labels["tier"].text = WorldSettings.TIER_NAMES[settings.tier]
	if value_labels.has("hollow_wake"):
		value_labels["hollow_wake"].text = "On" if settings.hollow_wake else "Off"
	if value_labels.has("cinderblight"):
		value_labels["cinderblight"].text = ["Off", "Low", "Normal", "High"][clampi(settings.cinderblight, 0, 3)]
	if danger_label:
		var diff := "standard"
		if selected:
			diff = selected.difficulty
		danger_label.text = FeltDanger.line(settings, diff)
	for sd: Array in all_sliders():
		if value_labels.has(sd[1]):
			value_labels[sd[1]].text = slider_text(sd[1], float(settings.get(sd[1])))
	_apply_step_limits()

func _preview() -> void:
	var g := WorldGen.new()
	g.generate_with(settings)
	var step := 4
	var img := Image.create(g.width / step, g.height / step, false, Image.FORMAT_RGBA8)
	for yy in img.get_height():
		for xx in img.get_width():
			var id := g.get_t(xx * step, yy * step)
			var c := Color(0.12, 0.09, 0.16) if yy * step < g.surface[xx * step] else Color(0.06, 0.05, 0.07)
			if id != WorldGen.AIR:
				c = Color(String(GameData.block(id).get("color", "#ff00ff")))
			img.set_pixel(xx, yy, c)
	for s in g.structures:
		var col := Color("#ffd27a") if s.type == "trader_camp" else (Color("#ff6a3a") if s.type == "nave" else (Color("#9fd6ff") if s.type == "house" else Color(0, 0, 0, 0)))
		if col.a > 0:
			var p: Vector2i = s.cell / step
			img.fill_rect(Rect2i(p.x - 1, p.y - 3, 3, 3), col)
	preview_rect.texture = ImageTexture.create_from_image(img)

func _play_new() -> void:
	if settings.world_name.strip_edges() == "":
		settings.world_name = "World %d" % settings.seed_value
	Session.character = selected
	Session.world_settings = settings
	Session.world_save = {}
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _play_saved(d: Dictionary) -> void:
	Session.character = selected
	Session.world_settings = null
	Session.world_save = d
	get_tree().change_scene_to_file("res://scenes/main.tscn")

## For screenshots only: make sure a couple of characters exist.
func _seed_demo_characters() -> void:
	if Saves.list_characters().size() >= 2:
		return
	var a := CharacterData.from_origin("emberborn", "Ash Vale")
	a.appearance.hair = "long_wave"
	a.appearance.palette.hair = "copper"
	Saves.save_character(a)
	var b := CharacterData.from_origin("pale_warden", "Mira Glass")
	b.difficulty = "hard"
	b.appearance.hair = "braid"
	b.appearance.palette.hair = "silver"
	b.appearance.palette.skin = "umber"
	Saves.save_character(b)
	var c := CharacterData.from_origin("oathbound", "Tor Kessel")
	c.appearance.body = "tall"
	c.appearance.facial_hair = "full_beard"
	c.pronouns = {"id": "he", "subject": "he", "object": "him", "possessive": "his", "possessive_pronoun": "his", "reflexive": "himself"}
	Saves.save_character(c)
