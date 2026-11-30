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
var sliders: Dictionary = {}
var value_labels: Dictionary = {}
var preview_rect: TextureRect
var select_doll: PaperDoll

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.make_theme()
	args = UiKit.user_args()
	Sfx.set_weather_bed(0.0)
	var shot := String(args.get("shot", ""))
	if shot == "":   # screenshot runs stay silent: a real audio driver could still hold the loop's playback at quit
		Sfx.set_ambience("menu_loop")   # Beans: the -24 LUFS menu_loop is the default (menu_loop_m18 is the alternate)
	if shot == "select" or shot == "worlds":
		_seed_demo_characters()
	if Session.has_meta("select_id"):
		_show_select()
	else:
		match shot:
			"select": _show_select()
			"worlds":
				_show_select()
				_show_worlds()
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
	sliders.clear()
	value_labels.clear()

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
	var t := UiKit.label("RIVEN CODEX", 32, Color("#ffcf8a"))
	_place(t, Vector2(200, 90))
	_place(UiKit.label(version_text(), 8, Color(0.7, 0.7, 0.75)), Vector2(262, 136))
	var play := UiKit.button("Play", _show_select, Vector2(160, 40))
	_place(play, Vector2(240, 180))
	var quit := UiKit.button("Quit", func(): get_tree().quit(), Vector2(160, 40))
	_place(quit, Vector2(240, 228))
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
	_place(UiKit.button("< Title", _show_title, Vector2(70, 32)), Vector2(16, 318))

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
	# create panel
	var cp := Panel.new()
	cp.size = Vector2(410, 272)
	_place(cp, Vector2(214, 40))
	var x := 222.0
	_place(UiKit.label("New world", 10, Color("#ffd9a0")), Vector2(x, 44))
	var ne := LineEdit.new()
	ne.text = settings.world_name
	ne.size = Vector2(130, 24)
	ne.text_changed.connect(func(t): settings.world_name = t)
	_place(ne, Vector2(x + 70, 42))
	_place(UiKit.label("Seed", 9), Vector2(x + 210, 46))
	var se := LineEdit.new()
	se.text = str(settings.seed_value)
	se.size = Vector2(80, 24)
	se.text_changed.connect(func(t): settings.seed_value = int(t) if t.is_valid_int() else t.hash() & 0x7fffffff)
	_place(se, Vector2(x + 240, 42))
	_place(UiKit.button("Dice", func():
		settings.seed_value = randi() % 1000000
		se.text = str(settings.seed_value)
		_preview(), Vector2(44, 24)), Vector2(x + 326, 42))
	var y := 72.0
	for row in [["Size", "size"], ["Preset", "preset"], ["Tier (frozen)", "tier"]]:
		_place(UiKit.label(row[0], 9), Vector2(x, y + 4))
		var k: String = row[1]
		_place(UiKit.button("<", func(): _step_world(k, -1), Vector2(24, 22)), Vector2(x + 80, y))
		var v := UiKit.label("", 9)
		value_labels[k] = v
		_place(v, Vector2(x + 110, y + 4))
		_place(UiKit.button(">", func(): _step_world(k, 1), Vector2(24, 22)), Vector2(x + 196, y))
		y += 26.0
	var tier_note := UiKit.label("Tier is world-side: enemy HP/damage, spawns, loot.\nParry windows follow character difficulty only.", 8, Color(0.75, 0.75, 0.8))
	_place(tier_note, Vector2(x, y))
	y += 26.0
	for s in SLIDERS:
		_place(UiKit.label(s[0], 8), Vector2(x, y))
		var sl := HSlider.new()
		sl.min_value = s[2]
		sl.max_value = s[3]
		sl.step = s[4]
		sl.value = settings.get(s[1])
		sl.size = Vector2(80, 12)
		var key: String = s[1]
		var dens := key.begins_with("biome_density")   # per-biome density: None / Low / Normal / High (default Normal)
		var vl := UiKit.label(WorldGen.DENSITY_NAMES[int(sl.value)] if dens else str(snappedf(sl.value, 0.01)), 8)
		sl.value_changed.connect(func(v):
			settings.set(key, int(v) if key == "trader_count" or dens else v)
			vl.text = WorldGen.DENSITY_NAMES[int(v)] if dens else str(snappedf(v, 0.01)))
		_place(sl, Vector2(x + 104, y + 2))
		_place(vl, Vector2(x + 188, y))
		sliders[key] = sl
		y += 14.0
	preview_rect = TextureRect.new()
	preview_rect.size = Vector2(176, 180)
	preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_place(preview_rect, Vector2(x + 222, 72))
	_place(UiKit.button("Preview", _preview, Vector2(70, 28)), Vector2(x + 222, 268))
	_place(UiKit.button("< Characters", _show_select_keep, Vector2(100, 32)), Vector2(16, 318))
	_place(UiKit.button("Create & Play", _play_new, Vector2(120, 32)), Vector2(504, 318))
	_refresh_world()
	_preview()

func _step_world(key: String, d: int) -> void:
	match key:
		"size":
			var keys: Array = WorldSettings.SIZE_PRESETS.keys()
			settings.apply_size(keys[posmod(keys.find(settings.size_preset) + d, keys.size())])
		"preset":
			var keys: Array = WorldSettings.CONTENT_PRESETS.keys()
			settings.apply_content(keys[posmod(keys.find(settings.content_preset) + d, keys.size())])
			for k in sliders.keys():
				sliders[k].value = settings.get(k)
		"tier":
			settings.tier = posmod(settings.tier + d, 3) as WorldSettings.Tier
	_refresh_world()

func _refresh_world() -> void:
	value_labels["size"].text = "%s %dx%d" % [settings.size_preset, settings.width, settings.height]
	value_labels["preset"].text = settings.content_preset
	value_labels["tier"].text = WorldSettings.TIER_NAMES[settings.tier]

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
