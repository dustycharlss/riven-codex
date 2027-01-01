class_name TorchEchoSystem
extends Node3D
## Procedural Background Torches ("Torch Echo") for Riven Codex (Godot 4.7 gl_compatibility).
##
## When the player places a torch on the play plane (Z = 0), deterministically spawns
## 1-3 cheap background "echo" torches + additive radial glow cards on the receding cave
## rings behind and around that cell so cave depth lights up with ZERO extra OmniLight3D nodes.
##
## Phone budget guarantees:
##   - Hard cap on active echo torches (default <= 8 via MultiMeshInstance3D pool)
##   - Zero OmniLight3D created for echoes (real lights reserved for player torches, <= 4 visible)
##   - 2 draw calls total (1 MultiMesh for echo torches + 1 MultiMesh for glow cards)
##   - Deterministic from (world_seed, cell_x, cell_y) so saves reproduce exact placement

signal echoes_updated(active_count: int)

enum CaveTier {
	NONE = 0,
	SMALL_POCKET = 1,   ## 1 ring  (Z -1..-2)  -> 1 echo torch
	MEDIUM_CAVE = 2,    ## 4 rings (Z -1..-4.5)-> 2 echo torches
	LARGE_CAVERN = 3,   ## 7 rings (Z -1..-10) -> 3 echo torches
}

@export_group("World & Determinism")
## WorldGen seed so saves reproduce identical echo placements.
@export var world_seed: int = 1337
## Size of one world tile in meters (Riven convention: 1.0 m == 1 block; TILE=32 px at 1x).
@export var block_size_m: float = 1.0

@export_group("Phone Budget & Pooling")
## Hard cap on simultaneously active background echo torches on screen.
@export_range(1, 16) var max_echoes_on_screen: int = 8
## Minimum 3D distance between any two echo torches so they never stack.
@export var min_echo_spacing: float = 1.6

@export_group("Ring Geometry (matches CAVE_DEPTH_SPEC v7)")
@export var ring_z_start: float = -2.1
@export var ring_z_spacing: float = -1.22
@export var base_half_width: float = 4.5
@export var step_in_per_ring: float = 0.45
@export var base_wall_y_offset: float = 0.25

@export_group("Visual Assets")
## Optional exported GLB mesh for the echo torch (props/ashwood/v7/echo_torch_v7.glb).
@export var echo_torch_mesh: Mesh
## Optional glow card mesh (props/ashwood/v7/echo_torch_glow_card_v7.glb). Falls back to QuadMesh.
@export var glow_card_mesh: Mesh
## Optional ShaderMaterial using echo_glow_card.gdshader.
@export var glow_card_material: Material

## Optional Callable(world_pos: Vector3) -> int returning CaveTier for a play-plane cell.
## If unassigned, defaults to LARGE_CAVERN when caller passes cave_tier < 0.
var cave_tier_resolver: Callable

## Maps player torch cell key (Vector2i) -> Array[Dictionary] of spawned echo records.
var _by_player_cell: Dictionary = {}
## Insertion-ordered list of active echo records (capped at max_echoes_on_screen).
var _active_echoes: Array[Dictionary] = []

var _torch_mm_node: MultiMeshInstance3D
var _glow_mm_node: MultiMeshInstance3D


func _ready() -> void:
	_ensure_pools()


func _ensure_pools() -> void:
	if _torch_mm_node == null:
		_torch_mm_node = MultiMeshInstance3D.new()
		_torch_mm_node.name = "EchoTorchMultiMesh"
		_torch_mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.instance_count = max_echoes_on_screen
		mm.visible_instance_count = 0
		mm.mesh = echo_torch_mesh if echo_torch_mesh != null else _make_fallback_torch_mesh()
		_torch_mm_node.multimesh = mm
		add_child(_torch_mm_node)

	if _glow_mm_node == null:
		_glow_mm_node = MultiMeshInstance3D.new()
		_glow_mm_node.name = "EchoGlowMultiMesh"
		_glow_mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var gmm := MultiMesh.new()
		gmm.transform_format = MultiMesh.TRANSFORM_3D
		gmm.use_custom_data = true
		gmm.instance_count = max_echoes_on_screen
		gmm.visible_instance_count = 0
		gmm.mesh = glow_card_mesh if glow_card_mesh != null else _make_fallback_glow_quad()
		_glow_mm_node.multimesh = gmm
		if glow_card_material != null:
			_glow_mm_node.material_override = glow_card_material
		add_child(_glow_mm_node)


## Connect to a game emitter that exposes 'torch_placed(world_pos)' and 'torch_removed(world_pos)'.
func bind_emitter(emitter: Object) -> void:
	if emitter.has_signal("torch_placed") and not emitter.is_connected("torch_placed", on_torch_placed):
		emitter.connect("torch_placed", on_torch_placed)
	if emitter.has_signal("torch_removed") and not emitter.is_connected("torch_removed", on_torch_removed):
		emitter.connect("torch_removed", on_torch_removed)


## Called when the player places a torch at 'world_pos' (Z = 0 play plane).
## Pass 'cave_tier' explicitly or provide 'cave_tier_resolver'.
func on_torch_placed(world_pos: Vector3, cave_tier: int = -1) -> Array[Dictionary]:
	_ensure_pools()
	var cell := _world_to_cell(world_pos)
	# Idempotent: replace if same cell already has echoes
	if _by_player_cell.has(cell):
		on_torch_removed(world_pos)

	var tier := cave_tier
	if tier < 0:
		tier = int(cave_tier_resolver.call(world_pos)) if cave_tier_resolver.is_valid() else CaveTier.LARGE_CAVERN
	if tier <= CaveTier.NONE:
		return []

	var target_count := _echo_count_for_tier(tier)
	var max_ring := _max_ring_for_tier(tier)
	var rng := RandomNumberGenerator.new()
	rng.seed = _cell_hash(world_seed, cell.x, cell.y)

	var spawned: Array[Dictionary] = []
	var attempts := 0
	var max_attempts := target_count * 8

	while spawned.size() < target_count and attempts < max_attempts:
		if _active_echoes.size() + spawned.size() >= max_echoes_on_screen:
			break
		attempts += 1

		var ring_idx := _pick_ring(rng, spawned.size(), max_ring)
		var side := -1 if ((spawned.size() + rng.randi_range(0, 1)) % 2 == 0) else 1
		var half_w := maxf(1.65, base_half_width - float(ring_idx) * step_in_per_ring)
		var z_pos := ring_z_start + float(ring_idx) * ring_z_spacing + rng.randf_range(-0.18, 0.18)
		# Snap onto left/right receding wall-block face relative to player torch X
		var wall_x := world_pos.x + float(side) * clampf(half_w * 0.72 + rng.randf_range(-0.35, 0.35), 1.4, half_w)
		var wall_y := world_pos.y + base_wall_y_offset - float(ring_idx) * 0.16 + rng.randf_range(-0.22, 0.25)
		var pos := Vector3(wall_x, wall_y, z_pos)

		if not _is_well_spaced(pos, spawned):
			continue

		var depth_t := clampf(float(ring_idx) / maxf(1.0, float(max_ring)), 0.0, 1.0)
		var scale_factor := lerpf(0.90, 0.56, depth_t)
		var haze_fade := lerpf(0.95, 0.38, depth_t)
		var tilt_z := deg_to_rad(-14.0 if side < 0 else 14.0)

		var rec := {
			"cell": cell,
			"ring": ring_idx,
			"side": side,
			"position": pos,
			"scale": scale_factor,
			"haze_fade": haze_fade,
			"tilt_z": tilt_z,
		}
		spawned.append(rec)

	if not spawned.is_empty():
		_by_player_cell[cell] = spawned
		_active_echoes.append_array(spawned)
		_sync_multimeshes()
		echoes_updated.emit(_active_echoes.size())

	return spawned


## Called when the player removes the torch at 'world_pos'.
func on_torch_removed(world_pos: Vector3) -> int:
	var cell := _world_to_cell(world_pos)
	if not _by_player_cell.has(cell):
		return 0
	var removed_list: Array = _by_player_cell[cell]
	var removed_count := removed_list.size()
	_by_player_cell.erase(cell)

	var kept: Array[Dictionary] = []
	for rec in _active_echoes:
		if rec["cell"] != cell:
			kept.append(rec)
	_active_echoes = kept
	_sync_multimeshes()
	echoes_updated.emit(_active_echoes.size())
	return removed_count


func clear_all_echoes() -> void:
	_by_player_cell.clear()
	_active_echoes.clear()
	_sync_multimeshes()
	echoes_updated.emit(0)


func get_active_count() -> int:
	return _active_echoes.size()


func get_active_echoes() -> Array[Dictionary]:
	return _active_echoes.duplicate(true)


func _sync_multimeshes() -> void:
	_ensure_pools()
	var count := mini(_active_echoes.size(), max_echoes_on_screen)
	var tmm := _torch_mm_node.multimesh
	var gmm := _glow_mm_node.multimesh
	if tmm.instance_count != max_echoes_on_screen:
		tmm.instance_count = max_echoes_on_screen
	if gmm.instance_count != max_echoes_on_screen:
		gmm.instance_count = max_echoes_on_screen

	tmm.visible_instance_count = count
	gmm.visible_instance_count = count

	for i in range(count):
		var rec: Dictionary = _active_echoes[i]
		var pos: Vector3 = rec["position"]
		var sc: float = rec["scale"]
		var tilt_z: float = rec["tilt_z"]
		var fade: float = rec["haze_fade"]
		var side: int = rec["side"]

		var basis := Basis.from_euler(Vector3(0.0, 0.0, tilt_z)).scaled(Vector3.ONE * sc)
		tmm.set_instance_transform(i, Transform3D(basis, pos))
		tmm.set_instance_custom_data(i, Color(fade, 0.0, 0.0, 1.0))

		# Offset glow card slightly inward off the wall block face so it washes adjacent masonry warm
		var glow_pos := pos + Vector3(-0.30 * float(side), 0.16 * sc, 0.12)
		var glow_basis := Basis.IDENTITY.scaled(Vector3.ONE * (sc * 2.2))
		gmm.set_instance_transform(i, Transform3D(glow_basis, glow_pos))
		gmm.set_instance_custom_data(i, Color(fade, 0.0, 0.0, 1.0))


func _world_to_cell(world_pos: Vector3) -> Vector2i:
	var inv := 1.0 / maxf(0.001, block_size_m)
	return Vector2i(int(floor(world_pos.x * inv)), int(floor(world_pos.y * inv)))


func _cell_hash(seed_val: int, cx: int, cy: int) -> int:
	# Deterministic 64-bit splitmix-style hash independent of session hash randomization
	var h: int = (seed_val * 6364136223846793005 + 1442695040888963407)
	h = (h ^ (cx * 2654435761)) * 2246822519
	h = (h ^ (cy * 3266489917)) * 668265263
	return absi(h ^ (h >> 16))


func _echo_count_for_tier(tier: int) -> int:
	match tier:
		CaveTier.SMALL_POCKET:
			return 1
		CaveTier.MEDIUM_CAVE:
			return 2
		CaveTier.LARGE_CAVERN:
			return 3
		_:
			return 0


func _max_ring_for_tier(tier: int) -> int:
	match tier:
		CaveTier.SMALL_POCKET:
			return 1
		CaveTier.MEDIUM_CAVE:
			return 3
		CaveTier.LARGE_CAVERN:
			return 5
		_:
			return 0


func _pick_ring(rng: RandomNumberGenerator, idx: int, max_ring: int) -> int:
	if max_ring <= 1:
		return 1
	var lo := clampi(1 + idx, 1, max_ring)
	var hi := clampi(lo + 1, 1, max_ring)
	return rng.randi_range(lo, hi)


func _is_well_spaced(candidate: Vector3, pending: Array[Dictionary]) -> bool:
	var min_sq := min_echo_spacing * min_echo_spacing
	for rec in _active_echoes:
		if candidate.distance_squared_to(rec["position"]) < min_sq:
			return false
	for rec in pending:
		if candidate.distance_squared_to(rec["position"]) < min_sq:
			return false
	return true


func _make_fallback_torch_mesh() -> Mesh:
	var box := BoxMesh.new()
	box.size = Vector3(0.08, 0.45, 0.08)
	return box


func _make_fallback_glow_quad() -> Mesh:
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	return q
