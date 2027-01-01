## Riven Codex 3D — P0 Tech Spike Scene (Ashwood greybox from real WorldGen seed 4242).
## Keeps 2D World + Player physics/collision authoritative while rendering 3D greedy-meshed chunks.
## CLI args (after `--`):
##   --camera-ab (debug only)  --camera-height=4.4  --seed=4242  --cave  --perspective=0.7  --mobile  --hide-hud  --out=PATH.jpg  --perf=PATH.json  --quit-frames=N
class_name Spike3D
extends Node3D

var world: World
var player: Player
var camera_rig: CameraRig3D
var bridge: World3DBridge
var hud_layer: CanvasLayer
var _hud_label: Label
var _persp_slider: HSlider
var _comfort_check: CheckButton
var _frame_count := 0
var _quit_frames := 0
var _args := {}

func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--"):
			var eq := s.find("=")
			if eq >= 0:
				_args[s.substr(2, eq - 2)] = s.substr(eq + 1)
			else:
				_args[s.substr(2)] = "1"

func _ready() -> void:
	_parse_args()
	var seed_val := int(_args.get("seed", "4242"))
	if _args.has("mobile"):
		RenderFX.force_tier = "mobile"
		get_viewport().scaling_3d_scale = 0.8
	if _args.has("perspective"):
		Settings.perspective_depth = clampf(float(_args.get("perspective")), 0.0, 1.0)
	if _args.has("comfort"):
		Settings.reduce_motion = true
	if _args.has("quit-frames"):
		_quit_frames = int(_args.get("quit-frames"))

	# Authoritative 2D World + Player (2D visuals hidden; 2D tile-grid collision active).
	var sim_root := Node2D.new()
	sim_root.name = "Sim2D"
	sim_root.visible = false
	add_child(sim_root)

	world = World.new()
	world.name = "World"
	sim_root.add_child(world)
	var st := WorldSettings.make(seed_val, "Medium", "Classic")
	world.setup_with(st)

	player = Player.new()
	player.name = "Player"
	player.world = world
	sim_root.add_child(player)
	var sc := world.gen.spawn_cell
	var spawn_pos := Vector2((float(sc.x) + 0.5) * World.TILE, (float(sc.y) - 0.5) * World.TILE)
	player.spawn_point = spawn_pos
	player.global_position = spawn_pos
	world.update_streaming(spawn_pos, true)

	# Carve a clean showcase cave pocket below spawn if --cave is requested for inspection shots.
	if _args.has("cave"):
		_stage_cave_showcase(sc)

	camera_rig = CameraRig3D.new()
	camera_rig.name = "CameraRig3D"
	camera_rig.target_2d = player
	camera_rig.current = true
	add_child(camera_rig)
	camera_rig.set_perspective_depth(Settings.perspective_depth)
	if _args.has("camera-ab"):
		camera_rig.set_debug_ab_camera(true)
	if _args.has("camera-height"):
		camera_rig.camera_height = float(_args.get("camera-height"))

	bridge = World3DBridge.new()
	bridge.name = "World3DBridge"
	add_child(bridge)
	bridge.setup(world, player, camera_rig)
	if _args.has("cave"):
		var cave_c := Vector2i(sc.x, sc.y + 16)
		bridge.add_torch_cell(cave_c + Vector2i(-4, -1))
		bridge.add_torch_cell(cave_c + Vector2i(4, -1))
		bridge.light_pool.update_for_focus(camera_rig.focus_xy())

	_build_hud()
	if _args.has("hide-hud"):
		hud_layer.visible = false

	if _args.has("out") or _args.has("perf"):
		_run_automation.call_deferred()

func _stage_cave_showcase(sc: Vector2i) -> void:
	# Carve a cozy 14x6 Ashwood cave chamber below spawn with glowing ember ore and pillars,
	# matching mockup_25d_cave framing while using real WorldGen terrain around it.
	var cx := sc.x
	var cy := sc.y + 16
	for dy in range(-4, 4):
		for dx in range(-7, 8):
			var c := Vector2i(cx + dx, cy + dy)
			if dy >= -2 and dy <= 1 and absi(dx) <= 6:
				world.set_tile(c, WorldGen.AIR)
			elif dy == 2 and absi(dx) <= 6:
				world.set_tile(c, WorldGen.STONE)
	# Sprinkle glowing ember ore and palegleam crystals into the cave walls.
	for off: Vector2i in [Vector2i(-7, -1), Vector2i(-7, 0), Vector2i(7, -1), Vector2i(7, 0), Vector2i(-3, -3), Vector2i(4, -3)]:
		world.set_tile(Vector2i(cx, cy) + off, WorldGen.EMBER_ORE)
	for off: Vector2i in [Vector2i(-6, 1), Vector2i(6, 1)]:
		world.set_tile(Vector2i(cx, cy) + off, WorldGen.PALEGLEAM)
	var cave_pos := Vector2((float(cx) + 0.5) * World.TILE, (float(cy) + 0.5) * World.TILE)
	player.global_position = cave_pos
	player.velocity = Vector2.ZERO
	world.update_streaming(cave_pos, true)

func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.name = "SpikeHUD"
	add_child(hud_layer)

	var panel := PanelContainer.new()
	panel.position = Vector2(14, 14)
	hud_layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	_hud_label = Label.new()
	_hud_label.text = "Riven 3D P0"
	vbox.add_child(_hud_label)

	var row := HBoxContainer.new()
	vbox.add_child(row)
	var lbl := Label.new()
	lbl.text = "Perspective"
	row.add_child(lbl)

	_persp_slider = HSlider.new()
	_persp_slider.min_value = 0.0
	_persp_slider.max_value = 1.0
	_persp_slider.step = 0.05
	_persp_slider.value = camera_rig.perspective_depth
	_persp_slider.custom_minimum_size = Vector2(180, 40)
	_persp_slider.value_changed.connect(func(v: float) -> void:
		Settings.perspective_depth = v
		camera_rig.set_perspective_depth(v)
	)
	row.add_child(_persp_slider)

	_comfort_check = CheckButton.new()
	_comfort_check.text = "Comfort / Reduced Motion"
	_comfort_check.custom_minimum_size = Vector2(0, 40)
	_comfort_check.button_pressed = Settings.reduce_motion
	_comfort_check.toggled.connect(func(on: bool) -> void:
		Settings.reduce_motion = on
	)
	vbox.add_child(_comfort_check)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		var cell := camera_rig.screen_to_tile(mb.position)
		if mb.button_index == MOUSE_BUTTON_LEFT:
			world.break_tile(cell, false)
			camera_rig.add_shake(0.35)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if not GameData.is_solid(world.get_tile(cell)):
				world.set_tile(cell, WorldGen.STONE)

func _process(_delta: float) -> void:
	_frame_count += 1
	if _hud_label != null and hud_layer.visible:
		_hud_label.text = "Riven 3D P0 | FOV %.1f° Z=%.1f | Chunks %d | Tris %d | Remesh %.2f ms" % [
			camera_rig.fov, camera_rig.position.z, bridge.chunks_3d.size(), bridge.total_triangles(), bridge.last_remesh_ms]
	if _quit_frames > 0 and _frame_count >= _quit_frames:
		Sfx.clean_quit(0)

func _run_automation() -> void:
	for _i in 12:
		await get_tree().process_frame
	camera_rig.snap_to_target()
	bridge.update_streaming(true)
	bridge.flush_dirty()
	for _i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw

	if _args.has("out"):
		var out_path := String(_args.get("out"))
		var img := get_viewport().get_texture().get_image()
		var err := img.save_jpg(out_path, 0.88) if out_path.ends_with(".jpg") else img.save_png(out_path)
		print("[spike-3d] saved ", out_path, " err=", err, " size=", img.get_size(),
			" fov=", snappedf(camera_rig.fov, 0.01), " z=", snappedf(camera_rig.position.z, 0.01),
			" chunks=", bridge.chunks_3d.size(), " tris=", bridge.total_triangles())
		var feet := bridge.hero_node.global_position
		var ground := roundf(feet.y)
		var img_scale := float(img.get_height()) / get_viewport().get_visible_rect().size.y
		print("[spike-3d] camera elevation=", camera_rig.elevation(),
			" above_ground=", camera_rig.position.y - ground,
			" feet=", feet.y, " ground=", ground,
			" back_row=", camera_rig.unproject_position(Vector3(feet.x, ground, ChunkMesher3D.Z_BACK)).y * img_scale,
			" front_row=", camera_rig.unproject_position(Vector3(feet.x, ground, ChunkMesher3D.Z_FRONT)).y * img_scale,
			" bottom_row=", camera_rig.unproject_position(Vector3(feet.x, ground - 1.0, ChunkMesher3D.Z_FRONT)).y * img_scale,
			" ceiling_front=", camera_rig.unproject_position(Vector3(feet.x, ground + 4.0, ChunkMesher3D.Z_FRONT)).y * img_scale,
			" ceiling_back=", camera_rig.unproject_position(Vector3(feet.x, ground + 4.0, ChunkMesher3D.Z_BACK)).y * img_scale,
			" fraction=", camera_rig.top_fraction_at(ground))

	if _args.has("perf"):
		await _measure_perf(String(_args.get("perf")))

	Sfx.clean_quit(0)

func _measure_perf(out_json: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for _i in 25:
		await RenderingServer.frame_post_draw
	var times: Array[float] = []
	var draws := 0.0
	var tris := 0.0
	var cpu := 0.0
	var gpu := 0.0
	var pipes_start := Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) 		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)
	var last := Time.get_ticks_usec()
	for _i in 90:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		tris += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var pipes_end := Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) 		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)

	# Measure 10 single-tile mine/place remeshes on a loaded chunk.
	var sc := world.gen.spawn_cell
	var probe := Vector2i(sc.x + 2, sc.y + 4)
	var orig := world.get_tile(probe)
	var remesh_samples: Array[float] = []
	for i in 10:
		world.set_tile(probe, WorldGen.AIR if i % 2 == 0 else WorldGen.STONE)
		bridge.flush_dirty()
		remesh_samples.append(bridge.last_remesh_ms)
	world.set_tile(probe, orig)
	bridge.flush_dirty()
	remesh_samples.sort()

	# Measure ETC2 VRAM compression on 512x512 RGBA8 & RGB8 mipmapped textures (matches full biome PBR set).
	var rgba_img := Image.create(512, 512, true, Image.FORMAT_RGBA8)
	rgba_img.fill(Color(0.45, 0.35, 0.28, 1.0))
	var rgba_uncomp := rgba_img.get_data().size()
	var rgba_etc := rgba_img.duplicate() as Image
	var rgba_err := rgba_etc.compress(Image.COMPRESS_ETC2)
	var rgba_comp := rgba_etc.get_data().size()

	var rgb_img := Image.create(512, 512, true, Image.FORMAT_RGB8)
	rgb_img.fill(Color(0.45, 0.35, 0.28, 1.0))
	var rgb_uncomp := rgb_img.get_data().size()
	var rgb_etc := rgb_img.duplicate() as Image
	var rgb_err := rgb_etc.compress(Image.COMPRESS_ETC2)
	var rgb_comp := rgb_etc.get_data().size()

	times.sort()
	var avg := 0.0
	for t in times:
		avg += t
	avg /= float(times.size())
	var res := {
		"renderer": RenderingServer.get_video_adapter_name(),
		"rendering_method": ProjectSettings.get_setting("rendering/renderer/rendering_method", ""),
		"tier": RenderFX.tier(),
		"scaling_3d_scale": get_viewport().scaling_3d_scale,
		"frames": times.size(),
		"avg_ms": avg,
		"median_ms": times[times.size() / 2],
		"p95_ms": times[int(times.size() * 0.95)],
		"render_cpu_ms": cpu / float(times.size()),
		"render_gpu_ms": gpu / float(times.size()),
		"draw_calls": draws / float(times.size()),
		"primitives_in_frame": tris / float(times.size()),
		"pipelines_delta": int(pipes_end - pipes_start),
		"video_mem_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"biome_texture_mb": float(BlockTextures3D.biome_texture_bytes()) / 1048576.0,
		"loaded_chunks": bridge.chunks_3d.size(),
		"loaded_chunk_tris": bridge.total_triangles(),
		"texture_mem_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"remesh_median_ms": remesh_samples[remesh_samples.size() / 2],
		"remesh_max_ms": remesh_samples[-1],
		"etc2_ok": rgba_err == OK and rgb_err == OK,
		"etc2_512_rgba8_uncomp_kb": float(rgba_uncomp) / 1024.0,
		"etc2_512_rgba8_comp_kb": float(rgba_comp) / 1024.0,
		"etc2_512_rgb8_uncomp_kb": float(rgb_uncomp) / 1024.0,
		"etc2_512_rgb8_comp_kb": float(rgb_comp) / 1024.0,
		"biome_19x4_rgba8_uncomp_mb": (float(rgba_uncomp) * 19.0 * 4.0) / 1048576.0,
		"biome_19x4_etc2_rgba8_mb": (float(rgba_comp) * 19.0 * 4.0) / 1048576.0,
		"biome_19x4_etc2_rgb8_mb": (float(rgb_comp) * 19.0 * 4.0) / 1048576.0,
		"biome_149mb_equiv_etc2_rgba8_mb": 149.0 * (float(rgba_comp) / float(rgba_uncomp)),
		"biome_149mb_equiv_etc2_rgb8_mb": 149.0 * (float(rgb_comp) / float(rgba_uncomp)),
	}
	var f := FileAccess.open(out_json, FileAccess.WRITE)
	f.store_string(JSON.stringify(res, "\t"))
	f.close()
	print("[spike-3d] perf ", JSON.stringify(res))
