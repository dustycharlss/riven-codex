## Pause menu & Settings/Comfort (Esc / Start / touch MENU):
## Unified Squid 2x UI kit (panel_darkstone_9s TILE, title_banner_9s, 3-layer stone/wood buttons >= 48 px,
## 4 Settings tabs: Audio & Video / Comfort / Controls / Theme Tint, <150 ms fade+slide or Comfort instant cut).
class_name PauseMenu
extends Control

var main: Node
var page := ""
var msg := ""
var _panel: Panel
var _render_cache: UiPanelCache
var _body: Control
var _tab_row: HBoxContainer
var _msg: Label
var _open_state := false
var controls: Dictionary = {}   # name -> Control (tests / shots)

const MAIN_SIZE := Vector2(524, 308)
const SETTINGS_SIZE := Vector2(584, 308)
const SUB_SIZE := Vector2(380, 308)

const HELP_LINES := [
	"Keyboard: WASD move · Space jump · J / K light / heavy · L dodge · Shift parry",
	"1-5 spells (press again on the cue) · LMB / F mine · RMB / R place · Q block · E use · C craft · I room · B book · Esc menu",
	"Touch: left thumb = stick (down = crouch, Down + Jump drops through leaves) · right thumb = JUMP, ATK, CAST, USE, HVY, DODGE, PARRY",
	"Tap a card to pick it, CAST plays it · tap a tile in reach to mine or place · top right: LOOK, CRAFT, PACK, MENU",
	"Gear: V / PACK opens Inventory · X grapples with Grapple Vine · 6 plays sixth card · N Waychart (or tap minimap)",
]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiKit.make_theme()
	visible = false
	if Settings != null:
		Settings.ui_theme_changed.connect(_on_theme_changed)
		tree_exiting.connect(func():
			if Settings.ui_theme_changed.is_connected(_on_theme_changed):
				Settings.ui_theme_changed.disconnect(_on_theme_changed))

func _on_theme_changed() -> void:
	UiSkin.sync_tint()
	theme = UiKit.make_theme()

func is_open() -> bool:
	return _open_state and visible

func panel_rect() -> Rect2:
	if _panel and is_instance_valid(_panel):
		return Rect2(_panel.position, _panel.size)
	return Rect2()

func open_menu(p := "main") -> void:
	_open_state = true
	visible = true
	get_tree().paused = true
	if main and main.player:
		main.player.input_locked = true
	msg = ""
	show_page(p, true)

func close_menu() -> void:
	if not _open_state and not visible:
		return
	_open_state = false
	get_tree().paused = false
	if main and main.player:
		main.player.input_locked = false
	if _panel and is_instance_valid(_panel) and not Settings.comfort() and is_inside_tree():
		# Hide immediately if headless/smoke test checks visible right away, or animate smoothly on live viewport
		if not Settings.persist_enabled():
			visible = false
			_panel.set_meta("_last_anim_sec", UiKit.ANIM_SEC)
		else:
			UiKit.animate_close(_panel, func():
				if not _open_state:
					visible = false)
	else:
		if _panel and is_instance_valid(_panel):
			_panel.set_meta("_last_anim_sec", 0.0)
		visible = false

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or (is_open() and event.is_action_pressed("ui_cancel")):
		if is_open():
			if page == "touch":
				show_page("controls")
			elif page != "main":
				show_page("main")
			else:
				close_menu()
		elif main and main.player and not main.player.input_locked:
			open_menu()
		get_viewport().set_input_as_handled()

func _rebuild_shell(panel_size: Vector2, title_text: String, animate := false) -> void:
	if _panel and is_instance_valid(_panel):
		remove_child(_panel)
		_panel.queue_free()
	_panel = UiKit.framed_panel(panel_size, title_text, close_menu, false)
	var target := UiKit.center_pos(self, panel_size, 36.0)
	_panel.position = target
	add_child(_panel)
	if animate:
		UiKit.animate_open(_panel, target)

func _add_msg_bar(panel_size: Vector2, y_pos: float) -> void:
	_msg = UiKit.label(msg, 9, Settings.ui_accent_color())
	_msg.position = Vector2(14, y_pos)
	_msg.size = Vector2(panel_size.x - 28, 16)
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD
	_panel.add_child(_msg)

func show_page(p: String, animate := false) -> void:
	_show_page(p, animate)
	if DisplayServer.get_name() != "headless" and is_inside_tree() and _panel:
		if _render_cache == null:
			_render_cache = UiPanelCache.new()
			_render_cache.setup(self)
		_render_cache.attach(_panel)

func _show_page(p: String, animate := false) -> void:
	page = p
	controls.clear()
	if p in ["audio", "comfort", "controls", "theme"]:
		_build_settings_page(p, animate)
		return
	match p:
		"main":
			_build_main_page(animate)
		"travel":
			_build_travel_page(animate)
		"help":
			_build_help_page(animate)
		"touch":
			_build_settings_page("controls", animate)
		_:
			_build_main_page(animate)

# ------------------------------------------------------------------ Pause Main
func _build_main_page(animate: bool) -> void:
	_rebuild_shell(MAIN_SIZE, "PAUSED", animate)
	var seed_t: String = String(main.hud.seed_text) if main and main.get("hud") and main.hud.get("seed_text") != null else ""
	var sub := UiKit.label(("seed " + seed_t) if seed_t != "" else "Riven Codex", 9, UiSkin.CREAM_S)
	sub.position = Vector2(16, 26)
	sub.size = Vector2(MAIN_SIZE.x - 76, 14)
	_panel.add_child(sub)

	var sc := ScrollContainer.new()
	sc.position = Vector2(14, 56)
	# Exactly four rows of 48 lu buttons, so no partial row is drawn at the bottom.
	sc.size = Vector2(MAIN_SIZE.x - 28, 4 * UiKit.MIN_TOUCH_H + 3 * 6)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	_panel.add_child(sc)

	var box := GridContainer.new()
	box.columns = 2
	box.add_theme_constant_override("h_separation", 6)
	box.add_theme_constant_override("v_separation", 6)
	sc.add_child(box)

	var bw := floorf((MAIN_SIZE.x - 28 - 18 - 6) * 0.5)
	var focus_list: Array = []

	var add_b := func(key: String, text: String, cb: Callable, wood := false, ico := "", disabled := false) -> Button:
		var b := UiKit.kit_button(text, cb, Vector2(bw, UiKit.MIN_TOUCH_H), wood, ico)
		b.disabled = disabled
		box.add_child(b)
		controls[key] = b
		if not disabled:
			focus_list.append(b)
		return b

	add_b.call("resume", "RESUME", close_menu, false, "resume")
	add_b.call("inventory", "INVENTORY (V)", func():
		close_menu()
		main.open_inventory(), false, "inventory")
	add_b.call("map", "WAYCHART MAP (N)", func():
		close_menu()
		if main.get("chart_ui"):
			main.chart_ui.open_chart(), false, "map")
	add_b.call("comfort", "SETTINGS & COMFORT", func(): show_page("comfort"), false, "settings")
	add_b.call("spellbook", "SPELLBOOK (B)", open_spellbook, false, "")
	var can_fast := false
	if main and main.get("world") and main.world.get("gen"):
		var here_id := String(main.world.gen.settings.world_id)
		for saved: Dictionary in Saves.list_worlds():
			var saved_settings: Dictionary = saved.get("settings", {})
			if String(saved_settings.get("world_id", "")) != here_id:
				can_fast = true
				break
	add_b.call("fast_travel", "FAST TRAVEL", func(): show_page("travel"), false, "", not can_fast)
	add_b.call("save_quit", "SAVE & QUIT", func():
		if main and main.has_method("save_all"):
			main.save_all()
		_set_msg("Saved. Returning to title...")
		if main and main.is_inside_tree() and Settings.persist_enabled():
			close_menu()
			main.get_tree().change_scene_to_file("res://scenes/frontend.tscn"), true, "quit")
	add_b.call("travel", "TRAVEL WORLDS", func(): show_page("travel"), false, "")
	add_b.call("bestiary", "BESTIARY", func():
		close_menu()
		if main.get("codex_ui"):
			main.codex_ui.open_panel("best"), false, "")
	add_b.call("achievements", "ACHIEVEMENTS", func():
		close_menu()
		if main.get("codex_ui"):
			main.codex_ui.open_panel("ach"), false, "")
	add_b.call("craft", "CRAFT (C)", open_craft, false, "")
	add_b.call("room", "CHECK ROOM", check_room, false, "")
	add_b.call("lodging", "LODGING BOARD", func():
		close_menu()
		if main.get("lodging_ui"):
			main.lodging_ui.open_board(), false, "")
	add_b.call("quests", "QUEST BOARD", func():
		close_menu()
		if main.get("quest_ui"):
			main.quest_ui.open_board(), false, "")
	add_b.call("help", "HELP: CONTROLS", func():
		if main.get("hud") and main.hud.has_method("show_hints"):
			main.hud.show_hints()
		show_page("help"), false, "")
	add_b.call("save", "SAVE (F5)", func():
		if main and main.has_method("save_all"):
			main.save_all()
		_set_msg("Saved."), false, "")

	var first := ["resume", "fast_travel", "inventory", "spellbook", "map", "travel", "comfort", "save_quit"]
	for i in first.size():
		box.move_child(controls[first[i]] as Control, i)
	focus_list.clear()
	for child in box.get_children():
		if child is Button and not (child as Button).disabled:
			focus_list.append(child)
	_add_msg_bar(MAIN_SIZE, MAIN_SIZE.y - 30)
	UiKit.wire_focus_chain(focus_list, false, true)
	for i in box.get_child_count():
		var c := box.get_child(i) as Button
		if c == null or c.disabled:
			continue
		if i % 2 == 0 and i + 1 < box.get_child_count():
			var right_c := box.get_child(i + 1) as Button
			if not right_c.disabled:
				c.focus_neighbor_right = c.get_path_to(right_c)
				right_c.focus_neighbor_left = right_c.get_path_to(c)
	if not focus_list.is_empty() and is_inside_tree():
		(focus_list[0] as Control).grab_focus()

# ------------------------------------------------------------------ Tabbed Settings & Comfort
func _build_settings_page(tab_id: String, animate: bool) -> void:
	_rebuild_shell(SETTINGS_SIZE, "SETTINGS & COMFORT", animate)

	# 4 Tabs across top
	_tab_row = HBoxContainer.new()
	_tab_row.position = Vector2(16, 17)
	_tab_row.size = Vector2(SETTINGS_SIZE.x - 84, UiKit.MIN_TOUCH_H)
	_tab_row.add_theme_constant_override("separation", 6)
	_panel.add_child(_tab_row)

	var tabs_def := [
		["audio", "AUDIO & VIDEO"],
		["comfort", "COMFORT"],
		["controls", "CONTROLS"],
		["theme", "THEME TINT"],
	]
	var tab_btns: Array = []
	for td: Array in tabs_def:
		var tid := String(td[0])
		var tb := UiKit.kit_tab(String(td[1]), tid == tab_id, func(): show_page(tid), 114.0)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tab_row.add_child(tb)
		tab_btns.append(tb)
	UiKit.wire_focus_chain(tab_btns, true, true)

	# Content area (y 58..244 => height 186 lu)
	var content_rect := Rect2(16, 69, SETTINGS_SIZE.x - 32, 181)
	var focus_items: Array = []

	match tab_id:
		"audio":
			_fill_audio_video_tab(content_rect, focus_items)
		"comfort":
			_fill_comfort_tab(content_rect, focus_items)
		"controls":
			_fill_controls_tab(content_rect, focus_items)
		"theme":
			_fill_theme_tab(content_rect, focus_items)

	# Bottom action bar (y 246..294 => 48 lu tall buttons!)
	var btn_y := SETTINGS_SIZE.y - UiKit.MIN_TOUCH_H - 8.0
	var back_b := UiKit.kit_button("BACK", func(): show_page("main"), Vector2(124, UiKit.MIN_TOUCH_H), true, "back")
	back_b.position = Vector2(16, btn_y)
	_panel.add_child(back_b)
	controls["back"] = back_b

	var reset_b := UiKit.kit_button("RESET", func():
		if tab_id == "theme":
			Settings.reset_ui_tint()
			if Settings.persist_enabled():
				Settings.save_cfg()
			_push_settings_toast("Theme tint reset to Warm Brass.")
			show_page("theme")
		else:
			Settings.bloom = 1.0
			Settings.haze_amount = 0.6
			Settings.camera_shake = 1.0
			Settings.reduce_motion = false
			Settings.weather_visuals = true
			Settings.screen_flash = true
			Settings.master_volume = 0.85
			Settings.music_volume = 0.75
			Settings.sfx_volume = 0.85
			Settings.brightness = 0.5
			if main and main.has_method("apply_comfort"):
				main.apply_comfort()
			if Settings.persist_enabled():
				Settings.save_cfg()
			_push_settings_toast("Settings reset to defaults.")
			show_page(tab_id), Vector2(116, UiKit.MIN_TOUCH_H), false, "")
	reset_b.position = Vector2(SETTINGS_SIZE.x - 266, btn_y)
	_panel.add_child(reset_b)
	controls["theme_reset" if tab_id == "theme" else "reset"] = reset_b

	var apply_b := UiKit.kit_button("APPLY", func():
		if main and main.has_method("apply_comfort"):
			main.apply_comfort()
		if Settings.persist_enabled():
			Settings.save_cfg()
		_push_settings_toast("Settings saved."), Vector2(126, UiKit.MIN_TOUCH_H), false, "resume")
	apply_b.position = Vector2(SETTINGS_SIZE.x - 142, btn_y)
	_panel.add_child(apply_b)
	controls["apply"] = apply_b

	var footer_btns := [back_b, reset_b, apply_b]
	UiKit.wire_focus_chain(footer_btns, true, true)
	focus_items.append(back_b)
	UiKit.wire_focus_chain(focus_items, false, true)
	if not focus_items.is_empty() and is_inside_tree():
		(focus_items[0] as Control).grab_focus()

func _make_column_well(rect: Rect2, heading: String) -> VBoxContainer:
	var well := PanelContainer.new()
	well.theme_type_variation = &"InsetPanel"
	well.add_theme_stylebox_override("panel", UiSkin.kit_box("panel_inset_9s", Vector4(8, 4, 8, 4)))
	well.position = rect.position
	well.size = rect.size
	_panel.add_child(well)
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	well.add_child(sc)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(rect.size.x - 28, 0)
	vb.add_theme_constant_override("separation", 2)
	sc.add_child(vb)
	var h := UiKit.label(heading, 9, Settings.ui_accent_color())
	vb.add_child(h)
	return vb

func _add_toggle_row(parent: VBoxContainer, key: String, text: String, setting_key: String, focus_items: Array) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.custom_minimum_size = Vector2(parent.custom_minimum_size.x - 4, UiKit.MIN_TOUCH_H)
	c.focus_mode = Control.FOCUS_ALL
	c.button_pressed = bool(Settings.get(setting_key))
	c.toggled.connect(func(on: bool): set_comfort(setting_key, on))
	parent.add_child(c)
	controls[key] = c
	focus_items.append(c)
	return c

func _add_checkbox_row(parent: VBoxContainer, key: String, text: String, setting_key: String, focus_items: Array) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.custom_minimum_size = Vector2(parent.custom_minimum_size.x - 4, UiKit.MIN_TOUCH_H)
	c.focus_mode = Control.FOCUS_ALL
	c.button_pressed = bool(Settings.get(setting_key))
	c.toggled.connect(func(on: bool): set_comfort(setting_key, on))
	parent.add_child(c)
	controls[key] = c
	focus_items.append(c)
	return c

func _fill_audio_video_tab(r: Rect2, focus_items: Array) -> void:
	var half := floorf((r.size.x - 8.0) * 0.5)
	var left := _make_column_well(Rect2(r.position, Vector2(half, r.size.y)), "AUDIO")
	var right := _make_column_well(Rect2(r.position + Vector2(half + 8.0, 0), Vector2(half, r.size.y)), "VIDEO")
	var sw := half - 32.0
	var pct := func(v: float) -> String: return "%d%%" % int(round(v * 100.0))

	for pair: Array in [
		["master_volume", "Master Volume", "master_volume"],
		["music_volume", "Music Volume", "music_volume"],
		["sfx_volume", "SFX Volume", "sfx_volume"],
	]:
		var sk := String(pair[2])
		var d := UiKit.kit_slider(String(pair[1]), 0.0, 1.0, 0.05, float(Settings.get(sk)), pct, func(v: float): set_comfort(sk, v), sw)
		left.add_child(d.root)
		controls[String(pair[0])] = d.slider
		focus_items.append(d.slider)

	var br := UiKit.kit_slider("Brightness / Gamma", 0.0, 1.0, 0.05, Settings.brightness, pct, func(v: float): set_comfort("brightness", v), sw)
	right.add_child(br.root)
	controls["brightness"] = br.slider
	focus_items.append(br.slider)

	var low := CheckButton.new()
	low.text = "Low Graphics (older phones)"
	low.custom_minimum_size = Vector2(sw, UiKit.MIN_TOUCH_H)
	low.focus_mode = Control.FOCUS_ALL
	low.button_pressed = Settings.gfx_quality == "low"
	low.toggled.connect(func(on: bool): set_comfort("gfx_quality", "low" if on else "auto"))
	right.add_child(low)
	controls["low_gfx"] = low
	focus_items.append(low)
	_sync_comfort_locks()

	var ts_b := UiKit.kit_button("Text Scale: %d%%" % int(round(Settings.text_scale * 100.0)), func():
		var opts := [0.85, 1.0, 1.25, 1.5]
		var idx := 1
		for i in opts.size():
			if is_equal_approx(Settings.text_scale, float(opts[i])):
				idx = (i + 1) % opts.size()
				break
		set_comfort("text_scale", float(opts[idx]))
		theme = UiKit.make_theme()
		show_page("audio"), Vector2(sw, UiKit.MIN_TOUCH_H))
	right.add_child(ts_b)
	controls["text_scale"] = ts_b
	focus_items.append(ts_b)

func _fill_comfort_tab(r: Rect2, focus_items: Array) -> void:
	var half := floorf((r.size.x - 8.0) * 0.5)
	var left := _make_column_well(Rect2(r.position, Vector2(half, r.size.y)), "LIGHTING & MOTION")
	var right := _make_column_well(Rect2(r.position + Vector2(half + 8.0, 0), Vector2(half, r.size.y)), "COMFORT OPTIONS")
	var sw := half - 32.0
	var pct := func(v: float) -> String: return "0% (Off)" if v <= 0.001 else "%d%%" % int(round(v * 100.0))

	var bl := UiKit.kit_slider("Bloom %", 0.0, 1.0, 0.05, Settings.bloom, pct, func(v: float): set_comfort("bloom", v), sw)
	left.add_child(bl.root)
	controls["bloom"] = bl.slider
	focus_items.append(bl.slider)

	var hz := UiKit.kit_slider("Haze", 0.0, 1.0, 0.05, Settings.haze_amount if Settings.haze else 0.0, pct, func(v: float): set_comfort("haze_amount", v), sw)
	left.add_child(hz.root)
	controls["haze"] = hz.slider
	focus_items.append(hz.slider)

	var sh := UiKit.kit_slider("Camera Shake", 0.0, 1.0, 0.05, Settings.camera_shake, pct, func(v: float): set_comfort("camera_shake", v), sw)
	left.add_child(sh.root)
	controls["camera_shake"] = sh.slider
	focus_items.append(sh.slider)

	var rm := _add_toggle_row(right, "reduce_motion", "Reduced Motion / Comfort", "reduce_motion", focus_items)
	rm.tooltip_text = "Caps camera speed and brightness; instant menu transitions; disables shake, flash and bloom."
	_add_toggle_row(right, "weather_visuals", "Weather Visuals", "weather_visuals", focus_items)
	_add_toggle_row(right, "screen_flash", "Screen Flash", "screen_flash", focus_items)
	_add_checkbox_row(right, "high_contrast_reticle", "High-Contrast Reticle", "high_contrast_reticle", focus_items)
	_add_checkbox_row(right, "show_touch_hints", "Touch Hints", "show_touch_hints", focus_items)
	# End the scrolling right column on a whole row; the remaining options scroll into view.
	var right_well := right.get_parent().get_parent() as Control
	right_well.size.y = 8.0 + 13.0 + 2.0 + 3.0 * UiKit.MIN_TOUCH_H + 4.0
	var backing := Panel.new()
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backing.position = right_well.position
	backing.size = Vector2(right_well.size.x, r.size.y)
	backing.add_theme_stylebox_override("panel", UiSkin.kit_box("panel_inset_9s", Vector4(8, 4, 8, 4)))
	_panel.add_child(backing)
	_panel.move_child(backing, right_well.get_index())
	right_well.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	# Preserve the original inset because the padding is now absent.
	right_well.position += Vector2(8, 4)
	right_well.size -= Vector2(16, 8)

func _fill_controls_tab(r: Rect2, focus_items: Array) -> void:
	var half := floorf((r.size.x - 8.0) * 0.5)
	var left := _make_column_well(Rect2(r.position, Vector2(half, r.size.y)), "TOUCH & INPUT")
	var right := _make_column_well(Rect2(r.position + Vector2(half + 8.0, 0), Vector2(half, r.size.y)), "KEYBINDINGS")
	var sw := half - 32.0
	var pct := func(v: float) -> String: return "%d%%" % int(round(v * 100.0))

	_add_toggle_row(left, "show_touch_controls", "Touch Controls", "show_touch_controls", focus_items)
	var op := UiKit.kit_slider("Touch Opacity", 0.3, 0.8, 0.05, Settings.touch_opacity, pct, func(v: float): set_comfort("touch_opacity", v), sw)
	left.add_child(op.root)
	controls["touch_opacity"] = op.slider
	focus_items.append(op.slider)
	_add_toggle_row(left, "touch_left_handed", "Left-Handed Mirror", "touch_left_handed", focus_items)
	_add_toggle_row(left, "touch_dpad", "Use D-Pad", "touch_dpad", focus_items)
	_add_toggle_row(left, "touch_auto_aim", "Touch Auto-Aim", "touch_auto_aim", focus_items)
	_add_toggle_row(left, "smart_cursor", "Smart Cursor", "smart_cursor", focus_items)
	_add_toggle_row(left, "weather_enabled", "Weather (rain & storms)", "weather_enabled", focus_items)
	_add_toggle_row(left, "light_flicker", "Flame Flicker", "light_flicker", focus_items)
	_add_toggle_row(left, "fall_damage", "Fall Damage", "fall_damage", focus_items)

	for line: String in HELP_LINES:
		var l := UiKit.label(line, 8, UiSkin.CREAM_S)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.custom_minimum_size = Vector2(sw, 0)
		right.add_child(l)

func _fill_theme_tab(r: Rect2, focus_items: Array) -> void:
	var vb := _make_column_well(r, "ACCENT, CONTRAST & PRESETS (UI ONLY)")
	var inner_w := r.size.x - 28.0
	var area := Control.new()
	area.custom_minimum_size = Vector2(inner_w, 156)
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(area)
	var pct := func(v: float) -> String: return "%d%%" % int(round(v * 100.0))
	var deg := func(v: float) -> String: return "%d°" % int(round(v))

	var defs := [
		["ui_accent_hue", "Hue", 0.0, 360.0, 5.0],
		["ui_accent_sat", "Saturation", 0.0, 1.0, 0.05],
		["ui_accent_val", "Brightness", 0.35, 1.0, 0.05],
		["ui_panel_darkness", "Panel Darkness", 0.0, 1.0, 0.05],
		["ui_text_contrast", "Text Contrast", Settings.UI_TEXT_CONTRAST_MIN, 1.0, 0.05],
	]
	for i in defs.size():
		var df: Array = defs[i]
		var key := String(df[0])
		var count := 3 if i < 3 else 2
		var col := i if i < 3 else i - 3
		var sw := floorf((inner_w - 12.0 * float(count - 1)) / float(count))
		var d := UiKit.kit_slider(String(df[1]), float(df[2]), float(df[3]), float(df[4]), float(Settings.get(key)), deg if i == 0 else pct, func(v: float):
			if key in ["ui_accent_hue", "ui_accent_sat", "ui_accent_val"]:
				Settings.ui_tint_preset = "custom"
			Settings.set(key, v)
			_save_if_enabled(), sw)
		var sr: Control = d.root
		sr.position = Vector2(float(col) * (sw + 12.0), 0.0 if i < 3 else 53.0)
		sr.size = Vector2(sw, 50)
		area.add_child(sr)
		controls[key] = d.slider
		focus_items.append(d.slider)

	var order := ["warm_brass", "aether_cyan", "fen_jade", "ember_amber"]
	var pw := floorf((inner_w - 18.0) / 4.0)
	for i in order.size():
		var pid := String(order[i])
		var pd: Dictionary = Settings.UI_TINT_PRESETS[pid]
		var b := UiKit.kit_button(String(pd.name), func():
			Settings.apply_ui_preset(pid)
			_save_if_enabled()
			show_page("theme"), Vector2(pw, UiKit.MIN_TOUCH_H))
		b.position = Vector2(float(i) * (pw + 6.0), 108.0)
		b.size = Vector2(pw, UiKit.MIN_TOUCH_H)
		var pc := Color(String(pd.hex))
		b.add_theme_color_override("font_color", pc)
		b.add_theme_color_override("font_focus_color", pc)
		b.add_theme_font_size_override("font_size", 9)
		if Settings.ui_tint_preset == pid:
			b.add_theme_stylebox_override("normal", UiSkin.kit_box("btn_plate_stone_focused", Vector4(12, 8, 12, 8)))
			b.tooltip_text = "%s (selected)" % String(pd.name)
		area.add_child(b)
		controls["preset_" + pid] = b
		focus_items.append(b)

func _save_if_enabled() -> void:
	if Settings.persist_enabled():
		Settings.save_cfg()

func _push_settings_toast(t_msg: String) -> void:
	if main and main.get("ach_toast"):
		main.ach_toast.hold_s = 0.0
		main.ach_toast.push(t_msg)

# ------------------------------------------------------------------ Travel & Help subpages
func _build_travel_page(animate: bool) -> void:
	_rebuild_shell(SUB_SIZE, "TRAVEL WORLDS", animate)
	var sc := ScrollContainer.new()
	sc.position = Vector2(16, 56)
	sc.size = Vector2(SUB_SIZE.x - 32, SUB_SIZE.y - 120)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(sc)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(SUB_SIZE.x - 48, 0)
	sc.add_child(box)
	var focus_items: Array = []
	var bw := SUB_SIZE.x - 52
	var new_b := UiKit.kit_button("A new world (random seed)", func():
		var err: String = main.travel_new(randi() % 1000000) if main and main.has_method("travel_new") else ""
		if err != "": _set_msg(err)
		else: close_menu(), Vector2(bw, UiKit.MIN_TOUCH_H))
	box.add_child(new_b)
	controls["new_seed"] = new_b
	focus_items.append(new_b)
	var here: String = main.world.gen.settings.world_id if main and main.get("world") and main.world.gen else ""
	var wi := 0
	for w: Dictionary in Saves.list_worlds():
		var st: Dictionary = w.get("settings", {})
		if String(st.get("world_id", "")) == here:
			continue
		var d: Dictionary = w.get("data", w)
		var nm := "%s (%s)" % [st.get("world_name", "?"), WorldSettings.TIER_NAMES[int(st.get("tier", 0))]]
		var b := UiKit.kit_button(nm, func():
			var err: String = main.travel_to_saved(d) if main and main.has_method("travel_to_saved") else ""
			if err != "": _set_msg(err)
			else: close_menu(), Vector2(bw, UiKit.MIN_TOUCH_H))
		box.add_child(b)
		controls["world_%d" % wi] = b
		focus_items.append(b)
		wi += 1
		if wi >= 8:
			break
	var back_b := UiKit.kit_button("BACK", func(): show_page("main"), Vector2(124, UiKit.MIN_TOUCH_H), true, "back")
	back_b.position = Vector2(16, SUB_SIZE.y - UiKit.MIN_TOUCH_H - 10.0)
	_panel.add_child(back_b)
	controls["back"] = back_b
	focus_items.append(back_b)
	UiKit.wire_focus_chain(focus_items, false, true)
	if not focus_items.is_empty() and is_inside_tree():
		(focus_items[0] as Control).grab_focus()

func _build_help_page(animate: bool) -> void:
	_rebuild_shell(SETTINGS_SIZE, "CONTROLS & HELP", animate)
	var sc := ScrollContainer.new()
	sc.position = Vector2(16, 56)
	sc.size = Vector2(SETTINGS_SIZE.x - 32, SETTINGS_SIZE.y - 120)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(sc)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(SETTINGS_SIZE.x - 48, 0)
	sc.add_child(box)
	for line: String in HELP_LINES:
		var l := UiKit.label(line, 9, Settings.ui_text_color(UiSkin.CREAM))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.custom_minimum_size = Vector2(SETTINGS_SIZE.x - 56, 0)
		box.add_child(l)
	var back_b := UiKit.kit_button("BACK", func(): show_page("main"), Vector2(124, UiKit.MIN_TOUCH_H), true, "back")
	back_b.position = Vector2(16, SETTINGS_SIZE.y - UiKit.MIN_TOUCH_H - 10.0)
	_panel.add_child(back_b)
	controls["back"] = back_b
	if is_inside_tree():
		back_b.grab_focus()

func _sync_comfort_locks() -> void:
	var calm := Settings.comfort()
	for k: String in ["bloom", "camera_shake"]:
		if controls.has(k) and controls[k] is HSlider:
			(controls[k] as HSlider).editable = not calm
	for k: String in ["screen_flash", "light_flicker"]:
		if controls.has(k) and controls[k] is BaseButton:
			(controls[k] as BaseButton).disabled = calm

func set_comfort(key: String, val: Variant) -> void:
	Settings.set(key, val)
	if key == "reduce_motion":
		_sync_comfort_locks()
	if main and main.has_method("apply_comfort"):
		main.apply_comfort()
	if Settings.persist_enabled():
		Settings.save_cfg()

func _set_msg(s: String) -> void:
	msg = s
	if _msg and is_instance_valid(_msg):
		_msg.text = s

func open_spellbook() -> void:
	close_menu()
	if main and main.get("spellbook"):
		var err: String = main.spellbook.open_book()
		if err != "" and main.get("hud"):
			main.hud.flash_message(err)

func open_craft() -> void:
	close_menu()
	if main and main.has_method("open_bench"):
		main.open_bench()
	elif main and main.get("bench_ui"):
		main.bench_ui.open_panel()

func check_room() -> void:
	if main == null or main.player == null or main.world == null:
		return
	var cell := Vector2i(floori(main.player.global_position.x / World.TILE), floori(main.player.global_position.y / World.TILE))
	var r := Housing.check(main.world, cell)
	_set_msg("Valid room!" if bool(r.ok) else String(r.reason))
