## Harmless weather-only critters (Puddleskip in rain, Stillmoth in snow). Slow wander, no combat, no flash.
class_name WeatherCritter
extends Node2D

var kind := "puddleskip"
var world: World
var vel := Vector2.ZERO
var facing := 1
var t := 0.0

func _ready() -> void:
	z_index = 3
	add_to_group("weather_critters")
	set_physics_process(true)

func _physics_process(delta: float) -> void:
	t += delta
	if world == null:
		return
	if kind == "stillmoth":
		vel.x = facing * 16.0
		vel.y = sin(t * 1.4) * 10.0
	else:
		vel.x = facing * 22.0
		vel.y = 0.0
	position += vel * delta
	var c := World.to_cell(position)
	var floor_y := world.surface_y(c.x) * World.TILE
	if kind != "stillmoth":
		position.y = floor_y - 5.0
	else:
		position.y = clampf(position.y, floor_y - 36.0, floor_y - 8.0)
	if fmod(t * 0.35 + position.x * 0.05, 1.0) < delta * 0.35:
		facing *= -1
	queue_redraw()

func _draw() -> void:
	# Simple 246-capped shapes; no animation frames, no flash.
	if kind == "stillmoth":
		draw_rect(Rect2(-3, -2, 6, 3), Color8(168, 176, 188))
		draw_rect(Rect2(-5, -3, 3, 2), Color8(148, 160, 176))
		draw_rect(Rect2(2, -3, 3, 2), Color8(148, 160, 176))
	else:
		draw_rect(Rect2(-3, -2, 6, 4), Color8(90, 122, 110))
		draw_rect(Rect2(-2, -4, 2, 2), Color8(70, 96, 88))
		draw_rect(Rect2(1, 1, 2, 2), Color8(58, 80, 74))
