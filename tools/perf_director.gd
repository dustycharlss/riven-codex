## Render perf check (tools/perf_render.sh): one tier per run, a scripted walk past ten steady lights at day,
## real (uncapped) frame times recorded in _process, written as JSON, then quit.
## Tiers: full / mobile = every new feature on (Bloom forced to 100 % as the worst case, haze on, LUT, sun, normals
## where art exists); low = the phone fallback (no normal maps, bloom or LUT).
extends Node

var main: Node
var tier := "mobile"
var out_path := "user://perf.json"
var frame := 0
var _last_us := 0
var samples: PackedFloat32Array = []
const WARM := 90
const WALK := 600

func _ready() -> void:
	process_priority = -100

func _physics_process(_d: float) -> void:
	frame += 1
	var p: Player = main.player
	if frame == 2:
		RenderFX.force_tier = tier
		Settings.bloom = 0.0 if tier == "low" else 1.0
		Settings.haze = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		for e in get_tree().get_nodes_in_group("enemies"):
			e.queue_free()
		main.auto_spawn = false
		main.clock.clock_s = 300.0
		main.clock.set_physics_process(false)
		var kinds := ["torch_wall", "torch_ground", "candle", "wall_lantern"]
		for i in 10:
			var l := Lights.make(kinds[i % kinds.size()])
			l.position = p.global_position + Vector2(-200 + i * 48, -40 - (i % 3) * 12)
			main.world.add_child(l)
		main.apply_comfort()
	if frame > WARM and frame <= WARM + WALK:
		var right := (frame - WARM) < WALK / 2
		p.inject_hold("move_right", right)
		p.inject_hold("move_left", not right)
	if frame == WARM + WALK + 1:
		p.inject_hold("move_left", false)
		_write()

func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	if frame > WARM and frame <= WARM + WALK and _last_us > 0:
		samples.append((now - _last_us) / 1000.0)
	_last_us = now

func _write() -> void:
	var s := Array(samples)
	s.sort()
	var n := s.size()
	var avg := 0.0
	for v: float in s:
		avg += v
	avg /= maxf(n, 1)
	var res := {"tier": tier, "features": RenderFX.features(tier), "frames": n, "avg_ms": snappedf(avg, 0.01),
		"p95_ms": snappedf(float(s[int(n * 0.95)]) if n > 0 else 0.0, 0.01), "max_ms": snappedf(float(s[n - 1]) if n > 0 else 0.0, 0.01),
		"halos": get_tree().get_nodes_in_group("bloom_halos").size(), "graded": main.world.grade != null,
		"renderer": RenderingServer.get_video_adapter_name()}
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(res))
	f.close()
	print("[perf] ", res)
	get_tree().quit()
