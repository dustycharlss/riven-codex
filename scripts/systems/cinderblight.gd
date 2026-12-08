## Cinderblight runtime spread (batch 3). Gen places the crater and the seed; this
## slowly marks neighbouring surface tiles. No flash, no pulse, paused off-screen.
class_name Cinderblight
extends RefCounted

const BUFFER := 12
const INTERVAL_MIN := 8.0
const INTERVAL_MAX := 12.0
const RANGE_PX := 28.0 * 32.0   # about 28 tiles; paused farther away
const TINT := Color8(110, 62, 44)   # cap 246
const FILL := Color(TINT, 0.50)

static func resists(t: int) -> bool:
	return WorldGen.base_of(t) in [WorldGen.CUTSTONE, WorldGen.BEDROCK, WorldGen.EMBER_ORE, WorldGen.STONE, WorldGen.ICE, WorldGen.PLANK, WorldGen.AIR]

static func can_blight(w: World, c: Vector2i) -> bool:
	if w == null or w.gen == null:
		return false
	if c.x < 2 or c.y < 1 or c.x >= w.gen.width or c.y >= w.gen.height:
		return false
	if _buffered(w, c.x):
		return false
	if BaseBuild.protected(w, c):
		return false
	var t := w.get_tile(c)
	return t in [WorldGen.ASH_GRASS, WorldGen.ASH_SOIL, WorldGen.DIRT, WorldGen.LEAVES, WorldGen.TRUNK]

static func _buffered(w: World, x: int) -> bool:
	var g: WorldGen = w.gen
	if absi(x - g.spawn_cell.x) <= BUFFER:
		return true
	for st: Dictionary in g.structures:
		var typ := String(st.get("type", ""))
		if typ == "nave" and g._near(x, "nave", g.nave_half_w() + BUFFER):
			return true
		if typ == "trader_camp" and absi(x - int(st.get("center_x", 0))) <= BUFFER:
			return true
		if typ == "house":
			var x0 := int(st.get("x0", 0))
			var ww := int(st.get("w", WorldGen.HOUSE_W))
			if x >= x0 - BUFFER and x <= x0 + ww + BUFFER:
				return true
	return false

## Tick spread. Returns true if a new cell was marked.
static func tick(w: World, origin: Vector2, delta: float) -> bool:
	if w == null or w.gen == null or int(w.gen.settings.get("cinderblight")) <= 0:
		return false
	w.blight_t -= delta
	if w.blight_t > 0.0:
		return false
	var dens := clampi(int(w.gen.settings.get("cinderblight")), 0, 3)
	w.blight_t = lerpf(INTERVAL_MAX, INTERVAL_MIN, (dens - 1) / 2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = w.gen.settings.stream_seed("cinderblight_spread") + int(w.blight.size()) * 7919
	var candidates: Array = []
	for k: Variant in w.blight.keys():
		var p := String(k).split(",")
		if p.size() < 2:
			continue
		var c := Vector2i(int(p[0]), int(p[1]))
		if origin.distance_to(Vector2(c * World.TILE)) > RANGE_PX:
			continue
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + d
			if w.blight.has(w.herb_key(n)):
				continue
			if can_blight(w, n):
				candidates.append(n)
	if candidates.is_empty():
		return false
	var pick: Vector2i = candidates[rng.randi_range(0, candidates.size() - 1)]
	w.blight[w.herb_key(pick)] = true
	if w.herb_fx:
		w.herb_fx.queue_redraw()
	return true
