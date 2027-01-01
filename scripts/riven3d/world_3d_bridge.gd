## Bridges authoritative 2D World + Player (CharacterBody2D) to 3D greedy-meshed chunks,
## Riven Aegis knight stand-in, pooled OmniLight3D torches, cave ambient floor, and parallax pines.
class_name World3DBridge
extends Node3D

signal torch_placed(world_pos: Vector3)
signal torch_removed(world_pos: Vector3)

const TILE := 32.0
const CHUNK := World.CHUNK
const LOAD_RADIUS := Vector2i(2, 2)     # 25 loaded chunks (5x5)
const UNLOAD_RADIUS := Vector2i(4, 3)

const CAVE_AMBIENT_COL := Color(0.11, 0.12, 0.16)
const CAVE_AMBIENT_ENERGY := 0.42       # >= 0.35 floor so caves stay readable on phones
const SURFACE_AMBIENT_COL := Color(0.56, 0.64, 0.78)
const SURFACE_AMBIENT_ENERGY := 0.72

var world: World
var player: Player
var camera_rig: CameraRig3D
var light_pool: LightPool3D
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var hero_node: Node3D
var ashwood_props: AshwoodProps3D
var torch_echo: TorchEchoSystem
var hero_rim: OmniLight3D
var _parallax_layers: Array[MeshInstance3D] = []
var _echo_focus := Vector2(INF, INF)
var _echo_new_torch := Vector2i(-99999, -99999)
var blob_shadow: MeshInstance3D
var _chunks_root: Node3D
var _props_root: Node3D
var _parallax_root: Node3D

var chunks_3d: Dictionary = {}          # Vector2i -> {"fg": MeshInstance3D, "bg": MeshInstance3D, "stats": Dictionary}
var dirty_chunks: Array[Vector2i] = []
var _dirty_set: Dictionary = {}
var _focus_chunk := Vector2i(-99999, -99999)
var _torch_positions: Array[Vector3] = []
var _torch_holder_mmi: MultiMeshInstance3D
var _torch_flame_mmi: MultiMeshInstance3D

var last_remesh_ms := 0.0
var max_remesh_ms := 0.0
var remesh_count := 0
var last_remeshed_keys: Array[Vector2i] = []

func setup(w: World, p: Player, cam: CameraRig3D) -> void:
	world = w
	world.set_meta(ChunkMesher3D.CAVE_CACHE, {})
	player = p
	camera_rig = cam
	if not world.tile_changed.is_connected(_on_tile_changed):
		world.tile_changed.connect(_on_tile_changed)
	if not world.back_wall_changed.is_connected(_on_back_wall_changed):
		world.back_wall_changed.connect(_on_back_wall_changed)
	if not world.game_torch_changed.is_connected(_on_game_torch_changed):
		world.game_torch_changed.connect(_on_game_torch_changed)
	if not world.game_torches_reset.is_connected(_sync_game_torches):
		world.game_torches_reset.connect(_sync_game_torches)

	_chunks_root = Node3D.new()
	_chunks_root.name = "Chunks3D"
	add_child(_chunks_root)

	_props_root = Node3D.new()
	_props_root.name = "Props3D"
	add_child(_props_root)

	_parallax_root = Node3D.new()
	_parallax_root.name = "Parallax3D"
	add_child(_parallax_root)

	light_pool = LightPool3D.new()
	light_pool.name = "LightPool3D"
	add_child(light_pool)

	_setup_lighting_and_env()
	_build_hero_standin()
	_build_parallax_background()
	ashwood_props = AshwoodProps3D.new()
	ashwood_props.name = "AshwoodProps3D"
	_props_root.add_child(ashwood_props)
	ashwood_props.setup(world)
	_setup_torch_echo()
	_place_demo_torches()

	# Pre-warm chunk material so mobile shader compilation happens on load, not mid-gameplay.
	BlockTextures3D.chunk_material()
	camera_rig.set_world_limits(world.gen.width, world.gen.height)
	camera_rig.cave_blend_provider = _cave_blend_at
	sync_hero()
	camera_rig.snap_to_target()
	update_streaming(true)
	flush_dirty()
	_sync_game_torches()
	_update_environment_for_depth()
	_refresh_echoes(false)
	_flush_props()
	_refresh_echoes(true)
	_update_parallax()

func _setup_lighting_and_env() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun3D"
	sun.rotation_degrees = Vector3(-34.0, 32.0, 0.0)
	sun.light_color = Color("#ffdca8")
	sun.light_energy = 1.30
	sun.shadow_enabled = false   # 0 real-time shadows on mobile Compatibility
	add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.42, 0.68)
	sky_mat.sky_horizon_color = Color(0.76, 0.69, 0.58)
	# The raised camera looks below the horizon; use a distant forest colour there.
	sky_mat.ground_bottom_color = Color(0.34, 0.41, 0.36)
	sky_mat.ground_horizon_color = Color(0.40, 0.46, 0.40)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.72, 0.68, 0.60)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = SURFACE_AMBIENT_COL
	env.ambient_light_energy = SURFACE_AMBIENT_ENERGY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.glow_enabled = false

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnv3D"
	world_env.environment = env
	add_child(world_env)

## Riven Aegis v2: 1.73 m, origin at feet, +X facing. Facing changes only through Y rotation.
## Blob shadow uses a transparent QuadMesh (never Decal, which is unsupported on 4.7.2 Compatibility).
func _build_hero_standin() -> void:
	hero_node = Node3D.new()
	hero_node.name = "HeroAegisV2"
	add_child(hero_node)
	var packed := load("res://assets/riven3d/characters/hero/aegis_v2.glb") as PackedScene
	var model := packed.instantiate() as Node3D
	model.name = "AegisV2"
	hero_node.add_child(model)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	hero_rim = OmniLight3D.new()
	hero_rim.name = "HeroCaveRim"
	hero_rim.light_color = Color("#78b8ff")
	hero_rim.light_energy = 1.2
	hero_rim.omni_range = 3.5
	hero_rim.shadow_enabled = false
	hero_rim.visible = false
	add_child(hero_rim)

	# Transparent QuadMesh blob shadow (gl_compatibility safe; no Decal node).
	blob_shadow = MeshInstance3D.new()
	blob_shadow.name = "HeroBlobShadow"
	var qm := QuadMesh.new()
	qm.size = Vector2(0.95, 0.95)
	blob_shadow.mesh = qm
	blob_shadow.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	blob_shadow.position = Vector3(0.0, 0.03, 0.0)
	var sh_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var dx := (float(x) + 0.5) / 16.0 - 1.0
			var dy := (float(y) + 0.5) / 16.0 - 1.0
			var d := sqrt(dx * dx + dy * dy)
			var a := clampf(1.0 - d, 0.0, 1.0)
			sh_img.set_pixel(x, y, Color(0.0, 0.0, 0.0, a * a * 0.55))
	var sh_mat := StandardMaterial3D.new()
	sh_mat.albedo_texture = ImageTexture.create_from_image(sh_img)
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blob_shadow.material_override = sh_mat
	hero_node.add_child(blob_shadow)

func _build_parallax_background() -> void:
	# One textured mesh per layer. The lower extension continues the same texture without a seam.
	for i in 2:
		var limit := 0.998 if i == 0 else 0.62
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rows := [Vector2(0.5, 0.0), Vector2(0.5 - limit, limit), Vector2(-3.0, limit)]
		for r in range(2):
			var top: Vector2 = rows[r]
			var bot: Vector2 = rows[r + 1]
			var ps := [
				Vector3(-1.5, top.x, 0), Vector3(1.5, top.x, 0),
				Vector3(1.5, bot.x, 0), Vector3(-1.5, bot.x, 0)]
			var us := [
				Vector2(-1.0, top.y), Vector2(2.0, top.y),
				Vector2(2.0, bot.y), Vector2(-1.0, bot.y)]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3(0, 0, 1))
				st.set_uv(us[idx])
				st.add_vertex(ps[idx])
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/ashwood_parallax.gdshader")
		var tex_name := "bg_far_mountains" if i == 0 else "bg_mid_pines"
		mat.set_shader_parameter("layer_tex", load(BlockTextures3D.ART_DIR + tex_name + ".png"))
		mat.set_shader_parameter("haze", 0.58 if i == 0 else 0.36)
		mat.set_shader_parameter("bottom_limit", limit)
		mat.render_priority = -10 + i
		var node := MeshInstance3D.new()
		node.name = "ParallaxFarMountains" if i == 0 else "ParallaxMidPines"
		node.mesh = st.commit()
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_parallax_root.add_child(node)
		_parallax_layers.append(node)

func _update_parallax() -> void:
	if camera_rig == null or _parallax_layers.is_empty():
		return
	var focus := camera_rig.focus_xy()
	var gx := clampi(int(round(focus.x)), 0, world.gen.width - 1)
	var depth := -float(world.gen.surface[gx]) - focus.y
	_parallax_root.visible = depth < 8.8
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / vp.y if vp.y > 0.0 else 16.0 / 9.0
	for i in _parallax_layers.size():
		var node := _parallax_layers[i]
		var z := -52.0 if i == 0 else -36.0
		var ratio := (camera_rig.position.z - z) / maxf(0.1, camera_rig.position.z)
		var h := CameraRig3D.visible_height()
		var center := Vector2(focus.x, camera_rig.position.y + (focus.y - camera_rig.position.y) * ratio)
		if camera_rig.debug_ab_camera:
			var forward := -camera_rig.basis.z
			var distance := (camera_rig.position.z - z) / maxf(0.1, -forward.z)
			var c := camera_rig.position + forward * distance
			center = Vector2(c.x, c.y)
			ratio = distance / 10.8
			h = 2.0 * 10.8 * tan(deg_to_rad(26.0))
		var view_h := h * ratio
		var image_h := view_h * (0.78 if i == 0 else 1.0)
		var image_w := maxf(image_h * 2.0, view_h * aspect * 0.65)
		var bottom_limit := 1.0 if i == 0 else 0.62
		var base := center.y - view_h * (0.16 if i == 0 else 0.18)
		# Gentle vertical parallax while keeping the lower edge behind the foreground.
		var surface_offset := clampf((-float(world.gen.surface[gx]) - focus.y) * (0.08 if i == 0 else 0.16), -0.8, 0.6)
		base += surface_offset * ratio
		var top := base + image_h * bottom_limit
		node.scale = Vector3(image_w, image_h, 1.0)
		node.position = Vector3(center.x, top - image_h * 0.5, z)
		var mat := node.material_override as ShaderMaterial
		var factor := 0.10 if i == 0 else 0.24
		mat.set_shader_parameter("offset_x", fposmod(focus.x * factor * ratio / image_w, 1.0))
		mat.set_shader_parameter("darkness", clampf((depth - 2.0) / 6.0, 0.0, 1.0) * 0.8)
	if ashwood_props != null:
		ashwood_props.update_ruin_grounding(camera_rig)

func _process(_delta: float) -> void:
	_update_parallax()
	if ashwood_props != null:
		ashwood_props.flush()

func _place_demo_torches() -> void:
	_torch_positions.clear()
	var stick := BoxMesh.new()
	stick.size = Vector3(0.12, 0.42, 0.12)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.32, 0.20, 0.12)
	wmat.roughness = 0.9
	var holder_mm := MultiMesh.new()
	holder_mm.transform_format = MultiMesh.TRANSFORM_3D
	holder_mm.mesh = stick
	_torch_holder_mmi = MultiMeshInstance3D.new()
	_torch_holder_mmi.name = "TorchHoldersMM"
	_torch_holder_mmi.multimesh = holder_mm
	_torch_holder_mmi.material_override = wmat
	_torch_holder_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_props_root.add_child(_torch_holder_mmi)

	var fmesh := SphereMesh.new()
	fmesh.radius = 0.14
	fmesh.height = 0.28
	fmesh.radial_segments = 8
	fmesh.rings = 4
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.85, 0.35)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.68, 0.18)
	fmat.emission_energy_multiplier = 3.5
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var flame_mm := MultiMesh.new()
	flame_mm.transform_format = MultiMesh.TRANSFORM_3D
	flame_mm.mesh = fmesh
	_torch_flame_mmi = MultiMeshInstance3D.new()
	_torch_flame_mmi.name = "TorchFlamesMM"
	_torch_flame_mmi.multimesh = flame_mm
	_torch_flame_mmi.material_override = fmat
	_torch_flame_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_props_root.add_child(_torch_flame_mmi)

	var sc := world.gen.spawn_cell
	# Surface torches near spawn + cave torches in open pockets below spawn.
	_add_torch_at(Vector2i(sc.x - 4, sc.y - 1))
	_add_torch_at(Vector2i(sc.x + 5, sc.y - 1))
	var found := 0
	for dy in range(6, 42, 4):
		for dx in range(-20, 21, 5):
			var gx := clampi(sc.x + dx, 4, world.gen.width - 5)
			var gy := clampi(sc.y + dy, 4, world.gen.height - 5)
			if not GameData.is_solid(world.gen.get_t(gx, gy)) and world.back_support(Vector2i(gx, gy)):
				_add_torch_at(Vector2i(gx, gy))
				found += 1
				if found >= 10:
					break
		if found >= 10:
			break
	_demo_torch_cells = _torch_cells.duplicate()
	_rebuild_torch_multimesh()
	light_pool.set_sources(_torch_positions)

static func cell_world_pos(c: Vector2i) -> Vector3:
	return Vector3(float(c.x) + 0.5, -(float(c.y) + 0.5), 0.0)

func add_torch_cell(c: Vector2i) -> void:
	if _torch_cells.has(c):
		return
	_add_torch_at(c)
	_rebuild_torch_multimesh()
	light_pool.set_sources(_torch_positions)
	torch_placed.emit(cell_world_pos(c))

func remove_torch_cell(c: Vector2i) -> void:
	if not _torch_cells.erase(c):
		return
	_torch_positions.erase(Vector3(float(c.x) + 0.5, -(float(c.y) + 0.5), -0.15))
	_rebuild_torch_multimesh()
	light_pool.set_sources(_torch_positions)
	torch_removed.emit(cell_world_pos(c))

func _add_torch_at(c: Vector2i) -> void:
	if _torch_cells.has(c):
		return
	_torch_cells[c] = true
	var p := Vector3(float(c.x) + 0.5, -(float(c.y) + 0.5), -0.15)
	_torch_positions.append(p)

func _rebuild_torch_multimesh() -> void:
	var n := _torch_positions.size()
	_torch_holder_mmi.multimesh.instance_count = n
	_torch_flame_mmi.multimesh.instance_count = n
	for i in n:
		var p := _torch_positions[i]
		_torch_holder_mmi.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, p.y - 0.12, -0.35)))
		_torch_flame_mmi.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, p.y + 0.14, -0.35)))

func sync_hero() -> void:
	if player == null or hero_node == null:
		return
	var p2 := player.global_position
	# Player origin is centered horizontally, feet at p2.y + Player.SIZE.y * 0.5.
	var feet_y := -(p2.y + Player.SIZE.y * 0.5) / TILE
	hero_node.position = Vector3(p2.x / TILE, feet_y, 0.0)
	hero_node.scale = Vector3.ONE
	hero_node.rotation.y = 0.0 if player.facing >= 0 else PI
	if hero_rim != null:
		hero_rim.position = hero_node.position + Vector3(0.0, 1.1, -1.6)

## 0 on the surface, 1 deep underground; same depth range as the cave lighting.
func _cave_blend_at(focus: Vector2) -> float:
	var gx := clampi(int(round(focus.x)), 0, world.gen.width - 1)
	var depth := -float(world.gen.surface[gx]) - focus.y
	return smoothstep(2.0, 8.0, depth)

func _update_environment_for_depth() -> void:
	if world_env == null or world_env.environment == null or camera_rig == null:
		return
	var gx := clampi(int(round(camera_rig.position.x)), 0, world.gen.width - 1)
	var surf_y := -float(world.gen.surface[gx])
	var depth := surf_y - camera_rig.focus_xy().y   # > 0 underground
	var t := clampf((depth - 2.0) / 6.0, 0.0, 1.0)
	var env := world_env.environment
	env.ambient_light_color = SURFACE_AMBIENT_COL.lerp(CAVE_AMBIENT_COL, t)
	env.ambient_light_energy = lerpf(SURFACE_AMBIENT_ENERGY, CAVE_AMBIENT_ENERGY, t)
	sun.light_energy = lerpf(1.15, 0.08, t)
	if hero_rim != null:
		hero_rim.visible = t > 0.5
	# A solid sky colour avoids the mirrored parallax band produced behind transparent
	# layers by the procedural sky on the Compatibility renderer.
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.72, 0.68, 0.60).lerp(CAVE_AMBIENT_COL, t)

func _on_tile_changed(cell: Vector2i, old_id: int, new_id: int) -> void:
	mark_cell_dirty(cell)
	if GameData.is_solid(old_id) != GameData.is_solid(new_id):
		_invalidate_caves(cell)

func _on_back_wall_changed(cell: Vector2i) -> void:
	mark_cell_dirty(cell)

func _invalidate_caves(cell: Vector2i) -> void:
	var cache: Dictionary = world.get_meta(ChunkMesher3D.CAVE_CACHE, {})
	var owner := ChunkMesher3D.cave_owner(Vector2i(floori(float(cell.x) / CHUNK), floori(float(cell.y) / CHUNK)))
	for k: Vector2i in [owner]:
		if not cache.has(k):
			continue
		var before: Array = cache[k]
		cache.erase(k)
		var after := ChunkMesher3D.caves_for_chunk(world, k)
		if before == after:
			continue
		_queue_dirty(k)
		for cave: Dictionary in before + after:
			var rect: Rect2i = cave["rect"]
			for cy in range(floori(float(rect.position.y) / CHUNK), floori(float(rect.end.y - 1) / CHUNK) + 1):
				for cx in range(floori(float(rect.position.x) / CHUNK), floori(float(rect.end.x - 1) / CHUNK) + 1):
					_queue_dirty(Vector2i(cx, cy))

## Mark only the chunk owning `cell`, plus edge-adjacent neighbor chunks when `cell` is within
## DarkWalls / face-culling reach of a chunk border (2 tiles for DarkWalls Chebyshev distance).
func mark_cell_dirty(cell: Vector2i) -> void:
	var k := Vector2i(floori(float(cell.x) / CHUNK), floori(float(cell.y) / CHUNK))
	_queue_dirty(k)
	var lx := posmod(cell.x, CHUNK)
	var ly := posmod(cell.y, CHUNK)
	var dx_list: Array[int] = [0]
	var dy_list: Array[int] = [0]
	if lx <= 1:
		dx_list.append(-1)
	if lx >= CHUNK - 2:
		dx_list.append(1)
	if ly <= 1:
		dy_list.append(-1)
	if ly >= CHUNK - 2:
		dy_list.append(1)
	for dy in dy_list:
		for dx in dx_list:
			if dx != 0 or dy != 0:
				_queue_dirty(k + Vector2i(dx, dy))

func _queue_dirty(k: Vector2i) -> void:
	if not chunks_3d.has(k):
		return
	if _dirty_set.has(k):
		return
	_dirty_set[k] = true
	dirty_chunks.append(k)

func _remesh_budget() -> int:
	return 1 if RenderFX.tier() == "low" else 2

func process_dirty_queue() -> void:
	last_remeshed_keys.clear()
	var budget := _remesh_budget()
	var done := 0
	while not dirty_chunks.is_empty() and done < budget:
		var k: Vector2i = dirty_chunks.pop_front()
		_dirty_set.erase(k)
		if chunks_3d.has(k):
			_rebuild_chunk(k)
			last_remeshed_keys.append(k)
			done += 1
	_flush_props()

func flush_dirty() -> void:
	last_remeshed_keys.clear()
	while not dirty_chunks.is_empty():
		var k: Vector2i = dirty_chunks.pop_front()
		_dirty_set.erase(k)
		if chunks_3d.has(k):
			_rebuild_chunk(k)
			last_remeshed_keys.append(k)
	_flush_props()

func _flush_props() -> void:
	if ashwood_props != null:
		ashwood_props.flush()

func _rebuild_chunk(k: Vector2i) -> void:
	var res := ChunkMesher3D.build_chunk(world, k)
	var entry: Dictionary = chunks_3d[k]
	var fg: MeshInstance3D = entry.fg
	var bg: MeshInstance3D = entry.bg
	fg.mesh = res.fg
	fg.visible = res.fg != null
	bg.mesh = res.bg
	bg.visible = res.bg != null
	entry.stats = res
	if ashwood_props != null:
		ashwood_props.rebuild_chunk(k)
	var ms := float(res.remesh_ms)
	last_remesh_ms = ms
	max_remesh_ms = maxf(max_remesh_ms, ms)
	remesh_count += 1

func _load_chunk(k: Vector2i) -> void:
	if chunks_3d.has(k):
		return
	var max_cx := int(ceil(float(world.gen.width) / float(CHUNK))) - 1
	var max_cy := int(ceil(float(world.gen.height) / float(CHUNK))) - 1
	if k.x < 0 or k.y < 0 or k.x > max_cx or k.y > max_cy:
		return
	var mat := BlockTextures3D.chunk_material()
	var fg := MeshInstance3D.new()
	fg.name = "ChunkFG_%d_%d" % [k.x, k.y]
	fg.material_override = mat
	fg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chunks_root.add_child(fg)

	var bg := MeshInstance3D.new()
	bg.name = "ChunkBG_%d_%d" % [k.x, k.y]
	bg.material_override = mat
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chunks_root.add_child(bg)

	chunks_3d[k] = {"fg": fg, "bg": bg, "stats": {}}
	_rebuild_chunk(k)

func _unload_chunk(k: Vector2i) -> void:
	if not chunks_3d.has(k):
		return
	var entry: Dictionary = chunks_3d[k]
	(entry.fg as MeshInstance3D).queue_free()
	(entry.bg as MeshInstance3D).queue_free()
	chunks_3d.erase(k)
	if ashwood_props != null:
		ashwood_props.remove_chunk(k)
	_dirty_set.erase(k)

func update_streaming(immediate := false) -> void:
	if camera_rig == null:
		return
	var fc := Vector2i(floori(camera_rig.position.x / float(CHUNK)), floori(-camera_rig.focus_xy().y / float(CHUNK)))
	if not immediate and fc == _focus_chunk:
		return
	_focus_chunk = fc
	for cy in range(fc.y - LOAD_RADIUS.y, fc.y + LOAD_RADIUS.y + 1):
		for cx in range(fc.x - LOAD_RADIUS.x, fc.x + LOAD_RADIUS.x + 1):
			_load_chunk(Vector2i(cx, cy))
	var to_drop: Array[Vector2i] = []
	for k: Vector2i in chunks_3d:
		if absi(k.x - fc.x) > UNLOAD_RADIUS.x or absi(k.y - fc.y) > UNLOAD_RADIUS.y:
			to_drop.append(k)
	for k in to_drop:
		_unload_chunk(k)

func total_triangles() -> int:
	var n := 0
	for entry: Dictionary in chunks_3d.values():
		var st: Dictionary = entry.stats
		n += int(st.get("fg_tris", 0)) + int(st.get("bg_tris", 0))
	return n

func _physics_process(_delta: float) -> void:
	sync_hero()
	update_streaming(false)
	process_dirty_queue()
	if light_pool != null and camera_rig != null:
		light_pool.update_for_focus(camera_rig.focus_xy())
	_update_environment_for_depth()
	_refresh_echoes(false)

var _torch_cells: Dictionary = {}
var _game_torch_cells: Dictionary = {}
var _demo_torch_cells: Dictionary = {}
var _initializing_torches := false

func _setup_torch_echo() -> void:
	var packed := load("res://scripts/riven3d/torch_echo.tscn") as PackedScene
	torch_echo = packed.instantiate() as TorchEchoSystem
	torch_echo.world_seed = world.gen.seed_value
	torch_echo.max_echoes_on_screen = 8
	torch_echo.echo_torch_mesh = AshwoodProps3D.mesh_from(AshwoodProps3D.ROOT + "v7/echo_torch_v7.glb")
	torch_echo.cave_tier_resolver = _torch_cave_tier
	add_child(torch_echo)
	var echo_torches := torch_echo.get_node("EchoTorchMultiMesh") as MultiMeshInstance3D
	echo_torches.material_override = AshwoodProps3D.material(false, true, Color.WHITE, 0.85)
	torch_echo.bind_emitter(self)
	torch_placed.connect(_on_echo_source_placed)
	torch_removed.connect(_on_echo_source_removed)


func _torch_cave_tier(pos: Vector3) -> int:
	if world == null:
		return 0
	var c := Vector2i(floori(pos.x), floori(-pos.y))
	if c.x < 0 or c.y < 0 or c.x >= world.gen.width or c.y >= world.gen.height:
		return 0
	if c.y <= int(world.gen.surface[c.x]):
		return 0
	var cave := ChunkMesher3D.cave_at(world, c)
	if not cave.is_empty():
		return int(cave["tier"])
	for d: Vector2i in [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
		cave = ChunkMesher3D.cave_at(world, c + d)
		if not cave.is_empty():
			return int(cave["tier"])
	return 1

func _on_echo_source_placed(pos: Vector3) -> void:
	_echo_new_torch = Vector2i(floori(pos.x), floori(-pos.y))
	_refresh_echoes(true)

func _on_echo_source_removed(_pos: Vector3) -> void:
	_echo_new_torch = Vector2i(-99999, -99999)
	_refresh_echoes(true)

func _refresh_echoes(force := false) -> void:
	if torch_echo == null or camera_rig == null or _initializing_torches:
		return
	var focus := camera_rig.focus_xy()
	if not force and focus.distance_squared_to(_echo_focus) < 4.0:
		return
	_echo_focus = focus
	var candidates: Array[Vector2i] = []
	for c: Vector2i in _torch_cells:
		var p := Vector2(float(c.x) + 0.5, -float(c.y) - 0.5)
		if absf(p.x - focus.x) <= 16.0 and absf(p.y - focus.y) <= 10.0 and c.y > int(world.gen.surface[clampi(c.x, 0, world.gen.width - 1)]):
			candidates.append(c)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a == b:
			return false
		if a == _echo_new_torch:
			return true
		if b == _echo_new_torch:
			return false
		var da := Vector2(float(a.x) + 0.5, -float(a.y) - 0.5).distance_squared_to(focus)
		var db := Vector2(float(b.x) + 0.5, -float(b.y) - 0.5).distance_squared_to(focus)
		if da == db:
			return a.x < b.x if a.x != b.x else a.y < b.y
		return da < db)
	torch_echo.clear_all_echoes()
	for c in candidates:
		torch_echo.on_torch_placed(cell_world_pos(c))
		if torch_echo.get_active_count() >= 8:
			break

func _on_game_torch_changed(c: Vector2i, placed: bool) -> void:
	if placed:
		if _game_torch_cells.has(c):
			return
		_game_torch_cells[c] = true
		add_torch_cell(c)
	else:
		if not _game_torch_cells.erase(c):
			return
		remove_torch_cell(c)
		if _demo_torch_cells.has(c):
			add_torch_cell(c)

func _sync_game_torches() -> void:
	var current: Dictionary = {}
	if world.has_meta("raid_director"):
		var ref: WeakRef = world.get_meta("raid_director")
		var director: Object = ref.get_ref()
		if director != null:
			for pc in director.call("all_pieces"):
				if pc != null and is_instance_valid(pc) and not pc.removed and RaidPiece.is_torch(pc.kind):
					current[pc.cell] = true
	for c: Vector2i in _game_torch_cells.keys():
		if not current.has(c):
			_on_game_torch_changed(c, false)
	for c: Vector2i in current:
		if not _game_torch_cells.has(c):
			_on_game_torch_changed(c, true)
