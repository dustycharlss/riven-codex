## Player-facing settings and assists. The game runs unrestrained by default; the optional
## "Reduced Motion / Comfort" toggle (reduce_motion) brings back the gentle caps. Assists never change world tier or loot.
extends Node

signal ui_theme_changed

const UI_TEXT_CONTRAST_MIN := 0.55
const UI_TINT_PRESETS := {
	"warm_brass": {"name": "Warm Brass", "hex": "#dfb464", "hue": 39.0, "sat": 0.55, "val": 0.875},
	"aether_cyan": {"name": "Aether Cyan", "hex": "#6cc4f0", "hue": 200.0, "sat": 0.55, "val": 0.94},
	"fen_jade": {"name": "Fen Jade", "hex": "#7ac496", "hue": 143.0, "sat": 0.38, "val": 0.77},
	"ember_amber": {"name": "Ember Amber", "hex": "#e88246", "hue": 22.0, "sat": 0.70, "val": 0.91},
}

var camera_shake: float = 1.0        # 0..1 slider; suppressed by Reduced Motion / Comfort
var camera_follow_speed: float = 2.4 # comfort-mode follow ease; lower = slower/smoother
const FREE_FOLLOW_SPEED := 6.0       # follow ease with Reduced Motion / Comfort off
var screen_flash: bool = true        # brief hit flash; suppressed by Reduced Motion / Comfort
var show_touch_controls: bool = false
var assist_wide_parry: bool = false   # parry window 0.13s -> 0.20s
var assist_wide_cue: bool = false     # spell cue window x1.7
var assist_auto_cue: bool = false     # spell cue always succeeds
var assist_keepsake: bool = false     # keep everything on death (was a difficulty; now an assist)
var text_scale: float = 1.0           # 0.85 | 1.0 | 1.25 | 1.5 (menus)
## Reduced Motion / Comfort: caps camera speed and brightness, suppresses shake / flash / bloom.
var reduce_motion: bool = false:
	set(v):
		reduce_motion = v
		RenderFX.comfort_on = v
var weather_visuals: bool = true      # Relentless weather sheets / motes (F6). Colour lerp stays either way.
var weather_enabled: bool = true      # Comfort: rain, snow and storms. Off stays clear (no cycle, tint, catches or spawns).
var bloom: float = 1.0                # 0..1 glow slider; suppressed by Reduced Motion / Comfort
var fall_damage: bool = true   # Comfort: falls past the safe height cost HP (Chaz: on by default; steady toggle)
var compass_mode: String = "home"   # Pathfinder Compass arrow: home | biome (nearest unexplored) | off
var light_flicker: bool = true        # torch / candle flame lean (2 frames, 0.7 s, 1 px). Light energy never changes.
var haze: bool = true                 # soft distance haze on the far parallax (ruins / hills) only; the world never hazes
var haze_amount: float = 0.6:         # 0..1 comfort haze slider; syncs haze bool
	set(v):
		haze_amount = clampf(v, 0.0, 1.0)
		haze = haze_amount > 0.01
var gfx_quality: String = "auto"      # auto | full | low. auto = full on desktop, mobile tier on phones (low if over budget)
# Audio & Video settings
var master_volume: float = 0.85:
	set(v):
		master_volume = clampf(v, 0.0, 1.0)
		apply_audio_volumes()
var music_volume: float = 0.75:
	set(v):
		music_volume = clampf(v, 0.0, 1.0)
		apply_audio_volumes()
var sfx_volume: float = 0.85:
	set(v):
		sfx_volume = clampf(v, 0.0, 1.0)
		apply_audio_volumes()
var brightness: float = 0.5:
	set(v):
		brightness = clampf(v, 0.0, 1.0)
var high_contrast_reticle: bool = false
var show_touch_hints: bool = true
# UI-only Theme Tint settings (never affect world rendering)
var ui_tint_preset: String = "warm_brass"
var ui_accent_hue: float = 39.0:
	set(v):
		ui_accent_hue = clampf(v, 0.0, 360.0)
		ui_theme_changed.emit()
var ui_accent_sat: float = 0.55:
	set(v):
		ui_accent_sat = clampf(v, 0.0, 1.0)
		ui_theme_changed.emit()
var ui_accent_val: float = 0.875:
	set(v):
		ui_accent_val = clampf(v, 0.35, 1.0)
		ui_theme_changed.emit()
var ui_panel_darkness: float = 0.5:
	set(v):
		ui_panel_darkness = clampf(v, 0.0, 1.0)
		ui_theme_changed.emit()
var ui_text_contrast: float = 0.85:
	set(v):
		ui_text_contrast = clampf(v, UI_TEXT_CONTRAST_MIN, 1.0)
		ui_theme_changed.emit()
# touch controls (Chaz step 6): steady, ~55 % opacity, size 100 / 115 %, left-handed mirror, small d-pad, auto-aim
var touch_opacity: float = 0.55
var touch_scale: float = 1.0
var touch_left_handed: bool = false
var touch_dpad: bool = false
var touch_auto_aim: bool = false
var smart_cursor: bool = false        # Milestone 1: smart-cursor mode (SmartCursor)
var cfg_path := "user://settings.cfg"
const CFG_VERSION := 2   # 2: limits lifted (bloom, shake and flash on by default)
const SAVED := [
	"fall_damage", "compass_mode", "camera_shake", "screen_flash",
	"assist_wide_parry", "assist_wide_cue", "assist_auto_cue", "assist_keepsake",
	"text_scale", "reduce_motion", "weather_visuals", "weather_enabled",
	"bloom", "light_flicker", "haze", "haze_amount", "gfx_quality",
	"master_volume", "music_volume", "sfx_volume", "brightness",
	"high_contrast_reticle", "show_touch_hints",
	"ui_tint_preset", "ui_accent_hue", "ui_accent_sat", "ui_accent_val",
	"ui_panel_darkness", "ui_text_contrast",
	"touch_opacity", "touch_scale", "touch_left_handed", "touch_dpad", "touch_auto_aim", "smart_cursor",
]

func _ready() -> void:
	ui_theme_changed.connect(_dispatch_ui_watchers)
	show_touch_controls = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") \
		or "--touch" in OS.get_cmdline_user_args()
	if persist_enabled():
		load_cfg()
	if "--comfort" in OS.get_cmdline_user_args():   # scripted shots of the comfort mode
		reduce_motion = true
	apply_audio_volumes()
	RenderFX.cap_theme(ThemeDB.get_default_theme())
	RenderFX.cap_theme(ThemeDB.get_project_theme())

func apply_audio_volumes() -> void:
	_set_bus_vol("Master", master_volume)
	_set_bus_vol("Ambience", music_volume)
	_set_bus_vol("SFX", sfx_volume)

func _set_bus_vol(bus_name: String, lin: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, lin <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(lin, 0.001)))

func ui_accent_color() -> Color:
	if UI_TINT_PRESETS.has(ui_tint_preset):
		var p: Dictionary = UI_TINT_PRESETS[ui_tint_preset]
		if is_equal_approx(ui_accent_hue, float(p.hue)) and is_equal_approx(ui_accent_sat, float(p.sat)) and is_equal_approx(ui_accent_val, float(p.val)):
			return Color(String(p.hex))
	return Color.from_hsv(fposmod(ui_accent_hue, 360.0) / 360.0, clampf(ui_accent_sat, 0.0, 1.0), clampf(ui_accent_val, 0.35, 1.0), 1.0)

func ui_panel_modulate() -> Color:
	var d := clampf(ui_panel_darkness, 0.0, 1.0)
	# 0.0 -> 1.12 (brighter stone), 0.5 -> 1.0 (neutral default), 1.0 -> 0.68 (deep dark stone)
	var v := lerpf(1.12, 1.0, d * 2.0) if d <= 0.5 else lerpf(1.0, 0.68, (d - 0.5) * 2.0)
	return Color(v, v, minf(1.15, v + (0.03 if d > 0.5 else 0.0)), 1.0)

func ui_text_color(base: Color = Color("f4ebd4")) -> Color:
	var c := clampf(ui_text_contrast, UI_TEXT_CONTRAST_MIN, 1.0)
	var t := (c - UI_TEXT_CONTRAST_MIN) / (1.0 - UI_TEXT_CONTRAST_MIN)
	var lo := base.darkened(0.24)
	var hi := Color(minf(base.r + 0.03, 246.0 / 255.0), minf(base.g + 0.03, 246.0 / 255.0), minf(base.b + 0.03, 246.0 / 255.0), base.a)
	return lo.lerp(hi, t)

func apply_ui_preset(id: String) -> void:
	if not UI_TINT_PRESETS.has(id):
		return
	var p: Dictionary = UI_TINT_PRESETS[id]
	ui_tint_preset = id
	ui_accent_hue = float(p.hue)
	ui_accent_sat = float(p.sat)
	ui_accent_val = float(p.val)
	ui_theme_changed.emit()

func reset_ui_tint() -> void:
	ui_panel_darkness = 0.5
	ui_text_contrast = 0.85
	apply_ui_preset("warm_brass")

## Reduced Motion / Comfort is on.
func comfort() -> bool:
	return reduce_motion

func bloom_amt() -> float:
	return 0.0 if reduce_motion else clampf(bloom, 0.0, 1.0)

func shake_amt() -> float:
	return 0.0 if reduce_motion else clampf(camera_shake, 0.0, 1.0)

func flash_on() -> bool:
	return screen_flash and not reduce_motion

func flicker_on() -> bool:
	return light_flicker and not reduce_motion

func follow_speed() -> float:
	return camera_follow_speed if reduce_motion else FREE_FOLLOW_SPEED

## Tests and scripted shots never read or write the player's comfort file.
static func persist_enabled() -> bool:
	for a in OS.get_cmdline_args():
		if String(a).begins_with("res://tests/"):
			return false
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--shot") or String(a).begins_with("--perf"):
			return false
	return true

func save_cfg() -> int:
	var cf := ConfigFile.new()
	for k: String in SAVED:
		cf.set_value("comfort", k, get(k))
	cf.set_value("meta", "version", CFG_VERSION)
	return cf.save(cfg_path)

func load_cfg() -> void:
	var cf := ConfigFile.new()
	if cf.load(cfg_path) != OK:
		return
	for k: String in SAVED:
		if cf.has_section_key("comfort", k):
			var cur: Variant = get(k)
			var v: Variant = cf.get_value("comfort", k)
			if typeof(v) == typeof(cur):
				set(k, v)
	if int(cf.get_value("meta", "version", 1)) < CFG_VERSION:   # a file from before the limits were lifted
		if bloom <= 0.0:
			bloom = 1.0
		if camera_shake <= 0.0:
			camera_shake = 1.0
		screen_flash = true
	bloom = clampf(bloom, 0.0, 1.0)
	camera_shake = clampf(camera_shake, 0.0, 1.0)
	haze_amount = clampf(haze_amount, 0.0, 1.0)
	ui_accent_hue = clampf(ui_accent_hue, 0.0, 360.0)
	ui_accent_sat = clampf(ui_accent_sat, 0.0, 1.0)
	ui_accent_val = clampf(ui_accent_val, 0.35, 1.0)
	ui_panel_darkness = clampf(ui_panel_darkness, 0.0, 1.0)
	ui_text_contrast = clampf(ui_text_contrast, UI_TEXT_CONTRAST_MIN, 1.0)
	touch_opacity = clampf(touch_opacity, 0.3, 0.8)
	touch_scale = 1.15 if touch_scale > 1.07 else 1.0
	if not gfx_quality in ["auto", "full", "low"]:
		gfx_quality = "auto"
	apply_audio_volumes()
	ui_theme_changed.emit()

func parry_window() -> float:
	return 0.20 if assist_wide_parry else 0.13

# Weak references keep theme updates safe when menu pages are freed or rebuilt.
var _ui_watchers: Array = []

func watch_ui(target: Object, kind: String, extra: Array = []) -> void:
	var ids: Array = []
	for e in extra:
		ids.append(e.get_instance_id() if e != null else 0)
	_ui_watchers.append([target.get_instance_id(), kind, ids])

func _dispatch_ui_watchers() -> void:
	var keep: Array = []
	for w: Array in _ui_watchers:
		var target = instance_from_id(w[0])
		if target == null:
			continue
		keep.append(w)
		match String(w[1]):
			"accent":
				target.self_modulate = ui_accent_color()
			"panel":
				target.self_modulate = ui_panel_modulate()
			"slider":
				var fill = instance_from_id(w[2][0])
				var lbl = instance_from_id(w[2][1])
				if fill != null:
					fill.modulate_color = ui_accent_color()
				if lbl != null:
					lbl.add_theme_color_override("font_color", ui_accent_color())
				target.queue_redraw()
			"method":
				target._apply_menu_theme()
	_ui_watchers = keep
