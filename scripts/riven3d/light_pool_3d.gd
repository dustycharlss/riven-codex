## Pooled OmniLight3D manager for torches/hearths/spells (0 shadows on mobile).
## Hard caps: 4 (Low) / 6 (Mobile) / 8 (Desktop). Zero per-frame allocations.
class_name LightPool3D
extends Node3D

const CAP_LOW := 4
const CAP_MOBILE := 6
const CAP_DESKTOP := 8

var _lights: Array[OmniLight3D] = []
var _sources: Array[Vector3] = []
var _max_active := CAP_DESKTOP

func _ready() -> void:
	_lights.clear()
	for i in CAP_DESKTOP:
		var l := OmniLight3D.new()
		l.name = "TorchLight%d" % i
		l.shadow_enabled = false
		l.light_color = Color(1.0, 0.72, 0.36)
		l.light_energy = 2.6
		l.omni_range = 7.8
		l.omni_attenuation = 1.35
		l.visible = false
		add_child(l)
		_lights.append(l)
	refresh_tier_cap()

func refresh_tier_cap() -> void:
	var t := RenderFX.tier()
	match t:
		"low": _max_active = CAP_LOW
		"mobile": _max_active = CAP_MOBILE
		_: _max_active = CAP_DESKTOP

func set_sources(positions: Array[Vector3]) -> void:
	_sources = positions

func active_cap() -> int:
	return _max_active

func update_for_focus(focus_xy: Vector2) -> int:
	refresh_tier_cap()
	var n := _sources.size()
	var used := 0
	# Pick up to _max_active closest sources without allocating arrays.
	var picked_mask := 0
	for slot in _lights.size():
		var l := _lights[slot]
		if slot >= _max_active or used >= n:
			l.visible = false
			continue
		var best_i := -1
		var best_d := 1e18
		for i in n:
			if i < 62 and ((picked_mask & (1 << i)) != 0):
				continue
			var p := _sources[i]
			var dx := p.x - focus_xy.x
			var dy := p.y - focus_xy.y
			var d := dx * dx + dy * dy
			if d < best_d:
				best_d = d
				best_i = i
		if best_i >= 0 and best_d <= 28.0 * 28.0:
			if best_i < 62:
				picked_mask |= (1 << best_i)
			l.position = _sources[best_i]
			l.visible = true
			used += 1
		else:
			l.visible = false
	return used
