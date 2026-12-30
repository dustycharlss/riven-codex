## Finite, tile-based liquids. Each open cell holds 0..32 units of one liquid.
## Only active cells are simulated, in FIFO order, with a strict per-step budget.
class_name Liquids
extends RefCounted

const FULL := 32
const SHALLOW := 8
const WATER := 1
const LAVA := 2
const BUDGET := 192
const INTERVAL := 1.0 / 20.0
const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

var world: World
var ready := false
var suspended := false
var cells: Dictionary = {}       # Vector2i -> amount (water positive, lava negative)
var by_chunk: Dictionary = {}    # chunk -> {cell: true}
var active: Array[Vector2i] = []
var head := 0
var queued: Dictionary = {}
var changed := true
var last_updates := 0
var steps := 0
var _acc := 0.0
var _solid := PackedByteArray()

func _init(w: World) -> void:
	world = w

func reset() -> void:
	ready = false
	suspended = false
	cells.clear()
	by_chunk.clear()
	active.clear()
	head = 0
	queued.clear()
	changed = true
	_acc = 0.0
	_solid = PackedByteArray()

func ensure() -> void:
	if not ready and not suspended:
		initialize()

func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < world.gen.width and c.y < world.gen.height

func open(c: Vector2i) -> bool:
	if not inside(c):
		return false
	var id := world.gen.get_t(c.x, c.y)
	if id == WorldGen.AIR:
		return true
	if _solid.is_empty():
		_solid.resize(256)
		for i in 256:
			_solid[i] = 1 if GameData.is_solid(i) else 0
	return _solid[id & 255] == 0

func level(c: Vector2i) -> int:
	return absi(int(cells.get(c, 0)))

func kind(c: Vector2i) -> int:
	var v := int(cells.get(c, 0))
	return 0 if v == 0 else (WATER if v > 0 else LAVA)

static func chunk_of(c: Vector2i) -> Vector2i:
	return Vector2i(floori(float(c.x) / World.CHUNK), floori(float(c.y) / World.CHUNK))

func _put(c: Vector2i, amount: int, type: int) -> void:
	var k := chunk_of(c)
	if amount <= 0 or type == 0:
		if cells.has(c):
			cells.erase(c)
			if by_chunk.has(k):
				(by_chunk[k] as Dictionary).erase(c)
				if (by_chunk[k] as Dictionary).is_empty():
					by_chunk.erase(k)
			changed = true
		return
	cells[c] = amount if type == WATER else -amount
	if not by_chunk.has(k):
		by_chunk[k] = {}
	by_chunk[k][c] = true
	changed = true

func set_liquid(c: Vector2i, amount: int, type := WATER) -> void:
	ensure()
	if not open(c):
		return
	_put(c, clampi(amount, 0, FULL), type)
	wake_around(c)
	if world.gen.pool.has(c):
		world._repaint(c)

func wake(c: Vector2i) -> void:
	if inside(c) and not queued.has(c) and cells.has(c):
		queued[c] = true
		active.append(c)

func wake_around(c: Vector2i) -> void:
	wake(c)
	for d in DIRS:
		wake(c + d)

## Initialize from the water already in the world: open frost pools and enclosed still-water basins used for fishing.
## Broad uncontained fishing strips stay dry, so ordinary ground, roofs and the starter house are not flooded.
func initialize() -> void:
	reset()
	ready = true
	var g := world.gen
	for c: Vector2i in g.pool:
		var role := String(g.pool[c])
		if (role == "water_top" or role == "water_body") and open(c):
			_put(c, FULL, WATER)
	# Cache solidity once for the whole-world scan.
	var ww := g.width
	var hh := g.height
	var solid := PackedByteArray()
	solid.resize(ww * hh)
	var lut := PackedByteArray()
	lut.resize(256)
	for i in 256:
		lut[i] = 1 if GameData.is_solid(i) else 0
	for i in ww * hh:
		solid[i] = lut[g.tiles[i]]
	for y in range(2, hh - 1):
		var x := 1
		while x < ww - 1:
			if not _basin(Vector2i(x, y), solid):
				x += 1
				continue
			var b := x + 1
			while b < ww - 1 and _basin(Vector2i(b, y), solid):
				b += 1
			if b - x >= 3:
				var enclosed := solid[y * ww + x - 1] != 0 and solid[y * ww + b] != 0
				for xx in range(x, b):
					var c := Vector2i(xx, y)
					if cells.has(c):
						continue
					if enclosed and Fishing._basin_open(world, c):
						_put(c, FULL, WATER)
			x = b
	wake_unstable()
	changed = true
	if world.herb_fx:
		world.herb_fx.queue_redraw()

func _basin(c: Vector2i, solid: PackedByteArray) -> bool:
	var g := world.gen
	var i := c.y * g.width + c.x
	if solid[i] != 0 or solid[i + g.width] == 0 or solid[i - g.width] != 0:
		return false
	if world.back_walls.has(c) or world.house_back.has(c) or world.house_cells.has(c):
		return false
	if world.house_floor.has(c + Vector2i.DOWN):
		return false
	if not g.poi_cells.is_empty() and g.poi_cells.has(c):
		return false
	if g.pool.has(c) and Fishing._pool_water(world, c):
		return false
	return true

func wake_unstable() -> void:
	for c: Vector2i in cells:
		if unstable(c):
			wake(c)

func _fits(c: Vector2i, type: int) -> bool:
	return open(c) and (not cells.has(c) or kind(c) == type)

## Amount that would move from c to horizontal neighbour n.
func _side_amount(c: Vector2i, n: Vector2i, a: int, type: int) -> int:
	if not _fits(n, type):
		return 0
	var b := level(n)
	var diff := a - b
	if diff <= 0:
		return 0
	var down := n + Vector2i.DOWN
	if _fits(down, type) and level(down) < FULL:
		# Over an opening: pour across the edge, including a last single unit.
		return maxi(1, diff / 2)
	if diff >= 2:
		return diff / 2
	return 0

func unstable(c: Vector2i) -> bool:
	var a := level(c)
	if a <= 0:
		return false
	var type := kind(c)
	var down := c + Vector2i.DOWN
	if _fits(down, type) and level(down) < FULL:
		return true
	if _side_amount(c, c + Vector2i.LEFT, a, type) > 0 or _side_amount(c, c + Vector2i.RIGHT, a, type) > 0:
		return true
	for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT]:
		for k in range(1, 9):
			var n := c + d * k
			if not _fits(n, type):
				break
			if a - level(n) >= 2:
				return true
			if _can_fall(n, type):
				break
	return false

func pending() -> int:
	return queued.size()

func tick(delta: float) -> void:
	ensure()
	if not ready:
		return
	_acc += delta
	if _acc + 0.000001 < INTERVAL:
		return
	_acc = minf(_acc - INTERVAL, INTERVAL)
	step(BUDGET)

## One simulation step. At most `budget` active cells are examined; the rest wait for later steps.
func step(budget := BUDGET) -> int:
	ensure()
	var count := mini(budget, pending())
	var n := 0
	steps += 1
	while n < count and head < active.size():
		var c: Vector2i = active[head]
		head += 1
		queued.erase(c)
		n += 1
		_update(c)
	if head >= active.size():
		active.clear()
		head = 0
	elif head > 4096:
		active = active.slice(head)
		head = 0
	last_updates = n
	return n

func _move(c: Vector2i, n: Vector2i, amount: int, type: int) -> void:
	if amount <= 0:
		return
	_put(c, level(c) - amount, type)
	_put(n, level(n) + amount, type)
	if world.gen.pool.has(n):
		world._repaint(n)
	if world.gen.pool.has(c):
		world._repaint(c)

func _update(c: Vector2i) -> void:
	var a := level(c)
	if a <= 0:
		return
	var type := kind(c)
	if type == LAVA and steps % 2 == 0:
		wake(c)
		return   # lava is slower
	var moved := false
	var down := c + Vector2i.DOWN
	if _fits(down, type):
		var space := FULL - level(down)
		if space > 0:
			_move(c, down, mini(a, space), type)
			moved = true
	var a2 := level(c)
	# Gravity first: liquid only spreads sideways once it cannot fall any further.
	if a2 > 0 and not moved and not _can_fall(c, type):
		var first := Vector2i.LEFT if (steps + c.x + c.y) % 2 == 0 else Vector2i.RIGHT
		for d: Vector2i in [first, -first]:
			var n: Vector2i = c + d
			a2 = level(c)
			if a2 <= 0:
				break
			var amount := _side_amount(c, n, a2, type)
			if amount > 0:
				# Pouring over an edge: send at most half, except the last unit.
				if amount > a2 / 2 and a2 > 1:
					amount = a2 / 2
				_move(c, n, amount, type)
				moved = true
	if moved:
		wake_around(c)
		wake_around(down)
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT]:
			wake_around(c + d)
		if world.gen.pool.has(c):
			world._repaint(c)
	if _can_fall(c, type) or not _supported(c, type):
		wake(c)
	else:
		_level_span(c, type)

func _can_fall(c: Vector2i, type: int) -> bool:
	var down := c + Vector2i.DOWN
	return _fits(down, type) and level(down) < FULL

func _supported(c: Vector2i, type: int) -> bool:
	var down := c + Vector2i.DOWN
	if not _fits(down, type):
		return true
	if level(down) < FULL:
		return false
	# A full packet of falling liquid is not a floor for horizontal leveling.
	return not _can_fall(down, type)

## Flatten a short horizontal run so a settled pool has a level surface instead of a gradual slope.
func _level_span(c: Vector2i, type: int) -> void:
	if not _fits(c, type) or not _supported(c, type):
		return
	var span: Array[Vector2i] = [c]
	for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT]:
		for k in range(1, 9):
			var n := c + d * k
			# Falling liquid uses the adjacent pouring step; only supported liquid levels out horizontally.
			if not _fits(n, type) or not _supported(n, type):
				break
			span.append(n)
	var sum := 0
	var lo := FULL
	var hi := 0
	for n in span:
		var v := level(n)
		sum += v
		lo = mini(lo, v)
		hi = maxi(hi, v)
	if hi - lo <= 1:
		return
	var count := span.size()
	var q := sum / count
	var rem := sum % count
	var target: Dictionary = {}
	for n in span:
		target[n] = q
	# Keep extra single units where the water already is whenever possible.
	for n in span:
		if rem <= 0:
			break
		if level(n) > q:
			target[n] = q + 1
			rem -= 1
	if rem > 0:
		for n in span:
			if rem <= 0:
				break
			if int(target[n]) == q:
				target[n] = q + 1
				rem -= 1
	for n in span:
		var nv: int = target[n]
		if nv != level(n):
			_put(n, nv, type)
			if world.gen.pool.has(n):
				world._repaint(n)
			wake(n)
			wake(n + Vector2i.UP)
	for d2: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT]:
		var edge := c
		for k2 in range(1, 9):
			var n2 := c + d2 * k2
			if not target.has(n2):
				break
			edge = n2
		wake(edge)
		wake(edge + d2)

## Terrain changed: wake neighbouring liquid; a solid block placed into liquid displaces it into open neighbours.
func on_tile(c: Vector2i) -> void:
	if suspended:
		return
	ensure()
	if cells.has(c) and not open(c):
		var amount := level(c)
		var type := kind(c)
		_put(c, 0, 0)
		var order: Array[Vector2i] = [c + Vector2i.UP, c + Vector2i.LEFT, c + Vector2i.RIGHT, c + Vector2i.UP + Vector2i.LEFT, c + Vector2i.UP + Vector2i.RIGHT, c + Vector2i(0, -2)]
		for n in order:
			if amount <= 0:
				break
			if _fits(n, type):
				var take := mini(amount, FULL - level(n))
				if take > 0:
					_put(n, level(n) + take, type)
					amount -= take
					wake_around(n)
	wake_around(c)
	# Diagonal neighbours can now pour into the side neighbours.
	for d: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1)]:
		wake(c + d)
	changed = true

func total(type := 0) -> int:
	var sum := 0
	for c: Vector2i in cells:
		if type == 0 or kind(c) == type:
			sum += level(c)
	return sum

## Liquid at a world point, respecting partial levels.
func at_point(p: Vector2) -> int:
	if not ready:
		return 0
	var c := World.to_cell(p)
	var v := int(cells.get(c, 0))
	if v == 0:
		return 0
	var top := float((c.y + 1) * World.TILE - absi(v) * World.TILE / FULL)
	if p.y < top:
		return 0
	return WATER if v > 0 else LAVA

func surface_y(c: Vector2i) -> float:
	var top := c
	while kind(top + Vector2i.UP) == kind(c) and cells.has(top + Vector2i.UP):
		top += Vector2i.UP
	return float((top.y + 1) * World.TILE) - float(level(top) * World.TILE) / float(FULL)

func to_save() -> Dictionary:
	ensure()
	var water: Array = []
	var lava: Array = []
	var keys := cells.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for c: Vector2i in keys:
		var v: int = cells[c]
		var arr: Array = water if v > 0 else lava
		arr.append(c.y * world.gen.width + c.x)
		arr.append(absi(v))
	return {"version": 1, "full": FULL, "water": water, "lava": lava}

func from_save(data: Variant) -> void:
	if not data is Dictionary or not ((data as Dictionary).has("water") or (data as Dictionary).has("lava")):
		initialize()
		return
	reset()
	ready = true
	var d: Dictionary = data
	var full := maxi(1, int(d.get("full", FULL)))
	for pair in [["water", WATER], ["lava", LAVA]]:
		var raw: Variant = d.get(pair[0], [])
		if not raw is Array:
			continue
		var arr: Array = raw
		var i := 0
		while i + 1 < arr.size():
			var idx := int(arr[i])
			var amount := int(arr[i + 1])
			i += 2
			if idx < 0 or idx >= world.gen.width * world.gen.height:
				continue
			var c := Vector2i(idx % world.gen.width, idx / world.gen.width)
			if full != FULL:
				amount = int(round(float(amount) * FULL / float(full)))
			if amount > 0 and open(c):
				_put(c, mini(amount, FULL), int(pair[1]))
	wake_unstable()
	changed = true
	if world.herb_fx:
		world.herb_fx.queue_redraw()
