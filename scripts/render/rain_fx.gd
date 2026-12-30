## Visual Layer 5: bounded, pooled slanted rain. Every trajectory starts at the top of the world.
## Read-only with respect to the world, weather and gameplay random numbers.
class_name RainFX
extends Node2D

const SLANT := 0.375                # world units to the right per unit of fall
const MAX_DROPS := 120
const MAX_SPLASHES := 48
const NONE := 0
const GROUND := 1
const ROOF := 2
const WATER := 3
const SHELTER := 4
const BOUNDARY := 5
const LAVA := 6
const TAIL := Color(0.66, 0.75, 0.87, 0.42)
const BODY := Color(0.75, 0.83, 0.92, 0.68)
const HEAD := Color(0.82, 0.89, 0.96, 0.80)

var weather: Weather
var world: World
var rng := RandomNumberGenerator.new()

# Fixed pools: a single canvas node draws both.
var drop_origin := PackedFloat32Array()    # x at world y = 0
var drop_y := PackedFloat32Array()
var drop_speed := PackedFloat32Array()
var drop_length := PackedInt32Array()
var drop_hit := PackedFloat32Array()
var drop_kind := PackedInt32Array()
var drop_cell: Array[Vector2i] = []
var drop_active := PackedByteArray()
var drop_wait := PackedFloat32Array()
var drop_limit := PackedFloat32Array()

var splash_pos: Array[Vector2] = []
var splash_age := PackedFloat32Array()
var splash_kind := PackedInt32Array()
var splash_cell: Array[Vector2i] = []
var splash_side := PackedInt32Array()
var splash_cursor := 0

var _columns: Dictionary = {}
var _solid := PackedByteArray()
var _dirty := false
var _running := false
var _view := Rect2()
var _alpha := 1.0
var _gen_id := 0

var _t_y := 0.0
var _t_kind := NONE
var _t_cell := Vector2i.ZERO
var _t_side := 0

func _init() -> void:
	name = "RainFX"
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var m := CanvasItemMaterial.new()
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = m
	rng.seed = 190733
	drop_origin.resize(MAX_DROPS)
	drop_y.resize(MAX_DROPS)
	drop_speed.resize(MAX_DROPS)
	drop_hit.resize(MAX_DROPS)
	drop_wait.resize(MAX_DROPS)
	drop_limit.resize(MAX_DROPS)
	drop_length.resize(MAX_DROPS)
	drop_kind.resize(MAX_DROPS)
	drop_active.resize(MAX_DROPS)
	drop_cell.resize(MAX_DROPS)
	splash_pos.resize(MAX_SPLASHES)
	splash_age.resize(MAX_SPLASHES)
	splash_kind.resize(MAX_SPLASHES)
	splash_cell.resize(MAX_SPLASHES)
	splash_side.resize(MAX_SPLASHES)
	clear()

func bind(w: Weather, wd: World) -> void:
	if world != null and is_instance_valid(world) and world.tile_changed.is_connected(_on_tile_changed):
		world.tile_changed.disconnect(_on_tile_changed)
	weather = w
	world = wd
	if world != null:
		world.tile_changed.connect(_on_tile_changed)
		_gen_id = world.gen.get_instance_id()
	_solid.resize(256)
	for i in 256:
		_solid[i] = 1 if GameData.is_solid(i) else 0
	invalidate()
	clear()

func _on_tile_changed(c: Vector2i, _old: int, _new: int) -> void:
	_columns.erase(c.x)
	_dirty = true

func invalidate() -> void:
	_columns.clear()
	_dirty = true

func enabled() -> bool:
	return weather != null and is_instance_valid(weather) and world != null and is_instance_valid(world) \
		and Settings.weather_enabled and Settings.weather_visuals and not Settings.reduce_motion \
		and weather.sky_state in ["rain", "storm"]

func clear() -> void:
	drop_active.fill(0)
	drop_wait.fill(0.0)
	splash_kind.fill(NONE)
	splash_age.fill(0.0)
	_running = false
	visible = false
	queue_redraw()

func sync() -> void:
	if not enabled():
		if _running or visible:
			clear()

func is_blocking(c: Vector2i) -> bool:
	if c.x < 0 or c.x >= world.gen.width or c.y >= world.gen.height:
		return true
	if c.y < 0:
		return false
	var id := int(world.gen.tiles[c.y * world.gen.width + c.x])
	return _solid[id & 255] != 0

func column_top(cx: int) -> int:
	if _columns.has(cx):
		return int(_columns[cx])
	var top := world.gen.height
	if cx >= 0 and cx < world.gen.width:
		var idx := cx
		for cy in world.gen.height:
			if _solid[int(world.gen.tiles[idx]) & 255] != 0:
				top = cy
				break
			idx += world.gen.width
	_columns[cx] = top
	return top

func liquid_at(p: Vector2) -> int:
	var c := World.to_cell(p)
	if c.x < 0 or c.y < 0 or c.x >= world.gen.width or c.y >= world.gen.height:
		return 0
	var l := world.liquids
	if l == null or not l.ready or l.cells.is_empty():
		return 0
	var v := int(l.cells.get(c, 0))
	if v == 0:
		return 0
	var sy := float((c.y + 1) * World.TILE) - float(absi(v) * World.TILE) / float(Liquids.FULL)
	if p.y < sy:
		return 0
	return Liquids.WATER if v > 0 else Liquids.LAVA

## Open to the sky vertically and not occupied by terrain or liquid.
func open_point(p: Vector2) -> bool:
	var c := World.to_cell(p)
	if c.x < 0 or c.x >= world.gen.width or c.y >= world.gen.height:
		return false
	if c.y < 0:
		return true
	if c.y >= column_top(c.x):
		return false
	return liquid_at(p) == 0

func _result(y: float, kind: int, c: Vector2i, side := 0) -> void:
	_t_y = y
	_t_kind = kind
	_t_cell = c
	_t_side = side

## Exact grid traversal of x(y) = origin + SLANT * y, visiting every crossed cell boundary.
func _trace(origin: float, start_y: float, end_y: float) -> void:
	var y := start_y
	var world_bottom := float(world.gen.height * World.TILE)
	end_y = minf(end_y, world_bottom)
	if y < 0.0:
		y = 0.0
	if y >= end_y:
		_result(end_y, NONE, Vector2i.ZERO)
		return
	var x := origin + SLANT * y
	var cx := floori(x / World.TILE)
	var cy := floori(y / World.TILE)
	var l := world.liquids
	var has_liquid := l != null and l.ready and not l.cells.is_empty()
	# Cross the left world boundary before starting, if the rain enters from outside.
	if cx < 0 and SLANT > 0.0:
		var enter := -origin / SLANT
		if enter >= end_y:
			_result(end_y, BOUNDARY, Vector2i(cx, cy))
			return
		y = enter
		cy = floori(y / World.TILE)
		cx = 0
	var ww: int = world.gen.width
	var hh: int = world.gen.height
	var tiles: PackedByteArray = world.gen.tiles
	var liquid_cells: Dictionary = l.cells if has_liquid else {}
	while y < end_y:
		var c := Vector2i(cx, cy)
		if cx < 0 or cx >= ww or cy >= hh:
			_result(y, BOUNDARY, c)
			return
		if _solid[int(tiles[cy * ww + cx]) & 255] != 0:
			var below := Vector2i(cx, cy + 1)
			var roof := world.house_cells.has(c) or (cy + 1 < world.gen.height and not is_blocking(below))
			var vertical_entry := absf(y - float(cy * World.TILE)) < 0.001
			_result(y, ROOF if roof else GROUND, c, 0 if vertical_entry else -1)
			return
		var cover: int = _columns[cx] if _columns.has(cx) else column_top(cx)
		if cy >= cover:
			_result(y, SHELTER, c, -1)
			return
		var bottom := float((cy + 1) * World.TILE)
		var right := float((cx + 1) * World.TILE)
		var cross_x := (right - origin) / SLANT
		var next := maxf(y, minf(minf(bottom, cross_x), end_y))
		if has_liquid:
			var v := int(liquid_cells.get(c, 0))
			if v != 0:
				var sy := bottom - float(absi(v) * World.TILE) / float(Liquids.FULL)
				if y >= sy:
					_result(y, WATER if v > 0 else LAVA, c)
					return
				if sy < next or (sy == next and sy == bottom and sy < end_y):
					_result(sy, WATER if v > 0 else LAVA, c)
					return
		if next >= end_y:
			break
		# Advance integer cell coordinates across simultaneous corner crossings.
		if bottom <= next + 0.00001 and bottom <= cross_x + 0.00001:
			cy += 1
		if cross_x <= next + 0.00001:
			cx += 1
		y = next
	_result(end_y, BOUNDARY if end_y >= world_bottom else NONE, Vector2i.ZERO)

func trace_drop(origin: float, start_y: float = 0.0, end_y: float = -1.0) -> Dictionary:
	if end_y < 0.0:
		end_y = float(world.gen.height * World.TILE)
	_trace(origin, start_y, end_y)
	return {"position": Vector2(origin + SLANT * _t_y, _t_y), "kind": _t_kind, "cell": _t_cell, "side": _t_side}

func position_of(i: int) -> Vector2:
	return Vector2(drop_origin[i] + SLANT * drop_y[i], drop_y[i])

func capacity() -> int:
	var storm := weather != null and weather.sky_state == "storm"
	match RenderFX.tier():
		"low":
			return 44 if storm else 32
		"mobile":
			return 84 if storm else 64
	return 112 if storm else 88

func _trace_slot(i: int, start_y: float = 0.0) -> void:
	var limit := _view.end.y + 40.0
	_trace(drop_origin[i], start_y, limit)
	drop_hit[i] = _t_y
	drop_kind[i] = _t_kind
	drop_cell[i] = _t_cell
	drop_limit[i] = limit

func _spawn(i: int, initial: bool = false) -> void:
	drop_active[i] = 0
	drop_wait[i] = 0.0
	var top := maxf(_view.position.y, 0.0)
	var depth := maxf(_view.end.y - top, 1.0)
	var mid := top + depth * 0.5
	# Stratified lateral placement keeps the rain even without forming a visible grid.
	var n := maxi(capacity(), 1)
	var lane := float((i * 37) % n)
	var u := (lane + rng.randf()) / float(n)
	var left := _view.position.x - depth * SLANT * 0.5 - 12.0
	var span := _view.size.x + depth * SLANT + 24.0
	var xm := left + u * span
	drop_origin[i] = xm - SLANT * mid
	var biome := world.gen.biome_at(floori(xm / World.TILE))
	if biome == WorldGen.Biome.FROST or biome == WorldGen.Biome.PALEFEN:
		drop_wait[i] = 0.25
		return
	_trace_slot(i)
	var end := minf(drop_hit[i], _view.end.y)
	if end <= top + 2.0:
		drop_wait[i] = rng.randf_range(0.15, 0.45)
		return
	drop_length[i] = rng.randi_range(7, 11) + (2 if weather.sky_state == "storm" else 0)
	drop_speed[i] = rng.randf_range(155.0, 220.0) * (1.2 if weather.sky_state == "storm" else 1.0)
	if initial:
		drop_y[i] = rng.randf_range(top, end)
	else:
		drop_y[i] = top - float(drop_length[i]) - rng.randf_range(0.0, 35.0)
	drop_active[i] = 1

func add_splash(at: Vector2, kind: int, c: Vector2i, side: int = 0) -> void:
	if kind not in [GROUND, ROOF, WATER]:
		return
	var idx := -1
	for k in MAX_SPLASHES:
		var j := (splash_cursor + k) % MAX_SPLASHES
		if splash_kind[j] == NONE:
			idx = j
			break
	if idx < 0:
		return
	splash_cursor = (idx + 1) % MAX_SPLASHES
	splash_pos[idx] = at
	splash_age[idx] = 0.0
	splash_kind[idx] = kind
	splash_cell[idx] = c
	splash_side[idx] = side

func impact(i: int) -> void:
	if drop_kind[i] in [GROUND, ROOF, WATER]:
		var at := Vector2(drop_origin[i] + SLANT * drop_hit[i], drop_hit[i])
		var c := drop_cell[i]
		var side := 0
		if drop_kind[i] != WATER and absf(at.y - float(c.y * World.TILE)) > 0.01:
			side = -1
		if _view.grow(16.0).has_point(at):
			add_splash(at, drop_kind[i], c, side)
	drop_active[i] = 0

func _process(delta: float) -> void:
	if not enabled():
		sync()
		return
	if world == null or weather == null:
		return
	var parent := world.get_parent()
	if not parent is Main:
		return
	var m := parent as Main
	var size := HD.view_size(get_viewport())
	var center := world.to_local(m.lighting_center())
	advance(delta, Rect2(center - size * 0.5, size))

func advance(delta: float, view: Rect2) -> void:
	if not enabled():
		sync()
		return
	var initial := not _running
	var moved := false
	if not initial:
		moved = view.get_center().distance_to(_view.get_center()) > maxf(view.size.x, view.size.y) * 0.75
	if world.gen.get_instance_id() != _gen_id:
		_gen_id = world.gen.get_instance_id()
		invalidate()
		initial = true
	if moved:
		initial = true
	_view = view
	if initial:
		drop_active.fill(0)
		drop_wait.fill(0.0)
		splash_kind.fill(NONE)
		_running = true
	visible = true
	var dt := maxf(delta, 0.0)
	if weather.sky_prev in ["rain", "storm"]:
		_alpha = 1.0
	else:
		_alpha = clampf(weather.sky_fade, 0.0, 1.0)

	for j in MAX_SPLASHES:
		if splash_kind[j] != NONE:
			splash_age[j] += dt
			var life := 0.64 if splash_kind[j] == WATER else 0.38
			if splash_age[j] >= life or _dirty:
				splash_kind[j] = NONE

	var count := mini(capacity(), MAX_DROPS)
	for i in count:
		if initial:
			_spawn(i, true)
			continue
		if drop_active[i] == 0:
			drop_wait[i] -= dt
			if drop_wait[i] <= 0.0:
				_spawn(i)
			continue
		if _dirty or drop_limit[i] < _view.end.y + 1.0:
			_trace_slot(i)
		var previous := drop_y[i]
		var next := previous + drop_speed[i] * dt
		# Check the travelled segment as well, so changing water levels stop drops immediately.
		if next > 0.0:
			_trace(drop_origin[i], maxf(previous, 0.0), next)
			if _t_kind != NONE and _t_y <= drop_hit[i]:
				drop_hit[i] = _t_y
				drop_kind[i] = _t_kind
				drop_cell[i] = _t_cell
		if next >= drop_hit[i]:
			# Recheck a cached endpoint in case the water level has fallen since spawning.
			if drop_kind[i] in [WATER, LAVA] and liquid_at(Vector2(drop_origin[i] + SLANT * drop_hit[i], drop_hit[i])) == 0:
				_trace_slot(i)
				if next < drop_hit[i]:
					drop_y[i] = next
					continue
			drop_y[i] = drop_hit[i]
			impact(i)
			_spawn(i)
			continue
		drop_y[i] = next
		var p := position_of(i)
		if p.y > _view.end.y + 20.0 or p.x < _view.position.x - 120.0 or p.x > _view.end.x + 120.0:
			_spawn(i)
	for i in range(count, MAX_DROPS):
		drop_active[i] = 0
	_dirty = false
	queue_redraw()

func _quad(p: Vector2, size: Vector2, col: Color) -> void:
	draw_rect(Rect2(p, size), col)

func rect_open(p: Vector2, size: Vector2) -> bool:
	# Aligned single pixels lie entirely within one tile and cannot straddle a water surface.
	if size == Vector2.ONE and p == p.floor():
		return open_point(p + Vector2(0.5, 0.5))
	var e := size - Vector2(0.001, 0.001)
	return open_point(p) and open_point(p + Vector2(e.x, 0)) and open_point(p + Vector2(0, e.y)) and open_point(p + e)

func _air_pixel(p: Vector2, col: Color) -> void:
	if rect_open(p, Vector2.ONE):
		_quad(p, Vector2.ONE, col)

func _draw() -> void:
	if not enabled():
		return
	var bounds := _view.grow(16.0)
	for i in MAX_DROPS:
		if drop_active[i] == 0:
			continue
		var p := position_of(i)
		if not bounds.has_point(p):
			continue
		var length := drop_length[i]
		var hy := floori(p.y)
		var run_start := Vector2.ZERO
		var run_length := 0
		var run_col := Color.TRANSPARENT
		var dim := 0.65 if i % 3 == 0 else 1.0
		for j in range(length - 1, -1, -1):
			var py := hy - j
			var px := floori(drop_origin[i] + SLANT * (float(py) + 0.5))
			var at := Vector2(px, py)
			var allowed := float(py + 1) <= drop_hit[i] + 0.001 and open_point(at + Vector2(0.5, 0.5))
			var col := HEAD if j == 0 else (BODY if j < length * 0.6 else TAIL)
			col.a *= dim * _alpha
			if allowed and run_length > 0 and px == int(run_start.x) and py == int(run_start.y) + run_length and col == run_col:
				run_length += 1
				continue
			if run_length > 0:
				_quad(run_start, Vector2(1, run_length), run_col)
				run_length = 0
			if allowed:
				run_start = at
				run_length = 1
				run_col = col
		if run_length > 0:
			_quad(run_start, Vector2(1, run_length), run_col)

	for j in MAX_SPLASHES:
		var kind := splash_kind[j]
		if kind == NONE:
			continue
		var at := splash_pos[j]
		var age := splash_age[j]
		var c := splash_cell[j]
		var x := floori(at.x)
		var y := roundi(at.y)
		if kind == WATER:
			var u := clampf(age / 0.64, 0.0, 1.0)
			var col := Color(0.76, 0.87, 0.94, 0.78 * (1.0 - u * u) * _alpha)
			var r := 2 + int(u * 6.0)
			# A small expanding elliptical ring on the pond surface.
			for dx in range(-r, r + 1):
				var ax := absi(dx)
				if ax >= r - 1:
					_water_pixel(Vector2(x + dx, y + 1), col)
				else:
					_water_pixel(Vector2(x + dx, y), Color(col, col.a * 0.8))
					_water_pixel(Vector2(x + dx, y + (2 if r >= 4 else 1)), col)
			if u < 0.35:
				_air_pixel(Vector2(x - 1, y - 2), col)
				_air_pixel(Vector2(x + 1, y - 2), col)
		elif splash_side[j] != 0:
			var u := clampf(age / 0.38, 0.0, 1.0)
			var col := Color(0.73, 0.82, 0.91, 0.65 * (1.0 - u) * _alpha)
			var sx := c.x * World.TILE - 1
			_air_pixel(Vector2(sx, y), col)
			_air_pixel(Vector2(sx - 1 - int(u * 2.0), y - 2 - int(u * 2.0)), col)
		else:
			var u := clampf(age / 0.38, 0.0, 1.0)
			var col := Color(0.76, 0.84, 0.92, 0.82 * (1.0 - u * u) * _alpha)
			var frame := mini(int(u * 3.0), 2)
			if frame == 0:
				_air_pixel(Vector2(x - 1, y - 1), col)
				_air_pixel(Vector2(x, y - 1), col)
				_air_pixel(Vector2(x + 1, y - 1), col)
			elif frame == 1:
				_air_pixel(Vector2(x - 2, y - 2), col)
				_air_pixel(Vector2(x + 2, y - 2), col)
				_air_pixel(Vector2(x - 1, y - 1), Color(col, col.a * 0.7))
				_air_pixel(Vector2(x + 1, y - 1), Color(col, col.a * 0.7))
				_air_pixel(Vector2(x, y - 3), col)
			else:
				_air_pixel(Vector2(x - 3, y - 3), col)
				_air_pixel(Vector2(x + 3, y - 3), col)
				_air_pixel(Vector2(x - 3, y - 2), Color(col, col.a * 0.6))
				_air_pixel(Vector2(x + 3, y - 2), Color(col, col.a * 0.6))

func _water_pixel(p: Vector2, col: Color) -> void:
	if liquid_at(p + Vector2(0.5, 0.5)) == Liquids.WATER:
		var c := World.to_cell(p + Vector2(0.5, 0.5))
		if c.y <= column_top(c.x) and not is_blocking(c):
			_quad(p, Vector2.ONE, col)
