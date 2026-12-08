# ui_skin.gd: Squid, refine step 4. Drop-in texture skin for UiKit.make_theme() (creator, pause menu, front end).
# Fern: copy to res://scripts/ui/ui_skin.gd and change the last line of UiKit.make_theme() to
#     return preload("res://scripts/ui/ui_skin.gd").apply(th)
# Everything is a StyleBoxTexture over res://assets/ui/ pieces, steady states only (hover is a small value step, no animation).
# Primary (brass) buttons: b.theme_type_variation = &"PrimaryButton".   Text colours follow the shared UI palette (STYLE_RULES §10).
extends RefCounted

const UI := "res://assets/ui/"
const CREAM := Color("f1e4c4")
const CREAM_S := Color("c8b48e")
const CREAM_D := Color("8a7458")
const INK := Color("120c18")
const BRASS_HI := Color("f2d27e")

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
	# secondary buttons (plum) for Button / OptionButton, margin 6
	for t in ["Button", "OptionButton"]:
		th.set_stylebox("normal", t, tex_box("button_40x40_normal", 6))
		th.set_stylebox("hover", t, tex_box("button_40x40_hover", 6))
		th.set_stylebox("pressed", t, tex_box("button_40x40_pressed", 6))
		th.set_stylebox("hover_pressed", t, tex_box("button_40x40_pressed", 6))
		th.set_stylebox("disabled", t, tex_box("button_40x40_disabled", 6))
		th.set_stylebox("focus", t, tex_box("focus_ring", 4))
		th.set_color("font_color", t, CREAM)
		th.set_color("font_hover_color", t, CREAM)
		th.set_color("font_pressed_color", t, BRASS_HI)
		th.set_color("font_hover_pressed_color", t, BRASS_HI)
		th.set_color("font_focus_color", t, CREAM)
		th.set_color("font_disabled_color", t, CREAM_D)
	# toggle buttons that stay selected (e.g. a chosen preset) can use the selected piece
	th.set_type_variation(&"SelectedButton", &"Button")
	th.set_stylebox("normal", &"SelectedButton", tex_box("button_40x40_selected", 6))
	th.set_stylebox("hover", &"SelectedButton", tex_box("button_40x40_selected", 6))
	# primary (brass), margin 6, ink text
	th.set_type_variation(&"PrimaryButton", &"Button")
	th.set_stylebox("normal", &"PrimaryButton", tex_box("button_96x40_normal", 6))
	th.set_stylebox("hover", &"PrimaryButton", tex_box("button_96x40_hover", 6))
	th.set_stylebox("pressed", &"PrimaryButton", tex_box("button_96x40_pressed", 6))
	th.set_stylebox("hover_pressed", &"PrimaryButton", tex_box("button_96x40_pressed", 6))
	th.set_stylebox("disabled", &"PrimaryButton", tex_box("button_96x40_disabled", 6))
	for c in ["font_color", "font_hover_color", "font_focus_color"]: th.set_color(c, &"PrimaryButton", INK)
	th.set_color("font_pressed_color", &"PrimaryButton", CREAM)
	th.set_color("font_hover_pressed_color", &"PrimaryButton", CREAM)
	# CheckBox: plain row (no button box), 16 px icons
	var empty := StyleBoxEmpty.new(); empty.content_margin_left = 2; empty.content_margin_right = 4
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: th.set_stylebox(s, "CheckBox", empty)
	th.set_stylebox("focus", "CheckBox", tex_box("focus_ring", 4))
	th.set_icon("checked", "CheckBox", HD.tex(UI + "checkbox_16_on.png"))
	th.set_icon("unchecked", "CheckBox", HD.tex(UI + "checkbox_16_off.png"))
	th.set_icon("checked_disabled", "CheckBox", HD.tex(UI + "checkbox_16_on_disabled.png"))
	th.set_icon("unchecked_disabled", "CheckBox", HD.tex(UI + "checkbox_16_off_disabled.png"))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]: th.set_color(c, "CheckBox", CREAM)
	th.set_color("font_disabled_color", "CheckBox", CREAM_D)
	# LineEdit: field 9-slice, margin 6
	th.set_stylebox("normal", "LineEdit", tex_box("field_9s_24_normal", 6, -1, -1, -1, Vector4(7, 4, 7, 4)))
	th.set_stylebox("focus", "LineEdit", tex_box("field_9s_24_focus", 6, -1, -1, -1, Vector4(7, 4, 7, 4)))
	th.set_stylebox("read_only", "LineEdit", tex_box("field_9s_24_disabled", 6, -1, -1, -1, Vector4(7, 4, 7, 4)))
	th.set_color("font_color", "LineEdit", CREAM)
	th.set_color("font_placeholder_color", "LineEdit", CREAM_D)
	th.set_color("caret_color", "LineEdit", BRASS_HI)
	th.set_color("selection_color", "LineEdit", Color("7a4e1c"))
	# Panels: the shared frame (16 px margin) for Panel/PanelContainer; the inset well for sub-groups
	th.set_stylebox("panel", "Panel", tex_box("panel_9s_48", 16, -1, -1, -1, Vector4(16, 16, 16, 16)))
	th.set_stylebox("panel", "PanelContainer", tex_box("panel_9s_48", 16, -1, -1, -1, Vector4(16, 16, 16, 16)))
	th.set_type_variation(&"InsetPanel", &"PanelContainer")
	th.set_stylebox("panel", &"InsetPanel", tex_box("inset_9s_24", 6, -1, -1, -1, Vector4(6, 6, 6, 6)))
	# VScrollBar: track + grabber, texture margins L4 T6 R4 B6; content margins 6 give the bar its 12 px width (0 would hide it)
	th.set_stylebox("scroll", "VScrollBar", tex_box("scroll_track_9s_12x24", 4, 6, 4, 6, Vector4(6, 6, 6, 6)))
	th.set_stylebox("grabber", "VScrollBar", tex_box("scroll_grabber_9s_12x24_normal", 4, 6, 4, 6, Vector4(6, 6, 6, 6)))
	th.set_stylebox("grabber_highlight", "VScrollBar", tex_box("scroll_grabber_9s_12x24_hover", 4, 6, 4, 6, Vector4(6, 6, 6, 6)))
	th.set_stylebox("grabber_pressed", "VScrollBar", tex_box("scroll_grabber_9s_12x24_pressed", 4, 6, 4, 6, Vector4(6, 6, 6, 6)))
	th.set_color("font_color", "Label", CREAM)
	RenderFX.cap_theme(th)
	return th

# helpers for code that sets per-button overrides today (character_creator.gd tab row + chosen option):
#   b.add_theme_stylebox_override("normal", UiSkin.selected() if k == t else UiSkin.normal())
static func selected() -> StyleBoxTexture: return tex_box("button_40x40_selected", 6)
static func normal() -> StyleBoxTexture: return tex_box("button_40x40_normal", 6)
