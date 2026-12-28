## Milestone 2: the open-world fight for a chime-called boss (Rootwarden, Lodekeeper). Nothing is carved into the
## world, so every save version can host it. The fight ends on the boss's death, the hero's fall, or the hero leaving.
class_name FieldArena
extends Node

const BOSSES := {
	"rootwarden": {"start": "THE ROOTS WAKE", "won": "THE ROOTWARDEN IS FELLED", "bar": Color("#e0a040")},
	"lodekeeper": {"start": "THE LODES ANSWER", "won": "THE LODEKEEPER FALLS", "bar": Color("#50c8c0")},
}
const LEASH := 900.0
const SURFACE_TILES := 8
const DEEP_SHARE := 0.45

var main: Node
var world: World
var kind := ""
var sealed := false
var won := false
var boss: FieldBoss
var ui: CanvasLayer
var bar: Control
var banner_text := ""
var banner_t := 0.0
var tint := Color.WHITE
var tint_on := false
var calls := 0

func setup(p_main: Node, p_world: World) -> void:
	main = p_main
	world = p_world
	ui = HD.layer(CanvasLayer.new())
	ui.layer = 6
	add_child(ui)
	bar = Control.new()
	bar.size = HD.view_size(get_viewport())   # old 640x360 units inside the scaled layer
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(_draw_ui)
	ui.add_child(bar)

## "" when `p_kind` may be called at world position `at`, else why not.
static func where_not(w: World, p_kind: String, at: Vector2) -> String:
	var c := World.to_cell(at)
	var x := clampi(c.x, 0, w.gen.width - 1)
	var surf := int(w.gen.surface[x])
	if p_kind == "rootwarden":
		if w.gen.biome_at(x) != WorldGen.Biome.ASHWOOD:
			return "Use in the Ashwood"
		if absi(c.y - surf) > SURFACE_TILES:
			return "Use on the Ashwood surface"
		return ""
	if c.y < deep_row(w, x):
		return "Use in the deep caves"
	return ""

static func deep_row(w: World, x: int) -> int:
	var surf := int(w.gen.surface[clampi(x, 0, w.gen.width - 1)])
	return surf + int((w.gen.height - surf) * DEEP_SHARE)

## A floor cell (the air cell above the ground) near the hero with room for the boss, or Vector2i(-1, -1).
static func find_spot(w: World, at: Vector2, facing: int) -> Vector2i:
	var pc := World.to_cell(at)
	var best := Vector2i(-1, -1)
	var best_s := -1e9
	for d in [3, 4, 5, 2, 6, 7]:
		for side in [facing, -facing]:
			var x: int = pc.x + d * side
			if x < 3 or x > w.gen.width - 4:
				continue
			for dy in range(-3, 4):
				var c := Vector2i(x, pc.y + dy)
				if w.is_solid_cell(c) or not w.is_solid_cell(c + Vector2i(0, 1)):
					continue
				var room := 0
				for ox in range(-1, 2):
					for oy in 4:
						if not w.is_solid_cell(c + Vector2i(ox, -oy)):
							room += 1
				var s := room * 10.0 - absi(dy) * 4.0 - absi(d - 4) * 2.0 + (3.0 if side == facing else 0.0)
				if s > best_s:
					best_s = s
					best = c
	return best

func summon_from_chime(p_kind: String) -> String:
	var p: Player = main.player
	if p == null or p.state == Player.S.DEAD:
		return "Not now"
	if sealed:
		return "Already in a fight"
	for a: Variant in [main.arena, main.cistern, main.vault]:
		if a != null and a.sealed:
			return "Already in a fight"
	if main.raids and main.raids.state == "active":
		return "Not during a raid"
	if p_kind == "lodekeeper" and not BossSummons.beaten(p.character, "embercantor"):
		return "The Embercantor must fall first"
	var why := where_not(world, p_kind, p.global_position)
	if why != "":
		return why
	var spot := find_spot(world, p.global_position, p.facing)
	if spot.x < 0:
		return "No room for it here"
	start(p_kind, spot)
	return ""

func start(p_kind: String, spot: Vector2i) -> void:
	clear_boss()
	kind = p_kind
	won = false
	calls += 1
	if kind == "rootwarden":
		boss = Rootwarden.new()
	else:
		boss = Lodekeeper.new()
	boss.world = world
	boss.arena = self
	boss.rng.seed = world.gen.settings.stream_seed("field_" + kind) + spot.x * 31 + spot.y * 17 + calls
	var st := world.gen.settings
	boss.hp_mult = st.tier_hp_mult()
	boss.damage_mult = st.tier_damage_mult()
	var cx := (spot.x + 0.5) * World.TILE
	boss.home_x = cx
	boss.band_px = 12.0 * World.TILE
	main.add_child(boss)
	boss.global_position = Vector2(cx, (spot.y + 1) * World.TILE - boss.SIZE.y * 0.5)
	boss.facing = 1 if main.player.global_position.x >= cx else -1
	boss.defeated.connect(_on_won)
	boss.armed = true
	boss.gap_t = 1.6
	sealed = true
	phase_tint(1)
	banner(String(BOSSES[kind].start), 2.5)

func clear_boss() -> void:
	if boss and is_instance_valid(boss):
		boss.remove_from_group("enemies")
		boss.remove_from_group("boss")
		boss.queue_free()
	boss = null

func _process(delta: float) -> void:
	var was := banner_t
	banner_t = maxf(banner_t - delta, 0.0)
	var p: Player = main.player
	if sealed and p:
		if boss == null or not is_instance_valid(boss):
			sealed = false
			tint_on = false
		elif p.state == Player.S.DEAD or p.global_position.distance_to(boss.global_position) > LEASH:
			end_fight()
			banner("THE CHIME FALLS SILENT", 2.5)
	if sealed or banner_t > 0.0 or was > 0.0:
		bar.queue_redraw()

func end_fight() -> void:
	sealed = false
	tint_on = false
	clear_boss()
	bar.queue_redraw()

func phase_tint(ph: int) -> void:
	var t: Dictionary = GameData.enemies.get(kind, {}).get("phase_tint", {})
	tint = Color(RenderFX.ui_col(Color(String(t.get(str(ph), "#ffffff")))), 1.0)
	tint_on = true

func banner(text: String, secs: float) -> void:
	banner_text = text
	banner_t = secs

func _on_won() -> void:
	won = true
	sealed = false
	tint_on = false
	var ch: CharacterData = main.player.character if main.player else null
	if ch and not ch.bosses_beaten.has(kind):
		ch.bosses_beaten.append(kind)
	var txt := String(BOSSES[kind].won)
	if boss and boss.page_drop != "":
		txt += "  ·  A PAGE FALLS"
	banner(txt, 4.0)

func _draw_ui() -> void:
	var f := ThemeDB.fallback_font
	if sealed and boss and is_instance_valid(boss) and not boss.is_dead():
		var w := 240.0
		var x := (bar.size.x - w) * 0.5
		var y := 84.0   # under the hotbar
		bar.draw_rect(Rect2(x - 1, y - 1, w + 2, 6), Color(0, 0, 0, 0.7))
		bar.draw_rect(Rect2(x, y, w * clampf(boss.hp / boss.max_hp, 0.0, 1.0), 4), RenderFX.ui_col(BOSSES[kind].bar))
		for g: float in [0.6, 0.3]:
			bar.draw_rect(Rect2(x + w * g, y - 1, 1, 6), Color8(230, 220, 200))
		bar.draw_string(f, Vector2(x, y - 4), Achievements.kind_name(kind), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, RenderFX.ui_col(Color8(240, 230, 210)))
	if banner_t > 0.0:
		var a := clampf(banner_t / 0.5, 0.0, 1.0)
		bar.draw_string(f, Vector2(0, 110), banner_text, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 16, Color(RenderFX.ui_col(Color8(240, 228, 200)), a))
