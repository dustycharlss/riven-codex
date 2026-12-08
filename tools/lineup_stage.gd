## Shot helper: draws Squid's characters idle (frame 0) in a row on the floor through CreatureArt.draw_frame (same lit /
## emissive path as the game). One empty slot is left for the hero (the Player stands there). Origin = the floor point
## of the hero slot.
extends Node2D

const GAP := 10.0
var row: Array = [["trader", "idle"], ["cinderhide", "idle"], ["pitchurn", "idle"], ["", ""], ["keywarden", "idle"],
	["glasschoir", "idle"], ["embercantor", "p1_idle"]]
const HERO_W := 26.0

func _ready() -> void:
	z_index = 4

## Opaque x extent of frame 0 relative to the pivot: [left, right].
static func extent(a: CreatureArt, anim: String) -> Vector2:
	var t := RenderFX.flat(a.texture(anim))
	var img := t.get_image()
	if img.is_compressed():
		img.decompress()
	var k := int(round(float(img.get_height()) / maxf(t.get_size().y, 1.0)))   # 2 for HD art
	var lo := int(a.frame_size.x) * k
	var hi := -1
	for y in int(a.frame_size.y) * k:
		for x in int(a.frame_size.x) * k:
			if img.get_pixel(x, y).a > 0.1:
				lo = mini(lo, x)
				hi = maxi(hi, x)
	return Vector2(float(lo) / k - a.pivot.x, float(hi + 1) / k - a.pivot.x)

## Floor x of every slot, the hero slot at 0.
func slots() -> Array:
	var xs: Array = []
	var x := 0.0
	var hero_at := 0.0
	for r in row:
		if r[0] == "":
			hero_at = x + HERO_W * 0.5
			xs.append(x + HERO_W * 0.5)
			x += HERO_W + GAP
			continue
		var a := CreatureArt.for_kind(r[0])
		var e := extent(a, r[1])
		if xs.size() > 3:   # right of the hero: drawn mirrored (facing left)
			e = Vector2(-e.y, -e.x)
		xs.append(x - e.x)
		x += e.y - e.x + GAP
	return xs.map(func(v): return v - hero_at)

func _draw() -> void:
	var xs := slots()
	for i in row.size():
		if row[i][0] == "":
			continue
		CreatureArt.for_kind(row[i][0]).draw_frame(self, row[i][1], 0, Vector2(xs[i], 0), 1 if i < 3 else -1)
