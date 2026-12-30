## The Stillvault (docs/design/BOSS_03.md). Reserved peat hall; gates close when The Veilwick arms.
## Comfort: fixed camera, no zoom, no shake. HP bar and banner stay at or under 246.
class_name StillvaultArena
extends Node

var main: Node
var world: World
var hall: Dictionary = {}
var x0 := 0
var x1 := 0
var floor_y := 0
var clear := 11
var gate_h := 4
var sealed := false
var won := false
var boss: Veilwick
var ui: CanvasLayer
var bar: Control
var banner_text := ""
var banner_t := 0.0
var tint := Color.WHITE
var tint_on := false

func setup(p_main: Node, p_world: World, p_hall: Dictionary) -> void:
	main = p_main
	world = p_world
	hall = p_hall
	x0 = int(hall.x0)
	x1 = int(hall.x1)
	floor_y = int(hall.floor_y)
	clear = int(hall.get("clear", 11))
	gate_h = int(hall.get("gate_h", 4))
	won = bool(hall.get("defeated", false))
	ui = HD.layer(CanvasLayer.new())
	ui.layer = 6
	add_child(ui)
	bar = Control.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(_draw_ui)
	ui.add_child(bar)
	if not won:
		_spawn_boss()

func _spawn_boss() -> void:
	boss = Veilwick.new()
	boss.world = world
	boss.arena = self
	boss.rng.seed = int(hall.x0) * 41 + 11
	var st := world.gen.settings
	boss.hp_mult = st.tier_hp_mult()
	boss.damage_mult = st.tier_damage_mult()
	var cx := center_px().x
	boss.home_x = cx
	boss.band_px = float(ArenaSpec.for_tile(World.TILE).get("band_tiles", 20)) * World.TILE * 0.7
	main.add_child(boss)
	boss.global_position = Vector2(cx, floor_y * World.TILE - boss.SIZE.y * 0.5)
	boss.defeated.connect(_on_won)

func interior_rect() -> Rect2:
	return Rect2(Vector2((x0 + 1) * World.TILE, (floor_y - clear) * World.TILE), Vector2((x1 - x0 - 1) * World.TILE, clear * World.TILE))

func center_px() -> Vector2:
	return Vector2((x0 + x1 + 1) * 0.5 * World.TILE, (floor_y - clear * 0.5) * World.TILE)

func framing_point() -> Vector2:
	var a: Dictionary = GameData.enemies.get("veilwick", {}).get("arena", {})
	var fy := float(a.get("floor_screen_y", 304))
	return Vector2(center_px().x, floor_y * World.TILE - fy + 180.0)

func player_inside() -> bool:
	var p: Player = main.player
	if p == null:
		return false
	var r := interior_rect()
	var px := p.global_position.x
	return px > r.position.x + 3 * World.TILE and px < r.end.x - 3 * World.TILE and p.global_position.y > r.position.y and p.global_position.y < r.end.y + World.TILE

func _process(delta: float) -> void:
	banner_t = maxf(banner_t - delta, 0.0)
	var p: Player = main.player
	if p == null:
		return
	if not sealed and not won and boss and p.state != Player.S.DEAD:
		if player_inside():
			seal()
	if sealed and p.state == Player.S.DEAD:
		unseal()
		if boss:
			boss.reset_fight()
	if tint_on and main.light_tint:
		var base: Color = main.light_tint.color
		if main.biome_grade:
			base = main.biome_grade.ungraded()
		base = base.lerp(tint, 1.0 - exp(-2.0 * delta))
		if main.biome_grade:
			main.biome_grade.commit_base(base)
		else:
			main.light_tint.color = base
	if sealed or banner_t > 0.0:
		bar.queue_redraw()

func seal_gates() -> void:
	for gx in [x0, x1]:
		for dy in range(1, gate_h + 1):
			world.set_arena_tile(Vector2i(gx, floor_y - dy), WorldGen.ICE)

func gates_closed() -> bool:
	return world.get_tile(Vector2i(x0, floor_y - 1)) != WorldGen.AIR and world.get_tile(Vector2i(x1, floor_y - 1)) != WorldGen.AIR

func seal() -> void:
	if boss == null:
		return
	sealed = true
	seal_gates()
	main.camera.lock_to(framing_point())
	boss.armed = true
	boss.gap_t = 1.4
	phase_tint(1)

func unseal() -> void:
	sealed = false
	for gx in [x0, x1]:
		for dy in range(1, gate_h + 1):
			var c := Vector2i(gx, floor_y - dy)
			if world.arena_tiles.has(c):
				world.set_tile(c, int(world.arena_tiles[c]))
				world.edits.erase(c)
				world.arena_tiles.erase(c)
	main.camera.unlock()
	tint_on = false

## "" if the chime armed (or rearmed) the fight, else why not.
func summon_from_chime() -> String:
	if not player_inside():
		return "Not in the Stillvault"
	if sealed and boss and not boss.is_dead():
		return "Already in a fight"
	if won or boss == null or boss.is_dead():
		if boss and is_instance_valid(boss):
			boss.queue_free()
			boss = null
		won = false
		hall["defeated"] = false
		_spawn_boss()
	seal()
	banner("THE CISTERN LOCKS", 2.5)
	return ""

func phase_tint(ph: int) -> void:
	var t: Dictionary = GameData.enemies.get("veilwick", {}).get("phase_tint", {})
	tint = Color(String(t.get(str(ph), "#dce6ee")))
	# keep every channel at or under 246
	tint = Color(RenderFX.ui_col(tint), 1.0)
	tint_on = true

func banner(text: String, secs: float) -> void:
	banner_text = text
	banner_t = secs

func _on_won() -> void:
	won = true
	hall["defeated"] = true
	unseal()
	if main.player and main.player.character and not main.player.character.bosses_beaten.has("veilwick"):
		main.player.character.bosses_beaten.append("veilwick")
	banner("THE CISTERN FALLS STILL", 4.0)

func _draw_ui() -> void:
	if sealed and boss and not boss.is_dead():
		var w := 240.0
		var x := (bar.size.x - w) * 0.5
		var y := 28.0
		bar.draw_rect(Rect2(x - 1, y - 1, w + 2, 6), Color(0, 0, 0, 0.7))
		bar.draw_rect(Rect2(x, y, w * clampf(boss.hp / boss.max_hp, 0.0, 1.0), 4), Color8(88, 128, 96))
		for g: float in [0.6, 0.3]:
			bar.draw_rect(Rect2(x + w * g, y - 1, 1, 6), Color8(200, 210, 190))
		var f := ThemeDB.fallback_font
		bar.draw_string(f, Vector2(x, y - 4), "The Veilwick", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color8(200, 216, 196))
	if banner_t > 0.0:
		var f2 := ThemeDB.fallback_font
		var a := clampf(banner_t / 0.5, 0.0, 1.0)
		bar.draw_string(f2, Vector2(0, 120), banner_text, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 16, Color(200.0 / 255.0, 216.0 / 255.0, 226.0 / 255.0, a))
