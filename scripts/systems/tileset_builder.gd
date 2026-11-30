## Builds the placeholder pixel-art TileSet at runtime (no image assets needed yet).
## Each tile id in data/blocks.json maps to atlas coord (id, 0). Ids 12/13 are back walls.
## Swap this for Squid/Beans' real atlas later: keep the same ids.
class_name TilesetBuilder
extends RefCounted

const T := 16
const BACKWALL_EARTH := 12
const BACKWALL_STONE := 13
const ATLAS_COUNT := 14

static func build() -> TileSet:
	var tex := ImageTexture.create_from_image(atlas_image())

	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, 1)
	ts.set_physics_layer_collision_mask(0, 0)
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(T, T)
	ts.add_source(src, 0)
	var h := T / 2.0
	var square := PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)])
	for id in ATLAS_COUNT:
		var c := Vector2i(id, 0)
		src.create_tile(c)
		if id < GameData.blocks.size() and GameData.is_solid(id):
			var td := src.get_tile_data(c, 0)
			td.add_collision_polygon(0)
			td.set_collision_polygon_points(0, 0, square)
	return ts

static func atlas_image() -> Image:
	var img := Image.create(T * ATLAS_COUNT, T, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for id in ATLAS_COUNT:
		_paint(img, id, rng)
	return img

static func _col(id: int) -> Color:
	match id:
		BACKWALL_EARTH: return Color("#2a1f1c")
		BACKWALL_STONE: return Color("#26262d")
	var b: Dictionary = GameData.block(id)
	return Color(b.get("color", "#ff00ff"))

static func _paint(img: Image, id: int, rng: RandomNumberGenerator) -> void:
	var ox := id * T
	if id == 0:
		img.fill_rect(Rect2i(ox, 0, T, T), Color(0, 0, 0, 0))
		return
	var base := _col(id)
	for y in T:
		for x in T:
			var c := base
			var n := rng.randf()
			# 2-tone dither for texture
			if n < 0.18:
				c = base.darkened(0.18)
			elif n > 0.9:
				c = base.lightened(0.12)
			match id:
				2: # ash grass: grey-green top lip, ember flecks
					if y < 3:
						c = Color("#6f7a4c").darkened(0.15 * y)
					elif y < 5 and n > 0.6:
						c = Color("#6f7a4c").darkened(0.3)
				4, BACKWALL_STONE: # brick courses
					var row := y / 4
					var off := 0 if row % 2 == 0 else 4
					if y % 4 == 3 or (x + off) % 8 == 7:
						c = base.darkened(0.35)
					elif y % 4 == 0:
						c = c.lightened(0.08)
				5: # trunk: vertical bark lines, charred
					if x < 3 or x > 12:
						c = Color(0, 0, 0, 0)
					elif x % 3 == 0:
						c = base.darkened(0.4)
					elif n > 0.93:
						c = Color("#d2602a") # ember glow speck
				6: # burnt canopy: ragged alpha
					if n < 0.22:
						c = Color(0, 0, 0, 0)
					elif n > 0.85:
						c = Color("#a3532d")
				7: # ember ore: bright specks in stone
					c = Color("#55565f") if n < 0.75 else Color("#ff7a2f").lerp(Color("#ffd07a"), rng.randf())
				8:
					c = base.lightened(0.05 * float((x + y) % 3))
				9: # ice: shine diagonal
					c = Color(base, 0.85)
					if (x + y) % 9 == 0:
						c = Color(1, 1, 1, 0.95)
				10: # plank: horizontal boards
					if y % 5 == 4:
						c = base.darkened(0.4)
					elif x == 7 and y % 10 < 5:
						c = base.darkened(0.3)
			img.set_pixel(ox + x, y, c)
	# 1px darker bottom/right edge on solid blocks for readability
	if id in [1, 2, 3, 4, 7, 10, 11]:
		for i in T:
			img.set_pixel(ox + i, T - 1, img.get_pixel(ox + i, T - 1).darkened(0.25))
			img.set_pixel(ox + T - 1, i, img.get_pixel(ox + T - 1, i).darkened(0.2))
