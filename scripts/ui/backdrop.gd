## Dusk parallax backdrop drawn procedurally (placeholder for HD-2D painted layers).
## Parallax factors are low so the background drifts slowly (motion-comfort).
extends Node2D

var camera: Camera2D
var world: World
var _hills: PackedFloat32Array

func _ready() -> void:
	var n := FastNoiseLite.new()
	n.seed = 99
	n.frequency = 0.01
	_hills.resize(2048)
	for i in 2048:
		_hills[i] = n.get_noise_1d(i)

func _process(_d: float) -> void:
	queue_redraw()

func _draw() -> void:
	var vs := get_viewport_rect().size
	var cam := camera.global_position if camera else Vector2.ZERO
	var depth := 0.0
	if world:
		var surf := float(world.gen.surface[clampi(int(cam.x / World.TILE), 0, world.gen.width - 1)] * World.TILE)
		depth = clampf((cam.y - surf) / 300.0, 0.0, 1.0)
	# sky bands: violet -> ember horizon
	var top := Color("#1c1430").lerp(Color("#07060a"), depth)
	var bot := Color("#b0533a").lerp(Color("#120d10"), depth)
	var bands := 12
	for i in bands:
		var t := float(i) / bands
		draw_rect(Rect2(0, vs.y * t, vs.x, vs.y / bands + 1), top.lerp(bot, t * t))
	# far ruins (0.08 parallax)
	var far := Color("#2a1d2e").lerp(Color("#0a080c"), depth)
	var off := fmod(cam.x * 0.08, 64.0)
	for i in range(-1, int(vs.x / 64.0) + 2):
		var x := i * 64.0 - off
		var seed_i := int(floor((cam.x * 0.08) / 64.0)) + i
		var h := 40.0 + float(absi(seed_i * 37) % 50)
		draw_rect(Rect2(x, vs.y * 0.62 - h, 18, h + vs.y), far)
		if seed_i % 3 == 0:
			draw_rect(Rect2(x + 4, vs.y * 0.62 - h - 10, 10, 10), far)   # bell tower cap
	# burnt hills (0.2 parallax)
	var mid := Color("#1f1518").lerp(Color("#050405"), depth)
	var step := 8.0
	var base_y := vs.y * 0.72 - (cam.y - 1100.0) * 0.05
	var pts := PackedVector2Array()
	pts.append(Vector2(0, vs.y))
	var x2 := 0.0
	while x2 <= vs.x + step:
		var wx := int((x2 + cam.x * 0.2) / step) & 2047
		pts.append(Vector2(x2, base_y + _hills[wx] * 40.0))
		x2 += step
	pts.append(Vector2(vs.x, vs.y))
	draw_colored_polygon(pts, mid)
