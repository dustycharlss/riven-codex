## Player-facing settings and assists. Defaults follow the GDD camera rules:
## no shake, no zoom, slow follow. Assists never change world tier or loot.
extends Node

var camera_shake: float = 0.0        # 0..1 slider; default OFF
var camera_follow_speed: float = 2.4 # lower = slower/smoother
var screen_flash: bool = false
var show_touch_controls: bool = false
var assist_wide_parry: bool = false   # parry window 0.13s -> 0.20s
var assist_wide_cue: bool = false     # spell cue window x1.7
var assist_auto_cue: bool = false     # spell cue always succeeds
var assist_keepsake: bool = false     # keep everything on death (was a difficulty; now an assist)
var text_scale: float = 1.0           # 0.85 | 1.0 | 1.25 | 1.5 (menus)
var reduce_motion: bool = false       # creator preview: no auto-turn; hold outlines are always steady; weather motes off
var weather_visuals: bool = true      # Relentless weather sheets / motes (F6). Colour lerp stays either way.
var weather_enabled: bool = true      # Comfort: rain, snow and storms. Off stays clear (no cycle, tint, catches or spawns).
var bloom: float = 0.0                # 0..1 glow slider (comfort menu); default OFF — the user is motion-sick
var fall_damage: bool = true   # Comfort: falls past the safe height cost HP (Chaz: on by default; steady toggle)
var compass_mode: String = "home"   # Pathfinder Compass arrow: home | biome (nearest unexplored) | off
var light_flicker: bool = false       # torch / candle flame lean (2 frames, 0.7 s, 1 px). Light energy never changes.
var haze: bool = true                 # soft distance haze on the far parallax (ruins / hills) only; the world never hazes
var gfx_quality: String = "auto"      # auto | full | low. auto = full on desktop, mobile tier on phones (low if over budget)
# touch controls (Chaz step 6): steady, ~55 % opacity, size 100 / 115 %, left-handed mirror, small d-pad, auto-aim
var touch_opacity: float = 0.55
var touch_scale: float = 1.0
var touch_left_handed: bool = false
var touch_dpad: bool = false
var touch_auto_aim: bool = false
var smart_cursor: bool = false        # Milestone 1: smart-cursor mode (SmartCursor)
var cfg_path := "user://settings.cfg"
const SAVED := ["fall_damage", "compass_mode", "camera_shake", "screen_flash", "assist_wide_parry", "assist_wide_cue", "assist_auto_cue", "assist_keepsake", "text_scale", "reduce_motion", "weather_visuals", "weather_enabled", "bloom", "light_flicker", "haze", "gfx_quality", "touch_opacity", "touch_scale", "touch_left_handed", "touch_dpad", "touch_auto_aim", "smart_cursor"]

func _ready() -> void:
	show_touch_controls = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") \
		or "--touch" in OS.get_cmdline_user_args()
	if persist_enabled():
		load_cfg()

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
	bloom = clampf(bloom, 0.0, 1.0)
	camera_shake = clampf(camera_shake, 0.0, 1.0)
	touch_opacity = clampf(touch_opacity, 0.3, 0.8)
	touch_scale = 1.15 if touch_scale > 1.07 else 1.0
	if not gfx_quality in ["auto", "full", "low"]:
		gfx_quality = "auto"

func parry_window() -> float:
	return 0.20 if assist_wide_parry else 0.13
