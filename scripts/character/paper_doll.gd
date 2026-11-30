## Animated 64x64 layered paper doll (spec §8.2). One AnimatedSprite2D per layer, all sharing one
## clock so layers can't drift; palette-swap shader per layer. Facing = scale.x on this root.
## Foot-plant (32,56) sits on this node's origin. In-game the Player places it at (0, 13).
class_name PaperDoll
extends Node2D

const SHADER := preload("res://shaders/palette_swap.gdshader")
const GLOW_SHADER := preload("res://shaders/palette_swap_emissive.gdshader")
const GLOW_LAYER := "accent"   # Squid's _e masks: the accent runes only

var layers: Dictionary = {}       # layer -> AnimatedSprite2D
var appearance: Dictionary = {}
var anim := "idle"
var speed := 1.0
var t := 0.0
var hold_frame := -1               # >=0 holds a frame (jump uses vertical velocity)
var finished := false
var accent_light: PointLight2D
var glow: AnimatedSprite2D         # unshaded twin of the accent layer, alpha = its _e mask (steady)
var _root: Node2D

func _init() -> void:
	_root = Node2D.new()
	_root.name = "Layers"
	add_child(_root)
	for layer in HeroLayers.LAYER_ORDER:
		var sp := AnimatedSprite2D.new()
		sp.name = layer.to_pascal_case()
		sp.centered = false
		sp.offset = Vector2(-HeroLayers.PIVOT.x, -HeroLayers.PIVOT.y)
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var m := ShaderMaterial.new()
		m.shader = SHADER
		sp.material = m
		sp.sprite_frames = SpriteFrames.new()
		_root.add_child(sp)
		layers[layer] = sp
	glow = AnimatedSprite2D.new()
	glow.name = "AccentGlow"
	glow.centered = false
	glow.offset = Vector2(-HeroLayers.PIVOT.x, -HeroLayers.PIVOT.y)
	glow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var gm := ShaderMaterial.new()
	gm.shader = GLOW_SHADER
	glow.material = gm
	glow.sprite_frames = SpriteFrames.new()
	glow.visible = false
	_root.add_child(glow)
	accent_light = PointLight2D.new()
	accent_light.texture = FX.radial_texture(64)
	accent_light.energy = 0.5
	accent_light.position = Vector2(0, -30)
	accent_light.enabled = false
	add_child(accent_light)

func apply(ap: Dictionary) -> void:
	appearance = ap.duplicate(true)
	var pal: Dictionary = ap.get("palette", {})
	for layer in layers.keys():
		var sp: AnimatedSprite2D = layers[layer]
		var slot := HeroLayers.slot_for_layer(layer)
		var variant := String(ap.get(slot, ""))
		sp.visible = variant != "" and variant != "none"
		sp.set_meta("variant", variant)
		sp.sprite_frames = SpriteFrames.new()   # rebuilt lazily per clip
		var group := HeroLayers.palette_group_for_layer(layer)
		var stops := HeroLayers.stops4(group, String(pal.get(group, "")))
		var m: ShaderMaterial = sp.material
		for i in 4:
			m.set_shader_parameter("c%d" % i, stops[i])
			if layer == GLOW_LAYER:
				(glow.material as ShaderMaterial).set_shader_parameter("c%d" % i, stops[i])
	glow.sprite_frames = SpriteFrames.new()
	var accent := String(ap.get("accent", "none"))
	accent_light.enabled = accent != "none"
	if accent_light.enabled:
		accent_light.color = HeroLayers.stops4("accent", String(pal.get("accent", "")))[2]
	_ensure_clip(anim)
	_apply_frame()

func _ensure_clip(a: String) -> void:
	var body_type := String(appearance.get("body", "standard"))
	for layer in layers.keys():
		var sp: AnimatedSprite2D = layers[layer]
		if not sp.visible:
			continue
		var sf := sp.sprite_frames
		if sf.has_animation(a):
			continue
		sf.add_animation(a)
		sf.set_animation_loop(a, bool(HeroLayers.anims().get(a, {}).get("loop", false)))
		for tex in HeroLayers.frames(layer, String(sp.get_meta("variant")), a, body_type):
			sf.add_frame(a, tex)
		if sp.animation != a:
			sp.animation = a
	var acc: AnimatedSprite2D = layers.get(GLOW_LAYER)
	if acc != null and acc.visible and not glow.sprite_frames.has_animation(a):
		var ef := HeroLayers.emissive_frames(GLOW_LAYER, String(acc.get_meta("variant")), a, body_type)
		if not ef.is_empty():
			glow.sprite_frames.add_animation(a)
			glow.sprite_frames.set_animation_loop(a, bool(HeroLayers.anims().get(a, {}).get("loop", false)))
			for tex in ef:
				glow.sprite_frames.add_frame(a, tex)

## Same clip on every layer, same frame index (spec §8.2).
func play(a: String, p_speed := 1.0, from_start := false) -> void:
	if a != anim or from_start:
		anim = a
		t = 0.0
		finished = false
		_ensure_clip(a)
	speed = p_speed
	hold_frame = -1

func hold(a: String, frame: int) -> void:
	if a != anim:
		anim = a
		_ensure_clip(a)
	hold_frame = frame

func frame_count() -> int:
	return int(HeroLayers.anims().get(anim, {}).get("frames", 6))

func current_frame() -> int:
	var n := frame_count()
	if hold_frame >= 0:
		return clampi(hold_frame, 0, n - 1)
	var d := float(HeroLayers.anims().get(anim, {}).get("duration", 0.8))
	if d <= 0.0:
		return 0
	var loop := bool(HeroLayers.anims().get(anim, {}).get("loop", false))
	var fi := int(floor(t / d * n))
	if loop:
		return fi % n
	if fi >= n:
		finished = true
	return mini(fi, n - 1)

func _process(delta: float) -> void:
	t += delta * speed
	_apply_frame()

func _apply_frame() -> void:
	var fi := current_frame()
	for sp in layers.values():
		if sp.visible and sp.sprite_frames.has_animation(anim):
			if sp.animation != anim:
				sp.animation = anim
			sp.frame = mini(fi, sp.sprite_frames.get_frame_count(anim) - 1)
	var acc: AnimatedSprite2D = layers.get(GLOW_LAYER)
	glow.visible = acc != null and acc.visible and glow.sprite_frames.has_animation(anim) and bool(RenderFX.features().emissive)
	if glow.visible:
		if glow.animation != anim:
			glow.animation = anim
		glow.frame = mini(fi, glow.sprite_frames.get_frame_count(anim) - 1)
