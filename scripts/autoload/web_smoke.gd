## Web smoke hook (tools/web_smoke.js). Only on the web build and only with `?smoke=1` in the URL: every 0.2 s it
## publishes `window.rivenSmoke` = {scene, ingame, menu_open, book_open, autosaves, last_save, buttons: [{text, x, y}], touch: [{action, x, y}]}
## with centres in window pixels, so the smoke taps real buttons by label instead of guessed coordinates.
## Never touches gameplay. Duck-typed (no Main class_name) so it compiles before the other autoloads.
extends Node

var active := false
var _t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("window.location.search", true)
		active = q is String and String(q).contains("smoke=1")

func _process(delta: float) -> void:
	if not active:
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.2
	JavaScriptBridge.eval("window.rivenSmoke = " + JSON.stringify(snapshot()) + ";", true)

## Pure data (also unit-tested headless).
func snapshot() -> Dictionary:
	var cs := get_tree().current_scene
	var out := {"scene": cs.name if cs else "", "ingame": false, "menu_open": false, "book_open": false, "buttons": [], "touch": []}
	var main := get_tree().get_first_node_in_group("main")
	if main:
		var pl: Variant = main.get("player")
		out.ingame = pl != null and (pl as Node).is_inside_tree()
		var pm: Variant = main.get("pause_menu")
		out.menu_open = pm != null and (pm as Control).visible
		var sb: Variant = main.get("spellbook")
		out.book_open = sb != null and (sb as Control).visible
		out["autosaves"] = int(main.get("autosaves"))
		out["last_save"] = String(main.get("last_save_reason"))
	var settings := get_tree().root.get_node_or_null("Settings")
	if settings:
		var ui := {
			"comfort": bool(settings.call("comfort")),
			"tint_preset": String(settings.get("ui_tint_preset")),
			"accent": (settings.call("ui_accent_color") as Color).to_html(false),
		}
		if main and main.get("pause_menu"):
			var pm2: Node = main.get("pause_menu")
			var panel: Variant = pm2.get("_panel")
			if panel is Control and is_instance_valid(panel):
				ui["menu_anim_sec"] = float((panel as Control).get_meta("_last_anim_sec", -1.0))
				ui["menu_alpha"] = (panel as Control).modulate.a
		out["ui"] = ui
	var st := get_viewport().get_screen_transform()
	for b: Node in get_tree().root.find_children("*", "BaseButton", true, false):
		var bb := b as BaseButton
		if bb.is_visible_in_tree() and not bb.disabled:
			var c := st * (bb.get_global_transform_with_canvas() * (bb.size * 0.5))
			out.buttons.append({"name": String(bb.name), "text": (bb as Button).text if bb is Button and (bb as Button).text != "" else ("_close_btn" if bb.tooltip_text == "Close" else String(bb.name)), "x": c.x, "y": c.y})
	for t: Node in get_tree().root.find_children("*", "TouchScreenButton", true, false):
		var tb := t as TouchScreenButton
		if tb.is_visible_in_tree() and tb.texture_normal:
			var c2 := st * (tb.get_global_transform_with_canvas() * (tb.texture_normal.get_size() * 0.5))
			out.touch.append({"action": tb.action, "x": c2.x, "y": c2.y})
	return out
