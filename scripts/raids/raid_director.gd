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
const RESOURCE_ITEMS := ["wood", "stone", "cutstone", "dirt", "ember_ore", "ash_coin", "ash_soil", "ice"]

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
var anim_t := 0.0
var ui: CanvasLayer
var hud: Control
var fx: Node2D
var enabled := true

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
	return mini(int(floor(wall_tiles * float(ag.get("max_wall_tiles_broken_ratio", 0.25)))), int(ag.get("max_wall_tiles_broken_abs", 6)))

## Stone doors/walls by character difficulty (§3): HP floor and damage scale.
static func stone_rule(diff: String, what: String) -> Dictionary:
	var r: String = String(_rules().get("difficulty", {}).get(diff, {}).get(what, "damage_only"))
	if r == "break":
		return {"floor": false, "mult": 1.0}
	if r.begins_with("break_at_"):
		return {"floor": false, "mult": float(r.trim_prefix("break_at_").trim_suffix("x_damage"))}
	return {"floor": true, "mult": 1.0}

static func tier_loot_mult(tier: int) -> float:
	return [1.0, 1.25, 1.5][clampi(tier, 0, 2)]

# ---------------------------------------------------------------- setup / save
func setup(p_main: Node, p_world: World, p_house: Dictionary, p_difficulty: String) -> void:
	main = p_main
	world = p_world
	house = p_house
	difficulty = p_difficulty
	rules = _rules()
	enabled = world.gen.settings.raids_enabled()
	var saved: Dictionary = world.raid_state
	# pieces: door in the doorway, chest on its marker (house core)
	var dk := String(saved.get("door_kind", "plank_door"))
	door = _add_piece(dk, Vector2i(house.door))
	chest = _add_piece("chest", Vector2i(house.chest.x, house.chest.y - 1))
	for pd: Dictionary in saved.get("pieces", []):
		var k := String(pd.get("kind", ""))
		var c: Array = pd.get("cell", [0, 0])
		var pc: RaidPiece
		if k == dk:
			pc = door
		elif k == "chest":
			pc = chest
		elif k in DEF_KINDS:
			pc = _add_piece(k, Vector2i(int(c[0]), int(c[1])))
			defences.append(pc)
		else:
			continue
		pc.hp = float(pd.get("hp", pc.max_hp))
		pc.is_open = bool(pd.get("open", false)) if pc.is_door() else pc.is_open
		if pc == chest:
			chest.items = (pd.get("items", {}) as Dictionary).duplicate()
			chest.chest_open = bool(pd.get("open", false))
		pc._update_collision()
	_apply_stone_rules(door)
	next_raid_in_s = float(saved.get("next_raid_in_s", interval_s(world.gen.settings.tier, world.gen.settings.raid_frequency, difficulty)))
	house_age_s = float(saved.get("house_age_s", 0.0))
	grace_t = float(saved.get("grace_t", 0.0))
	last_result = saved.get("last_result", null)
	rebuild_crate_pending = bool(saved.get("rebuild_crate_pending", false))
	var s := String(saved.get("state", "idle"))
	state = "idle" if s in ["warning", "active", "ending"] else s   # a raid in flight on save restarts its warning
	if state == "idle" and s in ["warning", "active"]:
		next_raid_in_s = 10.0
	if not enabled:
		next_raid_in_s = -1.0
	ui = CanvasLayer.new()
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

func _add_piece(kind: String, cell: Vector2i) -> RaidPiece:
	var pc := RaidPiece.new().setup(kind, cell)
	main.add_child(pc)
	return pc

func _apply_stone_rules(pc: RaidPiece) -> void:
	if pc.kind == "stone_door" and bool(stone_rule(difficulty, "stone_door").floor):
		pc.floor_hp = pc.damaged_at   # can dent, cannot break
	else:
		pc.floor_hp = 0.0

func to_dict() -> Dictionary:
	var pieces: Array = [door.to_dict(), chest.to_dict()]
	for d: RaidPiece in defences:
		pieces.append(d.to_dict())
	return {
		"enabled": enabled, "next_raid_in_s": next_raid_in_s, "state": state, "warning_t": maxf(next_raid_in_s, 0.0) if state == "warning" else 0.0,
		"wave_t": wave_t, "last_result": last_result, "rebuild_crate_pending": rebuild_crate_pending,
		"house_age_s": house_age_s, "grace_t": grace_t, "door_kind": door.kind, "pieces": pieces,
	}

func cleanup() -> void:
	for pc in [door, chest] + defences:
		if pc and is_instance_valid(pc):
			pc.queue_free()
	if fx and is_instance_valid(fx):
		fx.queue_free()
	for r in raiders:
		if is_instance_valid(r):
			r.queue_free()

# ---------------------------------------------------------------- lot geometry
func lot_x0() -> int:
	return int(house.x0) - 8

func lot_x1() -> int:
	return int(house.x0) + int(house.w) - 1 + 8

func on_lot(cell: Vector2i) -> bool:
	return cell.x >= lot_x0() and cell.x <= lot_x1()

func lot_center_px() -> Vector2:
	return World.cell_center(Vector2i(int(house.center_x), int(house.floor) - 1))

func house_wall_tiles() -> int:
	return 2 * (int(house.h) - 1) - 2 + int(house.w)   # two side walls (minus the doorway) + roof

# ---------------------------------------------------------------- scheduler
func eligible() -> bool:
	if not enabled or not world.gen.settings.raids_enabled():
		return false
	if main.arena and main.arena.sealed:
		return false   # never during the Embercantor fight (BOSS_01)
	if house_age_s < float(rules.get("interval_seconds", {}).get("grace_first_house_s", 600)):
		return false
	if grace_t > 0.0:
		return false
	return true   # no day/night clock yet: every hour counts as night (HOUSE_RAIDS §2.2)

func _physics_process(delta: float) -> void:
	anim_t += delta
	banner_t = maxf(banner_t - delta, 0.0)
	house_age_s += delta
	_tick_repair(delta)
	_handle_input()
	match state:
		"idle", "omen":
			if main.arena and main.arena.sealed:
				pass   # paused in the nave fight
			elif enabled:
				grace_t = maxf(grace_t - delta, 0.0)
				if eligible():
					next_raid_in_s -= delta
					if next_raid_in_s <= 60.0 and state == "idle":
						state = "omen"
					if next_raid_in_s <= 10.0:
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
	state = "warning"
	next_raid_in_s = minf(next_raid_in_s, 10.0)
	banner("RAID ON YOUR HOUSE", 10.0)
	Sfx.play("raid_warning_horn")
	Sfx.play("raid_warning_banner")
	Sfx.play("raid_approach")
	_spawn_raiders()
	if trader:
		trader.call("raid_call", Vector2((door.cell.x - 1) * World.TILE, door.position.y))

func _spawn_raiders() -> void:
	raiders.clear()
	channel.clear()
	walls_broken = 0
	var side := 1 if door.cell.x >= int(house.center_x) else -1   # door faces east -> raiders come from the east
	var comp := composition(world.gen.settings.tier, difficulty)
	var base := lot_x1() if side > 0 else lot_x0()
	for i in comp.size():
		var x := clampi(base + side * (20 + (i * 2) % 9), 4, world.gen.width - 5)
		var e: Enemy = main.spawn_enemy_at(x, comp[i])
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
	raid_started.emit()

func end_raid(won: bool) -> void:
	state = "ending"
	end_t = 3.0
	for d: RaidPiece in defences:
		d.raid_active = false
		d.spike_t = -1.0
	last_result = "held" if won else "looted"
	var tier := world.gen.settings.tier
	if won:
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
	if trader:
		trader.call("raid_over", trader_home)
	raid_ended.emit(won)

## Loss: only the house-core chest, capped; stolen goods drop as a scatter pile 4 tiles east of the lot,
## plus the rebuild crate (16 wood + 4 stone). Pack, deck, cards and the bed are never touched.
func apply_loss() -> Dictionary:
	var res := loot_chest(chest.items)
	for k: String in res.taken.keys():
		chest.items[k] = int(chest.items[k]) - int(res.taken[k])
	chest.chest_open = true
	chest.queue_redraw()
	var sx := lot_x1() + 4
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
	for e: Enemy in raiders:
		var id := e.get_instance_id()
		var at_chest := e.raid_target == chest and _dist_to(e, chest.rect()) <= World.TILE * 1.0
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

# ---------------------------------------------------------------- raider brain (called from Enemy._chase)
func _dist_to(e: Node2D, r: Rect2) -> float:
	var x := e.global_position.x
	return maxf(maxf(r.position.x - x, x - r.end.x), 0.0)

## The first blocking piece between the raider and the chest (closed door, barricade, totem), else the chest.
func target_for(e: Enemy) -> RaidPiece:
	var ex := e.global_position.x
	var cx := chest.rect().get_center().x
	var best: RaidPiece = null
	var bd := INF
	for pc: RaidPiece in [door] + defences:
		if not pc.blocks():
			continue
		var px := pc.rect().get_center().x
		if (px - ex) * (cx - ex) < 0.0 or absf(px - ex) > absf(cx - ex):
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
		e.raid_target = door
		var dx := door.rect().get_center().x - e.global_position.x
		if absf(dx) > World.TILE * 6:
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
		if gap <= World.TILE * 1.0:
			e.facing = dir
			e.velocity.x = move_toward(e.velocity.x, 0.0, 900.0 * delta)   # channel (2 s)
		else:
			e.walk(dir, delta)
		return true
	var ranged := e.kind == "pitchurn"
	if (gap <= reach * 0.6 + 2.0 or (ranged and gap <= 8 * World.TILE)) and e.state_t > 0.35:
		e.facing = dir
		e.start_attack(e._pick_attack())
		return true
	e.walk(dir, delta)
	return true

# ---------------------------------------------------------------- trader assist (§9)
func _find_trader() -> void:
	trader = null
	var best := 80.0 * World.TILE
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
	trader_bolt_t -= delta
	var near: Enemy = null
	var bd := float(rules.get("trader_assist", {}).get("range_tiles", 8)) * 0.0 + 8.0 * World.TILE
	for e: Enemy in raiders:
		var d := e.global_position.distance_to(trader.global_position)
		if d <= bd:
			bd = d
			near = e
	if near:
		trader.set("facing", 1 if near.global_position.x > trader.global_position.x else -1)
		if trader_bolt_t <= 0.0:
			trader_bolt_t = float(rules.get("trader_assist", {}).get("bolt_interval_s", 4.0))
			near.take_hit(float(rules.get("trader_assist", {}).get("bolt_damage", 6)), Vector2.ZERO, {})
			bolts.append({"from": trader.global_position + Vector2(0, -30), "to": near.global_position, "t": 0.25})

# ---------------------------------------------------------------- player: place / repair / door / chest
func can_place(kind: String, cell: Vector2i) -> String:
	if state == "active":
		return "Not during a raid"
	if not on_lot(cell):
		return "Only on your house lot"
	var d := RaidPiece.def_for(kind)
	var count := 0
	for pc: RaidPiece in defences:
		if pc.kind == kind:
			count += 1
	if count >= int(d.get("max_per_lot", 4)):
		return "Max %d" % int(d.get("max_per_lot", 4))
	var h := int((d.get("size_tiles", [1, 1]) as Array)[1])
	if not world.is_solid_at(World.cell_center(cell + Vector2i(0, 1))):
		return "Needs a floor"
	for dy in h:
		var c := cell - Vector2i(0, dy)
		if world.is_solid_at(World.cell_center(c)):
			return "Blocked"
		if c == Vector2i(house.bed) or c == Vector2i(house.bed) + Vector2i(1, 0) or c.x == door.cell.x and kind != "barricade" and c.y >= door.cell.y - 1 and c.y <= door.cell.y:
			return "Keep the bed and door clear"
	for pc: RaidPiece in [door, chest] + defences:
		if pc.rect().grow(-1).intersects(Rect2(World.cell_center(cell) - Vector2(World.TILE, World.TILE) * 0.5, Vector2(World.TILE, World.TILE))):
			return "Occupied"
	return ""

func place_defence(kind: String, cell: Vector2i, inv: Dictionary, pay := true) -> String:
	var why := can_place(kind, cell)
	if why != "":
		return why
	var cost: Dictionary = RaidPiece.def_for(kind).get("craft", {})
	if pay:
		for k: String in cost.keys():
			if int(inv.get(k, 0)) < int(cost[k]):
				return "Need %d %s" % [int(cost[k]), k]
		for k: String in cost.keys():
			inv[k] = int(inv[k]) - int(cost[k])
	var pc := _add_piece(kind, cell)
	defences.append(pc)
	pc._sfx("arm")
	return ""

func _handle_input() -> void:
	var p: Player = main.player
	if p == null or p.state == Player.S.DEAD:
		return
	if Input.is_action_just_pressed("defence_cycle"):
		selected_def = (selected_def + 1) % DEF_KINDS.size()
		main.spawn_float(String(RaidPiece.def_for(DEF_KINDS[selected_def]).get("name", "")), Color("#ffe0a8"), p.global_position + Vector2(0, -34))
	if Input.is_action_just_pressed("defence_place"):
		var c := World.to_cell(p.global_position + Vector2(p.facing * World.TILE * 1.2, Player.SIZE.y * 0.5 - 2))
		var why := place_defence(DEF_KINDS[selected_def], c, p.inventory)
		main.spawn_float(why if why != "" else "Placed", Color("#ffe0a8") if why == "" else Color(0.8, 0.8, 0.85), p.global_position + Vector2(0, -34))
	if Input.is_action_just_pressed("interact"):
		interact(p)

func _piece_near(p: Player) -> RaidPiece:
	var best: RaidPiece = null
	var bd := World.TILE * 2.0
	for pc: RaidPiece in [door, chest] + defences:
		var d := _dist_to(p, pc.rect())
		if d <= bd and absf(pc.rect().get_center().y - p.global_position.y) < World.TILE * 3:
			bd = d
			best = pc
	return best

## E near a piece: repair it (1.2 s / 2.0 s channel, mats from the pack), else open/close a door,
## else stash / take resources at the chest.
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
	if pc == chest:
		var moved := 0
		for k in RESOURCE_ITEMS:
			var n := int(p.inventory.get(k, 0))
			if n > 0:
				chest.items[k] = int(chest.items.get(k, 0)) + n
				p.inventory.erase(k)
				moved += n
		if moved == 0:
			for k: String in chest.items.keys():
				p.add_item(k, int(chest.items[k]))
			chest.items.clear()
		chest.chest_open = false
		chest.queue_redraw()
		main.spawn_float("Stashed %d" % moved if moved > 0 else "Took all", Color("#ffe0a8"), p.global_position + Vector2(0, -34))
		return "chest"
	return ""

func _tick_repair(delta: float) -> void:
	if repair_target == null:
		return
	var p: Player = main.player
	if not is_instance_valid(repair_target) or _dist_to(p, repair_target.rect()) > World.TILE * 2.5:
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

func banner(text: String, t: float) -> void:
	banner_text = text
	banner_t = t

# ---------------------------------------------------------------- drawing (no flashes; slow pulses only)
func _draw_fx() -> void:
	for b: Dictionary in bolts:
		fx.draw_line(b.from, b.to, Color("#cfe8ff", clampf(b.t / 0.25, 0.0, 1.0)), 2.0)
	for e: Enemy in raiders:
		var id := e.get_instance_id() if is_instance_valid(e) else -1
		if channel.has(id):
			var t := float(channel[id]) / float(rules.get("loot_channel_s", 2.0))
			var at := e.global_position + Vector2(-10, -e.SIZE.y * 0.5 - 8)
			fx.draw_rect(Rect2(at, Vector2(20, 3)), Color(0, 0, 0, 0.6))
			fx.draw_rect(Rect2(at, Vector2(20 * t, 3)), Color("#e8c070"))
	if repair_target and is_instance_valid(repair_target):
		var r := repair_target.rect()
		var tt := 1.0 - repair_t / maxf(repair_target.repair_time(), 0.01)
		fx.draw_rect(Rect2(r.position + Vector2(0, -8), Vector2(r.size.x * tt, 2)), Color("#9fe0a0"))

func _draw_ui() -> void:
	var f := ThemeDB.fallback_font
	if state in ["omen", "warning", "active"]:
		# small house pip (top right, under the inventory): pulses at 0.5 Hz in warning, steady otherwise
		var a := 0.85
		if state == "warning" and not Settings.reduce_motion:
			a = 0.65 + 0.2 * sin(anim_t * TAU * 0.5)
		var at := Vector2(hud.size.x - 24, 96)
		var col := Color(1.0, 0.85, 0.55, a)
		hud.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -7), at + Vector2(8, 0), at + Vector2(-8, 0)]), col)
		hud.draw_rect(Rect2(at + Vector2(-6, 0), Vector2(12, 8)), col)
		var label := "raid %ds" % int(ceil(next_raid_in_s)) if state != "active" else "raid %ds" % int(ceil(wave_t))
		hud.draw_string(f, at + Vector2(-60, 6), label, HORIZONTAL_ALIGNMENT_RIGHT, 48, 8, Color(1, 0.92, 0.8))
	if banner_t > 0.0:
		var ba := clampf(banner_t / 0.5, 0.0, 1.0)
		hud.draw_rect(Rect2(0, 64, hud.size.x, 22), Color(0.08, 0.06, 0.08, 0.55 * ba))
		hud.draw_string(f, Vector2(0, 80), banner_text, HORIZONTAL_ALIGNMENT_CENTER, hud.size.x, 14, Color(1, 0.9, 0.72, ba))
