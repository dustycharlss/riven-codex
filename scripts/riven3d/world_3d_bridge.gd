## Bridges authoritative 2D World + Player (CharacterBody2D) to 3D greedy-meshed chunks,
## Riven Aegis knight stand-in, pooled OmniLight3D torches, cave ambient floor, and parallax pines.
class_name World3DBridge
extends Node3D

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
	player = p
	camera_rig = cam
	if not world.tile_changed.is_connected(_on_tile_changed):
		world.tile_changed.connect(_on_tile_changed)
	if not world.back_wall_changed.is_connected(_on_back_wall_changed):
		world.back_wall_changed.connect(_on_back_wall_changed)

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
	_build_parallax_pines()
	_place_demo_torches()

	# Pre-warm chunk material so mobile shader compilation happens on load, not mid-gameplay.
	BlockTextures3D.chunk_material()
	camera_rig.set_world_limits(world.gen.width, world.gen.height)
	camera_rig.cave_blend_provider = _cave_blend_at
	sync_hero()
	camera_rig.snap_to_target()
	update_streaming(true)
	flush_dirty()

func _setup_lighting_and_env() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun3D"
	sun.rotation_degrees = Vector3(-42.0, -28.0, 0.0)
	sun.light_color = Color(1.0, 0.92, 0.78)
	sun.light_energy = 1.15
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
	env.background_mode = Environment.BG_SKY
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

## Riven Aegis (knight) stand-in capsule + helm/cape/glowing rune sword proportions (~1.65 m tall).
## Blob shadow uses a transparent QuadMesh (never Decal, which is unsupported on 4.7.2 Compatibility).
func _build_hero_standin() -> void:
	hero_node = Node3D.new()
	hero_node.name = "HeroStandin"
	add_child(hero_node)

	var armor_mat := StandardMaterial3D.new()
	armor_mat.albedo_color = Color(0.56, 0.64, 0.76)
	armor_mat.metallic = 0.65
	armor_mat.roughness = 0.35

	var cape_mat := StandardMaterial3D.new()
	cape_mat.albedo_color = Color(0.14, 0.24, 0.48)
	cape_mat.roughness = 0.85

	var sword_mat := StandardMaterial3D.new()
	sword_mat.albedo_color = Color(0.32, 0.78, 1.0)
	sword_mat.emission_enabled = true
	sword_mat.emission = Color(0.24, 0.74, 1.0)
	sword_mat.emission_energy_multiplier = 2.2
	sword_mat.roughness = 0.2

	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.26
	cap.height = 1.25
	body.mesh = cap
	body.position = Vector3(0.0, 0.65, 0.0)
	body.material_override = armor_mat
	hero_node.add_child(body)

	var helm := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.22
	sph.height = 0.44
	helm.mesh = sph
	helm.position = Vector3(0.0, 1.38, 0.0)
	helm.material_override = armor_mat
	hero_node.add_child(helm)

	var cape := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(0.14, 0.95, 0.36)
	cape.mesh = cbox
	cape.position = Vector3(-0.26, 0.72, -0.04)
	cape.rotation_degrees = Vector3(0.0, 0.0, -14.0)
	cape.material_override = cape_mat
	hero_node.add_child(cape)

	var sword := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(0.88, 0.11, 0.06)
	sword.mesh = sbox
	sword.position = Vector3(0.46, 0.68, 0.16)
	sword.rotation_degrees = Vector3(0.0, 0.0, -16.0)
	sword.material_override = sword_mat
	hero_node.add_child(sword)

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

## Lightweight low-poly parallax pine silhouettes on Z = -16..-28 behind the surface.
func _build_parallax_pines() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = 2.2
	cone.height = 9.5
	cone.radial_segments = 6
	cone.rings = 1
	# Keep the original pine silhouette and add a lower section hidden behind the foreground.
	var lower := CylinderMesh.new()
	lower.top_radius = cone.bottom_radius
	lower.bottom_radius = cone.bottom_radius
	lower.height = 16.0
	lower.radial_segments = cone.radial_segments
	lower.rings = 0
	lower.cap_top = false
	var st := SurfaceTool.new()
	st.append_from(cone, 0, Transform3D.IDENTITY)
	st.append_from(lower, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, -cone.height * 0.5 - lower.height * 0.5, 0.0)))
	mm.mesh = st.commit()
	var sc := world.gen.spawn_cell
	var count := 36
	mm.instance_count = count
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.24, 0.22)
	mat.roughness = 0.95
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "ParallaxPines"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in count:
		var gx := sc.x - 45 + i * 3 + (i % 2)
		var cx := clampi(gx, 2, world.gen.width - 3)
		var sy := float(world.gen.surface[cx])
		var z := -14.0 - float((i * 7) % 14)
		var s := 0.8 + float((i * 11) % 6) * 0.18
		var xf := Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3(float(gx), -sy + 3.5 * s, z))
		mm.set_instance_transform(i, xf)
	_parallax_root.add_child(mmi)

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
	_rebuild_torch_multimesh()
	light_pool.set_sources(_torch_positions)

func add_torch_cell(c: Vector2i) -> void:
	_add_torch_at(c)
	_rebuild_torch_multimesh()
	light_pool.set_sources(_torch_positions)

func _add_torch_at(c: Vector2i) -> void:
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
	env.background_mode = Environment.BG_COLOR if t > 0.85 else Environment.BG_SKY
	env.background_color = CAVE_AMBIENT_COL

func _on_tile_changed(cell: Vector2i, _old_id: int, _new_id: int) -> void:
	mark_cell_dirty(cell)

func _on_back_wall_changed(cell: Vector2i) -> void:
	mark_cell_dirty(cell)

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

func flush_dirty() -> void:
	last_remeshed_keys.clear()
	while not dirty_chunks.is_empty():
		var k: Vector2i = dirty_chunks.pop_front()
		_dirty_set.erase(k)
		if chunks_3d.has(k):
			_rebuild_chunk(k)
			last_remeshed_keys.append(k)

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
