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
var reduce_motion: bool = false       # creator preview: no auto-turn; outline pulse steady; weather motes off
var weather_visuals: bool = true      # Relentless weather sheets / motes (F6). Colour lerp stays either way.

func _ready() -> void:
	show_touch_controls = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") \
		or "--touch" in OS.get_cmdline_user_args()

func parry_window() -> float:
	return 0.20 if assist_wide_parry else 0.13
