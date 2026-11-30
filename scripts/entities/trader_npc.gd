## Trader placeholder: Squid's Ashpack Peddler standing at a trader camp. Not attackable, no hurtbox.
## Interact (E) near him: idle -> talk -> shop_open -> shop_loop; again to close (shop_open reversed -> idle).
## The shop itself waits for the economy pass (stock keyed by world tier).
class_name TraderNPC
extends Node2D

var art: CreatureArt
var anim := "idle"
var t := 0.0
var facing := 1
var reverse := false
var walk_to := Vector2.INF        # raid assist: walk to the yard at T-10, home after (HOUSE_RAIDS §9)
var raid_mode := ""               # "" | "warning" | "active"
const WALK_SPEED := 46.0
const TALK_RANGE := 28.0

func _ready() -> void:
	art = CreatureArt.for_kind("trader")
	z_index = 3
	add_to_group("traders")

func interact_box() -> Rect2:
	return Rect2(global_position + Vector2(-20, -48), Vector2(40, 48))

## T-10: leave the stall for the yard, calling out (talk). No defend clip yet: idle facing the raiders.
func raid_call(yard: Vector2) -> void:
	walk_to = yard
	raid_mode = "warning"
	_play("talk")

func raid_over(home: Vector2) -> void:
	walk_to = home
	raid_mode = ""
	_play("idle")

func _process(delta: float) -> void:
	t += delta
	if walk_to != Vector2.INF:
		var dx := walk_to.x - position.x
		if absf(dx) <= WALK_SPEED * delta:
			position.x = walk_to.x
			walk_to = Vector2.INF
		else:
			position.x += signf(dx) * WALK_SPEED * delta
			facing = 1 if dx > 0.0 else -1
		var m := get_tree().get_first_node_in_group("main")
		if m and m.world:
			var cx := World.to_cell(position).x
			position.y = float(m.world.surface_y(cx)) * World.TILE
	if raid_mode != "":
		if raid_mode == "warning" and anim == "talk" and t > 1.0:
			_play("idle")
		queue_redraw()
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p and walk_to == Vector2.INF:
		facing = 1 if p.global_position.x > global_position.x else -1
		var near := interact_box().grow(TALK_RANGE).has_point(p.global_position)
		if near and Input.is_action_just_pressed("interact"):
			interact()
		if not near and anim != "idle":
			_play("idle")
	if art:
		var a := art.anim(anim)
		var n := int(a.get("frames", 1))
		if anim == "talk" and t > 1.2:
			_play("shop_open")
		elif anim == "shop_open" and t * float(a.get("fps", 10)) >= n:
			if reverse:
				reverse = false
				_play("idle")
			else:
				_play("shop_loop")
	queue_redraw()

func interact() -> void:
	match anim:
		"idle":
			_play("talk")
			var m := get_tree().get_first_node_in_group("main")
			if m:
				m.spawn_float("Wares soon, traveller.", Color("#ffd8a8"), global_position + Vector2(0, -64))
		"shop_loop", "talk":
			reverse = true
			_play("shop_open")

func _play(a: String) -> void:
	anim = a
	t = 0.0

func _draw() -> void:
	if art == null:
		return
	var fr := art.clip_frame(anim, t)
	if anim == "shop_open" and reverse:
		fr = int(art.anim("shop_open").get("frames", 5)) - 1 - fr
	art.draw_frame(self, anim, fr, Vector2.ZERO, facing)
