## House raids (docs/design/HOUSE_RAIDS.md, data/defences.json). One per world, on the starter house.
## idle -> omen (T-60, HUD pip) -> warning (T-10: banner + horn/banner/approach, raiders walk in) ->
## active (90 s wave, totems/traps live) -> ending (held / looted) -> idle (+180 s grace).
## Comfort: no camera shake, no zoom, no red flash, no siren; the house pip pulses at <= 0.5 Hz.
## House/defence art is placeholder (drawn per TILE) until the tile size is picked.
class_name RaidDirector
extends Node

signal raid_started
signal raid_ended(won: bool)

const UNIQUE_PREFIXES := ["ward_key", "card_", "quest_"]
const DEF_KINDS := ["spike_trap", "ward_totem", "barricade"]
const RESOURCE_ITEMS := ["wood", "stone", "cutstone", "dirt", "ember_ore", "ash_coin", "ash_soil", "ice", "rime_shard", "ember_resin"]

var main: Node
var world: World
var house: Dictionary = {}
var rules: Dictionary = {}
var state := "idle"
var next_raid_in_s := -1.0
var house_age_s := 0.0
var grace_t := 0.0
var wave_t := 0.0
var end_t := 0.0
var last_result: Variant = null
var rebuild_crate_pending := false
var raiders: Array = []
var channel: Dictionary = {}        # raider instance id -> seconds on the chest
var channel_hp: Dictionary = {}     # raider instance id -> hp when the channel started (a hit interrupts)
var walls_broken := 0
var give_up_col: Array = []   # mixed wall (player + natural tiles) whose player tiles were cut; still shut?
var give_up_t := 0.0
var repelled_quiet := false
const GIVE_UP_TEXT := "The raiders gave up and left."
var holes_made := 0      # holes opened this raid (house + player walls), max 6
var door: RaidPiece
var chest: RaidPiece
var defences: Array = []            # RaidPiece
var selected_def := 0
var difficulty := "standard"
var trader: Node2D = null
var trader_home := Vector2.ZERO
var trader_bolt_t := 0.0
var bolts: Array = []               # [{from, to, t}] short Glass Bind-coloured lines
var repair_target: RaidPiece = null
var repair_t := 0.0
var banner_text := ""
var banner_t := 0.0
const SKIP_TEXT := "The raiders couldn't find a way in."
const QUIET_HOLD_S := 3.0   # steady text, then a 1 s fade; no sound, no flash
const QUIET_FADE_S := 1.0
var quiet_text := ""
var quiet_age := -1.0       # seconds since the quiet message appeared (-1 = none)
var anim_t := 0.0
var ui: CanvasLayer
var hud: Control
var fx: Node2D
var enabled := true
var room_pieces: Array = []         # doors / lights placed off the lot for trader rooms (Housing); raids ignore them
var furniture: Array = []           # bed, crafting_bench, extra chests, window, wall_lantern, banner, potted_fern
var breach: RaidPiece = null        # wall tile(s) being breached (SLICE_GAPS §1)
var breach_cells: Array = []
var raid_count := 0                 # raids started in this world (raid number = raid_count + 1 for the next one)
var raid_side := "east"             # side of the raid in flight ("east" | "west"), picked by side_for(seed, n)
var unsealed_t := 0.0
var seal_t: Dictionary = {}         # raider id -> s blocked by a player-built wall (debug / tests)
var planned := false               # side + spawn picked (and path-checked) at T-30
var planned_side := ""
var planned_x := -1                 # spawn column: nearest reachable surface tile 12-20 tiles off the lot
var spawn_x := -1   # column the last raid spawned on
var skipped_raids := 0
var force_side := ""                # tests / shots only: override the hashed side
const ARROW_LEAD_S := 30.0          # HUD side arrow shows from T-30
var path_blocked_s := 0.0
var hold_t := -1.0                  # interact held on a piece (0.8 s = pack up)
var hold_piece: RaidPiece = null
var hold_done := false
var selected_kit := ""
const KITS := ["spike_trap", "ward_totem", "barricade", "plank_door", "stone_door", "plank_wall", "stone_wall", "window", "chest", "bed", "crafting_bench", "tinker_anvil", "emberkiln", "wortalembic", "ashhearth", "wall_lantern", "banner", "potted_fern", "torch", "candle"]

# ---------------------------------------------------------------- pure rules (unit-tested)
static func _rules() -> Dictionary:
	return GameData.defences.get("rules", {})

static func tier_key(tier: int) -> String:
	return ["settled", "wild", "riven"][clampi(tier, 0, 2)]

## interval = max(240, tier_base / raid_frequency * difficulty_mult)   (HOUSE_RAIDS §2.1)
static func interval_s(tier: int, freq: float, diff: String) -> float:
	if freq <= 0.0:
		return -1.0   # hard off
	var iv: Dictionary = _rules().get("interval_seconds", {})
	var base := float(iv.get("tier_base", {}).get(tier_key(tier), 900))
	var dm := float(iv.get("difficulty_mult", {}).get(diff, 1.0))
	return maxf(240.0, base / freq * dm)

## Wave for a world tier + character difficulty extras, clamped to the lot cap (§5).
static func composition(tier: int, diff: String) -> Array:
	var comp: Dictionary = _rules().get("compositions", {}).get(tier_key(tier), {})
	var out: Array = []
	for k in ["cinderhide", "pitchurn", "glasschoir", "keywarden"]:
		for i in int(comp.get(k, 0)):
			out.append(k)
	var extra: Dictionary = _rules().get("difficulty", {}).get(diff, {}).get("extra_raiders", {})
	for k in extra.keys():
		for i in int(extra[k]):
			out.append(String(k))
	var cap := int(comp.get("cap", 4))
	return out.slice(0, cap)

static func is_unique(item: String) -> bool:
	for pre: String in UNIQUE_PREFIXES:
		if item.begins_with(pre):
			return true
	return false

## Anti-grief chest loot (§8.2): <= 20% of each stack (floor), <= 8 stacks, skip stacks of 1-4,
## never uniques. Stolen goods return 70% (ceil, min 1) as a scatter pile. Pack/deck are never touched.
static func loot_chest(items: Dictionary) -> Dictionary:
	var ag: Dictionary = _rules().get("anti_grief", {})
	var ratio := float(ag.get("stack_take_ratio", 0.2))
	var max_stacks := int(ag.get("max_stacks_touched", 8))
	var skip := int(ag.get("skip_stacks_of", 4))
	var back := float(ag.get("scatter_return_ratio", 0.7))
	var taken := {}
	var scatter := {}
	var keys := items.keys()
	keys.sort()
	for k: String in keys:
		if taken.size() >= max_stacks:
			break
		var n := int(items[k])
		if n <= skip or is_unique(k):
			continue
		var t := int(floor(n * ratio))
		if t <= 0:
			continue
		taken[k] = t
		scatter[k] = maxi(int(ceil(t * back)), 1)
	return {"taken": taken, "scatter": scatter}

## Wall cap per raid: 25% of the house's solid wall tiles, max 6 (§8.2 #6).
static func wall_break_cap(wall_tiles: int) -> int:
	var ag: Dictionary = _rules().get("anti_grief", {})
	# 32 px tiles: the 4x smaller tile count would round a small house down below one 2-tall hole, so the
	# house cap never drops under DOOR_H tiles (one breach column). Max 6 still holds.
	var by_ratio := int(floor(wall_tiles * float(ag.get("max_wall_tiles_broken_ratio", 0.25))))
	return mini(maxi(by_ratio, DOOR_H if wall_tiles >= DOOR_H * 2 else 0), int(ag.get("max_wall_tiles_broken_abs", 6)))

## Holes per raid, shared by house walls and walls the player built (Chaz, 32 px port).
static func max_holes_per_raid() -> int:
	return int(_rules().get("anti_grief", {}).get("max_wall_tiles_broken_abs", 6))

## Stone doors/walls by character difficulty (§3): HP floor and damage scale.
static func stone_rule(diff: String, what: String) -> Dictionary:
	var r: String = String(_rules().get("difficulty", {}).get(diff, {}).get(what, "damage_only"))
	if r == "break":
		return {"floor": false, "mult": 1.0}
	if r.begins_with("break_at_"):
		return {"floor": false, "mult": float(r.trim_prefix("break_at_").trim_suffix("x_damage"))}
	return {"floor": true, "mult": 1.0}

## East or west for raid number `n` in a world: deterministic from hash(world seed, raid number) (Chaz option B).
static func side_for(world_seed: int, n: int) -> String:
	return "west" if (("riven_raid:%d:%d" % [world_seed, n]).hash() & 1) == 1 else "east"

func upcoming_side() -> String:
	if state in ["warning", "active", "ending"]:
		return raid_side
	if planned:
		return planned_side
	if force_side != "":
		return force_side
	return side_for(world.gen.settings.seed_value, raid_count + 1)

# ---------------------------------------------------------------- spawn planning (Chaz: path-checked sides)
const SPAWN_MIN := 12     # Chaz: 384-512 px off the lot, just past the edge of the 640 px view
const SPAWN_MAX := 16
const GIVE_UP_S := 20.0   # a mixed wall still shut this long after its player tiles were holed: raiders leave
const STEP_UP := 1        # raiders hop 1-tile steps (a 2-tile wall stops them) — Chaz
const HEADROOM := 2       # 64 px of air over every floor tile (Keywarden is 36 px) — Chaz
const MAX_DROP := 15      # tiles (480 px) — Chaz: drop stays 15 tiles
const DOOR_H := 2         # door / breach column / hole height in tiles (64 px)

## Floor row (first solid from the top) of column x, or -1.
func _surface_row(x: int) -> int:
	for y in world.gen.height:
		if world.is_solid_cell(Vector2i(x, y)):
			return y
	return -1

func _clear_above(x: int, floor_y: int) -> bool:
	for k in range(1, HEADROOM + 1):
		if world.is_solid_cell(Vector2i(x, floor_y - k)):
			return false
	return true

## Walk from column `from_x` (standing on its surface) toward the lot: steps up <= STEP_UP, drops <= MAX_DROP,
## HEADROOM tiles of air everywhere. True once a lot column is reached. Pure tile read: digs or ramps nothing.
func walk_path_ok(from_x: int, dir: int) -> bool:
	var fy := _surface_row(from_x)
	if fy < 1 or not _clear_above(from_x, fy):
		return false
	var x := from_x
	for _i in SPAWN_MAX + 4:
		if on_lot(Vector2i(x, fy)):
			return true
		var nx := x + dir
		if nx < 1 or nx >= world.gen.width - 1:
			return false
		var ny := fy
		if world.is_solid_cell(Vector2i(nx, fy - 1)):   # wall at feet level: climb
			var h := 0
			while h <= STEP_UP and world.is_solid_cell(Vector2i(nx, fy - 1 - h)):
				h += 1
			if h > STEP_UP:
				return false
			ny = fy - h
			if not _clear_above(x, ny):   # room to hop up from here
				return false
		else:   # fall to the first floor below
			var d := 0
			while not world.is_solid_cell(Vector2i(nx, ny)):
				ny += 1
				d += 1
				if d > MAX_DROP:
					return false
		if not _clear_above(nx, ny):
			return false
		x = nx
		fy = ny
	return on_lot(Vector2i(x, fy))

## Nearest surface column SPAWN_MIN-SPAWN_MAX tiles off the lot on `side` with a walkable path in, or -1.
func reachable_spawn(side: String) -> int:
	var sg := -1 if side == "west" else 1
	for d in range(SPAWN_MIN, SPAWN_MAX + 1):
		var x := (lot_x1() + d) if sg > 0 else (lot_x0() - d)
		if x < 4 or x > world.gen.width - 5:
			continue
		if walk_path_ok(x, -sg):
			return x
	return -1

## At T-30 (before the arrow shows): hashed side, path-checked; flip if that side has no path; if neither does, skip
## the raid (the raid number still advances) and roll the next interval. Returns the planned side or "" (skipped).
func plan_raid() -> String:
	planned = false
	var first := force_side if force_side != "" else side_for(world.gen.settings.seed_value, raid_count + 1)
	for sd: String in [first, "west" if first == "east" else "east"]:
		var x := reachable_spawn(sd)
		if x >= 0:
			planned = true
			planned_side = sd
			planned_x = x
			return sd
	raid_count += 1
	skipped_raids += 1
	quiet_message(SKIP_TEXT)
	state = "idle"
	next_raid_in_s = interval_s(world.gen.settings.tier, world.gen.settings.raid_frequency, difficulty)
	return ""

func side_sign() -> int:
	return -1 if raid_side == "west" else 1

static func tier_loot_mult(tier: int) -> float:
	return [1.0, 1.25, 1.5][clampi(tier, 0, 2)]

# ---------------------------------------------------------------- setup / save
func setup(p_main: Node, p_world: World, p_house: Dictionary, p_difficulty: String) -> void:
	main = p_main
	world = p_world
	if not world.tile_changed.is_connected(_on_tile_changed):
		world.tile_changed.connect(_on_tile_changed)   # batch 12: a torch whose support goes drops as an item
	if not world.back_wall_changed.is_connected(_on_back_wall_changed):
		world.back_wall_changed.connect(_on_back_wall_changed)
	house = p_house
	difficulty = p_difficulty
	rules = _rules()
	enabled = world.gen.settings.raids_enabled()
	var saved: Dictionary = world.raid_state
	# starter pieces: door in the doorway, house-core chest on its marker, bed, crafting bench
	var dk := String(saved.get("door_kind", "plank_door"))
	door = _add_piece(dk, Vector2i(house.door))
	chest = _add_piece("chest", Vector2i(house.chest))
	chest.core = true
	var saved_pieces: Array = saved.get("pieces", [])
	var has_furn := false
	for pd: Dictionary in saved_pieces:
		if String(pd.get("kind", "")) in ["bed", "crafting_bench"]:
			has_furn = true
	if not has_furn:
		furniture.append(_add_piece("bed", Vector2i(house.bed)))
		furniture.append(_add_piece("crafting_bench", Vector2i(house.get("bench", Vector2i(int(house.x0) - 3, int(house.floor) - 1)))))
	for pd: Dictionary in saved_pieces:
		var k := String(pd.get("kind", ""))
		var c: Array = pd.get("cell", [0, 0])
		var cell := Vector2i(int(c[0]), int(c[1]))
		var pc: RaidPiece
		if bool(pd.get("room", false)):
			k = torch_migrate(k, cell)   # batch 12: an old "torch_wall" beside a wall becomes the matching side look
			pc = _add_piece(k, cell)
			pc.room = true
			room_pieces.append(pc)
		elif k == dk and (cell == door.cell or bool(pd.get("house_door", false))):
			pc = door
		elif k == "chest" and (bool(pd.get("core", false)) or cell == chest.cell):
			pc = chest
		elif k in DEF_KINDS:
			pc = _add_piece(k, cell)
			defences.append(pc)
		elif RaidPiece.is_furniture(k):
			pc = _add_piece(k, cell)
			furniture.append(pc)
		else:
			continue
		pc.hp = float(pd.get("hp", pc.max_hp))
		pc.removed = bool(pd.get("removed", false))
		pc.is_open = bool(pd.get("open", false)) if pc.is_door() else pc.is_open
		if k == "chest":
			pc.items = (pd.get("items", {}) as Dictionary).duplicate()
			pc.chest_open = bool(pd.get("open", false))
		if Wiring.is_hatch(k) or k == "latch":
			pc.is_open = bool(pd.get("open", false))
		if Wiring.is_light(k):
			pc.lit = bool(pd.get("lit", true))
			pc.light_blend = 1.0 if pc.lit else 0.0
			Wiring.sync_light(pc)
		if k == "tock_relay":
			pc.timer_on = bool(pd.get("timer_on", false))
		if k in ["quillport", "ember_vent"]:
			pc.facing = int(pd.get("facing", 1))
		pc._update_collision()
		pc.queue_redraw()
	_apply_stone_rules(door)
	BaseBuild.refresh_beacons(self)
	next_raid_in_s = float(saved.get("next_raid_in_s", interval_s(world.gen.settings.tier, world.gen.settings.raid_frequency, difficulty)))
	house_age_s = float(saved.get("house_age_s", 0.0))
	grace_t = float(saved.get("grace_t", 0.0))
	walls_broken = int(saved.get("walls_broken", 0))
	raid_count = int(saved.get("raid_count", 0))
	skipped_raids = int(saved.get("skipped_raids", 0))
	last_result = saved.get("last_result", null)
	rebuild_crate_pending = bool(saved.get("rebuild_crate_pending", false))
	var s := String(saved.get("state", "idle"))
	state = "idle" if s in ["warning", "active", "ending"] else s   # a raid in flight on save restarts its warning
	if state == "idle" and s in ["warning", "active"]:
		next_raid_in_s = 10.0
	if not enabled:
		next_raid_in_s = -1.0
	ui = HD.layer(CanvasLayer.new())
	ui.layer = 6
	add_child(ui)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_draw_ui)
	ui.add_child(hud)
	fx = Node2D.new()
	fx.z_index = 6
	fx.draw.connect(_draw_fx)
	main.add_child(fx)
	_find_trader()
	world.set_meta("raid_director", weakref(self))
	world.game_torches_reset.emit()

func _add_piece(kind: String, cell: Vector2i) -> RaidPiece:
	var pc := RaidPiece.new().setup(kind, cell)
	main.add_child(pc)
	if world != null and RaidPiece.is_torch(kind):
		world.set_meta("raid_director", weakref(self))
		pc.tree_exiting.connect(_notify_torch_removed.bind(cell))
		world.game_torch_changed.emit(cell, true)
	return pc

func _notify_torch_removed(cell: Vector2i) -> void:
	if world != null and is_instance_valid(world):
		world.game_torch_changed.emit(cell, false)


func _apply_stone_rules(pc: RaidPiece) -> void:
	if pc.kind == "stone_door" and bool(stone_rule(difficulty, "stone_door").floor):
		pc.floor_hp = pc.damaged_at   # can dent, cannot break
	else:
		pc.floor_hp = 0.0

func all_pieces() -> Array:
	return [door, chest] + defences + furniture + room_pieces

func to_dict() -> Dictionary:
	var pieces: Array = []
	for pc: RaidPiece in all_pieces():
		pieces.append(pc.to_dict())
	return {
		"enabled": enabled, "next_raid_in_s": next_raid_in_s, "state": state, "warning_t": maxf(next_raid_in_s, 0.0) if state == "warning" else 0.0,
		"wave_t": wave_t, "last_result": last_result, "rebuild_crate_pending": rebuild_crate_pending,
		"house_age_s": house_age_s, "grace_t": grace_t, "door_kind": door.kind, "pieces": pieces, "walls_broken": walls_broken, "raid_count": raid_count, "skipped_raids": skipped_raids,
	}

func cleanup() -> void:
	for pc in all_pieces() + ([breach] if breach else []):
		if pc and is_instance_valid(pc):
			pc.queue_free()
	if fx and is_instance_valid(fx):
		fx.queue_free()
	for r in raiders:
		if is_instance_valid(r):
			r.queue_free()

# ---------------------------------------------------------------- lot geometry
func lot_x0() -> int:
	return int(house.x0) - 4   # 128 px yard each side (16 px build: 8 tiles)

func lot_x1() -> int:
	return int(house.x0) + int(house.w) - 1 + 4

func on_lot(cell: Vector2i) -> bool:
	return cell.x >= lot_x0() and cell.x <= lot_x1()

func lot_center_px() -> Vector2:
	return World.cell_center(Vector2i(int(house.center_x), int(house.floor) - 1))

func house_wall_tiles() -> int:
	return 2 * (int(house.h) - 1) - DOOR_H + int(house.w)   # two side walls (minus the 2-tile doorway) + roof

## House envelope cells (side walls + roof) — the wall tiles a breach / stone upgrade / window may use.
func house_wall_cells() -> Array:
	var out: Array = []
	var x0 := int(house.x0)
	var w := int(house.w)
	var fl := int(house.floor)
	var h := int(house.h)
	for dy in range(1, h):
		out.append(Vector2i(x0, fl - dy))
		out.append(Vector2i(x0 + w - 1, fl - dy))
	for k in w:
		out.append(Vector2i(x0 + k, fl - h))
	return out

# ---------------------------------------------------------------- scheduler
func eligible() -> bool:
	if not enabled or not world.gen.settings.raids_enabled():
		return false
	if (main.arena and main.arena.sealed) or (main.cistern and main.cistern.sealed) or (main.get("field") and main.field.sealed):
		return false   # never during the Embercantor fight (BOSS_01)
	if house_age_s < float(rules.get("interval_seconds", {}).get("grace_first_house_s", 600)):
		return false
	if grace_t > 0.0:
		return false
	return true

## Standard / Hard raids only arm (leave idle for the omen) at dusk or night; Relentless any hour (SLICE_GAPS §3.2).
func can_arm() -> bool:
	return main.clock == null or WorldClock.can_arm_raid(main.clock.clock_s, difficulty)

func _physics_process(delta: float) -> void:
	anim_t += delta
	banner_t = maxf(banner_t - delta, 0.0)
	if quiet_age >= 0.0:
		quiet_age += delta
		if quiet_age >= QUIET_HOLD_S + QUIET_FADE_S:
			quiet_age = -1.0
			quiet_text = ""
	house_age_s += delta
	_tick_repair(delta)
	_handle_input()
	_tick_hold(delta)
	match state:
		"idle", "omen":
			if (main.arena and main.arena.sealed) or (main.cistern and main.cistern.sealed) or (main.get("field") and main.field.sealed):
				pass   # paused in the nave fight
			elif enabled:
				grace_t = maxf(grace_t - delta, 0.0)
				if eligible():
					next_raid_in_s -= delta
					if state == "idle" and not can_arm():
						next_raid_in_s = maxf(next_raid_in_s, 60.5)   # interval elapsed in full day: hold, wait for dusk
					elif next_raid_in_s <= 60.0 and state == "idle":
						state = "omen"
					if state == "omen" and not planned and next_raid_in_s <= ARROW_LEAD_S:
						plan_raid()
					if next_raid_in_s <= 10.0 and state == "omen":
						begin_warning()
		"warning":
			next_raid_in_s -= delta
			_tick_trader(delta)
			if next_raid_in_s <= 0.0:
				begin_active()
		"active":
			wave_t -= delta
			_prune_raiders()
			_tick_trader(delta)
			for d: RaidPiece in defences:
				d.tick_defence(delta, raiders)
			_tick_breach(delta)
			_tick_channel(delta)
			if state == "active":
				if raiders.is_empty():
					end_raid(true)
				elif wave_t <= 0.0 and channel.is_empty():
					end_raid(true)
		"ending":
			end_t -= delta
			_tick_trader(delta)
			if end_t <= 0.0:
				state = "idle"
	for i in range(bolts.size() - 1, -1, -1):
		bolts[i].t -= delta
		if bolts[i].t <= 0.0:
			bolts.remove_at(i)
	if fx:
		fx.queue_redraw()
	if hud:
		hud.queue_redraw()

## T-10: banner + horn + banner sting + 10 s approach (one-shot). Raiders spawn 20-28 tiles off the lot.
func begin_warning() -> void:
	if not planned and plan_raid() == "":
		return   # neither side reachable: skipped (count advanced in plan_raid)
	state = "warning"
	next_raid_in_s = minf(next_raid_in_s, 10.0)
	banner("RAID ON YOUR HOUSE", 10.0)
	Sfx.play("raid_warning_horn")
	Sfx.play("raid_warning_banner")
	Sfx.play("raid_approach")
	raid_count += 1
	raid_side = planned_side
	planned = false
	_spawn_raiders()
	planned_x = -1
	if trader:   # the Peddler takes the yard on the incoming side
		var yx := door.cell.x + 1 if raid_side == "east" else int(house.x0) - 1
		trader.call("raid_call", Vector2(yx * World.TILE, door.position.y))

func _spawn_raiders() -> void:
	raiders.clear()
	channel.clear()
	walls_broken = 0
	holes_made = 0
	give_up_col = []
	give_up_t = 0.0
	var side := side_sign()   # east raiders meet the door, west raiders the breachable west column
	var comp := composition(world.gen.settings.tier, difficulty)
	var sx := planned_x if planned_x >= 0 else reachable_spawn(raid_side)
	if sx < 0:   # direct calls with no reachable tile: fall back to 16 tiles out
		sx = lot_x1() + 8 if raid_side == "east" else lot_x0() - 8
	spawn_x = sx
	for i in comp.size():
		var e: Enemy = main.spawn_enemy_at(sx, comp[i])
		var fy := _surface_row(sx)   # stand on the real surface (edits included), spread a few px outward
		e.global_position = Vector2((sx + 0.5) * World.TILE + side * i * 3.0, fy * World.TILE - e.SIZE.y * 0.5 - 1.0)
		e.raider = true
		e.raid = self
		e.add_to_group("raiders")
		e.modulate = Color(0.9, 0.88, 0.86)
		raiders.append(e)

func begin_active() -> void:
	state = "active"
	wave_t = float(rules.get("wave_s", 90))
	banner_t = 0.0
	for d: RaidPiece in defences:
		d.raid_active = true
	path_blocked_s = 0.0
	seal_t.clear()
	if raid_side == "west":
		start_west_breach()
	if trader:
		trader.call("raid_active")
	raid_started.emit()

func end_raid(won: bool) -> void:
	state = "ending"
	end_t = 3.0
	for d: RaidPiece in defences:
		d.raid_active = false
		d.spike_t = -1.0
	last_result = ("repelled" if repelled_quiet else "held") if won else "looted"
	var tier := world.gen.settings.tier
	if won:
		if repelled_quiet:
			quiet_message(GIVE_UP_TEXT)   # no horn, no banner: they just leave (still a repelled raid)
		else:
			Sfx.play("raid_end")
			banner("THE HOUSE HOLDS", 3.0)
		var r: Array = rules.get("win_reward_ash_coin", [4, 8])
		var n := int(round(randi_range(int(r[0]), int(r[1])) * tier_loot_mult(tier)))
		world.spawn_drop("ash_coin", door.rect().get_center() + Vector2(10, 0), n)
	else:
		Sfx.play("raid_lost")
		banner("THE CHEST WAS LOOTED", 3.0)
		apply_loss()
	for e: Enemy in raiders:
		if is_instance_valid(e) and not e.is_dead():
			e.fleeing = 4.0
	raiders.clear()
	channel.clear()
	grace_t = float(rules.get("interval_seconds", {}).get("grace_after_raid_s", 180))
	next_raid_in_s = interval_s(tier, world.gen.settings.raid_frequency, difficulty) + grace_t
	if breach and is_instance_valid(breach):
		breach.queue_free()   # an unfinished breach stays a dented wall (the tile is untouched)
	breach = null
	if trader:
		var sx := lot_x1() + 2
		trader.call("raid_over", trader_home, Vector2.INF if won else Vector2(sx * World.TILE, 0))
	repelled_quiet = false
	raid_ended.emit(won)

## Loss: only the house-core chest, capped; stolen goods drop as a scatter pile 4 tiles east of the lot,
## plus the rebuild crate (16 wood + 4 stone). Pack, deck, cards and the bed are never touched.
func apply_loss() -> Dictionary:
	var res := loot_chest(chest.items)
	for k: String in res.taken.keys():
		chest.items[k] = int(chest.items[k]) - int(res.taken[k])
	chest.chest_open = true
	chest.queue_redraw()
	var sx := lot_x1() + 2
	var at := World.cell_center(Vector2i(sx, world.surface_y(sx) - 1))
	for k: String in res.scatter.keys():
		world.spawn_drop(k, at, int(res.scatter[k]))
	var crate: Dictionary = rules.get("rebuild_crate", {"wood": 16, "stone": 4})
	for k: String in crate.keys():
		world.spawn_drop(k, at + Vector2(12, 0), int(crate[k]))
	rebuild_crate_pending = false
	return res

func _prune_raiders() -> void:
	for i in range(raiders.size() - 1, -1, -1):
		var e = raiders[i]
		if not is_instance_valid(e) or e.is_dead():
			channel.erase(e.get_instance_id() if is_instance_valid(e) else -1)
			raiders.remove_at(i)

func _tick_channel(delta: float) -> void:
	var need := float(rules.get("loot_channel_s", 2.0))
	if chest.removed:
		channel.clear()
		return   # the core chest was packed: nothing to loot
	for e: Enemy in raiders:
		var id := e.get_instance_id()
		var at_chest := e.raid_target == chest and _dist_to(e, chest.rect()) <= 16.0
		if not at_chest or e.state != Enemy.S.CHASE:
			channel.erase(id)
			continue
		if not channel.has(id):
			channel[id] = 0.0
			channel_hp[id] = e.hp
		if e.hp < float(channel_hp[id]):   # a hit interrupts the 2 s channel
			channel[id] = 0.0
			channel_hp[id] = e.hp
		channel[id] = float(channel[id]) + delta
		if float(channel[id]) >= need:
			end_raid(false)
			return

# ---------------------------------------------------------------- wall breaching (SLICE_GAPS §1)
static func breach_cfg() -> Dictionary:
	return GameData.slice.get("wall_breach", {})

## The starter house's breachable column: the 2 floor-level tiles (64 px, door height) of the west wall.
func west_column_cells() -> Array:
	var fl := int(house.floor)
	var cols: Array = house.get("breach_col", [Vector2i(int(house.x0), fl - 1), Vector2i(int(house.x0), fl - 2)])
	var out: Array = []
	for c: Vector2i in cols:
		if world.is_solid_cell(c):
			out.append(c)
	return out

## West raids: the west column becomes the wall piece raiders hit (no 8 s wait: it is their entry).
func start_west_breach() -> bool:
	if breach != null:
		return false
	var cells := west_column_cells()
	if cells.size() < DOOR_H:
		return false   # already open (broken earlier, not rebuilt): raiders just walk in
	return _make_breach(cells)

## Player-built wall cells sealing `e`'s path: a column in front of it, on the lot, too tall to hop (2+ tiles; a
## 1-tile wall is hopped). Returns the 2 floor-level cells to cut (64 px: a Keywarden fits), or [] if the column
## is not a wall the player built (natural tiles are never cut).
func sealing_cells(e: Enemy) -> Array:
	if e.flying or not on_lot(World.to_cell(e.global_position)):
		return []
	var dir := e.facing
	var here := World.to_cell(e.global_position)
	var fy := -1
	for dy in 8:   # the floor under the raider (stable while it hops at the wall)
		if world.is_solid_cell(here + Vector2i(0, dy)):
			fy = here.y + dy - 1
			break
	if fy < 0:
		return []
	var fx := World.to_cell(Vector2(e.global_position.x + dir * (e.SIZE.x * 0.5 + 3.0), 0)).x
	var col: Array = []
	for dy in DOOR_H:
		var c := Vector2i(fx, fy - dy)
		if not world.is_solid_cell(c):
			return []
		col.append(c)
	var built := false
	for c: Vector2i in col:
		if world.built.has(c):
			built = true
	if not built or not on_lot(col[0]):
		return []   # mixed walls (player + natural) seal too; only their player tiles get cut (Chaz)
	for c: Vector2i in col:
		if c in breach_cells:
			return []
	return col

## Promote `cells` (floor-level first) to a plank_wall / stone_wall piece. House wall tiles count toward the
## wall-break cap; walls the player built on the lot do not (they are not the house). Stone obeys stone_rule.
## Only player-placed or house tiles may break (Chaz): never natural terrain.
func cuttable(cells: Array) -> bool:
	var hw := house_wall_cells()
	for c: Vector2i in cells:
		if not world.built.has(c) and not (c in hw):
			return false
	return true

## The cuttable (player-placed or house) cells of `col`, floor-level first.
func cuttable_part(col: Array) -> Array:
	return col.filter(func(c: Vector2i) -> bool: return cuttable([c]))

func _make_breach(cells: Array) -> bool:
	if breach != null or cells.is_empty() or not cuttable(cells):
		return false
	if holes_made >= max_holes_per_raid():
		return false   # 6 holes per raid, house and player walls together
	var house_cells := house_wall_cells()
	var capped := 0
	for c: Vector2i in cells:
		if c in house_cells:
			capped += 1
	if capped > 0 and walls_broken + capped > wall_break_cap(house_wall_tiles()):
		return false
	var stone := false
	for c: Vector2i in cells:
		if world.get_tile(c) == WorldGen.CUTSTONE or WorldGen.base_of(world.get_tile(c)) == WorldGen.STONE:
			stone = true
	if stone and bool(stone_rule(difficulty, "stone_wall").floor):
		return false   # Standard / Hard: stone walls only dent
	var kind := "stone_wall" if stone else "plank_wall"
	breach = _add_piece(kind, cells[0])
	var bc: Dictionary = breach_cfg().get(kind, {})
	breach.max_hp = float(bc.get("hp", breach.max_hp))
	breach.hp = breach.max_hp
	breach.damaged_at = float(bc.get("damaged_at", breach.damaged_at))
	breach.size_tiles = Vector2i(1, cells.size())
	breach.position = Vector2(cells[0].x * World.TILE, (cells[0].y + 1) * World.TILE)
	breach.raid_active = true
	breach.set_meta("capped", capped)
	breach.broke.connect(_on_breach_broken)
	breach_cells = cells
	for f: RaidPiece in furniture:   # cosmetic: a window on that wall cracks when it is first hit
		if f.kind == "window" and f.cell.x == cells[0].x:
			f.set_meta("cracked", true)
			f.queue_redraw()
	return true

## 8 s sealed-path rule (SLICE_GAPS §1.1), both sides: while a hole-starter is pressed against a wall the player
## built across the raid path (3+ tiles tall, on the lot), the shared path_blocked_s runs; at 8 s that wall's 3
## floor-level tiles become a wall piece. East raiders never cut the house: they break the door (it keeps its own HP).
func _tick_breach(delta: float) -> void:
	if not give_up_col.is_empty():
		var shut := false
		for c: Vector2i in give_up_col:
			if world.is_solid_cell(c):
				shut = true
		if not shut:
			give_up_col = []   # the player (or anything) opened the rest: back to normal
		else:
			give_up_t += delta
			if give_up_t >= GIVE_UP_S:
				give_up()
				return
	if breach != null:
		return
	var sealed_by: Enemy = null
	var cells: Array = []
	var starters: Array = breach_cfg().get("starters", ["cinderhide", "keywarden"])
	for e: Enemy in raiders:
		if not is_instance_valid(e) or e.is_dead():
			continue
		var sc := sealing_cells(e)
		var id := e.get_instance_id()
		if sc.is_empty():
			seal_t.erase(id)
			continue
		seal_t[id] = float(seal_t.get(id, 0.0)) + delta
		if e.kind in starters and sealed_by == null:
			sealed_by = e
			cells = sc
	if sealed_by == null:
		unsealed_t += delta
		if unsealed_t > 0.5:   # short gaps (a hop, a flinch) don't reset the shared timer
			path_blocked_s = 0.0
		return
	unsealed_t = 0.0
	path_blocked_s += delta
	if path_blocked_s >= float(breach_cfg().get("path_blocked_s", 8.0)):
		var part := cuttable_part(cells)
		if part.size() == cells.size():
			if _make_breach(cells):
				path_blocked_s = 0.0
		elif give_up_col != cells:   # mixed wall: hole only the player's tiles, then the 20 s give-up clock runs
			give_up_col = cells
			give_up_t = 0.0
			path_blocked_s = 0.0
			if not part.is_empty():
				_make_breach(part)

## Raiders can't get in (a mixed wall stayed shut): they walk off quietly; the raid counts as repelled.
func give_up() -> void:
	give_up_col = []
	repelled_quiet = true
	end_raid(true)

## Back-compat entry (tests / shots): the side's breach — west column on a west raid; else nothing (east = door).
func try_start_breach() -> bool:
	return start_west_breach() if raid_side == "west" else false

func _on_breach_broken(pc: RaidPiece) -> void:
	var roles: Array = []
	if breach_cells.size() == 1 and not give_up_col.is_empty():   # a partial (mixed-wall) hole keeps its row's role
		roles = ["bottom" if give_up_col.find(breach_cells[0]) == 0 else "top"]
	world.open_hole(breach_cells, "stone" if pc.kind == "stone_wall" else "plank", roles)   # Squid's hole cells
	holes_made += 1
	walls_broken += int(pc.get_meta("capped", 0))   # only house wall tiles count toward the 25% cap
	Sfx.play("raid_wall_break_stone" if pc.kind == "stone_wall" else "raid_wall_break_plank")
	path_blocked_s = 0.0
	for c: Vector2i in breach_cells:
		world.built.erase(c)
	pc.queue_free()
	breach = null
	breach_cells = []

# ---------------------------------------------------------------- raider brain (called from Enemy._chase)
func _dist_to(e: Node2D, r: Rect2) -> float:
	var x := e.global_position.x
	return maxf(maxf(r.position.x - x, x - r.end.x), 0.0)

## The first blocking piece between the raider and the chest (closed door, barricade, totem), else the chest.
func target_for(e: Enemy) -> RaidPiece:
	var wb := breach_cfg()
	var wall_ok: bool = e.kind in wb.get("starters", []) or e.kind in wb.get("ranged_contributors", [])
	var ex := e.global_position.x
	var cx := chest.rect().get_center().x
	var best: RaidPiece = null
	var bd := INF
	var cands: Array = [door] + defences
	if breach and is_instance_valid(breach) and breach.hp > 0.0 and wall_ok:
		cands.append(breach)
	for pc: RaidPiece in cands:
		if pc != breach and not pc.blocks():
			continue
		var px := pc.rect().get_center().x
		if (px - ex) * (cx - ex) < 0.0 or absf(px - ex) > absf(cx - ex) + World.TILE:
			continue   # not between this raider and the chest
		var d := absf(px - ex)
		if d < bd:
			bd = d
			best = pc
	return best if best else chest

func drive_raider(e: Enemy, p: Player, delta: float) -> bool:
	if e.fleeing > 0.0:
		e.fleeing -= delta
		var away := 1 if e.global_position.x >= lot_center_px().x else -1
		e.walk(away, delta, 1.2)
		if e.fleeing <= 0.0:
			e.queue_free()
		return true
	if state == "warning":
		e.raid_target = door if raid_side == "east" else null
		var entry_x := door.rect().get_center().x if raid_side == "east" else (float(house.x0) + 0.5) * World.TILE
		var dx := entry_x - e.global_position.x
		if absf(dx) > 96.0:   # px (16 px build: 6 tiles)
			e.walk(1 if dx > 0.0 else -1, delta, 0.6)   # walk in during the 10 s approach
		else:
			e.velocity.x = move_toward(e.velocity.x, 0.0, 600.0 * delta)
		return true
	if state != "active":
		return false
	# the player in their face takes priority (normal fight); otherwise go for the house
	if p and p.state != Player.S.DEAD and absf(p.global_position.x - e.global_position.x) < 40.0 and absf(p.global_position.y - e.global_position.y) < 40.0:
		e.raid_target = null
		return false
	var t := target_for(e)
	e.raid_target = t
	var r := t.rect()
	var gap := _dist_to(e, r)
	var dir := 1 if r.get_center().x > e.global_position.x else -1
	var reach := float(e.def.get("attack_range", 26))
	if t == chest:
		if gap <= 16.0:   # px
			e.facing = dir
			e.velocity.x = move_toward(e.velocity.x, 0.0, 900.0 * delta)   # channel (2 s)
		else:
			e.walk(dir, delta)
		return true
	var ranged := e.kind == "pitchurn"
	if (gap <= reach * 0.6 + 2.0 or (ranged and gap <= 128.0)) and e.state_t > 0.35:
		e.facing = dir
		e.start_attack(e._pick_attack())
		return true
	e.walk(dir, delta)
	return true

# ---------------------------------------------------------------- trader assist (§9)
func _find_trader() -> void:
	trader = null
	var best := float(GameData.slice.get("trader_raid", {}).get("assist_range_tiles", 80)) * World.TILE
	for t: Node2D in main.get_tree().get_nodes_in_group("traders"):
		var d := absf(t.global_position.x - lot_center_px().x)
		if d <= best:
			best = d
			trader = t
	if trader:
		trader_home = trader.global_position

func _tick_trader(delta: float) -> void:
	if trader == null or not is_instance_valid(trader) or state != "active":
		return
	var tr: Dictionary = GameData.slice.get("trader_raid", {})
	trader_bolt_t -= delta
	var near: Enemy = null
	var bd := float(tr.get("bolt_range_tiles", 8)) * World.TILE   # walk range is 80 tiles (_find_trader); bolt is 8
	for e: Enemy in raiders:
		var d := e.global_position.distance_to(trader.global_position)
		if d <= bd:
			bd = d
			near = e
	if near:
		trader.set("facing", 1 if near.global_position.x > trader.global_position.x else -1)
		if trader_bolt_t <= 0.0 and trader.call("can_bolt"):
			trader_bolt_t = float(tr.get("bolt_interval_s", 4.0))
			near.take_hit(float(tr.get("bolt_damage", 6)), Vector2.ZERO, {})
			Sfx.play("trader_bolt")
			trader.call("bolt_cast")
			var bolt := {"from": trader.call("bolt_origin") if trader.has_method("bolt_origin") else trader.global_position + Vector2(0, -30), "to": near.global_position, "t": 0.25}
			if trader is TraderNPC and (trader as TraderNPC).kind == "delver" and (trader as TraderNPC).art != null:
				bolt["tex"] = (trader as TraderNPC).art.texture("fx_bolt")
			bolts.append(bolt)

# ---------------------------------------------------------------- player: place / repair / door / chest
func can_place(kind: String, cell: Vector2i) -> String:
	if state == "active":
		return "Not during a raid"
	if not on_lot(cell):
		return "Only on your house lot"
	var d := RaidPiece.def_for(kind)
	var mx := int(d.get("max_per_lot", Bench.recipe(kind).get("max_per_lot", 99)))
	var count := 0
	for pc: RaidPiece in defences + furniture:
		if pc.kind == kind and not pc.removed:
			count += 1
	if count >= mx:
		return "Max %d" % mx
	var sz := Vector2i(2, 1) if kind in ["bed", "crafting_bench"] else (Vector2i(1, 1) if kind == "chest" else Vector2i(1, int((d.get("size_tiles", [1, 1]) as Array)[1])))
	if kind in ["wall_lantern", "banner"]:
		sz = Vector2i(1, 1)
	if kind not in ["wall_lantern", "banner"] and not world.is_solid_at(World.cell_center(cell + Vector2i(0, 1))):
		return "Needs a floor"
	for dx in sz.x:
		for dy in sz.y:
			var c := cell + Vector2i(dx, -dy)
			if world.is_solid_at(World.cell_center(c)):
				return "Blocked"
			if c == Vector2i(house.bed) or c == Vector2i(house.bed) + Vector2i(1, 0) or c.x == door.cell.x and kind != "barricade" and c.y >= door.cell.y - (DOOR_H - 1) and c.y <= door.cell.y:
				return "Keep the bed and door clear"
			for pc in all_pieces():
				if pc == null or not is_instance_valid(pc) or pc.removed:
					continue
				if pc.rect().grow(-1).intersects(Rect2(World.cell_center(c) - Vector2(World.TILE, World.TILE) * 0.5, Vector2(World.TILE, World.TILE))):
					return "Occupied"
	return ""

func place_defence(kind: String, cell: Vector2i, inv: Dictionary, pay := true) -> String:
	var why := can_place(kind, cell)
	if why != "":
		return why
	if int(inv.get(kind, 0)) > 0:   # a kit crafted at the bench
		_take(inv, kind, 1)
	elif pay:
		var cost: Dictionary = RaidPiece.def_for(kind).get("craft", {})
		for k: String in cost.keys():
			if int(inv.get(k, 0)) < int(cost[k]):
				return "Need %d %s" % [int(cost[k]), k]
		for k: String in cost.keys():
			_take(inv, k, int(cost[k]))
	else:
		pass   # tests / shots: free placement
	var pc := _add_piece(kind, cell)
	defences.append(pc)
	pc._sfx("arm")
	return ""

static func _take(inv: Dictionary, k: String, n: int) -> void:
	inv[k] = int(inv.get(k, 0)) - n
	if int(inv[k]) <= 0:
		inv.erase(k)

## A trader-room door or light anywhere off the lot (Chaz: Terraria-style housing). Doors need a 1x2 gap with a floor
## under the foot and a wall above the top; lights need an empty air cell. "" on success (the kit is taken by the caller).
func place_room_piece(kind: String, cell: Vector2i) -> String:
	if state == "active":
		return "Not during a raid"
	var sz := RaidPiece.size_for(kind)
	for dy in sz.y:
		var c := cell + Vector2i(0, -dy)
		if world.is_solid_at(World.cell_center(c)):
			return "Blocked"
		for pc: RaidPiece in all_pieces():
			if not pc.removed and pc.rect().grow(-1).has_point(World.cell_center(c)):
				return "Occupied"
	if kind.ends_with("_door"):
		if not world.is_solid_at(World.cell_center(cell + Vector2i(0, 1))):
			return "Needs a floor"
		if not world.is_solid_at(World.cell_center(cell + Vector2i(0, -sz.y))):
			return "Doors go in a 2-tall gap in a wall"
	var pc2 := _add_piece(kind, cell)
	pc2.room = true
	if pc2.is_door():
		_apply_stone_rules(pc2)
	room_pieces.append(pc2)
	return ""

## Which piece a torch item becomes at `cell` (batch 12): the order is floor, then a solid wall side, then a back wall.
##   floor      solid below, the cell and the one above empty           -> torch_ground (1x2, standing)
##   side wall  solid to the left (also when both sides are solid)      -> torch_wall_left
##              solid to the right only                                 -> torch_wall_right
##   back wall  a back wall behind the cell: the player's, the house's or the cave's own rock below the surface -> torch_wall
## "" if none fits. (One "torch" item, Squid's four looks.)
func torch_variant(cell: Vector2i) -> String:
	if world.is_solid_cell(cell):
		return ""
	if world.is_solid_cell(cell + Vector2i(0, 1)) and not world.is_solid_cell(cell + Vector2i(0, -1)):
		return "torch_ground"
	if world.is_solid_cell(cell + Vector2i(-1, 0)):
		return "torch_wall_left"
	if world.is_solid_cell(cell + Vector2i(1, 0)):
		return "torch_wall_right"
	if world.back_support(cell):
		return "torch_wall"
	return ""

## True while the thing a placed torch hangs on is still there (and its own cells are still empty).
func torch_supported(pc: RaidPiece) -> bool:
	var c := pc.cell
	if world.is_solid_cell(c):
		return false
	match pc.kind:
		"torch_ground":
			return world.is_solid_cell(c + Vector2i(0, 1)) and not world.is_solid_cell(c + Vector2i(0, -1))
		"torch_wall_left":
			return world.is_solid_cell(c + Vector2i(-1, 0))
		"torch_wall_right":
			return world.is_solid_cell(c + Vector2i(1, 0))
		"torch_wall":
			return world.back_support(c)
	return true

## Saves from before batch 12 hold "torch_wall" for both back-wall and beside-a-wall torches.
func torch_migrate(k: String, cell: Vector2i) -> String:
	if k != "torch_wall" or world.back_support(cell):
		return k
	if world.is_solid_cell(cell + Vector2i(-1, 0)):
		return "torch_wall_left"
	if world.is_solid_cell(cell + Vector2i(1, 0)):
		return "torch_wall_right"
	return k

## The placed torch covering `cell` (a floor torch covers its cell and the one above), or null.
func torch_at(cell: Vector2i) -> RaidPiece:
	var pt := World.cell_center(cell)
	for pc: RaidPiece in room_pieces:
		if pc != null and is_instance_valid(pc) and not pc.removed and RaidPiece.is_torch(pc.kind) and pc.rect().has_point(pt):
			return pc
	return null

func _on_tile_changed(c: Vector2i, _old: int, _new: int) -> void:
	_check_torches_near(c)

func _on_back_wall_changed(c: Vector2i) -> void:
	_check_torches_near(c)

## Every torch next to a changed cell is checked; one that lost its support drops as an item (no refund loss).
func _check_torches_near(c: Vector2i) -> int:
	if room_pieces.is_empty():
		return 0
	var lost: Array = []
	for pc: RaidPiece in room_pieces:
		if pc == null or not is_instance_valid(pc) or pc.removed or not RaidPiece.is_torch(pc.kind):
			continue
		if absi(pc.cell.x - c.x) > 1 or pc.cell.y - c.y > 1 or c.y - pc.cell.y > 2:
			continue
		if not torch_supported(pc):
			lost.append(pc)
	for pc: RaidPiece in lost:
		_drop_torch(pc)
	return lost.size()

## The torch comes off the wall as a ground item.
func _drop_torch(pc: RaidPiece) -> void:
	var at := pc.rect().get_center()
	room_pieces.erase(pc)
	pc.removed = true
	pc.queue_free()
	world.spawn_drop("torch", at, 1)
	Sfx.cue("torch_pack", "pack_up")

## Mining a torch with the pick (or any held tool): it comes back into the pack at once. "" or why not.
func take_torch(pc: RaidPiece, inv: Dictionary) -> String:
	if pc == null or pc.removed or not RaidPiece.is_torch(pc.kind):
		return "Nothing to take"
	room_pieces.erase(pc)
	pc.removed = true
	pc.queue_free()
	inv["torch"] = int(inv.get("torch", 0)) + 1
	Sfx.cue("torch_pack", "pack_up")
	return ""

## A candle sits on a floor or on a furniture top (bed / bench / chest).
func candle_ok(cell: Vector2i) -> bool:
	if world.is_solid_cell(cell + Vector2i(0, 1)):
		return true
	var below := World.cell_center(cell + Vector2i(0, 1))
	for pc: RaidPiece in all_pieces():
		if not pc.removed and pc.kind in ["bed", "crafting_bench", "tinker_anvil", "emberkiln", "wortalembic", "ashhearth", "chest"] and pc.rect().has_point(below):
			return true
	return false

## Torch / candle from the pack (any location; not taken here). "" or why not.
func place_light(item: String, cell: Vector2i) -> String:
	var k := item
	if item == "torch":
		k = torch_variant(cell)
		if k == "":
			return "Needs a floor, a wall or a back wall"
	elif item == "candle" and not candle_ok(cell):
		return "Needs a floor or a table top"
	return place_room_piece(k, cell)

## The pack item a placed light gives back when packed (1 for 1; the torch's 4-for-1 craft is not undone).
const LIGHT_ITEM := {"torch_wall": "torch", "torch_ground": "torch", "torch_wall_left": "torch", "torch_wall_right": "torch", "candle": "candle"}

## Place a kit from the pack at `cell` (G). Walls / windows look for a house wall cell near `cell`.

func can_place_set(kind: String, cell: Vector2i) -> String:
	if state == "active":
		return "Not during a raid"
	var sz := RaidPiece.size_for(kind)
	var piece := FurnitureSets.piece_of(kind)
	if piece in ["chair", "table", "bed", "door"]:
		if not world.is_solid_at(World.cell_center(cell + Vector2i(0, 1))):
			return "Needs a floor"
	if piece == "door":
		if world.is_solid_at(World.cell_center(cell)) or world.is_solid_at(World.cell_center(cell + Vector2i(0, -1))):
			return "Doors go in a 2-tall gap in a wall"
		if not world.is_solid_at(World.cell_center(cell + Vector2i(0, -sz.y))):
			return "Doors go in a 2-tall gap in a wall"
	if piece in ["banner", "lamp"]:
		if world.is_solid_at(World.cell_center(cell)):
			return "Blocked"
	for dx in sz.x:
		for dy in sz.y:
			var c := cell + Vector2i(dx, -dy)
			if c.x < 0 or c.y < 0 or c.x >= world.gen.width or c.y >= world.gen.height:
				return "Blocked"
			if world.is_solid_at(World.cell_center(c)):
				return "Blocked"
			for pc in all_pieces():
				if pc == null or not is_instance_valid(pc) or pc.removed:
					continue
				if pc.rect().grow(-1).intersects(Rect2(World.cell_center(c) - Vector2(World.TILE, World.TILE) * 0.5, Vector2(World.TILE, World.TILE))):
					return "Occupied"
	return ""

func can_place_wire(kind: String, cell: Vector2i) -> String:
	if state == "active":
		return "Not during a raid"
	var sz := RaidPiece.size_for(kind)
	if kind != "plank_hatch":
		if not world.is_solid_at(World.cell_center(cell + Vector2i(0, 1))):
			return "Needs a floor"
	for dx in sz.x:
		for dy in sz.y:
			var c := cell + Vector2i(dx, -dy)
			if c.x < 0 or c.y < 0 or c.x >= world.gen.width or c.y >= world.gen.height:
				return "Blocked"
			if world.is_solid_at(World.cell_center(c)):
				return "Blocked"
			for pc in all_pieces():
				if pc == null or not is_instance_valid(pc) or pc.removed:
					continue
				if pc.rect().grow(-1).intersects(Rect2(World.cell_center(c) - Vector2(World.TILE, World.TILE) * 0.5, Vector2(World.TILE, World.TILE))):
					return "Occupied"
	return ""

func place_wire_device(kind: String, cell: Vector2i, inv: Dictionary) -> String:
	var why := can_place_wire(kind, cell)
	if why != "":
		return why
	var pc := _add_piece(kind, cell)
	if main and main.player:
		pc.facing = int(main.player.facing)
	if not on_lot(cell):
		pc.room = true
		room_pieces.append(pc)
	else:
		furniture.append(pc)
	_take(inv, kind, 1)
	_play_place(kind)
	if kind == "haven_beacon":
		BaseBuild.refresh_beacons(self)
		if main and main.player:
			main.player.spawn_point = pc.rect().get_center() - Vector2(0, 8)
	return ""

func place_set_piece(kind: String, cell: Vector2i, inv: Dictionary) -> String:
	var why := can_place_set(kind, cell)
	if why != "":
		return why
	var pc := _add_piece(kind, cell)
	if not on_lot(cell):
		pc.room = true
		room_pieces.append(pc)
	else:
		furniture.append(pc)
	if FurnitureSets.is_bed(kind) and main and main.player:
		main.player.spawn_point = pc.rect().get_center() - Vector2(0, 8)
	_take(inv, kind, 1)
	_play_place(kind)
	return ""

func place_kit(kind: String, cell: Vector2i, inv: Dictionary) -> String:
	if int(inv.get(kind, 0)) <= 0:
		return "Craft it at the bench"
	if Wiring.is_device(kind) or BaseBuild.is_device(kind):
		return place_wire_device(kind, cell, inv)
	if FurnitureSets.is_piece(kind):
		return place_set_piece(kind, cell, inv)
	if kind in DEF_KINDS:
		var why_d := place_defence(kind, cell, inv, false)
		if why_d == "":
			_play_place(kind)
		return why_d
	if state == "active":
		return "Not during a raid"
	match kind:
		"plank_door", "stone_door" when not (on_lot(cell) and absi(cell.x - door.cell.x) <= 1):
			var why_r := place_room_piece(kind, cell)
			if why_r != "":
				return why_r
		"torch", "candle":   # anywhere (lot or a trader room), steady light (Lights)
			var why_t := place_light(kind, cell)
			if why_t != "":
				return why_t
		"wall_lantern" when not on_lot(cell):
			var why_l := place_room_piece(kind, cell)
			if why_l != "":
				return why_l
		"plank_door", "stone_door":
			if not door.removed and door.hp > 0.0:
				return "Pack the old door first (hold E)"
			if not on_lot(cell) or absi(cell.x - door.cell.x) > 1:
				return "Stand at the doorway"
			var old := door
			door = _add_piece(kind, Vector2i(house.door))
			_apply_stone_rules(door)
			old.queue_free()
		"plank_wall":
			if not on_lot(cell) or world.is_solid_at(World.cell_center(cell)):
				return "Needs an empty cell on the lot"
			world.set_tile(cell, WorldGen.PLANK)
			world.built[cell] = true   # a player wall: the sealed-path rule may cut it
		"stone_wall", "window":
			var wc := _wall_cell_near(cell, kind == "stone_wall")
			if wc == Vector2i(-1, -1):
				return "Face a plank house wall"
			if kind == "stone_wall":
				world.set_tile(wc, WorldGen.CUTSTONE)   # the plank tile is consumed (no refund on the swap)
			else:
				furniture.append(_add_piece("window", wc))
		_:
			var why := can_place(kind, cell)
			if why != "":
				return why
			var pc := _add_piece(kind, cell)
			if kind == "chest" and chest.removed:
				chest.queue_free()   # the new chest becomes the house core
				chest = pc
				pc.core = true
			else:
				furniture.append(pc)
			if kind == "bed":
				main.player.spawn_point = pc.rect().get_center() - Vector2(0, 8)   # latest bed = active spawn
	_take(inv, kind, 1)
	_play_place(kind)
	return ""

## Beans pack 5: stone variants for cutstone / stone-upgrade pieces (stone door, stone wall, ward totem, lantern).
static func is_stone_piece(kind: String) -> bool:
	return kind.begins_with("stone") or kind in ["ward_totem", "wall_lantern"]

func _play_place(kind: String) -> void:
	var fb := "pack_place_stone" if is_stone_piece(kind) else "pack_place"
	var light := String(LIGHT_ITEM.get(kind, "torch" if kind == "torch" else ""))   # the "torch" item places a torch_* piece
	if (Sfx.cue(light + "_place", fb) if light != "" else Sfx.play(fb)) < 0:
		Sfx.play("defence_barricade_arm")

func _wall_cell_near(cell: Vector2i, plank_only: bool) -> Vector2i:
	var walls := house_wall_cells()
	var best := Vector2i(-1, -1)
	var bd := 999.0
	for c: Vector2i in walls:
		var t := world.get_tile(c)
		if t != WorldGen.PLANK and (plank_only or t != WorldGen.CUTSTONE):
			continue
		var taken := false
		for f: RaidPiece in furniture:
			if f.kind == "window" and f.cell == c:
				taken = true
		if taken:
			continue
		var d := Vector2(c - cell).length()
		if d < bd and d <= 3.0:
			bd = d
			best = c
	return best

## The cell G places into: one step in front of the player's feet (38 px ahead).
func kit_target_cell(p: Player) -> Vector2i:
	var c := World.to_cell(p.global_position + Vector2(p.facing * 38.0, Player.SIZE.y * 0.5 - 2))
	if Input.is_action_pressed("move_up") and selected_kit in ["torch", "wall_lantern"]:
		c.y -= 1   # aim up: a wall torch / lantern at head height
	return c

## Placement ghost for the selected kit: Squid's ghost atlas, ok / blocked. Empty when nothing to place.
func ghost_for(p: Player) -> Dictionary:
	if p == null or state == "active" or not on_lot(World.to_cell(p.global_position)):
		return {}
	var kits := kits_in_pack(p.inventory)
	if kits.is_empty():
		return {}
	var sk := selected_kit if selected_kit in kits else String(kits[0])
	var c := kit_target_cell(p)
	var ok := can_place(sk, c) == "" if (sk in DEF_KINDS or RaidPiece.is_furniture(sk)) and not sk.ends_with("_door") else true
	if sk.ends_with("_door"):
		c = Vector2i(house.door)
	var gr := RaidPiece.ghost_region(sk, ok)
	return {"kind": sk, "cell": c, "ok": ok, "art": gr}

func _handle_input() -> void:
	var p: Player = main.player
	if p == null or p.state == Player.S.DEAD or p.input_locked:
		return
	if Input.is_action_just_pressed("defence_cycle"):
		var kits := kits_in_pack(p.inventory)
		if not kits.is_empty():
			selected_kit = String(kits[(kits.find(selected_kit) + 1) % kits.size()])
			main.spawn_float(selected_kit.capitalize(), Color("#f6d8a2"), p.global_position + Vector2(0, -34))
	if Input.is_action_just_pressed("defence_place"):
		var kits2 := kits_in_pack(p.inventory)
		if selected_kit == "" or not selected_kit in kits2:
			selected_kit = String(kits2[0]) if not kits2.is_empty() else ""
		var c := kit_target_cell(p)
		var why := place_kit(selected_kit, c, p.inventory) if selected_kit != "" else "Craft defences at the bench"
		main.spawn_float(why if why != "" else "Placed", Color("#f6d8a2") if why == "" else Color(0.8, 0.8, 0.85), p.global_position + Vector2(0, -34))
	if Input.is_action_just_pressed("interact"):
		var pc := _piece_near(p)
		if pc:
			hold_piece = pc
			hold_t = 0.0
			hold_done = false
	if hold_t >= 0.0 and not Input.is_action_pressed("interact"):
		if not hold_done and hold_piece:
			interact(p)   # a tap: repair / door / chest / bed / bench
		hold_t = -1.0
		hold_piece = null

func kits_in_pack(inv: Dictionary) -> Array:
	var out: Array = []
	for k: String in KITS:
		if int(inv.get(k, 0)) > 0:
			out.append(k)
	for k2: String in FurnitureSets.all_piece_ids():
		if int(inv.get(k2, 0)) > 0 and k2 not in out:
			out.append(k2)
	for k3: String in Wiring.DEVICE_IDS:
		if int(inv.get(k3, 0)) > 0 and k3 not in out:
			out.append(k3)
	for k4: String in BaseBuild.DEVICE_IDS:
		if int(inv.get(k4, 0)) > 0 and k4 not in out:
			out.append(k4)
	return out

## Hold interact 0.8 s on a piece to pack it (SLICE_GAPS §2). A tap still does the live action.
func _tick_hold(delta: float) -> void:
	if hold_t < 0.0 or hold_done or hold_piece == null:
		return
	hold_t += delta
	if hold_t >= float(GameData.slice.get("pack_up", {}).get("channel_s", 0.8)):
		hold_done = true
		var why := pack_up(hold_piece, main.player.inventory)
		main.spawn_float(why if why != "" else "Packed", Color("#9fe0a0") if why == "" else Color(0.8, 0.8, 0.85), main.player.global_position + Vector2(0, -34))

## "" on success (refund paid into `inv`), else why not.
func pack_up(pc: RaidPiece, inv: Dictionary) -> String:
	if pc == null or pc.removed or (not on_lot(pc.cell) and not pc.room):
		return "Nothing to pack"
	var pu: Dictionary = GameData.slice.get("pack_up", {})
	if state == "active":
		if not pc.kind in pu.get("allowed_during_raid", ["barricade"]):
			return "Only barricades during a raid"
		for e: Enemy in raiders:
			if e.raid_target == pc and e.state == Enemy.S.ACTIVE:
				return "It's being hit"
	match pc.kind:
		"bed":
			var beds := 0
			for f: RaidPiece in furniture:
				if f.kind == "bed" and not f.removed:
					beds += 1
			if beds <= 1:
				return "Can't pack your only bed"
		"chest":
			if not pc.items.is_empty():
				return "Empty the chest first"
	var refund := pc.refund() if not LIGHT_ITEM.has(pc.kind) else {String(LIGHT_ITEM[pc.kind]): 1}
	if BaseBuild.is_trophy(pc.kind):
		refund = {pc.kind: 1}   # quest furniture has no recipe: it packs back whole
	for k: String in refund.keys():
		inv[k] = int(inv.get(k, 0)) + int(refund[k])
	if pc == door or pc == chest:
		pc.removed = true   # the doorway / chest slot stays (a gap) until a new kit is placed
		pc._update_collision()
		pc.queue_redraw()
	else:
		defences.erase(pc)
		furniture.erase(pc)
		room_pieces.erase(pc)
		pc.queue_free()
	var fb_up := "pack_up_stone" if is_stone_piece(pc.kind) else "pack_up"
	if (Sfx.cue(String(LIGHT_ITEM[pc.kind]) + "_pack", fb_up) if LIGHT_ITEM.has(pc.kind) else Sfx.play(fb_up)) < 0:
		Sfx.play("ui_click")
	if pc.kind == "haven_beacon":
		BaseBuild.refresh_beacons(self)
	return ""

func _piece_near(p: Node2D) -> RaidPiece:
	var best: RaidPiece = null
	var bd := 32.0   # px
	for pc in all_pieces():
		if pc == null or not is_instance_valid(pc) or pc.removed:
			continue
		var d := _dist_to(p, pc.rect())
		if d <= bd and absf(pc.rect().get_center().y - p.global_position.y) < 48.0:
			bd = d
			best = pc
	return best

func interact(p: Player) -> String:
	var pc := _piece_near(p)
	if pc == null:
		return ""
	var cost := pc.repair_cost()
	if not cost.is_empty():
		for k: String in cost.keys():
			if int(p.inventory.get(k, 0)) < int(cost[k]):
				main.spawn_float("Repair: %d %s" % [int(cost[k]), k], Color(0.8, 0.8, 0.85), p.global_position + Vector2(0, -34))
				return "need"
		repair_target = pc
		repair_t = pc.repair_time()
		return "repairing"
	if pc.is_door():
		pc.toggle_door()
		return "door"
	if pc.kind == "latch":
		pc.is_open = not pc.is_open
		pc.queue_redraw()
		Wiring.pulse(self, pc)
		Sfx.play("ui_click")
		return "latch"
	if Wiring.is_hatch(pc.kind):
		pc.is_open = not pc.is_open
		pc._update_collision()
		pc.queue_redraw()
		Sfx.play("ui_click")
		return "hatch"
	if pc.kind == "tock_relay":
		pc.timer_on = not pc.timer_on
		pc.pulse_t = 0.0
		pc.queue_redraw()
		Sfx.play("ui_click")
		return "timer"
	if pc.kind == "crafting_bench":
		if state == "active":
			main.spawn_float("Not during a raid", Color(0.8, 0.8, 0.85), p.global_position + Vector2(0, -34))
			return "raid"
		if main.bench_ui:
			main.bench_ui.open_bench()
		if main.has_method("inspect_room"):
			main.inspect_room()   # the bench also inspects the room it stands in (Chaz)
		return "bench"
	if pc.kind == "tinker_anvil":   # tier-2 gear (Gear, station "anvil")
		if state == "active":
			main.spawn_float("Not during a raid", Color(0.8, 0.8, 0.85), p.global_position + Vector2(0, -34))
			return "raid"
		if main.get("anvil_ui"):
			main.anvil_ui.open_anvil()
		return "anvil"
	if pc.kind == "emberkiln":
		if state == "active":
			main.spawn_float("Not during a raid", Color(0.8, 0.8, 0.85), p.global_position + Vector2(0, -34))
			return "raid"
		if main.get("kiln_ui"):
			main.kiln_ui.open_kiln()
		return "kiln"
	if pc.kind == "wortalembic":
		if state == "active":
			main.spawn_float("Not during a raid", Color(0.8, 0.8, 0.85), p.global_position + Vector2(0, -34))
			return "raid"
		if main.get("alembic_ui"):
			main.alembic_ui.open_alembic()
		return "alembic"
	if pc.kind == "ashhearth":
		if state == "active":
			main.spawn_float("Not during a raid", Color(0.8, 0.8, 0.85), p.global_position + Vector2(0, -34))
			return "raid"
		if main.get("hearth_ui"):
			main.hearth_ui.open_hearth()
		return "hearth"
	if pc.kind == "bed" or FurnitureSets.is_bed(pc.kind):
		p.spawn_point = pc.rect().get_center() - Vector2(0, 8)
		main.spawn_float("Spawn set", Color("#f6d8a2"), p.global_position + Vector2(0, -34))
		return "bed"
	if pc.kind == "haven_beacon":
		p.spawn_point = pc.rect().get_center() - Vector2(0, 8)
		main.spawn_float("Haven set", Color("#f6d8a2"), p.global_position + Vector2(0, -34))
		return "beacon"
	if pc.kind == "chest":
		if main.get("chest_ui"):
			main.chest_ui.open_chest(pc)
		return "chest"
	return ""

func _tick_repair(delta: float) -> void:
	if repair_target == null:
		return
	var p: Player = main.player
	if not is_instance_valid(repair_target) or _dist_to(p, repair_target.rect()) > 40.0:
		repair_target = null
		return
	repair_t -= delta
	if repair_t <= 0.0:
		var cost := repair_target.repair_cost()
		for k: String in cost.keys():
			p.inventory[k] = int(p.inventory.get(k, 0)) - int(cost[k])
			if int(p.inventory[k]) <= 0:
				p.inventory.erase(k)
		repair_target.repair()
		repair_target = null

## A quiet HUD line (skipped raid): steady for 3 s, then a linear 1 s fade. Plays no sound.
func quiet_message(text: String) -> void:
	quiet_text = text
	quiet_age = 0.0

func quiet_alpha() -> float:
	if quiet_age < 0.0:
		return 0.0
	if quiet_age <= QUIET_HOLD_S:
		return 1.0
	return clampf(1.0 - (quiet_age - QUIET_HOLD_S) / QUIET_FADE_S, 0.0, 1.0)

func banner(text: String, t: float) -> void:
	banner_text = text
	banner_t = t

# ---------------------------------------------------------------- drawing (no flashes; slow pulses only)
func _draw_fx() -> void:
	for b: Dictionary in bolts:
		fx.draw_line(b.from, b.to, Color("#cfe8ff", clampf(b.t / 0.25, 0.0, 1.0)), 2.0)
		if b.get("tex") != null:   # the Delver's fx_bolt flies from bolt_spawn to the target
			var k := 1.0 - clampf(float(b.t) / 0.25, 0.0, 1.0)
			var from: Vector2 = b.from
			var to: Vector2 = b.to
			fx.draw_set_transform(from.lerp(to, k), (to - from).angle(), Vector2.ONE)
			fx.draw_texture(b.tex, Vector2(-15, -3))
			fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for e: Enemy in raiders:
		var id := e.get_instance_id() if is_instance_valid(e) else -1
		if channel.has(id):
			var t := float(channel[id]) / float(rules.get("loot_channel_s", 2.0))
			var at := e.global_position + Vector2(-10, -e.SIZE.y * 0.5 - 8)
			fx.draw_rect(Rect2(at, Vector2(20, 3)), Color(0, 0, 0, 0.6))
			fx.draw_rect(Rect2(at, Vector2(20 * t, 3)), Color("#e8c070"))
	var gh := ghost_for(main.player)
	if not gh.is_empty():
		var sz := RaidPiece.size_for(String(gh.kind))
		var gc: Vector2i = gh.cell
		var rr := Rect2(Vector2(gc.x, gc.y + 1 - sz.y) * World.TILE, Vector2(sz) * World.TILE)
		if not (gh.art as Array).is_empty():
			fx.draw_texture_rect_region(gh.art[0], rr, gh.art[1])
		else:
			fx.draw_rect(rr, Color(0.6, 1.0, 0.7, 0.35) if gh.ok else Color(1.0, 0.45, 0.4, 0.35))
	if repair_target and is_instance_valid(repair_target):
		var r := repair_target.rect()
		var tt := 1.0 - repair_t / maxf(repair_target.repair_time(), 0.01)
		fx.draw_rect(Rect2(r.position + Vector2(0, -8), Vector2(r.size.x * tt, 2)), Color("#9fe0a0"))

## The incoming-side arrow beside the raid timer: from T-30 through the active wave. Steady, never animated.
func arrow_visible() -> bool:
	return (state == "omen" and planned and next_raid_in_s <= ARROW_LEAD_S) or state in ["warning", "active"]

func _draw_side_arrow(c: Vector2, side: String) -> void:
	var d := -1.0 if side == "west" else 1.0
	var col := Color(1.0, 0.85, 0.55, 0.95)
	hud.draw_rect(Rect2(c + Vector2(-5, -1.5), Vector2(10, 3)), col)
	hud.draw_colored_polygon(PackedVector2Array([c + Vector2(9 * d, 0), c + Vector2(3 * d, -5), c + Vector2(3 * d, 5)]), col)

## Raidbell (gear): a steady bell beside the raid pip from `raidbell_s` (20 s) before the raid; never flashes or rings.
func raidbell_on() -> bool:
	var pl: Player = main.player if main else null
	if pl == null or state not in ["omen", "warning"]:
		return false
	var lead := float(pl.g("raidbell_s"))
	return lead > 0.0 and next_raid_in_s <= lead

func _draw_bell(c: Vector2) -> void:
	var col := Color("#c9a66b")
	hud.draw_circle(c + Vector2(0, -6), 1.5, col)
	hud.draw_colored_polygon(PackedVector2Array([c + Vector2(-3, -5), c + Vector2(3, -5), c + Vector2(5, 3), c + Vector2(-5, 3)]), col)
	hud.draw_rect(Rect2(c + Vector2(-6, 3), Vector2(12, 2)), col)
	hud.draw_circle(c + Vector2(0, 6), 1.5, col.darkened(0.3))

func _draw_ui() -> void:
	var f := ThemeDB.fallback_font
	if state in ["omen", "warning", "active"]:
		# small house pip (top right, under the inventory): pulses at 0.5 Hz in warning, steady otherwise
		var a := 0.85   # steady: no pulse or flash, Reduce motion on or off
		var at := Vector2(hud.size.x - 24, 96)
		var col := Color(1.0, 0.85, 0.55, a)
		hud.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -7), at + Vector2(8, 0), at + Vector2(-8, 0)]), col)
		hud.draw_rect(Rect2(at + Vector2(-6, 0), Vector2(12, 8)), col)
		var label := "raid %ds" % int(ceil(next_raid_in_s)) if state != "active" else "raid %ds" % int(ceil(wave_t))
		hud.draw_string(f, at + Vector2(-60, 6), label, HORIZONTAL_ALIGNMENT_RIGHT, 48, 8, Color(1, 0.92, 0.8))
		if arrow_visible():
			_draw_side_arrow(at + Vector2(-70, 2), upcoming_side())
		if raidbell_on():
			_draw_bell(at + Vector2(-88, 1))
	var pl: Player = main.player
	if pl and on_lot(World.to_cell(pl.global_position)):
		var kits := kits_in_pack(pl.inventory)
		if not kits.is_empty():
			var sk := selected_kit if selected_kit in kits else String(kits[0])
			hud.draw_string(f, Vector2(8, hud.size.y - 50), "G place %s x%d  ·  H cycle" % [sk.capitalize(), int(pl.inventory[sk])], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 0.92, 0.8, 0.9))
	if hold_t > 0.1 and not hold_done and hold_piece:
		# pack-up progress: a plain filling bar (no pulsing)
		var need := float(GameData.slice.get("pack_up", {}).get("channel_s", 0.8))
		var cp := hud.size * 0.5 + Vector2(-20, 26)
		hud.draw_rect(Rect2(cp, Vector2(40, 4)), Color(0, 0, 0, 0.6))
		hud.draw_rect(Rect2(cp, Vector2(40 * clampf(hold_t / need, 0, 1), 4)), Color("#9fe0a0"))
		hud.draw_string(f, cp + Vector2(-20, -3), "pack up", HORIZONTAL_ALIGNMENT_CENTER, 80, 8, Color(0.9, 1, 0.9))
	var qa := quiet_alpha()
	if qa > 0.0:
		hud.draw_string(f, Vector2(0, 78), quiet_text, HORIZONTAL_ALIGNMENT_CENTER, hud.size.x, 10, Color(0.92, 0.88, 0.8, 0.9 * qa))
	if banner_t > 0.0:
		var ba := clampf(banner_t / 0.5, 0.0, 1.0)
		hud.draw_rect(Rect2(0, 64, hud.size.x, 22), Color(0.08, 0.06, 0.08, 0.55 * ba))
		hud.draw_string(f, Vector2(0, 80), banner_text, HORIZONTAL_ALIGNMENT_CENTER, hud.size.x, 14, Color(1, 0.9, 0.72, ba))
