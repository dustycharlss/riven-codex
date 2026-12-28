## Pause menu (Esc / Start / the touch MENU button): Resume, Spellbook, Comfort, Travel, Check room, Save.
## Pauses the tree while open. Comfort: Reduce motion, Bloom (default off), Haze (far background, default on), Camera shake (default 0), Screen flash,
## Weather visuals, Touch controls, Low graphics — saved to user://settings.cfg. All targets >= 40 px. No motion, no flash.
class_name PauseMenu
extends Control

var main: Node
var page := ""
var msg := ""
var _box: VBoxContainer
var _msg: Label
var _panel: Panel
var controls: Dictionary = {}   # name -> Control (tests / shots)
const SIZE := Vector2(300, 300)
## Pause > Help (step 6): the keyboard lines the HUD shows top left (hidden while touch controls are up) + touch.
const HELP_LINES := [
	"Keyboard: WASD move · Space jump · J / K light / heavy · L dodge · Shift parry",
	"1-5 spells (press again on the cue) · LMB / F mine · RMB / R place · Q block · E use · C craft · I room · B book · Esc menu",
	"Touch: left thumb = stick (down = crouch, Down + Jump drops through leaves) · right thumb = JUMP, ATK, CAST, USE, HVY, DODGE, PARRY",
	"Tap a card to pick it, CAST plays it · tap a tile in reach to mine or place · top right: LOOK, CRAFT, PACK, MENU",
	"Gear: V / PACK opens the Inventory (Worn, Gear, Pack) · X grapples with the Grapple Vine (touch: tap a far tile) · 6 plays the sixth card · N Waychart (or tap the minimap) · R / USE with the Bevel Mallet shapes a slope · R / USE calls a Mossel or Rimefleck, or mounts a Ridgeback or Softstrider · pause opens the Lodging Board and the Quest Board · R / USE with the Filament Spool lays or snips Giltstrand · hold R / PUT to lay a line · the Trace Frame copies a rectangle · a Haven Beacon sets respawn and wards Cinderblight · Comfort Weather turns rain, snow and storms off",
]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiKit.make_theme()
	visible = false
	_panel = Panel.new()
	_panel.position = (Vector2(640, 360) - SIZE) * 0.5
	_panel.size = SIZE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.06, 0.09, 0.96)
	sb.border_color = Color("#c9a66b")
	sb.set_border_width_all(1)
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)
	var sc := ScrollContainer.new()
	sc.position = Vector2(10, 10)
	sc.size = SIZE - Vector2(20, 44)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(sc)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(SIZE.x - 34, 0)
	sc.add_child(_box)
	_msg = UiKit.label("", 9, Color(0.95, 0.85, 0.7))
	_msg.position = Vector2(10, SIZE.y - 30)
	_msg.size = Vector2(SIZE.x - 20, 24)
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD
	_panel.add_child(_msg)

func is_open() -> bool:
	return visible

func open_menu(p := "main") -> void:
	visible = true
	get_tree().paused = true
	if main and main.player:
		main.player.input_locked = true
	msg = ""
	show_page(p)

func close_menu() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	if main and main.player:
		main.player.input_locked = false

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or (visible and event.is_action_pressed("ui_cancel")):
		if visible:
			if page == "touch":
				show_page("comfort")
			elif page != "main":
				show_page("main")
			else:
				close_menu()
		elif main and main.player and not main.player.input_locked:
			open_menu()
		get_viewport().set_input_as_handled()

func _title(t: String) -> void:
	var l := UiKit.label(t, 12, Color("#f6d8a2"))
	_box.add_child(l)

func _btn(name: String, text: String, cb: Callable) -> Button:
	var b := UiKit.button(text, cb, Vector2(SIZE.x - 40, 40))
	_box.add_child(b)
	controls[name] = b
	return b

func _toggle(name: String, text: String, key: String) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.custom_minimum_size = Vector2(SIZE.x - 40, 40)
	c.button_pressed = bool(Settings.get(key))
	c.toggled.connect(func(on: bool): set_comfort(key, on))
	_box.add_child(c)
	controls[name] = c
	return c

## Low graphics: skips normal maps, bloom and the biome grade (RenderFX "low" tier). Off = auto (full / mobile).
func _low_gfx_toggle() -> CheckButton:
	var c := CheckButton.new()
	c.text = "Low graphics (older phones)"
	c.custom_minimum_size = Vector2(SIZE.x - 40, 40)
	c.button_pressed = Settings.gfx_quality == "low"
	c.toggled.connect(func(on: bool): set_comfort("gfx_quality", "low" if on else "auto"))
	_box.add_child(c)
	controls["low_gfx"] = c
	return c

func _slider(name: String, text: String, key: String) -> HSlider:
	var l := UiKit.label("%s  %d%%" % [text, int(round(float(Settings.get(key)) * 100.0))], 10)
	_box.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = float(Settings.get(key))
	s.custom_minimum_size = Vector2(SIZE.x - 40, 40)
	s.value_changed.connect(func(v: float):
		set_comfort(key, v)
		l.text = "%s  %d%%" % [text, int(round(v * 100.0))])
	_box.add_child(s)
	controls[name] = s
	return s

func show_page(p: String) -> void:
	page = p
	controls.clear()
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	match p:
		"main":
			# the world's seed + tier live here since step 5 (the HUD keeps only the biome name, Squid's layout)
			var seed_t: String = String(main.hud.seed_text) if main and main.get("hud") and main.hud.get("seed_text") != null else ""
			_title("Paused" + ("   ·   seed %s" % seed_t if seed_t != "" else ""))
			_btn("resume", "Resume", close_menu)
			_btn("spellbook", "Spellbook (B)", open_spellbook)
			_btn("inventory", "Inventory (V): gear and pack", func():
				close_menu()
				main.open_inventory())
			_btn("comfort", "Settings & Comfort", func(): show_page("comfort"))
			_btn("travel", "Travel", func(): show_page("travel"))
			_btn("craft", "Craft (C): torches, wood back walls", open_craft)
			_btn("room", "Check room for a trader", check_room)
			_btn("lodging", "Lodging Board: rooms and who lives where", func():
				close_menu()
				if main.get("lodging_ui"):
					main.lodging_ui.open_board())
			_btn("quests", "Quest Board: townsfolk asks and the daily catch", func():
				close_menu()
				if main.get("quest_ui"):
					main.quest_ui.open_board())
			_btn("achievements", "Achievements: what you have done", func():
				close_menu()
				if main.get("codex_ui"):
					main.codex_ui.open_panel("ach"))
			_btn("bestiary", "Bestiary: foes you have met", func():
				close_menu()
				if main.get("codex_ui"):
					main.codex_ui.open_panel("best"))
			_btn("help", "Help: controls", func():
				if main.get("hud") and main.hud.has_method("show_hints"):
					main.hud.show_hints()   # the on-screen lines come back for 20 s too
				show_page("help"))
			_btn("save", "Save (F5)", func():
				main.save_all()
				_set_msg("Saved."))
		"comfort":
			_title("Settings & Comfort")
			var rm := _toggle("reduce_motion", "Reduced Motion / Comfort", "reduce_motion")
			rm.tooltip_text = "Caps camera speed and brightness; turns off shake, flash and bloom."
			_slider("bloom", "Bloom", "bloom")
			_toggle("haze", "Haze (far background)", "haze")
			_slider("camera_shake", "Camera shake", "camera_shake")
			_toggle("screen_flash", "Screen flash", "screen_flash")
			_toggle("weather_enabled", "Weather (rain, snow, storms)", "weather_enabled")
			_toggle("weather_visuals", "Weather visuals", "weather_visuals")
			_toggle("light_flicker", "Flame flicker", "light_flicker")
			_toggle("fall_damage", "Fall damage", "fall_damage")
			_toggle("touch", "Touch controls", "show_touch_controls")
			_btn("touch_page", "Touch layout (size, opacity, hand)", func(): show_page("touch"))
			_low_gfx_toggle()
			_sync_comfort_controls()
			_btn("back", "Back", func(): show_page("main"))
		"help":
			_title("Controls")
			for line: String in HELP_LINES:
				var l := UiKit.label(line, 9, Color(0.85, 0.85, 0.88))
				l.autowrap_mode = TextServer.AUTOWRAP_WORD
				l.custom_minimum_size = Vector2(SIZE.x - 40, 0)
				_box.add_child(l)
			_btn("back", "Back", func(): show_page("main"))
		"touch":
			_title("Touch controls")
			_toggle("touch", "Show touch controls", "show_touch_controls")
			var big := CheckButton.new()
			big.text = "Large buttons (115 %)"
			big.custom_minimum_size = Vector2(SIZE.x - 40, 40)
			big.button_pressed = Settings.touch_scale > 1.07
			big.toggled.connect(func(on: bool): set_comfort("touch_scale", 1.15 if on else 1.0))
			_box.add_child(big)
			controls["touch_large"] = big
			var op := _slider("touch_opacity", "Opacity", "touch_opacity")
			op.min_value = 0.3
			op.max_value = 0.8
			op.value = Settings.touch_opacity
			_toggle("touch_left", "Left-handed (stick right, buttons left)", "touch_left_handed")
			_toggle("touch_dpad", "Small d-pad instead of the stick", "touch_dpad")
			_toggle("touch_aim", "Auto-aim USE at the nearest tile ahead", "touch_auto_aim")
			_toggle("smart_cursor", "Smart cursor (aim digs, place torches)", "smart_cursor")
			_btn("back", "Back", func(): show_page("comfort"))
		"travel":
			_title("Travel")
			_btn("new_seed", "A new world (random seed)", func(): _travel_done(main.travel_new(randi() % 1000000)))
			var here: String = main.world.gen.settings.world_id
			var i := 0
			for w: Dictionary in Saves.list_worlds():
				var st: Dictionary = w.settings
				if String(st.get("world_id", "")) == here:
					continue
				var d: Dictionary = w.data
				_btn("world_%d" % i, "%s  (%s)" % [st.get("world_name", "?"), WorldSettings.TIER_NAMES[int(st.get("tier", 0))]], func(): _travel_done(main.travel_to_saved(d)))
				i += 1
				if i >= 8:
					break
			_btn("back", "Back", func(): show_page("main"))
	_set_msg(msg)

func _set_msg(t: String) -> void:
	msg = t
	_msg.text = t

func _travel_done(why: String) -> void:
	if why != "":
		_set_msg(why)
		return
	close_menu()

## One comfort value: applied right away and saved (tests / shots never write the file — Settings.persist_enabled).
func set_comfort(key: String, v: Variant) -> void:
	Settings.set(key, v)
	if key == "reduce_motion":
		_sync_comfort_controls()
	if main:
		main.apply_comfort()
	if Settings.persist_enabled():
		Settings.save_cfg()

## Bloom, shake, flash and flicker are held off while Reduced Motion / Comfort is on.
func _sync_comfort_controls() -> void:
	for k: String in ["bloom", "camera_shake", "screen_flash", "light_flicker"]:
		var c: Control = controls.get(k)
		if c is BaseButton:
			(c as BaseButton).disabled = Settings.comfort()
		elif c is Slider:
			(c as Slider).editable = not Settings.comfort()
		if c:
			c.modulate.a = 0.5 if Settings.comfort() else 1.0

func open_spellbook() -> void:
	close_menu()
	var why: String = main.spellbook.open_book()
	if why != "":
		main.spawn_float(why, Color("#ffd8a8"), main.player.global_position + Vector2(0, -30))

func open_craft() -> void:
	close_menu()
	var why: String = main.open_hand_craft()
	if why != "":
		main.spawn_float(why, Color("#ffd8a8"), main.player.global_position + Vector2(0, -30))

func check_room() -> void:
	_set_msg(main.inspect_room())
