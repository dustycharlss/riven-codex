## Crisp pixel rendering of the liquid grid, limited to the visible area. Visual state only.
extends Node2D

var world: World
var _focus := Vector2i(-9999, -9999)
var _t := 1.5

const WATER_COLORS := [
	Color(0.32, 0.76, 0.74, 0.46),
	Color(0.20, 0.64, 0.71, 0.53),
	Color(0.12, 0.49, 0.66, 0.60),
	Color(0.10, 0.35, 0.59, 0.67),
	Color(0.12, 0.23, 0.49, 0.72),
	Color(0.14, 0.16, 0.40, 0.76),
]
const GRADIENT_STEPS := [Vector2(0, 12), Vector2(12, 24), Vector2(24, 36), Vector2(36, 52), Vector2(52, 76)]
const UNIFORMS := ["shallow_color", "upper_color", "middle_color", "lower_color", "deep_color", "bottom_color"]

var water_view: MeshInstance2D
var water_material: ShaderMaterial
var _reflections := PackedColorArray()
var _has_water := false
var _reflection_key := Vector3(INF, INF, INF)
var _main: Node

static func advance(t: float, delta: float, comfort: bool) -> float:
	if comfort or delta <= 0.0:
		return t
	return t + delta

static func depth_color(depth: float) -> Color:
	var col: Color = WATER_COLORS[0]
	for i in GRADIENT_STEPS.size():
		var a: float = GRADIENT_STEPS[i].x
		var b: float = GRADIENT_STEPS[i].y
		col = col.lerp(WATER_COLORS[i + 1], smoothstep(a, b, maxf(depth, 0.0)))
	return col

## Sky reflection colours and the cooler band beneath them, derived from the sky.
static func reflection_palette(t: float, cover := Vector2.ZERO) -> PackedColorArray:
	var sky := SkyAtmosphere.sky_palette(t, cover)
	var twi := SkyAtmosphere.twilight(t)
	var night := WorldClock.night_amount(t)
	var base := Color("#b9e5df").lerp(Color("#526d9c"), night)
	var warm := sky[2]
	var primary := base.lerp(sky[1].lerp(sky[2], 0.35), 0.35)
	primary = primary.lerp(warm, twi * 0.88 * (1.0 - clampf(cover.x + cover.y, 0.0, 1.0) * 0.65))
	var secondary := Color("#75b9c5").lerp(Color("#354d80"), night)
	secondary = secondary.lerp(sky[1], 0.25 + twi * 0.68 * (1.0 - clampf(cover.x + cover.y, 0.0, 1.0) * 0.65))
	primary.a = 1.0
	secondary.a = 1.0
	return PackedColorArray([primary, secondary])

func _ready() -> void:
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	water_view = MeshInstance2D.new()
	water_view.name = "Water"
	water_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	water_material = ShaderMaterial.new()
	water_material.shader = preload("res://shaders/water_depth.gdshader")
	water_view.material = water_material
	for i in WATER_COLORS.size():
		water_material.set_shader_parameter(UNIFORMS[i], WATER_COLORS[i])
	water_material.set_shader_parameter("anim_time", _t)
	add_child(water_view)
	if world != null:
		_main = world.get_parent()

func _update_reflections() -> void:
	if water_material == null or world == null:
		return
	var t := world.clock_s if world.clock_s >= 0.0 else 120.0
	var cover := Vector2.ZERO
	if _main is Main:
		t = (_main as Main).clock.clock_s
		cover = SkyAtmosphere.coverage((_main as Main).weather)
	var key := Vector3(floorf(t * 10.0), cover.x, cover.y)
	if key == _reflection_key:
		return
	_reflection_key = key
	var pal := reflection_palette(t, cover)
	if pal != _reflections:
		_reflections = pal
		water_material.set_shader_parameter("reflection_color", pal[0])
		water_material.set_shader_parameter("reflection_alt", pal[1])

func _process(delta: float) -> void:
	if world == null or world.liquids == null:
		return
	var next := advance(_t, delta, Settings.comfort())
	if next != _t:
		_t = next
		if _has_water and water_material != null:
			water_material.set_shader_parameter("anim_time", _t)
	var p := get_tree().get_first_node_in_group("player")
	var f := World.to_cell((p as Node2D).global_position) if p else Vector2i.ZERO
	if world.liquids.changed or f != _focus:
		_focus = f
		world.liquids.changed = false
		queue_redraw()
	if _has_water:
		_update_reflections()

func _bank_distance(c: Vector2i, dir: Vector2i) -> float:
	var l := world.liquids
	for k in range(1, 4):
		var n := c + dir * k
		if not l.inside(n):
			return float((k - 1) * World.TILE)
		if world.is_solid_cell(n):
			return float((k - 1) * World.TILE)
		if l.kind(n) != Liquids.WATER:
			return 128.0
	return 128.0

func _draw() -> void:
	_has_water = false
	if world == null or world.liquids == null or not world.liquids.ready:
		if water_view != null:
			water_view.mesh = null
		return
	var l := world.liquids
	var f := _focus
	if f.x == -9999:
		f = Vector2i.ZERO
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var columns := {}
	for cy in range(floori(float(f.y - 20) / 16.0), floori(float(f.y + 20) / 16.0) + 1):
		for cx in range(floori(float(f.x - 32) / 16.0), floori(float(f.x + 32) / 16.0) + 1):
			var k := Vector2i(cx, cy)
			if not l.by_chunk.has(k):
				continue
			for c: Vector2i in l.by_chunk[k]:
				if absi(c.x - f.x) > 32 or absi(c.y - f.y) > 20:
					continue
				var amount := l.level(c)
				if amount <= 0:
					continue
				var type := l.kind(c)
				# Undisturbed full frost-pool cells keep the original pond art.
				if type == Liquids.WATER and amount == Liquids.FULL and Fishing._pool_water(world, c):
					var role := String(world.gen.pool[c])
					if role == "water_top" or role == "water_body":
						continue
				var h := amount * World.TILE / Liquids.FULL
				var pos := Vector2(c.x * World.TILE, (c.y + 1) * World.TILE - h)
				if type == Liquids.LAVA:
					var body := Color8(215, 78, 28, 235)
					var lip := Color8(255, 190, 75, 255)
					var shade := Color8(238, 119, 38, 235)
					draw_rect(Rect2(pos, Vector2(World.TILE, h)), body)
					if l.kind(c + Vector2i.UP) != type:
						draw_rect(Rect2(pos, Vector2(World.TILE, mini(2, h))), lip)
					elif h >= 4:
						var ox := posmod(c.x * 11 + c.y * 7, 20)
						draw_rect(Rect2(pos + Vector2(ox + 2, mini(h - 1, 8 + posmod(c.y * 5, 12))), Vector2(6, 1)), shade)
					continue

				if not columns.has(c):
					var top := c
					for i in world.gen.height:
						if l.kind(top + Vector2i.UP) != Liquids.WATER:
							break
						top += Vector2i.UP
					var bottom := c
					for i in world.gen.height:
						if l.kind(bottom + Vector2i.DOWN) != Liquids.WATER:
							break
						bottom += Vector2i.DOWN
					var sy := float((top.y + 1) * World.TILE - l.level(top) * World.TILE / Liquids.FULL)
					var fy := float((bottom.y + 1) * World.TILE) if world.is_solid_cell(bottom + Vector2i.DOWN) else 1000000.0
					var exposure := 1.0
					if top.x >= 0 and top.x < world.gen.width and top.y > int(world.gen.surface[top.x]) + 3:
						exposure = 0.0
					var info := Vector3(sy, fy, exposure)
					for yy in range(top.y, bottom.y + 1):
						columns[Vector2i(c.x, yy)] = info
				var col: Vector3 = columns[c]
				var surface := l.kind(c + Vector2i.UP) != Liquids.WATER
				var dl := _bank_distance(c, Vector2i.LEFT)
				var dr := _bank_distance(c, Vector2i.RIGHT)
				var flags := 0
				if surface:
					flags |= 1
				if dl == 0.0:
					flags |= 2
				if dr == 0.0:
					flags |= 4
				if world.is_solid_cell(c + Vector2i.DOWN):
					flags |= 8
				var lift := 0.0
				var above := c + Vector2i.UP
				if surface and l.inside(above) and not world.is_solid_cell(above) and l.kind(above) == 0:
					lift = 1.0
				var start := verts.size()
				for corner in [Vector2(0, -lift), Vector2(World.TILE, -lift), Vector2(World.TILE, h), Vector2(0, h)]:
					var v: Vector2 = pos + (corner as Vector2)
					verts.append(v)
					uvs.append(Vector2(float(flags), v.y - col.x))
					var lx := 128.0 if dl >= 128.0 else minf(128.0, dl + corner.x)
					var rx := 128.0 if dr >= 128.0 else minf(128.0, dr + float(World.TILE) - corner.x)
					colors.append(Color(lx / 128.0, rx / 128.0, clampf(col.y - v.y, 0.0, 128.0) / 128.0, col.z))
				for idx in [0, 1, 2, 0, 2, 3]:
					indices.append(start + int(idx))

	_has_water = not verts.is_empty()
	if water_view != null:
		if _has_water:
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			arrays[Mesh.ARRAY_COLOR] = colors
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			water_view.mesh = mesh
			water_material.set_shader_parameter("anim_time", _t)
			_update_reflections()
		else:
			water_view.mesh = null
