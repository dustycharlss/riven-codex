## Milestone 1 world overlay: Ore Pulse marks and the Stone Bridge tint. Unshaded, so cave darkness and torch light
## never change its colours, and drawn above DarkWalls (z 1) so buried ore reads. Steady: nothing pulses or flashes;
## it only redraws when its contents change.
class_name MilestoneFx
extends Node2D

const ORE_LINE := Color8(176, 146, 92)     # dim brass, well under 246
const ORE_FILL := Color(0.69, 0.57, 0.36, 0.22)
const BRIDGE_LINE := Color8(150, 140, 128)
const BRIDGE_FILL := Color(0.59, 0.55, 0.50, 0.18)
const BRIDGE_EDGE := Color8(96, 88, 82)
const Z := 3                                # above DarkWalls (1), below the hero (5)

var world: World
var ore: Array = []
var ore_t := 0.0
var _bridges: Array = []

static func of(w: World) -> MilestoneFx:
	var n := w.get_node_or_null("MilestoneFx") as MilestoneFx
	if n == null:
		n = MilestoneFx.new()
		n.name = "MilestoneFx"
		n.world = w
		w.add_child(n)
	return n

func _ready() -> void:
	z_index = Z
	var m := CanvasItemMaterial.new()
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = m
	set_process(false)
	if world:
		world.tile_changed.connect(_on_tile)

func _on_tile(c: Vector2i, _o: int, _n: int) -> void:
	if ore_t > 0.0 and c in ore:
		queue_redraw()

func show_ore(cells: Array, seconds: float) -> void:
	ore = cells.duplicate()
	ore_t = seconds if not ore.is_empty() else 0.0
	_wake()

func clear_ore() -> void:
	ore.clear()
	ore_t = 0.0
	queue_redraw()

func refresh_bridges() -> void:
	_bridges = _bridge_cells()
	_wake()

func _bridge_cells() -> Array:
	var out: Array = []
	for c: Vector2i in world.temp_tiles:
		if bool(world.temp_tiles[c].get("bridge", false)):
			out.append(c)
	return out

func _wake() -> void:
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	if ore_t > 0.0:
		ore_t -= delta
		if ore_t <= 0.0:
			clear_ore()
	if not _bridges.is_empty():
		var now := _bridge_cells()
		if now.size() != _bridges.size():
			_bridges = now
			queue_redraw()
	if ore_t <= 0.0 and _bridges.is_empty():
		set_process(false)

func _draw() -> void:
	for c: Vector2i in ore:
		if not UtilitySpells.is_ore(world.get_t_safe(c)):
			continue
		var r := Rect2(Vector2(c * World.TILE) + Vector2(2, 2), Vector2(World.TILE - 4, World.TILE - 4))
		draw_rect(r, ORE_FILL)
		draw_rect(r, ORE_LINE, false, 1.0)
	for b: Vector2i in _bridges:
		var rb := Rect2(Vector2(b * World.TILE), Vector2(World.TILE, World.TILE))
		draw_rect(rb, BRIDGE_FILL)
		draw_rect(Rect2(rb.position, Vector2(World.TILE, 2)), BRIDGE_LINE)
		draw_rect(rb.grow(-0.5), BRIDGE_EDGE, false, 1.0)
