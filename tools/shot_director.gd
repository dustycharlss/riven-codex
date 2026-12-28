## Drives a short scripted scene, saves a screenshot of the viewport, then quits.
## Usage: xvfb-run godot --path . -- --seed=4242 --shot=combat --out=docs/shots/combat.png
extends Node

var main: Node
var shot := "overview"
var out_path := "user://shot.png"
var frame := 0

func _physics_process(_d: float) -> void:
	frame += 1
	if frame == 1 and _clean():
		CreatureArt.log_em = true   # record the emissive pixels drawn, for <out>.em.png
	if frame == 1 and "--after-fade" in OS.get_cmdline_user_args():
		main.hud.hint_t = 999.0   # as after the first 20 s + 1 s fade: keyboard hint lines gone
	if frame == 1 and "--bloom" in OS.get_cmdline_user_args():
		Settings.bloom = 1.0   # show the emissive halos (off by default); applied to halos as they are made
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
		"pick_need":   # STEP 1: bare hands on stone, steady "Needs a stronger pick." note
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				p.inventory = {}
				p.use_mouse_aim = false
				var below := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4)) + Vector2i(0, 1)
				main.world.set_tile(below, WorldGen.STONE)
				main.world.built.erase(below)
				p._pick_note_cell = Vector2i(-999, -999)
				p.inject_hold("move_down", true)
				p.inject_hold("mine", true)
			if frame == 50:
				_save()
		"pick_ok":   # STEP 1: Splinter Pick mid-swing on stone
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				p.inventory = {"splinter_pick": 1}
				p.use_mouse_aim = false
				var below := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4)) + Vector2i(0, 1)
				main.world.set_tile(below, WorldGen.STONE)
				main.world.built.erase(below)
				p.inject_hold("move_down", true)
				p.inject_hold("mine", true)
			if frame == 25:
				_save()
		"emberkiln":   # STEP 2: the Emberkiln panel (Ember bar + Emberlock Pick)
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var at := World.to_cell(p.global_position) + Vector2i(2, 0)
				# stand the kiln on a floor cell beside the player
				var floor := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4)) + Vector2i(2, 0)
				main.raids.place_room_piece("emberkiln", floor)
				p.inventory["ember_ore"] = int(p.inventory.get("ember_ore", 0)) + 6
			if frame == 20:
				main.kiln_ui.open_kiln()
			if frame == 40:
				_save()
		"recipes":   # STEP 2: PACK recipe browser, wood -> used in Splinter
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				p.add_item("wood", 8)
			if frame == 16:
				main.inventory_ui.open_panel()
			if frame == 24:
				main.inventory_ui.toggle_recipes()
				var sl: Array = p.pack()
				for i in sl.size():
					if not sl[i].is_empty() and String(sl[i].id) == "wood":
						main.inventory_ui.tap_slot(i)
						break
			if frame == 50:
				_save()
		"salvewright":   # STEP 3: Salvewright shop, Mend wounds, at ease if the Peddler is next door
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				_shot_town_setup(p, true)
			if frame == 28:
				for t: Node in get_tree().get_nodes_in_group("traders"):
					if t is TraderNPC and (t as TraderNPC).kind == "salvewright":
						p.global_position = t.global_position + Vector2(24, 0)
						p.hp = p.max_hp * 0.45
						p.inventory["ash_coin"] = int(p.inventory.get("ash_coin", 0)) + 40
						main.shop.open_for(t)
						break
			if frame == 50:
				_save()
		"town_rooms":   # STEP 3: Peddler and Salvewright in neighbouring rooms, plaques visible
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				_shot_town_setup(p, false)
			if frame == 40:
				_save()
		"wortalembic":   # STEP 4: the Wortalembic still, flasks and draughts listed
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var floor := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4)) + Vector2i(2, 0)
				if main.world.is_solid_cell(floor):
					floor += Vector2i(0, -1)
				main.raids.place_room_piece("wortalembic", floor)
				p.inventory["cutstone"] = int(p.inventory.get("cutstone", 0)) + 4
				p.inventory["ashsprig"] = int(p.inventory.get("ashsprig", 0)) + 4
				p.inventory["rimefrond"] = int(p.inventory.get("rimefrond", 0)) + 2
				p.inventory["cinderspore"] = int(p.inventory.get("cinderspore", 0)) + 2
				p.inventory["ember_resin"] = int(p.inventory.get("ember_resin", 0)) + 2
				p.inventory["stillflask"] = int(p.inventory.get("stillflask", 0)) + 4
			if frame == 20:
				main.alembic_ui.open_alembic()
			if frame == 40:
				_save()
		"veinlight":   # STEP 4: Veinlight tincture, steady ember-ore outline, HUD timer
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				p.status.apply("veinlight", 45.0)
				p.status.apply("shell", 30.0)
				var foot := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
				for i in 3:
					var c := foot + Vector2i(2 + i, 0)
					main.world.set_tile(c, WorldGen.EMBER_ORE)
				# a herb at the player's feet so the gatherable prop is in frame
				var air := foot + Vector2i(1, -1)
				main.world.set_tile(air, WorldGen.AIR)
				main.world.gen.herb_props[air] = "ashsprig"
				main.world.herbs_taken.erase(main.world.herb_key(air))
			if frame == 30:
				_save()
		"hollow_wake":   # STEP 5: The Hollow Wake, steady announcement, extra foes, no flashing sky
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				main.clock.clock_s = 800.0   # night, well after dusk
				main.world.gen.settings.hollow_wake = true
				main.world.hollow_wake_noted = false
				HollowWake.begin(main, true)
				var sx: int = main.world.gen.spawn_cell.x
				main.spawn_enemy_at(sx + 3)
				main.spawn_enemy_at(sx + 5)
				main.spawn_enemy_at(sx - 3)
			if frame == 40:
				_save()
		"latchwright_bound":   # batch 3: bound Latchwright in a cave, still
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var lc: Vector2i = main.world.gen.latchwright_cell
				if lc.x >= 0:
					var w: World = main.world
					for dx in range(-4, 2):
						for dy in range(-2, 1):
							var c := Vector2i(lc.x + dx, lc.y + dy)
							if w.get_t_safe(c) not in [WorldGen.BEDROCK, WorldGen.CUTSTONE]:
								w.set_tile(c, WorldGen.AIR)
						var fl := Vector2i(lc.x + dx, lc.y + 1)
						if w.get_t_safe(fl) == WorldGen.AIR:
							w.set_tile(fl, WorldGen.STONE)
					p.global_position = Vector2((lc.x - 3) * World.TILE + 16, (lc.y + 1) * World.TILE)
					p.facing = 1
					w.update_streaming(p.global_position, true)
					main.camera.snap_to_target()
			if frame == 40:
				_save()
		"latchwright_shop":   # batch 3: freed Latchwright's tinker shop
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				main.world.latchwright_freed = true
				var tn := TraderNPC.new()
				tn.kind = "latchwright"
				tn.is_town = true
				tn.camp_key = "latchwright"
				tn.position = p.global_position + Vector2(36, 0)
				main.add_child(tn)
				p.inventory["ash_coin"] = int(p.inventory.get("ash_coin", 0)) + 80
				Shop.ensure_stock(main.world, "latchwright", 0, 4242, p.character, "latchwright")
			if frame == 28:
				for t: Node in get_tree().get_nodes_in_group("traders"):
					if t is TraderNPC and (t as TraderNPC).kind == "latchwright":
						p.global_position = t.global_position + Vector2(24, 0)
						main.shop.open_for(t)
						break
			if frame == 50:
				_save()
		"gloamsee":   # batch 3: Gloamsee lift in a dark cave, no pulse
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				p.status.apply("gloamsee", 60.0)
				p.gloam_amt = 1.0
				p.global_position = p.global_position + Vector2(0, 18 * World.TILE)
				# keep the player in air if we dropped into solid
				var foot := World.to_cell(p.global_position)
				for _i in 24:
					if not main.world.is_solid_cell(foot) and not main.world.is_solid_cell(foot + Vector2i(0, -1)):
						break
					p.global_position.y -= World.TILE
					foot = World.to_cell(p.global_position)
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.settle_light()
			if frame == 40:
				_save()
		"cinderblight":   # batch 3: Cinderblight veil on ash soil, no pulse
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var w: World = main.world
				var sx: int = w.gen.spawn_cell.x + 36
				var sy: int = int(w.gen.surface[clampi(sx, 2, w.gen.width - 3)])
				p.global_position = Vector2(sx * World.TILE + World.TILE * 0.5, sy * World.TILE)
				w.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				var foot2 := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
				for dx in range(-8, 10):
					for dy in range(-8, 5):
						var c := foot2 + Vector2i(dx, dy)
						var id := w.get_t_safe(c)
						if id in [WorldGen.ASH_GRASS, WorldGen.ASH_SOIL, WorldGen.DIRT, WorldGen.LEAVES, WorldGen.TRUNK]:
							w.blight[w.herb_key(c)] = true
						elif id not in [WorldGen.BEDROCK, WorldGen.CUTSTONE, WorldGen.EMBER_ORE, WorldGen.PLANK, WorldGen.AIR, WorldGen.ICE, WorldGen.STONE] and dy >= 0:
							w.set_tile(c, WorldGen.ASH_SOIL if dy >= 1 else WorldGen.ASH_GRASS)
							w.blight[w.herb_key(c)] = true
				if w.herb_fx:
					w.herb_fx.queue_redraw()
			if frame == 40:
				_save()
		"starter_vein":   # batch 3: guaranteed first-cave ember vein
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var w2: World = main.world
				var foot3 := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
				var vein: Array = [foot3 + Vector2i(2, 1), foot3 + Vector2i(3, 1), foot3 + Vector2i(4, 1), foot3 + Vector2i(3, 2)]
				for c: Vector2i in vein:
					w2.set_tile(c, WorldGen.EMBER_ORE)
				for c: Vector2i in [foot3 + Vector2i(2, 0), foot3 + Vector2i(3, 0), foot3 + Vector2i(4, 0)]:
					if w2.get_t_safe(c) != WorldGen.AIR:
						w2.set_tile(c, WorldGen.AIR)
				p.global_position = World.cell_center(foot3) + Vector2(0, 14)
				w2.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
			if frame == 40:
				_save()
		"fishing":   # batch 4: Rillrod at a still forest basin, waiting, no flash
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var w: World = main.world
				var cx: int = w.gen.spawn_cell.x + 24
				var fy: int = w.surface_y(cx) - 1
				if fy < 4:
					fy = 4
				for x in range(cx, cx + 6):
					w.set_tile(Vector2i(x, fy + 1), WorldGen.DIRT)
					w.set_tile(Vector2i(x, fy), WorldGen.AIR)
					w.set_tile(Vector2i(x, fy - 1), WorldGen.AIR)
					for y in range(maxi(1, fy - 10), fy):
						if w.is_solid_cell(Vector2i(x, y)):
							w.set_tile(Vector2i(x, y), WorldGen.AIR)
				var water := Vector2i(cx + 2, fy)
				p.inventory["rillrod"] = 1
				p.inventory["glowgrub"] = 3
				p.selected_item = "rillrod"
				p.global_position = World.cell_center(water + Vector2i(-2, -1))
				p.velocity = Vector2.ZERO
				p.facing = 1
				w.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				w._herb_fx_maybe_redraw(p.global_position, true)
				Fishing.try_start(p, water)
			if frame == 30:
				_save()
		"fishing_catch":   # batch 4: a finished Ashwood catch, still note, no splash
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var w3: World = main.world
				var cx3: int = w3.gen.spawn_cell.x + 24
				var fy3: int = w3.surface_y(cx3) - 1
				if fy3 < 4:
					fy3 = 4
				for x in range(cx3, cx3 + 6):
					w3.set_tile(Vector2i(x, fy3 + 1), WorldGen.DIRT)
					w3.set_tile(Vector2i(x, fy3), WorldGen.AIR)
					w3.set_tile(Vector2i(x, fy3 - 1), WorldGen.AIR)
					for y in range(maxi(1, fy3 - 10), fy3):
						if w3.is_solid_cell(Vector2i(x, y)):
							w3.set_tile(Vector2i(x, y), WorldGen.AIR)
				var water3 := Vector2i(cx3 + 2, fy3)
				p.inventory["rillrod"] = 1
				p.inventory["ashfin"] = 1
				p.selected_item = "rillrod"
				p.global_position = World.cell_center(water3 + Vector2i(-2, -1))
				p.velocity = Vector2.ZERO
				p.facing = 1
				w3.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				w3._herb_fx_maybe_redraw(p.global_position, true)
				main.hud.show_note("Ashfin.", 6.0)
				p.feedback.emit("Ashfin", Color("#8a7a52"), p.global_position + Vector2(0, -26))
			if frame == 30:
				_save()
		"stilliron_catch":   # batch 4: super-rare Stilliron Pick catch, steady Super rare note, no flash
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var w4: World = main.world
				var cx4: int = w4.gen.spawn_cell.x + 24
				var fy4: int = w4.surface_y(cx4) - 1
				if fy4 < 4:
					fy4 = 4
				for x in range(cx4, cx4 + 6):
					w4.set_tile(Vector2i(x, fy4 + 1), WorldGen.DIRT)
					w4.set_tile(Vector2i(x, fy4), WorldGen.AIR)
					w4.set_tile(Vector2i(x, fy4 - 1), WorldGen.AIR)
					for y in range(maxi(1, fy4 - 10), fy4):
						if w4.is_solid_cell(Vector2i(x, y)):
							w4.set_tile(Vector2i(x, y), WorldGen.AIR)
				var water4 := Vector2i(cx4 + 2, fy4)
				p.inventory["rillrod"] = 1
				p.inventory["stilliron_pick"] = 1
				p.selected_item = "stilliron_pick"
				p.global_position = World.cell_center(water4 + Vector2i(-2, -1))
				p.velocity = Vector2.ZERO
				p.facing = 1
				p.pack()
				w4.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				w4._herb_fx_maybe_redraw(p.global_position, true)
				if main.hud:
					main.hud.hint_t = 30.0
					main.hud.show_note(Fishing.catch_note("stilliron_pick"), 6.0)
				p.feedback.emit(Fishing.name_of("stilliron_pick"), Color("#a8b4bc"), p.global_position + Vector2(0, -26))
			if frame == 30:
				_save()
		"cistern":   # batch 4: frost cistern hall, Rimelock on its plinth, not yet sealed
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Rimelock:
						e.queue_free()
				var ar: CisternArena = main.cistern
				# just inside the left gate, short of the 3-tile seal line, so the hall reads without the HP bar
				p.global_position = Vector2((ar.x0 + 2) * World.TILE + 8.0, ar.floor_y * World.TILE - 14.0)
				p.velocity = Vector2.ZERO
				p.facing = 1
				if ar.sealed:
					ar.unseal()
					if ar.boss:
						ar.boss.armed = false
				main.world.update_streaming(p.global_position, true)
				main.camera.unlock()
				main.camera.snap_to_target()
			if frame == 40:
				_save()
		"rimelock":   # batch 4: sealed cistern, fixed camera, mid Rime Lance tell, no zoom or shake
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Rimelock:
						e.queue_free()
				var ar2: CisternArena = main.cistern
				p.global_position = Vector2(ar2.center_px().x - 70.0, ar2.floor_y * World.TILE - 14.0)
				p.velocity = Vector2.ZERO
				p.facing = 1
				main.world.update_streaming(p.global_position, true)
			if frame == 25:
				var ar3: CisternArena = main.cistern
				if not ar3.sealed:
					ar3.seal()
				var rl: Rimelock = ar3.boss
				rl.gap_t = 99.0
				rl.force_no_delay = true
				rl.facing = -1
				rl.start_attack("rime_lance")
			if frame == 50:
				main.camera.global_position = main.cistern.framing_point()
				_save()
		"hammer":   # batch 4: Bevel Mallet slopes and a half-ramp on dirt, no flash
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var wh: World = main.world
				var base := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4)) + Vector2i(2, 1)
				for i in 4:
					var c := base + Vector2i(i, 0)
					wh.set_tile(c, WorldGen.DIRT)
					wh.built.erase(c)
				wh.set_slope(base, "slope45_r")
				wh.set_slope(base + Vector2i(1, 0), "slope45_l")
				wh.set_slope(base + Vector2i(2, 0), "slope21_r_lo")
				wh.set_slope(base + Vector2i(3, 0), "slope21_l_lo")
				p.inventory["bevel_mallet"] = 1
				p.selected_item = "bevel_mallet"
				p.pack()
				p.global_position = World.cell_center(base + Vector2i(-2, -1))
				p.velocity = Vector2.ZERO
				p.facing = 1
				wh.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				if main.hud:
					main.hud.hint_t = 30.0
					main.hud.queue_redraw()
			if frame == 40:
				_save()
		"pets":   # batch 4: Mossel follows, no flash
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				p.inventory["mossel"] = 1
				p.selected_item = "mossel"
				p.pack()
				p.companion_id = ""
				p.mounted_id = ""
				Companions.sync(p)
				p.selected_item = "mossel"
				Companions.try_use(p)
				p.facing = 1
				p.velocity = Vector2.ZERO
				main.camera.snap_to_target()
				if main.hud:
					main.hud.hint_t = 30.0
					main.hud.queue_redraw()
			if frame == 8 and p.companion:
				p.inject_hold("move_right", true)
			if frame == 28:
				p.inject_hold("move_right", false)
				p.velocity.x = 0.0
				main.camera.snap_to_target()
			if frame == 50:
				_save()
		"mount":   # batch 4: Ridgeback, speed-capped, camera still
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				p.inventory["ridgeback"] = 1
				p.inventory["mossel"] = 1
				p.selected_item = "ridgeback"
				p.pack()
				p.companion_id = "mossel"
				p.mounted_id = "ridgeback"
				Companions.sync(p)
				p.facing = 1
				p.velocity = Vector2.ZERO
				main.camera.snap_to_target()
				if main.hud:
					main.hud.hint_t = 30.0
					main.hud.queue_redraw()
			if frame == 40:
				_save()
		"furniture":   # batch 5: a Rillwood room, no flash
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var wh: World = main.world
				var rd2: RaidDirector = main.raids
				var foot := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
				var x0 := foot.x + 2
				var yf := foot.y
				# a small enclosed room to the right of the player
				for x in range(x0, x0 + 8):
					for y in range(yf - 4, yf + 2):
						var edge := x == x0 or x == x0 + 7 or y == yf - 4 or y == yf + 1
						wh.set_tile(Vector2i(x, y), WorldGen.PLANK if edge else WorldGen.AIR)
				wh.set_tile(Vector2i(x0, yf), WorldGen.AIR)
				wh.set_tile(Vector2i(x0, yf - 1), WorldGen.AIR)
				for x in range(x0 + 1, x0 + 7):
					for y in range(yf - 3, yf + 1):
						wh.place_back_wall(Vector2i(x, y), "wood")
				for id: String in FurnitureSets.all_piece_ids():
					if FurnitureSets.set_of(id) == "rillwood":
						p.inventory[id] = 1
				rd2.place_set_piece("rillwood_door", Vector2i(x0, yf), p.inventory)
				rd2.place_set_piece("rillwood_lamp", Vector2i(x0 + 2, yf), p.inventory)
				rd2.place_set_piece("rillwood_chair", Vector2i(x0 + 1, yf), p.inventory)
				rd2.place_set_piece("rillwood_table", Vector2i(x0 + 3, yf), p.inventory)
				rd2.place_set_piece("rillwood_bed", Vector2i(x0 + 5, yf), p.inventory)
				rd2.place_set_piece("rillwood_banner", Vector2i(x0 + 6, yf - 2), p.inventory)
				p.global_position = World.cell_center(Vector2i(x0 + 2, yf))
				p.velocity = Vector2.ZERO
				p.facing = 1
				wh.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				if main.hud:
					main.hud.hint_t = 30.0
					main.hud.queue_redraw()
			if frame == 40:
				_save()
		"achievements", "achievements_p2", "bestiary", "bestiary_boss", "bestiary_unseen", "ach_toast":   # batch 8 d: the pause-menu pages and the toast
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var cx: CharacterData = p.character
				cx.achievements = {}
				cx.ach_stats = {"kills": 31, "parries": 9, "dodges": 2, "casts": 4, "blocks_mined": 140, "blocks_placed": 40, "crafts": 7, "harvests": 3, "fish": 4}
				cx.bestiary = {}
				for k: String in ["cinderhide", "pitchurn", "keywarden", "glasschoir", "rillskulk", "fenling", "embercantor"]:
					cx.bestiary[k] = {"seen": 1, "kills": 0 if k in ["fenling"] else (3 if k != "embercantor" else 1)}
				cx.bosses_beaten = ["embercantor"]
				p.set_meta("ach_sync", {"parries": int(p.stats.parries), "dodges": int(p.stats.dodges), "casts": int(p.stats.casts), "blocks_mined": int(p.stats.blocks_mined), "blocks_placed": int(p.stats.blocks_placed)})
				Achievements.poll(main)
				main.ach_toast.queue.clear()
				main.ach_toast.text = ""
				if main.hud:
					main.hud.hint_t = 30.0
			if frame == 6:
				if shot == "ach_toast":
					main.ach_toast.hold_s = 0.0
					main.ach_toast.push("Achievement: Hushed the Choir")
				elif shot.begins_with("achievements"):
					main.codex_ui.open_panel("ach")
					if shot == "achievements_p2":
						main.codex_ui._page(1)
				else:
					main.codex_ui.open_panel("best")
					if shot == "bestiary":
						main.codex_ui._pick("glasschoir")
					elif shot == "bestiary_boss":
						main.codex_ui._page(2)
						main.codex_ui._pick("embercantor")
					else:
						main.codex_ui._page(1)
						main.codex_ui._pick("rimegnat")
			if frame == 40:
				if shot == "ach_toast":
					main.ach_toast.t = AchToast.FADE_IN + 0.5
				_save()
		"lodging":   # batch 5: Lodging Board, rooms and who lives where
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				if main.hud:
					main.hud.hint_t = 30.0
				if main.lodging_ui:
					main.lodging_ui.open_board()
			if frame == 40:
				_save()
		"wiring":   # batch 5: Filament Spool, giltstrand, Latch, wired door, lamp and hatch
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var wh: World = main.world
				var rd2: RaidDirector = main.raids
				var foot := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
				var x0 := foot.x + 2
				var yf := foot.y
				for x in range(x0, x0 + 11):
					wh.set_tile(Vector2i(x, yf + 1), WorldGen.PLANK)
					wh.set_tile(Vector2i(x, yf), WorldGen.AIR)
					wh.set_tile(Vector2i(x, yf - 1), WorldGen.AIR)
					wh.set_tile(Vector2i(x, yf - 2), WorldGen.AIR)
				wh.set_tile(Vector2i(x0 + 4, yf - 2), WorldGen.PLANK)
				for x in range(x0, x0 + 8):
					wh.strands[Vector2i(x, yf)] = true
				for id: String in ["latch", "plank_door", "rillwood_lamp", "plank_hatch", "filament_spool", "giltstrand"]:
					p.inventory[id] = int(p.inventory.get(id, 0)) + 1
				rd2.place_kit("latch", Vector2i(x0 + 1, yf), p.inventory)
				rd2.place_kit("plank_door", Vector2i(x0 + 4, yf), p.inventory)
				rd2.place_kit("rillwood_lamp", Vector2i(x0 + 3, yf), p.inventory)
				rd2.place_kit("plank_hatch", Vector2i(x0 + 6, yf), p.inventory)
				p.inventory["filament_spool"] = 1
				p.selected_item = "filament_spool"
				if p.has_method("pack"):
					p.pack()
				p.global_position = World.cell_center(Vector2i(x0 + 2, yf))
				p.velocity = Vector2.ZERO
				p.facing = 1
				wh.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				if main.hud:
					main.hud.hint_t = 30.0
					main.hud.queue_redraw()
			if frame == 40:
				_save()
		"traps":   # batch 5: Quillport, Ember Vent and spike trap on giltstrand (no flash)
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var wh2: World = main.world
				var rd3: RaidDirector = main.raids
				var foot2 := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
				var x1 := foot2.x + 2
				var y2 := foot2.y
				for x in range(x1, x1 + 10):
					wh2.set_tile(Vector2i(x, y2 + 1), WorldGen.PLANK)
					wh2.set_tile(Vector2i(x, y2), WorldGen.AIR)
					wh2.set_tile(Vector2i(x, y2 - 1), WorldGen.AIR)
					wh2.strands[Vector2i(x, y2)] = true
				for id2: String in ["latch", "quillport", "ember_vent", "filament_spool"]:
					p.inventory[id2] = int(p.inventory.get(id2, 0)) + 1
				rd3.place_kit("latch", Vector2i(x1 + 1, y2), p.inventory)
				rd3.place_kit("quillport", Vector2i(x1 + 3, y2), p.inventory)
				rd3.place_kit("ember_vent", Vector2i(x1 + 5, y2), p.inventory)
				var sp := rd3._add_piece("spike_trap", Vector2i(x1 + 7, y2))
				sp.room = true
				rd3.room_pieces.append(sp)
				p.inventory["filament_spool"] = 1
				p.selected_item = "filament_spool"
				if p.has_method("pack"):
					p.pack()
				p.global_position = World.cell_center(Vector2i(x1 + 2, y2))
				p.velocity = Vector2.ZERO
				p.facing = 1
				wh2.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				if main.hud:
					main.hud.hint_t = 30.0
					main.hud.queue_redraw()
			if frame == 40:
				_save()
		"base":   # batch 5: Spanboards, Rise Steps, back walls, Haven Beacon
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var wh: World = main.world
				var rd2: RaidDirector = main.raids
				var foot := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
				var x0 := foot.x + 2
				var yf := foot.y
				for x in range(x0, x0 + 12):
					wh.set_tile(Vector2i(x, yf + 1), WorldGen.PLANK)
					wh.set_tile(Vector2i(x, yf), WorldGen.AIR)
					wh.set_tile(Vector2i(x, yf - 1), WorldGen.AIR)
					wh.set_tile(Vector2i(x, yf - 2), WorldGen.AIR)
					wh.set_tile(Vector2i(x, yf - 3), WorldGen.AIR)
					wh.place_back_wall(Vector2i(x, yf), "wood")
					wh.place_back_wall(Vector2i(x, yf - 1), "wood")
				p.inventory["spanboard"] = 12
				p.inventory["rise_step"] = 8
				p.inventory["haven_beacon"] = 1
				BaseBuild.ensure_map(wh)
				for x in range(x0 + 1, x0 + 5):
					BaseBuild.place_fixture(wh, "spanboard", Vector2i(x, yf - 2), 1)
				for i in 3:
					BaseBuild.place_fixture(wh, "rise_step", Vector2i(x0 + 6 + i, yf - i), 1)
				rd2.place_kit("haven_beacon", Vector2i(x0 + 10, yf), p.inventory)
				p.global_position = World.cell_center(Vector2i(x0 + 2, yf - 2)) + Vector2(0, -8)
				p.velocity = Vector2.ZERO
				p.facing = 1
				wh.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				if main.hud:
					main.hud.hint_t = 30.0
					main.hud.queue_redraw()
			if frame == 40:
				_save()
		"storage":   # batch 5: storage chest board with Quick-stack
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var rd3: RaidDirector = main.raids
				if rd3.chest:
					rd3.chest.items = {"wood": 8, "stone": 4, "cutstone": 2}
					p.inventory["wood"] = int(p.inventory.get("wood", 0)) + 5
					p.inventory["ember_ore"] = int(p.inventory.get("ember_ore", 0)) + 2
					p.global_position = rd3.chest.rect().get_center() + Vector2(0, 4)
					p.velocity = Vector2.ZERO
					if main.chest_ui:
						main.chest_ui.open_chest(rd3.chest)
				if main.hud:
					main.hud.hint_t = 30.0
			if frame == 40:
				_save()
		"chart":   # batch 4: Waychart minimap on the HUD, discovered neighbourhood, one waymark
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var w: World = main.world
				w.chart_last = Vector2i(-999999, -999999)
				Chart.reveal_at(w, p.global_position)
				var pc := World.to_cell(p.global_position)
				var pin := pc + Vector2i(6, -2)
				if not Chart.seen(w, pin):
					pin = pc
				if not w.waymarks.has(pin):
					Chart.toggle_mark(w, pin)
				main.camera.snap_to_target()
				if main.hud:
					main.hud.hint_t = 30.0
					main.hud.queue_redraw()
			if frame == 40:
				_save()
		"chart_full":   # batch 4: full Waychart, discovered only, a couple of waymarks
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var w2: World = main.world
				var origin := p.global_position
				for dx in range(-60, 61, 12):
					w2.chart_last = Vector2i(-999999, -999999)
					Chart.reveal_at(w2, origin + Vector2(dx * World.TILE, 0))
				var pc2 := World.to_cell(origin)
				for off: Vector2i in [Vector2i(8, -1), Vector2i(-10, 2)]:
					var pin2 := pc2 + off
					if Chart.seen(w2, pin2) and not w2.waymarks.has(pin2):
						Chart.toggle_mark(w2, pin2)
				if main.hud:
					main.hud.hint_t = 30.0
				main.chart_ui.open_chart()
			if frame == 40:
				_save()
		"combat":
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var e: Enemy = main.spawn_enemy_at(main.world.gen.spawn_cell.x + 2)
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
				var e: Enemy = main.spawn_enemy_at(main.world.gen.spawn_cell.x + 2)
				e.force_attack = "tail_sweep"
				var e2: Enemy = main.spawn_enemy_at(main.world.gen.spawn_cell.x - 2)
				e2.force_attack = "maul"
			if frame == 64:
				_save()
		"roster":   # the three data-driven newcomers, each mid-tell
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
			if frame == 20:
				var sx: int = main.world.gen.spawn_cell.x
				var a: Enemy = main.spawn_enemy_at(sx + 3, "pitchurn")
				var b: Enemy = main.spawn_enemy_at(sx - 2, "keywarden")
				var c: Enemy = main.spawn_enemy_at(sx + 5, "glasschoir")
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
		"boss", "boss_p2", "boss_p3":   # sealed nave, fixed camera, boss mid-tell
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				var ar: NaveArena = main.arena
				p.global_position = Vector2(ar.center_px().x - 70.0, ar.floor_y * World.TILE - 14.0)
				main.world.update_streaming(p.global_position, true)
				p.facing = 1
			if frame == 20:
				var bs: Boss = main.arena.boss
				bs.gap_t = 99.0
				if shot == "boss_p2":
					bs.hp = bs.max_hp * 0.55
					bs._begin_transition(2)
				elif shot == "boss_p3":
					bs.hp = bs.max_hp * 0.25
					bs.phase = 2
					bs._begin_transition(3)
			if frame == 150:
				main.camera.global_position = main.arena.framing_point()
				var bs2: Boss = main.arena.boss
				bs2.facing = -1
				bs2.force_no_delay = true
				match shot:
					"boss": bs2.start_attack("p1_cinder_aisle")
					"boss_p2": bs2.start_attack("p2_pane_shatter")
					"boss_p3": bs2.start_attack("p3_furnace_exhale")
			if frame == 180:
				_save()
		"hit_tint":
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
			if frame == 20:
				var kw: Enemy = main.spawn_enemy_at(main.world.gen.spawn_cell.x + 2, "keywarden")
				kw.set_meta("shot", true)
			if frame == 60:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.take_hit(1.0, Vector2.ZERO, {})
			if frame == 63:
				_save()
		"trader":
			if frame == 5:
				var tn: Node2D = get_tree().get_first_node_in_group("traders")
				p.global_position = tn.global_position + Vector2(-30, -14)
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
			if frame == 40:
				get_tree().get_first_node_in_group("traders").interact()
			if frame == 60:
				_save()
		"raid", "raid_active":   # starter house + placeholder defences, T-10 banner / active wave
			var rd: RaidDirector = main.raids
			var dx: int = rd.door.cell.x
			var fl := int(rd.house.floor)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				for x in range(dx + 1, dx + 17):   # flat east yard out to the raid spawn (lot + 6-10)
					main.world.set_tile(Vector2i(x, fl), WorldGen.STONE)
					for dy in range(1, 8):
						main.world.set_tile(Vector2i(x, fl - dy), WorldGen.AIR)
				p.global_position = World.cell_center(Vector2i(int(rd.house.center_x), fl - 2))
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
			if frame == 10:
				rd.place_defence("barricade", Vector2i(dx + 2, fl - 1), {}, false)
				rd.place_defence("spike_trap", Vector2i(dx + 3, fl - 1), {}, false)
				rd.place_defence("ward_totem", Vector2i(dx + 4, fl - 1), {}, false)
				main.clock.clock_s = 700.0   # dusk: Standard raids hold through full day (clock arm)
				main.clock.set_physics_process(false)
				rd.force_side = "east"
				rd.house_age_s = 9999.0
				rd.grace_t = 0.0
				rd.next_raid_in_s = 10.4
			if frame == 60:
				var k := 0
				for e: Enemy in rd.raiders:
					e.global_position = Vector2((dx + 6 + k * 1.2) * World.TILE, fl * World.TILE - e.SIZE.y * 0.5 - 1)
					k += 1
			if frame == 70 and shot == "raid_active":
				rd.next_raid_in_s = 0.02
			if (frame == 100 and shot == "raid") or (frame == 200 and shot == "raid_active"):
				_save()
		"dusk", "night":   # day/night clock: surface modulate + sky bands + static sun/moon discs
			if frame == 2:
				main.clock.clock_s = 700.0 if shot == "dusk" else 860.0
				main.clock.set_physics_process(false)
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
			if frame == 90:
				_save()
		"armor":   # batch 6: armor sets at the bench, the full-set bonus in the row and tooltip text
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				p.inventory.merge({"cutstone": 40, "wood": 20, "ashfin": 12}, true)
				for pid: String in ["ashiron_helm", "ashiron_body"]:
					p.inventory[pid] = 1
					Gear.equip(p, pid)
				p.gear_changed()
				var rd2: RaidDirector = main.raids
				p.global_position = World.cell_center(Vector2i(Vector2i(rd2.house.bench).x + 1, int(rd2.house.floor) - 2))
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
			if frame == 30:
				main.bench_ui.open_bench()
			if frame == 36:
				main.bench_ui.select_tab("gear")
			if frame == 42:
				main.bench_ui.select("ashiron_legs")
				var rs: Array = main.bench_ui.rows()
				var idx := 0
				for i in rs.size():
					if String(rs[i].id) == "ashiron_helm":
						idx = i
				set_meta("armor_idx", idx)
			if frame == 50:
				var sc: ScrollContainer = main.bench_ui.get("_scroll")
				if sc:
					sc.scroll_vertical = int(get_meta("armor_idx", 0)) * 44
			if frame == 60:
				_save()
		"quests", "quest_rewards":   # batch 6: the Quest Board; quest furniture + a cosmetic on the pet
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				var w2: World = main.world
				for g: String in ["salvewright", "versebroker", "wortstill"]:
					if not w2.trader_homes.has(g):
						w2.trader_homes[g] = [0, 0]
				Quests.note_kill(w2, "cinderhide")
				Quests.note_kill(w2, "cinderhide")
				Quests.note_kill(w2, "cinderhide")
				p.inventory.merge({"ashfin": 2, "rimefin": 2}, true)
				var rd3: RaidDirector = main.raids
				var bx := int(Vector2i(rd3.house.bench).x)
				var fy := int(rd3.house.floor) - 1
				p.global_position = World.cell_center(Vector2i(bx + 1, fy - 1))
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				if shot == "quest_rewards":
					var xs := [bx + 2, bx + 3, bx + 4, bx + 5, bx + 6]
					for i in BaseBuild.TROPHIES.size():
						var t: String = BaseBuild.TROPHIES[i]
						p.inventory[t] = 1
						rd3.place_kit(t, Vector2i(int(xs[i]), fy), p.inventory)
					p.inventory["mossel"] = 1
					p.inventory["mossel_ribbon"] = 1
					p.character.pet_cosmetic = "mossel_ribbon"
					Companions._set_pet(p, "mossel")
			if frame == 30 and shot == "quests":
				main.quest_ui.open_board()
			if frame == 60:
				_save()
		"rain", "snow", "storm", "rillskulk_rain", "rimegnat_snow", "galescour_storm":   # batch 6 sky weather: slow sparse fall, storm has no lightning; batch 8 weather foes each in their weather
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				Settings.weather_enabled = true
				Settings.weather_visuals = true
				Settings.reduce_motion = false
				var wh: World = main.world
				main.weather.world = wh
				if shot == "snow" or shot == "rimegnat_snow":
					var fx := wh.gen.spawn_cell.x
					for x in range(8, wh.gen.width - 8):
						if wh.gen.biome_at(x) == WorldGen.Biome.FROST:
							fx = x
							break
					var sy := wh.surface_y(fx)
					p.global_position = Vector2((fx + 0.5) * World.TILE, sy * World.TILE - 8)
					p.velocity = Vector2.ZERO
					wh.update_streaming(p.global_position, true)
					main.camera.snap_to_target()
				main.weather.setup(p.character.difficulty if p.character else "standard", 7)
				main.weather.world = wh
				main.weather.set_sky("storm" if shot == "storm" or shot == "galescour_storm" else "rain", true)
				if shot in ["rillskulk_rain", "rimegnat_snow", "galescour_storm"]:
					var wk: String = {"rillskulk_rain": "rillskulk", "rimegnat_snow": "rimegnat", "galescour_storm": "galescour"}[shot]
					var wc0 := World.to_cell(p.global_position)
					var we: Enemy = main.spawn_enemy_at(wc0.x + 3, wk)
					we.set_meta("shot", true)
					we.facing = -1
				if main.has_method("settle_light"):
					main.settle_light()
				if main.hud:
					main.hud.hint_t = 30.0
					main.hud.queue_redraw()
			if frame == 90:
				_save()
		"weather_overcast", "weather_haze":   # Relentless only: calm sheets / veil + <=8 motes
			if frame == 2:
				main.weather.setup("relentless", 7)
				main.weather.set_state("overcast" if shot == "weather_overcast" else "ash_haze", true)
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
			if frame == 120:
				_save()
		"shop", "bench":
			var rd2: RaidDirector = main.raids
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				p.inventory.merge({"ash_coin": 46, "wood": 30, "stone": 12, "ember_ore": 3, "cutstone": 8, "dirt": 6, "rime_shard": 3}, true)
				if "--touch" in OS.get_cmdline_user_args():
					Settings.show_touch_controls = true
					main.touch.visible = true
				if shot == "shop":
					var tn: Node2D = get_tree().get_first_node_in_group("traders")
					p.global_position = tn.global_position + Vector2(-30, -14)
				else:
					p.global_position = World.cell_center(Vector2i(Vector2i(rd2.house.bench).x + 1, int(rd2.house.floor) - 2))
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
			if frame == 40:
				if shot == "shop":
					get_tree().get_first_node_in_group("traders").interact()
				else:
					main.bench_ui.open_bench()
			if frame == 45 and shot == "shop" and "--sell" in OS.get_cmdline_user_args():
				main.shop.select_tab("sell")
			if frame == 50:
				var panel: ListPanel = main.shop if shot == "shop" else main.bench_ui
				var rs: Array = panel.rows()
				if "--sell" in OS.get_cmdline_user_args():
					panel.select("stone")
					for i in 4:
						panel.call("_step", 1)
				elif rs.size() > 1:
					panel.select(String(rs[1].id))
			if frame == 70:
				_save()
		"chest":   # Gulth: the nearest surface-ruin / cave chest (--open: just opened, its coins popping out)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				var best: WorldChest = null
				var bd := 1e9
				for n: Node in get_tree().get_nodes_in_group("world_chests"):
					var wc := n as WorldChest
					var dd: float = absf(wc.position.x - p.global_position.x) + (0.0 if String(wc.data.kind) == "ruin" else 4000.0)
					if dd < bd:
						bd = dd
						best = wc
				set_meta("chest", best)
				print("[shot] chest %s at %s: %s" % [best.data.kind, best.cell, best.data.loot])
				if "--touch" in OS.get_cmdline_user_args():
					Settings.show_touch_controls = true
					main.touch.visible = true
				p.global_position = World.cell_center(best.cell + Vector2i(-2, 0)) + Vector2(0, 14)
				p.facing = 1
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
			if frame == 40 and "--open" in OS.get_cmdline_user_args():
				main.open_world_chest(get_meta("chest"))
			if frame == 20 and "--coins" in OS.get_cmdline_user_args():   # a coin drop resting on the ruin floor, out of magnet reach
				p.global_position = World.cell_center(get_meta("chest").cell + Vector2i(-6, 0)) + Vector2(0, 14)
				main.camera.snap_to_target()
				var at: Vector2 = World.cell_center(get_meta("chest").cell + Vector2i(-1, 0))
				for i in 5:
					main.world.spawn_drop(Gulth.ID, at + Vector2(i * 5 - 10, 0))
			if frame == (52 if "--open" in OS.get_cmdline_user_args() else 70):
				_save()
		"breach":   # east night raid: the 2-tile (64 px) door is broken and a Keywarden walks in (32 px grid)
			var rd3: RaidDirector = main.raids
			var dx3: int = rd3.door.cell.x
			var fl3 := int(rd3.house.floor)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				for x in range(dx3 + 1, dx3 + 26):   # flat east yard out past the raid spawn (lot + 12-16)
					main.world.set_tile(Vector2i(x, fl3), WorldGen.STONE)
					for dy in range(1, 8):
						main.world.set_tile(Vector2i(x, fl3 - dy), WorldGen.AIR)
				p.global_position = World.cell_center(Vector2i(int(rd3.house.x0) + 2, fl3 - 2))
				p.facing = 1
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 760.0
				main.clock.set_physics_process(false)
				rd3.force_side = "east"
				rd3.house_age_s = 9999.0
				rd3.grace_t = 0.0
				rd3.next_raid_in_s = 10.05
			if frame == 20:
				rd3.next_raid_in_s = 0.02
			if frame == 30 and rd3.state == "active":
				var kw3: Enemy = main.spawn_enemy_at(dx3 + 2, "keywarden")   # a Keywarden leads through the 64 px door
				kw3.raider = true
				kw3.raid = rd3
				kw3.add_to_group("raiders")
				kw3.modulate = Color(0.9, 0.88, 0.86)
				rd3.raiders.push_front(kw3)
				var k := 0
				for e: Enemy in rd3.raiders:
					e.global_position = Vector2((dx3 + 1.5 + k * 1.2) * World.TILE, fl3 * World.TILE - e.SIZE.y * 0.5 - 1)
					k += 1
				rd3.door.take_damage(rd3.door.max_hp * 9.0)   # the door has given way (it keeps its own HP)
			if frame == 98:   # the Keywarden is mid-doorway, walking in
				_save()
		"breach_west":   # Chaz option B: a west raid at night; the west column is broken and raiders walk in
			var rw: RaidDirector = main.raids
			var x0w := int(rw.house.x0)
			var flw := int(rw.house.floor)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				for x in range(x0w - 26, x0w):   # flat west yard out to the raid spawn (lot - 12-16)
					main.world.set_tile(Vector2i(x, flw), WorldGen.STONE)
					for dy in range(1, 8):
						main.world.set_tile(Vector2i(x, flw - dy), WorldGen.AIR)
				p.global_position = World.cell_center(Vector2i(x0w + 2, flw - 2))
				p.facing = -1
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 860.0
				main.clock.set_physics_process(false)
				rw.force_side = "west"
				rw.house_age_s = 9999.0
				rw.grace_t = 0.0
				rw.next_raid_in_s = 10.05
			if frame == 20:
				rw.next_raid_in_s = 0.02
			if frame == 30:
				var kw: Enemy = main.spawn_enemy_at(x0w - 2, "keywarden")   # a Keywarden leads: 36 px through the 64 px hole
				kw.raider = true
				kw.raid = rw
				kw.add_to_group("raiders")
				kw.modulate = Color(0.9, 0.88, 0.86)
				rw.raiders.push_front(kw)
				var k := 0
				for e: Enemy in rw.raiders:
					e.global_position = Vector2((x0w - 1.5 - k * 1.2) * World.TILE, flw * World.TILE - e.SIZE.y * 0.5 - 1)
					k += 1
			if frame == 75 and rw.breach:
				rw.breach.take_damage(rw.breach.max_hp * 2.0)   # the column gives way
			if frame == 112:
				_save()
		"raid_arrow":   # HUD: steady incoming-side arrow beside the raid timer from T-30
			var ra: RaidDirector = main.raids
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				p.global_position = World.cell_center(Vector2i(int(ra.house.center_x), int(ra.house.floor) - 2))
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 700.0
				main.clock.set_physics_process(false)
				ra.force_side = "west"
				ra.house_age_s = 9999.0
				ra.grace_t = 0.0
				ra.state = "omen"
				ra.next_raid_in_s = 25.5
			if frame == 40:
				_save()
		"downbeat":   # Embercantor reward card: arcane tempo slam
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				main.spawn_enemy_at(main.world.gen.spawn_cell.x + 1)
				p.deck.charge = 5.0
				p.deck.hand[0] = "downbeat"
			if frame == 40:
				p.facing = 1
				p.try_cast(0)
			if frame == 50:
				_save()
		"comfort", "spellbook":   # pause menu Comfort page / the Spellbook (cards tab)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
			if frame == 30:
				if shot == "comfort":
					main.pause_menu.open_menu("comfort")
				else:
					p.character.collection.merge({"cinder_snap": 4, "gale_lift": 3, "glass_bind": 1}, true)
					main.spellbook.open_book()
					main.spellbook.select_tab("cards")
					var rs2: Array = main.spellbook.rows()
					if rs2.size() > 0:
						main.spellbook.select(String(rs2[0].id))
			if frame == 50:
				_save()
		"trader_room":   # a player-built plank room east of spawn; the Ashpack Peddler has moved in
			var g2: WorldGen = main.world.gen
			var rx: int = g2.spawn_cell.x + 5
			var sy: int = main.world.surface_y(rx)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				for x in range(rx - 4, rx + 9):
					main.world.set_tile(Vector2i(x, sy), WorldGen.DIRT if main.world.get_tile(Vector2i(x, sy)) == WorldGen.AIR else main.world.get_tile(Vector2i(x, sy)))
					for dy in range(1, 9):
						main.world.set_tile(Vector2i(x, sy - dy), WorldGen.AIR)
				for x in range(rx - 1, rx + 6):
					for y in range(sy - 4, sy):
						if x == rx - 1 or x == rx + 5 or y == sy - 4:
							main.world.set_tile(Vector2i(x, y), WorldGen.PLANK)
							main.world.built[Vector2i(x, y)] = true
				main.world.set_tile(Vector2i(rx + 5, sy - 1), WorldGen.AIR)   # a doorway, then Chaz's door + light
				main.world.set_tile(Vector2i(rx + 5, sy - 2), WorldGen.AIR)
				var dw: String = main.raids.place_room_piece("plank_door", Vector2i(rx + 5, sy - 1))
				var lw: String = main.raids.place_room_piece("wall_lantern", Vector2i(rx + 4, sy - 3))
				for x in range(rx, rx + 5):   # full back-wall coverage (Chaz): wood boards
					for y in range(sy - 3, sy):
						main.world.place_back_wall(Vector2i(x, y), "wood")
				print("[shot] room: door '%s' light '%s' / " % [dw, lw], Housing.query(main.world, Vector2i(rx + 2, sy - 1)), " / ", main.housing_dawn())
				p.global_position = World.cell_center(Vector2i(rx + 3, sy - 1)) + Vector2(0, 14)
				p.facing = -1
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
			if frame == 30:
				print("[shot] inspect: ", main.inspect_room())
			if frame == 60:
				_save()
		"thin":   # Squid's gapfix: forest (dirt) + cave (stone) 1-wide columns, rows and singles, free and on the ground
			var gt: WorldGen = main.world.gen
			var tx: int = gt.spawn_cell.x + 6
			var ty: int = main.world.surface_y(tx)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				var w: World = main.world
				for x in range(tx - 2, tx + 22):
					w.set_tile(Vector2i(x, ty), WorldGen.CUTSTONE)
					for dy in range(1, 10):
						w.set_tile(Vector2i(x, ty - dy), WorldGen.AIR)
				for k in 2:   # k 0: forest (dirt), k 1: cave (stone)
					var id := WorldGen.DIRT if k == 0 else WorldGen.STONE
					var bx := tx + 1 + k * 10
					for dy in range(4, 8):
						w.set_tile(Vector2i(bx, ty - dy), id)            # a free column, 4 tall
					for dy in range(1, 4):
						w.set_tile(Vector2i(bx + 2, ty - dy), id)        # a column on the ground, 3 tall
					for dx in range(4, 8):
						w.set_tile(Vector2i(bx + dx, ty - 6), id)        # a free row, 4 wide
					w.set_tile(Vector2i(bx + 5, ty - 2), id)             # a single
				p.global_position = World.cell_center(Vector2i(tx + 10, ty - 1)) + Vector2(0, 14)
				p.facing = 1
				w.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
			if frame == 40:
				_save()
		"torch_room":   # Squid's lights mock: stone + wood back walls, wall torch, candle, ground torch, chest, door; night
			var g3: WorldGen = main.world.gen
			var rx: int = g3.spawn_cell.x + 6
			var sy: int = main.world.surface_y(rx)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				var w: World = main.world
				for x in range(rx - 3, rx + 15):
					w.set_tile(Vector2i(x, sy), WorldGen.CUTSTONE)
					for dy in range(1, 10):
						w.set_tile(Vector2i(x, sy - dy), WorldGen.AIR)
				for x in range(rx - 1, rx + 13):   # 12 x 5 interior, cut stone walls
					for y in range(sy - 6, sy):
						if x == rx - 1 or x == rx + 12 or y == sy - 6:
							w.set_tile(Vector2i(x, y), WorldGen.CUTSTONE)
							w.built[Vector2i(x, y)] = true
				w.set_tile(Vector2i(rx + 12, sy - 1), WorldGen.AIR)
				w.set_tile(Vector2i(rx + 12, sy - 2), WorldGen.AIR)
				for x in range(rx, rx + 12):
					for y in range(sy - 5, sy):
						w.place_back_wall(Vector2i(x, y), "stone" if x < rx + 5 else "wood")
				var rd: RaidDirector = main.raids
				var msgs := [rd.place_room_piece("stone_door", Vector2i(rx + 12, sy - 1)),
					rd.place_light("torch", Vector2i(rx + 2, sy - 3)),        # on the stone back wall
					rd.place_light("candle", Vector2i(rx + 4, sy - 1)),       # on the floor
					rd.place_light("torch", Vector2i(rx + 8, sy - 1)),        # a tall ground torch
					rd.place_room_piece("chest", Vector2i(rx + 10, sy - 1))]
				print("[shot] torch room: ", msgs, " / ", Housing.query(w, Vector2i(rx + 6, sy - 1)))
				p.global_position = World.cell_center(Vector2i(rx + 6, sy - 1)) + Vector2(0, 14)
				p.facing = 1
				w.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 860.0
				main.clock.set_physics_process(false)
			if frame == 8:
				main.light_tint.color = main.light_want()
			if frame == 30:
				print("[shot] inspect: ", main.inspect_room())
			if frame == 70:
				_save()
		"forest":   # Squid's 32 px batch: trunks (base / mid / crown / snag), leaves, ash soil under the grass, ice
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var g: WorldGen = main.world.gen
				var sx: int = g.spawn_cell.x
				var best := -1
				var best_n := 0
				var hs: Dictionary = g.find_structure("house")
				for cx in range(maxi(sx - 160, 20), mini(sx + 160, g.width - 20)):   # the densest ashwood stretch nearby
					if not hs.is_empty() and absi(cx - int(hs.x0)) < 16:
						continue
					var n := 0
					for x in range(cx - 9, cx + 10):
						for y in range(g.surface[x] - 6, g.surface[x]):
							if g.get_t(x, y) == WorldGen.TRUNK:
								n += 1
								break
					if n > best_n:
						best_n = n
						best = cx
				if best < 0:
					best = sx
				var fy: int = g.surface[best]
				for x in range(best + 3, best + 7):   # a little frozen pond on the surface
					if g.get_t(x, g.surface[x] - 1) == WorldGen.AIR:
						main.world.set_tile(Vector2i(x, g.surface[x]), WorldGen.ICE)
				p.global_position = World.cell_center(Vector2i(best, fy - 2))
				p.facing = 1
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
			if frame == 70:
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
		"frost_cave", "frost_surface":   # Squid's frost decor: a frozen cave pool (joins, sheet end, icicles) / snow tops
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var g2: WorldGen = main.world.gen
				var target := Vector2i(-1, -1)
				if shot == "frost_cave":
					var best_score := -1
					for c: Vector2i in g2.pool:   # the pool with the most decor around it (sheet end + icicles)
						if String(g2.pool[c]) != "top" and not String(g2.pool[c]).begins_with("sheet"):
							continue
						var score := 0
						for dx in range(-6, 7):
							for dy in range(-5, 2):
								var cc := c + Vector2i(dx, dy)
								score += (2 if g2.frost_props.has(cc) else 0) + (3 if String(g2.pool.get(cc, "")).begins_with("sheet") else 0) + (1 if g2.pool.has(cc) else 0) + (2 if String(g2.pool.get(cc, "")) == "body" else 0)
						if score > best_score:
							best_score = score
							target = c
					if target.x >= 0:
						p.global_position = World.cell_center(Vector2i(target.x, target.y - 1)) + Vector2(0, -6)
						for dx in [-3, -4, -5, 3, 4, 5, -2, 2]:   # a player's torch on the cave floor by the pool (steady light)
							var tc := Vector2i(target.x + dx, target.y - 1)
							if not g2.pool.has(tc) and main.raids.place_light("torch", tc) == "":
								print("[shot] torch at ", tc)
								break
				else:
					var bestx := -1
					var bn := 0
					for x in range(10, g2.width - 10):
						var n := 0
						for dx in range(-9, 10):
							if main.world.snow_top(Vector2i(x + dx, g2.surface[x + dx])):
								n += 1
						if n > bn:
							bn = n
							bestx = x
					if bestx >= 0:
						p.global_position = World.cell_center(Vector2i(bestx, g2.surface[bestx] - 2))
				p.spawn_point = p.global_position
				p.facing = 1
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
				main.cave_open = main.sky_openness(World.to_cell(p.global_position))
				main.light_tint.color = main.light_want()   # the game's own cave light (frost floor + opening lift), no lerp-in
				print("[shot] frost target ", target, " player ", World.to_cell(p.global_position), " tint ", main.light_tint.color)
			if frame == 70:
				_save()
		"cutstone":   # Cutstone surface by day (ash soil, cut blocks, the biome's parallax / grade)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				var g4: WorldGen = main.world.gen
				var bx := -1
				var bs := 0
				var nv4: Dictionary = g4.find_structure("nave")
				var full4: Array = []
				for x in range(12, g4.width - 12):
					if not nv4.is_empty() and x > int(nv4.x0) - 14 and x < int(nv4.x1) + 14:
						continue
					var n4 := 0
					for dx in range(-10, 11):
						if g4.biome_at(x + dx) == WorldGen.Biome.CUTSTONE:
							n4 += 1
					if n4 > bs:
						bs = n4
						full4.clear()
					if n4 == bs:
						full4.append(x)
				if not full4.is_empty():
					bx = full4[full4.size() / 2]   # the middle of the widest Cutstone stretch, away from the world edge
				if bx < 0:
					bx = g4.spawn_cell.x
				p.global_position = World.cell_center(Vector2i(bx, g4.surface[bx] - 2))
				p.spawn_point = p.global_position
				p.facing = 1
				main.world.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
				print("[shot] cutstone at ", bx, " biome cols ", bs)
			if frame == 70:
				_save()
		"palefen", "mist", "veilwick":   # batch 7: Pale Fen surface, mist, and The Veilwick in the Stillvault
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					if e is Boss or e is Rimelock or e is Veilwick:
						continue
					e.queue_free()
				var wv: World = main.world
				var hall: Dictionary = wv.gen.find_structure("stillvault")
				var fx := int(wv.gen.spawn_cell.x)
				for x in wv.gen.width:
					if wv.gen.biome[x] == WorldGen.Biome.PALEFEN and not wv.gen.ice_clear(x):
						fx = x
						break
				if shot == "veilwick" and not hall.is_empty():
					fx = int(hall.center_x)
					p.global_position = World.cell_center(Vector2i(fx, int(hall.floor_y) - 2))
					if main.vault:
						main.camera.lock_to(main.vault.framing_point())
				else:
					p.global_position = World.cell_center(Vector2i(fx, wv.surface_y(fx) - 2))
					main.camera.snap_to_target()
				wv.update_streaming(p.global_position, true)
				if shot == "mist":
					Settings.weather_enabled = true
					Settings.weather_visuals = true
					Settings.reduce_motion = false
					if main.weather:
						main.weather.world = wv; main.weather.set_sky("rain", true)
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
			if frame == 8:
				main.light_tint.color = main.light_want()
			if frame == 70:
				_save()
		"fen_foes", "fenling", "reedskulk", "brumemite":   # batch 7: Squid's Pale Fen foes on fen grass
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if e is Boss or e is Rimelock or e is Veilwick:
						continue
					e.queue_free()
				var wv2: World = main.world
				var fx2 := int(wv2.gen.spawn_cell.x)
				for x in wv2.gen.width:
					if wv2.gen.biome[x] == WorldGen.Biome.PALEFEN and not wv2.gen.ice_clear(x) and wv2.gen.get_t(x, wv2.surface_y(x)) == WorldGen.FEN_GRASS:
						fx2 = x
						break
				var fy2 := wv2.surface_y(fx2)
				p.global_position = World.cell_center(Vector2i(fx2, fy2 - 1)) + Vector2(0, 10)
				p.facing = 1
				var kinds: Array = [["fenling", -64.0], ["reedskulk", 48.0], ["brumemite", 120.0]]
				if shot != "fen_foes":
					kinds = [[shot, 48.0]]
				for k in kinds:
					var e2: Enemy = main.spawn_enemy_at(fx2, String(k[0]))
					var sz2: Array = GameData.enemies.get(k[0], {}).get("size", [22, 16])
					e2.global_position = Vector2(p.global_position.x + float(k[1]), float(fy2 * World.TILE) - float(sz2[1]) * 0.5 - 1.0)
					e2.set_meta("shot", true)
					e2.set_physics_process(false)
					e2.facing = -1 if float(k[1]) > 0.0 else 1
				wv2.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
			if frame == 8:
				main.light_tint.color = main.light_want()
			if frame == 70:
				_save()
		"icons_refine":   # batch 8: the PACK grid filled with refined pass-1 and pass-2 icons
			var gi: WorldGen = main.world.gen
			var ix: int = gi.spawn_cell.x + 6
			var iy: int = main.world.surface_y(ix)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				var wi: World = main.world
				for x in range(ix - 8, ix + 10):
					wi.set_tile(Vector2i(x, iy), WorldGen.CUTSTONE if wi.get_tile(Vector2i(x, iy)) == WorldGen.AIR else wi.get_tile(Vector2i(x, iy)))
					for dy in range(1, 10):
						wi.set_tile(Vector2i(x, iy - dy), WorldGen.AIR)
				var ids := [
					"dirt", "stone", "wood", "cutstone", "ember_ore", "palegleam", "rime_shard", "ember_bar",
					"rillhoe", "rillcan", "rillrod", "splinter_pick", "ashiron_pick", "emberkiln", "tinker_anvil", "ashhearth",
					"ashiron_helm", "ashiron_body", "emberlock_helm", "cantor_body", "stillplate_legs", "rillwader_helm", "ashfin", "mistgill",
					"reedpace", "emberloaf", "embergrain_seed", "veilshoot", "ashsprig", "ember_page", "palewick_charm", "veilfrond_pin",
					"glasswing_cloak", "cinderstep_boots", "barricade", "ward_totem", "haven_beacon", "latchwright", "raidbell", "fenpearl_loop",
				]
				p.inventory = {}
				p.slots = Pack.blank()
				p.cursor = {}
				p.trash = {}
				for i in ids.size():
					var id: String = ids[i]
					p.inventory[id] = 1
					if i < p.slots.size():
						p.slots[i] = {"id": id, "n": 1}
				p.selected_item = "rillhoe"
				p.hot_sel = 0
				p.global_position = World.cell_center(Vector2i(ix, iy - 1)) + Vector2(0, 14)
				p.facing = 1
				wi.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
			if frame == 8:
				main.light_tint.color = main.light_want()
			if frame == 28:
				main.open_inventory("pack")
			if frame == 50:
				_save()
		"armor_worn", "hero_refine":   # batch 7 armor paper-dolls; batch 8 hero_refine is the same lineup on the refined base
			var ga: WorldGen = main.world.gen
			var ax: int = ga.spawn_cell.x + 30
			var ay: int = main.world.surface_y(ax)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				for t in get_tree().get_nodes_in_group("traders"):
					t.queue_free()
				var wa: World = main.world
				for x in range(ax - 6, ax + 14):
					wa.set_tile(Vector2i(x, ay), WorldGen.CUTSTONE)
					for dy in range(1, 9):
						wa.set_tile(Vector2i(x, ay - dy), WorldGen.AIR)
						wa.remove_back_wall(Vector2i(x, ay - dy))
				p.global_position = World.cell_center(Vector2i(ax, ay - 1)) + Vector2(0, 14)
				p.facing = 1
				var sets := ["ashiron", "emberlock", "cantor", "stillplate", "rillwader"]
				for i in sets.size():
					var ch: CharacterData = p.character if i == 0 else p.character.duplicate(true)
					ch.gear = Gear.empty()
					for part: String in ["helm", "body", "legs"]:
						var pid := "%s_%s" % [sets[i], part]
						ch.gear[String(Gear.def(pid).slot)] = pid
					if i == 0:
						p.gear_changed()
						continue
					var dl := PaperDoll.new()
					main.add_child(dl)
					dl.apply(ch.appearance)
					dl.set_gear(Gear.overlays(ch))
					dl.global_position = p.global_position + Vector2(48.0 * i, 0)
					dl.z_index = p.z_index
					dl.play("idle", 1.0, true)
				wa.update_streaming(p.global_position + Vector2(96, 0), true)
				main.camera.snap_to_target()
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
			if frame == 8:
				main.light_tint.color = main.light_want()
			if frame == 70:
				_save()
		"accessories":   # batch 7 feature 2: accessory slots on the PACK Acc page, Palewick and Rimecoil worn
			var gacc: WorldGen = main.world.gen
			var acx: int = gacc.spawn_cell.x + 6
			var acy: int = main.world.surface_y(acx)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				var wac: World = main.world
				for x in range(acx - 8, acx + 10):
					wac.set_tile(Vector2i(x, acy), WorldGen.CUTSTONE if wac.get_tile(Vector2i(x, acy)) == WorldGen.AIR else wac.get_tile(Vector2i(x, acy)))
					for dy in range(1, 10):
						wac.set_tile(Vector2i(x, acy - dy), WorldGen.AIR)
				p.character.gear = Gear.empty()
				p.character.gear_mods = {}
				p.character.bosses_beaten = ["embercantor"]
				p.inventory = {"palewick_charm": 1, "rimecoil_charm": 1, "veilfrond_pin": 1, "cutstone_signet": 1, "reedwhistle_charm": 1, "ashcoil_ring": 1, "lodegrub_signet": 1, "dirt": 40, "ash_coin": 80}
				p.slots.clear()
				p.cursor = {}
				Gear.equip(p, "palewick_charm")
				Gear.equip(p, "rimecoil_charm")
				p.pack()
				p.global_position = World.cell_center(Vector2i(acx, acy - 1)) + Vector2(0, 14)
				p.facing = 1
				wac.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
			if frame == 8:
				main.light_tint.color = main.light_want()
			if frame == 30:
				main.open_inventory()
			if frame == 34:
				main.inventory_ui.toggle_col()
			if frame == 50:
				_save()
		"reforge":   # batch 7 feature 2: Latchwright Reforge tab, steady before/after affix panel
			var grf: WorldGen = main.world.gen
			var rx: int = grf.spawn_cell.x + 6
			var ry: int = main.world.surface_y(rx)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				var wr: World = main.world
				for x in range(rx - 8, rx + 10):
					wr.set_tile(Vector2i(x, ry), WorldGen.CUTSTONE if wr.get_tile(Vector2i(x, ry)) == WorldGen.AIR else wr.get_tile(Vector2i(x, ry)))
					for dy in range(1, 10):
						wr.set_tile(Vector2i(x, ry - dy), WorldGen.AIR)
				p.character.gear = Gear.empty()
				p.character.gear_mods = {}
				p.inventory = {"cutstone_signet": 1, "ash_coin": 80, "ember_resin": 2}
				p.slots.clear()
				p.cursor = {}
				Gear.equip(p, "cutstone_signet")
				p.global_position = World.cell_center(Vector2i(rx, ry - 1)) + Vector2(0, 14)
				p.facing = 1
				var tn := TraderNPC.new()
				tn.kind = "latchwright"
				tn.camp_key = "latchwright"
				tn.is_town = true
				tn.position = p.global_position + Vector2(36, 0)
				main.add_child(tn)
				wr.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
			if frame == 8:
				main.light_tint.color = main.light_want()
			if frame == 30:
				var latch: TraderNPC = null
				for t in get_tree().get_nodes_in_group("traders"):
					if t is TraderNPC and String((t as TraderNPC).camp_key) == "latchwright":
						latch = t
						break
				if latch:
					main.shop.open_for(latch)
			if frame == 34:
				main.shop.select_tab("reforge")
			if frame == 36:
				main.shop.select("wear:accessory_1")
				var rng := RandomNumberGenerator.new()
				rng.seed = 4242
				main.shop.preview_with(rng)
			if frame == 50:
				_save()
		"farm":   # batch 7 feature 3: tilled plots at several growth stages, Rillhoe in hand
			var gf: WorldGen = main.world.gen
			var fx: int = gf.spawn_cell.x + 8
			var fy: int = main.world.surface_y(fx)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				var wf: World = main.world
				for x in range(fx - 8, fx + 10):
					var gc := Vector2i(x, fy)
					if wf.get_tile(gc) == WorldGen.AIR:
						wf.set_tile(gc, WorldGen.ASH_GRASS)
					for dy in range(1, 10):
						wf.set_tile(Vector2i(x, fy - dy), WorldGen.AIR)
				# Five plots: empty watered, sprout, mid, two mature (icons in the air cell).
				var kinds := ["embergrain", "rimeleek", "cinderpod", "veilshoot", "siltgrain"]
				var stages := [0, 0, 1, 2, 2]
				var watered := [true, false, false, false, false]
				var crops := ["", "embergrain", "rimeleek", "cinderpod", "veilshoot"]
				for i in 5:
					var c := Vector2i(fx - 2 + i, fy)
					Farming.set_plot(wf, c, {"crop": crops[i], "stage": stages[i], "watered": watered[i]})
				p.character.gear = Gear.empty()
				p.inventory = {"rillhoe": 1, "rillcan": 1, "embergrain_seed": 4, "rimeleek_seed": 2, "embergrain": 3}
				if p.character:
					p.character.inventory = p.inventory.duplicate()
				p.slots = Pack.blank()
				p.cursor = {}
				p.trash = {}
				p.slots[0] = {"id": "rillhoe", "n": 1}
				p.slots[1] = {"id": "rillcan", "n": 1}
				p.slots[2] = {"id": "embergrain_seed", "n": 4}
				p.slots[3] = {"id": "embergrain", "n": 3}
				p.hot_sel = 0
				p.selected_item = "rillhoe"
				p.global_position = World.cell_center(Vector2i(fx + 1, fy - 1)) + Vector2(0, 14)
				p.facing = -1
				wf.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
			if frame == 8:
				main.light_tint.color = main.light_want()
			if frame == 50:
				_save()
		"cook":   # batch 7 feature 3: Ashhearth Cook panel + well-fed plate next to a draught
			var gk: WorldGen = main.world.gen
			var kx: int = gk.spawn_cell.x + 6
			var ky: int = main.world.surface_y(kx)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				var wk: World = main.world
				for x in range(kx - 8, kx + 10):
					wk.set_tile(Vector2i(x, ky), WorldGen.CUTSTONE if wk.get_tile(Vector2i(x, ky)) == WorldGen.AIR else wk.get_tile(Vector2i(x, ky)))
					for dy in range(1, 10):
						wk.set_tile(Vector2i(x, ky - dy), WorldGen.AIR)
				var floor := Vector2i(kx + 1, ky - 1)
				wk.set_tile(floor, WorldGen.AIR)
				if not wk.is_solid_cell(floor + Vector2i(0, 1)):
					wk.set_tile(floor + Vector2i(0, 1), WorldGen.CUTSTONE)
				main.raids.place_room_piece("ashhearth", floor)
				p.character.gear = Gear.empty()
				p.inventory = {"embergrain": 6, "wood": 6, "rimeleek": 4, "ashfin": 2, "emberloaf": 1, "reedpace": 1, "rillhoe": 1, "ash_coin": 20}
				p.slots.clear()
				p.cursor = {}
				p.selected_item = "emberloaf"
				p.pack()
				Farming.eat(p, "emberloaf")
				p.selected_item = "reedpace"
				Draughts.drink(p)
				p.global_position = World.cell_center(floor + Vector2i(-1, 0)) + Vector2(0, 14)
				p.facing = 1
				wk.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
			if frame == 8:
				main.light_tint.color = main.light_want()
			if frame == 30:
				main.hearth_ui.open_hearth()
			if frame == 34:
				main.hearth_ui.select("emberloaf")
			if frame == 50:
				_save()
		"summons":   # batch 8: all five minion kinds, Ashiron Crozier in hand, Reedwight mid-dash at a foe
			var gs: WorldGen = main.world.gen
			var sx: int = gs.spawn_cell.x + 8
			var sy: int = main.world.surface_y(sx)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				for n in get_tree().get_nodes_in_group("minions"):
					n.queue_free()
				var ws: World = main.world
				for x in range(sx - 8, sx + 10):
					if ws.get_tile(Vector2i(x, sy)) == WorldGen.AIR:
						ws.set_tile(Vector2i(x, sy), WorldGen.ASH_GRASS)
					for dy in range(1, 10):
						ws.set_tile(Vector2i(x, sy - dy), WorldGen.AIR)
				p.character.gear = Gear.empty()
				p.character.gear["accessory_1"] = "palewick_charm"
				p.character.gear["accessory_2"] = "hollowwake_token"
				p.inventory = {"ashiron_crozier": 1}
				if p.character:
					p.character.inventory = p.inventory.duplicate()
				p.slots = Pack.blank()
				p.cursor = {}
				p.trash = {}
				p.slots[0] = {"id": "ashiron_crozier", "n": 1}
				p.hot_sel = 0
				p.selected_item = "ashiron_crozier"
				p.gear_changed()
				p.global_position = World.cell_center(Vector2i(sx, sy - 1)) + Vector2(0, 14)
				p.facing = 1
				# Posed lineup of all five kinds (the live roost cap stays 4). Appear is skipped so the shot shows idle and a mid-dash tell.
				for n0 in get_tree().get_nodes_in_group("minions"):
					n0.queue_free()
				var foe: Enemy = main.spawn_enemy_at(sx + 3, "cinderhide")
				foe.global_position = World.cell_center(Vector2i(sx + 4, sy - 1)) + Vector2(0, 8)
				foe.set_meta("shot", true)
				foe.set_physics_process(false)
				foe.facing = -1
				var kinds := ["ashward", "cindrel", "psalmspark", "gleamwisp", "reedwight"]
				var spots: Array = [Vector2(-80, -8), Vector2(-54, -8), Vector2(-28, -8), Vector2(28, -8), Vector2(58, -8)]
				var roost: Array = []
				for i in 5:
					var m := Minion.new()
					m.kind = kinds[i]
					m.owner_player = p
					m.world = p.world
					p.get_parent().add_child(m)
					m._appear_t = 0.0
					m.set_physics_process(false)
					m.global_position = p.global_position + spots[i]
					m.orbit_angle = TAU * float(i) / 5.0
					m.face = 1
					m.queue_redraw()
					roost.append(m)
				var lead: Minion = roost[roost.size() - 1]
				lead.dashing = true
				lead.dash_target = foe
				lead._windup_t = 0.0
				lead._dash_t = 0.28   # past the windup, on the lunge frame
				lead.face = 1
				lead.queue_redraw()
				ws.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
			if frame == 8:
				main.light_tint.color = main.light_want()
			if frame == 50:
				_save()
		"hd_hero", "hd_foes", "hd_trader":   # batch 9 HD slice: the hero in Ashiron, the 3 slice foes, the Peddler, on Ashwood grass
			var gh: WorldGen = main.world.gen
			var hx: int = gh.spawn_cell.x + 30
			var hy: int = main.world.surface_y(hx)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				for t in get_tree().get_nodes_in_group("traders"):
					t.queue_free()
				var wh2: World = main.world
				for x in range(hx - 12, hx + 13):
					wh2.set_tile(Vector2i(x, hy), WorldGen.ASH_GRASS)
					for dy in range(1, 9):
						wh2.set_tile(Vector2i(x, hy - dy), WorldGen.AIR)
						wh2.remove_back_wall(Vector2i(x, hy - dy))
				p.global_position = World.cell_center(Vector2i(hx, hy - 1)) + Vector2(0, 14)
				p.facing = 1
				var chh: CharacterData = p.character
				chh.gear = Gear.empty()
				for part: String in ["helm", "body", "legs"]:
					var pid := "ashiron_" + part
					chh.gear[String(Gear.def(pid).slot)] = pid
				p.gear_changed()
				var fy2 := float(hy * World.TILE)
				if shot == "hd_foes":
					for k in [["cinderhide", -130.0], ["pitchurn", 90.0], ["rillskulk", 170.0]]:
						var e2: Enemy = main.spawn_enemy_at(hx, k[0])
						var sz2: Array = GameData.enemies.get(k[0], {}).get("size", [22, 16])
						e2.global_position = Vector2(p.global_position.x + float(k[1]), fy2 - float(sz2[1]) * 0.5 - 1.0)
						e2.set_meta("shot", true)
						e2.set_physics_process(false)
						e2.facing = 1 if k[1] < 0.0 else -1
				if shot == "hd_trader":
					var st2: Node2D = load("res://tools/lineup_stage.gd").new()
					st2.row = [["trader", "idle"]]
					st2.position = Vector2(p.global_position.x + 70.0, fy2)
					main.add_child(st2)
				wh2.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 300.0
				main.clock.set_physics_process(false)
				if main.hud:
					main.hud.hint_t = 30.0
			if frame == 8:
				main.light_tint.color = main.light_want()
			if frame == 70:
				_save()
		"lineup", "lineup_night", "townsfolk_refine":   # refine step 3: every character idle on a flat cut-stone floor, the hero in the middle; batch 8 townsfolk_refine is the five refined townsfolk
			var gl: WorldGen = main.world.gen
			var lx: int = gl.spawn_cell.x + 30
			var ly: int = main.world.surface_y(lx)
			if frame == 5:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				for t in get_tree().get_nodes_in_group("traders"):
					t.queue_free()
				var wl: World = main.world
				for x in range(lx - 12, lx + 13):
					wl.set_tile(Vector2i(x, ly), WorldGen.CUTSTONE)
					for dy in range(1, 9):
						wl.set_tile(Vector2i(x, ly - dy), WorldGen.AIR)
						wl.remove_back_wall(Vector2i(x, ly - dy))
				p.global_position = World.cell_center(Vector2i(lx, ly - 1)) + Vector2(0, 14)
				p.facing = 1
				var st: Node2D = load("res://tools/lineup_stage.gd").new()
				if shot == "townsfolk_refine":
					st.row = [["trader", "idle"], ["salvewright", "idle"], ["versebroker", "idle"], ["wortstill", "idle"], ["latchwright", "idle"]]
					p.visible = false
				st.position = Vector2(p.global_position.x, ly * World.TILE)
				main.add_child(st)
				wl.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
				main.clock.clock_s = 860.0 if shot == "lineup_night" else 300.0
				main.clock.set_physics_process(false)
			if frame == 8:
				main.light_tint.color = main.light_want()
			if frame == 70:
				_save()
		"chars_cave":   # refine step 3 in a scene: hero, Pitchurn, Cinderhide and Glasschoir in a dark cave pocket
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					if not e is Boss:
						e.queue_free()
				_teleport_to_cave(p)
				var wc: World = main.world
				var c0 := World.to_cell(p.global_position)
				for x in range(c0.x - 9, c0.x + 10):   # a flat pocket so everyone stands on the same floor
					wc.set_tile(Vector2i(x, c0.y + 1), WorldGen.STONE)
					for y in range(c0.y - 5, c0.y + 1):
						wc.set_tile(Vector2i(x, y), WorldGen.AIR)
				p.facing = 1
				var fy := float((c0.y + 1) * World.TILE)
				for k in [["pitchurn", -150.0], ["cinderhide", 70.0], ["glasschoir", 150.0]]:
					var a := CreatureArt.for_kind(k[0])
					var e: Enemy = main.spawn_enemy_at(c0.x, k[0])
					var sz: Array = GameData.enemies.get(k[0], {}).get("size", [22, 16])
					e.global_position = Vector2(p.global_position.x + float(k[1]), fy - float(sz[1]) * 0.5 - 1.0)
					e.set_meta("shot", true)
					e.set_physics_process(false)
					e.facing = 1 if k[1] < 0.0 else -1
					assert(a != null)
				wc.update_streaming(p.global_position, true)
				main.camera.snap_to_target()
			if frame == 60:
				_save()
		"dig_ashwood", "dig_cutstone", "dig_frost", "dig_palefen", "dig_caves":   # batch 10: mining down through the layer boundary
			if frame == 5:
				_dig_shot(p, shot.trim_prefix("dig_"))
			if frame > 5 and "--bright" in OS.get_cmdline_user_args():
				main.light_tint.color = Color(0.93, 0.91, 0.95)   # hold a daylight tint (the game's depth tint would darken the rock on its own)
			if frame == 70:
				_save()
		"m1_poi", "m1_smart", "m1_utility":   # Milestone 1: underground rooms, smart cursor, utility cards
			_m1_shot(p)
		"m2_rootwarden", "m2_lodekeeper", "m2_polish":   # Milestone 2: the two new bosses and the Milestone 1 polish
			_m2_shot(p)
		"torch_cave":   # batch 12: the torch-lit cave (deep tunnel, four looks); also in check_highlights' strict 246 run
			if frame == 5:
				_dig_shot(p, "ashwood", ["--solid", "--torches", "--deep"])
			if frame == 70:
				_save()
		"craft_torch":   # batch 12: C / pause Craft, no station: the torch row (1 wood + 1 stone -> 4) ready to make
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				p.inventory = {"wood": 6, "stone": 9, "dirt": 20, "splinter_pick": 1}
				p.pack()
			if frame == 8:
				main.open_hand_craft()
			if frame == 14:
				main.bench_ui.select("torch")
			if frame == 40:
				_save()
		"cave":
			if frame == 2:
				_teleport_to_cave(p)
			if frame == 40:
				p.inject_hold("mine", true)
			if frame == 140:
				_save()
		"spells":   # step 6: --card=<id> in hand slot 1, touch-selected -> its steady area preview; foes + hero carry statuses
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
				Settings.show_touch_controls = true
				main.touch.visible = true
			if frame == 20:
				var sx: int = main.world.gen.spawn_cell.x
				var a: Enemy = main.spawn_enemy_at(sx + 3, "keywarden")
				var b: Enemy = main.spawn_enemy_at(sx + 5, "pitchurn")
				for e in [a, b]:
					e.set_meta("shot", true)
					e.process_mode = Node.PROCESS_MODE_DISABLED
				a.apply_status("burn", 4.0, 2)
				a.apply_status("slow", 3.0)
				a.apply_status("vulnerable", 4.0, 2)
				b.apply_status("poison", 6.0, 2)
				b.apply_status("weaken", 5.0)
				b.apply_status("root", 1.5)
				p.status.apply("haste", 6.0)
				p.status.apply("ward", 8.0, 1, 20.0)
				p.status.apply("empower", 6.0, 2)
				p.status.apply("regen", 8.0)
			if frame == 30:
				p.facing = 1
				var card := "star_fall"
				for a in OS.get_cmdline_user_args():
					if a.begins_with("--card="):
						card = a.substr(7)
				p.deck.hand[0] = card
				main.touch.select_card(0)
			if frame == 44:
				_save()
		"ai":   # step 6: range bands - Keywarden planted at its reach (left), Pitchurn holding 48-80 px (right)
			if frame == 2:
				for e in get_tree().get_nodes_in_group("enemies"):
					e.queue_free()
			if frame == 20:
				var sx: int = main.world.gen.spawn_cell.x
				var a: Enemy = main.spawn_enemy_at(sx - 1, "keywarden")
				var b: Enemy = main.spawn_enemy_at(sx + 1, "pitchurn")
				for e in [a, b]:
					e.set_meta("shot", true)
					e.rest_t = 0.6
			if frame == 58:
				for e in get_tree().get_nodes_in_group("enemies"):
					print("AI shot: %s ai=%s dx=%.0f" % [e.kind, e.ai, e.global_position.x - p.global_position.x])
				_save()
		"touch":   # step 6: --left = left-handed, --dpad = d-pad; a thumb on the stick and card 2 picked
			if frame == 2:
				Settings.show_touch_controls = true
				Settings.touch_left_handed = "--left" in OS.get_cmdline_user_args()
				Settings.touch_dpad = "--dpad" in OS.get_cmdline_user_args()
				main.touch.visible = true
			if frame == 40:
				main.touch.select_card(1)
				if not Settings.touch_dpad:
					var sx := 530.0 if Settings.touch_left_handed else 110.0
					var e := InputEventScreenTouch.new()
					e.index = 0
					e.position = Vector2(sx, 280)
					e.pressed = true
					get_viewport().push_input(e, true)
					var dr := InputEventScreenDrag.new()
					dr.index = 0
					dr.position = Vector2(sx + 22, 284)
					get_viewport().push_input(dr, true)
			if frame == 60:
				_save()
		"gear_ui", "gear_hero", "anvil", "glide", "grapple", "pack":   # step 7 gear (Chaz 10:25): see _gear_shot
			_gear_shot(p)
		_:
			if frame == 60:
				_save()

## Step 7 gear shots. A cleared pad east of spawn. --touch = phone layout (touch controls on).
##   gear_ui   the Inventory open on Gear, a row tapped (its stat line in the right column)
##   gear_hero the hero in Squid's pieces (--alt = Keeper's Satchel + Frostgrip Spikes; default Glasswing Cloak,
##             Cinderstep Boots, Miner's Lamp Cap), evening so the cap's 5-tile lamp reads
##   anvil     the Tinker's Anvil placed beside the bench (--open = its panel)
##   pack      the Terraria-style pack (user 11:14): closed = the hotbar over play; --open = the grid with a stack
##             held; --touch phone layout, --left left-handed
##   glide     mid-glide in the Glasswing Cloak (Jump held); grapple: mid-pull on the Grapple Vine
func _gear_shot(p: Player) -> void:
	var args := OS.get_cmdline_user_args()
	var w: World = main.world
	var gx: int = w.gen.spawn_cell.x + 6
	var gy: int = w.surface_y(gx)
	var ch: CharacterData = p.character
	if frame == 3:
		for e in get_tree().get_nodes_in_group("enemies"):
			if not e is Boss:
				e.queue_free()
		for x in range(gx - 12, gx + 14):
			if shot == "anvil":
				break   # the anvil goes inside the starter house, beside its bench: no pad
			w.set_tile(Vector2i(x, gy), WorldGen.CUTSTONE if w.get_tile(Vector2i(x, gy)) == WorldGen.AIR else w.get_tile(Vector2i(x, gy)))
			for dy in range(1, 14):
				w.set_tile(Vector2i(x, gy - dy), WorldGen.AIR)
		Settings.show_touch_controls = "--touch" in args
		Settings.touch_left_handed = "--left" in args
		main.touch.visible = Settings.show_touch_controls
		main.touch.relayout()
		ch.bosses_beaten = ["embercantor"]
		ch.gear = Gear.empty()
		var wear := ["keepers_satchel", "frostgrip_spikes", "miners_lamp_cap", "updraft_charm", "pathfinder_compass"] if "--alt" in args else ["glasswing_cloak", "cinderstep_boots", "miners_lamp_cap", "updraft_charm", "grapple_vine", "raidbell"]
		for id: String in wear:
			p.inventory[id] = int(p.inventory.get(id, 0)) + 1
			Gear.equip(p, id)
		for id: String in ["kindling_band", "bramble_brooch", "steadyhand_locket", "ember_sprint", "deepreach_gloves", "ironbark_pick_charm", "frostgrip_spikes", "scribes_clasp"]:
			p.inventory[id] = int(p.inventory.get(id, 0)) + 1
		p.inventory["rime_shard"] = 6
		p.inventory["ember_resin"] = 5
		if shot == "pack":   # a played-in pack: two stone stacks (999 cap), blocks on the hotbar, gear in the backpack
			for k: String in {"dirt": 240, "stone": 1130, "cutstone": 64, "wood": 87, "torch": 12, "backwall_wood": 20, "ember_ore": 9, "ash_coin": 143, "candle": 2}.keys():
				p.inventory[k] = {"dirt": 240, "stone": 1130, "cutstone": 64, "wood": 87, "torch": 12, "backwall_wood": 20, "ember_ore": 9, "ash_coin": 143, "candle": 2}[k]
			p.slots.clear()
			p.cursor = {}
			p.pack()
			p.hot_select(1)
		p.global_position = World.cell_center(Vector2i(gx, gy - 1)) + Vector2(0, 14)
		p.spawn_point = p.global_position
		p.facing = 1
		w.update_streaming(p.global_position, true)
		main.camera.snap_to_target()
		if shot == "gear_hero":
			main.clock.clock_s = 700.0 if not "--day" in args else 300.0
			main.clock.set_physics_process(false)
		if shot == "anvil":
			p.inventory["tinker_anvil"] = 1
			p.inventory.merge({"wood": 30, "cutstone": 20, "ember_ore": 12, "ash_coin": 80}, true)
			var bc := Vector2i(-1, -1)
			for pc: Node in main.raids.furniture:
				if is_instance_valid(pc) and pc.kind == "crafting_bench":
					bc = pc.cell
			var msg := ""
			var at := bc
			for dx: int in [-2, -3, 2, 3, -4, 4, -1, 1]:
				at = bc + Vector2i(dx, 0)
				msg = main.raids.place_kit("tinker_anvil", at, p.inventory)
				print("[shot] anvil try %s: %s" % [at, msg])
				if msg == "":
					break
			print("[shot] bench at %s, anvil at %s: '%s' / room: %s / before: %s" % [bc, at, msg, Housing.query(w, at), Housing.query(w, at)])
			p.global_position = World.cell_center(at + Vector2i(-2 if at.x > bc.x else 2, 0)) + Vector2(0, 14)
			p.facing = 1 if at.x > bc.x else -1
			p.inventory.erase("crafting_bench")
			w.update_streaming(p.global_position, true)
			main.camera.snap_to_target()
	if frame == 8 and shot == "gear_hero":
		main.light_tint.color = main.light_want()
	match shot:
		"gear_ui":
			if frame == 30:
				main.open_inventory("worn" if "--worn" in args else "gear")
			if frame == 34:
				var sl: Array = p.pack()
				for i in sl.size():
					if not (sl[i] as Dictionary).is_empty() and String(sl[i].id) == "bramble_brooch":
						main.inventory_ui.tap_slot(i)   # held in the cursor: its stat line shows
						break
			if frame == 50:
				_save()
		"pack":
			if frame == 30 and "--open" in args:
				main.open_inventory()
			if frame == 34 and "--open" in args:
				var sl2: Array = p.pack()
				for i in sl2.size():
					if not (sl2[i] as Dictionary).is_empty() and String(sl2[i].id) == "bramble_brooch":
						main.inventory_ui.tap_slot(i)
						break
			if frame == 44 and "--press-use" in args:   # hold a finger on the Use / Mine button (the user's pickaxe art)
				var ub: TouchScreenButton = main.touch.get("_buttons")["use"]
				var at: Vector2 = ub.get_global_transform_with_canvas() * (ub.texture_normal.get_size() * 0.5)
				var ev := InputEventScreenTouch.new()
				ev.index = 3
				ev.position = at
				ev.pressed = true
				get_viewport().push_input(ev, true)
			if frame == 48 and "--press-use" in args:
				var ub2: TouchScreenButton = main.touch.get("_buttons")["use"]
				print("[shot] use pressed: %s" % ub2.is_pressed())
			if frame == 50:
				_save()
		"gear_hero":
			if frame == 60:
				print("[shot] hero on screen at ", p.get_global_transform_with_canvas().origin)
				_save()
		"anvil":
			if frame == 30 and "--open" in args:
				main.anvil_ui.open_anvil()
				main.anvil_ui.select("glasswing_cloak")
			if frame == 50:
				_save()
		"glide":
			if frame == 20:
				p.global_position.y -= World.TILE * 9
				p.velocity = Vector2(60, 0)
				p.inject_hold("move_right", true)
				p.inject_hold("jump", true)
			if frame == 62:
				print("[shot] glide v=%.0f gliding=%s" % [p.velocity.y, p.gliding])
				_save()
		"grapple":
			if frame == 20:
				var tc := World.to_cell(p.global_position) + Vector2i(4, -6)
				w.set_tile(tc, WorldGen.CUTSTONE)
				w.set_tile(tc + Vector2i(1, 0), WorldGen.CUTSTONE)
				print("[shot] grapple start: ", p.start_grapple(tc))
			if frame == 34:
				print("[shot] grapple on=%s" % p.grapple_on)
				_save()

## Milestone 1 shots. m1_poi --poi=cabin|shrine|vault|rescue; m1_smart [--torch]; m1_utility --card=ore_pulse|stone_bridge.
func _m1_shot(p: Player) -> void:
	var w: World = main.world
	var ua := OS.get_cmdline_user_args()
	var opt := {"poi": "shrine", "card": "ore_pulse"}
	for a in ua:
		for k: String in opt:
			if a.begins_with("--%s=" % k):
				opt[k] = a.substr(k.length() + 3)
	if frame == 2:
		for e in get_tree().get_nodes_in_group("enemies"):
			e.queue_free()
		Settings.smart_cursor = false
		p.use_mouse_aim = false
	if frame == 5:
		match shot:
			"m1_poi":
				var poi := Pois.find(w.gen, String(opt.poi))
				var dir := int(poi.dir)
				var stand: Vector2i = poi.near
				if not w.is_solid_cell(stand + Vector2i(0, 1)):
					w.set_tile(stand + Vector2i(0, 1), WorldGen.STONE)
				p.global_position = World.cell_center(stand) + Vector2(0, 2)
				p.facing = dir
				w.cursor_hidden = true
				var rd: RaidDirector = main.raids
				for c: Vector2i in [stand + Vector2i(dir, -1), (poi.cell as Vector2i) + Vector2i(-dir, -1)]:
					if SmartCursor.torch_ok(rd, c):
						rd.place_light("torch", c)
				print("[m1] poi %s %s" % [opt.poi, poi])
			"m1_smart":
				_dig_shot(p, "ashwood", ["--solid", "--deep", "--pillar"])
				var feet := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
				p.global_position = World.cell_center(feet + Vector2i(2, 0)) + Vector2(0, 2)
				p.facing = 1
				p.inventory = {"splinter_pick": 1, "torch": 6}
				var sl: Array = p.pack()
				for i in sl.size():
					if not (sl[i] as Dictionary).is_empty() and String(sl[i].id) == ("torch" if "--torch" in ua else "splinter_pick"):
						p.hot_select(i)
				Settings.show_touch_controls = true
				main.touch.visible = true
				main.touch.relayout()
				Settings.smart_cursor = true
				main.raids.place_light("torch", feet + Vector2i(-3 if "--torch" in ua else -1, -1))
			"m1_utility":
				_dig_shot(p, "ashwood", ["--solid", "--deep"])
				var f2 := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
				p.facing = 1
				w.cursor_hidden = true
				main.raids.place_light("torch", f2 + Vector2i(-2, 0))
				if String(opt.card) == "ore_pulse":
					for o: Vector2i in [Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 3), Vector2i(-3, 2), Vector2i(-4, 3), Vector2i(1, -3), Vector2i(2, -3), Vector2i(5, 0), Vector2i(5, -1), Vector2i(-2, -3)]:
						w.set_tile(f2 + o, WorldGen.EMBER_ORE if o.x > 0 else WorldGen.PALEGLEAM)
				else:
					for dx in range(1, 7):
						for dy in range(-1, 5):
							w.set_tile(f2 + Vector2i(dx, dy), WorldGen.AIR)
					p.global_position = World.cell_center(f2) + Vector2(0, 2)
					main.raids.place_light("torch", f2 + Vector2i(3, -1))
		p.spawn_point = p.global_position
		p.velocity = Vector2.ZERO
		w.update_streaming(p.global_position, true)
		main.camera.snap_to_target()
	if frame == 20 and shot == "m1_utility":
		p.deck.hand[0] = "ore_pulse"
		p.deck.hand[1] = "stone_bridge"
		p.deck.hand[2] = "short_blink"
		Spells.resolve(p, String(opt.card), false)
		print("[m1] %s ore=%d temp=%d" % [opt.card, MilestoneFx.of(w).ore.size(), w.temp_tiles.size()])
	if frame == 30 and shot == "m1_poi" and "--arm" in ua:
		for n: Node in get_tree().get_nodes_in_group(PoiProp.GROUP):
			if (n as PoiProp).kind == "trap":
				(n as PoiProp).trap_t = 0.2
	if frame == 60:
		if shot == "m1_smart":
			print("[m1] smart %s %s" % [w.smart_mode, w.highlight_cell])
		_save()

## Batch 10: a shaft (2 wide, 12 deep) plus a side tunnel at depth 5-6 dug in the middle of the widest stretch of the
## biome (caves: a shallow cave pocket 4-10 rows down), so the soil / stone boundary shows in cross-section. The same cells
## are dug for --gen=11 --no-blend (before) and gen 12 (after).
func _dig_shot(p: Player, biome: String, extra: Array = []) -> void:
	var ua: Array = OS.get_cmdline_user_args() + PackedStringArray(extra)   # batch 12: scenes can pass their own flags
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	var w: World = main.world
	var g: WorldGen = w.gen
	var want := {"ashwood": WorldGen.Biome.ASHWOOD, "cutstone": WorldGen.Biome.CUTSTONE, "frost": WorldGen.Biome.FROST,
		"palefen": WorldGen.Biome.PALEFEN, "caves": WorldGen.Biome.ASHWOOD}
	var best := -1
	var best_n := 0
	var cands: Array = []
	for x in range(14, g.width - 14):
		if g.ice_clear(x):
			continue
		var n := 0
		for dx in range(-10, 11):
			var bx := x + dx
			var okb: bool = g.biome_at(bx) == int(want[biome]) and not g.ice_clear(bx)
			if biome == "frost":
				okb = not g.frost.is_empty() and g.frost[bx] == 1 and not g.ice_clear(bx)
			if okb:
				n += 1
		if n > best_n:
			best_n = n
			cands.clear()
		if n == best_n:
			cands.append(x)
	best = cands[cands.size() / 2] if not cands.is_empty() else int(g.spawn_cell.x) + 40
	var s := int(g.surface[best])
	var dd := 20 if "--deep" in ua else 0   # batch 12: dig the same tunnel 20 rows deeper, where the cave tint is full
	var stand := Vector2i(best + 5, s + 6 + dd)
	if biome == "caves":
		var found := false
		for r in range(0, 300):
			for sgn in [1, -1]:
				var x: int = int(g.spawn_cell.x) + 30 + r * sgn
				if found or x < 14 or x >= g.width - 14 or g.ice_clear(x):
					continue
				for y in range(int(g.surface[x]) + 5, int(g.surface[x]) + 11):
					if not found and w.get_tile(Vector2i(x, y)) == WorldGen.AIR and w.get_tile(Vector2i(x, y - 1)) == WorldGen.AIR and w.is_solid_cell(Vector2i(x, y + 1)):
						stand = Vector2i(x, y)
						found = true
		best = stand.x - 5
		s = stand.y - 6
	if "--solid" in ua:   # batch 11 demo: a solid stone mass round the dig, so the wall darkness reads without cave pockets in the way
		for y in range(s + 1, s + 16 + dd):
			for x in range(best - 8, best + 18):
				if w.get_tile(Vector2i(x, y)) != WorldGen.BEDROCK:
					w.set_tile(Vector2i(x, y), WorldGen.STONE)
	for y in range(s + 1, s + 13 + dd):
		for x in [best, best + 1]:
			if w.get_tile(Vector2i(x, y)) != WorldGen.BEDROCK:
				w.break_tile(Vector2i(x, y), false)
	for x in range(best + 2, best + 10):
		for y in [s + 5 + dd, s + 6 + dd]:
			w.break_tile(Vector2i(x, y), false)
	if not w.is_solid_cell(Vector2i(stand.x, stand.y + 1)):
		w.set_tile(Vector2i(stand.x, stand.y + 1), WorldGen.STONE)
	if "--pillar" in ua or "--torches" in ua:   # batch 12: a stone pillar in the tunnel (same geometry with and without torches)
		for y in [s + 5 + dd, s + 6 + dd]:
			w.set_tile(Vector2i(best + 8, y), WorldGen.STONE)
			w.built.erase(Vector2i(best + 8, y))
	if "--torches" in ua:   # batch 12: all four looks - floor, back wall (cave rock), right-wall look (pillar's left face), left-wall look (pillar's right face)
		var rd: RaidDirector = main.raids
		var msgs := [rd.place_light("torch", Vector2i(best + 3, s + 6 + dd)), rd.place_light("torch", Vector2i(best + 4, s + 5 + dd)),
			rd.place_light("torch", Vector2i(best + 7, s + 5 + dd)), rd.place_light("torch", Vector2i(best + 9, s + 5 + dd))]
		print("[torches] ", msgs, " ", rd.room_pieces.map(func(pc): return pc.kind))
	p.global_position = World.cell_center(stand) + Vector2(0, -6)
	p.spawn_point = p.global_position
	p.velocity = Vector2.ZERO
	main.light_tint.color = Color(1, 1, 1) if "--bright" in ua else Color(0.55, 0.52, 0.58)   # --bright: daylight tint, so the wall darkness reads on its own
	w.update_streaming(p.global_position, true)
	main.camera.snap_to_target()
	print("[dig] %s x=%d surface=%d stand=%s gen=%d blend=%s" % [biome, best, s, stand, g.settings.gen_version, BlendTiles.enabled])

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

## --clean: hide the HUD / touch layers for the shot and write <out>.json with the screen rects of every flame
## (steady light pieces), so tools/check_highlights.py can test "no non-flame pixel above 246".
func _clean() -> bool:
	return "--clean" in OS.get_cmdline_user_args()

func _prepare_clean() -> void:
	for n: Node in main.get_children():
		if n is CanvasLayer and (n as CanvasLayer).layer >= 5:   # HUD / pause (10); keeps the cap (3) and weather (4)
			(n as CanvasLayer).visible = false
	if main.touch:
		main.touch.visible = false
	main.world.cursor_hidden = true
	main.world.overlay.queue_redraw()

func _flame_rects() -> Array:
	var out: Array = []
	var xf: Transform2D = get_viewport().get_canvas_transform()
	for l: Node in get_tree().get_nodes_in_group(Lights.GROUP):
		var pc := l.get_parent()
		if pc is Node2D:
			var c: Vector2 = xf * (l as Node2D).global_position
			out.append([roundi(c.x) - 14, roundi(c.y) - 20, 28, 40, String(l.get_meta("kind", ""))])
	return out

## Screen mask (white = an emissive pixel drawn this frame: creature / boss / NPC _e pixels from CreatureArt.em_log,
## the hero's accent glow frame), so the 246 check allows exactly the ember, flame and spell-core pixels.
func _emissive_mask(size: Vector2i) -> Image:
	var m := Image.create(size.x, size.y, false, Image.FORMAT_L8)
	var stamps: Array = []   # [mask image, src rect, canvas transform of the rect origin]
	for k in CreatureArt.em_log:
		var ci := instance_from_id(k) as CanvasItem
		if ci == null or not ci.is_visible_in_tree():
			continue
		for ent: Array in CreatureArt.em_log[k]:
			var t: Texture2D = load(String(ent[0]))
			stamps.append([t.get_image(), ent[1], ci.get_global_transform_with_canvas() * (ent[2] as Transform2D)])
	var doll := (main.player.doll as PaperDoll) if main.player else null
	if doll != null and doll.glow.is_visible_in_tree():
		var at := doll.glow.sprite_frames.get_frame_texture(doll.glow.animation, doll.glow.frame) as AtlasTexture
		if at != null:
			stamps.append([(at.atlas as CanvasTexture).specular_texture.get_image(), at.region,
				doll.glow.get_global_transform_with_canvas() * Transform2D(0.0, doll.glow.offset)])
	for s: Array in stamps:
		var img: Image = s[0]
		if img.is_compressed():
			img.decompress()
		var src: Rect2 = s[1]
		var xf: Transform2D = s[2]
		for y in int(src.size.y):
			for x in int(src.size.x):
				var sx := int(src.position.x) + x
				var sy := int(src.position.y) + y
				if sx >= img.get_width() or sy >= img.get_height() or img.get_pixel(sx, sy).r < 0.02:
					continue
				var c := xf * Vector2(x + 0.5, y + 0.5)
				for dy in range(-1, 2):   # 1 px slack for the snap
					for dx in range(-1, 2):
						var px := int(floor(c.x)) + dx
						var py := int(floor(c.y)) + dy
						if px >= 0 and py >= 0 and px < size.x and py < size.y:
							m.set_pixel(px, py, Color.WHITE)
	return m

## --hud-cover: freeze the tree, hide the HUD / touch / panels, render the same frame again and count the pixels the
## HUD changed (|diff| > 6 summed over RGB) at 640x360: writes <out>.hud.png (mask) and prints the coverage.
var _hc_hidden := false
func _hud_cover(with_hud: Image, path: String, without: Image = null) -> void:
	if without == null:
		process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().paused = true
		_prepare_clean()
		return
	var w := with_hud.get_width()
	var h := with_hud.get_height()
	var m := Image.create(w, h, false, Image.FORMAT_L8)
	var n := 0
	for y in h:
		for x in w:
			var a := with_hud.get_pixel(x, y)
			var b := without.get_pixel(x, y)
			if (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) * 255.0 > 6.0:
				m.set_pixel(x, y, Color.WHITE)
				n += 1
	m.save_png(path.get_basename() + ".hud.png")
	print("[shot] hud cover %s: %d px = %.2f%% of %dx%d" % [shot, n, 100.0 * n / float(w * h), w, h])

func _save() -> void:
	main.settle_light()   # the scene's settled light (tint + sun), not mid-ease
	if _clean():
		_prepare_clean()
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := out_path
	if not path.begins_with("res://") and not path.begins_with("user://") and not path.begins_with("/"):
		path = ProjectSettings.globalize_path("res://") + path
	var err := img.save_png(path)
	if _clean():
		_emissive_mask(img.get_size()).save_png(path.get_basename() + ".em.png")
		var jf := FileAccess.open(path.get_basename() + ".json", FileAccess.WRITE)
		jf.store_string(JSON.stringify({"shot": shot, "flames": _flame_rects()}))
		jf.close()
	print("[shot] %s -> %s (%dx%d) err=%d" % [shot, path, img.get_width(), img.get_height(), err])
	if "--hud-cover" in OS.get_cmdline_user_args() and not _clean():
		_hud_cover(img, path)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_hud_cover(img, path, get_viewport().get_texture().get_image())
	Sfx.shutdown()   # let the audio thread drop its streams before quitting
	await get_tree().process_frame
	OS.delay_msec(250)
	await get_tree().process_frame
	CreatureArt.clear_cache()
	HeroLayers.clear_cache()
	Weather.clear_cache()
	ListPanel.clear_cache()
	Saves.sweep_scratch(3600, true)   # shots never leave saves behind
	get_tree().quit(0 if err == OK else 1)

## STEP 3 shots: put the Peddler in the starter house and the Salvewright in a valid room beside it.
func _shot_town_setup(p: Player, _open_later: bool) -> void:
	var w: World = main.world
	var ch: CharacterData = p.character
	if ch:
		ch.play_stats["needed_mend"] = true
	var sc := Housing.starter_cell(w)
	var rs := Housing.check(w, sc)
	var ped: TraderNPC = null
	for t: Node in get_tree().get_nodes_in_group("traders"):
		if t is TraderNPC and not (t as TraderNPC).is_town:
			ped = t
			break
	var ped_stand: Vector2i = rs.stand if bool(rs.ok) else Vector2i.ZERO
	if ped and bool(rs.ok):
		w.trader_homes[ped.camp_key] = [ped_stand.x, ped_stand.y]
		ped.move_home(Housing.stand_px(ped_stand))
	var house: Dictionary = w.gen.find_structure("house")
	var hx := sc.x if sc.x >= 0 else World.to_cell(p.global_position).x
	var floor_y := int(house.floor) if not house.is_empty() else w.surface_y(hx)
	var cx := int(house.x0) + 10 if not house.is_empty() else hx + 10
	var top: int = floor_y - 4
	if top < 2:
		top = 2
	for x in range(cx - 1, cx + 6):
		for y in range(top, top + 5):
			var edge := x == cx - 1 or x == cx + 5 or y == top or y == top + 4
			w.set_tile(Vector2i(x, y), WorldGen.PLANK if edge else WorldGen.AIR)
	w.set_tile(Vector2i(cx + 5, top + 3), WorldGen.AIR)
	w.set_tile(Vector2i(cx + 5, top + 2), WorldGen.AIR)
	main.raids.place_room_piece("plank_door", Vector2i(cx + 5, top + 3))
	main.raids.place_room_piece("wall_lantern", Vector2i(cx + 2, top + 1))
	for x in range(cx, cx + 5):
		for y in range(top + 1, top + 4):
			w.place_back_wall(Vector2i(x, y), "wood")
	var r := Housing.check(w, Vector2i(cx + 2, top + 3))
	if bool(r.ok):
		var st2: Vector2i = r.stand
		w.housing_pending.clear()
		# any other camp traders: leave them; pending room goes to the Salvewright if they are all housed
		for t: Node in get_tree().get_nodes_in_group("traders"):
			if t is TraderNPC and not (t as TraderNPC).is_town and not w.trader_homes.has((t as TraderNPC).camp_key):
				w.trader_homes[(t as TraderNPC).camp_key] = [ped_stand.x, ped_stand.y] if ped and ped_stand != Vector2i.ZERO else [st2.x, st2.y]
		w.housing_pending.append([st2.x, st2.y])
		main.housing_dawn()
		var mid := Housing.stand_px(st2)
		if ped:
			mid = (ped.global_position + Housing.stand_px(st2)) * 0.5
		p.global_position = mid
	main.refresh_room_markers()
	p.velocity = Vector2.ZERO



## Milestone 2 shots: m2_rootwarden (Ashwood), m2_lodekeeper (deep caves), m2_polish (Delver, POI props, cards, smart cursor).
func _m2_shot(p: Player) -> void:
	var w: World = main.world
	var g: WorldGen = w.gen
	if frame == 2:
		for e in get_tree().get_nodes_in_group("enemies"):
			e.queue_free()
		Settings.smart_cursor = false
		p.use_mouse_aim = false
		main.clock.clock_s = 300.0
		main.clock.set_physics_process(false)
	if frame == 5:
		var x0 := int(g.spawn_cell.x)
		var best := 1e9
		for x in range(30, g.width - 30):
			if absi(x - g.spawn_cell.x) < 40 or main.is_quiet(x):
				continue
			var ash := true
			for k0 in range(-14, 15, 2):
				ash = ash and g.biome_at(x + k0) == WorldGen.Biome.ASHWOOD
			if not ash:
				continue
			var lo := 999
			var hi := 0
			var near_st := false
			for st: Dictionary in g.structures:
				var sc: Vector2i = st.get("cell", Vector2i(int(st.get("x0", -999)), 0))
				if absi(sc.x - x) < 22:
					near_st = true
			if near_st:
				continue
			for k in range(-12, 13):
				lo = mini(lo, w.surface_y(x + k))
				hi = maxi(hi, w.surface_y(x + k))
			if hi - lo < best:
				best = hi - lo
				x0 = x
		var fl := w.surface_y(x0)
		if shot == "m2_rootwarden":
			for k in range(-12, 13):
				var top := fl + maxi(absi(k) - 6, 0) / 2
				for y in range(fl - 4, fl + 6):
					var c := Vector2i(x0 + k, y)
					if y >= top and not w.is_solid_cell(c):
						w.set_tile(c, WorldGen.ASH_GRASS if y == top else WorldGen.DIRT)
					elif y < top and w.is_solid_cell(c):
						w.set_tile(c, WorldGen.AIR)
		else:
			fl = mini(FieldArena.deep_row(w, x0) + 8, g.height - 6) if shot == "m2_lodekeeper" else fl + 24
			var half := 11
			for k in range(-half - 3, half + 4):
				for y in range(fl - 10, fl + 4):
					var c2 := Vector2i(x0 + k, y)
					var roof := fl - 7 + (1 if absi(k) > 7 else 0) + (1 if absi(k) > 9 else 0) + (1 if posmod(k * 7, 5) == 0 else 0)
					var inside := absi(k) <= half and y >= roof and y < fl
					if inside:
						w.set_tile(c2, WorldGen.AIR)
					elif not w.is_solid_cell(c2):
						w.set_tile(c2, WorldGen.STONE)
			for o: Vector2i in [Vector2i(-5, 1), Vector2i(-4, 1), Vector2i(-4, 2), Vector2i(6, 1), Vector2i(7, 2), Vector2i(2, -8), Vector2i(3, -8), Vector2i(-8, -7)]:
				var c3 := Vector2i(x0, fl) + o
				if w.is_solid_cell(c3):
					w.set_tile(c3, WorldGen.EMBER_ORE)
		for k4 in range(-16, 17):   # keep the staged floor dry (no still-water overlay over the cast)
			for y4 in range(fl - 3, fl + 4):
				g.poi_cells[Vector2i(x0 + k4, y4)] = "rescue"
		var stand := Vector2i(x0 - (4 if shot == "m2_polish" else 2), fl - 1)
		p.global_position = Vector2((stand.x + 0.5) * World.TILE, fl * World.TILE - Player.SIZE.y * 0.5 - 0.5)
		p.spawn_point = p.global_position
		p.velocity = Vector2.ZERO
		p.facing = 1
		w.update_streaming(p.global_position, true)
		var rd: RaidDirector = main.raids
		if shot == "m2_polish":
			var dv := TownNpcs.spawn(main, "delver", Vector2i(x0 - 2, fl - 1))
			dv.facing = -1
			PoiProp.make(w, "shrine", Vector2i(x0, fl - 1))
			PoiProp.make(w, "decor", Vector2i(x0 + 1, fl - 1), {}, "cabin_crate")
			PoiProp.make(w, "page", Vector2i(x0 + 2, fl - 1)).page = "ore_pulse"
			PoiProp.make(w, "rescue", Vector2i(x0 + 4, fl - 1), {"dir": 1})
			PoiProp.make(w, "trap", Vector2i(x0 + 5, fl - 1))
			var tr := PoiProp.make(w, "trap", Vector2i(x0 + 6, fl - 1))
			tr.trap_fired = true
			for k2 in [-6, -1, 3, 6]:
				rd.place_light("torch", Vector2i(x0 + k2, fl - 3))
			w.set_tile(Vector2i(x0 - 3, fl), WorldGen.EMBER_ORE)
			p.inventory = {"splinter_pick": 1, "roothollow_chime": 1, "heartsap_amber": 1, "deepvein_chime": 1, "lode_crystal": 1}
			p.slots.clear()
			var sl: Array = p.pack()
			for i in sl.size():
				if not (sl[i] as Dictionary).is_empty() and String(sl[i].id) == "splinter_pick":
					p.hot_select(i)
			Settings.show_touch_controls = true
			main.touch.visible = true
			main.touch.relayout()
			Settings.smart_cursor = true
		else:
			w.cursor_hidden = true
			var kind := shot.substr(3)
			p.character.bosses_beaten = ["embercantor"]
			var fa: FieldArena = main.field
			fa.start(kind, Vector2i(x0 + 2, fl - 1))
			fa.banner_t = 0.0
			var b: FieldBoss = fa.boss
			b.facing = -1
			b.gap_t = 999.0
			b.hp = b.max_hp * 0.78
			if shot == "m2_lodekeeper":
				for k3 in [-8, -4, 0, 5, 8]:
					rd.place_light("torch", Vector2i(x0 + k3, fl - 3))
		main.camera.snap_to_target()
		main.camera.lock_to(Vector2((x0 + (2.5 if shot == "m2_polish" else 0.5)) * World.TILE, fl * World.TILE - (40.0 if shot == "m2_polish" else 100.0)))
	if frame == 20:
		p.deck.hand[0] = "ore_pulse"
		p.deck.hand[1] = "stone_bridge"
		p.deck.hand[2] = "short_blink"
		if shot != "m2_polish":
			var b2: FieldBoss = main.field.boss
			b2.force_no_delay = true
			b2.start_attack("bough_slam" if shot == "m2_rootwarden" else "shard_sweep")
			b2.attack = b2.attack.duplicate()
			b2.attack.windup = 1.2
	if frame == 40 and shot == "m2_lodekeeper":
		var b3: FieldBoss = main.field.boss
		b3._activate()
		b3.attack.active = 0.6
		b3.attack_resolved = true
	if frame == 58:
		if shot == "m2_polish":
			print("[m2] smart %s %s" % [w.smart_mode, w.highlight_cell])
		_save()
