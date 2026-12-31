# ui_skin.gd: Ground-up Riven Codex UI kit skin driven directly by res://data/ui_kit.json.
# All 9-slice margins, axis_stretch modes (TILE vs STRETCH), and 1x/2x twin textures via HD.tex()
# come from data/ui_kit.json as the single source of truth. Grayscale masks tint via shaders/ui_tint_mask.gdshader.
class_name UiSkin
extends RefCounted

const KIT := "res://assets/ui/kit/"
const UI := "res://assets/ui/"
const MANIFEST_PATH := "res://data/ui_kit.json"
const TINT_SHADER_PATH := "res://shaders/ui_tint_mask.gdshader"

const CREAM := Color("f4ebd4")
const CREAM_S := Color("beaa8a")
const CREAM_D := Color("827c8a")
const INK := Color("1c1420")
const SEPIA := Color("3a2c22")
const BRASS_HI := Color("dfb464")

static var _manifest: Dictionary = {}   # filename -> asset entry dict
static var _tint_mat: ShaderMaterial = null
static var _tint_connected := false

static func manifest() -> Dictionary:
	if _manifest.is_empty():
		var raw := FileAccess.get_file_as_string(MANIFEST_PATH)
		if raw != "":
			var parsed: Variant = JSON.parse_string(raw)
			if parsed is Dictionary and parsed.has("assets"):
				for a: Dictionary in parsed["assets"]:
					_manifest[String(a.get("file", ""))] = a
	return _manifest

static func entry(file_name: String) -> Dictionary:
	var key := file_name if file_name.ends_with(".png") else file_name + ".png"
	return manifest().get(key, {})

static func kit_tex(name: String) -> Texture2D:
	var key := name if name.ends_with(".png") else name + ".png"
	return HD.tex(KIT + key)

static func tint_material() -> ShaderMaterial:
	if _tint_mat == null:
		var sh := load(TINT_SHADER_PATH) as Shader
		_tint_mat = ShaderMaterial.new()
		_tint_mat.shader = sh
		sync_tint()
	if not _tint_connected and Settings != null:
		_tint_connected = true
		if not Settings.ui_theme_changed.is_connected(sync_tint):
			Settings.ui_theme_changed.connect(sync_tint)
	return _tint_mat

static func sync_tint() -> void:
	if _tint_mat != null and Settings != null:
		_tint_mat.set_shader_parameter("accent_color", Settings.ui_accent_color())

static func kit_box(name: String, pad := Vector4(10, 6, 10, 6), pressed_sink := false, tint := false) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = kit_tex(name)
	var e := entry(name)
	var ns: Variant = e.get("nine_slice_1x", null)
	if ns is Dictionary:
		sb.texture_margin_left = float(ns.get("left", 0))
		sb.texture_margin_top = float(ns.get("top", 0))
		sb.texture_margin_right = float(ns.get("right", 0))
		sb.texture_margin_bottom = float(ns.get("bottom", 0))
	var stretch := String(e.get("godot_axis_stretch", "STRETCH"))
	if stretch == "TILE":
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	else:
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	var top_pad := pad.y + (1.0 if pressed_sink else 0.0)     # +1 lu = +2 px at 2x
	var bot_pad := maxf(0.0, pad.w - (1.0 if pressed_sink else 0.0))
	sb.content_margin_left = pad.x
	sb.content_margin_top = top_pad
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = bot_pad
	if tint and Settings != null:
		sb.modulate_color = Settings.ui_accent_color()
	return sb

static func make_nine_patch(name: String, tinted := false) -> NinePatchRect:
	var np := NinePatchRect.new()
	np.texture = kit_tex(name)
	np.mouse_filter = Control.MOUSE_FILTER_IGNORE
	np.set_anchors_preset(Control.PRESET_FULL_RECT)
	var e := entry(name)
	var ns: Variant = e.get("nine_slice_1x", null)
	if ns is Dictionary:
		np.patch_margin_left = int(ns.get("left", 0))
		np.patch_margin_top = int(ns.get("top", 0))
		np.patch_margin_right = int(ns.get("right", 0))
		np.patch_margin_bottom = int(ns.get("bottom", 0))
	var stretch := String(e.get("godot_axis_stretch", "STRETCH"))
	var mode := NinePatchRect.AXIS_STRETCH_MODE_TILE if stretch == "TILE" else NinePatchRect.AXIS_STRETCH_MODE_STRETCH
	np.axis_stretch_horizontal = mode
	np.axis_stretch_vertical = mode
	if tinted:
		np.self_modulate = Settings.ui_accent_color() if Settings != null else BRASS_HI
		if Settings != null:
			var on_np := func():
				if is_instance_valid(np):
					np.self_modulate = Settings.ui_accent_color()
			Settings.ui_theme_changed.connect(on_np)
			np.tree_exiting.connect(func():
				if Settings.ui_theme_changed.is_connected(on_np):
					Settings.ui_theme_changed.disconnect(on_np))
	return np

static func tex_box(name: String, l: int, t: int = -1, r: int = -1, b: int = -1, pad := Vector4(6, 4, 6, 4)) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = HD.tex(UI + name + ".png")
	if t < 0: t = l
	if r < 0: r = l
	if b < 0: b = t
	sb.texture_margin_left = l; sb.texture_margin_top = t; sb.texture_margin_right = r; sb.texture_margin_bottom = b
	sb.content_margin_left = pad.x; sb.content_margin_top = pad.y; sb.content_margin_right = pad.z; sb.content_margin_bottom = pad.w
	return sb

static func apply(th: Theme) -> Theme:
	sync_tint()
	var text_col := Settings.ui_text_color(CREAM) if Settings != null else CREAM
	var accent := Settings.ui_accent_color() if Settings != null else BRASS_HI

	# Stone buttons (default for Button / OptionButton / PrimaryButton)
	var btn_pad := Vector4(12, 8, 12, 8)
	for t in ["Button", "OptionButton"]:
		th.set_stylebox("normal", t, kit_box("btn_plate_stone_normal", btn_pad, false))
		th.set_stylebox("hover", t, kit_box("btn_plate_stone_focused", btn_pad, false))
		th.set_stylebox("pressed", t, kit_box("btn_plate_stone_pressed", btn_pad, true))
		th.set_stylebox("hover_pressed", t, kit_box("btn_plate_stone_pressed", btn_pad, true))
		th.set_stylebox("disabled", t, kit_box("btn_plate_stone_disabled", btn_pad, false))
		th.set_stylebox("focus", t, kit_box("btn_focus_glow_mask", Vector4(0, 0, 0, 0), false, true))
		th.set_color("font_color", t, text_col)
		th.set_color("font_hover_color", t, text_col)
		th.set_color("font_pressed_color", t, CREAM_S)
		th.set_color("font_hover_pressed_color", t, CREAM_S)
		th.set_color("font_focus_color", t, text_col)
		th.set_color("font_disabled_color", t, CREAM_D)

	# Wood buttons (Back and Save & Quit per Dustin's spec)
	th.set_type_variation(&"WoodButton", &"Button")
	th.set_stylebox("normal", &"WoodButton", kit_box("btn_plate_wood_normal", btn_pad, false))
	th.set_stylebox("hover", &"WoodButton", kit_box("btn_plate_wood_focused", btn_pad, false))
	th.set_stylebox("pressed", &"WoodButton", kit_box("btn_plate_wood_pressed", btn_pad, true))
	th.set_stylebox("hover_pressed", &"WoodButton", kit_box("btn_plate_wood_pressed", btn_pad, true))
	th.set_stylebox("disabled", &"WoodButton", kit_box("btn_plate_wood_disabled", btn_pad, false))
	th.set_stylebox("focus", &"WoodButton", kit_box("btn_focus_glow_mask", Vector4(0, 0, 0, 0), false, true))
	for c in ["font_color", "font_hover_color", "font_focus_color"]:
		th.set_color(c, &"WoodButton", text_col)
	th.set_color("font_pressed_color", &"WoodButton", CREAM_S)
	th.set_color("font_hover_pressed_color", &"WoodButton", CREAM_S)
	th.set_color("font_disabled_color", &"WoodButton", CREAM_D)

	# Selected & Primary variations (keep compatibility with character_creator.gd)
	th.set_type_variation(&"SelectedButton", &"Button")
	th.set_stylebox("normal", &"SelectedButton", kit_box("btn_plate_stone_focused", btn_pad, false))
	th.set_stylebox("hover", &"SelectedButton", kit_box("btn_plate_stone_focused", btn_pad, false))
	th.set_type_variation(&"PrimaryButton", &"Button")
	th.set_stylebox("normal", &"PrimaryButton", kit_box("btn_plate_stone_focused", btn_pad, false))
	th.set_stylebox("hover", &"PrimaryButton", kit_box("btn_plate_stone_focused", btn_pad, false))
	th.set_stylebox("pressed", &"PrimaryButton", kit_box("btn_plate_stone_pressed", btn_pad, true))
	th.set_stylebox("hover_pressed", &"PrimaryButton", kit_box("btn_plate_stone_pressed", btn_pad, true))
	th.set_stylebox("disabled", &"PrimaryButton", kit_box("btn_plate_stone_disabled", btn_pad, false))
	for c in ["font_color", "font_hover_color", "font_focus_color"]:
		th.set_color(c, &"PrimaryButton", text_col)
	th.set_color("font_pressed_color", &"PrimaryButton", CREAM_S)
	th.set_color("font_hover_pressed_color", &"PrimaryButton", CREAM_S)

	# CheckBox (28x28 at 1x)
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 4; empty.content_margin_right = 6; empty.content_margin_top = 4; empty.content_margin_bottom = 4
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		th.set_stylebox(s, "CheckBox", empty)
	th.set_stylebox("focus", "CheckBox", kit_box("selection_outline_mask_9s", Vector4(4, 4, 4, 4), false, true))
	th.set_icon("checked", "CheckBox", kit_tex("checkbox_on"))
	th.set_icon("unchecked", "CheckBox", kit_tex("checkbox_off"))
	th.set_icon("checked_disabled", "CheckBox", kit_tex("checkbox_disabled"))
	th.set_icon("unchecked_disabled", "CheckBox", kit_tex("checkbox_disabled"))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		th.set_color(c, "CheckBox", text_col)
	th.set_color("font_disabled_color", "CheckBox", CREAM_D)

	# CheckButton (56x28 toggle switch at 1x)
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		th.set_stylebox(s, "CheckButton", empty)
	th.set_stylebox("focus", "CheckButton", kit_box("selection_outline_mask_9s", Vector4(4, 4, 4, 4), false, true))
	th.set_icon("checked", "CheckButton", kit_tex("toggle_on"))
	th.set_icon("unchecked", "CheckButton", kit_tex("toggle_off"))
	th.set_icon("checked_disabled", "CheckButton", kit_tex("toggle_disabled"))
	th.set_icon("unchecked_disabled", "CheckButton", kit_tex("toggle_disabled"))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		th.set_color(c, "CheckButton", text_col)
	th.set_color("font_disabled_color", "CheckButton", CREAM_D)

	# HSlider (textured track + tinted fill + knob)
	th.set_stylebox("slider", "HSlider", kit_box("slider_track_9s", Vector4(6, 5, 6, 5)))
	th.set_stylebox("grabber_area", "HSlider", kit_box("slider_fill_mask_9s", Vector4(6, 5, 6, 5), false, true))
	th.set_stylebox("grabber_area_highlight", "HSlider", kit_box("slider_fill_mask_9s", Vector4(6, 5, 6, 5), false, true))
	th.set_icon("grabber", "HSlider", kit_tex("slider_knob_normal"))
	th.set_icon("grabber_highlight", "HSlider", kit_tex("slider_knob_pressed"))
	th.set_icon("grabber_disabled", "HSlider", kit_tex("slider_knob_normal"))

	# LineEdit
	th.set_stylebox("normal", "LineEdit", kit_box("panel_inset_9s", Vector4(8, 5, 8, 5)))
	th.set_stylebox("focus", "LineEdit", kit_box("selection_outline_mask_9s", Vector4(8, 5, 8, 5), false, true))
	th.set_stylebox("read_only", "LineEdit", kit_box("panel_inset_9s", Vector4(8, 5, 8, 5)))
	th.set_color("font_color", "LineEdit", text_col)
	th.set_color("font_placeholder_color", "LineEdit", CREAM_D)
	th.set_color("caret_color", "LineEdit", accent)
	th.set_color("selection_color", "LineEdit", Color(accent.r, accent.g, accent.b, 0.35))

	# Panels (all TILE on both axes via data/ui_kit.json)
	var dark_panel := kit_box("panel_darkstone_9s", Vector4(14, 14, 14, 14))
	th.set_stylebox("panel", "Panel", dark_panel)
	th.set_stylebox("panel", "PanelContainer", dark_panel)
	th.set_type_variation(&"ParchmentPanel", &"PanelContainer")
	th.set_stylebox("panel", &"ParchmentPanel", kit_box("panel_parchment_9s", Vector4(14, 14, 14, 14)))
	th.set_type_variation(&"InsetPanel", &"PanelContainer")
	th.set_stylebox("panel", &"InsetPanel", kit_box("panel_inset_9s", Vector4(8, 8, 8, 8)))

	# VScrollBar (TILE)
	th.set_stylebox("scroll", "VScrollBar", kit_box("scrollbar_track_9s", Vector4(5, 8, 5, 8)))
	th.set_stylebox("grabber", "VScrollBar", kit_box("scrollbar_thumb_normal_9s", Vector4(5, 8, 5, 8)))
	th.set_stylebox("grabber_highlight", "VScrollBar", kit_box("scrollbar_thumb_pressed_9s", Vector4(5, 8, 5, 8)))
	th.set_stylebox("grabber_pressed", "VScrollBar", kit_box("scrollbar_thumb_pressed_9s", Vector4(5, 8, 5, 8)))

	th.set_color("font_color", "Label", text_col)
	RenderFX.cap_theme(th)
	return th

static func selected() -> StyleBoxTexture:
	return kit_box("btn_plate_stone_focused", Vector4(10, 6, 10, 6))

static func normal() -> StyleBoxTexture:
	return kit_box("btn_plate_stone_normal", Vector4(10, 6, 10, 6))
