## The live tile world: owns WorldGen data and streams it into chunked TileMapLayers.
## Every edit goes through set_tile() so chunks, drops and temp tiles stay in sync.
class_name World
extends Node2D

signal tile_changed(cell: Vector2i, old_id: int, new_id: int)
signal back_wall_changed(cell: Vector2i)   # batch 12: a back wall was placed or taken down (torches hang on them)

const TILE := 32   # Squid 32 px atlas (was 16 until 2026-11-30; old saves migrate in Saves)
const LEGACY_TILE := 16
const CHUNK := 16  # 512 px chunks (same pixel size as the 16 px build)
const LOAD_RADIUS := Vector2i(2, 2)    # chunks around the focus kept loaded
const UNLOAD_RADIUS := Vector2i(4, 3)
const MAX_LOADS_PER_FRAME := 3

var gen := WorldGen.new()
var tileset: TileSet
var chunks: Dictionary = {}            # Vector2i -> {"fg": TileMapLayer, "bg": TileMapLayer}
var temp_tiles: Dictionary = {}        # Vector2i -> {"t": seconds_left, "then": id}
var edits: Dictionary = {}             # Vector2i -> id : player/spell edits vs generated world (saved as diff)
var liquids: Liquids
var liquid_fx: Node2D
var drop_scene_script: Script = preload("res://scripts/entities/drop.gd")
var overlay: Node2D
var herb_fx: Node2D
var _herb_fx_cell := Vector2i(-99999, -99999)
var _stream_fc := Vector2i(-99999, -99999)
var _stream_pending := false
var highlight_cell := Vector2i(-1, -1)
var highlight_ok := false
var mine_progress := 0.0
var smart_mode := ""      # Milestone 1: "mine" / "torch" while the smart cursor owns the highlight
var _smart_drawn := ""
var _clock := 0.0

func setup(p_seed: int, w: int = 400, h: int = 110) -> void:
	var st := WorldSettings.make(p_seed)
	st.width = w
	st.height = h
	setup_with(st)

func setup_with(st: WorldSettings) -> void:
	var contact := get_node_or_null("ContactFx")
	if contact:
		contact.clear()
	if liquids == null:
		liquids = Liquids.new(self)
	liquids.reset()
	edits.clear()
	raid_state = {}
	clock_s = -1.0
	shop_state = {}
	herbs_taken = {}
	plots = {}
	farm_rained = false
	day_index = 0
	hollow_wake_active = false
	hollow_wake_noted = false
	blight = {}
	blight_t = 10.0
	latchwright_freed = false
	gen9_note_shown = false
	gen10_note_shown = false
	gen11_note_shown = false
	chart_bits = PackedByteArray()
	chart_img = null
	chart_tex = null
	chart_dirty = false
	chart_last = Vector2i(-999999, -999999)
	chart_rev = 0
	chart_mini = null
	chart_mini_tex = null
	chart_mini_at = Vector2i(-999999, -999999)
	chart_mini_dirty = false
	waymarks = []
	built = {}
	holes = {}
	lintels = {}
	back_walls = {}
	slopes = {}
	strands = {}
	spans = {}
	stairs = {}
	beacon_cells = []
	sky_weather = "clear"
	weather_save = {}
	quest_state = {}
	if has_meta("build_map"):
		var bm: Variant = get_meta("build_map")
		if bm is TileMapLayer and is_instance_valid(bm):
			(bm as TileMapLayer).clear()
	for c in chunks.values():
		_free_chunk(c)
	chunks.clear()
	temp_tiles.clear()
	var mfx := get_node_or_null("MilestoneFx") as MilestoneFx
	if mfx:
		mfx.clear_ore()
		mfx.refresh_bridges()
	for d in get_tree().get_nodes_in_group("drops"):
		d.queue_free()
	gen.generate_with(st)
	house_cells = {}
	house_back = {}
	_back_src = -1
	trader_homes = {}
	housing_pending = []
	house_floor = {}
	for stc: Dictionary in gen.structures:
		for lc: Vector2i in stc.get("lintels", []):
			lintels[lc] = true
		if stc.type == "house":
			for k in int(stc.w):   # Squid's built floor row (floor_l / floor_a,b / floor_r), painted by hand
				house_floor[Vector2i(int(stc.x0) + k, int(stc.floor))] = "floor_l" if k == 0 else ("floor_r" if k == int(stc.w) - 1 else ("floor_a" if k % 2 == 1 else "floor_b"))
			for dy in range(1, int(stc.h) + 1):
				for k in int(stc.w):
					var hc := Vector2i(int(stc.x0) + k, int(stc.floor) - dy)
					if dy == int(stc.h) or k == 0 or k == int(stc.w) - 1:
						house_cells[hc] = true
					else:
						house_back[hc] = dy == 1   # interior: Squid's plank back wall (wainscot on the floor row)
	if tileset == null:
		tileset = TilesetBuilder.build()
	TilesetBuilder.apply_tier(tileset)
	_bind_grades()   # core grade + palefen-near variant; null on the low tier
	_build_bounds()
	if overlay == null:
		overlay = Node2D.new()
		overlay.name = "Overlay"
		overlay.z_index = 20
		overlay.draw.connect(_draw_overlay)
		add_child(overlay)
	if herb_fx == null:
		herb_fx = Node2D.new()
		herb_fx.name = "HerbFx"
		herb_fx.z_index = 4
		herb_fx.draw.connect(_draw_herbs)
		add_child(herb_fx)
	if liquid_fx == null:
		liquid_fx = preload("res://scripts/systems/liquid_view.gd").new()
		liquid_fx.name = "LiquidFx"
		liquid_fx.world = self
		add_child(liquid_fx)
	liquid_fx.queue_redraw()
	var ov := get_node_or_null("OreView")
	if ov == null:
		ov = preload("res://scripts/systems/ore_view.gd").new()
		ov.name = "OreView"
		ov.world = self
		add_child(ov)
	else:
		ov.refresh()
	mining_cursor = {}

## Per-biome grade (RenderFX.grade_material) on every chunk tile layer; null = ungraded (low tier).
## grade / grade_em are the cheaper path (no residual Pale Fen LUT). grade_pf* is used only on
## chunks that overlap a Pale Fen blend, so a surface walk far from the fen keeps the old shader.
var grade: ShaderMaterial
var grade_em: ShaderMaterial   # the unshaded twin for the emissive layer
var grade_pf: ShaderMaterial
var grade_pf_em: ShaderMaterial
func _bind_grades() -> void:
	grade = RenderFX.grade_material(gen)
	grade_em = RenderFX.grade_material(gen, true)
	grade_pf = null
	grade_pf_em = null
	if grade != null and gen != null and gen.palefen_grade_near(0, gen.width, 0):
		grade_pf = RenderFX.grade_material(gen, false, true)
		grade_pf_em = RenderFX.grade_material(gen, true, true)

func _chunk_needs_palefen(k: Vector2i) -> bool:
	return grade_pf != null and gen != null and gen.palefen_grade_near(k.x * CHUNK, k.x * CHUNK + CHUNK, RenderFX.BLEND_COLS + 2)

func grade_for_chunk(k: Vector2i) -> ShaderMaterial:
	return grade_pf if _chunk_needs_palefen(k) else grade

func em_for_chunk(k: Vector2i) -> Material:
	if _chunk_needs_palefen(k) and grade_pf_em != null:
		return grade_pf_em
	return em_material()

func set_grade(m: ShaderMaterial) -> void:
	if m == null:
		grade = null
		grade_em = null
		grade_pf = null
		grade_pf_em = null
	else:
		_bind_grades()
	for key: Vector2i in chunks:
		var c: Dictionary = chunks[key]
		var gm := grade_for_chunk(key)
		for layer_k: String in ["bg", "bw", "fg"]:
			(c[layer_k] as TileMapLayer).material = gm
		if c.get("em") == null and RenderFX.features().emissive:
			_add_em(c, key)   # a chunk loaded on the low tier gets its emissive layer when the tier comes back
		if c.get("em") != null:
			(c.em as TileMapLayer).material = em_for_chunk(key)
			(c.em as TileMapLayer).visible = bool(RenderFX.features().emissive)

func _new_em_layer(name: String, mat: Material = null) -> TileMapLayer:
	var em := TileMapLayer.new()   # emissive pixels, unshaded: they read in the dark; skipped on the low tier
	em.name = name
	em.tile_set = TilesetBuilder.emissive_tileset()
	em.collision_enabled = false
	em.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	em.material = mat if mat != null else em_material()
	return em

func _add_em(c: Dictionary, key: Vector2i = Vector2i.ZERO) -> void:
	if c.get("em") != null:
		return
	var fg: TileMapLayer = c.fg
	var em := _new_em_layer(String(fg.name).replace("Chunk", "Emissive"), em_for_chunk(key))
	var any := false
	for uc: Vector2i in fg.get_used_cells():
		var sid := fg.get_cell_source_id(uc)
		var ac := fg.get_cell_atlas_coords(uc)
		if TilesetBuilder.is_emissive(sid, ac):
			em.set_cell(uc, sid, ac)
			any = true
	if not any:
		em.free()
		c["em"] = null
		if fg.has_meta("em"):
			fg.remove_meta("em")
		return
	fg.set_meta("em", em)
	add_child(em)
	c["em"] = em

func em_material() -> Material:
	if grade_em != null:
		return grade_em
	var emm := ShaderMaterial.new()
	emm.shader = preload("res://shaders/emissive.gdshader")
	return emm

func world_size_px() -> Vector2:
	return Vector2(gen.width * TILE, gen.height * TILE)

func spawn_position() -> Vector2:
	return cell_center(gen.spawn_cell)

# --- coordinates ---------------------------------------------------------
## A count given in 16 px tiles (older data / docs) as 32 px tiles, rounded up so walls never get shorter than asked.
static func legacy_tiles(n: float) -> int:
	return maxi(1, ceili(n * LEGACY_TILE / float(TILE)))

static func to_cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))

static func cell_center(c: Vector2i) -> Vector2:
	return Vector2(c.x * TILE + TILE * 0.5, c.y * TILE + TILE * 0.5)

func get_tile(c: Vector2i) -> int:
	return gen.get_t(c.x, c.y)

func is_solid_cell(c: Vector2i) -> bool:
	return GameData.is_solid(get_tile(c))

func is_solid_at(p: Vector2) -> bool:
	return is_solid_cell(to_cell(p))

func surface_y(x_cell: int) -> int:
	for y in gen.height:
		if GameData.is_solid(gen.get_t(x_cell, y)):
			return y
	return gen.height

func biome_name_at(p: Vector2) -> String:
	var x := clampi(to_cell(p).x, 0, gen.width - 1)
	var b := gen.biome_at(x)
	return "Frost reach" if b == WorldGen.Biome.FROST else String(WorldGen.BIOME_NAMES[b])

# --- edits -----------------------------------------------------------------
## Arena gates / shutter columns: world-owned temporary tiles that are never written to the save diff.
var raid_state: Dictionary = {}
var clock_s := -1.0                # WorldClock time (-1 = new world, clock picks its default)
var built: Dictionary = {}         # cells the player placed (walls a raid may breach under the 8 s sealed-path rule)
var chest_note_shown := false     # v7-and-older world: the one-time "Chests appear in new worlds." note was shown
var opened_chests: Dictionary = {}   # "x,y" -> true: worldgen chests already opened (each opens once per world)
var herbs_taken: Dictionary = {}     # "x,y" -> true: gathered herb props (gen.herb_props stays seeded)
var plots: Dictionary = {}          # "x,y" -> {crop, stage, watered}: tillable farm overlay (not worldgen tiles)
var farm_rained := false            # precip reached a plot this day (dawn growth)
var day_index := 0                  # mirrors WorldClock.day_index (rarity of The Hollow Wake)
var hollow_wake_active := false
var hollow_wake_noted := false      # begin-note already shown for this activation
var blight: Dictionary = {}         # "x,y" -> true, Cinderblight (gen seed + spread)
var blight_t := 10.0
var latchwright_freed := false
var gen9_note_shown := false
var gen10_note_shown := false
var gen11_note_shown := false   # v11 Pale Fen / Stillvault note for older worlds
var chart_bits: PackedByteArray = PackedByteArray()
var chart_img: Image
var chart_tex: ImageTexture
var chart_dirty := false
var chart_last := Vector2i(-999999, -999999)
var chart_rev := 0
var chart_mini: Image
var chart_mini_tex: ImageTexture
var chart_mini_at := Vector2i(-999999, -999999)
var chart_mini_dirty := false
var waymarks: Array = []   # Vector2i pins on the Waychart
# Still-water overlay cache: rebuilt when the view cell or the tiles/back walls change.
var _fish_water_stamp := 0
var _fish_water_stamp_at := -1
var _fish_water_cell := Vector2i(-999999, -999999)
var _fish_water_cache: Array = []   # {cell, col, lip, lip_col}
func set_opened_chests(keys: Variant) -> void:
	opened_chests = {}
	if keys is Array:
		for k: Variant in keys:
			opened_chests[String(k)] = true

func set_herbs_taken(keys: Variant) -> void:
	herbs_taken = {}
	if keys is Array:
		for k: Variant in keys:
			herbs_taken[String(k)] = true

var shop_state: Dictionary = {}    # Peddler stock per trader camp + restock bookkeeping   # RaidDirector.to_dict(): saved under "raids" in the world file
var arena_tiles: Dictionary = {}   # cell -> original id
var holes: Dictionary = {}         # raid wall holes: cell -> {"mat": "plank"|"stone", "role": "top"|"bottom"} (AIR, drawn as Squid's hole cells)
var lintels: Dictionary = {}       # wall cells drawn as a lintel (above a door or a 2-tall hole)
var house_floor: Dictionary = {}   # starter-house floor row cell -> Squid piece name (counts as wall for masks)
var trader_homes: Dictionary = {}   # trader camp_key -> [x, y] stand cell of the player room he lives in (Housing)
var housing_pending: Array = []      # [[x, y]] valid rooms waiting for a trader (moves in at dawn)
var _back_src := -1                 # cached house_back_src() (-1 = recount)
var house_back: Dictionary = {}    # starter-house interior cell -> floor row (back wall art on the bg layer)
## Back walls live on their own layer (like Terraria): never solid, never in the tile diff, never a raider path.
## Player-placed: cell -> "wood" | "stone". The starter-house interior (house_back) counts as back wall too.
var back_walls: Dictionary = {}
var slopes: Dictionary = {}   # cell -> shape name (Bevel Mallet; empty = full block)
var strands: Dictionary = {}  # giltstrand cells (Wiring; empty on old saves)
var spans: Dictionary = {}    # Spanboard cells (BaseBuild; empty on old saves)
var stairs: Dictionary = {}   # Rise Step cells -> facing (BaseBuild; empty on old saves)
var beacon_cells: Array = []  # Haven Beacon feet (Cinderblight ward)
var sky_weather := "clear"   # rain / storm / clear (snow is rain in frost; Weather writes this)
var quest_state: Dictionary = {}  # Quests (townsfolk + daily catch); empty on old saves
var weather_save: Dictionary = {}  # sky + Relentless overlay; empty on old saves
const BACK_WALL_ITEMS := {"backwall_wood": "wood", "backwall_stone": "stone"}
const BACK_MODULATE := Color(1, 1, 1)   # Squid painted back walls darker + lower contrast already (lights need to read on them)
var house_cells: Dictionary = {}   # starter-house envelope (its cutstone, once upgraded, draws as stone wall)

func set_arena_tile(c: Vector2i, id: int) -> void:
	if not arena_tiles.has(c):
		arena_tiles[c] = get_tile(c)
	set_tile(c, id)
	edits.erase(c)

func restore_arena_tiles() -> void:
	for c in arena_tiles.keys():
		set_tile(c, int(arena_tiles[c]))
		edits.erase(c)
	arena_tiles.clear()

func set_slope(c: Vector2i, shape: String) -> void:
	if c.x < 0 or c.y < 0 or c.x >= gen.width or c.y >= gen.height:
		return
	if shape == "" or not Hammer.SHAPES.has(shape):
		slopes.erase(c)
	else:
		slopes[c] = shape
	_repaint(c)
	tile_changed.emit(c, get_tile(c), get_tile(c))
	Chart.on_tile_changed(self, c)

func set_tile(c: Vector2i, id: int) -> void:
	if c.x < 0 or c.y < 0 or c.x >= gen.width or c.y >= gen.height:
		return
	var old := gen.get_t(c.x, c.y)
	if old == id:
		return
	if liquids != null and not liquids.ready and not liquids.suspended:
		liquids.ensure()
	gen.set_t(c.x, c.y, id)
	_fish_water_stamp += 1
	temp_tiles.erase(c)
	if id != WorldGen.ICE:
		edits[c] = id
	if id == WorldGen.AIR or Hammer.family_of(id) == "":
		slopes.erase(c)
	if id != WorldGen.AIR:
		holes.erase(c)   # a wall placed back into a hole closes it
		if spans.has(c) or stairs.has(c):
			spans.erase(c)
			stairs.erase(c)
			if has_meta("build_map"):
				var bm: Variant = get_meta("build_map")
				if bm is TileMapLayer and is_instance_valid(bm):
					(bm as TileMapLayer).erase_cell(c)
	for d: Vector2i in [Vector2i.ZERO, Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(1, 1),
			Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		_repaint(c + d)   # exposed edges / corners (8-neighbour peering) and wall / hole masks of the neighbours
	DarkWalls.update(self, c)   # batch 11: the 5x5 block whose visible depth can change
	if house_cells.has(c):
		_house_wall_changed()
	if liquids != null and liquids.ready:
		liquids.on_tile(c)
	tile_changed.emit(c, old, id)
	Farming.clear_if_gone(self, c)
	Farming.clear_if_gone(self, c + Vector2i(0, 1))
	Chart.on_tile_changed(self, c)

## Interior back wall of the starter house: Squid's plank set, or the stone set once most of the house walls are
## stone (stone_32 backwall a / b / wainscot).
func house_back_src() -> int:
	if _back_src < 0:
		var st := 0
		var pl := 0
		for hc: Vector2i in house_cells:
			var ws := wall_src(hc)
			if ws == TilesetBuilder.SRC_STONE:
				st += 1
			elif ws == TilesetBuilder.SRC_PLANK:
				pl += 1
		_back_src = TilesetBuilder.SRC_STONE if st > pl else TilesetBuilder.SRC_PLANK
	return _back_src

func has_back_wall(c: Vector2i) -> bool:
	return back_walls.has(c) or house_back.has(c)

## Something to hang a back-wall torch on: a back wall, or the cave's own rock below the surface (every underground cell has it).
func back_support(c: Vector2i) -> bool:
	if has_back_wall(c):
		return true
	return c.x >= 0 and c.y >= 0 and c.x < gen.width and c.y < gen.height and c.y > gen.surface[c.x]

## Place a back wall ("wood" / "stone") at `c`: "" or why not. Any non-solid cell; solid cells hide it anyway.
func place_back_wall(c: Vector2i, mat: String) -> String:
	if c.x < 0 or c.y < 0 or c.x >= gen.width or c.y >= gen.height:
		return "Out of the world"
	if not mat in ["wood", "stone"]:
		return "Not a back wall"
	if has_back_wall(c):
		return "Already has a back wall"
	if is_solid_cell(c):
		return "Blocked"
	back_walls[c] = mat
	_fish_water_stamp += 1
	_repaint(c)
	back_wall_changed.emit(c)
	return ""

## Remove a player back wall: its material, or "" if there was none (the starter house's own wall stays).
func remove_back_wall(c: Vector2i) -> String:
	if not back_walls.has(c):
		return ""
	var mat := String(back_walls[c])
	back_walls.erase(c)
	_fish_water_stamp += 1
	_repaint(c)
	back_wall_changed.emit(c)
	return mat

## Back-wall art piece name at `c` (floor row = wainscot), for the bw layer.
func _back_piece(c: Vector2i, wood: bool) -> String:
	if GameData.is_solid(gen.get_t(c.x, c.y + 1)):
		return "wood_wainscot" if wood else "wainscot"
	var sid := TilesetBuilder.SRC_PLANK if wood else TilesetBuilder.SRC_STONE
	var opts: Array = BACK_WOOD if wood else BACK_STONE
	return _hash_piece(TilesetBuilder.wall_info(sid).back, opts, c, 201)

## Squid's refine back-wall variants (stone a-d: chip / crack / missing brick; wood a-c), by position hash; only the
## pieces the sheet actually has.
const BACK_STONE := ["a", "b", "c", "d"]
const BACK_WOOD := ["wood_a", "wood_b", "wood_c"]
const BACK_HOUSE := ["a", "b", "c"]
func _hash_piece(have: Dictionary, opts: Array, c: Vector2i, salt: int) -> String:
	var ok: Array = opts.filter(func(n: String) -> bool: return have.has(n))
	return String(opts[0]) if ok.is_empty() else String(ok[RenderFX.pick(c, ok.size(), salt)])

func _paint_bw(bw: TileMapLayer, c: Vector2i) -> void:
	if back_walls.has(c):
		var wood := String(back_walls[c]) == "wood"
		var sid := TilesetBuilder.SRC_PLANK if wood else TilesetBuilder.SRC_STONE
		var bk: Dictionary = TilesetBuilder.wall_info(sid).back
		var nm := _back_piece(c, wood)
		if bk.has(nm):
			bw.set_cell(c, sid, bk[nm])
			return
	if house_back.has(c):
		_paint_back(bw, c)
		return
	bw.erase_cell(c)

## Natural background: earth near the surface; deeper, the cave's own cobble stone (darkened by the bg modulate), like
## Squid's frost mock, instead of the old flat #26262d (BACKWALL_STONE). Squid's stone_32 back-wall bricks are the
## player's stone back wall (back_walls), not natural rock.
func _paint_bg(bg: TileMapLayer, c: Vector2i) -> void:
	if c.y <= gen.surface[c.x]:
		return
	if not gen.poi_cells.is_empty() and gen.poi_cells.has(c):   # Milestone 1: a room's own backdrop (looks only)
		var pk := String(gen.poi_cells[c])
		# Layer 7 v2: generated special rooms show the carved ruin backdrop instead of their flat room fill.
		if pk in ["cabin", "shrine", "vault", "rescue"]:
			bg.erase_cell(c)
			return
		if pk != "rescue":
			var wood := pk == "cabin"
			var sid := TilesetBuilder.SRC_PLANK if wood else TilesetBuilder.SRC_STONE
			var bk: Dictionary = TilesetBuilder.wall_info(sid).back
			var nm := _back_piece(c, wood)
			if bk.has(nm):
				bg.set_cell(c, sid, bk[nm])
				return
	# Layer 7 v2: shallow soil and shallow surface water keep their original back wall,
	# so the cavern backdrop cannot show through the pond or shallow dirt.
	var wet := liquids != null and liquids.cells.has(c)
	if wet or c.y <= gen.surface[c.x] + 1:
		if c.y > gen.surface[c.x] + 5:
			bg.set_cell(c, 0, TilesetBuilder.coord_for(WorldGen.STONE, c, false))
		else:
			bg.set_cell(c, 0, TilesetBuilder.coord_for(dug_back_id(c), c, false))
		return
	# Deeper excavated air stays empty so the cavern depth layers show through.
	bg.erase_cell(c)

## Squid's per-biome dug back wall near the surface (refine step 2): forest soil / roots in Ashwood, frost soil in the
## Frost reach (ice behind dug ice), ash in Cutstone. Deeper cells keep the cave cobble (Chaz's call).
func dug_back_id(c: Vector2i) -> int:
	match gen.biome_at(c.x):
		WorldGen.Biome.FROST:
			return TilesetBuilder.BACKWALL_ICE if gen.pool.has(c) else TilesetBuilder.BACKWALL_FROST   # a frozen pool cell (ice when generated)
		WorldGen.Biome.CUTSTONE:
			return TilesetBuilder.BACKWALL_ASH
	return TilesetBuilder.BACKWALL_EARTH

func _paint_back(bg: TileMapLayer, c: Vector2i) -> void:
	var sid := house_back_src()
	var bk: Dictionary = TilesetBuilder.wall_info(sid).back
	var bn := "wainscot" if bool(house_back[c]) else _hash_piece(bk, BACK_HOUSE, c, 202)
	if bk.has(bn):
		bg.set_cell(c, sid, bk[bn])

## Repaint the house back wall when a house wall changes material.
func _house_wall_changed() -> void:
	var was := _back_src
	_back_src = -1
	if house_back_src() == was:
		return
	for c: Vector2i in house_back:
		var key := Vector2i(floori(float(c.x) / CHUNK), floori(float(c.y) / CHUNK))
		if chunks.has(key):
			_paint_bw(chunks[key].bw, c)

## Back wall art at `c` on the back-wall layer: [source_id, atlas_coords] (tests / shots).
func back_art(c: Vector2i) -> Array:
	var key := Vector2i(floori(float(c.x) / CHUNK), floori(float(c.y) / CHUNK))
	if not chunks.has(key):
		return [-1, Vector2i(-1, -1)]
	var bg: TileMapLayer = chunks[key].bw
	return [bg.get_cell_source_id(c), bg.get_cell_atlas_coords(c)]

func _repaint(c: Vector2i) -> void:
	var key := Vector2i(floori(float(c.x) / CHUNK), floori(float(c.y) / CHUNK))
	if chunks.has(key):
		_paint_cell(chunks[key].fg, c, gen.get_t(c.x, c.y))
		BlendTiles.paint(self, chunks[key].get("bl", []), c)   # batch 10: this cell's merge-edge lips (8-neighbour mask)
		if c.x >= 0 and c.x < gen.width and c.y >= 0 and c.y < gen.height:
			_paint_bw(chunks[key].bw, c)
			_paint_bg(chunks[key].bg, c)

## Break a tile and spawn its drop. Returns the dropped item id ("" if none).
func break_tile(c: Vector2i, with_drop := true) -> String:
	var id := get_tile(c)
	var b: Dictionary = GameData.block(id)
	if id == WorldGen.AIR or float(b.get("hardness", 0.0)) < 0.0:
		return ""
	var was_built := built.has(c)
	var was_temp := temp_tiles.has(c)
	if was_temp and bool(temp_tiles[c].get("bridge", false)):   # Milestone 1: a Stone Bridge tile crumbles, no drop
		_end_temp(c)
		return ""
	built.erase(c)
	set_tile(c, WorldGen.AIR)
	if GameData.is_solid(id) and get_tile(c + Vector2i.UP) == WorldGen.TRUNK:
		fell_tree(c + Vector2i.UP, with_drop)
	var item: String = b.get("drop", "")
	if with_drop and not was_built and not was_temp:   # gear materials (data/gear.json): tier-2 gates
		if id == WorldGen.ICE:
			spawn_drop("rime_shard", cell_center(c), 1)   # natural ice only (not a spell's temporary ice)
		elif id == WorldGen.TRUNK and biome_name_at(cell_center(c)) == "Ashwood" and resin_roll(c):
			spawn_drop("ember_resin", cell_center(c), 1)
	if with_drop and item != "":
		# 32 px tiles hold 4x the 16 px volume: natural tiles yield double (Chaz) so totals stay about the same;
		# a tile the player placed gives back exactly the 1 it cost.
		spawn_drop(item, cell_center(c), 1 if was_built else int(b.get("drop_count", 2)))
	return item

## Ember resin: 1 in 3 Ashwood trunk cells, decided by the cell (same world, same trees, same resin).
func resin_roll(c: Vector2i) -> bool:
	return absi(hash(Vector3i(c.x, c.y, gen.settings.seed_value + 3301))) % 3 == 0

func spawn_drop(item: String, at: Vector2, count := 1) -> void:
	for i in count:
		var d: Node2D = drop_scene_script.new()
		d.item = item
		d.world = self
		d.position = at
		d.velocity = Vector2(randf_range(-40, 40), randf_range(-120, -60))
		add_child(d)

## Temporary tile (e.g. ice) that turns into `then_id` after `seconds`.
func set_temp_tile(c: Vector2i, id: int, seconds: float, then_id := WorldGen.AIR) -> bool:
	var cur := get_tile(c)
	if cur != WorldGen.AIR and not temp_tiles.has(c):
		return false
	set_tile(c, id)
	temp_tiles[c] = {"t": seconds, "then": then_id}
	return true

## Resolve every temporary tile now (used before saving: ice is never persisted).
func clear_temp_tiles() -> void:
	restore_arena_tiles()
	for c in temp_tiles.keys():
		_end_temp(c)

## Turn a temporary tile into its `then` id. A Stone Bridge tile puts back the edit record the cell had before.
func _end_temp(c: Vector2i) -> void:
	var tt: Dictionary = temp_tiles[c]
	temp_tiles.erase(c)
	set_tile(c, int(tt.then))
	if bool(tt.get("bridge", false)):
		var had: Variant = tt.get("edit", null)
		if had == null:
			edits.erase(c)
		else:
			edits[c] = had

func _physics_process(delta: float) -> void:
	if liquids != null and gen.width > 0 and gen.settings != null:
		liquids.tick(delta)

func _process(delta: float) -> void:
	_clock += delta
	if temp_tiles.is_empty():
		return
	var expired: Array = []
	for c in temp_tiles.keys():
		temp_tiles[c].t -= delta
		if temp_tiles[c].t <= 0.0:
			expired.append(c)
	var melted := false
	for c in expired:
		melted = melted or get_tile(c) == WorldGen.ICE
		_end_temp(c)
	if melted:
		Sfx.cue("ice_melt")   # Beans pack 7, once per batch: the Rime Wall collapsing into its ledge, and the ledge melting

# --- streaming -------------------------------------------------------------
func update_streaming(focus: Vector2, force_all := false) -> void:
	_herb_fx_maybe_redraw(focus, force_all)
	var fc := Vector2i(floori(focus.x / (TILE * CHUNK)), floori(focus.y / (TILE * CHUNK)))
	if not force_all and fc == _stream_fc and not _stream_pending:
		return
	_stream_fc = fc
	var max_c := Vector2i(ceili(float(gen.width) / CHUNK), ceili(float(gen.height) / CHUNK))
	var loads := 0
	# nearest first so the player never stands in an unloaded chunk
	var wanted: Array = []
	for cy in range(fc.y - LOAD_RADIUS.y, fc.y + LOAD_RADIUS.y + 1):
		for cx in range(fc.x - LOAD_RADIUS.x, fc.x + LOAD_RADIUS.x + 1):
			if cx < 0 or cy < 0 or cx >= max_c.x or cy >= max_c.y:
				continue
			var k := Vector2i(cx, cy)
			if not chunks.has(k):
				wanted.append(k)
	wanted.sort_custom(func(a, b): return (a - fc).length_squared() < (b - fc).length_squared())
	for k in wanted:
		if not force_all and loads >= MAX_LOADS_PER_FRAME:
			break
		_load_chunk(k)
		loads += 1
	_stream_pending = (not force_all) and loads >= MAX_LOADS_PER_FRAME and wanted.size() > loads
	for k in chunks.keys():
		if absi(k.x - fc.x) > UNLOAD_RADIUS.x or absi(k.y - fc.y) > UNLOAD_RADIUS.y:
			_free_chunk(chunks[k])
			chunks.erase(k)

## Drop a chunk's layers out of the tree now, not at the end of the frame: a queue_free'd TileMapLayer keeps its
## collision for the rest of the frame, so after travel the OLD world's tiles could push the freshly placed player
## into the new world's ground (the flaky "player didn't move" smoke failures: depenetration out of old terrain).
func _free_chunk(c: Dictionary) -> void:
	if c.get("em") != null:
		(c.em as TileMapLayer).queue_free()
	for layer: TileMapLayer in [c.fg, c.bg, c.bw] + (c.get("bl", []) as Array) + ([c.dk] if c.get("dk") != null else []):
		if is_instance_valid(layer):
			layer.collision_enabled = false
			if layer.get_parent() == self:
				remove_child(layer)
			layer.queue_free()

## What the loaded fg chunk shows at `c`: [source_id, atlas_coords] (tests / shots); [-1, (-1,-1)] if unloaded.
func cell_art(c: Vector2i) -> Array:
	var key := Vector2i(floori(float(c.x) / CHUNK), floori(float(c.y) / CHUNK))
	if not chunks.has(key):
		return [-1, Vector2i(-1, -1)]
	var fg: TileMapLayer = chunks[key].fg
	return [fg.get_cell_source_id(c), fg.get_cell_atlas_coords(c)]

func _load_chunk(k: Vector2i) -> void:
	var bg := TileMapLayer.new()
	bg.tile_set = tileset
	bg.collision_enabled = false
	bg.modulate = Color(0.42, 0.40, 0.48)   # cave backdrop: a touch lifted + cooler (Squid frost mock), still well under the terrain
	bg.z_index = -5
	var bw := TileMapLayer.new()   # back walls: their own layer between the cave background and the terrain
	bw.tile_set = tileset
	bw.collision_enabled = false
	bw.modulate = BACK_MODULATE
	bw.z_index = -4
	var fg := TileMapLayer.new()
	fg.tile_set = tileset
	fg.name = "Chunk_%d_%d" % [k.x, k.y]
	var x0 := k.x * CHUNK
	var y0 := k.y * CHUNK
	for y in range(y0, mini(y0 + CHUNK, gen.height)):
		for x in range(x0, mini(x0 + CHUNK, gen.width)):
			var id := gen.tiles[y * gen.width + x]
			if id != WorldGen.AIR or holes.has(Vector2i(x, y)) or gen.pool.has(Vector2i(x, y)) or gen.frost_props.has(Vector2i(x, y)) or gen.palefen_props.has(Vector2i(x, y)) \
					or twig_art(Vector2i(x, y), id).x >= 0:
				_paint_cell(fg, Vector2i(x, y), id)
			if house_back.has(Vector2i(x, y)) or back_walls.has(Vector2i(x, y)):
				_paint_bw(bw, Vector2i(x, y))
			_paint_bg(bg, Vector2i(x, y))
	# batch 10: merge-edge overlays on two layers right above the terrain (no collision; painted once here + on _repaint)
	var bl: Array = BlendTiles.new_layers(fg.z_index)
	BlendTiles.paint_chunk(self, bl, k, CHUNK)
	for layer: TileMapLayer in [bg, bw, fg] + bl:
		layer.material = grade_for_chunk(k)
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(bg)
	add_child(bw)
	add_child(fg)
	for layer: TileMapLayer in bl:
		add_child(layer)
	# batch 11: wall darkness (distance to open space, cached per chunk; recomputed locally in set_tile)
	var dk := DarkWalls.new_layer()
	DarkWalls.paint_chunk(self, dk, k, CHUNK)
	add_child(dk)
	chunks[k] = {"fg": fg, "bg": bg, "bw": bw, "em": null, "bl": bl, "dk": dk}
	if RenderFX.features().emissive:
		_add_em(chunks[k], k)

## Surface ruins (user 13:05): Cutstone-biome cutstone at the surface (the ruined-street crust, ruin walls and pillars)
## draws in the user's tan cobble. Visual only: the tile id, terrain, checksum and saves are unchanged; the nave arena
## and anything the player placed keep Squid's cut stone.
func is_ruin_cell(c: Vector2i) -> bool:
	if gen == null or c.x < 0 or c.x >= gen.width or built.has(c):
		return false
	if gen.biome[c.x] != WorldGen.Biome.CUTSTONE or c.y < int(gen.surface[c.x]) - 6 or c.y > int(gen.surface[c.x]) + 1:
		return false
	for s: Dictionary in gen.structures:
		if String(s.type) == "nave" and c.x >= int(s.get("x0", 0)) - 1 and c.x <= int(s.get("x1", -1)) + 1:
			return false
	return true

func _coord(c: Vector2i, id: int) -> Vector2i:
	if id == WorldGen.CUTSTONE and is_ruin_cell(c):
		return TilesetBuilder.ruin_coord(c, not GameData.is_solid(gen.get_t(c.x, c.y - 1)))
	if id == WorldGen.TRUNK and gen.get_t(c.x, c.y + 1) == WorldGen.LEAVES:
		return Vector2i(5, TilesetBuilder.TRUNK_TOP)   # a twig poking out of a leafy crown (v7): the forked top piece
	if id == WorldGen.TRUNK:
		var side := gen.get_t(c.x - 1, c.y) == WorldGen.LEAVES or gen.get_t(c.x + 1, c.y) == WorldGen.LEAVES
		var up := false
		for dx in [-1, 0, 1]:
			if gen.get_t(c.x + dx, c.y - 1) == WorldGen.LEAVES:
				up = true
		return TilesetBuilder.trunk_coord(c, gen.get_t(c.x, c.y + 1) == WorldGen.TRUNK, gen.get_t(c.x, c.y - 1) == WorldGen.TRUNK, side, up)
	if id == WorldGen.LEAVES:
		return TilesetBuilder.coord_for(id, c, gen.get_t(c.x, c.y - 1) != WorldGen.LEAVES)
	return TilesetBuilder.coord_for(id, c, not GameData.is_solid(gen.get_t(c.x, c.y - 1)))

## Wall material source for a cell: plank tiles always use the plank wall set; cutstone only when the player
## placed it or it is part of the house (natural cutstone stays the terrain block).
func wall_src(c: Vector2i) -> int:
	var id := gen.get_t(c.x, c.y)
	if id == WorldGen.PLANK:
		return TilesetBuilder.SRC_PLANK
	if id == WorldGen.CUTSTONE and (built.has(c) or house_cells.has(c)):
		return TilesetBuilder.SRC_STONE
	return 0

## N1 E2 S4 W8 bits for neighbours that are wall (same source if `sid` > 0, any wall if 0).
func wall_mask(c: Vector2i, sid: int) -> int:
	var m := 0
	var dirs := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for i in 4:
		var ns := wall_src(c + dirs[i])
		if (ns != 0 and (sid == 0 or ns == sid)) or (house_floor.has(c + dirs[i]) and GameData.is_solid(gen.get_t(c.x + dirs[i].x, c.y + dirs[i].y))):
			m |= 1 << i
	return m

## Open a 2-tall raid hole: `cells` = [floor cell, cell above]. Tiles become AIR (passable); the art keeps the
## ragged edges. The wall cell above the hole draws as a lintel.
func open_hole(cells: Array, mat: String, roles: Array = []) -> void:
	for i in cells.size():
		holes[cells[i]] = {"mat": mat, "role": String(roles[i]) if i < roles.size() else ("bottom" if i == 0 else "top")}
	for c: Vector2i in cells:
		set_tile(c, WorldGen.AIR)
	var above: Vector2i = (cells[cells.size() - 1] as Vector2i) + Vector2i(0, -1)
	if wall_src(above) != 0:
		lintels[above] = true
		_repaint(above)

func _paint_cell(layer: TileMapLayer, c: Vector2i, id: int) -> void:
	_paint_cell_art(layer, c, id)
	var em: TileMapLayer = layer.get_meta("em") if layer.has_meta("em") else null
	var sid := layer.get_cell_source_id(c)
	var ac := layer.get_cell_atlas_coords(c)
	var wants := sid >= 0 and TilesetBuilder.is_emissive(sid, ac)
	if em == null and wants and RenderFX.features().emissive:
		em = _ensure_chunk_em(c)
	if em != null:   # Squid's emissive pixels (ore glints) on the unshaded layer above, steady
		if wants:
			em.set_cell(c, sid, ac)
		else:
			em.erase_cell(c)

func _paint_cell_art(layer: TileMapLayer, c: Vector2i, id: int) -> void:
	if id == WorldGen.AIR:
		if holes.has(c):
			var h: Dictionary = holes[c]
			var sid := TilesetBuilder.SRC_STONE if String(h.mat) == "stone" else TilesetBuilder.SRC_PLANK
			layer.set_cell(c, sid, TilesetBuilder.hole_piece(sid, String(h.role), wall_mask(c, 0)))
		else:
			var fa := frost_art(c, id)
			if fa.x < 0:
				fa = twig_art(c, id)
			if fa.x < 0:
				fa = fen_prop_art(c)
			if fa.x >= 0:
				layer.set_cell(c, TilesetBuilder.SRC_FROST, fa)
			else:
				layer.erase_cell(c)
		return
	if slopes.has(c):
		var sc := Hammer.coord(Hammer.family_of(id), String(slopes[c]))
		if sc.x >= 0:
			layer.set_cell(c, TilesetBuilder.SRC_FROST, sc)
			return
	if not built.has(c) and not house_floor.has(c) and not house_cells.has(c):
		var fb := frost_art(c, id)
		if fb.x >= 0:
			layer.set_cell(c, TilesetBuilder.SRC_FROST, fb)
			return
	if house_floor.has(c) and GameData.is_solid(id):
		var fp: Vector2i = TilesetBuilder.wall_info(TilesetBuilder.SRC_PLANK).pieces.get(String(house_floor[c]), Vector2i(-1, -1))
		if fp.x >= 0:
			layer.set_cell(c, TilesetBuilder.SRC_PLANK, fp)
			return
	var ws := wall_src(c)
	if ws != 0:
		var info := TilesetBuilder.wall_info(ws)
		var lc: Vector2i = info.lintel
		if lintels.has(c) and lc.x >= 0:
			layer.set_cell(c, ws, lc)
		else:
			var m := wall_mask(c, ws)
			layer.set_cell(c, ws, TilesetBuilder.wall_piece(ws, m, c, not _diag_wall(c, m, ws)))
		return
	if WorldGen.MIXED.has(id):   # batch 10: Squid's transition set (host + interlocking band); else the host terrain below
		var host := terrain_art(c, id)
		var mx := BlendTiles.mixed_piece(BlendTiles.mixed_set(self, c, id), host, c) if host.x >= 0 and BlendTiles.enabled else []
		if mx.size() == 2:
			layer.set_cell(c, int(mx[0]), mx[1])
			return
	var ta := terrain_art(c, id)
	if ta.x < 0:
		ta = twig_art(c, id)
	if ta.x >= 0:
		layer.set_cell(c, TilesetBuilder.SRC_FROST, ta)
		return

	layer.set_cell(c, 0, _coord(c, id))

## Auto-tiled natural terrain (Squid's peered edge / corner pieces on the sheet source, REFINE_STEP2): the terrain for
## a block id and its 8-neighbour bits. Ground connects to any solid cell (so dirt meets stone without a seam and only
## open sides get lips); leaves connect to leaves and trunks. Dirt keeps a plain top when dug (north counts as joined:
## no grass regrows on a dug floor); in a frost-reach column it uses the snow_dirt set. (-1, -1) = not auto-tiled.
func terrain_art(c: Vector2i, id: int) -> Vector2i:
	var tn := ""
	var force_n := false
	id = WorldGen.base_of(id)   # batch 10: a mixed tile auto-tiles as its dominant material (the blend layer adds the blobs)
	match id:
		WorldGen.DIRT:
			tn = "snow_dirt" if frost_column(c.x) else "forest"
			force_n = true
		WorldGen.ASH_GRASS:
			tn = "forest"
		WorldGen.STONE:
			tn = "fen_stone" if palefen_stone_near_surface(c) else "cave"
		WorldGen.FEN_GRASS:
			tn = "fen"
		WorldGen.FEN_PEAT:
			tn = "fen_peat"
		WorldGen.ASH_SOIL:
			tn = "ash_soil"
		WorldGen.LEAVES:
			tn = "leaves"
		WorldGen.ICE:
			tn = "ice"
	if tn == "" or not TilesetBuilder.terrain_pieces().has(tn):
		return Vector2i(-1, -1)   # (no fen sets on the sheet yet -> the old block art from the palefen_32 sheet)
	var bits := 0
	for i in 8:
		if _peer(c + (TilesetBuilder.PEER_DIRS[i] as Vector2i), id):
			bits |= 1 << i
	if force_n:
		bits |= 1 | 16 | 128
	return TilesetBuilder.terrain_piece(tn, bits, c)

func _peer(n: Vector2i, id: int) -> bool:
	var t := gen.get_t(n.x, n.y)
	if id == WorldGen.LEAVES:   # a twig piece beside the leaf counts as joined: its leafy collar is the crown's edge there
		return t == WorldGen.LEAVES or t == WorldGen.TRUNK or (t == WorldGen.AIR and twig_art(n, t).x >= 0)
	return GameData.is_solid(t)

## Squid's canopy twig pieces (riven_tiles_32 row 36, "twig/*", collision none), v7 crowns only, art only: the
## world tiles never change, so saves and raid paths are untouched.
##  - tuft_top(_b): the v7 twig cell (a TRUNK standing on a leaf with no trunk under it) instead of the forked stub.
##  - sprig_hang(_b): an AIR cell under a crown's open bottom (air below it too, so never on the ground), 1 in 2.
##  - branch_l(_b) / branch_r(_b): an AIR cell beside a crown's open side, open on the far side (never inside a
##    1-tile sky gap) and no leaves above / below, 1 in 3. Picked by position hash, steady.
const SALT_TWIG := 211
func twig_art(c: Vector2i, id: int) -> Vector2i:
	if gen == null or gen.settings == null or gen.settings.gen_version < WorldGen.CANOPY_VERSION:
		return Vector2i(-1, -1)
	if id == WorldGen.TRUNK:
		if gen.get_t(c.x, c.y + 1) == WorldGen.LEAVES and gen.get_t(c.x, c.y - 1) != WorldGen.TRUNK:
			return TilesetBuilder.frost_coord(["twig/tuft_top", "twig/tuft_top_b"][RenderFX.pick(c, 2, SALT_TWIG)])
		return Vector2i(-1, -1)
	if id != WorldGen.AIR or holes.has(c):
		return Vector2i(-1, -1)
	var up := gen.get_t(c.x, c.y - 1)
	var dn := gen.get_t(c.x, c.y + 1)
	var l := gen.get_t(c.x - 1, c.y)
	var r := gen.get_t(c.x + 1, c.y)
	if up == WorldGen.LEAVES and dn == WorldGen.AIR and l != WorldGen.LEAVES and r != WorldGen.LEAVES:
		if RenderFX.pick(c, 2, SALT_TWIG) == 0:
			return TilesetBuilder.frost_coord(["twig/sprig_hang", "twig/sprig_hang_b"][RenderFX.pick(c, 2, SALT_TWIG + 1)])
		return Vector2i(-1, -1)
	if up == WorldGen.LEAVES or dn == WorldGen.LEAVES or (l == WorldGen.LEAVES) == (r == WorldGen.LEAVES):
		return Vector2i(-1, -1)
	if (l == WorldGen.AIR or r == WorldGen.AIR) and RenderFX.pick(c, 3, SALT_TWIG + 2) == 0:
		var v := RenderFX.pick(c, 2, SALT_TWIG + 3)
		return TilesetBuilder.frost_coord(("twig/branch_l" if r == WorldGen.LEAVES else "twig/branch_r") + ("_b" if v == 1 else ""))
	return Vector2i(-1, -1)

## Pale Fen reach column (gen 11+).
func palefen_column(x: int) -> bool:
	return x >= 0 and x < gen.palefen.size() and gen.palefen[x] != 0

## fen_stone only in the top ~16 rows of a fen column, so deep cave stone does not seam against fen slabs.
func palefen_stone_near_surface(c: Vector2i) -> bool:
	if not palefen_column(c.x) or gen == null or c.x < 0 or c.x >= gen.surface.size():
		return false
	return c.y <= int(gen.surface[c.x]) + 16

## Squid's Pale Fen props (riven_tiles_32 rows 50-51, "prop/palefen/*", collision none) for gen.palefen_props cells.
## A 2-high reed stack uses reeds_tall_base + reeds_tall_top; single reeds pick reeds_a / reeds_b / cattails by
## position hash (steady). A prop whose support was dug out draws nothing. Art only: world tiles are unchanged.
const SALT_FEN := 223
func fen_prop_art(c: Vector2i) -> Vector2i:
	if gen == null or gen.palefen_props.is_empty() or not gen.palefen_props.has(c):
		return Vector2i(-1, -1)
	var pk := String(gen.palefen_props[c])
	var below := c + Vector2i(0, 1)
	var stacked_on := String(gen.palefen_props.get(below, "")) == "reeds"
	if not stacked_on and not GameData.is_solid(gen.get_t(below.x, below.y)):
		return Vector2i(-1, -1)
	if stacked_on and not GameData.is_solid(gen.get_t(c.x, c.y + 2)):
		return Vector2i(-1, -1)
	if pk == "veil_moss":
		return TilesetBuilder.frost_coord("prop/palefen/veil_moss")
	if stacked_on:
		return TilesetBuilder.frost_coord("prop/palefen/reeds_tall_top")
	if String(gen.palefen_props.get(c + Vector2i(0, -1), "")) == "reeds":
		return TilesetBuilder.frost_coord("prop/palefen/reeds_tall_base")
	return TilesetBuilder.frost_coord(["prop/palefen/reeds_a", "prop/palefen/reeds_b", "prop/palefen/cattails"][RenderFX.pick(c, 3, SALT_FEN)])

func frost_column(x: int) -> bool:
	return x >= 0 and x < gen.width and not gen.frost.is_empty() and gen.frost[x] != 0 and not gen.ice_clear(x)

## Squid's frost decor for a natural cell (TilesetBuilder.SRC_FROST coord, or (-1, -1) = normal art). Worked out from
## the generator's pool / join / prop maps and the live tiles, so a mined pool cell or a dug-out prop support repaints
## its neighbours correctly (set_tile repaints the 4 neighbours).
##  - snow: a natural grass / dirt / ash-soil top in a frost-reach column (surface row) -> snow_grass edge_n, or
##    snow_dirt edge_n when the whole stretch is bare dirt; the stretch ends in fade_e / fade_w where the plain grass
##    top continues on the same row.
##  - frozen pool: surface_l / mid_a|b / surface_r on the top row, body_l / a|b / r below, sheet_end over open water,
##    water_surface / body (passable), glazed cave-wall joins beside pool rows.
##  - props: icicles under a solid ceiling, shrub / rime rock on solid ground.
func frost_art(c: Vector2i, id: int) -> Vector2i:
	if gen.frost.is_empty():
		return Vector2i(-1, -1)
	if id == WorldGen.AIR:
		var pr := String(gen.pool.get(c, ""))
		if pr == "water_top" or pr == "water_body":
			if liquids != null and liquids.ready and not (liquids.kind(c) == Liquids.WATER and liquids.level(c) == Liquids.FULL):
				return Vector2i(-1, -1)
			return TilesetBuilder.frost_coord("pond/water_surface" if pr == "water_top" else "pond/water_body")
		var pk := String(gen.frost_props.get(c, ""))
		if pk != "":
			var hang := pk.begins_with("icicles")
			var sup := gen.get_t(c.x, c.y - 1) if hang else gen.get_t(c.x, c.y + 1)
			if GameData.is_solid(sup):
				return TilesetBuilder.frost_coord("prop/frost/" + pk)
		return Vector2i(-1, -1)
	if id == WorldGen.ICE and gen.pool.has(c):
		var role := String(gen.pool[c])
		if role == "sheet_e" or role == "sheet_w":
			return TilesetBuilder.frost_coord("pond/sheet_end_" + role.substr(6))
		var w_in := _pool_ice(c + Vector2i(-1, 0), role)
		var e_in := _pool_ice(c + Vector2i(1, 0), role)
		var alt := "a" if RenderFX.pick(c, 2, TilesetBuilder.SALT_POOL) == 0 else "b"
		if role == "top":
			return TilesetBuilder.frost_coord("pond/surface_l" if not w_in and e_in else ("pond/surface_r" if w_in and not e_in else "pond/surface_mid_" + alt))
		return TilesetBuilder.frost_coord("pond/body_l" if not w_in and e_in else ("pond/body_r" if w_in and not e_in else "pond/body_" + alt))
	if gen.pool_join.has(c) and id == WorldGen.STONE:
		return TilesetBuilder.frost_coord("pond/join_wall_" + String(gen.pool_join[c]))
	if id in [WorldGen.ASH_GRASS, WorldGen.DIRT, WorldGen.ASH_SOIL] and snow_top(c):
		var bare := _snow_stretch_bare(c)
		var sset := "snow_dirt/" if bare else "snow_grass/"
		if _plain_grass_top(c + Vector2i(1, 0)):
			return TilesetBuilder.frost_coord(sset + "fade_e")
		if _plain_grass_top(c + Vector2i(-1, 0)):
			return TilesetBuilder.frost_coord(sset + "fade_w")
		var w_open := not GameData.is_solid(gen.get_t(c.x - 1, c.y))
		var e_open := not GameData.is_solid(gen.get_t(c.x + 1, c.y))
		if w_open or e_open:   # cliff ends: Squid's rounded outer corners (col_top when both sides are open)
			var piece := sset + ("col_top" if w_open and e_open else ("outer_nw" if w_open else "outer_ne"))
			if TilesetBuilder.frost_info().has(piece):
				return TilesetBuilder.frost_coord(piece)
		var caps: Array = [sset + "edge_n", sset + "edge_n_b", sset + "edge_n_c"].filter(func(n: String) -> bool: return TilesetBuilder.frost_info().has(n))
		return TilesetBuilder.frost_coord(String(caps[RenderFX.pick(c, caps.size(), 203)]))   # hashed snow caps
	return Vector2i(-1, -1)

## A natural ground top in a frost-reach column at the surface (cell above open): gets snow.
func snow_top(c: Vector2i) -> bool:
	if c.x < 0 or c.x >= gen.width or gen.frost.is_empty() or gen.frost[c.x] == 0 or gen.ice_clear(c.x):
		return false
	var id := gen.get_t(c.x, c.y)
	if not id in [WorldGen.ASH_GRASS, WorldGen.DIRT, WorldGen.ASH_SOIL] or built.has(c) or house_cells.has(c):
		return false
	return c.y <= gen.surface[c.x] + 1 and not GameData.is_solid(gen.get_t(c.x, c.y - 1))

func _plain_grass_top(c: Vector2i) -> bool:
	return gen.get_t(c.x, c.y) == WorldGen.ASH_GRASS and not GameData.is_solid(gen.get_t(c.x, c.y - 1)) and not snow_top(c)

## One snow terrain per stretch (Squid): snow_dirt only when every snow top in this row-connected stretch is bare dirt.
func _snow_stretch_bare(c: Vector2i) -> bool:
	for dir: int in [-1, 1]:
		var x := c.x
		for i in 64:
			var cc := Vector2i(x, c.y)
			if not snow_top(cc):
				break
			if gen.get_t(cc.x, cc.y) == WorldGen.ASH_GRASS:
				return false
			x += dir
	return true

func _pool_ice(c: Vector2i, role: String) -> bool:
	var r := String(gen.pool.get(c, ""))
	return gen.get_t(c.x, c.y) == WorldGen.ICE and (r == role or (role == "top" and r.begins_with("sheet")))

## For corner masks (6 / 12 / 3 / 9) whether the inner diagonal is wall too (else Squid's frame_* corner).
func _diag_wall(c: Vector2i, m: int, sid: int) -> bool:
	var d: Dictionary = {6: Vector2i(1, 1), 12: Vector2i(-1, 1), 3: Vector2i(1, -1), 9: Vector2i(-1, -1)}
	if not d.has(m):
		return true
	return wall_src(c + (d[m] as Vector2i)) == sid

## Repaint every loaded cell (after a save restores holes / lintels / built cells).
func repaint_loaded() -> void:
	_back_src = -1
	for c: Vector2i in house_back:
		var bkey := Vector2i(floori(float(c.x) / CHUNK), floori(float(c.y) / CHUNK))
		if chunks.has(bkey):
			_paint_bw(chunks[bkey].bw, c)
	for k: Vector2i in chunks.keys():
		if chunks[k].get("dk") != null:   # batch 11: wall darkness follows the restored tiles
			(chunks[k].dk as TileMapLayer).clear()
			DarkWalls.paint_chunk(self, chunks[k].dk, k, CHUNK)
		for y in range(k.y * CHUNK, mini((k.y + 1) * CHUNK, gen.height)):
			for x in range(k.x * CHUNK, mini((k.x + 1) * CHUNK, gen.width)):
				_repaint(Vector2i(x, y))

func loaded_chunk_count() -> int:
	return chunks.size()

func _build_bounds() -> void:
	for n in get_children():
		if n.name.begins_with("Bound"):
			n.queue_free()
	var sz := world_size_px()
	for i in 2:
		var body := StaticBody2D.new()
		body.name = "Bound%d" % i
		body.collision_layer = 1
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(32, sz.y * 2)
		shape.shape = rect
		body.add_child(shape)
		body.position = Vector2(-16 if i == 0 else sz.x + 16, sz.y * 0.5)
		add_child(body)

# --- overlay: mining target + progress -------------------------------------
func herb_key(c: Vector2i) -> String:
	return "%d,%d" % [c.x, c.y]

func herb_id(c: Vector2i) -> String:
	if gen == null or herbs_taken.has(herb_key(c)):
		return ""
	return String(gen.herb_props.get(c, ""))

## Remove a herb prop and return its item id ("" if none).
func take_herb(c: Vector2i) -> String:
	var id := herb_id(c)
	if id == "":
		return ""
	herbs_taken[herb_key(c)] = true
	if herb_fx:
		herb_fx.queue_redraw()
	return id

func _draw_herbs() -> void:
	if gen == null:
		return
	var p := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	var origin := Vector2.ZERO
	if p:
		origin = p.global_position
	Farming.draw_plots(self, herb_fx, origin)
	# herbs
	for c: Vector2i in gen.herb_props.keys():
		var id := herb_id(c)
		if id == "":
			continue
		var at := Vector2(c * TILE)
		if origin != Vector2.ZERO and at.distance_squared_to(origin) > (TILE * 28.0) * (TILE * 28.0):
			continue
		var tex := cursor_tex_icon(id + "_world") 
		if tex == null:
			tex = cursor_tex_icon(id)
		if tex:
			herb_fx.draw_texture(tex, at)
		else:
			herb_fx.draw_rect(Rect2(at + Vector2(12, 20), Vector2(8, 12)), Draughts.COL.get(id, Color(0.6, 0.7, 0.4)))
	# Pale Fen reeds (decor, passable, not gathered): placeholder rects only until the prop/palefen/ tiles are on the sheet
	if gen.palefen_props and TilesetBuilder.frost_coord("prop/palefen/reeds_a").x < 0:
		for c2: Vector2i in gen.palefen_props.keys():
			var at2 := Vector2(c2 * TILE)
			if origin != Vector2.ZERO and at2.distance_squared_to(origin) > (TILE * 28.0) * (TILE * 28.0):
				continue
			var stem := Color8(74, 92, 56)
			var tip := Color8(138, 154, 116)
			herb_fx.draw_rect(Rect2(at2 + Vector2(14, 6), Vector2(3, 26)), stem)
			herb_fx.draw_rect(Rect2(at2 + Vector2(10, 8), Vector2(3, 14)), stem)
			herb_fx.draw_rect(Rect2(at2 + Vector2(18, 10), Vector2(2, 12)), stem)
			herb_fx.draw_rect(Rect2(at2 + Vector2(12, 4), Vector2(4, 5)), tip)
	# Cinderblight: steady rust veil, no pulse
	var tint := Color8(110, 62, 44)
	var fill_b := Color(tint, 0.50)
	var blight_r2 := (TILE * 32.0) * (TILE * 32.0)
	for k: Variant in blight.keys():
		var p2 := String(k).split(",")
		if p2.size() < 2:
			continue
		var bc := Vector2i(int(p2[0]), int(p2[1]))
		var atb := Vector2(bc * TILE)
		if origin != Vector2.ZERO and atb.distance_squared_to(origin) > blight_r2:
			continue
		var rb := Rect2(atb, Vector2(TILE, TILE))
		herb_fx.draw_rect(rb, fill_b)
		herb_fx.draw_rect(rb, tint, false, 1.0)
	# Bound Latchwright (still, no animation)
	if gen and not latchwright_freed and gen.latchwright_cell.x >= 0:
		var lc: Vector2i = gen.latchwright_cell
		var atL := Vector2(lc * TILE) + Vector2(-24, TILE - 72)
		if origin == Vector2.ZERO or atL.distance_to(origin) <= TILE * 30.0:
			var texL := cursor_tex_icon("latchwright_bound")
			if texL == null:
				texL = HD.tex("res://assets/npc/latchwright/bound.png")
			if texL:
				herb_fx.draw_texture(texL, atL)
	# Still water in fishable basins that have no frost-pool art (no waves, no pulse).
	# Cached and span-scanned (Fishing.paint_still_water): same pixels, less work on each herb redraw.
	if p and (liquids == null or not liquids.ready):
		Fishing.paint_still_water(self, herb_fx, origin)
	# Veinlight: steady outline + soft fill on ember ore and unopened chests in range
	if p == null or not p.status.has("veinlight"):
		return
	var pc := to_cell(origin)
	var col := Draughts.VEIN_COLOR
	var fill := Color(col, 0.28)
	for dx in range(-Draughts.VEIN_RANGE, Draughts.VEIN_RANGE + 1):
		for dy in range(-Draughts.VEIN_RANGE, Draughts.VEIN_RANGE + 1):
			if absi(dx) + absi(dy) > Draughts.VEIN_RANGE:
				continue
			var c2 := pc + Vector2i(dx, dy)
			if get_t_safe(c2) != WorldGen.EMBER_ORE:
				continue
			var r := Rect2(Vector2(c2 * TILE), Vector2(TILE, TILE))
			herb_fx.draw_rect(r, fill)
			herb_fx.draw_rect(r, col, false, 1.0)
	for n: Node in get_tree().get_nodes_in_group("world_chests"):
		var wc := n as WorldChest
		if wc == null or wc.opened:
			continue
		if absi(wc.cell.x - pc.x) + absi(wc.cell.y - pc.y) > Draughts.VEIN_RANGE:
			continue
		var r2 := Rect2(Vector2(wc.cell * TILE), Vector2(TILE, TILE))
		herb_fx.draw_rect(r2, fill)
		herb_fx.draw_rect(r2, col, false, 1.0)


func _herb_fx_maybe_redraw(focus: Vector2, force := false) -> void:
	var cell := to_cell(focus)
	if not force and cell == _herb_fx_cell:
		return
	_herb_fx_cell = cell
	if herb_fx:
		herb_fx.queue_redraw()

func _ensure_chunk_em(c: Vector2i) -> TileMapLayer:
	var k := Vector2i(floori(float(c.x) / CHUNK), floori(float(c.y) / CHUNK))
	if not chunks.has(k):
		return null
	var ch: Dictionary = chunks[k]
	if ch.get("em") == null:
		_add_em(ch, k)
	return ch.get("em") as TileMapLayer

func latchwright_at() -> Vector2i:
	if gen == null or latchwright_freed:
		return Vector2i(-1, -1)
	return gen.latchwright_cell

func free_latchwright() -> bool:
	if latchwright_freed or gen == null or gen.latchwright_cell.x < 0:
		return false
	latchwright_freed = true
	if herb_fx:
		herb_fx.queue_redraw()
	return true

func seed_blight_from_gen() -> void:
	if gen == null:
		return
	for c: Vector2i in gen.blight_cells.keys():
		blight[herb_key(c)] = true
	if herb_fx:
		herb_fx.queue_redraw()

func get_t_safe(c: Vector2i) -> int:
	if gen == null or c.x < 0 or c.y < 0 or c.x >= gen.width or c.y >= gen.height:
		return WorldGen.AIR
	return gen.get_t(c.x, c.y)

func cursor_tex_icon(name: String) -> Texture2D:
	var key := "icon_" + name
	if not _cursor.has(key):
		var path := "res://assets/icons/%s.png" % name
		_cursor[key] = HD.tex(path)
	return _cursor[key]

var mining_cursor: Dictionary = {}

func set_highlight(c: Vector2i, ok: bool, progress: float) -> void:
	_set_highlight(c, ok, progress, {})

func set_mining_highlight(c: Vector2i, info: Dictionary, progress: float) -> void:
	if String(info.get("state", "empty")) == "empty":
		_set_highlight(c, false, 0.0, {})
		return
	var mineable := String(info.state) == "mineable"
	_set_highlight(c, mineable, progress if mineable else 0.0, info)

func _set_highlight(c: Vector2i, ok: bool, progress: float, info: Dictionary) -> void:
	if c != highlight_cell or ok != highlight_ok or absf(progress - mine_progress) > 0.01 or smart_mode != _smart_drawn or info != mining_cursor:
		_smart_drawn = smart_mode
		highlight_cell = c
		highlight_ok = ok
		mine_progress = progress
		mining_cursor = info.duplicate()
		overlay.queue_redraw()

func current_cracks() -> Array:
	if highlight_cell.x < 0:
		return []
	return MinePicks.crack_lines(mining_cursor, mine_progress)

func _draw_lock(at: Vector2, col: Color) -> void:
	overlay.draw_rect(Rect2(at - Vector2(1, 1), Vector2(12, 13)), Color(0.05, 0.03, 0.05, 0.95))
	overlay.draw_rect(Rect2(at + Vector2(2, 0), Vector2(6, 6)), col, false, 1.0)
	overlay.draw_rect(Rect2(at + Vector2(1, 5), Vector2(8, 6)), col)
	overlay.draw_rect(Rect2(at + Vector2(4, 6), Vector2(2, 3)), Color(0.12, 0.04, 0.05))

var cursor_hidden := false   # scripted clean shots only
func _draw_overlay() -> void:
	if highlight_cell.x < 0 or cursor_hidden:
		return
	var r := Rect2(Vector2(highlight_cell * TILE), Vector2(TILE, TILE))
	var locked := MinePicks.is_locked(mining_cursor)
	if locked:
		var red := Color8(255, 76, 72)
		overlay.draw_rect(r.grow(-1), Color(0.08, 0.02, 0.03, 0.95), false, 4.0)
		overlay.draw_rect(r.grow(-1), red, false, 2.0)
		overlay.draw_rect(r.grow(-3), Color(1.0, 0.15, 0.12, 0.16))
		_draw_lock(r.position + Vector2(21, 1), Color8(255, 220, 210))
		var hint := String(mining_cursor.get("hint", ""))
		if hint != "":
			var font := ThemeDB.fallback_font
			var fs := 11
			var tw := ceilf(font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
			var box := Rect2((r.position + Vector2(TILE * 0.5 - (tw + 26.0) * 0.5, -25)).round(), Vector2(tw + 26.0, 21))
			var tr := get_global_transform_with_canvas()
			var vp := get_viewport().get_visible_rect()
			var inv := tr.affine_inverse()
			var lo := inv * vp.position
			var hi := inv * vp.end
			# Keep the hint below the top HUD and inside the screen.
			box.position.x = clampf(box.position.x, lo.x + 4.0, maxf(lo.x + 4.0, hi.x - box.size.x - 4.0))
			if box.position.y < lo.y + 98.0:
				box.position.y = r.end.y + 4.0
			box.position.y = clampf(box.position.y, lo.y + 4.0, maxf(lo.y + 4.0, hi.y - box.size.y - 4.0))
			box.position = box.position.round()
			overlay.draw_rect(box, Color(0.09, 0.035, 0.045, 0.95))
			overlay.draw_rect(box, red, false, 1.0)
			_draw_lock(box.position + Vector2(5, 5), Color8(255, 220, 210))
			overlay.draw_string(font, box.position + Vector2(20, 15), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color8(255, 242, 232))
		return
	var ct := cursor_tex("cursor_tile_32" if highlight_ok else "cursor_tile_32_blocked")
	if smart_mode != "" and highlight_ok:
		var st := cursor_tex("cursor_smart_%s_32" % smart_mode)
		if st:
			ct = st
	if ct:   # Squid's corner brackets (warm off-white / blocked red), steady: no pulse, no blink
		overlay.draw_texture(ct, r.position)
	else:
		overlay.draw_rect(r, Color(0.95, 0.89, 0.77, 0.9) if highlight_ok else Color(1, 0.4, 0.3, 0.6), false, 1.0)
	if String(mining_cursor.get("state", "")) == "mineable":
		overlay.draw_rect(r.grow(-1), Color(0.96, 0.94, 0.82, 0.85) if smart_mode == "" else Color(0.65, 0.95, 0.85, 0.9), false, 1.0)
	for line: Array in current_cracks():
		var pts := PackedVector2Array()
		for q: Vector2 in line:
			pts.append(r.position + q)
		overlay.draw_polyline(pts, Color(1.0, 0.93, 0.78, 0.8), 3.0, false)
		overlay.draw_polyline(pts, Color(0.06, 0.04, 0.05, 1.0), 1.5, false)
	if mine_progress > 0.0:
		var bg_t := cursor_tex("cursor_progress_bg_30x3")
		var fill := cursor_tex("cursor_progress_30x3")
		if bg_t and fill:   # at cell + (1, 28); the fill's region is 30 x progress wide
			overlay.draw_texture(bg_t, r.position + Vector2(1, 28))
			var wpx := roundf(30.0 * clampf(mine_progress, 0.0, 1.0))
			if wpx >= 1.0:
				overlay.draw_texture_rect_region(fill, Rect2(r.position + Vector2(1, 28), Vector2(wpx, 3)), Rect2(0, 0, wpx, 3))
		else:
			overlay.draw_rect(Rect2(r.position + Vector2(1, TILE - 3), Vector2((TILE - 2) * mine_progress, 2)), Color(1, 0.8, 0.3))

var _cursor: Dictionary = {}
## Mining cursor art (assets/ui/cursor_*), held so the textures outlive the draw call.
func cursor_tex(name: String) -> Texture2D:
	if not _cursor.has(name):
		var p := "res://assets/ui/%s.png" % name
		_cursor[name] = HD.tex(p)
	return _cursor[name]

## Mining the ground under a tree fells that tree. The support itself stays air; every removed tree cell is saved as an edit.
func fell_tree(base: Vector2i, with_drop := true) -> int:
	if get_tile(base) != WorldGen.TRUNK:
		return 0
	var seen := {base: true}
	var queue: Array[Vector2i] = [base]
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		for d: Vector2i in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
			var n := c + d
			if seen.has(n) or n.y > base.y or absi(n.x - base.x) > 12:
				continue
			var t := get_tile(n)
			if t != WorldGen.TRUNK and t != WorldGen.LEAVES:
				continue
			if t == WorldGen.TRUNK and n.x != base.x:
				# A neighbouring rooted trunk is another tree; a twig on this crown belongs to this one.
				var bottom := n
				while get_tile(bottom + Vector2i.DOWN) == WorldGen.TRUNK:
					bottom += Vector2i.DOWN
				if get_tile(bottom + Vector2i.DOWN) != WorldGen.LEAVES:
					continue
			elif t == WorldGen.TRUNK and n.x == base.x:
				# Do not travel down into a separate lower trunk (already bounded by base.y).
				pass
			if house_cells.has(n):
				continue
			seen[n] = true
			queue.append(n)
	var at := cell_center(base)
	var wood := 0
	var resin := 0
	var leaves := 0
	for c: Vector2i in queue:
		var t := get_tile(c)
		if t == WorldGen.TRUNK:
			var b: Dictionary = GameData.block(t)
			wood += 1 if built.has(c) else int(b.get("drop_count", 2))
			if not built.has(c) and biome_name_at(cell_center(c)) == "Ashwood" and resin_roll(c):
				resin += 1
		elif t == WorldGen.LEAVES:
			leaves += 1
		built.erase(c)
		set_tile(c, WorldGen.AIR)
	if with_drop:
		spawn_drop("wood", at, wood)
		spawn_drop("ember_resin", at, resin)
		if leaves > 0:
			spawn_drop("sapling", at, 1)
	return queue.size()

## Plant a sapling as a small new tree if there is solid ground and room above it.
func plant_sapling(c: Vector2i) -> bool:
	if c.x < 2 or c.y < 5 or c.x >= gen.width - 2 or c.y >= gen.height - 1:
		return false
	if not is_solid_cell(c + Vector2i.DOWN) or house_cells.has(c) or house_back.has(c):
		return false
	var shape := {}
	for dy in 3:
		shape[c + Vector2i(0, -dy)] = WorldGen.TRUNK
	for o: Vector2i in [Vector2i(-1, -3), Vector2i(1, -3), Vector2i(-1, -2), Vector2i(1, -2), Vector2i(0, -4), Vector2i(-1, -4), Vector2i(1, -4)]:
		shape[c + o] = WorldGen.LEAVES
	shape[c + Vector2i(0, -3)] = WorldGen.TRUNK
	for n: Vector2i in shape:
		if get_tile(n) != WorldGen.AIR:
			return false
	for n: Vector2i in shape:
		set_tile(n, int(shape[n]))
	return true
