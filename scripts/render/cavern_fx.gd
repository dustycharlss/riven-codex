## Visual Layer 7: multi-depth cavern backdrop behind excavated underground air.
## Drawn in world space so local lights can catch the relief, and clipped below the surface horizon.
class_name CavernFX
extends Node2D

const FAR_PARALLAX := 0.09
const MIST_PARALLAX := 0.13
const MID_PARALLAX := 0.20
const MIST_DRIFT_SPEED := 2.4
const DUST_COUNT := 18

var world: World
var camera: Camera2D
var mist_drift := 0.0
var dust_time := 0.0
var _surface_tex: ImageTexture
var _surface_img: Image
var _far: Node2D
var _mist: Node2D
var _mid: Node2D
var _dust: Node2D
var _far_mat: ShaderMaterial
var _mid_mat: ShaderMaterial
var _mist_mat: ShaderMaterial
var _built_width := 0
var _zone_tex: ImageTexture
var _zone_img: Image
var _zone_key := ""
var _draw_key := ""

func _ready() -> void:
	z_index = -8
	z_as_relative = false
	_far = _layer("CavernFar", -8, "res://shaders/cavern_stack.gdshader")
	_mist = Node2D.new()
	_mist.name = "CavernMist"
	_far.add_child(_mist)
	_mid = Node2D.new()
	_mid.name = "CavernMid"
	_far.add_child(_mid)
	_far_mat = _far.material
	_mist_mat = _far_mat
	_mid_mat = _far_mat
	_far_mat.set_shader_parameter("far_tex", load("res://assets/hd/bg/cavern/far.png"))
	_far_mat.set_shader_parameter("mid_tex", load("res://assets/hd/bg/cavern/mid.png"))
	_far_mat.set_shader_parameter("organic_far_tex", load("res://assets/hd/bg/cavern/organic_far.png"))
	_far_mat.set_shader_parameter("organic_mid_tex", load("res://assets/hd/bg/cavern/organic_mid.png"))
	_far_mat.set_shader_parameter("far_parallax", FAR_PARALLAX)
	_far_mat.set_shader_parameter("mist_parallax", MIST_PARALLAX)
	_far_mat.set_shader_parameter("mid_parallax", MID_PARALLAX)
	_dust = Node2D.new()
	_dust.name = "CavernDust"
	_dust.z_index = -6
	_dust.z_as_relative = false
	_dust.draw.connect(_draw_dust)
	add_child(_dust)

func _layer(node_name: String, z: int, shader_path: String) -> Node2D:
	var n := Node2D.new()
	n.name = node_name
	n.z_index = z
	n.z_as_relative = false
	n.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var mat := ShaderMaterial.new()
	mat.shader = load(shader_path)
	n.material = mat
	n.draw.connect(_draw_layer.bind(n))
	add_child(n)
	return n

func _draw_layer(n: Node2D) -> void:
	if camera == null or world == null or world.gen == null:
		return
	var view := HD.view_size(get_viewport())
	var origin := camera.global_position - view * 0.5
	var rect := Rect2(origin - Vector2(8, 8), view + Vector2(16, 16))
	var x0 := clampi(int(floor(rect.position.x / World.TILE)), 0, world.gen.width - 1)
	var x1 := clampi(int(ceil(rect.end.x / World.TILE)), 0, world.gen.width - 1)
	var min_surface := 9999
	for x in range(x0, x1 + 1):
		min_surface = mini(min_surface, int(world.gen.surface[x]))
	var top := float(min_surface + 1) * World.TILE
	if rect.end.y <= top:
		return
	if rect.position.y < top:
		rect.size.y -= top - rect.position.y
		rect.position.y = top
	n.draw_rect(rect, Color.WHITE)

static func advance_drift(drift: float, delta: float, comfort: bool) -> float:
	if comfort or delta <= 0.0:
		return drift
	return fposmod(drift + MIST_DRIFT_SPEED * delta, 4096.0)

static func depth_tint(depth_tiles: float, biome: int) -> Color:
	var shallow := Color(1.0, 0.96, 0.90)
	var deep := Color(0.86, 0.90, 1.04)
	var crystal := Color(0.82, 0.96, 1.06)
	var ember := Color(1.06, 0.90, 0.78)
	var t := clampf(depth_tiles / 28.0, 0.0, 1.0)
	var c := shallow.lerp(deep, t)
	if biome == WorldGen.Biome.FROST:
		c = c.lerp(crystal, 0.35 + 0.25 * t)
	elif depth_tiles > 16.0:
		c = c.lerp(ember, clampf((depth_tiles - 16.0) / 24.0, 0.0, 0.55))
	elif biome == WorldGen.Biome.CUTSTONE:
		c = c.lerp(Color(1.02, 0.94, 0.86), 0.25)
	return c

func _rebuild_surface() -> void:
	if world == null or world.gen == null or world.gen.width <= 0:
		return
	if _surface_img == null or _built_width != world.gen.width:
		_built_width = world.gen.width
		_surface_img = Image.create(_built_width, 1, false, Image.FORMAT_RF)
		_surface_tex = null
	var changed := _surface_tex == null
	for x in _built_width:
		var s := float(world.gen.surface[x])
		var prev := _surface_img.get_pixel(x, 0).r
		if absf(prev - s / 255.0) > 0.0001:
			_surface_img.set_pixel(x, 0, Color(s / 255.0, 0, 0))
			changed = true
	if _surface_tex == null:
		_surface_tex = ImageTexture.create_from_image(_surface_img)
	elif changed:
		_surface_tex.update(_surface_img)


static func is_special_kind(kind: String) -> bool:
	return kind in ["cabin", "shrine", "vault", "rescue", "ruin", "nave", "cistern", "stillvault"]

func special_zone_at(c: Vector2i) -> bool:
	if world == null or world.gen == null:
		return false
	var gen := world.gen
	if not gen.poi_cells.is_empty() and gen.poi_cells.has(c):
		return is_special_kind(String(gen.poi_cells[c]))
	for st: Dictionary in gen.structures:
		var kind := String(st.get("type", ""))
		if kind not in ["nave", "cistern", "stillvault"]:
			continue
		if not st.has("x0") or not st.has("x1"):
			continue
		if c.x < int(st["x0"]) or c.x > int(st["x1"]):
			continue
		var floor_y := int(st.get("floor_y", c.y))
		var clear := int(st.get("clear", 8))
		if c.y >= floor_y - clear - 2 and c.y <= floor_y + 1:
			return true
	return false

func _rebuild_zones() -> void:
	if world == null or world.gen == null:
		return
	var gen := world.gen
	var key := "%d:%d:%d:%d" % [gen.width, gen.height, gen.poi_cells.size(), gen.structures.size()]
	if _zone_tex != null and key == _zone_key:
		return
	_zone_key = key
	_zone_img = Image.create(gen.width, gen.height, false, Image.FORMAT_RGBA8)
	_zone_img.fill(Color(0, 0, 0, 1))
	for c: Vector2i in gen.poi_cells.keys():
		if is_special_kind(String(gen.poi_cells[c])) and c.x >= 0 and c.y >= 0 and c.x < gen.width and c.y < gen.height:
			_zone_img.set_pixel(c.x, c.y, Color(1, 0, 0, 1))
	for st: Dictionary in gen.structures:
		var kind := String(st.get("type", ""))
		if kind not in ["nave", "cistern", "stillvault"] or not st.has("x0") or not st.has("x1"):
			continue
		var floor_y := int(st.get("floor_y", 0))
		var clear := int(st.get("clear", 8))
		for x in range(int(st["x0"]), int(st["x1"]) + 1):
			for y in range(floor_y - clear - 2, floor_y + 2):
				if x >= 0 and y >= 0 and x < gen.width and y < gen.height:
					_zone_img.set_pixel(x, y, Color(1, 0, 0, 1))
	if _zone_tex == null:
		_zone_tex = ImageTexture.create_from_image(_zone_img)
	else:
		_zone_tex.update(_zone_img)
	_far_mat.set_shader_parameter("zone_tex", _zone_tex)
	_far_mat.set_shader_parameter("zone_size", Vector2(gen.width, gen.height))

func _process(delta: float) -> void:
	if world == null or world.gen == null or camera == null:
		return
	_rebuild_surface()
	_rebuild_zones()
	var comfort := Settings.comfort()
	mist_drift = advance_drift(mist_drift, delta, comfort)
	if not comfort:
		dust_time += delta
	var cam := camera.global_position
	var cx := clampi(int(cam.x / World.TILE), 0, world.gen.width - 1)
	var depth_tiles := maxf(0.0, cam.y / World.TILE - float(world.gen.surface[cx]))
	var tint := depth_tint(depth_tiles, world.gen.biome_at(cx))
	_far_mat.set_shader_parameter("surface_tex", _surface_tex)
	_far_mat.set_shader_parameter("world_width", float(world.gen.width * World.TILE))
	_far_mat.set_shader_parameter("tint", tint)
	_far_mat.set_shader_parameter("cam_x", cam.x)
	_far_mat.set_shader_parameter("cam_y", cam.y)
	_far_mat.set_shader_parameter("drift", mist_drift)
	var key := "%s|%s|%s|%s" % [cam, mist_drift, tint, dust_time]
	if key != _draw_key:
		_draw_key = key
		_far.queue_redraw()
		_dust.queue_redraw()

func _draw_dust() -> void:
	if camera == null or world == null or world.gen == null:
		return
	var view := HD.view_size(get_viewport())
	var cam := camera.global_position
	var origin := cam - view * 0.5
	for i in DUST_COUNT:
		var px := origin.x + fposmod(float(i * 97) + dust_time * (4.0 + float(i % 3)), view.x)
		var py := origin.y + fposmod(float(i * 53) + sin(dust_time * 0.4 + float(i)) * 6.0, view.y)
		var cx := clampi(int(px / World.TILE), 0, world.gen.width - 1)
		var horizon := float(world.gen.surface[cx] + 1) * World.TILE
		if py < horizon + 8.0:
			continue
		_dust.draw_rect(Rect2(Vector2(px, py), Vector2(2, 2)), Color(0.78, 0.72, 0.62, 0.28))
