## Data-driven enemy (data/enemies.json). Kinds: cinderhide, pitchurn, keywarden, glasschoir.
## Every attack carries one answer and a shape glyph (ENEMY_ROSTER.md telegraph language):
##   diamond = parry, chevron_down + floor line = jump, chevron_side = dodge, white pulse = delayed.
## Pose ids (rear/flat/lunge/spit/dive) drive the per-body placeholder art in _draw.
class_name Enemy
extends CharacterBody2D

enum S { CHASE, WINDUP, HOLD, ACTIVE, RECOVERY, FLINCH, STAGGER, LAUNCHED, DEAD }

var SIZE := Vector2(22, 16)
const GRAVITY := 900.0

var kind := "cinderhide"
var def: Dictionary = {}
var world: World
var state: S = S.CHASE
var state_t := 0.0
var max_hp := 60.0
var hp := 60.0
var poise := 30.0
var max_poise := 30.0
var facing := -1
var attack_name := ""
var attack: Dictionary = {}
var hold_time := 0.0
var attack_resolved := false
var ignite_stacks := 0
var ignite_t := 0.0
var hitstop := 0.0
var hitstop_frame := -1   # physics frame the current hit-stop landed on
var flash := 0.0          # hit tint timer (warm modulate, eased; never a white full-sprite flash)
const TINT_TIME := 0.1    # ~6 frames
const TINT := Color(1.25, 1.1, 1.0)
const HIT_FLASH := Color(2.2, 2.0, 1.9)   # brighter hit flash with Reduced Motion / Comfort off
var art: CreatureArt = null
var anim_t := 0.0         # clip time for idle/move/hurt/stagger/death
var last_anim := ""
var gale_airborne := false
var rng := RandomNumberGenerator.new()
var force_attack := ""   # tests/shots: force next attack ("maul"/"tail_sweep")
var force_no_delay := false
var last_outcome := ""
var stagger_time := 0.9
var root_t := 0.0          # Bind/root: can't move, can still swing if in reach
var damage_mult := 1.0
var hp_mult := 1.0
var flying := false
var hover := 0.0           # flyers keep this many px above the ground
var fired := false
# house raids (HOUSE_RAIDS.md §5): raiders leash to the lot and go door -> barricade -> chest
var raider := false
var raid: Node = null            # RaidDirector
var raid_target: Node2D = null   # RaidPiece being attacked / walked to
var fleeing := 0.0               # > 0: walking off the lot after the raid ended
var slow_t := 0.0                # ward totem pulse: move + windup speed x slow_mult
var slow_mult := 1.0
const ProjectileScript := preload("res://scripts/entities/enemy_projectile.gd")
## Step 6 debuffs (slow / weaken / vulnerable / poison; root and burn map onto root_t / ignite_stacks).
var status := StatusSet.new()

func apply_status(id: String, dur: float, stacks := 1) -> void:
	match id:
		"root":
			root_t = maxf(root_t, dur)
		"burn":
			ignite_stacks = mini(ignite_stacks + stacks, 5)
			ignite_t = maxf(ignite_t, dur)
		_:
			status.apply(id, dur, stacks)

## Move / windup speed factor: the ward totem pulse and the Slow debuff (the stronger one wins, they don't stack).
func slow_factor() -> float:
	var f := slow_mult if slow_t > 0.0 else 1.0
	if status.has("slow"):
		f = minf(f, StatusSet.SLOW_MULT)
	return f

## Outgoing damage: the raid tier multiplier and Weaken.
func out_mult() -> float:
	return damage_mult * (StatusSet.WEAKEN_MULT if status.has("weaken") else 1.0)

## Everything on this enemy for the icon row (steady): status set + root + burn.
func status_view() -> Dictionary:
	var v := status.to_dict()
	if root_t > 0.0:
		v["root"] = {"t": root_t, "dur": maxf(root_t, 1.0), "stacks": 1}
	if ignite_stacks > 0:
		v["burn"] = {"t": ignite_t, "dur": 4.0, "stacks": ignite_stacks}
	return v

func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1
	def = GameData.enemies.get(kind, {})
	art = CreatureArt.for_kind(kind)
	var sz: Array = def.get("size", [22, 16])
	SIZE = Vector2(float(sz[0]), float(sz[1]))
	flying = bool(def.get("flying", false))
	hover = float(def.get("hover", 0.0))
	max_hp = float(def.get("hp", 60)) * hp_mult
	hp = max_hp
	max_poise = float(def.get("poise", 30))
	poise = max_poise
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = SIZE
	shape.shape = rect
	add_child(shape)
	z_index = 4

func is_dead() -> bool:
	return state == S.DEAD

func hurtbox() -> Rect2:
	# Optional "hurt_size" (weather foes): the area the player hits, bottom-aligned with the body
	# so it grows up into the art. SIZE itself stays the collision body and feeds the attack rect.
	if def.has("hurt_size"):
		var h: Array = def.hurt_size
		var hs := Vector2(float(h[0]), float(h[1]))
		var bottom := SIZE.y * 0.5
		return Rect2(global_position + Vector2(-hs.x * 0.5, bottom - hs.y), hs)
	return Rect2(global_position - SIZE * 0.5, SIZE)

func _player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player

func _set_state(s: S) -> void:
	state = s
	state_t = 0.0

func _sync_build_mask() -> void:
	var want := 1
	if world != null and (not world.spans.is_empty() or not world.stairs.is_empty()):
		want = 1 | TilesetBuilder.LEAF_TOP_LAYER
	if collision_mask != want:
		collision_mask = want

func _physics_process(delta: float) -> void:
	_sync_build_mask()
	if hitstop > 0.0:
		if Engine.get_physics_frames() != hitstop_frame:   # the frame the hit landed does not count down
			hitstop -= delta
			if hitstop < 0.0001:
				hitstop = 0.0
		flash = maxf(flash - delta, 0.0)
		modulate = Color.WHITE.lerp(HIT_FLASH if Settings.flash_on() else TINT, ease(flash / TINT_TIME, 0.5)) if flash > 0.0 else Color.WHITE
		queue_redraw()
		return
	slow_t = maxf(slow_t - delta, 0.0)
	state_t += delta * (slow_factor() if state in [S.CHASE, S.WINDUP, S.HOLD] else 1.0)
	flash = maxf(flash - delta, 0.0)
	modulate = Color.WHITE.lerp(HIT_FLASH if Settings.flash_on() else TINT, ease(flash / TINT_TIME, 0.5)) if flash > 0.0 else Color.WHITE
	root_t = maxf(root_t - delta, 0.0)
	_tick_ignite(delta)
	if not status.fx.is_empty() and state != S.DEAD:
		hp -= status.tick(delta)
		if hp <= 0.0:
			_die()
	anim_t += delta
	if flying and state != S.DEAD and state != S.LAUNCHED and not (state in [S.WINDUP, S.HOLD, S.ACTIVE] and bool(attack.get("land", false))) and not (state == S.ACTIVE and String(attack.get("pose", "")) == "dive"):
		_hover(delta)
	elif not is_on_floor():
		velocity.y = minf(velocity.y + GRAVITY * delta, 420.0)
	var p := _player()
	match state:
		S.CHASE:
			_chase(p, delta)
		S.WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			if state_t >= float(attack.get("windup", 0.4)):
				if hold_time > 0.0:
					_set_state(S.HOLD)
				else:
					_go_active()
		S.HOLD:   # delayed strike: pose is held, then it snaps
			if state_t >= hold_time:
				_go_active()
		S.ACTIVE:
			var lunge := float(attack.get("lunge", 0.0))
			if lunge > 0.0 and state_t < 0.08:
				velocity.x = facing * lunge
				if flying and String(attack.get("pose", "")) == "dive":
					velocity.y = 160.0   # scoops down at the player
			else:
				velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			_resolve_attack(p)
			if state_t >= float(attack.get("active", 0.4)):
				_set_state(S.RECOVERY)
		S.RECOVERY:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			if state_t >= float(attack.get("recovery", 0.4)):
				rest_t = float(ai_def().get("rest", 0.5))   # the short pause after each attack
				ai = "rest"
				_set_state(S.CHASE)
		S.FLINCH:
			velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
			if state_t >= 0.2:
				_set_state(S.CHASE)
		S.STAGGER:
			velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
			if state_t >= stagger_time:
				poise = max_poise
				stagger_time = 0.9
				_set_state(S.CHASE)
		S.LAUNCHED:
			if state_t > 0.1 and is_on_floor():
				if gale_airborne:
					gale_airborne = false
					Sfx.play("spell_gale_land")
				_set_state(S.FLINCH)
		S.DEAD:
			velocity.x = 0.0
			if state_t >= death_time():
				queue_free()
	if root_t > 0.0:
		velocity.x = 0.0
	if world != null and world.liquids != null and world.liquids.ready and state != S.DEAD:
		var liquid := world.liquids.at_point(global_position)
		if liquid == Liquids.WATER:
			if state != S.LAUNCHED:
				velocity.x *= pow(0.25, delta) if absf(velocity.x) > 65.0 else 1.0
				velocity.y = move_toward(velocity.y, clampf(velocity.y, -90.0, 45.0), 900.0 * delta)
		elif liquid == Liquids.LAVA:
			hp -= 8.0 * delta
			if hp <= 0.0:
				_die()
	move_and_slide()
	queue_redraw()

## Flyers bob toward a height above the floor beneath them (slow, no sudden snaps).
func _hover(delta: float) -> void:
	var cell := World.to_cell(global_position)
	var floor_y := global_position.y + 200.0
	if world:
		for dy in 16:
			if GameData.is_solid(world.get_tile(cell + Vector2i(0, dy))):
				floor_y = float((cell.y + dy) * World.TILE)
				break
	var want := floor_y - hover - SIZE.y * 0.5
	if state == S.WINDUP and attack_name == "glass_dive":
		want -= SIZE.y   # lifts one body-height before the dive
	velocity.y = move_toward(velocity.y, clampf((want - global_position.y) * 3.0, -90.0, 90.0), 400.0 * delta)

## Step 6 AI (data/enemies.json "ai"): each archetype has a preferred range band and a pattern.
##   melee  : approach -> hold at its reach (stops walking in) -> windup -> recover -> rest (backs off a step, holds)
##   ranged : approach to the band, hold / strafe inside it, retreat when the player closes past its near edge
##            (cornered against a wall: the close-range attack instead) -> windup -> recover -> rest
##   rusher : keeps closing as its pattern (the Cinderhide stalker), still rests briefly after each attack
## `ai` is the sub-state inside S.CHASE: idle / approach / hold / strafe / retreat / rest. WINDUP / RECOVERY are the
## attack-with-windup and recover states. After RECOVERY a `rest_t` pause (no new attack) stops them sticking.
var ai := "idle"
var rest_t := 0.0
var _strafe_dir := 1

func ai_def() -> Dictionary:
	return def.get("ai", {"pattern": "melee", "band": [0, float(def.get("attack_range", 26))], "rest": 0.5})

func pattern() -> String:
	return String(ai_def().get("pattern", "melee"))

func _halt(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 700.0 * delta)

func _chase(p: Player, delta: float) -> void:
	if raider and raid and raid.has_method("drive_raider") and raid.drive_raider(self, p, delta):
		return
	rest_t = maxf(rest_t - delta, 0.0)
	if p == null or p.state == Player.S.DEAD:
		ai = "idle"
		_halt(delta)
		return
	var dx := p.global_position.x - global_position.x
	var dist := absf(dx)
	if dist > float(def.get("aggro_range", 220)) or absf(p.global_position.y - global_position.y) > 120.0 + hover:
		ai = "idle"
		_halt(delta)
		return
	var toward := 1 if dx > 0.0 else -1
	var reach := float(def.get("attack_range", 26))
	var band: Array = ai_def().get("band", [0, reach])
	var ready := rest_t <= 0.0 and state_t > 0.35
	match pattern():
		"rusher":
			ai = "approach"
			facing = toward
			if dist <= reach + 4.0 and ready:
				start_attack(_pick_attack())
				return
			walk(toward, delta)
		"ranged":
			var near := float(band[0])
			var far := float(band[1])
			if dist < near:
				if is_on_wall() and ready:   # cornered: the close answer (kiln stomp)
					facing = toward
					start_attack(_close_attack())
					return
				ai = "retreat"
				walk(-toward, delta, 0.8)
				facing = toward   # backs off facing the player
			elif dist > far:
				ai = "approach"
				walk(toward, delta)
			else:
				facing = toward
				if ready:
					start_attack(_ranged_attack())
					return
				ai = "strafe" if rest_t > 0.0 else "hold"
				if rest_t > 0.0 and is_on_floor():   # a slow sidestep inside the band while it rests
					var nx := global_position.x + _strafe_dir * 8.0
					if absf(p.global_position.x - nx) < near + 4.0 or absf(p.global_position.x - nx) > far - 4.0:
						_strafe_dir = -_strafe_dir
					walk(_strafe_dir, delta, 0.35)
					facing = toward
				else:
					_halt(delta)
		_:   # melee
			facing = toward
			if dist <= reach + 4.0:
				if ready:
					start_attack(_pick_attack())
					return
				if rest_t > 0.0 and dist < reach - 2.0:
					ai = "rest"
					walk(-toward, delta, 0.5)   # a step back while it rests
					facing = toward
				else:
					ai = "hold"
					_halt(delta)
			elif rest_t > 0.0:
				ai = "rest"
				_halt(delta)
			else:
				ai = "approach"
				walk(toward, delta)

func _ranged_attack() -> String:
	if force_attack != "":
		return _pick_attack()
	for k: String in (def.get("attacks", {}) as Dictionary).keys():
		if (def.attacks[k] as Dictionary).has("projectile"):
			return k
	return _pick_attack()

func _close_attack() -> String:
	if force_attack != "":
		return _pick_attack()
	for k: String in (def.get("attacks", {}) as Dictionary).keys():
		if not (def.attacks[k] as Dictionary).has("projectile"):
			return k
	return _pick_attack()

## Walk one step toward `dir` (hops terrain steps); slowed by a ward totem pulse.
func walk(dir: int, delta: float, speed_scale := 1.0) -> void:
	facing = dir
	var sp := float(def.get("speed", 55)) * speed_scale * slow_factor()
	velocity.x = move_toward(velocity.x, dir * sp, 500.0 * delta)
	if not flying and is_on_floor() and is_on_wall() and not (raid_target and raid_target.has_method("blocks") and raid_target.blocks()):
		velocity.y = -280.0   # hop up terrain steps (not over a door or barricade it is meant to break)

func _pick_attack() -> String:
	if force_attack != "":
		var f := force_attack
		force_attack = ""
		return f
	var atks: Dictionary = def.get("attacks", {})
	var roll := rng.randf()
	var acc := 0.0
	for k in atks.keys():
		acc += float(atks[k].get("weight", 1.0))
		if roll <= acc:
			return k
	return atks.keys()[0]

func start_attack(name: String) -> void:
	attack_name = name
	attack = def.attacks[name]
	hold_time = 0.0
	if not force_no_delay and rng.randf() < float(attack.get("delay_chance", 0.0)):
		hold_time = float(attack.get("delay", 0.0))
	attack_resolved = false
	fired = false
	if has_meta("piece_hit"):
		remove_meta("piece_hit")
	if has_meta("trader_hit"):
		remove_meta("trader_hit")
	_set_state(S.WINDUP)
	# audio: answer stinger (Combat bus, not ducked) + this creature's windup, both at windup start
	Sfx.play("tell_" + answer_of(attack))
	Sfx.play("enemy_%s_%s_windup" % [kind, name])

func _go_active() -> void:
	_set_state(S.ACTIVE)
	Sfx.play("enemy_%s_%s_%s" % [kind, attack_name, "spit" if attack.has("projectile") else "impact"])

## "parry" | "dodge" | "jump" — from the glyph (shape language), falling back to the roster's answer text.
static func answer_of(a: Dictionary) -> String:
	match String(a.get("glyph", "")):
		"diamond": return "parry"
		"chevron_side": return "dodge"
		"chevron_down": return "jump"
	var t := String(a.get("answer", "jump" if a.get("low", false) else "parry"))
	return t.split(" ")[0]

## Delayed-strike outline alpha: always steady (comfort: no pulsing, including when Reduce motion is off).
static func hold_alpha(_t: float) -> float:
	return 1.0

func death_time() -> float:
	if art and art.has_anim("death"):
		var a := art.anim("death")
		return float(a.get("frames", 8)) / float(a.get("fps", 10.0)) + 0.4
	return 0.6

func attack_rect() -> Rect2:
	var reach := float(attack.get("reach", 26))
	var low: bool = attack.get("low", false)
	var x0 := global_position.x + (SIZE.x * 0.5 - 4 if facing > 0 else -SIZE.x * 0.5 + 4 - reach)
	if low:
		return Rect2(Vector2(x0, global_position.y + SIZE.y * 0.5 - 8), Vector2(reach, 8))
	var extra := hover + SIZE.y if flying else 0.0   # a dive sweeps from the body down to the floor
	return Rect2(Vector2(x0, global_position.y - SIZE.y * 0.5 - 6), Vector2(reach, SIZE.y + 6 + extra))

func _resolve_attack(p: Player) -> void:
	if attack.has("projectile"):
		if not fired:
			fired = true
			attack_resolved = true
			_fire_projectile()
		return
	if raider and raid_target and is_instance_valid(raid_target) and raid_target.has_method("take_damage") and not has_meta("piece_hit"):
		var ar := attack_rect().grow(2.0)
		if String(raid_target.get("kind")).ends_with("_wall"):
			ar = ar.grow_individual(0, 64, 0, 0)   # breach target sits above the doorway: vertical leniency
		if ar.intersects(raid_target.rect()):
			set_meta("piece_hit", true)
			raid_target.take_damage(float(attack.damage) * out_mult(), kind in ["pitchurn", "cinderhide"])
	if raider and not has_meta("trader_hit"):   # a raider's swing can clip a defending trader (never a target)
		for tr: Node in get_tree().get_nodes_in_group("traders"):
			if tr.has_method("take_raider_hit") and attack_rect().intersects(tr.hit_rect()):
				set_meta("trader_hit", true)
				tr.take_raider_hit(float(attack.damage) * out_mult())
	if attack_resolved or p == null:
		return
	var r := attack_rect()
	var low: bool = attack.get("low", false)
	var hit := r.intersects(p.hurtbox())
	# a sweep that passes under an airborne player counts as "jumped"
	if low and not hit and not p.is_on_floor():
		var px := p.global_position.x
		if px >= r.position.x - 4 and px <= r.end.x + 4 and p.global_position.y > global_position.y - 70:
			hit = true
	if hit:
		attack_resolved = true
		last_outcome = p.receive_attack({"damage": float(attack.damage) * out_mult(), "low": low, "parryable": bool(attack.get("parryable", true))}, self)
	# A swing can also clip a minion (they are not townsfolk).
	for n: Node in get_tree().get_nodes_in_group("minions"):
		if n is Minion and is_instance_valid(n) and not (n as Minion).dead and r.intersects((n as Minion).hurtbox()):
			(n as Minion).take_hit(float(attack.damage) * out_mult())

## pitch_glob: slow moving hurtbox from the mouth (4 px/frame). Not parryable: the dodge lesson.
func _fire_projectile() -> void:
	var pd: Dictionary = attack.projectile
	var b: Node2D = ProjectileScript.new()
	b.owner_enemy = self
	b.dir = facing
	b.speed = float(pd.get("speed", 240.0))
	b.radius = float(pd.get("radius", 4.0))
	b.life = float(pd.get("life", 0.6))
	b.atk = {"damage": float(attack.damage) * out_mult(), "low": false, "parryable": bool(attack.get("parryable", false))}
	b.glow = Color(def.get("glow", "#f69a3c"))
	b.world = world
	b.position = global_position + Vector2(facing * (SIZE.x * 0.5 + 2), -SIZE.y * 0.25)
	get_parent().add_child(b)

func on_parried() -> void:
	hitstop = 0.08
	hitstop_frame = Engine.get_physics_frames()
	poise -= max_poise * 0.6
	velocity.x = -facing * 80.0
	if poise <= 0.0:
		_set_state(S.STAGGER)
	else:
		_set_state(S.RECOVERY)   # parry opens the full recovery punish window

func take_hit(dmg: float, knock: Vector2, opts: Dictionary = {}) -> void:
	if state == S.DEAD:
		return
	dmg *= 1.0 + StatusSet.VULN_PER * status.stacks("vulnerable")
	hp -= dmg
	for st: Array in opts.get("status", []):
		apply_status(String(st[0]), float(st[1]), int(st[2]) if st.size() > 2 else 1)
	Sfx.play("enemy_hit")
	flash = TINT_TIME
	hitstop = float(opts.get("hitstop", 0.05))   # melee passes its hit-stop by weight
	hitstop_frame = Engine.get_physics_frames()
	if opts.has("root"):
		root_t = maxf(root_t, float(opts.root))
	if opts.has("ignite"):
		ignite_stacks = mini(ignite_stacks + int(opts.ignite), 5)
		ignite_t = 4.0
	poise -= float(opts.get("poise", 0.0))
	var m := get_tree().get_first_node_in_group("main")
	if m:
		m.spawn_float("%d" % int(dmg), Color("#ffd27a"), global_position + Vector2(0, -16))
	if hp <= 0.0:
		_die()
		return
	Sfx.play("enemy_%s_hurt" % kind)
	if opts.get("launch", false):
		gale_airborne = bool(opts.get("gale", false))
		velocity = knock
		_set_state(S.LAUNCHED)
		return
	if opts.has("stagger") or poise <= 0.0:
		if opts.has("stagger"):
			stagger_time = float(opts.stagger)
		velocity.x = knock.x
		_set_state(S.STAGGER)
		return
	# super armor during wind-up/active: lights don't interrupt a telegraphed attack
	if state in [S.WINDUP, S.HOLD, S.ACTIVE]:
		return
	velocity.x = knock.x
	if knock.y < 0.0:
		velocity.y = knock.y
	if state != S.LAUNCHED:
		_set_state(S.FLINCH)

func _tick_ignite(delta: float) -> void:
	if ignite_stacks <= 0:
		return
	ignite_t -= delta
	hp -= 2.0 * ignite_stacks * delta
	if ignite_t <= 0.0:
		ignite_stacks = 0
	if hp <= 0.0 and state != S.DEAD:
		_die()

func _die() -> void:
	_set_state(S.DEAD)
	Sfx.play("enemy_%s_death" % kind)
	remove_from_group("enemies")
	collision_layer = 0
	_drop_page()
	if world and not raider:
		Quests.note_kill(world, kind)
	Achievements.on_kill(self, kind)
	if world:
		for item in def.get("drops", {}).keys():
			var r: Array = def.drops[item]
			var n := rng.randi_range(int(r[0]), int(r[1]))
			if n > 0:
				world.spawn_drop(item, global_position, n)
		# gear material: there is no dedicated frost foe yet, so the glass Glasschoir (0-1) and any foe that falls in
		# the Frost reach (1) drop a rime shard. Raiders never drop gear materials.
		if not raider and (kind == "glasschoir" or world.biome_name_at(global_position) == "Frost reach"):
			var rs := 1 if world.biome_name_at(global_position) == "Frost reach" else rng.randi_range(0, 1)
			if rs > 0:
				world.spawn_drop("rime_shard", global_position, rs)
		var shard := HollowWake.roll_drop(world, rng, raider, self is Boss)
		if shard != "":
			world.spawn_drop(shard, global_position, 1)

# --- placeholder pixel art, one branch per body; glyphs are shared ------------
func pose() -> String:
	if state in [S.WINDUP, S.HOLD]:
		return String(attack.get("pose", "rear"))
	if state == S.ACTIVE:
		return "strike"
	if state == S.STAGGER:
		return "stagger"
	return "idle"

func windup_progress() -> float:
	if state == S.WINDUP:
		return minf(state_t / maxf(float(attack.get("windup", 0.5)), 0.01), 1.0)
	return 1.0 if state == S.HOLD else 0.0

func _draw() -> void:
	var body := Color(def.get("color", "#5a3a33"))
	var glow := Color(def.get("glow", "#f67a2f"))
	if art != null and _draw_art():
		_draw_status()
		return
	if state == S.DEAD:
		var a := 1.0 - state_t / 0.6
		for i in 6:   # collapses into ash / cinders / glass dust (no gore)
			draw_rect(Rect2(-10 + i * 4, SIZE.y * 0.5 - 4 - state_t * 20.0 * (i % 3), 2, 2), Color(glow, a))
		draw_rect(Rect2(-11, SIZE.y * 0.5 - 3, 22, 3), Color(0.25, 0.22, 0.22, a))
		return
	var top := 0.0
	match String(def.get("body", "quadruped")):
		"urn": top = _draw_urn(body, glow)
		"husk": top = _draw_husk(body, glow)
		"moth": top = _draw_moth(body, glow)
		"mite": top = _draw_mite(body, glow)
		_: top = _draw_quadruped(body, glow)
	_draw_glyphs(glow, top)
	_draw_status()

func _draw_status() -> void:
	if state == S.DEAD:
		return
	if root_t > 0.0:   # glass shackles at the feet (shape cue)
		var fy := SIZE.y * 0.5
		draw_rect(Rect2(-12, fy - 2, 24, 2), Color(0.8, 0.92, 1.0, 0.9))
		for i in 4:
			draw_rect(Rect2(-11 + i * 6, fy - 5, 2, 5), Color(0.8, 0.92, 1.0, 0.9))
	var sv := status_view()
	if not sv.is_empty():   # steady icons + timer bars above the HP bar (no flash, no pulse)
		StatusSet.draw_row(self, sv, Vector2(-sv.size() * 6.0, -SIZE.y * 0.5 - 24), ThemeDB.fallback_font, 12.0)
	if hp < max_hp:
		var by := -SIZE.y * 0.5 - 10
		draw_rect(Rect2(-10, by, 20, 2), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-10, by, 20 * clampf(hp / max_hp, 0, 1), 2), Color("#e05a4a"))

# --- Squid's strips ------------------------------------------------------------
## Floor point (pivot) in local space. Flyers draw hover frames above the landed point.
func art_pivot() -> Vector2:
	var y := SIZE.y * 0.5
	if flying and not is_on_floor():
		y += hover
	return Vector2(0, y)

func _art_attack_anim() -> String:
	return String(attack.get("anim", attack_name))

## Returns false when this state has no strip (falls back to placeholder art).
func _draw_art() -> bool:
	var at := art_pivot()
	var name := ""
	var fr := 0
	match state:
		S.WINDUP, S.HOLD, S.ACTIVE, S.RECOVERY:
			name = _art_attack_anim()
			if not art.has_anim(name):
				return false
			var ph := {S.WINDUP: "windup", S.HOLD: "hold", S.ACTIVE: "active", S.RECOVERY: "recovery"}[state] as String
			var dur := float(attack.get(ph, 0.4)) if ph != "hold" else hold_time
			fr = art.attack_frame(name, ph, state_t, dur)
		S.DEAD:
			name = "death"
			fr = art.clip_frame(name, state_t)
		S.STAGGER:
			name = "stagger"
			fr = art.clip_frame(name, state_t)
		S.FLINCH, S.LAUNCHED:
			name = "hurt"
			fr = art.clip_frame(name, state_t)
		_:
			name = "move" if absf(velocity.x) > 6.0 or (flying and not is_on_floor()) else "idle"
			if not art.has_anim(name):
				name = "walk" if art.has_anim("walk") else "idle"
			if name != last_anim:
				last_anim = name
				anim_t = 0.0
			fr = art.clip_frame(name, anim_t)
	if not art.has_anim(name):
		return false
	var a := art.anim(name)
	# jump floor line under everything else
	if state == S.WINDUP and a.has("floor_line"):
		_draw_floor_line(a, at)
	art.draw_frame(self, name, fr, at, facing)
	if state == S.HOLD and a.has("hold_outline"):
		art.draw_frame(self, String(a.hold_outline), 0, at, facing, Color(1, 1, 1, hold_alpha(state_t)))
	# answer glyph from the tell frame (or the whole windup) until ACTIVE
	if (state == S.WINDUP or state == S.HOLD) and a.has("glyph_anchor"):
		var g := CreatureArt.glyph(String(a.get("glyph", "diamond")))
		if g:
			var ga := CreatureArt.anchor(at, a.glyph_anchor, facing)
			var sz := g.get_size()
			var flip := facing < 0 and String(a.get("glyph", "")) == "chevron_side"
			draw_set_transform(ga, 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
			draw_texture_rect(g, Rect2(-sz * 0.5, sz), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

func _draw_floor_line(a: Dictionary, at: Vector2) -> void:
	var t := art.texture(String(a.floor_line))
	if t == null:
		return
	var reach := float(a.get("reach_px", attack.get("reach", 32)))
	var k := clampi(int(floor(windup_progress() * 4.0)), 0, 3)
	var h := 6.0
	var src := Rect2(Vector2(k * reach, 0), Vector2(reach, h))
	var dirs: Array = [facing, -facing] if bool(a.get("both_ways", false)) else [facing]
	for d: int in dirs:   # flipped transform, not a negative-width rect (that keeps its left edge)
		draw_set_transform(Vector2(at.x, 0.0), 0.0, Vector2(signf(d), 1.0))
		draw_texture_rect_region(t, Rect2(Vector2(0.0, at.y - h), Vector2(reach, h)), src)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Shared telegraph language. `top` = y of the head/crest anchor in local space.
func _draw_glyphs(glow: Color, top: float) -> void:
	var f := float(facing)
	if state == S.WINDUP or state == S.HOLD:
		var prog := windup_progress()
		var g := String(attack.get("glyph", "chevron_down" if attack.get("low", false) else "diamond"))
		var c := Vector2(f * SIZE.x * 0.3, top - 10)
		match g:
			"diamond":
				var s := 2.0 + prog * 4.0
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, 0), c + Vector2(0, s), c + Vector2(-s, 0)]), Color(1, 0.85, 0.4, 0.95))
			"chevron_side":
				var s2 := 3.0 + prog * 3.0
				for k in 2:   # double arrow pointing the travel direction
					var o := c + Vector2(f * k * 5.0, 0)
					draw_colored_polygon(PackedVector2Array([o + Vector2(-f * s2, -s2), o + Vector2(f * s2, 0), o + Vector2(-f * s2, s2), o + Vector2(-f * (s2 - 2), 0)]), Color(0.62, 0.86, 1.0, 0.95))
			_:
				var fy := SIZE.y * 0.5 - 1
				draw_line(Vector2(f * 8, fy), Vector2(f * (8 + float(attack.get("reach", 30)) * prog), fy), glow, 2.0)
				var c2 := Vector2(0, top - 10)
				draw_colored_polygon(PackedVector2Array([c2 + Vector2(-5, -3), c2 + Vector2(5, -3), c2 + Vector2(0, 3)]), Color(0.7, 1.0, 0.75, 0.95))
		if state == S.HOLD:   # delayed: white double outline, always steady (no pulse)
			var r2 := 7.0
			draw_polyline(PackedVector2Array([c + Vector2(0, -r2), c + Vector2(r2, 0), c + Vector2(0, r2), c + Vector2(-r2, 0), c + Vector2(0, -r2)]), Color(1, 1, 1, hold_alpha(state_t)), 1.0)
		if attack.has("projectile"):   # glob charging in the mouth
			draw_circle(Vector2(f * (SIZE.x * 0.5), -SIZE.y * 0.25), 1.0 + prog * 3.0, Color(glow, 0.95))
	elif state == S.ACTIVE and not attack.has("projectile"):
		var r := attack_rect()
		var lr := Rect2(r.position - global_position, r.size)
		if attack.get("low", false):
			draw_rect(lr, Color(1, 0.5, 0.2, 0.7))
		else:
			draw_rect(lr, Color(1, 0.9, 0.6, 0.35))
			draw_rect(lr, Color(1, 0.95, 0.8, 0.9), false, 1.0)

func _draw_mite(hide: Color, glow: Color) -> float:
	var w := SIZE.x * 0.5
	var h := SIZE.y * 0.5
	draw_rect(Rect2(-w + 1, -h + 2, SIZE.x - 2, SIZE.y - 3), hide)
	draw_rect(Rect2(-2, -h, 4, 3), glow)
	draw_rect(Rect2(-w, h - 3, 3, 3), hide.darkened(0.2))
	draw_rect(Rect2(w - 3, h - 3, 3, 3), hide.darkened(0.2))
	return -h

func _draw_quadruped(hide: Color, glow: Color) -> float:   # Cinderhide Stalker
	var f := float(facing)
	var body_y := 0.0
	var head_y := -4.0
	var low_pose := false
	match pose():
		"rear":
			head_y = -12.0
			body_y = -3.0
		"flat":
			low_pose = true
			body_y = 3.0
			head_y = 2.0
		"strike": head_y = -2.0
		"stagger": head_y = 3.0
	if not low_pose:
		for lx: float in [-8.0, -4.0, 4.0, 8.0]:
			draw_rect(Rect2(lx - 1, 3 + body_y * 0.3, 2, 5 - body_y * 0.3), hide.darkened(0.35))
	draw_rect(Rect2(-10, -4 + body_y, 20, 8), hide)
	draw_line(Vector2(-6, -2 + body_y), Vector2(-2, 1 + body_y), glow, 1.0)
	draw_line(Vector2(2, -3 + body_y), Vector2(6, 0 + body_y), glow, 1.0)
	var tail_curl := 4.0 if low_pose else 0.0
	draw_line(Vector2(-f * 10, -2 + body_y), Vector2(-f * (16 - tail_curl), -6 + body_y + tail_curl * 2.0), hide, 2.0)
	var hx := f * 12.0
	draw_rect(Rect2(hx - 4, head_y - 3, 8, 6), hide.lightened(0.1))
	draw_rect(Rect2(hx + f * 1 - 1, head_y - 2, 2, 2), glow)
	for i in 3:
		draw_rect(Rect2(hx - f * (4 + i * 3) - 1, head_y - 5 - (i % 2), 2, 3), glow.darkened(0.2))
	return head_y - 4.0

func _draw_urn(clay: Color, glow: Color) -> float:   # Pitchurn Spitter: walking kiln on two legs
	var f := float(facing)
	var h := SIZE.y * 0.5
	var drop := 0.0
	var lid := 0.0
	match pose():
		"flat": drop = 4.0
		"spit": lid = windup_progress() * 4.0
		"stagger": drop = 2.0
	var bunched := 2.0 if pose() == "flat" else 0.0
	for lx: float in [-4.0, 3.0]:
		draw_rect(Rect2(lx - bunched * signf(lx), h - 6 + drop * 0.5, 3, 6 - drop * 0.5), clay.darkened(0.3))
	draw_rect(Rect2(-8, -h + 6 + drop, 16, 12), clay)          # belly
	draw_rect(Rect2(-6, -h + 3 + drop, 12, 3), clay.lightened(0.08))   # neck
	draw_line(Vector2(-5, -h + 9 + drop), Vector2(-2, -h + 13 + drop), glow, 1.0)   # cracks leak pitch-light
	draw_line(Vector2(3, -h + 8 + drop), Vector2(5, -h + 14 + drop), glow, 1.0)
	# lid-face tips back during the glob tell
	var lid_c := Vector2(-f * lid, -h + 1 + drop - lid * 0.5)
	draw_rect(Rect2(lid_c.x - 7, lid_c.y, 14, 2), clay.lightened(0.2))
	draw_rect(Rect2(f * 3 - 1, -h + 4 + drop, 2, 2), glow)     # mouth slit
	return -h + drop - lid

func _draw_husk(plate: Color, core: Color) -> float:   # Keywarden Husk: tall lock-core construct
	var f := float(facing)
	var h := SIZE.y * 0.5
	var arm_y := -h + 14.0
	var kneel := 0.0
	var lean := 0.0
	match pose():
		"rear": arm_y = -h - 4.0 * windup_progress()
		"flat": kneel = 8.0
		"lunge": lean = 4.0
		"strike": arm_y = -h + 18.0
		"stagger": kneel = 3.0
	for lx: float in [-7.0, 3.0]:   # legs
		draw_rect(Rect2(lx, h - 12 + kneel * 0.6, 4, 12 - kneel * 0.6), plate.darkened(0.35))
	var tx := f * lean
	draw_rect(Rect2(tx - 10, -h + 8 + kneel, 20, 16), plate)                   # torso plate
	draw_rect(Rect2(tx - 6, -h + 1 + kneel, 12, 8), plate.lightened(0.1))      # helm
	draw_rect(Rect2(tx + f * 2 - 2, -h + 4 + kneel, 4, 1), Color(0.1, 0.1, 0.12))   # visor slit
	draw_rect(Rect2(tx - 3, -h + 13 + kneel, 6, 6), core)                      # lock-core
	draw_rect(Rect2(tx - 1, -h + 15 + kneel, 2, 3), plate.darkened(0.5))       # keyhole
	for side: float in [-1.0, 1.0]:   # gauntlets
		var ax := tx + side * 12.0
		draw_rect(Rect2(ax - 2, minf(arm_y, -h + 14.0) + kneel, 4, absf(-h + 22.0 - arm_y) + 2.0), plate.darkened(0.15))
	if pose() == "flat":   # gauntlet rakes the cobbles
		draw_rect(Rect2(tx + f * 12 - 3, h - 4, 6, 3), plate.darkened(0.1))
	return minf(arm_y, -h + 1.0 + kneel)

func _draw_moth(lead: Color, glass: Color) -> float:   # Glasschoir Moth: stained-glass wings
	var f := float(facing)
	var flap := sin(state_t * 10.0) * 3.0 if state == S.CHASE else 0.0
	var spread := 1.0
	match pose():
		"dive": spread = 0.4     # wings pin back
		"flat": spread = 1.6     # wings spread flat to the floor
	var wy := -2.0 + flap
	if pose() == "flat":
		wy = 4.0
	for side: float in [-1.0, 1.0]:
		var tip := Vector2(side * 14.0 * spread, wy - 4.0 * (1.0 if pose() != "flat" else 0.0))
		draw_colored_polygon(PackedVector2Array([Vector2(side * 2, -2), tip, Vector2(side * 10.0 * spread, wy + 4)]), Color(glass, 0.85))
		draw_polyline(PackedVector2Array([Vector2(side * 2, -2), tip, Vector2(side * 10.0 * spread, wy + 4), Vector2(side * 2, -2)]), lead, 1.0)
		draw_line(Vector2(side * 3, -1), Vector2(side * 9.0 * spread, wy + 1), Color("#8fd3ff"), 1.0)
	draw_rect(Rect2(-2, -5, 4, 10), lead)             # thorax
	draw_rect(Rect2(f * 2 - 1, -6, 2, 2), glass)      # eye
	return -8.0

## Step 6 loot: a foe (not a raider, not the boss) may drop a page of a variety card the hero doesn't know yet, so
## ranges / areas / buffs / debuffs show up early. 12 % (data/enemies.json "page_chance" overrides).
func _drop_page() -> void:
	if raider or is_in_group("boss"):
		return
	var m := get_tree().get_first_node_in_group("main") if is_inside_tree() else null
	if m == null or m.get("player") == null or (m.player as Player).character == null:
		return
	if rng.randf() >= float(def.get("page_chance", 0.12)):
		return
	var pool: Array = (GameData.loot_pages as Array).filter(func(id: String) -> bool: return not Unlocks.knows(m, id))
	if pool.is_empty():
		return
	var id: String = pool[rng.randi() % pool.size()]
	if Unlocks.grant_card(m, id) != "":
		m.spawn_float("Page: %s" % String(GameData.cards[id].get("name", id)), Color("#f2c46e"), global_position + Vector2(0, -26))
