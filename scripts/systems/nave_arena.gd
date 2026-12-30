## Embercantor nave controller: spawns the boss, seals the gates when the player walks in, frames the
## arena with a FIXED camera (no follow, no zoom — the nave is sized in tiles to fit one screen), resets
## on player death, and opens up on victory. Boss HP bar + banner on its own CanvasLayer.
class_name NaveArena
extends Node

var main: Node
var world: World
var nave: Dictionary = {}
var boss: Boss
var sealed := false
var won := false
var x0 := 0
var x1 := 0
var floor_y := 0
var clear := 12
var gate_h := 4
var ui: CanvasLayer
var bar: Control
var banner_text := ""
var banner_t := 0.0
var base_tint := Color(0.92, 0.86, 0.84)
var tint_on := false
var tint := Color.WHITE
var reward := ""   # where the Downbeat copy went: "deck" | "collection" | "chest"
var page_drop := ""   # Milestone 1: the rare / utility page left on the nave floor

func setup(p_main: Node, p_world: World, p_nave: Dictionary) -> void:
	main = p_main
	world = p_world
	nave = p_nave
	x0 = int(nave.x0)
	x1 = int(nave.x1)
	floor_y = int(nave.floor_y)
	clear = int(nave.get("clear", 12))
	gate_h = int(nave.get("gate_h", 4))
	won = bool(nave.get("defeated", false))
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
	boss = Boss.new()
	boss.world = world
	boss.arena = self
	boss.rng.seed = int(nave.x0) * 31 + 7
	var st := world.gen.settings
	boss.hp_mult = st.tier_hp_mult()
	boss.damage_mult = st.tier_damage_mult()
	var cx := center_px().x
	boss.home_x = cx
	boss.band_px = float(ArenaSpec.for_tile(World.TILE).get("band_tiles", 20)) * World.TILE
	main.add_child(boss)
	boss.global_position = Vector2(cx, floor_y * World.TILE - boss.SIZE.y * 0.5)
	boss.defeated.connect(_on_won)

## Interior (between the walls, floor to ceiling) in world px.
func interior_rect() -> Rect2:
	return Rect2(Vector2((x0 + 1) * World.TILE, (floor_y - clear) * World.TILE), Vector2((x1 - x0 - 1) * World.TILE, clear * World.TILE))

## Horizontal centre of the nave; y = interior middle (used for the boss's home band).
func center_px() -> Vector2:
	return Vector2((x0 + x1 + 1) * 0.5 * World.TILE, (floor_y - clear * 0.5) * World.TILE)

## Fixed camera point: nave centred horizontally, floor at `floor_screen_y` (~304 of 360) so jump
## tells and floor lines sit above the card hand. Tile-size agnostic (all from ArenaSpec + World.TILE).
func framing_point() -> Vector2:
	var a: Dictionary = GameData.enemies.get("embercantor", {}).get("arena", {})
	var fsy := float(a.get("floor_screen_y", 304))
	var v := ArenaSpec.view_px()
	return Vector2(center_px().x, floor_y * World.TILE - (fsy - v.y * 0.5))


func player_inside() -> bool:
	var p: Player = main.player
	if p == null:
		return false
	var r := interior_rect()
	var px := p.global_position.x
	return px > r.position.x + 3 * World.TILE and px < r.end.x - 3 * World.TILE and p.global_position.y > r.position.y and p.global_position.y < r.end.y + World.TILE

## "" if the chime armed (or rearmed) the Embercantor, else why not.
func summon_from_chime() -> String:
	if not player_inside():
		return "Not in the nave"
	if sealed and boss and not boss.is_dead():
		return "Already in a fight"
	if won or boss == null or boss.is_dead():
		if boss and is_instance_valid(boss):
			boss.queue_free()
			boss = null
		won = false
		nave["defeated"] = false
		_spawn_boss()
	seal()
	banner("THE NAVE SEALS", 2.5)
	return ""

func _process(delta: float) -> void:
	banner_t = maxf(banner_t - delta, 0.0)
	var p: Player = main.player
	if p == null:
		return
	if not sealed and not won and boss and p.state != Player.S.DEAD:
		var r := interior_rect()
		var px := p.global_position.x
		if px > r.position.x + 3 * World.TILE and px < r.end.x - 3 * World.TILE and p.global_position.y > r.position.y and p.global_position.y < r.end.y + World.TILE:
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
			main.light_tint.color = base   # ~1.5 s, no cut
	if sealed or banner_t > 0.0:
		bar.queue_redraw()

func seal_gates() -> void:
	for gx in [x0, x1]:
		for dy in range(1, gate_h + 1):
			world.set_arena_tile(Vector2i(gx, floor_y - dy), WorldGen.CUTSTONE)
	if boss:
		for i in boss.columns.size():
			if boss.columns[i].state in ["up", "cracking"]:
				boss._set_column_tiles(i, true)

func gates_closed() -> bool:
	return world.get_tile(Vector2i(x0, floor_y - 1)) != WorldGen.AIR and world.get_tile(Vector2i(x1, floor_y - 1)) != WorldGen.AIR

func seal() -> void:
	sealed = true
	seal_gates()
	main.camera.lock_to(framing_point())
	boss.armed = true
	boss.gap_t = 1.4
	Sfx.play("boss_embercantor_intro")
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

func phase_tint(ph: int) -> void:
	var t: Dictionary = GameData.enemies.get("embercantor", {}).get("phase_tint", {})
	tint = Color(String(t.get(str(ph), "#ffffff")))
	tint_on = true

func banner(text: String, secs: float) -> void:
	banner_text = text
	banner_t = secs

func _on_won() -> void:
	won = true
	nave["defeated"] = true
	unseal()
	reward = ""
	if main.player and main.player.character and not main.player.character.bosses_beaten.has("embercantor"):
		main.player.character.bosses_beaten.append("embercantor")   # the third trinket slot opens (Gear)
	if main.player and main.player.character and not main.player.character.collection.has("downbeat"):
		reward = Unlocks.grant_card(main, "downbeat")   # collection + deck (< 100), else the house chest
	page_drop = ""
	if main.player and main.player.character and world:
		var at := Vector2i(int(nave.get("center_x", 0)), int(nave.get("floor_y", floor_y)) - 1)
		page_drop = SpellLoot.roll_at("embercantor", world, at, main.player.character)
		if page_drop != "":
			PoiProp.drop_page(world, page_drop, at)
	banner("THE NAVE FALLS QUIET" if reward == "" else "THE NAVE FALLS QUIET  ·  DOWNBEAT LEARNED", 4.0)

func _draw_ui() -> void:
	if sealed and boss and not boss.is_dead():
		var w := 240.0
		var x := (bar.size.x - w) * 0.5
		var y := 28.0
		bar.draw_rect(Rect2(x - 1, y - 1, w + 2, 6), Color(0, 0, 0, 0.7))
		bar.draw_rect(Rect2(x, y, w * clampf(boss.hp / boss.max_hp, 0.0, 1.0), 4), Color("#e0784a"))
		for g: float in [0.6, 0.3]:   # phase gates
			bar.draw_rect(Rect2(x + w * g, y - 1, 1, 6), Color(1, 1, 1, 0.6))
		var f := ThemeDB.fallback_font
		bar.draw_string(f, Vector2(x, y - 4), "The Embercantor", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.965, 0.868, 0.772))   # capped at 246 (hue kept)
	if banner_t > 0.0:
		var f2 := ThemeDB.fallback_font
		var a := clampf(banner_t / 0.5, 0.0, 1.0)
		bar.draw_string(f2, Vector2(0, 120), banner_text, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 16, Color(0.965, 0.897, 0.675, a))   # capped at 246 (hue kept)
