## Pooled hit sparks: a short pixel burst at the contact point. 3-4 streaks on light hits, 5 bigger ones on the
## finisher and heavy. Six 60 Hz frames, drawn as original pixel art (no texture). Never allocates after warm-up.
class_name HitSparks
extends Node2D

const LIFE_FRAMES := 6
const POOL_MAX := 16
const CORE := Color("#fff6d8")
const HOT := Color("#ffc857")
const EDGE := Color("#ff8a3c")

var age := -1            # -1 = idle in the pool
var dir := 1.0
var big := false
var parts: Array[Dictionary] = []   # {a: angle, v: speed px/frame, len: streak length}
var _rng := RandomNumberGenerator.new()
var back := Vector2.ZERO   # world -> screen scale (HD renders at 2x)

func _ready() -> void:
	z_index = 8
	back = Vector2.ONE * HD.s()
	var m := CanvasItemMaterial.new()
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED   # sparks keep their colour under world lighting
	material = m
	visible = false
	set_process(false)

func burst(at: Vector2, p_dir: float, p_big: bool) -> void:
	global_position = at.round()
	scale = back   # draw in screen pixels so streaks stay crisp 1-2 px lines at 2x
	dir = 1.0 if p_dir >= 0.0 else -1.0
	big = p_big
	age = 0
	parts.clear()
	var n := 5 if big else _rng.randi_range(3, 4)
	var spread := 1.0 if big else 0.8
	for i in n:
		var t := 0.0 if n == 1 else float(i) / float(n - 1) - 0.5
		var a := t * 2.0 * spread + _rng.randf_range(-0.12, 0.12)
		if dir < 0.0:
			a = PI - a
		parts.append({"a": a, "v": _rng.randf_range(2.4, 3.4) * (1.4 if big else 1.0), "len": (5.0 if big else 3.5) + _rng.randf_range(0.0, 1.0)})
	visible = true
	set_process(true)
	queue_redraw()

func _process(_delta: float) -> void:
	age += 1
	if age >= LIFE_FRAMES:
		age = -1
		visible = false
		set_process(false)
		return
	queue_redraw()

func _draw() -> void:
	if age < 0:
		return
	var f := float(age)
	var fade := 1.0 - f / float(LIFE_FRAMES)
	for pt: Dictionary in parts:
		var a: float = pt.a
		var d := Vector2(cos(a), sin(a))
		var dist := float(pt.v) * (f + 0.6)
		var ln: float = float(pt.len) * (1.0 if age < 3 else 0.6)
		var head := (d * dist).round()
		var tail := (d * maxf(dist - ln, 0.0)).round()
		var col := CORE if age < 2 else (HOT if age < 4 else EDGE)
		col.a = clampf(fade + 0.25, 0.0, 1.0)
		draw_line(tail, head, col, 1.0)
		if big and age < 3:
			draw_rect(Rect2(head - Vector2(1, 1), Vector2(3, 3)), Color(CORE, col.a))
	if age < 2:   # contact flash
		var r := 4.0 if big else 3.0
		draw_rect(Rect2(Vector2(-r, -r), Vector2(r * 2.0, r * 2.0)), CORE)
		draw_rect(Rect2(Vector2(-r - 2.0, -1), Vector2(r * 2.0 + 4.0, 2)), HOT)
		draw_rect(Rect2(Vector2(-1, -r - 2.0), Vector2(2, r * 2.0 + 4.0)), HOT)
