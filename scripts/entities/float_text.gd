## Rising combat text (PARRY +2, DODGE +1, damage). Small and local, never screen-wide.
extends Node2D

var text := ""
var color := Color.WHITE
var life := 0.9
var _t := 0.0

func _ready() -> void:
	z_index = 30

func _process(delta: float) -> void:
	_t += delta
	position.y -= 18.0 * delta
	if _t >= life:
		queue_free()
	queue_redraw()

func _draw() -> void:
	var a := clampf(1.0 - _t / life, 0.0, 1.0)
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	draw_string_outline(font, Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 2, Color(0, 0, 0, a * 0.8))
	draw_string(font, Vector2(-w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(RenderFX.ui_col(color), a))
