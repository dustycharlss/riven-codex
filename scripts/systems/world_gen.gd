## Seeded, deterministic world generator (Terraria-style column surface + caves).
## Same seed + same GEN_VERSION => identical tiles. Pure data: no nodes.
class_name WorldGen
extends RefCounted

const GEN_VERSION := 13  # 13: four underground points of interest (Milestone 1, Pois; own stream, older worlds keep their terrain); 12: noise-perturbed soil / stone boundary + mixed transition tiles (batch 10 blend; own streams, older worlds keep their terrain); 11: Pale Fen reach + Stillvault for The Veilwick (own streams; older worlds keep their terrain); 10: mandatory frost cistern for the Rimelock (own stream; older worlds keep their terrain); 9: first-cave ember vein on Scarce/Harsh + Cinderblight crater (own streams; off/classic tiles match 8); 8: seeded Gulth chests (a read-only post-pass: terrain is the same as 7); 7: big round clumpy canopies (worlds made at <= 6 keep the old trees, see WorldSettings.gen_version); 3: mandatory nave + starter house; 4: nave +X of spawn, sized by ArenaSpec; 5: 32 px tiles; 6: 8x5 house, ash soil
const CANOPY_VERSION := 7   # first gen_version with the 3-5 tall clumpy canopies
const CHEST_VERSION := 8    # first gen_version with worldgen chests (older worlds keep their terrain and get none)
const NINE_VERSION := 9     # first-cave Scarce vein + Cinderblight crater (older worlds keep their terrain)
const TEN_VERSION := 10     # frost cistern for the Rimelock (older worlds keep their terrain)
const ELEVEN_VERSION := 11  # Pale Fen + Stillvault (older worlds keep their terrain)
const TWELVE_VERSION := 12  # batch 10: ragged soil / stone boundary + mixed transition band (older worlds keep their terrain)
const THIRTEEN_VERSION := 13  # Milestone 1: underground points of interest (Pois)
const STREAM_VERSION := 5   # feeds the noise sub-seeds: kept at 5 so v5 (32 px) saves keep their terrain under v6
## 32 px grid (Chaz, 2026-11-30): the world keeps its PIXEL size, so tile counts halve. Noise is sampled in
## 16 px-tile units (x * K) so terrain shapes match the 16 px build in pixels and old saves line up.
const K := 2
enum { AIR, DIRT, ASH_GRASS, STONE, CUTSTONE, TRUNK, LEAVES, EMBER_ORE, BEDROCK, ICE, PLANK, ASH_SOIL }
# Pale Fen tiles sit after the back-wall / ruin atlas ids (12-17) so existing tile ids stay put.
const FEN_GRASS := 18
const FEN_PEAT := 19
const PALEGLEAM := 20
## Batch 10 mixed transition tiles (gen 12+): drawn as the dominant material with blobs of the other; mining one gives the
## dominant material's item (data/blocks.json). base_of() maps one to its dominant id for systems keyed on dirt / stone.
const DIRT_STONE := 21   # dirt with stone
const STONE_DIRT := 22   # stone with dirt
const PEAT_STONE := 23   # fen peat with stone
const STONE_PEAT := 24   # stone with fen peat
const MIXED := {DIRT_STONE: DIRT, STONE_DIRT: STONE, PEAT_STONE: FEN_PEAT, STONE_PEAT: STONE}
const MIX_MINOR := {DIRT_STONE: STONE, STONE_DIRT: DIRT, PEAT_STONE: STONE, STONE_PEAT: FEN_PEAT}
static func base_of(id: int) -> int:
	return int(MIXED.get(id, id))
enum Biome { ASHWOOD, CUTSTONE, FROST, PALEFEN }
const BIOME_NAMES := ["Ashwood", "Cutstone", "Frost", "Pale Fen"]
## Per-biome density (World Creation): None / Low / Normal / High. Normal (2) reproduces the classic mix exactly:
## Ashwood / Cutstone scale their band widths after the same rng draws; Frost scales the reach count and width.
const DENSITY_NAMES := ["None", "Low", "Normal", "High"]
const BAND_DENSITY := [0.0, 0.55, 1.0, 1.7]
const FROST_WIDTH := [0.0, 0.6, 1.0, 1.5]

var seed_value: int = 0
var width: int = 0
var height: int = 0
var tiles := PackedByteArray()
var surface := PackedInt32Array()   # first solid row per column (at generation time)
var biome := PackedByteArray()      # per column
var spawn_cell := Vector2i.ZERO
var settings: WorldSettings
var frost := PackedByteArray()      # per column: 1 = frost reach (Chaz: ice post-pass; no separate biome band)
var palefen := PackedByteArray()    # per column: 1 = Pale Fen reach (batch 7; gen 11+)
var ice_report := {}
var ice_pass := true
var pool := {}                      # Vector2i -> "top" | "body" | "sheet_e" | "sheet_w" | "water_top" | "water_body"
var pool_join := {}                 # cave wall cell beside a pool row -> "l" | "l_low" | "r" | "r_low"
var frost_props := {}               # air cell -> "icicles_small" | "icicles_large" | "shrub" | "rime_rock" (decor, passable)
var palefen_props := {}             # air cell -> "reeds" | "veil_moss" (decor, passable)
var herb_props := {}                # air cell -> ashsprig | rimefrond | cinderspore (gatherable, passable)
var blight_cells := {}              # surface cells marked Cinderblight at gen (overlay; spread is saved on the world)
var latchwright_cell := Vector2i(-1, -1)  # bound Latchwright air cell (prop, no tile write)
var starter_vein: Array = []        # four ember-ore cells of the guaranteed Scarce/Harsh vein (tests / shots)
var chests: Array = []              # [{"cell", "kind": ruin|cave|deep, "biome", "loot": {gulth, items, recipe, card}}]
var poi_cells := {}                 # gen 13+: Vector2i -> room kind over each room footprint (kept dry)
var pois: Array = []                # gen 13+: underground rooms (Pois.place)
var poi_chests: Array = []          # gen 13+: the cabin and vault chests (same shape as chests)
var structures: Array = []          # [{"type": "trader_camp"|"ruin"|"nave"|"house", "cell": Vector2i, ...}]
const NAVE_W := 32                  # BOSS_01.md §4: 32 wide, 12 clear, closed box, flat floor
const NAVE_CLEAR := 12
const HOUSE_W := 8   # 256 x 160 px outside (Chaz, Squid's house8x5 mock); interior 6x4: bed, chest, bench
const HOUSE_H := 5   # 4 wall rows (2-tile door + lintel + 1) + plank roof
const MIN_TUNNEL := 2   # cave air runs are at least 2 tiles (64 px) tall: the ~52 px hero fits

func idx(x: int, y: int) -> int:
	return y * width + x

func get_t(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= width or y >= height:
		return BEDROCK
	return tiles[y * width + x]

func set_t(x: int, y: int, v: int) -> void:
	if x < 0 or y < 0 or x >= width or y >= height:
		return
	tiles[y * width + x] = v

## Back-compat helper: classic settings at a given size.
func generate(p_seed: int, w: int = 400, h: int = 110) -> void:
	var st := WorldSettings.make(p_seed)
	st.width = w
	st.height = h
	generate_with(st)

## Fully settings-driven generation. Each subsystem draws from its own RNG/noise stream.
func generate_with(st: WorldSettings) -> void:
	settings = st
	seed_value = st.seed_value
	width = st.width
	height = st.height
	tiles = PackedByteArray()
	tiles.resize(width * height)
	surface.resize(width)
	biome.resize(width)
	palefen.resize(width)
	palefen.fill(0)
	palefen_props.clear()
	structures.clear()
	_place_biomes(_rng("biomes"))
	_shape_surface()
	_fill_columns()
	_carve_caves()
	_min_tunnel_height()
	_place_ore()
	_decorate(_rng("structures"))
	_place_nave(_rng("nave"))          # mandatory, never scaled by structure density
	_place_traders(_rng("traders"))
	_bedrock(_rng("bedrock"))
	_make_spawn()
	_place_house()                      # mandatory starter house, west of the spawn valley
	_min_tunnel_height()                # again after structure fills (never touches floors / surface crust)
	if settings.gen_version >= CANOPY_VERSION:
		_prune_canopies()               # structures cleared their lots: drop crowns left over them / cut off from a trunk
	if ice_pass:
		_place_ice(_rng("ice"))           # post-pass, own stream: adds ice only, never reshuffles the terrain above
	if settings.gen_version >= TEN_VERSION:
		_place_cistern(_rng("cistern"))    # mandatory frost cistern, own stream; older worlds keep their terrain
		if settings.gen_version >= CANOPY_VERSION:
			_prune_canopies()              # the cistern lot may have cut a crown the earlier prune missed
	if settings.gen_version >= ELEVEN_VERSION:
		_place_palefen(_rng("palefen"))        # Pale Fen reach, own stream; older worlds keep their terrain
		_place_vault(_rng("stillvault"))       # mandatory Stillvault, own stream
		if settings.gen_version >= CANOPY_VERSION:
			_prune_canopies()
	if settings.gen_version >= TWELVE_VERSION:
		_blend_layers()                       # batch 10: own noise streams, soil / stone only; older worlds keep their terrain
	chests.clear()
	if settings.gen_version >= CHEST_VERSION:
		_place_chests(_rng("chests"))     # last, own stream, reads tiles only: the terrain is unchanged by chests
	herb_props.clear()
	_place_herbs(_rng("herbs"))           # own stream, air props only: tiles and checksum stay unchanged
	if settings.gen_version >= ELEVEN_VERSION:
		_place_veil_moss(_rng("veil_moss"))  # own stream, air props only: tiles and checksum stay unchanged
	starter_vein.clear()
	blight_cells.clear()
	latchwright_cell = Vector2i(-1, -1)
	if settings.gen_version >= NINE_VERSION:
		_place_starter_vein(_rng("starter_vein"))
		_place_cinderblight(_rng("cinderblight"))
	_place_latchwright(_rng("latchwright"))   # air prop only: tiles and checksum stay unchanged
	pois.clear()
	poi_chests.clear()
	poi_cells.clear()
	if settings.gen_version >= THIRTEEN_VERSION:
		Pois.place(self, _rng("pois"))   # Milestone 1: own stream, carved into solid rock beside caves

func _rng(stream: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = settings.stream_seed(stream)
	return r

func _sseed(stream: String) -> int:
	return settings.stream_seed(stream)

func _noise(s: int, freq: float, octaves: int = 3, type := FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = s
	n.noise_type = type
	n.frequency = freq
	n.fractal_octaves = octaves
	return n

## Alternating biome bands of random width (both biomes always present).
func _place_biomes(rng: RandomNumberGenerator) -> void:
	var current := rng.randi_range(0, 1)
	var x := 0
	# spawn valley sits in the middle; make sure a band starts near it
	var dens := [settings.biome_density_ashwood, settings.biome_density_cutstone]
	if dens[0] == 0 and dens[1] == 0:
		dens = [2, 2]   # both None: nothing to fall back to, keep the classic mix
	while x < width:
		var band := int(rng.randi_range(70, 115) * settings.biome_size * (width / 500.0 if width < 500 else 1.0))
		band = maxi(band, 30)
		var b := current
		if int(dens[current]) == 0:
			b = 1 - current   # None: the other biome takes the band
		elif int(dens[current]) != 2:
			band = maxi(int(band * float(BAND_DENSITY[int(dens[current])])), 12)
		for i in range(x, mini(x + band, width)):
			biome[i] = b
		x += band
		current = 1 - current

func _shape_surface() -> void:
	var big := _noise(_sseed("surface"), 0.006, 4)
	var detail := _noise(_sseed("surface_detail"), 0.05, 2)
	var raw := PackedFloat32Array()
	raw.resize(width)
	var base := height * 0.32
	for x in width:
		var hgt := base + big.get_noise_1d(x * K) * 22.0 / K
		if biome[x] == Biome.ASHWOOD:
			hgt += detail.get_noise_1d(x * K) * 3.0 / K
		else:
			hgt = round(hgt / 2.0) * 2.0  # terraced ruined streets (2-tile = 64 px steps)
		raw[x] = hgt
	# smooth biome seams
	for x in width:
		var acc := 0.0
		var n := 0
		for k in range(-2, 3):
			var xi := clampi(x + k, 0, width - 1)
			acc += raw[xi]
			n += 1
		var v := raw[x] if biome[x] == Biome.CUTSTONE and _is_inside_band(x) else acc / n
		surface[x] = clampi(int(round(v)), 10, height - 30)

func _is_inside_band(x: int) -> bool:
	return x > 1 and x < width - 2 and biome[x - 2] == biome[x] and biome[x + 2] == biome[x]

func _fill_columns() -> void:
	var dirt_n := _noise(_sseed("soil"), 0.08, 1)
	for x in width:
		var s := surface[x]
		var b := biome[x]
		var dirt_depth := 2 + int((dirt_n.get_noise_1d(x * K) + 1.0))
		for y in range(s, height):
			var d := y - s
			var t := STONE
			if d == 0:
				t = ASH_GRASS if b == Biome.ASHWOOD else CUTSTONE
			elif d < dirt_depth:
				if b == Biome.ASHWOOD:
					t = ASH_SOIL if d < 2 else DIRT   # the first soil row under the ash grass (was d < 1: never true)
				else:
					t = CUTSTONE if d < 2 else DIRT   # a 2-row cutstone crust (was d < 1: never true)
			tiles[y * width + x] = t

func _carve_caves() -> void:
	var worm := _noise(_sseed("caves_a"), 0.035, 2)
	var worm2 := _noise(_sseed("caves_b"), 0.035, 2)
	var blob := _noise(_sseed("caverns"), 0.025, 3)
	var cd := settings.cave_density
	var t1 := 0.06 * cd
	var t2 := 0.045 * cd
	var t_ent := 0.03 * cd
	var t_blob := 0.38 + (1.0 - cd) * 0.25
	for y in height:
		for x in width:
			var depth := y - surface[x]
			if depth < 2:
				continue
			var carve := false
			var ox := x * K
			var oy := y * K
			var w1 := absf(worm.get_noise_2d(ox, oy * 1.6))
			var w2 := absf(worm2.get_noise_2d(ox * 1.3, oy))
			if depth > 4 and (w1 < t1 or w2 < t2):
				carve = true
			elif depth >= 2 and w1 < t_ent:  # occasional surface entrances
				carve = true
			if depth > 11 and blob.get_noise_2d(ox, oy) > t_blob:
				carve = true
			if carve:
				tiles[y * width + x] = AIR

## Tunnel height (Chaz 32 px port): no cave air run is a single tile tall. A 1-tall pocket is opened one
## tile upward (or downward when the ceiling is the surface crust), so every cave passage is >= 64 px.
func _min_tunnel_height() -> void:
	for x in width:
		var y := surface[x] + 2
		while y < height - 3:
			if tiles[y * width + x] != AIR:
				y += 1
				continue
			var y1 := y
			while y1 < height - 3 and tiles[y1 * width + x] == AIR:
				y1 += 1
			var run := y1 - y
			if run < MIN_TUNNEL:
				if y - 1 > surface[x] + 1:
					tiles[(y - 1) * width + x] = AIR
				elif y1 < height - 4:
					tiles[y1 * width + x] = AIR
					y1 += 1
			y = y1

## Shortest vertical air run below the crust (tests: >= MIN_TUNNEL).
func min_cave_air_run() -> int:
	var best := 999
	for x in width:
		var y := surface[x] + 2
		while y < height - 3:
			if tiles[y * width + x] != AIR:
				y += 1
				continue
			var y1 := y
			while y1 < height - 3 and tiles[y1 * width + x] == AIR:
				y1 += 1
			if y > surface[x] + 2 or tiles[(y - 1) * width + x] != AIR:
				best = mini(best, y1 - y)
			y = y1
	return best

func _place_ore() -> void:
	var ore := _noise(_sseed("ore"), 0.12, 1)
	var thr := clampf(0.62 + (1.0 - settings.ore_abundance) * 0.12, 0.35, 0.95)
	for y in height:
		for x in width:
			if tiles[y * width + x] == STONE and y - surface[x] > 7 and ore.get_noise_2d(x * K, y * K) > thr:
				tiles[y * width + x] = EMBER_ORE

func _decorate(rng: RandomNumberGenerator) -> void:
	var big := settings.gen_version >= CANOPY_VERSION
	var trng := _rng("canopy") if big else null   # v7 canopies: own stream, so a tree's shape never shifts the ruins
	var x := 2
	while x < width - 2:
		var s := surface[x]
		var flat := absi(surface[x - 1] - s) <= 1 and absi(surface[x + 1] - s) <= 1
		if get_t(x, s) == AIR:
			x += 1
			continue
		if biome[x] == Biome.ASHWOOD and flat and big:
			if _canopy_tree(trng, x, s):
				x += _gap(rng, 7, 11)   # wide crowns: spaced so neighbours touch now and then, never one mat
			else:
				x += 1
		elif biome[x] == Biome.ASHWOOD and flat:
			_burnt_tree(rng, x, s)
			x += _gap(rng, 3, 7)
		elif biome[x] == Biome.CUTSTONE and flat:
			if rng.randf() < 0.25 * settings.structure_density:
				_ruin_wall(rng, x, s)
				structures.append({"type": "ruin", "cell": Vector2i(x, s), "center_x": x})
				x += _gap(rng, 7, 12)
			else:
				_pillar(rng, x, s)
				x += _gap(rng, 4, 9)
		else:
			x += 1

func _gap(rng: RandomNumberGenerator, a: int, b: int) -> int:
	var d := maxf(settings.structure_density, 0.05)
	return maxi(1, int(rng.randi_range(a, b) / d))

## Trader camps: a small plank shelter on flat surface ground, spread across the map.
func _place_traders(rng: RandomNumberGenerator) -> void:
	var n := settings.trader_count
	for i in n:
		var lo := int(width * (i + 0.5) / float(n + 1) + width * 0.25 / float(n + 1))
		var x := clampi(lo + rng.randi_range(-15, 15), 5, width - 6)
		var tries := 0
		while tries < 40 and (absi(x - int(width / 2.0)) < 10 or _near(x, "nave", nave_half_w() + 4)):
			x = clampi(x + 12, 5, width - 6)
			tries += 1
		var s := surface[x]
		for dx in range(-2, 3):
			for dy in range(1, 5):
				set_t(x + dx, s - dy, AIR)
			if get_t(x + dx, s) == AIR:
				set_t(x + dx, s, DIRT)
		for dy in range(1, 4):   # 5 x 4 shelter: 2-tile doorways each side under a plank lintel
			set_t(x - 2, s - dy, PLANK)
			set_t(x + 2, s - dy, PLANK)
		for dx in range(-3, 4):
			set_t(x + dx, s - 4, PLANK)
		for dy in range(1, 3):
			set_t(x - 2, s - dy, AIR)   # doorways
			set_t(x + 2, s - dy, AIR)
		structures.append({"type": "trader_camp", "cell": Vector2i(x, s - 1), "center_x": x, "lintels": [Vector2i(x - 2, s - 3), Vector2i(x + 2, s - 3)]})

func nave_half_w() -> int:
	return int((int(ArenaSpec.for_tile(World.TILE).inner_w) + 2) / 2.0)

func find_structure(type: String) -> Dictionary:
	for st in structures:
		if st.type == type:
			return st
	return {}

func _near(x: int, type: String, r: int) -> bool:
	var st := find_structure(type)
	if st.is_empty():
		return false
	return absi(x - int(st.center_x)) <= r

## Embercantor nave (BOSS_01.md §1, §4): +X of spawn, prefers Cutstone, always placed. Sized in tiles from
## ArenaSpec for the current tile size so it fits one screen with a fixed camera.
func _place_nave(rng: RandomNumberGenerator) -> void:
	var sp := ArenaSpec.for_tile(World.TILE)
	var inner := int(sp.inner_w)
	var clear := int(sp.clear)
	var span := inner + 2
	var cx := int(width / 2.0)
	var best: Array = []
	var best_score := -1
	var x := cx + 30
	while x < width - span - 3:
		var cut := 0
		for k in span:
			if biome[x + k] == Biome.CUTSTONE:
				cut += 1
		if cut > best_score:
			best_score = cut
			best = [x]
		elif cut == best_score and best.size() < 8:
			best.append(x)
		x += 2
	if best.is_empty():
		best = [clampi(cx + 20, 3, width - span - 3)]
	var x0: int = best[rng.randi_range(0, best.size() - 1)]
	var acc := 0
	for k in span:
		acc += surface[x0 + k]
	var floor_y := clampi(int(round(acc / float(span))), clear + 2, height - 15)
	for k in span:
		var xx := x0 + k
		for y in range(floor_y - clear - 2, floor_y):
			set_t(xx, y, AIR)
		for y in range(floor_y, floor_y + 2):   # solid flat floor, no pits
			set_t(xx, y, CUTSTONE)
		var y2 := floor_y + 2
		while y2 < height and get_t(xx, y2) == AIR and y2 < floor_y + 15:
			set_t(xx, y2, STONE)
			y2 += 1
		surface[xx] = floor_y
		set_t(xx, floor_y - clear - 1, CUTSTONE)   # ceiling
	var gate_h := int(sp.gate_h)
	for wx: int in [x0, x0 + span - 1]:   # end walls with gate openings (gates close when the fight arms)
		for y in range(floor_y - clear - 1, floor_y - gate_h):
			set_t(wx, y, CUTSTONE)
	var pw := int(sp.platform_w)
	var ptop := int(sp.platform_top)
	for px: int in sp.platform_x:
		for dx in pw:
			for dy in 2:
				set_t(x0 + px + dx, floor_y - ptop + dy, CUTSTONE)
	structures.append({"type": "nave", "cell": Vector2i(x0 + int(span / 2.0), floor_y - 1),
		"door": Vector2i(x0, floor_y - 1), "center_x": x0 + int(span / 2.0), "x0": x0, "x1": x0 + span - 1,
		"floor_y": floor_y, "clear": clear, "gate_h": gate_h, "tile_px": World.TILE})


## Frost cistern for the Rimelock (BOSS_02.md): prefers a frost reach, always placed on gen 10+.
## Same reserved-hall family as the nave (ArenaSpec clear / inner / gates), ice floor and ceiling, own stream.
func _place_cistern(rng: RandomNumberGenerator) -> void:
	var sp := ArenaSpec.for_tile(World.TILE)
	var inner := int(sp.inner_w)
	var clear := int(sp.clear)
	var span := inner + 2
	var cx := int(width / 2.0)
	# Location is independent of the ice post-pass (so ice-on and ice-off worlds keep the same hall).
	# Prefer a band west of spawn (the nave is +X); never on the spawn, house, nave, or a camp.
	var west: Array = []
	var east: Array = []
	var x := 3
	while x < width - span - 3:
		var blocked := false
		for k in span:
			if ice_clear(x + k):
				blocked = true
				break
		if not blocked:
			var mid := x + int(span / 2.0)
			if mid < cx - 8:
				west.append(x)
			elif mid > cx + 8:
				east.append(x)
		x += 2
	var pool: Array = west if not west.is_empty() else east
	if pool.is_empty():
		# last resort: just east of the nave's margin, still clamped on the map
		var nv := find_structure("nave")
		var fb := 3
		if not nv.is_empty():
			fb = clampi(int(nv.x1) + 6, 3, width - span - 3)
		pool = [fb]
	var x0: int = int(pool[rng.randi_range(0, pool.size() - 1)])
	var acc := 0
	for k in span:
		acc += surface[x0 + k]
	var floor_y := clampi(int(round(acc / float(span))), clear + 2, height - 15)
	for k in span:
		var xx := x0 + k
		for y in range(floor_y - clear - 2, floor_y):
			set_t(xx, y, AIR)
		for y in range(floor_y, floor_y + 2):
			set_t(xx, y, ICE)
		var y2 := floor_y + 2
		while y2 < height and get_t(xx, y2) == AIR and y2 < floor_y + 15:
			set_t(xx, y2, STONE)
			y2 += 1
		surface[xx] = floor_y
		set_t(xx, floor_y - clear - 1, ICE)   # ceiling
	var gate_h := int(sp.gate_h)
	for wx: int in [x0, x0 + span - 1]:
		for y in range(floor_y - clear - 1, floor_y - gate_h):
			set_t(wx, y, ICE)
	var pw := int(sp.platform_w)
	var ptop := int(sp.platform_top)
	for px: int in sp.platform_x:
		for dx in pw:
			for dy in 2:
				set_t(x0 + px + dx, floor_y - ptop + dy, ICE)
	structures.append({"type": "cistern", "cell": Vector2i(x0 + int(span / 2.0), floor_y - 1),
		"door": Vector2i(x0, floor_y - 1), "center_x": x0 + int(span / 2.0), "x0": x0, "x1": x0 + span - 1,
		"floor_y": floor_y, "clear": clear, "gate_h": gate_h, "tile_px": World.TILE})


## Pale Fen reach (docs/design/PALEFEN.md): one band of columns, width scaled by density, never on frost,
## the spawn lot, house, nave or cistern. Surface becomes fen grass / peat; some stone under it becomes palegleam.
## Own stream; only gen 11+.
func _place_palefen(rng: RandomNumberGenerator) -> void:
	palefen.resize(width)
	palefen.fill(0)
	palefen_props.clear()
	var fd := clampi(settings.biome_density_palefen, 0, 3)
	if fd == 0:
		return
	var scale := float(FROST_WIDTH[fd])
	var bw := maxi(int(48.0 * settings.biome_size * scale * (width / 500.0 if width < 500 else 1.0)), 16)
	# Find clear runs first so a wide reach still fits between the house, nave and cistern.
	var runs: Array = []   # [start, length]
	var run_a := -1
	for x in range(4, width - 4):
		if ice_clear(x):
			if run_a >= 0:
				runs.append([run_a, x - run_a])
				run_a = -1
		elif run_a < 0:
			run_a = x
	if run_a >= 0:
		runs.append([run_a, width - 4 - run_a])
	var starts: Array = []
	var use_w := bw
	for r: Array in runs:
		if int(r[1]) >= 16:
			use_w = mini(use_w, int(r[1])) if starts.is_empty() else use_w
	use_w = maxi(mini(use_w, bw), 16)
	for r: Array in runs:
		if int(r[1]) < use_w:
			continue
		var last := int(r[0]) + int(r[1]) - use_w
		var x := int(r[0])
		while x <= last:
			starts.append(x)
			x += 3
	if starts.is_empty():
		return
	bw = use_w
	var a: int = int(starts[rng.randi_range(0, starts.size() - 1)])
	var ore := _noise(_sseed("palefen_ore"), 0.14, 1)
	for xx in range(a, mini(a + bw, width)):
		if ice_clear(xx) or (not frost.is_empty() and frost[xx] == 1):
			continue
		palefen[xx] = 1
		biome[xx] = Biome.PALEFEN
		var s := int(surface[xx])
		var top := get_t(xx, s)
		if top in [ASH_GRASS, CUTSTONE, DIRT, ASH_SOIL]:
			set_t(xx, s, FEN_GRASS)
		for dy in range(1, 4):
			var t := get_t(xx, s + dy)
			if t in [DIRT, ASH_SOIL, CUTSTONE]:
				set_t(xx, s + dy, FEN_PEAT)
		# palegleam: a new ore tier, only in stone under the reach (not the starter crust)
		for y in range(s + 8, height - 2):
			if get_t(xx, y) == STONE and ore.get_noise_2d(xx * K, y * K) > 0.58:
				set_t(xx, y, PALEGLEAM)
		# reeds on the surface (passable props)
		if get_t(xx, s) == FEN_GRASS and get_t(xx, s - 1) == AIR and rng.randf() < 0.22:
			palefen_props[Vector2i(xx, s - 1)] = "reeds"
			if get_t(xx, s - 2) == AIR and rng.randf() < 0.5:
				palefen_props[Vector2i(xx, s - 2)] = "reeds"

## Stillvault for The Veilwick (docs/design/BOSS_03.md). Reserved peat hall, own stream, always on gen 11+.
## Prefers the Pale Fen reach; falls back to any clear band. Same ArenaSpec family as the nave and cistern.
func _place_vault(rng: RandomNumberGenerator) -> void:
	var sp := ArenaSpec.for_tile(World.TILE)
	var inner := int(sp.inner_w)
	var clear := int(sp.clear)
	var span := inner + 2
	var fen: Array = []
	var anyp: Array = []
	var x := 3
	while x < width - span - 3:
		var blocked := false
		var fen_n := 0
		for k in span:
			if ice_clear(x + k):
				blocked = true
				break
			if palefen.size() > x + k and palefen[x + k] == 1:
				fen_n += 1
		if not blocked:
			if fen_n >= int(span * 0.5):
				fen.append(x)
			anyp.append(x)
		x += 2
	var pool: Array = fen if not fen.is_empty() else anyp
	if pool.is_empty():
		var cs := find_structure("cistern")
		var fb := 3
		if not cs.is_empty():
			fb = clampi(int(cs.x1) + 8, 3, width - span - 3)
		pool = [fb]
	var x0: int = int(pool[rng.randi_range(0, pool.size() - 1)])
	var acc := 0
	for k in span:
		acc += surface[x0 + k]
	var floor_y := clampi(int(round(acc / float(span))), clear + 2, height - 15)
	for k in span:
		var xx := x0 + k
		for y in range(floor_y - clear - 2, floor_y):
			set_t(xx, y, AIR)
		for y in range(floor_y, floor_y + 2):
			set_t(xx, y, FEN_PEAT)
		var y2 := floor_y + 2
		while y2 < height and get_t(xx, y2) == AIR and y2 < floor_y + 15:
			set_t(xx, y2, STONE)
			y2 += 1
		surface[xx] = floor_y
		set_t(xx, floor_y - clear - 1, FEN_PEAT)
		palefen.resize(width)
		palefen[xx] = 1
		biome[xx] = Biome.PALEFEN
	var gate_h := int(sp.gate_h)
	for wx: int in [x0, x0 + span - 1]:
		for y in range(floor_y - clear - 1, floor_y - gate_h):
			set_t(wx, y, FEN_PEAT)
	var pw := int(sp.platform_w)
	var ptop := int(sp.platform_top)
	for px: int in sp.platform_x:
		for dx in pw:
			for dy in 2:
				set_t(x0 + px + dx, floor_y - ptop + dy, FEN_PEAT)
	structures.append({"type": "stillvault", "cell": Vector2i(x0 + int(span / 2.0), floor_y - 1),
		"door": Vector2i(x0, floor_y - 1), "center_x": x0 + int(span / 2.0), "x0": x0, "x1": x0 + span - 1,
		"floor_y": floor_y, "clear": clear, "gate_h": gate_h, "tile_px": World.TILE})

## Starter house: 8x5 plank room (256x160 px, Squid's house8x5 layout), 2-tile door facing east toward spawn under
## a lintel, bed + chest + crafting bench inside on Squid's floor row. West wall: the 2 floor-level tiles are the
## breachable column for raids from the west (Chaz option B); east raiders break the door.
func _place_house() -> void:
	var s := spawn_cell.y + 1
	var x0 := spawn_cell.x - 3 - HOUSE_W   # just west of the spawn valley
	for k in range(-1, HOUSE_W + 1):
		var xx := x0 + k
		for y in range(s - HOUSE_H - 2, s):
			set_t(xx, y, AIR)
		for y in range(s, s + 2):
			var t := get_t(xx, y)
			if t == AIR or t == TRUNK or t == LEAVES:
				set_t(xx, y, DIRT)
		set_t(xx, s, ASH_GRASS if biome[xx] == Biome.ASHWOOD else CUTSTONE)
		surface[xx] = s
	for dy in range(1, HOUSE_H):
		set_t(x0, s - dy, PLANK)
		set_t(x0 + HOUSE_W - 1, s - dy, PLANK)
	for k in HOUSE_W:
		set_t(x0 + k, s - HOUSE_H, PLANK)   # plank roof (the plank above the 2-tile door)
	set_t(x0 + HOUSE_W - 1, s - 1, AIR)      # door, east: 2 tiles (64 px)
	set_t(x0 + HOUSE_W - 1, s - 2, AIR)
	structures.append({"type": "house", "cell": Vector2i(x0 + 3, s - 1), "door": Vector2i(x0 + HOUSE_W - 1, s - 1),
		"bed": Vector2i(x0 + 1, s - 1), "chest": Vector2i(x0 + 3, s - 1), "bench": Vector2i(x0 + 4, s - 1), "center_x": x0 + 4, "x0": x0, "w": HOUSE_W, "h": HOUSE_H, "floor": s,
		"breach_col": [Vector2i(x0, s - 1), Vector2i(x0, s - 2)], "lintels": [Vector2i(x0 + HOUSE_W - 1, s - 3)]})   # Chaz: breachable 2-tile (64 px) floor-level west column

func _burnt_tree(rng: RandomNumberGenerator, x: int, s: int) -> void:
	var h := rng.randi_range(2, 4)
	for i in range(1, h + 1):
		set_t(x, s - i, TRUNK)
	var top := s - h
	var r := 1
	for dy in range(-r, 1):
		for dx in range(-r - 1, r + 2):
			if rng.randf() < 0.72 and get_t(x + dx, top + dy) == AIR:
				set_t(x + dx, top + dy, LEAVES)

## ---------------------------------------------------------------- canopies v7 (Chaz, 2026-11-30)
## Leafy crowns, not blobs (Chaz 9:12): 3-5 rows tall, uneven tiers, ragged edges, notches and 1-tile holes where the
## sky shows through, a twig tile or two poking out of the top / a tier ledge, and a different shape per tree (style + every extent drawn from
## the seed's own "canopy" stream). The autotiler paints them with the leaf edge / corner / thin pieces, so Squid's
## redrawn leaf pieces (clusters, tufts, sprigs) drop in through the same sheet. Rules:
##  - CANOPY_HEADROOM air rows stay clear above the ground under every leaf (raid pathing, walking under trees);
##  - never over the house / spawn valley (HOUSE_KEEP columns), and _prune_canopies drops trees over any structure;
##  - leaves stay non-solid one-way tops (Down+Jump drops through), twigs are trunk (non-solid), as before.
const CANOPY_HEADROOM := 2
const HOUSE_KEEP := 3   # extra columns kept tree-free around the house + spawn valley
enum CrownStyle { TIERED, LOPSIDED, SPREAD, TWIN }

func house_span() -> Vector2i:
	var cx := int(width / 2.0)
	return Vector2i(cx - 3 - HOUSE_W - 1 - HOUSE_KEEP, cx + 3 + HOUSE_KEEP)

## Half-widths (left, right) of crown row r (0 = top) for a style; jittered per side so no two rows match.
func _crown_row(rng: RandomNumberGenerator, style: int, r: int, ch: int, bw: int, lean: int) -> Vector2i:
	var t := float(r) / float(ch - 1)
	var w := bw
	match style:
		CrownStyle.TIERED:   # stepped tiers: narrow top, a ledge, the widest tier low
			w = 1 + int(round((bw - 1) * t)) + (1 if r % 2 == 1 else 0)
		CrownStyle.LOPSIDED:
			w = 1 + int(round((bw - 1) * minf(t * 1.6, 1.0)))
		CrownStyle.SPREAD:   # wide and low, a thin raised top
			w = bw - (2 if r == 0 else 0)
		CrownStyle.TWIN:
			w = bw - (1 if r == 0 else 0)
	if r == ch - 1:
		w -= 1   # the underside tucks in (sprigs hang from a narrower bottom tier)
	var l := w + rng.randi_range(-1, 1)
	var rr := w + rng.randi_range(-1, 1)
	if style == CrownStyle.LOPSIDED:
		l += -lean
		rr += lean
	return Vector2i(clampi(l, 1, bw + 1), clampi(rr, 1, bw + 1))

func _canopy_tree(rng: RandomNumberGenerator, x: int, s: int) -> bool:
	var ch := rng.randi_range(3, 5)        # crown rows
	var bw := rng.randi_range(2, 4)        # widest half width
	var h := rng.randi_range(3, 4)         # bare trunk rows under the crown (>= headroom + 1)
	var style := rng.randi_range(0, 3)
	var lean := -1 if rng.randf() < 0.5 else 1
	var hs := house_span()
	if x + bw + 3 >= hs.x and x - bw - 3 <= hs.y:
		return false
	var bottom := s - h                    # lowest crown row (the trunk tops out in it)
	var top := bottom - ch + 1
	var want := {}
	for r in ch:
		var e := _crown_row(rng, style, r, ch, bw, lean)
		for xx in range(x - e.x, x + e.y + 1):
			want[Vector2i(xx, top + r)] = true
	if style == CrownStyle.TWIN:           # two tops: the middle of the top row is sky
		want.erase(Vector2i(x, top))
		want[Vector2i(x - 2, top)] = true
		want[Vector2i(x + 2, top)] = true
	# ragged edges: bite the outer cell off 1-2 rows (not the bottom, which is already tucked)
	for _i in rng.randi_range(1, 2):
		var r := rng.randi_range(0, ch - 2)
		var side := -1 if rng.randf() < 0.5 else 1
		var xx := x
		while want.has(Vector2i(xx + side, top + r)):
			xx += side
		if absi(xx - x) >= 2:
			want.erase(Vector2i(xx, top + r))
	# a notch in the top edge between two tufts (when the top is wide enough)
	var top_cells: Array = want.keys().filter(func(c: Vector2i) -> bool: return c.y == top and absi(c.x - x) >= 1)
	if top_cells.size() >= 3 and rng.randf() < 0.7:
		want.erase(top_cells[rng.randi_range(0, top_cells.size() - 1)])
	# 1-tile holes where the sky shows through: leaves on all four sides, off the trunk's column and its neighbours
	var holes := 0
	var keys: Array = want.keys()
	keys.sort()
	for _i in 6:
		if holes >= 2 or keys.is_empty():
			break
		var c: Vector2i = keys[rng.randi_range(0, keys.size() - 1)]
		if absi(c.x - x) < 2 or c.y == top or c.y >= bottom:
			continue
		if want.has(c + Vector2i.LEFT) and want.has(c + Vector2i.RIGHT) and want.has(c + Vector2i.UP) and want.has(c + Vector2i.DOWN):
			want.erase(c)
			holes += 1
	var cells := {}
	for c: Vector2i in want:
		if c.x < 1 or c.x >= width - 1 or c.y < 1:
			continue
		if c.y > surface[c.x] - 1 - CANOPY_HEADROOM:
			continue                           # headroom over the ground below this column
		if get_t(c.x, c.y) == AIR and not _leaves_near(c.x, c.y):
			cells[c] = true                    # one air column at least between two crowns: they never fuse
	# keep the part joined to the crown's core (the trunk column above its top cell)
	cells.erase(Vector2i(x, bottom))
	var core := {}
	var stack: Array = []
	for yy in range(top, bottom):
		if cells.has(Vector2i(x, yy)):
			stack.append(Vector2i(x, yy))
			core[Vector2i(x, yy)] = true
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := c + d
			if cells.has(n) and not core.has(n):
				core[n] = true
				stack.append(n)
	var rows := {}
	var cols := {}
	for c: Vector2i in core:
		rows[c.y] = true
		cols[c.x] = int(cols.get(c.x, 0)) + 1
	var mid := 0
	for k: int in cols:
		mid = maxi(mid, int(cols[k]))
	var filled := core.duplicate()
	filled[Vector2i(x, bottom)] = true
	if rows.size() < 3 or core.size() < 8 or mid < 3 or not crown_is_open(filled.keys()):
		return false                           # no room for a full leafy crown here (slope, neighbour): no tree
	for c: Vector2i in core:
		set_t(c.x, c.y, LEAVES)
	for i in range(1, h + 1):
		set_t(x, s - i, TRUNK)
	# a twig or two poking out of the crown: a trunk tile standing on a top-row or tier-ledge leaf (painted with the
	# forked trunk top; Squid's sprig / tuft pieces can take over through the sheet)
	var ledges: Array = []
	for c: Vector2i in core:
		var up := c + Vector2i.UP
		if c.y < bottom - 1 and get_t(up.x, up.y) == AIR and get_t(up.x, up.y - 1) == AIR and up.y >= 1 \
				and not _foreign_near(up, core):
			ledges.append(c)
	ledges.sort()
	var twigs := 1 if rng.randf() < 0.75 else 0
	if rng.randf() < 0.3:
		twigs += 1
	for _i in twigs:
		if ledges.is_empty():
			break
		var lc: Vector2i = ledges.pop_at(rng.randi_range(0, ledges.size() - 1))
		var tw := lc + Vector2i.UP
		filled[tw] = true
		if get_t(tw.x - 1, tw.y) != TRUNK and get_t(tw.x + 1, tw.y) != TRUNK and (tw.y < top or crown_is_open(filled.keys())):
			set_t(tw.x, tw.y, TRUNK)   # never fills the crown's last notch / hole
		else:
			filled.erase(tw)
	return true

## A crown is "open" (leafy, not a filled blob) when some row or column has sky between two of its cells: a hole, a
## notch or a split top. `cells` = the crown's leaves plus the trunk top (which counts as filled).
static func crown_is_open(cells: Array) -> bool:
	var set := {}
	for c: Vector2i in cells:
		set[c] = true
	var by_row := {}
	var by_col := {}
	for c: Vector2i in cells:
		var rr: Vector2i = by_row.get(c.y, Vector2i(c.x, c.x))
		by_row[c.y] = Vector2i(mini(rr.x, c.x), maxi(rr.y, c.x))
		var cc: Vector2i = by_col.get(c.x, Vector2i(c.y, c.y))
		by_col[c.x] = Vector2i(mini(cc.x, c.y), maxi(cc.y, c.y))
	for y: int in by_row:
		var rr: Vector2i = by_row[y]
		for xx in range(rr.x, rr.y + 1):
			if not set.has(Vector2i(xx, y)):
				return true
	for xx: int in by_col:
		var cc: Vector2i = by_col[xx]
		for y in range(cc.x, cc.y + 1):
			if not set.has(Vector2i(xx, y)):
				return true
	return false

## Another tree's leaf / trunk next to `c` (8 neighbours), ignoring this crown's own cells.
func _foreign_near(c: Vector2i, own: Dictionary) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var n := c + Vector2i(dx, dy)
			var t := get_t(n.x, n.y)
			if (t == LEAVES or t == TRUNK) and not own.has(n):
				return true
	return false

func _leaves_near(x: int, y: int) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var t := get_t(x + dx, y + dy)
			if t == LEAVES or t == TRUNK:
				return true
	return false

## After the structures: leaves over a structure lot or the house, or in a clump touching no trunk, go back to air.
func _prune_canopies() -> void:
	var hs := house_span()
	var seen := {}
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			if get_t(x, y) != LEAVES or seen.has(Vector2i(x, y)):
				continue
			var comp: Array = []
			var trunk := false
			var stack: Array = [Vector2i(x, y)]
			seen[Vector2i(x, y)] = true
			while not stack.is_empty():
				var c: Vector2i = stack.pop_back()
				comp.append(c)
				for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var n := c + d
					var t := get_t(n.x, n.y)
					if t == TRUNK:
						trunk = true
					elif t == LEAVES and not seen.has(n):
						seen[n] = true
						stack.append(n)
			var drop := not trunk
			var trunks: Array = []
			for c: Vector2i in comp:
				for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					if get_t(c.x + d.x, c.y + d.y) == TRUNK:
						trunks.append(c + d)
			for c: Vector2i in comp:
				if (c.x >= hs.x and c.x <= hs.y) or _over_structure(c) or _ground_below(c, CANOPY_HEADROOM):
					drop = true
					break
			if drop:   # the whole tree goes: crown and the trunk under it (no bare poles left beside a camp)
				for c: Vector2i in comp:
					set_t(c.x, c.y, AIR)
				for tc: Vector2i in trunks:
					var ty := tc.y
					while get_t(tc.x, ty) == TRUNK:
						set_t(tc.x, ty, AIR)
						ty += 1

## Solid ground within `n` cells under a leaf (a pillar, ruin or camp put in after the tree): no headroom.
func _ground_below(c: Vector2i, n: int) -> bool:
	for k in range(1, n + 1):
		var t := get_t(c.x, c.y + k)
		if t != AIR and t != TRUNK and t != LEAVES:
			return true
	return false

func _over_structure(c: Vector2i) -> bool:
	for st: Dictionary in structures:
		var ty := String(st.get("type", ""))
		if ty == "trader_camp" and absi(c.x - int(st["center_x"])) <= 5:
			return true
		if ty == "nave" and c.x >= int(st["x0"]) - 2 and c.x <= int(st["x1"]) + 2:
			return true
		if ty in ["cistern", "stillvault"] and st.has("x0") and c.x >= int(st["x0"]) - 2 and c.x <= int(st["x1"]) + 2:
			return true
	return false

func _pillar(rng: RandomNumberGenerator, x: int, s: int) -> void:
	var h := rng.randi_range(1, 3)
	for i in range(1, h + 1):
		set_t(x, s - i, CUTSTONE)

## A broken hall: two walls and a partly collapsed roof you can jump onto.
func _ruin_wall(rng: RandomNumberGenerator, x: int, s: int) -> void:
	var w := rng.randi_range(4, 6)
	var h := rng.randi_range(2, 3)
	for i in range(1, h + 1):
		set_t(x, s - i, CUTSTONE)
		if rng.randf() < 0.85:
			set_t(x + w, s - i, CUTSTONE)
	for dx in range(0, w + 1):
		if rng.randf() < 0.7:
			set_t(x + dx, s - h - 1, CUTSTONE)

func _bedrock(rng: RandomNumberGenerator) -> void:
	for x in width:
		var d := 1 + rng.randi_range(0, 1)
		for y in range(height - d, height):
			tiles[y * width + x] = BEDROCK

func _make_spawn() -> void:
	var cx := int(width / 2.0)
	# flatten a small spawn valley and clear decoration
	var s := surface[cx]
	for x in range(cx - 3, cx + 4):
		for y in range(s - 6, s):
			set_t(x, y, AIR)
		for y in range(s, s + 2):
			if get_t(x, y) == AIR or get_t(x, y) == TRUNK or get_t(x, y) == LEAVES:
				set_t(x, y, DIRT)
		set_t(x, s, ASH_GRASS if biome[x] == Biome.ASHWOOD else CUTSTONE)
		surface[x] = s
	spawn_cell = Vector2i(cx, s - 1)

## ---------------------------------------------------------------- ice (Chaz, 2026-11-30)
## A post-pass on its own "ice" stream, after every other stage, so the terrain, caves, ore, trees and structures of a
## seed stay exactly as they were (GEN_VERSION 6 / STREAM_VERSION 5 unchanged). It only swaps existing tiles to ICE:
##  - frost reach: one band of columns (two on Large) whose width scales with Biome size, like the other bands;
##    inside it, surface ice patches (top tile, sometimes the soil row too) and frozen cave pools (the bottom row of a
##    walled cave basin; 2+ tiles of air stay above, so tunnels keep the 64 px clearance).
##  - Wild / Riven worlds: a few small frozen ponds on flat high ground (top two rows of a 3-5 wide flat, grass rim).
##  - Never on the spawn valley, the house lot, the nave or a trader camp (ice_clear()).
const ICE_POND_COUNT := [0, 2, 3]   # Settled / Wild / Riven

func ice_clear(x: int) -> bool:
	var cx := int(width / 2.0)
	var hx0 := cx - 3 - HOUSE_W
	if x >= hx0 - 4 - 4 and x <= cx + 3 + 6:   # house lot (4-tile yard) + spawn valley, with a 4-6 tile margin
		return true
	if _near(x, "nave", nave_half_w() + 3):
		return true
	if _near(x, "cistern", nave_half_w() + 3):
		return true
	if _near(x, "stillvault", nave_half_w() + 3):
		return true
	for st: Dictionary in structures:
		if st.type == "trader_camp" and absi(x - int(st.center_x)) <= 6:
			return true
	return false

## True if any column in [x0, x1) (plus margin) is Pale Fen. Used to pick the residual-LUT grade variant.
func palefen_grade_near(x0: int, x1: int, margin: int = 8) -> bool:
	if palefen.is_empty():
		return false
	var a := maxi(0, x0 - margin)
	var b := mini(width, mini(x1 + margin, palefen.size()))
	for x in range(a, b):
		if palefen[x] == 1:
			return true
	return false

func _place_ice(rng: RandomNumberGenerator) -> void:
	frost.resize(width)
	frost.fill(0)
	ice_report = {"reaches": [], "surface": 0, "pools": 0, "ponds": []}
	pool.clear()
	pool_join.clear()
	frost_props.clear()
	var fd := clampi(settings.biome_density_frost, 0, 3)
	var reaches := (2 if width >= 700 else 1) + (1 if fd == 3 else 0)
	if fd == 0:
		reaches = 0
	for i in reaches:
		var bw := maxi(int(rng.randi_range(40, 70) * settings.biome_size * (width / 500.0 if width < 500 else 1.0)), 20)
		if fd != 2:
			bw = maxi(int(bw * float(FROST_WIDTH[fd])), 12)
		var best_a := -1
		var best_n := -1
		for tries in 30:   # of 30 seeded spots, the one with the most Ashwood ground (snow sits on grass / dirt)
			var a := rng.randi_range(4, maxi(width - bw - 4, 5))
			var ok := true
			var ash := 0
			for x in range(a, mini(a + bw, width)):
				if frost[x] == 1 or (ice_clear(x) and x > a + 4 and x < a + bw - 4):   # a reach may graze, never cross, the lot
					ok = false
					break
				if biome[x] == Biome.ASHWOOD:
					ash += 1
			if ok and ash > best_n:
				best_n = ash
				best_a = a
		if best_a >= 0:
			for x in range(best_a, mini(best_a + bw, width)):
				frost[x] = 1
			(ice_report.reaches as Array).append([best_a, mini(best_a + bw, width) - 1])
	for x in width:
		if frost[x] == 1:
			biome[x] = Biome.FROST   # Frost is a real biome in the table (HUD, spawns, ambience); terrain stays as generated
	var patch := _noise(_sseed("ice_patch"), 0.11, 2)
	for x in width:
		if frost[x] == 0 or ice_clear(x):
			continue
		var top := surface[x]
		var t := get_t(x, top)
		if t in [ASH_GRASS, CUTSTONE, DIRT] and get_t(x, top - 1) in [AIR, TRUNK, LEAVES]:
			var v := patch.get_noise_1d(x * K)
			if v > 0.22:   # ~1 in 4 frost columns: an ice patch; the rest get snow tops (World.frost_art)
				set_t(x, top, ICE)
				ice_report.surface = int(ice_report.surface) + 1
				if v > 0.42 and get_t(x, top + 1) in [ASH_SOIL, DIRT, CUTSTONE]:
					set_t(x, top + 1, ICE)
	# frozen cave pools (Squid's pond set): a walled cave basin (solid both ends, solid floor, 2+ air rows left above)
	# freezes 1 or 2 rows deep. Some depth-2 pools are only partly frozen: the sheet ends over open water at one side.
	for y in range(5, height - 3):
		var x := 1
		while x < width - 1:
			if frost[x] == 0 or get_t(x, y) != AIR or not GameData.is_solid(get_t(x - 1, y)) or y - surface[x] < 4:
				x += 1
				continue
			var b := x
			while b < width - 1 and get_t(b, y) == AIR:
				b += 1
			var run := b - x
			var ok := run >= 2 and run <= 8 and GameData.is_solid(get_t(b, y))
			for xx in range(x, b):
				if not ok:
					break
				if frost[xx] == 0 or ice_clear(xx) or not GameData.is_solid(get_t(xx, y + 1)) or get_t(xx, y - 1) != AIR or get_t(xx, y - 2) != AIR or y - surface[xx] < 4:
					ok = false
			if ok and rng.randf() < 0.8:
				# 2 rows deep: the basin's air row is the surface, the stone floor row under it freezes into the body
				# (needs stone under that and stone at both ends); else a 1-row sheet.
				var deep := GameData.is_solid(get_t(x - 1, y + 1)) and GameData.is_solid(get_t(b, y + 1))
				for xx in range(x, b):
					if not (get_t(xx, y + 1) in [STONE, DIRT, ASH_SOIL] and GameData.is_solid(get_t(xx, y + 2))):
						deep = false
				var top_y := y
				var bot_y := y + 1 if deep else y
				var water := 0   # open-water columns at one end (partly frozen)
				var water_east := rng.randf() < 0.5
				if deep and run >= 4 and rng.randf() < 0.35:
					water = 1 + int(run >= 6)
				var ex := (b - water - 1 if water_east else x + water) if water > 0 else -99   # sheet end column
				for xx in range(x, b):
					var k := xx - x
					var wet := water > 0 and (k >= run - water if water_east else k < water)
					for yy in range(top_y, bot_y + 1):
						var c := Vector2i(xx, yy)
						var role := "top" if yy == top_y else "body"
						if xx == ex and yy == top_y:   # the frozen sheet breaks off over the water
							set_t(xx, yy, ICE)
							pool[c] = "sheet_e" if water_east else "sheet_w"
						elif wet or xx == ex:
							set_t(xx, yy, AIR)   # open water (passable); only the floor row under the water is opened
							pool[c] = "water_" + role
						else:
							set_t(xx, yy, ICE)
							pool[c] = role
				for yy in range(top_y, bot_y + 1):   # Squid's glazed cave-wall joins, pool rows only
					var low := "" if yy == top_y else "_low"
					pool_join[Vector2i(x - 1, yy)] = "l" + low
					pool_join[Vector2i(b, yy)] = "r" + low
				ice_report.pools = int(ice_report.pools) + 1
			x = b + 1
	# high-altitude frozen ponds (Wild / Riven)
	var want: int = ICE_POND_COUNT[clampi(int(settings.tier), 0, 2)]
	if want > 0:
		var sorted := Array(surface)
		sorted.sort()
		var high_y: int = sorted[int(sorted.size() * 0.3)]   # the highest 30 % of the map's ground
		var cands: Array = []   # [x0, x1, top_y]: a 4-wide high stretch, ground within 1 tile; the dip fills with ice
		var x2 := 3
		while x2 < width - 8:
			var y0 := surface[x2]
			var y1 := surface[x2]
			for k in 4:
				y0 = mini(y0, surface[x2 + k])
				y1 = maxi(y1, surface[x2 + k])
			var clear := y1 - y0 <= 1 and y0 <= high_y
			for k in 4:
				var xx := x2 + k
				if not clear:
					break
				if ice_clear(xx) or get_t(xx, y0 - 1) != AIR or get_t(xx, y0 - 2) != AIR or not get_t(xx, surface[xx]) in [ASH_GRASS, CUTSTONE, DIRT] or (get_t(xx, y0) != AIR and get_t(xx, y0) == ICE):
					clear = false
			if clear:
				cands.append([x2, x2 + 3, y0])
				x2 += 8
			else:
				x2 += 1
		for i in want:
			if cands.is_empty():
				break
			var c: Array = cands.pop_at(rng.randi_range(0, cands.size() - 1))
			var ty := int(c[2])
			for xx in range(int(c[0]), int(c[1]) + 1):
				set_t(xx, ty, ICE)   # Squid's pond surface (6 px below the cell top) over one body row
				pool[Vector2i(xx, ty)] = "top"
				if GameData.is_solid(get_t(xx, ty + 1)) or get_t(xx, ty + 1) == AIR:
					set_t(xx, ty + 1, ICE)
					pool[Vector2i(xx, ty + 1)] = "body"
				surface[xx] = ty
			(ice_report.ponds as Array).append(c)
	_place_frost_props(_rng("frost_props"))

## Frost decor props (static, passable): icicles on the air cell under a solid ceiling, shrubs / rime rocks on the air
## cell above ground, in frost reach columns only (never on the spawn / lot / nave / camps). Own stream: no tiles change.
func _place_frost_props(rng: RandomNumberGenerator) -> void:
	for x in range(1, width - 1):
		if frost[x] == 0 or ice_clear(x):
			continue
		for y in range(maxi(surface[x] - 8, 1), height - 3):
			if get_t(x, y) != AIR or pool.has(Vector2i(x, y)):
				continue
			var above := get_t(x, y - 1)
			var below := get_t(x, y + 1)
			var c := Vector2i(x, y)
			if y > surface[x] + 1 and above in [STONE, DIRT, ASH_SOIL, CUTSTONE] and get_t(x, y + 1) == AIR:
				var r := rng.randf()
				if r < 0.22:
					frost_props[c] = "icicles_large" if r < 0.08 else "icicles_small"
			elif below in [ASH_GRASS, DIRT, STONE, ICE, ASH_SOIL] and not pool.has(Vector2i(x, y + 1)) and above != TRUNK:
				var r2 := rng.randf()
				var surf := y == surface[x] - 1
				if r2 < (0.10 if surf else 0.05):
					frost_props[c] = "shrub" if surf and r2 < 0.065 else "rime_rock"

# --- Batch 10 blend (gen 12) ----------------------------------------------------------------------------------
## The soil -> stone boundary is no longer a straight row: a 2D noise moves it up to ~4 tiles per cell (so soil tongues
## reach into the stone and stone knuckles push into the soil), then cells within 2 tiles of the other material become
## mixed transition tiles in a noisy band (dirt_stone / stone_dirt, peat_stone / stone_peat under the Pale Fen). Only
## soil (dirt / peat below the first soil row) and stone are touched: grass, the ash-soil row, the cutstone crust, ores,
## ice, pools, air and every structure lot (ice_clear) keep their tiles. Deterministic: own noise streams, no rng draws.
const BLEND_AMP := 4.0
func _is_soil(t: int) -> bool:
	return t == DIRT or t == ASH_SOIL or t == FEN_PEAT

func _blend_layers() -> void:
	var edge := _noise(_sseed("blend_edge"), 0.09, 2)
	var band := _noise(_sseed("blend_band"), 0.21, 1)
	var d0s := PackedInt32Array()
	d0s.resize(width)
	d0s.fill(-1)
	for x in width:
		if ice_clear(x):
			continue
		var s := int(surface[x])
		for d in range(1, 9):
			var t := get_t(x, s + d)
			if t == STONE:
				d0s[x] = d
				break
			if not (_is_soil(t) or t == CUTSTONE):
				break
	# 1) ragged boundary
	for x in width:
		var d0 := d0s[x]
		if d0 < 0:
			continue
		var s := int(surface[x])
		var soil := FEN_PEAT if biome[x] == Biome.PALEFEN else DIRT
		for d in range(2, d0 + 6):
			var y := s + d
			if y >= height - 3:
				break
			var c := Vector2i(x, y)
			if pool.has(c) or pool_join.has(c):
				continue
			var t := tiles[y * width + x]
			if t != STONE and not _is_soil(t):
				continue
			var want_soil := float(d) < float(d0) + edge.get_noise_2d(x * K, y * K) * BLEND_AMP
			if want_soil and t == STONE:
				tiles[y * width + x] = soil
			elif not want_soil and _is_soil(t):
				tiles[y * width + x] = STONE
	# 2) mixed band (read the perturbed tiles, write a copy: order-free)
	var src := tiles.duplicate()
	for x in width:
		var d0 := d0s[x]
		if d0 < 0:
			continue
		var s := int(surface[x])
		var fen := biome[x] == Biome.PALEFEN
		for d in range(2, d0 + 8):
			var y := s + d
			if y >= height - 3:
				break
			var c := Vector2i(x, y)
			if pool.has(c) or pool_join.has(c):
				continue
			var t := src[y * width + x]
			var soil_c := t == DIRT or t == FEN_PEAT
			if t != STONE and not soil_c:
				continue
			var near := false
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var xx := x + dx
					var yy := y + dy
					if xx < 0 or xx >= width or yy < 0 or yy >= height or d0s[xx] < 0:
						continue
					var o := src[yy * width + xx]
					if (soil_c and o == STONE) or (not soil_c and (o == DIRT or o == FEN_PEAT)):
						near = true
			if not near or band.get_noise_2d(x * K, y * K) < -0.12:
				continue
			if soil_c:
				tiles[y * width + x] = PEAT_STONE if t == FEN_PEAT else DIRT_STONE
			else:
				tiles[y * width + x] = STONE_PEAT if fen else STONE_DIRT

func checksum() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(tiles)
	return ctx.finish().hex_encode()

func biome_at(x: int) -> int:
	return biome[clampi(x, 0, width - 1)]


# --- Gulth chests (11:41) ---------------------------------------------------------------------------------------
## About one chest per 60-80 columns (a surface ruin floor when the stretch has a ruin and the coin says so, else a
## cave floor), plus a rarer deep-cave chest (40 % of stretches, the bottom third). Never near the starter house, the
## nave, a trader camp or the spawn; never in water. Contents are rolled here from the seed, so a seed always hides the
## same chests with the same loot; each opens once per world (World.opened_chests).
const CHEST_FLOOR := [DIRT, ASH_GRASS, STONE, CUTSTONE, EMBER_ORE, ICE, BEDROCK, PLANK, ASH_SOIL, FEN_GRASS, FEN_PEAT, PALEGLEAM, DIRT_STONE, STONE_DIRT, PEAT_STONE, STONE_PEAT]
func _place_chests(rng: RandomNumberGenerator) -> void:
	var avoid: Array = [[spawn_cell.x, 10]]
	for st: Dictionary in structures:
		var t := String(st.type)
		if t in ["house", "nave", "cistern", "stillvault", "trader_camp"]:
			avoid.append([int((st.cell as Vector2i).x), {"house": 10, "nave": 22, "cistern": 22, "stillvault": 22, "trader_camp": 8}[t]])
	var x := rng.randi_range(8, 24)
	while x < width - 8:
		var x1 := mini(x + rng.randi_range(60, 80), width - 8)
		var c := Vector2i(-1, -1)
		var kind := "cave"
		var ruins: Array = structures.filter(func(s): return String(s.type) == "ruin" and int(s.center_x) >= x and int(s.center_x) < x1)
		if not ruins.is_empty() and rng.randf() < 0.6:
			c = _ruin_floor(rng, int(ruins[rng.randi_range(0, ruins.size() - 1)].center_x), avoid)
			kind = "ruin"
		if c.x < 0:
			c = _cave_floor(rng, x, x1, false, avoid)
			kind = "cave"
		if c.x >= 0:
			_add_chest(c, kind)
		if rng.randf() < 0.4:
			var dc := _cave_floor(rng, x, x1, true, avoid)
			if dc.x >= 0:
				_add_chest(dc, "deep")
		x = x1

func _chest_ok(c: Vector2i, avoid: Array) -> bool:
	if c.x < 2 or c.x >= width - 2 or c.y < 3 or c.y >= height - 2:
		return false
	for a: Array in avoid:
		if absi(c.x - int(a[0])) < int(a[1]):
			return false
	for ch: Dictionary in chests:
		if (ch.cell as Vector2i).distance_to(c) < 12.0:
			return false
	return get_t(c.x, c.y) == AIR and get_t(c.x, c.y - 1) == AIR and int(get_t(c.x, c.y + 1)) in CHEST_FLOOR \
		and not pool.has(c) and not pool.has(c + Vector2i(0, 1))

func _ruin_floor(rng: RandomNumberGenerator, cx: int, avoid: Array) -> Vector2i:
	for i in 8:
		var x := cx + rng.randi_range(-3, 3)
		for y in range(2, height - 2):
			if get_t(x, y) != AIR and get_t(x, y) != LEAVES and get_t(x, y) != TRUNK:
				var c := Vector2i(x, y - 1)
				if _chest_ok(c, avoid):
					return c
				break
	return Vector2i(-1, -1)

func _cave_floor(rng: RandomNumberGenerator, x0: int, x1: int, deep: bool, avoid: Array) -> Vector2i:
	for i in 60:
		var x := rng.randi_range(x0, x1 - 1)
		var top := int(height * 0.7) if deep else surface[x] + 6
		var bot := height - 4 if deep else int(height * 0.68)
		if bot <= top:
			continue
		var y := rng.randi_range(top, bot)
		if get_t(x, y) != AIR:
			continue
		while y < height - 2 and get_t(x, y + 1) == AIR:
			y += 1
		var c := Vector2i(x, y)
		if (deep or y > surface[x] + 4) and _chest_ok(c, avoid):
			return c
	return Vector2i(-1, -1)

func _add_chest(c: Vector2i, kind: String) -> void:
	var b := "frost" if frost.size() > c.x and frost[c.x] == 1 else String(BIOME_NAMES[biome[c.x]]).to_lower()
	var lr := RandomNumberGenerator.new()
	lr.seed = _sseed("chest_loot") + c.x * 7919 + c.y * 104729
	var deep := kind == "deep"
	var loot := {"gulth": lr.randi_range(40, 60) if deep else lr.randi_range(15, 45), "items": {}, "recipe": "", "card": ""}
	if lr.randf() < (0.7 if deep else 0.5):
		var mat: String = {"frost": "rime_shard", "ashwood": "ember_resin", "cutstone": "cutstone"}.get(b, "ember_ore")
		loot.items[mat] = lr.randi_range(2, 4) if mat != "cutstone" else lr.randi_range(4, 8)
		if lr.randf() < 0.5:
			loot.items["ember_ore"] = int(loot.items.get("ember_ore", 0)) + lr.randi_range(1, 3)
	var roll := lr.randf()
	var pool_r := Gear.trader_pool()
	if roll < (0.25 if deep else 0.12) and not pool_r.is_empty():
		loot.recipe = String(pool_r[lr.randi_range(0, pool_r.size() - 1)])
	elif roll < (0.40 if deep else 0.22):
		loot.card = String(Shop.PAGES[lr.randi_range(0, Shop.PAGES.size() - 1)])
	chests.append({"cell": c, "kind": kind, "biome": b, "loot": loot})

## Gatherable herb props on air cells (batch 2 STEP 4). Own stream, never writes tiles, skips
## the spawn / house / nave / camps (ice_clear) and cells that already have a frost prop.
## Veil moss on open Pale Fen grass (own stream, air props only). Does not consume the palefen
## rng or write tiles, so GEN_VERSION stays 11 and checksums match.
func _place_veil_moss(rng: RandomNumberGenerator) -> void:
	if palefen.is_empty():
		return
	for x in width:
		if palefen[x] != 1 or ice_clear(x):
			continue
		var s := int(surface[x])
		if get_t(x, s) != FEN_GRASS or get_t(x, s - 1) != AIR:
			continue
		var c := Vector2i(x, s - 1)
		if palefen_props.has(c) or herb_props.has(c):
			continue
		if rng.randf() < 0.12:
			palefen_props[c] = "veil_moss"

func _place_herbs(rng: RandomNumberGenerator) -> void:
	herb_props.clear()
	for x in range(2, width - 2):
		if ice_clear(x):
			continue
		var s := int(surface[x])
		var ground := Vector2i(x, s - 1)
		if s >= 2 and get_t(x, s - 1) == AIR and GameData.is_solid(get_t(x, s)) and not frost_props.has(ground) and not pool.has(ground):
			if not herb_props.has(Vector2i(x - 1, s - 1)):
				if biome[x] == Biome.ASHWOOD and rng.randf() < 0.12:
					herb_props[ground] = "ashsprig"
				elif (biome[x] == Biome.FROST or (not frost.is_empty() and frost[x] != 0)) and rng.randf() < 0.05:
					herb_props[ground] = "rimefrond"
				elif biome[x] == Biome.PALEFEN and rng.randf() < 0.10:
					herb_props[ground] = "veilfrond"
		# cave floors: well below the surface, solid under an air cell
		var y := s + 6
		while y < height - 3:
			if get_t(x, y) == AIR and GameData.is_solid(get_t(x, y + 1)) and not frost_props.has(Vector2i(x, y)) and not pool.has(Vector2i(x, y)):
				if rng.randf() < 0.028:
					herb_props[Vector2i(x, y)] = "cinderspore"
					y += 3
				else:
					y += 1
			else:
				y += 1

## Scarce / Harsh (ore_abundance <= 0.6): a guaranteed 4-tile ember vein in the first cave within 80 tiles of spawn.
func _place_starter_vein(rng: RandomNumberGenerator) -> void:
	starter_vein.clear()
	if settings.ore_abundance > 0.6001:
		return
	var sx := spawn_cell.x
	var best := Vector2i(-1, -1)
	var best_d := 9999
	var x0 := maxi(3, sx - 80)
	var x1 := mini(width - 3, sx + 80)
	for x in range(x0, x1 + 1):
		if ice_clear(x):
			continue
		var s := int(surface[x])
		var y := s + 5
		while y < height - 4:
			if get_t(x, y) == AIR and GameData.is_solid(get_t(x, y + 1)):
				var d := absi(x - sx)
				if d < best_d:
					best_d = d
					best = Vector2i(x, y + 1)
				break
			y += 1
	if best.x < 0:
		return
	var acc: Array = []
	var q: Array = [best]
	var seen := {}
	while not q.is_empty() and acc.size() < 4:
		var c: Vector2i = q.pop_front()
		if seen.has(c):
			continue
		seen[c] = true
		var t := get_t(c.x, c.y)
		if t in [BEDROCK, CUTSTONE, AIR, PLANK, ICE]:
			continue
		if not GameData.is_solid(t):
			continue
		if ice_clear(c.x):
			continue
		set_t(c.x, c.y, EMBER_ORE)
		acc.append(c)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			q.append(c + d)
	starter_vein = acc

## Cinderblight crater + blighted surface seed. No-op when density is Off. Never eats spawn / house / traders / nave / bedrock / cutstone / ore.
func _place_cinderblight(rng: RandomNumberGenerator) -> void:
	blight_cells.clear()
	var dens := clampi(int(settings.get("cinderblight")), 0, 3)
	if dens <= 0:
		return
	var sx := spawn_cell.x
	var rad: int = [0, 6, 8, 11][dens]
	var seed_n: int = [0, 6, 8, 12][dens]
	var candidates: Array = []
	for x in range(maxi(rad + 2, sx + 40), mini(width - rad - 2, sx + 80) + 1):
		if _blight_reserved(x):
			continue
		if biome[x] == Biome.ASHWOOD:
			candidates.append(x)
	if candidates.is_empty():
		for x in range(maxi(rad + 2, sx - 80), mini(width - rad - 2, sx - 40) + 1):
			if _blight_reserved(x):
				continue
			if biome[x] == Biome.ASHWOOD:
				candidates.append(x)
	if candidates.is_empty():
		for x in range(maxi(rad + 2, sx + 40), mini(width - rad - 2, sx + 80) + 1):
			if not _blight_reserved(x):
				candidates.append(x)
	if candidates.is_empty():
		return
	var cx: int = candidates[rng.randi_range(0, candidates.size() - 1)]
	# shallow crater: shave the crust, leave a bowl of air
	for x in range(cx - rad, cx + rad + 1):
		if _blight_reserved(x):
			continue
		var u := 1.0 - absf(float(x - cx)) / float(maxi(rad, 1))
		var dip := int(round(u * (2 + dens)))
		var s := int(surface[x])
		for i in dip:
			var y := s - i
			if y < 2:
				break
			var t := get_t(x, y)
			if t in [BEDROCK, CUTSTONE, EMBER_ORE, PLANK]:
				continue
			set_t(x, y, AIR)
		var floor := s + 1
		if floor < height - 2 and GameData.is_solid(get_t(x, floor)) and get_t(x, floor) not in [BEDROCK, CUTSTONE, EMBER_ORE, PLANK]:
			if get_t(x, floor) != STONE:
				set_t(x, floor, ASH_SOIL)
			blight_cells[Vector2i(x, floor)] = true
			var top := Vector2i(x, floor - 1)
			if get_t(x, floor - 1) in [ASH_GRASS, DIRT, ASH_SOIL, LEAVES, TRUNK]:
				blight_cells[top] = true
	# extra seed along the surface near the crater
	var added := 0
	var x = cx
	var dir := 1
	var step := 0
	while added < seed_n and step < rad * 4:
		var xx := cx + dir * ((step / 2) + 1)
		step += 1
		dir *= -1
		if xx < 2 or xx >= width - 2 or _blight_reserved(xx):
			continue
		var s2 := int(surface[xx])
		var c2 := Vector2i(xx, s2)
		if get_t(xx, s2) in [ASH_GRASS, ASH_SOIL, DIRT, LEAVES, TRUNK]:
			blight_cells[c2] = true
			added += 1
		elif GameData.is_solid(get_t(xx, s2)):
			blight_cells[c2] = true
			added += 1

func _blight_reserved(x: int) -> bool:
	if ice_clear(x):
		return true
	if absi(x - spawn_cell.x) <= 12:
		return true
	return false

## One bound Latchwright in a cave (air prop, never writes tiles).
func _place_latchwright(rng: RandomNumberGenerator) -> void:
	latchwright_cell = Vector2i(-1, -1)
	var sx := spawn_cell.x
	var picks: Array = []
	for x in range(maxi(4, sx - 140), mini(width - 4, sx + 140) + 1):
		if ice_clear(x) or absi(x - sx) < 24:
			continue
		var s := int(surface[x])
		var y := s + 6
		while y < height - 4:
			if get_t(x, y) == AIR and GameData.is_solid(get_t(x, y + 1)) and not frost_props.has(Vector2i(x, y)) and not pool.has(Vector2i(x, y)):
				if absi(x - sx) >= 28:
					picks.append(Vector2i(x, y))
				break
			y += 1
	if picks.is_empty():
		return
	latchwright_cell = picks[rng.randi_range(0, picks.size() - 1)]
