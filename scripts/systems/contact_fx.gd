## Pixel splashes, mining clinks, burning and surface markers. Comfort mode uses steady shapes.
extends Node2D

var world: World
var effects: Array = []
var counts := {"splash": 0, "clink": 0, "lava": 0}
var _had := false

func _ready() -> void:
	z_index = 21
	var m := CanvasItemMaterial.new()
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = m

static func of(w: World) -> Node2D:
	var n := w.get_node_or_null("ContactFx") as Node2D
	if n == null:
		n = load("res://scripts/systems/contact_fx.gd").new()
		n.name = "ContactFx"
		n.world = w
		w.add_child(n)
	return n

func burst(kind: String, at: Vector2) -> void:
	counts[kind] = int(counts.get(kind, 0)) + 1
	if effects.size() >= 24:
		effects.pop_front()
	effects.append({"kind": kind, "at": world.to_local(at).round(), "t": 0.0, "life": 0.65 if kind == "splash" else 0.35, "calm": Settings.comfort()})
	queue_redraw()

func clear() -> void:
	effects.clear()
	queue_redraw()

func _process(delta: float) -> void:
	for e: Dictionary in effects:
		e.t = float(e.t) + delta
	effects = effects.filter(func(e): return float(e.t) < float(e.life))
	var p := get_tree().get_first_node_in_group("player") as Player
	var active := not effects.is_empty() or (p != null and p.world == world and (p.liquid_contact != 0 or p.burning_t > 0.0))
	if active or _had:
		queue_redraw()
	_had = active

func _px(p: Vector2, s := Vector2(2, 2), col := Color.WHITE) -> void:
	draw_rect(Rect2(p.round(), s), col)


func _draw() -> void:
	for e: Dictionary in effects:
		var at: Vector2 = e.at
		var t := float(e.t)
		var u := t / float(e.life)
		var calm: bool = bool(e.calm) or Settings.comfort()
		if e.kind == "splash":
			var col := Color(0.65, 0.88, 0.96, 0.9 if calm else 1.0 - u * 0.7)
			var spread := 9.0 if calm else roundf(5.0 + u * 13.0)
			draw_line(at + Vector2(-spread, 0), at + Vector2(-3, 0), col, 1.0)
			draw_line(at + Vector2(3, 0), at + Vector2(spread, 0), col, 1.0)
			if not calm:
				for i in 6:
					var vx := float(i - 2.5) * 22.0
					var vy := -65.0 - float(i % 3) * 20.0
					var q := at + Vector2(vx * t, vy * t + 180.0 * t * t)
					if q.y <= at.y + 1.0:
						_px(q, Vector2(2, 2), col)
		else:
			var col2 := Color8(255, 213, 125) if e.kind == "clink" else Color8(255, 139, 55)
			var k := 3.0 if calm else 3.0 + roundf(u * 12.0)
			for d: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 0.4), Vector2(1, 0.3), Vector2(0, -1.4), Vector2(0.3, 1)]:
				if calm and d.y > 0:
					continue
				var q2 := at + d * k
				_px(q2, Vector2(2, 2), col2)
				if not calm:
					_px(q2 - d * 2.0, Vector2.ONE, col2)
	var p := get_tree().get_first_node_in_group("player") as Player
	if p == null or p.world != world or world == null:
		return
	var pp := world.to_local(p.global_position).round()
	if p.liquid_contact == Liquids.WATER and world.liquids != null:
		var feet := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 2))
		var c := feet
		if world.liquids.kind(c) == Liquids.WATER:
			var sy := world.liquids.surface_y(c)
			if sy >= p.global_position.y - Player.SIZE.y * 0.5 and sy <= p.global_position.y + Player.SIZE.y * 0.5 + 1:
				var wobble := 0.0 if Settings.comfort() else roundf(sin(p._dig_clock * 5.0) * 2.0)
				draw_rect(Rect2(Vector2(pp.x - 10 - wobble, roundf(sy)), Vector2(6, 1)), Color8(165, 224, 237))
				draw_rect(Rect2(Vector2(pp.x + 5 + wobble, roundf(sy)), Vector2(6, 1)), Color8(165, 224, 237))
			if p.head_submerged and not Settings.comfort():
				for i in 3:
					var ph := fmod(p._dig_clock * 0.8 + float(i) / 3.0, 1.0)
					var b := pp + Vector2(4 + i * 2, -12 - roundf(ph * 18.0))
					if world.liquids.at_point(world.to_global(b)) == Liquids.WATER:
						draw_rect(Rect2(b, Vector2(2, 2)), Color8(160, 220, 237), false, 1.0)
	if p.burning_t > 0.0 and p.state != Player.S.DEAD:
		for i in 4:
			var x := -9.0 + float(i) * 6.0
			var h := 6.0 if Settings.comfort() else 5.0 + float(posmod(int(p._dig_clock * 10.0) + i * 3, 5))
			var base := pp + Vector2(x, 10 - (i % 2) * 8)
			draw_rect(Rect2(base + Vector2(0, -h), Vector2(3, h)), Color8(255, 112, 35))
			draw_rect(Rect2(base + Vector2(1, -h + 3), Vector2(1, maxf(1, h - 3))), Color8(255, 211, 91))
