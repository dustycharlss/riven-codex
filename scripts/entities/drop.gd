## An item drop: falls with simple tile collision, magnets to the player, picks up on touch.
extends Node2D

var item := "dirt"
var world: World
var velocity := Vector2.ZERO
var age := 0.0

func _ready() -> void:
	add_to_group("drops")
	z_index = 4

func _physics_process(delta: float) -> void:
	age += delta
	var p: Node2D = get_tree().get_first_node_in_group("player")
	if p and age > 0.25:
		var d := p.global_position - global_position
		var room: bool = not p.has_method("room_for") or int(p.room_for(item)) > 0   # a full pack leaves it on the ground
		if d.length() < 10.0 and room:
			p.add_item(item)
			Sfx.play("item_pickup")
			queue_free()
			return
		var mag := maxf(48.0, float(p.get("gfx").get("magnet_tiles", 0.0)) * World.TILE) if p.get("gfx") != null else 48.0   # Keeper's Satchel: 4 tiles
		if d.length() < mag and room:
			velocity = velocity.lerp(d.normalized() * 220.0, 0.2)
			global_position += velocity * delta
			return
	velocity.y = minf(velocity.y + 700.0 * delta, 300.0)
	if world != null and world.liquids != null and world.liquids.ready:
		var liquid := world.liquids.at_point(global_position)
		if liquid == Liquids.WATER:
			velocity.y = move_toward(velocity.y, -12.0, 1600.0 * delta)
			velocity.x *= maxf(0.0, 1.0 - 3.0 * delta)
	var next := global_position + Vector2(0, velocity.y * delta)
	if world.is_solid_at(next + Vector2(0, 3)):
		velocity.y = 0.0
		velocity.x *= 0.8
	else:
		global_position = next
	var nx := global_position + Vector2(velocity.x * delta, 0)
	if world.is_solid_at(nx):
		velocity.x = 0.0
	else:
		global_position = nx
	if age > 120.0:
		queue_free()
	if item != Gulth.ID:
		queue_redraw()   # coins never change how they look: drawn once

func _draw() -> void:
	var col := Color("#8a6a4a")
	match item:
		"stone": col = Color("#7d7f8a")
		"cutstone": col = Color("#b0a690")
		"wood": col = Color("#9c6b3d")
		"sapling": col = Color("#6fa64a")
		"ember_ore": col = Color("#ff7a2f")
		"ash_coin": col = Color("#f2d16b")
		"rime_shard": col = Color("#bfe6f6")
		"ember_resin": col = Color("#e8803a")
		"torch": col = Color("#e0a050")
	if item == Gulth.ID:   # a Gulth coin: Squid's coin face (frame 0 only, one painted glint; no spin, no bob, no blink)
		var ct := Gulth.tex(Gulth.PICKUP)
		if ct:
			draw_texture_rect_region(ct, Rect2(-8, -11, 16, 16), Rect2(0, 0, 16, 16))   # bottom row 14 sits on the floor (+3)
			return
		draw_circle(Vector2.ZERO, 3.5, Color8(150, 112, 40))
		draw_circle(Vector2.ZERO, 2.6, Gulth.COL)
		draw_rect(Rect2(-2, -2, 1, 1), Gulth.GLINT)
		return
	var bob := sin(age * 4.0) * 1.0
	draw_rect(Rect2(-3, -3 + bob, 6, 6), col)
	draw_rect(Rect2(-3, -3 + bob, 6, 6), col.lightened(0.4), false, 1.0)
