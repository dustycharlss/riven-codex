## 16x16 greedy chunk mesher for Riven Codex 3D (Z=0 foreground blocks + Z=-1 recessed back wall).
## - Face culling between opaque solid blocks; NEVER emits -Z back faces.
## - 2D greedy meshing per face direction (+Z, +Y, -Y, -X, +X) preserving exact baked vertex AO + DarkWalls darkness.
## - Produces 1 opaque ArrayMesh for foreground + 1 for back walls = 2 draw calls per visible chunk.
class_name ChunkMesher3D
extends RefCounted

const CHUNK := World.CHUNK   # 16
const Z_FRONT := 0.5
const Z_BACK := -0.5
const Z_BACKWALL := -1.0
const DARK_FLOOR := 0.18     # exposed cave face floor >= 0.18

static func _dark_mult(lv: int) -> float:
	if lv <= 1:
		return 1.0
	if lv == 2:
		return 0.52
	return DARK_FLOOR

static func _ao_factor(side1: bool, side2: bool, corner: bool) -> float:
	if side1 and side2:
		return 0.48
	var occ := (1 if side1 else 0) + (1 if side2 else 0) + (1 if corner else 0)
	match occ:
		0: return 1.0
		1: return 0.80
		2: return 0.62
		_: return 0.48

static func _q6(v: float) -> int:
	return clampi(int(round(v * 63.0)), 0, 63)

static func _unq6(q: int) -> float:
	return float(q) / 63.0

## Build foreground + recessed back-wall ArrayMeshes for chunk `k`.
const CAVE_SEGMENT := 32
const CAVE_CACHE := "riven3d_cave_cache"

static func cave_tier(width: int, height: int) -> int:
	if width < 5 or height < 4:
		return 1
	if width >= 9 and height >= 5:
		return 3
	# The spec leaves W >= 9, H == 4 between tiers; use the medium kit there.
	return 2

# Independent regions avoid recursive neighbour lookups. Natural caves have uneven
# floors, so find open rectangles without requiring a continuous flat floor.
static func cave_owner(k: Vector2i) -> Vector2i:
	return Vector2i(floori(float(k.x) / 2.0) * 2, floori(float(k.y) / 2.0) * 2)

static func caves_for_chunk(w: World, k: Vector2i) -> Array:
	var use_cache := w.has_meta(CAVE_CACHE)
	var cache: Dictionary = w.get_meta(CAVE_CACHE) if use_cache else {}
	if use_cache and cache.has(k):
		return cache[k]
	var result: Array = []
	if cave_owner(k) == k:
		result = _detect_caves(w.gen, k.x * CHUNK, k.y * CHUNK)
	if use_cache:
		cache[k] = result
	return result

static func _detect_caves(gen: WorldGen, x0: int, y0: int) -> Array:
	var result: Array = []
	var rw := mini(CAVE_SEGMENT, gen.width - x0)
	var rh := mini(CHUNK * 2, gen.height - 1 - y0)
	if rw < 2 or rh < 1:
		return result
	var grid := PackedByteArray()
	grid.resize(rw * rh)
	var solids := PackedByteArray()
	solids.resize(256)
	solids.fill(2)
	var open_count := 0
	for y in rh:
		var gy := y0 + y
		if gy <= 0:
			continue
		for x in rw:
			var gx := x0 + x
			if gy <= int(gen.surface[gx]):
				continue
			var id := int(gen.tiles[gy * gen.width + gx])
			if solids[id] == 2:
				solids[id] = 1 if GameData.is_solid(id) else 0
			if solids[id] == 0:
				grid[y * rw + x] = 1
				open_count += 1
	if open_count < 4:
		return result

	# Collect maximal rectangles in one pass, then keep the largest non-overlapping ones.
	var candidates: Array[Vector4i] = []
	var heights := PackedInt32Array()
	heights.resize(rw + 1)
	var stack := PackedInt32Array()
	for y in rh:
		var any_open := false
		for x in rw:
			heights[x] = mini(12, heights[x] + 1) if grid[y * rw + x] == 1 else 0
			if heights[x] >= 2:
				any_open = true
		if not any_open:
			continue
		stack.clear()
		for x in range(rw + 1):
			var current := heights[x]
			while not stack.is_empty() and heights[stack[stack.size() - 1]] > current:
				var top := stack[stack.size() - 1]
				stack.remove_at(stack.size() - 1)
				var h := heights[top]
				var l := stack[stack.size() - 1] + 1 if not stack.is_empty() else 0
				var width := x - l
				if h >= 2 and width >= 2:
					# Prefer larger caves; retain coordinates packed for sorting.
					var area := width * h
					candidates.append(Vector4i(area, l, y - h + 1, width * 16 + h))
			if x < rw:
				stack.append(x)
	candidates.sort_custom(func(a: Vector4i, b: Vector4i) -> bool:
		if a.x != b.x:
			return a.x > b.x
		if a.z != b.z:
			return a.z > b.z
		return a.y < b.y)
	for c in candidates:
		var width := c.w / 16
		var h := c.w % 16
		var free := true
		for y in range(c.z, c.z + h):
			for x in range(c.y, c.y + width):
				if grid[y * rw + x] == 0:
					free = false
					break
			if not free:
				break
		if not free:
			continue
		for y in range(c.z, c.z + h):
			for x in range(c.y, c.y + width):
				grid[y * rw + x] = 0
		result.append({"rect": Rect2i(x0 + c.y, y0 + c.z, width, h), "tier": cave_tier(width, h)})
	return result

static func caves_overlapping(w: World, k: Vector2i) -> Array:
	var result: Array = []
	var owner := cave_owner(k)
	if owner.x < 0 or owner.y < 0 or owner.x * CHUNK >= w.gen.width or owner.y * CHUNK >= w.gen.height:
		return result
	var area := Rect2i(k.x * CHUNK, k.y * CHUNK, CHUNK, CHUNK)
	for cave: Dictionary in caves_for_chunk(w, owner):
		if (cave["rect"] as Rect2i).intersects(area):
			result.append(cave)
	return result

static func cave_at(w: World, c: Vector2i) -> Dictionary:
	if c.x < 0 or c.y < 0 or c.x >= w.gen.width or c.y >= w.gen.height:
		return {}
	var k := Vector2i(floori(float(c.x) / CHUNK), floori(float(c.y) / CHUNK))
	for cave: Dictionary in caves_overlapping(w, k):
		if (cave["rect"] as Rect2i).has_point(c):
			return cave
	return {}

## Returns { "fg": ArrayMesh, "bg": ArrayMesh, "fg_quads", "fg_tris", "bg_quads", "bg_tris", "naive_faces", "remesh_ms" }.
static func build_chunk(w: World, k: Vector2i) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var gen := w.gen
	var x0 := k.x * CHUNK
	var y0 := k.y * CHUNK
	var cw := mini(CHUNK, gen.width - x0)
	var ch := mini(CHUNK, gen.height - y0)
	if cw <= 0 or ch <= 0:
		return {"fg": null, "bg": null, "fg_quads": 0, "fg_tris": 0, "bg_quads": 0, "bg_tris": 0, "naive_faces": 0, "remesh_ms": 0.0}

	# Cache solid grid with 1-tile border (18x18) + DarkWalls Chebyshev levels (16x16).
	var solid := PackedByteArray()
	solid.resize((CHUNK + 2) * (CHUNK + 2))
	var ids := PackedInt32Array()
	ids.resize(CHUNK * CHUNK)
	for ly in range(-1, CHUNK + 1):
		var gy := y0 + ly
		var row := (ly + 1) * (CHUNK + 2)
		for lx in range(-1, CHUNK + 1):
			var gx := x0 + lx
			var id := gen.get_t(gx, gy)
			var is_s := GameData.is_solid(id)
			solid[row + lx + 1] = 1 if is_s else 0
			if lx >= 0 and lx < CHUNK and ly >= 0 and ly < CHUNK:
				ids[ly * CHUNK + lx] = id

	var levels := DarkWalls.levels_rect(gen, x0, y0, cw, ch)

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var tangs := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var cols := PackedColorArray()
	var idxs := PackedInt32Array()
	var naive_faces := 0
	var fg_quads := 0

	var mask := PackedInt32Array()
	mask.resize(CHUNK * CHUNK)

	# 5 face directions (+Z front, +Y top, -Y bottom, -X left, +X right). NEVER -Z.
	for face in 5:
		mask.fill(-1)
		for ly in ch:
			var row_s := (ly + 1) * (CHUNK + 2)
			for lx in cw:
				if solid[row_s + lx + 1] == 0:
					continue
				# Cull internal faces between adjacent opaque solid blocks.
				if face == BlockTextures3D.FACE_TOP and solid[(ly) * (CHUNK + 2) + lx + 1] == 1:
					continue
				if face == BlockTextures3D.FACE_BOTTOM and solid[(ly + 2) * (CHUNK + 2) + lx + 1] == 1:
					continue
				if face == BlockTextures3D.FACE_LEFT and solid[row_s + lx] == 1:
					continue
				if face == BlockTextures3D.FACE_RIGHT and solid[row_s + lx + 2] == 1:
					continue

				naive_faces += 1
				var id := ids[ly * CHUNK + lx]
				var sl := BlockTextures3D.variant_slice(id, face, x0 + lx, y0 + ly)
				var lv := int(levels[ly * cw + lx])
				var dk := _dark_mult(lv)

				# Compute 4-corner baked vertex AO (0.48..1.0) * DarkWalls brightness.
				# For side faces, corners touching Z=-0.5 get slight back-wall crease shading;
				# concave junctions with neighboring solid blocks darken cleanly.
				var c0 := 1.0
				var c1 := 1.0
				var c2 := 1.0
				var c3 := 1.0
				match face:
					BlockTextures3D.FACE_FRONT:
						# Subtle cavity AO on front face corners from neighboring solid vs open space.
						var n_up := solid[ly * (CHUNK + 2) + lx + 1] == 1
						var n_dn := solid[(ly + 2) * (CHUNK + 2) + lx + 1] == 1
						var n_lt := solid[row_s + lx] == 1
						var n_rt := solid[row_s + lx + 2] == 1
						c0 = 0.90 if (n_dn and n_lt) else 1.0
						c1 = 0.90 if (n_dn and n_rt) else 1.0
						c2 = 0.90 if (n_up and n_rt) else 1.0
						c3 = 0.90 if (n_up and n_lt) else 1.0
					BlockTextures3D.FACE_TOP:
						var s_lt := solid[ly * (CHUNK + 2) + lx] == 1
						var s_rt := solid[ly * (CHUNK + 2) + lx + 2] == 1
						c0 = _ao_factor(s_lt, false, false)          # front-left (Z=+0.5)
						c1 = _ao_factor(s_rt, false, false)          # front-right (Z=+0.5)
						c2 = _ao_factor(s_rt, true, s_rt) * 0.92     # back-right (Z=-0.5)
						c3 = _ao_factor(s_lt, true, s_lt) * 0.92     # back-left (Z=-0.5)
					BlockTextures3D.FACE_BOTTOM:
						var s_lt := solid[(ly + 2) * (CHUNK + 2) + lx] == 1
						var s_rt := solid[(ly + 2) * (CHUNK + 2) + lx + 2] == 1
						c0 = _ao_factor(s_lt, true, s_lt) * 0.88     # back-left
						c1 = _ao_factor(s_rt, true, s_rt) * 0.88     # back-right
						c2 = _ao_factor(s_rt, false, false) * 0.92   # front-right
						c3 = _ao_factor(s_lt, false, false) * 0.92   # front-left
					BlockTextures3D.FACE_LEFT:
						var s_up := solid[ly * (CHUNK + 2) + lx] == 1
						var s_dn := solid[(ly + 2) * (CHUNK + 2) + lx] == 1
						c0 = _ao_factor(s_dn, true, s_dn) * 0.90     # back-bottom
						c1 = _ao_factor(s_dn, false, false)          # front-bottom
						c2 = _ao_factor(s_up, false, false)          # front-top
						c3 = _ao_factor(s_up, true, s_up) * 0.90     # back-top
					BlockTextures3D.FACE_RIGHT:
						var s_up := solid[ly * (CHUNK + 2) + lx + 2] == 1
						var s_dn := solid[(ly + 2) * (CHUNK + 2) + lx + 2] == 1
						c0 = _ao_factor(s_dn, false, false)          # front-bottom
						c1 = _ao_factor(s_dn, true, s_dn) * 0.90     # back-bottom
						c2 = _ao_factor(s_up, true, s_up) * 0.90     # back-top
						c3 = _ao_factor(s_up, false, false)          # front-top

				var fl := DARK_FLOOR if lv <= 1 else 0.14
				var q0 := _q6(maxf(c0 * dk, fl))
				var q1 := _q6(maxf(c1 * dk, fl))
				var q2 := _q6(maxf(c2 * dk, fl))
				var q3 := _q6(maxf(c3 * dk, fl))
				mask[ly * CHUNK + lx] = (sl << 24) | (q0 << 18) | (q1 << 12) | (q2 << 6) | q3

		# Greedy merge rectangles in the 16x16 face mask.
		# For +Z front faces: merge in both X and Y.
		# For +Y / -Y top/bottom faces: merge along X (coplanar horizontal runs).
		# For -X / +X left/right faces: merge along Y (coplanar vertical runs).
		for ly in ch:
			for lx in cw:
				var key := mask[ly * CHUNK + lx]
				if key < 0:
					continue
				var kq0 := (key >> 18) & 63
				var kq1 := (key >> 12) & 63
				var kq2 := (key >> 6) & 63
				var kq3 := key & 63
				var ao_uniform_x := (kq0 == kq1) and (kq3 == kq2)
				var ao_uniform_y := (kq0 == kq3) and (kq1 == kq2)
				var mw := 1
				var mh := 1
				if ao_uniform_x and (face == BlockTextures3D.FACE_FRONT or face == BlockTextures3D.FACE_TOP or face == BlockTextures3D.FACE_BOTTOM):
					while lx + mw < cw and mask[ly * CHUNK + lx + mw] == key:
						mw += 1
				if ao_uniform_y and (face == BlockTextures3D.FACE_FRONT or face == BlockTextures3D.FACE_LEFT or face == BlockTextures3D.FACE_RIGHT):
					var can_grow := true
					while ly + mh < ch and can_grow:
						for dx in mw:
							if mask[(ly + mh) * CHUNK + lx + dx] != key:
								can_grow = false
								break
						if can_grow:
							mh += 1
				for dy in mh:
					for dx in mw:
						mask[(ly + dy) * CHUNK + lx + dx] = -1

				var sl := (key >> 24) & 0xff
				var b0 := _unq6((key >> 18) & 63)
				var b1 := _unq6((key >> 12) & 63)
				var b2 := _unq6((key >> 6) & 63)
				var b3 := _unq6(key & 63)
				_emit_face_quad(verts, norms, tangs, uvs, uv2s, cols, idxs,
					face, float(x0 + lx), float(y0 + ly), float(mw), float(mh),
					float(sl), b0, b1, b2, b3)
				fg_quads += 1

	var fg_mesh := _pack_mesh(verts, norms, tangs, uvs, uv2s, cols, idxs) if fg_quads > 0 else null

	# Recessed back wall (Z = -1.0), 1 greedy-meshed +Z plane per chunk.
	# Cull cells completely occluded behind deep solid foreground blocks (all 4 cardinal neighbors + self solid).
	var bg_verts := PackedVector3Array()
	var bg_norms := PackedVector3Array()
	var bg_tangs := PackedFloat32Array()
	var bg_uvs := PackedVector2Array()
	var bg_uv2s := PackedVector2Array()
	var bg_cols := PackedColorArray()
	var bg_idxs := PackedInt32Array()
	var bg_quads := 0
	mask.fill(-1)
	var cave_open := PackedByteArray()
	cave_open.resize(CHUNK * CHUNK)
	if w.has_meta(CAVE_CACHE):
		for cave: Dictionary in caves_overlapping(w, k):
			var rect: Rect2i = cave["rect"]
			for gx in range(maxi(rect.position.x, x0), mini(rect.end.x, x0 + cw)):
				for gy in range(maxi(rect.position.y, y0), mini(rect.end.y, y0 + ch)):
					if not w.has_back_wall(Vector2i(gx, gy)):
						cave_open[(gy - y0) * CHUNK + gx - x0] = 1
	for ly in ch:
		var gy := y0 + ly
		var row_s := (ly + 1) * (CHUNK + 2)
		for lx in cw:
			var gx := x0 + lx
			var c := Vector2i(gx, gy)
			if not w.back_support(c):
				continue
			if cave_open[ly * CHUNK + lx] == 1:
				continue
			# Keep if cell is non-solid OR any 8-neighbor is non-solid (prevents perspective gaps behind edges).
			var visible := false
			for oy in range(-1, 2):
				var rr := (ly + 1 + oy) * (CHUNK + 2)
				for ox in range(-1, 2):
					if solid[rr + lx + 1 + ox] == 0:
						visible = true
						break
				if visible:
					break
			if not visible:
				continue
			var is_stone := gy > int(gen.surface[gx]) + 5
			var sl := BlockTextures3D.backwall_slice(is_stone)
			var q := _q6(0.62 if solid[row_s + lx + 1] == 0 else 0.36)
			mask[ly * CHUNK + lx] = (sl << 8) | q

	for ly in ch:
		for lx in cw:
			var key := mask[ly * CHUNK + lx]
			if key < 0:
				continue
			var mw := 1
			while lx + mw < cw and mask[ly * CHUNK + lx + mw] == key:
				mw += 1
			var mh := 1
			var can_grow := true
			while ly + mh < ch and can_grow:
				for dx in mw:
					if mask[(ly + mh) * CHUNK + lx + dx] != key:
						can_grow = false
						break
				if can_grow:
					mh += 1
			for dy in mh:
				for dx in mw:
					mask[(ly + dy) * CHUNK + lx + dx] = -1
			var sl := (key >> 8) & 0xff
			var br := _unq6(key & 63)
			_emit_backwall_quad(bg_verts, bg_norms, bg_tangs, bg_uvs, bg_uv2s, bg_cols, bg_idxs,
				float(x0 + lx), float(y0 + ly), float(mw), float(mh), float(sl), br)
			bg_quads += 1

	var bg_mesh := _pack_mesh(bg_verts, bg_norms, bg_tangs, bg_uvs, bg_uv2s, bg_cols, bg_idxs) if bg_quads > 0 else null
	var dt_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	return {
		"fg": fg_mesh,
		"bg": bg_mesh,
		"fg_quads": fg_quads,
		"fg_tris": fg_quads * 2,
		"bg_quads": bg_quads,
		"bg_tris": bg_quads * 2,
		"naive_faces": naive_faces,
		"remesh_ms": dt_ms,
	}

static func _emit_face_quad(verts: PackedVector3Array, norms: PackedVector3Array, tangs: PackedFloat32Array,
		uvs: PackedVector2Array, uv2s: PackedVector2Array, cols: PackedColorArray, idxs: PackedInt32Array,
		face: int, gx: float, gy: float, mw: float, mh: float,
		sl: float, b0: float, b1: float, b2: float, b3: float) -> void:
	var base := verts.size()
	var x0 := gx
	var x1 := gx + mw
	var y_top := -gy
	var y_bot := -(gy + mh)
	var p0: Vector3
	var p1: Vector3
	var p2: Vector3
	var p3: Vector3
	var n: Vector3
	var t: Vector3
	var u0 := Vector2(0.0, 1.0)
	var u1 := Vector2(1.0, 1.0)
	var u2 := Vector2(1.0, 0.0)
	var u3 := Vector2(0.0, 0.0)

	match face:
		BlockTextures3D.FACE_FRONT:
			p0 = Vector3(x0, y_bot, Z_FRONT)
			p1 = Vector3(x1, y_bot, Z_FRONT)
			p2 = Vector3(x1, y_top, Z_FRONT)
			p3 = Vector3(x0, y_top, Z_FRONT)
			n = Vector3(0.0, 0.0, 1.0)
			t = Vector3(1.0, 0.0, 0.0)
			u0 = Vector2(0.0, mh)
			u1 = Vector2(mw, mh)
			u2 = Vector2(mw, 0.0)
			u3 = Vector2(0.0, 0.0)
		BlockTextures3D.FACE_TOP:
			p0 = Vector3(x0, y_top, Z_FRONT)
			p1 = Vector3(x1, y_top, Z_FRONT)
			p2 = Vector3(x1, y_top, Z_BACK)
			p3 = Vector3(x0, y_top, Z_BACK)
			n = Vector3(0.0, 1.0, 0.0)
			t = Vector3(1.0, 0.0, 0.0)
			u0 = Vector2(0.0, 1.0)
			u1 = Vector2(mw, 1.0)
			u2 = Vector2(mw, 0.0)
			u3 = Vector2(0.0, 0.0)
		BlockTextures3D.FACE_BOTTOM:
			p0 = Vector3(x0, y_bot, Z_BACK)
			p1 = Vector3(x1, y_bot, Z_BACK)
			p2 = Vector3(x1, y_bot, Z_FRONT)
			p3 = Vector3(x0, y_bot, Z_FRONT)
			n = Vector3(0.0, -1.0, 0.0)
			t = Vector3(1.0, 0.0, 0.0)
			u0 = Vector2(0.0, 1.0)
			u1 = Vector2(mw, 1.0)
			u2 = Vector2(mw, 0.0)
			u3 = Vector2(0.0, 0.0)
		BlockTextures3D.FACE_LEFT:
			p0 = Vector3(x0, y_bot, Z_BACK)
			p1 = Vector3(x0, y_bot, Z_FRONT)
			p2 = Vector3(x0, y_top, Z_FRONT)
			p3 = Vector3(x0, y_top, Z_BACK)
			n = Vector3(-1.0, 0.0, 0.0)
			t = Vector3(0.0, 0.0, 1.0)
			u0 = Vector2(0.0, mh)
			u1 = Vector2(1.0, mh)
			u2 = Vector2(1.0, 0.0)
			u3 = Vector2(0.0, 0.0)
		BlockTextures3D.FACE_RIGHT:
			p0 = Vector3(x1, y_bot, Z_FRONT)
			p1 = Vector3(x1, y_bot, Z_BACK)
			p2 = Vector3(x1, y_top, Z_BACK)
			p3 = Vector3(x1, y_top, Z_FRONT)
			n = Vector3(1.0, 0.0, 0.0)
			t = Vector3(0.0, 0.0, -1.0)
			u0 = Vector2(0.0, mh)
			u1 = Vector2(1.0, mh)
			u2 = Vector2(1.0, 0.0)
			u3 = Vector2(0.0, 0.0)

	verts.append(p0); verts.append(p1); verts.append(p2); verts.append(p3)
	for _i in 4:
		norms.append(n)
		tangs.append(t.x); tangs.append(t.y); tangs.append(t.z); tangs.append(1.0)
		uv2s.append(Vector2(sl, 0.0))
	uvs.append(u0); uvs.append(u1); uvs.append(u2); uvs.append(u3)
	cols.append(Color(b0, b0, b0, 1.0))
	cols.append(Color(b1, b1, b1, 1.0))
	cols.append(Color(b2, b2, b2, 1.0))
	cols.append(Color(b3, b3, b3, 1.0))
	# Flip diagonal when AO is anisotropic to prevent shading artifacts (CCW winding for front faces).
	if b0 + b2 >= b1 + b3:
		idxs.append(base); idxs.append(base + 2); idxs.append(base + 1)
		idxs.append(base); idxs.append(base + 3); idxs.append(base + 2)
	else:
		idxs.append(base); idxs.append(base + 3); idxs.append(base + 1)
		idxs.append(base + 1); idxs.append(base + 3); idxs.append(base + 2)

static func _emit_backwall_quad(verts: PackedVector3Array, norms: PackedVector3Array, tangs: PackedFloat32Array,
		uvs: PackedVector2Array, uv2s: PackedVector2Array, cols: PackedColorArray, idxs: PackedInt32Array,
		gx: float, gy: float, mw: float, mh: float, sl: float, br: float) -> void:
	var base := verts.size()
	var x0 := gx
	var x1 := gx + mw
	var y_top := -gy
	var y_bot := -(gy + mh)
	verts.append(Vector3(x0, y_bot, Z_BACKWALL))
	verts.append(Vector3(x1, y_bot, Z_BACKWALL))
	verts.append(Vector3(x1, y_top, Z_BACKWALL))
	verts.append(Vector3(x0, y_top, Z_BACKWALL))
	var col := Color(br, br, br, 1.0)
	for _i in 4:
		norms.append(Vector3(0.0, 0.0, 1.0))
		tangs.append(1.0); tangs.append(0.0); tangs.append(0.0); tangs.append(1.0)
		uv2s.append(Vector2(sl, 0.0))
		cols.append(col)
	uvs.append(Vector2(0.0, mh))
	uvs.append(Vector2(mw, mh))
	uvs.append(Vector2(mw, 0.0))
	uvs.append(Vector2(0.0, 0.0))
	idxs.append(base); idxs.append(base + 2); idxs.append(base + 1)
	idxs.append(base); idxs.append(base + 3); idxs.append(base + 2)

static func _pack_mesh(verts: PackedVector3Array, norms: PackedVector3Array, tangs: PackedFloat32Array,
		uvs: PackedVector2Array, uv2s: PackedVector2Array, cols: PackedColorArray, idxs: PackedInt32Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TANGENT] = tangs
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idxs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh
