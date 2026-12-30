## Crisp pixel rendering of the liquid grid, limited to the visible area.
extends Node2D

var world: World
var _focus := Vector2i(-9999, -9999)
var _t := 0.0

func _ready() -> void:
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _process(delta: float) -> void:
	if world == null or world.liquids == null:
		return
	_t += delta
	var p := get_tree().get_first_node_in_group("player")
	var f := World.to_cell((p as Node2D).global_position) if p else Vector2i.ZERO
	if world.liquids.changed or f != _focus:
		_focus = f
		world.liquids.changed = false
		queue_redraw()

func _draw() -> void:
	if world == null or world.liquids == null or not world.liquids.ready:
		return
	var l := world.liquids
	var f := _focus
	if f.x == -9999:
		f = Vector2i.ZERO
	for cy in range(floori(float(f.y - 20) / 16.0), floori(float(f.y + 20) / 16.0) + 1):
		for cx in range(floori(float(f.x - 32) / 16.0), floori(float(f.x + 32) / 16.0) + 1):
			var k := Vector2i(cx, cy)
			if not l.by_chunk.has(k):
				continue
			for c: Vector2i in l.by_chunk[k]:
				if absi(c.x - f.x) > 32 or absi(c.y - f.y) > 20:
					continue
				var amount := l.level(c)
				if amount <= 0:
					continue
				var type := l.kind(c)
				# Undisturbed full frost-pool cells keep the original pond art.
				if type == Liquids.WATER and amount == Liquids.FULL and Fishing._pool_water(world, c):
					var role := String(world.gen.pool[c])
					if role == "water_top" or role == "water_body":
						continue
				var h := amount * World.TILE / Liquids.FULL
				var pos := Vector2(c.x * World.TILE, (c.y + 1) * World.TILE - h)
				var body := Color8(43, 112, 151, 184)
				var lip := Color8(139, 211, 226, 255)
				var shade := Color8(55, 137, 174, 180)
				if type == Liquids.LAVA:
					body = Color8(215, 78, 28, 235)
					lip = Color8(255, 190, 75, 255)
					shade = Color8(238, 119, 38, 235)
				draw_rect(Rect2(pos, Vector2(World.TILE, h)), body)
				if l.kind(c + Vector2i.UP) != type:
					draw_rect(Rect2(pos, Vector2(World.TILE, mini(2, h))), lip)
				elif h >= 4:
					var ox := posmod(c.x * 11 + c.y * 7, 20)
					draw_rect(Rect2(pos + Vector2(ox + 2, mini(h - 1, 8 + posmod(c.y * 5, 12))), Vector2(6, 1)), shade)
