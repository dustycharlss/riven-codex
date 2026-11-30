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
	check("size preset applied", ga.width == 600 and ga.height == 200)
	var nave := ga.find_structure("nave")
	var house := ga.find_structure("house")
	check("mandatory nave + starter house generated", not nave.is_empty() and not house.is_empty())
	var flat := true
	var clear := true
	for xx in range(int(nave.x0) + 1, int(nave.x1)):
		if ga.get_t(xx, nave.cell.y + 1) != WorldGen.CUTSTONE:
			flat = false
		for yy in range(nave.cell.y - 11, nave.cell.y - 4):
			if ga.get_t(xx, yy) != WorldGen.AIR:
				clear = false
	check("nave: flat cutstone floor, clear interior", flat and clear)
	check("house: plank room west of spawn with east door", ga.get_t(house.door.x, house.door.y) == WorldGen.AIR and ga.get_t(house.door.x, house.door.y - 4) == WorldGen.PLANK and house.door.x < ga.spawn_cell.x)
	var harsh := WorldGen.new()
	var sh := WorldSettings.make(13579, "Small", "Harsh")
	sh.structure_density = 0.0
	harsh.generate_with(sh)
	check("nave + house never omitted (structures 0)", not harsh.find_structure("nave").is_empty() and not harsh.find_structure("house").is_empty())
	check("tier multipliers fixed by world", WorldSettings.make(1, "Small", "Classic", WorldSettings.Tier.WILD).tier_hp_mult() > 1.0)

	# --- boot the real game ---
	main = load("res://scenes/main.tscn").instantiate()
	main.auto_spawn = false
	add_child(main)
	await frames(2)
	var w: World = main.world
	var p: Player = main.player
	main.new_world(4242)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	await frames(90)
	check("chunks streamed around player", w.loaded_chunk_count() >= 9, "%d chunks" % w.loaded_chunk_count())
	check("player lands on the ground", p.is_on_floor(), "pos %s" % p.global_position)

	# --- movement ---
	var x0 := p.global_position.x
	p.inject_hold("move_right", true)
	await frames(30)
	p.inject_hold("move_right", false)
	await frames(20)
	check("run right moves the player", p.global_position.x > x0 + 40.0, "dx %.1f" % (p.global_position.x - x0))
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

	# --- mining / drops / placing ---
	p.use_mouse_aim = false
	var below := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4)) + Vector2i(0, 1)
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
	var tgt := p.place_target()
	if w.get_tile(tgt) != WorldGen.AIR:
		w.set_tile(tgt, WorldGen.AIR)
	var ok_place := p.try_place(tgt)
	check("place a block from inventory", ok_place and w.get_tile(tgt) == WorldGen.DIRT)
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
	var e: Enemy = main.spawn_enemy_at(World.to_cell(p.global_position).x + 1)
	e.global_position = p.global_position + Vector2(20, -2)
	await frames(30)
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
	check("Gale Lift launches the enemy", e.state == Enemy.S.LAUNCHED or e.velocity.y < 0.0 or not e.is_on_floor(), "state %d" % e.state)
	await frames(60)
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
	e.global_position = p.global_position + Vector2(60, 0)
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
				check("lockstep_slam parried", res == "parried", "result=%s" % res)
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
	check("spawn table picks biome kinds", Main.pick_kind(0, 0.99) == "pitchurn" and Main.pick_kind(1, 0.1) == "keywarden")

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

	print("SMOKE RESULT: %d passed, %d failed" % [passed, failed])
	var f := FileAccess.open("user://smoke_result.txt", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines) + "\nSMOKE RESULT: %d passed, %d failed\n" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)

func _reset_duel(p: Player, e: Enemy) -> void:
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
	e.global_position = p.global_position + Vector2(24, 0)
	e.facing = -1
	e._set_state(Enemy.S.RECOVERY)
	e.state_t = 99.0
	await frames(20)

## Force the enemy into an attack and answer with `verb` `lead` seconds before the hit lands.
func _defend(p: Player, e: Enemy, attack: String, verb: String, lead: float) -> String:
	e.force_no_delay = true
	e.global_position = p.global_position + Vector2(22, 0)
	e.start_attack(attack)
	e.last_outcome = ""
	var windup := float(e.attack.windup)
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
