## Enemy projectile (Pitchurn's pitch_glob): a slow moving hurtbox that goes through
## Player.receive_attack, so dodge i-frames work. Not parryable by default (dodge lesson).
extends Node2D

var owner_enemy: Node
var world: World
var dir := 1
var speed := 240.0
var radius := 4.0
var life := 0.6
var atk: Dictionary = {}
var glow := Color("#f69a3c")
var done := false

func _ready() -> void:
	add_to_group("enemy_projectiles")
	z_index = 5

func hurtbox() -> Rect2:
	return Rect2(global_position - Vector2(radius, radius), Vector2(radius, radius) * 2.0)

func _physics_process(delta: float) -> void:
	life -= delta
	position.x += dir * speed * delta
	if world and world.is_solid_at(global_position):
		queue_free()
		return
	for pc: Node in get_tree().get_nodes_in_group("raid_pieces"):   # a raider's glob splashes a door / barricade (fire)
		if owner_enemy and is_instance_valid(owner_enemy) and owner_enemy.raider and pc.blocks() and hurtbox().intersects(pc.rect()):
			pc.take_damage(float(atk.get("damage", 6.0)), true)
			queue_free()
			return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p and not done and hurtbox().intersects(p.hurtbox()):
		done = true
		var res := p.receive_attack(atk, self)
		if owner_enemy and is_instance_valid(owner_enemy):
			owner_enemy.last_outcome = res
		if res != "dodged":
			queue_free()
			return
	if life <= 0.0:
		queue_free()
	queue_redraw()

func _draw() -> void:
	draw_circle(Vector2.ZERO, radius + 1.5, Color(glow, 0.35))
	draw_circle(Vector2.ZERO, radius, glow)
	draw_circle(Vector2(-dir * 2, -1), 1.5, Color(1, 0.95, 0.8))
	for i in 3:   # trailing drips (shape cue for direction)
		draw_rect(Rect2(-dir * (radius + 3 + i * 3), -1 + (i % 2), 2, 2), Color(glow, 0.7 - i * 0.2))
