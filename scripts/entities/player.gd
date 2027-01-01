## The player character: platforming feel, 3-hit string + heavy, dodge/parry, spells, mining/building.
## Inputs go through _pressed()/_held() so tests and the shot director can inject them.
class_name Player
extends CharacterBody2D

signal feedback(text: String, color: Color, at: Vector2)
signal hp_changed(hp: float, max_hp: float)
signal died

enum S { FREE, ATTACK, DODGE, DODGE_RECOVER, PARRY, PARRY_WHIFF, CAST, HURT, DEAD }

const SIZE := Vector2(10, 26)
# --- movement feel (GDD: Movement and platforming) ---
const RUN_SPEED := 150.0
const ACCEL_GROUND := 1500.0
const ACCEL_AIR := 950.0
const FRICTION := 1800.0
const GRAVITY := 950.0
const FAST_FALL_MULT := 1.7
const MAX_FALL := 430.0
const JUMP_VELOCITY := -360.0      # 32 px port: apex ~68 px so a full jump clears 2 tiles (was -335, apex 59)
const JUMP_CUT := 0.45           # variable jump: release early -> short hop
const COYOTE_TIME := 6.0 / 60.0   # 6 frames (Chaz)
const JUMP_BUFFER := 6.0 / 60.0   # 6 frames (Chaz)
# --- defense ---
const DODGE_TIME := 0.22
const DODGE_SPEED := 270.0
const DODGE_IFRAMES := 0.20      # generous
const DODGE_DEAD_TIME := 0.16    # short recovery so dodge isn't a free panic button
const PARRY_WHIFF_TIME := 0.38   # mistimed parry = long stagger
const MERCY_TIME := 0.5
const MINE_REACH := 2.25         # tiles (mouse aim): 72 px, same reach as the 16 px build
# --- light string: [damage, startup, active, recovery, reach, knockback, poise] ---
const STRING := [
	[6.0, 0.05, 0.08, 0.16, 20.0, 60.0, 4.0],
	[7.0, 0.05, 0.08, 0.18, 20.0, 70.0, 4.0],
	[12.0, 0.08, 0.10, 0.30, 24.0, 170.0, 10.0],
]
const HEAVY := [16.0, 0.20, 0.10, 0.34, 26.0, 210.0, 18.0]

var world: World
var deck := Deck.new()
var inventory: Dictionary = {}
var selected_item := "dirt"
var companion_id := ""
var mounted_id := ""
var companion: Node2D = null   # cosmetic follower, or null
var fishing := false
var fish_t := 0.0
var fish_wait := 0.0
var fish_cell := Vector2i(-1, -1)
var fish_used_bait := false
## Terraria-style pack (Pack): the slot layout of `inventory`, the selected hotbar slot, the stack held in the
## inventory cursor (still counted in `inventory`) and the trash slot (no longer counted).
var slots: Array = []
var hot_sel := 0
var cursor := {}
var trash := {}
var spawn_point := Vector2.ZERO
var line_anchor := Vector2i(-1, -1)   # multi-place first cell (BaseBuild)
var parry_mult := 1.0   # from character difficulty only (never world tier)
var run_speed := RUN_SPEED
var dodge_dead_time := DODGE_DEAD_TIME
var spell_mult := 1.0
var incoming_mult := 1.0
var mercy_time := MERCY_TIME
var character: CharacterData
var doll: Node2D
var well_fed := {}   # {id, t, dur, fx}: cooked food, separate from status draughts
var farm_note := ""

var state: S = S.FREE
var facing := 1
var max_hp := 100.0
var hp := 100.0
var last_resolve_frame := -100000
var last_resolve_id := ""
var ignite_stacks := 0     # Embercantor furnace cone / exhale (2 HP/s per stack, 4 s, max 3)
var ignite_t := 0.0
var coyote := 0.0
var leaf_drop_t := 0.0
const LEAF_DROP_S := 0.25
var jump_buffer := 0.0
var jumping := false
var state_t := 0.0
var iframes := 0.0
var parry_timer := 0.0
var mercy := 0.0
var hitstop := 0.0
var hitstop_frame := -1   # physics frame the current hit-stop was applied on
## Hit-stop by weight, in 60 Hz frames: light 1 / light 2 = 3 f (50 ms), finisher = 5 f (83 ms), heavy = 6 f (100 ms).
const HITSTOP_LIGHT := 3.0 / 60.0
const HITSTOP_FINISHER := 5.0 / 60.0
const HITSTOP_HEAVY := 6.0 / 60.0
const HITSTOP_SPELL := 3.0 / 60.0
const HITSTOP_SPELL_HEAVY := 5.0 / 60.0
## Input buffer: a light press is remembered for 6 f (100 ms).
const LIGHT_BUFFER := 6.0 / 60.0
var queued_light_t := 0.0
var _swing_whooshed := false
var attack_index := 0
var attack_is_heavy := false
var attack_hit_ids: Dictionary = {}
var queued_light := false:
	set(v):
		queued_light = v
		if v:
			queued_light_t = LIGHT_BUFFER
var cast_slot := -1
var cast_id := ""
var cast_cue_pressed := false
var cast_cue_hit := false
var mine_cell := Vector2i(-1, -1)
var mine_t := 0.0
var _pick_note_cell := Vector2i(-999, -999)   # debounce the steady "Needs a stronger pick." note (once per target per hold)
var use_mouse_aim := false
var last_result := ""
var stats := {"parries": 0, "dodges": 0, "jumps": 0, "hits_taken": 0, "casts": 0, "cues": 0, "blocks_mined": 0, "blocks_placed": 0}

# --- gear (data/gear.json via Gear): summed effects of what is worn; recomputed on every equip change ---
var gfx := {}
const FALL_SAFE_TILES := 12        # bare feet: falls up to 12 tiles are free; beyond, 4 HP a tile (never lethal)
const FALL_DMG_PER_TILE := 4.0
const AIR_JUMP_HEIGHT := 0.7       # Updraft Charm: second jump reaches 70 % of a full jump
const GLIDE_FALL := MAX_FALL / 3.0 # Glasswing Cloak: fall speed capped at 1/3 while Jump is held
const GRAPPLE_SPEED := 220.0       # Grapple Vine: moderate pull (px/s), straight line, normal camera follow
const CLING_SLIDE := 60.0          # Frostgrip Spikes: slide speed once the 1.5 s cling runs out
var air_jumps := 0
var gloam_amt := 0.0
const GLOAM_FADE := 2.5
var fall_peak_y := 0.0
var _prev_pos := Vector2.ZERO
var last_fall_tiles := 0.0         # tests: the last landing's fall height (tiles)
var gliding := false
var cling_t := 0.0
var clinging := false
var dash_cd := 0.0
var dashing := false
var grapple_on := false
var grapple_anchor := Vector2.ZERO
var grapple_cell := Vector2i(-1, -1)
var grapple_t := 0.0
var _grapple_stuck := 0
var harvest_rng := RandomNumberGenerator.new()
var bonus_drops := 0
var puffs: Array = []              # [{"at": global Vector2, "t": seconds left}] small steady dust puffs (no screen FX)
var _lamp: PointLight2D

## Re-read the worn gear: effects, lamp, hand size, Charge gain and the paper-doll overlays.
func gear_changed() -> void:
	gfx = Gear.fx(character) if character else {}
	Farming.apply_well_fed_fx(self)
	if _lamp:
		_lamp.enabled = gfx.has("lamp_tiles")
		_lamp.texture_scale = float(gfx.get("lamp_tiles", 5.0)) * World.TILE / 64.0   # 128 px disc: radius = 64 x scale
	if deck:
		deck.gain_mult = 1.0 + float(gfx.get("charge_gain", 0.0))
		deck.set_hand_size(int(GameData.rule("hand_size", 5)) + int(gfx.get("hand_size", 0)))
	if doll and doll.has_method("set_gear"):
		doll.set_gear(Gear.overlays(character))
	if not gfx.has("grapple_tiles"):
		grapple_on = false

func g(key: String, fallback := 0.0) -> float:
	return float(gfx.get(key, fallback))

func has_fx(key: String) -> bool:
	return gfx.has(key) and (typeof(gfx[key]) != TYPE_BOOL or bool(gfx[key]))

## Mining / placing reach in tiles (Deepreach Gloves +2).
## Best pickaxe in the pack (0 = bare hands). The mine button uses this automatically.
func pick_power() -> int:
	return MinePicks.best_power(inventory)

var _locked_touch_t := -100.0
var _blocked_fx_t := -100.0
var _blocked_fx_cell := Vector2i(-999, -999)

func _blocked_mine(c: Vector2i, info: Dictionary, force: bool) -> void:
	mine_t = 0.0
	var gap := _dig_clock - _blocked_fx_t
	if c == _blocked_fx_cell and gap < (0.12 if force else 0.65):
		return
	_blocked_fx_t = _dig_clock
	_blocked_fx_cell = c
	if String(info.get("state", "")) == "tier_locked":
		_note_need(c)
	Sfx.cue("pick_clink", "parry_fail")
	if is_inside_tree():
		var at := World.cell_center(c)
		at += (global_position - at).limit_length(12.0)
		preload("res://scripts/systems/contact_fx.gd").of(world).burst("clink", world.to_global(at))

func _note_need(c: Vector2i) -> void:
	# The locked cursor itself shows the exact requirement; a second centred HUD note would cover it.
	if c == _pick_note_cell:
		return
	_pick_note_cell = c

func mine_reach() -> float:
	return MINE_REACH + g("reach_tiles")

func _puff(at: Vector2) -> void:
	puffs.append({"at": at, "t": 0.25})

var _inject_press: Dictionary = {}
var _inject_hold: Dictionary = {}
var _light: PointLight2D

func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | TilesetBuilder.LEAF_TOP_LAYER   # world + one-way leaf tops
	floor_snap_length = 4.0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = SIZE
	shape.shape = rect
	add_child(shape)
	_light = PointLight2D.new()
	_light.height = RenderFX.POINT_LIGHT_HEIGHT   # lights normal-mapped art from above, not edge-on
	_light.texture = FX.radial_texture(128)
	_light.texture_scale = 2.2
	_light.energy = 1.1
	_light.position = Vector2(0, -12)
	_light.color = Color(1.0, 0.82, 0.62)
	add_child(_light)
	_lamp = PointLight2D.new()   # Miner's Lamp Cap: a steady 5-tile light (no flicker, no tween)
	_lamp.name = "LampCap"
	_lamp.height = RenderFX.POINT_LIGHT_HEIGHT
	_lamp.texture = FX.radial_texture(128)
	_lamp.texture_scale = 2.5
	_lamp.energy = 1.2
	_lamp.position = Vector2(0, -16)
	_lamp.color = Color(1.0, 0.9, 0.72)
	_lamp.enabled = false
	add_child(_lamp)
	z_index = 5

func setup(p_world: World, p_spawn: Vector2, deck_seed: int) -> void:
	world = p_world
	harvest_rng.seed = hash([deck_seed, 7717])   # Keeper's Satchel bonus drops: same seed, same sequence
	spawn_point = p_spawn
	global_position = p_spawn
	velocity = Vector2.ZERO
	if character == null:
		character = CharacterData.from_origin("emberborn")
	if doll == null:
		doll = PaperDoll.new()
		doll.position = Vector2(0, SIZE.y * 0.5)   # foot-plant meets the bottom of the 10x26 hurtbox
		doll.z_index = -1                           # gameplay FX draw on top
		add_child(doll)
	doll.apply(character.appearance)
	# origin leans + character difficulty (player-side only; world tier is separate)
	run_speed = RUN_SPEED * (1.0 + character.mod("run_speed"))
	if character:
		companion_id = String(character.companion_id)
		mounted_id = String(character.mounted_id)
		well_fed = (character.well_fed as Dictionary).duplicate(true) if character.well_fed else {}
	Companions.sync(self)
	dodge_dead_time = maxf(DODGE_DEAD_TIME + character.mod("dodge_recover_delta"), 0.05)
	spell_mult = 1.0 + character.mod("spell_damage")
	var dd := character.difficulty_def()
	incoming_mult = float(dd.get("incoming_damage", 1.0))
	mercy_time = float(dd.get("mercy_time", MERCY_TIME))
	parry_mult = float(dd.get("parry_window_mult", 1.0))
	deck.setup(character.deck, deck_seed)
	combo_el = ""
	combo_t = 0.0
	blink_cd = 0.0
	deck.charge = float(character.difficulty_def().get("charge_start", deck.charge))
	if character:
		max_hp = float(character.max_hp())
	hp = max_hp
	state = S.FREE
	gear_changed()
	_prev_pos = global_position
	fall_peak_y = global_position.y
	hp_changed.emit(hp, max_hp)

# --- input abstraction ------------------------------------------------------
func inject_press(action: String) -> void:
	_inject_press[action] = true

func inject_hold(action: String, on: bool) -> void:
	if on:
		_inject_hold[action] = true
	else:
		_inject_hold.erase(action)

## Step 6: timed buffs from cards (haste / ward / empower / regen), shown as steady icons on the HUD.
var status := StatusSet.new()
# Milestone 1: combo window (SpellCombos) and the Short Blink cooldown
var combo_el := ""
var combo_t := 0.0
var last_combo: Dictionary = {}
var blink_cd := 0.0

## Spell damage multiplier from Empower stacks.
func empower_mult() -> float:
	return 1.0 + StatusSet.EMPOWER_PER * status.stacks("empower")

var input_locked := false   # a shop / bench panel is open: keys and pads go to the panel (tests still inject)

func _pressed(a: String) -> bool:
	return _inject_press.has(a) or (not input_locked and Input.is_action_just_pressed(a))

func _held(a: String) -> bool:
	return _inject_hold.has(a) or (not input_locked and Input.is_action_pressed(a))

func _axis() -> float:
	var v := 0.0 if input_locked else Input.get_axis("move_left", "move_right")
	if _inject_hold.has("move_left"):
		v -= 1.0
	if _inject_hold.has("move_right"):
		v += 1.0
	return clampf(v, -1.0, 1.0)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not Settings.show_touch_controls:
		use_mouse_aim = true
	elif event is InputEventKey or event is InputEventJoypadButton:
		if event.is_action("mine") or event.is_action("place"):
			use_mouse_aim = false

# --- main loop -------------------------------------------------------------
func _physics_process(delta: float) -> void:
	_dig_clock += delta
	if queued_light:
		queued_light_t -= delta
		# light 1 / light 2 keep a press for the whole swing so it still chains in recovery; the 100 ms window
		# applies to the finisher and heavy, whose buffered press fires on the first free frame
		var chain_hold: bool = state == S.ATTACK and not attack_is_heavy and attack_index < STRING.size() - 1
		if queued_light_t <= 0.0 and not chain_hold:
			queued_light = false
	if hitstop > 0.0:   # animation-only hit-stop: the fighter pauses, the camera does not
		if Engine.get_physics_frames() != hitstop_frame:   # a hit-stop applied after this fighter already ran keeps its full length
			hitstop -= delta
			if hitstop < 0.0001:
				hitstop = 0.0
		# keep buffered input through hit-stop so strings don't drop presses
		if state == S.ATTACK and _pressed("light"):
			queued_light = true
		_inject_press.erase("light")
		if doll:
			doll.frozen = hitstop > 0.0
		queue_redraw()
		return
	if doll:
		doll.frozen = false
	deck.update(delta)
	state_t += delta
	if ignite_stacks > 0 and state != S.DEAD:
		ignite_t -= delta
		hp = maxf(hp - 2.0 * ignite_stacks * delta, 1.0)   # burn never lands the killing blow
		hp_changed.emit(hp, max_hp)
		if ignite_t <= 0.0:
			ignite_stacks = 0
	iframes = maxf(iframes - delta, 0.0)
	mercy = maxf(mercy - delta, 0.0)
	if not status.fx.is_empty():
		status.tick(delta)
		Farming.tick_well_fed(self, delta)
		Summons.tick(self, delta)
		if status.has("regen") and state != S.DEAD and hp < max_hp:
			hp = minf(max_hp, hp + StatusSet.REGEN_PER * status.stacks("regen") * delta)
			hp_changed.emit(hp, max_hp)
	tick_liquids(delta)
	var dir := _axis()
	var on_floor := is_on_floor()
	dash_cd = maxf(dash_cd - delta, 0.0)
	blink_cd = maxf(blink_cd - delta, 0.0)
	if combo_t > 0.0:
		combo_t = maxf(combo_t - delta, 0.0)
	for pf: Dictionary in puffs:
		pf.t = float(pf.t) - delta
	puffs = puffs.filter(func(pf): return float(pf.t) > 0.0)
	if grapple_on:
		_tick_grapple(delta)
		_inject_press.clear()
		_update_doll()
		queue_redraw()
		return

	# gravity + fast fall
	var pre_liquid_vy := velocity.y
	if not on_floor:
		var gv := GRAVITY
		if _held("move_down") and velocity.y > -50.0:
			gv *= FAST_FALL_MULT
		if state == S.CAST:
			gv *= 0.45   # brief air stall while casting
		velocity.y = minf(velocity.y + gv * delta, MAX_FALL)
		# Glasswing Cloak: holding Jump while falling glides (fall speed capped at 1/3; no screen effect)
		gliding = has_fx("glide") and velocity.y > 0.0 and _held("jump") and state in [S.FREE, S.ATTACK, S.CAST]
		if gliding:
			velocity.y = minf(velocity.y, GLIDE_FALL)
		# Frostgrip Spikes: pushing into a wall while falling clings for 1.5 s, then slides slowly
		clinging = false
		if g("wall_cling_s") > 0.0 and is_on_wall() and dir != 0.0 and get_wall_normal().x * dir < 0.0 and velocity.y >= 0.0 and state == S.FREE:
			clinging = true
			if cling_t < g("wall_cling_s"):
				cling_t += delta
				velocity.y = 0.0
			else:
				velocity.y = minf(velocity.y, CLING_SLIDE)
		if gliding or clinging:
			fall_peak_y = global_position.y   # a glide or a cling lands softly
	else:
		gliding = false
		clinging = false
		cling_t = 0.0
		air_jumps = int(g("air_jumps"))

	coyote = COYOTE_TIME if on_floor else coyote - delta
	jump_buffer = JUMP_BUFFER if _pressed("jump") else jump_buffer - delta
	if leaf_drop_t > 0.0:
		leaf_drop_t -= delta
		if leaf_drop_t <= 0.0:
			set_collision_mask_value(4, true)   # bit 8: leaf tops solid again
	elif on_floor and _held("move_down") and _pressed("jump") and on_leaf_top():
		leaf_drop_t = LEAF_DROP_S   # down + jump on a canopy top: drop through instead of jumping
		set_collision_mask_value(4, false)
		jump_buffer = 0.0
		coyote = 0.0
	if on_floor and velocity.y >= 0.0:
		jumping = false

	match state:
		S.FREE:
			_move(dir, delta, 1.0)
			_try_jump()
			_handle_actions()
			_handle_building(delta)
		S.ATTACK:
			_move(dir, delta, 0.25)
			_try_jump()
			_update_attack()
		S.DODGE:
			velocity.x = facing * (dash_speed() if dashing else DODGE_SPEED)
			if state_t >= DODGE_TIME:
				_set_state(S.DODGE_RECOVER)
		S.DODGE_RECOVER:
			_move(dir, delta, 0.4)
			if state_t >= dodge_dead_time:
				_set_state(S.FREE)
		S.PARRY:
			_move(0.0, delta, 0.0)
			parry_timer -= delta
			if parry_timer <= 0.0:
				parry_timer = 0.0
				Sfx.play("parry_fail")
				_set_state(S.PARRY_WHIFF)
		S.PARRY_WHIFF:
			_move(0.0, delta, 0.0)
			if state_t >= PARRY_WHIFF_TIME:
				_set_state(S.FREE)
		S.CAST:
			_move(dir, delta, 0.5)
			_try_jump()
			_update_cast()
		S.HURT:
			velocity.x = move_toward(velocity.x, 0.0, FRICTION * 0.5 * delta)
			if state_t >= 0.3:
				_set_state(S.FREE)
		S.DEAD:
			velocity.x = 0.0
			if state_t >= 1.2:
				_respawn()

	# variable jump height
	if jumping and velocity.y < 0.0 and not _held("jump"):
		velocity.y *= JUMP_CUT
		jumping = false

	if in_water and state != S.DEAD:
		# Replace dry-air gravity with water motion, preserving any upward knockback or movement.
		if not on_floor and velocity.y > pre_liquid_vy:
			velocity.y = pre_liquid_vy
		_swim(delta)
	var was_air := not on_floor
	move_and_slide()
	if fishing:
		Fishing.tick(self, delta)
	var gloam_want := 1.0 if status.has("gloamsee") else 0.0
	gloam_amt = move_toward(gloam_amt, gloam_want, delta / GLOAM_FADE)
	_track_fall(was_air)
	_ice_foley(delta, dir)
	_inject_press.clear()
	_update_doll()
	if world and global_position.y > world.world_size_px().y + 64:
		_die()
	queue_redraw()

## Falls: the highest point since leaving the floor; a teleport (> 48 px in a frame) restarts it. Landing more than
## the safe height (12 tiles, 20 with Cinderstep Boots) costs 4 HP a tile, never the last HP.
func _track_fall(was_air: bool) -> void:
	if global_position.distance_to(_prev_pos) > 48.0 or state == S.DEAD:
		fall_peak_y = global_position.y
	_prev_pos = global_position
	if not is_on_floor():
		fall_peak_y = minf(fall_peak_y, global_position.y)
		return
	if was_air:
		var tiles := (global_position.y - fall_peak_y) / World.TILE
		last_fall_tiles = tiles
		var safe := maxf(float(FALL_SAFE_TILES), g("safe_fall_tiles"))
		if tiles > safe + 0.01 and state != S.DEAD and Settings.fall_damage and not status.has("mossstep"):
			var dmg := ceilf((tiles - safe) * FALL_DMG_PER_TILE)
			hp = maxf(hp - dmg, 1.0)
			hp_changed.emit(hp, max_hp)
			feedback.emit("-%d" % int(dmg), Color("#ff6b5b"), global_position + Vector2(0, -20))
			Sfx.play("player_hurt")
	fall_peak_y = global_position.y

## A mined block breaks. Ice plays Beans' ice_break (its own level: not block_break's +3.5 dB), the rest block_break.
func finish_mine(target: Vector2i) -> void:
	var was_ice := world.get_tile(target) == WorldGen.ICE
	var natural := not world.built.has(target) and not world.temp_tiles.has(target)
	var before_id := world.get_tile(target)
	var item := world.break_tile(target)
	if before_id != WorldGen.AIR and world.get_tile(target) == WorldGen.AIR:
		_recent_dug[target] = {"t": _dig_clock, "item": selected_item}
	if natural and item != "":
		Quests.note_mined(world, item)
	# Keeper's Satchel: 15 % chance of one bonus drop from a harvested (natural) tile or tree cell, seeded per world
	if natural and item != "" and Gear.bonus_drop(harvest_rng, g("bonus_drop")):
		world.spawn_drop(item, World.cell_center(target), 1)
		bonus_drops += 1
	if was_ice:
		Sfx.cue("ice_break", "block_break")
	else:
		Sfx.play("block_break")
	stats.blocks_mined += 1

## Beans pack 6 ice foley: footstep_ice_01..04 every ICE_STEP_S while walking on ice, the quiet ice_slide loop while
## sliding (moving on ice with no input, or pushing against the slide), and thin_ice_crack once when stepping onto a
## partly frozen pond's thin edge (pool "sheet_e" / "sheet_w" cell). All steady, no pulse.
const ICE_STEP_S := 0.32
var _step_t := 0.0
var _thin_cell := Vector2i(-1, -1)
var ice_sliding := false

func _ice_foley(delta: float, dir: float) -> void:
	if world == null or state == S.DEAD:
		ice_sliding = false
		Sfx.set_loop("ice_slide", "")
		return
	var under := World.to_cell(global_position + Vector2(0, SIZE.y * 0.5 + 2.0))
	var on_ice := is_on_floor() and world.get_tile(under) == WorldGen.ICE
	var moving := absf(velocity.x) > 30.0
	ice_sliding = on_ice and moving and (dir == 0.0 or signf(dir) != signf(velocity.x))
	Sfx.set_loop("ice_slide", "ice_slide" if ice_sliding else "")
	if on_ice and moving and not ice_sliding:
		_step_t -= delta
		if _step_t <= 0.0:
			_step_t = ICE_STEP_S
			Sfx.play("footstep_ice")
	else:
		_step_t = 0.0
	var role := String(world.gen.pool.get(under, "")) if on_ice else ""
	if role.begins_with("sheet"):
		if under != _thin_cell:
			_thin_cell = under
			Sfx.play("thin_ice_crack")
	elif is_on_floor():
		_thin_cell = Vector2i(-1, -1)

func _set_state(s: S) -> void:
	state = s
	state_t = 0.0

func _move(dir: float, delta: float, control: float) -> void:
	if dir != 0.0 and control > 0.0 and state in [S.FREE, S.CAST]:
		facing = 1 if dir > 0.0 else -1
	var target := dir * run_speed * (1.0 + g("run_speed")) * control * (StatusSet.HASTE_MULT if status.has("haste") else 1.0)
	target = Companions.cap_h_speed(self, target)
	if in_water:
		target *= SWIM_SPEED_MULT
	elif liquid_contact == Liquids.WATER:
		target *= 0.85
	var accel := ACCEL_GROUND if is_on_floor() else ACCEL_AIR
	if dir == 0.0 or control == 0.0:
		accel = FRICTION if is_on_floor() else ACCEL_AIR * 0.5
	if is_on_floor():
		accel *= floor_friction()   # ice (Squid's tile json: friction 0.15): slow to start and to stop
	velocity.x = move_toward(velocity.x, target, accel * delta)

## Spellbook edits: redeal from the character's deck, keeping Charge (never mid-cast — the book refuses then).
func rebuild_deck() -> void:
	var ch := deck.charge
	deck.setup(character.deck, randi())
	deck.charge = minf(ch, deck.charge_max)
	deck.charge_changed.emit(deck.charge)

## Standing on a one-way leaf top (canopy edge_n)?
func on_leaf_top() -> bool:
	if world == null:
		return false
	var c := World.to_cell(global_position + Vector2(0, SIZE.y * 0.5 + 2.0))
	if BaseBuild.has_fixture(world, c) or BaseBuild.has_fixture(world, c + Vector2i(0, 1)):
		return true
	return world.get_tile(c) == WorldGen.LEAVES and world.get_tile(c + Vector2i(0, -1)) != WorldGen.LEAVES

## Friction of the tile under the feet (blocks.json "friction", default 1).
func floor_friction() -> float:
	if world == null:
		return 1.0
	if has_fx("ice_grip"):
		return 1.0   # Frostgrip Spikes: no slipping on ice
	var c := World.to_cell(global_position + Vector2(0, SIZE.y * 0.5 + 2.0))
	return float(GameData.block(world.get_tile(c)).get("friction", 1.0))

func _try_jump() -> void:
	if in_water:
		jump_buffer = 0.0
		return
	if jump_buffer > 0.0 and coyote > 0.0:
		velocity.y = JUMP_VELOCITY
		jump_buffer = 0.0
		coyote = 0.0
		jumping = true
	elif jump_buffer > 0.0 and air_jumps > 0 and not is_on_floor() and _pressed("jump"):
		# Updraft Charm: one more jump in the air, 70 % of the height (v = sqrt(0.7) x a full jump)
		velocity.y = JUMP_VELOCITY * sqrt(AIR_JUMP_HEIGHT)
		air_jumps -= 1
		jump_buffer = 0.0
		jumping = true
		fall_peak_y = global_position.y
		_puff(global_position + Vector2(0, SIZE.y * 0.5))

func _handle_actions() -> void:
	if _pressed("light"):
		_start_attack(0, false)
	elif _pressed("heavy"):
		_start_attack(0, true)
	elif _pressed("dodge"):
		_start_dodge()
	elif _pressed("grapple") and has_fx("grapple_tiles"):
		start_grapple(grapple_aim())
	elif _pressed("parry"):
		_start_parry()
	else:
		for i in deck.hand.size():
			if _pressed("spell_%d" % (i + 1)):
				try_cast(i)
				break

# --- melee -----------------------------------------------------------------
func _start_attack(index: int, heavy: bool) -> void:
	attack_index = index
	attack_is_heavy = heavy
	attack_hit_ids.clear()
	_swing_whooshed = false
	queued_light = false
	_set_state(S.ATTACK)

func _attack_data() -> Array:
	return HEAVY if attack_is_heavy else STRING[attack_index]

func attack_phase() -> String:
	var d := _attack_data()
	if state_t < d[1]:
		return "startup"
	if state_t < d[1] + d[2]:
		return "active"
	return "recovery"

func attack_rect() -> Rect2:
	var d := _attack_data()
	var reach: float = d[4]
	var x0 := global_position.x + (SIZE.x * 0.5 if facing > 0 else -SIZE.x * 0.5 - reach)
	return Rect2(Vector2(x0, global_position.y - SIZE.y * 0.5 + 2), Vector2(reach, SIZE.y - 4))

func _update_attack() -> void:
	var d := _attack_data()
	if _pressed("light"):
		queued_light = true
	var phase := attack_phase()
	if phase != "startup" and not _swing_whooshed:   # swing whoosh as the active frames start
		_swing_whooshed = true
		Sfx.play("swing")
	if phase == "active":
		var r := attack_rect()
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.is_dead() or attack_hit_ids.has(e.get_instance_id()):
				continue
			if r.intersects(e.hurtbox()):
				attack_hit_ids[e.get_instance_id()] = true
				var kb := Vector2(facing * float(d[5]), -40.0 if attack_index == 2 or attack_is_heavy else 0.0)
				var big: bool = attack_is_heavy or attack_index == 2
				var hs: float = HITSTOP_HEAVY if attack_is_heavy else (HITSTOP_FINISHER if attack_index == 2 else HITSTOP_LIGHT)
				e.take_hit(float(d[0]), kb, {"poise": d[6], "source": self, "hitstop": hs})
				Sfx.play("hit_heavy" if big else "hit_light")
				deck.add_charge(0.2)   # melee builds a little; defense builds more
				apply_hitstop(hs)
				_impact(2.5 if big else 1.5)
				_kick(float(facing))
				_sparks(e, big)
	elif phase == "recovery":
		# cancels: light -> next light; late string hits -> spell; heavy recovery -> dodge (costs 1 Charge);
		# any light attack (finisher too) -> dodge from the start of recovery
		if not attack_is_heavy and _pressed("dodge"):
			queued_light = false
			_start_dodge()
			return
		if queued_light and not attack_is_heavy and attack_index < STRING.size() - 1:
			_start_attack(attack_index + 1, false)
			return
		if not attack_is_heavy and attack_index >= 1 and _pressed("heavy"):
			_start_attack(0, true)
			return
		if attack_index >= 1 or attack_is_heavy:
			for i in deck.hand.size():
				if _pressed("spell_%d" % (i + 1)):
					if try_cast(i):
						return
		if attack_is_heavy and _pressed("dodge") and deck.charge >= 1.0:
			deck.add_charge(-1.0)
			_start_dodge()
			return
		var total: float = d[1] + d[2] + d[3]
		if state_t >= total:
			_set_state(S.FREE)
			# a buffered light fires on the first free frame after the finisher or heavy recovery
			if queued_light and queued_light_t > 0.0 and (attack_is_heavy or attack_index == STRING.size() - 1):
				_start_attack(0, false)

# --- defense ---------------------------------------------------------------
func _start_dodge() -> void:
	queued_light = false   # a dodge drops the buffered light
	var dir := _axis()
	if dir != 0.0:
		facing = 1 if dir > 0.0 else -1
	iframes = DODGE_IFRAMES
	Sfx.play("dodge")
	dashing = g("dash_tiles") > 0.0 and dash_cd <= 0.0
	if dashing:   # Ember Sprint: this dodge covers 3 tiles; 1.2 s cooldown (plain dodges in between)
		dash_cd = g("dash_cd", 1.2)
		_puff(global_position + Vector2(0, SIZE.y * 0.5))
	_set_state(S.DODGE)

func dash_speed() -> float:
	return g("dash_tiles") * World.TILE / DODGE_TIME

# --- Grapple Vine ------------------------------------------------------------------------------------------------
func grapple_range() -> float:
	return g("grapple_tiles") * World.TILE

## A solid tile within 8 tiles: the mouse cell (PC), else the first solid cell up the facing diagonal, then straight
## up, then straight ahead. (-1, -1) = none.
func grapple_aim() -> Vector2i:
	if world == null:
		return Vector2i(-1, -1)
	if use_mouse_aim:
		var mc := World.to_cell(get_global_mouse_position())
		return mc if can_grapple(mc) else Vector2i(-1, -1)
	var o := global_position + Vector2(0, -SIZE.y * 0.25)
	for d: Vector2 in [Vector2(facing, -1).normalized(), Vector2(0, -1), Vector2(facing, 0)]:
		var step := 8.0
		while step <= grapple_range():
			var c := World.to_cell(o + d * step)
			if world.is_solid_cell(c):
				return c if can_grapple(c) else Vector2i(-1, -1)
			step += 8.0
	return Vector2i(-1, -1)

func can_grapple(c: Vector2i) -> bool:
	return has_fx("grapple_tiles") and world != null and c.x >= 0 and world.is_solid_cell(c) \
		and (World.cell_center(c) - global_position).length() <= grapple_range() + 0.01

func start_grapple(c: Vector2i) -> bool:
	if not can_grapple(c) or state != S.FREE:
		return false
	grapple_cell = c
	var cc := World.cell_center(c)
	# hang just off the tile face nearest the hero (stops beside / under it, not inside)
	var d := (global_position - cc)
	var off := Vector2(signf(d.x) * (World.TILE * 0.5 + SIZE.x * 0.5 + 1.0), 0) if absf(d.x) > absf(d.y) else Vector2(0, signf(d.y) * (World.TILE * 0.5 + SIZE.y * 0.5 + 1.0))
	grapple_anchor = cc + off
	grapple_on = true
	grapple_t = 0.0
	_grapple_stuck = 0
	jumping = false
	Sfx.play("dodge")
	return true

func _tick_grapple(delta: float) -> void:
	grapple_t += delta
	var to := grapple_anchor - global_position
	var before := global_position
	if to.length() <= 6.0 or _pressed("jump") or _pressed("dodge") or grapple_t > grapple_range() / GRAPPLE_SPEED + 0.5:
		end_grapple()
		return
	velocity = to.normalized() * minf(GRAPPLE_SPEED, to.length() / delta)
	move_and_slide()
	_grapple_stuck = _grapple_stuck + 1 if global_position.distance_to(before) < 0.5 else 0
	if _grapple_stuck >= 3:
		end_grapple()
	_prev_pos = global_position
	fall_peak_y = global_position.y

func end_grapple() -> void:
	grapple_on = false
	velocity = Vector2(velocity.x * 0.3, minf(velocity.y, 0.0) * 0.3)
	fall_peak_y = global_position.y
	coyote = COYOTE_TIME   # a short window to jump off the vine

func _start_parry() -> void:
	parry_timer = Settings.parry_window() * parry_mult + g("parry_frames") / 60.0   # Steadyhand Locket: +1 frame
	_set_state(S.PARRY)

## Called by an enemy attack whose hitbox overlaps us. Returns "parried"/"dodged"/"jumped"/"hit"/"ignored".
func receive_attack(atk: Dictionary, attacker: Node) -> String:
	if state == S.DEAD:
		return "ignored"
	var low: bool = atk.get("low", false)
	if low and not is_on_floor():
		_reward("JUMP +1", 1.0, Color("#b9f2c8"))
		Sfx.play("jump_answer")
		stats.jumps += 1
		last_result = "jumped"
		return last_result
	if not low and bool(atk.get("parryable", true)) and state == S.PARRY and parry_timer > 0.0:
		deck.add_charge(2.0)
		var drew := deck.draw_one()
		Sfx.play("parry_success")
		if drew:
			Sfx.play("card_draw")
		feedback.emit("PARRY +2" + (" +CARD" if drew else (" +CARD next" if deck.bonus_draws > 0 else "")), Color("#ffe08a"), global_position + Vector2(0, -26))
		apply_hitstop(0.08)
		_impact(2.5, Color("#ffe08a"))
		parry_timer = 0.0
		_set_state(S.FREE)
		stats.parries += 1
		if attacker and attacker.has_method("on_parried"):
			attacker.on_parried()
		last_result = "parried"
		return last_result
	if not low and iframes > 0.0:
		_reward("DODGE +1", 1.0, Color("#9fd6ff"))
		stats.dodges += 1
		last_result = "dodged"
		return last_result
	if mercy > 0.0:
		return "ignored"
	take_damage(float(atk.get("damage", 10.0)) * incoming_mult, Vector2(signf(global_position.x - attacker.global_position.x) * 140.0, -120.0))
	# Bramble Brooch: a little damage back (never to raiders: gear leaves the raid balance alone)
	if g("thorns") > 0.0 and attacker is Enemy and not (attacker as Enemy).raider and not (attacker as Enemy).is_dead():
		(attacker as Enemy).take_hit(g("thorns"), Vector2.ZERO, {"source": self, "thorns": true})
	last_result = "hit"
	return last_result

## Start (or extend) a hit-stop. Records the physics frame so the landing frame never counts down.
func apply_hitstop(sec: float) -> void:
	if sec >= hitstop:
		hitstop = sec
		hitstop_frame = Engine.get_physics_frames()
		if doll:
			doll.frozen = true   # hold the sprite from the contact frame itself

## 3 px directional camera kick along the strike, eased back over 100 ms (off in Reduced Motion / Comfort).
func _kick(dir: float) -> void:
	var m := get_parent()
	if m and "camera" in m and m.camera and m.camera.has_method("add_kick"):
		m.camera.add_kick(Vector2(signf(dir), 0.0))

## Pooled hit spark burst at the contact point (between this strike and the target's hurtbox).
func _sparks(e: Node, big: bool) -> void:
	var m := get_tree().get_first_node_in_group("main")
	if m == null or not m.has_method("spawn_sparks"):
		return
	var hb: Rect2 = e.hurtbox()
	var r := attack_rect() if state == S.ATTACK else Rect2(global_position - Vector2(4, 4), Vector2(8, 8))
	var c := Vector2(hb.position.x if facing > 0 else hb.end.x, hb.get_center().y - hb.size.y * 0.15)
	m.spawn_sparks(c, float(facing), big)

## A spell connected: hit-stop on the player, shake, kick and sparks at the target.
func spell_impact(e: Node, heavy: bool, dir: float) -> void:
	var hs := HITSTOP_SPELL_HEAVY if heavy else HITSTOP_SPELL
	apply_hitstop(hs)
	if is_instance_valid(e) and "hitstop_frame" in e:   # the target freezes for the same time
		e.hitstop = maxf(float(e.hitstop), hs)
		e.hitstop_frame = Engine.get_physics_frames()
	_impact(4.0 if heavy else 2.5)
	_kick(dir)
	var m := get_tree().get_first_node_in_group("main")
	if m and m.has_method("spawn_sparks") and is_instance_valid(e) and e.has_method("hurtbox"):
		m.spawn_sparks((e.hurtbox() as Rect2).get_center(), signf(dir), heavy)

func _impact(shake: float, flash: Color = Color(0, 0, 0, 0)) -> void:
	var m := get_parent()
	if m and m.has_method("impact"):
		m.impact(shake, flash)

func _reward(text: String, charge: float, col: Color) -> void:
	deck.add_charge(charge)
	feedback.emit(text, col, global_position + Vector2(0, -26))

func take_damage(amount: float, knock: Vector2) -> void:
	var soaked := status.absorb(amount)   # Ward (step 6) soaks first; a fully soaked hit still knocks a little
	if soaked <= 0.0:
		feedback.emit("WARD", Color("#c9d8f0"), global_position + Vector2(0, -20))
		mercy = mercy_time * 0.5
		return
	amount = soaked
	if status.has("shell"):
		amount = amount * StatusSet.SHELL_MULT
	if g("armor") > 0.0:
		amount = maxf(1.0, amount - g("armor"))   # armor sets: flat soak per hit, never below 1
	queued_light = false   # being hit drops the buffered light
	Sfx.play("player_hurt")
	hp = maxf(hp - amount, 0.0)
	stats.hits_taken += 1
	hp_changed.emit(hp, max_hp)
	mercy = mercy_time
	apply_hitstop(0.06)
	_impact(4.0, Color("#ff6b5b"))
	velocity = knock
	feedback.emit("-%d" % int(amount), Color("#ff6b5b"), global_position + Vector2(0, -20))
	if hp <= 0.0:
		_die()
	else:
		_set_state(S.HURT)

func _die() -> void:
	if state == S.DEAD:
		return
	_set_state(S.DEAD)
	died.emit()

func apply_ignite(n: int) -> void:
	ignite_stacks = mini(ignite_stacks + n, 3)
	ignite_t = 4.0

func _respawn() -> void:
	hp = max_hp
	breath = BREATH_MAX
	_drown_t = 0.0
	burning_t = 0.0
	in_water = false
	head_submerged = false
	ignite_stacks = 0
	status = StatusSet.new()
	global_position = spawn_point
	velocity = Vector2.ZERO
	grapple_on = false
	fall_peak_y = spawn_point.y
	_prev_pos = spawn_point
	_set_state(S.FREE)
	hp_changed.emit(hp, max_hp)

# --- spells ----------------------------------------------------------------
func try_cast(slot: int) -> bool:
	if _held("parry"):
		return false   # Chaz 12:59: no card casts while parry is held (keys 1-6, touch CAST, pad LB: all come through here)
	if not deck.can_play(slot):
		if slot < deck.hand.size() and deck.hand[slot] != "":
			feedback.emit("Need %d Charge" % deck.cost_of(slot), Color("#aaaaaa"), global_position + Vector2(0, -26))
		return false
	if String(deck.card_def(deck.hand[slot]).get("kind", "")) == "short_blink" and blink_cd > 0.0:
		feedback.emit("Blink cooling down", Color("#aaaaaa"), global_position + Vector2(0, -26))
		return false
	cast_id = deck.begin_play(slot)
	Sfx.play_card(cast_id)
	cast_slot = slot
	cast_cue_pressed = false
	cast_cue_hit = Settings.assist_auto_cue
	_set_state(S.CAST)
	if not is_on_floor() and velocity.y > 0.0:
		velocity.y = 0.0
	return true

func cue_time() -> float:
	return float(GameData.rule("cue_time", 0.28))

func cast_time() -> float:
	return float(GameData.rule("cast_time", 0.45))

func cue_window() -> float:
	var w := float(GameData.rule("cue_window", 0.07))
	return w * (1.7 if Settings.assist_wide_cue else 1.0)

func _update_cast() -> void:
	if not cast_cue_pressed and _pressed("spell_%d" % (cast_slot + 1)):
		cast_cue_pressed = true
		if absf(state_t - cue_time()) <= cue_window():
			cast_cue_hit = true
	if state_t >= cast_time():
		if cast_cue_hit:
			stats.cues += 1
			feedback.emit("CUE!", Color("#ffffff"), global_position + Vector2(0, -34))
		last_resolve_frame = Engine.get_physics_frames()   # boss-side Downbeat Cue reads this
		last_resolve_id = cast_id
		Spells.resolve(self, cast_id, cast_cue_hit)
		stats.casts += 1
		deck.finish_play(cast_slot, cast_id)
		cast_slot = -1
		_set_state(S.FREE)

# --- mining / building ----------------------------------------------------
func _handle_building(delta: float) -> void:
	if world == null:
		return
	if _pressed("mine"):
		if _try_gather_herb():
			return
	if _pressed("cycle_block"):
		cycle_item()
	var target := mine_target()
	var mining := _held("mine") or (touch_mining and target == touch_cell)
	var smart := SmartCursor.on(self)
	world.smart_mode = ""
	if smart and SmartCursor.holding_torch(self) and not mining:   # Milestone 1: holding a torch, point at its slot
		var sc := SmartCursor.torch_cell(self)
		world.smart_mode = "torch" if sc.x >= 0 else ""
		mine_cell = target
		mine_t = 0.0
		back_t = 0.0
		_place_input()
		world.set_highlight(sc, sc.x >= 0, 0.0)
		return
	if smart and target.x >= 0:
		world.smart_mode = "mine"
	var locked_expired := touch_cell.x >= 0 and _dig_clock - _locked_touch_t > 2.5 and MinePicks.is_locked(MinePicks.cell_state(world, touch_cell, pick_power()))
	if touch_cell.x >= 0 and (target != touch_cell or world.get_tile(touch_cell) == WorldGen.AIR or locked_expired):
		if locked_expired:
			touch_cell = Vector2i(-1, -1)
			touch_mining = false
			target = mine_target()
			mining = _held("mine")
		touch_cell = Vector2i(-1, -1)   # broke, out of reach or the aim moved on: the tap job ends
		touch_mining = false
	if target != mine_cell:
		mine_cell = target
		mine_t = 0.0
	var torch_c := Torches.target(self)   # batch 12: a pick lifts a placed torch (it comes straight back)
	if smart and target.x >= 0:
		torch_c = Vector2i(-1, -1)   # the smart cursor keeps to its block
	if torch_c.x >= 0:
		if torch_c != back_cell:
			back_cell = torch_c
			back_t = 0.0
		world.set_highlight(torch_c, true, back_t)
		if mining:
			back_t += delta / Torches.MINE_S * (1.0 + g("mine_speed"))
			if back_t >= 1.0:
				Torches.mine(self, torch_c)
				back_t = 0.0
		else:
			back_t = 0.0
		_place_input()
		return
	var ok := target.x >= 0 and world.get_tile(target) != WorldGen.AIR
	if not ok:
		var fxt := fixture_target()
		if fxt.x >= 0:
			if fxt != back_cell:
				back_cell = fxt
				back_t = 0.0
			world.set_highlight(fxt, true, back_t)
			if mining:
				back_t += delta / 0.2 * (1.0 + g("mine_speed"))
				if back_t >= 1.0:
					mine_fixture(fxt)
					back_t = 0.0
			else:
				back_t = 0.0
			_place_input()
			return
		var bwt := back_wall_target()   # nothing solid to dig: the pick takes down a back wall (touch DIG too)
		if bwt.x >= 0:
			if bwt != back_cell:
				back_cell = bwt
				back_t = 0.0
			world.set_highlight(bwt, true, back_t)
			if mining:
				back_t += delta / BACK_WALL_HARDNESS * (1.0 + g("mine_speed"))
				if back_t >= 1.0:
					mine_back_wall(bwt)
					back_t = 0.0
			else:
				back_t = 0.0
			_place_input()
			return
	back_t = 0.0
	var info := MinePicks.cell_state(world, target, pick_power())
	if MinePicks.is_locked(info):
		ok = false
		mine_t = 0.0
	if mining and ok:
		var tid := world.get_tile(target)
		var hard := float(GameData.block(tid).get("hardness", 0.5))
		var why := MinePicks.why_not_mine(tid, pick_power())
		if hard < 0.0 or why != "":
			ok = false
			mine_t = 0.0
		else:
			var before := mine_t
			var rate := MinePicks.rate(pick_power(), int(GameData.block(tid).get("min_pick", 0)))
			mine_t += delta / maxf(hard, 0.05) * (1.0 + g("mine_speed")) * rate   # Ironbark Pick Charm +30 %; pick power speeds up from Splinter
			if int(before * 3.0) != int(mine_t * 3.0) or before == 0.0:   # ~3 pick strikes per block
				Sfx.play("pickaxe_stone" if WorldGen.base_of(tid) in [WorldGen.STONE, WorldGen.CUTSTONE, WorldGen.EMBER_ORE, WorldGen.ICE] else "pickaxe_dirt")
			if mine_t >= 1.0:
				finish_mine(target)
				mine_t = 0.0
	else:
		mine_t = 0.0
		if mining and MinePicks.is_locked(info):
			_blocked_mine(target, info, false)
		elif not mining:
			_pick_note_cell = Vector2i(-999, -999)
	_place_input()
	if target.x >= 0 and String(info.state) != "empty":
		world.set_mining_highlight(target, MinePicks.cell_state(world, target, pick_power()), mine_t)
	else:
		world.set_highlight(target if target.x >= 0 else place_target(), ok, mine_t)

func _aim_dir() -> Vector2i:
	if _held("move_up"):
		return Vector2i(0, -1)
	if _held("move_down"):
		return Vector2i(0, 1)
	return Vector2i(facing, 0)

func _mouse_cell() -> Vector2i:
	var c := World.to_cell(get_global_mouse_position())
	if (World.cell_center(c) - global_position).length() > mine_reach() * World.TILE:
		return Vector2i(-1, -1)
	return c

## Touch (step 6): a tapped tile in reach is mined until it breaks (no hold needed); the tile cursor snaps to it.
var touch_cell := Vector2i(-1, -1)
var touch_mining := false
var _recent_dug: Dictionary = {}
var _dig_clock := 0.0

func in_reach(c: Vector2i) -> bool:
	return c.x >= 0 and (World.cell_center(c) - global_position).length() <= mine_reach() * World.TILE

## A finger tapped world cell `c`: a solid tile in reach starts a mine job, an empty one places the selected item.
## Returns "mine" / "place" / "" (out of reach or nothing to do).
func touch_tap(c: Vector2i) -> String:
	if world == null or input_locked:
		return ""
	if not in_reach(c):
		return "grapple" if can_grapple(c) and start_grapple(c) else ""   # Grapple Vine: tap a tile up to 8 tiles away
	use_mouse_aim = false
	if world.herb_id(c) != "":
		touch_cell = Vector2i(-1, -1)
		touch_mining = false
		var got := world.take_herb(c)
		if got != "":
			add_item(got, 1)
			Farming.maybe_seed_from_herb(self, got)
			feedback.emit(Draughts.name_of(got), Draughts.COL.get(got, Color("#c8b46a")), global_position + Vector2(0, -26))
		return "place"
	if selected_item == "sapling" and world.is_solid_cell(c) and world.get_tile(c + Vector2i.UP) == WorldGen.AIR:
		touch_cell = Vector2i(-1, -1)
		touch_mining = false
		return "place" if try_place(c) else ""
	if world.get_tile(c) != WorldGen.AIR:
		var info := MinePicks.cell_state(world, c, pick_power())
		world.smart_mode = "mine" if SmartCursor.on(self) else ""
		if MinePicks.is_locked(info):
			touch_cell = c
			touch_mining = true
			_locked_touch_t = _dig_clock
			mine_cell = c
			mine_t = 0.0
			world.set_mining_highlight(c, info, 0.0)
			_blocked_mine(c, info, true)
			return ""
		touch_cell = c
		touch_mining = true
		world.set_mining_highlight(c, info, 0.0)
		return "mine"
	touch_cell = Vector2i(-1, -1)
	touch_mining = false
	# A second tap aimed at a block that has just broken is still a mining tap: never refill the hole with the selected block.
	if _recent_dug.has(c):
		var rec: Dictionary = _recent_dug[c]
		if _dig_clock - float(rec.t) <= 2.0 and String(rec.item) == selected_item:
			rec["t"] = _dig_clock
			world.set_highlight(c, false, 0.0)
			return ""
		_recent_dug.erase(c)
	world.set_highlight(c, true, 0.0)
	return "place" if try_place(c) else ""

## USE with nothing to use: mine the aimed tile (auto-aim: the nearest tile ahead), as a tap job.
func touch_mine_aimed() -> String:
	if Settings.smart_cursor and world != null:
		use_mouse_aim = false
		if SmartCursor.holding_torch(self):
			var tc := SmartCursor.torch_cell(self)
			if tc.x < 0:
				feedback.emit("No dark spot for a torch", Color("#aaaaaa"), global_position + Vector2(0, -26))
				return ""
			return "place" if try_place(tc) else ""
		var mc := SmartCursor.mine_cell(self)
		return touch_tap(mc) if mc.x >= 0 else ""
	var c := auto_aim_cell() if Settings.touch_auto_aim else mine_target()
	return touch_tap(c) if c.x >= 0 else ""

## Optional touch auto-aim: the nearest minable tile in reach on the facing side (ties: the higher one).
func auto_aim_cell() -> Vector2i:
	if world == null:
		return Vector2i(-1, -1)
	var me := World.to_cell(global_position)
	var best := Vector2i(-1, -1)
	var best_d := INF
	var r := int(ceil(mine_reach()))
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := me + Vector2i(dx, dy)
			if dx * facing < 0 or (dx == 0 and dy == 0) or not in_reach(c):
				continue
			var t := world.get_tile(c)
			if t == WorldGen.AIR or float(GameData.block(t).get("hardness", 0.5)) < 0.0:
				continue
			var d := (World.cell_center(c) - global_position).length() + (0.1 if dy > 0 else 0.0)
			if d < best_d:
				best_d = d
				best = c
	return best

## Cell to mine: mouse cell (PC) or the first non-air cell next to the player in the aim direction.
func mine_target() -> Vector2i:
	if touch_cell.x >= 0 and touch_mining and in_reach(touch_cell):
		return touch_cell
	if use_mouse_aim:
		return _mouse_cell()
	if SmartCursor.on(self):
		return SmartCursor.mine_cell(self)
	if Settings.touch_auto_aim and Settings.show_touch_controls:
		return auto_aim_cell()
	var d := _aim_dir()
	var feet := World.to_cell(global_position + Vector2(0, SIZE.y * 0.5 - 4))
	var chest := World.to_cell(global_position + Vector2(0, -SIZE.y * 0.25))
	if d.y > 0:
		return feet + Vector2i(0, 1)
	if d.y < 0:
		return chest + Vector2i(0, -1)
	for c in [chest + d, feet + d]:
		if world.get_tile(c) != WorldGen.AIR or BaseBuild.has_fixture(world, c):
			return c
	return Vector2i(-1, -1)

func place_target() -> Vector2i:
	if use_mouse_aim:
		return _mouse_cell()
	if SmartCursor.on(self) and SmartCursor.holding_torch(self):
		return SmartCursor.torch_cell(self)
	var d := _aim_dir()
	var feet := World.to_cell(global_position + Vector2(0, SIZE.y * 0.5 - 4))
	if d.y > 0:
		return feet + Vector2i(0, 1)
	if d.y < 0:
		return feet + Vector2i(0, -3)
	return feet + d

const BACK_WALL_HARDNESS := 0.35
var back_cell := Vector2i(-1, -1)
var back_t := 0.0

## A player back wall to take down: the mouse cell (PC), else the aimed cell, the chest cell, then the feet cell.
func back_wall_target() -> Vector2i:
	if use_mouse_aim:
		var mc := _mouse_cell()
		return mc if mc.x >= 0 and world.back_walls.has(mc) and not world.is_solid_cell(mc) else Vector2i(-1, -1)
	var feet := World.to_cell(global_position + Vector2(0, SIZE.y * 0.5 - 4))
	var chest := World.to_cell(global_position + Vector2(0, -SIZE.y * 0.25))
	var d := _aim_dir()
	for c: Vector2i in [chest + d, feet + d, chest, feet]:
		if world.back_walls.has(c) and not world.is_solid_cell(c):
			return c
	return Vector2i(-1, -1)

## Take down a player back wall: the item comes back (1 back wall, no loss).
func mine_back_wall(c: Vector2i) -> bool:
	var mat := world.remove_back_wall(c)
	if mat == "":
		return false
	add_item("backwall_" + mat, 1)
	Sfx.cue("backwall_remove_" + mat, "pickaxe_stone" if mat == "stone" else "pickaxe_dirt")
	return true

func fixture_target() -> Vector2i:
	if world == null:
		return Vector2i(-1, -1)
	if use_mouse_aim:
		var mc := _mouse_cell()
		return mc if mc.x >= 0 and BaseBuild.has_fixture(world, mc) else Vector2i(-1, -1)
	var feet := World.to_cell(global_position + Vector2(0, SIZE.y * 0.5 - 4))
	var chest := World.to_cell(global_position + Vector2(0, -SIZE.y * 0.25))
	var d := _aim_dir()
	for c: Vector2i in [chest + d, feet + d, chest, feet]:
		if BaseBuild.has_fixture(world, c):
			return c
	return Vector2i(-1, -1)

func mine_fixture(c: Vector2i) -> bool:
	var id := BaseBuild.remove_fixture(world, c)
	if id == "":
		return false
	add_item(id, 1)
	Sfx.play("pack_up")
	return true

## Place the selected back wall: the aimed cell, else the cells the player stands in (walls go behind you).
func place_back_wall(c: Vector2i) -> bool:
	var mat := String(World.BACK_WALL_ITEMS.get(selected_item, ""))
	if mat == "" or int(inventory.get(selected_item, 0)) <= 0:
		return false
	var feet := World.to_cell(global_position + Vector2(0, SIZE.y * 0.5 - 4))
	var chest := World.to_cell(global_position + Vector2(0, -SIZE.y * 0.25))
	var cands: Array = [c] if use_mouse_aim else [c, chest, feet]
	for cc: Vector2i in cands:
		if cc.x >= 0 and world.place_back_wall(cc, mat) == "":
			inventory[selected_item] = int(inventory[selected_item]) - 1
			if int(inventory[selected_item]) <= 0:
				inventory.erase(selected_item)
			stats.blocks_placed += 1
			Sfx.cue("backwall_place_" + mat)   # silent until Beans' back-wall sound lands (hook point)
			return true
	return false

func _try_gather_herb() -> bool:
	if world == null:
		return false
	var foot := World.to_cell(global_position + Vector2(0, -8))
	var aim := mine_target()
	var got := world.take_herb(foot)
	if got == "" and aim.x >= 0:
		got = world.take_herb(aim)
	if got == "":
		return false
	add_item(got, 1)
	Farming.maybe_seed_from_herb(self, got)
	feedback.emit(Draughts.name_of(got), Draughts.COL.get(got, Color("#c8b46a")), global_position + Vector2(0, -26))
	if Sfx.play("pack_pickup") < 0:
		Sfx.play("ui_click")
	return true

func _place_input() -> void:
	var c := place_target()
	if _pressed("place"):
		line_anchor = c
		try_place(c)
	elif _held("place") and line_anchor.x >= 0 and BaseBuild.is_build_item(selected_item):
		BaseBuild.place_line(self, line_anchor, c)
	if not _held("place"):
		line_anchor = Vector2i(-1, -1)

func try_place(c: Vector2i) -> bool:
	if selected_item == "sapling":
		if int(inventory.get("sapling", 0)) <= 0:
			return false
		var at := c + Vector2i.UP if world.is_solid_cell(c) else c
		if not world.plant_sapling(at):
			feedback.emit("No room to plant a sapling", Color("#aaaaaa"), global_position + Vector2(0, -26))
			return false
		inventory["sapling"] = int(inventory["sapling"]) - 1
		if int(inventory["sapling"]) <= 0:
			inventory.erase("sapling")
		stats.blocks_placed += 1
		return true
	if Hammer.is_mallet(selected_item):
		return Hammer.try_shape(self, c)
	if Companions.is_item(selected_item):
		return Companions.try_use(self)
	if FurnitureSets.is_item(selected_item):
		var why_f := FurnitureSets.try_use(self, c)
		if why_f == "":
			return true
		feedback.emit(why_f, Color("#aaaaaa"), global_position + Vector2(0, -26))
		return true
	if Torches.is_item(selected_item):
		var why_t := Torches.try_use(self, c)
		if why_t != "":
			feedback.emit(why_t, Color("#aaaaaa"), global_position + Vector2(0, -26))
		return why_t == ""
	if Wiring.is_item(selected_item):
		var why_w := Wiring.try_use(self, c)
		if why_w == "":
			return true
		feedback.emit(why_w, Color("#aaaaaa"), global_position + Vector2(0, -26))
		return true
	if BaseBuild.is_item(selected_item):
		var why_b := BaseBuild.try_use(self, c)
		if why_b == "":
			return true
		feedback.emit(why_b, Color("#aaaaaa"), global_position + Vector2(0, -26))
		return true
	if Fishing.is_rod(selected_item):
		return Fishing.try_start(self, c)
	if Summons.is_staff(selected_item):
		var used := Summons.try_use(self)
		if farm_note != "":
			feedback.emit(farm_note, Color("#c8b46a"), global_position + Vector2(0, -26))
		return used
	if BossSummons.is_chime(selected_item):
		return BossSummons.try_use(self)
	if Farming.is_food(selected_item) or Farming.is_farm_tool(selected_item) or Farming.is_seed(selected_item):
		var used := Farming.try_use(self, c, selected_item)
		if farm_note != "":
			feedback.emit(farm_note, Color("#c8b46a") if used else Color("#aaaaaa"), global_position + Vector2(0, -26))
		return used
	if Farming.try_use(self, c, selected_item):
		if farm_note != "":
			feedback.emit(farm_note, Color("#c8b46a"), global_position + Vector2(0, -26))
		return true
	if Draughts.is_draught(selected_item):
		var drink_name := Draughts.name_of(selected_item)
		var why := Draughts.drink(self)
		if why == "":
			feedback.emit(drink_name, Color("#c8b46a"), global_position + Vector2(0, -26))
			return true
		feedback.emit(why, Color("#aaaaaa"), global_position + Vector2(0, -26))
		return false
	if World.BACK_WALL_ITEMS.has(selected_item):
		return place_back_wall(c)
	if c.x < 0 or world.get_tile(c) != WorldGen.AIR:
		return false
	if selected_item == "":
		return false   # empty hotbar slot: nothing in hand
	var tile_id: int = int(GameData.placeable.get(selected_item, -1))
	if tile_id < 0 or int(inventory.get(selected_item, 0)) <= 0:
		feedback.emit("No %s" % selected_item, Color("#aaaaaa"), global_position + Vector2(0, -26))
		return false
	var cell_rect := Rect2(Vector2(c * World.TILE), Vector2(World.TILE, World.TILE))
	if cell_rect.intersects(hurtbox()):
		return false
	world.set_tile(c, tile_id)
	world.built[c] = true
	inventory[selected_item] = int(inventory[selected_item]) - 1
	stats.blocks_placed += 1
	return true

## The slot grid, reconciled with `inventory` (Pack.sync). Spent counts come off `prefer` first (the hotbar slot).
func pack(prefer := -1) -> Array:
	if slots.is_empty():
		slots.append_array(Pack.migrate(inventory))   # in place: the character holds the same array
	Pack.sync(inventory, slots, cursor, hot_sel if prefer < 0 else prefer)
	return slots

## Pick hotbar slot `i` (tap, the wheel, [ ], Q / BLK): its item is what R / PUT places ("" = empty hand).
func hot_select(i: int) -> void:
	hot_sel = clampi(i, 0, Pack.HOT - 1)
	var s: Dictionary = pack()[hot_sel]
	selected_item = "" if s.is_empty() else String(s.id)

func hot_step(d: int) -> void:
	hot_select((hot_sel + d + Pack.HOT) % Pack.HOT)

func room_for(item: String) -> int:
	return Pack.room_for(pack(), item)

## Q / BLK: the next hotbar slot that holds something (an all-empty hotbar walks the placeables as before).
func cycle_item() -> void:
	var sl := pack()
	for step in range(1, Pack.HOT + 1):
		var j := (hot_sel + step) % Pack.HOT
		if not (sl[j] as Dictionary).is_empty():
			hot_select(j)
			return
	var keys: Array = GameData.placeable.keys() + World.BACK_WALL_ITEMS.keys()
	var i := keys.find(selected_item)
	for step in range(1, keys.size() + 1):
		var k: String = keys[(i + step) % keys.size()]
		if int(inventory.get(k, 0)) > 0 or step == keys.size():
			selected_item = k
			return

func add_item(item: String, n := 1) -> void:
	inventory[item] = int(inventory.get(item, 0)) + n

func hurtbox() -> Rect2:
	return Rect2(global_position - SIZE * 0.5, SIZE)

# --- visuals: animated paper doll + small gameplay FX (no placeholder figure) ---
func _update_doll() -> void:
	if doll == null:
		return
	doll.scale.x = float(facing)
	doll.position.y = SIZE.y * 0.5 - (Companions.rider_lift(mounted_id, absf(velocity.x) > 1.0) if mounted_id != "" else 0.0)   # batch 9 HD: rider sits on the 2x mount
	doll.visible = state != S.DEAD
	var a := 1.0
	if state == S.DODGE:
		a = 0.6
	if mercy > 0.0 and int(mercy * 20.0) % 2 == 0:
		a = 0.45
	doll.modulate = Color(1, 1, 1, a)
	match state:
		S.DODGE, S.DODGE_RECOVER:
			doll.play("dodge")
		S.PARRY:
			doll.play("parry")
		S.PARRY_WHIFF:
			doll.hold("parry", 3)
		S.ATTACK:
			var d := _attack_data()
			var total: float = d[1] + d[2] + d[3]
			doll.play("light_attack", 0.29 / maxf(total, 0.05), state_t < 0.02)
		S.CAST:
			doll.play("cast", 1.0, state_t < 0.02)
		_:
			if not is_on_floor():
				var f := clampi(int(remap(velocity.y, JUMP_VELOCITY, MAX_FALL * 0.8, 1.0, 4.99)), 1, 4)
				doll.hold("jump", f)
			elif absf(velocity.x) > 20.0:
				doll.play("run", clampf(absf(velocity.x) / run_speed, 0.5, 1.2))
			else:
				doll.play("idle")

## Step 6: the card whose area to preview: the touch-selected chip while touch controls show, else the card being
## cast (keyboard). "" = none.
func preview_card() -> String:
	if state == S.DEAD or deck == null:
		return ""
	if state == S.CAST and cast_id != "":
		return cast_id
	var m := get_tree().get_first_node_in_group("main") if is_inside_tree() else null
	var tc: Variant = m.get("touch") if m else null
	if tc != null and (tc as CanvasLayer).visible:
		var i := int((tc as Object).get("card_sel"))
		if i >= 0 and i < deck.hand.size():
			return String(deck.hand[i])
	return ""

## Steady area-of-effect outline (no fill pulse, no blink): circle / cone / line / single reach, or a ring round the
## hero for a buff. Colour = the card's own (all <= 246), 55 % alpha, 1 px.
func _draw_aoe_preview() -> void:
	var id := preview_card()
	var c: Dictionary = GameData.cards.get(id, {})
	if c.is_empty() or not String(c.get("kind", "")) in ["shape", "buff"]:
		return
	var col := Color(String(c.get("color", "#f1e4c4")), 0.55)
	if String(c.kind) == "buff":
		draw_arc(Vector2.ZERO, 18.0, 0.0, TAU, 32, col, 1.0)
		return
	var a := Spells.area(self, c)
	var o: Vector2 = (a.origin as Vector2) - global_position
	match String(a.aoe):
		"self_circle", "target_circle":
			draw_arc((a.center as Vector2) - global_position, float(a.radius), 0.0, TAU, 40, col, 1.0)
			draw_circle((a.center as Vector2) - global_position, float(a.radius), Color(col, 0.08))
		"cone":
			var dx := float(a.dir)
			var h := float(a.half_angle)
			var r := float(a.reach)
			var p1 := o + Vector2(cos(h) * dx, -sin(h)) * r
			var p2 := o + Vector2(cos(h) * dx, sin(h)) * r
			draw_line(o, p1, col, 1.0)
			draw_line(o, p2, col, 1.0)
			var a0 := -h if dx > 0 else PI - h
			draw_arc(o, r, a0, a0 + 2.0 * h, 16, col, 1.0)
		"line":
			var x0 := o.x if a.dir > 0 else o.x - float(a.reach)
			draw_rect(Rect2(Vector2(x0, o.y - float(a.width) * 0.5), Vector2(float(a.reach), float(a.width))), col, false, 1.0)
		_:
			var x1 := o.x if a.dir > 0 else o.x - float(a.reach)
			draw_rect(Rect2(Vector2(x1, o.y - 16.0), Vector2(float(a.reach), 32.0)), col, false, 1.0)

func _draw() -> void:
	var f := float(facing)
	if state == S.DEAD:
		draw_rect(Rect2(-8, 8, 16, 5), Color(0.3, 0.3, 0.35, 0.8))
		return
	if mounted_id != "":
		Companions.draw_mount(self, mounted_id, facing, absf(velocity.x) > 1.0)
	_draw_aoe_preview()
	var dust := RaidPiece.strip("res://assets/fx/gear/fx_dust_puff.png")
	for pf: Dictionary in puffs:   # Squid's 3-frame dust puff (12 fps, ~0.25 s, never brightens), pivot bottom centre
		var at: Vector2 = (pf.at as Vector2) - global_position
		if dust:
			var fr := clampi(int((0.25 - float(pf.t)) * 12.0), 0, 2)
			draw_texture_rect_region(dust, Rect2(at - Vector2(16, 29), Vector2(32, 32)), Rect2(fr * 32, 0, 32, 32))
		else:
			for k in 3:
				draw_rect(Rect2(at + Vector2(-6 + k * 4, -2 - (k % 2) * 2), Vector2(3, 3)), Color(0.78, 0.72, 0.64, 0.5))
	if grapple_on:   # Squid's vine: the segment tiled along the line (steady, no sway) + the thorn hook at the anchor
		var o := Vector2(0, -6)
		var tip := World.cell_center(grapple_cell) - global_position
		var seg := RaidPiece.strip("res://assets/fx/gear/fx_grapple_vine_seg.png")
		var hook := RaidPiece.strip("res://assets/fx/gear/fx_grapple_vine_tip.png")
		var ln := (tip - o).length()
		if seg and hook and ln > 8.0:
			draw_set_transform(o, (tip - o).angle(), Vector2.ONE)
			var x := 0.0
			while x < ln - 6.0:
				var w := minf(32.0, ln - 6.0 - x)
				draw_texture_rect_region(seg, Rect2(x, -4, w, 8), Rect2(0, 0, w, 8))
				x += 32.0
			draw_texture_rect_region(hook, Rect2(ln - 6.0, -8, 16, 16), Rect2(0, 0, 16, 16))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_line(o, tip, Color("#5e8a4a"), 1.0)

	if state == S.DODGE:   # afterimages: shape cue, low alpha
		for i in 3:
			draw_rect(Rect2(Vector2(-5 - f * (6 + i * 6), -13), Vector2(10, 26)), Color(0.6, 0.8, 1.0, 0.14 - i * 0.04))
	if state == S.ATTACK and attack_phase() == "active":
		var reach: float = _attack_data()[4]
		var arc := Color(1, 0.95, 0.8, 0.85) if not attack_is_heavy else Color(1, 0.7, 0.35, 0.9)
		var a0 := -PI * 0.5 if f > 0 else PI * 0.5
		draw_arc(Vector2(f * (5.0 + reach * 0.5), -1), reach * 0.5, a0, a0 + PI, 8, arc, 2.0)
	if state == S.PARRY:   # guard bracket shape (not colour-only)
		var px := f * 9.0
		draw_line(Vector2(px, -12), Vector2(px + f * 3, -6), Color("#ffe08a"), 2.0)
		draw_line(Vector2(px + f * 3, -6), Vector2(px + f * 3, 6), Color("#ffe08a"), 2.0)
		draw_line(Vector2(px + f * 3, 6), Vector2(px, 12), Color("#ffe08a"), 2.0)
	if state == S.CAST and cast_id != "":
		var col := Color(String(GameData.cards.get(cast_id, {}).get("color", "#ffffff")))
		var top := Vector2(0, -50)
		draw_rect(Rect2(top + Vector2(-4, -5), Vector2(8, 10)), col)
		draw_rect(Rect2(top + Vector2(-4, -5), Vector2(8, 10)), Color.WHITE, false, 1.0)
		var to_cue := cue_time() - state_t
		if to_cue > -cue_window():
			var r := 5.0 + maxf(to_cue, 0.0) * 40.0
			var in_win := absf(to_cue) <= cue_window()
			draw_arc(top, r, 0, TAU, 16, Color.WHITE if in_win else Color(1, 1, 1, 0.5), 2.0 if in_win else 1.0)
		# palm glyph: Squid's cast clip opens the near palm at doll-frame (44, 30) on frames 2-4
		var fr: int = doll.current_frame() if doll else 0
		if fr >= 2 and fr <= 4:
			var palm := cast_glyph_anchor()
			var gs := 2.0 + float(fr - 1)
			draw_colored_polygon(PackedVector2Array([palm + Vector2(0, -gs), palm + Vector2(gs, 0), palm + Vector2(0, gs), palm + Vector2(-gs, 0)]), Color(col, 0.9))
			draw_arc(palm, gs + 2.0, 0, TAU, 12, Color(1, 1, 1, 0.6), 1.0)

## Doll frame point (44, 30) -> player local space (doll at (0, 13), pivot (32, 56)), mirrored by facing.
func cast_glyph_anchor() -> Vector2:
	var d := Vector2(44, 30) - Vector2(HeroLayers.PIVOT)
	return Vector2(float(facing) * d.x, 13.0 + d.y)

# --- liquids ---------------------------------------------------------------
const BREATH_MAX := 10.0
const SWIM_SPEED_MULT := 0.58
var breath := BREATH_MAX
var in_water := false
var head_submerged := false
var liquid_contact := 0
var burning_t := 0.0
var _drown_t := 0.0
var _burn_t := 0.0
var _swim_exit := false

func head_under(l: Liquids) -> bool:
	return l.at_point(global_position + Vector2(0, -SIZE.y * 0.5 + 3.0)) == Liquids.WATER

func breath_visible() -> bool:
	return state != S.DEAD and head_submerged

func _liquid_damage(amount: float, label: String, col: Color) -> void:
	hp = maxf(hp - amount, 0.0)
	hp_changed.emit(hp, max_hp)
	feedback.emit("%s -%d" % [label, int(amount)], col, global_position + Vector2(0, -22))
	if hp <= 0.0:
		_die()

func tick_liquids(delta: float) -> void:
	if world == null or world.liquids == null:
		return
	var l := world.liquids
	l.ensure()
	if state == S.DEAD:
		in_water = false
		head_submerged = false
		liquid_contact = 0
		breath = BREATH_MAX
		burning_t = 0.0
		return
	var water_n := 0
	var lava := false
	var low_water := Vector2.INF
	for i in 5:
		var pt := global_position + Vector2(0, -SIZE.y * 0.5 + 2.0 + float(i) * (SIZE.y - 4.0) / 4.0)
		var k := l.at_point(pt)
		if k == Liquids.WATER:
			water_n += 1
			low_water = pt
		elif k == Liquids.LAVA:
			lava = true
	var contact := Liquids.LAVA if lava else (Liquids.WATER if water_n > 0 else 0)
	var fx = null
	if contact != liquid_contact or contact == Liquids.LAVA:
		if is_inside_tree():
			fx = preload("res://scripts/systems/contact_fx.gd").of(world)
	if contact != liquid_contact:
		if contact == Liquids.WATER and fx:
			fx.burst("splash", Vector2(global_position.x, l.surface_y(World.to_cell(low_water))))
			Sfx.cue("water_splash")
		elif liquid_contact == Liquids.WATER and contact == 0 and fx and is_inside_tree():
			var below := World.to_cell(global_position + Vector2(0, SIZE.y * 0.5 + 4))
			if l.kind(below) == Liquids.WATER:
				fx.burst("splash", Vector2(global_position.x, l.surface_y(below)))
	liquid_contact = contact
	# Shallow puddles are wading water: the hero can still walk and jump normally.
	in_water = l.at_point(global_position + Vector2(0, SIZE.y * 0.5 - 12.0)) == Liquids.WATER or head_under(l)

	head_submerged = l.at_point(global_position + Vector2(0, -SIZE.y * 0.5 + 3.0)) == Liquids.WATER
	if head_submerged:
		breath = maxf(0.0, breath - delta)
		if breath <= 0.0:
			_drown_t += delta
			if _drown_t >= 1.0:
				_drown_t -= 1.0
				_liquid_damage(5.0, "Drowning", Color("#8fd3ff"))
	else:
		breath = BREATH_MAX
		_drown_t = 0.0
	if lava:
		if burning_t <= 0.0:
			_burn_t = 0.5   # first touch burns immediately
		burning_t = 1.5
		_burn_t += delta
		if _burn_t >= 0.5:
			_burn_t = 0.0
			if fx:
				fx.burst("lava", global_position)
			_liquid_damage(8.0, "Burning", Color("#ff9a3c"))
	elif burning_t > 0.0:
		burning_t = 0.0 if contact == Liquids.WATER else maxf(0.0, burning_t - delta)
		_burn_t = 0.0
	if in_water:
		fall_peak_y = global_position.y

func _swim(delta: float) -> void:
	if not in_water:
		return
	var l := world.liquids
	var c := World.to_cell(global_position)
	if l.kind(c) != Liquids.WATER:
		c = World.to_cell(global_position + Vector2(0, SIZE.y * 0.5 - 2.0))
	if l.kind(c) != Liquids.WATER:
		c = World.to_cell(global_position + Vector2(0, -SIZE.y * 0.25))
	if l.kind(c) != Liquids.WATER:
		return
	var sy := l.surface_y(c)
	var want := clampf((sy + 8.0 - global_position.y) * 4.0, -70.0, 55.0)
	var control := state in [S.FREE, S.ATTACK, S.CAST]
	if control and _held("jump"):
		want = -125.0
		jumping = false
		# Near the surface, rise past it enough to climb out onto a bank.
		if global_position.y <= sy + 5.0:
			want = -220.0
			_swim_exit = true
	elif control and _held("move_down"):
		want = 105.0
	else:
		_swim_exit = false
	if _swim_exit and control and _held("jump") and velocity.y < -125.0:
		want = minf(want, velocity.y)
	gliding = false
	clinging = false
	velocity.y = move_toward(velocity.y, want, (1800.0 if velocity.y > 100.0 else 480.0) * delta)
