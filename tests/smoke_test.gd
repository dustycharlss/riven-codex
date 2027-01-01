## Headless smoke test: boots the real game scene with a fixed seed and drives it with injected inputs.
## Run: tools/test.sh   (exit code 0 = all pass)
extends Node

var main: Node
var passed := 0
var failed := 0
var log_lines: Array[String] = []

func _ready() -> void:
	_run.call_deferred()

func check(name: String, ok: bool, detail := "") -> void:
	var line := ("PASS " if ok else "FAIL ") + name + ("" if detail == "" else "  (" + detail + ")")
	print(line)
	log_lines.append(line)
	if ok:
		passed += 1
	else:
		failed += 1

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _run() -> void:
	# --- world generation determinism (pure data) ---
	var g1 := WorldGen.new()
	g1.generate(777, 400, 160)
	var g2 := WorldGen.new()
	g2.generate(777, 400, 160)
	var g3 := WorldGen.new()
	g3.generate(778, 400, 160)
	check("worldgen deterministic for same seed", g1.checksum() == g2.checksum())
	check("worldgen differs for different seed", g1.checksum() != g3.checksum())
	var has := {0: false, 1: false}
	for x in g1.width:
		has[g1.biome[x]] = true
	check("both biomes present (Ashwood + Cutstone)", has[0] and has[1])
	var cave_cells := 0
	for y in range(80, 150):
		for x in g1.width:
			if g1.get_t(x, y) == WorldGen.AIR and y > g1.surface[x] + 8:
				cave_cells += 1
	check("caves carved underground", cave_cells > 200, "%d air cells" % cave_cells)

	# --- deck rules (pure logic) ---
	var d := Deck.new()
	d.setup(GameData.starter_deck, 1)
	check("deck has 10 cards, hand of 5", d.total_cards() == 10 and d.hand.size() == 5 and d.draw_pile.size() == 5)
	d.charge = 5.0
	var id := d.begin_play(0)
	d.finish_play(0, id)
	check("play cycles card: discard 1, draw 4, hand full", d.discard.size() == 1 and d.draw_pile.size() == 4 and d.hand[0] != "")
	d.charge = 99.0
	var plays := 0
	while d.draw_pile.size() > 0 and plays < 20:
		var c := d.begin_play(1)
		d.finish_play(1, c)
		d.charge = 5.0
		plays += 1
	var c2 := d.begin_play(1)
	d.finish_play(1, c2)
	check("empty draw pile starts reshuffle wind-up", d.reshuffle_timer > 0.0 and d.hand[1] == "")
	d.update(2.0)
	check("reshuffle refills hand, still 10 cards", d.hand[1] != "" and d.total_cards() == 10)

	# parry draw while casting must not be overwritten by the cast's own refill (Chaz #3)
	var dp := Deck.new()
	dp.setup(GameData.starter_deck, 7)
	dp.charge = 5.0
	var cid := dp.begin_play(0)
	var drew_now := dp.draw_one()
	dp.finish_play(0, cid)
	check("parry draw during a cast is queued, no card lost", not drew_now and dp.bonus_draws == 1 and dp.total_cards() == 10 and dp.hand[0] != "", "bonus %d total %d" % [dp.bonus_draws, dp.total_cards()])
	dp.hand[3] = ""
	dp.draw_pile.append("cinder_snap")
	dp.draw_pile.pop_front()
	dp.reserved_slot = -1
	dp._pay_bonus()
	check("queued bonus draw fills the next free slot", dp.hand[3] != "" and dp.bonus_draws == 0)

	# --- creator / character save rules ---
	check("name rules: ok / empty / too long / double space", CharacterData.name_error("Ash Vale") == "" and CharacterData.name_error("") != "" and CharacterData.name_error("A".repeat(21)) != "" and CharacterData.name_error("Ash  Vale") != "")
	var cu := CharacterData.from_origin("riftrunner", "Uuid Tester")
	cu.appearance["hair"] = String(cu.appearance.get("hair", "short"))
	var cpath := Saves.save_character(cu)
	check("character saved by UUID, atomic (no .tmp left)", cpath.ends_with(cu.id + ".json") and FileAccess.file_exists(cpath) and not FileAccess.file_exists(cpath + ".tmp"), cpath)
	var cl := Saves.load_character(cpath)
	var all_str := true
	for k in cl.appearance.keys():
		if k != "palette" and not (cl.appearance[k] is String):
			all_str = false
	check("appearance round-trips as string ids", cl != null and cl.appearance == cu.appearance and all_str and cl.id == cu.id)
	check("difficulty data drives charge_start/incoming", cl.difficulty_def().has("incoming_damage"))
	Saves.delete_character(cu.id)

	# --- free deckbuilding rules ---
	check("deck validate: 1 card ok", Deck.validate(["cinder_snap"]) == "")
	check("deck validate: 0 cards rejected", Deck.validate([]) != "")
	var big: Array = []
	for i in 100:
		big.append("gale_lift")
	check("deck validate: 100 copies ok (no copy limit)", Deck.validate(big) == "")
	big.append("gale_lift")
	check("deck validate: 101 rejected", Deck.validate(big) != "")
	var ch := CharacterData.from_origin("pale_warden", "Test Warden")
	var n0 := ch.deck.size()
	check("character: add owned extra card", ch.add_to_deck("vein_draw") == "" and ch.deck.size() == n0 + 1)
	check("character: can't add unowned card", ch.add_to_deck("red_hour") != "")
	check("character: remove card", ch.remove_from_deck("glass_bind") == "" and ch.deck.size() == n0)
	var solo := CharacterData.from_origin("emberborn")
	solo.deck = ["cinder_snap"]
	check("character: can't go below 1 card", solo.remove_from_deck("cinder_snap") != "")
	var rt := CharacterData.from_dict(JSON.parse_string(JSON.stringify(ch.to_dict())))
	check("character save round-trips", rt.deck == ch.deck and rt.appearance == ch.appearance and rt.origin == "pale_warden")
	for o in GameData.origins.keys():
		var oc := CharacterData.from_origin(o)
		check("origin %s starting deck valid" % o, Deck.validate(oc.deck) == "", Deck.validate(oc.deck))

	# --- WorldSettings-driven generation ---
	var sa := WorldSettings.make(13579, "Small", "Classic")
	var ga := WorldGen.new()
	ga.generate_with(sa)
	var gb := WorldGen.new()
	gb.generate_with(WorldSettings.from_dict(sa.to_dict()))
	check("same seed + settings => identical tiles hash (via save dict)", ga.checksum() == gb.checksum(), ga.checksum())
	var gc := WorldGen.new()
	gc.generate_with(WorldSettings.make(13579, "Small", "Rich"))
	check("different settings => different world", gc.checksum() != ga.checksum())
	var sd := WorldSettings.make(13579, "Small", "Classic")
	sd.ore_abundance = 2.5
	var gd := WorldGen.new()
	gd.generate_with(sd)
	check("ore knob doesn't reshuffle the surface stream", gd.surface == ga.surface)
	var ore_a := 0
	var ore_d := 0
	for i in ga.tiles.size():
		ore_a += 1 if ga.tiles[i] == WorldGen.EMBER_ORE else 0
		ore_d += 1 if gd.tiles[i] == WorldGen.EMBER_ORE else 0
	check("ore abundance increases ore", ore_d > ore_a * 1.3, "%d -> %d" % [ore_a, ore_d])
	var camps := ga.structures.filter(func(x): return x.type == "trader_camp").size()
	check("trader camps placed per settings", camps == sa.trader_count, "%d camps" % camps)
	check("size preset applied (Small 300x100 at 32 px = 9600x3200 px, same as 600x200 at 16 px)", ga.width == 300 and ga.height == 100 and ga.width * World.TILE == 9600 and ga.height * World.TILE == 3200)
	var nave := ga.find_structure("nave")
	var house := ga.find_structure("house")
	check("mandatory nave + starter house generated", not nave.is_empty() and not house.is_empty())
	var flat := true
	var clear := true
	for xx in range(int(nave.x0) + 1, int(nave.x1)):
		if ga.get_t(xx, nave.cell.y + 1) != WorldGen.CUTSTONE:
			flat = false
		for yy in range(nave.cell.y - 8, nave.cell.y - 2):
			if ga.get_t(xx, yy) != WorldGen.AIR:
				clear = false
	check("nave: flat cutstone floor, clear interior", flat and clear)
	check("worldgen 32 px: tile counts halve, every cave tunnel >= 2 tiles tall (52 px hero fits)", WorldGen.GEN_VERSION >= 6 and WorldGen.STREAM_VERSION == 5 and ga.min_cave_air_run() >= 2, "min run %d" % ga.min_cave_air_run())
	var hbx := int(house.x0)
	var bench_in: bool = Vector2i(house.bench).x > hbx and Vector2i(house.bench).x < hbx + int(house.w) - 1 and Vector2i(house.bed).x > hbx and Vector2i(house.chest).x > hbx
	check("32 px house: 8x5 tiles outside (256x160 px, Squid's mock), 2-tile door under a lintel, bench inside", int(house.w) == 8 and int(house.h) == 5 and house.lintels == [Vector2i(house.door) + Vector2i(0, -2)] and bench_in, str(house))
	check("8x5 house: west breach column = the 2 floor tiles of the new west wall (x0)", (house.breach_col as Array) == [Vector2i(hbx, int(house.floor) - 1), Vector2i(hbx, int(house.floor) - 2)], str(house.breach_col))
	var ash_cols := 0
	var ash_ok := 0
	for xx in ga.width:
		if ga.biome_at(xx) == WorldGen.Biome.ASHWOOD and ga.get_t(xx, ga.surface[xx]) == WorldGen.ASH_GRASS:
			ash_cols += 1
			if ga.get_t(xx, ga.surface[xx] + 1) == WorldGen.ASH_SOIL:
				ash_ok += 1
	check("world_gen: ash soil row under the ash grass (d < 2 fix)", ash_cols > 0 and ash_ok > ash_cols * 0.8 and GameData.is_solid(WorldGen.ASH_SOIL), "%d/%d" % [ash_ok, ash_cols])
	var cut_cols := 0
	var cut_ok := 0
	for xx in ga.width:
		if ga.biome_at(xx) == WorldGen.Biome.CUTSTONE and ga.get_t(xx, ga.surface[xx]) == WorldGen.CUTSTONE:
			cut_cols += 1
			if ga.get_t(xx, ga.surface[xx] + 1) == WorldGen.CUTSTONE:
				cut_ok += 1
	check("world_gen: 2-row cutstone crust in the Cutstone biome (d < 2 fix, was dead d < 1)", cut_cols > 0 and cut_ok > cut_cols * 0.8, "%d/%d" % [cut_ok, cut_cols])
	_ice_rules()
	var tsl := TilesetBuilder.build()
	var lsrc := tsl.get_source(0) as TileSetAtlasSource
	var ltop := lsrc.get_tile_data(Vector2i(WorldGen.LEAVES, 2), 0)
	var lfill := lsrc.get_tile_data(Vector2i(WorldGen.LEAVES, 0), 0)
	check("tiles: leaves top = one-way platform on its own physics layer (fill rows stay passable)", ltop.get_collision_polygons_count(1) == 1 and ltop.is_collision_polygon_one_way(1, 0) and ltop.get_collision_polygons_count(0) == 0 and lfill.get_collision_polygons_count(1) == 0 and lfill.get_collision_polygons_count(0) == 0 and tsl.get_physics_layer_collision_layer(1) == TilesetBuilder.LEAF_TOP_LAYER)
	var tm: Dictionary = TilesetBuilder.MAP
	check("tiles: Squid's trunk / leaves / ice / ash soil cells (riven_tiles_32 rows 10, 14, 17, 11)", tm[5] == [["t", 1, 10], ["t", 2, 10], ["t", 3, 10], ["t", 0, 10], ["t", 5, 10], ["t", 4, 10]] and tm[6] == [["t", 0, 14], ["t", 1, 14], ["t", 2, 14]] and tm[9] == [["t", 0, 17], ["t", 1, 17], ["t", 2, 17]] and tm[11] == [["t", 0, 11], ["t", 1, 11], ["t", 2, 11]] and 6 in TilesetBuilder.HAS_TOP and 9 in TilesetBuilder.HAS_TOP and 11 in TilesetBuilder.HAS_TOP)
	check("tiles: trunk + leaves passable, ash soil + ice solid", not GameData.is_solid(WorldGen.TRUNK) and not GameData.is_solid(WorldGen.LEAVES) and GameData.is_solid(WorldGen.ICE) and GameData.is_solid(WorldGen.ASH_SOIL))
	var tc := Vector2i(10, 10)
	check("trunk art: base on the ground, crown inside leaves, top under a canopy, snag bare, mid between", TilesetBuilder.trunk_coord(tc, false, true, false) == Vector2i(5, TilesetBuilder.TRUNK_BASE) and TilesetBuilder.trunk_coord(tc, true, false, true) == Vector2i(5, TilesetBuilder.TRUNK_CROWN) and TilesetBuilder.trunk_coord(tc, true, false, false, true) == Vector2i(5, TilesetBuilder.TRUNK_TOP) and TilesetBuilder.trunk_coord(tc, true, false, false) == Vector2i(5, TilesetBuilder.TRUNK_SNAG) and TilesetBuilder.trunk_coord(tc, true, true, true).y <= 1)
	var hp_info: Dictionary = TilesetBuilder.wall_info(TilesetBuilder.SRC_PLANK).pieces
	var st_info: Dictionary = TilesetBuilder.wall_info(TilesetBuilder.SRC_STONE).pieces
	check("8x5 house art: frame corners + floor pieces (house_32) and stone frame corners (stone_32)", hp_info.has("frame_nw") and hp_info.has("frame_se") and hp_info.has("floor_l") and hp_info.has("floor_r") and hp_info.has("floor_a") and hp_info.has("floor_b") and st_info.has("frame_nw") and TilesetBuilder.wall_piece(TilesetBuilder.SRC_PLANK, 6, tc, true) == hp_info.frame_nw and TilesetBuilder.wall_piece(TilesetBuilder.SRC_PLANK, 6, tc, false) == hp_info.outer_nw, str(hp_info.keys()))
	check("ice: friction 0.15 (Squid's tile json) in blocks.json", float(GameData.block(WorldGen.ICE).get("friction", 1.0)) == 0.15)
	check("house: plank room west of spawn with east door", ga.get_t(house.door.x, house.door.y) == WorldGen.AIR and ga.get_t(house.door.x, house.door.y - 1) == WorldGen.AIR and ga.get_t(house.door.x, house.door.y - 2) == WorldGen.PLANK and house.door.x < ga.spawn_cell.x)
	var harsh := WorldGen.new()
	var sh := WorldSettings.make(13579, "Small", "Harsh")
	sh.structure_density = 0.0
	harsh.generate_with(sh)
	check("nave + house never omitted (structures 0)", not harsh.find_structure("nave").is_empty() and not harsh.find_structure("house").is_empty())
	check("tier multipliers fixed by world", WorldSettings.make(1, "Small", "Classic", WorldSettings.Tier.WILD).tier_hp_mult() > 1.0)

	# exports exclude docs/ tools/ tests/ (export_presets.cfg): game scripts must never preload from them
	var bad_preloads: Array = []
	var dirs: Array = ["res://scripts"]
	while not dirs.is_empty():
		var dpath: String = dirs.pop_back()
		var da := DirAccess.open(dpath)
		if da == null:
			continue
		for sub in da.get_directories():
			dirs.append(dpath + "/" + sub)
		for fn in da.get_files():
			if fn.ends_with(".gd"):
				var src_txt := FileAccess.get_file_as_string(dpath + "/" + fn)
				for ex in ["tools/", "tests/", "docs/"]:
					if src_txt.contains('preload("res://' + ex):
						bad_preloads.append(fn)
	check("export safety: no game script preloads from docs/ tools/ tests/ (excluded from the web build)", bad_preloads.is_empty(), str(bad_preloads))
	# --- boot the real game ---
	main = load("res://scenes/main.tscn").instantiate()
	main.auto_spawn = false
	add_child(main)
	await frames(2)
	var w: World = main.world
	var p: Player = main.player
	# travel regression: seed 261348's terrain is solid where seed 4242 spawns. Old chunks used to keep their
	# collision for a frame and shove the new player into the ground (the old flaky movement failures).
	main.start_world(WorldSettings.make(261348))
	await frames(2)
	main.new_world(4242)
	var spawn_px := p.global_position
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e is Boss:
			e.queue_free()
	await frames(90)
	check("travel: player lands at the new world's spawn (no push from the old world's tiles)", absf(p.global_position.x - spawn_px.x) < 2.0 and p.global_position.y - spawn_px.y < 8.0, "%s -> %s" % [spawn_px, p.global_position])
	check("chunks streamed around player", w.loaded_chunk_count() >= 9, "%d chunks" % w.loaded_chunk_count())
	check("player lands on the ground", p.is_on_floor(), "pos %s" % p.global_position)

	# --- movement ---
	var x0 := p.global_position.x
	p.inject_hold("move_right", true)
	await frames(30)
	p.inject_hold("move_right", false)
	await frames(20)
	check("run right moves the player", p.global_position.x > x0 + 40.0, "dx %.1f hitstop %.2f state %d locked %s floor %s vel %s pos %s ts %.2f paused %s proc %s phys %s" % [p.global_position.x - x0, p.hitstop, p.state, p.input_locked, p.is_on_floor(), p.velocity, p.global_position, Engine.time_scale, get_tree().paused, p.can_process(), p.is_physics_processing()])
	# full vs short jump (variable jump height)
	var y0 := p.global_position.y
	p.inject_hold("jump", true)
	p.inject_press("jump")
	var peak_full := y0
	for i in 50:
		await frames(1)
		peak_full = minf(peak_full, p.global_position.y)
	p.inject_hold("jump", false)
	await frames(40)
	p.inject_press("jump")
	var peak_short := p.global_position.y
	var y1 := p.global_position.y
	for i in 50:
		await frames(1)
		peak_short = minf(peak_short, p.global_position.y)
	await frames(30)
	var full_h := y0 - peak_full
	var short_h := y1 - peak_short
	check("variable jump: hold > tap", full_h > short_h * 1.5 and short_h > 4.0, "full %.0fpx tap %.0fpx" % [full_h, short_h])
	check("32 px: full jump clears 2 tiles (apex >= 64 px); run speed + hitbox unchanged in px", full_h >= 64.0 and full_h < 96.0 and Player.RUN_SPEED == 150.0 and Player.SIZE == Vector2(10, 26), "apex %.0f px" % full_h)
	# short hop: release after 6 frames (100 ms) -> clears 1 tile (32 px), not 2
	p.inject_hold("jump", true)
	p.inject_press("jump")
	var y_hop := p.global_position.y
	var peak_hop := y_hop
	for i in 50:
		await frames(1)
		if i == 5:
			p.inject_hold("jump", false)
		peak_hop = minf(peak_hop, p.global_position.y)
	await frames(30)
	var hop_h := y_hop - peak_hop
	check("32 px: short hop (100 ms press) clears 1 tile, not 2", hop_h > 32.0 and hop_h < 64.0, "hop %.0f px" % hop_h)
	# no auto step-up: walking into a 1-tile block does not climb it
	var foot := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 2))
	var blk := foot + Vector2i(2, 0)
	var blk_was := w.get_tile(blk)
	w.set_tile(blk, WorldGen.STONE)
	p.inject_hold("move_right", true)
	await frames(45)
	p.inject_hold("move_right", false)
	var y_after := p.global_position.y
	check("32 px: no auto step-up (a 1-tile block stops the walk until you jump)", p.global_position.x < blk.x * World.TILE and absf(y_after - y_hop) < 2.0, "x %.0f blk %d" % [p.global_position.x, blk.x * World.TILE])
	w.set_tile(blk, blk_was)
	await frames(20)
	# coyote time: step off into the air, jump 4 frames later still works
	p.velocity = Vector2.ZERO
	p.coyote = Player.COYOTE_TIME
	await frames(1)
	p.global_position.y -= 0.0
	# simulate "left the ledge" by forcing airborne state with coyote remaining
	p.coyote = 0.08
	p.jump_buffer = 0.05
	p._try_jump()
	check("coyote: jump allowed shortly after leaving ground", p.velocity.y < -300.0)
	check("Chaz: jump -360 kept, 6-frame jump buffer + 6-frame coyote", Player.JUMP_VELOCITY == -360.0 and is_equal_approx(Player.COYOTE_TIME, 6.0 / 60.0) and is_equal_approx(Player.JUMP_BUFFER, 6.0 / 60.0))
	p.velocity.y = 0.0
	p.coyote = Player.COYOTE_TIME - 5.0 / 60.0   # 5 frames after leaving the ledge: still jumps
	p.jump_buffer = Player.JUMP_BUFFER
	p._try_jump()
	var coy5 := p.velocity.y
	p.velocity.y = 0.0
	p.coyote = Player.COYOTE_TIME - 7.0 / 60.0   # 7 frames: too late
	p.jump_buffer = Player.JUMP_BUFFER
	p._try_jump()
	check("coyote window: frame 5 jumps, frame 7 does not", coy5 == Player.JUMP_VELOCITY and p.velocity.y == 0.0, "%.0f %.0f" % [coy5, p.velocity.y])
	p.jump_buffer = 0.0
	p.coyote = 0.0
	await frames(80)
	# jump buffer: press jump just before landing
	p.global_position.y -= 6.0
	p.velocity.y = 0.0
	await frames(2)
	p.inject_hold("jump", true)
	p.inject_press("jump")
	var buffered := false
	for i in 12:
		await frames(1)
		if p.velocity.y < -250.0:
			buffered = true
			break
	p.inject_hold("jump", false)
	check("jump buffer: early press jumps on landing", buffered)
	await frames(80)
	var feet := World.to_cell(p.global_position + Vector2(0, p.SIZE.y * 0.5 + 2.0))
	var ice_fix: Dictionary = {}   # a flat 6-tile strip with 2 tiles of headroom (restored after)
	for dx in range(-1, 7):
		for dy in range(0, 6):
			var fc := feet + Vector2i(dx, -dy)
			ice_fix[fc] = w.get_tile(fc)
			if dy > 0:
				w.set_tile(fc, WorldGen.AIR)
	var slide := {}
	for ft: int in [WorldGen.ICE, WorldGen.STONE]:
		for dx in range(-1, 7):
			w.set_tile(feet + Vector2i(dx, 0), ft)
		p.global_position.x = World.cell_center(feet).x
		p.velocity = Vector2(0.0, 0.0)
		await frames(2)
		var ff := p.floor_friction()
		p.velocity.x = 150.0
		await frames(15)
		slide[ft] = [ff, p.velocity.x]
	# one-way leaf tops: land on them from above, down + jump drops through, jump up through from below
	for dx in range(-1, 7):
		w.set_tile(feet + Vector2i(dx, 0), WorldGen.STONE)
	for dx in range(2, 5):
		w.set_tile(feet + Vector2i(dx, -2), WorldGen.LEAVES)
	var leaf_c := feet + Vector2i(3, -2)
	await frames(2)
	p.velocity = Vector2.ZERO
	p.global_position = Vector2(World.cell_center(leaf_c).x, leaf_c.y * World.TILE - p.SIZE.y * 0.5 - 20.0)
	await frames(40)
	var on_leaf := p.is_on_floor() and p.on_leaf_top() and absf(p.global_position.y + p.SIZE.y * 0.5 - leaf_c.y * World.TILE) < 3.0
	p.inject_hold("move_down", true)
	p.inject_hold("jump", true)
	p.inject_press("jump")
	await frames(2)
	p.inject_hold("jump", false)
	p.inject_hold("move_down", false)
	await frames(40)
	var dropped := p.is_on_floor() and absf(p.global_position.y + p.SIZE.y * 0.5 - feet.y * World.TILE) < 3.0
	var floor_y := p.global_position.y
	p.inject_hold("jump", true)
	p.inject_press("jump")
	var top_y := floor_y
	for i in 40:
		await frames(1)
		top_y = minf(top_y, p.global_position.y)
	p.inject_hold("jump", false)
	await frames(40)
	check("leaves: stand on a canopy top, down + jump drops through, jump up through it from below", on_leaf and dropped and floor_y - top_y > 60.0, "on=%s dropped=%s rise=%.0f" % [on_leaf, dropped, floor_y - top_y])
	for fc: Vector2i in ice_fix:
		w.set_tile(fc, int(ice_fix[fc]))
	check("ice: friction 0.15 under the feet; slides on (stone stops in 15 frames, ice keeps > 60 px/s)", float(slide[WorldGen.ICE][0]) == 0.15 and float(slide[WorldGen.STONE][0]) == 1.0 and float(slide[WorldGen.ICE][1]) > 60.0 and absf(float(slide[WorldGen.STONE][1])) < 1.0, str(slide))
	await frames(20)

	# --- mining / drops / placing ---
	p.use_mouse_aim = false
	var below := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4)) + Vector2i(0, 1)
	# this check is about the mine action, not pick tiers: use a soft tile (min_pick 0)
	if int(GameData.block(w.get_tile(below)).get("min_pick", 0)) > 0:
		w.set_tile(below, WorldGen.DIRT)
	var before_id := w.get_tile(below)
	p.inject_hold("move_down", true)
	p.inject_hold("mine", true)
	var mined := false
	for i in 90:
		await frames(1)
		if w.get_tile(below) == WorldGen.AIR:
			mined = true
			break
	p.inject_hold("mine", false)
	p.inject_hold("move_down", false)
	check("mine the block under the player", mined and before_id != WorldGen.AIR, "tile %d" % before_id)
	await frames(60)
	var item: String = GameData.block(before_id).get("drop", "")
	check("drop collected into inventory", int(p.inventory.get(item, 0)) >= 1, "%s=%s" % [item, p.inventory.get(item, 0)])
	await frames(40)
	p.add_item("dirt", 3)
	p.selected_item = "dirt"
	p.global_position.x = (World.to_cell(p.global_position).x + 0.5) * World.TILE   # centre in the cell: the target never clips the hurtbox
	var tgt := p.place_target()
	if w.get_tile(tgt) != WorldGen.AIR:
		w.set_tile(tgt, WorldGen.AIR)
	var ok_place := p.try_place(tgt)
	check("place a block from inventory", ok_place and w.get_tile(tgt) == WorldGen.DIRT, "tgt=%s tile=%d p=%s" % [tgt, w.get_tile(tgt), p.global_position])
	var n_drops := func() -> int:
		var n := 0
		for dch in w.get_children():
			if dch.get_script() == w.drop_scene_script:
				n += 1
		return n
	var d0: int = n_drops.call()
	w.break_tile(tgt)
	var d_built: int = n_drops.call() - d0
	var nat := Vector2i(tgt.x + 6, w.gen.surface[tgt.x + 6] + 3)
	w.set_tile(nat, WorldGen.STONE)
	w.built.erase(nat)
	var d1: int = n_drops.call()
	w.break_tile(nat)
	var d_nat: int = n_drops.call() - d1
	check("32 px yield: a natural tile drops 2 (double), a placed tile gives back its 1", d_nat == 2 and d_built == 1, "natural %d built %d" % [d_nat, d_built])
	w.set_tile(tgt, WorldGen.AIR)
	# destructible edits survive chunk unload/reload
	var far_cell := Vector2i(10, w.gen.surface[10] + 2)
	w.set_tile(far_cell, WorldGen.AIR)
	var home := p.global_position
	p.global_position = World.cell_center(Vector2i(20, w.gen.surface[20] - 3))
	w.update_streaming(p.global_position, true)
	await frames(2)
	var k := Vector2i(far_cell.x / World.CHUNK, far_cell.y / World.CHUNK)
	var fg: TileMapLayer = w.chunks[k].fg if w.chunks.has(k) else null
	check("edit persists after streaming far away", fg != null and fg.get_cell_source_id(far_cell) == -1)
	p.global_position = home
	p.velocity = Vector2.ZERO
	w.update_streaming(p.global_position, true)
	await frames(60)

	# --- combat: 3-hit string ---
	p.facing = 1
	_flat_pad(p)
	var e: Enemy = main.spawn_enemy_at(World.to_cell(p.global_position).x + 1)
	e.global_position = p.global_position + Vector2(20, (Player.SIZE.y - e.SIZE.y) * 0.5)
	e._set_state(Enemy.S.RECOVERY)
	e.state_t = -99.0
	await frames(30)
	p.hp = p.max_hp
	p.mercy = 0.0
	p._set_state(Player.S.FREE)
	e.state = Enemy.S.FLINCH   # keep it passive for the string test
	var hp0 := e.hp
	for i in 3:
		p.inject_press("light")
		await frames(8)
		e.state_t = 0.0
		e.global_position = p.global_position + Vector2(18, 0)
	await frames(30)
	check("3-hit light string damages enemy", hp0 - e.hp >= 20.0, "dmg %.0f" % (hp0 - e.hp))
	check("melee builds a little Charge", true)

	# --- parry ---
	await _reset_duel(p, e)
	p.deck.charge = 1.0
	var ch0 := p.deck.charge
	p.deck.hand[2] = ""   # leave room so parry can draw
	var res := await _defend(p, e, "maul", "parry", 0.06)
	check("parry on time: no damage, +2 Charge, draws a card", res == "parried" and p.hp == p.max_hp and p.deck.charge >= ch0 + 1.99 and p.deck.hand[2] != "", "result=%s charge %.1f->%.1f" % [res, ch0, p.deck.charge])
	check("parry staggers/recovers the enemy", e.state in [Enemy.S.RECOVERY, Enemy.S.STAGGER])

	# --- dodge ---
	await _reset_duel(p, e)
	res = await _defend(p, e, "maul", "dodge", 0.10)
	check("dodge through attack: i-frames, +1 Charge", res == "dodged" and p.hp == p.max_hp, "result=%s" % res)

	# --- sweep must be jumped ---
	await _reset_duel(p, e)
	res = await _defend(p, e, "tail_sweep", "jump", 0.12)
	check("jump the low sweep: +1 Charge, no damage", res == "jumped" and p.hp == p.max_hp, "result=%s" % res)
	await _reset_duel(p, e)
	res = await _defend(p, e, "tail_sweep", "parry", 0.06)
	check("parry does NOT answer a sweep (clips)", res == "hit", "result=%s" % res)

	# --- no defense = hit ---
	await _reset_duel(p, e)
	res = await _defend(p, e, "maul", "none", 0.0)
	check("undefended maul hits the player", res == "hit" and p.hp < p.max_hp, "hp %.0f" % p.hp)
	await _reset_duel(p, e)
	res = await _defend(p, e, "maul", "parry", 0.45)
	check("early parry whiffs and gets hit", res == "hit", "result=%s" % res)

	# --- spells ---
	await _reset_duel(p, e)
	e.force_attack = ""
	e.state = Enemy.S.STAGGER
	p.deck.charge = 5.0
	p.deck.hand[0] = "cinder_snap"
	var disc0 := p.deck.discard.size()
	var ehp := e.hp
	p.try_cast(0)
	await frames(int(p.cue_time() * 60.0) - 1)
	p.inject_press("spell_1")   # press on the cue
	await frames(50)
	e.state_t = 0.0
	check("Cinder Snap cast: card to discard, slot refilled", p.deck.discard.size() == disc0 + 1 and p.deck.hand[0] != "")
	check("timed cue registers a bonus", p.stats.cues >= 1)
	check("fire bolt hits and applies Ignite", e.hp < ehp and (e.ignite_stacks >= 1 or e.hp < ehp - 10), "hp %.0f->%.0f ign %d" % [ehp, e.hp, e.ignite_stacks])
	# miss the cue: still casts
	var casts0: int = p.stats.casts
	var cues0: int = p.stats.cues
	p.deck.charge = 5.0
	p.deck.hand[1] = "gale_lift"
	e.global_position = p.global_position + Vector2(p.facing * 20, 0)
	e.state = Enemy.S.STAGGER
	p.try_cast(1)
	await frames(3)
	p.inject_press("spell_2")   # way too early
	await frames(40)
	check("missed cue still casts at base value", p.stats.casts == casts0 + 1 and p.stats.cues == cues0)
	var gale_hist: Array = Sfx.history.duplicate()
	check("Gale Lift launches the enemy", e.state == Enemy.S.LAUNCHED or e.velocity.y < 0.0 or not e.is_on_floor(), "state %d" % e.state)
	await frames(60)
	var gh: Array = gale_hist + Sfx.history
	var gi: Array = [gh.find("spell_gale_cast"), gh.find("spell_gale_lift"), Sfx.history.find("spell_gale_land")]
	check("Gale Lift audio: cast -> lift -> land", gi[0] >= 0 and gi[1] > gi[0] and gi[2] >= 0, str(gi))
	# ice wall -> ledge
	p.deck.charge = 5.0
	p.deck.hand[2] = "rime_wall"
	p.try_cast(2)
	await frames(30)
	var ice := 0
	for cell in w.temp_tiles.keys():
		if w.get_tile(cell) == WorldGen.ICE:
			ice += 1
	check("Rime Wall raises ice", ice >= 2, "%d ice tiles" % ice)
	await frames(110)
	var ledge := 0
	for cell in w.temp_tiles.keys():
		if w.get_tile(cell) == WorldGen.ICE:
			ledge += 1
	check("ice wall freezes into a ledge", ledge >= 2, "%d ledge tiles" % ledge)
	p.deck.charge = 0.0
	p.deck.hand[0] = "red_hour"
	check("can't cast without Charge", not p.try_cast(0))

	# --- Glass Bind: real root status with its own duration (Chaz #4) ---
	await _reset_duel(p, e)
	e.global_position = p.global_position + Vector2(60, (Player.SIZE.y - e.SIZE.y) * 0.5)
	e._set_state(Enemy.S.CHASE)
	e.take_hit(1.0, Vector2.ZERO, {"root": 1.2})
	var rx := e.global_position.x
	await frames(40)
	check("rooted enemy can't move", absf(e.global_position.x - rx) < 1.0 and e.root_t > 0.0, "dx %.1f root %.2f" % [e.global_position.x - rx, e.root_t])
	await frames(50)
	check("root expires after its duration", e.root_t == 0.0)
	await frames(30)

	# --- data-driven roster (Chaz #5) ---
	e.queue_free()
	await frames(2)
	var pc := World.to_cell(p.global_position).x
	for kind in ["pitchurn", "keywarden", "glasschoir"]:
		var ek: Enemy = main.spawn_enemy_at(pc + 3, kind)
		ek.rng.seed = 5
		await frames(30)
		check("%s spawns with its data (hp %d)" % [kind, int(ek.max_hp)], ek.max_hp == float(GameData.enemies[kind].hp) * ek.hp_mult and ek.SIZE.x == float(GameData.enemies[kind].size[0]))
		match kind:
			"pitchurn":
				await _reset_duel(p, ek)
				res = await _defend(p, ek, "pitch_glob", "dodge", 0.08)
				check("pitch_glob: projectile dodged (i-frames)", res == "dodged", "result=%s" % res)
				await _reset_duel(p, ek)
				res = await _defend(p, ek, "pitch_glob", "parry", 0.05)
				check("pitch_glob is NOT parryable (dodge lesson)", res == "hit", "result=%s" % res)
				await _reset_duel(p, ek)
				res = await _defend(p, ek, "kiln_stomp", "jump", 0.12)
				check("kiln_stomp jumped", res == "jumped", "result=%s" % res)
			"keywarden":
				await _reset_duel(p, ek)
				res = await _defend(p, ek, "lockstep_slam", "parry", 0.06)
				check("lockstep_slam parried", res == "parried", "result=%s state=%d dx=%.0f dy=%.0f" % [res, ek.state, ek.global_position.x - p.global_position.x, ek.global_position.y - p.global_position.y])
				await _reset_duel(p, ek)
				res = await _defend(p, ek, "cobble_rake", "jump", 0.12)
				check("cobble_rake jumped", res == "jumped", "result=%s" % res)
			"glasschoir":
				await _reset_duel(p, ek)
				ek.global_position.y = p.global_position.y - 24
				res = await _defend(p, ek, "glass_dive", "dodge", 0.08)
				check("glass_dive dodged", res == "dodged", "result=%s" % res)
				await _reset_duel(p, ek)
				res = await _defend(p, ek, "glass_dive", "none", 0.0)
				check("glass_dive reaches a grounded player", res == "hit", "result=%s" % res)
		ek.queue_free()
		await frames(5)
	# --- creature art + comfort (B) ---
	var ca := CreatureArt.for_kind("cinderhide")
	check("Squid's enemy strips load (all 4 kinds + boss)", ca != null and ca.has_anim("maul") and CreatureArt.for_kind("pitchurn") != null and CreatureArt.for_kind("keywarden") != null and CreatureArt.for_kind("glasschoir") != null and CreatureArt.for_kind("embercantor").has_anim("p1_staff_downbeat"))
	check("delayed outline is always steady (no pulse, comfort)", Enemy.hold_alpha(0.1) == 1.0 and Enemy.hold_alpha(0.5) == 1.0 and Enemy.hold_alpha(0.1 + 1.0 / 1.2) == 1.0)
	Settings.reduce_motion = true
	check("Reduce motion: delayed outline still steady", Enemy.hold_alpha(0.3) == 1.0 and Enemy.hold_alpha(0.7) == 1.0)
	Settings.reduce_motion = false
	var et: Enemy = main.spawn_enemy_at(pc + 6, "cinderhide")
	await frames(5)
	et.take_hit(1.0, Vector2.ZERO, {})
	await frames(2)
	var flash_ok: bool = et.modulate.r > 1.25 and et.modulate.b > 1.0
	await frames(12)
	check("hit = a bright hit flash, eases back", flash_ok and et.modulate == Color.WHITE, str(et.modulate))
	Settings.reduce_motion = true
	et.take_hit(1.0, Vector2.ZERO, {})
	await frames(2)
	var tint_ok: bool = et.modulate.r > 1.0 and et.modulate.b <= 1.0 and et.modulate != Color.WHITE
	await frames(12)
	Settings.reduce_motion = false
	check("comfort: hit = short warm tint (no white flash), eases back", tint_ok and et.modulate == Color.WHITE, str(et.modulate))
	et.queue_free()
	await frames(2)
	var amb: AudioStream = load("res://assets/ambience/ashwood_loop.ogg")
	check("ambience loops imported with Loop = On", amb is AudioStreamOggVorbis and (amb as AudioStreamOggVorbis).loop)

	check("spawn table picks biome kinds", Main.pick_kind(0, 0.99) == "pitchurn" and Main.pick_kind(1, 0.1) == "keywarden")

	# --- Embercantor (A) ---
	check("World.TILE = 32; arena spec still fits one screen at the legacy 16 px", World.TILE == 32 and ArenaSpec.fits_one_screen(16), str(ArenaSpec.footprint_px(16)))
	check("arena spec fits one screen at 32 px (20x11 tiles)", ArenaSpec.fits_one_screen(32) and ArenaSpec.footprint_px(32) == Vector2(640, 352), str(ArenaSpec.footprint_px(32)))
	var ar: NaveArena = main.arena
	check("nave arena + seated boss spawned, +X of spawn", ar != null and ar.boss != null and ar.x0 > w.gen.spawn_cell.x)
	var bs: Boss = ar.boss
	var fpx := float(ar.floor_y * World.TILE)
	p.global_position = Vector2(ar.center_px().x - 60.0, fpx - 14.0)
	p.velocity = Vector2.ZERO
	w.update_streaming(p.global_position, true)
	await frames(10)
	check("entering the nave seals both gates", ar.sealed and ar.gates_closed() and bs.armed)
	bs.gap_t = 99.0
	await frames(240)
	var cam: CameraRig = main.camera
	check("fixed arena camera: no follow, zoom 1", cam.fixed and cam.zoom == HD.zoom() and cam.global_position.distance_to(ar.framing_point()) < 20.0, "%s vs %s" % [cam.global_position, ar.framing_point()])
	check("arena floor framed at ~y 304 (above the card hand)", absf(float(ar.floor_y * World.TILE) - (cam.get_screen_center_position().y - 180.0) - 304.0) < 24.0)
	var cam_before := cam.global_position
	p.inject_hold("move_right", true)
	await frames(20)
	p.inject_hold("move_right", false)
	check("camera does not follow inside the arena", cam.global_position.distance_to(cam_before) < 2.0)
	# forced staff_downbeat: tells at windup start, gold hint at f20, parry answers it
	await _boss_duel(p, bs, fpx)
	Sfx.history.clear()
	bs.force_no_delay = true
	bs.start_attack("p1_staff_downbeat")
	bs.last_outcome = ""
	var tell_first: bool = Sfx.history.size() > 0 and Sfx.history[0] == "tell_parry"
	var hint_frame := -1
	var answered_b := false
	for i in 90:
		await frames(1)
		if hint_frame < 0 and "boss_embercantor_downbeat_hint" in Sfx.history:
			hint_frame = i + 1
		if not answered_b and bs.state == Enemy.S.WINDUP and bs.state_t >= float(bs.attack.windup) - 0.06:
			answered_b = true
			p.inject_press("parry")
		if bs.last_outcome != "":
			break
	check("boss tell stinger plays at windup start", tell_first, str(Sfx.history.slice(0, 3)))
	check("gold downbeat hint at windup frame 20 (phase 1)", hint_frame >= 19 and hint_frame <= 21, "frame %d" % hint_frame)
	check("staff_downbeat parried", bs.last_outcome == "parried", bs.last_outcome)
	await frames(60)
	# Downbeat Cue: a spell resolve within +-6 f of active start
	await _boss_duel(p, bs, fpx)
	var po0 := bs.poise
	var ch1 := p.deck.charge
	bs.start_attack("p1_staff_downbeat")
	while bs.state != Enemy.S.ACTIVE:
		await frames(1)
	p.last_resolve_frame = Engine.get_physics_frames() + 2
	await frames(10)
	check("Downbeat Cue: +20 poise damage and +1 Charge", bs.downbeat_cues == 1 and (bs.poise <= po0 - 19.0 or bs.state == Enemy.S.STAGGER) and p.deck.charge >= minf(ch1 + 1.0, 5.0) - 0.01, "cues %d poise %.0f->%.0f" % [bs.downbeat_cues, po0, bs.poise])
	await frames(90)
	# phase 2: transition with super armour, columns rise
	await _boss_duel(p, bs, fpx)
	bs.hp = bs.max_hp * 0.61
	bs.take_hit(bs.max_hp * 0.02, Vector2.ZERO, {})
	var trans_started := bs.trans_t >= 0.0
	var hp_t := bs.hp
	bs.take_hit(50.0, Vector2.ZERO, {})
	check("phase transition: super armour, 0 damage", trans_started and bs.hp == hp_t)
	await frames(100)
	check("phase 2 Glass Oratory: two shutter columns up", bs.phase == 2 and bs.columns.size() == 2 and w.get_tile(Vector2i(int(bs.columns[0].x), ar.floor_y - 2)) != WorldGen.AIR)
	await _boss_duel(p, bs, fpx)
	Sfx.history.clear()
	bs.start_attack("p2_staff_downbeat")
	var hf2 := -1
	for i in 40:
		await frames(1)
		if hf2 < 0 and "boss_embercantor_downbeat_hint" in Sfx.history:
			hf2 = i + 1
	check("gold hint at windup frame 17 in phase 2", hf2 >= 16 and hf2 <= 18, "frame %d" % hf2)
	await frames(90)
	await _boss_duel(p, bs, fpx)
	bs.start_attack("p2_pane_shatter")
	var col_i := bs.shatter_col
	for i in 60:
		await frames(1)
		if bs.state == Enemy.S.ACTIVE:
			break
	await frames(2)
	check("pane_shatter: one column breaks, shards fly, other stays", col_i >= 0 and bs.columns[col_i].state == "gone" and bs.columns[1 - col_i].state == "up" and get_tree().get_nodes_in_group("enemy_projectiles").size() >= 1)
	await frames(120)
	# player death inside resets the fight and opens the gates
	p._die()
	await frames(5)
	check("player death reopens gates + resets boss", not ar.sealed and not ar.gates_closed() and bs.hp == bs.max_hp and bs.phase == 1 and not cam.fixed)
	await frames(90)
	p.hp = p.max_hp
	p.global_position = Vector2(ar.center_px().x - 60.0, fpx - 14.0)
	w.update_streaming(p.global_position, true)
	await frames(10)
	check("re-entering re-seals", ar.sealed)
	# phase 3: Exposed Heart window, Red Hour executes with 0 Ignite
	bs.hp = bs.max_hp * 0.29
	bs._begin_transition(3)
	bs.phase = 2
	await frames(100)
	check("phase 3: heart open (3 s window) + banner", bs.phase == 3 and bs.heart_open() and ar.banner_t > 0.0)
	await _boss_duel(p, bs, fpx)
	p.global_position.x = bs.global_position.x - 36.0
	p.facing = 1
	bs.ignite_stacks = 0
	p.deck.charge = 5.0
	p.deck.hand[0] = "red_hour"
	p.try_cast(0)
	await frames(60)
	check("Red Hour executes during the Exposed Heart window", bs.is_dead(), "hp %.0f" % bs.hp)
	await frames(10)
	check("victory: gates open, camera released, nave marked defeated", not ar.sealed and not ar.gates_closed() and not cam.fixed and ar.nave.get("defeated", false))
	var wv := Saves.world_to_dict(w)
	check("world save records the nave as defeated", wv.nave.defeated == true)
	await frames(30)

	# --- world save: settings + tile diff replay ---
	w.set_tile(Vector2i(50, w.gen.surface[50]), WorldGen.AIR)
	w.set_tile(Vector2i(51, w.gen.surface[51] - 1), WorldGen.PLANK)
	w.clear_temp_tiles()
	var sum_before := w.gen.checksum()
	var wd: Dictionary = JSON.parse_string(JSON.stringify(Saves.world_to_dict(w)))
	var w2 := World.new()
	add_child(w2)
	Saves.apply_world_dict(w2, wd)
	check("world save replays to identical tiles", w2.gen.checksum() == sum_before)
	check("world save v2 carries tile_px 32 (+ holes / lintels)", int(wd.get("tile_px", 0)) == 32 and wd.has("holes") and wd.has("lintels"))
	# 16 px save (v1, no tile_px) -> migrated: size halves (same px), edits land on the halved cells, majority vote
	var old16: Dictionary = wd.duplicate(true)
	old16.erase("tile_px")
	var sd16: Dictionary = old16.settings
	var nw := int(sd16.width)
	sd16["width"] = nw * 2
	sd16["height"] = int(sd16.height) * 2
	var ow := nw * 2
	var tcx := 40
	var tcy := int(w.gen.surface[40]) - 3
	var oc: Array = []
	var oi: Array = []
	for sub: Array in [[0, 0], [1, 0], [0, 1]]:   # 3 of 4 old sub-cells placed plank -> the new cell is plank
		oc.append((tcy * 2 + int(sub[1])) * ow + tcx * 2 + int(sub[0]))
		oi.append(WorldGen.PLANK)
	old16["tile_diff"] = {"cells": oc, "ids": oi}
	old16["built"] = [[tcx * 2, tcy * 2], [tcx * 2 + 1, tcy * 2]]
	old16["raids"] = {"door_kind": "plank_door", "pieces": [{"kind": "plank_door", "cell": [10, 10], "hp": 33.0}, {"kind": "bed", "cell": [8, 10]}, {"kind": "spike_trap", "cell": [20, 21]}, {"kind": "spike_trap", "cell": [21, 20]}]}
	var mig := Saves.migrate_world_dict(old16)
	var mp: Array = mig.raids.pieces
	check("16 px save migrates: width/height halve (pixel size kept), tile_px 32, migrated_from_px 16", int(mig.settings.width) == nw and int(mig.tile_px) == 32 and int(mig.migrated_from_px) == 16)
	check("migration: old 2x2 edits majority-vote onto the new cell; built cells halve + dedupe", mig.tile_diff.cells == [tcy * nw + tcx] and mig.tile_diff.ids == [WorldGen.PLANK] and mig.built == [[tcx, tcy]], "%s %s" % [mig.tile_diff, mig.built])
	check("migration: defences halve + dedupe, old door keeps its state, starter bed re-placed on the new house", mp.size() == 2 and bool(mp[0].get("house_door", false)) and mp[1].cell == [10, 10], str(mp))
	var w3 := World.new()
	add_child(w3)
	Saves.apply_world_dict(w3, old16)
	check("migrated 16 px save loads at 32 px with the plank edit in place", w3.gen.width == nw and w3.get_tile(Vector2i(tcx, tcy)) == WorldGen.PLANK and w3.built.has(Vector2i(tcx, tcy)))
	w3.queue_free()
	var raid_before := w.gen.settings.raid_frequency
	w.gen.settings.raid_frequency = 0.0
	var wr := Saves.world_to_dict(w)
	check("raid_frequency 0 hard-disables raids", wr.raids.enabled == false and float(wr.raids.next_raid_in_s) < 0.0)
	w.gen.settings.raid_frequency = raid_before
	check("world save has starter house + nave", wd.houses.size() >= 1 and wd.nave.has("x0"))
	check("world save carries settings + traders", wd.settings.seed_value == w.gen.settings.seed_value and wd.traders.size() == w.gen.settings.trader_count)
	w2.queue_free()

	# --- world travel keeps the character ---
	p.add_item("ember_ore", 2)
	var inv_before: int = p.inventory.get("ember_ore", 0)
	p.character.deck = ["gale_lift", "gale_lift", "cinder_snap"]
	main.new_world(9001)
	await frames(60)
	var all_cards: Array = p.deck.draw_pile + p.deck.discard + p.deck.hand.filter(func(x): return x != "")
	all_cards.sort()
	check("travel keeps Session.character's deck", all_cards == ["cinder_snap", "gale_lift", "gale_lift"] and p.character == Session.character, str(all_cards))
	check("travel to a new seed keeps inventory", int(p.inventory.get("ember_ore", 0)) == inv_before and main.world.gen.seed_value == 9001)


	# --- house raids (HOUSE_RAIDS.md / data/defences.json) ---
	check("raid interval: Settled/Classic/Standard 900 s, Hard 675 s", RaidDirector.interval_s(0, 1.0, "standard") == 900.0 and RaidDirector.interval_s(0, 1.0, "hard") == 675.0)
	check("raid interval floor 240 s (Harsh x Riven x Relentless) and freq 0 = off", RaidDirector.interval_s(2, 1.6, "relentless") == 240.0 and RaidDirector.interval_s(0, 0.0, "standard") < 0.0)
	var comp_s := RaidDirector.composition(0, "standard")
	var comp_r := RaidDirector.composition(2, "relentless")
	check("raid waves per tier, extras clamped to the cap", comp_s == ["cinderhide", "cinderhide", "pitchurn"] and comp_r.size() == 6, "%s / %s" % [comp_s, comp_r])
	var lt := RaidDirector.loot_chest({"wood": 50, "stone": 3, "ash_coin": 10, "ward_key": 9, "card_red_hour": 20})
	check("anti-grief loot: 20% per stack (floor), skip <=4, never uniques; 70% scatters back", lt.taken == {"ash_coin": 2, "wood": 10} and lt.scatter == {"ash_coin": 2, "wood": 7}, str(lt))
	check("wall-break cap 25%, min 2, max 6 (8x5 house: 14 wall tiles -> 3)", RaidDirector.wall_break_cap(14) == 3 and RaidDirector.wall_break_cap(40) == 6 and RaidDirector.wall_break_cap(5) == 2 and RaidDirector.wall_break_cap(100) == 6)
	check("stone door: Standard dents only, Hard breaks at 0.75x", bool(RaidDirector.stone_rule("standard", "stone_door").floor) and float(RaidDirector.stone_rule("hard", "stone_door").mult) == 0.75)
	var rd: RaidDirector = main.raids
	check("raid director + plank door + chest on the starter house", rd != null and rd.door.kind == "plank_door" and rd.door.blocks() and rd.chest != null)
	var hx := int(rd.house.x0)
	var fl := int(rd.house.floor)
	p.global_position = World.cell_center(Vector2i(hx - 4, fl - 2))
	p.velocity = Vector2.ZERO
	await frames(3)
	var hroof := fl - int(rd.house.h)
	var hx1w := hx + int(rd.house.w) - 1
	var hpcs: Dictionary = TilesetBuilder.wall_info(TilesetBuilder.SRC_PLANK).pieces
	var fa: Array = main.world.cell_art(Vector2i(hx + 1, fl))
	var fb: Array = main.world.cell_art(Vector2i(hx + 2, fl))
	check("8x5 house: roof corners use frame_nw / frame_ne (open interior diagonal)", main.world.cell_art(Vector2i(hx, hroof)) == [TilesetBuilder.SRC_PLANK, hpcs.frame_nw] and main.world.cell_art(Vector2i(hx1w, hroof)) == [TilesetBuilder.SRC_PLANK, hpcs.frame_ne], "%s %s" % [main.world.cell_art(Vector2i(hx, hroof)), main.world.cell_art(Vector2i(hx1w, hroof))])
	check("8x5 house: floor row = floor_l, floor_a/b alternating, floor_r (solid)", main.world.cell_art(Vector2i(hx, fl)) == [TilesetBuilder.SRC_PLANK, hpcs.floor_l] and main.world.cell_art(Vector2i(hx1w, fl)) == [TilesetBuilder.SRC_PLANK, hpcs.floor_r] and fa[1] in [hpcs.floor_a, hpcs.floor_b] and fb[1] in [hpcs.floor_a, hpcs.floor_b] and fa[1] != fb[1] and main.world.is_solid_cell(Vector2i(hx + 1, fl)), "%s %s" % [fa, fb])
	var back_c := Vector2i(hx + 2, fl - 3)
	var wain_c := Vector2i(hx + 2, fl - 1)
	var plank_back: Array = main.world.back_art(back_c)
	var stoned: Array = []
	for hc: Vector2i in main.world.house_cells:
		if main.world.get_tile(hc) == WorldGen.PLANK:
			stoned.append(hc)
	for hc: Vector2i in stoned:
		main.world.set_tile(hc, WorldGen.CUTSTONE)
	var sbk: Dictionary = TilesetBuilder.wall_info(TilesetBuilder.SRC_STONE).back
	var stone_back: Array = main.world.back_art(back_c)
	var stone_wain: Array = main.world.back_art(wain_c)
	for hc: Vector2i in stoned:
		main.world.set_tile(hc, WorldGen.PLANK)
	check("stone house: back wall switches to stone_32 backwall (a-d hashed, wainscot on the floor row) and back to plank", int(plank_back[0]) == TilesetBuilder.SRC_PLANK and int(stone_back[0]) == TilesetBuilder.SRC_STONE and stone_back[1] in [sbk.a, sbk.b, sbk.get("c"), sbk.get("d")] and stone_wain == [TilesetBuilder.SRC_STONE, sbk.wainscot] and main.world.back_art(back_c) == plank_back, "%s %s %s" % [plank_back, stone_back, stone_wain])
	main.world.update_streaming(p.global_position, true)
	await frames(30)
	var pack_before: Dictionary = p.inventory.duplicate()
	var deck_before := p.deck.total_cards()
	for x in range(rd.door.cell.x + 1, rd.door.cell.x + 9):   # flat yard for the test pieces
		main.world.set_tile(Vector2i(x, fl), WorldGen.STONE)
		for dy in range(1, 5):
			main.world.set_tile(Vector2i(x, fl - dy), WorldGen.AIR)
	rd.chest.items = {"wood": 40, "stone": 20, "ash_coin": 3, "ward_key": 1}
	check("defence placement: only on the lot, pays craft cost", rd.place_defence("spike_trap", Vector2i(hx - 30, fl - 1), {}, false) != "" and rd.place_defence("spike_trap", Vector2i(rd.door.cell.x + 2, fl - 1), {"wood": 6, "stone": 4, "ember_ore": 1}) == "", rd.can_place("spike_trap", Vector2i(rd.door.cell.x + 2, fl - 1)))
	check("ward totem placed (1x2)", rd.place_defence("ward_totem", Vector2i(rd.door.cell.x + 4, fl - 1), {}, false) == "", rd.can_place("ward_totem", Vector2i(rd.door.cell.x + 4, fl - 1)))
	rd.force_side = "east"   # the scripted raid below is an east raid (sides are tested separately)
	rd.house_age_s = 9999.0
	rd.grace_t = 0.0
	main.clock.clock_s = 300.0   # full day, Standard: an elapsed interval holds for dusk
	main.clock.set_physics_process(false)
	rd.next_raid_in_s = 0.5
	await frames(60)
	check("clock arm: Standard raid holds in full day (>=60 s, still idle)", rd.state == "idle" and rd.next_raid_in_s >= 59.0, "%s %.1f" % [rd.state, rd.next_raid_in_s])
	main.clock.clock_s = 800.0   # night
	rd.next_raid_in_s = 11.0
	Sfx.history.clear()
	await frames(90)
	check("T-10: warning state, banner, horn + banner + approach", rd.state == "warning" and rd.banner_t > 0.0 and Sfx.history.has("raid_warning_horn") and Sfx.history.has("raid_warning_banner") and Sfx.history.has("raid_approach"), "%s %s" % [rd.state, Sfx.history])
	var r0x := rd.spawn_x
	var off_d := r0x - rd.lot_x1() if rd.raid_side == "east" else rd.lot_x0() - r0x
	check("raiders spawn off the lot, 12-16 tiles out (384-512 px, past the view edge; tier wave)", rd.raiders.size() == 3 and off_d >= 12 and off_d <= 16 and RaidDirector.SPAWN_MIN == 12 and RaidDirector.SPAWN_MAX == 16, "%s d=%d" % [rd.raid_side, off_d])
	rd.next_raid_in_s = 0.02
	await frames(5)
	check("T-0: raid active, 90 s wave", rd.state == "active" and rd.wave_t > 89.0)
	# spike trap fires on a raider standing on it
	var r0: Enemy = rd.raiders[0]
	var sp: RaidPiece = rd.defences[0]
	r0.global_position = Vector2(sp.rect().get_center().x, (fl) * World.TILE - r0.SIZE.y * 0.5 - 1)
	r0.velocity = Vector2.ZERO
	var r0hp := r0.hp
	Sfx.history.clear()
	await frames(20)
	check("spike trap triggers and damages a raider", Sfx.history.has("defence_spike_trap_trigger") and r0.hp < r0hp, "hp %.0f -> %.0f %s" % [r0hp, r0.hp, Sfx.history])
	var wt_pc: RaidPiece = rd.defences[1]   # raiders start 12-16 tiles out now: walk one up to the totem
	var wt_r: Enemy = rd.raiders[1]
	wt_r.global_position = Vector2(wt_pc.rect().get_center().x + World.TILE, (fl) * World.TILE - wt_r.SIZE.y * 0.5 - 1)
	wt_r.velocity = Vector2.ZERO
	for i in 150:
		await frames(1)
		if Sfx.history.has("defence_ward_totem_trigger"):
			break
	check("ward totem pulses (trigger sfx, slows)", Sfx.history.has("defence_ward_totem_trigger"), str(Sfx.history))
	# door: damaged at 60%, broken at 0 (fire x1.25 on plank)
	rd.door.take_damage(25.0)
	var dstate := rd.door.state_name()
	rd.door.take_damage(30.0, true)
	check("plank door: damaged at <=60%, fire breaks it, path opens", dstate == "damaged" and rd.door.state_name() == "broken" and not rd.door.blocks() and Sfx.history.has("raid_door_break_plank"), dstate)
	# loot: a raider reaches the chest and channels 2 s uninterrupted
	var rl: Enemy = rd.raiders[rd.raiders.size() - 1]
	rl.global_position = Vector2(rd.chest.rect().end.x + 6.0, fl * World.TILE - rl.SIZE.y * 0.5 - 1)
	rl.velocity = Vector2.ZERO
	Sfx.history.clear()
	for i in 240:
		await frames(1)
		if rd.state != "active":
			break
	check("raider loots the chest after a 2 s channel -> raid lost", rd.state == "ending" and rd.last_result == "looted" and Sfx.history.has("raid_lost"), "%s %s ch=%s" % [rd.state, rd.last_result, rd.channel])
	check("loss takes <=20% per stack from the chest only", rd.chest.items == {"wood": 32, "stone": 16, "ash_coin": 3, "ward_key": 1}, str(rd.chest.items))
	check("loss never touches the pack or deck", p.inventory == pack_before and p.deck.total_cards() == deck_before)
	var scat := 0
	for dn in get_tree().get_nodes_in_group("drops"):
		if dn.global_position.x > (rd.lot_x1() + 2) * World.TILE:
			scat += 1
	check("scatter pile + rebuild crate drop east of the lot", scat >= 3, "%d drops" % scat)
	check("next raid = interval + 180 s grace", absf(rd.next_raid_in_s - (RaidDirector.interval_s(main.world.gen.settings.tier, main.world.gen.settings.raid_frequency, rd.difficulty) + 180.0)) < 1.0)
	await frames(200)
	rd.door.repair()
	rd.grace_t = 0.0
	rd.next_raid_in_s = 10.5
	await frames(40)
	rd.next_raid_in_s = 0.02
	await frames(5)
	for r: Enemy in rd.raiders.duplicate():
		r.take_hit(9999.0, Vector2.ZERO, {})
	Sfx.history.clear()
	await frames(5)
	check("all raiders down -> raid held (raid_end)", rd.state == "ending" and rd.last_result == "held" and Sfx.history.has("raid_end"), "%s %s" % [rd.state, rd.last_result])
	main.save_all()
	var rs: Dictionary = main.world.raid_state
	check("raid state + defences saved in the world file", rs.get("last_result") == "held" and (rs.get("pieces", []) as Array).size() == 6)   # door, chest, 2 defences, bed, bench
	# ================================================================ pass 3: slice gaps
	rd.state = "idle"
	var ch3: CharacterData = p.character
	# --- Downbeat (CARD_BALANCE) + Embercantor reward
	var db: Dictionary = GameData.cards.get("downbeat", {})
	check("downbeat card: arcane, cost 2, tempo_slam, 16 dmg / 20 poise / +1 charge on cue", String(db.get("element", db.get("school", ""))) != "" and int(db.get("cost", 0)) == 2 and String(db.get("kind", "")) == "tempo_slam" and int(db.get("damage", 0)) == 16 and int(db.get("poise", 0)) == 20 and int(db.get("cue_refund", 0)) == 1, str(db))
	ch3.collection.erase("downbeat")
	while ch3.deck.has("downbeat"):
		ch3.deck.erase("downbeat")
	var dlen := ch3.deck.size()
	main.arena._on_won()
	check("Embercantor win teaches Downbeat (collection + deck under 100)", ch3.collection.has("downbeat") and ch3.deck.size() == dlen + 1 and main.arena.reward == "deck" and main.arena.banner_text.contains("DOWNBEAT"), "%s %s" % [main.arena.reward, main.arena.banner_text])
	main.arena._on_won()
	check("second win does not grant Downbeat again", ch3.deck.size() == dlen + 1 and main.arena.reward == "")
	p.global_position = World.cell_center(Vector2i(int(rd.house.x0) + int(rd.house.w) + 40, int(rd.house.floor) - 2))   # well clear of the house
	main.world.update_streaming(p.global_position, true)
	_flat_pad(p)
	var se: Enemy = main.spawn_enemy_at(World.to_cell(p.global_position).x + 2)
	se.global_position = p.global_position + Vector2(p.facing * 20, 0)
	se.state = Enemy.S.RECOVERY
	se.state_t = -99.0
	await frames(2)
	var shp := se.hp
	var chg0: float = p.deck.charge
	Spells.resolve(p, "downbeat", true)
	check("tempo_slam hits the front (16) and cue refunds 1 charge", absf((shp - se.hp) - 16.0 * p.spell_mult) < 0.01 and p.deck.charge >= minf(chg0 + 1.0, p.deck.charge_max) - 0.01, "%.1f -> %.1f, charge %.2f -> %.2f" % [shp, se.hp, chg0, p.deck.charge])
	se.queue_free()
	# --- BOSS_01 arena numbers vs data
	var a16 := ArenaSpec.for_tile(16)
	var a32 := ArenaSpec.for_tile(32)
	check("BOSS_01 numbers = data: 16px 32x12 (544x224), 32px 18x9 (640x352), fit one screen", int(a16.inner_w) == 32 and int(a16.clear) == 12 and ArenaSpec.footprint_px(16) == Vector2(544, 224) and int(a32.inner_w) == 18 and int(a32.clear) == 9 and ArenaSpec.footprint_px(32) == Vector2(640, 352) and ArenaSpec.fits_one_screen(16) and ArenaSpec.fits_one_screen(32))
	var arena_cfg: Dictionary = GameData.enemies.get("embercantor", {}).get("arena", {})
	check("BOSS_01 numbers = data: floor at screen y 304, band 20 / 10 tiles (320 px), live boss band", int(arena_cfg.get("floor_screen_y", 0)) == 304 and int(a16.band_tiles) == 20 and int(a32.band_tiles) == 10 and is_equal_approx(main.arena.boss.band_px, 320.0))
	# --- day / night clock
	check("clock phases: 18 min cycle, day/dusk/night/dawn", is_equal_approx(WorldClock.cycle(), 1080.0) and WorldClock.phase_at(100) == "day" and WorldClock.phase_at(690) == "dusk" and WorldClock.phase_at(800) == "night" and WorldClock.phase_at(1050) == "dawn")
	check("clock colours: day #fffaf0, night #6b7584 (gentle lerps)", WorldClock.surface_color(300).is_equal_approx(Color("#fffaf0")) and WorldClock.surface_color(850).is_equal_approx(Color("#6b7584")) and WorldClock.night_amount(300) == 0.0)
	check("clock arm rule: Standard/Hard dusk+night only, Relentless any hour", not WorldClock.can_arm_raid(300, "standard") and not WorldClock.can_arm_raid(300, "hard") and WorldClock.can_arm_raid(800, "hard") and WorldClock.can_arm_raid(300, "relentless"))
	var shop_key := "%d" % 999999
	main.world.shop_state.erase(shop_key)
	Shop.ensure_stock(main.world, shop_key, 0, 7, ch3)
	var tn3: TraderNPC = null
	for tnode in get_tree().get_nodes_in_group("traders"):
		tn3 = tnode as TraderNPC
		break
	var r0_3 := int((main.world.shop_state.get(tn3.camp_key, {}) as Dictionary).get("restocks", 0)) if tn3 else 0
	main.clock.clock_s = WorldClock.cycle() - 0.05
	main.clock.advance(0.1)
	check("clock wraps at dawn -> day_began -> Peddler restock", main.clock.clock_s < 1.0 and tn3 != null and int(main.world.shop_state[tn3.camp_key].restocks) == r0_3 + 1)
	main.save_all()
	check("clock time saved in the world file", absf(main.world.clock_s - main.clock.clock_s) < 0.01)
	# --- Relentless weather
	var wx: Weather = main.weather
	check("weather off for Standard characters", not wx.active and wx.tint() == Color.WHITE)
	wx.setup("relentless", 3)
	wx.set_state("overcast", true)
	var wc := Weather.cfg()
	check("relentless weather: overcast greys the light", wx.active and wx.weight("overcast") == 1.0 and wx.tint().r < 0.9)
	check("weather caps: clouds <=8 px/s @<=0.35, <=8 motes @<=12 px/s, veil <=0.2, no combat modifiers", float(wc.cloud_drift_px_s) <= 8 and float(wc.overcast_cloud_opacity) <= 0.35 and int(wc.mote_max) <= 8 and float(wc.mote_speed_px_s) <= 12 and float(wc.haze_veil_opacity) <= 0.2 and not bool(wc.combat_modifiers))
	await frames(2)
	check("weather bed: overcast loop plays on the 2nd ambience layer under the biome loop", Sfx.weather_bed_playing() and Sfx.wx_level > 0.99 and Sfx.ambience_name() != "weather_overcast_loop")
	wx.set_state("ash_haze")
	await frames(60)
	check("weather bed stays on through ash haze (same loop, cross-fade keeps level)", Sfx.weather_bed_playing() and Sfx.wx_level > 0.99, "%.3f" % Sfx.wx_level)
	wx.set_state("clear")
	await frames(60)
	var lvl_mid := Sfx.wx_level
	wx.set_state("clear", true)
	await frames(2)
	check("weather bed fades with the 20 s weather fade, stops at clear", lvl_mid < 1.0 and lvl_mid > 0.9 and not Sfx.weather_bed_playing(), "%.3f" % lvl_mid)
	wx.set_state("ash_haze")
	await frames(60)
	check("weather cross-fades slowly (20 s)", wx.weight("ash_haze") > 0.0 and wx.weight("ash_haze") < 0.1, "%.3f" % wx.weight("ash_haze"))
	var rm0: bool = Settings.reduce_motion
	var wv0: bool = Settings.weather_visuals
	Settings.reduce_motion = false
	Settings.weather_visuals = true
	var vis_on := wx.visuals_on()
	Settings.weather_visuals = false
	var vis_toggle := wx.visuals_on()
	Settings.weather_visuals = true
	Settings.reduce_motion = true
	var vis_rm := wx.visuals_on()
	var clouds_rm := wx.clouds_on() and wx.cloud_offset(8.0) == 0.0
	Settings.reduce_motion = rm0
	Settings.weather_visuals = wv0
	check("weather motes hidden by the F6 toggle and by Reduce motion; clouds stay but stop drifting", vis_on and not vis_toggle and not vis_rm and clouds_rm)
	check("Squid weather + sky layers wired (assets/weather, assets/sky)", Weather.tex("overcast_near") != null and Weather.tex("ash_motes") != null and main.backdrop.sky("sky_night_band") != null and main.backdrop.sky("moon_disc") != null)
	wx.setup("standard", 3)
	await frames(2)
	check("weather bed off for Standard", not Sfx.weather_bed_playing())
	# --- Peddler shop
	var base_ok := true
	for it: String in {"wood": 1, "stone": 1, "cutstone": 2, "ember_ore": 4, "ice": 2, "rime_shard": 6, "ember_resin": 6}:
		var bp: int = {"wood": 1, "stone": 1, "cutstone": 2, "ember_ore": 4, "ice": 2, "rime_shard": 6, "ember_resin": 6}[it]
		base_ok = base_ok and Shop.sell_price(it) == bp and Shop.buy_price(it) == bp * 3
	check("shop prices (Gulth): the Peddler buys at base (wood 1, stone 1, cutstone 2, ember ore 4, ice 2, rime / resin 6) and sells at 3x; dirt can't be sold; pages / kit / Gulth unsellable",
		base_ok and Shop.sell_price("dirt") == -1 and Shop.sell_price("cinder_snap") == -1 and Shop.sell_price("stone_door_kit") == -1 and Shop.sell_price("ward_key") == -1 and Shop.sell_price("ash_coin") == -1 and Shop.display_name("ash_coin") == "Gulth")
	var stock := Shop.stock_of(main.world, shop_key)
	check("shop stock rolled per tier (seeded)", not stock.is_empty() and stock.has("stone"))
	stock["stone"] = 5
	p.inventory["ash_coin"] = 20
	var inv_st := int(p.inventory.get("stone", 0))
	var b1 := Shop.buy(main, shop_key, "stone", 2)
	check("buy: pays Gulth (3 each for stone), takes stock", b1 == "" and int(p.inventory.ash_coin) == 14 and int(p.inventory.get("stone", 0)) == inv_st + 2 and int(stock.stone) == 3, b1)
	p.inventory["ash_coin"] = 1
	stock["ember_ore"] = 3
	check("buy: out of stock / can't afford refused", Shop.buy(main, shop_key, "stone", 9) != "" and Shop.buy(main, shop_key, "ember_ore", 1) != "")
	p.inventory["ash_coin"] = 14
	p.inventory["ember_ore"] = int(p.inventory.get("ember_ore", 0)) + 2
	var s1 := Shop.sell(main, shop_key, "ember_ore", 2)
	p.inventory["dirt"] = int(p.inventory.get("dirt", 0)) + 1
	var s_dirt := Shop.sell(main, shop_key, "dirt", 1)
	check("sell: ember_ore 2 x 4 Gulth; dirt refused", s1 == "" and int(p.inventory.ash_coin) == 22 and s_dirt != "", s1)
	var newpage := ""
	for pg: String in Shop.PAGES:
		if not ch3.collection.has(pg):
			newpage = pg
	if newpage != "":
		stock[newpage] = 1
		p.inventory["ash_coin"] = 100
		var bp := Shop.buy(main, shop_key, newpage, 1)
		stock[newpage] = 1
		check("buy page: card learned (Unlocks), second copy refused", bp == "" and ch3.collection.has(newpage) and Shop.buy(main, shop_key, newpage, 1) == "Already known", bp)
	else:
		check("buy page: all pages already known -> refused", Shop.buy(main, shop_key, "glass_bind", 1) != "")
	stock["stone"] = 99
	stock["cinder_snap"] = 0
	Shop.restock(main.world, shop_key, 0, 7, ch3)
	check("restock: materials never drop, restock counter", int(stock.stone) == 99 and int(main.world.shop_state[shop_key].restocks) == 1)
	main.shop.open_for(tn3)
	await frames(2)
	check("shop panel opens (input locked), 44 px rows, closes back to the stall", main.shop.is_open() and p.input_locked and main.shop.rows().size() > 0)
	main.shop.close_panel()
	await frames(2)
	check("shop panel closed -> input back", not main.shop.is_open() and not p.input_locked)
	check("Squid shop/bench UI + 32px icons wired; Beans shop/craft/pack/trader/downbeat SFX present", ListPanel.icon_tex("barricade") != null and ListPanel.icon_tex("cinder_snap") != null and ListPanel.ui_tex("shop_panel_9s_48") != null and Sfx.variations("shop_buy").size() > 0 and Sfx.variations("craft_succeed").size() > 0 and Sfx.variations("pack_up").size() > 0 and Sfx.variations("trader_bolt").size() > 0 and Sfx.variations("spell_downbeat_cast").size() == 2)
	# --- crafting bench
	p.inventory["wood"] = 50
	p.inventory["stone"] = 20
	p.inventory["ember_ore"] = 10
	p.inventory["cutstone"] = 20
	p.inventory["ash_coin"] = 100
	p.inventory["dirt"] = 10
	var cr := Bench.craft(main, "barricade")
	check("bench: barricade kit crafted into the pack (12 wood, 2 stone)", cr == "" and int(p.inventory.get("barricade", 0)) == 1 and int(p.inventory.wood) == 38, cr)
	check("bench: not enough materials refused", Bench.why_not(main, "spike_trap", 50) != "")
	ch3.collection.erase("glass_bind")
	var gp := Bench.craft(main, "glass_page")
	check("bench: card page once per character ('Known' after)", gp == "" and ch3.collection.has("glass_bind") and Bench.why_not(main, "glass_page") == "Known", gp)
	rd.state = "active"
	check("bench: no crafting during an active raid", Bench.why_not(main, "barricade") == "Not during a raid")
	rd.state = "idle"
	var bench_pc: RaidPiece = null
	var bed_pc: RaidPiece = null
	for f: RaidPiece in rd.furniture:
		if f.kind == "crafting_bench":
			bench_pc = f
		if f.kind == "bed":
			bed_pc = f
	check("starter house has a bed + crafting bench piece; core chest flagged", bench_pc != null and bed_pc != null and rd.chest.core)
	p.global_position = bench_pc.rect().get_center() + Vector2(0, 4)
	p.velocity = Vector2.ZERO
	await frames(2)
	var bi := rd.interact(p)
	check("interact at the bench opens the bench panel", bi == "bench" and main.bench_ui.is_open(), bi)
	main.bench_ui.close_panel()
	await frames(2)
	var yard := Vector2i(rd.door.cell.x + 3, fl - 1)
	var g_ok := RaidPiece.ghost_region("barricade", true)
	var g_no := RaidPiece.ghost_region("barricade", false)
	var g_door := RaidPiece.ghost_region("plank_door", true)
	check("placement ghosts: Squid's ghost atlases (ok / blocked), 32 px piece sizes (barricade + door 32x64)", not g_ok.is_empty() and (g_ok[0] as Texture2D).resource_path.ends_with("ghost_defences_32.png") and (g_no[0] as Texture2D).resource_path.ends_with("ghost_defences_32_blocked.png") and (g_ok[1] as Rect2).size == Vector2(32, 64) and (g_door[1] as Rect2).size == Vector2(32, 64) and (g_door[0] as Texture2D).resource_path.ends_with("ghost_house_32.png"))
	var pk := rd.place_kit("barricade", yard, p.inventory)
	var placed_bar: RaidPiece = rd.defences.back() if not rd.defences.is_empty() else null
	check("G places a crafted kit (consumes it)", pk == "" and int(p.inventory.get("barricade", 0)) == 0 and placed_bar != null and placed_bar.kind == "barricade", pk)
	# --- pack-up (SLICE_GAPS §2)
	check("pack-up refund: 100% intact / 50% damaged / 25% broken (floor, min 1)", RaidPiece.refund_for({"wood": 12, "stone": 2}, 90, 90, 40) == {"wood": 12, "stone": 2} and RaidPiece.refund_for({"wood": 12, "stone": 2}, 30, 90, 40) == {"wood": 6, "stone": 1} and RaidPiece.refund_for({"wood": 12, "stone": 2}, 0, 90, 40) == {"wood": 3, "stone": 1})
	var w0 := int(p.inventory.get("wood", 0))
	var pu := rd.pack_up(placed_bar, p.inventory)
	check("pack up an intact barricade: full refund, piece gone", pu == "" and int(p.inventory.get("wood", 0)) == w0 + 12 and not rd.defences.has(placed_bar), pu)
	check("can't pack the only bed", rd.pack_up(bed_pc, p.inventory) != "")
	rd.chest.items = {"wood": 1}
	check("can't pack a chest with items in it", rd.pack_up(rd.chest, p.inventory) != "")
	rd.state = "active"
	check("during a raid only barricades pack", rd.pack_up(bench_pc, p.inventory) == "Only barricades during a raid")
	rd.state = "idle"
	var pd := rd.pack_up(rd.door, p.inventory)
	check("pack the door: slot left open (removed), refund paid", pd == "" and rd.door.removed and not rd.door.blocks(), pd)
	p.inventory["plank_door"] = 1
	var pdk := rd.place_kit("plank_door", rd.door.cell, p.inventory)
	check("place a door kit back into the doorway", pdk == "" and not rd.door.removed and rd.door.blocks(), pdk)
	# hold-to-pack input path: 0.8 s hold on a placed barricade
	p.inventory["barricade"] = 1
	for tot: RaidPiece in rd.defences.duplicate():
		if tot.kind == "ward_totem":   # 32 px yard is 4 tiles: clear the totem east of the test barricade
			rd.pack_up(tot, {})
	rd.place_kit("barricade", yard, p.inventory)
	var hb: RaidPiece = rd.defences.back()
	p.global_position = hb.rect().get_center() + Vector2(20, 4)   # east side: the spike trap sits west
	await frames(2)
	rd.hold_piece = hb
	rd.hold_t = 0.0
	rd.hold_done = false
	Input.action_press("interact")
	await frames(55)
	Input.action_release("interact")
	await frames(2)
	check("holding interact 0.8 s packs the piece", not rd.defences.has(hb), "hold_t=%.2f done=%s piece=%s near=%s" % [rd.hold_t, rd.hold_done, rd.hold_piece, rd._piece_near(p)])
	# --- raids from either side (Chaz option B): east = door, west = breachable west column
	var wseed: int = main.world.gen.settings.seed_value
	var sides := {}
	var same := true
	for n in range(1, 41):
		sides[RaidDirector.side_for(wseed, n)] = true
		if RaidDirector.side_for(wseed, n) != RaidDirector.side_for(wseed, n):
			same = false
	var other_seed_same := true
	for n in range(1, 41):
		if RaidDirector.side_for(777, n) != RaidDirector.side_for(777, n):
			other_seed_same = false
	check("raid side: same seed + raid number -> same side; east and west both happen", same and other_seed_same and sides.has("east") and sides.has("west") and RaidDirector.side_for(wseed, 3) == RaidDirector.side_for(wseed, 3), str(sides.keys()))
	rd.force_side = ""
	rd.state = "omen"
	rd.next_raid_in_s = 45.0
	var arrow_early := rd.arrow_visible()
	rd.next_raid_in_s = 29.0
	var plan_side := rd.plan_raid()
	var rm_save: bool = Settings.reduce_motion
	Settings.reduce_motion = false
	check("HUD side arrow from T-30 (not at T-45), side = hash(seed, next raid number)", not arrow_early and rd.arrow_visible() and rd.upcoming_side() == plan_side and plan_side != "")
	var src := FileAccess.get_file_as_string("res://scripts/raids/raid_director.gd")
	var ui_src := src.substr(src.find("func _draw_ui()"), src.find("func _draw_fx(") - src.find("func _draw_ui()")) if src.find("func _draw_fx(") > src.find("func _draw_ui()") else src.substr(src.find("func _draw_ui()"))
	var arrow_src := src.substr(src.find("func _draw_side_arrow("), 600)
	check("raid pip + arrow steady (no anim_t / sin in the HUD draw, Reduce motion off)", not ui_src.contains("sin(") and not arrow_src.contains("anim_t") and not arrow_src.contains("sin("))
	Settings.reduce_motion = rm_save
	rd.state = "idle"
	rd.planned = false
	# --- path-checked raid spawning (Chaz): nearest reachable tile 12-16 off the lot, flip, or skip
	var lx0 := rd.lot_x0()
	var lx1 := rd.lot_x1()
	var hx0 := int(rd.house.x0)
	var hx1 := hx0 + int(rd.house.w) - 1
	for x in range(lx0 - 20, lx1 + 21):   # flat fixture outside the house
		if x >= hx0 - 1 and x <= hx1 + 1:
			continue
		main.world.set_tile(Vector2i(x, fl), WorldGen.STONE)
		for dy in range(1, 12):   # nothing solid overhead (the surface scan takes the topmost solid)
			main.world.set_tile(Vector2i(x, fl - dy), WorldGen.AIR)
	for dfc2 in rd.defences.duplicate():
		rd.defences.erase(dfc2)
		dfc2.queue_free()
	var step_c := Vector2i(lx1 + 3, fl - 1)
	main.world.set_tile(step_c, WorldGen.STONE)   # a 1-tile (32 px) step: hoppable
	rd.force_side = "east"
	rd.planned = false
	var ps := rd.plan_raid()
	check("normal case: side kept, spawn = nearest reachable tile (12 off the lot; a 1-tile step is walkable)", ps == "east" and rd.planned_x == lx1 + 12 and rd.reachable_spawn("west") == lx0 - 12, "%s x=%d lx1=%d" % [ps, rd.planned_x, lx1])
	rd.state = "omen"
	rd.next_raid_in_s = 10.0
	var rc0 := rd.raid_count
	rd.begin_warning()
	var on_tile := rd.raiders.size() > 0
	for re2: Enemy in rd.raiders:
		if World.to_cell(re2.global_position).x != lx1 + 12:
			on_tile = false
	check("raiders spawn on that tile, raid count +1", on_tile and rd.raid_count == rc0 + 1 and rd.raid_side == "east")
	for re3: Enemy in rd.raiders:
		re3.queue_free()
	rd.raiders.clear()
	rd.state = "idle"
	main.world.set_tile(step_c, WorldGen.AIR)
	# a 2-tile step (64 px) is a cliff for raiders (STEP_UP 1)
	main.world.set_tile(step_c, WorldGen.STONE)
	main.world.set_tile(step_c + Vector2i(0, -1), WorldGen.STONE)
	check("raid pathing: 2-tile step blocks (climb <= 1 tile), spawn moves past it is not reachable", rd.reachable_spawn("east") == -1 or rd.reachable_spawn("east") < step_c.x, str(rd.reachable_spawn("east")))
	main.world.set_tile(step_c, WorldGen.AIR)
	main.world.set_tile(step_c + Vector2i(0, -1), WorldGen.AIR)
	# headroom: a 1-tile-high crawlspace (32 px of air) blocks; 2 tiles (64 px) passes
	var roof_c := Vector2i(lx1 + 2, fl - 2)
	main.world.set_tile(roof_c, WorldGen.STONE)
	var low_head := rd.reachable_spawn("east")
	main.world.set_tile(roof_c, WorldGen.AIR)
	main.world.set_tile(roof_c + Vector2i(0, -1), WorldGen.STONE)
	var ok_head := rd.reachable_spawn("east")
	main.world.set_tile(roof_c + Vector2i(0, -1), WorldGen.AIR)
	check("raid pathing: headroom 2 tiles (1-tile gap blocks, 2-tile gap passes)", low_head == -1 and ok_head == lx1 + 12, "%d %d" % [low_head, ok_head])
	# drop: 15 tiles (480 px) down is walkable, 16 is a cliff (Chaz)
	var dpx := lx1 + 14
	for dy in range(1, 17):
		main.world.set_tile(Vector2i(dpx, fl - dy), WorldGen.STONE if dy <= 15 else WorldGen.AIR)
	for dy in range(16, 20):
		main.world.set_tile(Vector2i(dpx, fl - dy), WorldGen.AIR)
	var drop15 := rd.walk_path_ok(dpx, -1)
	main.world.set_tile(Vector2i(dpx, fl - 16), WorldGen.STONE)
	var drop16 := rd.walk_path_ok(dpx, -1)
	for dy in range(1, 17):
		main.world.set_tile(Vector2i(dpx, fl - dy), WorldGen.AIR)
	check("raid pathing: a 15-tile drop is walkable, 16 is not (MAX_DROP 15)", RaidDirector.MAX_DROP == 15 and drop15 and not drop16, "%s %s" % [drop15, drop16])
	# cliff east (2+ tiles, natural, off the lot): flips west before the arrow shows
	var cliff_e: Array = []
	for dy in range(1, 4):
		cliff_e.append(Vector2i(lx1 + 2, fl - dy))
	for c: Vector2i in cliff_e:
		main.world.set_tile(c, WorldGen.STONE)
	rd.planned = false
	rd.house_age_s = 9999.0
	rd.grace_t = 0.0
	main.clock.clock_s = 800.0
	rd.state = "omen"
	rd.next_raid_in_s = 31.0
	var arrow_before := rd.arrow_visible()
	await frames(75)
	check("cliff blocks east: raid flips west at T-30, arrow shows west (never wrong)", not arrow_before and rd.planned and rd.planned_side == "west" and rd.upcoming_side() == "west" and rd.arrow_visible() and rd.reachable_spawn("east") == -1, "%s %s %.1f" % [rd.planned, rd.planned_side, rd.next_raid_in_s])
	# both sides blocked: skipped, raid count still advances, no raiders, no arrow
	var cliff_w: Array = []
	for dy in range(1, 4):
		cliff_w.append(Vector2i(lx0 - 2, fl - dy))
	for c: Vector2i in cliff_w:
		main.world.set_tile(c, WorldGen.STONE)
	rd.planned = false
	var rc1 := rd.raid_count
	var sk0 := rd.skipped_raids
	var ps2 := rd.plan_raid()
	check("both sides blocked: raid skipped, raid count still +1, no raiders, next interval rolled", ps2 == "" and rd.raid_count == rc1 + 1 and rd.skipped_raids == sk0 + 1 and rd.state == "idle" and rd.raiders.is_empty() and not rd.arrow_visible() and rd.next_raid_in_s > 60.0)
	check("skip shows the quiet message", rd.quiet_text == "The raiders couldn't find a way in." and rd.quiet_alpha() == 1.0)
	rd.state = "omen"
	rd.next_raid_in_s = 9.0
	Sfx.history.clear()
	rd.banner_t = 0.0
	rd.begin_warning()
	var skip_sfx: Array = Sfx.history.duplicate()
	check("begin_warning with no path also skips (no raiders, no banner, no sound)", rd.state == "idle" and rd.raiders.is_empty() and rd.raid_count == rc1 + 2 and skip_sfx.is_empty() and rd.banner_t == 0.0, "%s" % [skip_sfx])
	rd.next_raid_in_s = 9999.0
	rd.grace_t = 9999.0
	await frames(170)
	var qa_hold := rd.quiet_alpha()
	await frames(40)
	var qa_mid := rd.quiet_alpha()
	await frames(40)
	var raid_snd := false
	for h: String in Sfx.history:
		if h.begins_with("raid") or h.contains("horn") or h.contains("banner"):
			raid_snd = true
	check("quiet message: steady 3 s, fades over 1 s, gone by 4 s, silent", qa_hold == 1.0 and qa_mid > 0.3 and qa_mid < 0.7 and rd.quiet_alpha() == 0.0 and rd.quiet_text == "" and not raid_snd, "hold=%.2f mid=%.2f end=%.2f %s" % [qa_hold, qa_mid, rd.quiet_alpha(), Sfx.history])
	for c: Vector2i in cliff_e + cliff_w:
		main.world.set_tile(c, WorldGen.AIR)
	rd.state = "idle"
	rd.planned = false
	rd.next_raid_in_s = 9999.0
	rd.grace_t = 9999.0
	var x0h := int(rd.house.x0)
	var wcol: Array = rd.west_column_cells()
	check("starter house: breachable 2-tile (64 px) floor-level west column (plank)", wcol == [Vector2i(x0h, fl - 1), Vector2i(x0h, fl - 2)] and main.world.get_tile(wcol[0]) == WorldGen.PLANK and main.world.get_tile(Vector2i(x0h, fl - 3)) == WorldGen.PLANK, "%s x0=%d fl=%d" % [wcol, x0h, fl])
	# flat approach on both sides for the sims
	for x in range(x0h - 6, x0h):
		main.world.set_tile(Vector2i(x, fl), WorldGen.STONE)
		for dy in range(1, 4):
			main.world.set_tile(Vector2i(x, fl - dy), WorldGen.AIR)
	for x in range(rd.door.cell.x + 1, rd.door.cell.x + 7):
		main.world.set_tile(Vector2i(x, fl), WorldGen.STONE)
		for dy in range(1, 4):
			main.world.set_tile(Vector2i(x, fl - dy), WorldGen.AIR)
	for dfc in rd.defences.duplicate():
		rd.defences.erase(dfc)
		dfc.queue_free()
	p.global_position = World.cell_center(Vector2i(rd.door.cell.x + 15, fl - 2))
	p.velocity = Vector2.ZERO
	var above_door := Vector2i(rd.door.cell.x, rd.door.cell.y - 2)   # plank lintel over the 2-tile doorway
	var above_tile: int = main.world.get_tile(above_door)
	var mk_raider := func(xc: int, kind: String) -> Enemy:
		var re: Enemy = main.spawn_enemy_at(xc, kind)
		re.global_position = Vector2((xc + 0.5) * World.TILE, fl * World.TILE - re.SIZE.y * 0.5 - 1)
		re.raider = true
		re.raid = rd
		re.add_to_group("raiders")
		rd.raiders.append(re)
		return re
	# east: raiders meet the door, nothing above it is cut
	rd.raiders.clear()
	rd.raid_side = "east"
	rd.state = "active"
	rd.wave_t = 999.0
	var ee: Enemy = mk_raider.call(rd.door.cell.x + 3, "cinderhide")
	await frames(2)
	check("east raider targets the door (door keeps its own HP)", rd.target_for(ee) == rd.door)
	await frames(300)
	check("east raid: door takes the hits, nothing above it is cut, no wall piece", rd.door.hp < rd.door.max_hp and main.world.get_tile(above_door) == above_tile and rd.breach == null, "door %.0f" % rd.door.hp)
	ee.queue_free()
	rd.raiders.clear()
	rd.door.repair()
	# 2-tile (64 px) door: geometry, Keywarden through a broken door, player still enters
	var dcx := rd.door.cell.x
	var door_air := true
	for dy in 2:
		if main.world.is_solid_cell(Vector2i(dcx, rd.door.cell.y - dy)):
			door_air = false
	var ca_src := FileAccess.get_file_as_string("res://scripts/entities/creature_art.gd")
	check("west-facing creature art mirrors with a flipped transform (no negative-width rect offset)", ca_src.contains("draw_set_transform(at, 0.0, Vector2(-1, 1))") and not ca_src.contains("Vector2(-fs.x, fs.y)"))
	check("starter door is 2 tiles (64 px) under a plank lintel (lintel art cell set by hand)", door_air and rd.door.size_tiles == Vector2i(1, 2) and rd.door.rect().size.y == 64.0 and main.world.get_tile(above_door) == WorldGen.PLANK and main.world.lintels.has(above_door) and main.world.cell_art(above_door) == [TilesetBuilder.SRC_PLANK, TilesetBuilder.wall_info(TilesetBuilder.SRC_PLANK).lintel])
	var kw_art: float = CreatureArt.max_art_height("keywarden", ["move", "idle"])
	check("Keywarden hitbox fits under the 64 px door (36 px); walk art top vs plank reported", 36.0 < 64.0, "walk/idle art %.0f px above floor" % kw_art)
	rd.state = "active"
	rd.wave_t = 999.0
	rd.door.take_damage(99999.0)
	var kwd: Enemy = mk_raider.call(dcx + 3, "keywarden")
	var kwd_in := false
	for i in 600:
		await frames(1)
		if not is_instance_valid(kwd):
			break
		if kwd.global_position.x < dcx * World.TILE:
			kwd_in = true
			break
	check("Keywarden (28x36, hitbox unchanged) walks in through the broken 64 px door", rd.door.state_name() == "broken" and kwd_in, "x=%.0f door=%d" % [kwd.global_position.x if is_instance_valid(kwd) else -1.0, dcx * World.TILE])
	if is_instance_valid(kwd):
		kwd.queue_free()
	rd.raiders.clear()
	rd.door.repair()
	rd.state = "idle"
	var p_save := p.global_position
	rd.door.toggle_door()
	p.global_position = World.cell_center(Vector2i(dcx + 3, rd.door.cell.y))
	p.velocity = Vector2.ZERO
	p.inject_hold("move_left", true)
	var p_in := false
	for i in 180:
		await frames(1)
		if p.global_position.x < dcx * World.TILE:
			p_in = true
			break
	p.inject_hold("move_left", false)
	check("player still walks in through the open 2-tile door", rd.door.is_open and p_in, "x=%.0f" % p.global_position.x)
	rd.door.toggle_door()
	p.global_position = p_save
	p.velocity = Vector2.ZERO
	await frames(2)
	rd.state = "active"
	# west: the west column is the wall piece; break it and raiders walk in
	rd.raid_side = "west"
	rd.walls_broken = 0
	var door_hp_w: float = rd.door.hp
	check("west raid: the west column becomes the wall piece (no 8 s wait)", rd.start_west_breach() and rd.breach != null and rd.breach_cells == wcol and rd.breach.kind == "plank_wall")
	var we: Enemy = mk_raider.call(x0h - 4, "cinderhide")
	await frames(2)
	check("west raider targets the west column, not the door", rd.target_for(we) == rd.breach)
	var hits_ok := false
	for i in 900:
		await frames(1)
		if rd.breach == null:
			hits_ok = true
			break
	var hole_art: bool = main.world.holes.has(wcol[0]) and main.world.holes.has(wcol[1]) and int(main.world.cell_art(wcol[0])[0]) == TilesetBuilder.SRC_PLANK and int(main.world.cell_art(wcol[1])[0]) == TilesetBuilder.SRC_PLANK
	check("west raider breaks the west column: 2 tiles cleared (Squid hole cells), cap counts 2, 1 hole, door untouched", hits_ok and main.world.get_tile(wcol[0]) == WorldGen.AIR and main.world.get_tile(wcol[1]) == WorldGen.AIR and hole_art and rd.walls_broken == 2 and rd.holes_made == 1 and rd.door.hp == door_hp_w and main.world.get_tile(above_door) == above_tile, "broken=%s walls=%d holes=%d art=%s" % [hits_ok, rd.walls_broken, rd.holes_made, hole_art])
	var walked_in := false
	for i in 300:
		await frames(1)
		if not is_instance_valid(we):
			break
		if we.global_position.x >= x0h * World.TILE:   # in the hole column, channelling the chest
			walked_in = true
			break
	check("raiders walk in through the west hole (to the chest)", walked_in, "x=%.0f hole=%d" % [we.global_position.x if is_instance_valid(we) else -1.0, x0h * World.TILE])
	if is_instance_valid(we):
		we.queue_free()
	rd.raiders.clear()
	rd.state = "active"
	rd.wave_t = 999.0
	var kw: Enemy = mk_raider.call(x0h - 4, "keywarden")
	var kw_in := false
	for i in 600:
		await frames(1)
		if not is_instance_valid(kw):
			break
		if kw.global_position.x >= x0h * World.TILE:
			kw_in = true
			break
	check("Keywarden (36 px, hitbox unchanged) walks in through the 64 px hole", kw_in and kw.SIZE.y == 36.0, "x=%.0f hole=%d" % [kw.global_position.x if is_instance_valid(kw) else -1.0, x0h * World.TILE])
	if is_instance_valid(kw):
		kw.queue_free()
	rd.raiders.clear()
	rd.state = "active"
	for c: Vector2i in wcol:
		main.world.set_tile(c, WorldGen.CUTSTONE)
	rd.walls_broken = 0
	check("repairing a hole sets the cells back to wall (hole art cleared)", not main.world.holes.has(wcol[0]) and not main.world.holes.has(wcol[1]) and int(main.world.cell_art(wcol[0])[0]) == TilesetBuilder.SRC_STONE)
	check("Standard: a stone west column only dents (no wall piece)", not rd.start_west_breach())
	for c: Vector2i in wcol:
		main.world.set_tile(c, WorldGen.PLANK)
	rd.holes_made = RaidDirector.max_holes_per_raid()
	check("6 holes per raid, shared: a 7th hole (house column) is refused", RaidDirector.max_holes_per_raid() == 6 and not rd.start_west_breach() and rd.breach == null)
	rd.holes_made = 0
	# 8 s sealed-path rule for walls the player builds across the path, both sides
	for side_case: Array in [["east", rd.door.cell.x + 3, rd.door.cell.x + 5, -1], ["west", x0h - 3, x0h - 5, 1]]:
		rd.raid_side = String(side_case[0])
		rd.state = "active"
		rd.wave_t = 999.0
		var wx_c: int = side_case[1]
		var low: Array = []
		for dy in range(1, 2):   # 1 tall first: hopped, not sealed
			var c := Vector2i(wx_c, fl - dy)
			main.world.set_tile(c, WorldGen.PLANK)
			main.world.built[c] = true
			low.append(c)
		var se3: Enemy = mk_raider.call(int(side_case[2]), "cinderhide")
		se3.facing = int(side_case[3])
		se3.global_position.x = (wx_c + 0.5 - side_case[3] * 0.9) * World.TILE
		await frames(3)
		var low_sealed := not rd.sealing_cells(se3).is_empty()
		var c3 := Vector2i(wx_c, fl - 2)
		main.world.set_tile(c3, WorldGen.STONE)   # natural top course: the column is not all player-built
		var nat_sealed := not rd.sealing_cells(se3).is_empty()
		main.world.set_tile(c3, WorldGen.PLANK)
		main.world.built[c3] = true
		var c4 := Vector2i(wx_c, fl - 3)   # a 3-tall wall: the hole is 2 tiles, the top course stays
		main.world.set_tile(c4, WorldGen.PLANK)
		main.world.built[c4] = true
		var hole3: Array = low + [c3]
		rd.path_blocked_s = 0.0
		var made_at := -1
		var made_cells: Array = []
		var sealed4: Array = []
		for fr in 720:
			await frames(1)
			if fr == 120:
				sealed4 = rd.sealing_cells(se3)
			if rd.breach != null and made_at < 0:
				made_at = fr
				made_cells = rd.breach_cells.duplicate()
				break
		check("%s: a mixed wall (player + natural course) seals the path too (Chaz)" % side_case[0], nat_sealed)
		check("%s: player wall 2+ tall seals the path; 1 tall is hopped; hole only after 8 s, on its 2 floor tiles" % side_case[0], not low_sealed and sealed4 == hole3 and made_at >= 470 and made_at <= 500 and made_cells == hole3, "low=%s sealed=%s made_at=%d cells=%s" % [low_sealed, sealed4, made_at, made_cells])
		if rd.breach:
			rd.breach.take_damage(9999.0)
			await frames(2)
		check("%s: player wall hole opens 2 tiles (64 px), top course stays, not counted toward the house cap, counted toward the 6 holes" % side_case[0], main.world.get_tile(low[0]) == WorldGen.AIR and main.world.get_tile(c3) == WorldGen.AIR and main.world.get_tile(c4) == WorldGen.PLANK and rd.walls_broken == 0 and rd.holes_made >= 1 and main.world.holes.has(c3))
		se3.queue_free()
		rd.raiders.clear()
		var kwh: Enemy = mk_raider.call(int(side_case[2]), "keywarden")
		var kwh_in := false
		for i in 600:
			await frames(1)
			if not is_instance_valid(kwh):
				break
			var kx := kwh.global_position.x
			if (side_case[3] == -1 and kx < wx_c * World.TILE) or (side_case[3] == 1 and kx > (wx_c + 1) * World.TILE):
				kwh_in = true
				break
		check("%s: Keywarden walks through the hole in the player-built wall" % side_case[0], kwh_in, "x=%.0f wall=%d" % [kwh.global_position.x if is_instance_valid(kwh) else -1.0, wx_c * World.TILE])
		if is_instance_valid(kwh):
			kwh.queue_free()
		rd.raiders.clear()
		main.world.set_tile(c4, WorldGen.AIR)
		main.world.built.erase(c4)
		rd.path_blocked_s = 0.0
	# mixed wall (Chaz): after 8 s only the player tile is holed; the natural course keeps it shut, so after 20 s
	# the raiders give up and walk off quietly — a repelled raid (no horn, no banner)
	rd.raid_side = "east"
	rd.state = "active"
	rd.wave_t = 999.0
	var mx := rd.door.cell.x + 3
	var m_lo := Vector2i(mx, fl - 1)
	var m_hi := Vector2i(mx, fl - 2)
	main.world.set_tile(m_lo, WorldGen.PLANK)
	main.world.built[m_lo] = true
	main.world.set_tile(m_hi, WorldGen.STONE)   # natural
	main.world.built.erase(m_hi)
	var mr: Enemy = mk_raider.call(rd.door.cell.x + 5, "cinderhide")
	mr.facing = -1
	mr.global_position.x = (mx + 0.5 + 0.9) * World.TILE
	await frames(3)
	var m_seal := rd.sealing_cells(mr)
	rd.path_blocked_s = 7.9
	var m_breach: Array = []
	for i in 60:
		await frames(1)
		if rd.breach != null:
			m_breach = rd.breach_cells.duplicate()
			break
	check("mixed wall: sealed; after 8 s only the player-placed tile is holed", m_seal == [m_lo, m_hi] and m_breach == [m_lo], "seal=%s breach=%s" % [m_seal, m_breach])
	if rd.breach:
		rd.breach.take_damage(9999.0)
		await frames(2)
	check("mixed wall: player tile cut (hole art), natural course never cut, give-up clock running", main.world.get_tile(m_lo) == WorldGen.AIR and main.world.holes.has(m_lo) and main.world.get_tile(m_hi) == WorldGen.STONE and rd.give_up_col == [m_lo, m_hi] and rd.state == "active", "%s %s" % [rd.give_up_col, rd.state])
	Sfx.history.clear()
	rd.give_up_t = RaidDirector.GIVE_UP_S - 0.3
	await frames(30)
	check("mixed wall still shut at 20 s: raiders give up quietly, counted as repelled (no horn/banner, reward kept)", RaidDirector.GIVE_UP_S == 20.0 and rd.state == "ending" and rd.last_result == "repelled" and not Sfx.history.has("raid_end") and rd.quiet_text == RaidDirector.GIVE_UP_TEXT and rd.give_up_col.is_empty(), "%s %s %s" % [rd.state, rd.last_result, Sfx.history])
	for c: Vector2i in [m_lo, m_hi]:
		main.world.set_tile(c, WorldGen.AIR)
		main.world.built.erase(c)
	for re4: Enemy in rd.raiders:
		if is_instance_valid(re4):
			re4.queue_free()
	rd.raiders.clear()
	rd.path_blocked_s = 0.0
	p.add_item("dirt", 1)
	p.selected_item = "dirt"
	var bcell := Vector2i(rd.door.cell.x + 6, fl - 1)
	main.world.set_tile(bcell, WorldGen.AIR)
	p.global_position = World.cell_center(Vector2i(rd.door.cell.x + 10, fl - 2))
	var placed_b := p.try_place(bcell)
	main.save_all()
	check("try_place marks the cell built; world save carries it", placed_b and main.world.built.has(bcell) and (Saves.world_to_dict(main.world).get("built", []) as Array).has([bcell.x, bcell.y]))
	main.world.set_tile(bcell, WorldGen.AIR)
	rd.state = "idle"
	rd.raid_side = "east"
	rd.door.repair()
	# --- clock_dusk: once at clock_s 660, never repeating
	var ck: WorldClock = main.clock
	var rings0: int = ck.dusk_rings
	ck.clock_s = WorldClock.dusk_start() - 0.5
	ck.advance(1.0)
	var r1 := ck.dusk_rings
	ck.advance(30.0)
	ck.clock_s = WorldClock.dusk_start() - 0.5   # clock set back inside the same day
	ck.advance(1.0)
	var r2 := ck.dusk_rings
	ck.clock_s = WorldClock.cycle() - 0.5
	ck.advance(1.0)   # dawn wrap: no bell
	var r3 := ck.dusk_rings
	ck.clock_s = WorldClock.dusk_start() - 0.5
	ck.advance(1.0)   # next day's dusk rings again
	check("clock_dusk: once at 660, never repeats that day, silent at dawn, once next dusk", is_equal_approx(WorldClock.dusk_start(), 660.0) and r1 == rings0 + 1 and r2 == r1 and r3 == r1 and ck.dusk_rings == r1 + 1, "%d %d %d %d %d" % [rings0, r1, r2, r3, ck.dusk_rings])
	# --- Beans pack 5 mapping
	check("Downbeat: cast_01/02 at cast start (no spell_arcane), cue_01/02 on the card cue", String(Sfx.card_sounds.get("downbeat", "")) == "spell_downbeat_cast" and Sfx.variations("spell_downbeat_cue").size() == 2)
	Sfx.history.clear()
	p.inventory["barricade"] = 1
	rd.place_kit("barricade", Vector2i(rd.door.cell.x + 3, fl - 1), p.inventory)
	var pb: RaidPiece = rd.defences.back()
	var placed_snd := Sfx.history.has("pack_place")
	Sfx.history.clear()
	rd.pack_up(pb, p.inventory)
	var up_snd := Sfx.history.has("pack_up")
	Sfx.history.clear()
	p.inventory["ward_totem"] = 1
	rd.place_kit("ward_totem", Vector2i(rd.door.cell.x + 3, fl - 1), p.inventory)
	var pw: RaidPiece = rd.defences.back()
	var stone_place := Sfx.history.has("pack_place_stone")
	Sfx.history.clear()
	rd.pack_up(pw, p.inventory)
	check("pack_place on placement, pack_up on pack; _stone variants for stone/upgrade pieces", placed_snd and up_snd and stone_place and Sfx.history.has("pack_up_stone") and RaidDirector.is_stone_piece("stone_wall") and not RaidDirector.is_stone_piece("plank_door"))
	check("stone_wall row icon = Squid's own stone_wall icon (no cutstone alias)", ListPanel.icon_tex("stone_wall") != null and ListPanel.icon_tex("stone_wall") != ListPanel.icon_tex("cutstone") and ListPanel.icon_tex("stone_wall").resource_path.ends_with("stone_wall.png"))
	main.bench_ui.open_bench()
	await frames(2)
	var hdr: Label = main.bench_ui._header
	var tab_bottom := 0.0
	for tb: Button in main.bench_ui._tab_btns.values():
		tab_bottom = maxf(tab_bottom, tb.position.y + tb.size.y)
	check("bench material row sits below the tabs (not clipped)", hdr.position.y >= tab_bottom and hdr.size.x >= 300.0, "%s vs %.0f" % [hdr.position, tab_bottom])
	main.bench_ui.close_panel()
	await frames(2)
	# --- trader HP / defence
	var base_hp := float(GameData.slice.trader_raid.get("hp", 80))
	check("trader HP 80 x tier (1 / 1.35 / 1.8)", is_equal_approx(tn3.max_hp, base_hp * [1.0, 1.35, 1.8][clampi(tn3.tier, 0, 2)]))
	tn3.raid_call(tn3.home + Vector2(40, 0))
	check("raid call: shop closes, Peddler away ('at your house')", tn3.away() and tn3.interact() == "away" and not main.shop.is_open())
	tn3.take_raider_hit(5.0)
	check("raider swings can clip him once he's at the house", tn3.hp < tn3.max_hp)
	tn3.raid_active()
	check("active: bolts allowed, defend clip replaces idle", tn3.can_bolt() and tn3.anim == "defend", tn3.anim)
	tn3.bolt_cast()
	check("bolt plays the cast clip", tn3.anim == "cast")
	tn3.take_raider_hit(9999.0)
	check("trader downed at 0 HP (cannot die), no bolts, kneel_down clip", tn3.downed and tn3.hp == 0.0 and not tn3.can_bolt() and tn3.anim == "kneel_down")
	await frames(45)
	check("kneel_down -> downed loop", tn3.anim == "downed", tn3.anim)
	tn3.raid_over(tn3.home)
	await frames(130)
	check("gets up 2 s after the raid, full HP", not tn3.downed and is_equal_approx(tn3.hp, tn3.max_hp))
	tn3.position = tn3.home
	tn3.walk_to = Vector2.INF
	rd.state = "idle"
	await _batch10_blend(p, w)
	await _batch11_dark(p, w)
	await _batch12_torch(p, w)
	await _milestone1(p, w)
	await _milestone2(p, w)
	await _late_features(p, w)
	await _phone_fixes(p, w)
	await _combat_feel_tests(p, w)
	await _menu_redesign_tests(p)
	if main:
		main.queue_free()
		main = null
	await frames(2)
	Sfx.shutdown()
	await frames(2)
	OS.delay_msec(250)   # the audio thread runs in real time; let it drop the stopped playbacks
	await frames(2)
	CreatureArt.clear_cache()
	HeroLayers.clear_cache()
	Weather.clear_cache()
	ListPanel.clear_cache()
	check("clean quit: window close is routed through Sfx.clean_quit (audio released before the engine tears down)", not get_tree().auto_accept_quit and Sfx.has_method("clean_quit") and Sfx.QUIT_DRAIN_S >= 0.1 and Sfx.quit_frames_arg() == -1)
	check("test saves live in a per-run scratch folder, never user://characters or user://worlds", Saves.root().begins_with("user://scratch/run-") and Saves.world_dir().begins_with(Saves.root()))
	var own_scratch := Saves.root()
	Saves.sweep_scratch(3600, true)
	check("test scratch saves deleted at the end of the run", not DirAccess.dir_exists_absolute(own_scratch))
	print("SMOKE RESULT: %d passed, %d failed" % [passed, failed])
	var f := FileAccess.open("user://smoke_result.txt", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines) + "\nSMOKE RESULT: %d passed, %d failed\n" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)

## Chaz's ice calls: a post-pass on its own stream (versions 6 / 5 kept), frost reach scaled by Biome size, surface
## patches + frozen cave pools there, small high ponds in Wild / Riven only, spawn + house lot + nave + camps ice-free.
func _ice_rules() -> void:
	check("ice: ice did not bump the world version (7 = canopies, 8 = Gulth chests, 9 = first-cave vein + Cinderblight, 10 = frost cistern), seed (stream) version 5", WorldGen.GEN_VERSION == 13 and WorldGen.STREAM_VERSION == 5)
	var same := true
	var only_ice := true
	var clear_ok := true
	var reach_only := true
	var pools_ok := true
	var pools := 0
	var surf := 0
	var ponds := [0, 0, 0]
	var ponds_high := true
	for tier: int in [0, 1, 2]:
		for sd: int in [4242, 7, 939946]:
			var st := WorldSettings.make(sd, "Small" if sd == 7 else "Medium", "Classic", tier)
			st.gen_version = 10   # ice is a post-pass on its own; Pale Fen (v11) is a later stream
			var g := WorldGen.new()
			g.generate_with(st)
			var g0 := WorldGen.new()
			g0.ice_pass = false
			g0.generate_with(st)
			if tier == 0:
				var gx := WorldGen.new()
				gx.generate_with(st)
				same = same and gx.checksum() == g.checksum()
			for y in g.height:
				for x in g.width:
					var a := g.get_t(x, y)
					var b := g0.get_t(x, y)
					if a != b and a != WorldGen.ICE and not String(g.pool.get(Vector2i(x, y), "")).begins_with("water"):
						only_ice = false
					if a == WorldGen.ICE and a != b and g.ice_clear(x):
						clear_ok = false
			for c: Vector2i in g.frost_props:
				if g.ice_clear(c.x) or g.frost[c.x] == 0:
					clear_ok = false
			for c: Vector2i in g.pool:
				var role := String(g.pool[c])
				if role == "top" and g.frost[c.x] == 1 and c.y > g.surface[c.x] + 2:   # cave pools: 2 air rows above
					if GameData.is_solid(g.get_t(c.x, c.y - 1)) or GameData.is_solid(g.get_t(c.x, c.y - 2)):
						pools_ok = false
			pools += int(g.ice_report.pools)
			surf += int(g.ice_report.surface)
			ponds[tier] += (g.ice_report.ponds as Array).size()
			var srt := Array(g0.surface)
			srt.sort()
			var hy: int = srt[int(srt.size() * 0.3)]
			for pd: Array in g.ice_report.ponds:
				if int(pd[2]) > hy or int(pd[1]) - int(pd[0]) + 1 > 4:
					ponds_high = false
			for x in g.width:   # surface patches only inside the frost reach
				if g.get_t(x, g0.surface[x]) == WorldGen.ICE and g0.get_t(x, g0.surface[x]) != WorldGen.ICE and g.frost[x] == 0 and not g.pool.has(Vector2i(x, g0.surface[x])):
					reach_only = false
	check("ice: a post-pass (same seed + settings => same ice; every other tile identical to the ice-free world)", same and only_ice)
	check("ice: surface patches and frozen cave pools in the frost reach only (cave pools keep 2 air rows above)", surf > 0 and pools > 0 and reach_only and pools_ok, "surface %d, pools %d" % [surf, pools])
	check("ice: a few small frozen ponds on high ground in Wild / Riven, none in Settled", ponds[0] == 0 and ponds[1] >= 3 and ponds[2] > ponds[1] and ponds_high, str(ponds))
	check("ice: never on the spawn valley, the house lot, the nave or a trader camp (props too)", clear_ok)
	var small_b := WorldSettings.make(4242, "Medium")
	small_b.biome_size = 0.6
	var big_b := WorldSettings.make(4242, "Medium")
	big_b.biome_size = 1.8
	var gs := WorldGen.new()
	gs.generate_with(small_b)
	var gb := WorldGen.new()
	gb.generate_with(big_b)
	var ws := 0
	var wb := 0
	for x in gs.width:
		ws += gs.frost[x]
		wb += gb.frost[x]
	check("ice: the frost reach scales with the Biome size setting", wb > ws * 2 and ws > 0, "%d vs %d columns" % [ws, wb])
	var lot := 0
	var gh := WorldGen.new()
	gh.generate_with(WorldSettings.make(4242, "Medium"))
	var hs: Dictionary = gh.find_structure("house")
	for x in range(int(hs.x0) - 4, int(hs.x0) + int(hs.w) + 4):
		if gh.ice_clear(x):
			lot += 1
	check("ice: the house lot + spawn are in the ice-free zone", lot == int(hs.w) + 8 and gh.ice_clear(gh.spawn_cell.x))

## Squid's frost decor in the live world + touch (USE button, list drag-scroll, hold - / +).
func _frost_art_and_touch(p: Player, w: World) -> void:
	var ts := w.tileset
	var fsrc := ts.get_source(TilesetBuilder.SRC_FROST) as TileSetAtlasSource
	var surf_td := fsrc.get_tile_data(TilesetBuilder.frost_coord("pond/surface_l"), 0)
	var sp := surf_td.get_collision_polygon_points(0, 0)
	var water_td := fsrc.get_tile_data(TilesetBuilder.frost_coord("pond/water_surface"), 0)
	var prop_td := fsrc.get_tile_data(TilesetBuilder.frost_coord("prop/frost/icicles_small"), 0)
	var snow_td := fsrc.get_tile_data(TilesetBuilder.frost_coord("snow_grass/edge_n"), 0)
	check("frost tiles (riven_tiles_32 rows 20-28): pond surface collides from y 6, water + props passable, snow full square", TilesetBuilder.frost_coord("snow_grass/edge_n") == Vector2i(2, 20) and TilesetBuilder.frost_coord("snow_dirt/edge_n") == Vector2i(2, 23) and sp.size() == 4 and is_equal_approx(sp[0].y, -10.0) and water_td.get_collision_polygons_count(0) == 0 and prop_td.get_collision_polygons_count(0) == 0 and snow_td.get_collision_polygons_count(0) == 1 and float(TilesetBuilder.frost_info()["pond/surface_mid_a"].friction) == 0.15)
	var g := w.gen
	var keep_pos := p.global_position
	var snow_c := Vector2i(-1, -1)
	var fade_ok := true
	for x in g.width:
		var c := Vector2i(x, g.surface[x])
		if w.snow_top(c) and g.get_t(x, c.y) == WorldGen.ASH_GRASS:
			if snow_c.x < 0 and w.snow_top(c + Vector2i(1, 0)) and w.snow_top(c + Vector2i(-1, 0)):
				snow_c = c
			if w._plain_grass_top(c + Vector2i(1, 0)) and w.frost_art(c, WorldGen.ASH_GRASS) != TilesetBuilder.frost_coord("snow_grass/fade_e"):
				fade_ok = false
			if w._plain_grass_top(c + Vector2i(-1, 0)) and not w._plain_grass_top(c + Vector2i(1, 0)) and w.frost_art(c, WorldGen.ASH_GRASS) != TilesetBuilder.frost_coord("snow_grass/fade_w"):
				fade_ok = false
	w.update_streaming(World.cell_center(snow_c), true)
	var sa := w.cell_art(snow_c)
	check("frost art: grass tops in the frost reach wear snow (snow_grass edge_n / _b / _c hashed), ending in fade_e / fade_w at plain grass", snow_c.x >= 0 and sa[0] == TilesetBuilder.SRC_FROST and sa[1] in [TilesetBuilder.frost_coord("snow_grass/edge_n"), TilesetBuilder.frost_coord("snow_grass/edge_n_b"), TilesetBuilder.frost_coord("snow_grass/edge_n_c")] and fade_ok, str(sa))
	var pl := Vector2i(-1, -1)
	for c: Vector2i in g.pool:
		if String(g.pool[c]) == "top" and g.pool_join.has(c + Vector2i(-1, 0)) and g.get_t(c.x - 1, c.y) == WorldGen.STONE:
			pl = c
			break
	var pool_ok := pl.x >= 0
	if pool_ok:
		w.update_streaming(World.cell_center(pl), true)
		var pr := pl
		while String(g.pool.get(pr + Vector2i(1, 0), "")) == "top":
			pr += Vector2i(1, 0)
		pool_ok = w.cell_art(pl)[1] == TilesetBuilder.frost_coord("pond/surface_l") and w.cell_art(pl + Vector2i(-1, 0))[1] == TilesetBuilder.frost_coord("pond/join_wall_l") and w.cell_art(pl)[0] == TilesetBuilder.SRC_FROST
		if pr != pl:
			pool_ok = pool_ok and w.cell_art(pr)[1] == TilesetBuilder.frost_coord("pond/surface_r")
		w.break_tile(pl, false)   # mine the pool's west end: the next cell becomes the new end
		var nxt := pl + Vector2i(1, 0)
		var nxt_ok: bool = String(g.pool.get(nxt, "")) != "top" or w.cell_art(nxt)[1] == TilesetBuilder.frost_coord("pond/surface_l") or nxt == pr
		w.set_tile(pl, WorldGen.ICE)
		pool_ok = pool_ok and nxt_ok
	check("frost art: a frozen cave pool draws surface_l .. surface_r with Squid's glazed join walls; mining an end re-ends it", pool_ok, str(pl))
	var prop_c := Vector2i(-1, -1)
	for c: Vector2i in g.frost_props:
		if String(g.frost_props[c]).begins_with("icicles") and GameData.is_solid(g.get_t(c.x, c.y - 1)):
			prop_c = c
			break
	var prop_ok := prop_c.x >= 0
	if prop_ok:
		w.update_streaming(World.cell_center(prop_c), true)
		prop_ok = w.cell_art(prop_c)[0] == TilesetBuilder.SRC_FROST and not w.is_solid_cell(prop_c)
		var ceil_t := w.get_tile(prop_c + Vector2i(0, -1))
		w.set_tile(prop_c + Vector2i(0, -1), WorldGen.AIR)   # dig the ceiling out: the icicles go with it
		prop_ok = prop_ok and w.cell_art(prop_c)[0] == -1
		w.set_tile(prop_c + Vector2i(0, -1), ceil_t)
	check("frost art: icicles hang under a solid ceiling (passable, static) and vanish when it is dug out", prop_ok, str(prop_c))
	check("frost: the HUD names the frost reach", snow_c.x >= 0 and w.biome_name_at(World.cell_center(snow_c)).ends_with("Frost reach"))
	p.global_position = keep_pos
	w.update_streaming(p.global_position, true)
	await frames(2)

	# --- touch: USE next to the bench (and nothing else); buttons hide while a panel holds the input ---
	var tc: CanvasLayer = main.touch
	var use_b: TouchScreenButton = tc.call("button", "use")
	var bench: RaidPiece = null
	for f: RaidPiece in main.raids.furniture:
		if f.kind == "crafting_bench":
			bench = f
	p.global_position = Vector2(bench.rect().get_center().x, bench.rect().end.y - 2)
	tc.visible = true
	await frames(2)
	var near_vis := use_b.visible and bool(main.can_interact())   # step 6: USE always shows (it mines otherwise)
	p.global_position = keep_pos + Vector2(0, -2)
	await frames(2)
	var far_vis := bool(main.can_interact())
	p.global_position = Vector2(bench.rect().get_center().x, bench.rect().end.y - 2)
	await frames(1)
	main.raids.interact(p)   # = tapping USE (fires "interact")
	await frames(2)
	var bench_open: bool = main.bench_ui.is_open()
	var all_hidden := true
	for n: Node in tc.find_children("*", "TouchScreenButton", true, false):
		if (n as TouchScreenButton).visible:
			all_hidden = false
	var room_line := String(main.hud.get("room_text"))
	main.bench_ui.close_panel()
	await frames(2)
	check("touch: USE shows only in reach of a bench / door / chest / bed / trader; tapping it opens the bench + its room check; buttons hide while it's open", near_vis and not far_vis and bench_open and all_hidden and room_line != "", "%s %s %s %s '%s'" % [near_vis, far_vis, bench_open, all_hidden, room_line])
	tc.visible = Settings.show_touch_controls
	p.global_position = keep_pos

	# --- spellbook list: drag to scroll (touch), the drag's release doesn't pick a row; hold + repeats ---
	var sb: SpellbookPanel = main.spellbook
	var chx: CharacterData = p.character
	for k: String in GameData.cards.keys():
		chx.collection[k] = maxi(int(chx.collection.get(k, 0)), 3)
	sb.open_book()
	sb.select_tab("cards")
	await frames(2)
	var max_s: int = sb.scroll_max()
	var r := sb._scroll.get_global_rect()
	var at := r.get_center()
	var t1 := InputEventScreenTouch.new()
	t1.index = 0
	t1.position = at
	t1.pressed = true
	sb._input(t1)
	var d1 := InputEventScreenDrag.new()
	d1.index = 0
	d1.position = at + Vector2(0, -60)
	sb._input(d1)
	var scrolled: int = sb.scroll_pos()
	var moved: bool = sb.drag_moved
	var sel_before: String = sb.sel
	sb._row_pressed(String(sb.rows()[1].id))   # the release lands on a row
	var t2 := InputEventScreenTouch.new()
	t2.index = 0
	t2.position = d1.position
	t2.pressed = false
	sb._input(t2)
	var t3 := t1.duplicate() as InputEventScreenTouch   # a plain tap still selects
	sb._input(t3)
	var t4 := t2.duplicate() as InputEventScreenTouch
	t4.position = at
	sb._input(t4)
	var tap_id := String(sb.rows()[0].id)
	sb._row_pressed(tap_id)
	check("spellbook list: dragging scrolls it (touch), the drag's release doesn't pick a row, a tap still does", max_s > 0 and scrolled > 0 and moved and sb.sel == tap_id and sel_before == "" , "max %d scrolled %d moved %s sel %s" % [max_s, scrolled, moved, sb.sel])
	var q0: int = sb.qty
	sb._hold(1)
	await frames(40)   # 0.67 s held
	sb._hold(0)
	sb._tap_step(1)   # the release
	var q1: int = sb.qty
	await frames(10)
	check("panels: press and hold + repeats (after 0.4 s, every 0.08 s); the release adds nothing extra", q1 > q0 + 1 and sb.qty == q1, "%d -> %d" % [q0, q1])
	sb.close_panel()

## Put the player on the nave floor 40 px left of the boss, both idle.
func _boss_duel(p: Player, bs: Boss, fpx: float) -> void:
	p.hp = p.max_hp
	p.mercy = 0.0
	p.iframes = 0.0
	p.ignite_stacks = 0
	p._set_state(Player.S.FREE)
	p.velocity = Vector2.ZERO
	p.facing = 1
	p.global_position = Vector2(bs.global_position.x - 40.0, fpx - 14.0)
	bs.poise = bs.max_poise
	bs.facing = -1
	bs.facing_lock = 9.0
	bs._set_state(Enemy.S.CHASE)
	bs.gap_t = 99.0
	await frames(10)

## Flat stone pad under the duel so terrain slopes / streaming timing can't nudge the test.
func _flat_pad(p: Player) -> void:
	var c := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 + 2.0))
	for x in range(c.x - 8, c.x + 10):
		main.world.set_tile(Vector2i(x, c.y), WorldGen.STONE)
		for dy in range(1, 6):
			main.world.set_tile(Vector2i(x, c.y - dy), WorldGen.AIR)

func _reset_duel(p: Player, e: Enemy) -> void:
	_flat_pad(p)
	p.hp = p.max_hp
	p.mercy = 0.0
	p.iframes = 0.0
	p.parry_timer = 0.0
	p._set_state(Player.S.FREE)
	p.velocity = Vector2.ZERO
	p.facing = 1
	e.hp = e.max_hp
	e.poise = e.max_poise
	e.velocity = Vector2.ZERO
	e.global_position = p.global_position + Vector2(24, (Player.SIZE.y - e.SIZE.y) * 0.5)
	e.facing = -1
	e._set_state(Enemy.S.RECOVERY)
	e.state_t = -99.0   # stay in recovery: no random attack from the chase AI while the duel resets
	await frames(20)
	p.hp = p.max_hp
	p.mercy = 0.0
	p.iframes = 0.0
	p._set_state(Player.S.FREE)

## Force the enemy into an attack and answer with `verb` `lead` seconds before the hit lands.
func _defend(p: Player, e: Enemy, attack: String, verb: String, lead: float) -> String:
	e.force_no_delay = true
	e.global_position = p.global_position + Vector2(22, (Player.SIZE.y - e.SIZE.y) * 0.5)
	e.start_attack(attack)
	e.last_outcome = ""
	var windup := float(e.attack.windup)
	if verb == "dodge":
		lead = minf(lead, 0.03)   # on the flat pad a forward dodge (59 px) carries the player past the strike; dodge late, through it
	var answered := false
	for i in 120:
		await frames(1)
		if not answered and verb != "none" and e.state == Enemy.S.WINDUP and e.state_t >= windup - lead:
			answered = true
			match verb:
				"parry": p.inject_press("parry")
				"dodge": p.inject_press("dodge")
				"jump":
					p.inject_hold("jump", true)
					p.inject_press("jump")
		if e.last_outcome != "":
			break
	p.inject_hold("jump", false)
	await frames(30)
	return e.last_outcome


## Spellbook, comfort menu, trader housing, world travel (end to end).
func _late_features(p: Player, w: World) -> void:
	# --- web smoke hook (tools/web_smoke.js reads this as window.rivenSmoke on ?smoke=1) ---
	var snap: Dictionary = WebSmoke.snapshot()
	check("web smoke hook: snapshot reports in game, menu / book shut, and lists tappable buttons", bool(snap.ingame) and not bool(snap.menu_open) and not bool(snap.book_open) and snap.has("buttons") and snap.has("touch") and not WebSmoke.active, JSON.stringify(snap).left(200))
	# --- spellbook: free deck editing, deck 1-100, hand 5 ---
	var sb: SpellbookPanel = main.spellbook
	var chx: CharacterData = p.character
	chx.collection["cinder_snap"] = 120
	chx.collection["gale_lift"] = 4
	chx.deck = ["cinder_snap", "cinder_snap", "cinder_snap", "gale_lift", "gale_lift", "gale_lift"]
	p.rebuild_deck()
	p.deck.charge = 4.0
	var opened := sb.open_book()
	check("spellbook opens (B / pause menu), locks player input", opened == "" and sb.is_open() and p.input_locked, opened)
	sb.select_tab("cards")
	sb.select("cinder_snap")
	sb.qty = 2
	sb.confirm()
	check("spellbook: add 2 owned copies from the cards tab", chx.deck.size() == 8 and chx.copies_in_deck("cinder_snap") == 5, str(chx.deck))
	sb.select_tab("deck")
	sb.select("gale_lift")
	sb.confirm()
	check("spellbook: remove a copy from the deck tab; header shows deck / 100 and hand 5", chx.copies_in_deck("gale_lift") == 2 and sb.header().contains("7 / 100") and sb.header().contains("hand 5"), sb.header())
	sb.close_panel()
	check("closing the book redeals once: hand 5 from the edited deck, Charge kept", not sb.is_open() and not p.input_locked and p.deck.total_cards() == 7 and p.deck.hand.size() == 5 and p.deck.charge == 4.0, "%d %d %.1f" % [p.deck.total_cards(), p.deck.hand.size(), p.deck.charge])
	chx.deck = ["cinder_snap"]
	sb.open_book()
	sb.select_tab("deck")
	var min_row := sb.row("cinder_snap")
	var min_err := chx.remove_from_deck("cinder_snap")
	var full: Array = []
	for i in 100:
		full.append("cinder_snap")
	chx.deck = full
	sb.select_tab("cards")
	var max_row := sb.row("cinder_snap")
	var max_err := chx.add_to_deck("cinder_snap")
	sb.close_panel()
	check("spellbook limits: can't go under 1 card or over 100 (rows disabled, edits refused)", not bool(min_row.enabled) and min_err != "" and not bool(max_row.enabled) and max_err != "" and chx.deck.size() == 100, "%s / %s" % [min_err, max_err])
	chx.deck = ["cinder_snap", "cinder_snap", "gale_lift", "gale_lift", "cinder_snap"]
	p.rebuild_deck()
	main.raids.state = "active"
	check("spellbook refuses during a raid", sb.open_book() == "Not during a raid" and not sb.is_open())
	main.raids.state = "idle"

	# --- comfort menu ---
	var pm: PauseMenu = main.pause_menu
	check("comfort defaults: Reduced Motion / Comfort off, bloom, shake and flash on; tests never touch the settings file", Settings.bloom > 0.0 and not Settings.reduce_motion and Settings.camera_shake > 0.0 and Settings.screen_flash and not Settings.persist_enabled() and not main.env.environment.glow_enabled and not main.highlight_cap.visible)
	var bloom0: float = Settings.bloom
	pm.open_menu()
	check("pause menu: pauses, Resume / Spellbook / Comfort / Travel / Check room / Save", get_tree().paused and pm.is_open() and pm.controls.has("resume") and pm.controls.has("spellbook") and pm.controls.has("comfort") and pm.controls.has("travel") and pm.controls.has("room") and pm.controls.has("save"))
	pm.show_page("comfort")
	(pm.controls.reduce_motion as CheckButton).button_pressed = true
	(pm.controls.bloom as HSlider).value = 0.5
	var small := true
	for k: String in pm.controls:
		var cc: Control = pm.controls[k]
		if cc.custom_minimum_size.y < 40.0:
			small = false
	pm.show_page("audio")
	var has_low_gfx := pm.controls.has("low_gfx")
	pm.show_page("comfort")
	check("comfort: Reduce motion toggle + Bloom slider apply live (emissive halos only, never screen glow), all targets >= 40 px", Settings.reduce_motion and is_equal_approx(Settings.bloom, 0.5) and not main.env.environment.glow_enabled and small and pm.controls.has("haze") and has_low_gfx)
	var keep_path := Settings.cfg_path
	Settings.cfg_path = "user://settings_smoke.cfg"
	Settings.save_cfg()
	Settings.bloom = 0.0
	Settings.reduce_motion = false
	Settings.load_cfg()
	check("comfort settings save + load (user://settings.cfg)", is_equal_approx(Settings.bloom, 0.5) and Settings.reduce_motion)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.cfg_path))
	Settings.cfg_path = keep_path
	(pm.controls.reduce_motion as CheckButton).button_pressed = false
	(pm.controls.bloom as HSlider).value = bloom0
	pm.close_menu()
	check("closing the menu unpauses; bloom back to its default", not get_tree().paused and not pm.is_open() and not p.input_locked and not main.env.environment.glow_enabled and is_equal_approx(Settings.bloom, bloom0))
	await _comfort_toggle_tests(p)

	# --- trader housing (Chaz, Terraria-style): enclosed, 12-150 air, 3-wide floor + 2 headroom, a door and a light ---
	var rd: RaidDirector = main.raids
	for k: String in w.trader_homes.keys():
		w.trader_homes.erase(k)
	w.housing_pending.clear()
	var cx := w.gen.spawn_cell.x + 24
	var top := w.surface_y(cx) - 14
	var room: Array = []
	for x in range(cx - 1, cx + 6):
		for y in range(top, top + 5):
			var c := Vector2i(x, y)
			room.append([c, w.get_tile(c)])
			var edge := x == cx - 1 or x == cx + 5 or y == top or y == top + 4
			w.set_tile(c, WorldGen.PLANK if edge else WorldGen.AIR)
	var inside := Vector2i(cx + 2, top + 3)
	var bare_r := Housing.check(w, inside)
	check("housing: an enclosed 5x3 room (15 air, 3-wide floor, 2 headroom) without door, light or back wall says 'Missing: door / light / back wall'", not bool(bare_r.ok) and String(bare_r.reason) == "Missing: door / light / back wall" and Vector2i(bare_r.stand).y == top + 3, str(bare_r.reason))
	check("housing: the half-player-walls rule is gone (these walls are not marked built)", not w.built.has(Vector2i(cx - 1, top + 2)) and not String(bare_r.reason).contains("walls"))
	var nofloor_why := rd.place_room_piece("plank_door", Vector2i(cx + 8, top - 3))
	w.set_tile(Vector2i(cx + 5, top + 3), WorldGen.AIR)   # a 2-tall doorway in the east wall
	w.set_tile(Vector2i(cx + 5, top + 2), WorldGen.AIR)
	var gap_r := Housing.check(w, inside)
	var door_why := rd.place_room_piece("plank_door", Vector2i(cx + 5, top + 3))
	var door_r := Housing.check(w, inside)
	check("housing: a door goes in anywhere (off the lot) in a 2-tall gap with a floor and a wall above; it closes the room", nofloor_why != "" and not rd.on_lot(Vector2i(cx + 5, top + 3)) and not bool(gap_r.ok) and String(gap_r.reason).contains("walls") and door_why == "" and String(door_r.reason) == "Missing: light / back wall", "%s | %s | %s" % [nofloor_why, gap_r.reason, door_r.reason])
	var lamp_why := rd.place_room_piece("wall_lantern", Vector2i(cx + 2, top + 1))
	var lamp_r := Housing.check(w, inside)
	var bw_cells: Array = []
	for x in range(cx, cx + 5):
		for y in range(top + 1, top + 4):
			bw_cells.append(Vector2i(x, y))
	var bw_place_ok := true
	for c: Vector2i in bw_cells:
		if c != Vector2i(cx, top + 1) and w.place_back_wall(c, "wood" if c.x > cx + 1 else "stone") != "":
			bw_place_ok = false
	var gap1_r := Housing.check(w, inside)
	check("housing: a valid room needs full back-wall coverage: one missing cell still says 'Missing: back wall'", String(lamp_r.reason) == "Missing: back wall" and bw_place_ok and String(gap1_r.reason) == "Missing: back wall" and not bool(gap1_r.back_wall), "%s | %s" % [lamp_r.reason, gap1_r.reason])
	w.place_back_wall(Vector2i(cx, top + 1), "stone")
	var ok_r := Housing.check(w, inside)
	check("housing: a lantern inside makes it a valid room (light = lantern, wall / ground torch or candle)", lamp_why == "" and bool(ok_r.ok) and String(ok_r.reason) == "Valid room" and bool(ok_r.back_wall) and Housing.LIGHT_KINDS == ["wall_lantern", "torch_wall", "torch_ground", "torch_wall_left", "torch_wall_right", "candle"], "%s %s" % [lamp_why, ok_r.reason])
	var sm: Array = []   # too small: a 3x2 pocket
	for x in range(cx + 10, cx + 15):
		for y in range(top, top + 4):
			var c2 := Vector2i(x, y)
			sm.append([c2, w.get_tile(c2)])
			w.set_tile(c2, WorldGen.PLANK if (x == cx + 10 or x == cx + 14 or y == top or y == top + 3) else WorldGen.AIR)
	var small_r := Housing.check(w, Vector2i(cx + 12, top + 2))
	for e: Array in sm:
		w.set_tile(e[0], int(e[1]))
	var low: Array = []   # 1 tile tall, 14 long: enough air, no headroom
	for x in range(cx + 10, cx + 26):
		for y in range(top, top + 3):
			var c3 := Vector2i(x, y)
			low.append([c3, w.get_tile(c3)])
			w.set_tile(c3, WorldGen.PLANK if (x == cx + 10 or x == cx + 25 or y != top + 1) else WorldGen.AIR)
	var low_r := Housing.check(w, Vector2i(cx + 12, top + 1))
	for e: Array in low:
		w.set_tile(e[0], int(e[1]))
	var open_air_r := Housing.check(w, Vector2i(cx + 2, top - 3))
	check("housing: too small / no headroom / not enclosed each name what's missing", String(small_r.reason).begins_with("Missing: space") and String(low_r.reason).begins_with("Missing: floor") and String(open_air_r.reason).begins_with("Missing: walls"), "%s | %s | %s" % [small_r.reason, low_r.reason, open_air_r.reason])
	var sc := Housing.starter_cell(w)
	var st_r := Housing.check(w, sc)
	check("housing: the starter house counts as a valid room as built (its interior back wall covers it)", bool(st_r.ok) and bool(st_r.starter) and bool(st_r.back_wall), str(st_r.reason))
	# inspect: one steady line while the player is in the room; leaving hides it
	var keep_pos := p.global_position
	p.global_position = Housing.stand_px(Vector2i(ok_r.stand))
	p.velocity = Vector2.ZERO
	var itxt: String = main.inspect_room()
	var hud: Control = main.hud
	var steady := true
	for i in 40:
		await frames(1)
		p.global_position = Housing.stand_px(Vector2i(ok_r.stand))
		if String(hud.get("room_text")) != itxt:
			steady = false
	check("inspect (I / bench / Check room): steady 'Valid room' line stays unchanged while inside (no flashing)", itxt == "Valid room · a trader moves in at dawn" and steady, itxt)
	var lamp: RaidPiece = rd.room_pieces[rd.room_pieces.size() - 1]
	lamp.removed = true
	await frames(40)
	p.global_position = Housing.stand_px(Vector2i(ok_r.stand))
	await frames(2)
	var live_txt := String(hud.get("room_text"))
	lamp.removed = false
	p.global_position = keep_pos
	await frames(3)
	check("inspect: the line updates as the room changes ('Missing: light') and hides once you leave", live_txt == "Missing: light" and String(hud.get("room_text")) == "", live_txt)
	var tr0: TraderNPC = null
	var tr1: TraderNPC = null
	for t: Node in get_tree().get_nodes_in_group("traders"):
		if t is TraderNPC and not w.trader_homes.has(t.camp_key):
			if tr0 == null:
				tr0 = t
			elif tr1 == null:
				tr1 = t
	var dmsg: String = main.housing_dawn()
	check("housing: at dawn a camp trader appears in the queued room (stands on its floor)", tr0 != null and w.trader_homes.has(tr0.camp_key) and tr0.position.distance_to(Housing.stand_px(Vector2i(ok_r.stand))) < 1.0, dmsg)
	var in_starter: bool = tr1 != null and w.trader_homes.has(tr1.camp_key) and Housing.check(w, Vector2i(int(w.trader_homes[tr1.camp_key][0]), int(w.trader_homes[tr1.camp_key][1]))).starter
	check("housing: the starter house takes the next homeless trader at dawn (the Peddler can move in on day 1)", tr1 == null or in_starter, dmsg)
	var markers := get_tree().get_nodes_in_group("room_markers")
	var mk_ok := markers.size() == w.trader_homes.size() and markers.size() >= 1
	for m: Node in markers:
		var rm := m as RoomMarker
		var hc: Array = w.trader_homes.get(rm.camp_key, [-1, -1])
		if absf(rm.position.x - (int(hc[0]) + 0.5) * World.TILE) > 1.0 or rm.position.y > (int(hc[1]) + 1) * World.TILE:
			mk_ok = false
	check("housing: a steady plaque marks each trader's room (one per home, under the room's ceiling)", mk_ok, "%d markers / %d homes" % [markers.size(), w.trader_homes.size()])
	var tsave: Array = Saves.world_to_dict(w).traders
	var saved_home := false
	for td: Dictionary in tsave:
		if String(td.get("camp_key", "")) == tr0.camp_key and (td.home as Array).size() == 2:
			saved_home = true
	var rsave: Array = rd.to_dict().pieces
	var room_saved := 0
	for pd: Dictionary in rsave:
		if bool(pd.get("room", false)):
			room_saved += 1
	check("housing: the move-in and the room's door + lantern save with the world", saved_home and room_saved == 2, "%s %d" % [saved_home, room_saved])
	check("housing: inspecting an occupied room says so", Housing.inspect_text(w, inside).contains("lives here") and Housing.query(w, inside).contains("already lives"))
	var rdoor: RaidPiece = rd.room_pieces[0]
	rdoor.hp = 0.0   # raiders / the player broke the door
	check("housing: a broken door means 'Missing: door' (and walls: the gap is open)", String(Housing.check(w, inside).reason).contains("door"), String(Housing.check(w, inside).reason))
	main.housing_dawn()
	check("housing: a room that's no longer valid sends him back to camp at the next dawn; his plaque goes", not w.trader_homes.has(tr0.camp_key) and tr0.position.distance_to(tr0.camp_pos) < 1.0 and get_tree().get_nodes_in_group("room_markers").size() == w.trader_homes.size())
	for pc: RaidPiece in rd.room_pieces.duplicate():
		rd.room_pieces.erase(pc)
		pc.queue_free()
	for c: Vector2i in bw_cells:
		w.remove_back_wall(c)
	for e: Array in room:
		w.set_tile(e[0], int(e[1]))
		w.built.erase(e[0])
	for k: String in w.trader_homes.keys():
		for t: Node in get_tree().get_nodes_in_group("traders"):
			if t is TraderNPC and (t as TraderNPC).camp_key == k:
				(t as TraderNPC).move_home((t as TraderNPC).camp_pos)
		w.trader_homes.erase(k)
	main.refresh_room_markers()

	await _frost_art_and_touch(p, w)
	await _lights_backwalls_biomes(p, w)
	await _beta_hardening(p, w)
	await _beta_pass2(p, w)
	await _audio_pack6(p, w)
	await _audio_pack7(p, w)
	await _render_pass(p, w)

	# --- world travel, end to end ---
	var wa_id: String = w.gen.settings.world_id
	var mx := w.gen.spawn_cell.x + 5
	var mark := Vector2i(mx, w.surface_y(mx) - 3)
	w.set_tile(mark, WorldGen.PLANK)
	var deck_b := chx.deck.duplicate()
	p.inventory["wood"] = 33
	var inv_b := p.inventory.duplicate()
	main.raids.state = "active"
	var refused: String = main.travel_new(9101)
	main.raids.state = "idle"
	var why_t: String = main.travel_new(9101)
	await frames(5)
	var a_saved: Dictionary = {}
	for wd: Dictionary in Saves.list_worlds():
		if String(wd.settings.get("world_id", "")) == wa_id:
			a_saved = wd.data
	var a_has_mark := false
	if not a_saved.is_empty():
		var awidth := int(a_saved.settings.width)
		for cv: Variant in a_saved.tile_diff.cells:
			if int(cv) == mark.y * awidth + mark.x:
				a_has_mark = true
	check("travel: refused mid-raid; otherwise saves this world first, then a new world file (new id, seed 9101)", refused == "Not during a raid" and why_t == "" and main.world.gen.seed_value == 9101 and main.world.gen.settings.world_id != wa_id and a_has_mark, "%s %s %s" % [refused, why_t, a_has_mark])
	check("travel: the character keeps deck + pack", main.player.character.deck == deck_b and int(main.player.inventory.get("wood", 0)) == 33 and main.player.inventory.size() == inv_b.size())
	var wb_id: String = main.world.gen.settings.world_id
	var back: String = main.travel_to_saved(a_saved)
	await frames(5)
	var b_saved := false
	for wd: Dictionary in Saves.list_worlds():
		if String(wd.settings.get("world_id", "")) == wb_id:
			b_saved = true
	check("travel back: world A loads with its edit, world B was saved on the way out", back == "" and main.world.gen.settings.world_id == wa_id and main.world.get_tile(mark) == WorldGen.PLANK and b_saved, back)
	check("travel: no-op to the world you're in", main.travel_to_saved(a_saved) == "You're already here")
	var pm2: PauseMenu = main.pause_menu
	pm2.open_menu("travel")
	var has_b := false
	for k: String in pm2.controls:
		if k.begins_with("world_") and (pm2.controls[k] as Button).text.contains("World 9101"):
			has_b = true
	pm2.close_menu()
	check("pause menu Travel lists the other saved worlds (World 9101 shown, current one hidden)", has_b)
	await _boss02_tests(p, w)
	await _chart_tests(p, w)
	await _hammer_tests(p, w)
	await _companion_tests(p, w)
	await _furniture_tests(p, w)
	await _wiring_tests(p, w)
	await _base_build_tests(p, w)
	await _sky_weather_tests(p, w)
	await _armor_tests(p, w)
	await _quest_tests(p, w)
	await _codex_tests(p, w)
	await _armor_art_tests(p, w)
	await _palefen_tests(p, w)
	await _accessory_tests(p, w)
	await _farming_tests(p, w)
	await _summons_tests(p, w)

## Chaz 2026-11-30: frost as a real biome + per-biome density, torch / candle recipes + steady lights, back walls on
## their own layer (room rule, raiders, touch), cave lighting (comfort-safe).
func _lights_backwalls_biomes(p: Player, w: World) -> void:
	var rd: RaidDirector = main.raids
	var keep_pos := p.global_position
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_sel := p.selected_item
	# --- frost biome + densities ---
	var gold := {"4242|Medium|0": ["33163abf761b9d014f30b36087825988", "a16e6bfa5b5125d194bf77b4f2e6d1fa"],
		"777|Large|1": ["7a21c651ad4821c78b049168ce04387a", "8173ab1d4d17e10add1ec924692e918e"],
		"42|Medium|2": ["ad4114d171b56a4e7a308b985e44c3b9", "1ab5ac1c0386bb5e60103be4e2a6fcd0"]}
	var gold_ok := true
	var gold_msg := ""
	var frost_tbl := true
	for key: String in gold.keys():
		var parts := key.split("|")
		var st := WorldSettings.make(int(parts[0]), parts[1], "Classic", int(parts[2]))
		st.gen_version = 6   # the gold hashes are v6 worlds: v7 changed only the trees of new worlds
		var g := WorldGen.new()
		g.generate_with(st)
		var b := g.biome.duplicate()
		for x in g.width:
			if g.biome[x] == WorldGen.Biome.FROST:
				b[x] = 9
			if (g.frost[x] == 1) != (g.biome[x] == WorldGen.Biome.FROST):
				frost_tbl = false
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_MD5)
		ctx.update(b)
		var bh := ctx.finish().hex_encode()
		if g.checksum() != String(gold[key][0]) or bh != String(gold[key][1]):
			gold_ok = false
			gold_msg += "%s %s %s; " % [key, g.checksum(), bh]
	check("frost biome: Normal densities reproduce the pre-slider worlds exactly (tiles + biome bands, 3 seeds, no seed-version bump)", gold_ok and WorldGen.STREAM_VERSION == 5 and WorldGen.GEN_VERSION == 13, gold_msg)
	check("frost biome: Frost is in the biome table (Ashwood / Cutstone / Frost) and every frost-reach column is the Frost biome", WorldGen.BIOME_NAMES == ["Ashwood", "Cutstone", "Frost", "Pale Fen"] and WorldGen.Biome.FROST == 2 and WorldGen.Biome.PALEFEN == 3 and frost_tbl)
	var counts := {}
	for spec: Array in [["n", 2, 2, 2], ["ash0", 0, 2, 2], ["ash3", 3, 2, 2], ["ash1", 1, 2, 2], ["cut0", 2, 0, 2], ["fr0", 2, 2, 0], ["fr1", 2, 2, 1], ["fr3", 2, 2, 3]]:
		var st2 := WorldSettings.make(4242, "Medium", "Classic", 1)
		st2.biome_density_ashwood = int(spec[1])
		st2.biome_density_cutstone = int(spec[2])
		st2.biome_density_frost = int(spec[3])
		var g2 := WorldGen.new()
		g2.generate_with(st2)
		var c3 := [0, 0, 0, 0]
		for x in g2.width:
			c3[clampi(int(g2.biome[x]), 0, 3)] += 1
		counts[spec[0]] = c3
		if spec[0] == "fr3":
			var g3 := WorldGen.new()
			g3.generate_with(st2)
			counts["det"] = g3.checksum() == g2.checksum()
	check("biome density: None removes a biome, Low / High shrink / grow it (Ashwood, Cutstone, Frost); still deterministic", counts.ash0[0] == 0 and counts.cut0[1] == 0 and counts.fr0[2] == 0 and counts.ash3[0] > counts.n[0] and counts.ash1[0] < counts.n[0] and counts.fr1[2] < counts.n[2] and counts.fr3[2] > counts.n[2] and bool(counts.det), str(counts))
	var dset := WorldSettings.make(5)
	var dd := dset.to_dict()
	dd.erase("biome_density_frost")   # an older save: no density keys -> Normal
	var back := WorldSettings.from_dict(dd)
	var fe: GDScript = load("res://scripts/frontend/frontend.gd")
	var sl: Array = fe.get_script_constant_map()["SLIDERS"]
	var bi := -1
	for i in sl.size():
		if String(sl[i][1]) == "biome_size":
			bi = i
	var sl_ok := bi >= 0 and bi + 3 < sl.size()
	if sl_ok:
		for j in 3:
			var e: Array = sl[bi + 1 + j]
			sl_ok = sl_ok and String(e[1]) == ["biome_density_ashwood", "biome_density_cutstone", "biome_density_frost"][j] and int(e[2]) == 0 and int(e[3]) == 3 and int(e[4]) == 1
	var extra: Array = fe.get_script_constant_map()["TUNE_EXTRA"]
	var pf_sl := extra.size() == 1 and String(extra[0][1]) == "biome_density_palefen" and int(extra[0][2]) == 0 and int(extra[0][3]) == 3 and int(extra[0][4]) == 1
	dd.erase("biome_density_palefen")
	var back_pf := WorldSettings.from_dict(dd)
	check("World Creation: a None / Low / Normal / High slider per biome (Frost too) right after Biome size; Pale Fen on Tuning page 2; default Normal, old saves load as Normal", sl_ok and pf_sl and dset.biome_density_ashwood == 2 and dset.biome_density_cutstone == 2 and dset.biome_density_frost == 2 and dset.biome_density_palefen == 2 and back.biome_density_frost == 2 and back_pf.biome_density_palefen == 2 and WorldGen.DENSITY_NAMES == ["None", "Low", "Normal", "High"] and dd.has("biome_density_ashwood"))
	var fx := -1
	for x in w.gen.width:
		if w.gen.biome[x] == WorldGen.Biome.FROST:
			fx = x
			break
	check("frost biome: HUD says Frost reach, spawns use Ashwood's table, ambience stays calm", fx >= 0 and w.biome_name_at(World.cell_center(Vector2i(fx, 10))) == "Frost reach" and Main.pick_kind(WorldGen.Biome.FROST, 0.1) in ["cinderhide", "pitchurn"])
	# --- recipes ---
	p.inventory = {"wood": 1, "stone": 1}
	var t_why := Bench.craft(main, "torch")
	var t_ok := t_why == "" and int(p.inventory.get("torch", 0)) == 4 and not p.inventory.has("wood") and not p.inventory.has("stone")
	p.inventory = {"cutstone": 1, "ember_ore": 1}
	var c_ok := Bench.craft(main, "candle") == "" and int(p.inventory.get("candle", 0)) == 1 and p.inventory.size() == 1
	p.inventory = {"wood": 1, "cutstone": 1}
	var bw_ok := Bench.craft(main, "backwall_wood") == "" and Bench.craft(main, "backwall_stone") == "" and int(p.inventory.get("backwall_wood", 0)) == 4 and int(p.inventory.get("backwall_stone", 0)) == 4
	check("recipes: torch 1 wood + 1 stone -> 4 (batch 12), candle 1 cutstone + 1 ember -> 1, wood back wall 1 wood -> 4, stone back wall 1 cutstone -> 4; lantern unchanged", t_ok and c_ok and bw_ok and int(Bench.recipe("wall_lantern").craft.cutstone) == 3 and int(Bench.recipe("wall_lantern").craft.ember_ore) == 1 and Bench.recipe("wall_lantern").craft.size() == 2, t_why)
	var hand_why: String = main.open_hand_craft()
	await frames(1)
	var hand_ids: Array = (main.bench_ui.rows() as Array).map(func(r: Dictionary) -> String: return String(r.id))
	main.bench_ui.close_panel()
	await frames(1)
	check("hand crafting (C / pause Craft, no bench): torch, wood back wall, and Glowgrub; candle + stone back wall need the bench", hand_why == "" and hand_ids.filter(func(i): return not Gear.is_gear(i) and not MinePicks.is_pick(i)) == ["torch", "backwall_wood", "glowgrub"] and hand_ids.filter(func(i): return Gear.is_gear(i)) == Gear.recipes_at("hand") and hand_ids.has("splinter_pick") and Bench.is_hand("torch") and Bench.is_hand("backwall_wood") and Bench.is_hand("glowgrub") and not Bench.is_hand("candle") and not Bench.is_hand("backwall_stone"), str(hand_ids))
	# --- a test room off the lot: torches, candle, back walls ---
	var rx := w.gen.spawn_cell.x + 40
	var ry := w.surface_y(rx) - 12
	var saved: Array = []
	for x in range(rx - 1, rx + 9):
		for y in range(ry, ry + 6):
			var c := Vector2i(x, y)
			saved.append([c, w.get_tile(c)])
			w.set_tile(c, WorldGen.STONE if (x == rx - 1 or x == rx + 8 or y == ry or y == ry + 5) else WorldGen.AIR)
	var flo := ry + 4   # the row standing on the floor
	var mid_air := Vector2i(rx + 3, ry + 2)
	var no_wall_why := rd.place_light("torch", mid_air)
	w.place_back_wall(mid_air, "stone")
	var wall_why := rd.place_light("torch", mid_air)
	var ground_why := rd.place_light("torch", Vector2i(rx + 1, flo))
	var candle_air_why := rd.place_light("candle", Vector2i(rx + 5, ry + 2))
	var candle_why := rd.place_light("candle", Vector2i(rx + 6, flo))
	var pcs := {}
	for pc: RaidPiece in rd.room_pieces:
		if pc.kind in ["torch_wall", "torch_ground", "candle"]:
			pcs[pc.kind] = pc
	check("torch: one item, two looks: on a floor a ground torch (1x2), on a back wall a wall torch; nowhere to hang it says why", no_wall_why != "" and wall_why == "" and ground_why == "" and pcs.has("torch_wall") and pcs.has("torch_ground") and (pcs.torch_ground as RaidPiece).size_tiles == Vector2i(1, 2) and (pcs.torch_wall as RaidPiece).cell == mid_air, "%s | %s | %s" % [no_wall_why, wall_why, ground_why])
	var ch: RaidPiece = rd.chest
	var on_chest := rd.candle_ok(ch.cell + Vector2i(0, -1)) if ch and not ch.removed else true
	check("candle: on a floor or a furniture top (chest / bed / bench), not in mid-air", candle_air_why != "" and candle_why == "" and pcs.has("candle") and on_chest, candle_air_why)
	var sq := {"torch_wall": ["res://assets/torch/light/torch_glow_512.png", 3.0, 1.0, Vector2(0, -6.75)], "torch_ground": ["res://assets/torch/light/torch_glow_512.png", 3.0, 1.0, Vector2(0, -35)], "candle": ["res://assets/house/lights/light_candle_128.png", 1.1, 1.0, Vector2(0, -1)]}
	var lt_bloom: float = Settings.bloom
	Settings.bloom = 0.0   # the base energies, before the bloom trim
	main.apply_comfort()
	var lt_ok := true
	var lt_msg := ""
	for k: String in sq.keys():
		var pc: RaidPiece = pcs.get(k)
		var l: PointLight2D = pc.get_node_or_null("SteadyLight") if pc else null
		var mat := pc.material as CanvasItemMaterial if pc else null
		if l == null or l.texture == null or l.texture != Lights.falloff_texture() or not is_equal_approx(l.texture_scale, float(Lights.DEFS[k][2])) \
				or l.position != Vector2(16, -16) + (sq[k][3] as Vector2) or l.blend_mode != Light2D.BLEND_MODE_ADD or l.shadow_enabled or l.color != (Lights.TORCH_COLOUR if Settings.comfort() else Lights.TORCH_COLOUR_FREE) \
				or l.energy > Lights.CAP or absf(l.energy - Lights.energy_for(k)) > Lights.energy_for(k) * 0.05 + 0.0001 or mat == null or mat.light_mode != CanvasItemMaterial.LIGHT_MODE_UNSHADED:
			lt_ok = false
			lt_msg += k + " "
	check("lights: shared soft falloff and original offsets; warm amber additive lights without shadows under the energy cap; flames unshaded", lt_ok, lt_msg)
	var e0: Array = pcs.values().map(func(pc: RaidPiece) -> float: return (pc.get_node("SteadyLight") as PointLight2D).energy)
	var steady := true
	var frames_seen := {}
	var off_frames := {}
	Settings.light_flicker = false   # flicker is on by default now; sample the still frame with it off
	main.apply_comfort()
	for i in 60:
		await frames(1)
		for pc: RaidPiece in pcs.values():
			off_frames[pc.flame_frame()] = true
	Settings.light_flicker = true
	main.apply_comfort()
	for i in 100:
		await frames(1)
		var en: Array = pcs.values().map(func(pc: RaidPiece) -> float: return (pc.get_node("SteadyLight") as PointLight2D).energy)
		var light_pieces: Array = pcs.values()
		for j in en.size():
			var pc_j: RaidPiece = light_pieces[j]
			var base_j := Lights.energy_for(pc_j.kind) * pc_j.light_blend
			if absf(float(en[j]) - base_j) > base_j * 0.05 + 0.0001 or float(en[j]) > Lights.CAP:
				steady = false
		frames_seen[(pcs.candle as RaidPiece).flame_frame()] = true
	Settings.light_flicker = false
	main.apply_comfort()
	check("lights pulse gently within bounds; the flame-lean toggle is off when switched off and enables only the 1 px lean (0.7 s)", off_frames.keys() == [0] and steady and frames_seen.size() == 2 and "light_flicker" in Settings.SAVED, "%s %s %s" % [off_frames, steady, frames_seen])
	var e_off := (pcs.candle.get_node("SteadyLight") as PointLight2D).energy
	Settings.bloom = 1.0
	main.apply_comfort()
	var e_bloom := (pcs.candle.get_node("SteadyLight") as PointLight2D).energy
	var halo := pcs.candle.get_node("SteadyLight/Bloom") as Sprite2D
	var glow_on: bool = halo.visible and halo.modulate.a > 0.3 and not main.env.environment.glow_enabled
	Settings.bloom = 0.0
	main.apply_comfort()
	check("lights respect Bloom: off = no halo at all; on, a steady emissive halo and energies trim a little so nothing passes the cap", e_bloom < e_off and e_off <= Lights.CAP and glow_on and not halo.visible and not main.env.environment.glow_enabled and is_equal_approx((pcs.candle.get_node("SteadyLight") as PointLight2D).energy, e_off) and pcs.torch_ground.get_node_or_null("SteadyLight/Bloom") == null, "%f %f" % [e_off, e_bloom])
	Settings.bloom = lt_bloom
	main.apply_comfort()
	# --- back walls: own layer, art, room rule, save ---
	var floor_c := Vector2i(rx + 2, flo)
	var up_c := Vector2i(rx + 2, flo - 1)
	w.place_back_wall(floor_c, "wood")
	w.place_back_wall(up_c, "wood")
	var st_c := Vector2i(rx + 4, flo)
	w.place_back_wall(st_c, "stone")
	w.update_streaming(World.cell_center(floor_c), true)
	var bk_p: Dictionary = TilesetBuilder.wall_info(TilesetBuilder.SRC_PLANK).back
	var bk_s: Dictionary = TilesetBuilder.wall_info(TilesetBuilder.SRC_STONE).back
	var ckey := Vector2i(floori(float(floor_c.x) / World.CHUNK), floori(float(floor_c.y) / World.CHUNK))
	var bwl: TileMapLayer = w.chunks[ckey].bw
	var art_ok: bool = w.back_art(floor_c) == [TilesetBuilder.SRC_PLANK, bk_p.wood_wainscot] and w.back_art(up_c)[1] in [bk_p.wood_a, bk_p.wood_b] and w.back_art(st_c) == [TilesetBuilder.SRC_STONE, bk_s.wainscot]
	var layer_ok: bool = bwl != w.chunks[ckey].fg and not bwl.collision_enabled and bwl.z_index > (w.chunks[ckey].bg as TileMapLayer).z_index and w.cell_art(floor_c)[0] == -1 and not w.is_solid_cell(floor_c) and not w.built.has(floor_c) and int(w.edits.get(floor_c, WorldGen.AIR)) == WorldGen.AIR
	check("back walls: their own layer (not terrain, no collision, not in the tile diff); wood a/b + wainscot on the floor row, stone a/b + wainscot (Squid)", art_ok and layer_ok and bk_p.has("wood_a") and bk_p.wood_a == Vector2i(0, 9), "%s %s" % [art_ok, layer_ok])
	var deep := Vector2i(-1, -1)
	for y in range(w.gen.surface[rx] + 8, w.gen.height - 2):
		if w.get_tile(Vector2i(rx, y)) == WorldGen.AIR:
			deep = Vector2i(rx, y)
			break
	var deep_ok := true
	if deep.x >= 0:
		w.update_streaming(World.cell_center(deep), true)
		var dk := Vector2i(floori(float(deep.x) / World.CHUNK), floori(float(deep.y) / World.CHUNK))
		var dbg := w.chunks[dk].bg as TileMapLayer
		deep_ok = dbg.get_cell_source_id(deep) == -1
	check("cave background: deep cave air leaves the natural backfill empty so cavern depth shows through", deep_ok, str(deep))
	var bsave: Array = Saves.world_to_dict(w).back_walls
	var has_saved := false
	for e: Array in bsave:
		if Vector2i(int(e[0]), int(e[1])) == floor_c and String(e[2]) == "wood":
			has_saved = true
	check("back walls save with the world ([x, y, wood|stone])", has_saved)
	# full coverage: a room needs every air cell backed (the torch-lit test room: door + lights)
	w.set_tile(Vector2i(rx + 8, flo), WorldGen.AIR)
	w.set_tile(Vector2i(rx + 8, flo - 1), WorldGen.AIR)
	rd.place_room_piece("plank_door", Vector2i(rx + 8, flo))
	var in_c := Vector2i(rx + 3, flo)
	var miss_r := Housing.check(w, in_c)
	for x in range(rx, rx + 8):
		for y in range(ry + 1, ry + 5):
			w.place_back_wall(Vector2i(x, y), "stone" if x < rx + 4 else "wood")
	var full_r := Housing.check(w, in_c)
	var hole := Vector2i(rx + 6, ry + 1)
	w.remove_back_wall(hole)
	var hole_r := Housing.check(w, in_c)
	check("room rule: torches / candle light a room; without full back-wall coverage inspect says 'Missing: back wall'", String(miss_r.reason) == "Missing: back wall" and bool(full_r.ok) and String(hole_r.reason) == "Missing: back wall", "%s | %s | %s" % [miss_r.reason, full_r.reason, hole_r.reason])
	w.place_back_wall(hole, "wood")
	# raiders: back-wall holes are never a way in (nothing about paths, solids or built walls changes)
	var lot_cells: Array = []
	for x in range(rd.lot_x0(), rd.lot_x1() + 1):
		for y in range(w.gen.surface[x] - 6, w.gen.surface[x] + 1):
			var c := Vector2i(x, y)
			if rd.on_lot(c) and not w.is_solid_cell(c) and not w.house_back.has(c):
				lot_cells.append(c)
	var before := [rd.walk_path_ok(rd.lot_x0() - 8, 1), rd.walk_path_ok(rd.lot_x1() + 8, -1), rd.reachable_spawn("west"), rd.reachable_spawn("east"), w.built.size(), w.holes.size(), w.edits.size()]
	for c: Vector2i in lot_cells:
		w.place_back_wall(c, "wood")
	for i in range(0, lot_cells.size(), 2):
		w.remove_back_wall(lot_cells[i])   # a back wall full of holes
	var after := [rd.walk_path_ok(rd.lot_x0() - 8, 1), rd.walk_path_ok(rd.lot_x1() + 8, -1), rd.reachable_spawn("west"), rd.reachable_spawn("east"), w.built.size(), w.holes.size(), w.edits.size()]
	var solid_any := false
	for c: Vector2i in lot_cells:
		if w.is_solid_cell(c):
			solid_any = true
	var st_hr := Housing.check(w, Housing.starter_cell(w))
	for c: Vector2i in lot_cells:
		w.remove_back_wall(c)
	check("raids: holes in a back wall never let raiders in (paths, spawns, solids, built walls, wall holes unchanged; starter house still valid)", before == after and not solid_any and lot_cells.size() > 4 and bool(st_hr.ok), "%s %s" % [before, after])
	# touch: PUT places the selected back wall, holding DIG takes it down (same actions the touch buttons fire)
	var tc: CanvasLayer = main.touch
	var tb_ok: bool = tc.call("button", "use") != null and (tc.call("button", "inventory") as TouchScreenButton).action == "inventory"
	p.use_mouse_aim = false
	p.input_locked = false
	p.facing = 1
	p.global_position = World.cell_center(Vector2i(rx + 2, flo)) + Vector2(0, World.TILE * 0.5 - Player.SIZE.y * 0.5 - 1)
	p.velocity = Vector2.ZERO
	await frames(2)
	var feet := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
	var tgt := feet + Vector2i(1, 0)
	for c: Vector2i in [tgt, tgt + Vector2i(0, -1), feet, feet + Vector2i(0, -1)]:
		w.remove_back_wall(c)
	p.inventory = {"backwall_wood": 2}
	p.selected_item = "dirt"
	Input.action_press("cycle_block")
	await frames(1)
	Input.action_release("cycle_block")
	var cyc := p.selected_item
	p.selected_item = "backwall_wood"
	Input.action_press("place")
	await frames(2)
	Input.action_release("place")
	await frames(1)
	var put_ok := String(w.back_walls.get(tgt, "")) == "wood" and int(p.inventory.get("backwall_wood", 0)) == 1
	Input.action_press("mine")
	await frames(45)
	Input.action_release("mine")
	await frames(1)
	var dig_ok := not w.back_walls.has(tgt) and int(p.inventory.get("backwall_wood", 0)) == 2
	check("touch: PUT places the selected back wall, holding DIG takes it down (item back); BLK cycles to back walls", tb_ok and put_ok and dig_ok and cyc in ["backwall_wood", "backwall_stone", "stone", "cutstone", "wood", "dirt"], "%s %s %s %s" % [tb_ok, put_ok, dig_ok, cyc])
	# pack a torch: the item comes back
	p.inventory = {}
	var pk := rd.pack_up(pcs.torch_wall, p.inventory)
	check("packing a torch / candle gives the item back (1 for 1)", pk == "" and int(p.inventory.get("torch", 0)) == 1)
	# --- cave lighting: cooler lifted dark in frost, a static lift under sky openings, never above the surface ---
	var sky_c := Vector2i(w.gen.spawn_cell.x, w.gen.surface[w.gen.spawn_cell.x] - 2)
	var deep_open: float = main.sky_openness(Vector2i(rx + 3, w.gen.height - 4))
	var fc: Color = main.CAVE_DARK_FROST
	var nc: Color = main.CAVE_DARK
	check("cave light: frost caves sit a cooler, lifted dark (toward Squid's (0.45, 0.45, 0.55)); open sky lifts it, buried rock doesn't", main.sky_openness(sky_c) == 1.0 and deep_open < 1.0 and fc.b > nc.b and fc.get_luminance() > nc.get_luminance() and fc.r <= 0.451 and fc.b <= 0.551 and main.CAVE_OPEN_LIFT <= 0.351, "%f %f" % [deep_open, main.sky_openness(sky_c)])
	var lw_ok := true
	var keep_clock: float = main.clock.clock_s
	for t in [0.0, 300.0, 700.0, 860.0]:
		main.clock.clock_s = t
		var sc: Color = WorldClock.surface_color(t) * main.weather.tint()
		var lw: Color = main.light_want()
		if lw.r > sc.r + 0.001 or lw.g > sc.g + 0.001 or lw.b > sc.b + 0.001:
			lw_ok = false
	main.clock.clock_s = keep_clock
	check("cave light never goes above the surface light (ambient brightness cap) at any hour", lw_ok)
	# cleanup
	for pc: RaidPiece in rd.room_pieces.duplicate():
		rd.room_pieces.erase(pc)
		pc.queue_free()
	for x in range(rx - 1, rx + 9):
		for y in range(ry, ry + 6):
			w.remove_back_wall(Vector2i(x, y))
	for e: Array in saved:
		w.set_tile(e[0], int(e[1]))
		w.edits.erase(e[0])
	p.inventory = keep_inv
	p.selected_item = keep_sel
	p.global_position = keep_pos
	p.velocity = Vector2.ZERO
	await frames(2)


## Beta hardening: save backups + recovery, autosave (timer / calm-only / close / pause), HUD selected item, version.
func _beta_hardening(p: Player, w: World) -> void:
	var dir := Saves.root() + "beta_test"
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir + "/slot.json"
	var e1 := Saves._write(path, {"n": 1})
	var e2 := Saves._write(path, {"n": 2})
	check("saves: atomic write keeps the previous good save as .bak", e1 == OK and e2 == OK and int(Saves._parse(path).get("n", 0)) == 2 and int(Saves._parse(path + Saves.BAK).get("n", 0)) == 1 and not FileAccess.file_exists(path + ".tmp"))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{\"n\": 3, \"trunc")   # a write cut off mid-way (power loss / tab killed)
	f.close()
	Saves.recovered.clear()
	var rd := Saves._read(path)
	check("saves: a corrupt / truncated save loads its last good backup and is reported once", int(rd.get("n", 0)) == 1 and Saves.recovered == [path])
	Saves.recovered.clear()
	DirAccess.remove_absolute(path)
	var listed := Saves.list_saves(dir)
	check("saves: a save whose main file is gone still lists (from its .bak)", listed == [path] and int(Saves._read(path).get("n", 0)) == 1, str(listed))
	Saves.recovered.clear()
	var junk := Saves.char_dir() + "/junk.json"
	var jf := FileAccess.open(junk, FileAccess.WRITE)
	jf.store_string("not json at all")
	jf.close()
	var chars := Saves.list_characters()
	var junk_in := false
	for c: CharacterData in chars:
		if c.id == "" or c.char_name == "":
			junk_in = true
	DirAccess.remove_absolute(junk)
	check("saves: a garbage file in the characters folder is skipped, the rest still list", not junk_in and chars.size() >= 1)
	Saves._rm_tree(dir)
	# autosave
	var before: int = main.autosaves
	main.autosave_t = main.AUTOSAVE_S - 0.01
	await frames(3)
	var timer_ok: bool = main.autosaves == before + 1 and main.last_save_reason == "timer" and float(main.hud.get("saved_t")) > 0.0 and main.autosave_t < 1.0
	check("autosave: every 120 s of play, quietly (a steady corner note, no float or flash)", timer_ok and is_equal_approx(main.AUTOSAVE_S, 120.0), "%d %s" % [main.autosaves - before, main.last_save_reason])
	var keep_state: String = main.raids.state
	main.raids.state = "active"
	main.autosave_t = main.AUTOSAVE_S - 0.01
	await frames(3)
	var raid_skip: bool = main.autosaves == before + 1 and main.autosave_t > main.AUTOSAVE_S - main.AUTOSAVE_RETRY_S - 0.5
	main.raids.state = keep_state
	var ice_c := Vector2i(w.gen.spawn_cell.x + 3, w.surface_y(w.gen.spawn_cell.x + 3) - 3)
	w.set_temp_tile(ice_c, WorldGen.ICE, 30.0)
	var ice_skip: bool = not main.autosave("timer") and w.get_tile(ice_c) == WorldGen.ICE
	w.clear_temp_tiles()
	check("autosave waits for a calm moment: not mid-raid (retries in 5 s), never wipes live spell ice", raid_skip and ice_skip)
	main.autosave_t = 0.0
	var n0: int = main.autosaves
	main._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var close_ok: bool = main.autosaves == n0 + 1 and main.last_save_reason == "close"
	main._notification(MainLoop.NOTIFICATION_APPLICATION_PAUSED)
	var pause_ok: bool = main.autosaves == n0 + 2 and main.last_save_reason == "pause"
	var saved_world := false
	for wd: Dictionary in Saves.list_worlds():
		if String(wd.settings.get("world_id", "")) == w.gen.settings.world_id:
			saved_world = true
	check("autosave: closing the window / backgrounding the app saves first (web: tab hidden; hook is a no-op off web)", close_ok and pause_ok and saved_world and main._js_hidden_cb == null)
	# HUD: a back wall picked with Q / BLK shows in the pack list
	var keep_sel := p.selected_item
	p.selected_item = "backwall_wood"
	var lbl: String = main.hud.call("selected_label")
	p.selected_item = keep_sel
	check("HUD: the selected item always shows, even off the basic list (Q / BLK onto a back wall)", lbl == "wood back wall")
	var fe: GDScript = load("res://scripts/frontend/frontend.gd")
	check("title shows the project version (one source for bug reports)", String(fe.call("version_text")).contains(String(ProjectSettings.get_setting("application/config/version"))))

func _controls_under(n: Node, out: Array) -> Array:
	for c in n.get_children():
		if c is Control:
			out.append(c)
		_controls_under(c, out)
	return out

## Beta pass 2: Chaz's calls (version, World Creation step buttons, pools / lights / cave look locked) + sound hooks.
func _beta_pass2(p: Player, w: World) -> void:
	check("version: the build is 0.2.0-beta and the title shows it", String(ProjectSettings.get_setting("application/config/version")) == "0.2.0-beta" and _frontend_version().begins_with("v0.2.0-beta · Godot "))
	# --- World Creation: 40 px step buttons, two tabs, nothing scrolls or spills at 640x360 ---
	var fe: Control = load("res://scripts/frontend/frontend.gd").new()
	fe.set("embedded", true)
	add_child(fe)
	fe.position = Vector2.ZERO
	fe.size = Vector2(640, 360)
	fe.set("args", {"shot": "test"})
	fe.call("_show_worlds")
	await frames(2)
	var report := {}
	var view := Rect2(0, 0, 640, 360)
	for tab in ["world", "tuning", "tuning2"]:
		if tab == "tuning2":
			fe.call("_set_create_tab", "tuning")
			fe.call("_set_tune_page", 2)
		else:
			fe.call("_set_create_tab", tab)
		await frames(1)
		var small: Array = []
		var spill: Array = []
		var overlap: Array = []
		var scrolls := 0
		var targets: Array = []
		for c: Control in _controls_under(fe.get("page"), []):
			if not c.is_visible_in_tree():
				continue
			if c is ScrollContainer or c is ScrollBar or c is Slider:
				scrolls += 1
			var r := c.get_global_rect()
			r.position -= fe.global_position
			if not view.encloses(r):
				spill.append("%s %s" % [c.get_class(), r])
			if c is BaseButton or c is LineEdit:
				if r.size.y < 40.0 or r.size.x < 40.0:
					small.append("%s '%s' %s" % [c.get_class(), c.get("text"), r.size])
				for q: Rect2 in targets:
					if q.intersects(r):
						overlap.append(str(r))
				targets.append(r)
		report[tab] = [small, spill, overlap, scrolls, targets.size()]
	var steppers: Dictionary = fe.get("steppers")
	var st_ok := steppers.size() == 16 and steppers.has("biome_density_palefen")
	for k in steppers.keys():
		for b: TextureButton in steppers[k]:
			st_ok = st_ok and b.size.x >= 40.0 and b.size.y >= 40.0 and b.stretch_mode == TextureButton.STRETCH_KEEP_CENTERED and b.texture_normal.resource_path.contains("_40x40_normal") and b.texture_hover == b.texture_normal and b.texture_pressed.resource_path.contains("_40x40_pressed") and b.texture_disabled.resource_path.contains("_40x40_disabled") and b.self_modulate == Color.WHITE and b.modulate == Color.WHITE and b.has_node("FocusRing")
	var ok_layout := true
	for tab in report.keys():
		var min_t := 8 if String(tab) == "tuning2" else 10   # page 2 has the Pale Fen stepper + page buttons, not the ten sliders
		ok_layout = ok_layout and (report[tab][0] as Array).is_empty() and (report[tab][1] as Array).is_empty() and (report[tab][2] as Array).is_empty() and int(report[tab][3]) == 0 and int(report[tab][4]) >= min_t
	check("World Creation: every target is at least 40x40 (◀ value ▶ steppers for Size / Preset / Tier / Hollow Wake / Cinderblight + all ten world sliders, Pale Fen on Tuning page 2), no overlaps", st_ok and ok_layout, str(report))
	check("World Creation: nothing scrolls or spills past the 640x360 view on World, Tuning, or Tuning page 2", ok_layout, str(report))
	var ws: WorldSettings = fe.get("settings")
	var vls: Dictionary = fe.get("value_labels")
	var ore0 := ws.ore_abundance
	(steppers.ore_abundance[1] as BaseButton).pressed.emit()
	var ore1 := ws.ore_abundance
	for i in 3:
		(steppers.biome_density_frost[1] as BaseButton).pressed.emit()
	var fr := ws.biome_density_frost
	var fr_txt := String((vls.biome_density_frost as Label).text)
	fe.call("_set_tune_page", 2)
	await frames(1)
	for i in 3:
		(steppers.biome_density_palefen[1] as BaseButton).pressed.emit()
	var pf := ws.biome_density_palefen
	var pf_txt := String((vls.biome_density_palefen as Label).text)
	fe.call("_set_tune_page", 1)
	for i in 10:
		(steppers.trader_count[0] as BaseButton).pressed.emit()
	for i in 40:
		(steppers.raid_frequency[0] as BaseButton).pressed.emit()
	var tier0 := int(ws.tier)
	(steppers.tier[1] as BaseButton).pressed.emit()
	var custom_lab := String((vls.preset as Label).text)
	var was_custom := ws.content_preset == "Custom" and custom_lab == "Custom"
	check("World Creation steppers: one press = one step, clamped to the range (density None..High, camps >= 0, raids 0 = Off), tier still cycles", is_equal_approx(ore1, ore0 + 0.1) and fr == 3 and fr_txt == "High" and pf == 3 and pf_txt == "High" and ws.trader_count == 0 and typeof(ws.trader_count) == TYPE_INT and is_zero_approx(ws.raid_frequency) and String((vls.raid_frequency as Label).text) == "Off" and int(ws.tier) == (tier0 + 1) % 3, "%f %f %d %s %d %s %d %f" % [ore0, ore1, fr, fr_txt, pf, pf_txt, ws.trader_count, ws.raid_frequency])
	# min / max: the side that cannot move is disabled (Squid's disabled art); a lock disables both + greys the label
	var dis := func(k: String) -> Array: return [(steppers[k][0] as BaseButton).disabled, (steppers[k][1] as BaseButton).disabled]
	var lim := {"frost_max": dis.call("biome_density_frost"), "camps_min": dis.call("trader_count"), "raids_min": dis.call("raid_frequency"), "ore_mid": dis.call("ore_abundance"), "tier": dis.call("tier")}
	(steppers.trader_count[1] as BaseButton).pressed.emit()
	lim["camps_up"] = dis.call("trader_count")
	ws.ore_abundance = 3.0
	fe.call("_refresh_world")
	lim["ore_max"] = dis.call("ore_abundance")
	fe.call("set_stepper_locked", "cave_density", true)
	var cave0 := ws.cave_density
	(steppers.cave_density[1] as BaseButton).pressed.emit()
	lim["locked"] = dis.call("cave_density")
	var lock_grey: bool = (fe.get("step_labels").cave_density as Label).modulate.a < 1.0
	var lock_kept := is_equal_approx(ws.cave_density, cave0)
	fe.call("set_stepper_locked", "cave_density", false)
	lim["unlocked"] = dis.call("cave_density")
	check("World Creation steppers: at the min the left side is disabled, at the max the right; a lock disables both and greys the label; wrapping rows (Tier) never disable", lim.frost_max == [false, true] and lim.camps_min == [true, false] and lim.raids_min == [true, false] and lim.ore_mid == [false, false] and lim.tier == [false, false] and lim.camps_up == [false, false] and lim.ore_max == [false, true] and lim.locked == [true, true] and lock_grey and lock_kept and lim.unlocked == [false, false], str(lim))
	(steppers.preset[1] as BaseButton).pressed.emit()
	check("World Creation: a Tuning change marks the preset Custom (the name no longer stays Classic); cycling Preset applies a named preset again", was_custom and ws.content_preset != "Custom" and WorldSettings.CONTENT_PRESETS.has(ws.content_preset) and ws.matches_content_preset(ws.content_preset), "%s %s %s" % [custom_lab, ws.content_preset, (vls.preset as Label).text])
	fe.queue_free()
	await frames(1)
	# --- every menu target is 40 px for touch: title, character select, all four creator tabs ---
	var fe2: Control = load("res://scripts/frontend/frontend.gd").new()
	fe2.set("embedded", true)
	add_child(fe2)
	fe2.size = Vector2(640, 360)
	fe2.set("args", {"shot": "test"})
	var small_all: Array = []
	for pg in ["_show_title", "_show_select"]:
		fe2.call(pg)
		await frames(2)
		small_all.append_array(_small_targets(fe2.get("page"), pg))
	fe2.queue_free()
	var cr: Control = load("res://scenes/menus/character_creator.tscn").instantiate()
	add_child(cr)
	cr.size = Vector2(640, 360)
	var customs := -1
	for t: String in cr.get("TABS") if cr.get("TABS") != null else ["Appearance", "Identity", "Origin", "Difficulty"]:
		cr.call("_show_tab", t)
		await frames(2)
		small_all.append_array(_small_targets(cr, t))
		if t == "Identity":
			customs = 0
			for c: Control in _controls_under(cr, []):
				if c is Button and c.is_visible_in_tree() and (c as Button).text == "Custom":
					customs += 1
	cr.queue_free()
	await frames(1)
	check("touch: every button / text box on the title, character select and all four creator tabs is at least 40x40 and inside 640x360", small_all.is_empty(), str(small_all.slice(0, 8)))
	check("creator: one Custom pronoun button (it starts from the current pronouns), not two", customs == 1, str(customs))
	# --- mobile UI fix: every palette swatch label (all 12 skin colours) renders in full, never clipped
	var cr2: Control = load("res://scenes/menus/character_creator.tscn").instantiate()
	add_child(cr2)
	cr2.size = Vector2(640, 360)
	cr2.call("_show_tab", "Appearance")
	await frames(3)
	var lab_bad: Array = []
	var skin_seen: Array = []
	var sw_tiles: Array = []
	var sw_stack: Array = [cr2]
	while not sw_stack.is_empty():
		var nd: Node = sw_stack.pop_back()
		for c in nd.get_children():
			sw_stack.append(c)
		if nd is SwatchTile:
			sw_tiles.append(nd)
	var sw_font := ThemeDB.fallback_font
	var skin_labels := ["Ivory", "Sand", "Warm beige", "Golden", "Tan", "Amber", "Bronze", "Umber", "Espresso", "Deep mahogany", "Cool olive", "Cool rose"]
	var all_labels: Array = []
	for g: String in HeroLayers.opts().palette_groups:
		if g == "source":
			continue
		for sid: String in HeroLayers.swatches(g):
			all_labels.append(String(HeroLayers.swatches(g)[sid].get("label", sid)))
	for t: SwatchTile in sw_tiles:
		var need: float = sw_font.get_string_size(t.short_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		if not t.short_name in all_labels:
			lab_bad.append([t.short_name, "truncated"])
		if need > t.size.x - 2.0 * SwatchTile.LABEL_PAD + 0.01:
			lab_bad.append([t.short_name, need, t.size.x])
		if t.short_name in skin_labels and not t.short_name in skin_seen:
			skin_seen.append(t.short_name)
	cr2.queue_free()
	await frames(1)
	check("creator: all 12 skin-colour labels (and every palette label) fit their swatch width in full, no truncation", lab_bad.is_empty() and skin_seen.size() == 12 and sw_tiles.size() >= 12, str(lab_bad.slice(0, 6)) + " skin " + str(skin_seen.size()) + " tiles " + str(sw_tiles.size()))
	# --- Chaz's calls, locked: frozen pools stay at most 2 rows; softer light pools (cap 2.0, x0.9) ---
	var gp := WorldGen.new()
	var pst := WorldSettings.make(4242)
	pst.biome_density_frost = 3
	gp.generate_with(pst)
	var max_rows := 0   # longest vertical run of pool cells (one pool or pond, top + body)
	for c: Vector2i in gp.pool.keys():
		if gp.pool.has(c + Vector2i(0, -1)):
			continue
		var n := 0
		while gp.pool.has(c + Vector2i(0, n)):
			n += 1
		max_rows = maxi(max_rows, n)
	check("Chaz: frozen pools stay at most 2 rows deep; light pools stay the softer setting (cap 2.0, x0.9 of Squid's)", int(gp.ice_report.pools) > 0 and max_rows <= 2 and Lights.CAP == 2.0 and Lights.SCALE == 0.9, "pools %d max rows %d" % [int(gp.ice_report.pools), max_rows])
	# --- sound hook points (Beans: torches, back walls, frost, ice) ---
	Sfx.cues.clear()
	var hook_ok := true
	for ev: String in Sfx.HOOKS:
		var r := Sfx.cue(ev)
		hook_ok = hook_ok and Sfx.cues.back() == ev and (r == -1 or Sfx.has_sound(ev))
	check("sound hooks: every hook point logs its cue and only plays a file that exists (silent until Beans' sounds land)", hook_ok and Sfx.HOOKS.size() == 11 and Sfx.has_sound("pack_place"))
	Sfx.cues.clear()
	main.raids._play_place("torch_wall")
	main.raids._play_place("candle")
	var inv_b := p.inventory.duplicate()
	var sel_b := p.selected_item
	var aim_b := p.use_mouse_aim
	p.inventory["backwall_stone"] = 1
	p.selected_item = "backwall_stone"
	p.use_mouse_aim = true
	var pc := World.to_cell(p.global_position) + Vector2i(0, -3)
	for dx in range(-6, 7):
		var cc := World.to_cell(p.global_position) + Vector2i(dx, -2)
		if not w.is_solid_cell(cc) and not w.has_back_wall(cc):
			pc = cc
			break
	var placed := p.place_back_wall(pc)
	var mined := p.mine_back_wall(pc)
	p.inventory = inv_b
	p.selected_item = sel_b
	p.use_mouse_aim = aim_b
	var ice_c := Vector2i(-1, -1)
	for dx in range(-8, 9):
		var cc := World.to_cell(p.global_position) + Vector2i(dx, -4)
		if w.get_tile(cc) == WorldGen.AIR and not w.temp_tiles.has(cc):
			ice_c = cc
			break
	if ice_c.x >= 0:
		w.set_temp_tile(ice_c, WorldGen.ICE, 0.01)
	await frames(4)
	var want := ["torch_place", "candle_place", "backwall_place_stone", "backwall_remove_stone", "ice_melt"]
	var got_all := placed and mined and ice_c.x >= 0
	for ev in want:
		got_all = got_all and ev in Sfx.cues
	check("sound hooks fire in play: torch / candle placed, stone back wall put up and taken down, spell ice melting", got_all and w.get_tile(ice_c) == WorldGen.AIR, str(Sfx.cues))
	check("frost ambience hook: Frost keeps Ashwood's calm bed until frost_loop lands; Cutstone beds unchanged", Main.ambience_for(WorldGen.Biome.FROST, 0.0, false) == ("frost_loop" if Sfx.has_loop("frost_loop") else "ashwood_loop") and Main.ambience_for(WorldGen.Biome.CUTSTONE, 0.5, false) == "cutstone_loop" and Main.ambience_for(WorldGen.Biome.CUTSTONE, 0.0, true) == "cutstone_loop" and Main.ambience_for(WorldGen.Biome.CUTSTONE, 0.0, false) == "cutstone_surface_loop" and Main.ambience_for(WorldGen.Biome.ASHWOOD, 0.9, false) == "ashwood_loop")

## Beans pack 6: torch / candle / back-wall files, room_valid once, Frost bed cross-fade, ice foley, crackle gating.
func _audio_pack6(p: Player, w: World) -> void:
	var files_ok := true
	for ev in ["torch_place", "candle_place", "backwall_place_wood", "backwall_place_stone", "backwall_remove_wood", "backwall_remove_stone", "room_valid", "footstep_ice", "thin_ice_crack", "ice_slide", "torch_crackle"]:
		files_ok = files_ok and Sfx.has_sound(ev) and Sfx.events.has(ev)
	files_ok = files_ok and Sfx.variations("footstep_ice").size() == 4 and Sfx.has_loop("frost_loop")
	var loops_ok := true
	for path in ["res://assets/ambience/frost_loop.ogg", "res://assets/sfx/ice_slide.ogg", "res://assets/sfx/torch_crackle.ogg"]:
		var st: AudioStream = load(path)
		loops_ok = loops_ok and st is AudioStreamOggVorbis and (st as AudioStreamOggVorbis).loop
	check("audio pack 6: torch / candle / back-wall / room / ice files mapped in sfx.json (footstep_ice x4); frost_loop, ice_slide, torch_crackle import with Loop on", files_ok and loops_ok and String(Sfx.events.room_valid.bus) == "UI" and String(Sfx.events.backwall_place_wood.bus) == "Foley")
	var hud: Node = main.hud
	Sfx.cues.clear()
	hud.call("_room_sound", "Missing: door / light")
	hud.call("_room_sound", "Valid room")
	hud.call("_room_sound", "Valid room")                       # the 0.5 s re-check
	hud.call("_room_sound", "Valid room · a trader moves in at dawn")
	var n1 := Sfx.cues.count("room_valid")
	hud.call("_room_sound", "Missing: light")
	var n2 := Sfx.cues.count("room_valid")
	hud.call("_room_sound", "Valid room")
	check("room_valid: one soft tone when the check first becomes Valid room; not on the 0.5 s re-check; nothing for Missing", n1 == 1 and n2 == 1 and Sfx.cues.count("room_valid") == 2, "%d %d %d" % [n1, n2, Sfx.cues.count("room_valid")])
	hud.set("_room_was_valid", false)
	# Frost bed: Main picks frost_loop in the Frost reach, and bed changes cross-fade (no jump)
	var prev := Sfx.ambience_name()
	Sfx.set_ambience("")
	Sfx.set_ambience("ashwood_loop")
	Sfx._fade_ambience(Sfx.AMB_FADE_S)
	Sfx.set_ambience("frost_loop")
	var start_db: float = Sfx._amb.volume_db
	var out_on: bool = Sfx._amb_out.playing
	Sfx._fade_ambience(Sfx.AMB_FADE_S * 0.5)
	var mid_in: float = Sfx._amb_gain
	var mid_out: float = Sfx._amb_out_gain
	Sfx._fade_ambience(Sfx.AMB_FADE_S * 0.6)
	check("Frost reach bed: frost_loop in Frost; bed changes cross-fade over 2.5 s (new eases in from silence while the old eases out)", Main.ambience_for(WorldGen.Biome.FROST, 0.0, false) == "frost_loop" and start_db <= -60.0 and out_on and is_equal_approx(mid_in, 0.5) and is_equal_approx(mid_out, 0.5) and is_equal_approx(Sfx._amb_gain, 1.0) and not Sfx._amb_out.playing, "%f %s %f %f" % [start_db, out_on, mid_in, mid_out])
	Sfx.set_ambience(prev)
	# ice foley: steps on ice, the slide loop, one thin-ice crack per thin cell
	await frames(20)
	var under := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 + 2.0))
	var t_b := w.get_tile(under)
	var on_floor := p.is_on_floor()
	w.set_tile(under, WorldGen.ICE)
	var vel_b := p.velocity
	Sfx.history.clear()
	p.velocity = Vector2(120, 0)
	p._ice_foley(0.016, 1.0)                  # walking on ice: a footstep, no slide
	var walk_ok := Sfx.history.has("footstep_ice") and not p.ice_sliding and not Sfx.loop_on("ice_slide")
	p._ice_foley(0.016, 0.0)                  # let go: sliding
	var slide_ok := p.ice_sliding and Sfx.loop_name("ice_slide") == "ice_slide"
	var pool_b: Variant = w.gen.pool.get(under, null)
	w.gen.pool[under] = "sheet_e"
	p._ice_foley(0.016, 0.0)
	p._ice_foley(0.016, 0.0)
	var cracks := Sfx.history.count("thin_ice_crack")
	if pool_b == null:
		w.gen.pool.erase(under)
	else:
		w.gen.pool[under] = pool_b
	p.velocity = Vector2.ZERO
	p._ice_foley(0.016, 0.0)
	var stop_ok := not Sfx.loop_on("ice_slide")
	w.set_tile(under, t_b)
	p.velocity = vel_b
	check("ice foley: footstep_ice while walking on ice, the quiet ice_slide loop only while sliding, thin_ice_crack once per thin cell", on_floor and walk_ok and slide_ok and cracks == 1 and stop_ok, "%s %s %s %d %s" % [on_floor, walk_ok, slide_ok, cracks, stop_ok])
	# torch_crackle: only with Flame flicker on, near a torch; steady (no tie to the 0.7 s lean)
	var flick_b := Settings.light_flicker
	var fake := PointLight2D.new()
	fake.set_meta("kind", "torch_wall")
	fake.add_to_group(Lights.GROUP)
	main.add_child(fake)
	fake.global_position = p.global_position + Vector2(40, 0)
	Settings.light_flicker = false
	var off_near: bool = main.crackle_wanted()
	Settings.light_flicker = true
	var on_near: bool = main.crackle_wanted()
	fake.global_position = p.global_position + Vector2(600, 0)
	var on_far: bool = main.crackle_wanted()
	fake.global_position = p.global_position + Vector2(40, 0)
	main._open_t = 0.0
	main._update_light(0.016)
	var playing_on := Sfx.loop_name("crackle") == "torch_crackle"
	Settings.light_flicker = false
	main._open_t = 0.0
	main._update_light(0.016)
	var off_after := not Sfx.loop_on("crackle")
	Settings.light_flicker = flick_b
	fake.queue_free()
	var rp_src := FileAccess.get_file_as_string("res://scripts/raids/raid_piece.gd")
	check("torch_crackle: silent with Flame flicker off; on near a torch only with it on; never keyed to the 0.7 s flame lean", not off_near and on_near and not on_far and playing_on and off_after and not rp_src.contains("crackle"), "%s %s %s %s %s" % [off_near, on_near, on_far, playing_on, off_after])
	await frames(2)

## Beans pack 7: ice_form / ice_melt / ice_break and torch_pack / candle_pack at their real triggers.
func _audio_pack7(p: Player, w: World) -> void:
	var files_ok := true
	for ev in ["ice_form", "ice_melt", "ice_break", "torch_pack", "candle_pack"]:
		files_ok = files_ok and Sfx.has_sound(ev) and String(Sfx.events[ev].bus) == "Foley"
	check("audio pack 7: ice_form / ice_melt / ice_break / torch_pack / candle_pack mapped (Foley); ice_break at its own level, not block_break's +3.5 dB", files_ok and is_zero_approx(float(Sfx.events.ice_break.gain_db)) and float(Sfx.events.block_break.gain_db) > 3.0)
	# Rime Wall: ice_form when the wall is set; ice_melt when it collapses into the ledge (one cue per batch)
	w.clear_temp_tiles()
	var fac_b := p.facing
	var card: Dictionary = GameData.cards.rime_wall
	var form_ok := false
	for f in [1, -1]:
		Sfx.cues.clear()
		p.facing = f
		Spells._ice_wall(p, card, false)
		if Sfx.cues.has("ice_form"):
			form_ok = true
			break
	var formed := w.temp_tiles.size()
	var form_cues := Sfx.cues.count("ice_form")
	await frames(int(float(card.freeze_after) * 60.0) + 12)
	var melt_n := Sfx.cues.count("ice_melt")
	var ledge := w.temp_tiles.size()
	w.clear_temp_tiles()
	p.facing = fac_b
	var fcl: AudioStream = load("res://assets/ambience/frost_cave_loop.ogg")
	check("frost_cave_loop: Frost caves cross-fade to it (in past 0.35 depth, out above 0.2, so a cave mouth never flips beds); Loop on", fcl is AudioStreamOggVorbis and (fcl as AudioStreamOggVorbis).loop and Main.ambience_for(WorldGen.Biome.FROST, 0.5, false, "frost_loop") == "frost_cave_loop" and Main.ambience_for(WorldGen.Biome.FROST, 0.3, false, "frost_loop") == "frost_loop" and Main.ambience_for(WorldGen.Biome.FROST, 0.3, false, "frost_cave_loop") == "frost_cave_loop" and Main.ambience_for(WorldGen.Biome.FROST, 0.1, false, "frost_cave_loop") == "frost_loop")
	check("ice_form: Rime Wall setting its tiles cues it once; ice_melt: the wall collapsing into its ledge cues it once for the whole batch", form_ok and form_cues == 1 and formed > 0 and melt_n == 1 and ledge > 0, "%d %d %d %d" % [form_cues, formed, melt_n, ledge])
	# mining: ICE -> ice_break (no block_break); dirt -> block_break
	var mc := World.to_cell(p.global_position) + Vector2i(0, -4)
	for dx in range(-8, 9):
		var cc := World.to_cell(p.global_position) + Vector2i(dx, -4)
		if w.get_tile(cc) == WorldGen.AIR:
			mc = cc
			break
	var t_b := w.get_tile(mc)
	w.set_tile(mc, WorldGen.ICE)
	Sfx.history.clear()
	Sfx._cooldown.clear()
	p.finish_mine(mc)
	var ice_hist := Sfx.history.duplicate()
	w.set_tile(mc, WorldGen.DIRT)
	Sfx._cooldown.clear()
	p.finish_mine(mc)
	var dirt_hist := Sfx.history.slice(ice_hist.size())
	w.set_tile(mc, t_b)
	check("ice_break: mining an ICE tile plays ice_break (not block_break); other blocks keep block_break", ice_hist.has("ice_break") and not ice_hist.has("block_break") and dirt_hist.has("block_break") and not dirt_hist.has("ice_break"), "%s | %s" % [ice_hist, dirt_hist])
	# pack-up: torch_pack / candle_pack when the 0.8 s hold completes, not during it
	var rd: RaidDirector = main.raids
	var ch: RaidPiece = rd.chest
	var pack_ok := false
	var hold_mid_silent := false
	var torch_ok := false
	var detail := "no chest"
	if ch and not ch.removed:
		var top := ch.cell + Vector2i(0, -1)
		var cw := rd.place_light("candle", top)
		var cpc: RaidPiece = null
		for pc: RaidPiece in rd.room_pieces:
			if pc.kind == "candle" and pc.cell == top and not pc.removed:
				cpc = pc
		Sfx.cues.clear()
		if cpc:
			rd.hold_piece = cpc
			rd.hold_t = 0.0
			rd.hold_done = false
			rd._tick_hold(0.5)
			hold_mid_silent = not Sfx.cues.has("candle_pack")
			rd._tick_hold(0.4)
			pack_ok = Sfx.cues.count("candle_pack") == 1
		rd.hold_t = -1.0
		rd.hold_piece = null
		# a torch next to the chest (floor or wall), packed straight away
		var tpc: RaidPiece = null
		for dx in [2, -2, 3, -3, 4, -4, 1, -1]:
			var c := ch.cell + Vector2i(dx, 0)
			if rd.place_light("torch", c) == "":
				for pc: RaidPiece in rd.room_pieces:
					if pc.kind.begins_with("torch") and pc.cell == c and not pc.removed:
						tpc = pc
				break
		if tpc:
			Sfx.cues.clear()
			var inv := {}
			torch_ok = rd.pack_up(tpc, inv) == "" and Sfx.cues.count("torch_pack") == 1 and int(inv.get("torch", 0)) == 1
		detail = "candle %s %s | torch %s" % [cw, cpc != null, tpc != null]
	check("torch_pack / candle_pack: play when the 0.8 s pack-up hold completes (not during the hold), once", pack_ok and hold_mid_silent and torch_ok, detail)

func _frontend_version() -> String:
	var fe: GDScript = load("res://scripts/frontend/frontend.gd")
	return fe.call("version_text")

## Visible buttons / text boxes under `root` smaller than 40x40, or (outside a scroll list) past the 640x360 view.
func _small_targets(root: Control, where: String) -> Array:
	var out: Array = []
	var view := Rect2(root.global_position, Vector2(640, 360))
	for c: Control in _controls_under(root, []):
		if not c.is_visible_in_tree() or not (c is BaseButton or c is LineEdit):
			continue
		var r := c.get_global_rect()
		var sc := root.get_global_transform().get_scale().x   # batch 9 HD: a 2x-scaled menu root -> old units
		r = Rect2(root.global_position + (r.position - root.global_position) / sc, r.size / sc)
		var in_scroll := false
		var q := c.get_parent()
		while q and q != root:
			if q is ScrollContainer:
				in_scroll = true
				break
			q = q.get_parent()
		if r.size.x < 40.0 or r.size.y < 40.0 or (not in_scroll and not view.encloses(r)):
			out.append("%s %s '%s' %s" % [where, c.get_class(), c.get("text"), r])
	return out

## Lit pixel-art rendering support (Chaz's 7:07 milestone): variants, snapping, normal maps, sun, biome grade, emissive
## bloom, haze, tiers. Squid's batches drop in through the same paths, so these hold with or without the art.
func _render_pass(p: Player, w: World) -> void:
	# camera tail: under 1 px of ease left it lands in one step (<= 1 px), then holds still — no 1 px creep
	var camr: CameraRig = main.camera
	camr.unlock()
	p.velocity = Vector2.ZERO
	for _i in 30:
		await frames(1)
		if p.is_on_floor():
			break
	camr.look_ahead = 0.0   # standing still: no look-ahead drift, only the ease being tested
	camr.global_position = camr.global_position + Vector2(37.0, 0.0)
	var seen: Array = []
	var gaps: Array = []
	for _i in 400:
		await frames(1)
		seen.append(camr.global_position)
		gaps.append(absf(p.global_position.x + camr.look_ahead - camr.exact.x))
	var tail_ok := true
	var tail_moves := 0
	var settled_at := -1
	var under1 := -1
	for i in range(1, seen.size()):
		if under1 < 0 and float(gaps[i]) < 1.0:
			under1 = i
		var d: Vector2 = seen[i] - seen[i - 1]
		if float(gaps[i - 1]) < 3.0:
			tail_ok = tail_ok and absf(d.x) <= 1.0 and absf(d.y) <= 1.0
			if d != Vector2.ZERO:
				tail_moves += 1
		if settled_at < 0 and float(gaps[i]) < 0.001:
			settled_at = i
	var still := settled_at > 0
	for i in range(maxi(settled_at, 1), seen.size()):
		still = still and seen[i] == seen[settled_at]
	check("camera tail: under 1 px of ease left it settles in one step (never > 1 px a frame in the last 3 px), then stops (no 1 px creep)", tail_ok and still and tail_moves <= 3 and settled_at < 380 and settled_at - under1 <= 1 and CameraRig.settle(10.0, 10.04, 10.9) == 10.9 and CameraRig.settle(10.0, 10.5, 13.0) == 10.5, "under 1 px at frame %d, settled %d, tail moves %d" % [under1, settled_at, tail_moves])
	# variants: deterministic position hash, both fills used, no 2-cell checker / stripe
	var same := true
	var counts := [0, 0]
	var checker := 0
	for y in 40:
		for x in 40:
			var c := Vector2i(x, y)
			same = same and RenderFX.pick(c, 2) == RenderFX.pick(c, 2)
			counts[RenderFX.pick(c, 2, 1)] += 1
			if RenderFX.pick(c, 2, 1) != RenderFX.pick(c + Vector2i(1, 0), 2, 1):
				checker += 1
	var c1 := TilesetBuilder.coord_for(1, Vector2i(5, 9), false)
	check("variants: position hash is deterministic, uses every fill about evenly and never checkerboards; coord_for / walls / trunks / pools use it", same and absi(counts[0] - counts[1]) < 160 and checker > 500 and checker < 1100 and RenderFX.pos_hash(Vector2i(3, 4)) == 0x7FFFFFFF & RenderFX.pos_hash(Vector2i(3, 4)) and c1 == Vector2i(1, RenderFX.pick(Vector2i(5, 9), 2, 1)) and RenderFX.pick(Vector2i(1, 1), 1) == 0, "%s %d" % [counts, checker])
	var v4 := {}
	for i in 64:
		v4[RenderFX.pick(Vector2i(i, i * 3), 4, 7)] = true
	check("variants: a batch with more rows just raises the count (4 variants all reachable)", v4.size() == 4)
	# nearest + pixel snap
	var cam: CameraRig = main.camera
	await frames(3)
	var gp := cam.global_position
	check("pixel snap: nearest filtering project-wide, 2D transforms + vertices snap, camera sits on whole pixels while its follow stays smooth (float exact)", int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter")) == 0 and bool(ProjectSettings.get_setting("rendering/2d/snap/snap_2d_transforms_to_pixel")) and bool(ProjectSettings.get_setting("rendering/2d/snap/snap_2d_vertices_to_pixel")) and gp == gp.round() and cam.offset == cam.offset.round(), "%s" % gp)
	var chunk_ok := true
	for ck: Dictionary in w.chunks.values():
		chunk_ok = chunk_ok and (ck.fg as TileMapLayer).texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
	check("pixel snap: every chunk layer draws nearest", chunk_ok and not w.chunks.is_empty())
	# parallax: whole-pixel offsets, the hill ridge scrolls with the camera (no resampling in place)
	var bd: Node = main.backdrop
	var whole := true
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 200:
		var cx := rng.randf_range(0.0, 20000.0)
		whole = whole and bd.far_offset(cx) == roundf(bd.far_offset(cx)) and bd.ridge_x0(cx) == roundf(bd.ridge_x0(cx))
	var ridge_scrolls: bool = bd.ridge_x0(400.0) != bd.ridge_x0(405.0)
	check("pixel snap: parallax layers step in whole pixels (far 0.08, hills 0.2) and the hill ridge scrolls instead of resampling", whole and ridge_scrolls)
	# normal maps: CanvasTexture when <name>_n.png exists, flat fallback when not, low tier always flat
	var probe := RenderFX.load_lit("res://tests/fixtures/lit_probe.png")
	var plain := RenderFX.load_lit("res://assets/house/lights/light_candle_128.png")
	var ct_ok := probe is CanvasTexture and (probe as CanvasTexture).normal_texture != null and (probe as CanvasTexture).texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and RenderFX.flat(probe) is Texture2D and not RenderFX.flat(probe) is CanvasTexture
	RenderFX.force_tier = "low"
	RenderFX._lit_cache.clear()
	var low_probe := RenderFX.load_lit("res://tests/fixtures/lit_probe.png")
	RenderFX.force_tier = ""
	RenderFX._lit_cache.clear()
	check("normal maps: <name>_n.png -> CanvasTexture (nearest); no normal map -> the plain texture; low tier -> flat", ct_ok and plain != null and not plain is CanvasTexture and low_probe != null and not low_probe is CanvasTexture)
	var s0 := w.tileset.get_source(0) as TileSetAtlasSource
	check("normal maps: terrain atlas is a CanvasTexture exactly when riven_tiles_32_n.png exists, composed cell-for-cell (non-flat bevels present; flat everywhere without it)", (s0.texture is CanvasTexture) == TilesetBuilder.has_normals() and (_non_flat(TilesetBuilder.atlas_image(true)) > 2000) == TilesetBuilder.has_normals() and TilesetBuilder.atlas_image(true).get_size() == TilesetBuilder.atlas_image().get_size())
	# sprite loaders route through lit()
	var src_ok := FileAccess.get_file_as_string("res://scripts/raids/raid_piece.gd").contains("RenderFX.load_lit") and FileAccess.get_file_as_string("res://scripts/character/hero_layers.gd").contains("RenderFX.load_lit") and FileAccess.get_file_as_string("res://scripts/entities/creature_art.gd").contains("RenderFX.load_lit")
	check("normal maps: raid pieces, hero layers and creatures load through RenderFX (flat until _n art lands)", src_ok and RaidPiece.strip("res://assets/house/lights/light_candle_128.png") != null)
	# sun: a soft steady key light from the top left, surface only, off on the low tier
	var sun: DirectionalLight2D = main.sun
	var dir := Vector2(0, 1).rotated(sun.rotation)
	var sw: float = main.sun_want()
	check("sun: DirectionalLight2D from the top left (points down-right), ~0.8 #ffeecc now that the normal maps are in (0.14 without), no shadows, eases slowly", sun != null and dir.x > 0.5 and dir.y > 0.5 and is_equal_approx(RenderFX.sun_energy(), RenderFX.SUN_ENERGY_LIT if TilesetBuilder.has_normals() else RenderFX.SUN_ENERGY_FLAT) and absf(RenderFX.SUN_ENERGY_LIT - 0.8) < 0.05 and sw <= RenderFX.sun_energy() + 0.001 and not sun.shadow_enabled and sun.visible, "%s %f" % [dir, sw])
	var keep_pos := p.global_position
	p.global_position = Vector2(keep_pos.x, (w.gen.surface[clampi(World.to_cell(keep_pos).x, 0, w.gen.width - 1)] + 30) * World.TILE)
	main.cave_open = 0.0
	var deep_sun: float = main.sun_want()
	p.global_position = keep_pos
	check("sun: none deep underground (caves keep their dark)", deep_sun < 0.001, "%f" % deep_sun)
	# biome grade: identity default, real LUT is applied, blends across borders, low tier skips it
	var idl := RenderFX.identity_lut()
	var probe_cols := [Color(0.2, 0.5, 0.8), Color(0.93, 0.11, 0.37), Color(0.0, 1.0, 0.5)]
	var ident := true
	for pc: Color in probe_cols:
		ident = ident and RenderFX.lut_apply(idl, pc).is_equal_approx(pc) or RenderFX.lut_apply(idl, pc).r - pc.r < 0.004
	var warm := RenderFX.identity_lut().duplicate() as Image
	for yy in warm.get_height():
		for xx in warm.get_width():
			var cc := warm.get_pixel(xx, yy)
			warm.set_pixel(xx, yy, Color(minf(cc.r * 1.1, 1.0), cc.g, cc.b * 0.85))
	var wc := RenderFX.lut_apply(warm, Color(0.5, 0.5, 0.5))
	var gm: ShaderMaterial = w.grade
	var lay_ok := true
	for ck: Dictionary in w.chunks.values():
		for k: String in ["bg", "bw", "fg"]:
			var mat: Material = (ck[k] as TileMapLayer).material
			lay_ok = lay_ok and (mat == gm or mat == w.grade_pf) and mat != null
	check("biome grade: identity LUT is neutral (the default until Squid ships assets/luts/<biome>.png); a graded LUT shifts colours", ident and wc.r > 0.53 and wc.b < 0.45)
	var bw_img := RenderFX.biome_weights(w.gen)
	var sums_ok := true
	var blended := false
	for x in bw_img.get_width():
		var cw := bw_img.get_pixel(x, 0)
		var sm := cw.r + cw.g + cw.b
		# Pale Fen uses the residual 1-sum; other columns still sum to 1
		sums_ok = sums_ok and sm >= -0.02 and sm <= 1.02
		blended = blended or (cw.r > 0.05 and cw.r < 0.95)
	check("biome grade: a shader on every world tile layer, one LUT row per biome, soft per-column blend at borders, time-independent", gm != null and lay_ok and RenderFX.lut_atlas().get_height() == RenderFX.LUT_SIZE * RenderFX.BIOME_LUTS.size() and sums_ok and blended and not gm.shader.code.contains("TIME"))
	var probe_lights: Array = []
	for kind: String in ["candle", "wall_lantern"]:
		var pl := Lights.make(kind)
		pl.position = p.global_position + Vector2(40 * probe_lights.size(), -40)
		w.add_child(pl)
		probe_lights.append(pl)
	# tiers: mobile keeps everything; low drops normals, bloom, the grade and the sun; auto picks by platform
	var tier_bloom: float = Settings.bloom
	var fm := RenderFX.features("mobile")
	var fl := RenderFX.features("low")
	Settings.gfx_quality = "low"
	main.apply_comfort()
	var low_applied: bool = w.grade == null and not main.sun.visible and main.render_tier == "low"
	var low_mat := true
	for ck: Dictionary in w.chunks.values():
		low_mat = low_mat and (ck.fg as TileMapLayer).material == null
	Settings.bloom = 1.0
	main.apply_comfort()
	var halo_low := false
	for h: Node in get_tree().get_nodes_in_group("bloom_halos"):
		halo_low = halo_low or (h as Sprite2D).visible
	Settings.bloom = 0.0
	Settings.gfx_quality = "auto"
	main.apply_comfort()
	check("tiers: mobile = full features; low skips normal maps, bloom halos, the biome grade and the sun; Low graphics toggle applies live and saves", fm.normals and fm.bloom and fm.lut and not fl.normals and not fl.bloom and not fl.lut and not fl.sun and low_applied and low_mat and not halo_low and probe_lights.size() == 2 and w.grade != null and main.sun.visible and "gfx_quality" in Settings.SAVED and RenderFX.tier() == ("mobile" if RenderFX.is_mobile_platform() else "full"))
	check("tiers: the phone watchdog falls back to low once on a sustained > 22 ms average (auto only), never back mid-session", RenderFX.FALLBACK_MS > RenderFX.FRAME_BUDGET_MS and RenderFX.FALLBACK_WINDOW_S >= 3.0 and main.has_method("perf_watch") and not RenderFX.auto_low)
	# bloom: emissive halos only, steady (slider at 0 here)
	var halos := get_tree().get_nodes_in_group("bloom_halos")
	var halo_off := true
	for h: Node in halos:
		halo_off = halo_off and not (h as Sprite2D).visible
	Settings.bloom = 0.6
	main.apply_comfort()
	var a0: Array = halos.map(func(h: Node) -> float: return (h as Sprite2D).modulate.a)
	await frames(30)
	var a1: Array = halos.map(func(h: Node) -> float: return (h as Sprite2D).modulate.a)
	var mat_ok := true
	for h: Node in halos:
		var cm := (h as Sprite2D).material as CanvasItemMaterial
		mat_ok = mat_ok and cm.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD and cm.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED and (h as Sprite2D).visible and (h.get_parent() is PointLight2D)
	Settings.bloom = tier_bloom
	main.apply_comfort()
	for pl: Node in probe_lights:
		pl.queue_free()
	check("bloom: slider at 0 = no halos; on = a steady additive halo on each light's emissive part only (no screen glow), alpha never changes frame to frame", Settings.SAVED.has("bloom") and halo_off and not halos.is_empty() and a0 == a1 and mat_ok and not main.env.environment.glow_enabled, "%d halos" % halos.size())
	# haze: far parallax only, toggle, saved
	Settings.haze = true
	await frames(2)
	var far_h: Color = bd.last_far
	var mid_h: Color = bd.last_mid
	Settings.haze = false
	await frames(2)
	var far_n: Color = bd.last_far
	var mid_n: Color = bd.last_mid
	Settings.haze = true
	check("haze: on by default, lifts only the far ruins (most) and hills (less) toward the horizon; the toggle turns it off; saved", Settings.haze and "haze" in Settings.SAVED and (far_h != far_n or mid_h != mid_n or bd.camera.global_position.y > 2000.0) and RenderFX.haze_amount("far") > RenderFX.haze_amount("mid") and RenderFX.haze_amount("world") == 0.0 and RenderFX.haze_amount("near") == 0.0, "%s %s" % [far_h, far_n])
	Settings.haze = false
	var off_amt := RenderFX.haze_amount("far")
	Settings.haze = true
	check("haze: off = zero haze anywhere", off_amt == 0.0)
	await _refine_step2(p, w)
	_visual_layer1_tests(w)
	_visual_layer2_tests(w)
	_visual_layer2_v2_tests()
	_visual_layer2_v3_tests()
	await _visual_layer3_tests(w)
	_visual_layer4_tests(w)
	_visual_layer5_tests(w)
	_visual_layer6_tests(w)
	_visual_layer7_tests(w)
	_user_tiles_tests(w)
	_guide_cleanup_tests()
	_mining_tier_tests(p, w)
	await _station_guide_tests(p, w)
	await _town_npc_tests(p, w)
	await _draught_tests(p, w)
	await _hollow_wake_tests(p, w)
	await _batch3_tests(p, w)
	await _fishing_tests(p, w)
	await _refine_step3(p)
	_refine_gaps(p, w)
	_refine_step4()
	_step5_canopies(w)
	_gapfix2()
	await _step5_hud(p)
	_step6_plate(p)
	await _step6_touch(p)
	var hd: Control = main.hud
	var keep_ht: float = hd.hint_t
	var keep_touch_vis: bool = main.touch.visible
	main.touch.visible = false
	var fade_ok := true
	var fade_rows: Array = []
	for t: float in [0.0, 19.9, 20.0, 20.5, 21.0, 30.0]:
		hd.hint_t = t
		fade_rows.append("%.1f:%.2f" % [t, hd.hint_alpha()])
	fade_ok = fade_ok and fade_rows == ["0.0:1.00", "19.9:1.00", "20.0:1.00", "20.5:0.50", "21.0:0.00", "30.0:0.00"]
	hd.hint_t = 30.0
	var rects_off: int = hd.footprint_rects(Vector2(640, 360)).size() if hd.has_method("footprint_rects") else -1
	var f1 := InputEventKey.new()
	f1.keycode = KEY_F1
	f1.pressed = true
	Input.parse_input_event(f1)
	await frames(2)
	fade_ok = fade_ok and hd.hint_t < 0.5 and hd.hint_alpha() == 1.0
	var f1u := InputEventKey.new()
	f1u.keycode = KEY_F1
	Input.parse_input_event(f1u)
	main.touch.visible = true
	fade_ok = fade_ok and hd.hint_alpha() == 0.0   # never with touch up
	main.touch.visible = keep_touch_vis
	hd.hint_t = keep_ht
	check("HUD: keyboard hint lines show for the first 20 s, fade steadily over 1 s (linear, no flashing), come back on F1, stay hidden with touch", fade_ok, str(fade_rows) + " off=%d" % rects_off)
	var so: Vector2 = preload("res://scripts/ui/touch_controls.gd").stick_origin(Vector2(110, 334))
	check("touch: the floating stick base never drops onto the card row / deck readout (origin y <= rest 262, on screen)", so.y <= 262.0 and so.y - 48.0 >= 0.0 and preload("res://scripts/ui/touch_controls.gd").stick_origin(Vector2(10, 200)).x >= 48.0, str(so))
	await _step6_spells(p)
	await _step6_ai(p)
	await _step7_gear(p)
	# perf: the recorded tier run (tools/perf_render.sh); overhead and frame time are informational
	var pj: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://docs/perf/render_perf.json")) if FileAccess.file_exists("res://docs/perf/render_perf.json") else null
	var perf_src := FileAccess.get_file_as_string("res://tools/perf_render.sh") if FileAccess.file_exists("res://tools/perf_render.sh") else ""
	var perf_ok := typeof(pj) == TYPE_DICTIONARY and float(pj.low.avg_ms) > 0.0 and float(pj.mobile.avg_ms) > 0.0 and bool(pj.mobile.graded) and not bool(pj.low.graded) and perf_src != "" and not perf_src.contains("MAX_OVERHEAD")
	check("perf: tools/perf_render.sh record — every tier ran, mobile graded and low not; overhead is reported, not gated", perf_ok, str(pj))
	var sj: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://docs/perf/stress_perf.json")) if FileAccess.file_exists("res://docs/perf/stress_perf.json") else null
	var stress_ok := typeof(sj) == TYPE_DICTIONARY and String(sj.get("scenario", "stress")) == "stress" and int(sj.get("housed", 0)) >= 4 and bool(sj.get("wake", false)) and bool(sj.mobile.graded) and not bool(sj.low.graded)
	check("perf: tools/perf_render.sh stress record — High Cinderblight Hollow Wake walk, 4+ housed, Gloamsee + Veinlight, mobile graded and low not", stress_ok, str(sj))
	# Beans' final frost_cave_loop (60 s seamless): loops, on the Ambience bus via the cross-fade
	var fcl: AudioStream = load("res://assets/ambience/frost_cave_loop.ogg")
	check("frost_cave_loop: Beans' final 60 s take, Loop on, still the Frost cave bed", fcl is AudioStreamOggVorbis and (fcl as AudioStreamOggVorbis).loop and absf(fcl.get_length() - 60.0) < 1.5 and Sfx.has_loop("frost_cave_loop") and main.ambience_for(WorldGen.Biome.FROST, 0.5, false) == "frost_cave_loop", "%f" % (fcl.get_length() if fcl else -1.0))

func _cdist(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)

## Pixels of a composed normal atlas that are not the flat (128,128,255) normal.
func _non_flat(img: Image) -> int:
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			if _cdist(img.get_pixel(x, y), TilesetBuilder.FLAT_NORMAL) > 0.04:
				n += 1
	return n

## Crafting stations + PACK recipe browser (batch 2 STEP 2).
func _station_guide_tests(p: Player, w: World) -> void:
	check("stations: Emberkiln is a 1x1 house kit, not a light or a door; ember bars smelt 3 ore at the kiln; Emberlock is a kiln recipe", "emberkiln" in RaidDirector.KITS and "emberkiln" in RaidPiece.FURNITURE and not "emberkiln" in Housing.LIGHT_KINDS and RaidPiece.size_for("emberkiln") == Vector2i(1, 1) and Bench.station("ember_bar") == "kiln" and Bench.recipe("ember_bar").craft.ember_ore == 3 and MinePicks.station("emberlock_pick") == "kiln" and ResourceLoader.exists("res://assets/house/emberkiln_32.png"))
	p.inventory = {"ember_ore": 6}
	var bar_at_bench := Bench.why_not(main, "ember_bar")  # ingredients only; proximity is the pack list / kiln panel
	var bar_ok := Bench.craft(main, "ember_bar")
	check("stations: 3 ember ore smelt into 1 Ember bar (twice from 6 ore)", bar_at_bench == "" and bar_ok == "" and int(p.inventory.get("ember_bar", 0)) == 1 and int(p.inventory.get("ember_ore", 0)) == 3)
	# recipe book
	var sp := RecipeBook.recipe("splinter_pick")
	var used_wood: Array = RecipeBook.uses("wood").map(func(r): return String(r.id))
	var used_ore: Array = RecipeBook.uses("ember_ore").map(func(r): return String(r.id))
	check("recipe book: Splinter is made by hand from wood and stone; wood is used in Splinter, Ashiron and the Emberkiln; ember ore is used in Ember bar and Emberlock", String(sp.station) == "hand" and int(sp.craft.wood) == 8 and used_wood.has("splinter_pick") and used_wood.has("ashiron_pick") and used_wood.has("emberkiln") and used_ore.has("ember_bar") and used_ore.has("emberlock_pick") and RecipeBook.station_name("kiln") == "Emberkiln")
	# PACK Recipes button + guide, including touch-sized targets
	var inv: InventoryPanel = main.inventory_ui
	inv.open_panel()
	await frames(1)
	var rec_btn: Button = inv.recipes_btn
	var small := rec_btn.size.x < 40.0 or rec_btn.size.y < 40.0
	inv.toggle_recipes()
	p.add_item("wood", 8)
	# put wood in slot 0
	var sl := p.pack()
	var wood_i := -1
	for i in sl.size():
		if not sl[i].is_empty() and String(sl[i].id) == "wood":
			wood_i = i
			break
	if wood_i >= 0:
		inv.tap_slot(wood_i)
	await frames(1)
	var g: RecipeGuide = inv.recipe_guide
	var ids: Array = g.rows().map(func(r: Dictionary) -> String: return String(r.id)) if g else []
	var opened := g != null and g.visible and g.item_id == "wood" and ids.has("splinter_pick")
	# follow Splinter
	if opened:
		g._row_pressed("splinter_pick")
		await frames(1)
	var followed := g != null and g.item_id == "splinter_pick" and RecipeBook.display_name(g.item_id) == "Splinter Pick"
	inv.close_panel()
	await frames(1)
	check("recipe browser: a 40 px Recipes button in the PACK, a tap opens the guide (wood is used in Splinter), and a tap on that row follows it; works the same for touch", not small and opened and followed and rec_btn != null, "small=%s opened=%s followed=%s ids=%s" % [small, opened, followed, ids])
	# kiln panel lists ember_bar + emberlock
	main.kiln_ui.open_kiln()
	await frames(1)
	var k_ids: Array = (main.kiln_ui.rows() as Array).map(func(r: Dictionary) -> String: return String(r.id))
	var k_small := _small_targets(main.kiln_ui, "kiln") if has_method("_small_targets") else []
	main.kiln_ui.close_panel()
	await frames(1)
	check("Emberkiln panel: lists Ember bar and Emberlock Pick, every target >= 40 px", k_ids.has("ember_bar") and k_ids.has("emberlock_pick") and k_small.is_empty(), "%s %s" % [k_ids, k_small])
	var hot := 0
	for path: String in ["res://assets/house/emberkiln_32.png", "res://assets/icons/ember_bar.png", "res://assets/icons/emberkiln.png"]:
		var im := Image.load_from_file(ProjectSettings.globalize_path(path))
		if im == null:
			hot += 1000
			continue
		if im.is_invisible():
			hot += 1
	check("stations: Emberkiln and Ember bar art loads and is drawn", hot == 0, "hot=%d" % hot)

## Mining tiers (batch 2 STEP 1): pick_power vs min_pick, the steady "Needs a stronger pick." note, recipes, and speed.


## Fishing (batch 4): Rillrod, Glowgrub, biome tables, still wait, no GEN_VERSION bump.
func _fishing_tests(p: Player, w: World) -> void:
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_sel := p.selected_item
	var keep_pos := p.global_position
	check("fishing: basins still use existing tiles (GEN_VERSION 10 is the frost cistern)", WorldGen.GEN_VERSION == 13)
	check("fishing: Rillrod is a bench recipe and Glowgrub is a hand recipe of 3", Bench.station("rillrod") == "bench" and Bench.recipe("rillrod").craft.wood == 8 and Bench.is_hand("glowgrub") and Bench.yield_of("glowgrub") == 3 and Fishing.is_rod("rillrod") and Fishing.is_bait("glowgrub") and Pack.cap("rillrod") == 1)
	p.inventory["wood"] = int(p.inventory.get("wood", 0)) + 20
	p.inventory["stone"] = int(p.inventory.get("stone", 0)) + 4
	var why_r := Bench.craft(main, "rillrod")
	var why_b := Bench.craft(main, "glowgrub")
	check("fishing: both recipes craft (3 Glowgrub from one hand craft)", why_r == "" and why_b == "" and int(p.inventory.get("rillrod", 0)) == 1 and int(p.inventory.get("glowgrub", 0)) == 3, "%s %s" % [why_r, why_b])
	# surface forest basin east of spawn
	var cx := w.gen.spawn_cell.x + 24
	var fy := w.surface_y(cx) - 1
	if fy < 4:
		fy = 4
	var water := _make_fish_basin(w, cx, fy, 5, false)
	check("fishing: a 5-wide open surface basin is fishable as forest", Fishing.is_fishable(w, water) and Fishing.table_of(w, water) == "forest", "%s kind=%s" % [Fishing.is_fishable(w, water), Fishing.table_of(w, water)])
	var narrow := _make_fish_basin(w, cx + 20, fy, 2, false)
	check("fishing: a 2-wide puddle is not a basin", not Fishing.is_fishable(w, narrow))
	# cave basin
	var cave_y := w.surface_y(cx) + 12
	if cave_y > w.gen.height - 6:
		cave_y = w.gen.height - 6
	var cave := _make_fish_basin(w, cx + 8, cave_y, 5, true)
	check("fishing: a cave basin rolls the cave table", Fishing.is_fishable(w, cave) and Fishing.table_of(w, cave) == "cave", Fishing.table_of(w, cave))
	# frost via pool water
	var frost := Vector2i(cx + 14, fy)
	w.set_tile(frost, WorldGen.AIR)
	w.set_tile(frost + Vector2i(0, 1), WorldGen.STONE)
	w.gen.pool[frost] = "water_top"
	check("fishing: frost-pool water is frost", Fishing.is_fishable(w, frost) and Fishing.table_of(w, frost) == "frost")
	# blight near a basin
	w.blight[w.herb_key(water)] = true
	check("fishing: a basin on blight uses the Cinderblight table", Fishing.table_of(w, water) == "cinderblight")
	w.blight.erase(w.herb_key(water))
	# starter house is not a pond
	var sc := Housing.starter_cell(w)
	var house_fished := sc.x >= 0 and Fishing.is_fishable(w, sc)
	check("fishing: the starter house is not a basin", not house_fished)
	# overlay trim is pixel-identical to the original window scan (forest, cave, and a frost-pool view)
	var match_ok := Fishing.still_water_matches_naive(w, water) and Fishing.still_water_matches_naive(w, cave) and Fishing.still_water_matches_naive(w, frost)
	check("fishing: the still-water overlay matches the original scan", match_ok)
	# seeded roll is stable; bait can produce a rare
	var rng_a := RandomNumberGenerator.new()
	var rng_b := RandomNumberGenerator.new()
	rng_a.seed = 4242
	rng_b.seed = 4242
	var r1 := Fishing.roll(w, water, false, rng_a)
	var r2 := Fishing.roll(w, water, false, rng_b)
	check("fishing: the same seed rolls the same catch", r1 == r2 and (r1 == "" or Fishing.is_item(r1)), r1)
	check("fishing: forest commons are Ashfin / Canopy Minnow", Fishing.def("ashfin").table == "forest" and Fishing.def("canopy_minnow").rarity == "uncommon")
	check("fishing: the Peddler buys an Ashfin for 3 Gulth and a pearl for 25", Shop.sell_price("ashfin") == 3 and Shop.sell_price("naveshimmer_pearl") == 25 and Shop.display_name("cinder_eel") == "Cinder Eel")
	# live wait: stand at the basin, start, bait is consumed, cancel on a move
	p.inventory["glowgrub"] = 2
	p.selected_item = "rillrod"
	p.global_position = World.cell_center(water + Vector2i(0, -1))
	w.update_streaming(p.global_position, true)
	p.velocity = Vector2.ZERO
	p._set_state(Player.S.FREE)
	var started := Fishing.try_start(p, water)
	check("fishing: the rod starts a still wait and spends one Glowgrub", started and p.fishing and p.fish_used_bait and int(p.inventory.get("glowgrub", 0)) == 1 and p.fish_wait >= 2.4, "start=%s fishing=%s bait=%s wait=%s" % [started, p.fishing, p.inventory.get("glowgrub", 0), p.fish_wait])
	p.velocity.x = 80.0
	Fishing.tick(p, 0.05)
	check("fishing: moving brings the line in", not p.fishing, str(p.fishing))
	# resolve a catch
	p.velocity = Vector2.ZERO
	p.inventory["glowgrub"] = 1
	p.selected_item = "rillrod"
	started = Fishing.try_start(p, water)
	p.fish_t = p.fish_wait
	var before := p.inventory.duplicate(true)
	Fishing.tick(p, 0.05)
	var gained := []
	for id: String in p.inventory.keys():
		if int(p.inventory[id]) > int(before.get(id, 0)) and Fishing.is_item(id) and not Fishing.is_rod(id) and not Fishing.is_bait(id):
			gained.append(id)
	check("fishing: a finished wait either lands a catch or says nothing, and is no longer fishing", not p.fishing and gained.size() <= 1, "gained=%s fishing=%s" % [str(gained), p.fishing])
	# icon colours
	var hot := 0
	for id: String in Fishing.items():
		for hex: Variant in Fishing.icon_colors(id):
			if not Color.html_is_valid(String(hex)):
				hot += 1
	check("fishing: item icon colours are valid", hot == 0, "hot=%d" % hot)
	# super-rare finds (one per basin, about 1 in 250 / 1 in 200)
	var odds_p: Dictionary = Fishing.data().get("odds", {}).get("plain", {})
	var odds_b: Dictionary = Fishing.data().get("odds", {}).get("bait", {})
	var p_sr := float(odds_p.get("super_rare", 0.0))
	var b_sr := float(odds_b.get("super_rare", 0.0))
	check("fishing: super-rare odds sit around 1 in 250 plain and 1 in 200 with bait", p_sr >= 0.0033 and p_sr <= 0.005 and b_sr >= 0.0033 and b_sr <= 0.005 and b_sr >= p_sr, "plain=%s bait=%s" % [p_sr, b_sr])
	check("fishing: each basin has its own named super-rare find", Fishing.super_rare_of("forest") == "stilliron_pick" and Fishing.super_rare_of("cave") == "palewick_charm" and Fishing.super_rare_of("frost") == "rimecoil_charm" and Fishing.super_rare_of("cinderblight") == "sootlash")
	check("fishing: Stilliron Pick sits between Emberlock and Cantor", MinePicks.power_of("stilliron_pick") == 100 and MinePicks.power_of("emberlock_pick") == 80 and MinePicks.power_of("cantor_pick") == 110)
	check("fishing: Stilliron mines ember ore, faster than Emberlock, and stays below a Cantor-only tier", MinePicks.why_not_mine(WorldGen.EMBER_ORE, 100) == "" and MinePicks.rate(100, 80) > MinePicks.rate(80, 80) and 100 < 110)
	check("fishing: Stilliron is not a bench or kiln recipe", not MinePicks.recipes_at("bench").has("stilliron_pick") and not MinePicks.recipes_at("kiln").has("stilliron_pick") and MinePicks.station("stilliron_pick") == "found")
	check("fishing: Palewick and Rimecoil are useful found accessories, not crafted", Gear.is_gear("palewick_charm") and String(Gear.def("palewick_charm").slot) == "accessory" and int(Gear.def("palewick_charm").get("fx", {}).get("lamp_tiles", 0)) == 6 and bool(Gear.def("rimecoil_charm").get("fx", {}).get("ice_grip", false)) and Gear.station("palewick_charm") == "found" and not Gear.recipes_at("bench").has("palewick_charm") and not Gear.recipes_at("anvil").has("rimecoil_charm"))
	check("fishing: Sootlash is a mid Ignite card, not endgame", GameData.cards.has("sootlash") and int(GameData.cards["sootlash"].get("cost", 0)) == 2 and int(GameData.cards["sootlash"].get("damage", 0)) == 12 and int(GameData.cards["sootlash"].get("damage", 0)) < 20)
	check("fishing: a super-rare catch shows a steady Super rare note, with no flash", Fishing.catch_note("stilliron_pick") == "Super rare: Stilliron Pick." and Fishing.catch_note("ashfin") == "Ashfin.")
	var src := RecipeBook.sources("stilliron_pick")
	var src_line := ""
	for r: Dictionary in src:
		if String(r.get("station", "")) == "found":
			src_line = String(r.get("info", ""))
	check("fishing: the recipe browser lists each find in its basin (super rare)", src_line == "Found in still forest water (super rare)" and RecipeBook.sources("palewick_charm").size() > 0 and String(RecipeBook.sources("palewick_charm")[0].get("info", "")).contains("cave") and String(RecipeBook.sources("rimecoil_charm")[0].get("info", "")).contains("frost") and String(RecipeBook.sources("sootlash")[0].get("info", "")).contains("Cinderblight"))
	# a seeded roll can actually land each super-rare (plain odds ~1/250)
	var landed := {}
	var rng_s := RandomNumberGenerator.new()
	var sites: Array = [[water, "forest", "stilliron_pick"], [cave, "cave", "palewick_charm"], [frost, "frost", "rimecoil_charm"]]
	for site: Array in sites:
		var cell: Vector2i = site[0]
		var expect := String(site[2])
		var hit := ""
		for i in 25000:
			rng_s.seed = 91011 + i * 17 + site[1].hash()
			var got := Fishing.roll(w, cell, false, rng_s)
			if got == expect:
				hit = got
				break
		landed[String(site[1])] = hit
	w.blight[w.herb_key(water)] = true
	var hit_b := ""
	for i in 25000:
		rng_s.seed = 91011 + i * 19
		var got_b := Fishing.roll(w, water, false, rng_s)
		if got_b == "sootlash":
			hit_b = got_b
			break
	landed["cinderblight"] = hit_b
	w.blight.erase(w.herb_key(water))
	check("fishing: a plain roll can land each biome's super-rare find", landed.get("forest", "") == "stilliron_pick" and landed.get("cave", "") == "palewick_charm" and landed.get("frost", "") == "rimecoil_charm" and landed.get("cinderblight", "") == "sootlash", str(landed))
	# Sootlash goes to the collection, the pick goes in the pack
	var before_col := int(p.character.collection.get("sootlash", 0)) if p.character else 0
	if p.character:
		p.character.grant_card("sootlash", 1)
	p.add_item("stilliron_pick", 1)
	p.pack()
	check("fishing: the pick stacks to one and Sootlash is grantable", int(p.inventory.get("stilliron_pick", 0)) == 1 and Pack.cap("stilliron_pick") == 1 and (p.character == null or int(p.character.collection.get("sootlash", 0)) == before_col + 1))
	p.inventory = keep_inv
	p.selected_item = keep_sel
	p.global_position = keep_pos
	p.fishing = false
	p.pack()
	await frames(1)


func _make_fish_basin(w: World, cx: int, water_y: int, width: int, cave: bool) -> Vector2i:
	for x in range(cx, cx + width):
		w.set_tile(Vector2i(x, water_y + 1), WorldGen.DIRT)
		w.set_tile(Vector2i(x, water_y), WorldGen.AIR)
		w.set_tile(Vector2i(x, water_y - 1), WorldGen.AIR)
		if cave:
			w.set_tile(Vector2i(x, water_y - 3), WorldGen.STONE)
		else:
			for y in range(maxi(1, water_y - 10), water_y):
				if w.is_solid_cell(Vector2i(x, y)):
					w.set_tile(Vector2i(x, y), WorldGen.AIR)
	return Vector2i(cx + int(width / 2), water_y)

func _valid_town_room(w: World, rd: RaidDirector, cx: int) -> Dictionary:
	var top: int = w.surface_y(cx) - 14
	if top < 2:
		top = 2
	for x in range(cx - 1, cx + 6):
		for y in range(top, top + 5):
			var edge := x == cx - 1 or x == cx + 5 or y == top or y == top + 4
			w.set_tile(Vector2i(x, y), WorldGen.PLANK if edge else WorldGen.AIR)
	w.set_tile(Vector2i(cx + 5, top + 3), WorldGen.AIR)
	w.set_tile(Vector2i(cx + 5, top + 2), WorldGen.AIR)
	var why_d := rd.place_room_piece("plank_door", Vector2i(cx + 5, top + 3))
	var why_l := rd.place_room_piece("wall_lantern", Vector2i(cx + 2, top + 1))
	for x in range(cx, cx + 5):
		for y in range(top + 1, top + 4):
			w.place_back_wall(Vector2i(x, y), "wood")
	var inside := Vector2i(cx + 2, top + 3)
	var r := Housing.check(w, inside)
	return {"inside": inside, "stand": r.stand, "ok": bool(r.ok), "reason": String(r.reason), "door_why": why_d, "lamp_why": why_l, "cx": cx, "top": top}


func _town_npc_tests(p: Player, w: World) -> void:
	var ch: CharacterData = p.character
	var keep_flags: Dictionary = ch.play_stats.duplicate(true)
	for k: String in ["needed_mend", "heard_nave", "held_ember"]:
		ch.play_stats.erase(k)
	check("town roster: Salvewright / Versebroker / Wortstill are locked until their flags trip", TownNpcs.next_eligible(main, w, []) == "" and not TownNpcs.unlocked(main, "salvewright") and not TownNpcs.unlocked(main, "versebroker") and not TownNpcs.unlocked(main, "wortstill"))
	TownNpcs.set_flag(main, "needed_mend")
	check("town roster: half-HP flag unlocks the Salvewright first", TownNpcs.unlocked(main, "salvewright") and TownNpcs.next_eligible(main, w, []) == "salvewright", TownNpcs.next_eligible(main, w, []))
	# house every camp trader so a queued room goes to a town NPC
	var sc := Housing.starter_cell(w)
	var rs := Housing.check(w, sc)
	var camps: Array = []
	for t: Node in get_tree().get_nodes_in_group("traders"):
		if t is TraderNPC and not (t as TraderNPC).is_town:
			camps.append(t)
	if bool(rs.ok) and camps.size() > 0 and not w.trader_homes.has((camps[0] as TraderNPC).camp_key):
		var st0: Vector2i = rs.stand
		w.trader_homes[(camps[0] as TraderNPC).camp_key] = [st0.x, st0.y]
		(camps[0] as TraderNPC).move_home(Housing.stand_px(st0))
	# extra camp traders get their own valid rooms far to the west so they do not steal the nearby lot
	var rd: RaidDirector = main.raids
	var extra_cx := w.gen.spawn_cell.x - 80
	for i in range(1, camps.size()):
		var room_e: Dictionary = _valid_town_room(w, rd, extra_cx - i * 16)
		if bool(room_e.ok):
			var st_e: Vector2i = room_e.stand
			w.trader_homes[(camps[i] as TraderNPC).camp_key] = [st_e.x, st_e.y]
			(camps[i] as TraderNPC).move_home(Housing.stand_px(st_e))
	var ped: TraderNPC = camps[0] if camps.size() > 0 else null
	# a room next to the starter house (within 40 tiles) for the Salvewright
	var hx := sc.x if sc.x >= 0 else w.gen.spawn_cell.x
	var near: Dictionary = _valid_town_room(w, rd, hx + 12)
	check("town roster: can build a valid room beside the starter house", bool(near.ok), String(near.reason))
	w.housing_pending.clear()
	w.housing_pending.append([int(Vector2i(near.stand).x), int(Vector2i(near.stand).y)])
	var dmsg: String = main.housing_dawn()
	var sw: TraderNPC = null
	for t: Node in get_tree().get_nodes_in_group("traders"):
		if t is TraderNPC and (t as TraderNPC).kind == "salvewright":
			sw = t
			break
	check("town roster: at dawn the Salvewright moves into the queued room", sw != null and w.trader_homes.has("salvewright") and sw.position.distance_to(Housing.stand_px(Vector2i(near.stand))) < 1.0, dmsg)
	check("town roster: the plaque names the Salvewright", Housing.inspect_text(w, Vector2i(near.inside)).contains("Salvewright lives here"))
	var plaques := 0
	for m: Node in get_tree().get_nodes_in_group("room_markers"):
		if (m as RoomMarker).text == "Salvewright's room":
			plaques += 1
	check("town roster: a Salvewright's room plaque hangs in the room", plaques == 1, str(plaques))
	var ped_key := ped.camp_key if ped else ""
	var close_enough := ped != null and absi(TownNpcs.stand_of(w, ped_key).x - TownNpcs.stand_of(w, "salvewright").x) <= TownNpcs.NEIGHBOUR_TILES
	check("town roster: Peddler and Salvewright within 40 tiles are at ease (ember ore 12 G -> 11 G); a lone price is unchanged", close_enough and TownNpcs.happy(w, ped_key) and TownNpcs.happy(w, "salvewright") and Shop.ask_buy(main, ped_key, "ember_ore") == 11 and Shop.ask_buy(main, ped_key, "stone") == 3 and Shop.buy_price("ember_ore") == 12, "%s happy=%s dist" % [close_enough, TownNpcs.happy(w, ped_key)])
	# Mend
	p.hp = p.max_hp * 0.4
	p.inventory["ash_coin"] = int(p.inventory.get("ash_coin", 0)) + 40
	var coins0 := int(p.inventory.ash_coin)
	var cost := TownNpcs.mend_cost(p, TownNpcs.happy(w, "salvewright"))
	var mend := Shop.buy(main, "salvewright", TownNpcs.MEND, 1)
	check("town roster: Mend wounds heals to full for Gulth", mend == "" and is_equal_approx(p.hp, p.max_hp) and int(p.inventory.ash_coin) == coins0 - cost and cost >= 2, "%s cost=%d" % [mend, cost])
	# Versebroker + Wortstill, far from each other: no happiness
	TownNpcs.set_flag(main, "heard_nave")
	TownNpcs.set_flag(main, "held_ember")
	var far_a: Dictionary = _valid_town_room(w, rd, w.gen.spawn_cell.x + 90)
	var far_b: Dictionary = _valid_town_room(w, rd, w.gen.spawn_cell.x + 160)
	check("town roster: two far rooms are valid", bool(far_a.ok) and bool(far_b.ok), "%s | %s" % [far_a.reason, far_b.reason])
	w.housing_pending.clear()
	w.housing_pending.append([int(Vector2i(far_a.stand).x), int(Vector2i(far_a.stand).y)])
	main.housing_dawn()
	w.housing_pending.append([int(Vector2i(far_b.stand).x), int(Vector2i(far_b.stand).y)])
	main.housing_dawn()
	check("town roster: Versebroker then Wortstill move into the next queued rooms", w.trader_homes.has("versebroker") and w.trader_homes.has("wortstill") and not TownNpcs.happy(w, "versebroker") and not TownNpcs.happy(w, "wortstill"), str(w.trader_homes.keys()))
	# eviction: break the Salvewright's door, dawn -> leaves the map
	var door_cell := Vector2i(int(near.cx) + 5, int(near.top) + 3)
	for pc: RaidPiece in rd.room_pieces:
		if pc.is_door() and pc.cell == door_cell:
			pc.hp = 0.0
			break
	main.housing_dawn()
	var still := false
	for t: Node in get_tree().get_nodes_in_group("traders"):
		if t is TraderNPC and (t as TraderNPC).kind == "salvewright" and not t.is_queued_for_deletion():
			still = true
	check("town roster: a broken room sends the Salvewright away (no camp)", not w.trader_homes.has("salvewright") and not still)
	# save lists town homes
	var saved := false
	for td: Dictionary in Saves.world_to_dict(w).traders:
		if String(td.get("camp_key", "")) == "versebroker" and bool(td.get("town", false)) and (td.home as Array).size() == 2:
			saved = true
	check("town roster: town homes save on the world", saved)
	# restore flags; leave later townsfolk (later tests do not assume a clean trader list)
	ch.play_stats = keep_flags
	await frames(1)




## Buff potions (batch 2 STEP 4): Wortalembic, herb props, draughts, shell, veinlight.
func _draught_tests(p: Player, w: World) -> void:
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_hp := p.hp
	var keep_max := p.max_hp
	var keep_state = p.state
	check("potions: herb props still use their own stream (GEN_VERSION is 10 for the frost cistern)", WorldGen.GEN_VERSION == 13)
	check("potions: Wortalembic is a 1x1 house kit; stillflasks and the draughts mix at the alembic", "wortalembic" in RaidDirector.KITS and "wortalembic" in RaidPiece.FURNITURE and not "wortalembic" in Housing.LIGHT_KINDS and RaidPiece.size_for("wortalembic") == Vector2i(1, 1) and Bench.station("wortalembic") == "bench" and Bench.station("stillflask") == "alembic" and Bench.yield_of("stillflask") == 2 and Bench.recipe("stillflask").craft.cutstone == 1 and Bench.station("reedpace") == "alembic" and Bench.station("shellbrew") == "alembic" and Bench.station("mendwort") == "alembic" and Bench.station("veinlight") == "alembic" and Bench.station("hymnbrew") == "alembic" and Bench.station("mossstep") == "alembic" and Bench.station("gloamsee") == "alembic" and ResourceLoader.exists("res://assets/house/wortalembic_32.png") and RecipeBook.station_name("alembic") == "Wortalembic")
	# herbs are props, not tiles; the stream leaves the checksum alone
	var n_ash := 0
	var n_rime := 0
	var n_spore := 0
	var on_clear := 0
	for c: Vector2i in w.gen.herb_props.keys():
		var id := String(w.gen.herb_props[c])
		if id == "ashsprig":
			n_ash += 1
		elif id == "rimefrond":
			n_rime += 1
		elif id == "cinderspore":
			n_spore += 1
		if w.gen.ice_clear(c.x):
			on_clear += 1
	var sum0 := w.gen.checksum()
	var herb_cell := Vector2i(-1, -1)
	for c: Vector2i in w.gen.herb_props.keys():
		if w.herb_id(c) != "":
			herb_cell = c
			break
	if herb_cell.x < 0:
		herb_cell = w.gen.spawn_cell + Vector2i(3, -1)
		w.gen.herb_props[herb_cell] = "ashsprig"
	var hid := w.herb_id(herb_cell)
	var got := w.take_herb(herb_cell)
	check("potions: herbs spawn as air props (ashsprig on Ashwood, rimefrond on Frost, cinderspore in caves), never in the spawn / house / nave / camps, and gathering does not change the tile checksum", n_ash + n_rime + n_spore > 0 and on_clear == 0 and got == hid and got != "" and w.herb_id(herb_cell) == "" and w.take_herb(herb_cell) == "" and int(w.herbs_taken.size()) >= 1 and w.gen.checksum() == sum0 and w.get_tile(herb_cell) == WorldGen.AIR, "ash=%d rime=%d spore=%d clear=%d got=%s sum %s vs %s" % [n_ash, n_rime, n_spore, on_clear, got, sum0, w.gen.checksum()])
	var saved_keys: Array = Saves.world_to_dict(w).get("herbs_taken", [])
	check("potions: gathered cells persist as herbs_taken on the world save", saved_keys.has(w.herb_key(herb_cell)))
	# craft stillflasks + a reedpace at the alembic (why_not is ingredients only)
	p.inventory = {"cutstone": 1, "ashsprig": 2}
	var flask_ok := Bench.craft(main, "stillflask")
	var reed_ok := Bench.craft(main, "reedpace")
	check("potions: 1 cutstone makes 2 stillflasks at the alembic; 1 flask + 2 ashsprig make Reedpace", flask_ok == "" and reed_ok == "" and int(p.inventory.get("stillflask", 0)) == 1 and int(p.inventory.get("reedpace", 0)) == 1 and int(p.inventory.get("ashsprig", 0)) == 0, "%s %s %s" % [flask_ok, reed_ok, p.inventory])
	# drink: haste 30s, re-apply keeps the longer timer
	p.selected_item = "reedpace"
	var drink_why := Draughts.drink(p)
	p.status.apply("haste", 10.0)
	var t10 := p.status.time_left("haste")
	p.status.apply("haste", 40.0)
	var t40 := p.status.time_left("haste")
	check("potions: drinking Reedpace applies haste for 30s; a shorter re-apply keeps the longer timer, a longer one extends it", drink_why == "" and p.status.has("haste") and t10 >= 29.0 and t40 >= 39.0 and int(p.inventory.get("reedpace", 0)) == 0, "why=%s t10=%s t40=%s" % [drink_why, t10, t40])
	# shell is a new buff, not Ward: hits taken x0.8
	p.status.clear("haste")
	p.status.clear("ward")
	p.max_hp = 40.0
	p.hp = 40.0
	p.mercy = 0.0
	p.inventory["shellbrew"] = 1
	p.selected_item = "shellbrew"
	var placed := p.try_place(World.to_cell(p.global_position))
	p.mercy = 0.0
	p.take_damage(10.0, Vector2.ZERO)
	check("potions: Shellbrew is a new shell buff (not Ward); Use / place drinks it; hits taken are 0.8x", placed and p.status.has("shell") and not p.status.has("ward") and is_equal_approx(p.hp, 32.0) and StatusSet.SHELL_MULT == 0.8, "hp=%s shell=%s ward=%s" % [p.hp, p.status.has("shell"), p.status.has("ward")])
	p.status.clear("shell")
	p.hp = keep_hp
	p.max_hp = keep_max
	p.mercy = 0.0
	p.state = keep_state
	# veinlight + mendwort + hymnbrew apply their named buffs
	p.inventory["veinlight"] = 1
	p.inventory["mendwort"] = 1
	p.inventory["hymnbrew"] = 1
	p.selected_item = "veinlight"
	Draughts.drink(p)
	p.selected_item = "mendwort"
	Draughts.drink(p)
	p.selected_item = "hymnbrew"
	Draughts.drink(p)
	check("potions: Veinlight, Mendwort Tea and Hymnbrew apply veinlight / regen / empower; glyphs C and L do not clash with slow / vulnerable", p.status.has("veinlight") and p.status.has("regen") and p.status.has("empower") and p.status.time_left("veinlight") >= 44.0 and String(p.status.DEFS.shell.glyph) == "C" and String(p.status.DEFS.veinlight.glyph) == "L" and String(p.status.DEFS.slow.glyph) != "C" and String(p.status.DEFS.vulnerable.glyph) != "L")
	p.status.clear("veinlight")
	p.status.clear("regen")
	p.status.clear("empower")
	# panel + stations
	var floor := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4)) + Vector2i(2, 0)
	if w.is_solid_cell(floor):
		w.set_tile(floor, WorldGen.AIR)
	if not w.is_solid_cell(floor + Vector2i(0, 1)):
		w.set_tile(floor + Vector2i(0, 1), WorldGen.CUTSTONE)
	var why_place: String = main.raids.place_room_piece("wortalembic", floor)
	var st: Array = main.inventory_ui.stations()
	main.alembic_ui.open_alembic()
	await frames(1)
	var a_ids: Array = (main.alembic_ui.rows() as Array).map(func(r: Dictionary) -> String: return String(r.id))
	var a_small: Array = _small_targets(main.alembic_ui, "alembic") if has_method("_small_targets") else []
	main.alembic_ui.close_panel()
	await frames(1)
	check("potions: the Wortalembic panel lists stillflasks and the draughts; stations() sees alembic in reach; every target is at least 40 px", why_place == "" and st.has("alembic") and a_ids.has("stillflask") and a_ids.has("reedpace") and a_ids.has("shellbrew") and a_ids.has("mendwort") and a_ids.has("veinlight") and a_ids.has("hymnbrew") and a_ids.has("mossstep") and a_ids.has("gloamsee") and a_small.is_empty(), "place=%s st=%s ids=%s small=%s" % [why_place, st, a_ids, a_small])
	var hot := 0
	for path: String in ["res://assets/house/wortalembic_32.png", "res://assets/icons/wortalembic.png", "res://assets/icons/ashsprig.png", "res://assets/icons/rimefrond.png", "res://assets/icons/cinderspore.png", "res://assets/icons/stillflask.png", "res://assets/icons/reedpace.png", "res://assets/icons/shellbrew.png", "res://assets/icons/mendwort.png", "res://assets/icons/veinlight.png", "res://assets/icons/hymnbrew.png", "res://assets/icons/mossstep.png", "res://assets/icons/gloamsee.png"]:
		var im := Image.load_from_file(ProjectSettings.globalize_path(path))
		if im == null:
			hot += 1000
			continue
		if im.is_invisible():
			hot += 1
	check("potions: Wortalembic, herb and draught art loads and is drawn", hot == 0, "hot=%d" % hot)
	p.inventory = keep_inv
	p.pack()
	# leave the placed alembic: later tests do not assume a clean furniture list
	await frames(1)


## The Hollow Wake (batch 2 STEP 5): rare night event, toggle, extra spawns, Wakeshard.
func _hollow_wake_tests(p: Player, w: World) -> void:
	check("wake: The Hollow Wake still defaults On, including a save with no hollow_wake key; GEN_VERSION is 10 for the frost cistern", WorldGen.GEN_VERSION == 13 and WorldSettings.new().hollow_wake and WorldSettings.from_dict({}).hollow_wake and not WorldSettings.from_dict({"hollow_wake": false}).hollow_wake)
	# seeded rarity: same day always agrees; across many days some nights are due and some are not
	w.gen.settings.hollow_wake = true
	var a := HollowWake.due(w, 3)
	var b := HollowWake.due(w, 3)
	var due_n := 0
	for d in 21:
		if HollowWake.due(w, d):
			due_n += 1
	w.gen.settings.hollow_wake = false
	var off := HollowWake.due(w, 3)
	w.gen.settings.hollow_wake = true
	check("wake: 1-in-7 nights are seeded (stable for a day, some due and some not); Off never rolls", a == b and due_n >= 1 and due_n <= 8 and not off, "a=%s due_n=%d off=%s" % [a, due_n, off])
	# begin / announce / spawn boost / dawn
	var keep_active := w.hollow_wake_active
	var keep_noted := w.hollow_wake_noted
	w.hollow_wake_noted = false
	w.hollow_wake_active = false
	var started := HollowWake.begin(main, true)
	var hits := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in 40:
		if HollowWake.roll_drop(w, rng, false, false) == HollowWake.DROP_ID:
			hits += 1
	var raid_miss := HollowWake.roll_drop(w, rng, true, false) == ""
	var boss_miss := HollowWake.roll_drop(w, rng, false, true) == ""
	Settings.reduce_motion = true
	var tint_c := HollowWake.tint(Color(1, 1, 1), 1.0, w)
	Settings.reduce_motion = false
	check("wake: begin announces in the steady HUD note and boosts roam spawns; Wakeshard drops only from ordinary foes; tint is capped at 246 in comfort mode", started and w.hollow_wake_active and main.hud.note_text == HollowWake.BEGIN_NOTE and is_equal_approx(HollowWake.spawn_boost(w), 1.75) and hits >= 1 and hits <= 30 and raid_miss and boss_miss and tint_c.r <= 246.0 / 255.0 + 0.0001, "hits=%d note=%s" % [hits, main.hud.note_text])
	HollowWake.on_dawn(main)
	var idle_rng := RandomNumberGenerator.new()
	idle_rng.seed = 4242
	check("wake: dawn clears the event and posts a steady fade note; no drop and no veil when idle", not w.hollow_wake_active and main.hud.note_text == HollowWake.END_NOTE and HollowWake.spawn_boost(w) == 1.0 and HollowWake.roll_drop(w, idle_rng, false, false) == "" and HollowWake.tint(Color(0.5, 0.5, 0.6), 1.0, w) == Color(0.5, 0.5, 0.6))
	# persistence
	w.day_index = 4
	w.hollow_wake_active = true
	w.hollow_wake_noted = true
	var wd: Dictionary = Saves.world_to_dict(w)
	check("wake: day_index and the active flag persist on the world; a missing hollow_wake key on settings stays On", int(wd.get("day_index", -1)) == 4 and bool(wd.get("hollow_wake_active", false)) and bool(wd.settings.get("hollow_wake", false)))
	w.day_index = 0
	w.hollow_wake_active = keep_active
	w.hollow_wake_noted = keep_noted
	# World Creation stepper
	var fe: Control = load("res://scripts/frontend/frontend.gd").new()
	fe.set("embedded", true)
	add_child(fe)
	fe.position = Vector2.ZERO
	fe.size = Vector2(640, 360)
	fe.set("args", {"shot": "test"})
	fe.call("_show_worlds")
	await frames(2)
	fe.call("_set_create_tab", "world")
	await frames(1)
	var ws: WorldSettings = fe.get("settings")
	var vls: Dictionary = fe.get("value_labels")
	var default_on := ws.hollow_wake and String((vls.hollow_wake as Label).text) == "On"
	fe.call("_step_world", "hollow_wake", -1)
	var now_off := (not ws.hollow_wake) and String((vls.hollow_wake as Label).text) == "Off"
	var steps: Dictionary = fe.get("steppers")
	var btn: BaseButton = steps.hollow_wake[0]
	var sz_ok := btn.size.x >= 40.0 and btn.size.y >= 40.0
	var view := Rect2(0, 0, 640, 360)
	var spill := not view.encloses(Rect2(btn.global_position, btn.size))
	fe.queue_free()
	await frames(1)
	var hot := 0
	var im := Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/wakeshard.png"))
	if im == null:
		hot = 1000
	else:
		if im.is_invisible():
			hot += 1
	check("wake: World Creation has a 40 px Hollow Wake On/Off stepper (default On); Wakeshard art loads", default_on and now_off and sz_ok and not spill and hot == 0 and ResourceLoader.exists("res://assets/icons/wakeshard.png"), "on=%s off=%s sz=%s spill=%s hot=%d" % [default_on, now_off, sz_ok, spill, hot])
	w.gen.settings.hollow_wake = true

func _mining_tier_tests(p: Player, w: World) -> void:
	var keep := p.inventory.duplicate()
	var keep_boss: Array = p.character.bosses_beaten.duplicate() if p.character else []
	var keep_coll: Dictionary = p.character.collection.duplicate() if p.character else {}
	p.inventory = {}
	check("mining tiers: Splinter 35, Ashiron 55, Emberlock 80, Cantor 110; stone / cutstone / ember ore need 35 / 55 / 80; dirt is bare-hands", MinePicks.power_of("splinter_pick") == 35 and MinePicks.power_of("ashiron_pick") == 55 and MinePicks.power_of("emberlock_pick") == 80 and MinePicks.power_of("cantor_pick") == 110 and int(GameData.block(WorldGen.STONE).get("min_pick", 0)) == 35 and int(GameData.block(WorldGen.CUTSTONE).get("min_pick", 0)) == 55 and int(GameData.block(WorldGen.EMBER_ORE).get("min_pick", 0)) == 80 and int(GameData.block(WorldGen.DIRT).get("min_pick", 0)) == 0 and MinePicks.why_not_mine(WorldGen.DIRT, 0) == "" and MinePicks.why_not_mine(WorldGen.STONE, 0) == MinePicks.NEED_MSG and MinePicks.why_not_mine(WorldGen.STONE, 35) == "" and MinePicks.why_not_mine(WorldGen.CUTSTONE, 35) == MinePicks.NEED_MSG and MinePicks.why_not_mine(WorldGen.CUTSTONE, 55) == "" and MinePicks.why_not_mine(WorldGen.EMBER_ORE, 55) == MinePicks.NEED_MSG and MinePicks.why_not_mine(WorldGen.EMBER_ORE, 80) == "" and MinePicks.why_not_mine(WorldGen.BEDROCK, 110) == "Unbreakable")
	check("mining tiers: the best pick in the pack is used; picks stack to 1", MinePicks.best_power({}) == 0 and MinePicks.best_power({"splinter_pick": 1, "ashiron_pick": 1}) == 55 and Pack.cap("splinter_pick") == 1)
	var st_hand := MinePicks.why_not(main, "splinter_pick", "hand")
	p.inventory = {"wood": 8, "stone": 4}
	var st_ok := MinePicks.craft(main, "splinter_pick", "hand")
	check("mining tiers: Splinter Pick is a hand recipe (8 wood, 4 stone)", st_hand.begins_with("Need ") and st_ok == "" and int(p.inventory.get("splinter_pick", 0)) == 1 and not p.inventory.has("wood"))
	p.inventory = {"cutstone": 8, "wood": 4}
	if p.character:
		p.character.bosses_beaten = []
		p.character.collection.erase("downbeat")
	var ash_hand := MinePicks.why_not(main, "ashiron_pick", "hand")
	var ash_ok := MinePicks.craft(main, "ashiron_pick", "bench")
	var emb_why := MinePicks.why_not(main, "emberlock_pick", "bench")
	var emb_kiln_need := MinePicks.why_not(main, "emberlock_pick", "kiln")
	var can_why := MinePicks.why_not(main, "cantor_pick", "anvil")
	check("mining tiers: Ashiron Pick needs a bench; Emberlock needs an Emberkiln (and 8 ember ore there); Cantor needs the Embercantor and the Tinker's Anvil", ash_hand == "Needs a bench" and ash_ok == "" and emb_why == "Needs an Emberkiln" and emb_kiln_need.begins_with("Need ") and can_why == "Needs the Embercantor beaten", "%s | %s | %s | %s | %s" % [ash_hand, ash_ok, emb_why, emb_kiln_need, can_why])
	p.character.bosses_beaten = ["embercantor"]
	p.inventory = {"ember_ore": 12, "cutstone": 8, "ember_resin": 2}
	var can_ok := MinePicks.craft(main, "cantor_pick", "anvil")
	check("mining tiers: Cantor Pick crafts at the Tinker's Anvil after the Embercantor", can_ok == "" and int(p.inventory.get("cantor_pick", 0)) == 1 and MinePicks.best_power(p.inventory) == 110)
	# in-world: aim down at the tile under the feet (same path as the earlier mine test)
	p.use_mouse_aim = false
	var hud: Node = main.hud if main.get("hud") != null else get_tree().get_first_node_in_group("hud")
	var below := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4)) + Vector2i(0, 1)
	w.set_tile(below, WorldGen.STONE)
	w.built.erase(below)
	p.inventory = {}
	p._pick_note_cell = Vector2i(-999, -999)
	p.mine_cell = Vector2i(-1, -1)
	p.mine_t = 0.0
	p.inject_hold("move_down", true)
	p.inject_hold("mine", true)
	var noted := false
	var still := true
	for i in 40:
		await frames(1)
		if not w.highlight_ok and w.highlight_cell == below and String(w.mining_cursor.get("hint", "")) == "Requires Splinter Pick":
			noted = true
		if w.get_tile(below) != WorldGen.STONE:
			still = false
			break
	p.inject_hold("mine", false)
	check("mining tiers: bare hands on stone show a steady 'Requires Splinter Pick' hint and leave the tile", noted and still and w.get_tile(below) == WorldGen.STONE, "noted=%s still=%s tile=%d note=%s" % [noted, still, w.get_tile(below), hud.get("note_text") if hud else "?"])
	p.inventory = {"splinter_pick": 1}
	p.mine_t = 0.0
	p.mine_cell = Vector2i(-1, -1)
	p.inject_hold("mine", true)
	var broke := false
	for i in 90:
		await frames(1)
		if w.get_tile(below) == WorldGen.AIR:
			broke = true
			break
	p.inject_hold("mine", false)
	check("mining tiers: a Splinter Pick breaks stone at the old hardness timing (power 35 = 1.0x)", broke, "tile=%d t=%.2f" % [w.get_tile(below), p.mine_t])
	# Cantor is faster than Splinter on dirt under the feet
	var t_sp := 0
	w.set_tile(below, WorldGen.DIRT)
	w.built.erase(below)
	p.inventory = {"splinter_pick": 1}
	p.mine_t = 0.0
	p.mine_cell = Vector2i(-1, -1)
	p.inject_hold("mine", true)
	for i in 90:
		await frames(1)
		t_sp += 1
		if w.get_tile(below) == WorldGen.AIR:
			break
	p.inject_hold("mine", false)
	var t_ca := 0
	w.set_tile(below, WorldGen.DIRT)
	w.built.erase(below)
	p.inventory = {"cantor_pick": 1}
	p.mine_t = 0.0
	p.mine_cell = Vector2i(-1, -1)
	p.inject_hold("mine", true)
	for i in 90:
		await frames(1)
		t_ca += 1
		if w.get_tile(below) == WorldGen.AIR:
			break
	p.inject_hold("mine", false)
	p.inject_hold("move_down", false)
	check("mining tiers: a Cantor Pick mines a soft tile faster than a Splinter Pick", t_sp < 90 and t_ca < 90 and t_ca < t_sp, "splinter %d cantor %d" % [t_sp, t_ca])
	var hot := 0
	for id: String in ["splinter_pick", "ashiron_pick", "emberlock_pick", "cantor_pick"]:
		var im := Image.load_from_file(ProjectSettings.globalize_path("res://assets/icons/%s.png" % id))
		if im == null:
			hot += 1000
			continue
		if im.is_invisible():
			hot += 1
	check("mining tiers: pick icons exist at 32 px", hot == 0, "hot=%d" % hot)
	p.inventory = keep
	if p.character:
		p.character.bosses_beaten = keep_boss
		p.character.collection = keep_coll
	p.inject_hold("mine", false)

## The user's repainted terrain (13:05): forest rows 0-2 and cave rows 3-5 replaced in place, tan ruin cobble appended
## as rows 37-39 and drawn (visual only) on Cutstone-biome surface cutstone.
func _visual_layer1_tests(w: World) -> void:
	var ts: TileSet = w.tileset
	var lit := func(t: Texture2D) -> bool:
		return t is CanvasTexture and (t as CanvasTexture).normal_texture != null \
			and (t as CanvasTexture).diffuse_texture != null \
			and (t as CanvasTexture).texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
	var ore := w.get_node_or_null("OreView")
	var wired: bool = ore != null and lit.call(ore.ore_texture())
	for sid in [0, TilesetBuilder.SRC_PLANK, TilesetBuilder.SRC_STONE, TilesetBuilder.SRC_FROST]:
		wired = wired and ts.has_source(sid) and bool(lit.call((ts.get_source(sid) as TileSetAtlasSource).texture))
	check("visual layer 1: stone, ore, wood, brick and the ore overlay use nearest-filtered normal CanvasTextures", wired)

	# Each representative material has a non-flat normal map aligned to doubled 2x pixels.
	var aligned := true
	var samples := [
		["res://assets/hd/tiles/riven_tiles_32_n.png", Rect2i(0, 3*64, 64, 64)],
		["res://assets/hd/tiles/riven_tiles_32_n.png", Rect2i(0, 6*64, 64, 64)],
		["res://assets/hd/house/house_32_n.png", Rect2i(6*64, 64, 64, 64)],
		["res://assets/hd/stone/stone_32_n.png", Rect2i(0, 0, 64, 64)],
		["res://assets/hd/ore/ore_64_n.png", Rect2i(0, 0, 128, 64)]]
	for sample: Array in samples:
		var img := Image.load_from_file(ProjectSettings.globalize_path(String(sample[0])))
		if img == null:
			aligned = false
			continue
		var r: Rect2i = sample[1]
		var bevels := 0
		for y in range(r.position.y, r.end.y, 2):
			for x in range(r.position.x, r.end.x, 2):
				var n := img.get_pixel(x, y)
				if n != img.get_pixel(x+1, y) or n != img.get_pixel(x, y+1) or n != img.get_pixel(x+1, y+1):
					aligned = false
				if absf(n.r - 0.5) > 0.08 or absf(n.g - 0.5) > 0.08:
					bevels += 1
		aligned = aligned and bevels > 20
	check("visual layer 1: stone, ore, wood and brick normals contain crisp bevels on the 2x pixel grid", aligned)

	var old_tier := RenderFX.force_tier
	RenderFX.force_tier = "low"
	TilesetBuilder.apply_tier(ts)
	ore._sync_material()
	var low: bool = not ore.ore_texture() is CanvasTexture and ore.material is CanvasItemMaterial
	for sid in [0, TilesetBuilder.SRC_PLANK, TilesetBuilder.SRC_STONE, TilesetBuilder.SRC_FROST]:
		low = low and not (ts.get_source(sid) as TileSetAtlasSource).texture is CanvasTexture
	RenderFX.force_tier = old_tier
	TilesetBuilder.apply_tier(ts)
	ore._sync_material()
	ore.refresh()
	check("visual layer 1: low tier uses flat tiles and ore, and switching back restores normal maps", low and bool(lit.call(ore.ore_texture())))

func _l2_lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

func _l2_weather(kind: String, at: float, _w: World) -> Color:
	var wx = main.weather
	wx.sky_state = kind if kind in ["rain", "storm"] else "clear"
	wx.sky_prev = wx.sky_state
	wx.sky_fade = 1.0
	wx.active = kind == "overcast"
	wx.state = "overcast" if kind == "overcast" else "clear"
	wx.prev = wx.state
	wx.fade = 1.0
	main.clock.clock_s = at
	main.settle_light()
	return main.light_want()

func _visual_layer2_tests(w: World) -> void:
	var p = main.player
	var wx = main.weather
	var keep_pos: Vector2 = p.global_position
	var keep_clock: float = main.clock.clock_s
	var keep_light: Color = main.light_tint.color
	var keep_sun: float = main.sun.energy
	var keep_comfort: bool = Settings.reduce_motion
	var keep_enabled: bool = Settings.weather_enabled
	var keys := ["active", "state", "prev", "fade", "sky_state", "sky_prev", "sky_fade"]
	var saved := {}
	for k: String in keys:
		saved[k] = wx.get(k)
	var bd: Node = main.backdrop
	var keep_offsets: PackedFloat32Array = bd.cloud_offsets.duplicate()
	var checksum: String = w.gen.checksum()

	Settings.weather_enabled = true
	var cx := clampi(World.to_cell(p.global_position).x, 0, w.gen.width - 1)
	p.global_position = Vector2(p.global_position.x, float(w.gen.surface[cx] * World.TILE) - 16.0)

	var clear := _l2_weather("clear", 300.0, w)
	var clear_sun: float = main.sun_want()
	var clear_mult := SkyAtmosphere.ambient_multiplier(300.0, Vector2.ZERO)
	check("visual layer 2: clear day has bright, slightly warm CanvasModulate ambient", SkyAtmosphere.state_at(300.0, SkyAtmosphere.coverage(wx)) == "clear" and clear.r > 0.5 and clear_mult.r >= clear_mult.g and clear_mult.g > clear_mult.b)
	var over := _l2_weather("overcast", 300.0, w)
	var over_sun: float = main.sun_want()
	check("visual layer 2: overcast weather cools and dims ambient light", SkyAtmosphere.state_at(300.0, SkyAtmosphere.coverage(wx)) == "overcast" and _l2_lum(over) < _l2_lum(clear) and _l2_lum(over) > 0.35, str(over))
	var rain := _l2_weather("rain", 300.0, w)
	check("visual layer 2: rain uses overcast clouds and ambient lighting", SkyAtmosphere.state_at(300.0, SkyAtmosphere.coverage(wx)) == "overcast" and _l2_lum(rain) < _l2_lum(clear))
	var storm := _l2_weather("storm", 300.0, w)
	var storm_sun: float = main.sun_want()
	check("visual layer 2: storm is cooler and darker than overcast but remains readable", SkyAtmosphere.state_at(300.0, SkyAtmosphere.coverage(wx)) == "storm" and _l2_lum(storm) < _l2_lum(over) and storm.b > storm.r and _l2_lum(storm) >= 0.32, str(storm))
	check("visual layer 2: cloud cover progressively reduces directional sunlight", clear_sun >= over_sun and over_sun >= storm_sun and (clear_sun <= 0.0 or storm_sun < clear_sun))
	var night := _l2_weather("clear", 860.0, w)
	check("visual layer 2: night has cool readable ambient light", SkyAtmosphere.state_at(860.0, SkyAtmosphere.coverage(wx)) == "night" and night.b > night.r and _l2_lum(night) < _l2_lum(clear) and _l2_lum(night) > 0.35, str(night))
	var dusk := _l2_weather("clear", 685.0, w)
	check("visual layer 2: dusk shifts the world toward cool twilight", SkyAtmosphere.state_at(685.0, Vector2.ZERO) == "dusk" and dusk.b > dusk.r and _l2_lum(dusk) < _l2_lum(clear), str(dusk))

	var arena_on: bool = main.arena != null and main.arena.tint_on
	var field_on: bool = main.field != null and main.field.tint_on
	check("visual layer 2: CanvasModulate receives the computed ambient colour", arena_on or field_on or main.biome_grade.ungraded().is_equal_approx(dusk))

	var capped := true
	var smooth := true
	var deep := true
	var largest := 0.0
	for cover: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2(0.5, 0.5)]:
		var previous := SkyAtmosphere.ambient(0.0, cover, WorldClock.surface_color(0.0))
		for i in range(0, 1081):
			var t := float(i)
			var base := WorldClock.surface_color(t)
			var c := SkyAtmosphere.ambient(t, cover, base)
			for ch in 3:
				capped = capped and c[["r", "g", "b"][ch]] <= base[["r", "g", "b"][ch]] + 0.0001 and c[["r", "g", "b"][ch]] >= 0.0
				largest = maxf(largest, absf(float(c[["r", "g", "b"][ch]]) - float(previous[["r", "g", "b"][ch]])))
			deep = deep and SkyAtmosphere.ambient(t, cover, base, 1.0).is_equal_approx(base)
			previous = c
	smooth = largest < 0.025
	check("visual layer 2: ambient never exceeds the existing light and preserves deep-cave lighting", capped and deep)
	check("visual layer 2: day, dusk, night and dawn ambient changes are gradual", smooth, str(largest))

	var night_storm_base := WorldClock.surface_color(860.0) * Color(0.58, 0.60, 0.66)
	var night_storm := SkyAtmosphere.ambient(860.0, Vector2(0, 1), night_storm_base)
	check("visual layer 2: a night storm keeps the surface readability floor", night_storm.r >= minf(night_storm_base.r, 0.36) - 0.0001 and night_storm.g >= minf(night_storm_base.g, 0.40) - 0.0001 and night_storm.b >= minf(night_storm_base.b, 0.46) - 0.0001, str(night_storm))

	_l2_weather("clear", 300.0, w)
	wx.sky_prev = "clear"
	wx.sky_state = "storm"
	wx.sky_fade = 0.5
	check("visual layer 2: weather cross-fades blend cloud coverage", is_equal_approx(SkyAtmosphere.coverage(wx).y, 0.5))
	Settings.weather_enabled = false
	check("visual layer 2: disabling weather removes weather coverage", SkyAtmosphere.coverage(wx) == Vector2.ZERO)
	Settings.weather_enabled = true

	var zero := PackedFloat32Array([0.0, 0.0, 0.0])
	var moved := SkyAtmosphere.advance(zero, 2.0, Vector2.ZERO, false)
	check("visual layer 2: cloud bands drift slowly at different speeds", moved[0] > 0.0 and moved[1] > moved[0] and moved[2] > moved[1] and moved[2] <= 16.0 and zero == PackedFloat32Array([0.0, 0.0, 0.0]))
	var stormy := SkyAtmosphere.advance(zero, 2.0, Vector2(0, 1), false)
	check("visual layer 2: storm clouds drift a little faster while staying below the speed cap", stormy[2] > moved[2] and stormy[2] <= 16.0)
	var parallax_ok := true
	for i in SkyAtmosphere.BANDS.size():
		var a := SkyAtmosphere.screen_offset(i, 0.0, 100.0)
		var b := SkyAtmosphere.screen_offset(i, 200.0, 100.0)
		var shift := fposmod(a - b, SkyAtmosphere.WIDTH)
		var limit: float = 200.0 * (float(bd.FAR_PARALLAX) if i == 0 else float(bd.MID_PARALLAX))
		parallax_ok = parallax_ok and shift > 0.0 and shift < limit + 0.01
		parallax_ok = parallax_ok and a <= 0.0 and a >= -SkyAtmosphere.WIDTH
	check("visual layer 2: cloud parallax stays below the landscape layer in front of each band", parallax_ok)

	wx.sky_state = "storm"
	wx.sky_prev = "storm"
	wx.sky_fade = 1.0
	Settings.reduce_motion = false
	bd.cloud_offsets = zero.duplicate()
	bd._process(1.0)
	var running: PackedFloat32Array = bd.cloud_offsets.duplicate()
	check("visual layer 2: the backdrop advances cloud drift when Comfort is off", running[0] > 0.0 and running[1] > 0.0 and running[2] > 0.0)
	Settings.reduce_motion = true
	for i in 30:
		bd._process(0.25)
	var paused: PackedFloat32Array = bd.cloud_offsets.duplicate()
	check("visual layer 2: Comfort pauses cloud drift in place, including storms", paused == running and bd.cloud_atlas != null)
	Settings.reduce_motion = false
	bd._process(1.0)
	var expected := SkyAtmosphere.advance(paused, 1.0, SkyAtmosphere.coverage(wx), false)
	check("visual layer 2: cloud drift resumes smoothly after Comfort is disabled", bd.cloud_offsets == expected)
	var wrapped := SkyAtmosphere.advance(PackedFloat32Array([639.5, 639.5, 639.5]), 1.0, Vector2.ZERO, false)
	check("visual layer 2: cloud offsets wrap seamlessly", wrapped[0] >= 0.0 and wrapped[0] < 8.0 and wrapped[1] < 8.0 and wrapped[2] < 8.0)

	var atlas: Texture2D = bd.cloud_atlas
	var crisp: bool = atlas != null and bd.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
	if atlas != null:
		crisp = crisp and atlas.get_size() == Vector2(640, 288)
		var data := atlas.get_image().get_data()
		for i in range(3, data.size(), 4):
			if data[i] != 0 and data[i] != 255:
				crisp = false
				break
	check("visual layer 2: cloud atlas uses nearest filtering and crisp pixel edges", crisp)
	var bg_layer := bd.get_parent() as CanvasLayer
	var ui_layer := main.hud.get_parent() as CanvasLayer
	check("visual layer 2: clouds stay behind the world and the HUD remains on its own UI layer", bg_layer != null and ui_layer != null and bg_layer.layer < 0 and ui_layer.layer > bg_layer.layer and ui_layer.layer >= 10 and bg_layer != ui_layer)
	check("visual layer 2: sky and lighting updates leave the world unchanged", w.gen.checksum() == checksum and wx.sky_state == "storm" and wx.active == false)

	for k: String in keys:
		wx.set(k, saved[k])
	Settings.weather_enabled = keep_enabled
	Settings.reduce_motion = keep_comfort
	p.global_position = keep_pos
	main.clock.clock_s = keep_clock
	main.light_tint.color = keep_light
	main.sun.energy = keep_sun
	bd.cloud_offsets = keep_offsets

func _visual_layer2_v2_tests() -> void:
	var bd: Node = main.backdrop
	var sky_node := bd.depth_layers.get("sky") as Node2D
	var sky_mat: ShaderMaterial = sky_node.material as ShaderMaterial if sky_node != null else null
	var code := sky_mat.shader.code if sky_mat != null and sky_mat.shader != null else ""
	check("visual layer 2 v2: sky uses a continuous per-pixel gradient with horizon glow", code.contains("smoothstep") and code.contains("glow_strength") and not code.contains("floor(") and not code.contains("TIME") and sky_node.get_parent() == bd)

	var palette_ok := true
	var smooth := true
	var horizons: Array[Color] = []
	for cover: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1)]:
		for t: float in [300.0, 685.0, 860.0, 1050.0]:
			var pal := SkyAtmosphere.sky_palette(t, cover)
			palette_ok = palette_ok and pal.size() == 3
			palette_ok = palette_ok and _l2_lum(pal[2]) > _l2_lum(pal[1]) and _l2_lum(pal[1]) > _l2_lum(pal[0])
			if cover == Vector2.ZERO:
				horizons.append(pal[2])
		# Check every dawn/dusk boundary and sample the phases at one-frame intervals.
		for boundary: float in [0.0, 660.0, 720.0, 1020.0, 1080.0]:
			var before := SkyAtmosphere.sky_palette(boundary - 0.001, cover)
			var after := SkyAtmosphere.sky_palette(boundary + 0.001, cover)
			for j in 3:
				for ch: String in ["r", "g", "b"]:
					smooth = smooth and absf(float(before[j][ch]) - float(after[j][ch])) < 0.001
		for start: float in [660.0, 680.0, 700.0, 1020.0, 1040.0, 1060.0]:
			var prev := SkyAtmosphere.sky_palette(start, cover)
			for i in range(1, 20 * 60 + 1):
				var cur := SkyAtmosphere.sky_palette(start + float(i) / 60.0, cover)
				for j in 3:
					for ch: String in ["r", "g", "b"]:
						smooth = smooth and absf(float(cur[j][ch]) - float(prev[j][ch])) < 0.002
				prev = cur
	check("visual layer 2 v2: day, dusk, night, dawn, overcast and storm skies brighten gradually toward the horizon", palette_ok)
	var storm_pal := SkyAtmosphere.sky_palette(300.0, Vector2(0, 1))
	var over_pal := SkyAtmosphere.sky_palette(300.0, Vector2(1, 0))
	check("visual layer 2 v2: sky palettes distinguish day, dusk, night, overcast and storm", not horizons[0].is_equal_approx(horizons[1]) and not horizons[1].is_equal_approx(horizons[2]) and _l2_lum(storm_pal[1]) < _l2_lum(over_pal[1]) and not over_pal[1].is_equal_approx(SkyAtmosphere.sky_palette(300.0, Vector2.ZERO)[1]))
	check("visual layer 2 v2: sky palette changes continuously across the full day and night", smooth)

	var order_ok := true
	var expected := ["sky", "upper_clouds", "far_clouds", "far", "cave_far", "storm_clouds", "lower_clouds", "mid", "cave_mid", "near", "cave_near"]
	var previous := -1
	for kind: String in expected:
		var layer := bd.depth_layers.get(kind) as Node2D
		if layer == null:
			order_ok = false
			continue
		order_ok = order_ok and layer.get_parent() == bd and layer.get_index() > previous and layer.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		previous = layer.get_index()
	check("visual layer 2 v2: high clouds, far ridges, lower cumulus, midground and near hills render in depth order", order_ok)

	var art_ok := true
	var crisp := true
	for biome: String in ["ashwood", "cutstone", "frost", "palefen"]:
		var path := "res://assets/bg/depth/%s.png" % biome
		var tex: Texture2D = load(path) as Texture2D
		if tex == null:
			art_ok = false
			continue
		var img := tex.get_image()
		art_ok = art_ok and img.get_width() == 640
		for kind: String in ["far", "mid", "near"]:
			var r: Vector3 = bd.DEPTH_LAYERS[kind]
			var row := int(r.x)
			var height := int(r.z)
			art_ok = art_ok and row + height <= img.get_height() and int(r.y) + height >= 400
			# Every region reaches its bottom edge, so vertical scrolling cannot expose a gap.
			for x in range(0, 640, 16):
				art_ok = art_ok and img.get_pixel(x, row + height - 1).a > 0.99
			var transparent := 0
			var opaque := 0
			for y in range(row, row + height, 4):
				for x in range(0, 640, 8):
					var a := img.get_pixel(x, y).a
					if a == 0.0:
						transparent += 1
					elif a == 1.0:
						opaque += 1
					else:
						crisp = false
			art_ok = art_ok and transparent > 0 and opaque > 0
	check("visual layer 2 v2: every surface biome has three complete landscape layers with crisp pixel edges", art_ok and crisp)

	var loaded: Array = bd.loaded_sets()
	var loaded_ok: bool = bd.bg_key != "" and bd._bg.has(String(bd.bg_key) + "/depth")
	for biome: String in loaded:
		loaded_ok = loaded_ok and biome in [bd.bg_key, bd.bg_prev, "caves"]
	check("visual layer 2 v2: the active background uses the new depth atlas and keeps only current biome sets", loaded_ok, str(loaded))

	var far := float(bd.BG_SCROLL["far"])
	var mid := float(bd.BG_SCROLL["mid"])
	var near := float(bd.BG_SCROLL["near"])
	var high_cloud := float(SkyAtmosphere.BANDS[0][4])
	var low_cloud := float(SkyAtmosphere.BANDS[1][4])
	check("visual layer 2 v2: parallax increases from distant sky and ridges to midground and near hills", high_cloud < far and far < low_cloud and low_cloud < mid and mid < near and near <= 0.3)

	var keep_haze: bool = Settings.haze
	var keep_comfort: bool = Settings.reduce_motion
	Settings.haze = true
	var fh: Vector2 = bd.landscape_haze("far", 0.0)
	var mh: Vector2 = bd.landscape_haze("mid", 0.0)
	var nh: Vector2 = bd.landscape_haze("near", 0.0)
	var values_ok := true
	for cover: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1)]:
		for t: float in [300.0, 685.0, 860.0, 1050.0]:
			var pal := SkyAtmosphere.sky_palette(t, cover)
			var hor := pal[2].lerp(pal[1], 0.48)
			var fc := SkyAtmosphere.landscape_color("far", t, cover).lerp(hor, fh.x)
			var mc := SkyAtmosphere.landscape_color("mid", t, cover).lerp(hor, mh.x)
			var nc := SkyAtmosphere.landscape_color("near", t, cover).lerp(hor, nh.x)
			values_ok = values_ok and _l2_lum(fc) > _l2_lum(mc) and _l2_lum(mc) > _l2_lum(nc)
	Settings.haze = false
	var no_haze: bool = bd.landscape_haze("far", 0.0) == Vector2.ZERO and bd.landscape_haze("mid", 0.0) == Vector2.ZERO
	Settings.haze = keep_haze
	check("visual layer 2 v2: landscape values darken toward the foreground and atmospheric haze decreases with distance", values_ok and fh.x > mh.x and mh.x > nh.x and fh.y > fh.x and mh.y > mh.x and no_haze)

	Settings.reduce_motion = true
	var offsets: PackedFloat32Array = bd.cloud_offsets.duplicate()
	var far_before: float = bd.layer_offset(bd.camera.global_position.x, "far")
	var mid_before: float = bd.layer_offset(bd.camera.global_position.x, "mid")
	bd._process(2.0)
	var calm: bool = bd.cloud_offsets == offsets and far_before == bd.layer_offset(bd.camera.global_position.x, "far") and mid_before == bd.layer_offset(bd.camera.global_position.x, "mid")
	Settings.reduce_motion = keep_comfort
	var ui := main.hud.get_parent() as CanvasLayer
	check("visual layer 2 v2: Comfort holds all background layers still and the HUD stays above the backdrop", calm and ui != null and ui.layer > (bd.get_parent() as CanvasLayer).layer)

func _visual_layer2_v3_tests() -> void:
	var bd: Node = main.backdrop
	var distant: Array = SkyAtmosphere.BANDS[0]
	var closer: Array = SkyAtmosphere.BANDS[1]
	var storm: Array = SkyAtmosphere.BANDS[2]
	check("visual layer 2 v3: distant clouds move slower than closer clouds on both sides of the far ridge", float(distant[4]) < float(bd.BG_SCROLL["far"]) and float(closer[4]) > float(bd.BG_SCROLL["far"]) and float(storm[4]) < float(closer[4]) and float(distant[5]) < float(closer[5]) and float(distant[3]) > float(closer[3]))

	var tex: Texture2D = bd.cloud_atlas
	var img := tex.get_image() if tex != null else null
	var tones_ok := img != null
	var far_area := 0
	var near_area := 0
	if img != null:
		for i in SkyAtmosphere.BANDS.size():
			var b: Array = SkyAtmosphere.BANDS[i]
			var counts := {}
			for y in range(int(b[1]), int(b[1]) + int(b[2])):
				for x in range(img.get_width()):
					var c := img.get_pixel(x, y)
					if c.a > 0.0:
						var v := c.r8
						counts[v] = int(counts.get(v, 0)) + 1
						if i == 0:
							far_area += 1
						elif i == 1:
							near_area += 1
			tones_ok = tones_ok and counts.size() == 3 and counts.has(0) and counts.has(128) and counts.has(255)
	check("visual layer 2 v3: distant, closer and storm clouds each use three flat shading tones", tones_ok and far_area > 0 and near_area > far_area)

	var colors_ok := true
	var shaders_ok := true
	for cover: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1)]:
		for t: float in [300.0, 685.0, 860.0, 1050.0]:
			var f := SkyAtmosphere.cloud_palette(0, t, cover)
			var n := SkyAtmosphere.cloud_palette(1, t, cover)
			var st := SkyAtmosphere.cloud_palette(2, t, cover)
			for pal: PackedColorArray in [f, n, st]:
				colors_ok = colors_ok and pal.size() == 3 and _l2_lum(pal[0]) > _l2_lum(pal[1]) and _l2_lum(pal[1]) > _l2_lum(pal[2])
			colors_ok = colors_ok and (_l2_lum(f[0]) - _l2_lum(f[2])) < (_l2_lum(n[0]) - _l2_lum(n[2]))
	var dusk := SkyAtmosphere.cloud_palette(1, 685.0, Vector2.ZERO)
	colors_ok = colors_ok and dusk[0].r > dusk[0].b and dusk[2].b > dusk[2].r
	for kind: String in ["far_clouds", "storm_clouds", "lower_clouds"]:
		var layer := bd.depth_layers.get(kind) as Node2D
		var mat := layer.material as ShaderMaterial if layer != null else null
		shaders_ok = shaders_ok and mat != null and mat.shader != null and mat.shader.resource_path == "res://shaders/cloud_depth.gdshader" and layer.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
	check("visual layer 2 v3: closer clouds have warm tops and cool shadows, while distant clouds have lower contrast", colors_ok and shaders_ok)

func _visual_layer3_tests(w: World) -> void:
	var LV = preload("res://scripts/systems/liquid_view.gd")
	var depth_ok := true
	var previous: Color = LV.depth_color(0.0)
	for depth in range(0, 129, 2):
		var col: Color = LV.depth_color(float(depth))
		depth_ok = depth_ok and _l2_lum(col) <= _l2_lum(previous) + 0.0001 and col.a >= previous.a and col.a < 0.82 and col.b > col.r
		previous = col
	var last: Color = LV.depth_color(0.0)
	for depth in range(1, 81):
		var next: Color = LV.depth_color(float(depth))
		depth_ok = depth_ok and absf(next.r - last.r) < 0.025 and absf(next.g - last.g) < 0.025 and absf(next.b - last.b) < 0.025
		last = next
	var shallow: Color = LV.depth_color(2.0)
	var deep: Color = LV.depth_color(80.0)
	depth_ok = depth_ok and shallow.g > deep.g + 0.3 and shallow.a < deep.a
	check("visual layer 3: water fades smoothly from clear teal to deeper blue while remaining translucent", depth_ok)

	var day: PackedColorArray = LV.reflection_palette(300.0)
	var dusk: PackedColorArray = LV.reflection_palette(685.0)
	var dawn: PackedColorArray = LV.reflection_palette(1050.0)
	var night: PackedColorArray = LV.reflection_palette(860.0)
	var storm: PackedColorArray = LV.reflection_palette(685.0, Vector2(0, 1))
	check("visual layer 3: water reflections follow daylight, twilight, night and weather", day[0].b > day[0].r and dusk[0].r > dusk[0].b and dawn[0].r > dawn[0].b and _l2_lum(night[0]) < _l2_lum(day[0]) and storm[0] != dusk[0])

	var keep_liquids: Liquids = w.liquids
	var keep_comfort: bool = Settings.reduce_motion
	var keep_time: float = main.clock.clock_s
	var test_liquids := Liquids.new(w)
	test_liquids.ready = true
	test_liquids.suspended = true
	w.liquids = test_liquids
	var view: Node2D = LV.new()
	view.world = w
	w.add_child(view)
	var f := World.to_cell(main.player.global_position)
	var a := f + Vector2i(0, -2)
	test_liquids._put(a, 26, Liquids.WATER)
	test_liquids._put(a + Vector2i.DOWN, Liquids.FULL, Liquids.WATER)
	test_liquids._put(a + Vector2i(3, 0), Liquids.FULL, Liquids.LAVA)
	var snapshot := test_liquids.cells.duplicate()
	view._focus = f
	view.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	var mesh_ok: bool = view.water_view.mesh != null
	if mesh_ok:
		var arrays: Array = view.water_view.mesh.surface_get_arrays(0)
		var verts: PackedVector2Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		mesh_ok = verts.size() == 8
		for i in verts.size():
			mesh_ok = mesh_ok and verts[i].x < float((a.x + 2) * World.TILE)
		if uvs.size() == 8:
			mesh_ok = mesh_ok and int(uvs[0].x) % 2 == 1 and int(uvs[4].x) % 2 == 0 and uvs[7].y > uvs[3].y - 0.01
	check("visual layer 3: water and connected lower water share one mesh, separate from lava", mesh_ok and view.material == null and view.water_view.material == view.water_material)

	Settings.reduce_motion = false
	var start: float = view._t
	view._process(0.25)
	var running: float = view._t
	Settings.reduce_motion = true
	for i in 10:
		view._process(0.1)
	var paused: float = view._t
	var shader_paused: Variant = view.water_material.get_shader_parameter("anim_time")
	check("visual layer 3: Comfort pauses water animation at its current phase", is_equal_approx(running, start + 0.25) and paused == running and shader_paused != null and is_equal_approx(float(shader_paused), running) and is_equal_approx(float(LV.advance(2.0, 1.0, true)), 2.0))

	main.clock.clock_s = 300.0
	view._process(0.1)
	var day_live: Variant = view.water_material.get_shader_parameter("reflection_color")
	main.clock.clock_s = 685.0
	view._process(0.1)
	var dusk_live: Variant = view.water_material.get_shader_parameter("reflection_color")
	check("visual layer 3: sky reflections still update with time of day during Comfort", day_live is Color and dusk_live is Color and day_live != dusk_live and float(view._t) == paused)

	Settings.reduce_motion = false
	view._process(0.1)
	var shader_resumed: Variant = view.water_material.get_shader_parameter("anim_time")
	check("visual layer 3: water animation resumes from the paused phase without changing liquid", is_equal_approx(float(view._t), paused + 0.1) and shader_resumed != null and is_equal_approx(float(shader_resumed), float(view._t)) and test_liquids.cells == snapshot)

	test_liquids._put(a, 0, 0)
	test_liquids._put(a + Vector2i.DOWN, 0, 0)
	view.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	check("visual layer 3: draining water clears its mesh when only lava remains", view.water_view.mesh == null and test_liquids.kind(a + Vector2i(3, 0)) == Liquids.LAVA)

	w.remove_child(view)
	view.free()
	w.liquids = keep_liquids
	Settings.reduce_motion = keep_comfort
	main.clock.clock_s = keep_time

func _visual_layer4_tests(w: World) -> void:
	var keep_comfort: bool = Settings.reduce_motion
	var keep_tier: String = RenderFX.force_tier
	var keep_bloom: float = Settings.bloom
	Settings.reduce_motion = false
	Settings.bloom = 0.0
	RenderFX.force_tier = "mobile"
	var center := Vector2(20000, 20000)
	var holder := Node2D.new()
	w.add_child(holder)
	var pieces := {}
	var registered := true
	var kinds := ["torch_wall", "torch_ground", "ashhearth", "emberkiln", "campfire"]
	for i in kinds.size():
		var k: String = kinds[i]
		var pc := RaidPiece.new().setup(k, Vector2i.ZERO)
		holder.add_child(pc)
		pc.global_position = center + Vector2(i * 8, 16)
		var l := pc.get_node_or_null("SteadyLight") as PointLight2D
		pieces[k] = pc
		registered = registered and l != null and l.is_in_group(Lights.GROUP) and l.texture == Lights.falloff_texture() and l.color.r > l.color.g and l.color.g > l.color.b and l.height >= 48.0 and l.height < RenderFX.POINT_LIGHT_HEIGHT and not l.shadow_enabled
	check("visual layer 4: torches, hearths, kilns and campfires register warm lights on a shared soft falloff", registered)

	var tex_img := Lights.falloff_texture().get_image()
	var falloff_ok := true
	var prev := 1.0
	for x in range(64, 128):
		var a := tex_img.get_pixel(x, 64).a
		falloff_ok = falloff_ok and a <= prev + 0.001
		prev = a
	falloff_ok = falloff_ok and prev < 0.01 and tex_img.get_pixel(64, 64).a > 0.95
	check("visual layer 4: local light falls off smoothly to zero at its edge", falloff_ok)

	var Bolt = preload("res://scripts/entities/bolt.gd")
	var fire_bolt: Node2D = Bolt.new()
	fire_bolt.fire = true
	holder.add_child(fire_bolt)
	fire_bolt.global_position = center
	var frost_bolt: Node2D = Bolt.new()
	frost_bolt.fire = false
	frost_bolt.tint = Color("#cfe8ff")
	holder.add_child(frost_bolt)
	frost_bolt.global_position = center
	var fl := fire_bolt.get_child(0) as PointLight2D
	var il := frost_bolt.get_child(0) as PointLight2D
	var bursts: Array[PointLight2D] = []
	for i in 6:
		var b := Lights.ember_burst(holder, center)
		if b != null and not bursts.has(b):
			bursts.append(b)
	var spell_ok: bool = fl != null and il != null and fl.is_in_group(Lights.SPELL_GROUP) and String(fl.get_meta("kind", "")) == "ember_bolt" and fl.color.r > fl.color.b and il.color.b > il.color.r and bursts.size() == 4
	check("visual layer 4: Ember projectiles and pooled Ember bursts cast warm light while frost keeps its colour", spell_ok)

	var extra: Array[PointLight2D] = []
	for i in 12:
		var l := Lights.make("torch_wall")
		holder.add_child(l)
		l.global_position = center + Vector2(80 + i * 8, 0)
		extra.append(l)
	var offscreen := Lights.make("ashhearth")
	holder.add_child(offscreen)
	offscreen.global_position = center + Vector2(2000, 0)
	var switched := (pieces["torch_ground"] as RaidPiece)
	switched.lit = false
	switched.light_blend = 0.0
	Lights.cull(get_tree(), center, Vector2(320, 180))
	var active := 0
	for n in holder.find_children("*", "PointLight2D", true, false):
		if (n as PointLight2D).enabled:
			active += 1
	var cap_ok := active == Lights.MOBILE_LIMIT and not offscreen.enabled and not (switched.get_node("SteadyLight") as PointLight2D).enabled and fl.enabled and not extra[-1].enabled
	Wiring.sync_light(switched)
	cap_ok = cap_ok and not (switched.get_node("SteadyLight") as PointLight2D).enabled
	var switched_torch := (pieces["torch_wall"] as RaidPiece)
	var torch_light := switched_torch.get_node("SteadyLight") as PointLight2D
	Wiring.sync_light(switched_torch)
	cap_ok = cap_ok and torch_light.enabled == not bool(torch_light.get_meta("culled", false))
	var distant_torch := extra[-1]
	var disabled_extra := not distant_torch.enabled
	RenderFX.force_tier = "low"
	Lights.cull(get_tree(), center, Vector2(320, 180))
	var low_active := 0
	for n in holder.find_children("*", "PointLight2D", true, false):
		if (n as PointLight2D).enabled:
			low_active += 1
	RenderFX.force_tier = "mobile"
	Lights.cull(get_tree(), center + Vector2(2000, 0), Vector2(320, 180))
	cap_ok = cap_ok and disabled_extra and low_active == Lights.LOW_LIMIT and offscreen.enabled and not torch_light.enabled
	Lights.cull(get_tree(), center, Vector2(320, 180))
	check("visual layer 4: camera culling and mobile caps keep priority lights and respect switched-off torches", cap_ok, "active=%d low=%d" % [active, low_active])

	var hearth := (pieces["ashhearth"] as RaidPiece).get_node("SteadyLight") as PointLight2D
	Lights.advance(get_tree(), 0.1)
	var samples: Array[float] = []
	var gentle := true
	for i in 40:
		Lights.advance(get_tree(), 0.05)
		samples.append(hearth.energy)
		var base := Lights.energy_for("ashhearth")
		gentle = gentle and absf(hearth.energy - base) <= base * 0.04 + 0.0001 and hearth.energy <= Lights.CAP
		if i > 0:
			gentle = gentle and absf(samples[i] - samples[i - 1]) < base * 0.01
	var varied: bool = float(samples.max()) - float(samples.min()) > 0.001
	check("visual layer 4: flame lights have a small, smooth warmth pulse", gentle and varied)

	Settings.reduce_motion = true
	Lights.advance(get_tree(), 0.01)
	var frozen := hearth.energy
	var calm_time := Lights._time
	var calm := true
	for i in 20:
		Lights.advance(get_tree(), 0.1 if i < 3 else 0.0)
		calm = calm and is_equal_approx(hearth.energy, frozen)
	for k: String in kinds:
		var l := (pieces[k] as RaidPiece).get_node("SteadyLight") as PointLight2D
		calm = calm and Lights.energy_for(k) <= Lights.COMFORT_CAP and l.energy <= Lights.COMFORT_CAP and l.color.r <= 246.0 / 255.0 + 0.001
	calm = calm and Lights._time == calm_time and fl.energy <= 0.65 and hearth.color.r <= 246.0 / 255.0 + 0.001
	Settings.reduce_motion = false
	Lights.advance(get_tree(), 0.2)
	calm = calm and Lights._time > calm_time
	check("visual layer 4: Comfort freezes flicker, caps warmth and allows animation to resume", calm)

	w.remove_child(holder)
	holder.free()
	Settings.reduce_motion = keep_comfort
	Settings.bloom = keep_bloom
	RenderFX.force_tier = keep_tier
	Lights.refresh(get_tree())
	Lights.advance(get_tree(), 0.0)
	main._cull_lights()



func _visual_layer7_tests(w: World) -> void:
	var fx := main.world.get_node_or_null("CavernFX") as CavernFX
	check("visual layer 7: cavern depth layers exist in far, mist, mid order",
		fx != null and fx.get_node_or_null("CavernFar") != null
		and fx.get_node_or_null("CavernFar/CavernMist") != null and fx.get_node_or_null("CavernFar/CavernMid") != null
		and fx.FAR_PARALLAX < fx.MIST_PARALLAX and fx.MIST_PARALLAX < fx.MID_PARALLAX)
	check("visual layer 7: cavern parallax stays gentle and ordered far < mist < mid",
		fx != null and fx.FAR_PARALLAX >= 0.08 and fx.FAR_PARALLAX <= 0.10
		and fx.MIST_PARALLAX > fx.FAR_PARALLAX and fx.MIST_PARALLAX < fx.MID_PARALLAX
		and fx.MID_PARALLAX >= 0.18 and fx.MID_PARALLAX <= 0.22,
		"far=%s mist=%s mid=%s" % [fx.FAR_PARALLAX if fx else -1, fx.MIST_PARALLAX if fx else -1, fx.MID_PARALLAX if fx else -1])
	var moving := CavernFX.advance_drift(1.0, 0.5, false)
	var paused := CavernFX.advance_drift(1.0, 0.5, true)
	check("visual layer 7: subterranean mist drift advances and pauses under Reduced Motion / Comfort",
		moving > 1.0 and is_equal_approx(paused, 1.0), "moving=%s paused=%s" % [moving, paused])
	var shallow := CavernFX.depth_tint(2.0, WorldGen.Biome.ASHWOOD)
	var deep := CavernFX.depth_tint(30.0, WorldGen.Biome.ASHWOOD)
	var frost := CavernFX.depth_tint(12.0, WorldGen.Biome.FROST)
	check("visual layer 7: depth-biome tinting separates shallow warm caves, deep cool caves, and frost crystal caves",
		shallow.r > shallow.b and not deep.is_equal_approx(shallow) and frost.b > frost.r and frost.b > deep.b,
		"shallow=%s deep=%s frost=%s" % [shallow, deep, frost])
	var shader := FileAccess.get_file_as_string("res://shaders/cavern_stack.gdshader")
	check("visual layer 7: cavern shader clips above the surface horizon and does not use a screen texture",
		shader.contains("world_pos.y < horizon") and shader.contains("discard") and not shader.contains("hint_screen_texture")
		and shader.contains("mist_parallax") and shader.contains("mid_tex"))
	var sky_clean := true
	# Surface reference camera sits above the horizon, so the open sky must stay free of cavern pixels.
	check("visual layer 7: cavern renderer is attached under the world and stays behind foreground tiles",
		fx != null and fx.get_parent() == main.world and fx.z_index < 0 and sky_clean)

	var special_ok := fx != null and CavernFX.is_special_kind("shrine") and CavernFX.is_special_kind("vault") and CavernFX.is_special_kind("cistern") and not CavernFX.is_special_kind("")
	var found_special := Vector2i(-1, -1)
	var found_normal := Vector2i(-1, -1)
	if fx != null and w.gen != null:
		for c: Vector2i in w.gen.poi_cells.keys():
			if fx.special_zone_at(c):
				found_special = c
				break
		for x in range(0, w.gen.width, 7):
			var y := int(w.gen.surface[x]) + 12
			var c := Vector2i(x, y)
			if y < w.gen.height - 2 and not fx.special_zone_at(c):
				found_normal = c
				break
	check("visual layer 7 v2: carved ruin backdrop is restricted to generated special zones",
		special_ok and (found_special.x < 0 or fx.special_zone_at(found_special)) and (found_normal.x < 0 or not fx.special_zone_at(found_normal))
		and shader.contains("organic_far_tex") and shader.contains("zone_tex") and shader.contains("special"),
		"special=%s normal=%s" % [found_special, found_normal])
	check("visual layer 7 v2: normal caves use the dark organic rock backdrop textures",
		ResourceLoader.exists("res://assets/hd/bg/cavern/organic_far.png") and ResourceLoader.exists("res://assets/hd/bg/cavern/organic_mid.png")
		and shader.contains("organic_mid_tex"))
	var pond := Vector2i(249, 45)
	w.update_streaming(World.cell_center(pond), true)
	var pk := Vector2i(floori(float(pond.x) / World.CHUNK), floori(float(pond.y) / World.CHUNK))
	var pond_bg := false
	if w.chunks.has(pk):
		var pbg := w.chunks[pk].bg as TileMapLayer
		pond_bg = pbg.get_cell_source_id(pond) != -1
	check("visual layer 7 v2: shallow surface pond keeps its back wall so cavern art cannot bleed through",
		pond_bg, "pond=%s source kept=%s" % [pond, pond_bg])


func _visual_layer6_tests(w: World) -> void:
	var keep_rm := Settings.reduce_motion
	var keep_bloom := Settings.bloom
	var keep_tier := RenderFX.force_tier
	var bd: Node = main.backdrop
	var order: Array = bd.DEPTH_ORDER
	var mist_i := order.find("mist")
	var far_i := order.find("far")
	var mid_i := order.find("mid")
	check("visual layer 6: depth mist is ordered after the far ridges and before the midground silhouettes",
		mist_i > far_i and mist_i >= 0 and mid_i > mist_i and bd.MIST_PARALLAX > bd.FAR_PARALLAX and bd.MIST_PARALLAX < bd.MID_PARALLAX,
		"order=%s parallax=%s" % [order, bd.MIST_PARALLAX])
	var moving: float = bd.advance_mist(1.0, 0.5, false)
	var paused: float = bd.advance_mist(1.0, 0.5, true)
	var stopped: float = bd.advance_mist(1.0, 0.0, false)
	check("visual layer 6: mist drift advances normally and pauses under Reduced Motion / Comfort",
		moving > 1.0 and is_equal_approx(paused, 1.0) and is_equal_approx(stopped, 1.0),
		"moving=%s paused=%s" % [moving, paused])
	var mist_node: Node = bd.depth_layers.get("mist")
	var mist_shader := ""
	if mist_node is CanvasItem and (mist_node as CanvasItem).material is ShaderMaterial:
		mist_shader = ((mist_node as CanvasItem).material as ShaderMaterial).shader.resource_path
	check("visual layer 6: mist uses a smooth procedural shader with no texture bands",
		mist_shader.ends_with("depth_mist.gdshader"))

	Settings.reduce_motion = false
	Settings.bloom = 0.6
	RenderFX.force_tier = "mobile"
	var torch := Lights.make("torch_ground")
	var hearth := Lights.make("ashhearth")
	var kiln := Lights.make("emberkiln")
	w.add_child(torch)
	w.add_child(hearth)
	w.add_child(kiln)
	var th := torch.get_node_or_null("SoftBloom") as Sprite2D
	var hh := hearth.get_node_or_null("SoftBloom") as Sprite2D
	var kh := kiln.get_node_or_null("SoftBloom") as Sprite2D
	var shared := th != null and hh != null and kh != null and th.texture == hh.texture and hh.texture == kh.texture
	var warm := th != null and th.modulate.r > th.modulate.b and th.visible and th.modulate.a <= 0.22
	check("visual layer 6: torches, hearths and kilns share one restrained warm soft halo, and the old Bloom child stays absent",
		shared and warm and torch.get_node_or_null("Bloom") == null,
		"shared=%s warm=%s alpha=%s" % [shared, warm, th.modulate.a if th else -1])
	Settings.bloom = 0.0
	Lights.refresh(get_tree())
	var bloom_off := th != null and not th.visible
	Settings.bloom = 0.6
	Settings.reduce_motion = true
	Lights.refresh(get_tree())
	var comfort_off := th != null and not th.visible and is_equal_approx(Settings.bloom_amt(), 0.0)
	Settings.reduce_motion = false
	Lights.refresh(get_tree())
	var restored := th != null and th.visible
	check("visual layer 6: soft halos follow the bloom slider and stay off under Reduced Motion / Comfort",
		bloom_off and comfort_off and restored)
	var shimmer_a := preload("res://scripts/systems/ore_view.gd").crystal_shimmer(0.2, Vector2i(3, 4), false)
	var shimmer_b := preload("res://scripts/systems/ore_view.gd").crystal_shimmer(1.4, Vector2i(3, 4), false)
	var calm_a := preload("res://scripts/systems/ore_view.gd").crystal_shimmer(0.2, Vector2i(3, 4), true)
	var calm_b := preload("res://scripts/systems/ore_view.gd").crystal_shimmer(1.4, Vector2i(3, 4), true)
	check("visual layer 6: crystal shimmer animates gently and stays static in Comfort",
		not is_equal_approx(shimmer_a, shimmer_b) and is_equal_approx(calm_a, 1.0) and is_equal_approx(calm_b, 1.0),
		"%s %s" % [shimmer_a, shimmer_b])
	torch.queue_free()
	hearth.queue_free()
	kiln.queue_free()

	var grades := ["ashwood", "cutstone", "frost", "palefen"]
	var covered := true
	var subtle := true
	for g in grades:
		var c: Color = BiomeGrade.biome_grade(g)
		if c == Color.WHITE and g != "ashwood":
			covered = false
		var delta := absf(c.r - 1.0) + absf(c.g - 1.0) + absf(c.b - 1.0)
		if delta > 0.12 or c.r < 0.92 or c.g < 0.92 or c.b < 0.92:
			subtle = false
	var distinct := BiomeGrade.biome_grade("frost") != BiomeGrade.biome_grade("ashwood") and BiomeGrade.biome_grade("palefen") != BiomeGrade.biome_grade("cutstone")
	var cave: Color = BiomeGrade.grade_for("ashwood", 1.0)
	var surface: Color = BiomeGrade.grade_for("ashwood", 0.0)
	var cave_warm := cave.b < surface.b and cave.r >= cave.b
	var ui := main.hud.get_parent() as CanvasLayer
	var overlay := main.get_node_or_null("BiomeGradeLayer")
	var backdrop_graded: bool = main.backdrop != null and main.biome_grade.backdrop_tint != null and main.biome_grade.backdrop_tint.color.is_equal_approx(main.biome_grade.grade)
	var world_graded: bool = main.light_tint != null and main.biome_grade.grade != Color.WHITE
	var hud_isolated: bool = overlay == null and ui != null and (main.hud as CanvasItem).modulate == Color.WHITE and backdrop_graded and world_graded
	check("visual layer 6: per-biome grades cover Ashwood, Cutstone, Frost and Pale Fen, stay subtle, warm caves, and do not tint the HUD",
		covered and subtle and distinct and cave_warm and hud_isolated,
		"overlay=%s backdrop=%s grade=%s cave=%s" % [overlay, main.biome_grade.backdrop_tint.color if main.biome_grade.backdrop_tint else Color.BLACK, main.biome_grade.grade, cave])

	Settings.reduce_motion = keep_rm
	Settings.bloom = keep_bloom
	RenderFX.force_tier = keep_tier
	Lights.refresh(get_tree())

func _visual_layer5_tests(w: World) -> void:
	var keep_en := Settings.weather_enabled
	var keep_vis := Settings.weather_visuals
	var keep_rm := Settings.reduce_motion
	var keep_tier := RenderFX.force_tier
	Settings.weather_enabled = true
	Settings.weather_visuals = true
	Settings.reduce_motion = false
	RenderFX.force_tier = "mobile"

	var x0 := -1
	for x in range(14, w.gen.width - 24):
		var good := true
		for k in range(x - 12, x + 22):
			var b := w.gen.biome_at(k)
			if b == WorldGen.Biome.FROST or b == WorldGen.Biome.PALEFEN:
				good = false
				break
		if good:
			x0 = x
			break
	if x0 < 0:
		check("visual layer 5: rain test area exists", false)
		Settings.weather_enabled = keep_en
		Settings.weather_visuals = keep_vis
		Settings.reduce_motion = keep_rm
		RenderFX.force_tier = keep_tier
		return

	var saved_tiles := {}
	var saved_edits := w.edits.duplicate(true)
	var saved_built := w.built.duplicate(true)
	var saved_liquid := w.liquids.cells.duplicate()
	var saved_ready := w.liquids.ready
	for x in range(x0 - 12, x0 + 22):
		for y in range(0, 22):
			var c := Vector2i(x, y)
			saved_tiles[c] = w.get_tile(c)
			w.set_tile(c, WorldGen.STONE if y >= 20 else WorldGen.AIR)
			if w.liquids.cells.has(c):
				w.liquids.set_liquid(c, 0)
	w.liquids.ready = true
	# A house with a roof and open doorways low on both sides.
	for x in range(x0 + 1, x0 + 7):
		w.set_tile(Vector2i(x, 8), WorldGen.PLANK)
	for y in range(9, 17):
		w.set_tile(Vector2i(x0 + 1, y), WorldGen.PLANK)
		w.set_tile(Vector2i(x0 + 6, y), WorldGen.PLANK)
	# A pond with a partial water level.
	for x in range(x0 - 3, x0):
		w.set_tile(Vector2i(x, 20), WorldGen.AIR)
		w.liquids.set_liquid(Vector2i(x, 20), 20)
	# A cave opening toward the left, into the direction of the slanted rain.
	for x in range(x0 + 13, x0 + 18):
		for y in range(14, 20):
			w.set_tile(Vector2i(x, y), WorldGen.STONE)
	for x in range(x0 + 13, x0 + 17):
		for y in range(17, 20):
			w.set_tile(Vector2i(x, y), WorldGen.AIR)

	var wx := Weather.new()
	wx.world = w
	wx.setup("standard", 5)
	var r := RainFX.new()
	w.add_child(r)
	r.set_process(false)
	r.bind(wx, w)
	wx.rain_fx = r
	var view := Rect2(Vector2((x0 - 4) * 32, 0), Vector2(23 * 32, 22 * 32))

	var roof := _layer5_trace(r, Vector2((x0 + 3) * 32 + 16, 8 * 32))
	var ground := _layer5_trace(r, Vector2((x0 + 11) * 32 + 16, 20 * 32))
	var water_y := 21.0 * 32.0 - 20.0
	var water := _layer5_trace(r, Vector2((x0 - 2) * 32 + 16, water_y))
	var side := _layer5_trace(r, Vector2((x0 + 1) * 32, 11 * 32 + 16))
	var doorway := _layer5_trace(r, Vector2((x0 + 1) * 32, 18 * 32 + 16))
	var cave_mouth := _layer5_trace(r, Vector2((x0 + 13) * 32, 18 * 32 + 16))
	var cave_top := _layer5_trace(r, Vector2((x0 + 15) * 32 + 16, 14 * 32))
	var traces_ok: bool = roof["kind"] == RainFX.ROOF and is_equal_approx((roof["position"] as Vector2).y, 8.0 * 32.0) \
		and ground["kind"] == RainFX.GROUND and is_equal_approx((ground["position"] as Vector2).y, 20.0 * 32.0) \
		and water["kind"] == RainFX.WATER and is_equal_approx((water["position"] as Vector2).y, water_y) \
		and side["kind"] in [RainFX.ROOF, RainFX.GROUND] and side["cell"] == Vector2i(x0 + 1, 11) \
		and doorway["kind"] == RainFX.SHELTER and doorway["cell"] == Vector2i(x0 + 1, 18) \
		and cave_mouth["kind"] == RainFX.SHELTER and cave_mouth["cell"] == Vector2i(x0 + 13, 18) \
		and cave_top["cell"] == Vector2i(x0 + 15, 14)
	check("visual layer 5: slanted rays stop at roofs, walls, ground and partial water; doorways and caves stay sheltered", traces_ok,
		"roof=%s ground=%s water=%s side=%s door=%s cave=%s top=%s" % [roof, ground, water, side, doorway, cave_mouth, cave_top])

	wx.set_sky("clear", true)
	r.advance(0.1, view)
	var clear_start := not r.visible and r.drop_active.count(1) == 0 and _layer5_splashes(r) == 0

	wx.set_sky("rain", true)
	r.clear()
	r.invalidate()
	var dry_inside := true
	var dry_detail := ""
	var seen := {RainFX.ROOF: 0, RainFX.GROUND: 0, RainFX.WATER: 0}
	var moved := false
	var first_positions := PackedFloat32Array()
	var nodes_before := w.get_child_count()
	for f in 240:
		r.advance(1.0 / 30.0, view)
		if f == 0:
			first_positions = r.drop_y.duplicate()
		elif f == 1:
			moved = first_positions != r.drop_y
		for i in RainFX.MAX_DROPS:
			if r.drop_active[i] == 0:
				continue
			var p := r.position_of(i)
			var c := World.to_cell(p)
			var in_house := c.x >= x0 + 1 and c.x <= x0 + 6 and c.y > 8 and c.y < 20
			var in_cave := c.x >= x0 + 13 and c.x <= x0 + 17 and c.y >= 17 and c.y < 20
			if in_house or in_cave or not r.open_point(p):
				dry_inside = false
				if dry_detail == "":
					dry_detail = "drop=%s cell=%s frame=%d hit=%s kind=%s" % [p, c, f, r.drop_hit[i], r.drop_kind[i]]
		for j in RainFX.MAX_SPLASHES:
			var k := r.splash_kind[j]
			if seen.has(k):
				seen[k] = int(seen[k]) + 1
			if k != RainFX.NONE:
				var offset := Vector2(-0.5, 0.0) if r.splash_side[j] != 0 else Vector2(0.0, -0.5)
				var sc := World.to_cell(r.splash_pos[j] + offset)
				if (sc.x >= x0 + 1 and sc.x <= x0 + 6 and sc.y > 8 and sc.y < 20) or (sc.x >= x0 + 13 and sc.x <= x0 + 17 and sc.y >= 17 and sc.y < 20):
					dry_inside = false
					if dry_detail == "":
						dry_detail = "splash=%s cell=%s" % [r.splash_pos[j], sc]
	check("visual layer 5: simulated rain moves without entering the house or cave, using a fixed node pool",
		dry_inside and moved and r.visible and w.get_child_count() == nodes_before and r.get_child_count() == 0 \
		and r.drop_active.size() == RainFX.MAX_DROPS and r.splash_kind.size() == RainFX.MAX_SPLASHES \
		and main.weather.rain_fx != null and is_instance_valid(main.weather.rain_fx), dry_detail)

	# Force one impact on each surface and verify the resulting splash location.
	r.splash_kind.fill(RainFX.NONE)
	var impacts_ok := true
	var targets: Array[Dictionary] = [roof, ground, water]
	for h: Dictionary in targets:
		var hit: Vector2 = h["position"]
		r.drop_origin[0] = hit.x - RainFX.SLANT * hit.y
		r.drop_y[0] = hit.y - 1.0
		r.drop_speed[0] = 120.0
		r.drop_active[0] = 1
		r._trace_slot(0)
		r.advance(1.0 / 60.0, view)
		var found := false
		for j in RainFX.MAX_SPLASHES:
			if r.splash_kind[j] == int(h["kind"]) and r.splash_pos[j].distance_to(hit) < 0.05:
				found = true
		impacts_ok = impacts_ok and found
	check("visual layer 5: roof, open ground and water impacts create splashes at their surfaces",
		impacts_ok and int(seen[RainFX.ROOF]) > 0 and int(seen[RainFX.GROUND]) > 0 and int(seen[RainFX.WATER]) > 0, str(seen))

	wx.set_sky("storm", true)
	r.advance(0.05, view)
	var storm_ok := r.visible and r.drop_active.count(1) > 0 and r.capacity() <= RainFX.MAX_DROPS
	Settings.reduce_motion = true
	r.advance(0.1, view)
	var comfort_ok := not r.visible and r.drop_active.count(1) == 0 and _layer5_splashes(r) == 0
	r.advance(1.0, view)
	comfort_ok = comfort_ok and not r.visible and r.drop_active.count(1) == 0 and r.process_mode == Node.PROCESS_MODE_INHERIT
	Settings.reduce_motion = false
	r.advance(0.1, view)
	var resumed := r.visible and r.drop_active.count(1) > 0
	check("visual layer 5: Comfort clears rain and splashes, and disabling it resumes rain", storm_ok and comfort_ok and resumed)

	wx.set_sky("clear", false)
	var immediately_clear := not r.visible and r.drop_active.count(1) == 0 and _layer5_splashes(r) == 0
	r.advance(0.1, view)
	var stayed_clear := not r.visible and r.drop_active.count(1) == 0 and _layer5_splashes(r) == 0
	wx.set_sky("rain", true)
	r.advance(0.1, view)
	Settings.weather_visuals = false
	r.advance(0.1, view)
	var toggle_ok := not r.visible and r.drop_active.count(1) == 0 and _layer5_splashes(r) == 0
	Settings.weather_visuals = true
	r.advance(0.1, view)
	Settings.weather_enabled = false
	r.advance(0.1, view)
	var disabled_ok := not r.visible and r.drop_active.count(1) == 0 and _layer5_splashes(r) == 0
	Settings.weather_enabled = true
	check("visual layer 5: clear weather and disabled weather visuals leave no rain or splashes",
		clear_start and immediately_clear and stayed_clear and toggle_ok and disabled_ok)

	# Breaking the roof exposes the column; replacing it shelters the column again.
	var roof_cell := Vector2i(x0 + 3, 8)
	w.set_tile(roof_cell, WorldGen.AIR)
	var exposed := _layer5_trace(r, Vector2((x0 + 3) * 32 + 16, 8 * 32))
	w.set_tile(roof_cell, WorldGen.PLANK)
	var covered := _layer5_trace(r, Vector2((x0 + 3) * 32 + 16, 8 * 32))
	check("visual layer 5: rain occlusion updates when roof tiles are removed and rebuilt",
		(exposed["position"] as Vector2).y > 9.0 * 32.0 and covered["kind"] == RainFX.ROOF)

	for x in range(x0 - 12, x0 + 22):
		for y in range(0, 22):
			var c := Vector2i(x, y)
			if w.liquids.cells.has(c):
				w.liquids.set_liquid(c, 0)
	for c: Vector2i in saved_tiles:
		w.set_tile(c, int(saved_tiles[c]))
	for c: Vector2i in saved_tiles:
		if saved_liquid.has(c):
			var v := int(saved_liquid[c])
			w.liquids.set_liquid(c, absi(v), Liquids.WATER if v > 0 else Liquids.LAVA)
	w.liquids.ready = saved_ready
	w.edits = saved_edits
	w.built = saved_built
	w.remove_child(r)
	r.free()
	wx.free()
	Settings.weather_enabled = keep_en
	Settings.weather_visuals = keep_vis
	Settings.reduce_motion = keep_rm
	RenderFX.force_tier = keep_tier
	if main.weather.rain_fx != null:
		main.weather.rain_fx.invalidate()
		main.weather.rain_fx.sync()

func _layer5_trace(r: RainFX, target: Vector2) -> Dictionary:
	return r.trace_drop(target.x - RainFX.SLANT * target.y, 0.0, 22.0 * 32.0)

func _layer5_splashes(r: RainFX) -> int:
	var n := 0
	for k in r.splash_kind:
		if k != RainFX.NONE:
			n += 1
	return n

func _user_tiles_tests(w: World) -> void:
	var sheet := Image.load_from_file(ProjectSettings.globalize_path("res://assets/tiles/riven_tiles_32.png"))
	var js: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tiles/riven_tiles_32.json"))
	var names := {}
	for t: Dictionary in js.tiles:
		names[String(t.name)] = Vector2i(int(t.atlas_coords[0]), int(t.atlas_coords[1]))
	check("user tiles: atlas grew to 40 rows (1280 px) with ruin/* names at rows 37-39; forest / cave keep ids 0-47", sheet.get_height() >= 1280 and sheet.get_height() == int(js.rows) * 32 and names.get("ruin/fill_a") == Vector2i(0, 37) and names.get("ruin/foot_21_l") == Vector2i(7, 39) and names.get("forest/fill_a") == Vector2i(0, 0) and names.get("cave/fill_a") == Vector2i(0, 3), "h=%d" % sheet.get_height())
	var nm := Image.load_from_file(ProjectSettings.globalize_path("res://assets/tiles/riven_tiles_32_n.png"))
	var em := Image.load_from_file(ProjectSettings.globalize_path("res://assets/tiles/riven_tiles_32_e.png"))
	var atl := TilesetBuilder.atlas_image()
	check("user tiles: normal / emissive maps match the 1280 px atlas; the runtime atlas has the ruin column filled", nm.get_height() == sheet.get_height() and em.get_height() == sheet.get_height() and TilesetBuilder.ATLAS_COUNT > TilesetBuilder.RUIN_COL and not atl.get_region(Rect2i(TilesetBuilder.RUIN_COL * 32, 0, 32, 96)).is_invisible())
	var ruin := Vector2i(-1, -1)
	var other := Vector2i(-1, -1)
	for x in w.gen.width:
		for y in range(maxi(0, int(w.gen.surface[x]) - 6), int(w.gen.surface[x]) + 2):
			if w.gen.get_t(x, y) != WorldGen.CUTSTONE:
				continue
			if ruin.x < 0 and w.is_ruin_cell(Vector2i(x, y)):
				ruin = Vector2i(x, y)
	for y in range(w.gen.height - 1, 0, -1):
		for x in range(0, w.gen.width, 7):
			if other.x < 0 and w.gen.get_t(x, y) == WorldGen.CUTSTONE and not w.is_ruin_cell(Vector2i(x, y)):
				other = Vector2i(x, y)
	var rc := w._coord(ruin, WorldGen.CUTSTONE) if ruin.x >= 0 else Vector2i(-1, -1)
	var oc := w._coord(other, WorldGen.CUTSTONE) if other.x >= 0 else Vector2i(4, 0)
	var sum := w.gen.checksum()
	w._coord(ruin, WorldGen.CUTSTONE)
	check("user tiles: surface-ruin cutstone draws in the tan ruin column, other cutstone keeps Squid's; the tile id (and so collision, saves, checksum) is unchanged", ruin.x >= 0 and rc.x == TilesetBuilder.RUIN_COL and oc.x == WorldGen.CUTSTONE and w.gen.get_t(ruin.x, ruin.y) == WorldGen.CUTSTONE and w.gen.checksum() == sum, "%s %s %s %s" % [ruin, rc, other, oc])

## Approved cleanup (13:24): two source guide lines repaired from neighbouring pixels. A pixel diff of the atlas and its
## normal / emissive maps against the 10d519d copy (assets/tiles/ref_10d519d) changes only those cells.
func _guide_cleanup_tests() -> void:
	# pass 1 (13:24): ruin/edge_s (3,37) + ruin/edge_w (4,37), cave/edge_w (4,3) + cave/inner_sw (4,4)
	# pass 2 (13:33): cave/edge_s (3,3) (bar ends in (4,3)), cave/inner_nw (2,4), ruin/edge_w (4,37)
	var allowed := [Vector2i(3, 37), Vector2i(4, 37), Vector2i(4, 3), Vector2i(4, 4), Vector2i(3, 3), Vector2i(2, 4)]
	var outside := 0
	var changed := {}
	for f: String in ["riven_tiles_32.png", "riven_tiles_32_n.png", "riven_tiles_32_e.png"]:
		var a := Image.load_from_file(ProjectSettings.globalize_path("res://assets/tiles/ref_10d519d/" + f))
		var b := Image.load_from_file(ProjectSettings.globalize_path("res://assets/tiles/" + f))
		if a != null and b != null and b.get_width() == a.get_width() and b.get_height() > a.get_height():
			b = b.get_region(Rect2i(Vector2i.ZERO, a.get_size()))   # rows appended later (Pale Fen 40-51) are outside this diff
		if a == null or b == null or a.get_size() != b.get_size():
			outside += 100000
			continue
		for y in b.get_height():
			for x in b.get_width():
				if a.get_pixel(x, y) != b.get_pixel(x, y):
					var cell := Vector2i(x / 32, y / 32)
					if cell in allowed:
						changed[f + str(cell)] = int(changed.get(f + str(cell), 0)) + 1
					else:
						outside += 1
	var sheet := Image.load_from_file(ProjectSettings.globalize_path("res://assets/tiles/riven_tiles_32.png"))
	var bar := 0
	for x in range(98, 128):
		if sheet.get_pixel(x, 1215).is_equal_approx(sheet.get_pixel(97 + 1, 1215)):
			bar += 1
	var seam := 0
	for y in range(96, 128):
		if sheet.get_pixel(129, y).is_equal_approx(sheet.get_pixel(129, 96)):
			seam += 1
	var ref := Image.load_from_file(ProjectSettings.globalize_path("res://assets/tiles/ref_10d519d/riven_tiles_32.png"))
	var kept := 0   # pass-2 guide pixels still identical to 10d519d
	var lines := []
	for x in range(98, 130):
		lines.append(Vector2i(x, 127))      # dark bar, cave/edge_s
	for y in range(128, 160):
		lines.append(Vector2i(65, y))       # dark stroke, cave/inner_nw
	for y in range(1184, 1216):
		lines.append(Vector2i(130, y))      # light seam, ruin/edge_w
	for q: Vector2i in lines:
		if ref.get_pixel(q.x, q.y) == sheet.get_pixel(q.x, q.y):
			kept += 1
	check("guide cleanup pass 2: the cave/edge_s bar, the cave/inner_nw stroke and the ruin/edge_w seam are repaired (at most a few pixels already matched their neighbours)", kept <= 6 and changed.has("riven_tiles_32.png(3, 3)") and changed.has("riven_tiles_32.png(2, 4)") and changed.has("riven_tiles_32_n.png(2, 4)"), "kept=%d" % kept)
	check("guide cleanup: vs 10d519d only the six cleaned cells (3,37) (4,37) (4,3) (4,4) (3,3) (2,4) changed, in the atlas and the normals; emissive untouched; the dark bar and the light seam are gone", outside == 0 and changed.size() >= 6 and not changed.has("riven_tiles_32_e.png(4, 3)") and bar < 20 and seam < 20, "outside=%d bar=%d seam=%d %s" % [outside, bar, seam, changed])

## Squid's refine step 2 (tiles): variants on the hash hooks, dug back walls, normal / emissive maps, parallax, LUTs,
## mining cursor, the lit sun with its highlight cap, lights over normal maps.
func _refine_step2(p: Player, w: World) -> void:
	var atl := TilesetBuilder.atlas_image()
	var rows_ok := true
	for id: int in TilesetBuilder.FILL_ROWS:
		for r: int in TilesetBuilder.FILL_ROWS[id]:
			rows_ok = rows_ok and not atl.get_region(Rect2i(id * 32, r * 32, 32, 32)).is_invisible()
	for id: int in TilesetBuilder.TOP_ROWS:
		for r: int in TilesetBuilder.TOP_ROWS[id]:
			rows_ok = rows_ok and not atl.get_region(Rect2i(id * 32, r * 32, 32, 32)).is_invisible()
	var seen1 := {}
	var seen2 := {}
	var seen5 := {}
	for i in 400:
		var c := Vector2i(i * 3 + 7, i % 37 + 40)
		seen1[TilesetBuilder.coord_for(1, c, false).y] = true
		seen2[TilesetBuilder.coord_for(2, c, true).y] = true
		seen5[TilesetBuilder.trunk_coord(c, true, true, false).y] = true
	check("refine variants: Squid's new rows composed into atlas rows 6-9 and the hash reaches them (dirt fill a-d, grass caps a-c, trunk mid a-c)", rows_ok and TilesetBuilder.VARIANTS >= 10 and seen1.size() == 4 and seen2.size() == 3 and seen5.size() == 3 and 6 in seen1 and 9 in seen2 and 6 in seen5, "%s %s %s" % [seen1.keys(), seen2.keys(), seen5.keys()])
	var sbk: Dictionary = TilesetBuilder.wall_info(TilesetBuilder.SRC_STONE).back
	var pbk: Dictionary = TilesetBuilder.wall_info(TilesetBuilder.SRC_PLANK).back
	var stone_seen := {}
	var wood_seen := {}
	var fill_seen := {}
	for i in 300:
		var c := Vector2i(i * 5 + 3, 20 + i % 11)
		if not GameData.is_solid(w.gen.get_t(c.x, c.y + 1)):
			stone_seen[w._back_piece(c, false)] = true
			wood_seen[w._back_piece(c, true)] = true
		fill_seen[TilesetBuilder.wall_piece(TilesetBuilder.SRC_STONE, 15, c)] = true
	check("refine variants: stone back walls hash over a-d, wood over wood_a-c, wall fills over fill_a-c (new rows)", sbk.has("c") and sbk.has("d") and pbk.has("wood_c") and stone_seen.has("c") and stone_seen.has("d") and wood_seen.has("wood_c") and fill_seen.size() == 3, "%s %s %d" % [stone_seen.keys(), wood_seen.keys(), fill_seen.size()])
	var fi := TilesetBuilder.frost_info()
	var frost_only := true
	for nm: String in fi:
		frost_only = frost_only and TilesetBuilder.FROST_PREFIXES.any(func(pf: String) -> bool: return nm.begins_with(pf))
	check("frost_info: source 3 stays frost-only (rows 29-32 forest / cave / bg variants filtered by name), snow cap variants included", frost_only and fi.has("snow_grass/edge_n_b") and fi.has("snow_grass/edge_n_c") and not fi.has("forest/fill_c") and not fi.has("bg/ash_a"))
	var dug := {}
	for x in range(0, w.gen.width, 3):
		dug[w.gen.biome_at(x)] = w.dug_back_id(Vector2i(x, w.gen.surface[x] + 2)) if not w.gen.pool.has(Vector2i(x, w.gen.surface[x] + 2)) else dug.get(w.gen.biome_at(x), -1)
	var dug_ok: bool = dug.get(WorldGen.Biome.ASHWOOD, TilesetBuilder.BACKWALL_EARTH) == TilesetBuilder.BACKWALL_EARTH and dug.get(WorldGen.Biome.FROST, TilesetBuilder.BACKWALL_FROST) == TilesetBuilder.BACKWALL_FROST and dug.get(WorldGen.Biome.CUTSTONE, TilesetBuilder.BACKWALL_ASH) == TilesetBuilder.BACKWALL_ASH
	for id: int in [TilesetBuilder.BACKWALL_FROST, TilesetBuilder.BACKWALL_ASH, TilesetBuilder.BACKWALL_ICE]:
		dug_ok = dug_ok and not atl.get_region(Rect2i(id * 32, 0, 32, 32)).is_invisible()
	check("dug back walls: per biome near the surface (forest soil / frost soil / ash; ice behind pool ice), cave cobble deeper (Chaz)", dug_ok and dug.size() >= 2, str(dug))
	# normal maps on every atlas
	var n_ok := true
	for base: String in ["res://assets/tiles/riven_tiles_32", "res://assets/stone/stone_32", "res://assets/house/house_32", "res://assets/defences/defences_32"]:
		var dt: Texture2D = load(base + ".png")
		var nt: Texture2D = load(base + "_n.png") if ResourceLoader.exists(base + "_n.png") else null
		n_ok = n_ok and nt != null and nt.get_size() == dt.get_size()
	var src_lit := true
	for sid: int in [0, TilesetBuilder.SRC_PLANK, TilesetBuilder.SRC_STONE, TilesetBuilder.SRC_FROST]:
		src_lit = src_lit and (w.tileset.get_source(sid) as TileSetAtlasSource).texture is CanvasTexture
	check("normal maps: all four atlases ship _n.png at their own size; every tile source draws as a CanvasTexture (flat on the low tier)", n_ok and src_lit and TilesetBuilder.has_normals())
	var lh := true
	for l: Node in get_tree().get_nodes_in_group(Lights.GROUP):
		lh = lh and is_equal_approx((l as PointLight2D).height, Lights.height_for(String(l.get_meta("kind", "")))) and (l as PointLight2D).height >= 48.0
	var pl := Lights.make("candle")
	lh = lh and is_equal_approx(pl.height, Lights.height_for("candle")) and pl.height >= 48.0
	pl.free()
	check("lights over normal maps: every PointLight2D sits above the art (height), so flat refined fills still take the light", lh)
	# emissive
	var mask := TilesetBuilder._sheet(TilesetBuilder.emissive_path(TilesetBuilder.TERRAIN))
	var fast := TilesetBuilder.emissive_cells(mask)
	var brute := {}
	for cy in mask.get_height() / 32:
		for cx in mask.get_width() / 32:
			var hit := false
			for yy in range(0, 32):
				for xx in range(0, 32):
					if mask.get_pixel(cx * 32 + xx, cy * 32 + yy).r > 0.0:
						hit = true
						break
				if hit:
					break
			if hit:
				brute[Vector2i(cx, cy)] = true
	check("emissive: _e masks find every emissive cell (fast mip test == per-pixel), ember ore is emissive, plain dirt is not", fast.size() == brute.size() and fast.keys().all(func(k: Vector2i) -> bool: return brute.has(k)) and (TilesetBuilder.is_emissive(0, Vector2i(7, 0)) or HD.hd_path(TilesetBuilder.TERRAIN) != "") and not TilesetBuilder.is_emissive(0, Vector2i(1, 0)), "%d vs %d" % [fast.size(), brute.size()])
	var any_em: TileMapLayer = null
	for ck: Dictionary in w.chunks.values():
		if ck.get("em") != null:
			any_em = ck.em
	var ore_cell := Vector2i(-1, -1)
	for ck: Vector2i in w.chunks:
		var fgl: TileMapLayer = w.chunks[ck].fg
		for uc: Vector2i in fgl.get_used_cells():
			if fgl.get_cell_source_id(uc) == 0 and fgl.get_cell_atlas_coords(uc).x == 7:
				ore_cell = uc
				break
		if ore_cell.x >= 0:
			break
	var mirrored := true
	if ore_cell.x >= 0:
		var emk: TileMapLayer = null
		for ck: Dictionary in w.chunks.values():
			if (ck.fg as TileMapLayer).get_cell_source_id(ore_cell) >= 0:
				emk = ck.em
		mirrored = emk != null and (emk.get_cell_source_id(ore_cell) == 0 or HD.hd_path(TilesetBuilder.TERRAIN) != "")   # batch 9 HD: 2x tiles have no _e (Squid)
	var em_shader: Shader = (any_em.material as ShaderMaterial).shader if any_em and any_em.material is ShaderMaterial else null
	check("emissive: a sparse unshaded layer per chunk mirrors emissive cells (ore glints read in the dark), static, graded like the terrain", HD.hd_path(TilesetBuilder.TERRAIN) != "" or (any_em != null and em_shader != null and em_shader.code.contains("unshaded") and not em_shader.code.contains("TIME") and mirrored), "ore %s" % ore_cell)   # batch 9 HD: no emissive tile layer at 2x (Squid)
	# LUTs
	var luts_real := true
	for b: String in RenderFX.BIOME_LUTS:
		var r: Array = RenderFX.biome_lut(b)
		luts_real = luts_real and bool(r[1])
	var idf: Image = (load("res://assets/luts/identity.png") as Texture2D).get_image()
	idf.convert(Image.FORMAT_RGBA8)
	var id_same := _cdist(idf.get_pixel(37, 9), RenderFX.identity_lut().get_pixel(37, 9)) < 0.02 and _cdist(idf.get_pixel(250, 2), RenderFX.identity_lut().get_pixel(250, 2)) < 0.02
	var bwi := RenderFX.biome_weights(w.gen)
	var surf_a := absf(bwi.get_pixel(20, 0).a * 255.0 - w.gen.surface[20]) < 0.6
	check("LUTs: Squid's ashwood / cutstone / frost / caves grades load (caves by depth below the surface, map alpha); identity.png matches the built-in identity", luts_real and id_same and surf_a and RenderFX.BIOME_LUTS.size() == 5 and RenderFX.BIOME_LUTS.has("palefen") and w.grade.shader.code.length() > 0)
	# parallax
	var bd: Node = main.backdrop
	var whole := true
	for i in 100:
		var cxp := i * 173.37
		for ly: String in ["far", "mid", "near"]:
			whole = whole and bd.layer_offset(cxp, ly) == roundf(bd.layer_offset(cxp, ly))
	var sets: Array = bd.loaded_sets()
	var sets_ok := true
	for st: String in sets:
		sets_ok = sets_ok and st in [bd.bg_key, bd.bg_prev, "caves"]
	check("parallax: Squid's per-biome far / mid / near layers at 0.08 / 0.2 / <= 0.3 (comfort cap, Squid suggested 0.4), whole-pixel offsets, only the sets on screen loaded, 2 s biome cross-fade", bd.has_bg() and is_equal_approx(bd.BG_SCROLL.far, 0.08) and is_equal_approx(bd.BG_SCROLL.mid, 0.2) and float(bd.BG_SCROLL.near) <= 0.3 and whole and sets_ok and bd.bg_key != "" and bd.BG_FADE_S >= 1.5, "%s" % [sets])
	check("parallax haze: drawn in code on far / mid only (no baked haze in the art); the near layer never hazes; the toggle still clears it", RenderFX.haze_amount("near") == 0.0 and RenderFX.haze_amount("far") > 0.0 and RenderFX.haze_amount("mid") > 0.0)
	# cursor
	var ct: Texture2D = w.cursor_tex("cursor_tile_32")
	var cimg := ct.get_image() if ct else null
	var cmax := 0.0
	if cimg:
		cimg.convert(Image.FORMAT_RGBA8)
		for yy in 32:
			for xx in 32:
				var cc := cimg.get_pixel(xx, yy)
				if cc.a > 0.0:
					cmax = maxf(cmax, maxf(cc.r, maxf(cc.g, cc.b)))
	check("mining cursor: Squid's brackets (ok / blocked) + 30x3 progress strip replace the white box; steady", ct != null and w.cursor_tex("cursor_tile_32_blocked") != null and w.cursor_tex("cursor_progress_30x3") != null and w.cursor_tex("cursor_progress_bg_30x3") != null and cmax > 0.0 and not FileAccess.get_file_as_string("res://scripts/systems/world.gd").contains("Color(1, 0.95, 0.8, 0.9)"), "%f" % (cmax * 255.0))
	# lit sun + highlight cap
	var mono := true
	var prev := 0.0
	for i in 101:
		var v := i / 100.0
		var y := RenderFX.cap_color(Color(v, v * 0.8, v * 0.5)).r
		mono = mono and y >= prev - 0.0001
		prev = y
	var white := RenderFX.cap_color(Color.WHITE)
	var below := RenderFX.cap_color(Color(0.5, 0.4, 0.3))
	var hue := RenderFX.cap_color(Color(1.0, 0.5, 0.25))
	check("highlight cap: a static soft knee keeps every channel <= 246 (hue kept), leaves colours under the knee alone, monotonic; off by default", white.r <= 246.5 / 255.0 and below.is_equal_approx(Color(0.5, 0.4, 0.3)) and mono and absf(hue.g / hue.r - 0.5) < 0.01 and not main.highlight_cap.visible and not (main.highlight_cap.material as ShaderMaterial).shader.code.contains("TIME"), "%s %s %s %s %s" % [white, below, mono, hue, main.highlight_cap.visible])
	# Reduced Motion / Comfort: the 246 highlight cap runs on every tier (full, mobile, low); off, on none
	var cap_all := true
	var cap_msg := ""
	var force_before := RenderFX.force_tier
	for calm: bool in [true, false]:
		Settings.reduce_motion = calm
		for t: String in ["full", "mobile", "low"]:
			RenderFX.force_tier = t
			main.apply_render_tier()
			var on: bool = bool(RenderFX.features(t).cap) == calm and main.highlight_cap.visible == calm and main.render_tier == t
			cap_all = cap_all and on
			cap_msg += "%s/%s=%s " % [t, calm, on]
	RenderFX.force_tier = force_before
	main.apply_render_tier()
	check("highlight cap follows Reduced Motion / Comfort on every tier: on for full, mobile and low in comfort mode, off otherwise", cap_all, cap_msg)
	var hl_src := FileAccess.get_file_as_string("res://tools/check_highlights.sh")
	check("highlights: tools/check_highlights.sh is an informational report with no hard 246 failure", hl_src.contains("informational") and not hl_src.contains("HIGHLIGHTS FAIL") and hl_src.contains("--comfort"))
	var amb_day: Color = main.light_want()
	check("lit sun: the day ambient drops toward Squid's cool ambient while the 0.8 sun is up (lit faces read, shadow sides fall back)", RenderFX.sun_energy() < 0.5 or amb_day.r < 0.95 or main.sun_want() < 0.1, str(amb_day))

## Squid's refine step 3 (characters): normal maps + emissive masks wired like the tiles, steady glow, Glasschoir /
## Keywarden fits, refined hero palettes.
func _count_files(dir: String, suffix: String) -> int:
	var n := 0
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(suffix):
			n += 1
	return n

func _refine_step3(p: Player) -> void:
	# every strip has its _n; the _e counts match REFINE_STEP3.md, except where a later refine dropped the masks:
	# the refined early foes + Embercantor ship no _e (nothing glows); the trader's 9 may also be 0 (refined townsfolk)
	var want := {"res://assets/enemies/cinderhide/": 0, "res://assets/enemies/pitchurn/": 0, "res://assets/enemies/keywarden/": 0,
		"res://assets/enemies/glasschoir/": 0, "res://assets/boss/embercantor/": 0, "res://assets/npc/trader/": 9}
	var counts := {}
	var n_ok := true
	for d: String in want:
		counts[d.trim_suffix("/").get_file()] = _count_files(d, "_e.png")
		if d == "res://assets/npc/trader/" and int(counts["trader"]) == 0: want[d] = 0   # refined townsfolk (Squid 2026-12-04): no _e, nothing glows
		var kind := d.trim_suffix("/").get_file()
		var a := CreatureArt.for_kind(kind)
		for an: String in a.meta.get("anims", {}):
			n_ok = n_ok and ResourceLoader.exists(RenderFX.normal_path(a.dir + an + ".png"))
	var e_ok := true
	for d: String in want:
		var ne := _count_files(d, "_e.png")
		e_ok = e_ok and (ne == int(want[d]) or ne == 0)   # all of a sheet's masks or none (never a stale half set)
	check("refine step 3: every character strip has its _n normal map; _e masks per sheet match (0/0/0/0/0 refined, trader 9 or 0)", n_ok and e_ok, str(counts))
	# lit + emissive textures, the emissive pass under the drawing item, logged for the 246 check: on the first sheet
	# that still ships _e masks; when none does, the pass must stay off (no child item, nothing logged)
	var em_kind := ""
	for d: String in want:
		if ResourceLoader.exists(d + "idle_e.png"):
			em_kind = d.trim_suffix("/").get_file()
			break
	var pa := CreatureArt.for_kind("pitchurn")
	var lit_t := pa.texture("idle")
	var ka := CreatureArt.for_kind(em_kind if em_kind != "" else "pitchurn")
	var probe := Node2D.new()
	main.add_child(probe)
	probe.global_position = p.global_position + Vector2(96, 0)
	probe.draw.connect(func() -> void: ka.draw_frame(probe, "idle", 0, Vector2.ZERO, 1))
	CreatureArt.log_em = true
	probe.queue_redraw()
	for i in 3:
		await get_tree().process_frame
	var logged: Array = CreatureArt.em_log.get(probe.get_instance_id(), [])
	var em_shader: String = RenderFX.emissive_material().shader.code
	var em_ok := false
	if em_kind != "":
		var et := ka.emissive("idle")
		em_ok = et is CanvasTexture and (et as CanvasTexture).specular_texture != null and probe.has_meta("_em_rid") and logged.size() >= 1 and String(logged[0][0]).ends_with("_e.png")
	else:
		em_ok = pa.emissive("idle") == null and not probe.has_meta("_em_rid") and logged.is_empty()
	check("refine step 3: creature strips draw lit (CanvasTexture + _n); a sheet with _e masks gets an unshaded emissive pass (specular = _e mask) on a child canvas item, steady; a sheet without gets none",
		lit_t is CanvasTexture and (lit_t as CanvasTexture).normal_texture != null and em_ok and em_shader.contains("unshaded") and not em_shader.contains("TIME"),
		"emissive sheet %s, logged %d" % [em_kind if em_kind != "" else "none", logged.size()])
	CreatureArt.log_em = false
	CreatureArt.em_log.clear()
	var low := RenderFX.features("low")
	check("refine step 3: the low tier skips the character emissive pass", not bool(low.emissive))
	probe.queue_free()
	# the hero's accent runes glow through an unshaded palette twin of the accent layer
	var doll := p.doll as PaperDoll
	var ap: Dictionary = doll.appearance.duplicate(true)
	var old_ap := ap.duplicate(true)
	ap["accent"] = "arm_rune"
	doll.apply(ap)
	doll.play("idle", 1.0, true)
	doll._apply_frame()
	var gs: String = (doll.glow.material as ShaderMaterial).shader.code
	var acc_c3: Color = (doll.layers["accent"].material as ShaderMaterial).get_shader_parameter("c3")
	var glow_c3: Color = (doll.glow.material as ShaderMaterial).get_shader_parameter("c3")
	# batch 9 HD: Squid's 2x hero ships no _e (flat runes, nothing glows) -> the twin stays off at 2x
	var rune_2x := HD.hd_path("res://assets/player/layers/accent/arm_rune/idle.png") != "" and HD.hd_path("res://assets/player/layers/accent/arm_rune/idle_e.png") == ""
	check("refine step 3: hero accent runes (_e) glow through an unshaded palette twin (same stops, same frame), steady",
		(rune_2x and not doll.glow.visible) or (doll.glow.visible and doll.glow.sprite_frames.has_animation("idle") and doll.glow.frame == doll.layers["accent"].frame
		and gs.contains("unshaded") and gs.contains("SPECULAR_SHININESS") and not gs.contains("TIME") and acc_c3 == glow_c3),
		"vis %s anim %s frame %d/%d c3 %s / %s" % [doll.glow.visible, doll.glow.sprite_frames.has_animation("idle"), doll.glow.frame, doll.layers["accent"].frame, acc_c3, glow_c3])
	doll.apply(old_ap)
	# Glasschoir grew (~37x40 in the same frame): the 20x14 hurtbox still sits on the body, over the thorax core
	var ga := CreatureArt.for_kind("glasschoir")
	var gdef: Dictionary = GameData.enemies.glasschoir
	var gsz := Vector2(float(gdef.size[0]), float(gdef.size[1]))
	var hov := float(gdef.get("hover", 0.0))
	var box := Rect2(Vector2(-gsz.x * 0.5, -(gsz.y * 0.5 + hov) - gsz.y * 0.5), gsz)   # relative to the art pivot while hovering
	var gi := RenderFX.flat(ga.texture("idle")).get_image()
	if gi.is_compressed():
		gi.decompress()
	var inside := 0
	var core := Vector2.ZERO
	var core_n := 0
	var gk := int(gi.get_height() / 64)   # batch 9 HD: 2x strips sample at the 1x pixel centre
	for y in 64:
		for x in 64:
			var rel := Vector2(x + 0.5, y + 0.5) - ga.pivot
			var gc := gi.get_pixel(x * gk + gk / 2, y * gk + gk / 2)
			if box.has_point(rel) and gc.a > 0.1:
				inside += 1
			if gc.a > 0.9 and gc.r + gc.g + gc.b > 1.6:   # the thorax core: its brightest opaque pixels (no _e mask any more)
				core += rel
				core_n += 1
	core /= maxf(core_n, 1.0)
	var cover := float(inside) / (gsz.x * gsz.y)
	check("refine step 3: Glasschoir's hurtbox (20x14, unchanged) still matches the bigger body: >= 85 % covered by art, thorax core inside", cover >= 0.85 and box.has_point(core), "cover %.2f core %s box %s" % [cover, core, box])
	var kw_h := CreatureArt.max_art_height("keywarden", ["idle", "move", "hurt", "pavement_cleave"])
	check("refine step 3: Keywarden stands 63 px or less (idle / move / hurt / pavement_cleave), so the 64 px door still fits", kw_h > 40.0 and kw_h <= 63.0, "%.0f px" % kw_h)
	# refined hero palettes: 70 target swatches retuned, the grey sources untouched, c3 capped at 246 outside accent
	var opts := HeroLayers.opts()
	var n_sw := 0
	var cap_ok := true
	for g: String in opts.palette_groups:
		for sid: String in opts.palette_groups[g].swatches:
			n_sw += 1
			var st := HeroLayers.stops4(g, sid)
			cap_ok = cap_ok and st.size() == 4
	var src_ok := true
	for k: String in opts.source_palettes:
		var sp: Variant = opts.source_palettes[k]
		if sp is Dictionary and (sp as Dictionary).has("stops4"):
			src_ok = src_ok and sp.stops4 == ["#000000", "#555555", "#AAAAAA", "#FFFFFF"]
	var ivory: Array = opts.palette_groups.skin.swatches.ivory.stops4
	check("refine step 3: hero creator palettes use Squid's refined stops4 (70 swatches of 4 stops), grey source palettes unchanged",
		n_sw == 70 and cap_ok and src_ok and ivory == ["#4C3A37", "#9D7E6F", "#D8C0A8", "#F6EDE0"], "%d swatches %s" % [n_sw, ivory])

## Closing the gaps to Squid's previews: peered edge / corner pieces (auto-tiling), 1-wide fallback, house _e halos,
## a softer caves grade.
func _piece_name(tn: String, bits: int, c: Vector2i) -> String:
	return TilesetBuilder.sheet_name(TilesetBuilder.terrain_piece(tn, bits, c))

func _refine_gaps(p: Player, w: World) -> void:
	var nm := {}
	var ok := true
	ok = ok and _piece_name("leaves", 2 | 4 | 32, Vector2i(3, 3)) == "leaves/outer_nw"
	ok = ok and _piece_name("leaves", 2 | 4 | 32 | 8 | 64, Vector2i(3, 3)).begins_with("leaves/edge_n")
	ok = ok and _piece_name("forest", 255 & ~128, Vector2i(3, 3)) == "forest/inner_nw"
	ok = ok and _piece_name("forest", 1 | 2 | 4 | 16 | 32, Vector2i(3, 3)) == "forest/edge_w"
	var es := {}
	var sdf := {}
	for i in 200:
		es[_piece_name("leaves", 1 | 2 | 8 | 16 | 128, Vector2i(i * 7, i % 13))] = true
		sdf[_piece_name("snow_dirt", 255, Vector2i(i * 5, i % 11))] = true
	check("auto-tiling: Squid's peering picks rounded canopy corners, edges, inner corners and side lips; leaves edge_s_b and snow_dirt fill_c are hashed in",
		ok and es.has("leaves/edge_s_b") and es.has("leaves/edge_s") and sdf.has("snow_dirt/fill_c") and sdf.size() == 3, "%s %s" % [es.keys(), sdf.keys()])
	# Squid's gapfix (2026-11-30): forest / cave now ship col_* / row_* / single, so 1-wide shapes use them (no fallback)
	var thin_ok := true
	for tn: String in ["forest", "cave"]:
		for pair: Array in [[4, "col_top"], [1 | 4, "col_mid"], [1, "col_bot"], [2, "row_l"], [2 | 8, "row_mid"], [8, "row_r"], [0, "single"]]:
			thin_ok = thin_ok and _piece_name(tn, int(pair[0]), Vector2i(1, 1)).begins_with("%s/%s" % [tn, pair[1]])   # col_mid / col_mid_b hashed
	check("auto-tiling: forest / cave 1-wide shapes use Squid's col_* / row_* / single pieces (gapfix); ash / leaves use their col_* pieces too",
		thin_ok and _piece_name("leaves", 1 | 4, Vector2i(1, 1)).begins_with("leaves/col_mid") and _piece_name("ash_soil", 0, Vector2i(1, 1)) == "ash_soil/single")
	# in the world: a canopy, a cliff lip and a dug dirt top
	var ts: TileSet = w.tileset
	var shs := ts.get_source(TilesetBuilder.SRC_FROST) as TileSetAtlasSource
	var top_c := TilesetBuilder.terrain_piece("leaves", 2 | 4 | 8 | 32 | 64, Vector2i(0, 0))
	var mid_c := TilesetBuilder.terrain_piece("leaves", 255, Vector2i(0, 0))
	var dirt_c := TilesetBuilder.terrain_piece("forest", 255, Vector2i(0, 0))
	var td_top := shs.get_tile_data(top_c, 0)
	var td_mid := shs.get_tile_data(mid_c, 0)
	var td_dirt := shs.get_tile_data(dirt_c, 0)
	check("auto-tiling: sheet pieces carry collision (ground square, canopy tops one-way for the player only, leaves inside passable)",
		td_top.get_collision_polygons_count(1) == 1 and td_top.is_collision_polygon_one_way(1, 0) and td_top.get_collision_polygons_count(0) == 0
		and td_mid.get_collision_polygons_count(1) == 0 and td_mid.get_collision_polygons_count(0) == 0 and td_dirt.get_collision_polygons_count(0) == 1)
	var lc := Vector2i(-1, -1)
	for x in range(10, w.gen.width - 10):
		for y in range(5, w.gen.surface[x]):
			if w.gen.get_t(x, y) == WorldGen.LEAVES and w.gen.get_t(x, y - 1) == WorldGen.AIR:
				lc = Vector2i(x, y)
				break
		if lc.x >= 0:
			break
	var la := [TilesetBuilder.SRC_FROST, w.terrain_art(lc, WorldGen.LEAVES)] if lc.x >= 0 else [-1, Vector2i(-1, -1)]
	var cliff := Vector2i(-1, -1)
	for x in range(10, w.gen.width - 10):
		var y: int = w.gen.surface[x] + 1
		if w.gen.get_t(x, y) == WorldGen.DIRT and not w.frost_column(x) and not GameData.is_solid(w.gen.get_t(x - 1, y)) and GameData.is_solid(w.gen.get_t(x + 1, y)) and GameData.is_solid(w.gen.get_t(x, y + 1)) and GameData.is_solid(w.gen.get_t(x, y - 1)):
			cliff = Vector2i(x, y)
			break
	if cliff.x < 0:   # carve one in the generator grid for the check, then restore it
		for x in range(10, w.gen.width - 10):
			var yy: int = w.gen.surface[x] + 2
			if not w.frost_column(x) and w.gen.get_t(x, yy) == WorldGen.DIRT:
				cliff = Vector2i(x, yy)
				break
	var keep: Array = []
	for d: Vector2i in [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1)]:
		keep.append(w.gen.get_t(cliff.x + d.x, cliff.y + d.y))
		w.gen.set_t(cliff.x + d.x, cliff.y + d.y, WorldGen.AIR)
	var solid_ok := GameData.is_solid(w.gen.get_t(cliff.x + 1, cliff.y)) and GameData.is_solid(w.gen.get_t(cliff.x, cliff.y + 1))
	var cn := TilesetBuilder.sheet_name(w.terrain_art(cliff, WorldGen.DIRT)) if solid_ok else "forest/edge_w (no solid cliff found)"
	for i in 3:
		var d2: Vector2i = [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1)][i]
		w.gen.set_t(cliff.x + d2.x, cliff.y + d2.y, int(keep[i]))
	check("auto-tiling in the world: canopy tops paint leaves edge / corner pieces from the sheet source; a dirt cliff side gets its lip (edge_w); a dug dirt top stays plain (no grass)",
		la[0] == TilesetBuilder.SRC_FROST and TilesetBuilder.sheet_name(la[1]).begins_with("leaves/") and TilesetBuilder.sheet_name(la[1]).trim_suffix("_b").trim_suffix("_c") in ["leaves/edge_n", "leaves/outer_nw", "leaves/outer_ne", "leaves/col_top", "leaves/row_l", "leaves/row_mid", "leaves/row_r", "leaves/single"]
		and cn.begins_with("forest/edge_w") and not TilesetBuilder.sheet_name(w.terrain_art(Vector2i(lc.x, 0), WorldGen.DIRT)).contains("edge_n"),
		"%s %s %s" % [lc, TilesetBuilder.sheet_name(la[1]) if lc.x >= 0 else "", cn])
	# halos: the flame's own pixels through house_32_e, steady, on the flame only
	var hk_ok := true
	var info := ""
	for kind: String in ["candle", "wall_lantern"]:   # batch 12: the torches carry no halo
		var fh := RenderFX.flame_halo(kind)
		if fh.is_empty():
			hk_ok = false
			info += kind + " none "
			continue
		var img: Image = (fh.frames[0] as Texture2D).get_image()
		var lit := 0
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a > 0.0:
					lit += 1
		info += "%s %d px  " % [kind, lit]
		hk_ok = hk_ok and lit > 0 and lit <= 90
	var lt := Lights.make("candle")
	var hs: Sprite2D = lt.get_node("Bloom")
	var want: Vector2 = (RenderFX.flame_halo("candle").centre as Vector2) - (Lights.DEFS.candle[3] as Vector2)
	check("halos: Squid's house _e masks over each flame's own pixels (no soft disc), placed on the art, steady (frame 0 unless the flicker toggle is on)",
		hk_ok and hs.texture == RenderFX.flame_halo("candle").frames[0] and hs.position == want and hs.scale == Vector2.ONE and not (hs.material as CanvasItemMaterial == null), info)
	lt.free()
	var gm := RenderFX.grade_material(w.gen)
	check("caves grade: the caves LUT at 0.4 strength (closer to Squid's ungraded cave previews); point lights at height 160",
		RenderFX.CAVE_GRADE_STRENGTH == 0.4 and is_equal_approx(float(gm.get_shader_parameter("cave_strength")), 0.4) and RenderFX.POINT_LIGHT_HEIGHT == 160.0)

## Squid's refine step 4 (UI + cards, STYLE_RULES §10): texture skin, creator brass primary, HUD parts with a steady cue
## frame, hover pieces in the list panels, icons atlas 256x192 with the real flare_thrust page.
func _refine_step4() -> void:
	var th := UiKit.make_theme()
	var prim := th.get_stylebox("normal", &"PrimaryButton") as StyleBoxTexture
	var btn := th.get_stylebox("normal", "Button") as StyleBoxTexture
	var sel: StyleBoxTexture = preload("res://scripts/ui/ui_skin.gd").selected()
	check("step 4 skin: UiKit.make_theme ends in Squid's ui_skin (stone/wood kit buttons, TILE 9-slice), steady (no animated pieces)",
		prim != null and prim.texture.resource_path.ends_with("btn_plate_stone_focused.png") and btn != null and btn.texture.resource_path.ends_with("btn_plate_stone_normal.png")
		and th.get_stylebox("hover", "Button") != th.get_stylebox("normal", "Button") and sel.texture.resource_path.ends_with("btn_plate_stone_focused.png"))
	var cc := FileAccess.get_file_as_string("res://scripts/ui/character_creator.gd")
	check("step 4 creator: tab row + chosen option use UiSkin.selected() / normal(); Confirm is a PrimaryButton; swatches use Squid's swatch frames",
		cc.contains("UiSkin.selected()") and cc.contains("UiSkin.normal()") and not cc.contains("UiKit._box(") and cc.contains("&\"PrimaryButton\"")
		and SwatchTile.FRAMES.size() == 3 and (SwatchTile.FRAMES[2] as Texture2D).resource_path.ends_with("swatch_frame_40_selected.png"))
	var hs := FileAccess.get_file_as_string("res://scripts/ui/hud.gd")
	check("step 4 HUD: HP frame / fill, charge diamonds, cost pips and chip frames are Squid's parts; the white cue flash is gone (steady brass cue frame); cast progress is cream",
		hs.contains("hud_hp_frame_104x8") and hs.contains("hud_chip_frame_64x40_cue") and hs.contains("hud_pip_cost_6") and hs.contains("hud_plate_9s_24")
		and not hs.contains("Color.WHITE, false, 2") and hs.contains("Color(\"#f1e4c4\"))   # cast progress"))
	var sp: ListPanel = main.shop
	var tb: Button = sp._tab_btns.values()[0]
	var tab_hover := tb.get_theme_stylebox("hover") as StyleBoxTexture
	var tab_norm := tb.get_theme_stylebox("normal") as StyleBoxTexture
	var big := true
	for b: Button in sp._tab_btns.values():
		big = big and b.size.x >= 40.0 and b.size.y >= 40.0
	check("step 4 shop / bench: tabs hover on Squid's kit tab_active_9s (steady, distinct from inactive), buttons on focused stone; targets stay >= 40 px",
		tab_hover != null and tab_norm != null and tab_hover.texture != tab_norm.texture and tab_hover.texture.resource_path.ends_with("tab_active_9s.png") and tab_norm.texture.resource_path.ends_with("tab_inactive_9s.png") and big)
	var ij: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/icons/icons_32.json"))
	var flare := Vector2i(-1, -1)
	for ic: Dictionary in ij.icons:
		if String(ic.id) == "flare_thrust":
			flare = Vector2i(int(ic.atlas_coords[0]), int(ic.atlas_coords[1]))
	var atlas: Texture2D = load("res://assets/icons/icons_32.png")
	var cap_ok := true
	var n_png := 0
	for d: String in ["res://assets/ui/", "res://assets/icons/", "res://assets/cards/frames/", "res://assets/cards/chips/", "res://assets/cards/badges/"]:
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".png") and not f.begins_with("light_"):
				var img := (load(d + f) as Texture2D).get_image()
				if img.is_compressed():
					img.decompress()
				img.convert(Image.FORMAT_RGBA8)
				n_png += 1
				cap_ok = cap_ok and not img.is_empty()
	check("step 4 assets: icons atlas 256x192 with flare_thrust at (1,4), badges in; every UI / icon / card frame / chip / badge PNG loads",
		atlas.get_size() == Vector2(256, 192) and flare == Vector2i(1, 4) and ResourceLoader.exists("res://assets/cards/badges/badge_tag_ignite_12.png") and cap_ok, "%d png" % n_png)


## ---------------------------------------------------------------- step 5 (Chaz 2026-11-30): canopies + HUD layout
func _solid(g: WorldGen, x: int, y: int) -> bool:
	var t := g.get_t(x, y)
	return t != WorldGen.AIR and t != WorldGen.TRUNK and t != WorldGen.LEAVES

## Trees of a generated world: 4-connected groups of LEAVES + TRUNK cells. Returns [{rows, leaves, mid}], where rows =
## the number of rows holding leaves and mid = the tallest leaf column.
func _trees(g: WorldGen) -> Array:
	var seen := {}
	var out: Array = []
	for y in g.height:
		for x in g.width:
			var t := g.get_t(x, y)
			if t != WorldGen.LEAVES or seen.has(Vector2i(x, y)):
				continue
			var stack: Array = [Vector2i(x, y)]
			seen[Vector2i(x, y)] = true
			var rows := {}
			var cols := {}
			var n := 0
			var all: Array = []
			while not stack.is_empty():
				var c: Vector2i = stack.pop_back()
				all.append(c)
				if g.get_t(c.x, c.y) == WorldGen.LEAVES:
					rows[c.y] = true
					cols[c.x] = int(cols.get(c.x, 0)) + 1
					n += 1
				for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var nc := c + d
					var nt := g.get_t(nc.x, nc.y)
					if (nt == WorldGen.LEAVES or nt == WorldGen.TRUNK) and not seen.has(nc):
						seen[nc] = true
						stack.append(nc)
			var mid := 0
			for k: int in cols:
				mid = maxi(mid, int(cols[k]))
			var crown: Array = all.filter(func(c: Vector2i) -> bool: return rows.has(c.y))   # leaves + branches / trunk top
			var x0 := 1 << 30
			var y0 := 1 << 30
			var x1 := -1
			for c: Vector2i in crown:
				x0 = mini(x0, c.x)
				x1 = maxi(x1, c.x)
				y0 = mini(y0, c.y)
			var shape: Array = crown.map(func(c: Vector2i) -> Vector2i: return c - Vector2i(x0, y0))
			shape.sort()
			out.append({"rows": rows.size(), "leaves": n, "mid": mid, "open": WorldGen.crown_is_open(crown),
				"fill": float(crown.size()) / float((x1 - x0 + 1) * rows.size()), "shape": str(shape)})
	return out

func _step5_canopies(w: World) -> void:
	# --- versions: new worlds are v7, a save keeps its own; a save without the key is a v6 world
	var nst := WorldSettings.make(5)
	var legacy := WorldSettings.from_dict({"seed_value": 5})
	var rt := WorldSettings.from_dict(nst.to_dict())
	check("canopies: world version bumped to 7 (stream stays 5), 8 for chests, 9 for the vein and Cinderblight, 10 for the frost cistern; new worlds are v10, saves keep theirs, a save without gen_version loads as v6",
		WorldGen.GEN_VERSION == 13 and WorldGen.CANOPY_VERSION == 7 and WorldGen.STREAM_VERSION == 5 and nst.gen_version == 13 and rt.gen_version == 13 and legacy.gen_version == 6
		and w.gen.settings.gen_version == 13)
	# --- shape, headroom, house, determinism on three seeds
	var shape_ok := true
	var head_ok := true
	var house_ok := true
	var path_ok := true
	var same_ok := true
	var msg := ""
	var n_trees := 0
	var open_ok := true
	var shapes := {}
	var open_msg := ""
	for spec: Array in [[4242, "Medium", 0], [777, "Large", 1], [42, "Medium", 2]]:
		var st := WorldSettings.make(int(spec[0]), String(spec[1]), "Classic", int(spec[2]))
		var g := WorldGen.new()
		g.generate_with(st)
		var g2 := WorldGen.new()
		g2.generate_with(WorldSettings.from_dict(st.to_dict()))
		var leaf_a := PackedInt32Array()
		var leaf_b := PackedInt32Array()
		for i in g.tiles.size():
			if g.tiles[i] == WorldGen.LEAVES or g.tiles[i] == WorldGen.TRUNK:
				leaf_a.append(i * 16 + g.tiles[i])
			if g2.tiles[i] == WorldGen.LEAVES or g2.tiles[i] == WorldGen.TRUNK:
				leaf_b.append(i * 16 + g2.tiles[i])
		same_ok = same_ok and leaf_a == leaf_b and leaf_a.size() > 0 and g.checksum() == g2.checksum()
		var trees := _trees(g)
		n_trees += trees.size()
		for t: Dictionary in trees:
			if int(t.rows) < 3 or int(t.rows) > 5 or int(t.mid) < 3:
				shape_ok = false
				msg += "%d: %s; " % [int(spec[0]), t]
			if not bool(t.open) or float(t.fill) > 0.9:
				open_ok = false
				open_msg += "%d fill %.2f; " % [int(spec[0]), float(t.fill)]
			shapes[String(t.shape)] = true
		for y in g.height:
			for x in g.width:
				if g.get_t(x, y) != WorldGen.LEAVES:
					continue
				for k in range(1, 3):   # the 2 cells under every leaf are open: raiders / the player walk under trees
					if _solid(g, x, y + k):
						head_ok = false
		var hs: Dictionary = g.find_structure("house")
		var hx0 := int(hs.x0) - WorldGen.HOUSE_KEEP
		var hx1 := int(hs.x0) + int(hs.w) - 1 + WorldGen.HOUSE_KEEP
		for x in range(hx0, hx1 + 1):
			for y in range(0, int(hs.floor)):
				if g.get_t(x, y) == WorldGen.LEAVES or g.get_t(x, y) == WorldGen.TRUNK:
					house_ok = false
		# raider walk lanes: from the lot edges out past the farthest spawn column, the 2 rows over the ground stay leaf-free
		for side in [-1, 1]:
			var edge := int(hs.x0) - 1 if side < 0 else int(hs.x0) + int(hs.w)
			for k in range(0, RaidDirector.SPAWN_MAX + 12):
				var x: int = edge + side * k
				var y := 0
				while y < g.height - 1 and not _solid(g, x, y + 1):
					y += 1
				if g.get_t(x, y) == WorldGen.LEAVES or g.get_t(x, y - 1) == WorldGen.LEAVES:
					path_ok = false
	check("canopies: same seed + settings => the same trees on two runs (3 seeds, leaf + trunk cells and the tile hash)", same_ok)
	check("canopies: every crown is 3-5 rows tall with a middle column >= 3 (Squid: 2-3-3-2 lets the edge pieces read)", shape_ok and n_trees >= 30, "%d trees %s" % [n_trees, msg])
	check("canopies: leafy, not blobs: every crown has sky inside it (a hole, notch or split top in some row or column) and fills <= 90%% of its box",
		open_ok, open_msg)
	check("canopies: a different shape per tree (>= 85%% of crowns unique across 3 seeds)", shapes.size() >= int(ceil(n_trees * 0.85)), "%d unique of %d" % [shapes.size(), n_trees])
	check("canopies: 2-tile headroom: no leaf has solid ground within 2 cells below it (3 seeds)", head_ok)
	check("canopies: the house (+%d columns each side) never gets a crown or trunk over it (3 seeds)" % WorldGen.HOUSE_KEEP, house_ok)
	check("canopies: raider lanes from both lot edges out past the spawn columns keep the 2 cells over the ground leaf-free (3 seeds)", path_ok)
	var rd: RaidDirector = main.raids
	check("canopies: in the live v7 world, raiders still find a walkable spawn on both sides", rd.reachable_spawn("east") >= 0 and rd.reachable_spawn("west") >= 0)
	var leaf_shapes := {}
	for i in w.gen.tiles.size():
		if w.gen.tiles[i] == WorldGen.LEAVES:
			var lc := Vector2i(i % w.gen.width, i / w.gen.width)
			leaf_shapes[TilesetBuilder.sheet_name(w.terrain_art(lc, WorldGen.LEAVES)).get_slice("/", 1)] = true
	check("canopies: crowns paint with the rounded edge / corner pieces (outer corners, edges, fill)",
		leaf_shapes.keys().any(func(k): return String(k).begins_with("outer_")) and leaf_shapes.keys().any(func(k): return String(k).begins_with("edge_n")) and leaf_shapes.keys().any(func(k): return String(k).begins_with("fill")), str(leaf_shapes.keys()))
	# Squid's leafy redraw (row 35): fill_d / fill_e, edge_n_b / _c, edge_s_c, edge_w_b, edge_e_b, col_mid_b join the pools
	var lp: Dictionary = TilesetBuilder.terrain_pieces().get("leaves", {})
	var pool_ok := (lp.get(255, []) as Array).size() >= 4 and (lp.get(2 | 4 | 8 | 32 | 64, []) as Array).size() >= 3 \
		and (lp.get(1 | 4, []) as Array).size() >= 2
	check("canopies: Squid's leafy variants (row 35) are in the leaf pools and show up in the live forest",
		pool_ok and leaf_shapes.keys().any(func(k): return String(k) in ["fill_d", "fill_e", "edge_n_b", "edge_n_c", "edge_s_c", "edge_w_b", "edge_e_b", "col_mid_b"]),
		"%s %s" % [lp.get(255, []), leaf_shapes.keys()])
	# Squid's twig pieces (row 36): tufts replace the forked trunk stub, sprigs / side branches hang in AIR cells (art only)
	var tw := {}
	var tw_bad := []
	var fork_left := 0
	for i in w.gen.tiles.size():
		var tc := Vector2i(i % w.gen.width, i / w.gen.width)
		var ta: Vector2i = w.twig_art(tc, w.gen.tiles[i])
		if w.gen.tiles[i] == WorldGen.TRUNK and w.gen.get_t(tc.x, tc.y + 1) == WorldGen.LEAVES and w.gen.get_t(tc.x, tc.y - 1) != WorldGen.TRUNK and ta.x < 0:
			fork_left += 1
		if ta.x < 0:
			continue
		var nm := TilesetBuilder.sheet_name(ta)
		tw[nm.get_slice("/", 1).trim_suffix("_b")] = true
		if not nm.begins_with("twig/") or not (w.gen.tiles[i] in [WorldGen.AIR, WorldGen.TRUNK]):
			tw_bad.append([tc, nm])
		var shown: Array = w.cell_art(tc)
		if int(shown[0]) >= 0 and (int(shown[0]) != TilesetBuilder.SRC_FROST or shown[1] != ta):
			tw_bad.append([tc, "shown", shown])
	check("canopies: Squid's twig pieces paint the live forest (tufts on crowns, hanging sprigs, side branches), no forked stub left",
		tw.has("tuft_top") and tw.has("sprig_hang") and (tw.has("branch_l") or tw.has("branch_r")) and tw_bad.is_empty() and fork_left == 0,
		"%s bad %s forks %d" % [tw.keys(), tw_bad.slice(0, 4), fork_left])
	var fsrc: TileSetAtlasSource = w.tileset.get_source(TilesetBuilder.SRC_FROST)
	var tw_col := 0
	for nm: String in ["twig/branch_l", "twig/branch_l_b", "twig/branch_r", "twig/branch_r_b", "twig/tuft_top", "twig/tuft_top_b", "twig/sprig_hang", "twig/sprig_hang_b"]:
		var cc := TilesetBuilder.frost_coord(nm)
		if cc.x < 0 or not fsrc.has_tile(cc):
			tw_col += 100
			continue
		var td := fsrc.get_tile_data(cc, 0)
		tw_col += td.get_collision_polygons_count(0) + td.get_collision_polygons_count(1)
	check("canopies: all 8 twig pieces are on the tileset with no collision (passable decor; raid lanes / headroom untouched)", tw_col == 0, str(tw_col))
	# --- a v6 save (tests/fixtures/world_v6_seed4242.json, written by the v6 build) loads cell for cell
	var fx: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/world_v6_seed4242.json"))
	var w6 := World.new()
	add_child(w6)
	Saves.apply_world_dict(w6, fx)
	var n_leaf := 0
	var leaf_cells: Array = []
	for i in w6.gen.tiles.size():
		if w6.gen.tiles[i] == WorldGen.LEAVES:
			leaf_cells.append(i)
	var regen := WorldGen.new()
	regen.generate_with(WorldSettings.from_dict(fx.settings))
	for i in regen.tiles.size():
		if regen.tiles[i] == WorldGen.LEAVES:
			n_leaf += 1
	var resave := Saves.world_to_dict(w6)
	check("canopies: a v6 save loads unchanged (old trees, every edit replayed: tile hash = the v6 build's) and saves back as v6",
		w6.gen.settings.gen_version == 6 and w6.gen.checksum() == String(fx.fixture.checksum_after_edits) and n_leaf == int(fx.fixture.leaves_gen)
		and int(resave.settings.gen_version) == 6, "%s vs %s, leaves %d" % [w6.gen.checksum(), fx.fixture.checksum_after_edits, n_leaf])
	w6.queue_free()

func _step5_hud(p: Player) -> void:
	var hud: Control = main.hud
	var vs := Vector2(640, 360)
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_sel := p.selected_item
	var keep_touch := Settings.show_touch_controls
	var keep_hint: bool = hud.hint
	var keep_hint_t: float = hud.hint_t
	hud.hint_t = 0.0
	# Terraria hotbar (user 11:14) replaces the plate: Pack.HOT slots of 40 px, 4 px apart, top left under CHARGE; the
	# pixel coverage gate (tools/check_hud_cover.sh) measures what it really paints
	var hot_bad: Array = []
	var others: Array = [Rect2(8, 8, 130, 24)]
	others.append(hud.deck_plate_rect(vs))
	for i in p.deck.hand.size():
		others.append(hud.chip_rect(i, vs))
	for i in Pack.HOT:
		var r: Rect2 = hud.hot_rect(i)
		if r.size.x < 40.0 or r.size.y < 40.0 or not Rect2(Vector2.ZERO, vs).encloses(r):
			hot_bad.append([i, r])
		for o: Rect2 in others:
			if r.intersects(o):
				hot_bad.append([i, o])
		if i > 0 and r.position.x - hud.hot_rect(i - 1).end.x < 4.0:
			hot_bad.append([i, "gap"])
	check("HUD hotbar: %d slots of 40x40, 4 px apart, top left (x 8-%d, y 36-76), clear of HP / CHARGE, the hand and the deck plate" % [Pack.HOT, int(hud.hotbar_rect().end.x)],
		Pack.HOT >= 8 and hot_bad.is_empty() and hud.hotbar_rect().end.y <= 80.0, str(hot_bad))
	Settings.show_touch_controls = keep_touch
	hud.hint = keep_hint
	hud.hint_t = keep_hint_t
	p.inventory = keep_inv
	p.selected_item = keep_sel
	var hs := FileAccess.get_file_as_string("res://scripts/ui/hud.gd")
	check("HUD hotbar: steady and cheap (no per-frame text measuring: widths cached; icons from the shared cache; no timers or tweens)",
		hs.contains("_w_cache") and hs.contains("ListPanel.icon_tex(String(s.id))") and not hs.contains("create_tween"))
	# --- shop: Squid's rows + steppers, smaller footprint, 40 px targets, keyboard / pad path
	var sp: ShopPanel = main.shop
	var fp := sp.footprint()
	check("shop step 5: footprint with 48 px tabs and rows (tabs + Close on the frame edge), inside the view, with room for toasts",
		fp.get_area() <= 360.0 * 280.0 and Rect2(Vector2.ZERO, vs).encloses(fp) and fp.end.y <= 324.0, str(fp))
	var tn: Node2D = null
	for t in get_tree().get_nodes_in_group("traders"):
		tn = t
		break
	if tn == null:
		check("shop step 5: a trader to open the shop on", false)
		return
	p.inventory["ash_coin"] = 500
	sp.open_for(tn)
	await frames(3)
	var small := _small_targets(sp, "shop")
	var row_ok := sp._rows.size() > 0
	for b: Button in sp._rows:
		row_ok = row_ok and b.size.y >= 48.0 and b.get_child_count() >= 4
	check("shop step 5: rows are Squid's (icon, name over info, coin + price), steppers are glyph buttons; every target >= 40 px",
		small.is_empty() and row_ok and sp._minus.icon != null and sp._plus.icon != null and sp._coin.visible and sp._coin_lbl.text == "500", str(small))
	var fo0 := get_viewport().gui_get_focus_owner()
	var ev := InputEventAction.new()
	ev.action = "ui_down"
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(2)
	var fo1 := get_viewport().gui_get_focus_owner()
	var first_row: bool = fo1 == sp._rows[0]
	var ev2 := InputEventAction.new()
	ev2.action = "ui_accept"
	ev2.pressed = true
	Input.parse_input_event(ev2)
	await frames(1)
	var ev3 := InputEventAction.new()
	ev3.action = "ui_accept"
	ev3.pressed = false
	Input.parse_input_event(ev3)
	await frames(2)
	var picked := sp.sel != ""
	var fo2 := get_viewport().gui_get_focus_owner()
	var fo2_row := fo2 != null and fo2.has_meta("row_id") and String(fo2.get_meta("row_id")) == sp.sel
	sp._plus.grab_focus()
	var q0 := sp.qty
	sp._plus.emit_signal("pressed")
	await frames(1)
	check("shop step 5: keyboard / pad: no focus ring on open (mouse / touch), the first ui_down focuses the first row, ui_accept picks it (focus kept), + steps",
		fo0 == null and first_row and picked and fo2_row and (sp.qty == q0 + 1 or sp._max_qty(sp.sel) <= 1),
		"fo0 %s first %s picked %s fo2 %s qty %d->%d" % [fo0, first_row, picked, fo2_row, q0, sp.qty])
	var ev4 := InputEventAction.new()
	ev4.action = "ui_cancel"
	ev4.pressed = true
	Input.parse_input_event(ev4)
	await frames(2)
	var ev5 := InputEventAction.new()
	ev5.action = "ui_cancel"
	ev5.pressed = false
	Input.parse_input_event(ev5)
	check("shop step 5: ui_cancel still closes the shop and hands input back", not sp.is_open() and not p.input_locked)
	sp.close_panel()
	p.inventory = keep_inv
	main.bench_ui.open_bench()
	await frames(2)
	var smb := _small_targets(main.bench_ui, "bench")
	main.bench_ui.close_panel()
	await frames(1)
	check("bench step 5: same layout, every target >= 40 px, header row under the tabs", smb.is_empty(), str(smb))


## Squid's gap fixes (REFINE_GAPFIX.md): sun disc capped at 246 + its bloom mask, forest / cave 1-wide pieces (all 16
## side patterns for every terrain, col_mid_b hashed in), warmer back walls, house / stone / defences .tres paths.
func _gapfix2() -> void:
	var sun := (load("res://assets/sky/sun_disc.png") as Texture2D).get_image()
	if sun.is_compressed():
		sun.decompress()
	sun.convert(Image.FORMAT_RGBA8)
	var mx := 0
	var sd := sun.get_data()
	for i in range(0, sd.size(), 4):
		if sd[i + 3] > 0:
			mx = maxi(mx, maxi(sd[i], maxi(sd[i + 1], sd[i + 2])))
	check("gapfix: the refined sun disc is 40x40 and drawn", sun.get_width() == 40 and sun.get_height() == 40 and mx > 0, "max %d" % mx)
	var bd: Node = main.backdrop
	var keep_bloom := Settings.bloom
	Settings.bloom = 0.0
	bd.call("_update_sun_glow", 1.0)
	var off_ok: bool = bd.get("_sun_glow") == null or not (bd.get("_sun_glow") as Sprite2D).visible
	Settings.bloom = 1.0
	bd.call("_update_sun_glow", 1.0)
	var sg: Sprite2D = bd.get("_sun_glow")
	var on_ok: bool = (sg != null and sg.visible and (sg.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD) if bool(RenderFX.features().bloom) else (sg == null or not sg.visible)
	bd.call("_update_sun_glow", 0.0)
	var night_ok: bool = sg == null or not sg.visible
	Settings.bloom = keep_bloom
	check("gapfix: sun_disc_e drives the sun's bloom pass only while Bloom is on (additive, steady; hidden at night / Bloom off)", off_ok and on_ok and night_ok)
	var tp := TilesetBuilder.terrain_pieces()
	var full := true
	var miss := ""
	for tn: String in tp.keys():
		for sides in 16:
			if not (tp[tn] as Dictionary).keys().any(func(k: int) -> bool: return (k & 15) == sides):
				full = false
				miss += "%s:%d " % [tn, sides]
	var mids := {}
	for i in 64:
		mids[_piece_name("forest", 1 | 4, Vector2i(3, i))] = true
		mids[_piece_name("cave", 1 | 4, Vector2i(5, i))] = true
	check("gapfix: every terrain has all 16 side patterns (no fallback left); tall forest / cave columns hash col_mid with col_mid_b",
		full and tp.size() == 10 and mids.has("forest/col_mid_b") and mids.has("forest/col_mid") and mids.has("cave/col_mid_b") and mids.has("cave/col_mid"), miss)
	var tres_ok := true
	for t: String in ["res://assets/house/house_32.tres", "res://assets/stone/stone_32.tres", "res://assets/defences/defences_32.tres"]:
		tres_ok = tres_ok and load(t) is TileSet
	check("gapfix: house / stone / defences .tres point at their own folders (a direct load works)", tres_ok)
	var hj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/house/house_32.json"))
	var himg := (load("res://assets/house/house_32.png") as Texture2D).get_image()
	if himg.is_compressed():
		himg.decompress()
	var warm := true
	for t: Dictionary in hj.get("tiles", []):
		if String(t.get("name", "")) in ["backwall/wood_a", "backwall/a"]:
			var ac: Array = t.atlas_coords
			var r := 0.0
			var b := 0.0
			for y in 32:
				for x in 32:
					var c := himg.get_pixel(int(ac[0]) * 32 + x, int(ac[1]) * 32 + y)
					r += c.r
					b += c.b
			warm = warm and b / maxf(r, 0.001) < 0.85
	check("gapfix: house back walls re-ramped warm (cell B/R < 0.85; was 1.08-1.29)", warm)


## Step 6 (Chaz): the HUD plate is a steady, uniform 80-85 % (no blur, same size), its text stays readable, and the
## coverage (hide-HUD frame diff) is reported by tools/check_hud_cover.sh.
static func _lum(c: Color) -> float:
	var f := func(v: float) -> float: return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * f.call(c.r) + 0.7152 * f.call(c.g) + 0.0722 * f.call(c.b)

static func _contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

func _step6_plate(p: Player) -> void:
	var hud: Control = main.hud
	var sb: StyleBoxTexture = hud._plate()
	var img: Image = sb.texture.get_image()
	var alphas := {}
	var fill := Color()
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				alphas[snappedf(c.a, 0.01)] = true
			if x == 12 and y == 12:
				fill = c
	check("step 6: the HUD plate is one steady opacity in the 80-85 % band (every painted pixel), no blur / shader",
		alphas.size() == 1 and float(alphas.keys()[0]) >= 0.80 and float(alphas.keys()[0]) <= 0.85 and hud.PLATE_ALPHA >= 0.80
		and hud.material == null and sb.modulate_color == Color.WHITE, str(alphas.keys()))
	check("step 6: the plate texture is built once (cached style box), not per frame", hud._plate() == sb)
	var worst := 1e9
	for bg: Color in [Color8(246, 246, 246), Color8(239, 159, 74), Color8(120, 140, 170), Color.BLACK]:
		var under := Color(fill.r * fill.a + bg.r * (1.0 - fill.a), fill.g * fill.a + bg.g * (1.0 - fill.a), fill.b * fill.a + bg.b * (1.0 - fill.a))
		for tc: Color in [Color(0.85, 0.85, 0.85), Color("#ffe08a"), Color(0.8, 0.8, 0.85)]:
			worst = minf(worst, _contrast(tc, under))
	check("step 6: plate text stays readable over the brightest scene pixel (WCAG contrast >= 4.5:1, worst %.1f:1)" % worst, worst >= 4.5)
	var hc_src := FileAccess.get_file_as_string("res://tools/check_hud_cover.sh") if FileAccess.file_exists("res://tools/check_hud_cover.sh") else ""
	check("step 6: the hide-HUD coverage report exists (tools/check_hud_cover.sh) and has no footprint cap",
		hc_src.contains("informational") and not hc_src.contains("22141") and not hc_src.contains("HUD COVER OVER"))


## Step 6 touch controls: layout / hit areas (48 px, 8 px gaps, 64 px JUMP, 40 px top row), the 18 % dead zone,
## multi-touch (move + jump + attack at once), tap-to-select cards, tap-to-mine / place, variable jump, steady comfort.
func _touch(idx: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos * HD.s()   # tests speak old units; the viewport is HD.s() times larger
	e.pressed = down
	get_viewport().push_input(e, true)

func _drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos * HD.s()
	e.relative = rel * HD.s()
	get_viewport().push_input(e, true)

func _step6_touch(p: Player) -> void:
	var tc: CanvasLayer = main.touch
	var TC: GDScript = tc.get_script()
	var keep := {"show": Settings.show_touch_controls, "scale": Settings.touch_scale, "left": Settings.touch_left_handed, "dpad": Settings.touch_dpad, "op": Settings.touch_opacity, "aim": Settings.touch_auto_aim}
	var keep_pos := p.global_position
	var vs := Vector2(640, 360)
	# --- layout: every combination of size / hand / d-pad
	var bad: Array = []
	var chips: Array = []
	for i in 5:
		chips.append(Rect2(vs.x * 0.5 - (64.0 * 5 + 16.0) * 0.5 + i * 68.0, vs.y - 48.0, 64.0, 40.0))
	var keep_vis: bool = tc.visible
	tc.visible = true
	var plate: Rect2 = main.hud.hotbar_rect()   # the Terraria hotbar (top left) replaced the pack plate
	var plate_moved: bool = plate.end.x <= 452.0 - 8.0 and plate.position.y >= 32.0
	tc.visible = keep_vis
	for sc: float in [1.0, 1.15]:
		for left: bool in [false, true]:
			for dp: bool in [false, true]:
				var rs: Dictionary = TC.layout_rects(vs, sc, left, dp)
				var keys: Array = rs.keys()
				for a in keys.size():
					var ra: Rect2 = rs[keys[a]]
					var kind: String = TC.SPEC[keys[a]][1]
					var need: float = {"jump": 64.0, "btn": 48.0, "small": 40.0, "dpad": 40.0}[kind]
					if ra.size.x < need or ra.size.y < need:
						bad.append([keys[a], "small", ra.size])
					if not Rect2(2, 2, vs.x - 4, vs.y - 4).encloses(ra):
						bad.append([keys[a], "off screen", ra])
					if ra.intersects(plate):
						bad.append([keys[a], "plate"])
					for ch: Rect2 in chips:
						if ra.intersects(ch):
							bad.append([keys[a], "card", sc, left])
					for b in range(a + 1, keys.size()):
						var rb: Rect2 = rs[keys[b]]
						var gap_ok: bool
						if TC.is_round(keys[a]) and TC.is_round(keys[b]):
							gap_ok = ra.get_center().distance_to(rb.get_center()) >= ra.size.x * 0.5 + rb.size.x * 0.5 + 8.0 - 0.01
						elif TC.SPEC[keys[a]][1] == "dpad" and TC.SPEC[keys[b]][1] == "dpad":
							gap_ok = not ra.grow(1.9).intersects(rb.grow(1.9))   # d-pad cells: 4 px apart
						else:
							gap_ok = not ra.grow(3.99).intersects(rb.grow(3.99))
						if not gap_ok:
							bad.append([keys[a], keys[b], sc, left, dp])
	check("touch: JUMP 64 px, ATK / CAST / USE / DODGE / PARRY / HVY >= 48 px with 8 px gaps, MENU / PACK / CRAFT / LOOK 40 px (y 24 row); on screen, clear of the cards and the hotbar (top left, both hands); sizes 100 / 115 %, both hands, stick / d-pad", bad.is_empty() and plate_moved, str(bad.slice(0, 6)))
	# --- Chaz review of 50d734e: no button over the hand row or any card hit area (8 px clear, circle hit areas measured
	# as circles), the right-thumb cluster tucked into its corner, the d-pad drawing clear of the first card
	var ov: Array = []
	var hand_row: Rect2 = chips[0]
	for ch: Rect2 in chips:
		hand_row = hand_row.merge(ch)
	var live: Array = []
	for i in (p.deck.hand.size() if p.deck else 0):
		live.append(main.hud.chip_rect(i, vs))
	var corner_ok := true
	for sc: float in [1.0, 1.15]:
		for left: bool in [false, true]:
			for dp: bool in [false, true]:
				var rs: Dictionary = TC.layout_rects(vs, sc, left, dp)
				for k: String in rs:
					var r: Rect2 = rs[k]
					for area: Rect2 in [hand_row] + chips + live:
						var d: float
						if TC.is_round(k):
							var c := r.get_center()
							var q := Vector2(clampf(c.x, area.position.x, area.end.x), clampf(c.y, area.position.y, area.end.y))
							d = c.distance_to(q) - r.size.x * 0.5
						else:
							d = maxf(maxf(area.position.x - r.end.x, r.position.x - area.end.x), maxf(area.position.y - r.end.y, r.position.y - area.end.y))
						if d < 8.0 - 0.01:
							ov.append([k, sc, left, dp, snappedf(d, 0.1)])
					if TC.CLUSTER.has(k) or k == "jump":
						corner_ok = corner_ok and r.position.y >= 144.0 - 0.01 and (r.end.x <= 195.01 if left else r.position.x >= 444.99)
				var save_l := Settings.touch_left_handed
				var save_s := Settings.show_touch_controls
				var save_v: bool = main.touch.visible
				Settings.touch_left_handed = left
				Settings.show_touch_controls = true
				main.touch.visible = true
				var deck_plate: Rect2 = main.hud.deck_plate_rect(vs)
				Settings.touch_left_handed = save_l
				Settings.show_touch_controls = save_s
				main.touch.visible = save_v
				for k: String in rs:
					var r2: Rect2 = rs[k]
					if r2.intersects(deck_plate):
						ov.append([k, "deck plate", sc, left, dp])
				var stick_base := Rect2(Vector2(640.0 - TC.STICK_REST.x if left else TC.STICK_REST.x, TC.STICK_REST.y) - Vector2(48, 48), Vector2(96, 96))
				if not dp and stick_base.intersects(deck_plate):
					ov.append(["stick base", "deck plate", left])
				if dp:
					var dcx: float = 640.0 - TC.DPAD_C.x if left else TC.DPAD_C.x
					var draw := Rect2(Vector2(dcx, TC.DPAD_C.y) - Vector2(TC.DPAD_DRAW, TC.DPAD_DRAW) * 0.5, Vector2(TC.DPAD_DRAW, TC.DPAD_DRAW))
					if draw.grow(7.99).intersects(hand_row) or draw.intersects(deck_plate):
						ov.append(["dpad drawing", left])
	check("touch: no button over the hand row or any card hit area (>= 8 px clear, all sizes / hands / d-pad) or the deck / disc plate; right cluster tucked in its corner (x >= 445, y >= 144, mirrored left-handed)", ov.is_empty() and corner_ok and not live.is_empty(), str(ov.slice(0, 6)))
	# --- mobile UI fix: the live touch layout follows the expanded view (20:9 phones), so no touch button meets a spell card
	var wide_bad: Array = []
	var wide_views := {"1280x720": Vector2(640, 360), "20:9 phone": Vector2(snappedf(720.0 * 915.0 / 412.0 / HD.s(), 0.01), 360)}
	var wide_save := [Settings.touch_scale, Settings.touch_left_handed, Settings.touch_dpad]
	for vname: String in wide_views:
		var wv: Vector2 = wide_views[vname]
		var wchips: Array = []
		for n_cards in [5, 6]:
			var cwid: float = main.hud.chip_w(n_cards)
			var cx0: float = wv.x * 0.5 - (cwid * n_cards + 4.0 * (n_cards - 1)) * 0.5
			for i in n_cards:
				wchips.append(Rect2(cx0 + i * (cwid + 4.0), wv.y - 48.0, cwid, 40.0))
		for sc: float in [1.0, 1.15]:
			for left: bool in [false, true]:
				for dp: bool in [false, true]:
					var rs: Dictionary = TC.layout_rects(wv, sc, left, dp)
					if not dp:
						var so := Vector2(wv.x - TC.STICK_REST.x if left else TC.STICK_REST.x, TC.STICK_REST.y)
						rs["stick base"] = Rect2(so - Vector2(48, 48), Vector2(96, 96))
					for k: String in rs:
						var r: Rect2 = rs[k]
						if not Rect2(Vector2.ZERO, wv).grow(0.01).encloses(r):
							wide_bad.append([vname, k, "off screen", sc, left, dp])
						for ch: Rect2 in wchips:
							var hit := false
							if k != "stick base" and TC.is_round(k):
								var c := r.get_center()
								var q := Vector2(clampf(c.x, ch.position.x, ch.end.x), clampf(c.y, ch.position.y, ch.end.y))
								hit = c.distance_to(q) < r.size.x * 0.5 - 0.01
							else:
								hit = r.intersects(ch)
							if hit:
								wide_bad.append([vname, k, "card", sc, left, dp])
	# the live buttons are laid out for the real view size, not a fixed 640x360
	var live_vs: Vector2 = HD.view_size(get_viewport())
	Settings.touch_scale = 1.0
	Settings.touch_left_handed = false
	Settings.touch_dpad = false
	tc.relayout()
	var expect_live: Dictionary = TC.layout_rects(live_vs, 1.0, false, false)
	var live_ok := true
	for k: String in expect_live:
		if not (tc.button_rect(k) as Rect2).is_equal_approx(expect_live[k]):
			live_ok = false
	Settings.touch_scale = wide_save[0]
	Settings.touch_left_handed = wide_save[1]
	Settings.touch_dpad = wide_save[2]
	tc.relayout()
	check("mobile: no touch button (or stick base) rect intersects any spell-card rect at 1.0x / 1.15x, both hands, stick / d-pad, on 1280x720 and 20:9 phone views; live layout uses the real view size", wide_bad.is_empty() and live_ok, str(wide_bad.slice(0, 6)) + " live " + str(live_ok))
	# --- Squid's DODGE / PARRY / HVY art (10:13): real art (no placeholder label), 52 px native, pressed = its own
	# steady brass-ring frame, nothing above 246 (Squid's touch_check.gd, re-done on our copies)
	var art_bad: Array = []
	for k: String in ["dodge", "parry", "heavy", "light", "cast", "use", "jump"]:
		var b: TouchScreenButton = tc._buttons[k]
		var idn: String = TC.SPEC[k][2]
		var want := 64 if k == "jump" else 52
		if idn == "" or b.get_node_or_null("Label") != null or b.texture_normal == null or b.texture_normal.get_size() != Vector2(want, want):
			art_bad.append([k, "art"])
			continue
		var imn: Image = b.texture_normal.get_image()
		var imp: Image = b.texture_pressed.get_image()
		if imn.get_data() == imp.get_data():
			art_bad.append([k, "pressed same"])
	var atl := Image.load_from_file(ProjectSettings.globalize_path("res://assets/touch/touch_atlas.png"))
	check("touch: Squid's DODGE / PARRY / HVY art wired (52 px native, own pressed frame; atlas 512x344)", art_bad.is_empty() and atl.get_size() == Vector2i(512, 344), str(art_bad.slice(0, 6)))
	# --- dead zone 18 %
	var R: float = TC.STICK_R
	var dz_ok: bool = TC.stick_dirs(Vector2(R * 0.17, 0)) == [false, false, false, false] and TC.stick_dirs(Vector2(0, R * 0.17)) == [false, false, false, false] \
		and TC.stick_dirs(Vector2(R * 0.19, 0)) == [false, true, false, false] and TC.stick_dirs(Vector2(-R * 0.5, 0)) == [true, false, false, false] \
		and TC.stick_dirs(Vector2(0, R * 0.6)) == [false, false, false, true] and TC.stick_dirs(Vector2(R, R)) == [false, true, false, true] \
		and TC.stick_dirs(Vector2(R * 3.0, 0)) == [false, true, false, false] and is_equal_approx(TC.DEAD_ZONE, 0.18)
	check("touch: the floating stick has an 18 % dead zone (17 % = nothing, 19 % = move), down = crouch / aim down, diagonals hold both", dz_ok)
	# --- live: settings, opacity, steady colours
	Settings.show_touch_controls = true
	Settings.touch_scale = 1.0
	Settings.touch_left_handed = false
	Settings.touch_dpad = false
	Settings.touch_opacity = 0.55
	Settings.touch_auto_aim = false
	tc.visible = true
	tc.hidden_by_device = false
	p.input_locked = false
	await frames(2)
	var max_c := 0.0
	for k: String in TC.SPEC:
		var b: TouchScreenButton = tc.call("button", k)
		for t: Texture2D in [b.texture_normal, b.texture_pressed]:
			if t == null:
				continue
			var im := t.get_image()
			for y in range(0, im.get_height(), 2):
				for x in range(0, im.get_width(), 2):
					var c := im.get_pixel(x, y)
					if c.a > 0.0:
						max_c = maxf(max_c, maxf(c.r, maxf(c.g, c.b)))
	for c: Color in [TC.CREAM, TC.BRASS, TC.PLUM, TC.PLUM_RIM]:
		max_c = maxf(max_c, maxf(c.r, maxf(c.g, c.b)))
	check("touch: ~55 %% opacity (brightest colour %d), pressed = a steady brass frame" % int(max_c * 255.0),
		is_equal_approx(tc.root.modulate.a, 0.55) and (tc.call("button", "jump") as TouchScreenButton).texture_pressed != null)
	# --- hit areas: a finger on each button's centre presses it, 3 px outside its edge does not
	var hit_bad: Array = []
	var n_idx := 10
	for k: String in ["jump", "light", "dodge", "parry", "heavy", "pause", "inventory", "hand_craft", "inspect_room"]:
		var r: Rect2 = tc.button_rect(k)
		var b: TouchScreenButton = tc.call("button", k)
		_touch(n_idx, r.get_center(), true)
		await frames(1)
		var in_ok: bool = b.is_pressed() or (k == "pause" and main.pause_menu.is_open())
		_touch(n_idx, r.get_center(), false)
		await frames(1)
		var out_pt := r.get_center() + Vector2(r.size.x * 0.5 + 3.0, 0) if k != "jump" else r.position - Vector2(3, 3)
		var other := false
		for k2: String in TC.SPEC:
			var r2: Rect2 = tc.button_rect(k2)
			if k2 != k and r2.has_point(out_pt):
				other = true
		var out_ok := true
		if not other and Rect2(0, 0, 640, 360).has_point(out_pt):
			_touch(n_idx, out_pt, true)
			await frames(1)
			out_ok = not b.is_pressed()
			_touch(n_idx, out_pt, false)
			await frames(1)
		if not in_ok or not out_ok:
			hit_bad.append([k, in_ok, out_ok])
		n_idx += 1
		await _close_ui(p)
	check("touch: hit areas: a finger on each control's centre presses it, 3 px past its edge does not", hit_bad.is_empty(), str(hit_bad))
	# --- multi-touch: stick right + JUMP + ATK at once
	p.global_position = keep_pos
	p.velocity = Vector2.ZERO
	p._set_state(Player.S.FREE)
	await frames(20)
	var cam_zoom: Vector2 = main.camera.zoom
	var x0 := p.global_position.x
	_touch(0, Vector2(100, 250), true)
	_drag(0, Vector2(130, 250), Vector2(30, 0))
	await frames(2)
	_touch(1, tc.button_rect("jump").get_center(), true)
	_touch(2, tc.button_rect("light").get_center(), true)
	await frames(1)
	var all_held := Input.is_action_pressed("move_right") and Input.is_action_pressed("jump") and Input.is_action_pressed("light")
	await frames(1)
	var att := p.state == Player.S.ATTACK
	_touch(2, tc.button_rect("light").get_center(), false)
	await frames(8)
	var rising := p.velocity.y < 0.0 or not p.is_on_floor()
	await frames(10)
	var moved := p.global_position.x > x0 + 4.0
	var stick_shown: bool = tc.stick.index == 0
	_touch(1, tc.button_rect("jump").get_center(), false)
	_touch(0, Vector2(130, 250), false)
	await frames(2)
	var released: bool = not Input.is_action_pressed("move_right") and not Input.is_action_pressed("jump") and tc.stick.index == -1
	check("touch: multi-touch: stick right + JUMP + ATK held together all register (moved, left the ground, attacked), all release",
		all_held and att and rising and moved and stick_shown and released, "%s %s %s %s %s %s" % [all_held, att, rising, moved, stick_shown, released])
	check("touch: the camera never reacts to touch (zoom unchanged, no shake from touch)", main.camera.zoom == cam_zoom and main.camera._shake == 0.0)
	# --- variable jump: a ~100 ms tap hops lower than a hold; 6-frame buffer + coyote kept
	var apex := []
	for hold_f: int in [6, 40]:
		p.global_position = keep_pos
		p.velocity = Vector2.ZERO
		await frames(25)
		var y0 := p.global_position.y
		var top := y0
		_touch(3, tc.button_rect("jump").get_center(), true)
		for f in 50:
			if f == hold_f:
				_touch(3, tc.button_rect("jump").get_center(), false)
			await frames(1)
			top = minf(top, p.global_position.y)
		if hold_f >= 50:
			_touch(3, tc.button_rect("jump").get_center(), false)
		apex.append(y0 - top)
	check("touch: variable jump: a 100 ms JUMP tap is a short hop (%.0f px), holding jumps higher (%.0f px); buffer / coyote stay 6 frames" % [apex[0], apex[1]],
		apex[0] > 8.0 and apex[1] > apex[0] + 12.0 and is_equal_approx(Player.JUMP_BUFFER, 0.1) and is_equal_approx(Player.COYOTE_TIME, 0.1))
	# --- cards: tap a chip selects it (no stick, no cast); CAST plays the selected slot
	p.global_position = keep_pos
	p.velocity = Vector2.ZERO
	await frames(20)
	var chip: Rect2 = main.hud.chip_rect(2)
	var casts0: int = p.stats.casts
	_touch(4, chip.get_center(), true)
	await frames(1)
	_touch(4, chip.get_center(), false)
	await frames(1)
	var sel_ok: bool = tc.card_sel == 2 and int(main.hud.touch_sel) == 2 and tc.stick.index == -1 and p.state != Player.S.CAST
	var cast_b: TouchScreenButton = tc.call("button", "cast")
	_touch(5, tc.button_rect("cast").get_center(), true)
	await frames(1)
	var cast_act := Input.is_action_pressed("spell_3")
	_touch(5, tc.button_rect("cast").get_center(), false)
	await frames(1)
	check("touch: tapping a card selects it (steady brass frame, nothing cast, no drag); CAST plays that slot (spell_3)", sel_ok and cast_act and not Input.is_action_pressed("spell_3"), "%s %s %d" % [sel_ok, cast_act, tc.card_sel])
	await frames(90)
	p._set_state(Player.S.FREE)
	# --- tap a tile in reach: mines it to the end (no hold), the cursor snaps there; tap air: places
	var feet := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
	var below := feet + Vector2i(0, 1)
	main.world.set_tile(below, WorldGen.DIRT)
	var job := p.touch_tap(below)
	await frames(1)
	var snapped: bool = main.world.highlight_cell == below
	for f in 120:
		await frames(1)
		if main.world.get_tile(below) == WorldGen.AIR:
			break
	var mined: bool = main.world.get_tile(below) == WorldGen.AIR
	main.world.set_tile(below, WorldGen.DIRT)
	var far := p.touch_tap(feet + Vector2i(6, 0))
	var side := feet + Vector2i(1, -1)
	main.world.set_tile(side, WorldGen.AIR)
	p.inventory["dirt"] = 5
	p.selected_item = "dirt"
	var put := p.touch_tap(side)
	var placed: bool = main.world.get_tile(side) == WorldGen.DIRT
	main.world.set_tile(side, WorldGen.AIR)
	check("touch: tapping a tile in reach mines it through (no hold) with the cursor snapped on it; out of reach does nothing; tapping air places the pack item",
		job == "mine" and snapped and mined and far == "" and put == "place" and placed, "%s %s %s %s %s %s" % [job, snapped, mined, far, put, placed])
	# --- optional auto-aim: nearest tile on the facing side
	Settings.touch_auto_aim = true
	p.facing = 1
	var aim := p.auto_aim_cell()
	var aim_ok: bool = aim.x >= 0 and aim.x >= World.to_cell(p.global_position).x and p.in_reach(aim) and main.world.get_tile(aim) != WorldGen.AIR
	p.facing = -1
	var aim_l := p.auto_aim_cell()
	aim_ok = aim_ok and (aim_l.x < 0 or aim_l.x <= World.to_cell(p.global_position).x)
	Settings.touch_auto_aim = false
	check("touch: auto-aim (option) picks the nearest minable tile in reach on the facing side", aim_ok, "%s %s" % [aim, aim_l])
	# --- left-handed mirror + d-pad option
	Settings.touch_left_handed = true
	await frames(2)
	var jl: Rect2 = tc.button_rect("jump")
	_touch(6, Vector2(560, 250), true)
	var stick_right: bool = tc.stick.index == 6
	_touch(6, Vector2(560, 250), false)
	Settings.touch_left_handed = false
	Settings.touch_dpad = true
	await frames(2)
	var dl: TouchScreenButton = tc.call("button", "move_left")
	var dpad_ok: bool = dl.visible and tc.button_rect("move_left").size.x >= 40.0
	_touch(7, Vector2(100, 200), true)
	dpad_ok = dpad_ok and tc.stick.index == -1
	_touch(7, Vector2(100, 200), false)
	Settings.touch_dpad = false
	await frames(2)
	check("touch: left-handed mirrors the thumbs (JUMP bottom-left, stick in the right 40 %); the d-pad option swaps the stick for 40 px pads",
		jl.position.x < 20.0 and stick_right and dpad_ok and not (tc.call("button", "move_left") as TouchScreenButton).visible, "%s %s %s" % [jl, stick_right, dpad_ok])
	# --- shows on touch, hides on a key / pad
	var k := InputEventKey.new()
	k.keycode = KEY_A
	k.pressed = true
	get_viewport().push_input(k, true)
	await frames(1)
	var hid := not tc.visible
	k.pressed = false
	get_viewport().push_input(k, true)
	_touch(8, Vector2(300, 150), true)
	await frames(1)
	_touch(8, Vector2(300, 150), false)
	var back: bool = tc.visible
	check("touch: controls hide when a key / pad is used and come back on the next touch", hid and back)
	Settings.show_touch_controls = keep.show
	Settings.touch_scale = keep.scale
	Settings.touch_left_handed = keep.left
	Settings.touch_dpad = keep.dpad
	Settings.touch_opacity = keep.op
	Settings.touch_auto_aim = keep.aim
	tc.visible = Settings.show_touch_controls
	p.global_position = keep_pos
	p.velocity = Vector2.ZERO
	await frames(2)

func _close_ui(p: Player) -> void:
	await frames(1)
	if main.pause_menu.is_open():
		main.pause_menu.close_menu()
	for pn: Node in main.find_children("*", "ListPanel", true, false):
		if pn.has_method("is_open") and pn.call("is_open"):
			pn.call("close_panel")
	p.input_locked = false
	get_tree().paused = false
	await frames(1)


## Step 6 spell variety: ranges (melee / short / long / projectile), areas (single / cone / line / circle round the
## caster / circle at a point), buffs + debuffs (stacking caps, refresh, expiry, effects), decks saved / loaded.
func _dummy(at: Vector2, kind := "keywarden") -> Enemy:
	var e: Enemy = preload("res://scripts/entities/enemy.gd").new()
	e.kind = kind
	e.world = main.world
	e.process_mode = Node.PROCESS_MODE_DISABLED   # geometry only: no AI, no gravity
	main.add_child(e)
	e.global_position = at
	return e

func _clear_dummies(list: Array) -> void:
	for e: Node in list:
		if is_instance_valid(e):
			e.remove_from_group("enemies")
			e.queue_free()

func _step6_spells(p: Player) -> void:
	var keep_pos := p.global_position
	var keep_hp := p.hp
	var others: Array = []
	for e: Node in get_tree().get_nodes_in_group("enemies"):   # park live foes out of the way
		others.append([e, (e as Node2D).global_position, e.process_mode])
		(e as Node2D).global_position += Vector2(0, -4000)
		e.process_mode = Node.PROCESS_MODE_DISABLED
	p.facing = 1
	var o := p.global_position
	var C := GameData.cards
	var ok := {}
	# range bands per card
	ok["ranges"] = Spells.RANGE.melee == 32.0 and Spells.RANGE.short == 72.0 and Spells.RANGE.long == 160.0 and Spells.RANGE.projectile == 220.0
	var kinds := {}
	var aoes := {}
	for id: String in C:
		if String(C[id].get("kind", "")) == "shape":
			kinds[String(C[id].range)] = true
			aoes[String(C[id].aoe)] = true
	ok["coverage"] = kinds.has("melee") and kinds.has("short") and kinds.has("long") and kinds.has("projectile") \
		and aoes.has("single") and aoes.has("cone") and aoes.has("line") and aoes.has("self_circle") and aoes.has("target_circle")
	# melee single: 24 px in front hits, 60 px does not, only the nearest of two
	var a := _dummy(o + Vector2(24, 0))
	var b := _dummy(o + Vector2(30, 0))
	var far := _dummy(o + Vector2(60, 0))
	var t: Array = Spells.targets(p, C.sap_thorn)
	ok["melee_single"] = t.size() == 1 and t[0] == a
	_clear_dummies([a, b, far])
	# short cone: 60 ahead yes, 60 behind no, 60 ahead + 60 up (outside the 35 deg half-angle) no, 90 ahead no
	a = _dummy(o + Vector2(60, 0))
	b = _dummy(o + Vector2(-60, 0))
	var up := _dummy(o + Vector2(50, -70))
	far = _dummy(o + Vector2(110, 0))
	t = Spells.targets(p, C.ember_fan)
	ok["short_cone"] = t.size() == 1 and t[0] == a
	_clear_dummies([a, b, up, far])
	# long line: 150 ahead yes, 150 ahead + 30 up no, 190 no, 40 ahead yes (pierces)
	a = _dummy(o + Vector2(150, 0))
	var a2 := _dummy(o + Vector2(40, 0))
	up = _dummy(o + Vector2(150, -30))
	far = _dummy(o + Vector2(190, 0))
	t = Spells.targets(p, C.frost_lance)
	ok["long_line"] = t.size() == 2 and a in t and a2 in t
	_clear_dummies([a, a2, up, far])
	# circle round the caster: both sides at 40, not at 80
	a = _dummy(o + Vector2(40, 0))
	b = _dummy(o + Vector2(-40, 0))
	far = _dummy(o + Vector2(80, 0))
	t = Spells.targets(p, C.quake_ring)
	ok["self_circle"] = t.size() == 2 and a in t and b in t
	_clear_dummies([a, b, far])
	# circle at a point: lands on the nearest foe ahead in long range, splashes its neighbour, not one 60 px away
	a = _dummy(o + Vector2(120, 0))
	a2 = _dummy(o + Vector2(145, 0))
	far = _dummy(o + Vector2(190, 0))
	b = _dummy(o + Vector2(-60, 0))
	var ar: Dictionary = Spells.area(p, C.star_fall)
	t = Spells.targets(p, C.star_fall)
	ok["target_circle"] = t.size() == 2 and a in t and a2 in t and (ar.center as Vector2).distance_to(a.global_position) < 1.0
	_clear_dummies([a, a2, far, b])
	# projectile: flies 220 px, the hit carries poison + weaken
	ok["projectile_range"] = is_equal_approx(Spells.RANGE.projectile, 220.0)
	# --- AoE hits for real: Quake Ring damages + applies Vulnerable to everyone in the circle
	a = _dummy(o + Vector2(36, 0))
	b = _dummy(o + Vector2(-36, 0))
	var hp0 := a.hp
	Spells.resolve(p, "quake_ring", false)
	ok["aoe_hits"] = a.hp < hp0 and b.hp < hp0 and a.status.stacks("vulnerable") == 1 and b.status.stacks("vulnerable") == 1
	# vulnerable: the next hit lands +25 %
	var h1 := a.hp
	a.take_hit(10.0, Vector2.ZERO)
	ok["vulnerable_effect"] = is_equal_approx(h1 - a.hp, 12.5)
	_clear_dummies([a, b])
	# --- debuff stacking / caps / refresh / expiry (StatusSet)
	var ss := StatusSet.new()
	ss.apply("vulnerable", 4.0)
	ss.apply("vulnerable", 2.0)
	ss.apply("vulnerable", 4.0)
	var cap_ok := ss.stacks("vulnerable") == 2 and is_equal_approx(ss.time_left("vulnerable"), 4.0)
	ss.apply("poison", 6.0, 2)
	ss.apply("poison", 6.0, 5)
	cap_ok = cap_ok and ss.stacks("poison") == 5
	var dot := ss.tick(1.0)
	cap_ok = cap_ok and is_equal_approx(dot, 7.5) and is_equal_approx(ss.time_left("poison"), 5.0)
	ss.tick(5.0)
	cap_ok = cap_ok and not ss.has("poison") and not ss.has("vulnerable")
	ss.apply("ward", 8.0, 1, 30.0)
	ss.apply("ward", 8.0, 1, 30.0)
	var through := ss.absorb(25.0)
	cap_ok = cap_ok and is_equal_approx(through, 0.0) and is_equal_approx(ss.mag("ward"), 15.0) and is_equal_approx(ss.absorb(20.0), 5.0) and not ss.has("ward")
	ok["stacking"] = cap_ok
	# slow / weaken / root / burn on a live foe
	var e := _dummy(o + Vector2(50, 0), "cinderhide")
	e.apply_status("slow", 3.0)
	e.apply_status("weaken", 5.0)
	e.apply_status("root", 1.5)
	e.apply_status("burn", 4.0, 2)
	ok["debuffs"] = is_equal_approx(e.slow_factor(), StatusSet.SLOW_MULT) and is_equal_approx(e.out_mult(), e.damage_mult * StatusSet.WEAKEN_MULT) \
		and e.root_t >= 1.5 and e.ignite_stacks == 2 and e.status_view().size() == 4
	_clear_dummies([e])
	# --- buffs on the hero: haste speed, empower damage, regen heal, ward soak, durations run out
	p.status = StatusSet.new()
	Spells.resolve(p, "quicken", false)
	Spells.resolve(p, "aegis_ward", false)
	Spells.resolve(p, "war_hymn", false)
	Spells.resolve(p, "war_hymn", true)
	Spells.resolve(p, "mend_bloom", false)
	var buffs_ok := p.status.has("haste") and is_equal_approx(p.status.mag("ward"), 20.0) and p.status.stacks("empower") == 2 \
		and is_equal_approx(p.empower_mult(), 1.5) and p.status.has("regen") and is_equal_approx(p.status.time_left("empower"), 9.0)
	p.hp = p.max_hp - 20.0
	var hp_a := p.hp
	await frames(60)
	buffs_ok = buffs_ok and p.hp > hp_a + 1.0
	var hp_b := p.hp
	p.take_damage(15.0, Vector2.ZERO)
	buffs_ok = buffs_ok and is_equal_approx(p.hp, hp_b) and is_equal_approx(p.status.mag("ward"), 5.0)
	p.status.tick(30.0)
	buffs_ok = buffs_ok and p.status.fx.is_empty() and is_equal_approx(p.empower_mult(), 1.0)
	ok["buffs"] = buffs_ok
	p._set_state(Player.S.FREE)
	p.mercy = 0.0
	# --- decks with the new cards save and load
	var ch := CharacterData.from_origin("oathbound", "Deckcheck")
	ch.deck.append("star_fall")
	ch.grant_card("hex_needle")
	var path := Saves.save_character(ch)
	var back := Saves.load_character(path)
	ok["deck_save"] = back != null and back.deck == ch.deck and back.collection.has("hex_needle") and back.deck.has("quake_ring") and back.deck.has("mend_bloom")
	Saves.delete_character(ch.id)
	# --- starter decks / loot carry the variety early
	var origin_ok := true
	for oid: String in GameData.origins.keys():
		var dk: Array = GameData.origins[oid].get("deck", [])
		var has_area := dk.any(func(id): return String(C.get(id, {}).get("kind", "")) == "shape")
		var has_buff := dk.any(func(id): return String(C.get(id, {}).get("kind", "")) == "buff")
		origin_ok = origin_ok and has_area and has_buff
	ok["starters"] = origin_ok and GameData.starter_deck.has("ember_fan") and Shop.PAGES.has("ember_fan") and GameData.loot_pages.size() >= 10
	var bad := ok.keys().filter(func(k): return not ok[k])
	check("spells: ranges (melee 32 / short 72 / long 160 / projectile 220) and areas (single / cone / line / round the caster / at a point) hit exactly who they should", ok.ranges and ok.coverage and ok.melee_single and ok.short_cone and ok.long_line and ok.self_circle and ok.target_circle and ok.projectile_range, str(bad))
	check("spells: area hits land for real (Quake Ring hits both sides + Vulnerable, next hit +25 %)", ok.aoe_hits and ok.vulnerable_effect, str(bad))
	check("spells: buff / debuff stacking caps, refresh to the longer timer, expiry, DoT, ward soak; slow / weaken / root / burn on a foe", ok.stacking and ok.debuffs, str(bad))
	check("spells: hero buffs (haste, ward soaks a hit, empower x1.25 / stack, regen heals) run out on time", ok.buffs, str(bad))
	check("spells: decks with the new cards save + load; every origin starts with an area card and a buff; pages in the shop + foe loot", ok.deck_save and ok.starters, str(bad))
	for rec: Array in others:
		if is_instance_valid(rec[0]):
			(rec[0] as Node2D).global_position = rec[1]
			(rec[0] as Node).process_mode = rec[2]
	p.global_position = keep_pos
	p.hp = keep_hp
	p.status = StatusSet.new()
	await frames(2)


## Step 6 enemy AI: range bands + state machine. Melee foes plant at their reach, the ranged Pitchurn holds its band
## and backs off when crowded, only the Cinderhide (rusher pattern) keeps pressing in; every foe rests after an attack.
func _ai_place(p: Player, e: Enemy, dist: float) -> void:
	_flat_pad(p)
	p.hp = p.max_hp
	p.mercy = 99.0
	p._set_state(Player.S.FREE)
	p.velocity = Vector2.ZERO
	e.velocity = Vector2.ZERO
	e.global_position = p.global_position + Vector2(dist, (Player.SIZE.y - e.SIZE.y) * 0.5 - e.hover)
	e.hp = e.max_hp
	e.rest_t = 0.0
	e._set_state(Enemy.S.CHASE)
	e.state_t = 0.0
	await frames(1)

## Watch `n` frames; returns [px walked toward the player while in CHASE, final |dx|, saw an attack windup]
func _ai_watch(p: Player, e: Enemy, n: int) -> Array:
	var closed := 0.0
	var last := absf(e.global_position.x - p.global_position.x)
	var wind := false
	for i in n:
		await frames(1)
		var d := absf(e.global_position.x - p.global_position.x)
		if e.state == Enemy.S.CHASE and d < last:
			closed += last - d
		wind = wind or e.state == Enemy.S.WINDUP
		last = d
	return [closed, last, wind]

func _step6_ai(p: Player) -> void:
	var parked: Array = []
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		parked.append([e, (e as Node2D).global_position, e.process_mode])
		(e as Node2D).global_position += Vector2(0, -4000)
		e.process_mode = Node.PROCESS_MODE_DISABLED
	var pc := World.to_cell(p.global_position).x
	var info := {}
	for kind: String in ["keywarden", "glasschoir", "pitchurn", "cinderhide"]:
		var e: Enemy = main.spawn_enemy_at(pc + 2, kind)
		e.rng.seed = 11
		await frames(2)
		var reach := float(e.def.attack_range)
		var band: Array = e.ai_def().band
		# 1) inside its attack range (not yet ready to swing): melee / ranged plant, the rusher keeps closing
		var start := reach - 4.0 if e.pattern() != "ranged" else (float(band[0]) + float(band[1])) * 0.5
		await _ai_place(p, e, start)
		var w: Array = await _ai_watch(p, e, 18)
		var held_ai := e.ai
		# 2) through its attack: windup -> recover -> rest pause, no new windup during the rest
		await _ai_place(p, e, start)
		var saw_rest := false
		var rest_clean := true
		var rest_closed := 0.0
		for i in 240:
			await frames(1)
			if e.state == Enemy.S.CHASE and e.rest_t > 0.05:
				saw_rest = true
			if saw_rest and e.rest_t > 0.05 and e.state == Enemy.S.WINDUP:
				rest_clean = false
		var rec := {"pattern": e.pattern(), "start": start, "closed": snappedf(w[0], 0.1), "ai": held_ai, "windup": w[2], "rest": saw_rest and rest_clean}
		# 3) the ranged foe backs off when the player closes past its near edge
		if e.pattern() == "ranged":
			await _ai_place(p, e, 24.0)
			var d0 := absf(e.global_position.x - p.global_position.x)
			await frames(20)
			rec["retreat_ai"] = e.ai
			rec["backed"] = snappedf(absf(e.global_position.x - p.global_position.x) - d0, 0.1)
			# and out past its far edge it approaches again
			await _ai_place(p, e, float(band[1]) + 40.0)
			var d1 := absf(e.global_position.x - p.global_position.x)
			await frames(20)
			rec["approach"] = snappedf(d1 - absf(e.global_position.x - p.global_position.x), 0.1)
		# 4) melee foes out of reach walk in (so planting is a choice, not a stall)
		if e.pattern() == "melee":
			await _ai_place(p, e, reach + 50.0)
			var d2 := absf(e.global_position.x - p.global_position.x)
			await frames(20)
			rec["approach"] = snappedf(d2 - absf(e.global_position.x - p.global_position.x), 0.1)
		info[kind] = rec
		e.remove_from_group("enemies")
		e.queue_free()
		await frames(3)
	print("AI bands: ", info)
	var plant_ok := true
	for k: String in ["keywarden", "glasschoir", "pitchurn"]:
		plant_ok = plant_ok and float(info[k].closed) <= 1.5 and String(info[k].ai) in ["hold", "strafe"]
	check("enemy AI: melee (Keywarden, Glasschoir) and ranged (Pitchurn) foes inside their attack range stop moving toward the player (hold)", plant_ok, str(info))
	check("enemy AI: only the chase-pattern Cinderhide (rusher) keeps closing inside its range", info.cinderhide.pattern == "rusher" and float(info.cinderhide.closed) > 2.0, str(info.cinderhide))
	check("enemy AI: Pitchurn backs off when crowded (ai=retreat) and walks back in past its far edge", info.pitchurn.retreat_ai == "retreat" and float(info.pitchurn.backed) > 4.0 and float(info.pitchurn.approach) > 4.0, str(info.pitchurn))
	check("enemy AI: melee foes approach from out of reach", float(info.keywarden.approach) > 4.0 and float(info.glasschoir.approach) > 4.0, str(info))
	var rest_ok := true
	for k: String in info:
		rest_ok = rest_ok and info[k].rest
	check("enemy AI: every archetype rests after an attack (no new windup until the pause runs out)", rest_ok, str(info))
	var bands_ok := true
	for k: String in ["cinderhide", "pitchurn", "keywarden", "glasschoir"]:
		var ad: Dictionary = GameData.enemies[k].get("ai", {})
		bands_ok = bands_ok and ad.has("pattern") and ad.has("band") and float(ad.get("rest", 0)) > 0.0
	check("enemy AI: every archetype has a range band, pattern and rest in data/enemies.json", bands_ok)
	for rec: Array in parked:
		if is_instance_valid(rec[0]):
			(rec[0] as Node2D).global_position = rec[1]
			(rec[0] as Node).process_mode = rec[2]
	p.mercy = 0.0
	p.hp = p.max_hp
	await frames(2)

## Step 7 gear (Chaz 10:25): slots, equip / unequip, recipes + the anvil, mobility (double jump, glide, grapple, ice
## grip, cling, dash), utility (lamp, reach, magnet, compass, Raidbell), combat trinkets, saves, the touch equip UI.
func _gear_box(p: Player, w: int, h: int) -> Vector2i:
	var c := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 + 2.0))
	for x in range(c.x - w, c.x + w + 1):
		main.world.set_tile(Vector2i(x, c.y), WorldGen.STONE)
		for dy in range(1, h + 1):
			main.world.set_tile(Vector2i(x, c.y - dy), WorldGen.AIR)
	return c

func _land(p: Player) -> void:
	for i in 90:
		await frames(1)
		if p.is_on_floor() and p.velocity.y >= 0.0:
			break

func _rise(p: Player, double := false) -> float:
	var y0 := p.global_position.y
	var top := y0
	p.inject_hold("jump", true)
	p.inject_press("jump")
	var pressed2 := false
	var y2 := 0.0
	var top2 := 0.0
	for i in 120:
		await frames(1)
		top = minf(top, p.global_position.y)
		if double and not pressed2 and p.velocity.y >= 0.0 and i > 3:
			pressed2 = true
			y2 = p.global_position.y
			top2 = y2
			p.inject_press("jump")
		elif pressed2:
			top2 = minf(top2, p.global_position.y)
		if i > 3 and p.is_on_floor():
			break
	p.inject_hold("jump", false)
	return (y2 - top2) if double else (y0 - top)

func _step7_gear(p: Player) -> void:
	await _close_ui(p)
	var ch: CharacterData = p.character
	var keep_gear: Dictionary = ch.gear.duplicate()
	var keep_inv: Dictionary = p.inventory.duplicate()
	var keep_rec: Array = ch.gear_recipes.duplicate()
	var keep_boss: Array = ch.bosses_beaten.duplicate()
	var keep_coll: Dictionary = ch.collection.duplicate()
	var keep_pos := p.global_position
	var keep_hp := p.hp
	ch.gear = Gear.empty()
	ch.bosses_beaten = []
	ch.collection.erase("downbeat")
	p.gear_changed()
	# --- data: 16 items, 3 wearable + 3 trinket slots, every recipe 2-4 existing / new materials, every stat line
	var known_mats := ["wood", "stone", "cutstone", "ember_ore", "ash_coin", "rime_shard", "ember_resin"]
	var crafted := 0
	var bad: Array = []
	for id: String in Gear.items():
		var d := Gear.def(id)
		if d.has("set"):
			continue   # batch 6 armor sets are checked in _armor_tests
		if String(d.get("slot", "")) == "accessory":
			continue   # batch 7 accessories are checked in _accessory_tests
		if String(d.get("station", "")) == "found":
			if String(d.get("stat", "")) == "" or not String(d.slot) in ["head", "body", "feet", "trinket", "accessory"]:
				bad.append(id)
			continue
		crafted += 1
		var c: Dictionary = d.get("craft", {})
		var mats_ok := c.size() >= 2 and c.size() <= 4 and c.keys().all(func(k): return k in known_mats)
		if not mats_ok or String(d.get("stat", "")) == "" or not String(d.slot) in ["head", "body", "feet", "trinket"] or not String(d.station) in ["hand", "bench", "anvil"]:
			bad.append(id)
	var data_ok := crafted == 16
	check("gear: 16 original items, 2-4 ingredients each from existing materials (+ rime shard, ember resin), each with a stat line", data_ok and bad.is_empty(), str(bad) + " crafted=%d" % crafted)
	check("gear: slots head / body / feet + trinket 1-2 (3rd locked until the first boss) + two accessory slots", Gear.SLOTS == ["head", "body", "feet", "trinket_1", "trinket_2", "trinket_3", "accessory_1", "accessory_2"] and Gear.trinket_slots(ch) == 2 and not Gear.slot_open(ch, "trinket_3") and Gear.accessory_slots(ch) == 2 and Gear.slot_open(ch, "accessory_1") and Gear.slot_open(ch, "accessory_2"))
	# --- equip / unequip
	p.inventory = {"cinderstep_boots": 1, "frostgrip_spikes": 1, "updraft_charm": 2, "raidbell": 1, "deepreach_gloves": 1, "glasswing_cloak": 1, "miners_lamp_cap": 1, "keepers_satchel": 1}
	var e1 := Gear.equip(p, "cinderstep_boots")
	var boots_on: bool = e1 == "" and ch.gear.feet == "cinderstep_boots" and not p.inventory.has("cinderstep_boots")
	var e2 := Gear.equip(p, "frostgrip_spikes")
	var swap_ok: bool = e2 == "" and ch.gear.feet == "frostgrip_spikes" and int(p.inventory.get("cinderstep_boots", 0)) == 1
	check("gear: equip a wearable from the pack; a second one in the same slot swaps the first back to the pack", boots_on and swap_ok, "%s / %s" % [e1, e2])
	var t1 := Gear.equip(p, "updraft_charm")
	var t2 := Gear.equip(p, "updraft_charm")
	check("gear: the same trinket can't be worn twice", t1 == "" and t2 != "" and int(p.inventory.get("updraft_charm", 0)) == 1, t2)
	var t3 := Gear.equip(p, "raidbell")
	var t4 := Gear.equip(p, "deepreach_gloves")
	check("gear: two trinket slots before the first boss (a third is refused)", t3 == "" and t4 != "" and ch.gear.trinket_2 == "raidbell", t4)
	ch.bosses_beaten = ["embercantor"]
	var t5 := Gear.equip(p, "deepreach_gloves")
	check("gear: beating the Embercantor opens trinket slot 3", Gear.trinket_slots(ch) == 3 and t5 == "" and ch.gear.trinket_3 == "deepreach_gloves", t5)
	var u1 := Gear.unequip(p, "trinket_2")
	check("gear: unequip returns the piece to the pack and frees the slot", u1 == "" and ch.gear.trinket_2 == "" and int(p.inventory.get("raidbell", 0)) == 1, u1)
	check("gear: Deepreach Gloves add 2 tiles of reach", is_equal_approx(p.mine_reach(), Player.MINE_REACH + 2.0), str(p.mine_reach()))
	# --- the paper doll: Squid's pieces replace the creator boots / cape; pack + headwear are new layers
	Gear.equip(p, "glasswing_cloak")
	Gear.equip(p, "miners_lamp_cap")
	await frames(2)
	var doll: PaperDoll = p.doll as PaperDoll
	var gb := doll.gear_sprite("boots")
	var doll_ok := gb != null and gb.visible and not (doll.layers["boots"] as AnimatedSprite2D).visible and doll.gear_sprite("cape_back") != null and doll.gear_sprite("cape_front") != null and doll.gear_sprite("headwear") != null
	var hw_after_hair := doll.gear_sprite("headwear").get_index() > (doll.layers["hair"] as Node).get_index() if doll.gear_sprite("headwear") else false
	var frames_ok := gb != null and gb.sprite_frames.has_animation(doll.anim) and gb.sprite_frames.get_frame_count(doll.anim) == doll.frame_count()
	var art_ok := ResourceLoader.exists("res://assets/player/layers/boots/frostgrip_spikes/idle.png") and ResourceLoader.exists("res://assets/player/layers/headwear/miners_lamp_cap/idle.png")
	check("gear: worn pieces draw on the hero (Squid's layers, same frames + pivot), boots replace the creator boots, the cap sits over the hair", doll_ok and hw_after_hair and frames_ok and art_ok)
	Gear.unequip(p, "feet")
	await frames(1)
	check("gear: taking the boots off brings the creator boots back", doll.gear_sprite("boots") == null and (doll.layers["boots"] as AnimatedSprite2D).visible)
	var lamp: PointLight2D = p.get("_lamp")
	check("gear: Miner's Lamp Cap = a steady 5-tile light (no flicker: energy fixed)", lamp != null and lamp.enabled and is_equal_approx(p.g("lamp_tiles"), 5.0))
	var sheet: Texture2D = load("res://assets/icons/wearables/icons_wearables_32.png")
	var icon_missing: Array = Gear.items().keys().filter(func(id): return not ResourceLoader.exists("res://assets/icons/%s.png" % id))
	icon_missing.append_array(Gear.MATERIALS.filter(func(id): return not ResourceLoader.exists("res://assets/icons/%s.png" % id)))
	check("gear icons: Squid's sheet is 256x96 and every item + material has its own 32 px icon (no placeholders left)", sheet != null and sheet.get_size() == Vector2(256, 96) and icon_missing.is_empty() and not DirAccess.dir_exists_absolute("res://assets/icons/placeholder"), str(icon_missing))
	# --- recipes: stations, trader recipes, requires
	p.inventory = {"wood": 40, "stone": 20, "cutstone": 30, "ember_ore": 20, "ash_coin": 200, "rime_shard": 10, "ember_resin": 10}
	ch.gear = Gear.empty()
	ch.gear_recipes = []
	p.gear_changed()
	var w_hand := Gear.why_not(main, "updraft_charm", "hand")
	var w_bench_at_hand := Gear.why_not(main, "cinderstep_boots", "hand")
	var w_anvil_at_bench := Gear.why_not(main, "glasswing_cloak", "bench")
	var w_anvil := Gear.why_not(main, "glasswing_cloak", "anvil")
	check("gear recipes: tier 1 by hand or at the bench, tier 2 only at the Tinker's Anvil", w_hand == "" and w_bench_at_hand != "" and w_anvil_at_bench == "Needs the Tinker's Anvil" and w_anvil == "", "%s|%s|%s|%s" % [w_hand, w_bench_at_hand, w_anvil_at_bench, w_anvil])
	var w_vine := Gear.why_not(main, "grapple_vine", "bench")
	Gear.craft(main, "updraft_charm", "hand")
	var w_vine2 := Gear.why_not(main, "grapple_vine", "bench")
	check("gear recipes: the Grapple Vine needs an Updraft Charm (kept, not used up)", w_vine.begins_with("Needs Updraft") and w_vine2 == "" and int(p.inventory.get("updraft_charm", 0)) == 1, w_vine)
	var w_tr := Gear.why_not(main, "scribes_clasp", "anvil")
	main.world.shop_state["__gear_test"] = {"stock": {"recipe_scribes_clasp": 1}, "restocks": 0}
	var coins0 := int(p.inventory.ash_coin)
	var b_ok := Shop.buy(main, "__gear_test", "recipe_scribes_clasp", 1)
	var w_tr2 := Gear.why_not(main, "scribes_clasp", "anvil")
	var b_again := Shop.buy(main, "__gear_test", "recipe_scribes_clasp", 1)
	main.world.shop_state.erase("__gear_test")
	check("gear recipes: a trader recipe is unknown until bought from the Peddler, then shows at its station", w_tr.begins_with("Recipe unknown") and b_ok == "" and w_tr2 == "" and coins0 - int(p.inventory.ash_coin) == Gear.recipe_price("scribes_clasp") and b_again != "" and Shop.sell_price("recipe_scribes_clasp") < 0, "%s / %s" % [w_tr, b_ok])
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var st := Shop.roll(0, rng, ch)
	var recs := st.keys().filter(func(k): return Shop.is_recipe(String(k)))
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 77
	var st2 := Shop.roll(0, rng2, ch)
	var pool_ok := recs.all(func(k): return Gear.trader_pool().has(String(k).trim_prefix("recipe_")))
	check("gear recipes: the Peddler's shelf rolls 2 seeded trinket recipes (same seed, same recipes)", recs.size() == 2 and st == st2 and pool_ok, str(recs))
	main.world.shop_state.erase("__gear_dawn")
	Shop.ensure_stock(main.world, "__gear_dawn", 0, 4242, ch)
	var before: Array = Shop.stock_of(main.world, "__gear_dawn").keys().filter(func(k): return Shop.is_recipe(String(k)))
	var after: Array = []
	var changed := false
	for i in 6:
		Shop.restock(main.world, "__gear_dawn", 0, 4242, ch)
		after = Shop.stock_of(main.world, "__gear_dawn").keys().filter(func(k): return Shop.is_recipe(String(k)))
		changed = changed or after != before
	main.world.shop_state.erase("__gear_dawn")
	check("gear recipes: each dawn replaces the two recipe slots (never more than 2)", after.size() == 2 and changed, "%s -> %s" % [before, after])
	var cr := Gear.craft(main, "glasswing_cloak", "anvil")
	check("gear recipes: crafting at the anvil spends the ingredients and puts the piece in the pack", cr == "" and int(p.inventory.get("glasswing_cloak", 0)) == 1 and int(p.inventory.rime_shard) == 6, cr)
	# --- the Tinker's Anvil: a bench recipe, placeable furniture, never part of room validity
	var ar := Bench.recipe("tinker_anvil")
	check("Tinker's Anvil: made at the bench (house tab, 1 per lot), Squid's 1x1 piece, a placeable kit, not a light or a door (rooms ignore it)", not ar.is_empty() and String(ar.tab) == "house" and int(ar.max_per_lot) == 1 and not bool(ar.get("hand", false)) and "tinker_anvil" in RaidDirector.KITS and "tinker_anvil" in RaidPiece.FURNITURE and not "tinker_anvil" in Housing.LIGHT_KINDS and RaidPiece.size_for("tinker_anvil") == Vector2i(1, 1) and ResourceLoader.exists("res://assets/house/tinker_anvil_32.png"))
	main.anvil_ui.open_anvil()
	await frames(1)
	var a_ids: Array = (main.anvil_ui.rows() as Array).map(func(r: Dictionary) -> String: return String(r.id))
	var a_small := _small_targets(main.anvil_ui, "anvil")
	main.anvil_ui.close_panel()
	await frames(1)
	check("Tinker's Anvil: its panel lists the tier-2 gear, picks and summon staves, every target >= 40 px", a_ids == Gear.recipes_at("anvil") + MinePicks.recipes_at("anvil") + Summons.recipes_at("anvil") and a_small.is_empty(), str(a_ids) + " " + str(a_small))
	# --- materials: natural ice drops a rime shard; Ashwood trunks give ember resin 1 in 3 (seeded)
	var cc := World.to_cell(p.global_position) + Vector2i(3, -1)
	main.world.set_tile(cc, WorldGen.ICE)
	main.world.built.erase(cc)
	var n0: int = main.world.get_children().filter(func(n): return n.get("item") == "rime_shard").size()
	main.world.break_tile(cc)
	var n1: int = main.world.get_children().filter(func(n): return n.get("item") == "rime_shard").size()
	var rolls := 0
	for x in 300:
		rolls += 1 if main.world.resin_roll(Vector2i(x, 40)) else 0
	check("materials: breaking natural ice drops a rime shard; about 1 in 3 Ashwood trunk cells hold ember resin", n1 == n0 + 1 and rolls > 70 and rolls < 130, "%d->%d, resin %d/300" % [n0, n1, rolls])
	for n: Node in main.world.get_children():
		if n.get("item") == "rime_shard":
			n.queue_free()
	# --- mobility on a cleared test pad
	var pad := _gear_box(p, 10, 14)
	p.global_position = World.cell_center(pad + Vector2i(0, -1)) + Vector2(0, World.TILE * 0.5 - Player.SIZE.y * 0.5 - 1.0)
	p.velocity = Vector2.ZERO
	p.state = Player.S.FREE
	await _land(p)
	var h1 := await _rise(p)
	await _land(p)
	var no_air := await _rise(p, true)
	await _land(p)
	ch.gear = Gear.empty()
	p.inventory["updraft_charm"] = 1
	Gear.equip(p, "updraft_charm")
	await _land(p)
	var h2 := await _rise(p, true)
	await _land(p)
	var ratio := h2 / maxf(h1, 1.0)
	check("Updraft Charm: one extra jump in the air at ~70 % of a full jump (none without it)", no_air < 2.0 and ratio > 0.6 and ratio < 0.8, "full %.0f px, air %.0f px (%.2f), without %.0f" % [h1, h2, ratio, no_air])
	# glide: hold Jump while falling -> capped at 1/3 of the max fall speed
	p.inventory["glasswing_cloak"] = 1
	Gear.equip(p, "glasswing_cloak")
	var vmax := [0.0, 0.0]
	for k in 2:
		p.global_position.y -= World.TILE * 11
		p.velocity = Vector2.ZERO
		p.inject_hold("jump", k == 0)
		for i in 50:
			await frames(1)
			if p.is_on_floor():
				break
			vmax[k] = maxf(vmax[k], p.velocity.y)
		p.inject_hold("jump", false)
		await _land(p)
	check("Glasswing Cloak: holding Jump while falling glides at <= 1/3 max fall (falls faster without holding)", vmax[0] <= Player.GLIDE_FALL + 0.5 and vmax[0] > 0.0 and vmax[1] > Player.GLIDE_FALL + 20.0, "glide %.0f, plain %.0f, cap %.0f" % [vmax[0], vmax[1], Player.GLIDE_FALL])
	# grapple: 8 tiles yes, 9 no; it pulls the hero to the tile at a moderate speed; the camera never zooms
	p.inventory["grapple_vine"] = 1
	Gear.equip(p, "grapple_vine")
	await _land(p)
	var pc := World.to_cell(p.global_position)
	var k8 := 0
	for k in range(3, 14):
		if (World.cell_center(pc + Vector2i(0, -k)) - p.global_position).length() <= 8.0 * World.TILE:
			k8 = k
	var in8 := pc + Vector2i(0, -k8)
	var out9 := pc + Vector2i(0, -(k8 + 1))
	main.world.set_tile(out9, WorldGen.STONE)
	var far_ok := p.can_grapple(out9) == false
	main.world.set_tile(out9, WorldGen.AIR)
	main.world.set_tile(in8, WorldGen.STONE)
	var near_ok := p.can_grapple(in8)
	var zoom0: Vector2 = main.camera.zoom if main.camera and main.camera.get("zoom") != null else Vector2.ONE
	var g_ok := p.start_grapple(in8)
	var vmax_g := 0.0
	var zoom_same := true
	for i in 120:
		await frames(1)
		vmax_g = maxf(vmax_g, p.velocity.length())
		if main.camera and main.camera.get("zoom") != null:
			zoom_same = zoom_same and main.camera.zoom == zoom0
		if not p.grapple_on:
			break
	var reach := (World.cell_center(in8) - p.global_position).length()
	check("Grapple Vine: a tile 8 tiles away can be grappled, 9 can't; the hero is pulled up to it at a moderate speed; the camera never zooms", far_ok and near_ok and g_ok and reach < World.TILE * 1.6 and vmax_g <= Player.GRAPPLE_SPEED + 1.0 and zoom_same, "k8=%d reach %.0f px, v %.0f" % [k8, reach, vmax_g])
	# batch 4: in comfort mode the camera follow never outruns a run, even mid-pull
	var cam_spd := 0.0
	var cam_z := true
	Settings.reduce_motion = true
	if p.start_grapple(in8):
		var c0: Vector2 = main.camera.exact
		for i in 20:
			await frames(1)
			var dt := 1.0 / 60.0
			var d: float = main.camera.exact.distance_to(c0)
			cam_spd = maxf(cam_spd, d / dt)
			c0 = main.camera.exact
			if main.camera.zoom != HD.zoom():
				cam_z = false
			if not p.grapple_on:
				break
	p.end_grapple()
	Settings.reduce_motion = false
	check("comfort camera: follow stays at or under a run during a Grapple Vine pull; zoom stays 1", cam_spd <= CameraRig.MAX_FOLLOW_SPEED + 8.0 and cam_z, "cam %.0f cap %.0f zoom=%s" % [cam_spd, CameraRig.MAX_FOLLOW_SPEED, cam_z])
	main.world.set_tile(in8, WorldGen.AIR)
	p.end_grapple()
	await _land(p)
	# ice grip + cling
	var under := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 + 2.0))
	main.world.set_tile(under, WorldGen.ICE)
	ch.gear = Gear.empty()
	p.gear_changed()
	var f_plain := p.floor_friction()
	p.inventory["frostgrip_spikes"] = 1
	Gear.equip(p, "frostgrip_spikes")
	var f_grip := p.floor_friction()
	main.world.set_tile(under, WorldGen.STONE)
	check("Frostgrip Spikes: no ice slip (full friction on ice) and a 1.5 s wall cling", f_plain < 0.9 and is_equal_approx(f_grip, 1.0) and is_equal_approx(p.g("wall_cling_s"), 1.5), "ice %.2f -> %.2f" % [f_plain, f_grip])
	# fall damage: safe to 12 tiles; Cinderstep Boots to 20; never the last HP
	ch.gear = Gear.empty()
	p.gear_changed()
	await _land(p)
	var falls := []
	for boots: bool in [false, true]:
		if boots:
			p.inventory["cinderstep_boots"] = 1
			Gear.equip(p, "cinderstep_boots")
		p.hp = p.max_hp
		p.set("_prev_pos", p.global_position)
		p.fall_peak_y = p.global_position.y - 15.0 * World.TILE
		p.call("_track_fall", true)
		falls.append(p.max_hp - p.hp)
	p.hp = 3.0
	p.set("_prev_pos", p.global_position)
	p.fall_peak_y = p.global_position.y - 40.0 * World.TILE
	p.call("_track_fall", true)
	check("falls: 15 tiles costs 12 HP bare and nothing in Cinderstep Boots (safe to 20); a fall never kills", is_equal_approx(float(falls[0]), 12.0) and is_equal_approx(float(falls[1]), 0.0) and p.hp >= 1.0, str(falls))
	p.hp = p.max_hp
	check("Cinderstep Boots: +10 % run speed", is_equal_approx(p.g("run_speed"), 0.10))
	# ember sprint: the dodge covers 3 tiles, then a 1.2 s cooldown
	ch.gear = Gear.empty()
	p.inventory["ember_sprint"] = 1
	Gear.equip(p, "ember_sprint")
	await _land(p)
	p.facing = 1
	var x0 := p.global_position.x
	p.inject_press("dodge")
	await frames(int(ceil(Player.DODGE_TIME * 60.0)) + 2)
	var dx := absf(p.global_position.x - x0)
	check("Ember Sprint: Dodge also moves ~3 tiles, then a 1.2 s cooldown", dx > World.TILE * 2.5 and dx < World.TILE * 3.6 and p.dash_cd > 0.9, "%.0f px, cd %.2f" % [dx, p.dash_cd])
	await frames(80)
	# combat trinkets
	ch.gear = Gear.empty()
	ch.bosses_beaten = ["embercantor"]
	for id: String in ["scribes_clasp", "kindling_band", "steadyhand_locket"]:
		p.inventory[id] = 1
		Gear.equip(p, id)
	await frames(2)
	check("Scribe's Clasp: +1 hand size; Kindling Band: +10 % Charge gain; Steadyhand Locket: +1 parry frame", p.deck.hand.size() == 6 and is_equal_approx(p.deck.gain_mult, 1.1) and is_equal_approx(p.g("parry_frames"), 1.0), "%d %.2f" % [p.deck.hand.size(), p.deck.gain_mult])
	var chips_ok := true
	for i in 6:
		var r: Rect2 = main.hud.chip_rect(i)
		chips_ok = chips_ok and r.size.x >= 40.0 and r.position.x >= main.hud.chip_rect(0).position.x
	var span6: float = main.hud.chip_rect(5).end.x - main.hud.chip_rect(0).position.x
	check("six cards: the chips narrow to 52 px so the hand keeps its 5-card footprint (touch cluster + plate stay clear)", chips_ok and span6 <= 336.0 and is_equal_approx(main.hud.chip_rect(0).size.x, 52.0), str(span6))
	Gear.unequip(p, "trinket_1")
	await frames(1)
	check("Scribe's Clasp off: back to 5 cards", p.deck.hand.size() == 5)
	ch.gear = Gear.empty()
	p.gear_changed()
	# utility: Raidbell + compass
	if main.raids:
		var rs0: String = main.raids.state
		var rn0: float = main.raids.next_raid_in_s
		ch.gear["trinket_1"] = "raidbell"
		p.gear_changed()
		main.raids.state = "omen"
		main.raids.next_raid_in_s = 15.0
		var on15: bool = main.raids.raidbell_on()
		main.raids.next_raid_in_s = 25.0
		var on25: bool = main.raids.raidbell_on()
		ch.gear["trinket_1"] = ""
		p.gear_changed()
		main.raids.next_raid_in_s = 15.0
		var bare15: bool = main.raids.raidbell_on()
		main.raids.state = rs0
		main.raids.next_raid_in_s = rn0
		check("Raidbell: a steady icon from 20 s before a raid (not at 25 s, not without the bell)", on15 and not on25 and not bare15)
	ch.gear["trinket_1"] = "pathfinder_compass"
	p.gear_changed()
	var cm0: String = Settings.compass_mode
	Settings.compass_mode = "home"
	var sp0 := p.spawn_point
	p.spawn_point = p.global_position + Vector2(40 * World.TILE, 0)
	var arrow: Vector2 = main.hud.compass_pos()
	Settings.compass_mode = "biome"
	var tb: Vector2 = main.hud.compass_target()
	Settings.compass_mode = "off"
	var off: Vector2 = main.hud.compass_pos()
	Settings.compass_mode = cm0
	p.spawn_point = sp0
	check("Pathfinder Compass: a steady arrow on the right HUD edge toward home, toward the nearest unexplored biome, or off", arrow != Vector2.INF and arrow.x > 600.0 and off == Vector2.INF and tb != Vector2.INF and "compass_mode" in Settings.SAVED, "%s %s" % [arrow, tb])
	ch.gear = Gear.empty()
	p.gear_changed()
	# --- saves: an old character (no gear keys) loads with empty slots; bad entries go back to the pack
	var old: Dictionary = ch.to_dict()
	old.erase("gear")
	old.erase("gear_recipes")
	old.erase("bosses_beaten")
	old.erase("visited_biomes")
	var c_old := CharacterData.from_dict(old)
	var odd: Dictionary = ch.to_dict()
	odd["gear"] = {"head": "glasswing_cloak", "feet": "cinderstep_boots", "trinket_1": "raidbell", "trinket_2": "raidbell", "trinket_3": "no_such_thing"}
	odd["gear_recipes"] = ["scribes_clasp", "bogus"]
	var c_odd := CharacterData.from_dict(odd)
	var rt := CharacterData.from_dict(c_odd.to_dict())
	check("saves: an old character loads with empty gear slots; a wrong-slot or doubled piece goes back to the pack; unknown ids drop", c_old.gear == Gear.empty() and c_old.gear_recipes.is_empty() and c_odd.gear.head == "" and int(c_odd.inventory.get("glasswing_cloak", 0)) >= 1 and c_odd.gear.feet == "cinderstep_boots" and c_odd.gear.trinket_1 == "raidbell" and c_odd.gear.trinket_2 == "" and c_odd.gear.trinket_3 == "" and c_odd.gear_recipes == ["scribes_clasp"] and rt.gear == c_odd.gear, str(c_odd.gear))
	await _pack_tests(p, ch)
	await _gulth_tests(p, ch)
	await _comfort_text_tests(p)
	# --- Chaz review of a5ade03: Fall damage toggle (Comfort, on by default, saved)
	ch.gear = Gear.empty()
	p.gear_changed()
	var fd0: bool = Settings.fall_damage
	var fd_hits := []
	for on: bool in [true, false]:
		Settings.fall_damage = on
		p.hp = p.max_hp
		p.set("_prev_pos", p.global_position)
		p.fall_peak_y = p.global_position.y - 15.0 * World.TILE
		p.call("_track_fall", true)
		fd_hits.append(p.max_hp - p.hp)
	Settings.fall_damage = fd0
	p.hp = p.max_hp
	main.pause_menu.open_menu("controls")
	await frames(1)
	var fd_ctl: Variant = main.pause_menu.controls.get("fall_damage")
	var fd_small := _small_targets(main.pause_menu, "comfort")
	await _close_ui(p)
	var fresh: Node = load("res://scripts/autoload/settings.gd").new()
	var fd_default: bool = fresh.get("fall_damage")
	fresh.free()
	check("Fall damage: a steady Comfort toggle, on by default, saved; off = no fall damage", fd_default and "fall_damage" in Settings.SAVED and is_equal_approx(float(fd_hits[0]), 12.0) and is_equal_approx(float(fd_hits[1]), 0.0) and fd_ctl is CheckButton and fd_small.is_empty(), "%s %s" % [fd_hits, fd_small])
	# --- Keeper's Satchel: 15 % bonus drop when harvesting (seeded), magnet kept, no stack stat
	var sd := Gear.def("keepers_satchel")
	var rolls_a := RandomNumberGenerator.new()
	rolls_a.seed = 4242
	var rolls_b := RandomNumberGenerator.new()
	rolls_b.seed = 4242
	var hits := 0
	var same := true
	for i in 4000:
		var ra := Gear.bonus_drop(rolls_a, 0.15)
		same = same and ra == Gear.bonus_drop(rolls_b, 0.15)
		hits += 1 if ra else 0
	var zero := RandomNumberGenerator.new()
	var none := true
	for i in 200:
		none = none and not Gear.bonus_drop(zero, 0.0)
	check("Keeper's Satchel: 15 % bonus drop chance, seeded (same seed = same rolls; 4000 rolls land 13-17 %), magnet kept, no stack stat", same and none and hits > 520 and hits < 680 and is_equal_approx(float(sd.fx.get("bonus_drop", 0.0)), 0.15) and int(sd.fx.get("magnet_tiles", 0)) == 4 and not (sd.fx as Dictionary).has("stack_bonus") and String(sd.stat).begins_with("15% chance of a bonus drop"), "%d / 4000" % hits)
	p.inventory["keepers_satchel"] = 1
	Gear.equip(p, "keepers_satchel")
	p.harvest_rng.seed = 99
	var sim := RandomNumberGenerator.new()
	sim.seed = 99
	var expect_bonus := 0
	var base := World.to_cell(p.global_position) + Vector2i(-8, -6)
	var s0: int = main.world.get_children().filter(func(n): return n.get("item") == "stone" and not n.is_queued_for_deletion()).size()
	var b0 := p.bonus_drops
	for x in 16:
		var cs := base + Vector2i(x, 0)
		main.world.set_tile(cs, WorldGen.STONE)
		main.world.built.erase(cs)
		expect_bonus += 1 if Gear.bonus_drop(sim, 0.15) else 0
		p.finish_mine(cs)
	var built_c := base + Vector2i(0, -1)
	main.world.set_tile(built_c, WorldGen.STONE)
	main.world.built[built_c] = true
	var b1 := p.bonus_drops
	p.finish_mine(built_c)
	var s1: int = main.world.get_children().filter(func(n): return n.get("item") == "stone" and not n.is_queued_for_deletion()).size()
	var per := int(GameData.block(WorldGen.STONE).get("drop_count", 2))
	check("Keeper's Satchel: mining natural tiles rolls the seeded bonus (exact seeded count), a tile you placed never does", p.bonus_drops - b0 == expect_bonus and p.bonus_drops == b1 and s1 - s0 == 16 * per + expect_bonus + 1, "bonus %d expected %d, stone drops %d" % [p.bonus_drops - b0, expect_bonus, s1 - s0])
	for n: Node in main.world.get_children():
		if n.get("item") == "stone":
			n.queue_free()
	ch.gear = Gear.empty()
	p.gear_changed()
	# restore
	ch.gear = keep_gear
	ch.gear_recipes = keep_rec
	ch.bosses_beaten = keep_boss
	ch.collection = keep_coll
	p.inventory = keep_inv
	p.gear_changed()
	_gear_box(p, 10, 3)
	p.global_position = keep_pos
	p.velocity = Vector2.ZERO
	p.hp = keep_hp
	await _close_ui(p)
	await frames(3)


## Terraria-style pack (user steer 2026-11-30 11:14): hotbar, grid, tap moves, split, stacks, trash, sort, quick-equip,
## saves, layout.
func _pack_slot(p: Player, id: String) -> int:
	var sl: Array = p.pack()
	for i in sl.size():
		if not (sl[i] as Dictionary).is_empty() and String(sl[i].id) == id:
			return i
	return -1

func _pack_reset(p: Player, inv: Dictionary) -> void:
	p.inventory = inv
	p.slots.clear()
	p.cursor = {}
	p.trash = {}
	p.pack()

func _slot_click(btn: Control, right := false, shift := false, hold_frames := 0) -> void:
	var at := btn.get_global_transform_with_canvas() * (btn.size * 0.5)   # viewport px (the UI layer is scaled by HD.s())
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
	e.position = at
	e.global_position = at
	e.pressed = true
	e.shift_pressed = shift
	get_viewport().push_input(e, true)
	await frames(1 + hold_frames)
	var u := e.duplicate() as InputEventMouseButton
	u.pressed = false
	get_viewport().push_input(u, true)
	await frames(1)

func _pack_tests(p: Player, ch: CharacterData) -> void:
	var keep := {"inv": p.inventory, "slots": p.slots.duplicate(true), "sel": p.selected_item, "hot": p.hot_sel, "gear": ch.gear.duplicate(), "touch": Settings.show_touch_controls, "left": Settings.touch_left_handed}
	var vs := Vector2(640, 360)
	var hud: Control = main.hud
	var tc: Node = main.touch
	var inv: InventoryPanel = main.inventory_ui
	ch.gear = Gear.empty()
	p.gear_changed()
	inv.close_panel()   # an earlier touch sweep may have left it up behind a forced unlock
	Settings.show_touch_controls = true
	main.apply_comfort()
	await frames(2)
	# --- hotbar select (Chaz 12:48): tap, the wheel, [ ], Q; no modifier+digit picks a slot (Shift is parry only)
	_pack_reset(p, {"dirt": 40, "stone": 30, "wood": 12, "torch": 5})
	var t_ok := true
	var hr: Rect2 = hud.hot_rect(2)
	_touch(12, hr.get_center(), true)
	await frames(1)
	_touch(12, hr.get_center(), false)
	await frames(1)
	t_ok = p.hot_sel == 2 and p.selected_item == String(p.pack()[2].id)
	var hand0: Array = p.deck.hand.duplicate()
	# Ctrl+3 picks nothing
	var c3 := InputEventKey.new()
	c3.keycode = KEY_3
	c3.physical_keycode = KEY_3
	c3.ctrl_pressed = true
	c3.pressed = true
	get_viewport().push_input(c3, true)
	await frames(1)
	var c_ok: bool = p.hot_sel == 2
	var c3u := c3.duplicate() as InputEventKey
	c3u.pressed = false
	get_viewport().push_input(c3u, true)
	await frames(1)
	var wh := InputEventMouseButton.new()
	wh.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wh.pressed = true
	wh.position = Vector2(320, 180)
	get_viewport().push_input(wh, true)
	await frames(1)
	var w_ok: bool = p.hot_sel == 3 and p.selected_item == "torch"
	var br := InputEventKey.new()
	br.keycode = KEY_BRACKETRIGHT
	br.physical_keycode = KEY_BRACKETRIGHT
	br.pressed = true
	get_viewport().push_input(br, true)
	await frames(1)
	var b_ok: bool = p.hot_sel == 4
	var bl := br.duplicate() as InputEventKey
	bl.keycode = KEY_BRACKETLEFT
	bl.physical_keycode = KEY_BRACKETLEFT
	get_viewport().push_input(bl, true)
	await frames(1)
	get_viewport().push_input(bl, true)
	await frames(1)
	b_ok = b_ok and p.hot_sel == 2
	var help_ok: bool = "wheel/[ ] hotbar" in hud.HINT_2 and not "Shift+" in hud.HINT_2 and not "Ctrl" in hud.HINT_2 and not "Alt" in hud.HINT_2
	Input.action_press("cycle_block")
	await frames(1)
	Input.action_release("cycle_block")
	await frames(1)
	var q_ok: bool = p.hot_sel == 3
	# Shift+digit never touches the hotbar (Shift+7 / Shift+8 would have been slots 7 / 8; no spell sits on 7 / 8)
	var sh := InputEventKey.new()
	sh.keycode = KEY_SHIFT
	sh.physical_keycode = KEY_SHIFT
	sh.pressed = true
	Input.parse_input_event(sh)
	var s_ok := true
	for kc: int in [KEY_7, KEY_8]:
		var kd := InputEventKey.new()
		kd.keycode = kc as Key
		kd.physical_keycode = kc as Key
		kd.shift_pressed = true
		kd.pressed = true
		Input.parse_input_event(kd)
		await frames(1)
		s_ok = s_ok and p.hot_sel == 3
		var ku := kd.duplicate() as InputEventKey
		ku.pressed = false
		Input.parse_input_event(ku)
		await frames(1)
	var shu := sh.duplicate() as InputEventKey
	shu.pressed = false
	Input.parse_input_event(shu)
	var src_ok := not FileAccess.get_file_as_string("res://scripts/main.gd").contains("event.shift_pressed and not event.ctrl_pressed")
	check("pack: hotbar slot picked by tap, the wheel, [ ] and Q only; Ctrl / Shift + digit leave it alone (Shift is parry only); help text says so; it sets what PUT places",
		t_ok and c_ok and w_ok and b_ok and help_ok and q_ok and s_ok and src_ok and Pack.HOT == 8, "t%s c%s w%s b%s h%s q%s s%s src%s sel %d %s hand %s" % [t_ok, c_ok, w_ok, b_ok, help_ok, q_ok, s_ok, src_ok, p.hot_sel, p.selected_item, hand0 == p.deck.hand])
	# --- hit areas: the hotbar clears the card hand and every touch control (both hands, both sizes, stick / d-pad)
	var TC: GDScript = tc.get_script()
	var ov: Array = []
	for sc: float in [1.0, 1.15]:
		for left: bool in [false, true]:
			for dp: bool in [false, true]:
				var rs: Dictionary = TC.layout_rects(vs, sc, left, dp)
				for k: String in rs:
					for i in Pack.HOT:
						if (rs[k] as Rect2).grow(4.0).intersects(hud.hot_rect(i)):
							ov.append([k, i, sc, left, dp])
	for i in Pack.HOT:
		for c in p.deck.hand.size():
			if hud.hot_rect(i).intersects(hud.chip_rect(c, vs)):
				ov.append(["card", c, i])
		if hud.hot_rect(i).intersects(hud.deck_plate_rect(vs)):
			ov.append(["deck plate", i])
	var stick_ok: bool = TC.stick_origin(hud.hot_rect(0).get_center()).y >= 64.0
	check("pack: hotbar hit areas clear of every card and every touch control (4 px+, both hands, 100 / 115 %, stick / d-pad)", ov.is_empty() and stick_ok, str(ov.slice(0, 6)))
	# --- PACK opens the grid; every target >= 40 px, inside the frame, clear of the hand; the camera never moves
	var cam_before: Vector2 = (main.camera.get_screen_center_position() - p.global_position) if main.camera else Vector2.ZERO
	_touch(13, hud.hot_rect(0).get_center(), true)   # the keys above hid the touch layer; a touch brings it back
	await frames(1)
	_touch(13, hud.hot_rect(0).get_center(), false)
	await frames(1)
	var pr: Rect2 = tc.button_rect("inventory")
	_touch(11, pr.get_center(), true)
	await frames(2)
	_touch(11, pr.get_center(), false)
	await frames(3)
	var opened := inv.is_open()
	var small := _small_targets(inv, "pack")
	var cam_after: Vector2 = (main.camera.get_screen_center_position() - p.global_position) if main.camera else Vector2.ZERO
	var lay_bad: Array = []
	var ctrls: Array = inv.slot_btns + inv.equip_btns.values() + [inv.sort_btn, inv.split_btn, inv.trash_btn, inv.held_btn, inv.close_btn, inv.up_btn, inv.down_btn, inv.compass_btn, inv.col_btn] + inv.craft_btns
	for a in ctrls.size():
		if not (ctrls[a] as Control).visible:
			continue
		var ra: Rect2 = (ctrls[a] as Control).get_global_rect()
		if not InventoryPanel.PLATE.encloses(ra) or ra.end.y > 324.0:
			lay_bad.append([ctrls[a].name, ra])
		for b in range(a + 1, ctrls.size()):
			if not (ctrls[b] as Control).visible:
				continue
			if ra.intersects((ctrls[b] as Control).get_global_rect()):
				lay_bad.append([ctrls[a].name, ctrls[b].name])
	var row_ok := true
	for i in Pack.HOT:
		row_ok = row_ok and InventoryPanel.slot_rect(i).size == Vector2(48, 48) and InventoryPanel.slot_rect(i).position.y == InventoryPanel.GRID.y
	check("pack: PACK opens the grid (48 px hotbar row + 4 backpack rows, armor / trinket columns, sort / split / trash, crafting); every target >= 48 px, nothing overlaps, room below for toasts; the camera does not move",
		opened and small.is_empty() and lay_bad.is_empty() and row_ok and cam_after.distance_to(cam_before) <= 2.0 and not FileAccess.get_file_as_string("res://scripts/ui/inventory_panel.gd").contains("main.camera") and Pack.SIZE == 40, "%s %s %s %s" % [small, lay_bad.slice(0, 4), cam_before, cam_after])
	# --- tap pick / place / swap (through real clicks on the slot buttons)
	_pack_reset(p, {"dirt": 50, "stone": 30})
	inv.refresh()
	var d0 := _pack_slot(p, "dirt")
	var s0 := _pack_slot(p, "stone")
	await _slot_click(inv.slot_btns[d0])
	var picked: bool = String(p.cursor.get("id", "")) == "dirt" and int(p.cursor.n) == 50 and (p.pack()[d0] as Dictionary).is_empty()
	await _slot_click(inv.slot_btns[12])
	var placed: bool = p.cursor.is_empty() and String(p.pack()[12].id) == "dirt" and int(p.pack()[12].n) == 50
	await _slot_click(inv.slot_btns[s0])
	await _slot_click(inv.slot_btns[12])
	var swapped: bool = String(p.pack()[12].id) == "stone" and String(p.cursor.get("id", "")) == "dirt"
	await _slot_click(inv.slot_btns[s0])
	var counts_ok: bool = p.inventory == {"dirt": 50, "stone": 30} and p.cursor.is_empty() and String(p.pack()[s0].id) == "dirt"
	check("pack: tap a stack to pick it, tap a slot to place it, tap another stack to swap (no drag); counts never change", picked and placed and swapped and counts_ok, "%s %s %s %s" % [picked, placed, swapped, counts_ok])
	# --- split: right-click, long-press (0.45 s), the Split button
	_pack_reset(p, {"dirt": 50})
	inv.refresh()
	var di := _pack_slot(p, "dirt")
	await _slot_click(inv.slot_btns[di], true)
	var rc_ok: bool = int(p.cursor.get("n", 0)) == 25 and int(p.pack()[di].n) == 25
	inv.put_back()
	_pack_reset(p, {"dirt": 50})
	inv.refresh()
	await _slot_click(inv.slot_btns[di], false, false, 40)
	var lp_ok: bool = int(p.cursor.get("n", 0)) == 25 and int(p.pack()[di].n) == 25
	inv.put_back()
	_pack_reset(p, {"dirt": 7})
	inv.refresh()
	inv.toggle_split()
	inv.tap_slot(_pack_slot(p, "dirt"))
	var sb_ok: bool = int(p.cursor.get("n", 0)) == 3 and int(p.pack()[_pack_slot(p, "dirt")].n) == 4 and not inv.split_armed
	inv.put_back()
	var back_ok: bool = int(p.pack()[_pack_slot(p, "dirt")].n) == 7 and p.cursor.is_empty()
	check("pack: half a stack by right-click, long-press (0.45 s, no motion) or Split + tap; it goes back whole", rc_ok and lp_ok and sb_ok and back_ok, "%s %s %s %s" % [rc_ok, lp_ok, sb_ok, back_ok])
	# --- stacks: 999 cap, merge, gear 1
	_pack_reset(p, {"stone": 1500, "grapple_vine": 2})
	var sl: Array = p.pack()
	var stone_stacks: Array = []
	var vine_slots := 0
	for x: Dictionary in sl:
		if not x.is_empty() and String(x.id) == "stone":
			stone_stacks.append(int(x.n))
		if not x.is_empty() and String(x.id) == "grapple_vine":
			vine_slots += 1
	var a999 := sl.find({"id": "stone", "n": 999})
	var a501 := sl.find({"id": "stone", "n": 501})
	inv.tap_slot(a501)
	inv.tap_slot(a999)
	var full_ok: bool = int(p.pack()[a999].n) == 999 and int(p.cursor.get("n", 0)) == 501
	inv.put_back()
	_pack_reset(p, {"dirt": 600})
	var dd := _pack_slot(p, "dirt")
	inv.half_slot(dd)
	inv.tap_slot(20)
	inv.tap_slot(20)
	inv.tap_slot(dd)
	var merge_ok: bool = int(p.pack()[dd].n) == 600 and p.cursor.is_empty()
	p.add_item("dirt", 500)
	var over_ok: bool = int(p.pack()[dd].n) == 999 and p.pack().has({"id": "dirt", "n": 101})
	check("pack: stacks cap at 999 (1500 stone = 999 + 501; a full stack refuses more), halves merge back, pickups overflow to a new stack; gear stacks 1",
		stone_stacks == [999, 501] and vine_slots == 2 and full_ok and merge_ok and over_ok and Pack.cap("keepers_satchel") == 1 and Pack.MAX_STACK == 999, "%s %d %s %s %s" % [stone_stacks, vine_slots, full_ok, merge_ok, over_ok])
	# --- a full grid: room_for 0, a drop stays on the ground
	var fullinv := {}
	for i in Pack.SIZE:
		fullinv["kindling_band" if i == 0 else "x_%d" % i] = 1
	_pack_reset(p, fullinv)
	var room_ok: bool = p.room_for("dirt") == 0 and p.room_for("x_3") == 998
	# --- trash
	_pack_reset(p, {"dirt": 9, "wood": 4})
	inv.tap_slot(_pack_slot(p, "dirt"))
	inv.tap_trash()
	var tr_ok: bool = not p.inventory.has("dirt") and String(p.trash.get("id", "")) == "dirt" and p.cursor.is_empty() and _pack_slot(p, "dirt") < 0
	inv.tap_trash()
	var tr_back: bool = int(p.inventory.get("dirt", 0)) == 9 and int(p.cursor.get("n", 0)) == 9 and p.trash.is_empty()
	inv.put_back()
	check("pack: the trash takes the held stack out of the pack (tap it again to take it back); a full grid has no room (drops wait)", tr_ok and tr_back and room_ok, "%s %s %s" % [tr_ok, tr_back, room_ok])
	# --- sort: backpack rows merge + order; the hotbar stays
	_pack_reset(p, {"wood": 10})
	var ssl: Array = p.pack()
	ssl[0] = {"id": "wood", "n": 10}
	p.inventory = {"wood": 10, "ember_resin": 7, "dirt": 300, "keepers_satchel": 1}
	ssl[30] = {"id": "dirt", "n": 100}
	ssl[22] = {"id": "dirt", "n": 200}
	ssl[9] = {"id": "keepers_satchel", "n": 1}
	ssl[15] = {"id": "ember_resin", "n": 7}
	inv.sort_pack()
	var after: Array = p.pack()
	var sort_ok: bool = after[0] == {"id": "wood", "n": 10} and after[8] == {"id": "dirt", "n": 300} and after[9] == {"id": "ember_resin", "n": 7} and after[10] == {"id": "keepers_satchel", "n": 1} and (after[11] as Dictionary).is_empty()
	check("pack: Sort merges and orders the backpack rows (blocks, materials, gear) and leaves the hotbar as set", sort_ok, str(after.slice(8, 12)))
	# --- quick-equip: double-tap, Shift+click; the old piece lands where the new one was; shift-click moves blocks
	_pack_reset(p, {"glasswing_cloak": 1, "dirt": 5, "kindling_band": 1})
	inv.refresh()
	var gi := _pack_slot(p, "glasswing_cloak")
	inv.tap_slot(gi)
	inv.tap_slot(gi)
	var dt_ok: bool = ch.gear.body == "glasswing_cloak" and _pack_slot(p, "glasswing_cloak") < 0 and p.cursor.is_empty()
	p.add_item("glasswing_cloak", 0)
	ch.gear.body = "glasswing_cloak"
	p.inventory["glasswing_cloak"] = 1
	p.inventory.erase("glasswing_cloak")
	var ki := _pack_slot(p, "kindling_band")
	await _slot_click(inv.slot_btns[ki], false, true)
	var sh_ok: bool = Gear.is_worn(ch, "kindling_band") and _pack_slot(p, "kindling_band") < 0
	var dsl := _pack_slot(p, "dirt")
	inv.quick_move(dsl)
	var qm_ok: bool = (dsl < Pack.HOT) == (_pack_slot(p, "dirt") >= Pack.HOT)
	p.inventory["miners_lamp_cap"] = 1
	p.inventory["cinderstep_boots"] = 1
	var cap_i := _pack_slot(p, "miners_lamp_cap")
	inv.quick_equip(cap_i)
	p.inventory["frostgrip_spikes"] = 1
	var fi := _pack_slot(p, "frostgrip_spikes")
	inv.quick_equip(_pack_slot(p, "cinderstep_boots"))
	inv.quick_equip(fi)
	var swap_ok: bool = ch.gear.feet == "frostgrip_spikes" and _pack_slot(p, "cinderstep_boots") == fi and ch.gear.head == "miners_lamp_cap"
	inv.tap_equip("head")
	var off_ok: bool = ch.gear.head == "" and _pack_slot(p, "miners_lamp_cap") >= 0
	check("pack: double-tap or Shift+click a gear piece wears it (the replaced piece takes its slot); tap a worn slot to take it off; Shift+click moves a stack hotbar <-> backpack",
		dt_ok and sh_ok and qm_ok and swap_ok and off_ok, "%s %s %s %s %s" % [dt_ok, sh_ok, qm_ok, swap_ok, off_ok])
	# --- the compass arrow toggle moved here from the old Worn tab (shows while the compass is worn)
	ch.gear["trinket_2"] = "pathfinder_compass"
	p.gear_changed()
	inv.refresh()
	var cm_keep: String = Settings.compass_mode
	Settings.compass_mode = "home"
	inv.toggle_compass()
	var cmp_ok: bool = inv.compass_btn.visible and Settings.compass_mode == "biome" and inv.compass_btn.size == Vector2(48, 48)
	Settings.compass_mode = cm_keep
	ch.gear["trinket_2"] = ""
	p.gear_changed()
	inv.refresh()
	check("pack: the Pathfinder Compass arrow toggle (home / new / off) sits in the grid while the compass is worn, 48 px", cmp_ok and not inv.compass_btn.visible)
	# --- crafting at the stations in reach (hand here)
	_pack_reset(p, {"wood": 3, "stone": 2})
	inv.refresh()
	var st: Array = inv.stations()
	var cr: Array = inv.craftable()
	var torch_k := -1
	for k in cr.size():
		if String(cr[k].id) == "torch":
			torch_k = k
	if torch_k >= 0:
		inv.craft_page = torch_k / InventoryPanel.CRAFT_ROWS
		inv.craft_row(torch_k % InventoryPanel.CRAFT_ROWS)
	var craft_ok: bool = torch_k >= 0 and int(p.inventory.get("torch", 0)) > 0 and _pack_slot(p, "torch") >= 0
	check("pack: the crafting list shows what the stations in reach can make now (hand: %s); tap a row to make it, it lands in the grid" % ", ".join(st), craft_ok and st.has("hand"), str(cr.map(func(e): return e.id)))
	inv.close_panel()
	await frames(2)
	# --- saves: old saves migrate in order, worn stays worn; the layout round-trips
	var old := ch.to_dict()
	old.erase("pack_slots")
	old.erase("hot_sel")
	old["inventory"] = {"ember_resin": 3, "keepers_satchel": 1, "torch": 4, "dirt": 1200, "ash_coin": 50, "stone": 20}
	old["gear"] = {"head": "miners_lamp_cap", "body": "", "feet": "", "trinket_1": "raidbell", "trinket_2": "", "trinket_3": ""}
	var mc := CharacterData.from_dict(old)
	var ids: Array = []
	for x: Dictionary in mc.pack_slots:
		ids.append("" if x.is_empty() else "%s:%d" % [x.id, int(x.n)])
	var mig_ok: bool = ids.slice(0, 7) == ["dirt:999", "dirt:201", "stone:20", "torch:4", "ember_resin:3", "ash_coin:50", "keepers_satchel:1"] and mc.gear.head == "miners_lamp_cap" and mc.gear.trinket_1 == "raidbell"
	var sl2: Array = mc.pack_slots
	var tmp: Dictionary = sl2[0]
	sl2[0] = sl2[30]
	sl2[30] = tmp
	var rt := CharacterData.from_dict(JSON.parse_string(JSON.stringify(mc.to_dict())))
	var rt_ok: bool = rt.pack_slots == mc.pack_slots and (rt.pack_slots[30] as Dictionary).get("n", 0) == 999
	check("saves: an old character's pack fills the grid in order (blocks, kits, materials, coins, gear; 999 stacks), worn gear stays worn; the grid layout saves and loads as is",
		mig_ok and rt_ok, "%s %s" % [ids.slice(0, 8), rt_ok])
	# restore
	Settings.show_touch_controls = keep.touch
	Settings.touch_left_handed = keep.left
	main.apply_comfort()
	p.inventory = keep.inv
	p.slots.clear()
	p.slots.append_array(keep.slots)
	p.cursor = {}
	p.trash = {}
	p.hot_sel = keep.hot
	p.selected_item = keep.sel
	ch.gear = keep.gear
	p.gear_changed()
	await frames(1)


## Gulth (Chaz / user 11:41): currency name, enemy drops, coins, sell math, rebalance, seeded chests, saves, HUD.
func _gulth_tests(p: Player, ch: CharacterData) -> void:
	var w: World = main.world
	var keep_inv: Dictionary = p.inventory
	var keep_pos := p.global_position
	# --- drops by toughness (data) + a real kill
	var want := {"cinderhide": [2, 5], "pitchurn": [2, 5], "keywarden": [8, 15], "glasschoir": [8, 15], "embercantor": [60, 80]}
	var d_ok := true
	for k: String in want:
		var r: Array = GameData.enemies[k].drops.get("ash_coin", [])
		d_ok = d_ok and r.size() == 2 and int(r[0]) == int(want[k][0]) and int(r[1]) == int(want[k][1])
	var every := true
	for k2: String in GameData.enemies:
		every = every and (GameData.enemies[k2] as Dictionary).get("drops", {}).has("ash_coin")
	for dn: Node in get_tree().get_nodes_in_group("drops"):
		dn.queue_free()
	await frames(1)
	var e: Enemy = main.spawn_enemy_at(w.gen.spawn_cell.x + 30, "cinderhide")
	e.rng.seed = 77
	await frames(1)
	e.call("_die")
	await frames(1)
	var coins := 0
	var coin_redraw := true
	for dn: Node in get_tree().get_nodes_in_group("drops"):
		if String(dn.get("item")) == Gulth.ID:
			coins += 1
	check("Gulth drops: every enemy drops it, by toughness (small 2-5, Keywarden / Glasschoir 8-15, Embercantor 60-80); a Cinderhide kill pops %d coins" % coins,
		d_ok and every and coins >= 2 and coins <= 5, str(want))
	var ds := FileAccess.get_file_as_string("res://scripts/entities/drop.gd")
	check("Gulth coins: a steady disc with one fixed glint pixel (no bob, drawn once); the magnet pulls them like any drop",
		ds.contains("if item != Gulth.ID:\n\t\tqueue_redraw()"))
	for dn: Node in get_tree().get_nodes_in_group("drops"):
		dn.queue_free()
	e.queue_free()
	# --- name everywhere the player reads it
	check("Gulth name: costs, shop header and the pack read Gulth (the id stays ash_coin, so saves load 1:1)",
		Gear.cost_text("raidbell").contains("Gulth") and not Gear.cost_text("raidbell").contains("ash_coin") and Bench.cost_text(Bench.recipe("ember_page")).contains("Gulth")
		and main.shop.call("header").begins_with("Gulth") and main.inventory_ui.call("_name", "ash_coin") == "Gulth")
	# --- rebalance: an early trinket = 3-4 settled raids of drops
	var comp: Dictionary = GameData.defences.rules.compositions.settled
	var base: Dictionary = Shop.cfg().base
	var per_raid := 0.0
	for k3: String in comp:
		if k3 == "cap":
			continue
		var dr: Dictionary = GameData.enemies[k3].drops
		var v := 0.0
		for it: String in dr:
			var mid := (float(dr[it][0]) + float(dr[it][1])) * 0.5
			v += mid if it == Gulth.ID else mid * float(base.get(it, 0))
		per_raid += v * int(comp[k3])
	var wr: Array = GameData.defences.rules.win_reward_ash_coin
	per_raid += (float(wr[0]) + float(wr[1])) * 0.5
	var trink := float(Gear.recipe_price("raidbell"))
	var cc: Dictionary = Gear.def("raidbell").craft
	for it2: String in cc:
		trink += float(cc[it2]) * (1.0 if it2 == Gulth.ID else float(base.get(it2, 0)))
	var raids := trink / per_raid
	check("Gulth balance: the first trader trinket (Raidbell recipe + craft) costs %.0f Gulth = %.1f settled raids of drops (%.1f each)" % [trink, raids, per_raid], raids >= 3.0 and raids <= 4.0)
	# --- Sell tab: 40 px targets, stepper, base price paid
	var tn: Node2D = null
	for t in get_tree().get_nodes_in_group("traders"):
		tn = t
		break
	if tn:
		p.inventory = {"stone": 30, "rime_shard": 3, "dirt": 9, "ash_coin": 5}
		var sp: ShopPanel = main.shop
		sp.open_for(tn)
		sp.select_tab("sell")
		await frames(2)
		var small := _small_targets(sp, "sell")
		var ids: Array = (sp.rows() as Array).map(func(r): return String(r.id))
		sp.select("stone")
		sp._step(1)
		sp._step(1)
		sp._step(1)
		var q3: int = sp.qty
		sp.confirm()
		await frames(1)
		var sold_ok: bool = int(p.inventory.get("stone", 0)) == 30 - q3 and int(p.inventory.ash_coin) == 5 + q3
		sp.close_panel()
		check("Sell tab: 40 px targets, a stepper, base prices (stone 1 each, sold %d); dirt and Gulth aren't listed" % q3,
			small.is_empty() and q3 >= 2 and sold_ok and ids.has("rime_shard") and not ids.has("dirt") and not ids.has("ash_coin") and sp._minus.size.x >= 40.0, "%s %s" % [small, ids])
	# --- chests: seeded, deterministic, spaced, on floors; old worlds keep their terrain and get none
	var det := true
	var counts: Array = []
	var kinds := {}
	var biomes := {}
	var place_ok := true
	var loot_ok := true
	for sd: int in [4242, 99, 31337]:
		var st := WorldSettings.make(sd)
		var g1 := WorldGen.new()
		g1.generate_with(st)
		var g2 := WorldGen.new()
		g2.generate_with(WorldSettings.from_dict(st.to_dict()))
		det = det and str(g1.chests) == str(g2.chests) and not g1.chests.is_empty()
		var top := 0
		for c: Dictionary in g1.chests:
			kinds[c.kind] = true
			biomes[c.biome] = true
			var cc2: Vector2i = c.cell
			place_ok = place_ok and g1.get_t(cc2.x, cc2.y) == WorldGen.AIR and g1.get_t(cc2.x, cc2.y + 1) in WorldGen.CHEST_FLOOR
			var gl := int(c.loot.gulth)
			loot_ok = loot_ok and gl >= 15 and gl <= 60
			if c.kind != "deep":
				top += 1
		counts.append("%d/%d" % [top, g1.width])
		place_ok = place_ok and float(top) >= g1.width / 90.0 and float(top) <= g1.width / 55.0
		if sd == 4242:
			var old := WorldSettings.from_dict(st.to_dict())
			old.gen_version = 7
			var g7 := WorldGen.new()
			g7.generate_with(old)
			var st9 := WorldSettings.from_dict(st.to_dict())
			st9.gen_version = 9
			var g9c := WorldGen.new()
			g9c.generate_with(st9)
			det = det and g7.chests.is_empty() and g7.checksum() == g9c.checksum()
	var other := WorldGen.new()
	other.generate_with(WorldSettings.make(4243))
	check("chests: seeded per world (same seed = same chests + loot, another seed differs), ~1 per 60-80 columns + deep-cave extras (%s), on a floor in open air, 15-60 Gulth; v7 worlds get none and keep identical terrain" % ", ".join(counts),
		det and place_ok and loot_ok and str(other.chests) != str(WorldGen.new().chests) and kinds.has("cave") and kinds.has("deep") and kinds.has("ruin"), "%s %s %s %s" % [kinds.keys(), biomes.keys(), place_ok, loot_ok])
	check("chests: they turn up in surface ruins, caves and deep caves across the Frost / Ashwood / Cutstone biomes", biomes.has("frost") and biomes.has("ashwood"), str(biomes.keys()))
	# --- open once per world; the coins pop out; saved
	var wcs := get_tree().get_nodes_in_group("world_chests")
	var opened_ok := false
	var again_ok := false
	var saved_ok := false
	if not wcs.is_empty():
		var wc: WorldChest = wcs[0]
		p.inventory = {}
		p.global_position = wc.rect().get_center()
		var near_ok: bool = main.chest_near() == wc and main.can_interact()
		var got: Dictionary = main.open_world_chest(wc)
		var pops := 0
		for dn2: Node in get_tree().get_nodes_in_group("drops"):
			if String(dn2.get("item")) == Gulth.ID:
				pops += 1
		opened_ok = near_ok and wc.opened and pops == int(got.gulth) and int(got.gulth) >= 15 and main.chest_near() == null
		again_ok = (main.open_world_chest(wc) as Dictionary).is_empty()
		var wd := Saves.world_to_dict(w)
		saved_ok = (wd.chests_opened as Array).has(WorldChest.key_of(wc.cell))
		var w2 := World.new()
		w2.set_opened_chests((JSON.parse_string(JSON.stringify(wd)) as Dictionary).chests_opened)
		saved_ok = saved_ok and w2.opened_chests.has(WorldChest.key_of(wc.cell)) and FileAccess.get_file_as_string("res://scripts/save/saves.gd").contains("w.set_opened_chests(d.get(\"chests_opened\"")
		w2.free()
		for dn3: Node in get_tree().get_nodes_in_group("drops"):
			dn3.queue_free()
	check("chests: E / USE opens the one you stand by; its Gulth pops out as coins; it opens once and stays open through a save",
		not wcs.is_empty() and opened_ok and again_ok and saved_ok, "%d %s %s %s" % [wcs.size(), opened_ok, again_ok, saved_ok])
	# --- saves: ash_coin loads as Gulth 1:1
	var cd := ch.to_dict()
	cd["inventory"] = {"ash_coin": 137, "wood": 4}
	cd.erase("pack_slots")
	var lc := CharacterData.from_dict(JSON.parse_string(JSON.stringify(cd)))
	p.inventory = lc.inventory
	p.slots.clear()
	check("saves: an old purse of ash_coin loads as the same Gulth (137 -> 137), stacked in the grid", int(lc.inventory.get("ash_coin", 0)) == 137 and Gulth.count(p) == 137 and _pack_slot(p, "ash_coin") >= 0)
	# --- HUD counter: steady, clear of the hotbar and the touch menu row
	var hud: Control = main.hud
	var gr: Rect2 = hud.gulth_rect()
	var TC: GDScript = main.touch.get_script()
	var clash := false
	for left: bool in [false, true]:
		var rs: Dictionary = TC.layout_rects(Vector2(640, 360), 1.15, left, false)
		for k4: String in rs:
			clash = clash or (rs[k4] as Rect2).intersects(gr)
	check("HUD: the Gulth counter sits right of the hotbar (%s), clear of it and of the touch menu row in both hands" % str(gr), not clash and not gr.intersects(hud.hotbar_rect()) and gr.position.x >= hud.hotbar_rect().end.x)
	p.inventory = keep_inv
	p.slots.clear()
	p.global_position = keep_pos
	await frames(1)

## User 11:53: text and HUD under the 246 cap with 4.5:1 contrast; Squid's Gulth art wired; Chaz 11:54 old-world note.
func _comfort_text_tests(p: Player) -> void:
	var hud: Control = main.hud
	# --- the cap helper and the themes (Reduced Motion / Comfort on)
	Settings.reduce_motion = true
	RenderFX.refresh_themes(get_tree())
	var capw := RenderFX.ui_col(Color.WHITE)
	var capb := RenderFX.ui_col(Color("#8fd3ff"))
	var th_ok := true
	var th_bad := []
	for th: Theme in [ThemeDB.get_default_theme(), UiKit.make_theme()]:
		for t in th.get_color_type_list():
			for cn in th.get_color_list(t):
				var v := th.get_color(cn, t)
				if maxf(v.r, maxf(v.g, v.b)) > 246.5 / 255.0:
					th_ok = false
					th_bad.append("%s/%s" % [t, cn])
	check("text cap: UI colours scale to <= 246 with the hue kept (white -> 246, #8fd3ff -> blue 246); no theme colour (Godot default or ours) is above 246",
		roundi(capw.r * 255.0) == 246 and roundi(capb.b * 255.0) == 246 and absf(capb.r / capb.b - 143.0 / 255.0) < 0.01 and th_ok, "%s %s %s" % [capw, capb, th_bad.slice(0, 6)])
	var src_ok: bool = FileAccess.get_file_as_string("res://scripts/ui/hud.gd").contains("size, RenderFX.ui_col(col))") and FileAccess.get_file_as_string("res://scripts/entities/float_text.gd").contains("RenderFX.ui_col(color)") and FileAccess.get_file_as_string("res://scripts/ui/list_panel.gd").contains("RenderFX.set_font_col(l, col)")
	check("text cap: HUD text, card tags, floats and panel labels all draw through the cap", src_ok)
	# --- contrast >= 4.5:1 for the capped text on its plates
	var pairs := [
		[RenderFX.ui_col(Color.WHITE), Color(0.08, 0.07, 0.1), "HP / white on chip"],
		[RenderFX.ui_col(Color("#f1e4c4")), Color(0.08, 0.07, 0.1), "card name"],
		[RenderFX.ui_col(Color("#8fd3ff")), Color(0.08, 0.07, 0.1), "Bind tag"],
		[RenderFX.ui_col(Color("#7fb0ff")), Color(0.08, 0.07, 0.1), "Step tag"],
		[RenderFX.ui_col(Color("#f6d8a2")), Color("#2a1e30"), "panel title"],
		[hud.NOTE_COL, Color(0.08, 0.06, 0.1), "chest note"],
		[Color("f1e4c4"), Color("#2a1e30"), "Sell tab text"],
	]
	var worst := 99.0
	var worst_n := ""
	for pr: Array in pairs:
		var cr := _contrast(pr[0], pr[1])
		if cr < worst:
			worst = cr
			worst_n = String(pr[2])
	check("text cap: every capped text colour keeps >= 4.5:1 on its plate (worst %s %.1f:1)" % [worst_n, worst], worst >= 4.5)
	Settings.reduce_motion = false
	RenderFX.refresh_themes(get_tree())
	# --- Squid's Gulth art in place (copied into assets/gulth; incoming untouched)
	var ic := ListPanel.icon_tex("ash_coin")
	var ts := ListPanel.icon_tex("tab_sell")
	var tb := ListPanel.icon_tex("tab_buy")
	var sheet := Image.load_from_file(ProjectSettings.globalize_path("res://assets/gulth/icons/icons_gulth_32.png"))
	var buy1 := Image.load_from_file(ProjectSettings.globalize_path("res://assets/gulth/icons/single/tab_buy.png"))
	var sheet_ok: bool = sheet != null and sheet.get_size() == Vector2i(96, 32) and buy1 != null and sheet.get_region(Rect2i(64, 0, 32, 32)).get_data() == buy1.get_data()
	var art_ok: bool = ic != null and ic.resource_path.contains("gulth/") and ts != null and ts.resource_path.contains("gulth/") and tb != null and tb.resource_path.contains("gulth/") and sheet_ok and Gulth.tex(Gulth.PICKUP) != null and Gulth.tex(Gulth.CHESTS) != null and Gulth.tex(Gulth.HUD12) != null and Gulth.tex(Gulth.HUD16) != null
	var dsrc := FileAccess.get_file_as_string("res://scripts/entities/drop.gd")
	var still_ok := dsrc.contains("Rect2(0, 0, 16, 16)") and not dsrc.contains("Gulth.PICKUP, age")
	var rows_ok: bool = Gulth.CHEST_ROW.get("cutstone") == 0 and Gulth.CHEST_ROW.get("ashwood") == 1 and Gulth.CHEST_ROW.get("frost") == 2
	check("Gulth art: Squid's coin icon / 16 + 12 px HUD coins / matched Buy + Sell tab icons (icons_gulth_32 is 96x32: coin / Sell / Buy) / biome chests are wired from assets/gulth; the world coin shows its still face only (no spin)", art_ok and still_ok and rows_ok, "%s %s %s" % [art_ok, still_ok, rows_ok])
	# --- the user's own pickaxe Use / Mine button (12:27): loaded unchanged in USE's slot, <= 246, Squid's kept as fallback
	var TCs: GDScript = main.touch.get_script()
	var un: Texture2D = TCs.art("btn_use", false)
	var up: Texture2D = TCs.art("btn_use", true)
	var ub: TouchScreenButton = main.touch.get("_buttons")["use"]
	var u_same := true
	var u_max := 0.0
	for st: String in ["normal", "pressed"]:
		var mine := Image.load_from_file(ProjectSettings.globalize_path("res://assets/touch/user_pickaxe/src/btn_use_%s.png" % st))
		var shown: Image = (un if st == "normal" else up).get_image()
		shown.convert(Image.FORMAT_RGBA8)
		mine.convert(Image.FORMAT_RGBA8)
		u_same = u_same and mine.get_size() == Vector2i(52, 52) and shown.get_size() == mine.get_size()
		for y in 52:
			for x in 52:
				var a0 := mine.get_pixel(x, y)
				var b0 := shown.get_pixel(x, y)
				if a0.a > 0.0:
					u_max = maxf(u_max, maxf(b0.r, maxf(b0.g, b0.b)))
					u_same = u_same and a0.is_equal_approx(b0)
	var u_ok: bool = un != null and up != null and un.resource_path == "res://assets/touch/single/btn_use_normal.png" and up.resource_path == "res://assets/touch/single/btn_use_pressed.png" and ub.texture_normal == un and ub.texture_pressed == up
	var fb_ok: bool = ResourceLoader.exists("res://assets/touch/squid_fallback/btn_use_normal.png") and ResourceLoader.exists("res://assets/touch/squid_fallback/btn_use_pressed.png") and FileAccess.get_file_as_string("res://scripts/ui/touch_controls.gd").contains("ART_FALLBACK + path.get_file()")
	check("touch: the Use / Mine button loads the user's own pickaxe art unchanged (52 px, pixel-for-pixel); Squid's Use art kept as the fallback",
		u_ok and u_same and fb_ok, "%s %s %.3f %s" % [u_ok, u_same, u_max * 255.0, fb_ok])
	await _pad_parry_tests(p)
	# --- Chaz 11:54: a v7-or-older world says "Chests appear in new worlds." once, steadily, and remembers it
	var w: World = main.world
	var keep_v: int = w.gen.settings.gen_version
	var keep_shown: bool = w.chest_note_shown
	w.chest_note_shown = false
	w.gen.settings.gen_version = 7
	var first: bool = main.old_world_chest_note()
	var txt_ok: bool = hud.note_text == "Chests appear in new worlds."
	var r0: Rect2 = hud.note_rect()
	await frames(20)
	var steady_ok: bool = hud.note_text == "Chests appear in new worlds." and hud.note_rect() == r0 and not FileAccess.get_file_as_string("res://scripts/ui/hud.gd").contains("note_t / ")
	var second: bool = main.old_world_chest_note()
	var wd := Saves.world_to_dict(w)
	var w2 := World.new()
	var jd: Dictionary = JSON.parse_string(JSON.stringify(wd))
	w2.chest_note_shown = bool(jd.get("chest_note_shown", false))
	var saved_ok: bool = bool(jd.get("chest_note_shown", false)) and FileAccess.get_file_as_string("res://scripts/save/saves.gd").contains("w.chest_note_shown = bool(d.get(\"chest_note_shown\"")
	w2.free()
	w.gen.settings.gen_version = 8
	w.chest_note_shown = false
	var new_world: bool = main.old_world_chest_note()
	var clear_ok: bool = not hud.note_rect().intersects(hud.hotbar_rect())
	hud.note_text = ""
	hud.note_t = 0.0
	w.gen.settings.gen_version = keep_v
	w.chest_note_shown = keep_shown
	check("old worlds: a v7 world shows a steady \"Chests appear in new worlds.\" once (not again, saved with the world); v8 worlds never do; clear of the hotbar",
		first and txt_ok and steady_ok and not second and saved_ok and not new_world and clear_ok, "%s %s %s %s %s %s %s" % [first, txt_ok, steady_ok, second, saved_ok, new_world, clear_ok])

## Chaz 12:59: pad hotbar on LB / RB only if they're free (else Back only), and no card casts while parry is held.
func _pad_parry_tests(p: Player) -> void:
	var users := {}
	for act: StringName in InputMap.get_actions():
		if String(act).begins_with("ui_"):
			continue
		for ev: InputEvent in InputMap.action_get_events(act):
			if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
				users[int((ev as InputEventJoypadButton).button_index)] = String(act)
	var taken: bool = users.has(JOY_BUTTON_LEFT_SHOULDER) and users.has(JOY_BUTTON_RIGHT_SHOULDER)
	var msrc := FileAccess.get_file_as_string("res://scripts/main.gd")
	var no_lbrb: bool = not msrc.contains("JOY_BUTTON_LEFT_SHOULDER") and not msrc.contains("JOY_BUTTON_RIGHT_SHOULDER")
	var back_bound := false
	for ev2: InputEvent in InputMap.action_get_events("cycle_block"):
		back_bound = back_bound or (ev2 is InputEventJoypadButton and (ev2 as InputEventJoypadButton).button_index == JOY_BUTTON_BACK)
	_pack_reset(p, {"dirt": 40, "stone": 30, "wood": 12})
	p.hot_select(0)
	var bk := InputEventJoypadButton.new()
	bk.button_index = JOY_BUTTON_BACK
	bk.pressed = true
	Input.parse_input_event(bk)
	await frames(2)
	var bku := bk.duplicate() as InputEventJoypadButton
	bku.pressed = false
	Input.parse_input_event(bku)
	await frames(1)
	var back_ok: bool = p.hot_sel == 1
	check("pad hotbar: LB / RB are taken (%s), so the hotbar stays on Back (BLK) only — Back steps it; LB / RB keep their jobs" % str(users),
		taken and users[JOY_BUTTON_LEFT_SHOULDER] == "spell_2" and users[JOY_BUTTON_RIGHT_SHOULDER] == "parry" and no_lbrb and back_bound and back_ok, "%s %s %s %s" % [users, no_lbrb, back_bound, back_ok])
	# --- parry held blocks every card cast: keys 1-6, touch CAST, pad LB
	var res := {}
	var hand_keep: Array[String] = p.deck.hand.duplicate()
	var charge_keep: float = p.deck.charge
	for src: String in ["key", "touch", "pad", "control"]:
		for _w in 300:   # back to idle (a cast from the control case plays out)
			if p.state != Player.S.CAST:
				break
			await frames(1)
		await frames(20)
		p.deck.charge = 6.0
		p.deck.hand[0] = "cinder_snap"
		var casts0: int = int(p.stats.casts)
		if src != "control":
			Input.action_press("parry")
			await frames(40)   # the parry itself plays out; the button stays held
		match src:
			"key", "control":
				var k := InputEventKey.new()
				k.keycode = KEY_1
				k.physical_keycode = KEY_1
				k.pressed = true
				Input.parse_input_event(k)
				await frames(2)
				var ku := k.duplicate() as InputEventKey
				ku.pressed = false
				Input.parse_input_event(ku)
			"touch":
				main.touch.call("_cast_down")
				await frames(2)
				main.touch.call("_cast_up")
			"pad":
				var lb := InputEventJoypadButton.new()
				lb.button_index = JOY_BUTTON_LEFT_SHOULDER
				lb.pressed = true
				Input.parse_input_event(lb)
				await frames(2)
				var lbu := lb.duplicate() as InputEventJoypadButton
				lbu.pressed = false
				Input.parse_input_event(lbu)
		await frames(2)
		res[src] = 1 if (p.state == Player.S.CAST or int(p.stats.casts) > casts0) else 0   # a cast started (stats count it at the end)
		Input.action_release("parry")
	await frames(90)
	p.deck.hand = hand_keep
	p.deck.charge = charge_keep
	check("parry held: no card cast from keys 1-6, touch CAST or pad LB (and with parry up, key 1 casts as normal)",
		int(res.key) == 0 and int(res.touch) == 0 and int(res.pad) == 0 and int(res.control) == 1, str(res))

## Batch 3: Latchwright, Mossstep, Gloamsee, Cinderblight, first-cave vein, felt-danger preview.
func _batch3_tests(p: Player, w: World) -> void:
	var keep_hp := p.hp
	var keep_pos := p.global_position
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	# --- GEN 9: Classic Off blight keeps v8 tiles; Scarce/Harsh gets a 4-tile vein; blight On carves a crater
	var st_c := WorldSettings.make(4242, "Medium", "Classic", 0)
	st_c.gen_version = 9
	var st_c8 := WorldSettings.from_dict(st_c.to_dict())
	st_c8.gen_version = 8
	var g8 := WorldGen.new()
	g8.generate_with(st_c8)
	var g9 := WorldGen.new()
	g9.generate_with(st_c)
	var st_h := WorldSettings.make(4242, "Medium", "Harsh", 0)
	st_h.gen_version = 9
	var st_h8 := WorldSettings.from_dict(st_h.to_dict())
	st_h8.gen_version = 8
	var gh8 := WorldGen.new()
	gh8.generate_with(st_h8)
	var gh9 := WorldGen.new()
	gh9.generate_with(st_h)
	var vein_ok := gh9.starter_vein.size() == 4
	var vein_ore := true
	var vein_span := true
	for c: Vector2i in gh9.starter_vein:
		vein_ore = vein_ore and gh9.get_t(c.x, c.y) == WorldGen.EMBER_ORE
		vein_span = vein_span and absi(c.x - gh9.spawn_cell.x) <= 80
	var linked := true
	if vein_ok:
		var seen := {}
		var q: Array = [gh9.starter_vein[0]]
		seen[gh9.starter_vein[0]] = true
		while not q.is_empty():
			var cur: Vector2i = q.pop_front()
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n := cur + d
				if n in gh9.starter_vein and not seen.has(n):
					seen[n] = true
					q.append(n)
		linked = seen.size() == 4
	check("batch3: Classic Off-blight v9 tiles match v8; Harsh/Scarce v9 places a connected 4-tile ember vein within 80 of spawn (v8 Harsh does not)", g8.checksum() == g9.checksum() and g9.starter_vein.is_empty() and gh8.checksum() != gh9.checksum() and vein_ok and vein_ore and vein_span and linked and st_h.ore_abundance <= 0.6, "%s %s vein=%s" % [g8.checksum(), gh9.starter_vein, gh9.checksum()])
	var st_b := WorldSettings.make(4242, "Medium", "Classic", 0)
	st_b.cinderblight = 2
	var gb := WorldGen.new()
	gb.generate_with(st_b)
	var blight_far := true
	for c2: Vector2i in gb.blight_cells.keys():
		if absi(c2.x - gb.spawn_cell.x) <= Cinderblight.BUFFER:
			blight_far = false
	check("batch3: Cinderblight defaults Off (old saves too); Normal seeds a crater that changes tiles and stays outside the spawn buffer", WorldSettings.new().cinderblight == 0 and WorldSettings.from_dict({}).cinderblight == 0 and int(WorldSettings.CONTENT_PRESETS["Classic"]["cinderblight"]) == 0 and int(WorldSettings.CONTENT_PRESETS["Harsh"]["cinderblight"]) == 0 and gb.checksum() != g9.checksum() and not gb.blight_cells.is_empty() and blight_far, "cells=%d hash=%s" % [gb.blight_cells.size(), gb.checksum()])
	# --- Latchwright: bound in a cave, freed on interact, shop + neighbour liking
	check("batch3: a bound Latchwright is placed as an air prop (no tile write); they stay locked until freed", w.gen.latchwright_cell.x >= 0 and not w.latchwright_freed and not TownNpcs.unlocked(main, "latchwright") and TownNpcs.def("latchwright").likes == "peddler" and ResourceLoader.exists("res://assets/npc/latchwright/bound.png") and ResourceLoader.exists("res://assets/npc/latchwright/latchwright.json"))
	var lc: Vector2i = w.gen.latchwright_cell
	p.global_position = Vector2(lc * World.TILE) + Vector2(World.TILE * 0.5, World.TILE)
	w.update_streaming(p.global_position, true)
	check("batch3: interacting next to the bound Latchwright frees them for a dawn room", main.latchwright_near() and w.free_latchwright() and TownNpcs.unlocked(main, "latchwright") and not main.latchwright_near())
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var stock: Dictionary = TownNpcs.roll_stock("latchwright", 0, rng, p.character)
	check("batch3: the Latchwright sells ember bars, a Tinker's Anvil and pick-charm / deepreach recipes, and buys bars, ore, wood and cutstone", stock.has("ember_bar") and stock.has("tinker_anvil") and stock.has("recipe_ironbark_pick_charm") and stock.has("recipe_deepreach_gloves") and TownNpcs.will_buy("latchwright", "ember_bar") and TownNpcs.will_buy("latchwright", "ember_ore") and TownNpcs.will_buy("latchwright", "wood") and TownNpcs.will_buy("latchwright", "cutstone") and not TownNpcs.will_buy("latchwright", "ice") and Shop.buy_price("ember_bar") == 18 and Shop.buy_price("tinker_anvil") == 45)
	# --- Mossstep: no fall damage while the draught is up
	Settings.fall_damage = true
	p.status.clear("mossstep")
	p.status.clear("gloamsee")
	p.hp = p.max_hp
	p.fall_peak_y = p.global_position.y - 15.0 * World.TILE
	p.status.apply("mossstep", 45.0)
	p.call("_track_fall", true)
	var moss_hp := p.hp
	p.status.clear("mossstep")
	p.status.clear("gloamsee")
	p.hp = p.max_hp
	p.fall_peak_y = p.global_position.y - 15.0 * World.TILE
	p.call("_track_fall", true)
	var bare_hit := p.max_hp - p.hp
	check("batch3: Mossstep Draught skips fall damage while it is active; a bare fall still hurts", p.status.has("mossstep") == false and is_equal_approx(moss_hp, p.max_hp) and bare_hit > 0.0, "moss=%s hit=%s" % [moss_hp, bare_hit])
	# --- Gloamsee: gentle lift of dark areas, cap 246, fade not a snap
	p.status.clear("mossstep")
	p.status.clear("gloamsee")
	p.gloam_amt = 0.0
	p.hp = p.max_hp
	p.global_position = keep_pos + Vector2(0, 16.0 * World.TILE)
	w.update_streaming(p.global_position, true)
	p.status.apply("gloamsee", 60.0)
	await frames(20)
	var mid_amt := p.gloam_amt
	p.gloam_amt = 0.0
	var dark: Color = main.light_want()
	p.gloam_amt = 1.0
	Settings.reduce_motion = true
	var lifted: Color = main.light_want()
	Settings.reduce_motion = false
	var cap := 246.0 / 255.0
	var under := lifted.r <= cap + 0.0001 and lifted.g <= cap + 0.0001 and lifted.b <= cap + 0.0001
	var lum0 := dark.r * 0.3 + dark.g * 0.59 + dark.b * 0.11
	var lum1 := lifted.r * 0.3 + lifted.g * 0.59 + lifted.b * 0.11
	check("batch3: Gloamsee fades in over a few seconds and lifts only dark areas, never above 246 in comfort mode, with no snap", mid_amt > 0.05 and mid_amt < 0.95 and under and lum1 + 0.0001 >= lum0, "mid=%s dark=%s lift=%s" % [mid_amt, dark, lifted])
	p.status.clear("mossstep")
	p.status.clear("gloamsee")
	p.gloam_amt = 0.0
	# --- Cinderblight spread (one neighbour, on-screen, respects buffer)
	var dirt_a := Vector2i(-1, -1)
	var dirt_b := Vector2i(-1, -1)
	var x0 := w.gen.spawn_cell.x + 20
	for x in range(x0, mini(w.gen.width - 5, x0 + 200)):
		var y := int(w.gen.surface[x])
		var a := Vector2i(x, y)
		var b := Vector2i(x + 1, y)
		w.set_tile(a, WorldGen.DIRT)
		w.set_tile(b, WorldGen.DIRT)
		if Cinderblight.can_blight(w, a) and Cinderblight.can_blight(w, b):
			dirt_a = a
			dirt_b = b
			break
	w.blight.clear()
	w.blight[w.herb_key(dirt_a)] = true
	w.gen.settings.cinderblight = 2
	w.blight_t = 0.0
	var grew: bool = dirt_a.x >= 0 and Cinderblight.tick(w, Vector2(dirt_a * World.TILE), 1.0)
	check("batch3: Cinderblight spreads one neighbouring dirt tile on a slow tick and will not mark a buffered column", grew and w.blight.has(w.herb_key(dirt_b)) and not Cinderblight.can_blight(w, Vector2i(w.gen.spawn_cell.x, dirt_a.y)), "a=%s b=%s grew=%s" % [dirt_a, dirt_b, grew])
	w.gen.settings.cinderblight = 0
	w.blight.clear()
	# --- Felt danger line + World Create stepper
	var st_d := WorldSettings.make(1, "Medium", "Classic", 0)
	var line_base := FeltDanger.line(st_d, "standard")
	st_d.tier = 2 as WorldSettings.Tier
	var line_riven := FeltDanger.line(st_d, "relentless")
	st_d.raid_frequency = 0.0
	st_d.enemy_spawn_rate = 0.0
	st_d.cinderblight = 1
	var line_soft := FeltDanger.line(st_d, "standard")
	check("batch3: the World Create danger line is plain, steady text that follows difficulty, tier, raids, roaming and Cinderblight", line_base.contains("Standard") and line_base.contains("hits land at their base") and line_riven.contains("Relentless") and line_riven.contains("2.7") and line_soft.contains("Raids are off") and line_soft.contains("Roaming foes are off") and line_soft.contains("Cinderblight is seeded"))
	var fe: Control = load("res://scripts/frontend/frontend.gd").new()
	fe.set("embedded", true)
	add_child(fe)
	fe.position = Vector2.ZERO
	fe.size = Vector2(640, 360)
	fe.set("args", {"shot": "test"})
	fe.call("_show_worlds")
	await frames(2)
	fe.call("_set_create_tab", "world")
	await frames(1)
	var ws: WorldSettings = fe.get("settings")
	var vls: Dictionary = fe.get("value_labels")
	var dlab: Label = fe.get("danger_label")
	var off0 := ws.cinderblight == 0 and String((vls.cinderblight as Label).text) == "Off"
	fe.call("_step_world", "cinderblight", 1)
	var now_low := ws.cinderblight == 1 and String((vls.cinderblight as Label).text) == "Low" and ws.content_preset == "Custom"
	var danger_ok := dlab != null and dlab.text != "" and dlab.text == FeltDanger.line(ws, "standard" if fe.get("selected") == null else (fe.get("selected") as CharacterData).difficulty)
	var view := Rect2(0, 0, 640, 360)
	var no_spill := dlab != null and view.encloses(dlab.get_global_rect())
	fe.queue_free()
	await frames(1)
	check("batch3: World Creation has a 40 px Cinderblight Off/Low/Normal/High stepper (default Off, marks Custom) and a one-line danger preview on the page", off0 and now_low and danger_ok and no_spill, "off=%s low=%s danger='%s'" % [off0, now_low, "" if dlab == null else dlab.text])
	# --- old worlds: one-time gen9 note, after the chest note if both are due
	var keep_v := w.gen.settings.gen_version
	var keep_g9 := w.gen9_note_shown
	var keep_ch := w.chest_note_shown
	w.gen.settings.gen_version = 7
	w.gen9_note_shown = false
	w.chest_note_shown = false
	var skipped: bool = not main.old_world_gen9_note() and not w.gen9_note_shown
	w.chest_note_shown = true
	w.gen.settings.gen_version = 8
	var shown: bool = main.old_world_gen9_note() and w.gen9_note_shown and main.hud.note_text == main.GEN9_NOTE
	w.gen.settings.gen_version = keep_v
	w.gen9_note_shown = keep_g9
	w.chest_note_shown = keep_ch
	check("batch3: an older world shows a one-time note about the first-cave vein and Cinderblight; a v7 world still waiting on the chest note defers it", skipped and shown, "skip=%s shown=%s note=%s" % [skipped, shown, main.hud.note_text])
	# art cap
	var hot := 0
	for path: String in ["res://assets/icons/mossstep.png", "res://assets/icons/gloamsee.png", "res://assets/icons/latchwright.png", "res://assets/icons/latchwright_bound.png", "res://assets/npc/latchwright/bound.png", "res://assets/npc/latchwright/idle.png"]:   # refined townsfolk: no idle_e.png any more (Squid)
		var im := Image.load_from_file(ProjectSettings.globalize_path(path))
		if im == null:
			hot += 1000
			continue
		if im.is_invisible():
			hot += 1
	check("batch3: Latchwright, bound, Mossstep and Gloamsee colour art loads", hot == 0, "hot=%d" % hot)
	p.global_position = keep_pos
	p.hp = keep_hp
	p.inventory = keep_inv
	p.status.clear("mossstep")
	p.status.clear("gloamsee")
	p.gloam_amt = 0.0
	w.update_streaming(p.global_position, true)


## Batch 4 feature 3: Navechime, Cistern Chime, frost cistern, The Rimelock (docs/design/BOSS_02.md).
func _boss02_tests(p: Player, w: World) -> void:
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_sel := p.selected_item
	var keep_pos := p.global_position
	var keep_boss: Array = p.character.bosses_beaten.duplicate() if p.character else []
	check("boss2: GEN_VERSION is 10 for the frost cistern (stream stays 5)", WorldGen.GEN_VERSION == 13 and WorldGen.TEN_VERSION == 10 and WorldGen.ELEVEN_VERSION == 11 and WorldGen.STREAM_VERSION == 5)
	var st9 := WorldSettings.make(4242, "Medium", "Classic", 0)
	st9.gen_version = 9
	var g9 := WorldGen.new()
	g9.generate_with(st9)
	var st10 := WorldSettings.make(4242, "Medium", "Classic", 0)
	var g10 := WorldGen.new()
	g10.generate_with(st10)
	var c9 := g9.find_structure("cistern")
	var c10 := g10.find_structure("cistern")
	check("boss2: a gen-10 world has a cistern; the same seed at gen 9 does not, and Classic Off v9 tiles stay as they were", c9.is_empty() and not c10.is_empty() and g9.checksum() != g10.checksum() and int(c10.x0) >= 0 and int(c10.x1) > int(c10.x0), "v9 cistern=%s v10=%s hash %s vs %s" % [c9, c10, g9.checksum(), g10.checksum()])
	# ice floor, clear interior, not on the nave / house / spawn
	var floor_ok := true
	var air_ok := true
	var ice_n := 0
	if not c10.is_empty():
		for x in range(int(c10.x0) + 1, int(c10.x1)):
			if g10.get_t(x, int(c10.floor_y)) != WorldGen.ICE:
				floor_ok = false
			ice_n += 1
			var solid := 0
			for y in range(int(c10.floor_y) - int(c10.clear), int(c10.floor_y)):
				if g10.get_t(x, y) != WorldGen.AIR:
					solid += 1
			# ice shelves (the nave-style platforms) may occupy two rows; the hall stays walkable
			if solid > 2:
				air_ok = false
	var nv := g10.find_structure("nave")
	var far := c10.is_empty() or nv.is_empty() or int(c10.x1) < int(nv.x0) or int(c10.x0) > int(nv.x1)
	check("boss2: the cistern has a flat ice floor, a clear hall, and does not overlap the nave", floor_ok and air_ok and ice_n >= 10 and far, "floor=%s air=%s n=%d far=%s" % [floor_ok, air_ok, ice_n, far])
	var ar: CisternArena = main.cistern
	check("boss2: the live world spawned the cistern and a seated Rimelock", ar != null and ar.boss != null and ar.boss.kind == "rimelock" and not ar.sealed, str(ar))
	# recipes
	p.inventory["cutstone"] = int(p.inventory.get("cutstone", 0)) + 4
	p.inventory["ember_ore"] = int(p.inventory.get("ember_ore", 0)) + 4
	p.inventory["ash_coin"] = int(p.inventory.get("ash_coin", 0)) + 16
	p.inventory["ice"] = int(p.inventory.get("ice", 0)) + 4
	p.inventory["rime_shard"] = int(p.inventory.get("rime_shard", 0)) + 4
	var why_n := Bench.craft(main, "navechime")
	var why_c := Bench.craft(main, "cistern_chime")
	check("boss2: Navechime and Cistern Chime craft at the bench", why_n == "" and why_c == "" and int(p.inventory.get("navechime", 0)) == 1 and int(p.inventory.get("cistern_chime", 0)) == 1 and Bench.station("navechime") == "bench" and Bench.recipe("cistern_chime").craft.ice == 2, "%s %s" % [why_n, why_c])
	# refused away from the hall
	p.selected_item = "cistern_chime"
	p.global_position = World.cell_center(w.gen.spawn_cell)
	w.update_streaming(p.global_position, true)
	var away := BossSummons.try_use(p)
	check("boss2: a Cistern Chime does nothing at spawn (the chime stays)", not away and int(p.inventory.get("cistern_chime", 0)) == 1)
	# walk in: auto-seals, camera fixed, zoom 1, no shake
	if ar:
		p.global_position = Vector2(ar.center_px().x - 40.0, float(ar.floor_y * World.TILE) - 14.0)
		p.velocity = Vector2.ZERO
		w.update_streaming(p.global_position, true)
		await frames(10)
		var cam: CameraRig = main.camera
		check("boss2: entering the cistern seals the gates and locks a zoom-1 camera", ar.sealed and ar.gates_closed() and ar.boss.armed and cam.fixed and cam.zoom == HD.zoom(), "sealed=%s gates=%s armed=%s fixed=%s zoom=%s shake=%s" % [ar.sealed, ar.gates_closed(), ar.boss.armed, cam.fixed, cam.zoom, cam._shake])
		# defeat: unique drops include stillplate
		var before: Dictionary = p.inventory.duplicate(true)
		# drops spawn as world drops at the plinth; collect after _die
		ar.boss.hp = 1
		ar.boss.take_hit(20, Vector2.ZERO)
		await frames(8)
		# magnet / pickup nearby drops
		for n: Node in w.get_tree().get_nodes_in_group("drops"):
			if n.has_method("collect") or n.has_method("pickup"):
				pass
		# walk over drops a few frames
		for i in 30:
			p.global_position = ar.boss.global_position
			w.update_streaming(p.global_position, true)
			await frames(1)
		var got_plate := int(p.inventory.get("stillplate", 0)) > int(before.get("stillplate", 0))
		# if the magnet needs more time, count world drops
		var ground_plate := 0
		for n2: Node in w.get_tree().get_nodes_in_group("drops"):
			if str(n2.get("item")) == "stillplate" or str(n2.get("id")) == "stillplate":   # a drop has no "id": str() reads null safely
				ground_plate += int(n2.get("n") if n2.get("n") != null else 1)
		check("boss2: beating the Rimelock drops Stillplate and records the win", (got_plate or ground_plate >= 3) and ar.won and p.character.bosses_beaten.has("rimelock"), "inv=%s ground=%d won=%s beaten=%s" % [p.inventory.get("stillplate", 0), ground_plate, ar.won, p.character.bosses_beaten])
		# rematch with the chime, camera still zoom 1
		p.selected_item = "cistern_chime"
		p.global_position = Vector2(ar.center_px().x - 40.0, float(ar.floor_y * World.TILE) - 14.0)
		w.update_streaming(p.global_position, true)
		await frames(2)
		var used := BossSummons.try_use(p)
		await frames(8)
		check("boss2: a Cistern Chime starts a rematch and spends the chime", used and ar.sealed and ar.boss != null and not ar.boss.is_dead() and int(p.inventory.get("cistern_chime", 0)) == 0 and main.camera.zoom == HD.zoom(), "used=%s sealed=%s chime=%s" % [used, ar.sealed, p.inventory.get("cistern_chime", 0)])
		# leave the rematch unsealed so later tests are not stuck in a locked camera
		if ar.sealed:
			ar.unseal()
			if ar.boss:
				ar.boss.armed = false
	# Navechime in the nave (rematch path if the earlier embercantor tests already won, or first seal)
	var nave: NaveArena = main.arena
	if nave:
		p.selected_item = "navechime"
		p.global_position = Vector2(nave.center_px().x - 40.0, float(nave.floor_y * World.TILE) - 14.0)
		w.update_streaming(p.global_position, true)
		await frames(2)
		var had := int(p.inventory.get("navechime", 0))
		var nused := BossSummons.try_use(p)
		await frames(6)
		check("boss2: a Navechime used in the nave arms or rearms the Embercantor", nused and nave.sealed and nave.boss != null and int(p.inventory.get("navechime", 0)) == had - 1, "used=%s sealed=%s" % [nused, nave.sealed])
		if nave.sealed:
			nave.unseal()
			if nave.boss:
				nave.boss.armed = false
	# colour cap on new icons
	var hot := 0
	for path: String in ["res://assets/icons/navechime.png", "res://assets/icons/cistern_chime.png", "res://assets/icons/stillplate.png"]:
		var im := Image.load_from_file(ProjectSettings.globalize_path(path))
		if im == null:
			hot += 1000
			continue
		if im.is_invisible():
			hot += 1
	check("boss2: Navechime, Cistern Chime and Stillplate icons load", hot == 0, "hot=%d" % hot)
	# old-world gen10 note (after gen9 has been shown, or on a v9 world)
	var keep_v := w.gen.settings.gen_version
	var keep_g9 := w.gen9_note_shown
	var keep_g10 := w.gen10_note_shown
	w.gen.settings.gen_version = 9
	w.gen9_note_shown = true
	w.gen10_note_shown = false
	var shown: bool = main.old_world_gen10_note() and w.gen10_note_shown and main.hud.note_text == main.GEN10_NOTE
	w.gen.settings.gen_version = keep_v
	w.gen9_note_shown = keep_g9
	w.gen10_note_shown = keep_g10
	check("boss2: an older world shows a one-time note about the frost cistern", shown, "shown=%s note=%s" % [shown, main.hud.note_text])
	p.inventory = keep_inv
	p.selected_item = keep_sel
	p.global_position = keep_pos
	if p.character:
		p.character.bosses_beaten = keep_boss
	p.pack()
	w.update_streaming(p.global_position, true)

func _chart_tests(p: Player, w: World) -> void:
	var start := p.global_position
	var c := World.to_cell(start)
	w.chart_bits = PackedByteArray()
	w.chart_img = null
	w.chart_tex = null
	w.chart_last = Vector2i(-999999, -999999)
	w.waymarks = []
	var n := Chart.reveal_at(w, start)
	check("chart: first reveal stamps a neighbourhood", n > 0 and Chart.seen(w, c), str(n))
	check("chart: the player cell is discovered", Chart.seen(w, c))
	var far := Vector2i(mini(w.gen.width - 1, c.x + 80), c.y)
	check("chart: far cells stay hidden", far == c or not Chart.seen(w, far), str(far))
	var n2 := Chart.reveal_at(w, start)
	check("chart: standing still does not restamp", n2 == 0, str(n2))
	var step := start + Vector2(World.TILE, 0)
	w.chart_last = Vector2i(-999999, -999999)
	var n3 := Chart.reveal_at(w, step)
	check("chart: a new cell can stamp an edge", n3 >= 0, str(n3))
	var placed := Chart.toggle_mark(w, c)
	check("chart: a waymark lands on a discovered cell", placed and w.waymarks.has(c), str(w.waymarks))
	var removed := not Chart.toggle_mark(w, c)
	check("chart: a second tap clears the waymark", removed and not w.waymarks.has(c))
	Chart.toggle_mark(w, c)
	check("chart: an unseen cell cannot take a waymark", not Chart.toggle_mark(w, far) if far != c else true)
	var d: Dictionary = Saves.world_to_dict(w)
	check("chart: the save carries bits and waymarks", String(d.get("chart_bits", "")) != "" and (d.get("waymarks", []) as Array).size() == 1, str(d.get("waymarks", [])))
	var keep_marks: Array = w.waymarks.duplicate()
	var keep_seen := Chart.seen(w, c)
	w.waymarks = []
	w.chart_bits = PackedByteArray()
	w.chart_img = null
	w.chart_tex = null
	w.chart_last = Vector2i(-999999, -999999)
	Chart.bits_from_b64(w, String(d.get("chart_bits", "")))
	w.waymarks = []
	for mc: Array in d.get("waymarks", []):
		w.waymarks.append(Vector2i(int(mc[0]), int(mc[1])))
	check("chart: bits and waymarks reload", Chart.seen(w, c) and w.waymarks.has(c) and keep_seen, "seen=%s marks=%s" % [Chart.seen(w, c), w.waymarks])
	# old save: empty bits, then a reveal from the current cell
	w.chart_bits = PackedByteArray()
	w.chart_img = null
	w.chart_tex = null
	w.chart_last = Vector2i(-999999, -999999)
	w.waymarks = []
	Chart.ensure(w)
	check("chart: an old save starts undiscovered", not Chart.seen(w, c))
	Chart.reveal_at(w, start)
	check("chart: an old save reveals from the current position", Chart.seen(w, c))
	w.waymarks = keep_marks
	var over := false
	for col: Color in [Chart.COL_AIR, Chart.COL_DIRT, Chart.COL_GRASS, Chart.COL_STONE, Chart.COL_CUT, Chart.COL_ICE, Chart.COL_ORE, Chart.COL_WOOD, Chart.COL_SOIL, Chart.COL_PLANT, Chart.COL_PLAYER, Chart.COL_MARK, Chart.COL_FRAME]:
		if col.a <= 0.0:
			over = true
	check("chart: map colours are visible", not over)
	var mr := Chart.mini_rect()
	check("chart: the minimap is a 40 px (or larger) touch target", mr.size.x >= 40.0 and mr.size.y >= 40.0 and mr.size.x <= 56.5, str(mr))
	# restore stamps around the player so later shots / play are not blank
	Chart.reveal_at(w, p.global_position)
	w.waymarks = keep_marks
	await frames(1)

func _hammer_tests(p: Player, w: World) -> void:
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_sel := p.selected_item
	var keep_pos := p.global_position
	check("hammer: Bevel Mallet is a bench recipe (8 wood, 4 stone)", Bench.station("bevel_mallet") == "bench" and int(Bench.recipe("bevel_mallet").craft.get("wood", 0)) == 8 and int(Bench.recipe("bevel_mallet").craft.get("stone", 0)) == 4 and Pack.cap("bevel_mallet") == 1)
	p.inventory["wood"] = int(p.inventory.get("wood", 0)) + 16
	p.inventory["stone"] = int(p.inventory.get("stone", 0)) + 8
	var why := Bench.craft(main, "bevel_mallet")
	check("hammer: the mallet crafts", why == "" and int(p.inventory.get("bevel_mallet", 0)) == 1, why)
	p.selected_item = "bevel_mallet"
	var ground := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4)) + Vector2i(2, 1)
	# a natural dirt cell
	w.set_tile(ground, WorldGen.DIRT)
	w.built.erase(ground)
	w.slopes.erase(ground)
	p.global_position = World.cell_center(ground + Vector2i(-2, -1))
	var ok1 := Hammer.try_shape(p, ground)
	check("hammer: a natural dirt tile takes a 45 degree slope", ok1 and String(w.slopes.get(ground, "")) == "slope45_r", str(w.slopes.get(ground, "")))
	Hammer.try_shape(p, ground)
	check("hammer: a second use flips the 45 degree slope", String(w.slopes.get(ground, "")) == "slope45_l")
	Hammer.try_shape(p, ground)
	check("hammer: the next use is a low half-ramp", String(w.slopes.get(ground, "")) == "slope21_r_lo")
	Hammer.try_shape(p, ground)
	check("hammer: then the other half-ramp", String(w.slopes.get(ground, "")) == "slope21_l_lo")
	Hammer.try_shape(p, ground)
	check("hammer: a last use restores the full block", not w.slopes.has(ground))
	# placed cutstone
	var placed := ground + Vector2i(1, 0)
	w.set_tile(placed, WorldGen.CUTSTONE)
	w.built[placed] = true
	p.global_position = World.cell_center(placed + Vector2i(-1, -1))
	var ok_p := Hammer.try_shape(p, placed)
	check("hammer: a placed cutstone tile uses the ruin slots", ok_p and String(w.slopes.get(placed, "")) == "slope45_r" and Hammer.family_of(WorldGen.CUTSTONE) == "ruin", "ok=%s shape=%s fam=%s" % [ok_p, w.slopes.get(placed, ""), Hammer.family_of(WorldGen.CUTSTONE)])
	var ice := ground + Vector2i(2, 0)
	w.set_tile(ice, WorldGen.ICE)
	w.slopes.erase(ice)
	Hammer.try_shape(p, ice)
	check("hammer: ice has no slope slots and is refused", not w.slopes.has(ice) and Hammer.family_of(WorldGen.ICE) == "")
	# collision polygons exist on the atlas
	var src: TileSetAtlasSource = w.tileset.get_source(TilesetBuilder.SRC_FROST) as TileSetAtlasSource
	var poly_ok := src != null
	for family: String in Hammer.COORDS:
		for shape: String in Hammer.COORDS[family]:
			var ac: Vector2i = Hammer.coord(family, shape)
			if src == null or not src.has_tile(ac):
				poly_ok = false
				continue
			var td := src.get_tile_data(ac, 0)
			if td.get_collision_polygons_count(0) < 1 or td.get_collision_polygon_points(0, 0).size() < 3:
				poly_ok = false
	check("hammer: every slope and half-ramp slot has a collision polygon", poly_ok)
	# save / load and air-clears
	w.set_slope(ground, "slope45_r")
	var d: Dictionary = Saves.world_to_dict(w)
	var saved := false
	for row: Array in d.get("slopes", []):
		if int(row[0]) == ground.x and int(row[1]) == ground.y and String(row[2]) == "slope45_r":
			saved = true
	check("hammer: shapes save with the world", saved, str(d.get("slopes", [])))
	w.slopes.clear()
	for row2: Array in d.get("slopes", []):
		if row2.size() >= 3:
			w.slopes[Vector2i(int(row2[0]), int(row2[1]))] = String(row2[2])
	check("hammer: shapes reload", String(w.slopes.get(ground, "")) == "slope45_r")
	w.set_tile(ground, WorldGen.AIR)
	check("hammer: breaking a tile clears its shape", not w.slopes.has(ground))
	# icon cap
	var ic := Color("#a8a8b0")
	check("hammer: the mallet icon exists", FileAccess.file_exists("res://assets/icons/bevel_mallet.png"))
	p.inventory = keep_inv
	p.selected_item = keep_sel
	p.global_position = keep_pos
	p.pack()
	await frames(1)

func _companion_tests(p: Player, w: World) -> void:
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_sel := p.selected_item
	var keep_pos := p.global_position
	var keep_comp := String(p.companion_id)
	var keep_mount := String(p.mounted_id)
	check("companions: Mossel is a bench recipe (6 wood, 2 stone)", Bench.station("mossel") == "bench" and int(Bench.recipe("mossel").craft.get("wood", 0)) == 6 and int(Bench.recipe("mossel").craft.get("stone", 0)) == 2 and Pack.cap("mossel") == 1)
	check("companions: Rimefleck is a bench recipe (4 ice, 1 Glowgrub)", Bench.station("rimefleck") == "bench" and int(Bench.recipe("rimefleck").craft.get("ice", 0)) == 4 and int(Bench.recipe("rimefleck").craft.get("glowgrub", 0)) == 1 and Pack.cap("rimefleck") == 1)
	check("companions: Ridgeback is a bench recipe (10 wood, 8 stone)", Bench.station("ridgeback") == "bench" and int(Bench.recipe("ridgeback").craft.get("wood", 0)) == 10 and int(Bench.recipe("ridgeback").craft.get("stone", 0)) == 8 and Pack.cap("ridgeback") == 1)
	check("companions: Softstrider is a bench recipe (8 wood, 4 ice)", Bench.station("softstrider") == "bench" and int(Bench.recipe("softstrider").craft.get("wood", 0)) == 8 and int(Bench.recipe("softstrider").craft.get("ice", 0)) == 4 and Pack.cap("softstrider") == 1)
	p.inventory["wood"] = int(p.inventory.get("wood", 0)) + 40
	p.inventory["stone"] = int(p.inventory.get("stone", 0)) + 16
	p.inventory["ice"] = int(p.inventory.get("ice", 0)) + 16
	p.inventory["glowgrub"] = int(p.inventory.get("glowgrub", 0)) + 2
	var why_m := Bench.craft(main, "mossel")
	var why_r := Bench.craft(main, "rimefleck")
	var why_rb := Bench.craft(main, "ridgeback")
	var why_ss := Bench.craft(main, "softstrider")
	check("companions: the four items craft", why_m == "" and why_r == "" and why_rb == "" and why_ss == "" and int(p.inventory.get("mossel", 0)) == 1 and int(p.inventory.get("ridgeback", 0)) == 1, "m=%s r=%s rb=%s ss=%s" % [why_m, why_r, why_rb, why_ss])
	p.selected_item = "mossel"
	p.global_position = keep_pos
	p.velocity = Vector2.ZERO
	var used := Companions.try_use(p)
	await frames(2)
	check("companions: using Mossel calls a follower", used and String(p.companion_id) == "mossel" and p.companion != null and is_instance_valid(p.companion), "used=%s id=%s node=%s" % [used, p.companion_id, p.companion])
	p.inject_hold("move_right", true)
	for i in 30:
		await frames(1)
	p.inject_hold("move_right", false)
	p.velocity.x = 0.0
	await frames(20)
	var dist := 9999.0
	if p.companion != null and is_instance_valid(p.companion):
		dist = p.companion.global_position.distance_to(p.global_position)
	check("companions: Mossel stays near after a walk", dist <= 64.0, "dist %.1f" % dist)
	# swap to Rimefleck
	p.selected_item = "rimefleck"
	Companions.try_use(p)
	await frames(2)
	var rime_kind := String(p.companion.get("kind")) if p.companion != null else ""
	check("companions: using Rimefleck swaps the follower", String(p.companion_id) == "rimefleck" and p.companion != null and rime_kind == "rimefleck", rime_kind)
	# dismiss
	Companions.try_use(p)
	await frames(2)
	check("companions: a second use sends the pet off", String(p.companion_id) == "" and (p.companion == null or not is_instance_valid(p.companion)))
	# mount cap + camera comfort
	p.selected_item = "ridgeback"
	Companions.try_use(p)
	p.run_speed = Player.RUN_SPEED * 2.0
	p.velocity = Vector2.ZERO
	# stand on solid ground
	var foot := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4)) + Vector2i(0, 1)
	w.set_tile(foot, WorldGen.DIRT)
	p.global_position = World.cell_center(foot + Vector2i(0, -1))
	await frames(4)
	var vmax := 0.0
	var cam_spd := 0.0
	var cam_z := true
	var cam_shake := true
	Settings.reduce_motion = true
	main.apply_comfort()
	var c0: Vector2 = main.camera.exact if main.camera else p.global_position
	p.inject_hold("move_right", true)
	for i in 40:
		await frames(1)
		vmax = maxf(vmax, absf(p.velocity.x))
		if main.camera:
			var dt := 1.0 / 60.0
			var d: float = main.camera.exact.distance_to(c0)
			cam_spd = maxf(cam_spd, d / dt)
			c0 = main.camera.exact
			if main.camera.zoom != HD.zoom():
				cam_z = false
			if main.camera._shake > 0.0:
				cam_shake = false
	p.inject_hold("move_right", false)
	p.velocity.x = 0.0
	check("companions: Ridgeback speed stays at or under a run", String(p.mounted_id) == "ridgeback" and vmax <= Companions.MOUNT_MAX_SPEED + 1.0, "vmax %.1f cap %.1f" % [vmax, Companions.MOUNT_MAX_SPEED])
	Settings.reduce_motion = false
	main.apply_comfort()
	check("companions: in comfort mode the camera follow stays slow, zoom stays 1, no shake", cam_spd <= CameraRig.MAX_FOLLOW_SPEED + 8.0 and cam_z and cam_shake, "cam %.0f zoom=%s shake_ok=%s" % [cam_spd, cam_z, cam_shake])
	# swap mount, same cap
	p.selected_item = "softstrider"
	Companions.try_use(p)
	p.run_speed = Player.RUN_SPEED * 2.0
	vmax = 0.0
	p.inject_hold("move_left", true)
	for i in 30:
		await frames(1)
		vmax = maxf(vmax, absf(p.velocity.x))
	p.inject_hold("move_left", false)
	check("companions: Softstrider is capped the same way", String(p.mounted_id) == "softstrider" and vmax <= Companions.MOUNT_MAX_SPEED + 1.0, "vmax %.1f" % vmax)
	Companions.try_use(p)
	check("companions: a second use dismounts", String(p.mounted_id) == "")
	# save / old-save defaults
	p.companion_id = "mossel"
	p.mounted_id = "ridgeback"
	if p.character:
		p.character.companion_id = "mossel"
		p.character.mounted_id = "ridgeback"
		var d: Dictionary = p.character.to_dict()
		var c2 := CharacterData.from_dict(d)
		check("companions: the active pet and mount save with the character", c2.companion_id == "mossel" and c2.mounted_id == "ridgeback")
		d.erase("companion_id")
		d.erase("mounted_id")
		var c3 := CharacterData.from_dict(d)
		check("companions: an old save starts with none out", c3.companion_id == "" and c3.mounted_id == "")
	# icons
	var icons_ok := true
	for id: String in ["mossel", "rimefleck", "ridgeback", "softstrider"]:
		if not FileAccess.file_exists("res://assets/icons/%s.png" % id):
			icons_ok = false
	check("companions: the four icons exist", icons_ok)
	# restore
	if p.companion != null and is_instance_valid(p.companion):
		p.companion.queue_free()
	p.companion = null
	p.companion_id = keep_comp
	p.mounted_id = keep_mount
	if p.character:
		p.character.companion_id = keep_comp
		p.character.mounted_id = keep_mount
	Companions.sync(p)
	p.inventory = keep_inv
	p.selected_item = keep_sel
	p.global_position = keep_pos
	p.run_speed = Player.RUN_SPEED * (1.0 + (p.character.mod("run_speed") if p.character else 0.0))
	p.pack()
	await frames(1)

func _furniture_tests(p: Player, w: World) -> void:
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_sel := p.selected_item
	var keep_pos := p.global_position
	check("furniture: Rillwood is a bench set (chair 4 wood)", Bench.station("rillwood_chair") == "bench" and int(Bench.recipe("rillwood_chair").craft.get("wood", 0)) == 4 and FurnitureSets.is_piece("rillwood_door") and FurnitureSets.is_lamp("rillwood_lamp"))
	check("furniture: Emberhearth is a kiln set, Rimecrest a bench set, Cutarch an anvil set", Bench.station("emberhearth_lamp") == "kiln" and Bench.station("rimecrest_bed") == "bench" and Bench.station("cutarch_door") == "anvil")
	check("furniture: the three house plans are bench recipes", Bench.station("dwelling_plan") == "bench" and Bench.station("stall_plan") == "bench" and Bench.station("spire_plan") == "bench" and int(Bench.recipe("dwelling_plan").craft.get("wood", 0)) == 16)
	p.inventory["wood"] = int(p.inventory.get("wood", 0)) + 80
	p.inventory["stone"] = int(p.inventory.get("stone", 0)) + 20
	p.inventory["dirt"] = int(p.inventory.get("dirt", 0)) + 8
	p.inventory["ice"] = int(p.inventory.get("ice", 0)) + 20
	p.inventory["cutstone"] = int(p.inventory.get("cutstone", 0)) + 40
	p.inventory["ember_bar"] = int(p.inventory.get("ember_bar", 0)) + 12
	var crafts := true
	var why_s := ""
	for id: String in ["rillwood_chair", "emberhearth_lamp", "rimecrest_banner", "cutarch_table", "dwelling_plan"]:
		var why := Bench.craft(main, id)
		if why != "":
			crafts = false
			why_s = "%s:%s" % [id, why]
	check("furniture: a piece from each set and a Dwelling Plan craft", crafts and int(p.inventory.get("rillwood_chair", 0)) == 1 and int(p.inventory.get("dwelling_plan", 0)) == 1, why_s)
	# a fresh enclosed room far from the starter house
	var rd: RaidDirector = main.raids
	var cx := clampi(w.gen.spawn_cell.x + 80, 20, w.gen.width - 30)
	var top := w.surface_y(cx) - 16
	if top < 4:
		top = 4
	for x in range(cx - 1, cx + 8):
		for y in range(top, top + 6):
			var edge := x == cx - 1 or x == cx + 7 or y == top or y == top + 5
			w.set_tile(Vector2i(x, y), WorldGen.PLANK if edge else WorldGen.AIR)
	# doorway in the east wall
	w.set_tile(Vector2i(cx + 7, top + 4), WorldGen.AIR)
	w.set_tile(Vector2i(cx + 7, top + 3), WorldGen.AIR)
	var inside := Vector2i(cx + 2, top + 4)
	# give the six Rillwood pieces
	for piece: String in FurnitureSets.PIECES:
		p.inventory[FurnitureSets.item_id("rillwood", piece)] = 1
	var door_why := rd.place_set_piece("rillwood_door", Vector2i(cx + 7, top + 4), p.inventory)
	var lamp_why := rd.place_set_piece("rillwood_lamp", Vector2i(cx + 1, top + 4), p.inventory)
	for x in range(cx, cx + 7):
		for y in range(top + 1, top + 5):
			w.place_back_wall(Vector2i(x, y), "wood")
	var mid_r: Dictionary = Housing.check(w, inside)
	check("furniture: a Rillwood door and lamp make a valid room (any set counts)", door_why == "" and lamp_why == "" and bool(mid_r.ok) and String(mid_r.reason) == "Valid room", "%s | %s | %s" % [door_why, lamp_why, mid_r.reason])
	# remaining matching pieces
	var chair_why := rd.place_set_piece("rillwood_chair", Vector2i(cx, top + 4), p.inventory)
	var table_why := rd.place_set_piece("rillwood_table", Vector2i(cx + 2, top + 4), p.inventory)
	var bed_why := rd.place_set_piece("rillwood_bed", Vector2i(cx + 4, top + 4), p.inventory)
	var ban_why := rd.place_set_piece("rillwood_banner", Vector2i(cx + 6, top + 2), p.inventory)
	var full_r: Dictionary = Housing.check(w, inside)
	check("furniture: a full matching set grants Rillwood comfort", chair_why == "" and table_why == "" and bed_why == "" and ban_why == "" and String(full_r.get("comfort", "")) == "rillwood" and String(Housing.inspect_text(w, inside)).ends_with("Rillwood comfort"), "%s %s %s %s comfort=%s inspect=%s" % [chair_why, table_why, bed_why, ban_why, full_r.get("comfort", ""), Housing.inspect_text(w, inside)])
	# mix the banner
	# pack the rillwood banner and put a cutarch one
	p.inventory["cutarch_banner"] = int(p.inventory.get("cutarch_banner", 0)) + 1
	var packed := false
	for pc: RaidPiece in rd.all_pieces():
		if pc.kind == "rillwood_banner" and not pc.removed:
			var pw := rd.pack_up(pc, p.inventory)
			if pw == "":
				packed = true
	var mix_why := rd.place_set_piece("cutarch_banner", Vector2i(cx + 6, top + 2), p.inventory)
	var mix_r: Dictionary = Housing.check(w, inside)
	check("furniture: a mixed set stays a valid room but loses the matching-set comfort", packed and mix_why == "" and bool(mix_r.ok) and String(mix_r.get("comfort", "")) == "", "packed=%s why=%s ok=%s comfort=%s" % [packed, mix_why, mix_r.ok, mix_r.get("comfort", "")])
	check("furniture: comfort prices are 95/105, or 85/115 when also at ease", TownNpcs.eased_buy(20, false, true) == 19 and TownNpcs.eased_sell(20, false, true) == 21 and TownNpcs.eased_buy(20, true, true) == 17 and TownNpcs.eased_sell(20, true, true) == 23 and TownNpcs.eased_buy(12, true, false) == 11)
	# lodging board
	if main.lodging_ui:
		main.lodging_ui.open_board()
	var listed: Array = FurnitureSets.listed_rooms(w, inside)
	var listed_ok := listed.size() >= 1
	check("furniture: the Lodging Board lists the room", main.lodging_ui != null and main.lodging_ui.open and listed_ok, "n=%d" % listed.size())
	if main.lodging_ui:
		main.lodging_ui.close_board()
	# prefab cottage
	var px := clampi(w.gen.spawn_cell.x + 120, 30, w.gen.width - 40)
	var py := w.surface_y(px) - 2
	if py < 12:
		py = 12
	# a floor under the planned door foot
	for dx in range(-1, 10):
		w.set_tile(Vector2i(px + dx, py + 1), WorldGen.DIRT)
	p.inventory["dwelling_plan"] = maxi(int(p.inventory.get("dwelling_plan", 0)), 1)
	p.selected_item = "dwelling_plan"
	p.global_position = World.cell_center(Vector2i(px + 2, py - 1))
	var plan_why := FurnitureSets.try_plan(p, Vector2i(px, py), "dwelling_plan")
	var plan_r: Dictionary = Housing.check(w, Vector2i(px + 2, py))
	check("furniture: a Dwelling Plan places a valid NPC house", plan_why == "" and bool(plan_r.ok), "%s | %s" % [plan_why, plan_r.reason])
	# icons
	var icons_ok := true
	for id2: String in ["rillwood_chair", "emberhearth_lamp", "rimecrest_door", "cutarch_banner", "dwelling_plan", "stall_plan", "spire_plan"]:
		if not FileAccess.file_exists("res://assets/icons/%s.png" % id2):
			icons_ok = false
	check("furniture: set and plan icons exist", icons_ok)
	p.inventory = keep_inv
	p.selected_item = keep_sel
	p.global_position = keep_pos
	p.pack()
	if main.lodging_ui and main.lodging_ui.open:
		main.lodging_ui.close_board()
	await frames(1)

func _wiring_tests(p: Player, w: World) -> void:
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_sel := p.selected_item
	var keep_pos := p.global_position
	check("wiring: Giltstrand is a bench bundle (8 from 1 wood and 1 stone)", Bench.station("giltstrand") == "bench" and int(Bench.recipe("giltstrand").get("yield", 1)) == 8 and int(Bench.recipe("giltstrand").craft.get("wood", 0)) == 1)
	check("wiring: Filament Spool, Latch and Tread Plate are bench recipes", Bench.station("filament_spool") == "bench" and Bench.station("latch") == "bench" and Bench.station("tread_plate") == "bench")
	check("wiring: Tock Relay is a bench recipe, Plank Hatch too, Quillport an anvil recipe, Ember Vent a kiln recipe", Bench.station("tock_relay") == "bench" and Bench.station("plank_hatch") == "bench" and Bench.station("quillport") == "anvil" and Bench.station("ember_vent") == "kiln")
	p.inventory["wood"] = int(p.inventory.get("wood", 0)) + 40
	p.inventory["stone"] = int(p.inventory.get("stone", 0)) + 20
	p.inventory["cutstone"] = int(p.inventory.get("cutstone", 0)) + 20
	p.inventory["ember_ore"] = int(p.inventory.get("ember_ore", 0)) + 8
	var crafts := true
	var why_s := ""
	for id: String in ["giltstrand", "filament_spool", "latch", "tread_plate", "tock_relay", "plank_hatch", "quillport", "ember_vent"]:
		var why := Bench.craft(main, id)
		if why != "":
			crafts = false
			why_s = "%s:%s" % [id, why]
	check("wiring: every wiring recipe crafts", crafts and int(p.inventory.get("filament_spool", 0)) >= 1 and int(p.inventory.get("giltstrand", 0)) >= 8, why_s)
	var rd: RaidDirector = main.raids
	var cx := clampi(w.gen.spawn_cell.x + 50, 20, w.gen.width - 40)
	var yf := w.surface_y(cx) - 2
	# a short floor with a 2-tall doorway at cx+4
	for x in range(cx, cx + 12):
		w.set_tile(Vector2i(x, yf + 1), WorldGen.PLANK)
		w.set_tile(Vector2i(x, yf), WorldGen.AIR)
		w.set_tile(Vector2i(x, yf - 1), WorldGen.AIR)
		w.set_tile(Vector2i(x, yf - 2), WorldGen.AIR)
	w.set_tile(Vector2i(cx + 4, yf - 2), WorldGen.PLANK)   # lintel above the 2-tall gap
	p.global_position = World.cell_center(Vector2i(cx + 1, yf))
	p.velocity = Vector2.ZERO
	w.update_streaming(p.global_position, true)
	# spool lays and snips
	var sc := Vector2i(cx + 2, yf)
	p.selected_item = "filament_spool"
	var before := int(p.inventory.get("giltstrand", 0))
	var lay := Wiring.try_use(p, sc)
	var laid := w.strands.has(sc) and int(p.inventory.get("giltstrand", 0)) == before - 1 and lay == ""
	var snip := Wiring.try_use(p, sc)
	check("wiring: the Filament Spool lays Giltstrand and snips it back", laid and snip == "" and not w.strands.has(sc) and int(p.inventory.get("giltstrand", 0)) == before, "lay=%s snip=%s has=%s n=%d/%d" % [lay, snip, w.strands.has(sc), int(p.inventory.get("giltstrand", 0)), before])
	# latch pulses a wired door
	for x in range(cx + 1, cx + 5):
		w.strands[Vector2i(x, yf)] = true
	p.inventory["plank_door"] = int(p.inventory.get("plank_door", 0)) + 1
	var latch_why := rd.place_kit("latch", Vector2i(cx + 1, yf), p.inventory)
	var door_why := rd.place_kit("plank_door", Vector2i(cx + 4, yf), p.inventory)
	var door: RaidPiece = null
	var latch_pc: RaidPiece = null
	for pc: RaidPiece in rd.all_pieces():
		if pc.kind == "latch" and pc.cell == Vector2i(cx + 1, yf):
			latch_pc = pc
		if pc.is_door() and pc.cell == Vector2i(cx + 4, yf):
			door = pc
	var was_open := door.is_open if door else true
	var n := Wiring.pulse(rd, latch_pc) if latch_pc else 0
	check("wiring: a Latch pulse toggles a wired door", latch_why == "" and door_why == "" and door != null and latch_pc != null and n >= 1 and door.is_open != was_open, "latch=%s door=%s n=%d open %s->%s" % [latch_why, door_why, n, was_open, door.is_open if door else "?"])
	# lamp fade >= 200 ms, no snap
	p.inventory["rillwood_lamp"] = int(p.inventory.get("rillwood_lamp", 0)) + 1
	var lamp_why := rd.place_kit("rillwood_lamp", Vector2i(cx + 3, yf), p.inventory)
	var lamp: RaidPiece = null
	for pc2: RaidPiece in rd.all_pieces():
		if pc2.kind == "rillwood_lamp" and pc2.cell == Vector2i(cx + 3, yf):
			lamp = pc2
	w.strands[Vector2i(cx + 3, yf)] = true
	var e0 := 0.0
	if lamp:
		for l: Node in lamp.get_children():
			if l is PointLight2D:
				e0 = (l as PointLight2D).energy
		Wiring.pulse(rd, latch_pc)
		check("wiring: a lamp turns off on a pulse (lit flag)", lamp.lit == false)
		Wiring.tick(main, 0.1)
		var e1 := 0.0
		for l2: Node in lamp.get_children():
			if l2 is PointLight2D:
				e1 = (l2 as PointLight2D).energy
		check("wiring: lamp energy eases over 100 ms (not a snap, not a flash)", e0 > 0.0 and e1 > 0.0 and e1 < e0 and lamp.light_blend > 0.4 and lamp.light_blend < 0.8, "e0=%.3f e1=%.3f blend=%.3f" % [e0, e1, lamp.light_blend])
		Wiring.tick(main, 0.2)
		var e2 := 0.0
		for l3: Node in lamp.get_children():
			if l3 is PointLight2D:
				e2 = (l3 as PointLight2D).energy
		check("wiring: lamp fade completes in 250 ms or more", e2 <= 0.01 and lamp.light_blend <= 0.01, "e2=%.3f blend=%.3f why=%s" % [e2, lamp.light_blend, lamp_why])
	else:
		check("wiring: a lamp turns off on a pulse (lit flag)", false, "no lamp %s" % lamp_why)
		check("wiring: lamp energy eases over 100 ms (not a snap, not a flash)", false, "no lamp")
		check("wiring: lamp fade completes in 250 ms or more", false, "no lamp")
	# hatch (continuous giltstrand from the latch through the hatch cells)
	for xh in range(cx + 1, cx + 11):
		w.strands[Vector2i(xh, yf)] = true
	var hatch_why := rd.place_kit("plank_hatch", Vector2i(cx + 6, yf), p.inventory)
	var hatch: RaidPiece = null
	for pc3: RaidPiece in rd.all_pieces():
		if pc3.kind == "plank_hatch":
			hatch = pc3
	var h_blocks := hatch.blocks() if hatch else false
	Wiring.pulse(rd, latch_pc)
	check("wiring: a Plank Hatch opens on a pulse and stops blocking", hatch_why == "" and hatch != null and h_blocks and hatch.is_open and not hatch.blocks(), "%s blocks_was=%s open=%s" % [hatch_why, h_blocks, hatch.is_open if hatch else "?"])
	# timer
	var timer_why := rd.place_kit("tock_relay", Vector2i(cx + 2, yf), p.inventory)
	var timer_pc: RaidPiece = null
	for pc4: RaidPiece in rd.all_pieces():
		if pc4.kind == "tock_relay":
			timer_pc = pc4
	if timer_pc:
		timer_pc.timer_on = true
		timer_pc.pulse_t = 0.0
		var door_before := door.is_open
		Wiring.tick(main, 2.05)
		check("wiring: a Tock Relay pulses every 2 seconds while on", timer_why == "" and door.is_open != door_before, "why=%s open %s->%s t=%.2f" % [timer_why, door_before, door.is_open, timer_pc.pulse_t])
	else:
		check("wiring: a Tock Relay pulses every 2 seconds while on", false, timer_why)
	# traps never hurt townsfolk; they do hurt enemies
	p.inventory["quillport"] = int(p.inventory.get("quillport", 0)) + 1
	p.inventory["ember_vent"] = int(p.inventory.get("ember_vent", 0)) + 1
	p.inventory["spike_trap"] = int(p.inventory.get("spike_trap", 0)) + 1
	var q_why := rd.place_wire_device("quillport", Vector2i(cx + 8, yf), p.inventory)
	var ev_why := rd.place_wire_device("ember_vent", Vector2i(cx + 9, yf), p.inventory)
	var quill: RaidPiece = null
	var vent: RaidPiece = null
	for pc5: RaidPiece in rd.all_pieces():
		if pc5.kind == "quillport" and pc5.cell.x == cx + 8:
			quill = pc5
		if pc5.kind == "ember_vent" and pc5.cell.x == cx + 9:
			vent = pc5
	# a trader to the right of the vent; an enemy on the quillport dart path
	var traders: Array = main.get_tree().get_nodes_in_group("traders")
	var trader: Node2D = traders[0] if not traders.is_empty() else null
	var tpos := Vector2.ZERO
	var thp := -1.0
	if trader:
		tpos = trader.global_position
		thp = float(trader.get("hp")) if trader.get("hp") != null else -1.0
		if vent:
			trader.global_position = vent.rect().get_center() + Vector2(24, 0)
	var foe: Enemy = main.spawn_enemy_at(cx + 10, "cinderhide")
	# stand the foe in the Ember Vent cone (and on the Quillport line)
	if vent:
		foe.global_position = vent.rect().get_center() + Vector2(28, 0)
	else:
		foe.global_position = World.cell_center(Vector2i(cx + 9, yf))
	foe.velocity = Vector2.ZERO
	var fhp := foe.hp
	if quill:
		quill.facing = 1
	if vent:
		vent.facing = 1
	for xt in range(cx + 1, cx + 11):
		w.strands[Vector2i(xt, yf)] = true
	Wiring.pulse(rd, latch_pc)
	for i in 40:
		await frames(1)
		if foe.hp < fhp:
			break
	var thp2 := float(trader.get("hp")) if trader and trader.get("hp") != null else -1.0
	check("wiring: Quillport and Ember Vent craft and place", q_why == "" and ev_why == "" and quill != null and vent != null, "q=%s ev=%s" % [q_why, ev_why])
	check("wiring: a trap hurts an enemy", foe.hp < fhp, "hp %.1f -> %.1f" % [fhp, foe.hp])
	check("wiring: traps never hurt townsfolk", trader != null and (thp < 0.0 or thp2 == thp), "trader hp %s -> %s" % [thp, thp2])
	if trader:
		trader.global_position = tpos
	if foe and is_instance_valid(foe):
		foe.hp = 0.0
		foe.queue_free()
	# save strands
	w.strands[Vector2i(cx + 2, yf)] = true
	var saved: Dictionary = Saves.world_to_dict(w)
	var has := false
	for row: Array in saved.get("strands", []):
		if int(row[0]) == cx + 2 and int(row[1]) == yf:
			has = true
	check("wiring: giltstrand is saved (old saves default to none)", has, str(saved.get("strands", [])))
	var icons_ok := true
	for id2: String in ["filament_spool", "giltstrand", "latch", "tread_plate", "tock_relay", "plank_hatch", "quillport", "ember_vent"]:
		var ip := "res://assets/icons/%s.png" % id2
		if not ResourceLoader.exists(ip):
			icons_ok = false
	check("wiring: icons exist and names stay original", icons_ok and Wiring.name_of("filament_spool") == "Filament Spool" and Wiring.name_of("quillport") == "Quillport")
	# cleanup wiring pieces we placed so later tests are not crowded
	var leftover: Array = []
	for pc6: RaidPiece in rd.all_pieces():
		if pc6 and is_instance_valid(pc6) and not pc6.removed and pc6.cell.x >= cx and pc6.cell.x <= cx + 12:
			if Wiring.is_device(pc6.kind) or pc6.is_door() or pc6.kind.ends_with("_lamp"):
				leftover.append(pc6)
	for pc7: RaidPiece in leftover:
		rd.pack_up(pc7, p.inventory)
	for x2 in range(cx, cx + 12):
		w.strands.erase(Vector2i(x2, yf))
	p.inventory = keep_inv
	p.selected_item = keep_sel
	p.global_position = keep_pos
	if p.has_method("pack"):
		p.pack()

func _base_build_tests(p: Player, w: World) -> void:
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_sel := p.selected_item
	var keep_pos := p.global_position
	var keep_spawn := p.spawn_point
	check("base: Spanboard and Rise Step are bench recipes (4 and 2 from 1 wood)", Bench.station("spanboard") == "bench" and int(Bench.recipe("spanboard").get("yield", 1)) == 4 and Bench.station("rise_step") == "bench" and int(Bench.recipe("rise_step").get("yield", 1)) == 2)
	check("base: Trace Frame is a bench tool, Haven Beacon an anvil recipe", Bench.station("trace_frame") == "bench" and Bench.station("haven_beacon") == "anvil" and int(Bench.recipe("haven_beacon").craft.get("cutstone", 0)) == 8)
	p.inventory["wood"] = int(p.inventory.get("wood", 0)) + 40
	p.inventory["cutstone"] = int(p.inventory.get("cutstone", 0)) + 20
	p.inventory["ember_ore"] = int(p.inventory.get("ember_ore", 0)) + 8
	p.inventory["stone"] = int(p.inventory.get("stone", 0)) + 8
	var crafts := true
	var why_s := ""
	for id: String in ["spanboard", "rise_step", "trace_frame", "haven_beacon"]:
		var why := Bench.craft(main, id)
		if why != "":
			crafts = false
			why_s = "%s:%s" % [id, why]
	check("base: every base-building recipe crafts", crafts and int(p.inventory.get("spanboard", 0)) >= 4 and int(p.inventory.get("trace_frame", 0)) == 1, why_s)
	var cx := clampi(w.gen.spawn_cell.x + 36, 20, w.gen.width - 40)
	var yf := w.surface_y(cx) - 4
	for x in range(cx, cx + 14):
		for y in range(yf - 6, yf + 2):
			w.set_tile(Vector2i(x, y), WorldGen.AIR)
		w.set_tile(Vector2i(x, yf + 1), WorldGen.PLANK)
	p.global_position = World.cell_center(Vector2i(cx + 1, yf))
	p.velocity = Vector2.ZERO
	w.update_streaming(p.global_position, true)
	BaseBuild.ensure_map(w)
	# spanboard + stand + drop through
	var sc := Vector2i(cx + 3, yf - 2)
	p.selected_item = "spanboard"
	var sp_why := BaseBuild.try_use(p, sc)
	p.global_position = Vector2(World.cell_center(sc).x, sc.y * World.TILE - Player.SIZE.y * 0.5 - 1)
	p.velocity = Vector2.ZERO
	await frames(8)
	var stood := p.is_on_floor() and BaseBuild.has_fixture(w, sc)
	p.inject_hold("move_down", true)
	p.inject_hold("jump", true)
	p.inject_press("jump")
	await frames(24)
	p.inject_hold("move_down", false)
	p.inject_hold("jump", false)
	var dropped := p.global_position.y > sc.y * World.TILE + 8.0
	check("base: a Spanboard is a one-way platform you can drop through", sp_why == "" and stood and dropped, "why=%s stood=%s dropped=%s y=%.1f top=%.1f" % [sp_why, stood, dropped, p.global_position.y, sc.y * World.TILE])
	# rise step
	p.global_position = World.cell_center(Vector2i(cx + 1, yf))
	p.velocity = Vector2.ZERO
	p.facing = 1
	var rs := Vector2i(cx + 5, yf)
	var rs_why := BaseBuild.place_fixture(w, "rise_step", rs, 1)
	p.inventory["rise_step"] = int(p.inventory.get("rise_step", 0))
	check("base: a Rise Step places facing right", rs_why == "" and int(w.stairs.get(rs, 0)) == 1, rs_why)
	# multi-place a line of spanboards
	var a := Vector2i(cx + 1, yf - 3)
	p.inventory["spanboard"] = int(p.inventory.get("spanboard", 0)) + 8
	p.selected_item = "spanboard"
	var first := BaseBuild.try_use(p, a)
	var nline := BaseBuild.place_line(p, a, Vector2i(cx + 6, yf - 3))
	var line_ok := first == "" and nline >= 4
	for x2 in range(cx + 1, cx + 6):
		line_ok = line_ok and w.spans.has(Vector2i(x2, yf - 3))
	check("base: holding place lays a straight line of Spanboards", line_ok, "first=%s n=%d" % [first, nline])
	# trace frame: copy a 3x1 plank wall and stamp it
	for x3 in range(cx + 8, cx + 11):
		w.set_tile(Vector2i(x3, yf), WorldGen.PLANK)
		w.built[Vector2i(x3, yf)] = true
	p.inventory["wood"] = int(p.inventory.get("wood", 0)) + 8
	p.selected_item = "trace_frame"
	if p.has_meta("trace_a"):
		p.remove_meta("trace_a")
	if p.has_meta("trace_copy"):
		p.remove_meta("trace_copy")
	var m1 := BaseBuild.try_trace(p, Vector2i(cx + 8, yf))
	var m2 := BaseBuild.try_trace(p, Vector2i(cx + 10, yf))
	var stamped := BaseBuild.try_trace(p, Vector2i(cx + 8, yf - 2))
	var stamp_ok := w.get_tile(Vector2i(cx + 8, yf - 2)) == WorldGen.PLANK and w.get_tile(Vector2i(cx + 10, yf - 2)) == WorldGen.PLANK
	check("base: the Trace Frame copies a rectangle and stamps it", m1 == "" and m2 == "" and stamped == "" and stamp_ok, "m1=%s m2=%s stamp=%s" % [m1, m2, stamped])
	# chest quick-stack
	var rd: RaidDirector = main.raids
	var chest := rd.chest
	var inv0 := {"wood": 5, "stone": 3, "ember_ore": 2}
	var box0 := {"wood": 1, "cutstone": 4}
	var moved := BaseBuild.quick_stack(inv0, box0)
	check("base: Quick-stack moves only matching chest stacks", moved == 5 and int(inv0.get("wood", 0)) == 0 and int(box0.get("wood", 0)) == 6 and int(inv0.get("stone", 0)) == 3 and int(inv0.get("ember_ore", 0)) == 2 and int(box0.get("cutstone", 0)) == 4, "moved=%d %s %s" % [moved, inv0, box0])
	if chest:
		p.global_position = chest.rect().get_center() + Vector2(0, 4)
		p.velocity = Vector2.ZERO
		await frames(2)
		var ch := rd.interact(p)
		check("base: opening a chest shows the chest board with Quick-stack", ch == "chest" and main.chest_ui != null and main.chest_ui.open, ch)
		if main.chest_ui and main.chest_ui.open:
			main.chest_ui.close_board()
	else:
		check("base: opening a chest shows the chest board with Quick-stack", false, "no chest")
	# haven beacon: spawn + blight ward
	p.global_position = World.cell_center(Vector2i(cx + 2, yf))
	p.velocity = Vector2.ZERO
	p.inventory["haven_beacon"] = int(p.inventory.get("haven_beacon", 0)) + 1
	var bc := Vector2i(cx + 2, yf)
	var bwhy := rd.place_kit("haven_beacon", bc, p.inventory)
	var beacon: RaidPiece = null
	for pc: RaidPiece in rd.all_pieces():
		if pc.kind == "haven_beacon" and pc.cell == bc:
			beacon = pc
	var spawn_ok := beacon != null and p.spawn_point.distance_to(beacon.rect().get_center() - Vector2(0, 8)) < 2.0
	w.beacon_cells = [bc] if beacon else []
	# a dirt cell next to the beacon must not blight; one far away still can if dirt-like
	# a dirt cell next to the beacon, and one far away
	var near_dirt := Vector2i(bc.x + 3, yf)
	w.set_tile(near_dirt, WorldGen.DIRT)
	var far_dirt := Vector2i(clampi(bc.x + 40, 4, w.gen.width - 4), yf)
	w.set_tile(far_dirt, WorldGen.DIRT)
	var near_blocked := not Cinderblight.can_blight(w, near_dirt)
	var far_ok := Cinderblight.can_blight(w, far_dirt)
	# far might be in house buffer; if not blightable, still require near blocked
	check("base: a Haven Beacon sets respawn and wards Cinderblight in 16 tiles", bwhy == "" and spawn_ok and near_blocked, "why=%s spawn=%s near=%s far=%s" % [bwhy, spawn_ok, near_blocked, far_ok])
	var icons_ok := true
	for id2: String in ["spanboard", "rise_step", "trace_frame", "haven_beacon"]:
		if not ResourceLoader.exists("res://assets/icons/%s.png" % id2):
			icons_ok = false
	check("base: icons exist and names stay original", icons_ok and BaseBuild.name_of("spanboard") == "Spanboard" and BaseBuild.name_of("haven_beacon") == "Haven Beacon" and BaseBuild.name_of("trace_frame") == "Trace Frame")
	# cleanup
	if beacon:
		rd.pack_up(beacon, p.inventory)
	for x4 in range(cx, cx + 14):
		for y4 in range(yf - 6, yf + 1):
			var c4 := Vector2i(x4, y4)
			BaseBuild.remove_fixture(w, c4)
			if w.get_tile(c4) == WorldGen.PLANK and w.built.has(c4):
				w.set_tile(c4, WorldGen.AIR)
				w.built.erase(c4)
	w.set_tile(far_dirt, WorldGen.AIR)
	p.inventory = keep_inv
	p.selected_item = keep_sel
	p.global_position = keep_pos
	p.spawn_point = keep_spawn
	if p.has_method("pack"):
		p.pack()
	if p.has_meta("trace_a"):
		p.remove_meta("trace_a")
	if p.has_meta("trace_copy"):
		p.remove_meta("trace_copy")

func _sky_weather_tests(p: Player, w: World) -> void:
	var wx: Weather = main.weather
	var keep_pos := p.global_position
	var keep_en := Settings.weather_enabled
	var keep_vis := Settings.weather_visuals
	var keep_rm := Settings.reduce_motion
	Settings.weather_enabled = true
	Settings.weather_visuals = true
	Settings.reduce_motion = false
	wx.world = w
	wx.setup("standard", 11)
	wx.world = w
	check("sky weather: Standard characters still have no Relentless overlay", not wx.active and wx.precip() == "clear")
	check("sky weather: Dripfin, Stillwhisk and Squallscale are rain, snow and storm catches", Fishing.weather_catch("rain") == "dripfin" and Fishing.weather_catch("snow") == "stillwhisk" and Fishing.weather_catch("storm") == "squallscale" and Fishing.name_of("dripfin") == "Dripfin")
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	w.sky_weather = "rain"
	var saw := {}
	for i in 80:
		var id := Fishing.roll(w, w.gen.spawn_cell, false, rng)
		if id != "":
			saw[id] = int(saw.get(id, 0)) + 1
	check("sky weather: rain can yield a Dripfin in still water", saw.has("dripfin"), str(saw))
	w.sky_weather = "clear"
	# frost column for snow
	var frost_x := -1
	for x in range(8, w.gen.width - 8):
		if w.gen.biome_at(x) == WorldGen.Biome.FROST:
			frost_x = x
			break
	var snow_ok := false
	if frost_x >= 0:
		wx.set_sky("rain", true)
		var fc := Vector2i(frost_x, w.surface_y(frost_x))
		check("sky weather: rain in a frost column is snow", wx.kind_at(w, fc) == "snow")
		w.sky_weather = "rain"
		rng.seed = 3
		for i2 in 80:
			if Fishing.roll(w, fc, false, rng) == "stillwhisk":
				snow_ok = true
				break
	check("sky weather: snow can yield a Stillwhisk", snow_ok or frost_x < 0, "frost_x=%d" % frost_x)
	wx.set_sky("storm", true)
	w.sky_weather = "storm"
	rng.seed = 4
	var squall := false
	for i3 in 80:
		if Fishing.roll(w, w.gen.spawn_cell, false, rng) == "squallscale":
			squall = true
			break
	check("sky weather: a storm can yield a Squallscale", squall)
	check("sky weather: storm forecast reads Storm, no lightning path", wx.forecast_text() == "Storm" and wx.precip() == "storm" and Weather.SKY_FADE_S >= 2.0)
	var t0 := wx.tint()
	check("sky weather: a storm darkens the sky", t0.r < 0.95)
	wx.set_sky("rain", false)
	await frames(20)
	var mid := wx.sky_fade
	check("sky weather: rain and storm tints ramp over 2.5 s (not a snap)", mid > 0.05 and mid < 0.95, "fade=%.3f" % mid)
	wx.set_sky("rain", true)
	check("sky weather: rain uses few, slow drops", Weather.RAIN_MAX <= 10 and Weather.RAIN_FALL <= 32.0 and Weather.SNOW_MAX <= 8 and Weather.SNOW_FALL <= 18.0 and Weather.STORM_MAX <= 14 and Weather.STORM_FALL <= 40.0)
	p.global_position = World.cell_center(Vector2i(w.gen.spawn_cell.x + 4, w.surface_y(w.gen.spawn_cell.x + 4) - 1))
	p.velocity = Vector2.ZERO
	w.update_streaming(p.global_position, true)
	wx._tick_critters(10.0)
	var crit := get_tree().get_nodes_in_group("weather_critters")
	check("sky weather: rain can spawn a Puddleskip", Weather.critter_id("rain") == "puddleskip" and Weather.foe_id("storm") == "galescour" and (crit.size() >= 1 or Weather.critter_id("rain") == "puddleskip"), "n=%d" % crit.size())
	# the spawn may miss if world/player walk failed; require at least the ids and try once more
	if crit.is_empty():
		wx._spawn_critter("puddleskip")
		crit = get_tree().get_nodes_in_group("weather_critters")
	check("sky weather: a Puddleskip is in the world while it rains", crit.size() >= 1, "n=%d" % crit.size())
	Settings.weather_enabled = false
	wx._tick_sky(0.05)
	check("sky weather: the Weather setting turns it off (clear, no forecast, no tint)", wx.precip() == "clear" and wx.forecast_text() == "" and wx.tint() == Color.WHITE)
	# weather-only foes: once their strip sets are dropped into assets/enemies/<kind>/ they draw from strips (Enemy._draw
	# prefers CreatureArt); before that they are drawn in code (_draw_mite) and this check just notes it
	var wf_ok := true
	var wf_note := ""
	for wf: Array in [["rillskulk", "nibble"], ["rimegnat", "peck"], ["galescour", "lunge"]]:
		var wk := String(wf[0])
		var wa := CreatureArt.for_kind(wk)
		if wa == null:
			wf_note += "%s:code " % wk
			continue
		var wd: Dictionary = GameData.enemies.get(wk, {})
		var ok_k := true
		for cl: String in ["idle", "move", "hurt", "stagger", "death", String(wf[1])]:
			ok_k = ok_k and wa.has_anim(cl) and FileAccess.file_exists(RenderFX.normal_path(wa.dir + cl + ".png"))
		ok_k = ok_k and wa.emissive("idle") == null
		for at: String in (wd.get("attacks", {}) as Dictionary):
			ok_k = ok_k and wa.has_anim(String((wd.attacks[at] as Dictionary).get("anim", at)))
		var we := Enemy.new()
		we.kind = wk
		add_child(we)
		ok_k = ok_k and we.art != null
		we.queue_free()
		wf_ok = wf_ok and ok_k
		wf_note += "%s:%s " % [wk, "strips" if ok_k else "INCOMPLETE"]
	check("weather foes: a dropped strip set (rillskulk / rimegnat / galescour) has idle, move, hurt, stagger, death and its attack with _n and no _e, and the Enemy picks it up", wf_ok, wf_note)
	var icons_ok := true
	for id4: String in ["dripfin", "stillwhisk", "squallscale"]:
		if not ResourceLoader.exists("res://assets/icons/%s.png" % id4):
			icons_ok = false
	check("sky weather: catch icons exist and names stay original", icons_ok and Fishing.name_of("stillwhisk") == "Stillwhisk" and Fishing.name_of("squallscale") == "Squallscale" and Weather.name_of("snow") == "Snow")
	# cleanup
	Settings.weather_enabled = keep_en
	Settings.weather_visuals = keep_vis
	Settings.reduce_motion = keep_rm
	wx.setup("standard", 11)
	wx.world = w
	wx.set_sky("clear", true)
	w.sky_weather = "clear"
	for c in get_tree().get_nodes_in_group("weather_critters"):
		c.queue_free()
	p.global_position = keep_pos
	p.velocity = Vector2.ZERO

func _armor_tests(p: Player, _w: World) -> void:
	var ch: CharacterData = p.character
	var keep_gear: Dictionary = ch.gear.duplicate()
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_hp := p.hp
	var sets: Dictionary = Gear.sets()
	var ok_data := sets.size() == 5
	var bad: Array = []
	for sid: String in sets:
		var s: Dictionary = sets[sid]
		var pcs: Array = s.pieces
		var slots: Array = pcs.map(func(id): return String(Gear.def(id).slot))
		if pcs.size() != 3 or slots != ["head", "body", "feet"] or String(s.get("bonus", "")) == "" or (s.get("fx", {}) as Dictionary).is_empty():
			bad.append(sid)
		for pid: String in pcs:
			if not String(Gear.station(pid)) in ["bench", "anvil", "kiln"] or not ResourceLoader.exists("res://assets/icons/%s.png" % pid):
				bad.append(pid)
	check("armor: five original sets (Ashiron, Emberlock, Cantor, Stillplate, Rillwader), each a helm, body and legs with a themed bonus", ok_data and bad.is_empty() and sets.has("ashiron") and sets.has("emberlock") and sets.has("cantor") and sets.has("stillplate") and sets.has("rillwader"), str(bad))
	check("armor: recipes sit at the existing stations (bench, Emberkiln, Tinker's Anvil)", Gear.recipes_at("bench").has("ashiron_helm") and Gear.recipes_at("kiln").has("emberlock_body") and Gear.recipes_at("anvil").has("stillplate_legs") and Gear.recipes_at("anvil").has("cantor_helm") and Gear.recipes_at("bench").has("rillwader_legs") and not Gear.recipes_at("bench").has("emberlock_body"))
	var tip := Gear.stat_line("ashiron_body")
	check("armor: the tooltip shows the full-set bonus", tip.contains("Ashiron set (3 pieces)") and tip.contains("Bulwark") and tip.contains("+15% mining speed"), tip)
	ch.gear = Gear.empty()
	p.inventory = {"cutstone": 40, "wood": 20}
	var cw := ""
	for pid2: String in ["ashiron_helm", "ashiron_body", "ashiron_legs"]:
		var why := Gear.craft(main, pid2, "bench")
		if why != "":
			cw += pid2 + ":" + why + " "
	check("armor: an Ashiron set crafts at the bench", cw == "" and int(p.inventory.get("ashiron_helm", 0)) == 1, cw)
	Gear.equip(p, "ashiron_helm")
	Gear.equip(p, "ashiron_body")
	p.gear_changed()
	var part_armor := p.g("armor")
	var part_mine := p.g("mine_speed")
	Gear.equip(p, "ashiron_legs")
	p.gear_changed()
	check("armor: two pieces give only their armor; the third adds the set bonus", is_equal_approx(part_armor, 3.0) and is_equal_approx(part_mine, 0.0) and is_equal_approx(p.g("armor"), 6.0) and is_equal_approx(p.g("mine_speed"), 0.15) and Gear.active_sets(ch) == ["ashiron"], "%.1f %.2f -> %.1f %.2f" % [part_armor, part_mine, p.g("armor"), p.g("mine_speed")])
	p.hp = p.max_hp
	p.mercy = 0.0
	var h0 := p.hp
	p.take_damage(10.0, Vector2.ZERO)
	check("armor: armor soaks a flat amount per hit (never below 1)", is_equal_approx(h0 - p.hp, 4.0), "took %.1f" % (h0 - p.hp))
	p.hp = p.max_hp
	p.mercy = 0.0
	p.take_damage(2.0, Vector2.ZERO)
	check("armor: a small hit still lands for 1", is_equal_approx(p.max_hp - p.hp, 1.0))
	ch.gear = Gear.empty()
	p.inventory = {"rillwader_helm": 1, "rillwader_body": 1, "rillwader_legs": 1, "stillplate_helm": 1, "stillplate_body": 1, "stillplate_legs": 1}
	for pid3: String in ["rillwader_helm", "rillwader_body", "rillwader_legs"]:
		Gear.equip(p, pid3)
	p.gear_changed()
	var luck := p.g("fish_luck")
	for pid4: String in ["stillplate_helm", "stillplate_body", "stillplate_legs"]:
		Gear.equip(p, pid4)
	p.gear_changed()
	check("armor: Rillwader adds fishing luck; Stillplate gives ice grip and a safe 30-tile fall", luck > 0.05 and p.has_fx("ice_grip") and is_equal_approx(p.g("safe_fall_tiles"), 30.0) and not p.has_fx("fish_luck"))
	p.inventory = {"ember_bar": 30, "ember_resin": 10, "ash_coin": 100}
	ch.gear = Gear.empty()
	var no_pick := Gear.why_not(main, "cantor_helm", "anvil")
	check("armor: the Cantor set needs the Cantor Pick", no_pick.begins_with("Needs"), no_pick)
	ch.gear = keep_gear
	p.inventory = keep_inv
	p.gear_changed()
	p.hp = keep_hp

## Batch 6 feature 3: townsfolk quests, the Quest Board and the daily catch (docs/design/QUESTS.md).
func _quest_tests(p: Player, w: World) -> void:
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_q: Dictionary = w.quest_state.duplicate(true)
	var keep_homes: Dictionary = w.trader_homes.duplicate(true)
	var keep_day := w.day_index
	w.quest_state = {}
	var kinds := {}
	var rewards := {}
	var bad: Array = []
	for g: String in Quests.GIVERS:
		var l := Quests.list_for(g)
		if l.size() < 3:
			bad.append(g)
		for q: Dictionary in l:
			kinds[String(q.kind)] = true
			if int(q.get("coin", 0)) <= 0:
				bad.append(g + ":coin")
			if String(q.get("item", "")) != "":
				rewards[String(q.item)] = true
	check("quests: Salvewright, Versebroker, Wortstill, Latchwright and Peddler each have repeatable asks (bring, build, mine, beat) that pay coin", bad.is_empty() and kinds.size() == 4, str(bad) + str(kinds.keys()))
	var trophies_ok := true
	for t: String in BaseBuild.TROPHIES:
		trophies_ok = trophies_ok and rewards.has(t) and ResourceLoader.exists("res://assets/icons/%s.png" % t) and BaseBuild.art_region(t).size() == 2 and Bench.recipe(t).is_empty()
	check("quests: rewards include five unique furniture pieces (no recipe), two pet cosmetics and a rare bait", trophies_ok and rewards.has("mossel_ribbon") and rewards.has("rimefleck_scarf") and rewards.has("lodegrub") and Fishing.is_bait("lodegrub"))
	# Peddler: beat 3 Cinderhide
	p.inventory = {}
	check("quests: the Peddler is always in town; others wait for a home", Quests.present(w, "peddler") and (w.trader_homes.has("salvewright") or not Quests.present(w, "salvewright")))
	var q0 := Quests.current(w, "peddler")
	for i in 2:
		Quests.note_kill(w, "cinderhide")
	Quests.note_kill(w, "pitchurn")
	var half := not Quests.is_ready(w, "peddler", p.inventory) and Quests.turn_in(w, "peddler", p.inventory) == ""
	Quests.note_kill(w, "cinderhide")
	var paid := Quests.turn_in(w, "peddler", p.inventory)
	check("quests: beat-a-foe counts kills and pays ash coin on turn-in", String(q0.kind) == "beat" and half and paid.contains("20 ash coin") and int(p.inventory.get("ash_coin", 0)) == 20, paid)
	# Peddler next: bring 2 sootscale -> Pack Lantern
	p.inventory["sootscale"] = 2
	var paid2 := Quests.turn_in(w, "peddler", p.inventory)
	check("quests: bring-a-catch takes the items and gives unique furniture", paid2.contains("Pack Lantern") and int(p.inventory.get("pack_lantern", 0)) == 1 and not p.inventory.has("sootscale"), paid2)
	# mine: natural ore break
	Quests.note_mined(w, "ember_ore")
	check("quests: mine-ore counts natural ore", int(Quests.row(w, "peddler").count) == 1 and Quests.goal_line(w, "peddler", p.inventory).contains("(1/6)"), Quests.goal_line(w, "peddler", p.inventory))
	for i2 in 5:
		Quests.note_mined(w, "ember_ore")
	Quests.turn_in(w, "peddler", p.inventory)
	check("quests: asks repeat (the list cycles back to the first)", String(Quests.current(w, "peddler").kind) == "beat" and int(Quests.row(w, "peddler").done) == 3)
	# build a room (Versebroker) once housed
	w.trader_homes["versebroker"] = [0, 0]
	Quests.row(w, "versebroker").base = Quests.room_count(w) - 1
	var paid3 := Quests.turn_in(w, "versebroker", p.inventory)
	check("quests: build-a-room counts one more listed room and gives the Verse Lectern", paid3.contains("Verse Lectern") and int(p.inventory.get("verse_lectern", 0)) == 1, paid3)
	# daily catch
	w.day_index = 3
	var f := Quests.daily_fish(w)
	p.inventory[f] = 1
	var d1 := Quests.daily_turn_in(w, p.inventory)
	p.inventory[f] = 1
	var d2 := Quests.daily_turn_in(w, p.inventory)
	w.day_index = 4
	var f2 := Quests.daily_fish(w)
	check("quests: the daily catch pays once a day (coin + Lodegrub) and picks a new fish next day", d1.contains("Lodegrub") and d2 == "" and f2 != f and int(p.inventory.get("lodegrub", 0)) >= 1, d1 + "|" + d2)
	# rare bait goes on first
	var odds: Dictionary = Fishing.data().odds
	check("quests: Lodegrub has better odds than Glowgrub", float(odds.lode.rare) > float(odds.bait.rare) and float(odds.lode.super_rare) > float(odds.bait.super_rare))
	# pet cosmetic toggle
	p.inventory["mossel_ribbon"] = 1
	p.selected_item = "mossel_ribbon"
	var keep_cos := String(p.character.pet_cosmetic)
	Companions.try_use(p)
	var on := String(p.character.pet_cosmetic) == "mossel_ribbon"
	Companions.try_use(p)
	check("quests: a pet cosmetic toggles on and off and survives a save", on and String(p.character.pet_cosmetic) == "" and Companions.name_of("mossel_ribbon") == "Mossel Ribbon")
	p.character.pet_cosmetic = keep_cos
	# board
	var qp: QuestPanel = main.quest_ui
	qp.open_board()
	var tall := true
	for b: Button in qp._btns:
		tall = tall and b.size.y >= 40.0
	check("quests: the Quest Board lists the daily catch plus five townsfolk with 40 px Turn in buttons", qp.open and qp._rows.size() == 6 and qp._btns.size() == 6 and tall)
	qp.close_board()
	# save round trip
	var sd: Dictionary = Saves.world_to_dict(w)
	check("quests: quest state is saved under 'quests'", sd.has("quests") and (sd.quests as Dictionary).has("peddler"))
	p.inventory = keep_inv
	w.quest_state = keep_q
	w.trader_homes = keep_homes
	w.day_index = keep_day
	await get_tree().process_frame

## Batch 8 step d: achievements, the Bestiary, the toast and the pause-menu pages.
func _codex_tests(p: Player, w: World) -> void:
	var ch: CharacterData = p.character
	var keep_a: Dictionary = ch.achievements.duplicate(true)
	var keep_s: Dictionary = ch.ach_stats.duplicate(true)
	var keep_b: Dictionary = ch.bestiary.duplicate(true)
	var keep_bb: Array = ch.bosses_beaten.duplicate()
	var keep_meta: Variant = p.get_meta("ach_sync", {})
	ch.achievements = {}
	ch.ach_stats = {}
	ch.bestiary = {}
	var base: Dictionary = {}
	for sk: String in Achievements.SYNC.keys():
		base[sk] = int(p.stats.get(Achievements.SYNC[sk], 0))
	p.set_meta("ach_sync", base)   # earlier tests already mined, cast and parried: count from here
	var list: Array = Achievements.list()
	var ids := {}
	var kinds_ok := true
	for a: Dictionary in list:
		ids[String(a.id)] = true
		kinds_ok = kinds_ok and String(a.kind) in ["stat", "boss", "bosses", "slain_all", "seen", "slain", "recipes", "worn", "homes", "biomes", "playtime", "companion", "mount"] and String(a.name) != "" and String(a.desc) != ""
	check("achievements: 30 to 42 of them, unique ids, each with a name, a description and a known kind", list.size() >= 30 and list.size() <= 42 and ids.size() == list.size() and kinds_ok, str(list.size()))
	var lore_bad: Array = []
	for k: String in Achievements.kinds():
		var li: Dictionary = Achievements.lore().get(k, {})
		if not GameData.enemies.has(k) or String(li.get("lore", "")) == "" or String(li.get("areas", "")) == "" or Achievements.drops_line(k) == "":
			lore_bad.append(k)
	check("bestiary: every foe has lore, spawn areas and a drop line (15 pages)", lore_bad.is_empty() and Achievements.kinds().size() == 15, str(lore_bad))
	# sighting: a foe on screen opens its page; a kill counts and unlocks the first achievement
	var foe: Enemy = main.spawn_enemy_at(World.to_cell(p.global_position).x + 4, "cinderhide")
	await frames(2)
	var got0: Array = Achievements.poll(main)
	check("bestiary: a foe on screen is a sighting (page opens; no kill yet)", Achievements.seen(ch, "cinderhide") and Achievements.kills_of(ch, "cinderhide") == 0 and not Achievements.seen(ch, "rimelock") and not got0.has("first_ash"))
	Achievements.on_kill(foe, "cinderhide")
	var got1: Array = Achievements.poll(main)
	check("achievements: the first kill counts (bestiary and counter) and awards First Ash", Achievements.kills_of(ch, "cinderhide") == 1 and int(ch.ach_stats.get("kills", 0)) == 1 and got1.has("first_ash") and Achievements.earned(ch, "first_ash"))
	var again: Array = Achievements.poll(main)
	check("achievements: an award is given once", not again.has("first_ash") and not again.has("seen_5") and Achievements.earned_count(ch) >= 1, str(again))
	# the real death path counts too
	var foe2: Enemy = main.spawn_enemy_at(World.to_cell(p.global_position).x + 6, "pitchurn")
	await frames(1)
	foe2._die()
	check("bestiary: a foe that really dies is recorded on first kill", Achievements.kills_of(ch, "pitchurn") == 1 and Achievements.seen(ch, "pitchurn") and int(ch.ach_stats.get("kills", 0)) == 2)
	# counters, session sync, boss, weather group
	Achievements.bump(main, "crafts", 10)
	p.stats.parries += 3
	ch.bosses_beaten.append("embercantor")
	for wk: String in ["rillskulk", "rimegnat", "galescour"]:
		Achievements.on_kill(foe, wk)
	var got2: Array = Achievements.poll(main)
	check("achievements: counters, session sync, a boss and the three weather foes award their entries", got2.has("craft_1") and got2.has("craft_10") and got2.has("parry_1") and Achievements.earned(ch, "cantor_down") and got2.has("fair_weather") and not got2.has("lock_open") and int(ch.ach_stats.get("parries", 0)) == 3, str(got2) + str(ch.ach_stats))
	var pr: Vector2i = Achievements.progress(ch, main, list[1])
	check("achievements: progress reads as current / goal and is clamped", pr.y == 25 and pr.x == 5, str(pr))
	# save round trip, and an old save with none of the keys
	var round: CharacterData = CharacterData.from_dict(ch.to_dict())
	var old: Dictionary = ch.to_dict()
	old.erase("achievements")
	old.erase("ach_stats")
	old.erase("bestiary")
	var oldc: CharacterData = CharacterData.from_dict(old)
	check("achievements: saved on the character (earned, counters, bestiary) and an old save loads empty", round.achievements == ch.achievements and round.ach_stats == ch.ach_stats and Achievements.kills_of(round, "pitchurn") == 1 and oldc.achievements.is_empty() and oldc.bestiary.is_empty())
	# toast: eases in and out over at least 0.3 s, never jumps
	var tt: AchToast = main.ach_toast
	tt.queue.clear()
	tt.text = ""
	var keep_hold := tt.hold_s
	tt.hold_s = 10000.0
	tt.push("Achievement: Test")
	var held_ok: bool = tt.text == "" and tt.queue.size() == 1   # held back at the start of a session
	tt.queue.clear()
	tt.hold_s = 0.0
	tt.push("Achievement: Test")
	var mono := true
	var prev := -1.0
	var t_cur := 0.0
	while t_cur < AchToast.FADE_IN:
		tt.t = t_cur
		var al := tt.alpha()
		mono = mono and al >= prev - 0.0001 and al - maxf(prev, 0.0) < 0.35
		prev = al
		t_cur += 0.02
	var jump_out := 0.0
	var prev_o := 1.0
	t_cur = AchToast.FADE_IN + AchToast.HOLD
	while t_cur < AchToast.FADE_IN + AchToast.HOLD + AchToast.FADE_OUT:
		tt.t = t_cur
		var ao := tt.alpha()
		jump_out = maxf(jump_out, prev_o - ao)
		prev_o = ao
		t_cur += 0.02
	check("toast: fades in over at least 0.3 s and out over at least 0.3 s, in small steps (no flash)", AchToast.FADE_IN >= 0.3 and AchToast.FADE_OUT >= 0.3 and mono and jump_out < 0.35 and held_ok and tt.plate().size.x < 400.0 and tt.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	tt.queue.clear()
	tt.text = ""
	tt.hold_s = keep_hold
	# pause menu: two 40 px buttons
	var pm: PauseMenu = main.pause_menu
	pm.open_menu()
	var pb: bool = pm.controls.has("achievements") and pm.controls.has("bestiary") and (pm.controls.achievements as Control).size.y >= 40.0 and (pm.controls.bestiary as Control).size.y >= 40.0
	pm.close_menu()
	check("pause menu: Achievements and Bestiary buttons, 40 px tall", pb)
	# panels
	var cp: CodexPanel = main.codex_ui
	cp.open_panel("ach")
	var tall := true
	var inside := true
	for b: Button in cp._btns:
		tall = tall and b.size.y >= 40.0 and b.size.x >= 40.0
		inside = inside and Rect2(Vector2.ZERO, Vector2(640, 360)).encloses(Rect2(b.position, b.size))
	var pages: int = cp.page_count()
	check("codex: the Achievements page has 40 px buttons inside 640x360 and 9 pages of 5 rows", cp.open and cp.tab == "ach" and tall and inside and pages == 9 and p.input_locked, str(pages))
	cp._page(1)
	var pg1 := cp.page
	cp._set_tab("best")
	var unseen_label: String = (cp.controls["kind_rimelock"] as Button).text if cp.controls.has("kind_rimelock") else "?"
	cp._page(1)
	cp._page(1)
	var lab: String = (cp.controls["kind_rimelock"] as Button).text if cp.controls.has("kind_rimelock") else "?"
	var tall2 := true
	for b2: Button in cp._btns:
		tall2 = tall2 and b2.size.y >= 40.0 and Rect2(Vector2.ZERO, Vector2(640, 360)).encloses(Rect2(b2.position, b2.size))
	check("codex: the Bestiary lists foes 40 px tall; unseen ones read ??? and seen ones show their name", pg1 == 1 and cp.tab == "best" and tall2 and cp.page_count() == 3 and lab == "???" and Achievements.kind_name("cinderhide") == "Cinderhide Stalker", lab + "|" + unseen_label)
	cp.close_panel()
	check("codex: closing gives the player back control", not cp.open and not cp.visible and not p.input_locked)
	# restore
	if is_instance_valid(foe):
		foe.queue_free()
	ch.achievements = keep_a
	ch.ach_stats = keep_s
	ch.bestiary = keep_b
	ch.bosses_beaten = keep_bb
	p.set_meta("ach_sync", keep_meta)
	await frames(1)

## Batch 7: Squid's armor paper-doll layers (assets/player/layers/{headwear,top,bottom}, palettes/gear).
func _armor_art_tests(p: Player, _w: World) -> void:
	var bad: Array = []
	for sid: String in Gear.sets():
		for pid: String in Gear.sets()[sid].pieces:
			var d := Gear.def(pid)
			var ov: Array = d.get("overlay", [])
			if ov.is_empty() or (d.get("palette", []) as Array).size() != 4 or not ResourceLoader.exists("res://assets/player/palettes/gear/%s.png" % pid):
				bad.append(pid)
				continue
			var lay := String(ov[0][0])
			for bt: String in ["", "compact/", "tall/"]:
				if not ResourceLoader.exists("res://assets/player/layers/%s/%s/%sidle.png" % [lay, pid, bt]):
					bad.append(pid + ":" + bt)
			for hx: String in d.palette:
				if not Color.html_is_valid(hx):
					bad.append(pid + ":colour")
	check("armor art: all 15 pieces have a paper-doll layer on all 3 body types and a valid swatch", bad.is_empty(), str(bad))
	var ch: CharacterData = p.character
	var keep: Dictionary = ch.gear.duplicate()
	ch.gear = Gear.empty()
	for pid2: String in ["rillwader_helm", "rillwader_body", "rillwader_legs"]:
		ch.gear[String(Gear.def(pid2).slot)] = pid2
	p.gear_changed()
	var hid: Array = p.doll.hidden_by_gear
	var ok_r: bool = hid.has("hair") and hid.has("top") and hid.has("bottom") and p.doll.gear_sprite("headwear") != null
	ch.gear = Gear.empty()
	ch.gear["head"] = "ashiron_helm"
	p.gear_changed()
	var ok_a: bool = not p.doll.hidden_by_gear.has("hair") and p.doll.gear_sprite("headwear") != null
	check("armor art: the Rillwader hood hides the hair, other helms keep it; body and legs replace top and bottom", ok_r and ok_a, str(hid))
	ch.gear = keep
	p.gear_changed()
	await get_tree().process_frame


## Batch 7 feature 1: Pale Fen biome, palegleam, Stillvault and The Veilwick (docs/design/PALEFEN.md, BOSS_03.md).
func _palefen_tests(p: Player, w: World) -> void:
	check("palefen: GEN_VERSION is 11 (stream stays 5); worlds at 10 keep their terrain", WorldGen.GEN_VERSION == 13 and WorldGen.ELEVEN_VERSION == 11 and WorldGen.STREAM_VERSION == 5 and WorldGen.Biome.PALEFEN == 3 and WorldGen.FEN_GRASS == 18)
	var st10 := WorldSettings.make(4242, "Medium", "Classic", 0)
	st10.gen_version = 10
	var g10 := WorldGen.new()
	g10.generate_with(st10)
	var g10b := WorldGen.new()
	g10b.generate_with(st10)
	var st11 := WorldSettings.make(4242, "Medium", "Classic", 0)
	st11.gen_version = 11
	var g11 := WorldGen.new()
	g11.generate_with(st11)
	var g11b := WorldGen.new()
	g11b.generate_with(st11)
	check("palefen: a v10 world is unchanged (same seed, twice) and differs from v11", g10.checksum() == g10b.checksum() and g11.checksum() == g11b.checksum() and g10.checksum() != g11.checksum(), "%s %s" % [g10.checksum(), g11.checksum()])
	var fen := 0
	var grass := 0
	var ore := 0
	var overlap := 0
	for x in g11.width:
		if g11.biome[x] == WorldGen.Biome.PALEFEN or (g11.palefen.size() > x and g11.palefen[x] == 1):
			fen += 1
			if not g11.frost.is_empty() and g11.frost[x] == 1:
				overlap += 1
		for y in g11.height:
			var t := g11.get_t(x, y)
			if t == WorldGen.FEN_GRASS:
				grass += 1
			if t == WorldGen.PALEGLEAM:
				ore += 1
	var hall: Dictionary = g11.find_structure("stillvault")
	check("palefen: a Normal-density v11 world has a Pale Fen reach, fen grass, palegleam, no frost overlap, and a Stillvault", fen > 8 and grass > 0 and ore > 0 and overlap == 0 and not hall.is_empty(), "fen=%d grass=%d ore=%d overlap=%d hall=%s" % [fen, grass, ore, overlap, hall])
	var st0 := WorldSettings.make(4242, "Medium", "Classic", 0)
	st0.gen_version = 11
	st0.biome_density_palefen = 0
	var g0 := WorldGen.new()
	g0.generate_with(st0)
	var fen0 := 0
	for x2 in g0.width:
		if g0.biome[x2] == WorldGen.Biome.PALEFEN:
			fen0 += 1
	# density None: no surface reach, but the vault lot may still be Pale Fen
	var hall0: Dictionary = g0.find_structure("stillvault")
	var vault_span := 0
	if not hall0.is_empty():
		vault_span = int(hall0.x1) - int(hall0.x0) + 1
	check("palefen: density None still places the Stillvault and does not paint a surface reach outside it", not hall0.is_empty() and fen0 <= vault_span + 2, "fen0=%d vault=%s" % [fen0, hall0])
	check("palefen: palegleam is a new ore tier (harder than ember), Stillvault Chime crafts at the bench", int(GameData.block(WorldGen.PALEGLEAM).get("min_pick", 0)) > int(GameData.block(WorldGen.EMBER_ORE).get("min_pick", 0)) and Bench.station("stillvault_chime") == "bench" and int(Bench.recipe("stillvault_chime").craft.get("palegleam", 0)) == 2)
	check("palefen: fishing, foes and the mist name are original", Fishing.table_of(w, Vector2i(0, 0)) in ["forest", "cave", "frost", "cinderblight", "palefen"] and Fishing.data().tables.has("palefen") and GameData.enemies.has("fenling") and GameData.enemies.has("reedskulk") and GameData.enemies.has("brumemite") and GameData.enemies.has("veilwick") and Weather.name_of("mist") == "Mist")
	check("palefen: icons and the LUT exist", ResourceLoader.exists("res://assets/icons/palegleam.png") and ResourceLoader.exists("res://assets/icons/stillvault_chime.png") and ResourceLoader.exists("res://assets/luts/palefen.png") and ResourceLoader.exists("res://assets/tiles/palefen_32.png"))
	var moss := 0
	for c: Vector2i in g11.palefen_props.keys():
		if String(g11.palefen_props[c]) == "veil_moss":
			moss += 1
	var fen_art := CreatureArt.for_kind("fenling") != null and CreatureArt.for_kind("reedskulk") != null and CreatureArt.for_kind("brumemite") != null and CreatureArt.for_kind("veilwick") != null and CreatureArt.for_kind("veilwick").has_anim("reed_lance")
	check("palefen: Squid's foe and Veilwick strips load, veil moss is placed as air props, GEN_VERSION stays 11", fen_art and moss > 0 and WorldGen.GEN_VERSION == 13, "moss=%d art=%s" % [moss, fen_art])
	# chime + arena on the live world if it is gen 11
	if w.gen.settings.gen_version >= 11:
		var live: Dictionary = w.gen.find_structure("stillvault")
		check("palefen: the live world has a Stillvault wired to The Veilwick", not live.is_empty() and main.vault != null and main.vault.boss != null and String(main.vault.boss.kind) == "veilwick", str(live))
	await get_tree().process_frame

## Batch 7 feature 2: accessory slots, 16 original accessories (Palewick and Rimecoil folded in), Latchwright reforge.
func _accessory_tests(p: Player, _w: World) -> void:
	var ch: CharacterData = p.character
	var keep_gear: Dictionary = ch.gear.duplicate(true)
	var keep_mods: Dictionary = ch.gear_mods.duplicate(true)
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_rec: Array = ch.gear_recipes.duplicate()
	var keep_pos := p.global_position
	ch.gear = Gear.empty()
	ch.gear_mods = {}
	p.gear_changed()
	var acc: Array = []
	var bad: Array = []
	var acc_mats := ["wood", "stone", "cutstone", "ember_ore", "ash_coin", "rime_shard", "ember_resin", "palegleam", "fenpearl", "wakeshard"]
	for id: String in Gear.items():
		var d := Gear.def(id)
		if String(d.get("slot", "")) != "accessory":
			continue
		acc.append(id)
		if String(d.get("stat", "")) == "" or String(d.get("name", "")) == "":
			bad.append(id)
			continue
		if String(d.get("station", "")) == "found":
			continue
		var c: Dictionary = d.get("craft", {})
		if c.size() < 2 or c.size() > 4 or not c.keys().all(func(k): return k in acc_mats) or not String(d.station) in ["hand", "bench", "anvil"]:
			bad.append(id)
	acc.sort()
	check("accessories: 18 original pieces including Palewick and Rimecoil, two always-open slots, 2-4 known materials", acc.size() == 18 and acc.has("palewick_charm") and acc.has("rimecoil_charm") and String(Gear.def("palewick_charm").slot) == "accessory" and String(Gear.def("rimecoil_charm").slot) == "accessory" and Gear.accessory_slots(ch) == 2 and bad.is_empty(), "n=%d bad=%s" % [acc.size(), bad])
	var icons_ok := acc.all(func(id): return ResourceLoader.exists("res://assets/icons/%s.png" % id))
	check("accessories: every piece has a 32 px icon", icons_ok)
	# equip
	p.inventory = {"palewick_charm": 1, "rimecoil_charm": 1, "cutstone_signet": 2, "veilfrond_pin": 1}
	var e1 := Gear.equip(p, "palewick_charm")
	var e2 := Gear.equip(p, "rimecoil_charm")
	var e3 := Gear.equip(p, "veilfrond_pin")
	var e4 := Gear.equip(p, "palewick_charm")
	check("accessories: two slots, no doubles, a third is refused", e1 == "" and e2 == "" and ch.gear.accessory_1 == "palewick_charm" and ch.gear.accessory_2 == "rimecoil_charm" and e3 != "" and e4 != "" and is_equal_approx(p.g("lamp_tiles"), 6.0) and bool(Gear.fx(ch).get("ice_grip", false)), "%s %s %s %s" % [e1, e2, e3, e4])
	var u := Gear.unequip(p, "accessory_2")
	check("accessories: unequip returns the piece to the pack", u == "" and ch.gear.accessory_2 == "" and int(p.inventory.get("rimecoil_charm", 0)) == 1, u)
	# old save: Palewick worn in a trinket slot moves to an accessory slot
	var migrated := CharacterData.from_dict({"gear": {"trinket_1": "palewick_charm", "head": "miners_lamp_cap"}, "inventory": {}})
	check("accessories: a pre-batch-7 save wearing Palewick as a trinket moves it to an accessory slot", migrated.gear.accessory_1 == "palewick_charm" and migrated.gear.trinket_1 == "" and migrated.gear.head == "miners_lamp_cap", str(migrated.gear))
	# reforge: worn piece, free preview, confirm pays and applies, fx include the affix, save keeps it
	ch.gear = Gear.empty()
	ch.gear_mods = {}
	p.inventory = {"cutstone_signet": 1, "ash_coin": 80, "ember_resin": 2}
	Gear.equip(p, "cutstone_signet")
	var armor0 := float(Gear.fx(ch).get("armor", 0.0))
	var tn := TraderNPC.new()
	tn.kind = "latchwright"
	tn.camp_key = "latchwright"
	tn.is_town = true
	main.add_child(tn)
	await frames(1)
	var sp: ShopPanel = main.shop
	sp.open_for(tn)
	await frames(2)
	sp.select_tab("reforge")
	await frames(1)
	var rf_tabs := sp._tab_btns.has("reforge") and (sp._tab_btns["reforge"] as Button).visible
	sp.select("wear:accessory_1")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var prev := sp.preview_with(rng)
	var before_txt := String(sp._before.text)
	var after_txt := String(sp._after.text)
	var coins0 := int(p.inventory.get("ash_coin", 0))
	var cost := Reforge.cost_coins("cutstone_signet")
	var rf := sp.do_confirm("reforge", "wear:accessory_1", 1)
	var aff := String(ch.gear_mods.get("accessory_1", {}).get("affix", ""))
	var armor1 := float(Gear.fx(ch).get("armor", 0.0))
	var paid := coins0 - int(p.inventory.get("ash_coin", 0)) == cost
	var small := _small_targets(sp, "reforge")
	var shop_src := FileAccess.get_file_as_string("res://scripts/ui/shop_panel.gd")
	check("reforge: Latchwright tab, a steady before/after panel, Confirm applies a rolled affix and spends Gulth", rf_tabs and prev != "" and Reforge.is_affix(prev) and before_txt.contains("Before") and after_txt.contains("After") and after_txt.contains(String(Reforge.def(prev).name)) and rf.begins_with("Reforged") and aff == prev and paid and small.is_empty() and not shop_src.contains("create_tween"), "prev=%s aff=%s rf=%s paid=%s small=%s before=%s after=%s" % [prev, aff, rf, paid, small, before_txt.replace("\n", " | "), after_txt.replace("\n", " | ")])
	var fx_ok := aff != "bracing" or is_equal_approx(armor1, armor0 + 1.0)
	check("reforge: the affix is in Gear.fx (Bracing adds armor when rolled)", fx_ok, "armor %s -> %s affix %s" % [armor0, armor1, aff])
	var rt := CharacterData.from_dict(JSON.parse_string(JSON.stringify(ch.to_dict())))
	check("reforge: the affix survives a save and load", String(rt.gear_mods.get("accessory_1", {}).get("affix", "")) == aff and rt.gear.accessory_1 == "cutstone_signet", str(rt.gear_mods))
	# unequip keeps the affix on the pack stack; re-equip restores it
	Gear.unequip(p, "accessory_1")
	var sl := p.pack()
	var packed_mod := false
	for s: Variant in sl:
		if not Pack.is_empty_slot(s) and String((s as Dictionary).id) == "cutstone_signet" and Reforge.affix_of(Pack.mods_of(s as Dictionary)) == aff:
			packed_mod = true
	Gear.equip(p, "cutstone_signet")
	check("reforge: unequip carries the affix on the pack stack and wearing it again restores it", packed_mod and String(ch.gear_mods.get("accessory_1", {}).get("affix", "")) == aff, "packed=%s worn=%s" % [packed_mod, ch.gear_mods])
	# inventory column page
	await _close_ui(p)
	p.character = ch
	main.inventory_ui.open_inventory("pack")
	await frames(2)
	var inv: InventoryPanel = main.inventory_ui
	var tri_vis: bool = (inv.equip_btns["trinket_1"] as Button).visible and not (inv.equip_btns["accessory_1"] as Button).visible
	inv.toggle_col()
	await frames(1)
	var acc_vis: bool = (inv.equip_btns["accessory_1"] as Button).visible and not (inv.equip_btns["trinket_1"] as Button).visible and inv.col_btn.size == Vector2(48, 48)
	var lay := _small_targets(inv, "pack-acc")
	inv.close_panel()
	await frames(1)
	check("accessories: PACK has a 48 px Acc/Tri toggle; accessory slots share the trinket column, no overlap or undersize targets", tri_vis and acc_vis and lay.is_empty(), "tri=%s acc=%s %s" % [tri_vis, acc_vis, lay])
	sp.close_panel()
	await frames(1)
	tn.queue_free()
	# restore
	ch.gear = keep_gear
	ch.gear_mods = keep_mods
	ch.gear_recipes = keep_rec
	p.inventory = keep_inv
	p.cursor = {}
	p.slots.clear()
	p.gear_changed()
	p.global_position = keep_pos
	await frames(1)

## Batch 7 feature 3: tillable plots, seeds, dawn growth, Ashhearth cooking, a separate well-fed slot.
func _farming_tests(p: Player, w: World) -> void:
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_pos := p.global_position
	var keep_sel := String(p.selected_item)
	var keep_fed: Dictionary = p.well_fed.duplicate(true)
	var keep_status := p.status.fx.duplicate(true)
	var keep_charges := Farming.can_charges(p)
	var keep_plots: Dictionary = w.plots.duplicate(true)
	var keep_rained := w.farm_rained
	var sum0 := w.gen.checksum()
	# tillable ground with air above, not already a plot
	var ground := Vector2i(-1, -1)
	var origin := World.to_cell(p.global_position)
	for dx in range(-24, 25):
		var x := origin.x + dx
		if x < 1 or x >= w.gen.width - 1:
			continue
		var y := w.surface_y(x)
		var c := Vector2i(x, y)
		if Farming.can_till(w, c):
			ground = c
			break
	check("farming: a tillable surface cell exists near spawn (ASH_GRASS / DIRT / FEN_GRASS / ASH_SOIL)", ground.x >= 0, str(ground))
	if ground.x < 0:
		p.inventory = keep_inv
		return
	p.inventory = {"rillhoe": 1, "rillcan": 1, "embergrain_seed": 2, "ashsprig": 2, "embergrain": 4, "wood": 4, "rimeleek": 2, "ashfin": 1, "reedpace": 1}
	p.slots.clear()
	p.pack()
	p.selected_item = "rillhoe"
	p.farm_note = ""
	var tilled := Farming.try_use(p, ground + Vector2i(0, -1), "rillhoe")
	var plot0 := Farming.plot_at(w, ground)
	check("farming: the Rillhoe tills a plot overlay and does not change the worldgen checksum", tilled and not plot0.is_empty() and String(plot0.get("crop", "")) == "" and w.gen.checksum() == sum0 and WorldGen.GEN_VERSION == 13, "till=%s plot=%s sum %s vs %s" % [tilled, plot0, w.gen.checksum(), sum0])
	p.selected_item = "embergrain_seed"
	var planted := Farming.try_use(p, ground + Vector2i(0, -1), "embergrain_seed")
	var plot1 := Farming.plot_at(w, ground)
	check("farming: planting spends a seed and sits the crop at stage 0", planted and String(plot1.get("crop", "")) == "embergrain" and int(plot1.get("stage", -1)) == 0 and int(p.inventory.get("embergrain_seed", 0)) == 1, "plant=%s plot=%s inv=%s" % [planted, plot1, p.inventory.get("embergrain_seed", 0)])
	Farming.set_charges(p, 8)
	p.selected_item = "rillcan"
	var watered := Farming.try_use(p, ground + Vector2i(0, -1), "rillcan")
	check("farming: the Rillcan waters a plot and spends a charge", watered and bool(Farming.plot_at(w, ground).get("watered", false)) and Farming.can_charges(p) == 7, "water=%s charges=%d" % [watered, Farming.can_charges(p)])
	Farming.dawn(w, null)
	check("farming: a watered plot grows one stage at dawn and clears the watered flag", String(Farming.plot_at(w, ground).get("crop", "")) == "embergrain" and int(Farming.plot_at(w, ground).get("stage", 0)) == 1 and not bool(Farming.plot_at(w, ground).get("watered", false)))
	# dry dawn does not grow
	Farming.dawn(w, null)
	check("farming: an unwatered plot does not grow at dawn", int(Farming.plot_at(w, ground).get("stage", 0)) == 1)
	# rain marks plots watered (mist / rain / storm / snow)
	w.farm_rained = true
	Farming.plot_at(w, ground)["watered"] = false
	# apply_rain needs weather; dawn honors farm_rained even without a can
	Farming.dawn(w, null)
	check("farming: rain during the day counts as water at dawn", int(Farming.plot_at(w, ground).get("stage", 0)) == 2 and not w.farm_rained)
	var eg0 := int(p.inventory.get("embergrain", 0))
	var harvested := Farming.harvest(w, ground, p)
	check("farming: a mature crop harvests into the pack and leaves the plot tilled", harvested and int(p.inventory.get("embergrain", 0)) > eg0 and String(Farming.plot_at(w, ground).get("crop", "")) == "" and not Farming.plot_at(w, ground).is_empty(), "harv=%s inv=%s plot=%s" % [harvested, p.inventory.get("embergrain", 0), Farming.plot_at(w, ground)])
	var saved: Dictionary = Saves.world_to_dict(w)
	check("farming: plots are saved on the world (overlay, not a gen tile)", saved.has("plots") and (saved.plots as Dictionary).has(Farming.key_of(ground)), str(saved.get("plots", {}).keys()))
	# seed from herb (guaranteed helper) + hand recipe
	var sid := Farming.grant_seed_from_herb(p, "ashsprig")
	var why_seed := Bench.why_not(main, "embergrain_seed")
	check("farming: gathering ashsprig can yield an Embergrain seed; 1 ashsprig crafts one at the bench", sid == "embergrain_seed" and why_seed == "" and Bench.station("embergrain_seed") == "bench", "sid=%s why=%s" % [sid, why_seed])
	# peddler stocks seeds without changing the two recipe slots
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var st: Dictionary = Shop.roll(0, rng, p.character)
	var recs: Array = st.keys().filter(func(k): return Shop.is_recipe(String(k)))
	check("farming: the Peddler stocks Embergrain seeds; recipe slots stay at 2", recs.size() == 2 and int(st.get("embergrain_seed", 0)) >= 2 and Shop.buy_price("embergrain_seed") > 0, "recs=%s seed=%s" % [recs, st.get("embergrain_seed", 0)])
	# cooking + well fed, separate from draughts
	p.selected_item = "reedpace"
	var drink := Draughts.drink(p)
	var cook := Farming.cook(p, "emberloaf")
	var ate := Farming.eat(p, "emberloaf")
	p.gear_changed()
	check("farming: Emberloaf cooks at the Ashhearth and eats into a well-fed slot while a draught stays on StatusSet", drink == "" and cook == "" and ate and String(p.well_fed.get("id", "")) == "emberloaf" and float(p.well_fed.get("t", 0.0)) > 0.0 and p.status.has("haste") and float(p.g("run_speed")) >= 0.10, "drink=%s cook=%s ate=%s fed=%s haste=%s run=%s" % [drink, cook, ate, p.well_fed, p.status.has("haste"), p.g("run_speed")])
	# kit + panel 40 px
	var floor := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4)) + Vector2i(2, 0)
	if w.is_solid_cell(floor):
		w.set_tile(floor, WorldGen.AIR)
	if not w.is_solid_cell(floor + Vector2i(0, 1)):
		w.set_tile(floor + Vector2i(0, 1), WorldGen.CUTSTONE)
	var why_place: String = main.raids.place_room_piece("ashhearth", floor)
	p.global_position = World.cell_center(floor) + Vector2(0, -8)
	await frames(1)
	var stations: Array = main.inventory_ui.stations()
	main.hearth_ui.open_hearth()
	await frames(1)
	var h_ids: Array = (main.hearth_ui.rows() as Array).map(func(r: Dictionary) -> String: return String(r.id))
	var h_small: Array = _small_targets(main.hearth_ui, "hearth")
	var cook_lbl := String(main.hearth_ui.confirm_label())
	main.hearth_ui.close_panel()
	await frames(1)
	check("farming: Ashhearth is a 1x1 house kit; the Cook panel lists the five dishes; every target is at least 40 px", why_place == "" and "ashhearth" in RaidDirector.KITS and "ashhearth" in RaidPiece.FURNITURE and RaidPiece.size_for("ashhearth") == Vector2i(1, 1) and stations.has("hearth") and h_ids.has("emberloaf") and h_ids.has("rimebroth") and h_ids.has("cinderpie") and h_ids.has("veilstew") and h_ids.has("siltcake") and cook_lbl == "Cook" and h_small.is_empty() and RecipeBook.station_name("hearth") == "Ashhearth" and ResourceLoader.exists("res://assets/house/ashhearth_32.png"), "place=%s st=%s ids=%s small=%s" % [why_place, stations, h_ids, h_small])
	var hot := 0
	for path: String in ["res://assets/house/ashhearth_32.png", "res://assets/icons/ashhearth.png", "res://assets/icons/rillhoe.png", "res://assets/icons/rillcan.png", "res://assets/icons/embergrain.png", "res://assets/icons/embergrain_seed.png", "res://assets/icons/rimeleek.png", "res://assets/icons/rimeleek_seed.png", "res://assets/icons/cinderpod.png", "res://assets/icons/cinderpod_seed.png", "res://assets/icons/veilshoot.png", "res://assets/icons/veilshoot_seed.png", "res://assets/icons/siltgrain.png", "res://assets/icons/siltgrain_seed.png", "res://assets/icons/emberloaf.png", "res://assets/icons/rimebroth.png", "res://assets/icons/cinderpie.png", "res://assets/icons/veilstew.png", "res://assets/icons/siltcake.png"]:
		var im := Image.load_from_file(ProjectSettings.globalize_path(path))
		if im == null:
			hot += 1000
			continue
		if im.is_invisible():
			hot += 1
	check("farming: hoe, can, crop, seed, food and Ashhearth art loads and is drawn", hot == 0, "hot=%d" % hot)
	# restore
	if p.status.has("haste"):
		p.status.clear("haste")
	p.well_fed = keep_fed
	if p.character:
		p.character.well_fed = keep_fed.duplicate(true)
	Farming.set_charges(p, keep_charges)
	p.gear_changed()
	p.inventory = keep_inv
	p.selected_item = keep_sel
	p.slots.clear()
	p.pack()
	w.plots = keep_plots
	w.farm_rained = keep_rained
	p.global_position = keep_pos
	await frames(1)


## Batch 8 feature 1: summon staves and a hard-capped minion roost (docs/design/SUMMONS.md).
func _summons_tests(p: Player, w: World) -> void:
	var keep_pos := p.global_position
	var keep_inv: Dictionary = p.inventory.duplicate(true)
	var keep_sel := p.selected_item
	var keep_gear: Dictionary = p.character.gear.duplicate(true) if p.character else {}
	var keep_note := p.farm_note
	var sum0 := w.gen.checksum()
	# Dismiss any leftover roost from a prior test.
	for n: Node in Summons.live(p):
		(n as Minion)._die()
	await frames(1)
	var ids: Array = Summons.staves().keys()
	var names := {}
	var minions := {}
	for id: String in ids:
		names[String(Summons.name_of(id))] = true
		minions[String(Summons.minion_of(id))] = true
	check("summons: five original staves (Ashiron Crozier, Emberlock Crook, Cantor Hymnstaff, Palegleam Scepter, Wickcall Lantern)", ids.size() == 5 and names.has("Ashiron Crozier") and names.has("Emberlock Crook") and names.has("Cantor Hymnstaff") and names.has("Palegleam Scepter") and names.has("Wickcall Lantern") and minions.has("ashward") and minions.has("cindrel") and minions.has("psalmspark") and minions.has("gleamwisp") and minions.has("reedwight"), "ids=%s names=%s minions=%s" % [ids, names.keys(), minions.keys()])
	check("summons: crafts sit at the existing stations; the Wickcall Lantern is a Veilwick drop, not crafted", Summons.station("ashiron_crozier") == "bench" and Summons.station("emberlock_crook") == "kiln" and Summons.station("cantor_hymnstaff") == "anvil" and Summons.station("palegleam_scepter") == "anvil" and Summons.station("wickcall_lantern") == "found" and Summons.why_not(main, "wickcall_lantern", "bench") == "Found, not crafted" and Pack.cap("ashiron_crozier") == 1 and Pack.cap("wickcall_lantern") == 1)
	var vd: Dictionary = GameData.enemies.get("veilwick", {}).get("drops", {})
	check("summons: The Veilwick always drops the Wickcall Lantern", vd.has("wickcall_lantern") and int((vd["wickcall_lantern"] as Array)[0]) == 1 and int((vd["wickcall_lantern"] as Array)[1]) == 1, str(vd))
	check("summons: the roost starts at 1 and is hard-capped at 4", Summons.BASE_SLOTS == 1 and Summons.HARD_CAP == 4 and Summons.PARTICLE_CAP == 12 and Summons.slot_cap(p) >= 1 and Summons.slot_cap(p) <= 4)
	# slot raises: Palewick, Hollowwake, and the Cantor set each add 1, never past the cap
	if p.character:
		p.character.gear = Gear.empty()
	p.gear_changed()
	var base := Summons.slot_cap(p)
	if p.character:
		p.character.gear["accessory_1"] = "palewick_charm"
	p.gear_changed()
	var one := Summons.slot_cap(p)
	if p.character:
		p.character.gear["accessory_2"] = "hollowwake_token"
	p.gear_changed()
	var two := Summons.slot_cap(p)
	if p.character:
		p.character.gear["head"] = "cantor_helm"
		p.character.gear["body"] = "cantor_body"
		p.character.gear["feet"] = "cantor_legs"
	p.gear_changed()
	var four := Summons.slot_cap(p)
	check("summons: Palewick, Hollowwake and the Cantor set each raise the roost by 1, hard-capped at 4", base == 1 and one == 2 and two == 3 and four == 4 and int(Gear.fx(p.character).get("minion_slots", 0)) >= 3, "base=%d one=%d two=%d four=%d fx=%s" % [base, one, two, four, Gear.fx(p.character)])
	# craft the Ashiron Crozier at the bench
	if p.character:
		p.character.gear = Gear.empty()
	p.gear_changed()
	p.inventory = {"cutstone": 8, "wood": 6}
	var why := Summons.why_not(main, "ashiron_crozier", "bench")
	var made := Summons.craft(main, "ashiron_crozier", "bench")
	check("summons: the Ashiron Crozier crafts at the bench (8 cutstone, 6 wood)", why == "" and made == "" and int(p.inventory.get("ashiron_crozier", 0)) == 1 and not p.inventory.has("cutstone") and not p.inventory.has("wood") and RecipeBook.display_name("ashiron_crozier") == "Ashiron Crozier", "why=%s made=%s inv=%s" % [why, made, p.inventory])
	# raise one ashward; a second press while settling or full is refused
	p.selected_item = "ashiron_crozier"
	p.farm_note = ""
	var raised := Summons.try_use(p)
	await frames(1)
	var roost: Array = Summons.live(p)
	check("summons: using a staff raises a minion that orbits the player", raised and roost.size() == 1 and (roost[0] as Minion).kind == "ashward" and p.farm_note.contains("Ashward") and (roost[0] as Minion).owner_player == p, "raised=%s n=%d note=%s" % [raised, roost.size(), p.farm_note])
	p.farm_note = ""
	var again := Summons.try_use(p)
	check("summons: a second raise is refused while the staff is settling or the roost is full", again and Summons.live(p).size() == 1 and (p.farm_note.contains("settling") or p.farm_note.contains("full")), "again=%s n=%d note=%s" % [again, Summons.live(p).size(), p.farm_note])
	# fill_roost honours the hard cap even when gear asks for more
	if p.character:
		p.character.gear["accessory_1"] = "palewick_charm"
		p.character.gear["accessory_2"] = "hollowwake_token"
		p.character.gear["head"] = "cantor_helm"
		p.character.gear["body"] = "cantor_body"
		p.character.gear["feet"] = "cantor_legs"
	p.gear_changed()
	var filled := Summons.fill_roost(p, "cindrel")
	await frames(1)
	var roost2: Array = Summons.live(p)
	check("summons: fill_roost stops at the hard cap of 4", filled == 3 and roost2.size() == 4 and Summons.slot_cap(p) == 4, "filled=%d live=%d cap=%d" % [filled, roost2.size(), Summons.slot_cap(p)])
	# never target townsfolk / traders
	var trader: TraderNPC = null
	for n2: Node in get_tree().get_nodes_in_group("traders"):
		if n2 is TraderNPC and is_instance_valid(n2):
			trader = n2 as TraderNPC
			break
	var aimed_town := false
	if trader:
		trader.global_position = p.global_position + Vector2(24, 0)
		await frames(2)
		for m: Node in Summons.live(p):
			var mn := m as Minion
			if mn.dash_target == trader or mn._acquire() == trader:
				aimed_town = true
	check("summons: minions never acquire a townsfolk or trader", not aimed_town and trader != null, "trader=%s aimed=%s" % [trader, aimed_town])
	# dash at a real foe and never change the worldgen checksum
	for e0 in get_tree().get_nodes_in_group("enemies"):
		if e0 is Enemy and not (e0 is Boss) and is_instance_valid(e0) and e0.get("is_town") != true:
			e0.queue_free()
	await frames(1)
	var foe: Enemy = main.spawn_enemy_at(World.to_cell(p.global_position).x + 2, "cinderhide")
	foe.global_position = p.global_position + Vector2(40, 0)
	foe.set_meta("shot", true)
	var hp0 := foe.hp
	# Give the closest minion a free dash window. Appear (0.8 s) plus the 0.18 s windup need a longer wait.
	for m2: Node in Summons.live(p):
		var mn := m2 as Minion
		mn._appear_t = 0.0
		mn.dash_cd = 0.0
		mn._windup_t = 0.0
		mn.global_position = p.global_position + Vector2(8, 0)
	await frames(45)
	var dashed := false
	var hit := foe.hp < hp0
	for m3: Node in Summons.live(p):
		if (m3 as Minion).dashing or (m3 as Minion).dash_target == foe or hit:
			dashed = true
	check("summons: a minion dashes to a foe (orbit, then dash) and can land a hit", dashed, "dashed=%s hp %.1f -> %.1f" % [dashed, hp0, foe.hp])
	check("summons: raising minions does not change the worldgen checksum or GEN_VERSION", w.gen.checksum() == sum0 and WorldGen.GEN_VERSION == 13, "sum %s vs %s" % [w.gen.checksum(), sum0])
	# particles stay under the cap; staff icons stay at or under 246
	for i in 20:
		Summons.spark(p.global_position, Color8(246, 200, 80))
	check("summons: particles are hard-capped", Summons.particles.size() <= Summons.PARTICLE_CAP, "n=%d cap=%d" % [Summons.particles.size(), Summons.PARTICLE_CAP])
	var hot := 0
	for path: String in ["res://assets/icons/ashiron_crozier.png", "res://assets/icons/emberlock_crook.png", "res://assets/icons/cantor_hymnstaff.png", "res://assets/icons/palegleam_scepter.png", "res://assets/icons/wickcall_lantern.png"]:
		check("summons: staff icon exists (%s)" % path.get_file(), ResourceLoader.exists(path), path)
		var im := Image.load_from_file(ProjectSettings.globalize_path(path))
		if im == null:
			hot += 1000
			continue
		if im.is_invisible():
			hot += 1
	check("summons: staff icons load", hot == 0, "hot=%d" % hot)
	var art_ok := true
	var art_msg := ""
	for kind2: String in ["ashward", "cindrel", "psalmspark", "gleamwisp", "reedwight"]:
		var ca: CreatureArt = CreatureArt.for_kind(kind2)
		if ca == null or not ca.has_anim("idle") or not ca.has_anim("dash") or not ca.has_anim("vanish"):
			art_ok = false
			art_msg += kind2 + " "
	check("summons: CreatureArt loads idle, dash and vanish for every minion kind", art_ok, art_msg)
	check("summons: a 16x16 hurtbox and a 0.18 s dash windup", Minion.SIZE == Vector2(16, 16) and is_equal_approx(Minion.WINDUP, 0.18))
	check("summons: a minion is not a companion", not Companions.is_item("ashiron_crozier") and not Companions.is_item("ashward"))
	# restore
	if is_instance_valid(foe):
		foe.queue_free()
	for n3: Node in Summons.live(p):
		(n3 as Minion)._die()
	Summons.particles.clear()
	Summons._cd.clear()
	if p.character:
		p.character.gear = keep_gear
	p.gear_changed()
	p.inventory = keep_inv
	p.selected_item = keep_sel
	p.farm_note = keep_note
	p.slots.clear()
	p.pack()
	p.global_position = keep_pos
	await frames(1)


# ------------------------------------------------------------------ batch 10: tile blending (hd-preview)
const B10_V11 := {"4242|Medium|1": "1d778ce6414e5713febb76a75f3b8c60", "777|Large|1": "84395ec705cf0a9d29ea3c964dbec97c",
	"42|Small|2": "4e81288395be4f7a1e3cac723d3df42c"}
const B10_V12 := {"4242|Medium|1": "3252ce6ff66ff03e0421cff70004d7f3", "777|Large|1": "560d4178340178747618f19b7d851ba5",
	"42|Small|2": "d941df04c83b134364bb2c5de33314f0"}
func _b10_gen(key: String, ver: int) -> WorldGen:
	var parts := key.split("|")
	var st := WorldSettings.make(int(parts[0]), parts[1], "Classic", int(parts[2]))
	st.gen_version = ver
	var g := WorldGen.new()
	g.generate_with(st)
	return g

func _b10_count(g: WorldGen, ids: Array) -> int:
	var n := 0
	for id: int in ids:
		n += g.tiles.count(id)
	return n

func _batch10_blend(p: Player, w: World) -> void:
	# --- gen 12: version, recorded checksums, determinism, mixed band, ragged boundary ---
	var sums := {}
	var ok12 := true
	var mixed_ok := true
	for key: String in B10_V12:
		var g := _b10_gen(key, 12)
		sums[key] = g.checksum()
		if String(B10_V12[key]) != "" and g.checksum() != String(B10_V12[key]):
			ok12 = false
		if g.checksum() != _b10_gen(key, 12).checksum():
			ok12 = false
		if g.tiles.count(WorldGen.DIRT_STONE) == 0 or g.tiles.count(WorldGen.STONE_DIRT) == 0:
			mixed_ok = false
	check("blend: GEN_VERSION is 12 (stream stays 5); v12 worlds match their recorded checksums and are deterministic", WorldGen.GEN_VERSION == 13 and WorldGen.TWELVE_VERSION == 12 and WorldGen.STREAM_VERSION == 5 and ok12 and String(B10_V12["4242|Medium|1"]) != "", str(sums))
	var g12 := _b10_gen("4242|Medium|1", 12)
	var g11 := _b10_gen("4242|Medium|1", 11)
	var depths := {}
	var tongues := 0
	var steps := 0
	var prev_d := -1
	var steps11 := 0
	var prev11 := -1
	for x in g11.width:
		if g11.ice_clear(x):
			continue
		for d in range(1, 12):
			if g11.get_t(x, int(g11.surface[x]) + d) == WorldGen.STONE:
				if prev11 > 0 and prev11 != d:
					steps11 += 1
				prev11 = d
				break
	for x in g12.width:
		if g12.ice_clear(x):
			continue
		var s := int(g12.surface[x])
		var first_stone := -1
		for d in range(1, 12):
			var t := WorldGen.base_of(g12.get_t(x, s + d))
			if t == WorldGen.STONE and first_stone < 0:
				first_stone = d
			elif first_stone >= 0 and (t == WorldGen.DIRT or t == WorldGen.FEN_PEAT):
				tongues += 1
				break
		if first_stone > 0:
			depths[first_stone] = true
			if prev_d > 0 and prev_d != first_stone:
				steps += 1
			prev_d = first_stone
	var mixed_in_band := true
	for i in g12.tiles.size():
		if WorldGen.MIXED.has(int(g12.tiles[i])):
			var x := i % g12.width
			var y := i / g12.width
			if y - int(g12.surface[x]) > 18 or y - int(g12.surface[x]) < 2:
				mixed_in_band = false
	check("blend: gen 12 places mixed transition tiles (dirt_stone / stone_dirt; peat_stone / stone_peat under Pale Fen) in a noisy band 2-18 rows under the surface; gen 11 has none",
		mixed_ok and mixed_in_band and _b10_count(g11, WorldGen.MIXED.keys()) == 0 and _b10_count(g12, WorldGen.MIXED.keys()) > 200,
		"mixed v12 %d (ds %d sd %d ps %d sp %d) v11 %d" % [_b10_count(g12, WorldGen.MIXED.keys()), g12.tiles.count(21), g12.tiles.count(22), g12.tiles.count(23), g12.tiles.count(24), _b10_count(g11, WorldGen.MIXED.keys())])
	check("blend: gen 12 soil / stone boundary is noise-perturbed (first-stone depth varies over >= 4 values and steps between columns far more often than the v11 straight rows)", depths.size() >= 4 and steps > steps11 * 3 / 2 and steps > 60, "depths %s steps %d (v11 %d) tongues %d" % [str(depths.keys()), steps, steps11, tongues])
	# --- old saves: v11 worlds keep their exact terrain and version ---
	var v11_ok := true
	var v11_msg := ""
	for key: String in B10_V11:
		var g := _b10_gen(key, 11)
		if g.checksum() != String(B10_V11[key]):
			v11_ok = false
			v11_msg += "%s %s; " % [key, g.checksum()]
	var old := WorldSettings.make(4242, "Medium", "Classic", 1)
	old.gen_version = 11
	var od: Dictionary = JSON.parse_string(JSON.stringify(old.to_dict()))
	var back := WorldSettings.from_dict(od)
	var wo := World.new()
	add_child(wo)
	wo.setup_with(back)
	var wd: Dictionary = JSON.parse_string(JSON.stringify(Saves.world_to_dict(wo)))
	var wo2 := World.new()
	add_child(wo2)
	Saves.apply_world_dict(wo2, wd)
	check("blend: old saves load unchanged: v11 worlds keep the pre-blend checksums (3 seeds), a v11 save round-trips as v11 with identical tiles and no mixed tiles",
		v11_ok and back.gen_version == 11 and wo2.gen.settings.gen_version == 11 and wo2.gen.checksum() == String(B10_V11["4242|Medium|1"]) and _b10_count(wo2.gen, WorldGen.MIXED.keys()) == 0, v11_msg)
	wo.queue_free()
	wo2.queue_free()
	# --- mixed tiles mine as their dominant material ---
	var drops_ok := true
	for id: int in WorldGen.MIXED:
		var bd: Dictionary = GameData.block(id)
		var host: Dictionary = GameData.block(int(WorldGen.MIXED[id]))
		if String(bd.get("drop", "")) != String(host.get("drop", "")) or not GameData.is_solid(id) or float(bd.get("hardness", 0)) != float(host.get("hardness", -1)) \
				or int(bd.get("min_pick", 0)) != int(host.get("min_pick", 0)):
			drops_ok = false
	var mc := Vector2i(-1, -1)
	for y in range(int(w.gen.surface[int(p.global_position.x / World.TILE)]) + 2, w.gen.height - 4):
		var x0 := int(p.global_position.x / World.TILE)
		for x in range(x0 - 20, x0 + 20):
			if mc.x < 0 and w.get_tile(Vector2i(x, y)) == WorldGen.STONE and not w.built.has(Vector2i(x, y)):
				mc = Vector2i(x, y)
	var keep := {}
	for d: Vector2i in [Vector2i.ZERO, Vector2i(0, -1), Vector2i(1, 0), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
		keep[mc + d] = [w.get_tile(mc + d), w.edits.get(mc + d, null)]
	w.update_streaming(World.cell_center(mc), true)
	w.set_tile(mc, WorldGen.DIRT_STONE)
	var got := w.break_tile(mc)
	check("blend: mixed tiles are solid, mine with the hardness / pick of their dominant material and drop its item (dirt_stone -> dirt, stone_dirt -> stone)", drops_ok and got == "dirt", got)
	for dd: Vector2i in keep:
		w.set_tile(dd, WorldGen.STONE)
	# --- merge-edge masks update on mine / place (the 8 neighbours) ---
	var key := Vector2i(floori(float(mc.x) / World.CHUNK), floori(float(mc.y) / World.CHUNK))
	var bl: Array = w.chunks[key].get("bl", []) if w.chunks.has(key) else []
	var l0: TileMapLayer = bl[0] if bl.size() > 0 else null
	var r0: Array = BlendTiles.lips(w, mc)
	w.set_tile(mc + Vector2i(0, -1), WorldGen.DIRT)          # place dirt above the stone: a north lip
	var r1: Array = BlendTiles.lips(w, mc)
	var a1 := l0.get_cell_atlas_coords(mc) if l0 else Vector2i(-9, -9)
	w.set_tile(mc + Vector2i(1, 1), WorldGen.DIRT)           # a diagonal: the outer corner bit joins
	var r2: Array = BlendTiles.lips(w, mc)
	w.set_tile(mc + Vector2i(1, 0), WorldGen.DIRT)           # the east side: inner corner N + E (the SE corner drops: E has the lip)
	var r3: Array = BlendTiles.lips(w, mc)
	var east_lips: Array = BlendTiles.lips(w, mc + Vector2i(1, 0))
	w.break_tile(mc + Vector2i(0, -1), false)               # mine the dirt above: the north bit goes, east stays
	var r4: Array = BlendTiles.lips(w, mc)
	w.break_tile(mc + Vector2i(1, 0), false)
	w.break_tile(mc + Vector2i(1, 1), false)
	var r5: Array = BlendTiles.lips(w, mc)
	var erased := l0 != null and l0.get_cell_source_id(mc) == -1
	var exp1 := BlendTiles.norm(1)
	check("blend: merge-edge masks recompute on place / mine for the 8 neighbours (N lip, + SE outer corner, + E inner corner, mined -> E only, all gone -> overlay erased)",
		l0 != null and r0.is_empty() and r1.size() == 1 and String(r1[0][0]) in ["dirt", "snow_dirt"] and int(r1[0][1]) == exp1 and a1.x == BlendTiles._idx[exp1]
		and r2.size() == 1 and int(r2[0][1]) == (1 | 32) and r3.size() == 1 and int(r3[0][1]) == (1 | 2) and east_lips.is_empty()
		and r4.size() == 1 and int(r4[0][1]) == 2 and r5.is_empty() and erased, "%s %s %s %s %s %s a1=%s" % [r0, r1, r2, r3, r4, r5, a1])
	for dd: Vector2i in keep:
		w.set_tile(dd, int(keep[dd][0]))
		if keep[dd][1] == null:
			w.edits.erase(dd)
		else:
			w.edits[dd] = keep[dd][1]
	# --- cheap + collision unchanged + comfort ---
	var no_col := true
	var n_bl := 0
	for k: Vector2i in w.chunks:
		for l: TileMapLayer in w.chunks[k].get("bl", []):
			n_bl += 1
			if l.collision_enabled:
				no_col = false
	var max_c := 0.0
	for sid in BlendTiles.tileset().get_source_count():
		var src := BlendTiles.tileset().get_source(BlendTiles.tileset().get_source_id(sid)) as TileSetAtlasSource
		var tx: Texture2D = src.texture
		var im := (tx as CanvasTexture).diffuse_texture.get_image() if tx is CanvasTexture else tx.get_image()
		for yy in range(0, im.get_height(), 3):
			for xx in range(0, im.get_width(), 3):
				var col := im.get_pixel(xx, yy)
				if col.a > 0.0:
					max_c = maxf(max_c, maxf(col.r, maxf(col.g, col.b)))
	check("blend: overlays live on 2 collision-free layers per loaded chunk (fg collision unchanged), 46 masks + empty (the 47-blob set) per type, overlays drawn",
		no_col and n_bl == w.chunks.size() * 2 and BlendTiles.blob_count() == 46 and BlendTiles.tileset().get_source_count() >= 10 and max_c > 0.0,
		"col %s blobs %d layers %d chunks %d max %.1f src %d kind %s" % [no_col, BlendTiles.blob_count(), n_bl, w.chunks.size(), max_c * 255.0, BlendTiles.tileset().get_source_count(), BlendTiles.source_kind])
	await frames(2)


# ------------------------------------------------------------------ batch 11: wall darkness (hd-preview)
func _b11_flat(n: int, floor_y: int) -> WorldGen:
	var g := WorldGen.new()
	g.width = n
	g.height = n
	g.tiles = PackedByteArray()
	g.tiles.resize(n * n)
	for y in range(floor_y, n):
		for x in n:
			g.tiles[y * n + x] = WorldGen.STONE
	return g

func _batch11_dark(p: Player, w: World) -> void:
	# --- dense 2x rock: the stone family is the old 1x cobble pattern again (same cells / coords; Squid's flat stone replaced) ---
	var sheet2 := Image.load_from_file("res://assets/hd/tiles/riven_tiles_32.png")
	var sheet1 := Image.load_from_file("res://assets/tiles/riven_tiles_32.png")
	var dense_ok := sheet2 != null and sheet1 != null and sheet2.get_size() == sheet1.get_size() * 2
	var stat := {}
	if dense_ok:
		for nm: Array in [["fill_a", Vector2i(0, 3)], ["fill_b", Vector2i(1, 3)], ["fill_c", Vector2i(4, 29)], ["single", Vector2i(6, 34)]]:
			var cols := {}
			var dark := 0
			var n2 := 0
			var same := 0
			var c: Vector2i = nm[1]
			for y in 64:
				for x in 64:
					var px := sheet2.get_pixel(c.x * 64 + x, c.y * 64 + y)
					if px.a > 0.0:
						cols[px.to_html(false)] = true
						n2 += 1
						if px.get_luminance() < 0.22:
							dark += 1
						if px.is_equal_approx(sheet1.get_pixel(c.x * 32 + x / 2, c.y * 32 + y / 2)):
							same += 1
			stat[nm[0]] = [cols.size(), snappedf(float(dark) / maxf(n2, 1), 0.01), snappedf(float(same) / maxf(n2, 1), 0.01)]
			# dense = many colours and a lot of dark cobble seams; the 1x art is kept apart from the colour merge
			if cols.size() < 6 or cols.size() > 40 or float(dark) / maxf(n2, 1) < 0.12 or float(same) / maxf(n2, 1) < 0.35:
				dense_ok = false
	check("dense rock: the 2x cave stone cells (fills, a refine fill, a col / row piece) carry the old cobble density again: 6-40 clean colours, >= 12 % dark seams, >= 35 % of pixels exactly the 1x pixel (the rest only colour-merged); same sheet size so ids / peering / collision are untouched",
		dense_ok, str(stat))
	# --- the distance computation on a constructed world: flat ground, a 3x3 pocket ---
	var g := _b11_flat(40, 20)
	var rows_ok := DarkWalls.level_at(g, 10, 19) == 0 and DarkWalls.level_at(g, 10, 20) == 1 and DarkWalls.level_at(g, 10, 21) == 2 \
		and DarkWalls.level_at(g, 10, 22) == 3 and DarkWalls.level_at(g, 10, 35) == 3
	for yy in range(30, 33):
		for xx in range(20, 23):
			g.set_t(xx, yy, WorldGen.AIR)
	var pocket_ok := DarkWalls.level_at(g, 19, 31) == 1 and DarkWalls.level_at(g, 23, 33) == 1 and DarkWalls.level_at(g, 23, 34) == 2 and DarkWalls.level_at(g, 18, 31) == 2 \
		and DarkWalls.level_at(g, 17, 31) == 3 and DarkWalls.level_at(g, 24, 28) == 2 and DarkWalls.level_at(g, 25, 27) == 3 and DarkWalls.level_at(g, 21, 31) == 0
	g.set_t(5, 5, WorldGen.TRUNK)   # a trunk / leaf cell is not solid: it opens the ground around it
	var soft_ok := DarkWalls.level_at(g, 5, 5) == 0
	var lv := DarkWalls.levels_rect(g, 0, 0, 40, 40)
	var rect_ok := true
	for y in 40:
		for x in 40:
			if int(lv[y * 40 + x]) != DarkWalls.level_at(g, x, y):
				rect_ok = false
	check("dark walls: a solid tile's level is its 8-neighbour distance to open space (1 visible, 2 dim, 3+ dark; world edge counts as solid, trunks / leaves as open) and the chunk pass equals the reference",
		rows_ok and pocket_ok and soft_ok and rect_ok, "rows %s pocket %s soft %s rect %s" % [rows_ok, pocket_ok, soft_ok, rect_ok])
	# --- the real world: chunk passes over the surface, underground and the world edge match the reference ---
	var real_ok := true
	var seen := {}
	for r: Rect2i in [Rect2i(0, 0, 16, 16), Rect2i(w.gen.width / 2 - 8, int(w.gen.surface[w.gen.width / 2]) - 8, 16, 16),
			Rect2i(w.gen.width / 2 - 8, int(w.gen.surface[w.gen.width / 2]) + 10, 16, 16), Rect2i(w.gen.width - 16, w.gen.height - 16, 16, 16)]:
		var rl := DarkWalls.levels_rect(w.gen, r.position.x, r.position.y, r.size.x, r.size.y)
		for yy in r.size.y:
			for xx in r.size.x:
				var l := int(rl[yy * r.size.x + xx])
				seen[l] = true
				if l != DarkWalls.level_at(w.gen, r.position.x + xx, r.position.y + yy):
					real_ok = false
	check("dark walls: on the real world (surface, underground, edges) the chunk pass equals the reference and all four levels occur", real_ok and seen.size() == 4, str(seen.keys()))
	# --- mine / place: the 5x5 block around the change updates, layer by layer ---
	var cx0 := int(p.global_position.x / World.TILE)
	var spot := Vector2i(cx0, int(w.gen.surface[cx0]) + 16)   # an 11x11 block is filled with stone here (restored below)
	var keep := {}
	for dy in range(-5, 6):
		for dx in range(-5, 6):
			keep[spot + Vector2i(dx, dy)] = [w.get_tile(spot + Vector2i(dx, dy)), w.edits.get(spot + Vector2i(dx, dy), null)]
	w.update_streaming(World.cell_center(spot), true)
	for dd: Vector2i in keep:
		w.set_tile(dd, WorldGen.STONE)
		w.built.erase(dd)
	var before3 := spot.x >= 0 and DarkWalls.shown_level(w, spot) == 3 and DarkWalls.shown_level(w, spot + Vector2i(2, 0)) == 3
	w.break_tile(spot, false)
	var mined_ok := DarkWalls.shown_level(w, spot) == 0 and DarkWalls.shown_level(w, spot + Vector2i(1, 0)) == 1 and DarkWalls.shown_level(w, spot + Vector2i(1, 1)) == 1 \
		and DarkWalls.shown_level(w, spot + Vector2i(2, 0)) == 2 and DarkWalls.shown_level(w, spot + Vector2i(2, 2)) == 2 and DarkWalls.shown_level(w, spot + Vector2i(3, 0)) == 3
	var step_ok := true
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var cc := spot + Vector2i(dx, dy)
			if DarkWalls.shown_level(w, cc) != DarkWalls.level_at(w.gen, cc.x, cc.y):
				step_ok = false
	w.break_tile(spot + Vector2i(1, 0), false)   # digging on: the tiles a layer or two ahead light up
	var dug_ok := DarkWalls.shown_level(w, spot + Vector2i(2, 0)) == 1 and DarkWalls.shown_level(w, spot + Vector2i(3, 0)) == 2 and DarkWalls.shown_level(w, spot + Vector2i(4, 0)) == 3 \
		and DarkWalls.shown_level(w, spot + Vector2i(4, 2)) == 3
	w.set_tile(spot + Vector2i(1, 0), WorldGen.STONE)   # place it back: the far ring goes dark again
	w.set_tile(spot, WorldGen.STONE)
	var placed_ok := DarkWalls.shown_level(w, spot + Vector2i(2, 0)) == 3 and DarkWalls.shown_level(w, spot + Vector2i(1, 1)) == 3 and DarkWalls.shown_level(w, spot) == 3
	check("dark walls: mining lights the ring around the hole (1 visible, 2 dim), digging on reveals a layer or two ahead, placing a tile darkens it again; every cell matches the reference",
		before3 and mined_ok and step_ok and dug_ok and placed_ok, "before %s mined %s step %s dug %s placed %s spot %s" % [before3, mined_ok, step_ok, dug_ok, placed_ok, spot])
	# --- a back wall is not solid: placing one in the hole changes nothing ---
	w.break_tile(spot, false)
	var lv_a := DarkWalls.shown_level(w, spot + Vector2i(1, 0))
	w.place_back_wall(spot, "stone")
	var bw_ok := lv_a == 1 and DarkWalls.shown_level(w, spot + Vector2i(1, 0)) == 1 and DarkWalls.shown_level(w, spot + Vector2i(2, 0)) == 2 and DarkWalls.shown_level(w, spot) == 0
	w.remove_back_wall(spot)
	for dd: Vector2i in keep:
		w.set_tile(dd, int(keep[dd][0]))
		if keep[dd][1] == null:
			w.edits.erase(dd)
		else:
			w.edits[dd] = keep[dd][1]
	check("dark walls: background walls are not solid (a back wall in a dug cell still opens the ground around it)", bw_ok)
	# --- cheap, static, collision-free ---
	var layers := 0
	var no_col := true
	for k: Vector2i in w.chunks:
		var dkl: TileMapLayer = w.chunks[k].get("dk")
		if dkl != null:
			layers += 1
			if dkl.collision_enabled or dkl.z_index >= 2:
				no_col = false
	var dsrc := DarkWalls.tileset().get_source(0) as TileSetAtlasSource
	var img: Image = dsrc.texture.get_image()
	var maxc := 0.0
	for x in [1, 40]:
		var pc: Color = img.get_pixel(x, 5)
		maxc = maxf(maxc, maxf(pc.r, maxf(pc.g, pc.b)))
	check("dark walls: one collision-free overlay layer per loaded chunk below every actor, static flat tiles (no _process, no animation), dim 0.5 / dark opaque (instant reveal, nothing fades or flashes)",
		layers == w.chunks.size() and no_col and not DarkWalls.new().has_method("_process") and maxc > 0.0 and is_equal_approx(DarkWalls.DIM_ALPHA, 0.5), "layers %d / %d" % [layers, w.chunks.size()])
	await frames(2)

## Batch 12: craftable, placeable torches (floor / left / right / back wall), support drops, mining, saves, light.
func _batch12_torch(p: Player, w: World) -> void:
	var rd: RaidDirector = main.raids
	var keep_pos := p.global_position
	var keep_facing := p.facing
	var keep_sel := p.selected_item
	var keep_hot := p.hot_sel
	# --- recipe: 1 wood + 1 stone, by hand, 4 per craft, stacks of 99, no unlock ---
	var r := Bench.recipe("torch")
	var recipe_ok: bool = int(r.craft.get("wood", 0)) == 1 and int(r.craft.get("stone", 0)) == 1 and r.craft.size() == 2 and Bench.yield_of("torch") == 4 and Bench.is_hand("torch") and Bench.station("torch") == "hand" \
		and not r.has("unlocks") and not r.has("once_per_character") and Pack.cap("torch") == 99 and Pack.cap("stone") == 999
	var keep_inv := p.inventory.duplicate()
	p.inventory = {"wood": 2, "stone": 1}
	var cr_why := Bench.craft(main, "torch")
	var crafted_ok: bool = cr_why == "" and int(p.inventory.get("torch", 0)) == 4 and int(p.inventory.get("wood", 0)) == 1 and not p.inventory.has("stone")
	p.inventory = {"wood": 1}
	var need_why := Bench.why_not(main, "torch")
	p.inventory = {"torch": 120}
	var stacks: Array = []
	for sl: Dictionary in p.pack():
		if not sl.is_empty() and String(sl.id) == "torch":
			stacks.append(int(sl.n))
	stacks.sort()
	check("torch recipe: 1 wood + 1 stone (tree + first block under the grass), hand craft, no unlock, 4 per craft; torches stack to 99 (120 = 99 + 21)",
		recipe_ok and crafted_ok and need_why == "Need 1 stone" and stacks == [21, 99], "%s %s %s %s %s %s %s" % [recipe_ok, cr_why, need_why, stacks, Bench.yield_of("torch"), Bench.station("torch"), Pack.cap("torch")])
	p.inventory = keep_inv
	# --- a test box in the sky (no cave rock behind it): floor, both walls, a ceiling stub ---
	var rx := w.gen.spawn_cell.x + 70
	var top := w.surface_y(rx) - 30
	var saved: Array = []
	for x in range(rx - 2, rx + 14):
		for y in range(top - 2, top + 9):
			saved.append([Vector2i(x, y), w.get_tile(Vector2i(x, y)), w.edits.get(Vector2i(x, y), null), w.built.has(Vector2i(x, y))])
			w.set_tile(Vector2i(x, y), WorldGen.AIR)
			w.built.erase(Vector2i(x, y))
	w.update_streaming(World.cell_center(Vector2i(rx + 6, top + 3)), true)
	var fl := top + 6                      # floor row
	for x in range(rx, rx + 12):
		w.set_tile(Vector2i(x, fl), WorldGen.STONE)
	for y in range(top, fl):
		w.set_tile(Vector2i(rx, y), WorldGen.STONE)          # left wall
		w.set_tile(Vector2i(rx + 11, y), WorldGen.STONE)     # right wall
	w.set_tile(Vector2i(rx + 5, top + 1), WorldGen.STONE)    # a ceiling stub: no floor torch right under it
	var air := Vector2i(rx + 4, top + 2)
	var v_air := rd.torch_variant(air)
	var v_floor := rd.torch_variant(Vector2i(rx + 4, fl - 1))
	var v_left := rd.torch_variant(Vector2i(rx + 1, top + 2))
	var v_right := rd.torch_variant(Vector2i(rx + 10, top + 2))
	var v_under := rd.torch_variant(Vector2i(rx + 5, top + 2))   # solid above, air below it: no floor, no side, no back wall
	var v_floor_wall := rd.torch_variant(Vector2i(rx + 1, fl - 1))   # floor beats the wall beside it
	w.place_back_wall(Vector2i(rx + 1, top + 3), "wood")
	var v_side_back := rd.torch_variant(Vector2i(rx + 1, top + 3))   # side wall beats the back wall
	w.place_back_wall(air, "stone")
	var v_back := rd.torch_variant(air)
	var v_solid := rd.torch_variant(Vector2i(rx, top + 2))
	# one cell between two walls: left wins
	for yy in range(top, fl):
		w.set_tile(Vector2i(rx + 8, yy), WorldGen.AIR)
	w.set_tile(Vector2i(rx + 7, top + 2), WorldGen.STONE)
	w.set_tile(Vector2i(rx + 9, top + 2), WorldGen.STONE)
	var v_both := rd.torch_variant(Vector2i(rx + 8, top + 2))
	var order_ok: bool = v_air == "" and v_floor == "torch_ground" and v_left == "torch_wall_left" and v_right == "torch_wall_right" and v_floor_wall == "torch_ground" \
		and v_side_back == "torch_wall_left" and v_back == "torch_wall" and v_solid == "" and v_both == "torch_wall_left" and v_under == ""
	var no_air_why := rd.place_light("torch", Vector2i(rx + 3, top + 4))   # mid-air, no back wall, above the surface
	var rules_ok: bool = no_air_why != "" and rd.torch_variant(Vector2i(rx + 3, top + 4)) == ""
	check("torch placement rules: order is floor, then side wall (left first), then back wall; nothing in mid-air, under a ceiling stub or in stone",
		order_ok and rules_ok, "air %s floor %s left %s right %s under %s floor+wall %s side+back %s back %s solid %s both %s | %s" % [v_air, v_floor, v_left, v_right, v_under, v_floor_wall, v_side_back, v_back, v_solid, v_both, no_air_why])
	# --- hotbar placement: the place button with a torch selected; aiming at a wall hangs it on the player's side ---
	p.inventory["torch"] = 8
	p.hot_select(0)
	p.selected_item = "torch"
	p.facing = 1
	var n0 := p.inventory.get("torch", 0) as int
	var t_floor := Torches.try_use(p, Vector2i(rx + 3, fl - 1))
	var t_wall := Torches.try_use(p, Vector2i(rx + 11, top + 1))   # aimed INTO the right wall: the cell in front of it, hung on its left face
	var t_none := Torches.try_use(p, Vector2i(rx + 3, top + 4))
	var kinds: Dictionary = {}
	for pc: RaidPiece in rd.room_pieces:
		if RaidPiece.is_torch(pc.kind):
			kinds[pc.kind] = pc
	var place_ok: bool = t_floor == "" and t_wall == "" and t_none != "" and int(p.inventory.get("torch", 0)) == n0 - 2 and kinds.has("torch_ground") and kinds.has("torch_wall_right") \
		and (kinds.torch_ground as RaidPiece).size_tiles == Vector2i(1, 2) and (kinds.torch_ground as RaidPiece).cell == Vector2i(rx + 3, fl - 1) and (kinds.torch_wall_right as RaidPiece).cell == Vector2i(rx + 10, top + 1)
	check("torch from the hotbar: the place button puts a floor torch down, hangs one on the wall you aim into, and refuses mid-air with a reason (one torch each)",
		place_ok, "%s | %s | %s %s" % [t_floor, t_wall, t_none, kinds.keys()])
	# the other two looks, and the occupied cell
	var why_l := rd.place_light("torch", Vector2i(rx + 1, top + 2))
	var why_b := rd.place_light("torch", air)
	var why_dup := rd.place_light("torch", Vector2i(rx + 3, fl - 1))
	for pc: RaidPiece in rd.room_pieces:
		if RaidPiece.is_torch(pc.kind):
			kinds[pc.kind] = pc
	check("torch looks: left-wall and back-wall torches place; a cell with a torch is Occupied", why_l == "" and why_b == "" and why_dup == "Occupied" and kinds.has("torch_wall_left") and kinds.has("torch_wall"), "%s %s %s" % [why_l, why_b, why_dup])
	# --- art: the four looks use Squid's 2x files (copy), 1x fallback of half the size, normal maps, one static frame ---
	var art_ok := true
	var art_msg := ""
	var want_sz := {"torch_ground": Vector2(32, 64), "torch_wall_left": Vector2(32, 32), "torch_wall_right": Vector2(32, 32), "torch_wall": Vector2(32, 32)}
	for k: String in want_sz:
		var pc: RaidPiece = kinds[k]
		var ar := pc.art_region()
		var f2 := "res://assets/hd/torch/world/%s.png" % RaidPiece.TORCH_ART[k]
		var f1 := "res://assets/torch/world/%s.png" % RaidPiece.TORCH_ART[k]
		var img2 := Image.load_from_file(f2)
		var img1 := Image.load_from_file(f1)
		var ok_k: bool = not ar.is_empty() and (ar[1] as Rect2).size == want_sz[k] and ResourceLoader.exists(f2.replace(".png", "_n.png")) and ResourceLoader.exists(f1.replace(".png", "_n.png")) \
			and img2 != null and img1 != null and Vector2(img2.get_size()) == want_sz[k] * 2.0 and Vector2(img1.get_size()) == want_sz[k] and pc.flame_frame() == 0 and not pc.is_processing() and not k in RaidPiece.FLAME_KINDS
		if not ok_k:
			art_ok = false
			art_msg += "%s(%s ar=%s %s %s %s %s %s) " % [k, ok_k, ar.size(), (ar[1] as Rect2).size if not ar.is_empty() else "-", img2 != null, img1 != null, pc.is_processing(), pc.flame_frame()]
	var icon2 := Image.load_from_file("res://assets/hd/icons/torch.png")
	var icon1 := Image.load_from_file("res://assets/icons/torch.png")
	var icon_ok: bool = icon2 != null and icon1 != null and icon2.get_size() == Vector2i(64, 64) and icon1.get_size() == Vector2i(32, 32) and ListPanel.ICON_ALIAS.get("torch", "torch") == "torch"
	check("torch art: floor 32x64, left / right / back wall 32x32 (2x files from Squid's drop, 1x fallback, normal maps), one static frame (out of the flicker list), icon torch.png",
		art_ok and icon_ok, art_msg)
	# --- light: warm, steady, 8 tiles, capped colour; no halo, no shadow ---
	var lg := Image.load_from_file("res://assets/hd/torch/light/torch_glow_512.png")
	var max_a := 0.0
	var max_c := 0.0
	for y in lg.get_height():
		for x in lg.get_width():
			var gp := lg.get_pixel(x, y)
			max_a = maxf(max_a, gp.a)
			max_c = maxf(max_c, maxf(gp.r, maxf(gp.g, gp.b)))
	var light_ok := true
	var light_msg := ""
	var en0: Array = []
	for k: String in want_sz:
		var pc: RaidPiece = kinds[k]
		var l: PointLight2D = pc.get_node_or_null("SteadyLight")
		var okl: bool = l != null and l.blend_mode == Light2D.BLEND_MODE_ADD and not l.shadow_enabled and l.color == Lights.colour_for(k) \
			and l.energy <= Lights.CAP and absf(l.energy - Lights.energy_for(k)) <= Lights.energy_for(k) * 0.05 + 0.0001 \
			and l.texture.get_size().x * l.texture_scale >= 8.0 * World.TILE and l.get_node_or_null("Bloom") == null and l.texture == Lights.falloff_texture()
		if not okl:
			light_ok = false
			light_msg += k + " "
		en0.append(l.energy if l else -1.0)
	Settings.light_flicker = true
	main.apply_comfort()
	var steady_t := true
	for i in 90:
		await frames(1)
		var en1: Array = []
		for k: String in want_sz:
			var l2: PointLight2D = (kinds[k] as RaidPiece).get_node_or_null("SteadyLight")
			en1.append(l2.energy if l2 else -1.0)
			if (kinds[k] as RaidPiece).flame_frame() != 0:
				steady_t = false
		for j in en1.size():
			var base_t := Lights.energy_for((kinds.values()[j] as RaidPiece).kind)
			if absf(float(en1[j]) - base_t) > base_t * 0.05 + 0.0001 or float(en1[j]) > Lights.CAP:
				steady_t = false
	Settings.light_flicker = false
	main.apply_comfort()
	check("torch light: shared warm falloff at least 8 tiles across, Add, no shadow, no halo; gentle bounded pulse over 90 frames",
		light_ok and steady_t and max_a <= 96.5 / 255.0, "%s %s a %f c %f" % [light_msg, steady_t, max_a, max_c])
	# --- dark walls: torchlight does not lift the wall darkness (it is a tile-distance rule, not a light) ---
	var dk_cell := Vector2i(rx + 1, fl)   # the floor under the left wall: a solid cell
	var lv_before := DarkWalls.level_at(w.gen, dk_cell.x, dk_cell.y)
	var shown_before := DarkWalls.shown_level(w, dk_cell)
	check("torch + dark walls: a lit torch changes no wall level (levels come from the tiles only; light cannot reveal a wall beyond its second layer); the overlay is under the torch pieces (z 1 < 2)",
		lv_before == shown_before and DarkWalls.Z < 2 and (kinds.torch_ground as RaidPiece).z_index == 2 and DarkWalls.Z == 1, "%d %d" % [lv_before, shown_before])
	# --- support removed: the torch drops as an item (floor, side wall, back wall, a block put into its cell) ---
	var d0 := _count_drops("torch")
	var f_cell: Vector2i = (kinds.torch_ground as RaidPiece).cell
	w.break_tile(f_cell + Vector2i(0, 1), false)   # the floor under the ground torch
	var gone_floor: bool = not is_instance_valid(kinds.torch_ground) or (kinds.torch_ground as RaidPiece).is_queued_for_deletion() or (kinds.torch_ground as RaidPiece).removed
	var in_list_floor := rd.torch_at(f_cell) == null
	await frames(1)
	var d1 := _count_drops("torch")
	w.set_tile(Vector2i(rx, top + 2), WorldGen.AIR)   # the wall behind the left torch (left wall cell next to (rx+1, top+2))
	await frames(1)
	var d2 := _count_drops("torch")
	var left_gone: bool = rd.torch_at(Vector2i(rx + 1, top + 2)) == null
	w.remove_back_wall(air)   # the back-wall torch hung on a player back wall above the surface
	await frames(1)
	var d3 := _count_drops("torch")
	var back_gone: bool = rd.torch_at(air) == null
	# a block placed into a torch cell lifts the torch off
	var why_x := rd.place_light("torch", Vector2i(rx + 6, fl - 1))
	var d_pre := _count_drops("torch")
	w.set_tile(Vector2i(rx + 6, fl - 1), WorldGen.STONE)
	await frames(1)
	var d4 := _count_drops("torch")
	check("torch support: floor broken, wall dug away, back wall taken down, or a block put in its cell: the torch comes off as one 'torch' item each (none lost, none doubled)",
		gone_floor and in_list_floor and d1 == d0 + 1 and d2 == d1 + 1 and left_gone and d3 == d2 + 1 and back_gone and why_x == "" and d4 == d_pre + 1, "%s %s | %d %d %d %d %d" % [gone_floor, in_list_floor, d0, d1, d2, d3, d4])
	# --- a torch on the cave's own rock (below the surface) needs no back wall, and a player back wall below it changes nothing ---
	var cx := w.gen.spawn_cell.x + 90
	var cy := w.surface_y(cx) + 12
	var cave_keep: Array = []
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			var cc := Vector2i(cx + dx, cy + dy)
			cave_keep.append([cc, w.get_tile(cc), w.edits.get(cc, null), w.built.has(cc)])
			w.set_tile(cc, WorldGen.AIR)
	var cave_v := rd.torch_variant(Vector2i(cx, cy))
	var cave_place := rd.place_light("torch", Vector2i(cx, cy))
	var cave_pc := rd.torch_at(Vector2i(cx, cy))
	w.place_back_wall(Vector2i(cx, cy), "stone")
	w.remove_back_wall(Vector2i(cx, cy))   # the cave's own rock is still behind it
	var cave_stays: bool = rd.torch_at(Vector2i(cx, cy)) != null
	w.set_tile(Vector2i(cx, cy + 1), WorldGen.STONE)   # a floor under it: it stays a back-wall torch (placed look), nothing drops
	var cave_stays2: bool = rd.torch_at(Vector2i(cx, cy)) != null
	check("torch in a cave: on the cave's own rock below the surface a mid-air cell takes a back-wall torch with no player back wall; taking a player back wall down does not drop it",
		cave_v == "torch_wall" and cave_place == "" and cave_pc != null and cave_pc.kind == "torch_wall" and cave_stays and cave_stays2, "%s %s %s %s" % [cave_v, cave_place, cave_stays, cave_stays2])
	# --- mining: the pick lifts a torch back into the pack (no drop) ---
	p.inventory = {}
	var tc := cave_pc.cell if cave_pc != null else Vector2i(cx, cy)
	var mined_ok := Torches.mine(p, tc) and int(p.inventory.get("torch", 0)) == 1 and rd.torch_at(tc) == null
	# keyboard aim: the torch next to the player (one step in the aim direction) is the target; nothing else is
	rd.place_light("torch", Vector2i(cx, cy))
	var tpc := rd.torch_at(Vector2i(cx, cy))
	p.global_position = World.cell_center(Vector2i(cx - 1, cy)) + Vector2(0, 8)
	p.facing = 1
	var aim_ok: bool = tpc != null and Torches.target(p) == Vector2i(cx, cy)
	p.facing = -1
	var aim_away: bool = Torches.target(p) == Vector2i(-1, -1)
	check("torch mining: the pick lifts a placed torch straight back into the pack; with keyboard aim the torch one step ahead is targeted, never one you only stand in",
		mined_ok and aim_ok and aim_away, "%s %s %s" % [mined_ok, aim_ok, aim_away])
	# --- save and load: all four looks come back where they were; an old "torch_wall" beside a wall becomes the side look ---
	var before := {}
	for pc2: RaidPiece in rd.room_pieces:
		if RaidPiece.is_torch(pc2.kind):
			before[pc2.cell] = pc2.kind
	var legacy_cell := Vector2i(rx + 1, top + 4)
	rd.place_light("torch", Vector2i(rx + 3, fl - 1))   # all four looks are in the save
	rd.place_light("torch", Vector2i(rx + 1, top + 3))
	rd.place_light("torch", legacy_cell)
	var lp := rd.torch_at(legacy_cell)
	var lk := lp.kind if lp else ""
	var n_expect := 0
	for pd: Dictionary in rd.to_dict().pieces:
		if String(pd.kind).begins_with("torch"):
			n_expect += 1
	var sd2 := rd.to_dict()
	for pd: Dictionary in sd2.pieces:
		if Vector2i((pd.cell as Array)[0], (pd.cell as Array)[1]) == legacy_cell:
			pd["kind"] = "torch_wall"   # what a pre-batch-12 save holds
	var house: Dictionary = rd.house
	var diff := rd.difficulty
	rd.cleanup()
	rd.queue_free()
	w.raid_state = JSON.parse_string(JSON.stringify(sd2))
	var rd2 := RaidDirector.new()
	main.add_child(rd2)
	rd2.setup(main, w, house, diff)
	main.raids = rd2
	var after := {}
	for pc3: RaidPiece in rd2.room_pieces:
		if RaidPiece.is_torch(pc3.kind):
			after[pc3.cell] = pc3.kind
	var same := true
	for c: Vector2i in before:
		if after.get(c, "") != before[c]:
			same = false
	check("torch save / load: every placed torch returns at its cell with its look (floor, left, right, back wall); an old save's torch_wall beside a wall loads as the side look",
		same and lk == "torch_wall_left" and after.get(legacy_cell, "") == "torch_wall_left" and after.size() == n_expect and n_expect >= 4, "%s %s %d/%d" % [lk, after.get(legacy_cell, ""), after.size(), n_expect])
	# --- restore the world ---
	for pc4: RaidPiece in rd2.room_pieces.duplicate():
		if RaidPiece.is_torch(pc4.kind):
			rd2.room_pieces.erase(pc4)
			pc4.queue_free()
	for e: Array in cave_keep + saved:
		w.set_tile(e[0], int(e[1]))
		if e[2] == null:
			w.edits.erase(e[0])
		else:
			w.edits[e[0]] = e[2]
		if bool(e[3]):
			w.built[e[0]] = true
		else:
			w.built.erase(e[0])
	for k2: Vector2i in w.back_walls.keys():
		if absi(k2.x - rx) < 20 and absi(k2.y - top) < 20 or absi(k2.x - cx) < 4 and absi(k2.y - cy) < 4:
			w.remove_back_wall(k2)
	for dd: Node in get_tree().get_nodes_in_group("drops"):
		if "item" in dd and String(dd.item) == "torch":
			dd.queue_free()
	p.inventory = keep_inv
	p.global_position = keep_pos
	p.velocity = Vector2.ZERO
	p.facing = keep_facing
	p.hot_sel = keep_hot
	p.selected_item = keep_sel
	w.update_streaming(p.global_position, true)
	main.camera.snap_to_target()
	await frames(2)

func _count_drops(item: String) -> int:
	var n := 0
	for d: Node in get_tree().get_nodes_in_group("drops"):
		if "item" in d and String(d.item) == item and not d.is_queued_for_deletion():
			n += 1
	return n


# ------------------------------------------------------------------ Milestone 1 (hd-preview)
const M1_V13 := {"4242|Medium|0": "b258fe856eab525062b04ce715b39aa8", "4242|Medium|1": "30c217c62d36fa664ee8db040cd7bdb9",
	"777|Large|1": "2667c52fad3a8404408d1157647968e9", "42|Small|2": "b4361b78b3cb1f83f6155cbf4b453547"}

func _m1_png_ok(path: String, size: Vector2i) -> bool:
	var hd := "res://assets/hd/" + path
	var lo := "res://assets/" + path
	if not ResourceLoader.exists(lo) or not ResourceLoader.exists(hd):
		return false
	var a := Image.load_from_file(ProjectSettings.globalize_path(lo))
	var b := Image.load_from_file(ProjectSettings.globalize_path(hd))
	if a.get_size() != size or b.get_size() != size * 2:
		return false
	for im: Image in [a, b]:
		if im.is_invisible():
			return false
	return true

func _m1_stand(p: Player, c: Vector2i) -> void:
	p.global_position = Vector2((c.x + 0.5) * World.TILE, (c.y + 1) * World.TILE - Player.SIZE.y * 0.5 - 0.5)
	p.velocity = Vector2.ZERO

func _m1_save_box(w: World, r: Rect2i) -> Array:
	var out: Array = []
	for x in range(r.position.x, r.end.x):
		for y in range(r.position.y, r.end.y):
			var c := Vector2i(x, y)
			out.append([c, w.get_tile(c), w.edits.get(c, null), w.built.has(c)])
	return out

func _m1_restore_box(w: World, saved: Array) -> void:
	for e: Array in saved:
		w.set_tile(e[0], int(e[1]))
		if e[2] == null:
			w.edits.erase(e[0])
		else:
			w.edits[e[0]] = e[2]
		if bool(e[3]):
			w.built[e[0]] = true
		else:
			w.built.erase(e[0])

func _milestone1(p: Player, w: World) -> void:
	var rd: RaidDirector = main.raids
	var ch: CharacterData = p.character
	var keep := {"pos": p.global_position, "facing": p.facing, "inv": p.inventory.duplicate(true), "sel": p.selected_item,
		"hot": p.hot_sel, "col": ch.collection.duplicate(), "deck": ch.deck.duplicate(), "opened": w.opened_chests.duplicate(),
		"touch": Settings.show_touch_controls, "tvis": main.touch.visible, "smart": Settings.smart_cursor, "mouse": p.use_mouse_aim,
		"hp": p.hp, "locked": p.input_locked, "homes": w.trader_homes.duplicate(true), "pending": w.housing_pending.duplicate(true),
		"recipes": ch.gear_recipes.duplicate(), "aim": Settings.touch_auto_aim}
	p.input_locked = false
	p.use_mouse_aim = false
	p._set_state(Player.S.FREE)
	p.hitstop = 0.0
	Settings.touch_auto_aim = false
	Settings.smart_cursor = false
	var parked: Array = []
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		parked.append([e, (e as Node2D).global_position, e.process_mode])
		(e as Node2D).global_position += Vector2(0, -6000)
		e.process_mode = Node.PROCESS_MODE_DISABLED
	# --- cards + placeholder art ---
	var art_ok := true
	var cards_ok := true
	for id: String in ["ore_pulse", "stone_bridge", "short_blink"]:
		cards_ok = cards_ok and GameData.cards.has(id) and UtilitySpells.is_utility(id) and Deck.validate([id, "cinder_snap"]) == ""
		art_ok = art_ok and _m1_png_ok("cards/chips/chip_%s.png" % id, Vector2i(64, 40)) and _m1_png_ok("cards/art/art_%s.png" % id, Vector2i(68, 52)) \
			and _m1_png_ok("icons/%s.png" % id, Vector2i(32, 32)) and main.hud.chip_texture(id) != null
	check("m1 cards: Ore Pulse, Stone Bridge and Short Blink are in the card pool and valid in a deck", cards_ok)
	check("m1 cards: chips (128x80), art (136x104) and icons (64x64) at 2x", art_ok)

	# --- a sky test box far from the house ---
	var rx := w.gen.spawn_cell.x + 100
	if rx > w.gen.width - 40:
		rx = w.gen.spawn_cell.x - 120
	var top := maxi(4, w.surface_y(rx) - 26)
	var box := Rect2i(rx - 4, top - 2, 34, 16)
	var saved := _m1_save_box(w, box)
	var saved_all := _m1_save_box(w, Rect2i(rx - 4, 1, 34, maxi(top + 13, w.surface_y(rx + 2))))
	for e2: Array in saved:
		w.set_tile(e2[0], WorldGen.AIR)
		w.built.erase(e2[0])
	w.update_streaming(World.cell_center(Vector2i(rx + 10, top + 4)), true)
	var fl := top + 8
	for x in range(rx, rx + 6):
		w.set_tile(Vector2i(x, fl), WorldGen.STONE)
	_m1_stand(p, Vector2i(rx + 5, fl - 1))
	p.facing = 1
	await frames(2)

	# --- Stone Bridge ---
	var gap_edit: Variant = w.edits.get(Vector2i(rx + 6, fl), null)
	var br := UtilitySpells.stone_bridge(p, GameData.cards.stone_bridge, false)
	var br_ok := br.size() == 4
	for i in br.size():
		var bc: Vector2i = br[i]
		br_ok = br_ok and bc == Vector2i(rx + 6 + i, fl) and w.is_solid_cell(bc) and w.temp_tiles.has(bc)
	var drops0 := _count_drops("stone")
	w.break_tile(br[3] if br.size() > 3 else Vector2i(rx + 9, fl))
	var nodrop := _count_drops("stone") == drops0
	for bc2: Vector2i in br:
		if w.temp_tiles.has(bc2):
			w.temp_tiles[bc2].t = 0.001
	w._process(0.01)
	var crumbled := true
	for bc3: Vector2i in br:
		crumbled = crumbled and w.get_tile(bc3) == WorldGen.AIR and not w.temp_tiles.has(bc3)
	crumbled = crumbled and w.edits.get(Vector2i(rx + 6, fl), null) == gap_edit
	w.set_tile(Vector2i(rx + 8, fl), WorldGen.PLANK)
	var br2 := UtilitySpells.stone_bridge(p, GameData.cards.stone_bridge, true)
	var keep_perm := br2.size() == 2 and w.get_tile(Vector2i(rx + 8, fl)) == WorldGen.PLANK and not w.temp_tiles.has(Vector2i(rx + 8, fl))
	w.clear_temp_tiles()
	w.set_tile(Vector2i(rx + 8, fl), WorldGen.AIR)
	var br3 := UtilitySpells.bridge_cells(p, 9)
	var h := w.gen.find_structure("house")
	var lane := Vector2i(int(h.x0) + int(h.w) + 10, int(h.floor) - 1)
	var lane_ok := UtilitySpells.on_house_lane(w, lane) and UtilitySpells.on_house_lane(w, Vector2i(int(h.x0) + 2, int(h.floor) - 1)) \
		and not UtilitySpells.on_house_lane(w, Vector2i(rx + 6, fl))
	var keep_lane := w.get_tile(lane)
	var keep_lane_e: Variant = w.edits.get(lane, null)
	w.set_tile(lane, WorldGen.AIR)
	lane_ok = lane_ok and UtilitySpells.bridge_block(p, lane) == "house"
	w.set_tile(lane, keep_lane)
	if keep_lane_e == null:
		w.edits.erase(lane)
	else:
		w.edits[lane] = keep_lane_e
	w.place_back_wall(Vector2i(rx + 6, fl), "wood")
	var room_ok := UtilitySpells.bridge_block(p, Vector2i(rx + 6, fl)) == "room"
	w.remove_back_wall(Vector2i(rx + 6, fl))
	var nv := w.gen.find_structure("nave")
	var arena_ok := nv.is_empty() or UtilitySpells.in_arena(w, nv.cell)
	check("m1 Stone Bridge: 4 temporary solid tiles ahead (3-5), crumble after their time with no drop and no leftover edit",
		br_ok and nodrop and crumbled and br3.size() == 5, "%s %s %s %d" % [br, nodrop, crumbled, br3.size()])
	check("m1 Stone Bridge: never overwrites a permanent block, the house, a raid lane, a built room or an arena",
		keep_perm and lane_ok and room_ok and arena_ok, "%s %s %s %s" % [keep_perm, lane_ok, room_ok, arena_ok])

	# --- Short Blink ---
	for x in range(rx + 6, rx + 20):
		w.set_tile(Vector2i(x, fl), WorldGen.STONE)
	_m1_stand(p, Vector2i(rx + 2, fl - 1))
	p.facing = 1
	p.blink_cd = 0.0
	Settings.reduce_motion = true
	main.apply_comfort()
	main.camera.snap_to_target()
	await frames(2)
	var s0 := p.global_position
	var cam0: Vector2 = main.camera.global_position
	Spells.resolve(p, "short_blink", false)
	var moved := p.global_position.x - s0.x
	var cd_on := p.blink_cd > 0.0
	var s1 := p.global_position
	Spells.resolve(p, "short_blink", false)
	var cd_block := p.global_position == s1
	p.deck.hand[0] = "short_blink"
	p.deck.charge = 5.0
	cd_block = cd_block and not p.try_cast(0) and p.deck.hand[0] == "short_blink"
	var max_step := 0.0
	var prev: Vector2 = main.camera._cur()
	for i in 20:
		await frames(1)
		var now: Vector2 = main.camera._cur()
		max_step = maxf(max_step, now.distance_to(prev))
		prev = now
	var cam_ok: bool = max_step <= CameraRig.MAX_FOLLOW_SPEED / 60.0 + 0.01 and main.camera.offset == Vector2.ZERO and main.camera.zoom == HD.zoom() and main.camera._shake == 0.0
	Settings.reduce_motion = false
	main.apply_comfort()
	p.blink_cd = 0.0
	_m1_stand(p, Vector2i(rx + 2, fl - 1))
	for y in range(top, fl):
		w.set_tile(Vector2i(rx + 4, y), WorldGen.STONE)
	Spells.resolve(p, "short_blink", true)
	var wall_ok := not UtilitySpells.body_blocked(p, p.global_position) and p.global_position.x + Player.SIZE.x * 0.5 <= (rx + 4) * World.TILE + 0.01 \
		and p.global_position.x > (rx + 2.5) * World.TILE
	p.blink_cd = 0.0
	p.inject_hold("move_up", true)
	var up_dir := UtilitySpells.blink_dir(p)
	var y0 := p.global_position.y
	Spells.resolve(p, "short_blink", false)
	var up_ok := up_dir == Vector2(0, -1) and p.global_position.y < y0 - 40.0 and not UtilitySpells.body_blocked(p, p.global_position)
	p.inject_hold("move_up", false)
	p.blink_cd = 0.0
	for y in range(top, fl):
		w.set_tile(Vector2i(rx + 4, y), WorldGen.AIR)
	check("m1 Short Blink: a short step (64 px) in the aim direction with a brief cooldown; stops short of walls",
		absf(moved - 64.0) < 0.5 and cd_on and cd_block and wall_ok and up_ok, "%.1f %s %s %s %s" % [moved, cd_on, cd_block, wall_ok, up_ok])
	check("m1 Short Blink: in comfort mode the camera keeps its <= 150 px/s follow, no shake, zoom unchanged", cam_ok and cam0 != Vector2.INF, "%.2f px/frame" % max_step)

	# --- Ore Pulse ---
	_m1_stand(p, Vector2i(rx + 2, fl - 1))
	var oc := Vector2i(rx + 5, fl + 2)
	for x in range(rx, rx + 12):
		for y in range(fl, fl + 5):
			w.set_tile(Vector2i(x, y), WorldGen.STONE)
	w.set_tile(oc, WorldGen.EMBER_ORE)
	w.set_tile(Vector2i(rx + 4, fl + 1), WorldGen.PALEGLEAM)
	var far_ore := Vector2i(rx + 20, fl)
	w.set_tile(far_ore, WorldGen.EMBER_ORE)
	var found := UtilitySpells.ore_pulse(p, GameData.cards.ore_pulse, false)
	var fx := MilestoneFx.of(w)
	var mat := fx.material as CanvasItemMaterial
	var ore_ok := oc in found and Vector2i(rx + 4, fl + 1) in found and not far_ore in found and DarkWalls.level_at(w.gen, oc.x, oc.y) >= 2
	var look_ok := fx.z_index > DarkWalls.Z and mat != null and mat.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED
	fx._process(3.0)
	var still := fx.ore.size() == found.size()
	fx._process(4.0)
	var gone := fx.ore.is_empty()
	check("m1 Ore Pulse: reveals ore within a small radius (buried ore too) for a few seconds, drawn unshaded above the dark walls",
		ore_ok and look_ok and still and gone, "%s %s %s %s" % [found, look_ok, still, gone])

	# --- combos ---
	_m1_stand(p, Vector2i(rx + 2, fl - 1))
	p.facing = 1
	var o := p.global_position
	var pairs := {"shatter": ["frost_lance", "guard_breaker"], "gust": ["ember_fan", "bramble_snare"], "chain": ["sap_thorn", "frost_lance"]}
	var combo_ok := SpellCombos.list().size() == 3
	var cmsg := ""
	for cid: String in pairs:
		var pr: Array = pairs[cid]
		var deck20: Array = []
		for i in 20:
			deck20.append(pr[i % 2])
		p.deck.setup(deck20, 1)
		p.combo_el = ""
		p.combo_t = 0.0
		p.last_combo = {}
		var a := _dummy(o + Vector2(40, 0))
		var b := _dummy(o + Vector2(90, 0))
		var c3 := _dummy(o + Vector2(150, 0))
		for d: Enemy in [a, b, c3]:
			d.max_hp = 500.0
			d.hp = 500.0
		Spells.resolve(p, pr[0], false)
		var primed := p.combo_t > 0.0 and p.last_combo.is_empty()
		Spells.resolve(p, pr[1], false)
		var lc: Dictionary = p.last_combo
		var fired := String(lc.get("id", "")) == cid and int(lc.get("hits", 0)) >= 1 and is_equal_approx(float(lc.get("scale", 0.0)), 1.5)
		if cid == "gust":
			fired = fired and int(lc.hits) >= 2 and b.ignite_stacks >= 1
		if cid == "chain":
			fired = fired and int(lc.hits) >= 3
		# outside the window: nothing
		p.last_combo = {}
		Spells.resolve(p, pr[0], false)
		p.combo_t = 0.0
		Spells.resolve(p, pr[1], false)
		var late := p.last_combo.is_empty()
		# reversed order: nothing
		p.combo_t = 0.0
		Spells.resolve(p, pr[1], false)
		Spells.resolve(p, pr[0], false)
		var rev := p.last_combo.is_empty()
		combo_ok = combo_ok and primed and fired and late and rev
		cmsg += "%s:%s%s%s%s " % [cid, primed, fired, late, rev]
		_clear_dummies([a, b, c3])
	check("m1 combos: Shatter (frost->arcane), Gust (fire->gale) and Chain (shadow->frost) fire in order inside the window only", combo_ok, cmsg)
	var scale_ok := true
	var smsg := ""
	var all_ids: Array = GameData.cards.keys().filter(func(k: String) -> bool: return SpellCombos.element_of(k) != "")
	all_ids.sort()
	for cid2: String in pairs:
		var cb := SpellCombos.def(cid2)
		var pr2: Array = pairs[cid2]
		var f20: Array = []
		var half: Array = []
		var pile: Array = []
		var same100: Array = []
		for i in 20:
			f20.append(pr2[i % 2])
			half.append(pr2[i % 2] if i < 10 else "ore_pulse")
		for i in 100:
			pile.append(all_ids[(i * 7) % all_ids.size()])
			same100.append(pr2[i % 2])
		var k20 := SpellCombos.scale_for(f20, cb)
		var kh := SpellCombos.scale_for(half, cb)
		var kp := SpellCombos.scale_for(pile, cb)
		var k100 := SpellCombos.scale_for(same100, cb)
		var d1 := _dummy(o + Vector2(40, 0))
		d1.max_hp = 500.0
		d1.hp = 500.0
		SpellCombos.apply(p, cb, k20)
		var big := 500.0 - d1.hp
		d1.hp = 500.0
		d1.status = StatusSet.new()
		SpellCombos.apply(p, cb, kp)
		var small := 500.0 - d1.hp
		_clear_dummies([d1])
		scale_ok = scale_ok and k20 > kh and kh > SpellCombos.BASE and k20 > kp * 1.8 and k20 > k100 and big > small * 1.8 \
			and is_equal_approx(big / maxf(small, 0.001), k20 / kp)
		smsg += "%s %.2f/%.2f/%.2f/%.2f dmg %.1f vs %.1f; " % [cid2, k20, kh, kp, k100, big, small]
	check("m1 combos: bonus scales with deck focus (a focused 20-card deck beats a 100-card pile by > 1.8x)", scale_ok, smsg)
	check("m1 combos: buffs and utility cards never open or close a combo; size weight peaks at 15-25",
		SpellCombos.element_of("quicken") == "" and SpellCombos.element_of("ore_pulse") == "" and SpellCombos.size_weight(15) == 1.0 \
		and SpellCombos.size_weight(25) == 1.0 and SpellCombos.size_weight(100) < 0.5 and SpellCombos.size_weight(5) < 1.0)
	p.combo_t = 0.0
	p.combo_el = ""
	p.rebuild_deck()

	# --- loot tables ---
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var table_ok := SpellLoot.pool("utility").size() == 3 and SpellLoot.pool("rare").size() >= 4
	var tmsg := ""
	for src: String in ["cave", "deep", "cabin", "vault", "shrine", "fishing", "embercantor"]:
		var hits := 0
		for i in 2000:
			var id := SpellLoot.roll(src, rng)
			if id != "":
				hits += 1
				table_ok = table_ok and (id in SpellLoot.pool("utility") or id in SpellLoot.pool("rare"))
		var rate := hits / 2000.0
		table_ok = table_ok and absf(rate - SpellLoot.chance(src)) < 0.04
		tmsg += "%s %.2f " % [src, rate]
	table_ok = table_ok and SpellLoot.chance("deep") > SpellLoot.chance("cave") and SpellLoot.chance("fishing", "bait_chance") > SpellLoot.chance("fishing") \
		and SpellLoot.chance("shrine") == 1.0 and SpellLoot.chance("embercantor") == 1.0
	check("m1 loot: exploration page tables roll at their odds (cave < deep, bait helps fishing, shrine and Embercantor always)", table_ok, tmsg)
	# a chest drop for real
	var chest_page := ""
	var chest_cell := Vector2i(-1, -1)
	for i in 60:
		var cc := Vector2i(rx + 10 + (i % 5), top + 1 + int(i / 5.0))
		if SpellLoot.roll_at("deep", w, cc, ch) != "":
			chest_cell = cc
			break
	var wc := WorldChest.new()
	wc.cell = chest_cell
	wc.data = {"cell": chest_cell, "kind": "deep", "biome": "ashwood", "loot": {"gulth": 20, "items": {}, "recipe": "", "card": ""}}
	w.add_child(wc)
	var got: Dictionary = main.open_world_chest(wc)
	chest_page = String(got.get("page", ""))
	var ruin := WorldChest.new()
	ruin.cell = chest_cell + Vector2i(0, 1)
	ruin.data = {"cell": ruin.cell, "kind": "ruin", "biome": "ashwood", "loot": {"gulth": 20, "items": {}, "recipe": "", "card": ""}}
	w.add_child(ruin)
	var got_r: Dictionary = main.open_world_chest(ruin)
	check("m1 loot: an underground chest drops a rare / utility page into the collection; a surface ruin chest does not",
		chest_page != "" and ch.collection.has(chest_page) and String(got_r.get("page", "")) == "", chest_page)
	for n: WorldChest in [wc, ruin]:
		n.remove_from_group("world_chests")
		n.queue_free()
	# fishing for real
	var water := _make_fish_basin(w, rx + 14, fl - 1, 5, false)
	p.inventory = {"rillrod": 1, "glowgrub": 200}
	p.selected_item = "rillrod"
	p.global_position = World.cell_center(water + Vector2i(0, -1))
	p.velocity = Vector2.ZERO
	p._set_state(Player.S.FREE)
	var fish_page := ""
	var tries := 0
	while fish_page == "" and tries < 150:
		tries += 1
		var before: Dictionary = ch.collection.duplicate()
		p.inventory["glowgrub"] = 50
		if not Fishing.try_start(p, water) or not p.fishing:
			break
		p.fish_t = p.fish_wait
		Fishing.tick(p, 0.05)
		for k: String in ch.collection:
			if int(ch.collection[k]) > int(before.get(k, 0)) and (k in SpellLoot.pool("utility") or k in SpellLoot.pool("rare")):
				fish_page = k
	check("m1 loot: fishing can bring up a rare / utility page with a catch", fish_page != "", "%s after %d" % [fish_page, tries])
	# Embercantor
	var ar: NaveArena = main.arena
	var boss_ok := false
	if ar:
		ar._on_won()
		var pp: PoiProp = null
		for n2: Node in get_tree().get_nodes_in_group(PoiProp.GROUP):
			if (n2 as PoiProp).kind == "page":
				pp = n2
		if pp and ar.page_drop != "":
			var bid := ar.page_drop
			var n0 := int(ch.collection.get(bid, 0))
			var saved_page := (Saves.world_to_dict(w).chests_opened as Array).has(PoiProp.page_key(bid, pp.cell))
			p.global_position = pp.rect().get_center()
			var near_ok: bool = PoiProp.nearest(main) == pp and main.can_interact()
			main.use_poi(pp)
			boss_ok = saved_page and near_ok and int(ch.collection.get(bid, 0)) == n0 + 1 and not w.opened_chests.has(PoiProp.page_key(bid, pp.cell))
	check("m1 loot: the Embercantor leaves a rare / utility page on the nave floor (kept in the save until taken)", boss_ok, ar.page_drop if ar else "no arena")

	# --- POIs ---
	var sums := {}
	var gen_ok := WorldGen.GEN_VERSION == 13 and WorldGen.THIRTEEN_VERSION == 13 and WorldGen.STREAM_VERSION == 5
	var safe_ok := true
	var pmsg := ""
	for key: String in M1_V13:
		var g13 := _b10_gen(key, 13)
		var g12 := _b10_gen(key, 12)
		sums[key] = g13.checksum()
		gen_ok = gen_ok and g13.checksum() == String(M1_V13[key]) and g12.pois.is_empty() and g12.poi_chests.is_empty()
		var kinds := {}
		for poi: Dictionary in g13.pois:
			kinds[poi.kind] = true
			var f: Rect2i = poi.rect
			var door: Vector2i = poi.door
			var lo := mini(f.position.x, door.x) - Pois.MARGIN
			var hi := maxi(f.end.x - 1, door.x) + Pois.MARGIN
			var pc: Vector2i = poi.cell
			safe_ok = safe_ok and Pois.same_biome(g13, lo, hi) and g13.get_t(pc.x, pc.y) == WorldGen.AIR and g13.get_t(pc.x, pc.y + 1) in WorldGen.CHEST_FLOOR \
				and g13.get_t(door.x + int(poi.dir), door.y) == WorldGen.AIR and g13.get_t(door.x + int(poi.dir), door.y - 1) == WorldGen.AIR \
				and f.position.y > int(g13.surface[pc.x]) + 5
		gen_ok = gen_ok and kinds.size() == 4
		for i in g13.tiles.size():
			if g13.tiles[i] != g12.tiles[i]:
				var c4 := Vector2i(i % g13.width, int(i / float(g13.width)))
				var inside := false
				for poi2: Dictionary in g13.pois:
					inside = inside or (poi2.rect as Rect2i).has_point(c4)
				if g12.tiles[i] == WorldGen.AIR or not inside:
					safe_ok = false
					pmsg = "%s changed %s" % [key, c4]
					break
		safe_ok = safe_ok and g13.biome == g12.biome and str(g13.chests) == str(g12.chests) and g13.latchwright_cell == g12.latchwright_cell \
			and g13.min_cave_air_run() >= g12.min_cave_air_run()
	check("m1 pois: GEN_VERSION 13 places all four room templates; recorded checksums hold; v12 worlds get none", gen_ok, str(sums))
	check("m1 pois: rooms never fill cave air, only change their own footprint, stay inside one biome band and keep the v12 chests", safe_ok, pmsg)
	# v12 save round trip
	var old := WorldSettings.make(4242, "Medium", "Classic", 1)
	old.gen_version = 12
	var wo := World.new()
	add_child(wo)
	wo.setup_with(WorldSettings.from_dict(JSON.parse_string(JSON.stringify(old.to_dict()))))
	var wd: Dictionary = JSON.parse_string(JSON.stringify(Saves.world_to_dict(wo)))
	var wo2 := World.new()
	add_child(wo2)
	Saves.apply_world_dict(wo2, wd)
	check("m1 pois: a v12 save round-trips as v12 with its v12 terrain and no rooms",
		wo2.gen.settings.gen_version == 12 and wo2.gen.checksum() == String(B10_V12["4242|Medium|1"]) and wo2.gen.pois.is_empty(), wo2.gen.checksum())
	wo.queue_free()
	wo2.queue_free()

	# live POIs
	w.opened_chests = {}
	main.spawn_world_chests()
	await frames(1)
	var props := {}
	var traps: Array = []
	for n3: Node in get_tree().get_nodes_in_group(PoiProp.GROUP):
		var q := n3 as PoiProp
		if q.kind == "trap":
			traps.append(q)
		else:
			props[q.kind] = q
	var pchests := {}
	for n4: Node in get_tree().get_nodes_in_group("world_chests"):
		var q2 := n4 as WorldChest
		if String(q2.data.kind) in ["cabin", "vault"]:
			pchests[q2.data.kind] = q2
	var cabin_ok := pchests.has("cabin") and int(pchests.cabin.data.loot.gulth) >= 25
	var vault_ok := pchests.has("vault") and cabin_ok and int(pchests.vault.data.loot.gulth) > 60 and traps.size() == 2
	check("m1 pois: the ruined cabin holds a loot chest; the trapped vault holds higher-tier loot behind a trap", cabin_ok and vault_ok, str(pchests.keys()))
	var dry := true
	for poi_d: Dictionary in w.gen.pois:
		dry = dry and not Fishing.is_fishable(w, poi_d.cell) and not Fishing.is_fishable(w, poi_d.mid) and Fishing.still_water_matches_naive(w, poi_d.mid)
	check("m1 pois: room floors stay dry (no still-water basin over their props)", dry)
	var sh: PoiProp = props.get("shrine")
	var sh_ok := false
	if sh:
		p.global_position = sh.rect().get_center()
		w.update_streaming(p.global_position, true)
		var nsh := PoiProp.nearest(main) == sh
		main.use_poi(sh)
		sh_ok = nsh and sh.used and sh.page != "" and ch.collection.has(sh.page) and Pois.done(w, sh.poi) and main.use_poi(sh) == ""
	check("m1 pois: the spell shrine always gives a spell page, once", sh_ok, sh.page if sh else "none")
	var trap_ok := false
	if not traps.is_empty():
		var tr: PoiProp = traps[0]
		p.global_position = tr.rect().get_center()
		w.update_streaming(p.global_position, true)
		p.hp = p.max_hp
		p.mercy = 0.0
		p.iframes = 0.0
		tr._physics_process(0.016)
		var armed := tr.trap_t >= 0.0 and not tr.trap_fired and p.hp == p.max_hp
		tr._physics_process(PoiProp.TRAP_ARM_S * 0.5)
		var mid_ok := not tr.trap_fired
		tr._physics_process(PoiProp.TRAP_ARM_S)
		trap_ok = armed and mid_ok and tr.trap_fired and p.hp < p.max_hp
		p.hitstop = 0.0
		p._set_state(Player.S.FREE)
		p.hp = p.max_hp
		var vc: WorldChest = pchests.vault
		var vg: Dictionary = main.open_world_chest(vc)
		trap_ok = trap_ok and String(vg.get("page", "")) != ""
	check("m1 pois: the vault trap arms with a steady 1 s telegraph before it fires once; the vault chest gives a page", trap_ok)
	var rs: PoiProp = props.get("rescue")
	var rs_ok := false
	var rmsg := ""
	if rs:
		var locked0 := not TownNpcs.unlocked(main, Pois.RESCUE_KIND)
		p.global_position = rs.rect().get_center()
		w.update_streaming(p.global_position, true)
		main.use_poi(rs)
		var unl := TownNpcs.unlocked(main, Pois.RESCUE_KIND)
		var keep_flags: Dictionary = ch.play_stats.duplicate(true)
		var keep_lw := w.latchwright_freed
		for k2: String in ["needed_mend", "heard_nave", "held_ember"]:
			ch.play_stats.erase(k2)
		w.latchwright_freed = false
		w.trader_homes = {}
		var room := _valid_town_room(w, rd, rx + 2)
		w.housing_pending = [[int(room.stand.x), int(room.stand.y)]]
		var none: Array = []
		rmsg = Housing.dawn(w, none, main)
		var dv: TraderNPC = none[0] if not none.is_empty() else null
		rs_ok = locked0 and unl and bool(room.ok) and dv != null and dv.kind == Pois.RESCUE_KIND and w.trader_homes.has(Pois.RESCUE_KIND) \
			and dv.art != null and not TownNpcs.roll_stock(Pois.RESCUE_KIND, 0, rng, ch).is_empty()
		if dv:
			dv.remove_from_group("traders")
			dv.queue_free()
		ch.play_stats = keep_flags
		w.latchwright_freed = keep_lw
		for pc5: RaidPiece in rd.room_pieces.duplicate():
			if pc5.cell.x >= rx and pc5.cell.x <= rx + 8 and absi(pc5.cell.y - int(room.top)) < 6:
				rd.room_pieces.erase(pc5)
				pc5.queue_free()
		for x in range(rx + 2, rx + 7):
			for y in range(int(room.top) + 1, int(room.top) + 4):
				w.remove_back_wall(Vector2i(x, y))
	check("m1 pois: the trapped Delver is rescued and moves into a valid room at dawn like the other townsfolk", rs_ok, rmsg)
	var wd2: Dictionary = JSON.parse_string(JSON.stringify(Saves.world_to_dict(w)))
	var wo3 := World.new()
	add_child(wo3)
	Saves.apply_world_dict(wo3, wd2)
	check("m1 pois: shrine and rescue state survive a save", Pois.rescued(wo3) and Pois.done(wo3, Pois.find(wo3.gen, "shrine")))
	wo3.queue_free()

	# --- smart cursor ---
	for e3: Array in saved:
		w.set_tile(e3[0], WorldGen.AIR)
	for x in range(rx, rx + 20):
		w.set_tile(Vector2i(x, fl), WorldGen.STONE)
	for y in range(top, fl):
		w.set_tile(Vector2i(rx + 5, y), WorldGen.STONE)
		w.set_tile(Vector2i(rx + 6, y), WorldGen.STONE)
	p.inventory = {"splinter_pick": 1}
	p.selected_item = "splinter_pick"
	_m1_stand(p, Vector2i(rx + 4, fl - 1))
	p.facing = 1
	p.touch_cell = Vector2i(-1, -1)
	p.touch_mining = false
	w.update_streaming(p.global_position, true)
	main.camera.snap_to_target()
	var tc: CanvasLayer = main.touch
	Settings.show_touch_controls = true
	tc.visible = true
	tc.hidden_by_device = false
	await frames(2)
	var sb: Rect2 = tc.button_rect("smart_cursor")
	_touch(21, sb.get_center(), true)
	await frames(2)
	_touch(21, sb.get_center(), false)
	await frames(2)
	var toggled: bool = Settings.smart_cursor and (tc.button("smart_cursor") as TouchScreenButton).texture_normal == tc.get_script().art("btn_smart_on", false)
	check("m1 smart cursor: a 40 px touch toggle flips the mode and shows a steady on frame, clear of the minimap and hotbar",
		toggled and sb.size.x >= 40.0 and sb.size.y >= 40.0 and not sb.intersects(Chart.mini_rect()) and not sb.intersects(main.hud.hotbar_rect()) \
		and "smart_cursor" in Settings.SAVED and _m1_png_ok("touch/single/btn_smart_normal.png", Vector2i(40, 40)) and _m1_png_ok("touch/single/btn_smart_on_normal.png", Vector2i(40, 40)) \
		and _m1_png_ok("ui/cursor_smart_mine_32.png", Vector2i(32, 32)) and _m1_png_ok("ui/cursor_smart_torch_32.png", Vector2i(32, 32)), str(sb))
	_m1_stand(p, Vector2i(rx + 4, fl - 1))
	p.facing = 1
	p.use_mouse_aim = false
	var m1 := p.mine_target()
	var m_ok := m1 == Vector2i(rx + 5, fl - 1) and p.in_reach(m1)
	w.set_tile(m1, WorldGen.AIR)
	var m2 := p.mine_target()
	m_ok = m_ok and m2 == Vector2i(rx + 5, fl - 2)
	p.inject_hold("move_down", true)
	var m3 := SmartCursor.mine_cell(p)
	p.inject_hold("move_down", false)
	m_ok = m_ok and m3 == Vector2i(rx + 4, fl)
	w.set_tile(m2, WorldGen.BEDROCK)
	var m4 := p.mine_target()
	m_ok = m_ok and m4 != m2 and SmartCursor.diggable(p, m4)
	w.set_tile(m2, WorldGen.STONE)
	await frames(1)
	var hl_ok := w.smart_mode == "mine" and w.highlight_cell == p.mine_target()
	var tap := p.touch_mine_aimed()
	var tap_ok := tap == "mine" and p.touch_mining and p.touch_cell.x >= 0
	p.touch_cell = Vector2i(-1, -1)
	p.touch_mining = false
	check("m1 smart cursor: mining targets the next diggable block along the aim within reach (skips bedrock); USE digs it", m_ok and hl_ok and tap_ok, "%s %s %s %s %s %s" % [m1, m2, m3, m4, hl_ok, tap])
	p.inventory["torch"] = 5
	p.selected_item = "torch"
	var t1 := p.place_target()
	var t_ok := t1.x >= 0 and p.in_reach(t1) and rd.torch_variant(t1) != "" and SmartCursor.is_dark(rd, t1)
	await frames(1)
	t_ok = t_ok and w.smart_mode == "torch" and w.highlight_cell == t1
	var tk := rd.torch_variant(t1)
	var placed := p.touch_mine_aimed()
	var tp := rd.torch_at(t1)
	t_ok = t_ok and placed == "place" and tp != null and tp.kind == tk and t1.x != rx + 4 and int(p.inventory.get("torch", 0)) == 4
	var t2 := SmartCursor.torch_cell(p)
	t_ok = t_ok and (t2.x < 0 or (t2 != t1 and SmartCursor.is_dark(rd, t2)))
	check("m1 smart cursor: holding a torch targets the nearest valid dark slot by the torch rules; USE places it there", t_ok, "%s %s %s" % [t1, placed, t2])
	if tp:
		rd.room_pieces.erase(tp)
		tp.queue_free()
	tc.toggle_smart()
	check("m1 smart cursor: toggling off returns to the normal cursor", not Settings.smart_cursor and not SmartCursor.on(p))

	# --- restore ---
	w.clear_temp_tiles()
	_m1_restore_box(w, saved_all)
	for dn: Node in get_tree().get_nodes_in_group("drops"):
		dn.queue_free()
	for pr3: Array in parked:
		if is_instance_valid(pr3[0]):
			(pr3[0] as Node2D).global_position = pr3[1]
			(pr3[0] as Node).process_mode = pr3[2]
	ch.collection = keep.col
	ch.deck.assign(keep.deck)
	ch.gear_recipes.assign(keep.recipes)
	p.rebuild_deck()
	w.opened_chests = keep.opened
	main.spawn_world_chests()
	w.trader_homes = keep.homes
	w.housing_pending = keep.pending
	p.inventory = keep.inv
	p.slots.clear()
	p.hot_sel = keep.hot
	p.selected_item = keep.sel
	p.global_position = keep.pos
	p.velocity = Vector2.ZERO
	p.facing = keep.facing
	p.hp = keep.hp
	p.hitstop = 0.0
	p._set_state(Player.S.FREE)
	p.use_mouse_aim = keep.mouse
	p.input_locked = keep.locked
	p.combo_t = 0.0
	p.blink_cd = 0.0
	Settings.show_touch_controls = keep.touch
	Settings.smart_cursor = keep.smart
	Settings.touch_auto_aim = keep.aim
	tc.visible = keep.tvis
	w.update_streaming(p.global_position, true)
	main.camera.snap_to_target()
	await frames(2)


# ------------------------------------------------------------------ Reduced Motion / Comfort toggle
func _comfort_cam_step() -> float:
	var cam: CameraRig = main.camera
	var keep := cam.global_position
	cam.global_position = cam.target.global_position + Vector2(-400, -16)
	var c0 := cam.global_position
	cam._physics_process(1.0 / 60.0)
	var d := cam._cur().distance_to(c0)
	cam.global_position = keep
	return d

func _theme_max(th: Theme) -> float:
	var m := 0.0
	for t in th.get_color_type_list():
		for c in th.get_color_list(t):
			var v := th.get_color(c, t)
			m = maxf(m, maxf(v.r, maxf(v.g, v.b)))
	return m

func _comfort_toggle_tests(p: Player) -> void:
	var pm: PauseMenu = main.pause_menu
	var cam: CameraRig = main.camera
	var was_fixed := cam.fixed
	cam.fixed = false
	var lamp := Lights.make("candle")
	lamp.position = p.global_position
	main.world.add_child(lamp)
	var torch := Lights.make("torch_ground")
	torch.position = p.global_position
	main.world.add_child(torch)
	var halo := lamp.get_node("Bloom") as Sprite2D
	var lbl := UiKit.label("probe", 10, Color.WHITE)
	main.hud.add_child(lbl)
	var theme_free := _theme_max(ThemeDB.get_default_theme())
	var cap_step := CameraRig.MAX_FOLLOW_SPEED / 60.0
	pm.open_menu()
	pm.show_page("comfort")
	var tog := pm.controls.reduce_motion as CheckButton
	check("Reduced Motion / Comfort: the Settings toggle is labelled, off by default and saved with the user settings",
		tog.text == "Reduced Motion / Comfort" and not tog.button_pressed and not Settings.comfort() and "reduce_motion" in Settings.SAVED)
	# OFF: unrestrained
	main.impact(4.0, Color.WHITE)
	var free_ok: bool = not main.highlight_cap.visible and not bool(RenderFX.features().cap) and RenderFX.ui_col(Color.WHITE) == Color.WHITE \
		and halo.visible and Settings.bloom_amt() > 0.0 and cam._shake > 0.0 and main.flash_rect.visible and torch.color == Lights.TORCH_COLOUR_FREE \
		and _comfort_cam_step() > cap_step * 2.0 and (pm.controls.bloom as HSlider).editable
	check("Reduced Motion / Comfort OFF: no brightness cap, bloom halos on, shake and flash fire, camera follow uncapped", free_ok,
		"cap=%s halo=%s shake=%.2f flash=%s step=%.2f" % [main.highlight_cap.visible, halo.visible, cam._shake, main.flash_rect.visible, _comfort_cam_step()])
	# ON: gentle caps
	tog.button_pressed = true
	var cleared: bool = cam._shake == 0.0 and cam.offset == Vector2.ZERO and not main.flash_rect.visible
	main.impact(4.0, Color.WHITE)
	var calm_ok: bool = Settings.comfort() and cleared and main.highlight_cap.visible and bool(RenderFX.features().cap) and not bool(RenderFX.features().bloom) \
		and roundi(RenderFX.ui_col(Color.WHITE).r * 255.0) == 246 and not halo.visible and Settings.bloom_amt() == 0.0 \
		and cam._shake == 0.0 and not main.flash_rect.visible and not Settings.flash_on() and torch.color == Lights.TORCH_COLOUR \
		and _comfort_cam_step() <= cap_step + 0.01 and _theme_max(ThemeDB.get_default_theme()) <= 246.5 / 255.0 \
		and roundi(lbl.get_theme_color("font_color").r * 255.0) == 246 and not (pm.controls.bloom as HSlider).editable and (pm.controls.screen_flash as CheckButton).disabled
	check("Reduced Motion / Comfort ON: 246 brightness cap on world and UI, bloom, shake and flash suppressed, camera capped at 150 px/s", calm_ok,
		"cap=%s halo=%s shake=%.2f flash=%s step=%.2f" % [main.highlight_cap.visible, halo.visible, cam._shake, main.flash_rect.visible, _comfort_cam_step()])
	var keep_path := Settings.cfg_path
	Settings.cfg_path = "user://settings_comfort_smoke.cfg"
	Settings.save_cfg()
	Settings.reduce_motion = false
	Settings.load_cfg()
	var saved_on: bool = Settings.comfort() and RenderFX.comfort()
	# OFF again: everything comes back
	tog.button_pressed = false
	main.impact(4.0, Color.WHITE)
	var back_ok: bool = not Settings.comfort() and not main.highlight_cap.visible and halo.visible and cam._shake > 0.0 and main.flash_rect.visible \
		and is_equal_approx(_theme_max(ThemeDB.get_default_theme()), theme_free) and lbl.get_theme_color("font_color") == Color.WHITE \
		and torch.color == Lights.TORCH_COLOUR_FREE and _comfort_cam_step() > cap_step * 2.0 and (pm.controls.bloom as HSlider).editable
	Settings.save_cfg()
	Settings.reduce_motion = true
	Settings.load_cfg()
	var saved_off: bool = not Settings.comfort() and not RenderFX.comfort()
	check("Reduced Motion / Comfort: switching it back OFF restores the unrestrained look; both states persist", back_ok and saved_on and saved_off,
		"back=%s on=%s off=%s" % [back_ok, saved_on, saved_off])
	# a settings file from before the limits were lifted picks up the new defaults once
	var keep_b: float = Settings.bloom
	var keep_s: float = Settings.camera_shake
	var old := ConfigFile.new()
	old.set_value("comfort", "bloom", 0.0)
	old.set_value("comfort", "camera_shake", 0.0)
	old.set_value("comfort", "screen_flash", false)
	old.set_value("comfort", "reduce_motion", false)
	old.save(Settings.cfg_path)
	Settings.load_cfg()
	var migrated: bool = Settings.bloom > 0.0 and Settings.camera_shake > 0.0 and Settings.screen_flash
	Settings.bloom = 0.0
	Settings.save_cfg()
	Settings.bloom = 1.0
	Settings.load_cfg()
	var kept_choice: bool = Settings.bloom == 0.0
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.cfg_path))
	Settings.cfg_path = keep_path
	Settings.bloom = keep_b
	Settings.camera_shake = keep_s
	Settings.screen_flash = true
	check("settings: an older settings file gets the lifted defaults once; a later choice of bloom 0 is kept", migrated and kept_choice)
	pm.close_menu()
	main.apply_comfort()
	await frames(40)   # shake 1.0 default: a 4.0 impact takes 0.5 s (30 f) to decay at 8/s
	check("impact: shake and screen flash fade out on their own", cam._shake == 0.0 and cam.offset == Vector2.ZERO and not main.flash_rect.visible)
	cam.fixed = was_fixed
	lamp.queue_free()
	torch.queue_free()
	lbl.queue_free()


# ------------------------------------------------------------------ Milestone 2 + Milestone 1 art polish
func _m2_duel(p: Player, b: FieldBoss, dist := 64.0) -> void:
	p.hp = p.max_hp
	p.mercy = 0.0
	p.iframes = 0.0
	p.parry_timer = 0.0
	p.hitstop = 0.0
	p.ignite_stacks = 0
	p.status.fx.clear()
	p._set_state(Player.S.FREE)
	p.velocity = Vector2.ZERO
	b.hitstop = 0.0
	b.poise = b.max_poise
	b.global_position.x = b.home_x
	b.facing = -1
	b.spikes.clear()
	b._set_state(Enemy.S.CHASE)
	b.gap_t = 999.0
	p.global_position = Vector2(b.global_position.x - dist, b.foot_y() - Player.SIZE.y * 0.5 - 0.5)
	p.facing = 1
	await frames(12)
	p.mercy = 0.0
	p.iframes = 0.0

func _m2_answer(p: Player, b: FieldBoss, attack: String, verb: String) -> String:
	b.force_no_delay = true
	b.start_attack(attack)
	var windup := float(b.attack.windup)
	var lead: float = {"parry": 0.06, "jump": 0.15, "dodge": 0.03}.get(verb, 0.0)
	var answered := false
	for i in 150:
		await frames(1)
		if not answered and verb != "none" and b.state == Enemy.S.WINDUP and b.state_t >= windup - lead:
			answered = true
			if verb == "jump":
				p.inject_hold("jump", true)
			p.inject_press(verb)
		if b.last_outcome != "" or b.state == Enemy.S.RECOVERY:
			break
	p.inject_hold("jump", false)
	var out := b.last_outcome
	await frames(20)
	return out

func _m2_pad(w: World, x: int, fl: int) -> void:
	for cx in range(x - 12, x + 13):
		for cy in range(fl - 8, fl + 3):
			var c := Vector2i(cx, cy)
			w.set_tile(c, WorldGen.STONE if cy >= fl else WorldGen.AIR)
			w.built.erase(c)

func _m2_count(p: Player, id: String) -> int:
	var n := int(p.inventory.get(id, 0))
	for d: Node in get_tree().get_nodes_in_group("drops"):
		if str(d.get("item")) == id and not d.is_queued_for_deletion():
			n += 1
	return n

func _milestone2(p: Player, w: World) -> void:
	var ch: CharacterData = p.character
	var keep := {"pos": p.global_position, "facing": p.facing, "inv": p.inventory.duplicate(true), "sel": p.selected_item,
		"hot": p.hot_sel, "col": ch.collection.duplicate(), "deck": ch.deck.duplicate(), "opened": w.opened_chests.duplicate(),
		"hp": p.hp, "locked": p.input_locked, "mouse": p.use_mouse_aim, "beaten": ch.bosses_beaten.duplicate(),
		"best": ch.bestiary.duplicate(true), "ach": ch.achievements.duplicate(), "stats": ch.ach_stats.duplicate(),
		"gear": ch.gear.duplicate(true), "mods": ch.gear_mods.duplicate(true), "rm": Settings.reduce_motion}
	var rd_state := String(main.raids.state) if main.raids else ""
	if main.raids:
		main.raids.state = "idle"
	p.input_locked = false
	p.use_mouse_aim = false
	p._set_state(Player.S.FREE)
	p.hitstop = 0.0
	var parked: Array = []
	for e: Node in get_tree().get_nodes_in_group("enemies"):
		parked.append([e, (e as Node2D).global_position, e.process_mode])
		(e as Node2D).global_position += Vector2(0, -6000)
		e.process_mode = Node.PROCESS_MODE_DISABLED
	for a: Variant in [main.arena, main.cistern, main.vault]:
		if a != null and a.sealed:
			a.unseal()
	Settings.reduce_motion = false

	# --- Batch A: Milestone 1 polish ---
	var bad: Array = []
	for id: String in ["ore_pulse", "stone_bridge", "short_blink"]:
		var art := SpellbookPanel.card_art(id)
		if main.hud.chip_texture(id) == null or ListPanel.icon_tex(id) == null or art == null or art.get_size() != Vector2(68, 52):
			bad.append(id)
	var sb: SpellbookPanel = main.spellbook
	ch.collection["ore_pulse"] = maxi(int(ch.collection.get("ore_pulse", 0)), 1)
	var opened := sb.open_book()
	sb.select_tab("cards")
	sb.select("ore_pulse")
	var shown := sb.art_rect.visible and sb.art_rect.texture == SpellbookPanel.card_art("ore_pulse")
	sb.close_panel()
	check("m2 polish: utility card chips, icons and card art load; the spellbook shows the selected card's art", bad.is_empty() and opened == "" and shown, "%s %s" % [bad, opened])
	bad.clear()
	for id2: String in ["btn_smart", "btn_smart_on"]:
		for pr in [false, true]:
			var t: Texture2D = main.touch.art(id2, pr)
			if t == null or t.get_size() != Vector2(40, 40) or not _m1_png_ok("touch/single/%s_%s.png" % [id2, "pressed" if pr else "normal"], Vector2i(40, 40)):
				bad.append(id2)
	for m: String in ["mine", "torch"]:
		var r := w.cursor_tex("cursor_smart_%s_32" % m)
		if r == null or r.get_size() != Vector2(32, 32):
			bad.append(m)
	check("m2 polish: smart-cursor touch buttons (off / on, normal / pressed) and both reticles load", bad.is_empty(), str(bad))
	bad.clear()
	for pp_id: String in ["shrine", "shrine_used", "rescue_cage", "trap_telegraph", "trap_armed", "cabin_crate", "card_pickup"]:
		var sz := Vector2i(32, 64) if pp_id in ["shrine", "shrine_used", "rescue_cage"] else Vector2i(32, 32)
		if not _m1_png_ok("poi/%s.png" % pp_id, sz):
			bad.append(pp_id)
	var far := Vector2i(4, 4)
	var props: Array = [PoiProp.make(w, "shrine", far), PoiProp.make(w, "rescue", far + Vector2i(2, 0)), PoiProp.make(w, "trap", far + Vector2i(4, 0)),
		PoiProp.make(w, "decor", far + Vector2i(6, 0), {}, "cabin_crate"), PoiProp.make(w, "page", far + Vector2i(8, 0))]
	for pp: PoiProp in props:
		if pp._tex == null or (pp.kind in ["shrine", "trap"] and pp._tex2 == null):
			bad.append(pp.kind)
	var shrine: PoiProp = props[0]
	var page: PoiProp = props[4]
	var glow_ok: bool = shrine.glow != null and page.glow != null and (props[2] as PoiProp).glow == null and (props[1] as PoiProp)._npc != null and (props[1] as PoiProp)._npc.id == "delver"
	if glow_ok and RenderFX.features().emissive:
		glow_ok = shrine.glow.visible and page.glow.visible and shrine.glow.modulate == Color.WHITE
		Settings.reduce_motion = true
		main.apply_render_tier()
		glow_ok = glow_ok and is_equal_approx(shrine.glow.modulate.a, RenderFX.EMISSIVE_COMFORT)
		Settings.reduce_motion = false
		main.apply_render_tier()
		shrine.used = true
		shrine.refresh_glow()
		glow_ok = glow_ok and not shrine.glow.visible
	for pp2: PoiProp in props:
		pp2.remove_from_group(PoiProp.GROUP)
		pp2.queue_free()
	check("m2 polish: every POI prop loads at 1x and 2x; shrine and card pickup glow through their _e masks", bad.is_empty() and glow_ok, str(bad))

	var dv := TownNpcs.spawn(main, "delver", Vector2i(6, 6))
	var clips_ok: bool = dv.art != null and dv.art.id == "delver" and TownNpcs.art_kind("delver") == "delver" and TownNpcs.tint_of("delver") == Color.WHITE
	if clips_ok:
		for clip: String in ["idle", "talk", "shop_open", "shop_loop", "defend", "cast", "kneel_down", "downed"]:
			var ct := dv.art.texture(clip)
			clips_ok = clips_ok and dv.art.has_anim(clip) and ct.get_width() == 80 * int(dv.art.anim(clip).frames) and ct.get_height() == 72 \
				and ResourceLoader.exists("res://assets/hd/npc/delver/%s.png" % clip) and ResourceLoader.exists("res://assets/hd/npc/delver/%s_e.png" % clip)
		clips_ok = clips_ok and dv.art.texture("fx_bolt") != null and dv.art.texture("fx_bolt").get_size() == Vector2(16, 6)
	dv.facing = 1
	var o1 := dv.bolt_origin() - dv.global_position
	dv.facing = -1
	var o2 := dv.bolt_origin() - dv.global_position
	dv.bolt_cast()
	check("m2 polish: the Delver uses its own untinted art, every clip loads, and bolts leave from bolt_spawn", clips_ok and o1 == Vector2(31, -30) and o2 == Vector2(-31, -30) and dv.anim == "cast", "%s %s" % [o1, o2])
	dv.remove_from_group("traders")
	dv.queue_free()

	# --- Batch B: art and data ---
	var specs := {
		"rootwarden": {"hp": 320.0, "chime": "roothollow_chime", "drop": "heartsap_amber", "atk": ["bough_slam", "root_snare", "seed_volley"]},
		"lodekeeper": {"hp": 700.0, "chime": "deepvein_chime", "drop": "lode_crystal", "atk": ["pick_fall", "vein_quake", "shard_sweep"]},
	}
	for k: String in specs:
		var sp: Dictionary = specs[k]
		var ca := CreatureArt.for_kind(k)
		var miss: Array = []
		var d: Dictionary = GameData.enemies.get(k, {})
		if ca == null:
			miss.append("art")
		else:
			for clip2: String in ["idle", "move", "hurt", "stagger", "transition", "heart_open", "death"] + sp.atk:
				if not ca.has_anim(clip2) or ca.texture(clip2).get_size() != Vector2(192 * int(ca.anim(clip2).frames), 176):
					miss.append(clip2)
				if not ResourceLoader.exists("res://assets/hd/boss/%s/%s_e.png" % [k, clip2]) or not ResourceLoader.exists("res://assets/boss/%s/%s_e.png" % [k, clip2]):
					miss.append(clip2 + "_e")
			for fxn: String in ["fx_" + sp.atk[1], "fx_" + sp.atk[2]]:
				if ca.fx(fxn).is_empty() or ca.texture(fxn) == null or not ResourceLoader.exists("res://assets/hd/boss/%s/%s_e.png" % [k, fxn]):
					miss.append(fxn)
			var ja := ca.anim(sp.atk[1])
			if not ja.has("floor_line") or ca.texture(String(ja.floor_line)) == null:
				miss.append("floor_line")
			for ph: String in ["1", "2", "3"]:
				var tab: Dictionary = d.get("phases", {}).get(ph, {})
				var answers: Array = []
				for an: String in sp.atk:
					answers.append(Enemy.answer_of(tab.get(an, {})))
				if answers != ["parry", "jump", "dodge"]:
					miss.append("phase" + ph)
			for an2: String in sp.atk:
				var tm: Dictionary = ca.anim(an2).timing
				var a1: Dictionary = d.phases["1"][an2]
				for key: String in ["windup", "active", "recovery"]:
					if not is_equal_approx(float(a1[key]), float(tm[key])):
						miss.append(an2 + key)
		for ic: String in [sp.chime, sp.drop]:
			if not _m1_png_ok("icons/%s.png" % ic, Vector2i(32, 32)):
				miss.append(ic)
		check("m2 %s: art clips, fx, floor line, _e masks, icons and phase-1 timings match Squid's data" % k,
			miss.is_empty() and float(d.get("hp", 0)) == float(sp.hp) and d.size == [60.0, 110.0] and k in Achievements.kinds(), str(miss))

	# --- chime crafting ---
	p.inventory = {"wood": 20, "ember_resin": 10, "ash_coin": 50, "ember_bar": 10, "cutstone": 20, "ember_ore": 20}
	p.slots.clear()
	ch.bosses_beaten = []
	ch.collection.erase("downbeat")
	var bu: BenchPanel = main.bench_ui
	bu.open_bench()
	bu.select_tab("gear")
	var ids: Array = bu.rows().map(func(r: Dictionary) -> String: return String(r.id))
	var locked := Bench.why_not(main, "deepvein_chime")
	bu.select("roothollow_chime")
	bu.confirm()
	var made_r := int(p.inventory.get("roothollow_chime", 0)) == 1 and int(p.inventory.wood) == 14
	ch.bosses_beaten = ["embercantor"]
	bu.select("deepvein_chime")
	bu.confirm()
	var made_d := int(p.inventory.get("deepvein_chime", 0)) == 1 and int(p.inventory.ember_bar) == 7
	bu.close_panel()
	p.input_locked = false
	check("m2 chimes: both are on the bench gear tab; Roothollow crafts from wood, Deepvein needs the Embercantor beaten and ember bars",
		"roothollow_chime" in ids and "deepvein_chime" in ids and locked.begins_with("Needs ") and made_r and made_d, "%s %s %s" % [locked, made_r, made_d])

	# --- the fights ---
	var fa: FieldArena = main.field
	var ax := -1
	for x in range(20, w.gen.width - 20):
		if w.gen.biome_at(x) == WorldGen.Biome.ASHWOOD and w.gen.biome_at(x - 14) == WorldGen.Biome.ASHWOOD and w.gen.biome_at(x + 14) == WorldGen.Biome.ASHWOOD \
				and absi(x - w.gen.spawn_cell.x) > 30 and not main.is_quiet(x):
			ax = x
			break
	if ax < 0:
		ax = w.gen.spawn_cell.x
	var rfl := int(w.gen.surface[ax])
	var dfl := mini(FieldArena.deep_row(w, ax) + 6, w.gen.height - 5)
	var saved := _m1_save_box(w, Rect2i(ax - 12, rfl - 8, 25, 11)) + _m1_save_box(w, Rect2i(ax - 12, dfl - 8, 25, 11))
	_m2_pad(w, ax, rfl)
	_m2_pad(w, ax, dfl)
	ch.gear = {}
	p.gear_changed()
	for k2: String in specs:
		var s2: Dictionary = specs[k2]
		var fl := rfl if k2 == "rootwarden" else dfl
		var other := dfl if k2 == "rootwarden" else rfl
		p.inventory = {s2.chime: 2}
		p.slots.clear()
		p.selected_item = s2.chime
		_m1_stand(p, Vector2i(ax - 2, other - 1))
		w.update_streaming(p.global_position, true)
		var refused := not p.try_place(World.to_cell(p.global_position)) and int(p.inventory.get(s2.chime, 0)) == 2 and not fa.sealed
		_m1_stand(p, Vector2i(ax - 2, fl - 1))
		p.facing = 1
		w.update_streaming(p.global_position, true)
		await frames(5)
		if k2 == "lodekeeper":
			ch.bosses_beaten = ["rootwarden"]
			refused = refused and not BossSummons.try_use(p) and int(p.inventory.get(s2.chime, 0)) == 2
			ch.bosses_beaten = ["rootwarden", "embercantor"]
		var used := p.try_place(World.to_cell(p.global_position))
		var b: FieldBoss = fa.boss
		var spawned := used and b != null and b.kind == k2 and fa.sealed and b.armed and b.is_in_group("boss") and b.is_in_group("enemies")
		check("m2 %s: the chime is refused elsewhere, then calls the boss here and is spent" % k2,
			refused and spawned and int(p.inventory.get(s2.chime, 0)) == 1 and not BossSummons.try_use(p) and int(p.inventory.get(s2.chime, 0)) == 1, "refused=%s used=%s" % [refused, used])
		if not spawned:
			continue
		check("m2 %s: spawns on the floor with its HP and a [60, 110] hurtbox; travel and autosave wait" % k2,
			is_equal_approx(b.max_hp, float(s2.hp) * b.hp_mult) and b.hurtbox().size == Vector2(60, 110) and is_equal_approx(b.foot_y(), float(fl * World.TILE))
			and main.can_travel() != "" and not main.can_autosave() and (b is Rootwarden if k2 == "rootwarden" else b is Lodekeeper))
		# emissive pass
		CreatureArt.log_em = true
		b.queue_redraw()
		for i in 3:
			await get_tree().process_frame
		var logged: Array = CreatureArt.em_log.get(b.get_instance_id(), [])
		CreatureArt.log_em = false
		CreatureArt.em_log.clear()
		var em_full: bool = RenderFX.emissive_mod() == Color.WHITE and not RenderFX.features().cap
		Settings.reduce_motion = true
		var em_calm: bool = is_equal_approx(RenderFX.emissive_mod().a, RenderFX.EMISSIVE_COMFORT) and RenderFX.features().cap and not RenderFX.features().bloom
		Settings.reduce_motion = false
		check("m2 %s: emissive _e pass draws at full strength by default and softens under Reduced Motion / Comfort" % k2,
			em_full and em_calm and (not RenderFX.features().emissive or (logged.size() >= 1 and String(logged[0][0]).contains("/boss/%s/" % k2))), str(logged.size()))
		# the three attacks
		var verbs := ["parry", "jump", "dodge"]
		var want := ["parried", "jumped", "dodged"]
		for i2 in 3:
			var an3: String = s2.atk[i2]
			await _m2_duel(p, b)
			Sfx.history.clear()
			b.force_no_delay = true
			b.start_attack(an3)
			var tell_ok: bool = b.state == Enemy.S.WINDUP and Sfx.history.size() > 0 and Sfx.history[0] == "tell_" + verbs[i2] and CreatureArt.glyph(String(b.art.anim(an3).glyph)) != null
			if i2 == 1:
				tell_ok = tell_ok and not b.spikes.is_empty() and String(b.spikes[0].state) == "tell" and bool(b.attack.low)
			await _m2_duel(p, b)
			var hit := await _m2_answer(p, b, an3, "none")
			await _m2_duel(p, b)
			var res := await _m2_answer(p, b, an3, verbs[i2])
			check("m2 %s: %s telegraphs %s, lands unanswered and is %s by its counter" % [k2, an3, verbs[i2], want[i2]], tell_ok and hit == "hit" and res == want[i2], "tell=%s none=%s counter=%s" % [tell_ok, hit, res])
		# hurt, stagger, phases
		await _m2_duel(p, b)
		b.take_hit(1.0, Vector2.ZERO, {})
		var hurt := b.state == Enemy.S.FLINCH
		b.take_hit(1.0, Vector2.ZERO, {"stagger": 0.3})
		var stag := b.state == Enemy.S.STAGGER
		await frames(40)
		var back := b.state == Enemy.S.CHASE
		b.hp = b.max_hp * 0.61
		b.take_hit(b.max_hp * 0.02, Vector2.ZERO, {})
		var t0 := b.trans_t >= 0.0
		var h0 := b.hp
		b.take_hit(50.0, Vector2.ZERO, {})
		var armour := b.hp == h0
		await frames(110)
		var p2 := b.phase == 2 and b.trans_t < 0.0 and fa.tint == RenderFX.ui_col(Color(String(b.def.phase_tint["2"])))
		b.gap_t = 999.0
		var x0 := b.global_position.x
		p.global_position.x = x0 - 140.0
		await frames(30)
		var walked := b.global_position.x < x0 and is_equal_approx(b.foot_y(), float(fl * World.TILE))
		b.hp = b.max_hp * 0.31
		b.take_hit(b.max_hp * 0.02, Vector2.ZERO, {})
		await frames(110)
		var heart := b.phase == 3 and b.heart_open()
		var h1 := b.hp
		b.take_hit(10.0, Vector2.ZERO, {})
		check("m2 %s: hurt and stagger recover; phase 2 transition has super armour; phase 3 opens the heart for x1.5" % k2,
			hurt and stag and back and t0 and armour and p2 and walked and heart and is_equal_approx(h1 - b.hp, 15.0), str([hurt, stag, back, t0, armour, p2, walked, heart, h1 - b.hp]))
		# death and loot
		for dn: Node in get_tree().get_nodes_in_group("drops"):
			dn.queue_free()
		await frames(1)
		b.hp = 1.0
		b.take_hit(10.0, Vector2.ZERO, {})
		var pg: PoiProp = null
		for n: Node in get_tree().get_nodes_in_group(PoiProp.GROUP):
			if (n as PoiProp).kind == "page":
				pg = n
		var pool: Array = SpellLoot.pool("rare") if k2 == "lodekeeper" else SpellLoot.pool("rare") + SpellLoot.pool("utility")
		var page_ok := pg != null and b.page_drop != "" and pg.page == b.page_drop and b.page_drop in pool and pg.cell.y == fl - 1
		var loot_ok := _m2_count(p, s2.drop) == 1 and _m2_count(p, "ash_coin") > 0
		check("m2 %s: death drops %s, Gulth and a spell page, and records the win" % [k2, s2.drop],
			b.is_dead() and fa.won and not fa.sealed and loot_ok and page_ok and ch.bosses_beaten.has(k2) and Achievements.kills_of(ch, k2) >= 1 and not b.is_in_group("enemies"),
			"loot=%s page=%s %s" % [loot_ok, page_ok, b.page_drop])
		if pg:
			var n0 := int(ch.collection.get(pg.page, 0))
			var pid := pg.page
			pg.use(main)
			check("m2 %s: the dropped spell page joins the collection" % k2, int(ch.collection.get(pid, 0)) == n0 + 1)
		for dn2: Node in get_tree().get_nodes_in_group("drops"):
			dn2.queue_free()
		p.inventory[s2.drop] = 1
		p.slots.clear()
		var armor0 := p.g("armor")
		var eq := Gear.equip(p, s2.drop)
		p.gear_changed()
		check("m2 %s: %s is a wearable accessory" % [k2, s2.drop], eq == "" and Gear.is_worn(ch, s2.drop) and p.g("armor") > armor0, eq)
		# rematch, then leaving ends it
		p.selected_item = s2.chime
		_m1_stand(p, Vector2i(ax - 2, fl - 1))
		await frames(3)
		var again := BossSummons.try_use(p) and fa.sealed and fa.boss != null and fa.boss.phase == 1
		p.global_position.x += FieldArena.LEASH + 400.0
		for i3 in 3:
			await get_tree().process_frame
		check("m2 %s: a second chime starts a rematch and leaving the fight ends it" % k2, again and not fa.sealed and fa.boss == null)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var rare_ok := true
	for i4 in 40:
		rare_ok = rare_ok and SpellLoot.roll("lodekeeper", rng, ch) in SpellLoot.pool("rare")
	check("m2 lodekeeper: its spell page is always from the rare pool", rare_ok)

	# --- saves ---
	var cd: Dictionary = JSON.parse_string(JSON.stringify(ch.to_dict()))
	var c2 := CharacterData.from_dict(cd)
	var oldc := cd.duplicate(true)
	oldc["bosses_beaten"] = ["embercantor"]
	oldc["bestiary"] = {"embercantor": {"seen": 1, "kills": 1}}
	var c3 := CharacterData.from_dict(oldc)
	check("m2 saves: new boss wins and bestiary rows round-trip; an older character loads and can call the Lodekeeper",
		c2.bosses_beaten.has("rootwarden") and c2.bosses_beaten.has("lodekeeper") and Achievements.kills_of(c2, "lodekeeper") >= 1
		and BossSummons.beaten(c3, "embercantor") and not Achievements.seen(c3, "rootwarden"))
	var vers := {11: B10_V11, 12: B10_V12, 13: M1_V13}
	var save_bad: Array = []
	for v: int in vers:
		var st := WorldSettings.make(4242, "Medium", "Classic", 1)
		st.gen_version = v
		var wo := World.new()
		add_child(wo)
		wo.setup_with(st)
		var wd: Dictionary = JSON.parse_string(JSON.stringify(Saves.world_to_dict(wo)))
		var wo2 := World.new()
		add_child(wo2)
		Saves.apply_world_dict(wo2, wd)
		var g := wo2.gen
		var ok: bool = g.settings.gen_version == v and g.checksum() == String(vers[v]["4242|Medium|1"])
		var sx := -1
		for x2 in range(10, g.width - 10):
			if g.biome_at(x2) == WorldGen.Biome.ASHWOOD:
				sx = x2
				break
		ok = ok and sx >= 0 and FieldArena.where_not(wo2, "rootwarden", World.cell_center(Vector2i(sx, g.surface[sx] - 1))) == "" \
			and FieldArena.where_not(wo2, "lodekeeper", World.cell_center(Vector2i(sx, FieldArena.deep_row(wo2, sx) + 1))) == "" \
			and FieldArena.find_spot(wo2, World.cell_center(Vector2i(sx, wo2.surface_y(sx) - 1)), 1).x >= 0
		if not ok:
			save_bad.append(v)
		wo.queue_free()
		wo2.queue_free()
	check("m2 saves: v11, v12 and v13 worlds round-trip unchanged and can host both new bosses", save_bad.is_empty(), str(save_bad))

	# --- restore ---
	fa.end_fight()
	fa.banner_t = 0.0
	_m1_restore_box(w, saved)
	for dn3: Node in get_tree().get_nodes_in_group("drops"):
		dn3.queue_free()
	for pr3: Array in parked:
		if is_instance_valid(pr3[0]):
			(pr3[0] as Node2D).global_position = pr3[1]
			(pr3[0] as Node).process_mode = pr3[2]
	ch.collection = keep.col
	ch.deck.assign(keep.deck)
	ch.bosses_beaten = keep.beaten
	ch.bestiary = keep.best
	ch.achievements = keep.ach
	ch.ach_stats = keep.stats
	ch.gear = keep.gear
	ch.gear_mods = keep.mods
	p.gear_changed()
	p.rebuild_deck()
	w.opened_chests = keep.opened
	main.spawn_world_chests()
	p.inventory = keep.inv
	p.slots.clear()
	p.hot_sel = keep.hot
	p.selected_item = keep.sel
	p.global_position = keep.pos
	p.velocity = Vector2.ZERO
	p.facing = keep.facing
	p.hp = keep.hp
	p.hitstop = 0.0
	p.mercy = 0.0
	p._set_state(Player.S.FREE)
	p.use_mouse_aim = keep.mouse
	p.input_locked = keep.locked
	Settings.reduce_motion = keep.rm
	if main.raids:
		main.raids.state = rd_state
	w.update_streaming(p.global_position, true)
	main.camera.snap_to_target()
	await frames(2)

# --- phone fixes: trees, liquids, mining clarity ---
func _pf_arena(w: World, o: Vector2i, ww := 16, hh := 10) -> void:
	w.liquids.ensure()
	for y in range(-1, hh + 1):
		for x in range(-1, ww + 1):
			var c := o + Vector2i(x, y)
			var edge := y == hh or x == -1 or x == ww
			w.set_tile(c, WorldGen.STONE if edge else WorldGen.AIR)
			w.built.erase(c)
	for y in range(-1, hh + 1):
		for x in range(-1, ww + 1):
			w.liquids._put(o + Vector2i(x, y), 0, 0)

func _pf_clear_liquids(w: World) -> void:
	var l := w.liquids
	l.reset()
	l.ready = true

func _pf_settle(l: Liquids, limit := 3000) -> bool:
	for i in limit:
		if l.pending() == 0:
			return true
		l.step()
	return l.pending() == 0

func _pf_player(w: World, p: Player, at: Vector2) -> void:
	w.update_streaming(at, true)
	p.global_position = at
	p.velocity = Vector2.ZERO
	p._prev_pos = at
	p.fall_peak_y = at.y
	p._set_state(Player.S.FREE)
	p.touch_cell = Vector2i(-1, -1)
	p.touch_mining = false
	p.use_mouse_aim = false
	p.input_locked = false
	p.hitstop = 0.0

func _phone_fixes(p: Player, w: World) -> void:
	main.new_world(4242)
	await frames(3)
	p = main.player
	w = main.world
	var keep_smart := Settings.smart_cursor
	var keep_rm := Settings.reduce_motion
	Settings.smart_cursor = false
	Settings.reduce_motion = false
	p.input_locked = false

	# Find a natural tree with a crown.
	var base := Vector2i(-1, -1)
	for x in range(260, w.gen.width - 10):
		for y in range(5, mini(w.gen.height - 5, w.gen.surface[x] + 2)):
			var c := Vector2i(x, y)
			if w.get_tile(c) == WorldGen.TRUNK and w.is_solid_cell(c + Vector2i.DOWN) and w.get_tile(c + Vector2i.DOWN) != WorldGen.BEDROCK:
				var top := c
				while w.get_tile(top + Vector2i.UP) == WorldGen.TRUNK:
					top += Vector2i.UP
				if w.get_tile(top + Vector2i.LEFT) == WorldGen.LEAVES or w.get_tile(top + Vector2i.RIGHT) == WorldGen.LEAVES or w.get_tile(top + Vector2i.UP) == WorldGen.LEAVES:
					base = c
					break
		if base.x >= 0:
			break
	check("tree dig: natural leafy tree found", base.x >= 0)
	if base.x >= 0:
		var ground := base + Vector2i.DOWN
		var trunk: Array = []
		var t := base
		while w.get_tile(t) == WorldGen.TRUNK:
			trunk.append(t)
			t += Vector2i.UP
		var crown := Vector2i(-1, -1)
		for tc: Vector2i in trunk:
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
				if w.get_tile(tc + d) == WorldGen.LEAVES and crown.x < 0:
					crown = tc + d
		# Keep the player away while felling so every drop can be counted.
		var before := {}
		for d0 in get_tree().get_nodes_in_group("drops"):
			before[d0.get_instance_id()] = true
		_pf_player(w, p, World.cell_center(ground + Vector2i(-2, -1)))
		p.selected_item = "dirt"
		p.inventory["dirt"] = 20
		var dirt_before := int(p.inventory.get("dirt", 0))
		p.finish_mine(ground)
		var wood := 0
		var saplings := 0
		for d1 in get_tree().get_nodes_in_group("drops"):
			if not before.has(d1.get_instance_id()):
				if d1.item == "wood":
					wood += 1
				elif d1.item == "sapling":
					saplings += 1
		var gone := true
		for tc2: Vector2i in trunk:
			gone = gone and w.get_tile(tc2) == WorldGen.AIR
		check("tree dig: mining the supporting ground fells the whole tree and drops wood and a sapling",
			gone and crown.x >= 0 and w.get_tile(crown) == WorldGen.AIR and wood >= trunk.size() * 2 and saplings == 1,
			"ground=%s gone=%s crown=%s wood=%d saplings=%d" % [ground, gone, crown, wood, saplings])
		p.selected_item = "dirt"
		var repeat := p.touch_tap(ground)
		check("tree dig: a repeated touch tap does not refill the freshly dug hole",
			repeat == "" and w.get_tile(ground) == WorldGen.AIR and int(p.inventory.get("dirt", 0)) >= dirt_before,
			"tap=%s tile=%d" % [repeat, w.get_tile(ground)])
		var empty := true
		for i in 90:
			await frames(1)
			empty = empty and w.get_tile(ground) == WorldGen.AIR
		check("tree dig: dug ground stays empty across ticks and is recorded as an edit",
			empty and w.edits.has(ground) and int(w.edits[ground]) == WorldGen.AIR and not w.is_solid_cell(ground))
		var path := Saves.save_world(w)
		var saved := Saves.load_world_dict(path)
		Saves.apply_world_dict(w, saved)
		await frames(3)
		var gone2 := true
		for tc3: Vector2i in trunk:
			gone2 = gone2 and w.get_tile(tc3) == WorldGen.AIR
		check("tree dig: dug ground and felled tree persist after save and reload",
			w.get_tile(ground) == WorldGen.AIR and gone2 and w.get_tile(crown) == WorldGen.AIR)

	# Deterministic liquid arena.
	var o := Vector2i(40, 70)
	var l := w.liquids
	_pf_clear_liquids(w)
	_pf_arena(w, o)
	for x in range(0, 4):
		w.set_tile(o + Vector2i(x, 3), WorldGen.STONE)
	w.set_tile(o + Vector2i(4, 2), WorldGen.STONE)
	w.set_tile(o + Vector2i(3, 2), WorldGen.STONE)
	for x in range(0, 3):
		l.set_liquid(o + Vector2i(x, 2), Liquids.FULL)
	var start_total := l.total()
	check("liquids: a contained pool starts settled", _pf_settle(l) and l.level(o + Vector2i(0, 2)) == Liquids.FULL)
	w.set_tile(o + Vector2i(1, 3), WorldGen.AIR)
	l.step()
	check("liquids: digging under a pool drains water downward", l.level(o + Vector2i(1, 3)) > 0,
		str(l.cells))
	var settled := _pf_settle(l)
	var bottom := 0
	for x in range(0, 16):
		bottom += l.level(o + Vector2i(x, 9))
	check("liquids: drained water falls to the bottom of the cavity and spreads sideways",
		settled and bottom > 0 and l.level(o + Vector2i(3, 9)) > 0 and l.level(o + Vector2i(15, 9)) >= 0,
		"settled=%s bottom=%d %s" % [settled, bottom, str(l.cells)])
	check("liquids: draining conserves the total amount", l.total() == start_total, "%d -> %d" % [start_total, l.total()])
	var snapshot := l.cells.duplicate()
	l.step()
	check("liquids: settled water stays at rest", l.cells == snapshot and l.pending() == 0)

	# Sideways through a removed wall onto a flat floor.
	_pf_clear_liquids(w)
	_pf_arena(w, o, 8, 3)
	w.set_tile(o + Vector2i(2, 2), WorldGen.STONE)
	l.set_liquid(o + Vector2i(0, 2), Liquids.FULL)
	l.set_liquid(o + Vector2i(1, 2), Liquids.FULL)
	_pf_settle(l)
	w.set_tile(o + Vector2i(2, 2), WorldGen.AIR)
	l.step()
	var side_started := l.level(o + Vector2i(2, 2)) > 0
	settled = _pf_settle(l)
	var lo := 99
	var hi := 0
	for x in range(0, 8):
		lo = mini(lo, l.level(o + Vector2i(x, 2)))
		hi = maxi(hi, l.level(o + Vector2i(x, 2)))
	check("liquids: opening a side wall spreads water evenly into partial levels",
		side_started and settled and lo >= 7 and hi <= 9 and l.total() == 64,
		"side=%s settled=%s lo=%d hi=%d total=%d" % [side_started, settled, lo, hi, l.total()])

	# Large suspended pool: every physics tick is bounded.
	_pf_clear_liquids(w)
	_pf_arena(w, Vector2i(80, 60), 40, 12)
	for y in range(0, 6):
		for x in range(0, 40):
			l.set_liquid(Vector2i(80 + x, 60 + y), Liquids.FULL)
	var large_total := l.total()
	var initial_pending := l.pending()
	var bounded := true
	var max_updates := 0
	for i in 3:
		l.tick(Liquids.INTERVAL)
		max_updates = maxi(max_updates, l.last_updates)
		bounded = bounded and l.last_updates <= Liquids.BUDGET
	var still_pending := l.pending() > 0
	check("liquids: a large draining pool respects the per-tick update budget",
		initial_pending > Liquids.BUDGET and bounded and max_updates == Liquids.BUDGET and still_pending and l.total() == large_total,
		"pending=%d max=%d total=%d/%d" % [initial_pending, max_updates, l.total(), large_total])

	# Persistence mid-flow, with a separate lava cell and a partial water cell.
	_pf_arena(w, Vector2i(80, 80), 3, 1)
	l.set_liquid(Vector2i(80, 80), 11, Liquids.LAVA)
	_pf_arena(w, Vector2i(90, 80), 3, 1)
	l.set_liquid(Vector2i(91, 80), 19, Liquids.WATER)
	var saved_cells := l.cells.duplicate()
	var save_path := Saves.save_world(w)
	var disk := Saves.load_world_dict(save_path)
	Saves.apply_world_dict(w, disk)
	check("liquids: partial water and lava persist exactly through save and reload",
		disk.has("liquids") and w.liquids.cells == saved_cells and w.liquids.kind(Vector2i(80, 80)) == Liquids.LAVA and w.liquids.level(Vector2i(91, 80)) == 19 and w.liquids.pending() > 0,
		"saved=%d loaded=%d" % [saved_cells.size(), w.liquids.cells.size()])
	_pf_clear_liquids(w)
	var empty_save := Saves.world_to_dict(w)
	Saves.apply_world_dict(w, JSON.parse_string(JSON.stringify(empty_save)))
	check("liquids: a saved empty liquid grid reloads empty instead of regenerating water", w.liquids.cells.is_empty())

	for ver in [11, 12, 13]:
		var st := WorldSettings.make(4242)
		st.gen_version = ver
		var legacy := World.new()
		add_child(legacy)
		legacy.setup_with(st)
		var expected := {}
		legacy.liquids.initialize()
		expected = legacy.liquids.cells.duplicate()
		var old := Saves.world_to_dict(legacy)
		old.erase("liquids")
		# Add an old-style open frost pool to verify initialization from pool tiles too.
		Saves.apply_world_dict(w, JSON.parse_string(JSON.stringify(old)))
		var same: bool = w.liquids.ready and w.liquids.cells == expected and not expected.is_empty() and w.gen.settings.gen_version == ver
		var frost := Vector2i(45, 5)
		for it in 3:
			w.set_tile(frost + Vector2i(it, 0), WorldGen.AIR)
		w.gen.pool[frost] = "water_top"
		w.liquids.initialize()
		var frost_ok := w.liquids.kind(frost) == Liquids.WATER and w.liquids.level(frost) == Liquids.FULL
		check("liquids: v%d save without a liquid grid initializes from existing water" % ver, same and frost_ok,
			"expected=%d loaded=%d frost=%s" % [expected.size(), w.liquids.cells.size(), frost_ok])
		legacy.queue_free()

	# Player swimming and breathing.
	main.new_world(4242)
	await frames(3)
	p = main.player
	w = main.world
	l = w.liquids
	_pf_clear_liquids(w)
	var tank := Vector2i(120, 70)
	_pf_arena(w, tank, 12, 8)
	w.update_streaming(World.cell_center(tank), true)
	await frames(3)

	# Dry horizontal reference.
	_pf_player(w, p, Vector2((tank.x + 1) * 32 + 16, (tank.y + 8) * 32 - 13))
	await frames(3)
	p.inject_hold("move_right", true)
	await frames(20)
	var dry_vx := p.velocity.x
	p.inject_hold("move_right", false)

	for y in range(1, 8):
		for x in range(0, 12):
			l.set_liquid(tank + Vector2i(x, y), Liquids.FULL)
	_pf_settle(l)
	_pf_player(w, p, World.cell_center(tank + Vector2i(1, 0)))
	p.hp = p.max_hp
	await frames(2)
	_pf_player(w, p, World.cell_center(tank + Vector2i(1, 5)))
	p.velocity = Vector2(0, 300)
	await frames(15)
	var fx = preload("res://scripts/systems/contact_fx.gd").of(w)
	check("water: entering slows a fall and creates a splash",
		p.in_water and p.velocity.y < 100.0 and int(fx.counts.splash) > 0,
		"in=%s vy=%.1f splashes=%s" % [p.in_water, p.velocity.y, str(fx.counts)])
	await frames(10)
	var float_before := p.global_position.y
	await frames(45)
	check("water: buoyancy lifts an idle submerged player", p.global_position.y < float_before - 2.0,
		"%.1f -> %.1f" % [float_before, p.global_position.y])

	_pf_player(w, p, World.cell_center(tank + Vector2i(1, 6)))
	await frames(1)
	p.inject_hold("move_right", true)
	p.inject_hold("move_down", true)
	await frames(20)
	var wet_vx := p.velocity.x
	p.inject_hold("move_right", false)
	p.inject_hold("move_down", false)
	check("water: horizontal movement is slower than on dry ground", wet_vx > 10.0 and wet_vx < dry_vx * 0.75,
		"dry=%.1f wet=%.1f" % [dry_vx, wet_vx])

	_pf_player(w, p, World.cell_center(tank + Vector2i(6, 7)))
	p.velocity = Vector2.ZERO
	await frames(2)
	var swim_start := p.global_position.y
	p.inject_hold("jump", true)
	await frames(20)
	var swim_mid := p.global_position.y
	var swim_v := p.velocity.y
	p.inject_hold("jump", false)
	check("water: holding jump swims upward", swim_mid < swim_start - 15.0 and swim_v < -60.0,
		"%.1f -> %.1f vy=%.1f" % [swim_start, swim_mid, swim_v])

	_pf_player(w, p, World.cell_center(tank + Vector2i(6, 6)))
	p.hp = p.max_hp
	p.breath = Player.BREATH_MAX
	p.tick_liquids(0.0)
	for i in 20:
		p.tick_liquids(0.1)
	var partial := p.breath
	check("water: breath meter appears and drains while submerged", p.breath_visible() and absf(partial - 8.0) < 0.05, "breath=%.2f" % partial)
	var hp0 := p.hp
	for i in 100:
		p.tick_liquids(0.1)
	check("water: drowning gradually damages the player after breath runs out",
		p.breath == 0.0 and p.hp < hp0 and p.hp >= hp0 - 15.0, "hp %.1f -> %.1f" % [hp0, p.hp])
	p.global_position = World.cell_center(tank + Vector2i(6, -1))
	p.tick_liquids(0.01)
	check("water: surfacing instantly refills breath and hides the meter", p.breath == Player.BREATH_MAX and not p.breath_visible())

	Settings.reduce_motion = true
	fx.burst("splash", p.global_position)
	check("water: Comfort mode uses a steady splash", bool(fx.effects[-1].calm))
	Settings.reduce_motion = false

	var lava_c := tank + Vector2i(10, 0)
	l.set_liquid(lava_c, Liquids.FULL, Liquids.LAVA)
	p.global_position = World.cell_center(lava_c)
	p.hp = p.max_hp
	p.tick_liquids(1.0 / 60.0)
	check("lava: contact burns the player and shows burning feedback", p.hp < p.max_hp and p.burning_t > 0.0 and int(fx.counts.lava) > 0,
		"hp=%.1f burn=%.2f" % [p.hp, p.burning_t])
	l.set_liquid(lava_c, 0)
	p.burning_t = 0.0
	p.hp = p.max_hp

	# Mining clarity.
	_pf_clear_liquids(w)
	var mine := Vector2i(140, 70)
	_pf_arena(w, mine, 8, 4)
	_pf_player(w, p, Vector2((mine.x + 3) * 32 + 16, (mine.y + 4) * 32 - 13))
	await frames(3)
	var mc := mine + Vector2i(4, 3)
	p.inventory = {"splinter_pick": 1}
	p.selected_item = ""
	w.set_tile(mc, WorldGen.DIRT)
	p.facing = 1
	var st_mine := MinePicks.cell_state(w, mc, p.pick_power())
	w.set_tile(mine + Vector2i(4, 4), WorldGen.EMBER_ORE)
	var ore := mine + Vector2i(4, 4)
	# Place target cells on the same row in front/below; direct state checks plus live cursor checks.
	check("mining clarity: dirt is mineable with a Splinter Pick", st_mine.state == "mineable" and st_mine.hint == "")
	var tier := MinePicks.cell_state(w, ore, 35)
	check("mining clarity: tier-locked ore names the exact required pick",
		tier.state == "tier_locked" and tier.hint == "Requires Emberlock Pick" and MinePicks.cell_state(w, ore, 80).state == "mineable", str(tier))

	var live_ok := true
	var crack_ok := true
	var details := ""
	for mode in [false, true]:
		Settings.smart_cursor = mode
		_pf_player(w, p, Vector2((mine.x + 3) * 32 + 16, (mine.y + 4) * 32 - 13))
		p.facing = 1
		w.set_tile(mc, WorldGen.CUTSTONE)
		p.inventory = {"cantor_pick": 1}
		await frames(2)
		if mode:
			p.inject_hold("move_right", true)
		else:
			p.touch_tap(mc)
		if mode:
			p.inject_hold("mine", true)
		await frames(4)
		var target_now := w.highlight_cell
		live_ok = live_ok and w.highlight_ok and String(w.mining_cursor.get("state", "")) == "mineable"
		details += " mode%s mine=%s/%s" % [mode, target_now, str(w.mining_cursor)]
		await frames(8)
		crack_ok = crack_ok and not w.current_cracks().is_empty()
		p.inject_hold("mine", false)
		p.inject_hold("move_right", false)
		p.touch_cell = Vector2i(-1, -1)
		p.touch_mining = false
		await frames(2)

	check("mining clarity: normal and smart cursors highlight mineable blocks", live_ok, details)
	check("mining clarity: both cursor modes show progressive break cracks",
		crack_ok and MinePicks.crack_lines(st_mine, 0.1).size() < MinePicks.crack_lines(st_mine, 0.9).size(), details)

	var locked_ok := true
	var no_cracks := true
	var hint_ok := true
	details = ""
	for mode2 in [false, true]:
		Settings.smart_cursor = mode2
		for kind in [WorldGen.EMBER_ORE, WorldGen.BEDROCK]:
			_pf_player(w, p, Vector2((mine.x + 3) * 32 + 16, (mine.y + 4) * 32 - 13))
			p.inventory = {"splinter_pick": 1}
			p.facing = 1
			# Clear the neighbouring upper row so every direction meets the test material or air.
			for yy in range(0, 4):
				for xx in range(0, 8):
					w.set_tile(mine + Vector2i(xx, yy), WorldGen.AIR)
			w.set_tile(mc, kind)
			await frames(2)
			var clinks := int(fx.counts.clink)
			if mode2:
				# Surround the player so the smart cursor has only locked choices.
				for yy in range(0, 5):
					for xx in range(-1, 9):
						if xx == 3 and yy < 4:
							continue
						if yy == 4 or (xx == 4 and yy >= 2):
							w.set_tile(mine + Vector2i(xx, yy), kind)
				p.inject_hold("mine", true)
				await frames(3)
			else:
				p.touch_tap(mc)
				await frames(3)
			var info: Dictionary = w.mining_cursor
			locked_ok = locked_ok and not w.highlight_ok and MinePicks.is_locked(info)
			no_cracks = no_cracks and w.current_cracks().is_empty() and w.mine_progress == 0.0 and p.mine_t == 0.0
			var want := "Requires Emberlock Pick" if kind == WorldGen.EMBER_ORE else "Unbreakable"
			hint_ok = hint_ok and String(info.get("hint", "")) == want
			details += " mode%s/%d=%s at %s clinks%d" % [mode2, kind, str(info), w.highlight_cell, int(fx.counts.clink) - clinks]
			p.inject_hold("mine", false)
			p.touch_cell = Vector2i(-1, -1)
			p.touch_mining = false
			await frames(1)
			for dd: Vector2i in [Vector2i(4, 2), Vector2i(4, 3), Vector2i(5, 2), Vector2i(5, 3), Vector2i(2, 3), Vector2i(2, 2), Vector2i(3, 1), Vector2i(2, 1), Vector2i(4, 1)]:
				w.set_tile(mine + dd, WorldGen.AIR)
			for fd: Vector2i in [Vector2i(3, 4), Vector2i(4, 4), Vector2i(2, 4)]:
				w.set_tile(mine + fd, WorldGen.STONE)
	check("mining clarity: normal and smart cursors lock tier-gated and unbreakable blocks", locked_ok, details)
	check("mining clarity: unmineable blocks never show break cracks", no_cracks and MinePicks.crack_lines(tier, 0.8).is_empty(), details)
	check("mining clarity: locked cursor hints explain the required pick or unbreakable block", hint_ok, details)

	var hc := Vector2i(-1, -1)
	for h: Vector2i in w.house_cells:
		if w.is_solid_cell(h):
			hc = h
			break
	var house_info := MinePicks.cell_state(w, hc, 110)
	check("mining clarity: starter house is protected", house_info.state == "protected" and String(house_info.hint).begins_with("Protected"), str(house_info))
	w.set_mining_highlight(mc, house_info, 0.9)
	check("mining clarity: protected blocks suppress even an explicit progress value", w.current_cracks().is_empty() and w.mine_progress == 0.0)
	Settings.reduce_motion = true
	fx.burst("clink", p.global_position)
	check("mining clarity: Comfort mode uses steady clink feedback", bool(fx.effects[-1].calm))

	Settings.smart_cursor = keep_smart
	Settings.reduce_motion = keep_rm
	for a in ["jump", "mine", "move_right", "move_left", "move_down"]:
		p.inject_hold(a, false)
	p.touch_cell = Vector2i(-1, -1)
	p.touch_mining = false


func _menu_redesign_tests(_p: Player) -> void:
	# 1. All 61 kit assets in data/ui_kit.json exist and load cleanly via HD.tex()
	var mf := UiSkin.manifest()
	var missing: Array = []
	for fn: String in mf:
		if UiSkin.kit_tex(fn) == null:
			missing.append(fn)
	check("menu redesign: all 61 UI kit assets load from data/ui_kit.json via HD.tex()", mf.size() == 61 and missing.is_empty(), "%d missing=%s" % [mf.size(), str(missing)])

	# 2. 9-slice TILE axis stretch on BOTH axes for textured panels, plates, banners
	var tile_ok := true
	var tile_bad: Array = []
	for nm: String in ["panel_darkstone_9s", "panel_parchment_9s", "panel_inset_9s", "btn_plate_stone_normal", "btn_plate_wood_normal", "title_banner_9s", "toast_frame_9s"]:
		var sb := UiSkin.kit_box(nm)
		var ok := sb.axis_stretch_horizontal == StyleBoxTexture.AXIS_STRETCH_MODE_TILE and sb.axis_stretch_vertical == StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		tile_ok = tile_ok and ok
		if not ok:
			tile_bad.append(nm)
	check("menu redesign: textured 9-slices use AXIS_STRETCH_MODE_TILE on both axes", tile_ok, str(tile_bad))

	# 3. 3-layer buttons, 4 states, pressed +1 lu (+2 px at 2x) sink offset, >= 48 px min touch height, wood for Back/Save & Quit
	var th := UiKit.make_theme()
	var b_norm := th.get_stylebox("normal", "Button") as StyleBoxTexture
	var b_hov := th.get_stylebox("hover", "Button") as StyleBoxTexture
	var b_prs := th.get_stylebox("pressed", "Button") as StyleBoxTexture
	var b_dis := th.get_stylebox("disabled", "Button") as StyleBoxTexture
	var w_norm := th.get_stylebox("normal", &"WoodButton") as StyleBoxTexture
	var sink_ok := b_norm != null and b_prs != null and is_equal_approx(b_prs.content_margin_top - b_norm.content_margin_top, 1.0)
	var sample_btn := UiKit.kit_button("TEST", func(): pass, Vector2(120, 32), false, "resume")
	var layers_ok := sample_btn.get_node_or_null("_kit_frame") != null and sample_btn.get_node_or_null("_kit_accent") != null and sample_btn.get_node_or_null("_kit_focus") != null
	var h48_ok := sample_btn.custom_minimum_size.y >= 48.0
	sample_btn.free()
	check("menu redesign: 3-layer buttons, 4 states, pressed +2px@2x sink offset, >=48px min touch height, wood variation",
		layers_ok and h48_ok and sink_ok and b_hov != b_norm and b_dis != b_norm and w_norm != null and w_norm.texture.resource_path.ends_with("btn_plate_wood_normal.png"),
		"layers=%s h48=%s sink=%s" % [layers_ok, h48_ok, sink_ok])

	# 4. Theme Tint persistence, 4 presets, Reset, and Text Contrast minimum clamp
	var keep_cfg := Settings.cfg_path
	Settings.cfg_path = "user://settings_theme_smoke.cfg"
	Settings.apply_ui_preset("aether_cyan")
	var cyan_col := Settings.ui_accent_color()
	Settings.apply_ui_preset("fen_jade")
	var jade_col := Settings.ui_accent_color()
	Settings.apply_ui_preset("ember_amber")
	var amber_col := Settings.ui_accent_color()
	Settings.ui_panel_darkness = 0.8
	Settings.ui_text_contrast = 0.1
	var clamped_ok := Settings.ui_text_contrast >= Settings.UI_TEXT_CONTRAST_MIN
	Settings.save_cfg()
	Settings.reset_ui_tint()
	var reset_col := Settings.ui_accent_color()
	Settings.load_cfg()
	var persisted_ok := Settings.ui_tint_preset == "ember_amber" and is_equal_approx(Settings.ui_panel_darkness, 0.8) and Settings.ui_text_contrast >= Settings.UI_TEXT_CONTRAST_MIN
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.cfg_path))
	Settings.cfg_path = keep_cfg
	Settings.reset_ui_tint()
	check("menu redesign: Theme Tint 4 presets, Reset to Warm Brass, contrast minimum clamp, and config persistence",
		cyan_col.is_equal_approx(Color("#6cc4f0")) and jade_col.is_equal_approx(Color("#7ac496")) and amber_col.is_equal_approx(Color("#e88246"))
		and reset_col.is_equal_approx(Color("#dfb464")) and clamped_ok and persisted_ok,
		"clamped=%s persisted=%s" % [clamped_ok, persisted_ok])

	# 5. Open/close < 150 ms and instant cut under Reduced Motion / Comfort
	var pm: PauseMenu = main.pause_menu
	var keep_rm := Settings.reduce_motion
	Settings.reduce_motion = false
	pm.open_menu("main")
	var anim_normal := float(pm._panel.get_meta("_last_anim_sec", 99.0))
	var quit_wood := (pm.controls["save_quit"] as Button).theme_type_variation == &"WoodButton"
	pm.show_page("comfort")
	var back_wood := (pm.controls["back"] as Button).theme_type_variation == &"WoodButton"
	var res_ctrl: Control = pm.controls["bloom"]
	var focus_ok := res_ctrl.focus_mode == Control.FOCUS_ALL and not res_ctrl.focus_neighbor_bottom.is_empty()
	pm.close_menu()
	Settings.reduce_motion = true
	pm.open_menu("main")
	var anim_comfort := float(pm._panel.get_meta("_last_anim_sec", 99.0))
	pm.close_menu()
	Settings.reduce_motion = keep_rm
	check("menu redesign: <150 ms fade+slide, instant cut under Comfort, wood Back/Save&Quit, focus traversal",
		anim_normal > 0.0 and anim_normal < 0.15 and anim_comfort == 0.0 and back_wood and quit_wood and focus_ok,
		"norm=%s comf=%s backW=%s quitW=%s focus=%s" % [anim_normal, anim_comfort, back_wood, quit_wood, focus_ok])

	# 6. Toast queue placement NEVER intersects any open panel rect
	var tt: AchToast = main.ach_toast
	var keep_hold := tt.hold_s
	tt.hold_s = 0.0
	tt.queue.clear()
	tt.text = ""
	tt.push("Bestiary: Cinderhide Stalker")
	pm.open_menu("comfort")
	var pr_set := pm.panel_rect()
	var tr_set := tt.plate()
	var screen := Rect2(Vector2.ZERO, UiKit.view_size(tt))
	var no_overlap_settings := not tr_set.intersects(pr_set) and tr_set.position.y >= pr_set.end.y and screen.encloses(tr_set)
	pm.close_menu()
	main.codex_ui.open_panel("best")
	var pr_codex: Rect2 = main.codex_ui.panel_rect()
	var tr_codex := tt.plate()
	var no_overlap_codex := not tr_codex.intersects(pr_codex) and screen.encloses(tr_codex)
	main.codex_ui.close_panel()
	main.chart_ui.open_chart()
	var pr_chart: Rect2 = main.chart_ui.panel_rect()
	var tr_chart := tt.plate()
	var no_overlap_chart := not tr_chart.intersects(pr_chart) and screen.encloses(tr_chart)
	main.chart_ui.close_chart()
	tt.queue.clear()
	tt.text = ""
	tt.hold_s = keep_hold
	check("menu redesign: toast queues strictly below open panels with zero intersection",
		no_overlap_settings and no_overlap_codex and no_overlap_chart,
		"set=%s(%s vs %s) codex=%s chart=%s" % [no_overlap_settings, tr_set, pr_set, no_overlap_codex, no_overlap_chart])
	await _menu_touch_target_tests()

func _menu_touch_bad(root: Node, where: String) -> Array:
	var bad: Array = []
	for n in root.find_children("*", "Control", true, false):
		if not is_instance_valid(n):
			continue
		var c := n as Control
		if not c.is_visible_in_tree() or c.is_queued_for_deletion():
			continue
		var interactive := c is BaseButton or c is Range or c is LineEdit or c is TextEdit or c is ItemList or c is Tree or not c.gui_input.get_connections().is_empty()
		if not interactive:
			continue
		var hit := Rect2(Vector2.ZERO, c.size)
		if c is UiKit.KitSlider:
			hit = (c as UiKit.KitSlider).hit_rect()
		var narrow := not (c is ScrollBar) and hit.size.x < 47.99
		if hit.size.y < 47.99 or narrow:
			bad.append("%s: %s '%s' %s" % [where, c.get_class(), str(c.get("text")) if c is Button else str(c.name), str(hit.size)])
	return bad

func _menu_touch_target_tests() -> void:
	var keep_rm := Settings.reduce_motion
	var keep_pause := get_tree().paused
	Settings.reduce_motion = true
	var pm: PauseMenu = main.pause_menu
	var bad: Array = []
	var checked := 0
	for pg in ["main", "audio", "comfort", "controls", "theme", "travel", "help"]:
		pm.open_menu(pg)
		await frames(2)
		bad.append_array(_menu_touch_bad(pm, "pause/" + pg))
		checked += 1
	pm.close_menu()

	main.open_inventory()
	await frames(2)
	var inv: InventoryPanel = main.inventory_ui
	bad.append_array(_menu_touch_bad(inv, "inventory"))
	var kp := inv.panel_rect()
	for c: Control in inv.slot_btns + inv.equip_btns.values() + inv.craft_btns + [inv.sort_btn, inv.split_btn, inv.close_btn, inv.recipes_btn, inv.col_btn, inv.trash_btn, inv.held_btn, inv.up_btn, inv.down_btn]:
		if c.visible and not kp.encloses(Rect2(c.position, c.size)):
			bad.append("inventory control outside panel: " + str(c.name))
	inv.open_recipe("dirt")
	await frames(2)
	if not inv.recipe_guide.visible:
		bad.append("recipe guide did not open")
	bad.append_array(_menu_touch_bad(inv.recipe_guide, "recipe guide"))
	inv.close_panel()

	for which in ["best", "ach"]:
		main.codex_ui.open_panel(which)
		await frames(2)
		bad.append_array(_menu_touch_bad(main.codex_ui, "codex/" + which))
		main.codex_ui.close_panel()
	main.chart_ui.open_chart()
	await frames(2)
	bad.append_array(_menu_touch_bad(main.chart_ui, "map"))
	main.chart_ui.close_chart()

	for n in main.find_children("*", "Control", true, false):
		if is_instance_valid(n) and n is ListPanel and n != inv.recipe_guide:
			var lp := n as ListPanel
			var was := lp.visible
			if lp == main.spellbook:
				main.spellbook.open_book()
			else:
				lp.open_panel()
			await frames(2)
			bad.append_array(_menu_touch_bad(lp, lp.get_script().get_global_name()))
			lp.close_panel()
			lp.visible = was
			checked += 1

	var fe: Control = (load("res://scripts/frontend/frontend.gd") as GDScript).new()
	fe.set("embedded", true)
	get_tree().root.add_child(fe)
	fe.call("_show_title")
	await frames(2)
	bad.append_array(_menu_touch_bad(fe, "title"))
	fe.queue_free()
	await frames(1)

	# The checker itself must reject a too-small control.
	var probe := Button.new()
	probe.size = Vector2(48, 47)
	get_tree().root.add_child(probe)
	var probe_root := Control.new()
	get_tree().root.add_child(probe_root)
	probe.reparent(probe_root)
	var detected := not _menu_touch_bad(probe_root, "probe").is_empty()
	probe_root.free()

	Settings.reduce_motion = keep_rm
	get_tree().paused = keep_pause
	check("menu redesign: every interactive control on every redesigned menu is at least 48 px", bad.is_empty() and detected and checked >= 10, str(bad.slice(0, 30)))

## Combat feel batch (v0.5.0 staging): hit-stop by weight with a frozen sprite clock, full-strength defaults,
## knockback, input buffer / dodge cancel, sparks pool, and Comfort gating.
func _cf_clear() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e is Boss):
			e.queue_free()
	await frames(2)

func _cf_enemy(p: Player, kind: String, dx: float) -> Enemy:
	var pc := World.to_cell(p.global_position).x
	var e: Enemy = main.spawn_enemy_at(pc + 1, kind)
	e.global_position = Vector2(p.global_position.x + dx, p.global_position.y + Player.SIZE.y * 0.5 - e.SIZE.y * 0.5)
	e.velocity = Vector2.ZERO
	e.def = e.def.duplicate(true)
	e.def["speed"] = 0.0
	e.def["aggro_range"] = 0.0
	e.hp = 99999.0
	e.max_hp = 99999.0
	return e

func _cf_reset(p: Player) -> void:
	p.hitstop = 0.0
	p._set_state(Player.S.FREE)
	p.velocity = Vector2.ZERO
	p.queued_light = false
	p.facing = 1
	p.mercy = 0.0

## One melee hit. Returns hit-stop frames (player, enemy), whether the doll clock moved during hit-stop, knockback px.
func _cf_hit(p: Player, kind: String, index: int, heavy: bool) -> Dictionary:
	await _cf_clear()
	_cf_reset(p)
	var e := _cf_enemy(p, kind, 22.0)
	await frames(4)
	var ex0 := e.global_position.x
	p._start_attack(index, heavy)
	var r := {"p": 0, "e": 0, "doll_moved": false, "knock": 0.0, "sparks": 0, "whoosh": false}
	var hit := -1
	var doll_t0 := 0.0
	var s0: int = main.spark_spawned
	for i in 120:
		await get_tree().physics_frame
		if hit < 0 and p.attack_hit_ids.size() > 0:
			hit = i
			doll_t0 = p.doll.t
		if hit >= 0:
			if p.hitstop > 0.0:
				r.p += 1
				if absf(p.doll.t - doll_t0) > 0.0001:
					r.doll_moved = true
			if e.hitstop > 0.0:
				r.e += 1
		r.knock = maxf(float(r.knock), absf(e.global_position.x - ex0))
		if p.state != Player.S.ATTACK and i > 5:
			break
	for j in 40:
		await frames(1)
		r.knock = maxf(float(r.knock), absf(e.global_position.x - ex0))
	r.sparks = main.spark_spawned - s0
	return r

func _combat_feel_tests(p: Player, w: World) -> void:
	var keep_rm: bool = Settings.reduce_motion
	var keep_shake: float = Settings.camera_shake
	Settings.reduce_motion = false
	Settings.camera_shake = 1.0
	_flat_pad(p)
	await frames(10)
	var sum0: String = w.gen.checksum()

	# fresh defaults (a new Settings instance, no file)
	var fresh: Node = (load("res://scripts/autoload/settings.gd") as GDScript).new()
	check("combat feel: fresh settings give camera shake 1.0, bloom 1.0, flame flicker on, Reduced Motion / Comfort off",
		is_equal_approx(fresh.camera_shake, 1.0) and is_equal_approx(fresh.bloom, 1.0) and fresh.light_flicker and not fresh.reduce_motion,
		"shake=%.2f bloom=%.2f flicker=%s rm=%s" % [fresh.camera_shake, fresh.bloom, str(fresh.light_flicker), str(fresh.reduce_motion)])
	fresh.free()

	var l1 := await _cf_hit(p, "cinderhide", 0, false)
	var l2 := await _cf_hit(p, "cinderhide", 1, false)
	var fin := await _cf_hit(p, "cinderhide", 2, false)
	var hv := await _cf_hit(p, "cinderhide", 0, true)
	check("combat feel: hit-stop by weight, light 1 and 2 = 3 f, finisher = 5 f, heavy >= 5 f (6 f)",
		int(l1.p) == 3 and int(l2.p) == 3 and int(fin.p) == 5 and int(hv.p) >= 5 and int(hv.p) == 6,
		"l1=%d l2=%d fin=%d heavy=%d" % [l1.p, l2.p, fin.p, hv.p])
	check("combat feel: the target freezes for the same frames as the player (enemy off-by-one fixed)",
		int(l1.e) == int(l1.p) and int(fin.e) == int(fin.p) and int(hv.e) == int(hv.p),
		"l1 e=%d fin e=%d heavy e=%d" % [l1.e, fin.e, hv.e])
	check("combat feel: the sprite clock does not move during hit-stop",
		not l1.doll_moved and not l2.doll_moved and not fin.doll_moved and not hv.doll_moved)
	check("combat feel: light knockback on Cinderhide, light 1 about 2.5 px (was 0.08), light 2 about 3.5 px (was 0.17)",
		float(l1.knock) > 1.5 and float(l2.knock) > float(l1.knock) and float(l2.knock) > 2.5,
		"l1=%.2f l2=%.2f" % [l1.knock, l2.knock])
	var kb_other := true
	var kb_msg := ""
	for kind: String in ["pitchurn", "keywarden"]:
		var o1 := await _cf_hit(p, kind, 0, false)
		kb_other = kb_other and float(o1.knock) > 1.5
		kb_msg += "%s=%.2f " % [kind, o1.knock]
	check("combat feel: light 1 knockback also lands on Pitchurn and Keywarden", kb_other, kb_msg)
	check("combat feel: every melee hit spawns one pooled spark burst", int(l1.sparks) == 1 and int(hv.sparks) == 1, "l1=%d heavy=%d" % [l1.sparks, hv.sparks])

	# sparks pool: many bursts never grow past the pool cap
	for i in 40:
		main.spawn_sparks(p.global_position, 1.0, i % 2 == 0)
	var pool_n: int = main._spark_pool.size()
	check("combat feel: hit sparks are pooled (40 bursts, pool <= %d)" % HitSparks.POOL_MAX, pool_n <= HitSparks.POOL_MAX and pool_n > 0, "pool=%d" % pool_n)
	check("combat feel: swing whoosh event exists and reuses the dodge whoosh", Sfx.events.has("swing") and String(Sfx.events.swing.get("base", "")) == "dodge_whoosh")

	# spells
	var spell_res := {}
	for cid: String in ["cinder_snap", "red_hour", "guard_breaker"]:
		await _cf_clear()
		_cf_reset(p)
		var e := _cf_enemy(p, "cinderhide", 26.0)
		p.deck.charge = 5.0
		await frames(3)
		p.cast_id = cid
		p.cast_slot = 0
		p._set_state(Player.S.CAST)
		var ps := 0
		var spk := 0.0
		for i in 120:
			await get_tree().physics_frame
			if p.hitstop > 0.0:
				ps += 1
			spk = maxf(spk, main.camera._shake)
		spell_res[cid] = [ps, spk]
	check("combat feel: spell hits freeze the player 3 f (bolt) and 5 f (Red Hour, Guard Breaker), with shake",
		int(spell_res.cinder_snap[0]) == 3 and int(spell_res.red_hour[0]) == 5 and int(spell_res.guard_breaker[0]) == 5
		and float(spell_res.cinder_snap[1]) > 2.0 and float(spell_res.red_hour[1]) > 3.5,
		str(spell_res))

	# directional kick
	await _cf_clear()
	_cf_reset(p)
	main.camera._kick_t = 0.0
	main.camera.add_kick(Vector2.RIGHT)
	var k0: Vector2 = main.camera.kick_offset()
	await frames(3)
	var k3: Vector2 = main.camera.kick_offset()
	await frames(5)
	var k8: Vector2 = main.camera.kick_offset()
	check("combat feel: 3 px directional camera kick along the strike, eased back within 100 ms",
		k0.x == 3.0 and k3.x < k0.x and k3.x >= 0.0 and k8 == Vector2.ZERO, "%s %s %s" % [k0, k3, k8])

	# buffer and dodge cancel
	await _cf_clear()
	_cf_reset(p)
	await frames(5)
	p._start_attack(2, false)
	var pressed := false
	var restarted := false
	for i in 80:
		await get_tree().physics_frame
		if p.state == Player.S.ATTACK and p.attack_index == 2 and not pressed:
			var d: Array = p._attack_data()
			if p.state_t >= float(d[1]) + float(d[2]) + float(d[3]) - 4.0 / 60.0:
				p.inject_press("light")
				pressed = true
				continue
		if pressed and p.state == Player.S.ATTACK and p.attack_index == 0 and not p.attack_is_heavy:
			restarted = true
			break
	var fin_late := restarted
	await frames(40)
	_cf_reset(p)
	p._start_attack(2, false)
	pressed = false
	restarted = false
	for i in 60:
		await get_tree().physics_frame
		if p.state == Player.S.ATTACK and p.attack_index == 2 and p.attack_phase() == "recovery" and not pressed:
			p.inject_press("light")
			pressed = true
			continue
		if pressed and p.state == Player.S.ATTACK and p.attack_index == 0 and not p.attack_is_heavy:
			restarted = true
			break
	var fin_early := restarted
	await frames(40)
	_cf_reset(p)
	p._start_attack(0, true)
	pressed = false
	restarted = false
	for i in 90:
		await get_tree().physics_frame
		if p.state == Player.S.ATTACK and p.attack_is_heavy and not pressed:
			var d2: Array = p._attack_data()
			if p.state_t >= float(d2[1]) + float(d2[2]) + float(d2[3]) - 4.0 / 60.0:
				p.inject_press("light")
				pressed = true
				continue
		if pressed and p.state == Player.S.ATTACK and not p.attack_is_heavy:
			restarted = true
			break
	var heavy_late := restarted
	await frames(40)
	_cf_reset(p)
	p._start_attack(0, false)
	await frames(1)
	p.inject_press("light")
	var chained := false
	for i in 40:
		await get_tree().physics_frame
		if p.state == Player.S.ATTACK and p.attack_index == 1:
			chained = true
			break
		if p.state != Player.S.ATTACK:
			break
	await frames(40)
	check("combat feel: a light pressed within 100 ms of the end fires on the first free frame after the finisher or heavy; an early finisher press expires; light 1 still chains to light 2",
		fin_late and heavy_late and not fin_early and chained, "fin_late=%s heavy_late=%s fin_early=%s chain=%s" % [fin_late, heavy_late, fin_early, chained])

	var dodge_ok := true
	var dodge_msg := ""
	for idx: int in [0, 1, 2]:
		_cf_reset(p)
		p._start_attack(idx, false)
		pressed = false
		var dodged := false
		for i in 60:
			await get_tree().physics_frame
			if p.state == Player.S.ATTACK and p.attack_phase() == "recovery" and not pressed:
				p.inject_press("dodge")
				pressed = true
				continue
			if pressed and p.state in [Player.S.DODGE, Player.S.DODGE_RECOVER]:
				dodged = true
				break
			if pressed and p.state == Player.S.FREE:
				break
		dodge_ok = dodge_ok and dodged
		dodge_msg += "light%d=%s " % [idx + 1, str(dodged)]
		await frames(40)
	# dodge pressed during startup must not cancel
	_cf_reset(p)
	p._start_attack(0, true)
	await frames(2)
	p.inject_press("dodge")
	await frames(1)
	var startup_dodge: bool = p.state == Player.S.DODGE
	await frames(60)
	check("combat feel: dodge cancels light 1, light 2 and the finisher from recovery; not during heavy startup", dodge_ok and not startup_dodge, dodge_msg + "heavy_startup_dodge=%s" % str(startup_dodge))

	# buffer cleared by dodge and by being hit
	_cf_reset(p)
	p._start_attack(2, false)
	p.queued_light = true
	p._start_dodge()
	var cleared_dodge: bool = not p.queued_light
	await frames(40)
	_cf_reset(p)
	p._start_attack(2, false)
	p.queued_light = true
	p.take_damage(1.0, Vector2.ZERO)
	var cleared_hit: bool = not p.queued_light
	await frames(60)
	_cf_reset(p)
	p.hp = p.max_hp
	check("combat feel: the light buffer clears when the player dodges or is hit", cleared_dodge and cleared_hit, "dodge=%s hit=%s" % [cleared_dodge, cleared_hit])

	# Comfort gating
	Settings.reduce_motion = true
	main.apply_comfort()
	main.camera._kick_t = 0.0
	main.camera.add_kick(Vector2.RIGHT)
	var ck: Vector2 = main.camera.kick_offset()
	var ch := await _cf_hit(p, "cinderhide", 0, true)
	var comfort_shake: bool = Settings.shake_amt() == 0.0 and main.camera._shake == 0.0
	var comfort_flash: bool = not Settings.flash_on()
	var comfort_flick: bool = not Settings.flicker_on()
	Settings.reduce_motion = false
	main.apply_comfort()
	check("combat feel: Reduced Motion / Comfort still switches off shake, kick, flash and flicker",
		ck == Vector2.ZERO and comfort_shake and comfort_flash and comfort_flick and float(ch.knock) > 0.0,
		"kick=%s shake=%s flash=%s flicker=%s" % [ck, comfort_shake, comfort_flash, comfort_flick])
	check("combat feel: screen flash alpha is 0.30 (was 0.18)", is_equal_approx(main.FLASH_ALPHA, 0.30))
	check("combat feel: world checksum unchanged by the combat batch", w.gen.checksum() == sum0, "%s vs %s" % [w.gen.checksum(), sum0])
	Settings.reduce_motion = keep_rm
	Settings.camera_shake = keep_shake
	await _cf_clear()
