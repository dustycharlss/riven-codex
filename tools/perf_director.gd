## Render perf check (tools/perf_render.sh): one tier per run, a scripted walk, real (uncapped)
## frame times recorded in _process, written as JSON, then quit.
## Scenarios: walk (default) = day surface past ten steady lights, enemies cleared, clock frozen.
##            stress = High Cinderblight world, Hollow Wake night with roaming spawns, Gloamsee +
##            Veinlight on, 4+ townsfolk housed, an active storm, walk toward the blight crater.
##            torches (batch 12) = 60 placed torches on screen in a dark rock chamber, enemies cleared, walk inside it.
## Tiers: full / mobile = every new feature on (Bloom forced to 100 % as the worst case, haze on,
## LUT, sun, normals where art exists); low = the phone fallback (no normal maps, bloom or LUT).
extends Node

var main: Node
var tier := "mobile"
var scenario := "walk"
var out_path := "user://perf.json"
var frame := 0
var _last_us := 0
var samples: PackedFloat32Array = []
var _housed := 0
var _blight := 0
var _enemies := 0
const WARM := 90
const WALK := 600
const STRESS_WARM := 90
const STRESS_WALK := 900   # 15 s at 60 Hz: long enough to enter blight range and tick spread

func _ready() -> void:
	process_priority = -100

func _warm() -> int:
	return STRESS_WARM if scenario == "stress" else WARM

func _walk() -> int:
	return STRESS_WALK if scenario == "stress" else WALK

func _physics_process(_d: float) -> void:
	frame += 1
	var p: Player = main.player
	if frame == 2:
		RenderFX.force_tier = tier
		Settings.bloom = 0.0 if tier == "low" else 1.0
		Settings.haze = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		if scenario == "stress":
			_setup_stress()
		elif scenario == "torches":
			_setup_torches()
		else:
			_setup_walk()
		main.apply_comfort()
	var warm := _warm()
	var walk := _walk()
	if frame > warm and frame <= warm + walk:
		var right := (frame - warm) < walk / 2
		p.inject_hold("move_right", right)
		p.inject_hold("move_left", not right)
	if frame == warm + walk + 1:
		p.inject_hold("move_left", false)
		_write()

func _setup_walk() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	main.auto_spawn = false
	main.clock.clock_s = 300.0
	main.clock.set_physics_process(false)
	var kinds := ["torch_wall", "torch_ground", "candle", "wall_lantern"]
	var p: Player = main.player
	for i in 10:
		var l := Lights.make(kinds[i % kinds.size()])
		l.position = p.global_position + Vector2(-200 + i * 48, -40 - (i % 3) * 12)
		main.world.add_child(l)

## Batch 12: 60 placed torches (all four looks) in one rock chamber on screen, in the dark cave tint, 22 x 11 tiles = the whole view:
## floor torches along the floor, left / right wall torches up both end walls, back-wall torches in a grid. Every light overlaps
## its neighbours, the worst case for the additive lights. Enemies off, clock frozen, player walks the chamber.
var _torches := 0
func _setup_torches() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	main.auto_spawn = false
	main.clock.clock_s = 300.0
	main.clock.set_physics_process(false)
	var w: World = main.world
	var rd: RaidDirector = main.raids
	var p: Player = main.player
	var x0 := w.gen.spawn_cell.x + 30
	var y0 := w.surface_y(x0) + 16   # floor row of the chamber (solid under it)
	for x in range(x0 - 13, x0 + 14):
		for y in range(y0 - 13, y0 + 3):
			w.set_tile(Vector2i(x, y), WorldGen.STONE)
			w.built.erase(Vector2i(x, y))
	for x in range(x0 - 11, x0 + 12):
		for y in range(y0 - 11, y0):
			w.set_tile(Vector2i(x, y), WorldGen.AIR)
	var cells: Array = []
	for x in range(x0 - 10, x0 + 11, 2):
		cells.append(Vector2i(x, y0 - 1))               # floor torches (1x2)
	for y in range(y0 - 10, y0 - 1):
		cells.append(Vector2i(x0 - 10, y))              # left-wall looks (wall on the left)
		cells.append(Vector2i(x0 + 10, y))              # right-wall looks
	for y in range(y0 - 9, y0 - 2, 2):
		for x in range(x0 - 8, x0 + 9, 2):
			cells.append(Vector2i(x, y))                # back-wall grid (cave rock)
	for c: Vector2i in cells:
		if _torches >= 60:
			break
		if rd.place_light("torch", c) == "":
			_torches += 1
	p.global_position = World.cell_center(Vector2i(x0, y0 - 1)) + Vector2(0, -6)
	p.velocity = Vector2.ZERO
	w.update_streaming(p.global_position, true)
	if main.camera:
		main.camera.snap_to_target()
	print("[perf-torches] torches=%d lights_on=%d" % [_torches, get_tree().get_nodes_in_group("steady_lights").filter(func(l): return l.enabled).size()])

func _setup_stress() -> void:
	var p: Player = main.player
	var w: World = main.world
	# Night, mid-cycle, so Gloamsee and the Wake veil are in force. Clock frozen so dawn cannot cut the run.
	main.clock.clock_s = 800.0
	main.clock.set_physics_process(false)
	HollowWake.begin(main, false)
	w.hollow_wake_noted = true
	p.status.apply("veinlight", 600.0)
	p.status.apply("gloamsee", 600.0)
	# Batch 8: minions are part of the official stress roost (hard-capped).
	p.inventory["ashiron_crozier"] = int(p.inventory.get("ashiron_crozier", 0)) + 1
	if p.character:
		p.character.gear = p.character.gear if p.character.gear else Gear.empty()
	# Palewick + Hollowwake + base = 3 slots (still under the hard cap of 4).
	if p.character:
		p.character.gear["accessory_1"] = "palewick_charm"
		p.character.gear["accessory_2"] = "hollowwake_token"
		p.inventory["palewick_charm"] = int(p.inventory.get("palewick_charm", 0)) + 1
		p.inventory["hollowwake_token"] = int(p.inventory.get("hollowwake_token", 0)) + 1
		p.gear_changed()
	Summons.fill_roost(p, "ashward")
	Summons.fill_roost(p, "cindrel")
	w._herb_fx_maybe_redraw(p.global_position, true)
	# Prime a spread tick early in the walk (High interval is 8 s).
	w.blight_t = 0.15
	_blight = w.blight.size()
	_housed = _house_townsfolk()
	# Roaming spawns stay on; seed a pack along the east walk so the cap is already full.
	main.auto_spawn = true
	var origin := w.gen.spawn_cell.x
	var blight_x := _blight_x(origin)
	for i in 8:
		var x := origin + 10 + i * 6
		if blight_x > origin:
			x = origin + 16 + int(round((blight_x - origin - 16) * (i / 7.0)))
		main.spawn_enemy_at(x)
	_enemies = get_tree().get_nodes_in_group("enemies").size()
	# Start a little east of spawn so the first half of the walk reaches the crater (40–80 tiles east).
	var start_x := origin + 16
	var sy := w.surface_y(start_x)
	p.global_position = Vector2((start_x + 0.5) * World.TILE, sy * World.TILE - 8)
	p.velocity = Vector2.ZERO
	w.update_streaming(p.global_position, true)
	if main.camera:
		main.camera.snap_to_target()
	# Official stress includes an active storm (fully on, so the walk measures particle + tint cost).
	if main.weather:
		main.weather.world = w
		Settings.weather_enabled = true
		Settings.weather_visuals = true
		Settings.reduce_motion = false
		main.weather.set_sky("storm", true)
	var minions_n := Summons.live(p).size()
	print("[perf-stress] housed=%d blight=%d enemies=%d wake=%s crater_x=%d start_x=%d weather=%s minions=%d" % [_housed, _blight, _enemies, str(HollowWake.is_active(w)), blight_x, start_x, main.weather.precip() if main.weather else "off", minions_n])

## Four (or more) valid rooms along the east approach, with the Peddler plus three town NPCs housed.
func _house_townsfolk() -> int:
	var w: World = main.world
	var rd: RaidDirector = main.raids
	if rd == null or w == null:
		return 0
	TownNpcs.set_flag(main, "needed_mend")
	TownNpcs.set_flag(main, "heard_nave")
	TownNpcs.set_flag(main, "held_ember")
	w.latchwright_freed = true
	var kinds: Array = ["salvewright", "versebroker", "wortstill", "latchwright"]
	var origin := w.gen.spawn_cell.x
	var n := 0
	# Peddler in the starter house when it is a valid room.
	var sc := Housing.starter_cell(w)
	if sc.x >= 0:
		var rs := Housing.check(w, sc)
		if bool(rs.ok):
			var st0: Vector2i = rs.stand
			for t: Node in get_tree().get_nodes_in_group("traders"):
				if t is TraderNPC and not (t as TraderNPC).is_town:
					var ped: TraderNPC = t
					w.trader_homes[ped.camp_key] = [st0.x, st0.y]
					ped.move_home(Housing.stand_px(st0))
					n += 1
					break
	var cx := origin + 14
	for i in kinds.size():
		var room := _build_room(w, rd, cx + i * 12)
		if not bool(room.ok):
			print("[perf-stress] room %s failed: %s" % [kinds[i], String(room.reason)])
			continue
		var stand: Vector2i = room.stand
		w.trader_homes[String(kinds[i])] = [stand.x, stand.y]
		TownNpcs.spawn(main, String(kinds[i]), stand)
		n += 1
	if main.has_method("refresh_room_markers"):
		main.refresh_room_markers()
	return n

func _build_room(w: World, rd: RaidDirector, cx: int) -> Dictionary:
	var fy := w.surface_y(cx)
	if fy < 6:
		fy = 6
	# Flatten a short yard so the walk and the house share a floor.
	for x in range(cx - 2, cx + 8):
		if x < 2 or x >= w.gen.width - 2:
			continue
		# Solid floor at fy, clear the doorway height, trim hanging trees.
		w.set_tile(Vector2i(x, fy), WorldGen.DIRT if w.get_tile(Vector2i(x, fy)) == WorldGen.AIR else w.get_tile(Vector2i(x, fy)))
		if not w.is_solid_cell(Vector2i(x, fy)):
			w.set_tile(Vector2i(x, fy), WorldGen.DIRT)
		for y in range(maxi(2, fy - 8), fy):
			if w.is_solid_cell(Vector2i(x, y)):
				w.set_tile(Vector2i(x, y), WorldGen.AIR)
	var top := fy - 4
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
	w.update_streaming(Vector2((cx + 2) * World.TILE, (top + 3) * World.TILE), true)
	var inside := Vector2i(cx + 2, top + 3)
	var r := Housing.check(w, inside)
	r["door_why"] = why_d
	r["lamp_why"] = why_l
	r["inside"] = inside
	return r

func _blight_x(fallback: int) -> int:
	var w: World = main.world
	var sx := 0
	var n := 0
	for k: Variant in w.blight.keys():
		var p := String(k).split(",")
		if p.size() < 2:
			continue
		sx += int(p[0])
		n += 1
	return int(round(float(sx) / float(n))) if n > 0 else fallback + 50

func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	var warm := _warm()
	var walk := _walk()
	if frame > warm and frame <= warm + walk and _last_us > 0:
		samples.append((now - _last_us) / 1000.0)
	_last_us = now

func _write() -> void:
	var s := Array(samples)
	s.sort()
	var n := s.size()
	var avg := 0.0
	for v: float in s:
		avg += v
	avg /= maxf(n, 1)
	var res := {"tier": tier, "scenario": scenario, "features": RenderFX.features(tier), "frames": n, "avg_ms": snappedf(avg, 0.01),
		"p95_ms": snappedf(float(s[int(n * 0.95)]) if n > 0 else 0.0, 0.01), "max_ms": snappedf(float(s[n - 1]) if n > 0 else 0.0, 0.01),
		"halos": get_tree().get_nodes_in_group("bloom_halos").size(), "graded": main.world.grade != null,
		"renderer": RenderingServer.get_video_adapter_name()}
	if Chart.prof_on:
		res["chart"] = Chart.prof_dict()
	if scenario == "torches":
		res["torches"] = _torches
		res["lights_on"] = get_tree().get_nodes_in_group("steady_lights").filter(func(l): return l.enabled).size()
	if scenario == "stress":
		res["housed"] = _housed
		res["blight_cells"] = _blight
		res["enemies"] = _enemies
		res["wake"] = HollowWake.is_active(main.world)
		res["veinlight"] = main.player.status.has("veinlight")
		res["gloamsee"] = main.player.status.has("gloamsee")
		res["minions"] = Summons.live(main.player).size()
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(res))
	f.close()
	print("[perf] ", res)
	get_tree().quit()
