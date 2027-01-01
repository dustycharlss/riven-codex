## The Rimelock (docs/design/BOSS_02.md). A lock-shaped frost-cistern warden.
## Comfort: no camera shake or zoom, still tells (chevron, line, cone), colours at or under 246, no flash.
class_name Rimelock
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
var band_px := 224.0
var heart_t := 0.0
var heart_used := false
var lances: Array = []   # {"cell": Vector2i, "t": float, "state": "tell"|"up"}

const BODY := Color8(58, 70, 80)
const PLATE := Color8(120, 150, 168)
const EDGE := Color8(200, 220, 230)
const GLOW := Color8(158, 184, 200)
const TELL := Color8(180, 204, 216)
const SPIKE := Color8(170, 200, 216)

func _ready() -> void:
	kind = "rimelock"
	super._ready()
	add_to_group("boss")
	stagger_time = 0.9

func phase_attacks() -> Dictionary:
	return def.get("phases", {}).get(str(phase), {})

func heart_open() -> bool:
	return heart_t > 0.0

func take_hit(dmg: float, knock: Vector2, opts: Dictionary = {}) -> void:
	if trans_t >= 0.0:
		return   # super armour, 0 damage during a phase transition
	if heart_open():
		dmg *= 1.5
	super.take_hit(dmg, knock, opts)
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
		_set_state(S.RECOVERY)
		lances.clear()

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
	_tick_ignite(delta)
	facing_lock = maxf(facing_lock - delta, 0.0)
	heart_t = maxf(heart_t - delta, 0.0)
	_tick_lances(delta)
	var p := _player()
	if not armed and trans_t < 0.0:
		velocity = Vector2.ZERO
		queue_redraw()
		return
	if not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, 420.0)
	if trans_t >= 0.0:
		_tick_transition(delta)
	elif state != S.DEAD and armed:
		_fight(p, delta)
	else:
		velocity.x = 0.0
	move_and_slide()
	queue_redraw()

func _tick_transition(delta: float) -> void:
	trans_t += delta
	velocity.x = 0.0
	var need := float(def.get("transition_time", 1.5))
	if trans_t >= need:
		phase = trans_to
		trans_t = -1.0
		phase_changed.emit(phase)
		if arena and arena.has_method("phase_tint"):
			arena.phase_tint(phase)
		if phase == 3 and not heart_used:
			heart_t = float(def.get("heart_window", 3.0))
			heart_used = true
		gap_t = 0.8
		_set_state(S.CHASE)

func _fight(p: Player, delta: float) -> void:
	if p and facing_lock <= 0.0:
		var nf := 1 if p.global_position.x >= global_position.x else -1
		if nf != facing:
			facing = nf
			facing_lock = float(def.get("facing_min", 0.4))
	if state in [S.WINDUP, S.HOLD, S.ACTIVE, S.RECOVERY]:
		velocity.x = 0.0
		_tick_attack(p, delta)
		return
	if state in [S.STAGGER, S.FLINCH, S.LAUNCHED]:
		if state_t >= (stagger_time if state == S.STAGGER else 0.25):
			_set_state(S.CHASE)
		return
	# seated in phase 1; walk a short band later
	var spd := float(def.get("speeds", {}).get(str(phase), 16))
	if phase == 1 or root_t > 0.0:
		velocity.x = 0.0
	else:
		var goal := home_x
		if p:
			goal = clampf(p.global_position.x, home_x - band_px * 0.5, home_x + band_px * 0.5)
		var dx := goal - global_position.x
		velocity.x = clampf(dx * 2.0, -spd, spd) if absf(dx) > 6.0 else 0.0
	gap_t -= delta
	if gap_t <= 0.0:
		var atk := _pick_phase_attack()
		if atk != "":
			start_attack(atk)
			if String(attack.get("glyph", "")) == "chevron_down" or bool(attack.get("lance", false)):
				_arm_lances(p)

func _pick_phase_attack() -> String:
	if force_attack != "":
		var f := force_attack
		force_attack = ""
		return f
	var atks := phase_attacks()
	if atks.is_empty():
		atks = def.get("attacks", {})
	if atks.is_empty():
		return ""
	var roll := rng.randf()
	var acc := 0.0
	var total := 0.0
	for k in atks.keys():
		total += float(atks[k].get("weight", 1.0))
	roll *= maxf(total, 0.001)
	for k in atks.keys():
		acc += float(atks[k].get("weight", 1.0))
		if roll <= acc:
			return k
	return atks.keys()[0]

func start_attack(name: String) -> void:
	var table := phase_attacks()
	if not table.has(name) and def.get("attacks", {}).has(name):
		table = def.attacks
	if not table.has(name):
		return
	# Enemy.start_attack reads def.attacks; keep a temporary alias so the base path works.
	if not def.get("attacks", {}).has(name):
		if not def.has("attacks"):
			def.attacks = {}
		def.attacks[name] = table[name]
	super.start_attack(name)

func _tick_attack(p: Player, _delta: float) -> void:
	if state == S.WINDUP and state_t >= float(attack.get("windup", 0.5)):
		if hold_time > 0.0:
			_set_state(S.HOLD)
		else:
			_go_active()
			if bool(attack.get("tide", false)):
				_fire_tide()
	elif state == S.HOLD and state_t >= hold_time:
		_go_active()
		if bool(attack.get("tide", false)):
			_fire_tide()
	elif state == S.ACTIVE:
		if not attack_resolved and p:
			if bool(attack.get("lance", false)):
				pass   # the spike hurtboxes resolve in _tick_lances
			elif bool(attack.get("veil", false)):
				_resolve_veil(p)
			else:
				_resolve_attack(p)
		if state_t >= float(attack.get("active", 0.15)):
			_set_state(S.RECOVERY)
			lances.clear()
	elif state == S.RECOVERY and state_t >= float(attack.get("recovery", 0.6)):
		var gap: Array = def.get("idle_gap", [1.0, 1.4])
		gap_t = rng.randf_range(float(gap[0]), float(gap[1]))
		_set_state(S.CHASE)

func _arm_lances(p: Player) -> void:
	lances.clear()
	var cells: Array = []
	if p and arena:
		var fc := Vector2i(int(p.global_position.x / World.TILE), int(arena.floor_y) - 1)
		cells.append(fc)
		if phase >= 2 or bool(attack.get("twin", false)):
			var mid := int((int(arena.x0) + int(arena.x1)) * 0.5)
			cells.append(Vector2i(mid * 2 - fc.x, fc.y))
	for c: Vector2i in cells:
		if arena and c.x > int(arena.x0) and c.x < int(arena.x1):
			lances.append({"cell": c, "t": 0.0, "state": "tell"})

func _tick_lances(delta: float) -> void:
	if lances.is_empty():
		return
	var p := _player()
	for rec: Dictionary in lances:
		rec.t = float(rec.t) + delta
		if rec.state == "tell" and state == S.ACTIVE:
			rec.state = "up"
		if rec.state == "up" and p and not attack_resolved:
			var rp := Vector2(Vector2i(rec.cell) * World.TILE)
			var box := Rect2(rp - Vector2(0, World.TILE), Vector2(World.TILE, World.TILE * 2))   # the 2 tiles above the floor (matches fx_rime_lance)
			if box.intersects(p.hurtbox()):
				attack_resolved = true
				p.receive_attack({"damage": float(attack.get("damage", 12)) * out_mult(), "low": false, "parryable": false, "glyph": "chevron_down"}, self)

func _fire_tide() -> void:
	attack_resolved = true
	for dir in [-1, 1]:
		var b: Node2D = ProjectileScript.new()
		b.owner_enemy = self
		b.dir = dir
		b.speed = 160.0
		b.radius = 5.0
		b.life = 1.6
		b.atk = {"damage": float(attack.get("damage", 12)) * out_mult(), "low": true, "parryable": false}
		b.glow = GLOW
		b.world = world
		b.position = Vector2(global_position.x, arena.floor_y * World.TILE - 6)
		get_parent().add_child(b)

func _resolve_veil(p: Player) -> void:
	var reach := float(attack.get("reach", 80))
	var origin := global_position + Vector2(facing * 8, -SIZE.y * 0.15)
	var box := Rect2(origin - Vector2(0 if facing > 0 else reach, 20), Vector2(reach, 40))
	if box.intersects(p.hurtbox()):
		attack_resolved = true
		p.receive_attack({"damage": float(attack.get("damage", 14)) * out_mult(), "low": false, "parryable": false, "glyph": "chevron_side"}, self)

func _die() -> void:
	_set_state(S.DEAD)
	remove_from_group("enemies")
	collision_layer = 0
	heart_t = 0.0
	lances.clear()
	if world:
		for item in def.get("drops", {}).keys():
			var r: Array = def.drops[item]
			var n := rng.randi_range(int(r[0]), int(r[1]))
			if item == "ash_coin":
				n = int(round(n * RaidDirector.tier_loot_mult(world.gen.settings.tier)))
			if n > 0:
				world.spawn_drop(item, global_position + Vector2(0, SIZE.y * 0.5 - 8), n)
	Achievements.on_kill(self, kind)
	defeated.emit()

func death_time() -> float:
	return 1e9

func reset_fight() -> void:
	hp = max_hp
	poise = max_poise
	phase = 1
	trans_t = -1.0
	heart_t = 0.0
	heart_used = false
	armed = false
	lances.clear()
	gap_t = 1.2
	_set_state(S.CHASE)
	global_position.x = home_x
	if arena:
		global_position.y = arena.floor_y * World.TILE - SIZE.y * 0.5

func _draw() -> void:
	if art != null and _draw_strip():
		return
	# lock-shaped body of packed rime and still plates (no strip, no pulse)
	var s := SIZE
	var origin := -s * 0.5
	draw_rect(Rect2(origin + Vector2(6, 8), Vector2(s.x - 12, s.y - 10)), BODY)
	draw_rect(Rect2(origin + Vector2(4, 4), Vector2(s.x - 8, 18)), PLATE)
	# lock face
	draw_rect(Rect2(origin + Vector2(s.x * 0.5 - 7, 10), Vector2(14, 16)), EDGE)
	draw_rect(Rect2(origin + Vector2(s.x * 0.5 - 3, 14), Vector2(6, 6)), BODY)
	draw_rect(Rect2(origin + Vector2(s.x * 0.5 - 2, 20), Vector2(4, 8)), BODY)
	# still plates
	draw_rect(Rect2(origin + Vector2(8, 30), Vector2(s.x - 16, 6)), PLATE)
	draw_rect(Rect2(origin + Vector2(10, 44), Vector2(s.x - 20, 6)), PLATE)
	draw_rect(Rect2(origin + Vector2(s.x * 0.5 - 3, s.y - 6), Vector2(6, 6)), EDGE)
	if heart_open():
		draw_rect(Rect2(origin + Vector2(s.x * 0.5 - 6, 11), Vector2(12, 14)), GLOW)
	# tells
	for rec: Dictionary in lances:
		var rp := Vector2(Vector2i(rec.cell) * World.TILE) - global_position
		if rec.state == "tell":
			# still pale chevron, no bounce
			var mid := rp + Vector2(World.TILE * 0.5, 4)
			draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -6), mid + Vector2(-8, 6), mid + Vector2(8, 6)]), TELL)
		else:
			draw_rect(Rect2(rp + Vector2(6, -World.TILE * 2 + 4), Vector2(World.TILE - 12, World.TILE * 2 - 4)), SPIKE)
	if state in [S.WINDUP, S.HOLD] and bool(attack.get("veil", false)):
		var reach := float(attack.get("reach", 80))
		var box := Rect2(Vector2(0 if facing > 0 else -reach, -20), Vector2(reach, 40))
		draw_rect(box, Color(GLOW, 0.35))

# --- strips (assets/boss/rimelock/) -------------------------------------------------------
## Transition / heart window clips on top of Enemy._draw_art, then the rime_lance and rime_veil fx. Returns false if
## the art is missing (the rect placeholder above draws instead). Steady colours only: no modulate pulses here.
func _draw_strip() -> bool:
	var at := art_pivot()
	if trans_t >= 0.0 and art.has_anim("transition"):
		var n := int(art.anim("transition").get("frames", 8))
		var need := float(def.get("transition_time", 1.5))
		art.draw_frame(self, "transition", clampi(int(trans_t / need * n), 0, n - 1), at, facing)
	elif heart_open() and state == S.CHASE and art.has_anim("heart_open"):
		var hw := float(def.get("heart_window", 3.0))
		var open_t := hw - heart_t                      # 0 -> hw
		var ramp := 0.2                                  # door slides open over 12 frames at 60 fps, held, closes the same way
		var f := 2
		if open_t < ramp:
			f = int(open_t / ramp * 2.0)
		elif heart_t < ramp:
			f = int(heart_t / ramp * 2.0)
		art.draw_frame(self, "heart_open", clampi(f, 0, 2), at, facing)
	elif not _draw_art():
		return false
	_draw_lance_fx()
	_draw_veil_fx(at)
	_draw_status()
	return true

## fx_rime_lance at each lance cell: frame 0 (a flat frost star on the floor) while "tell", frames 1-4 over ACTIVE
## (hold 4). Pivot = floor point of the cell (the spike stands on the floor, 2 tiles tall).
func _draw_lance_fx() -> void:
	var d := art.fx("fx_rime_lance")
	if lances.is_empty() or d.is_empty():
		return
	var fs: Array = d.get("frame_size", [32, 64])
	var pv: Array = d.get("pivot", [16, 63])
	var act := maxf(float(attack.get("active", 0.15)), 0.01)
	for rec: Dictionary in lances:
		var c := Vector2i(rec.cell)
		var foot := Vector2(c.x * World.TILE + World.TILE * 0.5, (c.y + 1) * World.TILE) - global_position
		var f := 0
		if rec.state == "up":
			f = 1 + clampi(int(state_t / act * 4.0), 0, 3) if state == S.ACTIVE else 4
		art.draw_frame(self, "fx_rime_lance", f, foot, 1, Color.WHITE, Vector2(float(fs[0]), float(fs[1])), Vector2(float(pv[0]), float(pv[1]) + 1.0))

## fx_rime_veil in front during rime_veil ACTIVE, anchored at meta anchors.veil_anchor (flips with facing).
func _draw_veil_fx(at: Vector2) -> void:
	var d := art.fx("fx_rime_veil")
	if state != S.ACTIVE or not bool(attack.get("veil", false)) or d.is_empty():
		return
	var fs: Array = d.get("frame_size", [96, 48])
	var pv: Array = d.get("pivot", [0, 24])
	var act := maxf(float(attack.get("active", 0.2)), 0.01)
	var anc: Array = (art.meta.get("anchors", {}) as Dictionary).get("veil_anchor", [24, -56])
	art.draw_frame(self, "fx_rime_veil", clampi(int(state_t / act * 4.0), 0, 3), CreatureArt.anchor(at, anc, facing), facing, Color.WHITE, Vector2(float(fs[0]), float(fs[1])), Vector2(float(pv[0]), float(pv[1])))
