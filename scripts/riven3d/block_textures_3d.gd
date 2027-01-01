## Ashwood v5 compressed PBR Texture2DArray pack for the 3D P0 tech spike.
## Blocks without approved art retain procedural textures,
## so an entire chunk renders in 1 draw call via shaders/voxel_chunk.gdshader.
class_name BlockTextures3D
extends RefCounted

const TEX_SIZE := 128
const SLICE_DIRT := 0
const SLICE_GRASS_TOP := 1
const SLICE_GRASS_SIDE := 2
const SLICE_STONE := 3
const SLICE_EMBER_ORE := 4
const SLICE_BEDROCK := 5
const SLICE_CUTSTONE := 6
const SLICE_PLANK := 7
const SLICE_BACK_EARTH := 8
const SLICE_BACK_STONE := 9
const SLICE_ICE := 10
const SLICE_PALEGLEAM := 11
const SLICE_DIRT_02 := 12
const SLICE_DIRT_03 := 13
const SLICE_GRASS_TOP_02 := 14
const SLICE_GRASS_SIDE_02 := 15
const SLICE_STONE_02 := 16
const SLICE_STONE_03 := 17
const SLICE_COUNT := 18
const ART_DIR := "res://assets/riven3d/blocks/ashwood/v5/"
const ART_NAMES := {
	SLICE_DIRT: "dirt_01",
	SLICE_GRASS_TOP: "ash_grass_top_01",
	SLICE_GRASS_SIDE: "ash_grass_side_01",
	SLICE_STONE: "stone_01",
	SLICE_EMBER_ORE: "ember_ore_01",
	SLICE_BACK_EARTH: "backwall_earth",
	SLICE_BACK_STONE: "backwall_stone",
	SLICE_DIRT_02: "dirt_02",
	SLICE_DIRT_03: "dirt_03",
	SLICE_GRASS_TOP_02: "ash_grass_top_02",
	SLICE_GRASS_SIDE_02: "ash_grass_side_02",
	SLICE_STONE_02: "stone_02",
	SLICE_STONE_03: "stone_03",
}
const VARIANTS := {
	SLICE_DIRT: [SLICE_DIRT, SLICE_DIRT_02, SLICE_DIRT_03],
	SLICE_GRASS_TOP: [SLICE_GRASS_TOP, SLICE_GRASS_TOP_02],
	SLICE_GRASS_SIDE: [SLICE_GRASS_SIDE, SLICE_GRASS_SIDE_02],
	SLICE_STONE: [SLICE_STONE, SLICE_STONE_02, SLICE_STONE_03],
}

const FACE_FRONT := 0
const FACE_TOP := 1
const FACE_BOTTOM := 2
const FACE_LEFT := 3
const FACE_RIGHT := 4

static var _mat: ShaderMaterial
static var _albedo_arr: Texture2DArray
static var _normal_arr: Texture2DArray
static var _orm_arr: Texture2DArray
static var _emissive_arr: Texture2DArray
static var texture_bytes := 0
static var all_compressed := false

static func reset() -> void:
	_mat = null
	_albedo_arr = null
	_normal_arr = null
	_orm_arr = null
	_emissive_arr = null

static func slice_for(block_id: int, face: int) -> int:
	var b := WorldGen.base_of(block_id)
	match b:
		WorldGen.ASH_GRASS, WorldGen.FEN_GRASS:
			if face == FACE_TOP:
				return SLICE_GRASS_TOP
			if face == FACE_BOTTOM:
				return SLICE_DIRT
			return SLICE_GRASS_SIDE
		WorldGen.DIRT, WorldGen.ASH_SOIL, WorldGen.FEN_PEAT:
			return SLICE_DIRT
		WorldGen.STONE:
			return SLICE_STONE
		WorldGen.CUTSTONE:
			return SLICE_CUTSTONE
		WorldGen.EMBER_ORE:
			return SLICE_EMBER_ORE
		WorldGen.PALEGLEAM:
			return SLICE_PALEGLEAM
		WorldGen.BEDROCK:
			return SLICE_BEDROCK
		WorldGen.PLANK:
			return SLICE_PLANK
		WorldGen.ICE:
			return SLICE_ICE
	return SLICE_STONE

static func cell_hash(x: int, y: int) -> int:
	var h := (x * 374761393 + y * 668265263 + 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return (h ^ (h >> 16)) & 0x7fffffff

static func variant_slice(block_id: int, face: int, x: int, y: int) -> int:
	var sl := slice_for(block_id, face)
	match sl:
		SLICE_DIRT:
			var v := cell_hash(x, y) % 3
			return SLICE_DIRT if v == 0 else (SLICE_DIRT_02 if v == 1 else SLICE_DIRT_03)
		SLICE_STONE:
			var v := cell_hash(x, y) % 3
			return SLICE_STONE if v == 0 else (SLICE_STONE_02 if v == 1 else SLICE_STONE_03)
		SLICE_GRASS_TOP:
			return SLICE_GRASS_TOP_02 if cell_hash(x, y) % 2 == 1 else sl
		SLICE_GRASS_SIDE:
			return SLICE_GRASS_SIDE_02 if cell_hash(x, y) % 2 == 1 else sl
	return sl

static func backwall_slice(is_stone: bool) -> int:

	return SLICE_BACK_STONE if is_stone else SLICE_BACK_EARTH

static func chunk_material() -> ShaderMaterial:
	if _mat != null:
		return _mat
	_build_arrays()
	var sh := load("res://shaders/voxel_chunk.gdshader") as Shader
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("albedo_arr", _albedo_arr)
	_mat.set_shader_parameter("normal_arr", _normal_arr)
	_mat.set_shader_parameter("orm_arr", _orm_arr)
	_mat.set_shader_parameter("normal_strength", 0.85)
	_mat.set_shader_parameter("emission_energy", 0.35)
	return _mat

static func _hash(x: int, y: int, s: int) -> float:
	var n := (x * 374761393 + y * 668265263 + s * 1442695041) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0

static func _vnoise(u: float, v: float, period: int, seed_v: int) -> float:
	var fx := u * float(period)
	var fy := v * float(period)
	var ix := int(floor(fx))
	var iy := int(floor(fy))
	var tx := fx - float(ix)
	var ty := fy - float(iy)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var x0 := posmod(ix, period)
	var y0 := posmod(iy, period)
	var x1 := posmod(ix + 1, period)
	var y1 := posmod(iy + 1, period)
	var a := _hash(x0, y0, seed_v)
	var b := _hash(x1, y0, seed_v)
	var c := _hash(x0, y1, seed_v)
	var d := _hash(x1, y1, seed_v)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)

static func _fbm(u: float, v: float, seed_v: int) -> float:
	return _vnoise(u, v, 4, seed_v) * 0.55 + _vnoise(u, v, 8, seed_v + 17) * 0.30 + _vnoise(u, v, 16, seed_v + 39) * 0.15

static func _bevel_height(u: float, v: float, width: float) -> float:
	var dx := minf(u, 1.0 - u)
	var dy := minf(v, 1.0 - v)
	var d := minf(dx, dy)
	return clampf(d / width, 0.0, 1.0)

static func _build_slice(kind: int) -> Array[Image]:
	var S := TEX_SIZE
	var alb := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var nrm := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var orm := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var em := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var hmap := PackedFloat32Array()
	hmap.resize(S * S)

	for y in S:
		var v := (float(y) + 0.5) / float(S)
		for x in S:
			var u := (float(x) + 0.5) / float(S)
			var n := _fbm(u, v, kind * 31 + 7)
			var fine := _vnoise(u, v, 24, kind * 53 + 11)
			var bev := _bevel_height(u, v, 0.09)
			var col := Color(0.5, 0.5, 0.5, 1.0)
			var h := 0.5 + (n - 0.5) * 0.35 + (bev - 1.0) * 0.25
			var rough := 0.86
			var metal := 0.0
			var ao := 0.85 + bev * 0.15
			var em_c := Color(0.0, 0.0, 0.0, 1.0)

			match kind:
				SLICE_DIRT:
					col = Color(0.36, 0.23, 0.15).lerp(Color(0.50, 0.33, 0.20), n)
					if fine > 0.78:
						col = col.lerp(Color(0.56, 0.44, 0.32), 0.55)
						h += 0.12
					col = col.darkened((1.0 - bev) * 0.22)
					rough = 0.92
				SLICE_GRASS_TOP:
					col = Color(0.24, 0.38, 0.14).lerp(Color(0.45, 0.58, 0.20), n)
					if fine > 0.65:
						col = col.lightened(0.08)
					col = col.darkened((1.0 - bev) * 0.15)
					rough = 0.88
				SLICE_GRASS_SIDE:
					var turf_h := 0.22 + _vnoise(u, 0.25, 8, 91) * 0.14
					if v < turf_h:
						col = Color(0.26, 0.40, 0.14).lerp(Color(0.46, 0.59, 0.20), n)
						h += 0.16
						rough = 0.86
					else:
						col = Color(0.35, 0.22, 0.14).lerp(Color(0.48, 0.32, 0.19), n)
						if v < turf_h + 0.05:
							col = col.darkened(0.28)
							ao *= 0.78
						rough = 0.92
					col = col.darkened((1.0 - bev) * 0.20)
				SLICE_STONE, SLICE_EMBER_ORE, SLICE_PALEGLEAM:
					# Chunky mortared stone blocks matching mockup_25d_surface / cave
					var row := int(floor(v * 2.0))
					var su := fposmod(u + (0.5 if row == 1 else 0.0), 1.0)
					var sv := fposmod(v * 2.0, 1.0)
					var mortar := minf(minf(su, 1.0 - su), minf(sv, 1.0 - sv) * 0.5)
					var seam := clampf(mortar / 0.055, 0.0, 1.0)
					col = Color(0.29, 0.28, 0.30).lerp(Color(0.46, 0.43, 0.41), n)
					col = col.darkened((1.0 - seam) * 0.42 + (1.0 - bev) * 0.18)
					h = 0.55 + (n - 0.5) * 0.30 - (1.0 - seam) * 0.35 - (1.0 - bev) * 0.22
					ao = 0.65 + seam * 0.25 + bev * 0.10
					rough = 0.82
					if kind == SLICE_EMBER_ORE or kind == SLICE_PALEGLEAM:
						var crystal := 0.0
						var pts := [Vector2(0.30, 0.34), Vector2(0.68, 0.30), Vector2(0.50, 0.56), Vector2(0.32, 0.72), Vector2(0.72, 0.68)]
						for pt: Vector2 in pts:
							var dd := Vector2(u, v).distance_to(pt)
							crystal = maxf(crystal, clampf(1.0 - dd / 0.115, 0.0, 1.0))
						if crystal > 0.12:
							var c_base := Color(0.18, 0.78, 1.0) if kind == SLICE_EMBER_ORE else Color(0.74, 0.34, 1.0)
							var c_core := Color(0.68, 0.96, 1.0) if kind == SLICE_EMBER_ORE else Color(0.95, 0.72, 1.0)
							var c_mix := c_base.lerp(c_core, clampf((crystal - 0.35) * 1.8, 0.0, 1.0))
							col = col.lerp(c_mix, clampf(crystal * 1.4, 0.0, 1.0))
							em_c = c_mix * clampf(crystal * 1.35, 0.0, 1.0)
							h += crystal * 0.28
							rough = lerpf(rough, 0.22, crystal)
				SLICE_BEDROCK:
					col = Color(0.12, 0.11, 0.15).lerp(Color(0.22, 0.20, 0.26), n)
					col = col.darkened((1.0 - bev) * 0.25)
					rough = 0.90
				SLICE_CUTSTONE:
					var sbev := _bevel_height(u, v, 0.11)
					col = Color(0.45, 0.42, 0.38).lerp(Color(0.58, 0.54, 0.48), n)
					col = col.darkened((1.0 - sbev) * 0.32)
					h = 0.6 + (n - 0.5) * 0.18 - (1.0 - sbev) * 0.30
					rough = 0.76
				SLICE_PLANK:
					var pv := fposmod(v * 4.0, 1.0)
					var pseam := clampf(minf(pv, 1.0 - pv) / 0.08, 0.0, 1.0)
					var grain := _vnoise(u * 0.5, v * 3.0, 8, 77)
					col = Color(0.38, 0.25, 0.15).lerp(Color(0.52, 0.36, 0.21), grain)
					col = col.darkened((1.0 - pseam) * 0.35)
					rough = 0.84
				SLICE_BACK_EARTH:
					col = Color(0.22, 0.15, 0.11).lerp(Color(0.31, 0.21, 0.15), n)
					rough = 0.95
					ao = 0.78
				SLICE_BACK_STONE:
					var brow := int(floor(v * 2.0))
					var bsu := fposmod(u + (0.5 if brow == 1 else 0.0), 1.0)
					var bsv := fposmod(v * 2.0, 1.0)
					var bseam := clampf(minf(minf(bsu, 1.0 - bsu), minf(bsv, 1.0 - bsv) * 0.5) / 0.06, 0.0, 1.0)
					col = Color(0.18, 0.17, 0.20).lerp(Color(0.28, 0.26, 0.28), n)
					col = col.darkened((1.0 - bseam) * 0.35)
					h = 0.5 + (n - 0.5) * 0.25 - (1.0 - bseam) * 0.28
					rough = 0.92
					ao = 0.72 + bseam * 0.18
				SLICE_ICE:
					col = Color(0.55, 0.78, 0.92).lerp(Color(0.76, 0.90, 0.98), n)
					rough = 0.25

			alb.set_pixel(x, y, col)
			orm.set_pixel(x, y, Color(clampf(ao, 0.0, 1.0), clampf(rough, 0.0, 1.0), metal, 1.0))
			em.set_pixel(x, y, em_c)
			hmap[y * S + x] = h

	for y in S:
		var ym := posmod(y - 1, S)
		var yp := posmod(y + 1, S)
		for x in S:
			var xm := posmod(x - 1, S)
			var xp := posmod(x + 1, S)
			var dx := (hmap[y * S + xp] - hmap[y * S + xm]) * 2.4
			var dy := (hmap[yp * S + x] - hmap[ym * S + x]) * 2.4
			var nv := Vector3(-dx, -dy, 1.0).normalized()
			nrm.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5, 1.0))

	alb.generate_mipmaps()
	nrm.generate_mipmaps()
	orm.generate_mipmaps()
	em.generate_mipmaps()
	return [alb, nrm, orm, em]

static func _compressed_like(im: Image, reference: Image, size_px: int) -> Image:
	im.clear_mipmaps()
	if reference.get_format() in [Image.FORMAT_DXT1, Image.FORMAT_ETC2_RGB8]:
		im.convert(Image.FORMAT_RGB8)
	if im.get_width() != size_px or im.get_height() != size_px:
		im.resize(size_px, size_px, Image.INTERPOLATE_BILINEAR)
	im.generate_mipmaps()
	var fmt := reference.get_format()
	# Prevent Godot from auto-selecting a two-channel format for ORM data with zero metalness.
	if fmt in [Image.FORMAT_DXT1, Image.FORMAT_ETC2_RGB8]:
		var px := im.get_pixel(0, 0)
		px.b = maxf(px.b, 1.0 / 255.0)
		im.set_pixel(0, 0, px)
	match fmt:
		Image.FORMAT_DXT1:
			im.compress(Image.COMPRESS_S3TC)
		Image.FORMAT_RGTC_RG:
			im.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_NORMAL)
		Image.FORMAT_ETC2_RGB8:
			im.compress(Image.COMPRESS_ETC2)
		Image.FORMAT_ETC2_RG11:
			im.compress(Image.COMPRESS_ETC2, Image.COMPRESS_SOURCE_NORMAL)
		_:
			if reference.is_compressed():
				push_error("Unsupported Ashwood texture format: %d" % fmt)
			else:
				im.convert(fmt)
	return im

static func _build_arrays() -> void:
	var layers: Array = [[], [], []]
	var refs: Array[Image] = []
	var suffixes := ["_albedo.png", "_n.png", "_orm.png"]
	for suffix: String in suffixes:
		var tex := load(ART_DIR + "stone_01" + suffix) as Texture2D
		refs.append(tex.get_image())
	texture_bytes = 0
	all_compressed = true
	for i in SLICE_COUNT:
		var legacy: Array[Image] = []
		if not ART_NAMES.has(i):
			legacy = _build_slice(i)
		for m in 3:
			var im: Image
			if ART_NAMES.has(i):
				var tex := load(ART_DIR + String(ART_NAMES[i]) + String(suffixes[m])) as Texture2D
				im = tex.get_image()
			else:
				im = _compressed_like(legacy[m], refs[m], refs[m].get_width())
			layers[m].append(im)
			texture_bytes += im.get_data().size()
			all_compressed = all_compressed and im.is_compressed()
	var arrays: Array[Texture2DArray] = []
	for m in 3:
		var arr := Texture2DArray.new()
		var images: Array[Image] = []
		images.assign(layers[m])
		var err := arr.create_from_images(images)
		if err != OK:
			push_error("Ashwood texture array %d failed: %d" % [m, err])
		arrays.append(arr)
	_albedo_arr = arrays[0]
	_normal_arr = arrays[1]
	_orm_arr = arrays[2]

static func biome_texture_bytes() -> int:
	chunk_material()
	var total := texture_bytes
	for name in ["bg_far_mountains", "bg_mid_pines"]:
		var tex := load(ART_DIR + name + ".png") as Texture2D
		total += tex.get_image().get_data().size()
	return total
