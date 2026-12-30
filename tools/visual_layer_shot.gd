## Locked Ashwood reference scene for visual Layers 1–6. Staging exists only in this capture process.
## Usage: tools/visual_layer_shot.sh docs/shots/render/visual_layers/NAME.jpg [--perf] [--light-test] [--rain]
extends Node

const SEED := 4242
const CAMERA := Vector2(7936, 1344)
const UNDER_CAMERA := Vector2(7936, 2208)
const SIZE := Vector2i(1280, 720)
const TIME := 685.0   # golden-hour dusk
const GROUND := 44

var main: Main

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + name + "="):
			return a.substr(name.length() + 3)
	return fallback

func _set_tile(w: World, x: int, y: int, id: int) -> void:
	var c := Vector2i(x, y)
	w.set_tile(c, id)
	w.built.erase(c)

func _tree(w: World, x: int, height: int, base := GROUND) -> void:
	for y in range(base - height, base):
		_set_tile(w, x, y, WorldGen.TRUNK)
	var cy := base - height
	var crown := [
		Vector2i(-1,-2), Vector2i(0,-2), Vector2i(1,-2),
		Vector2i(-2,-1), Vector2i(-1,-1), Vector2i(0,-1), Vector2i(1,-1), Vector2i(2,-1),
		Vector2i(-2,0), Vector2i(-1,0), Vector2i(1,0), Vector2i(2,0),
		Vector2i(-1,1), Vector2i(1,1)]
	for d: Vector2i in crown:
		var c := Vector2i(x, cy) + d
		if c.x >= 247 and w.get_tile(c) == WorldGen.AIR:
			_set_tile(w, c.x, c.y, WorldGen.LEAVES)

func _stage(w: World) -> void:
	w.liquids.reset()
	w.liquids.ready = true
	# Keep the starter house; repair its breached left wall and give the right side a brick foundation.
	for x in range(236, 261):
		if x < 239 or x > 246:
			w.gen.surface[x] = GROUND
			for y in range(35, 51):
				var id := WorldGen.AIR
				if y == GROUND:
					id = WorldGen.ASH_GRASS
				elif y > GROUND and y < GROUND + 2:
					id = WorldGen.ASH_SOIL
				elif y >= GROUND + 2:
					id = WorldGen.STONE
				_set_tile(w, x, y, id)
				var c := Vector2i(x, y)
				w.back_walls.erase(c)
		else:
			for y in range(GROUND + 1, 51):
				_set_tile(w, x, y, WorldGen.ASH_SOIL if y < GROUND + 2 else WorldGen.STONE)
	_set_tile(w, 239, 43, WorldGen.PLANK)
	_set_tile(w, 239, 42, WorldGen.PLANK)
	for c: Vector2i in [Vector2i(246, 41), Vector2i(239, 41), Vector2i(239, 40), Vector2i(246, 40)]:
		_set_tile(w, c.x, c.y, WorldGen.CUTSTONE)
		w.built[c] = true
	for x in range(244, 246):
		for y in range(40, 44):
			w.back_walls[Vector2i(x, y)] = "stone"

	# Pond between the house and the cave.
	for x in range(248, 251):
		_set_tile(w, x, GROUND, WorldGen.AIR)
		if x >= 249:
			_set_tile(w, x, GROUND + 1, WorldGen.AIR)
	for x in range(248, 251):
		for y in [GROUND, GROUND + 1]:
			w.liquids.set_liquid(Vector2i(x, y), Liquids.FULL if y == GROUND + 1 else 26)

	# Raised rocky entrance; the tunnel descends to the right and exposes stone and ore.
	var tops := {252: 43, 253: 41, 254: 40, 255: 40, 256: 40, 257: 40, 258: 40, 259: 41, 260: 41}
	for x: int in tops:
		for y in range(int(tops[x]), 51):
			_set_tile(w, x, y, WorldGen.STONE)
	for x in range(252, 258):
		var ceiling := 43 if x == 252 else 42
		var floor_y := 44 if x <= 254 else 45
		if x == 257:
			floor_y = 44
		for y in range(ceiling, floor_y):
			_set_tile(w, x, y, WorldGen.AIR)
	# Lower exposed vein underneath the pond and entrance.
	for x in range(249, 257):
		for y in range(47, 49):
			if not ((x == 249 or x == 256) and y == 48):
				_set_tile(w, x, y, WorldGen.AIR)
	for c: Vector2i in [Vector2i(255,41), Vector2i(256,41), Vector2i(257,42), Vector2i(257,43), Vector2i(258,43), Vector2i(255,45), Vector2i(256,45)]:
		_set_tile(w, c.x, c.y, WorldGen.EMBER_ORE)
	for c: Vector2i in [Vector2i(254,41), Vector2i(253,41), Vector2i(250,46), Vector2i(251,46), Vector2i(251,45)]:
		_set_tile(w, c.x, c.y, WorldGen.PALEGLEAM)
	for c: Vector2i in [Vector2i(253,46), Vector2i(254,46), Vector2i(254,49), Vector2i(241,47), Vector2i(242,47)]:
		_set_tile(w, c.x, c.y, WorldGen.EMBER_ORE)

	# Give the cave entrance a dark rocky backdrop.
	for x in range(252, 258):
		w.gen.surface[x] = 40

	# Trees stand on the bank beside the house and on the cave hill.
	_tree(w, 251, 3)
	# A second, broad tree on the hill, with its crown kept inside the frame.
	for d: Vector2i in [Vector2i(0,-1), Vector2i(-2,-2), Vector2i(-1,-2), Vector2i(0,-2), Vector2i(1,-2), Vector2i(2,-2),
			Vector2i(-1,-3), Vector2i(0,-3), Vector2i(1,-3)]:
		_set_tile(w, 256 + d.x, 40 + d.y, WorldGen.TRUNK if d == Vector2i(0,-1) else WorldGen.LEAVES)

	for x in range(236, 261):
		for y in range(35, 51):
			w._repaint(Vector2i(x, y))


func _stage_underground(w: World) -> void:
	# Locked cavern chamber, deep enough that the camera is fully underground.
	# x 238..259, ceiling 64, floor 73. Staging exists only in this capture process.
	for x in range(236, 262):
		for y in range(60, 78):
			var c := Vector2i(x, y)
			var inside := x >= 239 and x <= 258 and y >= 65 and y <= 72
			_set_tile(w, x, y, WorldGen.AIR if inside else WorldGen.STONE)
			w.back_walls.erase(c)
			if w.liquids.cells.has(c):
				w.liquids.set_liquid(c, 0)
	# Stone pillars so the cavern depth reads through gaps.
	for y in range(65, 71):
		_set_tile(w, 243, y, WorldGen.STONE)
		_set_tile(w, 254, y, WorldGen.STONE)
	# Ores in the chamber walls and pillars.
	for c: Vector2i in [Vector2i(238, 67), Vector2i(238, 68), Vector2i(259, 66), Vector2i(243, 67), Vector2i(250, 73), Vector2i(256, 73)]:
		_set_tile(w, c.x, c.y, WorldGen.EMBER_ORE)
	for c: Vector2i in [Vector2i(259, 69), Vector2i(254, 68), Vector2i(241, 73), Vector2i(247, 64)]:
		_set_tile(w, c.x, c.y, WorldGen.PALEGLEAM)
	# Small underground pool in a basin.
	for x in range(248, 252):
		_set_tile(w, x, 73, WorldGen.AIR)
		_set_tile(w, x, 74, WorldGen.STONE)
		w.liquids.set_liquid(Vector2i(x, 73), Liquids.FULL if x in [249, 250] else 22)
	for x in range(236, 262):
		for y in range(60, 78):
			w._repaint(Vector2i(x, y))

func _clear_actors() -> void:
	for group in ["enemies", "drops", "traders"]:
		for n in get_tree().get_nodes_in_group(group):
			n.queue_free()

func _hide_ui() -> void:
	# Keep the backdrop and world overlay layers; hide only the interface.
	(main.hud.get_parent() as CanvasLayer).visible = false
	if main.touch:
		main.touch.visible = false
	main.world.cursor_hidden = true
	main.world.overlay.visible = false

func _run() -> void:
	seed(SEED)
	get_window().size = SIZE
	var out := _arg("out", "/tmp/visual_layer.jpg")
	var perf := "--visual-perf" in OS.get_cmdline_user_args()
	var light_test := "--light-test" in OS.get_cmdline_user_args()
	Settings.show_touch_controls = false
	Settings.reduce_motion = true
	Settings.weather_enabled = false
	Settings.weather_visuals = false
	Settings.bloom = 0.0
	RenderFX.force_tier = "mobile" if perf else "full"
	Session.world_settings = WorldSettings.make(SEED, "Medium", "Classic")
	Session.character = CharacterData.from_origin("emberborn", "Wanderer")
	main = load("res://scenes/main.tscn").instantiate()
	main.auto_spawn = false
	add_child(main)
	await frames(8)
	main.auto_spawn = false
	var w := main.world
	var p := main.player
	var underground := "--visual-underground" in OS.get_cmdline_user_args()
	var cam := UNDER_CAMERA if underground else CAMERA
	w.update_streaming(cam, true)
	_stage(w)
	if underground:
		_stage_underground(w)
	_clear_actors()
	p.global_position = Vector2(247 * 32 + 16, GROUND * 32 - 13)
	if underground:
		p.global_position = Vector2(246 * 32 + 16, 72 * 32 - 13)
	p.velocity = Vector2.ZERO
	p.facing = 1
	p._light.enabled = false
	p._light.visible = false

	# Warm hearth and torches.
	var hearth_ok := false
	for x in [245, 244, 241, 240]:
		if main.raids.place_room_piece("ashhearth", Vector2i(x, 43)) == "":
			hearth_ok = true
			break
	print("[visual-layer] hearth ", hearth_ok)
	main.raids.place_room_piece("torch_wall", Vector2i(240, 41))
	main.raids.place_room_piece("torch_wall", Vector2i(254, 42))
	main.raids.place_room_piece("torch_wall", Vector2i(252, 47))
	if underground:
		main.raids.place_room_piece("torch_wall", Vector2i(241, 67))
		main.raids.place_room_piece("torch_wall", Vector2i(256, 67))
		main.raids.place_room_piece("torch_wall", Vector2i(246, 66))

	main.clock.clock_s = TIME
	w.clock_s = TIME
	main.clock.set_physics_process(false)
	main.camera.lock_to(cam)
	main.camera.global_position = cam
	main.camera.reset_physics_interpolation()
	_hide_ui()
	await frames(30)
	_clear_actors()
	p._light.enabled = false
	main.clock.clock_s = TIME
	main.camera.global_position = cam
	await frames(3)

	if "--visual-bloom" in OS.get_cmdline_user_args():
		# Default play uses bloom 0.6 with Reduced Motion off. Locked dry shots keep Comfort and bloom 0.
		Settings.reduce_motion = false
		Settings.bloom = 0.6
		Lights.refresh(get_tree())
		await frames(2)
		main.camera.global_position = cam

	if "--visual-rain" in OS.get_cmdline_user_args():
		# Rain needs motion; preserve the original Comfort setting for every non-rain capture.
		Settings.reduce_motion = false
		Settings.weather_enabled = true
		Settings.weather_visuals = true
		main.weather.set_sky("rain", true)
		main.weather.set_physics_process(false)
		var rain: RainFX = main.weather.rain_fx
		rain.set_process(false)
		rain.clear()
		rain.invalidate()
		rain.rng.seed = SEED
		var view := Rect2(cam - Vector2(320, 180), Vector2(640, 360))
		for i in 150:
			rain.advance(1.0 / 60.0, view)
		var counts := {}
		for kind in rain.splash_kind:
			counts[kind] = int(counts.get(kind, 0)) + 1
		print("[visual-layer] rain ", main.weather.sky_state, " drops=", rain.drop_active.count(1), " splashes=", counts)
		if perf:
			rain.set_process(true)
		await frames(1)
		main.camera.global_position = cam

	if perf:
		await _measure(out)
	else:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img.get_size() != SIZE:
			push_error("unexpected capture size %s" % img.get_size())
			get_tree().quit(1)
			return
		var err := OK
		if out.ends_with(".jpg"):
			err = img.save_jpg(out, 0.88)
		else:
			err = img.save_png(out)
		print("[visual-layer] saved ", out, " ", err, " seed=", w.gen.seed_value, " camera=", main.camera.global_position, " time=", main.clock.clock_s, " size=", img.get_size())
		if light_test:
			await _light_test(out.get_basename())
	Sfx.clean_quit(0)

func _measure(out: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	await frames(30)
	var times: Array[float] = []
	var draws := 0.0
	var cpu := 0.0
	var gpu := 0.0
	var draws_local := 0.0
	var last := Time.get_ticks_usec()
	for i in 120:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		draws_local += RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	times.sort()
	var total := 0.0
	for t in times:
		total += t
	var res := {"frames": times.size(), "avg_ms": total / times.size(), "median_ms": times[times.size() / 2],
		"p95_ms": times[int(times.size() * 0.95)], "draw_calls": draws / times.size(),
		"viewport_canvas_draw_calls": draws_local / times.size(), "render_cpu_ms": cpu / times.size(),
		"render_gpu_ms": gpu / times.size(), "texture_mem_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"renderer": RenderingServer.get_video_adapter_name()}
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(res, "\t"))
	f.close()
	print("[visual-layer] perf ", JSON.stringify(res))

func _capture_test(path: String) -> Image:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	return img

func _collect_canvas(t: Texture2D, out: Array) -> void:
	if t is CanvasTexture and (t as CanvasTexture).normal_texture != null and not out.has(t):
		out.append(t)

func _image_diff(a: Image, b: Image) -> Dictionary:
	var x := a.duplicate() as Image
	var y := b.duplicate() as Image
	x.convert(Image.FORMAT_RGBA8)
	y.convert(Image.FORMAT_RGBA8)
	var dx := x.get_data()
	var dy := y.get_data()
	var changed := 0
	var total := 0
	for i in range(0, dx.size(), 4):
		var d := absi(int(dx[i]) - int(dy[i])) + absi(int(dx[i + 1]) - int(dy[i + 1])) + absi(int(dx[i + 2]) - int(dy[i + 2]))
		total += d
		if d > 12:
			changed += 1
	return {"changed_pixels": changed, "mean_channel_diff": float(total) / float(dx.size() / 4 * 3)}

func _light_test(base: String) -> void:
	# Freeze the scene and isolate the effect of PointLight2D from the directional sun.
	get_tree().paused = true
	if main.sun:
		main.sun.enabled = false
	var lights := get_tree().root.find_children("*", "PointLight2D", true, false)
	var states: Array = []
	for l: PointLight2D in lights:
		states.append(l.visible)
		l.visible = false   # visibility is independent of the game's distance culling

	var textures: Array = []
	var ts: TileSet = main.world.tileset
	for sid in ts.get_source_count():
		var src := ts.get_source(ts.get_source_id(sid)) as TileSetAtlasSource
		if src:
			_collect_canvas(src.texture, textures)
	var ore := main.world.get_node_or_null("OreView")
	if ore:
		_collect_canvas(ore.ore_texture(), textures)

	var originals: Array = []
	var fi := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	fi.fill(Color(128.0 / 255.0, 128.0 / 255.0, 1.0, 1.0))
	var flat := ImageTexture.create_from_image(fi)
	for t: CanvasTexture in textures:
		originals.append(t.normal_texture)

	var off := await _capture_test(base + "_lights_off.png")
	for i in textures.size():
		(textures[i] as CanvasTexture).normal_texture = flat
	var off_flat := await _capture_test(base + "_lights_off_flat.png")
	for i in lights.size():
		(lights[i] as PointLight2D).visible = states[i]
	var on_flat := await _capture_test(base + "_lights_on_flat.png")
	for i in textures.size():
		(textures[i] as CanvasTexture).normal_texture = originals[i]
	var on := await _capture_test(base + "_lights_on.png")

	var report := {
		"normal_textures": textures.size(),
		"lights": lights.size(),
		"light_on_vs_off": _image_diff(on, off),
		"normal_vs_flat_lights_on": _image_diff(on, on_flat),
		"normal_vs_flat_lights_off": _image_diff(off, off_flat),
	}
	var f := FileAccess.open(base + "_light_test.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "\t"))
	f.close()
	print("[visual-layer] light test ", JSON.stringify(report))
	if report.normal_vs_flat_lights_on.changed_pixels < 1000 or report.light_on_vs_off.changed_pixels < 1000:
		push_error("normal maps did not respond sufficiently to local PointLight2D lighting")
		get_tree().quit(1)
