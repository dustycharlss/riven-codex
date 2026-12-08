## A cosmetic follower. Trails the player; no combat, no flash, no camera change.
class_name Companion
extends Node2D

var owner_player: Player = null
var kind := ""
var facing := 1
var moving := false

func _ready() -> void:
	z_index = -1

func _physics_process(delta: float) -> void:
	if owner_player == null or not is_instance_valid(owner_player):
		queue_free()
		return
	var behind := Vector2(-18.0 * float(owner_player.facing), 4.0)
	if kind == "rimefleck":
		behind = Vector2(-14.0 * float(owner_player.facing), -10.0)
	var want: Vector2 = owner_player.global_position + behind
	var to: Vector2 = want - global_position
	var step := Companions.FOLLOW_SPEED * delta
	if to.length() <= step:
		global_position = want
	else:
		global_position += to.limit_length(step)
	moving = to.length() > 0.5
	if absf(to.x) > 1.0:
		facing = 1 if to.x > 0.0 else -1
	queue_redraw()

func _draw() -> void:
	Companions.draw_pet(self, kind, facing, String(owner_player.character.pet_cosmetic) if owner_player != null and is_instance_valid(owner_player) and owner_player.character else "", moving)
