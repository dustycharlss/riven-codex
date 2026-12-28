## Steady 2D lights for torches, candles and lanterns (Squid's house/lights textures, house_32.json "light" keys).
## Comfort rules: every light is a static PointLight2D. No flicker, no tween, no energy sync to flame frames;
## nothing goes above CAP. Bloom is emissive-only: a steady additive halo (RenderFX.make_halo, Squid's `_e.png` mask
## when present) over each flame, hidden at Bloom 0 (the default) and on the low tier — there is no full-screen glow.
## Bloom on trims the light energy a little so halo + light never read brighter than the cap.
class_name Lights
extends RefCounted

const CAP := 2.0              # brightest PointLight2D energy anywhere (caves and rooms)
const SCALE := 0.9            # Squid tuned for CanvasModulate ~(0.45, 0.45, 0.55); our night / cave ambient is close
const BLOOM_TRIM := 0.2       # energy x (1 - 0.2 x bloom)
const GROUP := "steady_lights"
## kind -> halo scale (the 32 px soft disc, or the _e mask at 1:1 when Squid ships one)
const TORCH_GLOW := "res://assets/torch/light/torch_glow_512.png"
const TORCH_COLOUR := Color8(246, 214, 160)   # Squid's (255, 214, 160) capped at 246: no light colour channel above 246
const HALO := {"candle": 0.4, "wall_lantern": 0.6, "rillwood_lamp": 0.55, "emberhearth_lamp": 0.6, "rimecrest_lamp": 0.5, "cutarch_lamp": 0.55, "haven_beacon": 0.45}
## kind -> [texture, energy, texture_scale, offset from the painted cell centre]
const DEFS := {
	# Batch 12 torches (Squid's torch drop): the static 512 glow disc (8x8 tiles), ADD, no shadow, no halo.
	# Follow-up: raised from Squid's 1.3 (x0.9 = 1.17) to the 2.0 energy cap (3.0 x0.9 = 2.7, clamped by CAP). Offsets are from the painted (foot) cell centre to each pose's flame centre (torch.json flame_centre, 1x).
	"torch_wall": [TORCH_GLOW, 3.0, 1.0, Vector2(0, -6.75)],
	"torch_ground": [TORCH_GLOW, 3.0, 1.0, Vector2(0, -35)],
	"torch_wall_left": [TORCH_GLOW, 3.0, 1.0, Vector2(-2.5, -7.75)],
	"torch_wall_right": [TORCH_GLOW, 3.0, 1.0, Vector2(2.5, -7.75)],
	"candle": ["res://assets/house/lights/light_candle_128.png", 1.1, 1.0, Vector2(0, -1)],
	"wall_lantern": ["res://assets/house/lights/light_torch_wall_256.png", 1.5, 0.9, Vector2(0, -2)],
	"rillwood_lamp": ["res://assets/house/lights/light_torch_wall_256.png", 1.4, 0.85, Vector2(0, -8)],
	"emberhearth_lamp": ["res://assets/house/lights/light_torch_wall_256.png", 1.5, 0.9, Vector2(0, -8)],
	"rimecrest_lamp": ["res://assets/house/lights/light_candle_128.png", 1.3, 1.0, Vector2(0, -8)],
	"cutarch_lamp": ["res://assets/house/lights/light_torch_wall_256.png", 1.4, 0.85, Vector2(0, -8)],
	"haven_beacon": ["res://assets/house/lights/light_candle_128.png", 1.1, 0.9, Vector2(0, -40)],
}

static func energy_for(kind: String) -> float:
	var d: Array = DEFS.get(kind, [])
	if d.is_empty():
		return 0.0
	return minf(float(d[1]) * SCALE * (1.0 - BLOOM_TRIM * Settings.bloom_amt()), CAP)

## A configured light for `kind`, positioned relative to the painted cell centre; null if the kind gives no light.
static func make(kind: String) -> PointLight2D:
	var d: Array = DEFS.get(kind, [])
	if d.is_empty():
		return null
	var l := PointLight2D.new()
	l.height = RenderFX.POINT_LIGHT_HEIGHT   # lights normal-mapped art from above, not edge-on
	l.name = "SteadyLight"
	l.texture = HD.tex(String(d[0])) if ResourceLoader.exists(String(d[0])) else FX.radial_texture(128)
	l.texture_scale = float(d[2])
	l.position = d[3]
	l.color = colour_for(kind)   # lamps: the warmth is in the texture
	l.blend_mode = Light2D.BLEND_MODE_ADD
	l.shadow_enabled = false
	l.energy = energy_for(kind)
	l.set_meta("kind", kind)
	l.add_to_group(GROUP)
	if RaidPiece.is_torch(kind):
		return l   # batch 12: the torches carry no bloom halo, no _e mask: the light is the whole effect
	var fh := RenderFX.flame_halo(kind)
	# Squid's house _e mask over the piece's own art (same rect, so the halo covers the flame pixels only); the soft
	# disc, scaled, only if a piece has no mask
	var h := RenderFX.make_halo(kind, (fh.centre as Vector2) - (d[3] as Vector2) if not fh.is_empty() else Vector2.ZERO)
	if fh.is_empty() and not ResourceLoader.exists("res://assets/house/lights/%s_e.png" % kind):
		h.scale = Vector2.ONE * float(HALO.get(kind, 0.6))
	l.add_child(h)
	return l

const TORCH_COLOUR_FREE := Color8(255, 214, 160)   # Squid's own colour, with Reduced Motion / Comfort off

static func colour_for(kind: String) -> Color:
	if not RaidPiece.is_torch(kind):
		return Color.WHITE
	return TORCH_COLOUR if RenderFX.comfort() else TORCH_COLOUR_FREE

## Re-apply energies after the Bloom slider moves (a settings change, not an animation).
static func refresh(tree: SceneTree) -> void:
	for l: Node in tree.get_nodes_in_group(GROUP):
		(l as PointLight2D).energy = energy_for(String(l.get_meta("kind", "")))
		(l as PointLight2D).color = colour_for(String(l.get_meta("kind", "")))
	for h: Node in tree.get_nodes_in_group("bloom_halos"):
		RenderFX.apply_halo(h as Sprite2D)

## Turn off PointLight2Ds whose texture cannot reach the view. Conservative: a light whose mask still
## overlaps the screen stays on, so on-screen pixels do not change. Halos are smaller than the light mask.
static func cull(tree: SceneTree, center: Vector2, half: Vector2) -> void:
	if tree == null:
		return
	for n: Node in tree.get_nodes_in_group(GROUP):
		var l := n as PointLight2D
		if l == null:
			continue
		var tex: Texture2D = l.texture
		var rad := 256.0 * maxf(l.texture_scale, 1.0)
		if tex:
			rad = 0.5 * maxf(float(tex.get_width()), float(tex.get_height())) * maxf(l.texture_scale, 0.01)
		rad += 32.0
		var p := l.global_position
		var away := p.x + rad < center.x - half.x or p.x - rad > center.x + half.x or p.y + rad < center.y - half.y or p.y - rad > center.y + half.y
		if l.enabled == away:
			l.enabled = not away

