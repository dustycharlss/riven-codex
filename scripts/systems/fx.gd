## Small shared visual helpers. No camera effects live here on purpose (GDD: Camera).
class_name FX
extends RefCounted

static var _radial: Dictionary = {}

static func radial_texture(size: int) -> Texture2D:
	if _radial.has(size):
		return _radial[size]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = size
	t.height = size
	_radial[size] = t
	return t
