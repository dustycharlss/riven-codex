## Giltstrand wiring: the Filament Spool, latches, tread plates, tock relays, hatches, wired lamps and doors,
## and Quillport / Ember Vent / spike traps (docs/design/WIRING.md). Nothing flashes; lamp fades take 250 ms.
class_name Wiring
extends RefCounted

const SHEET := "res://assets/house/wiring_32.png"
const FADE_S := 0.25
const TIMER_S := 2.0
const DART_SPEED := 220.0
const DART_LIFE := 0.7
const DART_DMG := 12.0
const VENT_DMG := 16.0
const VENT_S := 0.3
const SPIKE_DMG := 24.0
const STRAND_COL := Color("#c49c48")
const NAMES := {
	"filament_spool": "Filament Spool",
	"giltstrand": "Giltstrand",
	"latch": "Latch",
	"tread_plate": "Tread Plate",
	"tock_relay": "Tock Relay",
	"plank_hatch": "Plank Hatch",
	"quillport": "Quillport",
	"ember_vent": "Ember Vent",
}
const DEVICE_IDS := ["latch", "tread_plate", "tock_relay", "plank_hatch", "quillport", "ember_vent"]
const TOOL_IDS := ["filament_spool", "giltstrand"]
const TRAPS := ["spike_trap", "quillport", "ember_vent"]
const LIGHT_KINDS := ["wall_lantern", "torch_wall", "torch_ground", "torch_wall_left", "torch_wall_right", "candle"]
const _NEI := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

static func is_device(id: String) -> bool:
	return id in DEVICE_IDS

static func is_tool(id: String) -> bool:
	return id in TOOL_IDS

static func is_item(id: String) -> bool:
	return is_device(id) or is_tool(id)

static func is_hatch(id: String) -> bool:
	return id == "plank_hatch"

static func is_trap(id: String) -> bool:
	return id in TRAPS

static func is_light(id: String) -> bool:
	return id in LIGHT_KINDS or FurnitureSets.is_lamp(id)

static func is_sink(id: String) -> bool:
	return id.ends_with("_door") or is_hatch(id) or is_light(id) or is_trap(id)

static func name_of(id: String) -> String:
	return String(NAMES.get(id, id))

static func size_for(id: String) -> Vector2i:
	return Vector2i(2, 1) if is_hatch(id) else Vector2i(1, 1)

static func atlas_cell(id: String, state := "intact") -> Vector2i:
	match id:
		"latch":
			return Vector2i(1 if state == "open" else 0, 0)
		"tread_plate":
			return Vector2i(2, 0)
		"tock_relay":
			return Vector2i(4 if state == "open" else 3, 0)
		"plank_hatch":
			return Vector2i(2 if state == "open" else 0, 1)
		"quillport":
			return Vector2i(0, 2)
		"ember_vent":
			return Vector2i(2 if state == "open" else 1, 2)
		_:
			return Vector2i(-1, -1)

static func art_region(id: String, state := "intact") -> Array:
	var ac := atlas_cell(id, state)
	if ac.x < 0:
		return []
	var t: Texture2D = RaidPiece.strip(SHEET)
	if t == null:
		return []
	var T := World.TILE
	var sz := size_for(id)
	return [t, Rect2(ac.x * T, ac.y * T, sz.x * T, sz.y * T)]

static func _raids(p) -> RaidDirector:
	if p == null:
		return null
	var n: Node = p.get_parent()
	if n and n.get("raids"):
		return n.raids as RaidDirector
	return null

static func try_use(p, c: Vector2i) -> String:
	if p == null or p.world == null:
		return "Nothing to place"
	var id := String(p.selected_item)
	if is_device(id):
		var rd := _raids(p)
		if rd == null:
			return "Nothing to place"
		return rd.place_kit(id, c, p.inventory)
	if not is_tool(id):
		return "Nothing to place"
	var w: World = p.world
	if c.x < 0 or c.y < 0 or c.x >= w.gen.width or c.y >= w.gen.height:
		return "Blocked"
	if w.strands.has(c):
		w.strands.erase(c)
		p.add_item("giltstrand", 1)
		if p.has_method("pack"):
			p.pack()
		_redraw(w)
		if Sfx.play("ui_click") < 0:
			pass
		return ""
	if int(p.inventory.get("giltstrand", 0)) <= 0:
		return "Need Giltstrand"
	w.strands[c] = true
	p.inventory["giltstrand"] = int(p.inventory.get("giltstrand", 0)) - 1
	if int(p.inventory["giltstrand"]) <= 0:
		p.inventory.erase("giltstrand")
	if p.has_method("pack"):
		p.pack()
	_redraw(w)
	if Sfx.play("pack_place") < 0:
		Sfx.play("ui_click")
	return ""

static func _redraw(w: World) -> void:
	if w and w.has_meta("strand_view"):
		var v: Variant = w.get_meta("strand_view")
		if v is CanvasItem:
			(v as CanvasItem).queue_redraw()

static func ensure_view(w: World) -> void:
	if w == null or w.has_meta("strand_view"):
		return
	var v := StrandView.new()
	v.world = w
	v.z_index = 8
	v.name = "StrandView"
	w.add_child(v)
	w.set_meta("strand_view", v)

static func show_strands(p) -> bool:
	if p == null:
		return false
	var id := String(p.selected_item)
	return is_item(id) or id == "spike_trap"

## Flood giltstrand from a piece and return every connected sink (each once).
static func pulse(rd: RaidDirector, src: RaidPiece) -> int:
	if rd == null or src == null or rd.world == null:
		return 0
	var cells := _flood(rd.world, _foot_and_adj(src))
	var n := 0
	for pc: RaidPiece in rd.all_pieces():
		if pc == null or pc.removed or pc == src or not is_sink(pc.kind):
			continue
		if _touches(pc, cells):
			_apply_sink(rd, pc)
			n += 1
	return n

static func _foot_and_adj(pc: RaidPiece) -> Array:
	var out: Array = []
	var seen := {}
	for dx in pc.size_tiles.x:
		for dy in pc.size_tiles.y:
			var c := pc.cell + Vector2i(dx, -dy)
			if not seen.has(c):
				seen[c] = true
				out.append(c)
			for d: Vector2i in _NEI:
				var n := c + d
				if not seen.has(n):
					seen[n] = true
					out.append(n)
	return out

static func _flood(w: World, starts: Array) -> Dictionary:
	var cells := {}
	var q: Array = []
	for s: Vector2i in starts:
		if w.strands.has(s) and not cells.has(s):
			cells[s] = true
			q.append(s)
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		for d: Vector2i in _NEI:
			var n := c + d
			if w.strands.has(n) and not cells.has(n):
				cells[n] = true
				q.append(n)
	return cells

static func _touches(pc: RaidPiece, cells: Dictionary) -> bool:
	for c: Vector2i in _foot_and_adj(pc):
		if cells.has(c):
			return true
	return false

static func _apply_sink(rd: RaidDirector, pc: RaidPiece) -> void:
	if pc.is_door() or is_hatch(pc.kind):
		pc.is_open = not pc.is_open
		pc._update_collision()
		pc.queue_redraw()
		Sfx.play("ui_click")
		return
	if is_light(pc.kind):
		pc.lit = not pc.lit
		pc.queue_redraw()
		return
	if pc.kind == "spike_trap":
		if pc.rearm_t <= 0.0 and pc.spike_t < 0.0 and pc.hp > 0.0:
			pc.spike_t = 0.0
			if pc.has_meta("hit_done"):
				pc.remove_meta("hit_done")
			pc._sfx("trigger")
		return
	if pc.kind == "quillport":
		_fire_dart(rd, pc)
		return
	if pc.kind == "ember_vent":
		pc.pulse_t = VENT_S
		pc.queue_redraw()
		_hit_vent(rd, pc)

static func _fire_dart(rd: RaidDirector, pc: RaidPiece) -> void:
	if rd.main == null:
		return
	var d := WireDart.new()
	d.setup(rd, pc.rect().get_center() + Vector2(float(pc.facing) * 16.0, -8.0), pc.facing)
	rd.main.add_child(d)
	Sfx.play("ui_click")

static func _hit_vent(rd: RaidDirector, pc: RaidPiece) -> void:
	var r := pc.rect()
	var cone := Rect2(r.get_center() + Vector2(0.0 if pc.facing < 0 else 0.0, -20.0), Vector2(64, 32))
	if pc.facing < 0:
		cone.position.x -= 64.0
	else:
		cone.position.x += 4.0
	_hurt_in(rd, cone, VENT_DMG)
	Sfx.play("ui_click")

static func is_townsfolk(n: Node) -> bool:
	return n != null and n.is_in_group("traders")

static func _hurt_in(rd: RaidDirector, area: Rect2, dmg: float) -> void:
	if rd == null or rd.main == null:
		return
	var tree: SceneTree = rd.main.get_tree()
	var p: Player = rd.main.player
	if p and p.state != Player.S.DEAD and p.hurtbox().intersects(area):
		p.take_damage(dmg, Vector2(0, -80))
	for e: Node in tree.get_nodes_in_group("enemies"):
		if e is Enemy and not (e as Enemy).is_dead() and (e as Enemy).hurtbox().intersects(area):
			(e as Enemy).take_hit(dmg, Vector2.ZERO, {})
	# townsfolk are never hit

static func tick(main: Node, delta: float) -> void:
	if main == null or main.get("raids") == null:
		return
	var rd: RaidDirector = main.raids
	ensure_view(main.world)
	_redraw(main.world)
	for pc in rd.all_pieces():
		if pc == null or not is_instance_valid(pc) or pc.removed:
			continue
		if is_light(pc.kind):
			_tick_light(pc, delta)
		if pc.kind == "tock_relay" and pc.timer_on:
			pc.pulse_t += delta
			if pc.pulse_t >= TIMER_S:
				pc.pulse_t -= TIMER_S
				pulse(rd, pc)
			pc.queue_redraw()
		if pc.kind == "tread_plate":
			_tick_plate(rd, pc, main)
		if pc.kind == "spike_trap":
			_tick_spike(rd, pc, delta)
		if pc.kind == "ember_vent" and pc.pulse_t > 0.0:
			pc.pulse_t = maxf(pc.pulse_t - delta, 0.0)
			pc.queue_redraw()

static func sync_light(pc: RaidPiece) -> void:
	_tick_light(pc, 0.0)

static func _tick_light(pc: RaidPiece, delta: float) -> void:
	var goal := 1.0 if pc.lit else 0.0
	if absf(pc.light_blend - goal) < 0.001:
		pc.light_blend = goal
	else:
		var step := delta / FADE_S
		if pc.light_blend < goal:
			pc.light_blend = minf(pc.light_blend + step, goal)
		else:
			pc.light_blend = maxf(pc.light_blend - step, goal)
	for l: Node in pc.get_children():
		if l is PointLight2D:
			Lights.apply_energy(l as PointLight2D)
			(l as PointLight2D).enabled = pc.light_blend > 0.01 and not bool(l.get_meta("culled", false))
			for halo: Node in l.get_children():
				if halo is Sprite2D and halo.is_in_group("soft_bloom_halos"):
					RenderFX.apply_soft_halo(halo as Sprite2D)
			for h: Node in l.get_children():
				if h is CanvasItem:
					(h as CanvasItem).modulate.a = pc.light_blend

static func _tick_plate(rd: RaidDirector, pc: RaidPiece, main: Node) -> void:
	var down := false
	var r := pc.rect()
	var p: Player = main.player
	if p and p.state != Player.S.DEAD and p.hurtbox().intersects(r):
		down = true
	if not down and main.get_tree():
		for e: Node in main.get_tree().get_nodes_in_group("enemies"):
			if e is Enemy and not (e as Enemy).is_dead() and (e as Enemy).hurtbox().intersects(r):
				down = true
				break
		if not down:
			for t: Node in main.get_tree().get_nodes_in_group("traders"):
				if t is Node2D and (t as Node2D).global_position.distance_to(r.get_center()) < 20.0:
					down = true
					break
	var was := bool(pc.pressed)
	pc.pressed = down
	if down and not was:
		pulse(rd, pc)
	if was != down:
		pc.queue_redraw()

static func _tick_spike(rd: RaidDirector, pc: RaidPiece, delta: float) -> void:
	if pc.hp <= 0.0:
		return
	pc.rearm_t = maxf(pc.rearm_t - delta, 0.0)
	if pc.spike_t < 0.0:
		return
	pc.spike_t += delta
	var fr := pc.spike_frame()
	if fr >= 2 and fr <= 3 and not pc.has_meta("hit_done"):
		pc.set_meta("hit_done", true)
		var eff: Dictionary = pc.def.get("effect", {}) if pc.def.get("effect") is Dictionary else {}
		_hurt_in(rd, pc.rect(), float(eff.get("damage", SPIKE_DMG)))
	if pc.spike_t >= pc._spike_len():
		pc.spike_t = -1.0
		if pc.has_meta("hit_done"):
			pc.remove_meta("hit_done")
		pc.rearm_t = float((pc.def.get("effect", {}) as Dictionary).get("rearm_s", 2.0)) if pc.def.get("effect") is Dictionary else 2.0
	pc.queue_redraw()

## A short gilt dart. Never hurts townsfolk. No flash.
class WireDart extends Node2D:
	var vel := Vector2.ZERO
	var life := DART_LIFE
	var rd: RaidDirector
	var hit := false

	func setup(p_rd: RaidDirector, at: Vector2, facing: int) -> void:
		rd = p_rd
		position = at
		vel = Vector2(DART_SPEED * float(facing), 0.0)
		z_index = 6
		name = "WireDart"

	func _process(delta: float) -> void:
		position += vel * delta
		life -= delta
		if not hit and rd:
			var box := Rect2(global_position - Vector2(6, 3), Vector2(12, 6))
			var tree := get_tree()
			if tree:
				var p: Player = rd.main.player if rd.main else null
				if p and p.state != Player.S.DEAD and p.hurtbox().intersects(box):
					p.take_damage(DART_DMG, Vector2(signf(vel.x) * 80.0, -60.0))
					hit = true
				else:
					for e: Node in tree.get_nodes_in_group("enemies"):
						if e is Enemy and not (e as Enemy).is_dead() and (e as Enemy).hurtbox().intersects(box):
							(e as Enemy).take_hit(DART_DMG, Vector2(signf(vel.x) * 40.0, 0.0), {})
							hit = true
							break
		if hit or life <= 0.0:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2(-5, -1.5), Vector2(10, 3)), Color("#c4a070"))
		draw_rect(Rect2(Vector2(3 if vel.x >= 0.0 else -6, -1.0), Vector2(3, 2)), Color("#8a7a60"))

## Giltstrand overlay: only drawn while a wiring item is in hand. Steady gilt, no pulse.
class StrandView extends Node2D:
	var world: World

	func _ready() -> void:
		z_index = 8

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if world == null:
			return
		var main := get_tree().get_first_node_in_group("main") if is_inside_tree() else null
		var p = main.get("player") if main else null
		if not Wiring.show_strands(p):
			return
		var T := World.TILE
		var col := STRAND_COL
		col.a = 0.9
		for c: Vector2i in world.strands.keys():
			var mid := Vector2(c.x * T + T * 0.5, c.y * T + T * 0.5)
			draw_circle(mid, 2.5, col)
			for d: Vector2i in Wiring._NEI:
				var n := c + d
				if world.strands.has(n) and (n.x > c.x or n.y > c.y):
					var mid2 := Vector2(n.x * T + T * 0.5, n.y * T + T * 0.5)
					draw_line(mid, mid2, col, 2.0)
