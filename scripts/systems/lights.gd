## Warm local lights for torches, hearths, furnaces, lamps and Ember spells.
## Lights share a smooth radial falloff; Reduced Motion / Comfort holds flames steady.
class_name Lights
extends RefCounted

const CAP := 2.0              # brightest PointLight2D energy anywhere (caves and rooms)
const SCALE := 0.9
const BLOOM_TRIM := 0.2       # energy x (1 - 0.2 x bloom)
const GROUP := "steady_lights"
const SPELL_GROUP := "spell_lights"
const POOL_GROUP := "ember_light_pool"
const MOBILE_LIMIT := 8
const LOW_LIMIT := 6
const FULL_LIMIT := 12
const COMFORT_CAP := 1.75
const WARM_HEIGHT := 72.0
const HALO := {"candle": 0.4, "wall_lantern": 0.6, "rillwood_lamp": 0.55, "emberhearth_lamp": 0.6, "rimecrest_lamp": 0.5, "cutarch_lamp": 0.55, "haven_beacon": 0.45}
const TORCH_GLOW := "res://assets/torch/light/torch_glow_512.png"
const TORCH_COLOUR := Color8(246, 181, 112)   # comfort: capped amber-gold
const TORCH_COLOUR_FREE := Color8(255, 184, 101)
const WARM := ["torch_wall", "torch_ground", "torch_wall_left", "torch_wall_right", "candle", "wall_lantern", "rillwood_lamp", "emberhearth_lamp", "cutarch_lamp", "ashhearth", "emberkiln", "campfire"]

## kind -> [legacy texture, energy, diameter / 128, offset from the painted cell centre]
const DEFS := {
	"torch_wall": [TORCH_GLOW, 1.95, 2.35, Vector2(0, -6.75)],
	"torch_ground": [TORCH_GLOW, 1.95, 2.35, Vector2(0, -35)],
	"torch_wall_left": [TORCH_GLOW, 1.95, 2.35, Vector2(-2.5, -7.75)],
	"torch_wall_right": [TORCH_GLOW, 1.95, 2.35, Vector2(2.5, -7.75)],
	"candle": ["res://assets/house/lights/light_candle_128.png", 0.48, 1.05, Vector2(0, -1)],
	"wall_lantern": ["res://assets/house/lights/light_torch_wall_256.png", 1.5, 2.0, Vector2(0, -2)],
	"rillwood_lamp": ["res://assets/house/lights/light_torch_wall_256.png", 0.85, 1.85, Vector2(0, -8)],
	"emberhearth_lamp": ["res://assets/house/lights/light_torch_wall_256.png", 1.7, 2.5, Vector2(0, -8)],
	"rimecrest_lamp": ["res://assets/house/lights/light_candle_128.png", 1.3, 1.0, Vector2(0, -8)],
	"cutarch_lamp": ["res://assets/house/lights/light_torch_wall_256.png", 0.90, 1.85, Vector2(0, -8)],
	"haven_beacon": ["res://assets/house/lights/light_candle_128.png", 1.1, 0.9, Vector2(0, -40)],
	"ashhearth": [TORCH_GLOW, 2.05, 3.30, Vector2(0, 3)],
	"emberkiln": [TORCH_GLOW, 1.85, 2.55, Vector2(0, 2)],
	"campfire": [TORCH_GLOW, 1.95, 2.80, Vector2(0, 0)],
}

static var _falloff: Texture2D
static var _time := 0.0
static var _was_comfort := false

## One shared, white radial texture; reaches zero with a smooth slope at the edge.
static func falloff_texture() -> Texture2D:
	if _falloff == null:
		var size := 128
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		for y in size:
			for x in size:
				var p := (Vector2(x + 0.5, y + 0.5) / float(size)) * 2.0 - Vector2.ONE
				var r := minf(p.length(), 1.0)
				var a := pow(1.0 - r * r, 1.5) * (1.0 - smoothstep(0.55, 1.0, r))
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_falloff = ImageTexture.create_from_image(img)
		_falloff.resource_name = "warm_light_falloff"
	return _falloff

static func energy_for(kind: String) -> float:
	var d: Array = DEFS.get(kind, [])
	if d.is_empty():
		return 0.0
	var e := minf(float(d[1]) * SCALE * (1.0 - BLOOM_TRIM * Settings.bloom_amt()), CAP)
	if kind in WARM and Settings.comfort():
		e = minf(e * 0.90, COMFORT_CAP)
	return e

static func pulse(t: float, phase: float, comfort: bool) -> float:
	if comfort:
		return 1.0
	return 1.0 + 0.025 * sin(t * 1.65 + phase) + 0.013 * sin(t * 2.75 + phase * 1.7 + 0.8)

static func height_for(kind: String) -> float:
	if kind in ["ashhearth", "emberkiln", "campfire", "emberhearth_lamp"]:
		return 88.0
	if kind in WARM:
		return WARM_HEIGHT
	return RenderFX.POINT_LIGHT_HEIGHT

## A configured light for `kind`, positioned relative to the painted cell centre; null if the kind gives no light.
static func make(kind: String) -> PointLight2D:
	var d: Array = DEFS.get(kind, [])
	if d.is_empty():
		return null
	var l := PointLight2D.new()
	l.height = height_for(kind)
	l.name = "SteadyLight"
	l.texture = falloff_texture() if kind in WARM else (HD.tex(String(d[0])) if ResourceLoader.exists(String(d[0])) else FX.radial_texture(128))
	l.texture_scale = float(d[2])
	l.position = d[3]
	l.color = colour_for(kind)
	l.blend_mode = Light2D.BLEND_MODE_ADD
	l.shadow_enabled = false
	l.energy = energy_for(kind)
	l.set_meta("kind", kind)
	l.add_to_group(GROUP)
	if RaidPiece.is_torch(kind) or kind in ["ashhearth", "emberkiln", "campfire"]:
		var warm := Color(1.0, 0.72, 0.42, 1.0)
		var diameter := 54.0 if RaidPiece.is_torch(kind) else 78.0
		l.add_child(RenderFX.make_soft_halo(warm, diameter))
		return l
	var fh := RenderFX.flame_halo(kind)
	var h := RenderFX.make_halo(kind, (fh.centre as Vector2) - (d[3] as Vector2) if not fh.is_empty() else Vector2.ZERO)
	if fh.is_empty() and not ResourceLoader.exists("res://assets/house/lights/%s_e.png" % kind):
		h.scale = Vector2.ONE * float(HALO.get(kind, 0.6))
	l.add_child(h)
	return l

static func colour_for(kind: String) -> Color:
	if kind not in WARM:
		return Color.WHITE
	if kind in ["ashhearth", "emberkiln", "campfire"]:
		return Color8(246, 164, 94) if Settings.comfort() else Color8(255, 166, 83)
	return TORCH_COLOUR if Settings.comfort() else TORCH_COLOUR_FREE

static func _blend(l: PointLight2D) -> float:
	var pc := l.get_parent() as RaidPiece
	if pc != null:
		if pc.removed:
			return 0.0
		return pc.light_blend
	return 1.0

static func apply_energy(l: PointLight2D) -> void:
	var kind := String(l.get_meta("kind", ""))
	if not DEFS.has(kind):
		return
	var e := energy_for(kind) * _blend(l)
	if kind in WARM and not Settings.comfort():
		var p := l.global_position if l.is_inside_tree() else l.position
		var phase := fposmod(p.x * 0.013 + p.y * 0.021, TAU)
		e *= pulse(_time, phase, false)
	l.energy = minf(e, CAP)

## Re-apply energies and colours after a settings change.
static func refresh(tree: SceneTree) -> void:
	for l: Node in tree.get_nodes_in_group(GROUP):
		var light := l as PointLight2D
		var kind := String(light.get_meta("kind", ""))
		apply_energy(light)
		light.color = colour_for(kind)
	for l: Node in tree.get_nodes_in_group(SPELL_GROUP):
		var light := l as PointLight2D
		if light.has_meta("spell_energy"):
			_apply_spell(light)
	for h: Node in tree.get_nodes_in_group("bloom_halos"):
		RenderFX.apply_halo(h as Sprite2D)
	refresh_soft_halos(tree)

static func limit() -> int:
	match RenderFX.tier():
		"mobile": return MOBILE_LIMIT
		"low": return LOW_LIMIT
	return FULL_LIMIT

## Disable distant lights, then keep the nearest / highest-priority lights reaching the camera view.
static func cull(tree: SceneTree, center: Vector2, half: Vector2) -> void:
	if tree == null:
		return
	var candidates: Array = []
	var all := tree.get_nodes_in_group(GROUP)
	all.append_array(tree.get_nodes_in_group(SPELL_GROUP))
	for n: Node in all:
		var l := n as PointLight2D
		if l == null or not l.is_inside_tree():
			continue
		var rad := 128.0
		if l.texture:
			rad = 0.5 * maxf(float(l.texture.get_width()), float(l.texture.get_height())) * maxf(absf(l.texture_scale), 0.01)
		rad += 32.0
		var p := l.global_position
		var away := p.x + rad < center.x - half.x or p.x - rad > center.x + half.x or p.y + rad < center.y - half.y or p.y - rad > center.y + half.y
		var off := away or not l.is_visible_in_tree() or l.is_queued_for_deletion()
		if l.is_in_group(GROUP):
			var pc := l.get_parent() as RaidPiece
			if pc != null and (pc.removed or pc.light_blend <= 0.01):
				off = true
		elif bool(l.get_meta("pool_idle", false)):
			off = true
		if off:
			_set_active(l, false)
			continue
		var score := p.distance_to(center)
		var kind := String(l.get_meta("kind", ""))
		if kind in ["ashhearth", "emberkiln", "campfire"]:
			score -= 48.0
		elif l.is_in_group(SPELL_GROUP):
			score -= 64.0
		if l.enabled:
			score -= 12.0   # small hysteresis prevents switching between nearly equal lights
		candidates.append([score, l.get_instance_id(), l])
	var cap := limit()
	if candidates.size() > cap:
		candidates.sort_custom(func(a: Array, b: Array) -> bool:
			if float(a[0]) == float(b[0]):
				return int(a[1]) < int(b[1])
			return float(a[0]) < float(b[0]))
	for i in candidates.size():
		_set_active(candidates[i][2] as PointLight2D, i < cap)

static func _set_active(l: PointLight2D, active: bool) -> void:
	if l.enabled != active:
		l.enabled = active
	if bool(l.get_meta("culled", false)) == active or not l.has_meta("culled"):
		l.set_meta("culled", not active)
	for h: Node in l.get_children():
		if h is Sprite2D and h.is_in_group("soft_bloom_halos"):
			RenderFX.apply_soft_halo(h as Sprite2D)

static func refresh_soft_halos(tree: SceneTree) -> void:
	if tree == null:
		return
	for h: Node in tree.get_nodes_in_group("soft_bloom_halos"):
		RenderFX.apply_soft_halo(h as Sprite2D)
	for glow: Node in tree.get_nodes_in_group("crystal_glow"):
		glow.queue_redraw()

static func advance(tree: SceneTree, delta: float) -> void:
	if tree == null:
		return
	var comfort := Settings.comfort()
	if not comfort:
		_time += maxf(delta, 0.0)
	elif not _was_comfort:
		refresh(tree)
	if _was_comfort and not comfort:
		refresh(tree)
	_was_comfort = comfort

	for n: Node in tree.get_nodes_in_group(POOL_GROUP):
		var l := n as PointLight2D
		if bool(l.get_meta("pool_idle", true)):
			continue
		var age := float(l.get_meta("age", 0.0)) + maxf(delta, 0.0)
		l.set_meta("age", age)
		if age >= float(l.get_meta("duration", 0.45)):
			l.set_meta("pool_idle", true)
			_set_active(l, false)
			l.energy = 0.0
		elif not bool(l.get_meta("culled", false)):
			_apply_spell(l)

	if not comfort:
		for n: Node in tree.get_nodes_in_group(GROUP):
			var l := n as PointLight2D
			if l.enabled:
				apply_energy(l)

static func _apply_spell(l: PointLight2D) -> void:
	var e := float(l.get_meta("spell_energy", 0.0))
	if l.is_in_group(POOL_GROUP):
		var u := clampf(float(l.get_meta("age", 0.0)) / float(l.get_meta("duration", 0.45)), 0.0, 1.0)
		if Settings.comfort():
			e *= 1.0
		else:
			e *= sin(PI * clampf(0.18 + u * 0.82, 0.0, 1.0))
	if Settings.comfort():
		e = minf(e * 0.65, 0.65)
	l.energy = minf(e, CAP)

## Configure and register a moving projectile's light, preserving non-fire spell colours.
static func register_bolt(l: PointLight2D, tint: Color, fire: bool) -> void:
	l.height = WARM_HEIGHT
	l.texture = falloff_texture()
	l.texture_scale = 1.65 if fire else 1.0
	l.color = TORCH_COLOUR_FREE.lerp(Color8(255, 157, 76), 0.35) if fire else tint
	l.add_to_group(SPELL_GROUP)
	l.set_meta("kind", "ember_bolt" if fire else "spell_bolt")
	l.set_meta("spell_energy", 0.90 if fire else 0.65)
	_apply_spell(l)
	if fire and l.get_node_or_null("SoftBloom") == null:
		l.add_child(RenderFX.make_soft_halo(Color(1.0, 0.70, 0.40, 1.0), 42.0))

## Reuse a bounded pool for short-lived Ember spell illumination.
static func ember_burst(parent: Node, at: Vector2) -> PointLight2D:
	if parent == null or not parent.is_inside_tree():
		return null
	var chosen: PointLight2D = null
	var oldest: PointLight2D = null
	var count := 0
	for n: Node in parent.get_tree().get_nodes_in_group(POOL_GROUP):
		if n.get_parent() != parent:
			continue
		var l := n as PointLight2D
		count += 1
		if bool(l.get_meta("pool_idle", true)):
			chosen = l
			break
		if oldest == null or float(l.get_meta("age", 0.0)) > float(oldest.get_meta("age", 0.0)):
			oldest = l
	if chosen == null:
		if count < 4:
			chosen = PointLight2D.new()
			chosen.name = "EmberLight"
			chosen.texture = falloff_texture()
			chosen.texture_scale = 2.0
			chosen.height = WARM_HEIGHT
			chosen.color = TORCH_COLOUR_FREE
			chosen.blend_mode = Light2D.BLEND_MODE_ADD
			chosen.shadow_enabled = false
			chosen.add_to_group(POOL_GROUP)
			chosen.add_to_group(SPELL_GROUP)
			chosen.set_meta("kind", "ember_burst")
			chosen.add_child(RenderFX.make_soft_halo(Color(1.0, 0.70, 0.40, 1.0), 56.0))
			parent.add_child(chosen)
		else:
			chosen = oldest
	chosen.global_position = at
	chosen.set_meta("pool_idle", false)
	chosen.set_meta("age", 0.0)
	chosen.set_meta("duration", 0.45)
	chosen.set_meta("spell_energy", 0.95)
	_apply_spell(chosen)
	var main := parent as Main
	if main != null and main.player != null:
		Lights.cull(parent.get_tree(), main.lighting_center(), HD.view_size(parent.get_viewport()) * 0.5)
	else:
		_set_active(chosen, true)
	return chosen
