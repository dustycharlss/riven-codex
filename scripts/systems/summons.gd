class_name Summons
extends RefCounted
## Summon staves and the minion roost (docs/design/SUMMONS.md).
## Base slots plus gear, hard-capped. Minions orbit, then dash at a foe. They never strike townsfolk.

const BASE_SLOTS := 1
const HARD_CAP := 4
const PARTICLE_CAP := 12
const COOLDOWN := 1.2
const ORBIT_SPEED := 90.0
const ACQUIRE := 110.0
const DASH_GAP := 1.15

static var _data: Dictionary = {}
static var particles: Array = []   # {at, vel, col, t, life}
static var _cd := {}               # player instance_id -> remaining cooldown


static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open("res://data/summons.json", FileAccess.READ)
		if f:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_data = parsed
	return _data


static func staves() -> Dictionary:
	return data().get("staves", {})


static func minions() -> Dictionary:
	return data().get("minions", {})


static func is_staff(id: String) -> bool:
	return staves().has(id)


static func def(id: String) -> Dictionary:
	return staves().get(id, {})


static func minion_def(kind: String) -> Dictionary:
	return minions().get(kind, {})


static func name_of(id: String) -> String:
	if staves().has(id):
		return String(staves()[id].get("name", id))
	if minions().has(id):
		return String(minions()[id].get("name", id))
	return id.replace("_", " ").capitalize()


static func minion_of(staff_id: String) -> String:
	return String(def(staff_id).get("minion", ""))


static func station(id: String) -> String:
	return String(def(id).get("station", "bench"))


static func recipes_at(st: String) -> Array:
	var out: Array = []
	for id: String in staves():
		var s := station(id)
		if s == "found" or (def(id).get("craft", {}) as Dictionary).is_empty():
			continue
		if (st == "anvil" and s == "anvil") or (st == "kiln" and s == "kiln") or (st == "bench" and s in ["hand", "bench"]) or (st == "hand" and s == "hand"):
			out.append(id)
	return out


static func cost_text(id: String) -> String:
	var parts: Array = []
	var c: Dictionary = def(id).get("craft", {})
	for k: String in c:
		parts.append("%d %s" % [int(c[k]), Gulth.label(k)])
	return ", ".join(parts)


static func why_not(main: Node, id: String, st: String) -> String:
	if not is_staff(id):
		return "Unknown staff"
	var need := station(id)
	if need == "found":
		return "Found, not crafted"
	if need == "anvil" and st != "anvil":
		return "Needs the Tinker's Anvil"
	if need == "kiln" and st != "kiln":
		return "Needs the Emberkiln"
	if need == "bench" and st == "hand":
		return "Needs a bench"
	var inv: Dictionary = main.player.inventory
	var craft: Dictionary = def(id).get("craft", {})
	for k: String in craft:
		if int(inv.get(k, 0)) < int(craft[k]):
			return "Need %d %s" % [int(craft[k]), Gulth.label(k)]
	return ""


static func craft(main: Node, id: String, st: String) -> String:
	var why := why_not(main, id, st)
	if why != "":
		return why
	var inv: Dictionary = main.player.inventory
	var craft: Dictionary = def(id).get("craft", {})
	for k: String in craft:
		inv[k] = int(inv[k]) - int(craft[k])
		if int(inv[k]) <= 0:
			inv.erase(k)
	main.player.add_item(id, 1)
	Achievements.bump(main, "crafts")
	return ""


static func slot_cap(p: Player) -> int:
	if p == null:
		return BASE_SLOTS
	var n := BASE_SLOTS + int(p.g("minion_slots"))
	return clampi(n, 1, HARD_CAP)


static func live(p: Player) -> Array:
	var out: Array = []
	if p == null or not p.is_inside_tree():
		return out
	var tree := p.get_tree()
	if tree == null:
		return out
	for n: Node in tree.get_nodes_in_group("minions"):
		if n is Minion and is_instance_valid(n) and (n as Minion).owner_player == p and not (n as Minion).dead:
			out.append(n)
	return out


static func try_use(p: Player) -> bool:
	if p == null:
		return false
	var id := String(p.selected_item)
	if not is_staff(id) or int(p.inventory.get(id, 0)) <= 0:
		return false
	var key := p.get_instance_id()
	if float(_cd.get(key, 0.0)) > 0.0:
		p.farm_note = "The staff is still settling."
		return true
	var cap := slot_cap(p)
	if live(p).size() >= cap:
		p.farm_note = "The roost is full."
		return true
	var kind := minion_of(id)
	if kind == "" or not minions().has(kind):
		return false
	var m := Minion.new()
	m.kind = kind
	m.owner_player = p
	m.world = p.world
	var nlive := live(p).size()
	m.orbit_angle = TAU * float(nlive) / float(maxi(cap, 1))
	var parent: Node = p.get_parent()
	if parent == null:
		p.add_child(m)
	else:
		parent.add_child(m)
	m.global_position = p.global_position + Vector2(-18.0 * float(p.facing), -4.0)
	_cd[key] = float(data().get("summon_cooldown", COOLDOWN))
	p.farm_note = "%s joins you." % name_of(kind)
	if Sfx.play("ui_click") < 0:
		Sfx.play("pack_pickup")
	return true


static func tick(p: Player, dt: float) -> void:
	if p == null:
		return
	var key := p.get_instance_id()
	if _cd.has(key):
		_cd[key] = maxf(float(_cd[key]) - dt, 0.0)
	tick_particles(dt)


static func spark(at: Vector2, col: Color) -> void:
	if particles.size() >= int(data().get("particle_cap", PARTICLE_CAP)):
		particles.pop_front()
	particles.append({
		"at": at,
		"vel": Vector2(randf_range(-18.0, 18.0), randf_range(-28.0, -8.0)),
		"col": Color(minf(col.r, 246.0 / 255.0), minf(col.g, 246.0 / 255.0), minf(col.b, 246.0 / 255.0), 0.9),
		"t": 0.0,
		"life": 0.28,
	})


static func tick_particles(dt: float) -> void:
	var i := 0
	while i < particles.size():
		var rec: Dictionary = particles[i]
		rec["t"] = float(rec.get("t", 0.0)) + dt
		rec["at"] = rec["at"] + rec["vel"] * dt
		rec["vel"] = rec["vel"] + Vector2(0, 80.0) * dt
		particles[i] = rec
		if float(rec["t"]) >= float(rec.get("life", 0.28)):
			particles.remove_at(i)
		else:
			i += 1


static func draw_particles(ci: CanvasItem) -> void:
	if ci == null:
		return
	for rec: Dictionary in particles:
		var life := maxf(float(rec.get("life", 0.28)), 0.001)
		var a := 1.0 - clampf(float(rec.get("t", 0.0)) / life, 0.0, 1.0)
		var col: Color = rec.get("col", Color(0.7, 0.6, 0.4))
		col.a = 0.85 * a
		var at: Vector2 = rec["at"]
		var loc: Vector2 = ci.to_local(at) if ci.is_inside_tree() else at
		ci.draw_rect(Rect2(loc - Vector2(1, 1), Vector2(3, 3)), col)


## Stress scenario helper: fill the roost with `kind` up to the cap (no cooldown).
static func fill_roost(p: Player, kind := "ashward") -> int:
	if p == null:
		return 0
	var n := 0
	while live(p).size() < slot_cap(p):
		if not minions().has(kind):
			break
		var m := Minion.new()
		m.kind = kind
		m.owner_player = p
		m.world = p.world
		m.orbit_angle = TAU * float(live(p).size()) / float(maxi(slot_cap(p), 1))
		var parent: Node = p.get_parent()
		if parent:
			parent.add_child(m)
		else:
			p.add_child(m)
		m.global_position = p.global_position + Vector2(-16.0, 0)
		n += 1
		if n > HARD_CAP:
			break
	return n
