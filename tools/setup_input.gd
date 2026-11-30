## Writes the default input map (keyboard + gamepad) into project.godot.
## Run once:  godot --headless --path . -s res://tools/setup_input.gd
## Touch buttons fire these same actions (see scripts/ui/touch_controls.gd).
extends SceneTree

func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e

func _joy(btn: int) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = btn
	return e

func _axis(axis: int, v: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = v
	return e

func _mouse(btn: int) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = btn
	return e

func _init() -> void:
	var map := {
		"move_left": [_key(KEY_A), _key(KEY_LEFT), _joy(JOY_BUTTON_DPAD_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)],
		"move_right": [_key(KEY_D), _key(KEY_RIGHT), _joy(JOY_BUTTON_DPAD_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)],
		"move_up": [_key(KEY_W), _key(KEY_UP), _joy(JOY_BUTTON_DPAD_UP), _axis(JOY_AXIS_LEFT_Y, -1.0)],
		"move_down": [_key(KEY_S), _key(KEY_DOWN), _joy(JOY_BUTTON_DPAD_DOWN), _axis(JOY_AXIS_LEFT_Y, 1.0)],
		"jump": [_key(KEY_SPACE), _joy(JOY_BUTTON_A)],
		"light": [_key(KEY_J), _joy(JOY_BUTTON_X)],
		"heavy": [_key(KEY_K), _joy(JOY_BUTTON_Y)],
		"dodge": [_key(KEY_L), _joy(JOY_BUTTON_B)],
		"parry": [_key(KEY_SHIFT), _key(KEY_SEMICOLON), _joy(JOY_BUTTON_RIGHT_SHOULDER)],
		"spell_1": [_key(KEY_1), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)],
		"spell_2": [_key(KEY_2), _joy(JOY_BUTTON_LEFT_SHOULDER)],
		"spell_3": [_key(KEY_3), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)],
		"spell_4": [_key(KEY_4), _axis(JOY_AXIS_RIGHT_Y, -1.0)],
		"spell_5": [_key(KEY_5), _axis(JOY_AXIS_RIGHT_Y, 1.0)],
		"ui_menu_back": [_key(KEY_BACKSPACE)],
		"mine": [_key(KEY_F), _mouse(MOUSE_BUTTON_LEFT), _joy(JOY_BUTTON_RIGHT_STICK)],
		"place": [_key(KEY_R), _mouse(MOUSE_BUTTON_RIGHT), _joy(JOY_BUTTON_LEFT_STICK)],
		"cycle_block": [_key(KEY_Q), _joy(JOY_BUTTON_BACK)],
		"interact": [_key(KEY_E)],
		"new_world": [_key(KEY_F2)],
		"toggle_touch": [_key(KEY_F3)],
		"pause": [_key(KEY_ESCAPE), _joy(JOY_BUTTON_START)],
		"spellbook": [_key(KEY_B)],
		"inspect_room": [_key(KEY_I)],   # Chaz: keep I (Q is block cycle)
		"hand_craft": [_key(KEY_C)],     # torches + wood back walls without a bench (Chaz)
		"grapple": [_key(KEY_X)],        # Grapple Vine (gear): pull to the aimed tile
		"inventory": [_key(KEY_V)],      # Inventory: pack + gear + worn slots
		"spell_6": [_key(KEY_6)],        # Scribe's Clasp: the sixth hand slot
	}
	for action in map.keys():
		for ev in map[action]:
			ev.device = -1  # all devices
		ProjectSettings.set_setting("input/" + action, {"deadzone": 0.4, "events": map[action]})
	var err := ProjectSettings.save()
	print("input map written: ", map.size(), " actions, err=", err)
	quit(0 if err == OK else 1)
