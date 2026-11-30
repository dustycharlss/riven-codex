## Tap layer for touchscreens (web / Android). Mouse emulation from touch is off in project settings so the in-game
## touch buttons never also fire "mine" (LMB) or mouse aim. Menus are mouse-driven Controls, so emulation is switched
## on while a menu screen is up or a game panel (shop, bench, chest) holds input, and off again in play. A finger that
## is down when the state flips keeps the old mode until it lifts.
extends Node

var _fingers := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # the pause menu pauses the tree; its buttons still need taps

func _menu_active() -> bool:
	var cs := get_tree().current_scene   # duck-typed: naming Main here would compile it before the other autoloads
	if cs == null or not cs.is_in_group("main"):
		return true
	var pl: Variant = cs.get("player")
	return pl != null and bool((pl as Object).get("input_locked"))

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_fingers = maxi(_fingers + (1 if (event as InputEventScreenTouch).pressed else -1), 0)

func _process(_delta: float) -> void:
	if _fingers == 0:
		Input.emulate_mouse_from_touch = _menu_active()
