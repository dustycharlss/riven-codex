## Batched Ashwood surface props and size-selected v7 cave tunnels.
class_name AshwoodProps3D
extends Node3D

const ROOT := "res://assets/riven3d/props/ashwood/"
const PATHS := {
	"ore": ROOT + "v5/ore_crystal_cluster.glb",
	"purple": ROOT + "v5/ore_crystal_cluster.glb",
	"grass": ROOT + "v5/grass_card_hang.glb",
	"ruin": ROOT + "v5/mid_ruin.glb",
	"tier1": ROOT + "v7/cave_blocky_tier1_pocket_v7.glb",
	"tier2": ROOT + "v7/cave_blocky_tier2_medium_v7.glb",
	"tier3": ROOT + "v7/cave_blocky_tier3_large_v7.glb",
	"ring": ROOT + "v7/cave_blocky_ring_unit_v7.glb",
	"roots": ROOT + "v7/cave_hanging_roots_card_v7.glb",
	"haze": ROOT + "v7/cave_haze_card_v7.glb",
}
const TIER_SIZE := [Vector2.ONE, Vector2(7.0, 4.4), Vector2(8.8, 4.9), Vector2(10.6, 5.3)]

static var _mesh_cache: Dictionary = {}
var world: World
var batches: Dictionary = {}
var chunk_props: Dictionary = {}
var _changed: Dictionary = {}

static func mesh_from(path: String) -> Mesh:
	if _mesh_cache.has(path):
		return _mesh_cache[path]
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("Cannot load Ashwood mesh: " + path)
		return null
	var n := packed.instantiate()
	var mesh: Mesh = null
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		mesh = (mi as MeshInstance3D).mesh
		break
	n.free()
	_mesh_cache[path] = mesh
	return mesh

static func material(textured: bool, vertex_colors: bool, color: Color = Color.WHITE, emission: float = 0.0) -> ShaderMaterial:
	var chunk := BlockTextures3D.chunk_material()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ashwood_prop.gdshader")
	for key in ["albedo_arr", "normal_arr", "orm_arr"]:
		mat.set_shader_parameter(key, chunk.get_shader_parameter(key))
	mat.set_shader_parameter("textured", textured)
	mat.set_shader_parameter("vertex_colors", vertex_colors)
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("emission_strength", emission)
	return mat

func setup(w: World) -> void:
	world = w
	var cave_mat := material(true, true, Color(1.0, 1.0, 1.0), 0.12)
	var ruin_mat := material(true, false, Color(0.48, 0.51, 0.57), 0.0)
	ruin_mat.set_shader_parameter("haze", 0.24)
	ruin_mat.set_shader_parameter("ground_ruins", true)
	cave_mat.set_shader_parameter("cave_fill", 0.30)
	var roots_mat := material(false, false, Color(0.18, 0.12, 0.08), 0.0)
	roots_mat.set_shader_parameter("roughness_value", 0.98)
	var haze_shader := Shader.new()
	haze_shader.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	ALBEDO = vec3(0.025, 0.04, 0.065);
	ALPHA = 0.16 * (1.0 - smoothstep(0.0, 1.0, length(p)));
}
"""
	var haze_mat := ShaderMaterial.new()
	haze_mat.shader = haze_shader
	var mats := {
		"ore": material(false, true, Color.WHITE, 0.35),
		"purple": material(false, true, Color(1.0, 0.55, 1.0), 0.22),
		"grass": material(false, false, Color(0.35, 0.44, 0.24), 0.0),
		"ruin": ruin_mat,
		"tier1": cave_mat, "tier2": cave_mat, "tier3": cave_mat, "ring": cave_mat,
		"roots": roots_mat, "haze": haze_mat,
	}
	if mats["purple"] != null:
		(mats["purple"] as ShaderMaterial).set_shader_parameter("base_color", Color(0.72, 0.40, 1.0))
	for kind: String in PATHS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh_from(PATHS[kind])
		var node := MultiMeshInstance3D.new()
		node.name = "Ashwood_" + kind
		node.multimesh = mm
		node.material_override = mats[kind]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)
		batches[kind] = node

func update_ruin_grounding(cam: CameraRig3D) -> void:
	var node := batches.get("ruin") as MultiMeshInstance3D
	if node == null:
		return
	var mat := node.material_override as ShaderMaterial
	mat.set_shader_parameter("ground_camera_height", cam.elevation() + 0.9068)
	mat.set_shader_parameter("ground_camera_z", cam.position.z)

func _add(data: Dictionary, kind: String, pos: Vector3, scl: Vector3 = Vector3.ONE, basis: Basis = Basis.IDENTITY) -> void:
	if not data.has(kind):
		data[kind] = []
	(data[kind] as Array).append(Transform3D(basis * Basis.from_scale(scl), pos))

func rebuild_chunk(k: Vector2i) -> void:
	remove_chunk(k)
	var data: Dictionary = {}
	var gen := world.gen
	var x0 := k.x * World.CHUNK
	var y0 := k.y * World.CHUNK
	for y in range(y0, mini(gen.height, y0 + World.CHUNK)):
		for x in range(x0, mini(gen.width, x0 + World.CHUNK)):
			var id := WorldGen.base_of(gen.get_t(x, y))
			var h := BlockTextures3D.cell_hash(x, y)
			if id == WorldGen.EMBER_ORE or id == WorldGen.PALEGLEAM:
				var exposed := false
				for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					if not GameData.is_solid(gen.get_t(x + d.x, y + d.y)):
						exposed = true
						break
				if exposed:
					var s := 1.15 + float(h % 4) * 0.12
					# Hiding behind neighbouring foreground edges is avoided by mounting on the front face.
					var kind := "ore" if id == WorldGen.EMBER_ORE else "purple"
					# Tilt the cluster toward the camera so the crystals protrude from the ore face.
					_add(data, kind, Vector3(float(x) + 0.5, -float(y) - 0.65, 0.51), Vector3.ONE * s, Basis(Vector3.RIGHT, deg_to_rad(55.0)))
			elif id == WorldGen.ASH_GRASS or id == WorldGen.FEN_GRASS:
				if y > 0 and not GameData.is_solid(gen.get_t(x, y - 1)) and h % 4 != 0:
					var s := 0.85 + float(h % 5) * 0.12
					_add(data, "grass", Vector3(float(x) + 0.5, -float(y) + 0.02, 0.53), Vector3.ONE * s)
			if y == maxi(0, int(gen.surface[x]) - 1) and posmod(x - gen.spawn_cell.x - 8, 17) == 0:
				var s := 2.0 + float(h % 4) * 0.3
				var z := -6.5 - float(h % 3)
				_add(data, "ruin", Vector3(float(x) + 0.5, -float(gen.surface[x]) - 0.2, z), Vector3.ONE * s)

	for cave: Dictionary in ChunkMesher3D.caves_for_chunk(world, k):
		var rect: Rect2i = cave["rect"]
		var tier := int(cave["tier"])
		var center := Vector3(float(rect.position.x) + float(rect.size.x) * 0.5, -float(rect.end.y), 0.0)
		var native: Vector2 = TIER_SIZE[tier]
		var scl := Vector3(float(rect.size.x) / native.x, float(rect.size.y) / native.y, 1.0)
		_add(data, "tier%d" % tier, center, scl)
		if tier >= 2:
			_add(data, "roots", Vector3(center.x - float(rect.size.x) * 0.25, -float(rect.position.y), -1.25),
				Vector3.ONE * minf(1.0, float(rect.size.y) / 4.0))
		if tier == 3:
			_add(data, "haze", center + Vector3(0, 0, -7.5), Vector3(float(rect.size.x) / 12.0, float(rect.size.y) / 6.0, 1.0))
	chunk_props[k] = data
	for kind in data:
		_changed[kind] = true

func remove_chunk(k: Vector2i) -> void:
	if not chunk_props.has(k):
		return
	for kind in chunk_props[k]:
		_changed[kind] = true
	chunk_props.erase(k)

func flush() -> void:
	for kind: String in _changed:
		var transforms: Array = []
		for data: Dictionary in chunk_props.values():
			if data.has(kind):
				transforms.append_array(data[kind])
		var node: MultiMeshInstance3D = batches[kind]
		var mm := node.multimesh
		mm.instance_count = transforms.size()
		for i in transforms.size():
			mm.set_instance_transform(i, transforms[i])
		node.visible = not transforms.is_empty()
	_changed.clear()

func count(kind: String) -> int:
	var n := 0
	for data: Dictionary in chunk_props.values():
		n += (data.get(kind, []) as Array).size()
	return n
