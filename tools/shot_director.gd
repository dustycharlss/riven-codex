## Drives a short scripted scene, saves a screenshot of the viewport, then quits.
## Usage: xvfb-run godot --path . -- --seed=4242 --shot=combat --out=docs/shots/combat.png
extends Node

var main: Node
var shot := "overview"
var out_path := "user://shot.png"
var frame := 0

func _physics_process(_d: float) -> void:
	frame += 1
	var p: Player = main.player
	match shot:
		"overview":
			if frame < 70:
				p.inject_hold("move_left", true)
			else:
				p.inject_hold("move_left", false)
			if frame == 20:
				p.inject_hold("jump", true)
				p.inject_press("jump")
			if frame == 40:
				p.inject_hold("jump", false)
			if frame == 150:
				_save()
		"combat":
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var e: Enemy = main.spawn_enemy_at(main.world.gen.spawn_cell.x + 3)
				e.force_attack = "maul"
				e.force_no_delay = true
				p.deck.charge = 4.0
			if frame == 40:
				p.facing = 1
				p.try_cast(0)
			if frame == 58:
				_save()
		"telegraph":
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var e: Enemy = main.spawn_enemy_at(main.world.gen.spawn_cell.x + 4)
				e.force_attack = "tail_sweep"
				var e2: Enemy = main.spawn_enemy_at(main.world.gen.spawn_cell.x - 4)
				e2.force_attack = "maul"
			if frame == 64:
				_save()
		"roster":   # the three data-driven newcomers, each mid-tell
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
			if frame == 20:
				var sx: int = main.world.gen.spawn_cell.x
				var a: Enemy = main.spawn_enemy_at(sx + 5, "pitchurn")
				var b: Enemy = main.spawn_enemy_at(sx - 4, "keywarden")
				var c: Enemy = main.spawn_enemy_at(sx + 10, "glasschoir")
				for e in [a, b, c]:
					e.set_meta("shot", true)
			if frame == 60:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.force_no_delay = true
					e.facing = -1 if e.global_position.x > p.global_position.x else 1
					match e.kind:
						"pitchurn": e.start_attack("pitch_glob")
						"keywarden": e.start_attack("lockstep_slam")
						"glasschoir": e.start_attack("shard_fan")
			if frame == 88:
				_save()
		"cast":
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
			if frame == 30:
				p.facing = 1
				p.deck.hand[0] = "cinder_snap"
				p.deck.charge = 5.0
				p.try_cast(0)
			if frame == 44:
				_save()
		"nave":
			if frame == 5:
				var nv: Dictionary = main.world.gen.find_structure("nave")
				p.global_position = World.cell_center(Vector2i(int(nv.center_x), nv.cell.y)) + Vector2(0, -6)
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
			if frame == 60:
				_save()
		"ice":
			if frame == 10:
				p.facing = 1
				p.deck.hand[0] = "rime_wall"
				p.deck.charge = 5.0
				p.try_cast(0)
			if frame == 200:
				p.inject_hold("move_right", true)
			if frame == 215:
				p.inject_hold("jump", true)
				p.inject_press("jump")
			if frame == 236:
				p.inject_hold("jump", false)
				p.inject_hold("move_right", false)
			if frame == 260:
				_save()
		"cave":
			if frame == 2:
				_teleport_to_cave(p)
			if frame == 40:
				p.inject_hold("mine", true)
			if frame == 140:
				_save()
		"touch":
			if frame == 2:
				Settings.show_touch_controls = true
				main.touch.visible = true
			if frame == 60:
				_save()
		_:
			if frame == 60:
				_save()

func _teleport_to_cave(p: Player) -> void:
	var w: World = main.world
	var sc: Vector2i = w.gen.spawn_cell
	for r in range(0, 200):
		for sgn in [1, -1]:
			var x: int = sc.x + r * sgn
			for y in range(w.gen.surface[x] + 14, w.gen.height - 6):
				if w.get_tile(Vector2i(x, y)) == WorldGen.AIR and w.get_tile(Vector2i(x, y - 1)) == WorldGen.AIR and w.is_solid_cell(Vector2i(x, y + 1)):
					p.global_position = World.cell_center(Vector2i(x, y)) + Vector2(0, -6)
					p.spawn_point = p.global_position
					main.light_tint.color = Color(0.3, 0.28, 0.34)
					w.update_streaming(p.global_position, true)
					main.camera.snap_to_target()
					return

func _save() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := out_path
	if not path.begins_with("res://") and not path.begins_with("user://") and not path.begins_with("/"):
		path = ProjectSettings.globalize_path("res://") + path
	var err := img.save_png(path)
	print("[shot] %s -> %s (%dx%d) err=%d" % [shot, path, img.get_width(), img.get_height(), err])
	get_tree().quit(0 if err == OK else 1)
