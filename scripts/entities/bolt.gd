## Cinder Snap fire bolt: hits the first enemy (applies Ignite) and burns flammable tiles.
extends Node2D

var world: World
var dir := 1.0
var speed := 260.0
var damage := 10.0
var ignite := 1
var root := 0.0
var tint := Color("#ffb347")
var life := 1.2
var extra_opts: Dictionary = {}   # step 6 projectile cards: poise + statuses carried by the hit
var _light: PointLight2D
var fire := true

func _ready() -> void:
	z_index = 6
	_light = PointLight2D.new()
	Lights.register_bolt(_light, tint, fire)
	add_child(_light)

func _physics_process(delta: float) -> void:
	life -= delta
	global_position.x += dir * speed * delta
	var r := Rect2(global_position - Vector2(4, 3), Vector2(8, 6))
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e.is_dead() and r.intersects(e.hurtbox()):
			var opts := {"poise": 6.0}
			opts.merge(extra_opts, true)
			if ignite > 0:
				opts["ignite"] = ignite
			if root > 0.0:
				opts["root"] = root
			e.take_hit(damage, Vector2(dir * 90.0, -30.0), opts)
			var pl := get_tree().get_first_node_in_group("player")
			if pl and pl.has_method("spell_impact"):
				pl.spell_impact(e, false, dir)
			queue_free()
			return
	var c := World.to_cell(global_position)
	var id := world.get_tile(c)
	if id != WorldGen.AIR:
		if ignite > 0 and bool(GameData.block(id).get("flammable", false)):
			world.break_tile(c)   # fire burns wood
		if GameData.is_solid(id) or bool(GameData.block(id).get("flammable", false)):
			queue_free()
			return
	if life <= 0.0:
		queue_free()
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(-4, -2, 8, 4), tint)
	draw_rect(Rect2(-2, -1, 4, 2), Color("#fff1c2"))
	draw_rect(Rect2(-dir * 8 - 2, -1, 4, 2), Color(1, 0.4, 0.15, 0.6))
