## Creator preview director (spec §2.1): idle breathe; every 4 s a calm 1.8 s authored turn, then idle
## facing the new side. No camera motion, no shake, no zoom, no bloom. Pose chips play one clip.
class_name CreatorPreview
extends Node2D

var doll: PaperDoll
var light: PointLight2D
var facing := 1
var idle_t := 0.0
var mode := "idle"           # idle | turn | pose
var pose_hold := false
const SIZE := Vector2(128, 160)

func _ready() -> void:
	doll = PaperDoll.new()
	doll.position = Vector2(64, 132)
	add_child(doll)
	light = PointLight2D.new()
	light.texture = FX.radial_texture(128)
	light.texture_scale = 1.6
	light.color = Color(1.0, 0.85, 0.65)
	light.energy = 1.0
	light.position = Vector2(80, 60)
	add_child(light)

func _process(delta: float) -> void:
	queue_redraw()
	match mode:
		"idle":
			if Settings.reduce_motion:
				return
			idle_t += delta
			if idle_t >= 4.0:
				idle_t = 0.0
				mode = "turn"
				doll.play("turn", 1.0, true)
		"turn":
			if doll.finished:
				facing = -facing
				doll.scale.x = facing
				mode = "idle"
				doll.play("idle", 1.0, true)
		"pose":
			if doll.finished and not pose_hold:
				mode = "idle"
				idle_t = 0.0
				doll.play("idle", 1.0, true)

func play_pose(anim: String) -> void:
	idle_t = 0.0
	if anim == "idle":
		mode = "idle"
		pose_hold = false
		doll.play("idle", 1.0, true)
	elif anim == "turn":
		mode = "turn"
		doll.play("turn", 1.0, true)
	elif anim == "run":
		mode = "pose"
		pose_hold = not pose_hold
		doll.play("run" if pose_hold else "idle", 0.7, true)
		if not pose_hold:
			mode = "idle"
	else:
		mode = "pose"
		pose_hold = false
		doll.play(anim, 1.0, true)

func _draw() -> void:
	for i in 10:
		draw_rect(Rect2(0, SIZE.y * i / 10.0, SIZE.x, SIZE.y / 10.0 + 1), Color("#0b0812").lerp(Color("#2b1530"), i / 10.0))
	# calm dark stone plinth
	draw_rect(Rect2(28, 132, 72, 6), Color("#3a3440"))
	draw_rect(Rect2(28, 132, 72, 1), Color("#5a5262"))
	draw_rect(Rect2(34, 138, 60, 14), Color("#26222c"))
	draw_rect(Rect2(34, 151, 60, 1), Color("#16141a"))
