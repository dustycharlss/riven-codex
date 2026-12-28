## Milestone 1: a prop inside an underground point of interest (Pois), or a loose spell page (the Embercantor's drop).
## Steady art only: the vault trap's telegraph is a fixed plate; stepping on it fills a bar that only grows, then the
## trap fires once.
class_name PoiProp
extends Node2D

const GROUP := "poi_props"
const ART := "res://assets/poi/"
const REACH := 40.0
const TRAP_ARM_S := 1.0
const TRAP_DAMAGE := 8.0
const TRAP_BAR := Color8(200, 120, 96)
const TRAP_BACK := Color8(30, 22, 30)

var kind := ""          # shrine | rescue | trap | decor | page
var art_id := ""
var cell := Vector2i.ZERO
var poi: Dictionary = {}
var world: World
var used := false
var page := ""          # kind "page": the card it holds
var trap_t := -1.0      # < 0 idle; 0..TRAP_ARM_S arming
var trap_fired := false
var _tex: Texture2D
var _tex2: Texture2D
var _npc: CreatureArt
var glow: Sprite2D   # optional _e mask (shrine gem, card pickup star), drawn unshaded

func _ready() -> void:
	add_to_group(GROUP)
	z_index = 2
	position = Vector2(cell * World.TILE)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	match kind:
		"shrine":
			_tex = HD.tex(ART + "shrine.png")
			_tex2 = HD.tex(ART + "shrine_used.png")
		"rescue":
			_tex = HD.tex(ART + "rescue_cage.png")
			_npc = CreatureArt.for_kind(TownNpcs.art_kind(Pois.RESCUE_KIND))
		"trap":
			_tex = HD.tex(ART + "trap_telegraph.png")
			_tex2 = HD.tex(ART + "trap_armed.png")
		"page":
			_tex = HD.tex(ART + "card_pickup.png")
		_:
			_tex = HD.tex(ART + art_id + ".png")
	set_physics_process(kind == "trap")
	var gp := ART + ("shrine.png" if kind == "shrine" else ("card_pickup.png" if kind == "page" else art_id + ".png"))
	if kind in ["shrine", "page", "decor"] and ResourceLoader.exists(RenderFX.emissive_path(gp)):
		glow = Sprite2D.new()
		glow.name = "Glow"
		glow.centered = false
		glow.position = Vector2(0, -World.TILE if kind == "shrine" else 0)
		glow.material = RenderFX.emissive_material()
		glow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		glow.set_meta("path", gp)
		add_child(glow)
		refresh_glow()

## The _e glow follows the render tier and the prop's state (a used shrine has no gem left).
func refresh_glow() -> void:
	if glow == null:
		return
	glow.texture = RenderFX.load_emissive(String(glow.get_meta("path")))
	glow.visible = glow.texture != null and not used
	glow.modulate = RenderFX.emissive_mod()

func rect() -> Rect2:
	var tall := kind in ["shrine", "rescue"]
	return Rect2(position - Vector2(0, World.TILE if tall else 0), Vector2(World.TILE, World.TILE * (2 if tall else 1)))

func covers(c: Vector2i) -> bool:
	return c == cell or (kind in ["shrine", "rescue"] and c == cell + Vector2i(0, -1))

func usable() -> bool:
	return kind in ["shrine", "rescue", "page"] and not used

func near(at: Vector2) -> bool:
	return usable() and rect().grow(REACH).has_point(at)

## Use the prop. Returns the message shown ("" if nothing happened).
func use(main: Node) -> String:
	if not usable():
		return ""
	var p: Player = main.player
	var msg := ""
	match kind:
		"shrine":
			var id := SpellLoot.roll_at("shrine", world, cell, p.character)
			SpellLoot.grant(main, id)
			page = id
			msg = "The shrine gives you a %s." % SpellLoot.page_name(id)
		"rescue":
			msg = "You freed the %s. They will look for a room at dawn." % TownNpcs.short_name(Pois.RESCUE_KIND)
		"page":
			SpellLoot.grant(main, page)
			msg = "You take the %s." % SpellLoot.page_name(page)
	used = true
	if not poi.is_empty():
		world.opened_chests[Pois.key_of(poi)] = true
	if kind == "page":
		world.opened_chests.erase(page_key(page, cell))
		remove_from_group(GROUP)
		queue_free()
	refresh_glow()
	queue_redraw()
	return msg

func _physics_process(delta: float) -> void:
	if trap_fired:
		set_physics_process(false)
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p == null:
		return
	var on := rect().intersects(p.hurtbox())
	if trap_t < 0.0:
		if on and p.state != Player.S.DEAD:
			trap_t = 0.0
			queue_redraw()
		return
	trap_t += delta
	if trap_t >= TRAP_ARM_S:
		trap_fired = true
		if rect().grow_individual(0, World.TILE, 0, 0).intersects(p.hurtbox()) and p.state != Player.S.DEAD:
			p.take_damage(TRAP_DAMAGE, Vector2(0, -120))
		queue_redraw()
		return
	queue_redraw()

func _draw() -> void:
	match kind:
		"shrine":
			var t := _tex2 if used else _tex
			if t:
				draw_texture(t, Vector2(0, -World.TILE))
		"rescue":
			if used:
				CreatureArt.clear_emissive(self)
				return
			if _npc:
				_npc.draw_frame(self, "idle", 0, Vector2(World.TILE * 0.5, World.TILE), -int(poi.get("dir", 1)), TownNpcs.tint_of(Pois.RESCUE_KIND))
			if _tex:
				draw_texture(_tex, Vector2(0, -World.TILE))
		"trap":
			var t2 := _tex2 if (trap_t >= 0.0 or trap_fired) else _tex
			if t2:
				draw_texture(t2, Vector2.ZERO)
			if trap_t >= 0.0 and not trap_fired:
				draw_rect(Rect2(2, 8, 28, 3), TRAP_BACK)
				draw_rect(Rect2(2, 8, roundf(28.0 * clampf(trap_t / TRAP_ARM_S, 0.0, 1.0)), 3), TRAP_BAR)
		_:
			if _tex:
				draw_texture(_tex, Vector2.ZERO)

## Spawn every prop of the world's rooms.
static func spawn_all(w: World) -> void:
	for n: Node in w.get_tree().get_nodes_in_group(GROUP):
		n.remove_from_group(GROUP)
		n.queue_free()
	for poi2: Dictionary in w.gen.pois:
		match String(poi2.kind):
			"cabin":
				make(w, "decor", poi2.mid, poi2, "cabin_crate")
			"shrine", "rescue":
				var pp := make(w, String(poi2.kind), poi2.cell, poi2)
				pp.used = Pois.done(w, poi2)
				pp.refresh_glow()
			"vault":
				for c: Vector2i in poi2.trap:
					make(w, "trap", c, poi2)
	for k: String in w.opened_chests.keys():   # a boss page not picked up yet
		if k.begins_with("page:"):
			var parts := k.split(":")
			var xy := parts[2].split(",")
			make(w, "page", Vector2i(int(xy[0]), int(xy[1]))).page = parts[1]

static func page_key(id: String, c: Vector2i) -> String:
	return "page:%s:%s" % [id, WorldChest.key_of(c)]

## Leave a spell page lying at `c` until the hero takes it (kept in the world save).
static func drop_page(w: World, id: String, c: Vector2i) -> PoiProp:
	for n: Node in w.get_tree().get_nodes_in_group(GROUP):
		var old := n as PoiProp
		if old.kind == "page":
			w.opened_chests.erase(page_key(old.page, old.cell))
			old.remove_from_group(GROUP)
			old.queue_free()
	w.opened_chests[page_key(id, c)] = true
	var pp := make(w, "page", c)
	pp.page = id
	return pp

static func make(w: World, k: String, c: Vector2i, p_poi: Dictionary = {}, art := "") -> PoiProp:
	var pp := PoiProp.new()
	pp.kind = k
	pp.cell = c
	pp.poi = p_poi
	pp.world = w
	pp.art_id = art
	w.add_child(pp)
	return pp

static func nearest(main: Node) -> PoiProp:
	var p: Player = main.player
	if p == null or not main.is_inside_tree():
		return null
	for n: Node in main.get_tree().get_nodes_in_group(GROUP):
		var pp := n as PoiProp
		if pp and not pp.is_queued_for_deletion() and pp.near(p.global_position):
			return pp
	return null
