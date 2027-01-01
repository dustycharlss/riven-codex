## Game root: builds the world, player, camera, HUD, touch controls and keeps a few enemies nearby.
## User args (after `--`): --seed=N  --touch  --shot=NAME --out=PATH  (see tools/shot_director.gd)  --perf=TIER [--perf-scenario=walk|stress] (tools/perf_render.sh)
class_name Main
extends Node2D

const EnemyScript := preload("res://scripts/entities/enemy.gd")
const FloatText := preload("res://scripts/entities/float_text.gd")
const MAX_ENEMIES_NEAR := 3

var world: World
var player: Player
var camera: CameraRig
var hud: Control
var touch: CanvasLayer
var backdrop: Node2D
var biome_grade: BiomeGrade
var light_tint: CanvasModulate
var arena: NaveArena
var cistern: CisternArena
var vault: StillvaultArena
var field: FieldArena   # Milestone 2: chime-called Rootwarden / Lodekeeper
var raids: RaidDirector
var clock: WorldClock
var weather: Weather
var shop: ShopPanel
var _town_poll := 0.0
var bench_ui: BenchPanel
var anvil_ui: AnvilPanel
var kiln_ui: KilnPanel
var alembic_ui: AlembicPanel
var hearth_ui: HearthPanel
var inventory_ui: InventoryPanel
var spellbook: SpellbookPanel
var pause_menu: PauseMenu
var chart_ui: ChartPanel
var lodging_ui: LodgingPanel
var quest_ui: QuestPanel
var codex_ui: CodexPanel        # Achievements + Bestiary (pause menu)
var ach_toast: AchToast
var chest_ui: ChestPanel
var env: WorldEnvironment
var world_seed := 0
var spawn_timer := 0.0
var args: Dictionary = {}
var auto_spawn := true

func _ready() -> void:
	add_to_group("main")
	_parse_args()
	if args.has("no-dark"):   # batch 11 shots: the "before" look (no wall darkness)
		DarkWalls.enabled = false
	if args.has("no-blend"):   # batch 10 shots: the "before" look (no merge-edge overlays, no transition art)
		BlendTiles.enabled = false
	world_seed = int(args.get("seed", randi() % 1000000))
	if Session.world_settings == null:
		Session.world_settings = WorldSettings.make(world_seed, String(args.get("size", "Medium")), String(args.get("preset", "Classic")))
		if args.has("gen"):   # batch 10 shots: --gen=11 builds the pre-blend terrain (a save keeps its own version anyway)
			Session.world_settings.gen_version = clampi(int(args.gen), WorldSettings.LEGACY_GEN_VERSION, WorldGen.GEN_VERSION)
	else:
		world_seed = Session.world_settings.seed_value
	if String(args.get("perf-scenario", "walk")) == "stress":
		# High Cinderblight + Hollow Wake on, set before start_world so gen places the crater.
		Session.world_settings.cinderblight = 3
		Session.world_settings.hollow_wake = true
	if Session.character == null:
		Session.character = CharacterData.from_origin(String(args.get("origin", "emberborn")), "Wanderer")

	var bg_layer := HD.layer(CanvasLayer.new())
	bg_layer.layer = -10
	add_child(bg_layer)
	backdrop = preload("res://scripts/ui/backdrop.gd").new()
	bg_layer.add_child(backdrop)

	light_tint = CanvasModulate.new()
	add_child(light_tint)
	sun = DirectionalLight2D.new()   # soft top-left key light for normal-mapped art (surface only, steady)
	sun.name = "Sun"
	sun.rotation = RenderFX.SUN_ROTATION
	sun.height = RenderFX.SUN_HEIGHT
	sun.color = RenderFX.SUN_COLOR
	sun.energy = 0.0
	sun.blend_mode = Light2D.BLEND_MODE_ADD
	sun.shadow_enabled = false
	add_child(sun)
	clock = WorldClock.new()
	clock.name = "Clock"
	add_child(clock)
	clock.day_began.connect(_on_day_began)
	clock.dusk_began.connect(_on_dusk_began)
	biome_grade = BiomeGrade.new()
	biome_grade.main = self
	add_child(biome_grade)
	var bg_grade := CanvasModulate.new()
	bg_grade.name = "BackdropGrade"
	bg_layer.add_child(bg_grade)
	biome_grade.backdrop_tint = bg_grade

	var cap_layer := HD.layer(CanvasLayer.new())   # highlight cap over world + backdrop, under the weather sheets and the UI
	cap_layer.layer = 3
	cap_layer.name = "HighlightCap"
	add_child(cap_layer)
	highlight_cap = ColorRect.new()
	highlight_cap.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var capm := ShaderMaterial.new()
	capm.shader = preload("res://shaders/highlight_cap.gdshader")
	capm.set_shader_parameter("knee", RenderFX.CAP_KNEE)
	capm.set_shader_parameter("cap", RenderFX.HIGHLIGHT_CAP / 255.0)
	highlight_cap.material = capm
	cap_layer.add_child(highlight_cap)
	flash_rect = ColorRect.new()
	flash_rect.name = "ScreenFlash"
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.visible = false
	cap_layer.add_child(flash_rect)
	var wx_layer := HD.layer(CanvasLayer.new())
	wx_layer.layer = 4
	add_child(wx_layer)
	weather = Weather.new()
	wx_layer.add_child(weather)
	backdrop.weather = weather

	world = World.new()
	world.name = "World"
	add_child(world)
	var cavern := CavernFX.new()
	cavern.name = "CavernFX"
	cavern.world = world
	world.add_child(cavern)

	player = Player.new()
	player.name = "Player"
	player.character = Session.character
	player.inventory = Session.character.inventory
	player.slots = Session.character.pack_slots
	player.hot_sel = Session.character.hot_sel
	add_child(player)
	player.feedback.connect(spawn_float)

	camera = CameraRig.new()
	camera.target = player
	add_child(camera)
	camera.make_current()
	backdrop.camera = camera
	var cavern_fx := world.get_node_or_null("CavernFX") as CavernFX
	if cavern_fx:
		cavern_fx.camera = camera
	backdrop.world = world
	backdrop.clock = clock

	var ui := HD.layer(CanvasLayer.new())
	ui.layer = 10
	add_child(ui)
	hud = preload("res://scripts/ui/hud.gd").new()
	hud.player = player
	hud.world = world
	ui.add_child(hud)
	shop = ShopPanel.new()
	shop.main = self
	ui.add_child(shop)
	bench_ui = BenchPanel.new()
	bench_ui.main = self
	ui.add_child(bench_ui)
	anvil_ui = AnvilPanel.new()
	anvil_ui.main = self
	ui.add_child(anvil_ui)
	kiln_ui = KilnPanel.new()
	kiln_ui.main = self
	ui.add_child(kiln_ui)
	alembic_ui = AlembicPanel.new()
	alembic_ui.main = self
	ui.add_child(alembic_ui)
	hearth_ui = HearthPanel.new()
	hearth_ui.main = self
	ui.add_child(hearth_ui)
	inventory_ui = InventoryPanel.new()
	inventory_ui.main = self
	ui.add_child(inventory_ui)
	spellbook = SpellbookPanel.new()
	spellbook.main = self
	ui.add_child(spellbook)
	pause_menu = PauseMenu.new()
	pause_menu.main = self
	ui.add_child(pause_menu)
	chart_ui = ChartPanel.new()
	chart_ui.main = self
	ui.add_child(chart_ui)
	lodging_ui = LodgingPanel.new()
	lodging_ui.main = self
	ui.add_child(lodging_ui)
	quest_ui = QuestPanel.new()
	quest_ui.main = self
	ui.add_child(quest_ui)
	codex_ui = CodexPanel.new()
	codex_ui.main = self
	ui.add_child(codex_ui)
	ach_toast = AchToast.new()
	ui.add_child(ach_toast)
	chest_ui = ChestPanel.new()
	chest_ui.main = self
	ui.add_child(chest_ui)
	env = WorldEnvironment.new()   # canvas background only: Bloom is emissive halos now (Lights), never screen glow
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CANVAS
	env.environment.glow_enabled = false
	add_child(env)
	apply_comfort()
	_hook_web_autosave()

	touch = preload("res://scripts/ui/touch_controls.gd").new()
	add_child(touch)

	if not Session.world_save.is_empty():
		load_world_save(Session.world_save)
	else:
		start_world(Session.world_settings)

	if args.has("shot"):
		# load(), not preload(): tools/ is excluded from exports, and a preload made the web build fail to parse main.gd
		var d: Node = (load("res://tools/shot_director.gd") as GDScript).new()
		d.main = self
		d.shot = String(args.shot)
		d.out_path = String(args.get("out", "user://shot.png"))
		d.process_mode = Node.PROCESS_MODE_ALWAYS   # keeps counting frames while the pause menu pauses the tree
		add_child(d)
	if args.has("perf"):   # tools/perf_render.sh: frame times for one render tier (load(): tools/ is not exported)
		var pd: Node = (load("res://tools/perf_director.gd") as GDScript).new()
		pd.main = self
		pd.tier = String(args.perf)
		pd.scenario = String(args.get("perf-scenario", "walk"))
		Chart.prof_on = true
		Chart.prof_reset()
		pd.out_path = String(args.get("out", "user://perf.json"))
		add_child(pd)

func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
		elif a.begins_with("--"):
			args[a.substr(2)] = true

## Travel to a fresh seed with the current world's settings (F2). Character keeps deck + inventory.
func new_world(p_seed: int) -> void:
	var st := WorldSettings.from_dict(Session.world_settings.to_dict()) if Session.world_settings else WorldSettings.make(p_seed)
	st.seed_value = p_seed
	st.world_name = "World %d" % p_seed
	st.world_id = CharacterData.new_uuid()   # a new world file: never overwrite the world we came from
	start_world(st)

## Travel (pause menu / F2): saves this world and the character, then opens another world. The character keeps
## its deck, collection and pack; the world it left keeps its edits on disk. Not during a raid or a nave fight.
func can_travel() -> String:
	if raids and raids.state in ["warning", "active"]:
		return "Not during a raid"
	if arena and arena.sealed:
		return "Not while the nave is sealed"
	if field and field.sealed:
		return "Not during a boss fight"
	if player.state == Player.S.DEAD:
		return "Not while downed"
	return ""

func travel_new(p_seed: int) -> String:
	var why := can_travel()
	if why != "":
		return why
	save_all()
	new_world(p_seed)
	return ""

func travel_to_saved(d: Dictionary) -> String:
	var why := can_travel()
	if why != "":
		return why
	var st: Dictionary = d.get("settings", {})
	if String(st.get("world_id", "")) == world.gen.settings.world_id:
		return "You're already here"
	save_all()
	load_world_save(d)
	return ""

func start_world(st: WorldSettings) -> void:
	Session.world_settings = st
	var t0 := Time.get_ticks_msec()
	_clear_world_entities()
	world.setup_with(st)
	_after_world_ready(Time.get_ticks_msec() - t0)

func load_world_save(d: Dictionary) -> void:
	_clear_world_entities()
	Saves.apply_world_dict(world, d)
	BaseBuild.rebuild(world)
	Session.world_settings = world.gen.settings
	_after_world_ready(0)

func _clear_world_entities() -> void:
	for g in ["enemies", "boss", "enemy_projectiles", "traders"]:
		for e in get_tree().get_nodes_in_group(g):
			e.queue_free()
	if arena:
		arena.queue_free()
		arena = null
	if cistern:
		cistern.queue_free()
		cistern = null
	if vault:
		vault.queue_free()
		vault = null
	if field:
		field.queue_free()
		field = null
	if raids:
		raids.cleanup()
		raids.queue_free()
		raids = null
	if camera:
		camera.unlock()

func _after_world_ready(ms: int) -> void:
	var st := world.gen.settings
	world_seed = st.seed_value
	print("[RivenCodex] world '%s' seed=%d %dx%d tier=%s preset=%s gen=%dms checksum=%s" % [st.world_name, st.seed_value, st.width, st.height, WorldSettings.TIER_NAMES[st.tier], st.content_preset, ms, world.gen.checksum()])
	var keep_inv := player.inventory
	player.setup(world, world.spawn_position(), st.seed_value)
	player.inventory = keep_inv
	if player.character and not (st.world_name in player.character.worlds_visited):
		player.character.worlds_visited.append(st.world_name)
	clock.clock_s = world.clock_s if world.clock_s >= 0.0 else 120.0
	clock.day_index = world.day_index
	HollowWake.resume(self)
	weather.world = world
	if weather.rain_fx == null or not is_instance_valid(weather.rain_fx):
		weather.rain_fx = RainFX.new()
		world.add_child(weather.rain_fx)
	weather.rain_fx.bind(weather, world)
	weather.setup(player.character.difficulty if player.character else "standard", st.seed_value)
	if not world.weather_save.is_empty():
		weather.from_dict(world.weather_save)
	var home := world.gen.find_structure("house")
	var hb: Variant = player.character.house if player.character else null
	var rebind := hb == null or (hb is Dictionary and ((hb as Dictionary).is_empty() or String((hb as Dictionary).get("world_id", "")) == st.world_id))
	if player.character and not home.is_empty() and rebind:   # also re-points a 16 px binding at the 32 px door
		player.character.bind_house(st.world_id, home.door)
	world.update_streaming(player.global_position, true)
	camera.set_world_limits(world.world_size_px())
	camera.snap_to_target()
	hud.seed_text = "%d · %s" % [st.seed_value, WorldSettings.TIER_NAMES[st.tier]]
	if auto_spawn:
		spawn_enemy_at(world.gen.spawn_cell.x + 7)
	spawn_world_chests()
	world.seed_blight_from_gen()
	old_world_chest_note()
	if not old_world_gen9_note():
		old_world_gen10_note()
		old_world_gen11_note()
	for stc in world.gen.structures:
		if stc.type == "trader_camp":
			var tn := TraderNPC.new()
			tn.position = Vector2((stc.cell.x + 0.5) * World.TILE, (stc.cell.y + 1) * World.TILE)
			tn.camp_key = "%d" % stc.cell.x
			tn.tier = st.tier
			if world.trader_homes.has(tn.camp_key):   # he moved into a player room (Housing)
				tn.camp_pos = tn.position
				tn.home = Housing.stand_px(Vector2i(int(world.trader_homes[tn.camp_key][0]), int(world.trader_homes[tn.camp_key][1])))
				tn.position = tn.home
			add_child(tn)
			Shop.ensure_stock(world, tn.camp_key, st.tier, st.seed_value, player.character, "peddler")
	TownNpcs.spawn_housed(self)
	for t2: Node in get_tree().get_nodes_in_group("traders"):
		if t2 is TraderNPC and (t2 as TraderNPC).is_town:
			Shop.ensure_stock(world, t2.camp_key, t2.tier, st.seed_value, player.character, t2.kind)
	var nv := world.gen.find_structure("nave")
	if not nv.is_empty():
		arena = NaveArena.new()
		add_child(arena)
		arena.setup(self, world, nv)
	var cs := world.gen.find_structure("cistern")
	if not cs.is_empty():
		cistern = CisternArena.new()
		add_child(cistern)
		cistern.setup(self, world, cs)
	var vs := world.gen.find_structure("stillvault")
	if not vs.is_empty():
		vault = StillvaultArena.new()
		add_child(vault)
		vault.setup(self, world, vs)
	field = FieldArena.new()
	add_child(field)
	field.setup(self, world)
	if not home.is_empty():
		raids = RaidDirector.new()
		add_child(raids)
		raids.setup(self, world, home, player.character.difficulty if player.character else "standard")
	refresh_room_markers()

## Dawn restock for every trader camp (SLICE_GAPS §7).
func _on_day_began(_a = null) -> void:
	if world == null or world.gen == null:
		return
	world.day_index = clock.day_index
	Farming.dawn(world, weather)
	HollowWake.on_dawn(self)
	for t: Node in get_tree().get_nodes_in_group("traders"):
		if t is TraderNPC:
			var tn := t as TraderNPC
			Shop.restock(world, tn.camp_key, tn.tier, world.gen.settings.seed_value, player.character if player else null, tn.kind)
	housing_dawn()

## Inspect the room the player stands in (I, the bench, pause "Check room"): a valid room is queued for the next
## dawn; the HUD shows the steady check line ("Valid room" / "Missing: door / light / ...") while they stay inside.
func _on_dusk_began(_a = null) -> void:
	if world == null or world.gen == null or clock == null:
		return
	world.day_index = clock.day_index
	HollowWake.on_dusk(self, true)

func inspect_room() -> String:
	var c := World.to_cell(player.global_position + Vector2(0, -8))
	Housing.query(world, c)
	var t := Housing.inspect_text(world, c)
	if hud and hud.has_method("room_check"):
		hud.room_check(t, c)
	return t

## Something E would act on is in reach: a house piece (bench, door, chest, bed) or a trader's stall (touch USE button).
func can_interact() -> bool:
	if player == null:
		return false
	if chest_near() != null or PoiProp.nearest(self) != null:
		return true
	if herb_near().x >= 0:
		return true
	if latchwright_near():
		return true
	if raids and raids._piece_near(player) != null:
		return true
	for t: Node in get_tree().get_nodes_in_group("traders"):
		if t is TraderNPC and (t as TraderNPC).interact_box().grow(TraderNPC.TALK_RANGE).has_point(player.global_position):
			return true
	return false

## One RoomMarker per trader home (who lives where). Rebuilt after a world loads and after every dawn pass.
func refresh_room_markers() -> void:
	for m: Node in get_tree().get_nodes_in_group("room_markers"):
		m.remove_from_group("room_markers")
		m.queue_free()
	if world == null:
		return
	for k: String in world.trader_homes:
		var hc: Array = world.trader_homes[k]
		var rm := RoomMarker.new()
		rm.camp_key = k
		rm.text = TownNpcs.plaque(k)
		rm.position = RoomMarker.spot(world, Vector2i(int(hc[0]), int(hc[1])))
		add_child(rm)

## Dawn housing pass (Housing.dawn): broken rooms send their trader back to camp; one camp trader moves in.
func housing_dawn() -> String:
	if raids != null and raids.state != "idle":
		return ""   # never move traders mid-raid; the next dawn tries again
	var ts: Array = []
	for t: Node in get_tree().get_nodes_in_group("traders"):
		if t is TraderNPC and not t.is_queued_for_deletion():
			ts.append(t)
	TownNpcs.poll(self)
	var m := Housing.dawn(world, ts, self)
	for t3: Node in get_tree().get_nodes_in_group("traders"):
		if t3 is TraderNPC:
			var tn3 := t3 as TraderNPC
			Shop.ensure_stock(world, tn3.camp_key, tn3.tier, world.gen.settings.seed_value, player.character if player else null, tn3.kind)
	refresh_room_markers()
	if m != "" and hud and hud.has_method("quiet"):
		hud.quiet(m)
	elif m != "":
		spawn_float(m, Color("#ffd8a8"), player.global_position + Vector2(0, -40))
	return m

## Hand crafting (no bench): torches and wood back walls. "" or why not.
func open_hand_craft() -> String:
	if bench_ui == null or bench_ui.is_open():
		return ""
	return bench_ui.open_hand()

## Inventory: pack, gear and the six worn slots (V, touch PACK, Pause > Inventory).
func open_inventory(t := "worn") -> void:
	if inventory_ui and not inventory_ui.is_open():
		inventory_ui.open_inventory(t)

## Comfort settings that live outside their readers: bloom (emissive halos), the render tier and the touch layer.
func apply_comfort() -> void:
	if env:
		env.environment.glow_enabled = false   # no full-screen glow, ever: only the emissive halos bloom
	apply_render_tier()
	if touch:
		touch.visible = Settings.show_touch_controls
	if is_inside_tree():
		Lights.refresh(get_tree())   # Bloom trims light energy a little; never animated
		for pc in get_tree().get_nodes_in_group("raid_pieces"):
			pc.queue_redraw()        # flame flicker toggle: back to the still _0 frame at once
		RenderFX.refresh_themes(get_tree())
	if weather != null and weather.rain_fx != null:
		weather.rain_fx.sync()
		weather.queue_redraw()
	if Settings.comfort() and camera:
		camera._shake = 0.0
		camera.offset = Vector2.ZERO
	_step_flash(0.0)

var flash_rect: ColorRect
var flash_t := 0.0
var flash_col := Color.WHITE
const FLASH_TIME := 0.12
const FLASH_ALPHA := 0.30

## Combat impact: a short shake and an optional screen flash. Both are off in Reduced Motion / Comfort.
func impact(shake: float, flash: Color = Color(0, 0, 0, 0)) -> void:
	if camera and shake > 0.0:
		camera.add_shake(shake)
	if flash.a > 0.0 and Settings.flash_on() and flash_rect:
		flash_col = flash
		flash_t = FLASH_TIME
		_step_flash(0.0)

func _step_flash(delta: float) -> void:
	if flash_rect == null:
		return
	flash_t = maxf(0.0, flash_t - delta) if Settings.flash_on() else 0.0
	flash_rect.visible = flash_t > 0.0
	if flash_rect.visible:
		flash_rect.color = Color(flash_col, FLASH_ALPHA * flash_t / FLASH_TIME)

## Autosave (beta): every AUTOSAVE_S of play when nothing temporary is on the map (no raid, sealed nave, spell ice or
## downed player: retried a few seconds later), and always when the window closes, the app is backgrounded (Android)
## or the browser tab is hidden (web). Quiet: a small steady "Saved" note, no float, no flash.
const AUTOSAVE_S := 120.0
const AUTOSAVE_RETRY_S := 5.0
var autosave_t := 0.0
var autosaves := 0
var last_save_reason := ""
var _js_hidden_cb: Variant = null

func can_autosave() -> bool:
	if raids and raids.state == "active":
		return false
	if arena and arena.sealed:
		return false
	if field and field.sealed:
		return false
	if player == null or player.state == Player.S.DEAD:
		return false
	return world.temp_tiles.is_empty() and world.arena_tiles.is_empty()

## `force` (closing / backgrounding) saves whatever the state; the timer waits for a calm moment.
func autosave(reason: String, force := false) -> bool:
	if world == null or player == null:
		return false
	if not force and not can_autosave():
		autosave_t = AUTOSAVE_S - AUTOSAVE_RETRY_S
		return false
	save_all(true)
	autosave_t = 0.0
	autosaves += 1
	last_save_reason = reason
	return true

func _tick_autosave(delta: float) -> void:
	autosave_t += delta
	if autosave_t >= AUTOSAVE_S:
		autosave("timer")

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			autosave("close", true)
		NOTIFICATION_APPLICATION_PAUSED:
			autosave("pause", true)

## Web: the tab going hidden (switching apps on a phone, closing the tab) saves first.
func _hook_web_autosave() -> void:
	if not OS.has_feature("web"):
		return
	_js_hidden_cb = JavaScriptBridge.create_callback(func(_a: Array) -> void:
		if String(JavaScriptBridge.eval("document.visibilityState", true)) == "hidden":
			autosave("hidden", true))
	var doc: JavaScriptObject = JavaScriptBridge.get_interface("document")
	if doc:
		doc.addEventListener("visibilitychange", _js_hidden_cb)

func save_all(quiet := false) -> void:
	if player.character:
		player.character.inventory = player.inventory
		player.pack()
		player.character.pack_slots = player.slots
		player.character.hot_sel = player.hot_sel
		player.character.companion_id = String(player.companion_id)
		player.character.mounted_id = String(player.mounted_id)
		player.character.well_fed = player.well_fed.duplicate(true)
		player.character.can_charges = Farming.can_charges(player)
		print("[save] character -> ", Saves.save_character(player.character))
	if raids:
		world.raid_state = raids.to_dict()
	world.clock_s = clock.clock_s
	world.day_index = clock.day_index
	if weather:
		world.weather_save = weather.to_dict()
	print("[save] world -> ", Saves.save_world(world))
	if arena and arena.sealed:
		arena.seal_gates()   # saving restores arena tiles; put the gates back
	autosave_t = 0.0
	if quiet:
		if hud:
			hud.set("saved_t", 2.0)   # a small steady note in the corner (no float, no flash)
	else:
		spawn_float("Saved", Color.WHITE, player.global_position + Vector2(0, -30))

func _unhandled_input(event: InputEvent) -> void:
	# hotbar (Chaz 12:48): the wheel and [ ] step; no modifier+digit combos (Shift is parry only, 1-6 the spell keys)
	if player and not player.input_locked:
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			player.hot_step(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT] and not event.ctrl_pressed:
			player.hot_step(-1 if event.physical_keycode == KEY_BRACKETLEFT else 1)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F5:
		save_all()

func spawn_enemy_at(x_cell: int, kind := "cinderhide") -> Enemy:
	var e: Enemy = EnemyScript.new()
	e.kind = kind
	e.world = world
	e.rng.seed = world_seed + x_cell
	var st := world.gen.settings
	e.hp_mult = st.tier_hp_mult()
	e.damage_mult = st.tier_damage_mult()
	var sy := world.surface_y(x_cell)
	var sz: Array = GameData.enemies.get(kind, {}).get("size", [22, 16])
	e.position = World.cell_center(Vector2i(x_cell, sy - 1)) + Vector2(0, World.TILE * 0.5 - float(sz[1]) * 0.5 - 1)
	add_child(e)
	return e

## Hit sparks pool (combat feel): reuse idle bursts, grow up to HitSparks.POOL_MAX, then recycle the oldest.
const HitSparksScript := preload("res://scripts/fx/hit_sparks.gd")
var _spark_pool: Array[Node2D] = []
var spark_spawned := 0

func spawn_sparks(at: Vector2, dir: float, big: bool) -> void:
	var pick: Node2D = null
	for s: Node2D in _spark_pool:
		if int(s.age) < 0:
			pick = s
			break
	if pick == null and _spark_pool.size() < HitSparks.POOL_MAX:
		pick = HitSparksScript.new()
		add_child(pick)
		_spark_pool.append(pick)
	if pick == null:
		pick = _spark_pool[spark_spawned % _spark_pool.size()]
	spark_spawned += 1
	pick.burst(at, dir, big)

func spawn_float(text: String, col: Color, at: Vector2) -> void:
	var f: Node2D = FloatText.new()
	f.text = text
	f.color = col
	f.position = at
	add_child(f)

func _physics_process(delta: float) -> void:
	_step_flash(delta)
	world.update_streaming(player.global_position)
	Wiring.tick(self, delta)
	Chart.reveal_at(world, player.global_position)
	_cull_lights()
	Lights.advance(get_tree(), delta)
	var vl := player.status.has("veinlight")
	if vl != _veinlight_on:
		_veinlight_on = vl
		world._herb_fx_maybe_redraw(player.global_position, true)
	_tick_autosave(delta)
	_town_poll += delta
	if _town_poll >= 0.5:
		_town_poll = 0.0
		TownNpcs.poll(self)
		Achievements.poll(self)
		if weather:
			Farming.apply_rain(world, weather)
	if Input.is_action_just_pressed("new_world"):
		var why := travel_new(randi() % 1000000)
		if why != "":
			spawn_float(why, Color("#ffd8a8"), player.global_position + Vector2(0, -30))
	if Input.is_action_just_pressed("spellbook") and not player.input_locked:
		var why_b := spellbook.open_book()
		if why_b != "":
			spawn_float(why_b, Color("#ffd8a8"), player.global_position + Vector2(0, -30))
	if Input.is_action_just_pressed("inspect_room") and not player.input_locked:
		inspect_room()
	if Input.is_action_just_pressed("interact") and not player.input_locked:
		if latchwright_near() and world.free_latchwright():
			var msg := "You freed the Latchwright. They will look for a room at dawn."
			if hud and hud.has_method("quiet"):
				hud.quiet(msg)
			else:
				spawn_float(msg, Color("#e0d4b8"), player.global_position + Vector2(0, -30))
		elif PoiProp.nearest(self) != null and chest_near() == null:
			use_poi(PoiProp.nearest(self))
		else:
			var hc := herb_near()
			if hc.x >= 0:
				gather_herb(hc)
			else:
				var wc := chest_near()
				if wc:
					open_world_chest(wc)
	if Input.is_action_just_pressed("inventory") and not player.input_locked:
		open_inventory()
	if Input.is_action_just_pressed("hand_craft") and not player.input_locked:
		var why_c := open_hand_craft()
		if why_c != "":
			spawn_float(why_c, Color("#ffd8a8"), player.global_position + Vector2(0, -30))
	if Input.is_action_just_pressed("toggle_weather"):
		Settings.weather_visuals = not Settings.weather_visuals
		spawn_float("Weather visuals %s" % ("on" if Settings.weather_visuals else "off"), Color.WHITE, player.global_position + Vector2(0, -30))
	if Input.is_action_just_pressed("toggle_touch"):
		Settings.show_touch_controls = not Settings.show_touch_controls
		touch.visible = Settings.show_touch_controls
	Cinderblight.tick(world, player.global_position, delta)
	_update_light(delta)
	perf_watch(delta)
	if auto_spawn:
		spawn_timer -= delta
		if spawn_timer <= 0.0:
			spawn_timer = 6.0 / maxf(world.gen.settings.enemy_spawn_rate, 0.05)
			if WorldClock.is_night(clock.clock_s):   # mild night bump (SLICE_GAPS §3.2): x1.20, no stat change
				spawn_timer /= float(WorldClock.cfg().get("night_roam_pack_mult", 1.2))
			spawn_timer /= HollowWake.spawn_boost(world)
			_maintain_enemies()

## Cave dark (comfort-safe lighting pass): a cooler, slightly lifted floor in frost reaches (Squid's mock ambient is
## about (0.45, 0.45, 0.55)), and a subtle static lift near sky openings. Both only lerp; never above the surface.
const CAVE_DARK := Color(0.30, 0.28, 0.34)
const CAVE_DARK_FROST := Color(0.42, 0.44, 0.55)
const CAVE_OPEN_LIFT := 0.35      # at most 35 % of the depth darkening comes back right under an opening
const OPEN_REACH := 6             # columns either side that count
var cave_open := 0.0
var _open_t := 0.0

func cave_floor_color(cx: int) -> Color:
	return CAVE_DARK_FROST if world.gen.biome_at(cx) == WorldGen.Biome.FROST else CAVE_DARK

## 0..1: how close the nearest column with open sky straight above `c` is (1 = right under it).
func sky_openness(c: Vector2i) -> float:
	var best := 0.0
	for dx in range(-OPEN_REACH, OPEN_REACH + 1):
		var x := c.x + dx
		if x < 0 or x >= world.gen.width:
			continue
		var w := 1.0 - absf(dx) / float(OPEN_REACH + 1)
		if w <= best:
			continue
		var open := true
		for y in range(c.y, -1, -1):
			if world.is_solid_cell(Vector2i(x, y)):
				open = false
				break
		if open:
			best = w
	return best

## Beans' optional torch_crackle: only with Flame flicker on (comfort, default off) and a torch within CRACKLE_PX.
## A steady loop: never keyed to the 0.7 s flame lean, and light energy never changes.
const CRACKLE_PX := 112.0
func crackle_wanted() -> bool:
	if not Settings.flicker_on() or player == null:
		return false
	for l: Node in get_tree().get_nodes_in_group(Lights.GROUP):
		if l is Node2D and String(l.get_meta("kind", "")).begins_with("torch") and (l as Node2D).global_position.distance_to(player.global_position) <= CRACKLE_PX:
			return true
	return false

## Biome bed. Frost: Beans' frost_loop on the surface, frost_cave_loop in its caves; Sfx cross-fades every change.
## The Frost cave edge has hysteresis (in past 0.35 depth, out above 0.2) so hovering at a cave mouth never flips beds.
static func ambience_for(bio: int, depth: float, sealed: bool, prev := "") -> String:
	if bio == WorldGen.Biome.CUTSTONE:
		return "cutstone_loop" if depth > 0.3 or sealed else "cutstone_surface_loop"
	if bio == WorldGen.Biome.FROST:
		var want := "frost_cave_loop" if depth > (0.2 if prev == "frost_cave_loop" else 0.35) else "frost_loop"
		if Sfx.has_loop(want):
			return want
		if Sfx.has_loop("frost_loop"):
			return "frost_loop"
	return "ashwood_loop"

## Darker underground; the player's soft light carries the caves (HD-2D-lite placeholder).
func _update_light(delta: float) -> void:
	var cx := clampi(World.to_cell(player.global_position).x, 0, world.gen.width - 1)
	var depth := clampf((player.global_position.y - world.gen.surface[cx] * World.TILE) / 240.0, 0.0, 1.0)
	var bio := world.gen.biome_at(cx)
	Sfx.set_ambience(ambience_for(bio, depth, arena != null and arena.sealed, Sfx.ambience_name()))
	if arena and arena.tint_on:
		return   # the boss phase tint owns CanvasModulate while the nave is sealed
	_open_t -= delta
	if _open_t <= 0.0:
		_open_t = 0.25
		cave_open = sky_openness(World.to_cell(player.global_position))
		Sfx.set_loop("crackle", "torch_crackle" if crackle_wanted() else "")
	var want := light_want()
	if field and field.tint_on:
		want = Color(want.r * field.tint.r, want.g * field.tint.g, want.b * field.tint.b, want.a)
	var base: Color = light_tint.color
	if biome_grade:
		base = biome_grade.ungraded()
	base = base.lerp(want, 1.0 - exp(-2.0 * delta))
	if biome_grade:
		biome_grade.commit_base(base)
	else:
		light_tint.color = base
	if sun:
		sun.energy = lerpf(sun.energy, sun_want(), 1.0 - exp(-2.0 * delta))   # slow, steady ease, in step with the tint
		# perf (batch 7): a sun with no energy left (caves, night) adds nothing, so skip its light pass entirely
		sun.visible = render_tier != "low" and RenderFX.features().sun and sun.energy > 0.0005

## The CanvasModulate the light lerps toward at the player's spot. Clock (+ Relentless weather) lights the surface;
## caves keep their own dark. min() so night never multiplies cave dark a second time (SLICE_GAPS §3.3), and the cave
## lift can never go above the surface light (the brightness cap for ambient).
## Render tier (RenderFX.tier): full / mobile get normal maps, the biome grade, bloom halos and the sun; low skips
## them. Re-applied on a settings change or a perf fallback, never per frame.
var sun: DirectionalLight2D
var highlight_cap: ColorRect
var render_tier := ""
var _veinlight_on := false
func apply_render_tier() -> void:
	var f := RenderFX.features()
	render_tier = String(f.tier)
	if world and world.tileset:
		TilesetBuilder.apply_tier(world.tileset)
		world.set_grade(RenderFX.grade_material(world.gen) if f.lut else null)
	if sun:
		sun.visible = bool(f.sun)
	if highlight_cap:
		highlight_cap.visible = bool(f.cap)
	if is_inside_tree():
		for pp: Node in get_tree().get_nodes_in_group(PoiProp.GROUP):
			(pp as PoiProp).refresh_glow()

## The sun's energy at the player's spot: RenderFX.sun_energy() by day on the surface, fading with depth and at night.
func sun_want() -> float:
	if player == null or not RenderFX.features().sun:
		return 0.0
	var cx := clampi(World.to_cell(player.global_position).x, 0, world.gen.width - 1)
	var depth := clampf((player.global_position.y - world.gen.surface[cx] * World.TILE) / 240.0, 0.0, 1.0)
	var cover := SkyAtmosphere.coverage(weather)
	var cloud_cut := 1.0 - (0.30 * cover.x + 0.60 * cover.y) * (1.0 - depth)
	return _clear_sun_energy() * cloud_cut

## Directional light before cloud cover; also the basis for the existing ambient compensation.
func _clear_sun_energy() -> float:
	var cx := clampi(World.to_cell(player.global_position).x, 0, world.gen.width - 1)
	var depth := clampf((player.global_position.y - world.gen.surface[cx] * World.TILE) / 240.0, 0.0, 1.0)
	var day := 1.0 - WorldClock.night_amount(clock.clock_s)
	var open := maxf(1.0 - depth, CAVE_OPEN_LIFT * cave_open)
	return RenderFX.sun_energy() * day * open

## Snap the ambient tint and the sun to where they are easing (scripted shots, travel): no lerp-in.

func lighting_center() -> Vector2:
	if camera != null and camera.is_inside_tree() and camera.enabled:
		return camera.get_screen_center_position()
	return player.global_position if player != null else Vector2.ZERO

func _cull_lights() -> void:
	var vp := get_viewport()
	if vp == null or player == null:
		return
	var half := HD.view_size(vp) * 0.5
	Lights.cull(get_tree(), lighting_center(), half)

func settle_light() -> void:
	if arena and arena.tint_on:
		return
	var settled := light_want()
	if field and field.tint_on:
		settled = Color(settled.r * field.tint.r, settled.g * field.tint.g, settled.b * field.tint.b, settled.a)
	if biome_grade:
		biome_grade.commit_base(settled)
	else:
		light_tint.color = settled
	if sun:
		sun.energy = sun_want()

## Phone perf watchdog (auto tier only): a sustained average frame time over RenderFX.FALLBACK_MS drops to the low
## tier once and says so quietly. Never switches back mid-session (no toggling = no visible popping).
var _perf_acc := 0.0
var _perf_n := 0
var _perf_t := 0.0
func perf_watch(delta: float) -> void:
	if RenderFX.auto_low or Settings.gfx_quality != "auto" or not RenderFX.is_mobile_platform():
		return
	_perf_acc += delta
	_perf_n += 1
	_perf_t += delta
	if _perf_t < RenderFX.FALLBACK_WINDOW_S:
		return
	var avg_ms := _perf_acc / maxf(_perf_n, 1) * 1000.0
	_perf_acc = 0.0
	_perf_n = 0
	_perf_t = 0.0
	if avg_ms > RenderFX.FALLBACK_MS:
		RenderFX.auto_low = true
		apply_comfort()
		spawn_float("Low graphics on (phone over budget)", Color("#f6d8a2"), player.global_position + Vector2(0, -30))

func light_want() -> Color:
	var cx := clampi(World.to_cell(player.global_position).x, 0, world.gen.width - 1)
	var depth := clampf((player.global_position.y - world.gen.surface[cx] * World.TILE) / 240.0, 0.0, 1.0)
	var surf := HollowWake.tint(WorldClock.surface_color(clock.clock_s) * weather.tint(), WorldClock.night_amount(clock.clock_s), world)
	if RenderFX.sun_energy() > RenderFX.SUN_ENERGY_FLAT + 0.01:   # the lit sun carries the day: a cooler, lower ambient
		surf *= Color.WHITE.lerp(RenderFX.SUN_AMBIENT, clampf((_clear_sun_energy() if RenderFX.features().sun else 0.0) / RenderFX.sun_energy(), 0.0, 1.0))
	surf = SkyAtmosphere.ambient(clock.clock_s, SkyAtmosphere.coverage(weather), surf, depth)
	var cave := Color(0.92, 0.86, 0.84).lerp(cave_floor_color(cx), depth * (1.0 - CAVE_OPEN_LIFT * cave_open))
	var c := Color(minf(surf.r, cave.r), minf(surf.g, cave.g), minf(surf.b, cave.b))
	if player.gloam_amt > 0.001:
		var floor_c := Color8(88, 92, 112)
		var a := player.gloam_amt
		c.r = lerpf(c.r, maxf(c.r, floor_c.r), a)
		c.g = lerpf(c.g, maxf(c.g, floor_c.g), a)
		c.b = lerpf(c.b, maxf(c.b, floor_c.b), a)
		c = RenderFX.ui_col(c)
	return c

func _maintain_enemies() -> void:
	if field and field.sealed:
		return   # no roaming foes join a chime-called boss
	var near := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if (e.global_position - player.global_position).length() < 600.0:
			near += 1
	if near >= MAX_ENEMIES_NEAR:
		return
	var pc := World.to_cell(player.global_position).x
	if absi(pc - world.gen.spawn_cell.x) < 3:
		return   # keep the spawn valley quiet
	var side := 1 if randf() < 0.5 else -1
	var x := clampi(pc + side * randi_range(11, 16), 2, world.gen.width - 3)
	if is_quiet(x):
		return
	var kind := pick_kind(world.gen.biome_at(x), randf())
	if weather and Settings.weather_enabled:
		var wx := weather.kind_at(world, Vector2i(x, world.surface_y(x)))
		var foe := Weather.foe_id(wx)
		if foe != "" and randf() < 0.22:
			kind = foe
	spawn_enemy_at(x, kind)

## Quiet rules (BIOMES_WORLDGEN §4, in 16 px tiles: spawn 6, house door 12, trader door 8, nave door 20) —
## halved at 32 px so the quiet zones keep their pixel size.
func is_quiet(x: int) -> bool:
	if absi(x - world.gen.spawn_cell.x) < 3:
		return true
	var nv := world.gen.find_structure("nave")
	if not nv.is_empty() and x > int(nv.x0) - 10 and x < int(nv.x1) + 10:
		return true   # the nave and 320 px around its doors stay quiet
	var radii := {"house": 6, "trader_camp": 4, "nave": 10}
	for stc in world.gen.structures:
		if radii.has(stc.type):
			var door: Vector2i = stc.get("door", stc.cell)
			if absi(x - door.x) < int(radii[stc.type]):
				return true
	return false

## Weighted pick from enemies.json spawn_tables for the biome.
static func pick_kind(biome_idx: int, roll: float) -> String:
	var tables: Dictionary = GameData.spawn_tables
	var t: Dictionary = tables.get(WorldGen.BIOME_NAMES[biome_idx], tables.get("Ashwood", {"cinderhide": 1.0}))   # Frost: Ashwood's table
	var total := 0.0
	for k in t.keys():
		total += float(t[k])
	var acc := 0.0
	for k in t.keys():
		acc += float(t[k]) / maxf(total, 0.0001)
		if roll <= acc:
			return String(k)
	return "cinderhide"


# --- Gulth chests (WorldGen.chests, 11:41) ----------------------------------------------------------------------
const CHEST_NOTE := "Chests appear in new worlds."
## Chaz 11:54: a world made before chests (gen v7 or older) says so once, steadily; the world remembers it was shown.
func old_world_chest_note() -> bool:
	if world == null or world.gen == null or world.chest_note_shown or world.gen.settings.gen_version >= WorldGen.CHEST_VERSION:
		return false
	world.chest_note_shown = true
	if hud:
		hud.show_note(CHEST_NOTE, 6.0)
	return true

func latchwright_near() -> bool:
	if player == null or world == null:
		return false
	var c := world.latchwright_at()
	if c.x < 0:
		return false
	var at := Vector2(c * World.TILE) + Vector2(World.TILE * 0.5, World.TILE)
	return at.distance_to(player.global_position) <= 48.0

const GEN9_NOTE := "New worlds may have a first-cave ember vein and Cinderblight."
func old_world_gen9_note() -> bool:
	if world == null or world.gen == null or world.gen9_note_shown or world.gen.settings.gen_version >= WorldGen.NINE_VERSION:
		return false
	if world.gen.settings.gen_version < WorldGen.CHEST_VERSION and not world.chest_note_shown:
		return false
	world.gen9_note_shown = true
	if hud:
		hud.show_note(GEN9_NOTE, 6.0)
	return true


const GEN10_NOTE := "New worlds may have a frost cistern for the Rimelock."
const GEN11_NOTE := "New worlds may have a Pale Fen reach and a Stillvault for The Veilwick."
func old_world_gen10_note() -> bool:
	if world == null or world.gen == null or world.gen10_note_shown or world.gen.settings.gen_version >= WorldGen.TEN_VERSION:
		return false
	if world.gen.settings.gen_version < WorldGen.NINE_VERSION and not world.gen9_note_shown:
		return false
	world.gen10_note_shown = true
	if hud:
		hud.show_note(GEN10_NOTE, 6.0)
	return true

func old_world_gen11_note() -> bool:
	if world == null or world.gen == null or world.gen11_note_shown or world.gen.settings.gen_version >= WorldGen.ELEVEN_VERSION:
		return false
	if world.gen.settings.gen_version < WorldGen.TEN_VERSION and not world.gen10_note_shown:
		return false
	world.gen11_note_shown = true
	if hud:
		hud.show_note(GEN11_NOTE, 6.0)
	return true

func spawn_world_chests() -> void:
	for n: Node in get_tree().get_nodes_in_group("world_chests"):
		n.remove_from_group("world_chests")
		n.queue_free()
	for c: Dictionary in world.gen.chests + world.gen.poi_chests:
		var wc := WorldChest.new()
		wc.cell = c.cell
		wc.data = c
		wc.opened = world.opened_chests.has(WorldChest.key_of(c.cell))
		world.add_child(wc)
	PoiProp.spawn_all(world)

## Milestone 1: a shrine, the trapped Delver or a loose spell page.
func use_poi(pp: PoiProp) -> String:
	var msg := pp.use(self)
	if msg != "":
		if hud:
			hud.show_note(msg, 5.0)
		Sfx.play("item_pickup")
	return msg

## The closed chest the hero stands by (within 40 px), or null.
func herb_near() -> Vector2i:
	if player == null or world == null:
		return Vector2i(-1, -1)
	var foot := World.to_cell(player.global_position + Vector2(0, -8))
	if world.herb_id(foot) != "":
		return foot
	for d: Vector2i in [Vector2i(0, 0), Vector2i(player.facing, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var c := foot + d
		if world.herb_id(c) != "" and player.in_reach(c):
			return c
	return Vector2i(-1, -1)

func gather_herb(c: Vector2i) -> void:
	var got := world.take_herb(c)
	if got == "":
		return
	player.add_item(got, 1)
	Farming.maybe_seed_from_herb(player, got)
	spawn_float(Draughts.name_of(got), Draughts.COL.get(got, Color("#c8b46a")), player.global_position + Vector2(0, -34))

func chest_near() -> WorldChest:
	if player == null:
		return null
	for n: Node in get_tree().get_nodes_in_group("world_chests"):
		var wc := n as WorldChest
		if wc and not wc.opened and wc.rect().grow(40.0).has_point(player.global_position):
			return wc
	return null

## Open once per world: the Gulth pops out as coins (the magnet pulls them in), materials as drops; a recipe you
## don't know is learned (known: +15 Gulth instead); a card page you don't have is added (have it: +15 Gulth).
func open_world_chest(wc: WorldChest) -> Dictionary:
	if wc.opened:
		return {}
	var k := WorldChest.key_of(wc.cell)
	world.opened_chests[k] = true
	wc.set_opened(true)
	var loot: Dictionary = wc.data.get("loot", {})
	var at := wc.rect().get_center() + Vector2(0, -8)
	var g := int(loot.get("gulth", 0))
	var got := {"gulth": g, "items": (loot.get("items", {}) as Dictionary).duplicate(), "recipe": "", "card": ""}
	var r := String(loot.get("recipe", ""))
	if r != "":
		if player.character and not player.character.gear_recipes.has(r):
			player.character.gear_recipes.append(r)
			got.recipe = r
		else:
			got.gulth = int(got.gulth) + 15
	var cd := String(loot.get("card", ""))
	if cd != "":
		if not Unlocks.knows(self, cd):
			Unlocks.grant_card(self, cd)
			got.card = cd
		else:
			got.gulth = int(got.gulth) + 15
	got["page"] = ""
	var src := String(wc.data.get("kind", ""))
	if src in ["cave", "deep", "cabin", "vault"]:   # Milestone 1: rare / utility pages underground
		var pg := SpellLoot.roll_at(src, world, wc.cell, player.character)
		if pg != "" and SpellLoot.grant(self, pg) != "":
			got.page = pg
	world.spawn_drop(Gulth.ID, at, int(got.gulth))
	for it: String in got.items:
		world.spawn_drop(it, at, int(got.items[it]))
	if Sfx.play("chest_open") < 0:
		Sfx.play("ui_click")
	var line := "%d %s" % [int(got.gulth), Gulth.NAME]
	if got.recipe != "":
		line += " · recipe: %s" % Gear.name_of(String(got.recipe))
	if got.card != "":
		line += " · page: %s" % Shop.display_name(String(got.card))
	if got.page != "":
		line += " · %s" % SpellLoot.page_name(String(got.page))
	spawn_float(line, Color8(242, 209, 107), player.global_position + Vector2(0, -34))
	return got
