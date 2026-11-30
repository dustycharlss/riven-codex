## Resolves a spell card's effect. Card numbers live in data/cards.json; behaviour is keyed by "kind".
class_name Spells
extends RefCounted

const BoltScript := preload("res://scripts/entities/bolt.gd")

static func resolve(p: Player, id: String, cue: bool) -> void:
	var c: Dictionary = (GameData.cards.get(id, {}) as Dictionary).duplicate()
	# origin spell_damage lean scales every damage number on the card
	for k in ["damage", "cue_damage", "detonate_per_stack"]:
		if c.has(k):
			c[k] = float(c[k]) * p.spell_mult
	match String(c.get("kind", "")):
		"bolt": _bolt(p, c, cue)
		"lunge_burst": _lunge_burst(p, c, cue)
		"launch_heavy": _launch_heavy(p, c, cue)
		"ice_wall": _ice_wall(p, c, cue)
		"wind_launch": _wind_launch(p, c, cue)
		"blink_behind": _blink_behind(p, c, cue)
		"blink_through": _blink_through(p, c, cue)
		"armored_heavy": _armored_heavy(p, c, cue)
		"siphon_hit": _siphon_hit(p, c, cue)
		"tempo_slam": _tempo_slam(p, c, cue)
		_: push_warning("Unknown card kind for %s" % id)

static func _enemies(p: Player) -> Array:
	return p.get_tree().get_nodes_in_group("enemies").filter(func(e): return not e.is_dead())

static func _front_rect(p: Player, w: float, h: float) -> Rect2:
	var x0 := p.global_position.x + (4.0 if p.facing > 0 else -4.0 - w)
	return Rect2(Vector2(x0, p.global_position.y - h * 0.5), Vector2(w, h))

static func _bolt(p: Player, c: Dictionary, cue: bool) -> void:
	var b: Node2D = BoltScript.new()
	b.world = p.world
	b.dir = float(p.facing)
	b.damage = float(c.damage) + (float(c.get("cue_damage", 0)) if cue else 0.0)
	b.ignite = int(c.get("ignite", 0)) + (int(c.get("cue_ignite", 0)) if cue else 0)
	b.root = float(c.get("root", 0.0)) + (float(c.get("cue_root", 0.0)) if cue else 0.0)
	b.tint = Color(String(c.get("color", "#ffb347")))
	b.global_position = p.global_position + Vector2(p.facing * 10, -4)
	p.get_parent().add_child(b)

static func _lunge_burst(p: Player, c: Dictionary, cue: bool) -> void:
	p.velocity.x = p.facing * 320.0
	var r := _front_rect(p, 40, 28)
	for e in _enemies(p):
		if r.intersects(e.hurtbox()):
			var dmg: float = float(c.damage) + float(c.detonate_per_stack) * e.ignite_stacks
			e.ignite_stacks = 0
			e.take_hit(dmg, Vector2(p.facing * 160.0, -60.0), {"poise": 14.0})
	if cue:
		p.deck.add_charge(float(c.get("cue_refund", 1)))
		Sfx.play("spell_downbeat_cue")

static func _launch_heavy(p: Player, c: Dictionary, cue: bool) -> void:
	var r := _front_rect(p, 34, 30)
	for e in _enemies(p):
		if r.intersects(e.hurtbox()):
			var dmg: float = float(c.damage) + (float(c.cue_damage) if cue else 0.0)
			if (e.ignite_stacks >= 2 or (e.has_method("heart_open") and e.heart_open())) and e.hp <= e.max_hp * float(c.execute_ratio):
				dmg = e.hp + 1.0  # execute
			e.take_hit(dmg, Vector2(p.facing * 40.0, -float(c.launch)), {"poise": 30.0, "launch": true})

## Ice wall rises in front (blocks), then freezes into a ledge you can stand on, then melts.
static func _ice_wall(p: Player, c: Dictionary, cue: bool) -> void:
	var w := p.world
	var feet := World.to_cell(p.global_position + Vector2(0, Player.SIZE.y * 0.5 - 4))
	var col := feet.x + p.facing * World.legacy_tiles(2)
	var height := World.legacy_tiles(float(c.height))   # cards.json is in 16 px tiles
	var melt := float(c.cue_melt_after) if cue else float(c.melt_after)
	var ledge_w := World.legacy_tiles(float(c.cue_ledge_width) if cue else float(c.ledge_width))
	var placed: Array[Vector2i] = []
	for i in height:
		var cell := Vector2i(col, feet.y - i)
		if w.set_temp_tile(cell, WorldGen.ICE, float(c.freeze_after)):
			placed.append(cell)
	if not placed.is_empty():
		Sfx.cue("ice_form")   # Beans pack 7: the wall rising, under the card's own spell_frost cast (not a second sting)
	# after freeze_after the wall collapses into a horizontal ledge at its top
	var top_y := feet.y - height + 1
	var tree := p.get_tree()
	tree.create_timer(float(c.freeze_after) + 0.02).timeout.connect(func():
		if not is_instance_valid(w):
			return
		for dx in ledge_w:
			w.set_temp_tile(Vector2i(col + p.facing * (dx - 1), top_y), WorldGen.ICE, melt))

static func _wind_launch(p: Player, c: Dictionary, cue: bool) -> void:
	var r := _front_rect(p, float(c.range), 34)
	var launch := float(c.launch) + (float(c.cue_launch) if cue else 0.0)
	var dmg: float = float(c.damage) + (float(c.cue_damage) if cue else 0.0)
	Sfx.play("spell_gale_lift")   # Gale Lift audio: cast (on begin) -> lift (here) -> land (when the foe lands)
	for e in _enemies(p):
		if r.intersects(e.hurtbox()):
			e.take_hit(dmg, Vector2(p.facing * 30.0, -launch), {"poise": 12.0, "launch": true, "gale": true})

static func _blink_behind(p: Player, c: Dictionary, cue: bool) -> void:
	var best: Node2D = null
	var best_d := float(c.range)
	for e in _enemies(p):
		var d: float = (e.global_position - p.global_position).length()
		if d < best_d:
			best_d = d
			best = e
	if best:
		var side := 1.0 if best.global_position.x >= p.global_position.x else -1.0
		var dest := best.global_position + Vector2(side * 20.0, 0)
		if not _blocked(p, dest):
			p.global_position = dest
			p.facing = -int(side)
		best.take_hit(float(c.damage), Vector2(-side * 40.0, 0), {"poise": 4.0})
	p.velocity.y = minf(p.velocity.y, 0.0)
	if cue:
		p.deck.add_charge(float(c.cue_refund))

static func _blink_through(p: Player, c: Dictionary, cue: bool) -> void:
	var dist := float(c.distance)
	var start := p.global_position
	var step := 8.0
	var reached := 0.0
	while reached + step <= dist and not _blocked(p, start + Vector2(p.facing * (reached + step), 0)):
		reached += step
	var path := Rect2(Vector2(minf(start.x, start.x + p.facing * reached), start.y - 14), Vector2(reached + 1, 28))
	for e in _enemies(p):
		if path.intersects(e.hurtbox()):
			var opts := {"poise": 8.0}
			if cue:
				opts["stagger"] = float(c.cue_stagger)
			e.take_hit(float(c.damage), Vector2(p.facing * 30.0, 0), opts)
	p.global_position = start + Vector2(p.facing * reached, 0)

static func _blocked(p: Player, at: Vector2) -> bool:
	var half := Player.SIZE * 0.5 - Vector2(1, 1)
	for corner in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(-half.x, half.y), Vector2(half.x, half.y)]:
		if p.world.is_solid_at(at + corner):
			return true
	return false

## Downbeat (Embercantor unlock, CARD_BALANCE §2): staff-fall slam, 32x28 front rect, mid, poise, no launch /
## Ignite / root / heal. Cue refunds 1 Charge. The boss-side Downbeat Cue (±6 f) can land on the same cast.
static func _tempo_slam(p: Player, c: Dictionary, cue: bool) -> void:
	var r := _front_rect(p, 32, 28)
	for e in _enemies(p):
		if r.intersects(e.hurtbox()):
			e.take_hit(float(c.damage), Vector2(p.facing * 40.0, 0.0), {"poise": float(c.get("poise", 20))})
	if cue:
		p.deck.add_charge(float(c.get("cue_refund", 1)))

static func _armored_heavy(p: Player, c: Dictionary, cue: bool) -> void:
	p.mercy = maxf(p.mercy, 0.3)   # armor through the swing
	var r := _front_rect(p, 30, 28)
	for e in _enemies(p):
		if r.intersects(e.hurtbox()):
			var pd := float(c.poise) + (float(c.cue_poise) if cue else 0.0)
			e.take_hit(float(c.damage), Vector2(p.facing * 200.0, -40.0), {"poise": pd})

static func _siphon_hit(p: Player, c: Dictionary, cue: bool) -> void:
	var r := _front_rect(p, 30, 26)
	var hit := false
	for e in _enemies(p):
		if r.intersects(e.hurtbox()):
			e.take_hit(float(c.damage), Vector2(p.facing * 40.0, 0), {"poise": 6.0})
			hit = true
	if hit:
		p.hp = minf(p.max_hp, p.hp + float(c.heal) + (float(c.cue_heal) if cue else 0.0))
		p.hp_changed.emit(p.hp, p.max_hp)
