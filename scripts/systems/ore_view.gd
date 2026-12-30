## High-contrast ore silhouettes on the visible first layers of the ground. Deep buried ore stays hidden.
extends Node2D

var world: World
var _focus := Vector2i(-9999, -9999)
var _cells: Array = []
var _dirty := true
var _t := 0.0
var _anim := 0.0
var _comfort := false

func _ready() -> void:
	z_index = 2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var m := CanvasItemMaterial.new()
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = m
	world.tile_changed.connect(func(_c, _o, _n): _dirty = true)

func refresh() -> void:
	_dirty = true

func visible_ore() -> Array:
	return _cells

func _process(delta: float) -> void:
	if world == null or world.gen == null or world.gen.width <= 0:
		return
	var p := get_tree().get_first_node_in_group("player") as Node2D
	var f := World.to_cell(p.global_position) if p else Vector2i.ZERO
	_t += delta
	_anim += delta
	var comfort := Settings.comfort()
	if _dirty or f != _focus or comfort != _comfort:
		_comfort = comfort
		_focus = f
		_dirty = false
		_cells.clear()
		for y in range(maxi(0, f.y - 20), mini(world.gen.height, f.y + 21)):
			for x in range(maxi(0, f.x - 32), mini(world.gen.width, f.x + 33)):
				var id := world.gen.get_t(x, y)
				if id == WorldGen.EMBER_ORE or id == WorldGen.PALEGLEAM:
					var c := Vector2i(x, y)
					var lv := DarkWalls.level_at(world.gen, x, y) if DarkWalls.enabled else 1
					if lv < 3:
						_cells.append([c, id, lv])
		queue_redraw()
	elif not comfort and _anim >= 0.2:
		_anim = 0.0
		if not _cells.is_empty():
			queue_redraw()

func _poly(o: Vector2, pts: Array, col: Color) -> void:
	var a := PackedVector2Array()
	for p: Vector2 in pts:
		a.append(o + p)
	draw_colored_polygon(a, col)

func _outline(o: Vector2, pts: Array, col: Color, width := 4.0) -> void:
	var a := PackedVector2Array()
	for p: Vector2 in pts:
		a.append(o + p)
	a.append(o + pts[0])
	draw_polyline(a, col, width, false)

func _draw() -> void:
	for rec: Array in _cells:
		var c: Vector2i = rec[0]
		var o := Vector2(c * World.TILE)
		var alpha := 1.0 if int(rec[2]) <= 1 else 0.72
		var dark := Color(0.055, 0.04, 0.07, 0.95 * alpha)
		var main: Color
		var light: Color
		var shade: Color
		if int(rec[1]) == WorldGen.EMBER_ORE:
			main = Color8(245, 119, 40)
			light = Color8(255, 220, 112)
			shade = Color8(190, 61, 25)
		else:
			main = Color8(92, 218, 205)
			light = Color8(210, 255, 235)
			shade = Color8(40, 139, 155)
		main.a = alpha
		light.a = alpha
		shade.a = alpha
		var shapes: Array
		if int(rec[1]) == WorldGen.EMBER_ORE:
			shapes = [
				[Vector2(5, 12), Vector2(10, 5), Vector2(18, 5), Vector2(22, 11), Vector2(18, 18), Vector2(9, 19)],
				[Vector2(19, 23), Vector2(24, 16), Vector2(29, 20), Vector2(28, 28), Vector2(20, 29), Vector2(16, 26)],
				[Vector2(4, 24), Vector2(8, 21), Vector2(13, 24), Vector2(12, 29), Vector2(5, 28)]]
		else:
			shapes = [
				[Vector2(6, 26), Vector2(4, 14), Vector2(10, 7), Vector2(15, 15), Vector2(14, 27)],
				[Vector2(14, 27), Vector2(14, 10), Vector2(21, 3), Vector2(27, 11), Vector2(25, 27)],
				[Vector2(26, 27), Vector2(26, 19), Vector2(30, 16), Vector2(30, 27)]]
		for sh: Array in shapes:
			_outline(o, sh, dark, 4.0)
			_poly(o, sh, main)
			var center := Vector2.ZERO
			for q: Vector2 in sh:
				center += q
			center = (center / float(sh.size())).round()
			_poly(o, [sh[0], sh[1], center, sh[sh.size() - 1]], shade)
			_poly(o, [sh[1], sh[2], center], light)
		# Subtle glint: a small steady star in Comfort mode; otherwise it gently changes size.
		var phase := fmod(_t * 0.7 + float(posmod(c.x * 7 + c.y * 13, 11)) / 11.0, 1.0)
		var arm := 2.0 if Settings.comfort() else 2.0 + roundf(maxf(0.0, sin(phase * TAU)) * 2.0)
		var g := o + (Vector2(13, 10) if int(rec[1]) == WorldGen.EMBER_ORE else Vector2(21, 10))
		var gc := Color(1.0, 0.98, 0.86, alpha)
		draw_rect(Rect2(g - Vector2(arm, 0), Vector2(arm * 2 + 1, 1)), gc)
		draw_rect(Rect2(g - Vector2(0, arm), Vector2(1, arm * 2 + 1)), gc)
