## High-contrast ore silhouettes on the visible first layers of the ground. Deep buried ore stays hidden.
extends Node2D

var world: World
var _focus := Vector2i(-9999, -9999)
var _cells: Array = []
var _dirty := true
var _t := 0.0
var _anim := 0.0
var _comfort := false
var _diffuse: Texture2D
var _normal: Texture2D
var _lit: CanvasTexture
var _lit_mat: ShaderMaterial
var _flat_mat: CanvasItemMaterial
var _tier_lit := true
var _ambient: CanvasModulate
var _crystal_glow: Node2D


func _ready() -> void:
	z_index = 2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_diffuse = load("res://assets/hd/ore/ore_64.png")
	_normal = load("res://assets/hd/ore/ore_64_n.png")
	_lit = CanvasTexture.new()
	_lit.diffuse_texture = _diffuse
	_lit.normal_texture = _normal
	_lit.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_lit.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	_lit_mat = ShaderMaterial.new()
	_lit_mat.shader = preload("res://shaders/ore_lit.gdshader")
	_flat_mat = CanvasItemMaterial.new()
	_flat_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_sync_material()
	world.tile_changed.connect(func(_c, _o, _n): _dirty = true)
	_crystal_glow = Node2D.new()
	_crystal_glow.name = "CrystalGlow"
	_crystal_glow.z_index = -1
	_crystal_glow.show_behind_parent = true
	var glow_mat := CanvasItemMaterial.new()
	glow_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_crystal_glow.material = glow_mat
	_crystal_glow.draw.connect(_draw_crystal_glow)
	_crystal_glow.add_to_group("crystal_glow")
	add_child(_crystal_glow)

func _sync_material() -> void:
	var lit: bool = RenderFX.features().normals
	if _ambient == null or not is_instance_valid(_ambient):
		var parent := world.get_parent()
		if parent != null:
			for n in parent.get_children():
				if n is CanvasModulate:
					_ambient = n as CanvasModulate
					break
	if _ambient != null:
		var c := _ambient.color
		_lit_mat.set_shader_parameter("ambient", Vector3(c.r, c.g, c.b))
	if material == null or lit != _tier_lit:
		_tier_lit = lit
		material = _lit_mat if lit else _flat_mat
		queue_redraw()

func ore_texture() -> Texture2D:
	return _lit if _tier_lit else _diffuse

func refresh() -> void:
	_dirty = true

func visible_ore() -> Array:
	return _cells

func _process(delta: float) -> void:
	if world == null or world.gen == null or world.gen.width <= 0:
		return
	var p := get_tree().get_first_node_in_group("player") as Node2D
	var f := World.to_cell(p.global_position) if p else Vector2i.ZERO
	_sync_material()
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
		if _crystal_glow:
			_crystal_glow.queue_redraw()
	elif not comfort and _anim >= 0.2:
		_anim = 0.0
		if not _cells.is_empty():
			queue_redraw()
			if _crystal_glow:
				_crystal_glow.queue_redraw()

func _draw() -> void:
	var tex := ore_texture()
	for rec: Array in _cells:
		var c: Vector2i = rec[0]
		var o := Vector2(c * World.TILE)
		var alpha := 1.0 if int(rec[2]) <= 1 else 0.72
		var ember := int(rec[1]) == WorldGen.EMBER_ORE
		var half := tex.get_width() * 0.5
		draw_texture_rect_region(tex, Rect2(o, Vector2(World.TILE, World.TILE)),
			Rect2(0.0 if ember else half, 0.0, half, tex.get_height()), Color(1, 1, 1, alpha))
		# Subtle glint: a small steady star in Comfort mode; otherwise it gently changes size.
		var phase := fmod(_t * 0.7 + float(posmod(c.x * 7 + c.y * 13, 11)) / 11.0, 1.0)
		var arm := 2.0 if Settings.comfort() else 2.0 + roundf(maxf(0.0, sin(phase * TAU)) * 2.0)
		var g := o + (Vector2(12, 9) if ember else Vector2(18, 8))
		var gc := Color(1.0, 0.98, 0.86, alpha)
		draw_rect(Rect2(g - Vector2(arm, 0), Vector2(arm * 2 + 1, 1)), gc)
		draw_rect(Rect2(g - Vector2(0, arm), Vector2(1, arm * 2 + 1)), gc)

func _draw_crystal_glow() -> void:
	if _crystal_glow == null:
		return
	var on: bool = bool(RenderFX.features().bloom) and Settings.bloom_amt() > 0.01
	_crystal_glow.visible = on
	if not on:
		return
	var halo := RenderFX.soft_halo_texture()
	for rec: Array in _cells:
		if int(rec[1]) != WorldGen.PALEGLEAM:
			continue
		var c: Vector2i = rec[0]
		var alpha := 1.0 if int(rec[2]) <= 1 else 0.72
		var shimmer := crystal_shimmer(_t, c, Settings.comfort())
		var size := 48.0
		var centre := Vector2(c * World.TILE) + Vector2(World.TILE, World.TILE) * 0.5
		_crystal_glow.draw_texture_rect(halo, Rect2(centre - Vector2(size, size) * 0.5, Vector2(size, size)), false, Color(0.58, 0.84, 1.0, 0.18 * Settings.bloom_amt() * alpha * shimmer))

static func crystal_shimmer(t: float, cell: Vector2i, comfort: bool) -> float:
	if comfort:
		return 1.0
	var phase := fmod(t * 0.45 + float(posmod(cell.x * 5 + cell.y * 9, 13)) / 13.0, 1.0)
	return 0.88 + 0.12 * (0.5 + 0.5 * sin(phase * TAU))
