# Riven Codex 3D — P0 Tech Spike Headless Test Suite
# Follows godot-gdscript-headless-testing (SceneTree runner, explicit counters, real exit code).
# Usage: godot --headless --path . --script res://tests/test_riven3d_p0.gd
extends Node

var passed := 0
var failed := 0

func _ready() -> void:
	await _run_all()
	print("RIVEN3D_P0_RESULTS: %d passed, %d failed" % [passed, failed])
	Sfx.clean_quit(1 if failed > 0 else 0)

func _check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)

func _check_near(actual: float, expected: float, eps: float, label: String) -> void:
	if absf(actual - expected) <= eps:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s: expected %.4f +/- %.4f, got %.4f" % [label, expected, eps, actual])

func _run_all() -> void:
	await get_tree().process_frame
	for t: String in [
		"test_renderer_and_vram_config",
		"test_seed_4242_checksum",
		"test_camera_curve_and_clamp",
		"test_raised_camera",
		"test_comfort_defaults",
		"test_mesher_correctness",
		"test_ao_safe_greedy_merge",
		"test_remesh_on_edit",
		"test_2d_collision_parity_and_scene",
	]:
		var ok = await call(t)
		if ok != true:
			failed += 1
			push_error("FAIL %s: did not finish cleanly" % t)
	await get_tree().process_frame

func test_renderer_and_vram_config() -> bool:
	var method: String = ProjectSettings.get_setting("rendering/renderer/rendering_method", "")
	var method_mob: String = ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", "")
	var etc2_flag: bool = ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc", false)
	_check(method == "gl_compatibility", "renderer is gl_compatibility (got %s)" % method)
	_check(method_mob == "gl_compatibility", "mobile renderer is gl_compatibility (got %s)" % method_mob)
	_check(etc2_flag == true, "import_etc2_astc is true")

	# Verify ETC2 compression on 512x512 RGBA8 and RGB8 mipmapped textures brings 149 MiB biome set well under 128 MiB.
	var img_rgba := Image.create(512, 512, true, Image.FORMAT_RGBA8)
	img_rgba.fill(Color(0.4, 0.3, 0.25, 1.0))
	var uncomp_rgba := img_rgba.get_data().size()
	var err_rgba := img_rgba.compress(Image.COMPRESS_ETC2)
	var comp_rgba := img_rgba.get_data().size()
	_check(err_rgba == OK, "ETC2 RGBA8 compress succeeds")
	_check(comp_rgba < uncomp_rgba / 3, "ETC2 RGBA8 compresses >= 3x (%d -> %d)" % [uncomp_rgba, comp_rgba])

	var img_rgb := Image.create(512, 512, true, Image.FORMAT_RGB8)
	img_rgb.fill(Color(0.4, 0.3, 0.25, 1.0))
	var err_rgb := img_rgb.compress(Image.COMPRESS_ETC2)
	var comp_rgb := img_rgb.get_data().size()
	_check(err_rgb == OK, "ETC2 RGB8 compress succeeds")
	var biome_149_rgba_mb := 149.0 * (float(comp_rgba) / float(uncomp_rgba))
	var biome_149_rgb_mb := 149.0 * (float(comp_rgb) / float(uncomp_rgba))
	_check(biome_149_rgba_mb < 128.0, "149 MiB biome ETC2 RGBA8 < 128 MiB (%.1f MiB)" % biome_149_rgba_mb)
	_check(biome_149_rgb_mb < 64.0, "149 MiB biome ETC2 RGB8 < 64 MiB (%.1f MiB)" % biome_149_rgb_mb)
	return true

func test_seed_4242_checksum() -> bool:
	var w := World.new()
	add_child(w)
	w.setup_with(WorldSettings.make(4242, "Medium", "Classic"))
	var hex := w.gen.checksum()
	_check(hex == "b258fe856eab525062b04ce715b39aa8", "seed 4242 checksum unchanged (got %s)" % hex)
	w.queue_free()
	return true

func test_camera_curve_and_clamp() -> bool:
	_check_near(CameraRig3D.fov_for_depth(0.0), 10.0, 0.001, "perspective 0.0 -> 10 deg")
	_check_near(CameraRig3D.fov_for_depth(0.7), 34.0, 0.001, "perspective 0.7 -> 34 deg")
	_check_near(CameraRig3D.fov_for_depth(1.0), 38.0, 0.001, "perspective 1.0 -> 38 deg")
	_check_near(CameraRig3D.z_for_depth(0.7), 16.0, 0.001, "perspective 0.7 -> Z=16.0")

	# Constant visible vertical height H across entire 0..1 slider range.
	var h0 := CameraRig3D.visible_height()
	for s: float in [0.0, 0.25, 0.5, 0.7, 1.0]:
		var f := CameraRig3D.fov_for_depth(s)
		var z := CameraRig3D.z_for_depth(s)
		var h := 2.0 * z * tan(deg_to_rad(f * 0.5))
		_check_near(h, h0, 0.001, "constant visible height at s=%.2f" % s)

	var cam := CameraRig3D.new()
	add_child(cam)
	cam.set_world_limits(100, 80)
	cam.set_perspective_depth(0.7)
	_check(cam.rotation == Vector3.ZERO, "camera rotation locked at ZERO after depth set")
	cam.snap_to_2d(Vector2(-5000.0, -5000.0))
	_check(cam.position.x > 0.0 and cam.position.y < 0.0, "camera clamped inside world min bounds")
	_check(cam.rotation == Vector3.ZERO, "camera rotation locked at ZERO after min clamp")
	cam.snap_to_2d(Vector2(50000.0, 50000.0))
	_check(cam.position.x < 100.0 and cam.position.y > -80.0, "camera clamped inside world max bounds")
	_check(cam.rotation == Vector3.ZERO, "camera rotation locked at ZERO after max clamp")
	cam.queue_free()
	return true

func test_raised_camera() -> bool:
	var packed := load("res://scenes/spike_3d.tscn") as PackedScene
	var inst := packed.instantiate() as Spike3D
	add_child(inst)
	inst.set_process(false)
	inst.player.set_physics_process(false)
	var cam := inst.camera_rig
	cam.set_physics_process(false)
	inst.bridge.set_physics_process(false)
	inst.bridge.sync_hero()
	var vp := get_viewport().get_visible_rect()
	var feet := inst.bridge.hero_node.global_position
	var hero := Vector3(inst.player.global_position.x / CameraRig3D.TILE, -inst.player.global_position.y / CameraRig3D.TILE, 0.0)
	_check_near(cam.camera_height, 4.4, 0.001, "default camera_height is 4.4 m")

	var baseline_hero := 0.0
	var baseline_feet := 0.0
	var prev_elevation := -1.0
	var first := true
	for s: float in [0.0, 0.25, 0.5, 0.7, 1.0]:
		cam.set_perspective_depth(s)
		cam.snap_to_target()
		var expected_fov := CameraRig3D.fov_for_depth(s)
		match s:
			0.0:
				expected_fov = 10.0
			0.7:
				expected_fov = 34.0
			1.0:
				expected_fov = 38.0
		_check(cam.projection == Camera3D.PROJECTION_FRUSTUM, "off-axis frustum projection at s=%.2f" % s)
		_check(cam.rotation == Vector3.ZERO, "raised camera rotation zero at s=%.2f" % s)
		# Measure the actual projection matrix, not only the stored fov property.
		var proj := cam.get_camera_projection()
		var actual_fov := rad_to_deg(2.0 * atan(1.0 / proj[1][1]))
		_check_near(actual_fov, expected_fov, 0.02, "actual projection FOV at s=%.2f" % s)
		_check_near(cam.fov, expected_fov, 0.001, "stored FOV at s=%.2f" % s)

		var hy := cam.unproject_position(hero).y
		var fy := cam.unproject_position(feet).y
		if first:
			baseline_hero = hy
			baseline_feet = fy
			first = false
		_check_near(hy, baseline_hero, 0.5, "hero screen y stable at s=%.2f" % s)
		_check_near(fy, baseline_feet, 0.5, "hero feet screen y stable at s=%.2f" % s)

		var top := cam.screen_to_world_z0(Vector2(vp.get_center().x, vp.position.y))
		var bottom := cam.screen_to_world_z0(Vector2(vp.get_center().x, vp.end.y))
		_check_near(top.y - bottom.y, CameraRig3D.visible_height(), 0.01, "visible vertical height at s=%.2f" % s)
		_check_near((top.y + bottom.y) * 0.5, hero.y + 0.5, 0.01, "frame centre unchanged at s=%.2f" % s)

		var v0 := cam.unproject_position(hero + Vector3(2.0, -1.0, -0.5))
		var v1 := cam.unproject_position(hero + Vector3(2.0, 1.0, -0.5))
		_check_near(v0.x, v1.x, 0.01, "vertical lines stay vertical at s=%.2f" % s)
		var pick := cam.unproject_position(hero)
		_check(cam.screen_to_world_z0(pick).distance_to(hero) < 0.01, "picking round-trips on Z=0 at s=%.2f" % s)

		_check(cam.elevation() > prev_elevation, "elevation rises with perspective at s=%.2f" % s)
		prev_elevation = cam.elevation()
		if is_zero_approx(s):
			_check_near(cam.elevation(), 0.0, 0.001, "no elevation at near-ortho s=0")
			var near_front := cam.unproject_position(Vector3(feet.x, feet.y, 0.5))
			var near_back := cam.unproject_position(Vector3(feet.x, feet.y, -0.5))
			var near_bottom := cam.unproject_position(Vector3(feet.x, feet.y - 1.0, 0.5))
			var near_ratio := (near_front.y - near_back.y) / (near_bottom.y - near_front.y)
			_check(near_ratio < 0.06, "s=0 top is near-ortho (ratio %.3f)" % near_ratio)

		if is_equal_approx(s, 0.7):
			_check_near(cam.position.y, hero.y + 0.5 + cam.camera_height, 0.001, "camera eye raised by camera_height")
			_check_near(cam.position.y - feet.y, Player.SIZE.y * 0.5 / World.TILE + 0.5 + cam.camera_height, 0.001,
				"camera eye above hero feet")
			var front := cam.unproject_position(Vector3(feet.x, feet.y, ChunkMesher3D.Z_FRONT))
			var back := cam.unproject_position(Vector3(feet.x, feet.y, ChunkMesher3D.Z_BACK))
			var low := cam.unproject_position(Vector3(feet.x, feet.y - 1.0, ChunkMesher3D.Z_FRONT))
			var ratio := (front.y - back.y) / (low.y - front.y)
			var math_ratio := cam.top_fraction_at(feet.y)
			print("RAISED_CAMERA ground row under hero: %.3f of front face" % math_ratio)
			_check(math_ratio >= 0.28, "ground row under hero shows at least 28%% top at s=0.7 (got %.3f)" % math_ratio)
			_check_near(ratio, math_ratio, 0.002, "camera math matches projected ground-row top")
			_check(math_ratio >= 0.30 and math_ratio <= 0.35, "ground row under hero meets 30-35%% target (got %.3f)" % math_ratio)

	# Tunable height applies immediately and preserves framing.
	cam.set_perspective_depth(0.7)
	cam.snap_to_target()
	var before := cam.unproject_position(hero)
	cam.camera_height = 3.0
	_check_near(cam.position.y, hero.y + 0.5 + 3.0, 0.001, "camera_height is tunable")
	_check(cam.unproject_position(hero).distance_to(before) < 0.5, "changing camera_height preserves hero position")
	cam.camera_height = CameraRig3D.DEFAULT_CAMERA_HEIGHT

	# Shake still moves and clears; rotation remains locked during follow.
	cam.add_shake(1.0)
	cam.step_follow(1.0 / 60.0)
	_check(cam.rotation == Vector3.ZERO, "rotation zero during follow and shake")

	# World bounds apply to the visible frame on Z=0.
	cam.cave_blend_provider = Callable()
	cam._cave_blend = 0.0
	cam.set_world_limits(100, 80)
	for s: float in [0.0, 0.7, 1.0]:
		cam.set_perspective_depth(s)
		cam.snap_to_2d(Vector2(-100000.0, -100000.0))
		var tl := cam.screen_to_world_z0(vp.position)
		_check_near(tl.x, 0.0, 0.02, "left world bound at s=%.2f" % s)
		_check_near(tl.y, 0.0, 0.02, "top world bound at s=%.2f" % s)
		cam.snap_to_2d(Vector2(100000.0, 100000.0))
		var br := cam.screen_to_world_z0(vp.end)
		_check_near(br.x, 100.0, 0.02, "right world bound at s=%.2f" % s)
		_check_near(br.y, -80.0, 0.02, "bottom world bound at s=%.2f" % s)
		_check(cam.rotation == Vector3.ZERO, "rotation zero at world bounds at s=%.2f" % s)

	# Deep underground, lower floors show tops and the 4-tile cave ceiling shows its underside.
	for s: float in [0.7, 1.0]:
		cam.set_perspective_depth(s)
		cam._cave_blend = 1.0
		var cx := 50.0
		var floor_y := -40.0
		var centre_2d := Vector2(cx * World.TILE, -(floor_y + Player.SIZE.y * 0.5 / World.TILE) * World.TILE)
		cam.snap_to_2d(centre_2d)
		_check(cam.position.y > floor_y, "cave camera above floor at s=%.2f" % s)
		var ceiling := floor_y + 4.0
		_check(cam.position.y < ceiling - 0.5, "cave camera below 4-tile ceiling at s=%.2f" % s)
		var cf := cam.unproject_position(Vector3(cx, ceiling, 0.5))
		var cb := cam.unproject_position(Vector3(cx, ceiling, -0.5))
		_check(cf.y < cb.y - 1.0, "cave ceiling underside visible at s=%.2f" % s)
		var cave_ratio := cam.top_fraction_at(floor_y)
		print("RAISED_CAMERA cave floor at s=%.1f: elevation %.3f m, top %.3f of front face" % [s, cam.elevation(), cave_ratio])
		_check(cave_ratio >= 0.16, "cave floor top reads clearly at s=%.2f (got %.3f)" % [s, cave_ratio])
		cam._cave_blend = 0.0

	# The real bridge supplies the cave blend.
	var surf := float(inst.world.gen.surface[inst.world.gen.spawn_cell.x])
	var sx := float(inst.world.gen.spawn_cell.x)
	_check_near(inst.bridge._cave_blend_at(Vector2(sx, -surf + 1.0)), 0.0, 0.001, "surface uses full elevation")
	_check_near(inst.bridge._cave_blend_at(Vector2(sx, -surf - 10.0)), 1.0, 0.001, "underground uses reduced elevation")

	inst.queue_free()
	await get_tree().process_frame
	return true


func test_comfort_defaults() -> bool:
	var orig_rm := Settings.reduce_motion
	var orig_sh := Settings.camera_shake
	var orig_pd := Settings.perspective_depth

	_check_near(Settings.camera_shake, 1.0, 0.001, "default camera_shake == 1.0 (full strength)")
	_check(Settings.reduce_motion == false, "default reduce_motion == false (Comfort off by default)")
	_check_near(Settings.perspective_depth, 0.7, 0.001, "default perspective_depth == 0.7")
	_check_near(Settings.shake_amt(), 1.0, 0.001, "default shake_amt() == 1.0")

	var cam := CameraRig3D.new()
	var dummy := Node2D.new()
	add_child(dummy)
	add_child(cam)
	cam.target_2d = dummy
	cam.set_perspective_depth(0.7)

	# Shake active by default; no speed cap by default.
	Settings.reduce_motion = false
	cam.add_shake(0.8)
	_check_near(cam.current_shake(), 0.8, 0.001, "shake active at full strength by default")
	cam.snap_to_2d(Vector2(0.0, 0.0))
	dummy.global_position = Vector2(3200.0, 0.0) # 100 tiles away
	var before_x := cam.position.x
	cam.step_follow(0.1)
	var delta_free := absf(cam.position.x - before_x)
	_check(delta_free > CameraRig3D.MAX_FOLLOW_SPEED * 0.1 * 2.0, "no camera-speed cap by default (moved %.2f m)" % delta_free)

	# Comfort toggle disables shake and restores MAX_FOLLOW_SPEED cap.
	Settings.reduce_motion = true
	cam.add_shake(0.8)
	cam.step_follow(0.016)
	_check_near(cam.current_shake(), 0.0, 0.001, "Comfort mode disables shake")
	cam.snap_to_2d(Vector2(0.0, 0.0))
	dummy.global_position = Vector2(3200.0, 0.0)
	before_x = cam.position.x
	cam.step_follow(0.1)
	var delta_comfort := absf(cam.position.x - before_x)
	_check(delta_comfort <= CameraRig3D.MAX_FOLLOW_SPEED * 0.1 + 0.01, "Comfort mode caps camera speed (moved %.2f m)" % delta_comfort)
	_check(cam.rotation == Vector3.ZERO, "camera rotation still ZERO after step_follow")

	Settings.reduce_motion = orig_rm
	Settings.camera_shake = orig_sh
	Settings.perspective_depth = orig_pd
	cam.queue_free()
	dummy.queue_free()
	return true

func test_mesher_correctness() -> bool:
	var w := World.new()
	add_child(w)
	w.setup_with(WorldSettings.make(4242, "Medium", "Classic"))
	var sc := w.gen.spawn_cell
	var ck := Vector2i(sc.x / World.CHUNK, sc.y / World.CHUNK)
	var res := ChunkMesher3D.build_chunk(w, ck)
	var fg: ArrayMesh = res.fg
	var bg: ArrayMesh = res.bg
	_check(fg != null and res.fg_quads > 0, "fg mesh built for spawn chunk")
	_check(bg != null and res.bg_quads > 0, "bg mesh built for spawn chunk")
	_check(res.fg_quads < res.naive_faces, "greedy merge reduces quad count (%d < %d naive faces)" % [res.fg_quads, res.naive_faces])

	# Verify zero -Z normals and Z bounds [-0.5, +0.5] on fg, Z == -1.0 on bg.
	var fg_arr := fg.surface_get_arrays(0)
	var fg_verts: PackedVector3Array = fg_arr[Mesh.ARRAY_VERTEX]
	var fg_norms: PackedVector3Array = fg_arr[Mesh.ARRAY_NORMAL]
	var bad_neg_z := 0
	var bad_z_range := 0
	for i in fg_verts.size():
		if fg_norms[i].z < -0.5:
			bad_neg_z += 1
		if fg_verts[i].z < -0.51 or fg_verts[i].z > 0.51:
			bad_z_range += 1
	_check(bad_neg_z == 0, "fg mesh NEVER emits -Z back faces (found %d)" % bad_neg_z)
	_check(bad_z_range == 0, "fg mesh Z within [-0.5, +0.5] (bad=%d)" % bad_z_range)

	var bg_arr := bg.surface_get_arrays(0)
	var bg_verts: PackedVector3Array = bg_arr[Mesh.ARRAY_VERTEX]
	var bad_bg_z := 0
	for v in bg_verts:
		if absf(v.z - (-1.0)) > 0.001:
			bad_bg_z += 1
	_check(bad_bg_z == 0, "bg mesh lies strictly on Z = -1.0 (bad=%d)" % bad_bg_z)
	w.queue_free()
	return true

func test_ao_safe_greedy_merge() -> bool:
	var w := World.new()
	add_child(w)
	w.setup_with(WorldSettings.make(4242, "Medium", "Classic"))
	# Pick an interior chunk (1, 1) and clear it + 1-tile border to AIR so we control exact AO & DarkWalls.
	var k := Vector2i(1, 1)
	var x0 := k.x * World.CHUNK
	var y0 := k.y * World.CHUNK
	for gy in range(y0 - 2, y0 + World.CHUNK + 2):
		for gx in range(x0 - 2, x0 + World.CHUNK + 2):
			w.gen.set_t(gx, gy, WorldGen.AIR)

	# Case 1: 4 identical stone blocks in a horizontal row with identical air surroundings -> uniform top/bottom/front merge.
	# Wait: end blocks have air on left/right so their front-face corners differ from interior blocks!
	# Test 6-block row: interior 4 blocks (x0+3..x0+6) have identical neighbors on left/right, so top faces merge into 1 quad!
	for dx in range(2, 8):
		w.gen.set_t(x0 + dx, y0 + 8, WorldGen.STONE)
	var res_flat := ChunkMesher3D.build_chunk(w, k)
	# Count top-face quads emitted in res_flat
	var top_quads_flat := _count_face_quads(res_flat.fg, Vector3(0, 1, 0))
	_check(top_quads_flat == 1, "flat 6-block uniform stone top merges into 1 quad (got %d)" % top_quads_flat)

	# Case 2: Place a stone wall above x0+2 (left end) and x0+5 (middle) -> creates concave corner AO on x0+3 and x0+4/x0+6.
	# Faces with differing corner AO or anisotropic horizontal AO gradient MUST NOT merge together!
	w.gen.set_t(x0 + 2, y0 + 7, WorldGen.STONE)
	w.gen.set_t(x0 + 5, y0 + 7, WorldGen.STONE)
	var res_ao := ChunkMesher3D.build_chunk(w, k)
	var top_quads_ao := _count_face_quads(res_ao.fg, Vector3(0, 1, 0))
	# Exposed top cells on y0+8 are x0+3 (left AO), x0+4 (right AO), x0+6 (left AO), x0+7 (no side AO) + tops of x0+2, x0+5 = 6 separate top quads!
	_check(top_quads_ao >= 5, "AO-differing / anisotropic top faces do NOT merge across AO boundaries (got %d quads)" % top_quads_ao)

	# Verify no emitted top quad has stretched AO (any quad wider than 1 tile must have uniform left/right vertex colors).
	var fg_arr := (res_ao.fg as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = fg_arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = fg_arr[Mesh.ARRAY_NORMAL]
	var cols: PackedColorArray = fg_arr[Mesh.ARRAY_COLOR]
	var bad_stretched := 0
	for q in range(0, verts.size(), 4):
		var width_x := absf(verts[q + 1].x - verts[q].x)
		if width_x > 1.01 and absf(norms[q].y) > 0.5:
			if absf(cols[q].r - cols[q + 1].r) > 0.001 or absf(cols[q + 3].r - cols[q + 2].r) > 0.001:
				bad_stretched += 1
	_check(bad_stretched == 0, "zero greedy-merged quads with stretched horizontal AO (bad=%d)" % bad_stretched)

	w.queue_free()
	return true

func _count_face_quads(mesh: ArrayMesh, want_n: Vector3) -> int:
	if mesh == null:
		return 0
	var arr := mesh.surface_get_arrays(0)
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var count := 0
	for i in range(0, norms.size(), 4):
		if norms[i].dot(want_n) > 0.9:
			count += 1
	return count

func test_remesh_on_edit() -> bool:
	var w := World.new()
	var p := Player.new()
	var cam := CameraRig3D.new()
	var br := World3DBridge.new()
	add_child(w)
	w.setup_with(WorldSettings.make(4242, "Medium", "Classic"))
	p.world = w
	add_child(p)
	var sc := w.gen.spawn_cell
	p.global_position = Vector2((float(sc.x) + 0.5) * World.TILE, (float(sc.y) - 0.5) * World.TILE)
	add_child(cam)
	cam.target_2d = p
	add_child(br)
	br.setup(w, p, cam)

	# Interior tile edit (away from 2-tile DarkWalls chunk border) -> remeshes ONLY 1 chunk.
	var ck := Vector2i(sc.x / World.CHUNK, sc.y / World.CHUNK)
	var interior := Vector2i(ck.x * World.CHUNK + 8, ck.y * World.CHUNK + 8)
	var orig := w.get_tile(interior)
	w.set_tile(interior, WorldGen.AIR if orig != WorldGen.AIR else WorldGen.STONE)
	br.flush_dirty()
	_check(br.last_remeshed_keys.size() == 1 and br.last_remeshed_keys[0] == ck,
		"interior edit remeshes only owning chunk (got %s)" % [br.last_remeshed_keys])
	_check(br.last_remesh_ms > 0.0 and br.last_remesh_ms < 20.0,
		"remesh time measured and sane (%.2f ms)" % br.last_remesh_ms)
	w.set_tile(interior, orig)
	br.flush_dirty()

	# Border tile edit (lx == 0) -> remeshes owning chunk AND left neighbor chunk.
	var border := Vector2i(ck.x * World.CHUNK, ck.y * World.CHUNK + 8)
	var orig_b := w.get_tile(border)
	w.set_tile(border, WorldGen.AIR if orig_b != WorldGen.AIR else WorldGen.STONE)
	br.flush_dirty()
	_check(br.last_remeshed_keys.has(ck) and br.last_remeshed_keys.has(ck + Vector2i(-1, 0)),
		"chunk-edge edit remeshes owning + edge neighbor chunk (got %s)" % [br.last_remeshed_keys])
	w.set_tile(border, orig_b)
	br.flush_dirty()

	br.queue_free()
	cam.queue_free()
	p.queue_free()
	w.queue_free()
	return true

func test_2d_collision_parity_and_scene() -> bool:
	var packed := load("res://scenes/spike_3d.tscn") as PackedScene
	_check(packed != null, "spike_3d.tscn loads")
	var inst := packed.instantiate() as Spike3D
	add_child(inst)
	await get_tree().process_frame
	await get_tree().physics_frame

	_check(inst.world != null and inst.player != null, "2D World and Player authoritative in Spike3D")
	_check(inst.player is CharacterBody2D, "Player is CharacterBody2D")
	_check(inst.camera_rig.current == true, "CameraRig3D is current")
	_check(inst.camera_rig.rotation == Vector3.ZERO, "CameraRig3D rotation is ZERO")

	# Verify hero 3D tracks 2D feet on Z=0 with uniform scale and Y-rotation facing.
	inst.player.facing = -1
	inst.bridge.sync_hero()
	_check(absf(inst.bridge.hero_node.position.z) < 0.001, "hero 3D stays on Z=0 plane")
	_check(inst.bridge.hero_node.scale == Vector3.ONE, "hero 3D keeps uniform Vector3.ONE scale (no negative scale)")
	_check_near(inst.bridge.hero_node.rotation.y, PI, 0.001, "hero facing left rotates Y by PI")
	var expected_feet_y := -(inst.player.global_position.y + Player.SIZE.y * 0.5) / World.TILE
	_check_near(inst.bridge.hero_node.position.y, expected_feet_y, 0.001, "hero 3D feet Y matches 2D Player")

	# Verify zero Decal nodes anywhere in Spike3D (4.7.2 Compatibility unsupported) and transparent QuadMesh blob shadow exists.
	var decal_count := _count_class(inst, "Decal")
	_check(decal_count == 0, "zero Decal nodes in Spike3D (got %d)" % decal_count)
	_check(inst.bridge.blob_shadow != null and inst.bridge.blob_shadow.mesh is QuadMesh, "blob shadow is transparent QuadMesh")

	# Verify MultiMesh torch batching (2 MultiMeshInstance3D nodes for torches).
	var mm_count := _count_class(inst.bridge, "MultiMeshInstance3D")
	_check(mm_count >= 3, "MultiMesh batching active for parallax pines + torch holders + torch flames (got %d)" % mm_count)

	inst.queue_free()
	await get_tree().process_frame
	return true

func _count_class(node: Node, cls: String) -> int:
	var n := 1 if node.get_class() == cls else 0
	for c in node.get_children():
		n += _count_class(c, cls)
	return n
