## The Embercantor (docs/design/BOSS_01.md). An Enemy kind with a phase table in data/enemies.json.
## Phase 1 seated (pivots, no chase) -> 1.5 s transition -> Phase 2 walks a centre band, shutter columns ->
## 1.5 s transition -> Phase 3 open furnace (standing cone, one-time 3 s Exposed Heart window).
## Comfort: no camera shake/zoom, warm hit tint, steady hold outline (no pulse), phase colour via CanvasModulate.
class_name Boss
extends Enemy

signal defeated
signal phase_changed(phase: int)

var arena: Node            # NaveArena
var phase := 1
var armed := false          # only fights once the nave seals
var trans_t := -1.0         # >= 0 while a phase transition plays (super armour, 0 damage)
var trans_to := 0
var gap_t := 1.2            # idle gap between attacks
var facing_lock := 0.0
var home_x := 0.0           # centre of the nave
var band_px := 320.0
var dais_down := false      # phase 1 strips include the dais; afterwards a prop stays
var heart_t := 0.0          # Exposed Heart window remaining
var heart_used := false
var cone_t := 0.0
var downbeat_frame := -1    # physics frame of the last staff_downbeat active start
var downbeat_checked := true
var downbeat_cues := 0
var hint_played := false
var hint_t := -1.0          # gold bar fade timer
var hint_out := -1.0        # gold bar ease-out timer (starts once the downbeat leaves ACTIVE)
var columns: Array = []     # [{"x": tile x, "state": "up"/"cracking"/"gone"/"reform", "t": float}]
var shatter_col := -1

func _ready() -> void:
	kind = "embercantor"
	super._ready()
	add_to_group("boss")
	stagger_time = 0.9

func phase_attacks() -> Dictionary:
	return def.get("phases", {}).get(str(phase), {})

func heart_open() -> bool:
	return heart_t > 0.0

func _physics_process(delta: float) -> void:
	if hitstop > 0.0:
		if Engine.get_physics_frames() != hitstop_frame:   # the frame the hit landed does not count down
			hitstop -= delta
			if hitstop < 0.0001:
				hitstop = 0.0
		flash = maxf(flash - delta, 0.0)
		modulate = Color.WHITE.lerp(HIT_FLASH if Settings.flash_on() else TINT, ease(flash / TINT_TIME, 0.5)) if flash > 0.0 else Color.WHITE
		queue_redraw()
		return
	state_t += delta
	anim_t += delta
	flash = maxf(flash - delta, 0.0)
	modulate = Color.WHITE.lerp(HIT_FLASH if Settings.flash_on() else TINT, ease(flash / TINT_TIME, 0.5)) if flash > 0.0 else Color.WHITE
	root_t = maxf(root_t - delta, 0.0)
	facing_lock = maxf(facing_lock - delta, 0.0)
	_tick_ignite(delta)
	_tick_heart(delta)
	_tick_columns(delta)
	if hint_t >= 0.0:   # gold bar: eases in, holds through the downbeat's ACTIVE, eases out once (no pulse)
		hint_t += delta
		var live: bool = state in [S.WINDUP, S.HOLD, S.ACTIVE] and bool(attack.get("downbeat", false))
		if not live:
			hint_out = 0.0 if hint_out < 0.0 else hint_out + delta
			if hint_out > 0.17:
				hint_t = -1.0
				hint_out = -1.0
	var p := _player()
	if not armed and trans_t < 0.0:
		velocity = Vector2.ZERO   # parked on its dais: no physics while the nave's chunks may be unloaded
		_check_downbeat(p)
		queue_redraw()
		return
	if not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, 420.0)
	if trans_t >= 0.0:
		_tick_transition(delta)
	elif state != S.DEAD and armed:
		_fight(p, delta)
	elif state == S.DEAD:
		velocity.x = 0.0
	else:
		velocity.x = 0.0
	_check_downbeat(p)
	if phase == 3 and armed and state != S.DEAD and p:
		_tick_cone(p, delta)
	move_and_slide()
	queue_redraw()

func _face(p: Player) -> void:
	if p == null or facing_lock > 0.0:
		return
	var want := 1 if p.global_position.x > global_position.x else -1
	if want != facing:
		facing = want
		facing_lock = float(def.get("facing_min", 0.4))   # no rapid flip-flops

func _fight(p: Player, delta: float) -> void:
	match state:
		S.CHASE:
			_face(p)
			var spd := float(def.get("speeds", {}).get(str(phase), 0))
			if spd > 0.0 and p and root_t <= 0.0:
				var dx := p.global_position.x - global_position.x
				var lo := home_x - band_px * 0.5
				var hi := home_x + band_px * 0.5
				var want := signf(dx) * spd if absf(dx) > 40.0 else 0.0
				if (global_position.x <= lo and want < 0.0) or (global_position.x >= hi and want > 0.0):
					want = 0.0   # stays in the centre band: never pins the player to a gate
				velocity.x = move_toward(velocity.x, want, 200.0 * delta)
			else:
				velocity.x = 0.0
			gap_t -= delta
			if gap_t <= 0.0 and p and p.state != Player.S.DEAD:
				start_attack(_pick_attack())
		S.WINDUP:
			velocity.x = 0.0
			_tick_hint()
			if state_t >= float(attack.get("windup", 0.5)):
				if hold_time > 0.0:
					_set_state(S.HOLD)
				else:
					_go_active()
		S.HOLD:
			if state_t >= hold_time:
				_go_active()
		S.ACTIVE:
			_resolve_attack(p)
			if state_t >= float(attack.get("active", 0.2)):
				_set_state(S.RECOVERY)
		S.RECOVERY:
			velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
			if state_t >= float(attack.get("recovery", 0.6)):
				_to_idle()
		S.FLINCH:
			if state_t >= 0.2:
				_to_idle()
		S.STAGGER:
			velocity.x = 0.0
			if state_t >= stagger_time:
				poise = max_poise
				stagger_time = 0.9
				_to_idle()
		_:
			_to_idle()

func _to_idle() -> void:
	var g: Array = def.get("idle_gap", [1.0, 1.4])
	gap_t = rng.randf_range(float(g[0]), float(g[1]))
	_set_state(S.CHASE)

func _pick_attack() -> String:
	if force_attack != "":
		var f := force_attack
		force_attack = ""
		return f
	var atks := phase_attacks()
	var total := 0.0
	for k in atks.keys():
		if atks[k].get("shatter", false) and _free_column() < 0:
			continue
		total += float(atks[k].get("weight", 1.0))
	var roll := rng.randf() * total
	var acc := 0.0
	for k in atks.keys():
		if atks[k].get("shatter", false) and _free_column() < 0:
			continue
		acc += float(atks[k].get("weight", 1.0))
		if roll <= acc:
			return k
	return atks.keys()[0]

func start_attack(name: String) -> void:
	var atks := phase_attacks()
	if not atks.has(name):
		atks = def.get("attacks", {})
	attack_name = name
	attack = atks[name]
	hold_time = 0.0
	if not force_no_delay and rng.randf() < float(attack.get("delay_chance", 0.0)):
		hold_time = float(attack.get("delay", 0.0))
	attack_resolved = false
	fired = false
	hint_played = false
	_set_state(S.WINDUP)
	Sfx.play("tell_" + answer_of(attack))
	Sfx.play("boss_embercantor_tell_" + name.substr(3))
	if attack.get("shatter", false):
		shatter_col = _free_column()
		if shatter_col >= 0:
			columns[shatter_col].state = "cracking"
			columns[shatter_col].t = 0.0

## Downbeat gold-bar hint: windup frame 20 (phase 1) / 17 (phases 2-3) — same 50% mark.
func _tick_hint() -> void:
	if hint_played or not attack.get("downbeat", false):
		return
	if state_t * 60.0 >= float(attack.get("hint_frame", 20)):
		hint_played = true
		hint_t = 0.0
		hint_out = -1.0
		Sfx.play("boss_embercantor_downbeat_hint")

func _go_active() -> void:
	_set_state(S.ACTIVE)
	if attack.get("downbeat", false):
		Sfx.play("boss_embercantor_staff_downbeat")
		downbeat_frame = Engine.get_physics_frames()
		downbeat_checked = false
	elif attack.get("exhale", false):
		Sfx.play("boss_furnace_cone")
	if attack.get("shatter", false) and shatter_col >= 0:
		_fire_shards(shatter_col)

## Downbeat Cue (BOSS_01 §5): a spell *resolve* within +-6 f of a staff_downbeat's active start.
func _check_downbeat(p: Player) -> void:
	if downbeat_checked or p == null:
		return
	var dc: Dictionary = def.get("downbeat_cue", {})
	var win := int(dc.get("window_frames", 6))
	var now := Engine.get_physics_frames()
	if absi(p.last_resolve_frame - downbeat_frame) <= win:
		downbeat_checked = true
		downbeat_cues += 1
		poise -= float(dc.get("poise", 20))
		p.deck.add_charge(float(dc.get("charge", 1)))
		Sfx.play("boss_embercantor_downbeat_cue")
		var m := get_tree().get_first_node_in_group("main")
		if m:
			m.spawn_float("DOWNBEAT +1", Color("#ffe08a"), p.global_position + Vector2(0, -34))
		if poise <= 0.0 and state != S.DEAD:
			_set_state(S.STAGGER)
			Sfx.play("boss_embercantor_stagger")
	elif now > downbeat_frame + win:
		downbeat_checked = true

func attack_rects() -> Array:
	var reach := float(attack.get("reach", 48))
	var low: bool = attack.get("low", false)
	var out: Array = []
	var fy := global_position.y + SIZE.y * 0.5
	if attack.get("full_floor", false) and arena:
		var r: Rect2 = arena.interior_rect()
		out.append(Rect2(Vector2(r.position.x, fy - 8), Vector2(r.size.x, 8)))
		return out
	if low:
		out.append(Rect2(Vector2(global_position.x if facing > 0 else global_position.x - reach, fy - 8), Vector2(reach, 8)))
		if attack.get("both_ways", false):
			out.append(Rect2(Vector2(global_position.x if facing < 0 else global_position.x - reach, fy - 8), Vector2(reach, 8)))
		return out
	var x0 := global_position.x + (SIZE.x * 0.5 - 8 if facing > 0 else -SIZE.x * 0.5 + 8 - reach)
	out.append(Rect2(Vector2(x0, fy - 56), Vector2(reach, 56)))   # mid: torso height of the hero
	return out

func attack_rect() -> Rect2:
	var rs := attack_rects()
	return rs[0] if not rs.is_empty() else Rect2()

func _resolve_attack(p: Player) -> void:
	if attack_resolved or p == null or attack.get("shatter", false):
		return
	var low: bool = attack.get("low", false)
	var hit := false
	for r: Rect2 in attack_rects():
		if r.intersects(p.hurtbox()):
			hit = true
		elif low and not p.is_on_floor() and p.global_position.x >= r.position.x - 4 and p.global_position.x <= r.end.x + 4:
			hit = true
	if hit:
		attack_resolved = true
		last_outcome = p.receive_attack({"damage": float(attack.damage) * out_mult(), "low": low, "parryable": bool(attack.get("parryable", true))}, self)
		if last_outcome == "hit" and int(attack.get("ignite", 0)) > 0:
			p.apply_ignite(int(attack.ignite))

func on_parried() -> void:
	super.on_parried()
	if state == S.STAGGER:
		Sfx.play("boss_embercantor_stagger")

func take_hit(dmg: float, knock: Vector2, opts: Dictionary = {}) -> void:
	if state == S.DEAD:
		return
	if trans_t >= 0.0:
		dmg = 0.0   # transitions: super armour, no damage
	opts.erase("launch")   # a 5-tile idol does not get juggled
	opts.erase("stagger")
	if heart_open() and dmg > 0.0:
		Sfx.play("boss_embercantor_heart_hit")
	var was_hp := hp
	hp -= dmg
	flash = TINT_TIME
	hitstop = float(opts.get("hitstop", 0.05))
	hitstop_frame = Engine.get_physics_frames()
	Sfx.play("enemy_hit")
	if opts.has("ignite"):
		ignite_stacks = mini(ignite_stacks + int(opts.ignite), 5)
		ignite_t = 4.0
	poise -= float(opts.get("poise", 0.0))
	var m := get_tree().get_first_node_in_group("main")
	if m and dmg > 0.0:
		m.spawn_float("%d" % int(dmg), Color("#ffd27a"), global_position + Vector2(0, -SIZE.y * 0.5 - 8))
	if hp <= 0.0:
		_die()
		return
	_check_phase(was_hp)
	if trans_t < 0.0 and poise <= 0.0 and state not in [S.STAGGER]:
		_set_state(S.STAGGER)
		Sfx.play("boss_embercantor_stagger")

func _tick_ignite(delta: float) -> void:
	var before := hp
	super._tick_ignite(delta)
	if state != S.DEAD:
		_check_phase(before)

func _check_phase(_before: float) -> void:
	var gates: Dictionary = def.get("phase_hp", {"2": 0.6, "3": 0.3})
	if trans_t >= 0.0:
		return
	if phase == 1 and hp <= max_hp * float(gates["2"]):
		_begin_transition(2)
	elif phase == 2 and hp <= max_hp * float(gates["3"]):
		_begin_transition(3)

func _begin_transition(to: int) -> void:
	trans_to = to
	trans_t = 0.0
	velocity.x = 0.0
	_set_state(S.CHASE)
	Sfx.play("boss_embercantor_phase_change_oratory" if to == 2 else "boss_embercantor_phase_change_furnace")
	if arena:
		arena.phase_tint(to)

func _tick_transition(delta: float) -> void:
	trans_t += delta
	var dur := float(def.get("transition_time", 1.5))
	if trans_to == 2 and arena:
		# columns rise at the 1/4 and 3/4 marks of the transition
		if trans_t >= dur * 0.25 and columns.size() == 0:
			_raise_columns()
	if trans_t >= dur:
		trans_t = -1.0
		phase = trans_to
		if phase == 2:
			dais_down = true
		if phase == 3 and not heart_used:
			heart_used = true
			heart_t = float(def.get("heart_window", 3.0))
			Sfx.play("boss_embercantor_heart_reveal")
			Sfx.play("boss_embercantor_heart_window")
			if arena:
				arena.banner("THE HEART IS OPEN", 3.0)
				Sfx.play("boss_embercantor_heart_banner")
		phase_changed.emit(phase)
		_to_idle()
		_check_phase(hp)   # a big hit can skip straight through a phase gate

func _tick_heart(delta: float) -> void:
	if heart_t <= 0.0:
		return
	heart_t -= delta
	if heart_t <= 0.0:
		heart_t = 0.0
		Sfx.play("boss_embercantor_heart_close")

## Phase 3 standing cone: a 4-tile wedge in front; 1 Ignite per 1.5 s while the player stands in it.
func cone_rect() -> Rect2:
	var len := float(def.get("cone_tiles", 4)) * World.TILE
	var y := global_position.y + SIZE.y * 0.5
	var x0 := global_position.x + (SIZE.x * 0.5 if facing > 0 else -SIZE.x * 0.5 - len)
	return Rect2(Vector2(x0, y - 48), Vector2(len, 48))

func _tick_cone(p: Player, delta: float) -> void:
	if trans_t >= 0.0:
		return
	if cone_rect().intersects(p.hurtbox()):
		cone_t += delta
		if cone_t >= float(def.get("cone_ignite_every", 1.5)):
			cone_t = 0.0
			p.apply_ignite(1)
	else:
		cone_t = 0.0

# --- shutter columns (phase 2+) --------------------------------------------
func _raise_columns() -> void:
	var sp := ArenaSpec.for_tile(World.TILE)
	for cx: int in sp.column_x:
		columns.append({"x": int(arena.x0) + 1 + cx, "state": "up", "t": 0.0})
	for i in columns.size():
		_set_column_tiles(i, true)

func _set_column_tiles(i: int, solid: bool) -> void:
	if arena == null:
		return
	var sp := ArenaSpec.for_tile(World.TILE)
	var c: Dictionary = columns[i]
	for dx in int(sp.column_w):
		for dy in range(1, int(sp.column_h) + 1):
			arena.world.set_arena_tile(Vector2i(int(c.x) + dx, int(arena.floor_y) - dy), WorldGen.CUTSTONE if solid else WorldGen.AIR)

func _free_column() -> int:
	var gone := 0
	for c in columns:
		if c.state != "up":
			gone += 1
	if gone > 0:   # never two broken at once
		return -1
	if columns.is_empty():
		return -1
	# the column nearer the player shatters; the other stays as cover
	var p := _player()
	var best := 0
	if p:
		var bd := 1e9
		for i in columns.size():
			var d := absf(float(columns[i].x) * World.TILE - p.global_position.x)
			if d < bd:
				bd = d
				best = i
	return best

func _tick_columns(delta: float) -> void:
	for i in columns.size():
		var c: Dictionary = columns[i]
		c.t += delta
		match String(c.state):
			"gone":
				if c.t >= float(def.get("shutter_gone", 8.0)):
					c.state = "reform"
					c.t = 0.0
			"reform":
				if c.t >= float(def.get("shutter_reform", 1.0)):
					c.state = "up"
					c.t = 0.0
					_set_column_tiles(i, true)

func _fire_shards(i: int) -> void:
	var c: Dictionary = columns[i]
	c.state = "gone"
	c.t = 0.0
	_set_column_tiles(i, false)
	var sp := ArenaSpec.for_tile(World.TILE)
	var col_px := (float(c.x) + float(sp.column_w) * 0.5) * World.TILE
	var dir := 1 if col_px < home_x else -1   # shards travel inward
	for k in 3:
		var b: Node2D = ProjectileScript.new()
		b.owner_enemy = self
		b.dir = dir
		b.speed = 200.0
		b.radius = 4.0
		b.life = 2.0
		b.atk = {"damage": float(attack.damage) * out_mult(), "low": false, "parryable": false}
		b.glow = Color("#e8d6f6")
		b.world = arena.world   # the other (intact) column is real cover
		b.position = Vector2(col_px + dir * (float(sp.column_w) * World.TILE * 0.5 + 4 + k * 18), float(arena.floor_y) * World.TILE - 1.5 * World.TILE - k * 4)
		get_parent().add_child(b)

func _die() -> void:
	_set_state(S.DEAD)
	remove_from_group("enemies")
	collision_layer = 0
	heart_t = 0.0
	Sfx.play("boss_embercantor_death")
	for i in columns.size():
		_set_column_tiles(i, false)
	if world:
		for item in def.get("drops", {}).keys():
			var r: Array = def.drops[item]
			var n := rng.randi_range(int(r[0]), int(r[1]))
			if item in ["ash_coin", "ember_ore"]:   # BOSS_01 §6: Wild / Riven bump coin + ore 25% / 50% (world tier only)
				n = int(round(n * RaidDirector.tier_loot_mult(world.gen.settings.tier)))
			if n > 0:
				world.spawn_drop(item, global_position + Vector2(0, SIZE.y * 0.5 - 8), n)
	Achievements.on_kill(self, kind)
	defeated.emit()

func death_time() -> float:
	return 1e9   # holds the last death frame (cold masonry + still core = chest marker)

## Reset to the seated start (player died inside the nave).
func reset_fight() -> void:
	hp = max_hp
	poise = max_poise
	phase = 1
	trans_t = -1.0
	heart_t = 0.0
	heart_used = false
	ignite_stacks = 0
	armed = false
	dais_down = false
	for i in columns.size():
		_set_column_tiles(i, false)
	columns.clear()
	global_position.x = home_x
	velocity = Vector2.ZERO
	_set_state(S.CHASE)

# --- drawing -----------------------------------------------------------------
func _anim_name(base: String) -> String:
	var n := "p%d_%s" % [phase, base]
	return n if art and art.has_anim(n) else base

func _draw() -> void:
	if art == null:
		return
	var at := Vector2(0, SIZE.y * 0.5)
	_draw_columns(at)
	if dais_down:
		var d := art.fx("prop_dais")
		var dp: Array = d.get("pivot", [50, 23])
		var ds: Array = d.get("frame_size", [100, 24])
		art.draw_frame(self, "prop_dais", 0, Vector2(home_x - global_position.x, at.y), 1, Color.WHITE, Vector2(float(ds[0]), float(ds[1])), Vector2(float(dp[0]), float(dp[1])))
	var name := ""
	var fr := 0
	if trans_t >= 0.0:
		name = "transition_1to2" if trans_to == 2 else "transition_2to3"
		fr = clampi(int(trans_t / float(def.get("transition_time", 1.5)) * 8.0), 0, 7)
	else:
		match state:
			S.WINDUP, S.HOLD, S.ACTIVE, S.RECOVERY:
				name = String(attack.get("anim", attack_name))
				var ph := {S.WINDUP: "windup", S.HOLD: "hold", S.ACTIVE: "active", S.RECOVERY: "recovery"}[state] as String
				var dur := float(attack.get(ph, 0.4)) if ph != "hold" else hold_time
				fr = art.attack_frame(name, ph, state_t, dur)
			S.DEAD:
				name = "death"
				fr = art.clip_frame(name, state_t)
			S.STAGGER:
				name = _anim_name("stagger")
				fr = art.clip_frame(name, state_t)
			S.FLINCH:
				name = _anim_name("hurt")
				fr = art.clip_frame(name, state_t)
			_:
				if phase == 3 and heart_t > 0.0:
					name = "p3_exposed_heart"
					fr = 2 if heart_t > 0.2 and heart_t < float(def.get("heart_window", 3.0)) - 0.2 else 1
				else:
					name = _anim_name("walk" if absf(velocity.x) > 4.0 else "idle")
					if name != last_anim:
						last_anim = name
						anim_t = 0.0
					fr = art.clip_frame(name, anim_t)
	var a := art.anim(name)
	if phase == 3 and trans_t < 0.0 and state != S.DEAD:
		_draw_cone("fx_furnace_cone", 0, Color(1, 1, 1, 0.45))   # steady cone (refined strip: 4 identical frames)
	if state == S.WINDUP and attack.get("low", false):
		_draw_floor_lines(at)
	art.draw_frame(self, name, fr, at, facing)
	if state == S.ACTIVE and attack.get("exhale", false):
		_draw_cone("fx_exhale_cone", clampi(int(state_t / float(attack.get("active", 0.2)) * 3.0), 0, 2), Color(1, 1, 1, 0.8))
	if state == S.HOLD and a.has("hold_outline"):
		art.draw_frame(self, String(a.hold_outline), 0, at, facing, Color(1, 1, 1, hold_alpha(state_t)))
	if (state == S.WINDUP or state == S.HOLD) and a.has("glyph_anchor"):
		var g := CreatureArt.glyph(String(a.get("glyph", "diamond")))
		if g:
			var ga := CreatureArt.anchor(at, a.glyph_anchor, facing)
			if arena:   # keep the glyph inside the nave's clear height
				ga.y = maxf(ga.y, at.y - float(arena.clear) * World.TILE + 10.0)
			draw_texture_rect(g, Rect2(ga - g.get_size() * 0.5, g.get_size()), false)
	# gold downbeat bar: eases in (~6 f), holds steady until the downbeat's ACTIVE ends, eases out (~10 f); never a loop
	if hint_t >= 0.0:
		var bar := CreatureArt.glyph("cue_bar")
		if bar:
			var al := clampf(hint_t / 0.1, 0.0, 1.0)
			if hint_out >= 0.0:
				al *= clampf(1.0 - hint_out / 0.17, 0.0, 1.0)
			var bp := CreatureArt.anchor(at, a.get("glyph_anchor", [0, -180]), facing) + Vector2(0, 14)
			draw_texture_rect(bar, Rect2(bp - bar.get_size() * 0.5, bar.get_size()), false, Color(1, 1, 1, al))
	_draw_status()

func _draw_cone(fx_name: String, fr: int, mod: Color) -> void:
	var d := art.fx(fx_name)
	var fs: Array = d.get("frame_size", [128, 72])
	var pv: Array = d.get("pivot", [0, 36])
	var anchors: Dictionary = art.meta.get("anchors", {})
	var h: Array = anchors.get("heart_standing", [2, -90])
	var at := CreatureArt.anchor(Vector2(0, SIZE.y * 0.5), [float(h[0]) + 20.0, float(h[1])], facing)
	art.draw_frame(self, fx_name, fr, at, facing, mod, Vector2(float(fs[0]), float(fs[1])), Vector2(float(pv[0]), float(pv[1])))

func _draw_floor_lines(at: Vector2) -> void:
	var tile := art.texture("fx_floorline_tile")
	if tile == null:
		return
	var prog := windup_progress()
	var reach := float(attack.get("reach", 128))
	var lo := -reach
	var hi := reach
	if attack.get("full_floor", false) and arena:
		var r: Rect2 = arena.interior_rect()
		lo = r.position.x - global_position.x
		hi = r.end.x - global_position.x
	for side: float in [1.0, -1.0]:
		var lim := hi if side > 0.0 else -lo
		var len := lim * prog
		var x := 0.0
		while x < len:
			var w := minf(32.0, len - x)
			var dst := Rect2(Vector2(at.x + side * x if side > 0.0 else at.x - x - w, at.y - 6), Vector2(w, 6))
			draw_texture_rect_region(tile, dst, Rect2(0, 0, w, 6))
			x += 32.0

func _draw_columns(at: Vector2) -> void:
	if columns.is_empty() and not (trans_t >= 0.0 and trans_to == 2):
		return
	var sp := ArenaSpec.for_tile(World.TILE)
	var scale := float(World.TILE) / 32.0   # columns are drawn 2x6 tiles at 32 px
	var fs := Vector2(64, 192) * scale
	for i in columns.size():
		var c: Dictionary = columns[i]
		var fr := 0
		match String(c.state):
			"cracking": fr = 1 if state == S.WINDUP and state_t < float(attack.get("windup", 0.7)) * 0.66 else 2
			"gone": fr = 4
			"reform": fr = 5 + clampi(int(c.t / float(def.get("shutter_reform", 1.0)) * 3.0), 0, 2)
		var tex := art.texture("fx_shutter_column")
		if tex == null:
			continue
		var base := Vector2((float(c.x) + float(sp.column_w) * 0.5) * World.TILE, float(arena.floor_y) * World.TILE) - global_position
		draw_texture_rect_region(tex, Rect2(base - Vector2(32, 191) * scale, fs), Rect2(Vector2(fr * 64, 0), Vector2(64, 192)))
