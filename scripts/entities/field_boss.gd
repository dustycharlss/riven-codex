## Milestone 2: a boss called by a chime into the open world (Rootwarden in the Ashwood, Lodekeeper in the deep caves).
## Same shape as the Veilwick: three phases with a super-armoured transition, a heart window in phase 3, and one
## parry, one jump and one dodge attack. It walks the natural ground: its feet follow the floor under it.
class_name FieldBoss
extends Enemy

signal defeated
signal phase_changed(phase: int)

var arena: Node
var phase := 1
var armed := false
var trans_t := -1.0
var trans_to := 0
var gap_t := 1.2
var facing_lock := 0.0
var home_x := 0.0
var band_px := 320.0
var heart_t := 0.0
var heart_used := false
var spikes: Array = []   # {"foot": Vector2 (world floor point), "state": "tell"|"up"}
var page_drop := ""

const STEP_TILES := 2   # the tallest ledge it steps up or down

func _ready() -> void:
	super._ready()
	def = def.duplicate(true)   # start_attack aliases phase attacks into def.attacks
	def.attacks = {}
	add_to_group("boss")
	stagger_time = 0.9
	collision_mask = 0   # the feet follow the terrain in _walk

func phase_attacks() -> Dictionary:
	return def.get("phases", {}).get(str(phase), {})

func heart_open() -> bool:
	return heart_t > 0.0

func foot_y() -> float:
	return global_position.y + SIZE.y * 0.5

func take_hit(dmg: float, knock: Vector2, opts: Dictionary = {}) -> void:
	if trans_t >= 0.0:
		return   # super armour during a phase transition
	if heart_open():
		dmg *= 1.5
	var o := opts.duplicate()
	o.erase("launch")   # too heavy to launch
	super.take_hit(dmg, Vector2(knock.x * 0.25, 0.0), o)
	_check_phase()

func _check_phase() -> void:
	if state == S.DEAD or trans_t >= 0.0:
		return
	var gates: Dictionary = def.get("phase_hp", {"2": 0.6, "3": 0.3})
	var next := 0
	if phase == 1 and hp <= max_hp * float(gates.get("2", 0.6)):
		next = 2
	elif phase == 2 and hp <= max_hp * float(gates.get("3", 0.3)):
		next = 3
	if next > 0:
		trans_t = 0.0
		trans_to = next
		spikes.clear()
		_set_state(S.RECOVERY)

func _physics_process(delta: float) -> void:
	flash = maxf(flash - delta, 0.0)
	modulate = Color.WHITE.lerp(HIT_FLASH if Settings.flash_on() else TINT, ease(flash / TINT_TIME, 0.5)) if flash > 0.0 else Color.WHITE
	if hitstop > 0.0:
		if Engine.get_physics_frames() != hitstop_frame:   # the frame the hit landed does not count down
			hitstop -= delta
			if hitstop < 0.0001:
				hitstop = 0.0
		queue_redraw()
		return
	slow_t = maxf(slow_t - delta, 0.0)
	state_t += delta * (slow_factor() if state in [S.WINDUP, S.HOLD] else 1.0)
	anim_t += delta
	root_t = maxf(root_t - delta, 0.0)
	_tick_ignite(delta)
	if not status.fx.is_empty() and state != S.DEAD:
		hp -= status.tick(delta)
		if hp <= 0.0:
			_die()
	if state != S.DEAD:
		_check_phase()
	facing_lock = maxf(facing_lock - delta, 0.0)
	heart_t = maxf(heart_t - delta, 0.0)
	var p := _player()
	if trans_t >= 0.0:
		_tick_transition(delta)
	elif state != S.DEAD and armed:
		_fight(p, delta)
	else:
		velocity.x = 0.0
	_walk(delta)
	queue_redraw()

func _tick_transition(delta: float) -> void:
	trans_t += delta
	velocity.x = 0.0
	if trans_t >= float(def.get("transition_time", 1.6)):
		phase = trans_to
		trans_t = -1.0
		phase_changed.emit(phase)
		if arena and arena.has_method("phase_tint"):
			arena.phase_tint(phase)
		if phase == 3 and not heart_used:
			heart_t = float(def.get("heart_window", 3.0))
			heart_used = true
			if arena and arena.has_method("banner"):
				arena.banner("ITS HEART IS OPEN", 2.0)
		gap_t = 1.2 if heart_open() else 0.8
		_set_state(S.CHASE)

func _fight(p: Player, delta: float) -> void:
	if state in [S.WINDUP, S.HOLD, S.ACTIVE, S.RECOVERY]:
		velocity.x = 0.0
		if attack.is_empty():
			_set_state(S.CHASE)
			return
		_tick_attack(p)
		return
	if state in [S.STAGGER, S.FLINCH, S.LAUNCHED]:
		velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
		if state_t >= (stagger_time if state == S.STAGGER else 0.25):
			if state == S.STAGGER:
				poise = max_poise
				stagger_time = 0.9
			spikes.clear()
			_set_state(S.CHASE)
		return
	if p and facing_lock <= 0.0:
		var nf := 1 if p.global_position.x >= global_position.x else -1
		if nf != facing:
			facing = nf
			facing_lock = float(def.get("facing_min", 0.4))
	var spd := float(def.get("speeds", {}).get(str(phase), 20))
	velocity.x = 0.0
	if phase > 1 and root_t <= 0.0 and p and not heart_open():
		var goal := clampf(p.global_position.x - facing * 48.0, home_x - band_px * 0.5, home_x + band_px * 0.5)
		var dx := goal - global_position.x
		if absf(dx) > 8.0 and absf(p.global_position.x - global_position.x) > 56.0:
			velocity.x = clampf(dx * 2.0, -spd, spd) * slow_factor()
	gap_t -= delta * slow_factor()
	if gap_t <= 0.0:
		var atk := _pick_phase_attack(p)
		if atk != "":
			if p:
				facing = 1 if p.global_position.x >= global_position.x else -1
			start_attack(atk)

## Weighted pick; the parry swing is only chosen within its reach, so a far hero sees the ranged answers.
func _pick_phase_attack(p: Player) -> String:
	if force_attack != "":
		var f := force_attack
		force_attack = ""
		return f
	var atks := phase_attacks()
	var dist := absf(p.global_position.x - global_position.x) - SIZE.x * 0.5 if p else 0.0
	var pool := {}
	var total := 0.0
	for k: String in atks:
		var a: Dictionary = atks[k]
		if String(a.get("kind", "")) == "parry" and dist > float(a.get("reach", 60)) + 24.0:
			continue
		pool[k] = float(a.get("weight", 1.0))
		total += float(pool[k])
	if pool.is_empty():
		return ""
	var roll := rng.randf() * total
	for k: String in pool:
		roll -= float(pool[k])
		if roll <= 0.0:
			return k
	return String(pool.keys()[0])

func start_attack(name: String) -> void:
	var table := phase_attacks()
	if not table.has(name):
		return
	def.attacks[name] = table[name]
	super.start_attack(name)
	last_outcome = ""
	spikes.clear()
	if String(attack.get("kind", "")) == "jump":
		_arm_spikes(_player())

func _tick_attack(p: Player) -> void:
	if state == S.WINDUP and state_t >= float(attack.get("windup", 0.6)):
		if hold_time > 0.0:
			_set_state(S.HOLD)
		else:
			_activate()
	elif state == S.HOLD and state_t >= hold_time:
		_activate()
	elif state == S.ACTIVE:
		if not attack_resolved and p:
			_resolve_attack(p)
		if state == S.ACTIVE and state_t >= float(attack.get("active", 0.18)):
			_set_state(S.RECOVERY)
	elif state == S.RECOVERY and state_t >= float(attack.get("recovery", 0.7)):
		var gap: Array = def.get("idle_gap", [1.0, 1.4])
		gap_t = rng.randf_range(float(gap[0]), float(gap[1]))
		spikes.clear()
		_set_state(S.CHASE)

func _activate() -> void:
	_go_active()
	for rec: Dictionary in spikes:
		rec.state = "up"

## The hit area of the current attack, matched to its art.
func attack_rect() -> Rect2:
	var reach := float(attack.get("reach", 60))
	var fy := foot_y()
	match String(attack.get("kind", "")):
		"dodge":
			var anc := _fx_anchor()
			var o := global_position + CreatureArt.anchor(art_pivot(), anc, facing)
			var span := maxf(reach, 96.0) + absf(o.x - global_position.x)
			return Rect2(Vector2(global_position.x if facing > 0 else global_position.x - span, o.y - 24.0), Vector2(span, fy - (o.y - 24.0)))
		"jump":
			var r := Rect2(Vector2(global_position.x if facing > 0 else global_position.x - reach, fy - 12.0), Vector2(reach, 12.0))
			return r
	var x0 := global_position.x + (SIZE.x * 0.5 - 8.0 if facing > 0 else -SIZE.x * 0.5 + 8.0 - reach)
	return Rect2(Vector2(x0, fy - SIZE.y), Vector2(reach, SIZE.y))

func _fx_anchor() -> Array:
	if art == null:
		return [36, -60]
	return (art.meta.get("anchors", {}) as Dictionary).get(attack_name + "_anchor", [36, -60])

## Jump attack: spikes rise under the hero (and along a long floor line), on the ground under each spot.
func _arm_spikes(p: Player) -> void:
	var reach := float(attack.get("reach", 36))
	var xs: Array = []
	if reach > 64.0:
		var d := 48.0
		while d <= reach:
			xs.append(global_position.x + facing * d)
			d += 40.0
	if p:
		xs.append(p.global_position.x)
		if phase >= 2:
			xs.append(p.global_position.x + facing * 64.0)
	for x0: float in xs:
		var x := (floorf(x0 / World.TILE) + 0.5) * World.TILE   # cell centre, as the fx notes ask
		var fy := floor_under(x, foot_y() if p == null else p.global_position.y + Player.SIZE.y * 0.5, 4)
		if fy == INF:
			continue
		var dup := false
		for rec: Dictionary in spikes:
			if absf((rec.foot as Vector2).x - x) < 24.0:
				dup = true
		if not dup:
			spikes.append({"foot": Vector2(x, fy), "state": "tell"})

func spike_rect(rec: Dictionary) -> Rect2:
	var f: Vector2 = rec.foot
	return Rect2(f - Vector2(World.TILE * 0.5, World.TILE * 2.0), Vector2(World.TILE, World.TILE * 2.0))

func _resolve_attack(p: Player) -> void:
	var kind_a := String(attack.get("kind", "parry"))
	var low := kind_a == "jump"
	var r := attack_rect()
	var hit := r.intersects(p.hurtbox())
	if low:
		for rec: Dictionary in spikes:
			if spike_rect(rec).grow_individual(0, 32, 0, 0).intersects(p.hurtbox()):
				hit = true
		if not hit and not p.is_on_floor() and r.grow_individual(0, 80, 0, 0).intersects(p.hurtbox()):
			hit = true
	if not hit:
		return
	attack_resolved = true
	last_outcome = p.receive_attack({"damage": float(attack.get("damage", 10)) * out_mult(), "low": low,
		"parryable": kind_a == "parry", "glyph": String(attack.get("glyph", ""))}, self)

func on_parried() -> void:
	super.on_parried()
	velocity.x = 0.0

## The floor surface (world y) in the column at x, searched from `near` up and down by `tiles`; INF if none.
func floor_under(x: float, near: float, tiles := STEP_TILES) -> float:
	if world == null:
		return near
	var cx := floori(x / World.TILE)
	var cy := roundi(near / World.TILE)
	var best := INF
	for dy in range(-tiles, tiles + 1):
		var y := cy + dy
		if world.is_solid_cell(Vector2i(cx, y)) and not world.is_solid_cell(Vector2i(cx, y - 1)):
			var fy := float(y * World.TILE)
			if best == INF or absf(fy - near) < absf(best - near):
				best = fy
	return best

func _walk(delta: float) -> void:
	if world == null:
		return
	var nx := clampf(global_position.x + velocity.x * delta, home_x - band_px * 0.5, home_x + band_px * 0.5)
	var fy := floor_under(nx, foot_y())
	if fy == INF:
		velocity.x = 0.0
		return
	global_position.x = nx
	var want := fy - SIZE.y * 0.5
	global_position.y = move_toward(global_position.y, want, 240.0 * delta)

func _die() -> void:
	_set_state(S.DEAD)
	remove_from_group("enemies")
	collision_layer = 0
	heart_t = 0.0
	trans_t = -1.0
	spikes.clear()
	Sfx.play("enemy_%s_death" % kind)
	if world:
		for item in def.get("drops", {}).keys():
			var r: Array = def.drops[item]
			var n := rng.randi_range(int(r[0]), int(r[1]))
			if item == "ash_coin":
				n = int(round(n * RaidDirector.tier_loot_mult(world.gen.settings.tier)))
			if n > 0:
				world.spawn_drop(item, global_position + Vector2(0, SIZE.y * 0.5 - 16), n)
		var p := _player()
		if p and p.character:
			page_drop = SpellLoot.roll(kind, rng, p.character)
			if page_drop != "":
				var c := World.to_cell(Vector2(global_position.x, foot_y() - 1.0))
				var fy := floor_under(global_position.x, foot_y(), 4)
				if fy != INF:
					c.y = int(fy / World.TILE) - 1
				for n2: Node in get_tree().get_nodes_in_group(PoiProp.GROUP):   # keep an earlier loose page
					if (n2 as PoiProp).kind == "page":
						SpellLoot.grant(get_tree().get_first_node_in_group("main"), (n2 as PoiProp).page)
				PoiProp.drop_page(world, page_drop, c)
	Achievements.on_kill(self, kind)
	defeated.emit()

func death_time() -> float:
	return 1e9

func _draw() -> void:
	if art == null:
		super._draw()
		return
	var at := art_pivot()
	if trans_t >= 0.0 and art.has_anim("transition"):
		var n := int(art.anim("transition").get("frames", 8))
		art.draw_frame(self, "transition", clampi(int(trans_t / float(def.get("transition_time", 1.6)) * n), 0, n - 1), at, facing)
	elif heart_open() and state == S.CHASE and art.has_anim("heart_open"):
		var open_t := float(def.get("heart_window", 3.0)) - heart_t
		var f := 2
		if open_t < 0.2:
			f = int(open_t / 0.2 * 2.0)
		elif heart_t < 0.2:
			f = int(heart_t / 0.2 * 2.0)
		art.draw_frame(self, "heart_open", clampi(f, 0, 2), at, facing)
	else:
		if state == S.HOLD and art.anim(_art_attack_anim()).has("floor_line"):
			_draw_held_floor_line(art.anim(_art_attack_anim()), at)
		if not _draw_art():
			super._draw()
			return
	_draw_spike_fx()
	_draw_sweep_fx(at)
	if heart_open():
		var ha: Array = (art.meta.get("anchors", {}) as Dictionary).get(String(def.get("heart_anchor", "")), [0, -64])
		var c := CreatureArt.anchor(at, ha, facing)
		var col := RenderFX.ui_col(Color(String(def.get("glow", "#ffffff"))))
		draw_arc(c, 12.0, 0.0, TAU, 24, col, 1.0)
		var left := heart_t / maxf(float(def.get("heart_window", 3.0)), 0.01)
		draw_rect(Rect2(c + Vector2(-12, 15), Vector2(24 * left, 2)), col)
	_draw_status()

func _draw_held_floor_line(a: Dictionary, at: Vector2) -> void:
	var t := art.texture(String(a.floor_line))
	if t == null:
		return
	var reach := float(a.get("reach_px", 32))
	draw_set_transform(Vector2(at.x, 0.0), 0.0, Vector2(signf(facing), 1.0))
	draw_texture_rect_region(t, Rect2(Vector2(0.0, at.y - 6.0), Vector2(reach, 6.0)), Rect2(Vector2(3 * reach, 0), Vector2(reach, 6.0)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_spike_fx() -> void:
	var name := "fx_" + attack_name
	var d := art.fx(name)
	if spikes.is_empty() or d.is_empty() or not state in [S.WINDUP, S.HOLD, S.ACTIVE, S.RECOVERY]:
		return
	var fs: Array = d.get("frame_size", [32, 64])
	var pv: Array = d.get("pivot", [16, 63])
	var act := maxf(float(attack.get("active", 0.18)), 0.01)
	var fade := 1.0 if state != S.RECOVERY else clampf(1.0 - state_t / 0.4, 0.0, 1.0)
	if fade <= 0.0:
		return
	for rec: Dictionary in spikes:
		var f := 0
		if rec.state == "up":
			f = 1 + clampi(int(state_t / act * 4.0), 0, 3) if state == S.ACTIVE else 4
		art.draw_frame(self, name, f, (rec.foot as Vector2) - global_position, 1, Color(1, 1, 1, fade), Vector2(float(fs[0]), float(fs[1])), Vector2(float(pv[0]), float(pv[1]) + 1.0))

func _draw_sweep_fx(at: Vector2) -> void:
	if state != S.ACTIVE or String(attack.get("kind", "")) != "dodge":
		return
	var name := "fx_" + attack_name
	var d := art.fx(name)
	if d.is_empty():
		return
	var fs: Array = d.get("frame_size", [96, 48])
	var pv: Array = d.get("pivot", [0, 24])
	var act := maxf(float(attack.get("active", 0.2)), 0.01)
	art.draw_frame(self, name, clampi(int(state_t / act * 4.0), 0, 3), CreatureArt.anchor(at, _fx_anchor(), facing), facing, Color.WHITE, Vector2(float(fs[0]), float(fs[1])), Vector2(float(pv[0]), float(pv[1])))
