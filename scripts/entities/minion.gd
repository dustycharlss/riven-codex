class_name Minion
extends Node2D
## A summoned ally: orbits the raiser, then dashes to a foe. Never targets townsfolk or the player.

var kind := "ashward"
var owner_player: Player
var world: World
var hp := 20.0
var max_hp := 20.0
var life := 40.0
var orbit_angle := 0.0
var dash_cd := 0.0
var dashing := false
var dash_target: Node2D = null
var dead := false
var _hit_lock := 0.0
# Squid's strips (assets/minions/<kind>/): idle loop, dash once, vanish once. Null art keeps the placeholder _draw below.
var art: CreatureArt = null
var face := 1
var _idle_t := 0.0
var _dash_t := 0.0
var _settle_t := 0.0
var _was_dashing := false
var _vanish_t := 0.0
var _appear_t := 0.0
var _windup_t := 0.0

const SIZE := Vector2(16, 16)
const WINDUP := 0.18   # hold before the dash moves so the windup tell can read


func _ready() -> void:
	add_to_group("minions")
	z_index = 8
	var d: Dictionary = Summons.minion_def(kind)
	max_hp = float(d.get("hp", 20))
	hp = max_hp
	life = float(d.get("duration", 40.0))
	art = CreatureArt.for_kind(kind)
	if art != null and not art.has_anim("idle"):
		art = null
	# Appear is vanish played backwards (empty frame first, then the body gathers). Skip when motion is reduced.
	if art != null and art.has_anim("vanish") and not Settings.reduce_motion:
		var v: Dictionary = art.anim("vanish")
		_appear_t = float(v.get("frames", 8)) / maxf(float(v.get("fps", 10)), 0.001)
	set_physics_process(true)


func hurtbox() -> Rect2:
	return Rect2(global_position - SIZE * 0.5, SIZE)


func take_hit(dmg: float) -> void:
	if dead:
		return
	hp -= dmg
	if hp <= 0.0:
		_die()


func _die() -> void:
	if dead:
		return
	dead = true
	remove_from_group("minions")
	dashing = false
	if art == null or not art.has_anim("vanish"):
		queue_free()


func _physics_process(delta: float) -> void:
	if dead:
		# vanish: a smooth one-way dissolve (8 f at 10 fps, the last frame is empty), then the node goes
		_vanish_t += delta
		if art == null or _vanish_t >= float(art.anim("vanish").get("frames", 8)) / float(art.anim("vanish").get("fps", 10)):
			queue_free()
		queue_redraw()
		return
	if owner_player == null or not is_instance_valid(owner_player):
		_die()
		return
	life -= delta
	if life <= 0.0:
		_die()
		return
	dash_cd = maxf(dash_cd - delta, 0.0)
	_hit_lock = maxf(_hit_lock - delta, 0.0)
	if _appear_t > 0.0:
		_appear_t = maxf(_appear_t - delta, 0.0)
	var d: Dictionary = Summons.minion_def(kind)
	var radius := float(d.get("orbit", 32))
	orbit_angle += 1.15 * delta
	var home: Vector2 = owner_player.global_position + Vector2(cos(orbit_angle), sin(orbit_angle) * 0.45) * radius
	# Stay above the local floor so a dash does not bury the sprite (not the world surface — that would yank a cave roost up).
	if world:
		var cell := World.to_cell(home)
		for dy in range(0, 10):
			if world.is_solid_cell(Vector2i(cell.x, cell.y + dy)):
				home.y = minf(home.y, float((cell.y + dy) * World.TILE) - 6.0)
				break
	if dashing and (dash_target == null or not is_instance_valid(dash_target) or (dash_target is Enemy and (dash_target as Enemy).state == Enemy.S.DEAD)):
		dashing = false
		dash_target = null
	if not dashing:
		var foe := _acquire()
		if foe and dash_cd <= 0.0 and _appear_t <= 0.0:
			dashing = true
			dash_target = foe
			dash_cd = Summons.DASH_GAP
			_dash_t = 0.0
			_windup_t = WINDUP
			var mark: Array = d.get("mark", [200, 160, 70])
			Summons.spark(global_position, Color8(int(mini(int(mark[0]), 246)), int(mini(int(mark[1]), 246)), int(mini(int(mark[2]), 246))))
		else:
			if absf(home.x - global_position.x) > 1.5:
				face = 1 if home.x > global_position.x else -1
			global_position = global_position.move_toward(home, Summons.ORBIT_SPEED * delta)
	else:
		var at: Vector2 = dash_target.global_position
		if absf(at.x - global_position.x) > 2.0:
			face = 1 if at.x > global_position.x else -1
		# Windup hold: the lean-back tell plays, then the lunge starts.
		if _windup_t > 0.0:
			_windup_t = maxf(_windup_t - delta, 0.0)
		else:
			var dash_spd := float(d.get("dash", 140))
			global_position = global_position.move_toward(at, dash_spd * delta)
			if _hit_lock <= 0.0 and dash_target is Enemy and hurtbox().intersects((dash_target as Enemy).hurtbox()):
				(dash_target as Enemy).take_hit(float(d.get("damage", 6)), Vector2.ZERO, {"poise": 1.0})
				_hit_lock = 0.35
				dashing = false
				dash_target = null
				dash_cd = Summons.DASH_GAP
			elif global_position.distance_to(at) <= 4.0:
				dashing = false
				dash_target = null
	_clip_tick(delta)
	queue_redraw()


## Clip timers. idle always runs; dash starts when the dash starts (windup 0-1, lunge 2-3 held while travelling);
## when the dash ends the settle frames 4-5 play for 0.3 s, then back to idle.
func _clip_tick(delta: float) -> void:
	_idle_t += delta
	if dashing:
		_dash_t += delta
		_settle_t = 0.0
	else:
		if _was_dashing:
			_settle_t = 0.0001
		if _settle_t > 0.0:
			_settle_t += delta
			if _settle_t >= 0.3:
				_settle_t = 0.0
				_dash_t = 0.0
	_was_dashing = dashing


func _art_frame() -> Array:
	if dead:
		return ["vanish", art.clip_frame("vanish", _vanish_t)]
	if _appear_t > 0.0 and art.has_anim("vanish"):
		var v: Dictionary = art.anim("vanish")
		var n := int(v.get("frames", 8))
		var dur := float(n) / maxf(float(v.get("fps", 10)), 0.001)
		# Vanish played backwards: empty last frame first, then the body gathers in.
		var elapsed := clampf(dur - _appear_t, 0.0, dur)
		return ["vanish", n - 1 - art.clip_frame("vanish", elapsed)]
	if dashing:
		return ["dash", mini(art.clip_frame("dash", _dash_t), 3)]
	if _settle_t > 0.0:
		return ["dash", 4 + mini(int(_settle_t / 0.15), 1)]
	return ["idle", 0 if Settings.reduce_motion else art.clip_frame("idle", _idle_t)]


func _acquire() -> Enemy:
	if owner_player == null or not owner_player.is_inside_tree():
		return null
	var tree := owner_player.get_tree()
	if tree == null:
		return null
	var best: Enemy = null
	var best_d := Summons.ACQUIRE
	for n: Node in tree.get_nodes_in_group("enemies"):
		if not (n is Enemy) or not is_instance_valid(n):
			continue
		var e := n as Enemy
		if e.state == Enemy.S.DEAD:
			continue
		# Never townsfolk, traders, or anything marked civil.
		if e.is_in_group("traders") or e.get("is_town") == true:
			continue
		var dist := global_position.distance_to(e.global_position)
		if dist < best_d:
			best_d = dist
			best = e
	return best


func _draw() -> void:
	if art != null:
		var af := _art_frame()
		art.draw_frame(self, String(af[0]), int(af[1]), Vector2.ZERO, face)
		if not dead:
			var fr := clampf(life / maxf(float(Summons.minion_def(kind).get("duration", 40.0)), 0.001), 0.0, 1.0)
			draw_rect(Rect2(-6, -13, int(round(12.0 * fr)), 1), Color8(200, 180, 120))
			Summons.draw_particles(self)
		return
	# Code-drawn placeholder (no strips for this kind). Steady colours, cap 246, no pulse.
	if dead:
		return
	var d: Dictionary = Summons.minion_def(kind)
	var body_a: Array = d.get("body", [140, 130, 110])
	var mark_a: Array = d.get("mark", [200, 160, 70])
	var body := Color8(int(mini(int(body_a[0]), 246)), int(mini(int(body_a[1]), 246)), int(mini(int(body_a[2]), 246)))
	var mark := Color8(int(mini(int(mark_a[0]), 246)), int(mini(int(mark_a[1]), 246)), int(mini(int(mark_a[2]), 246)))
	draw_rect(Rect2(-8, -8, 16, 16), body)
	draw_rect(Rect2(-8, -8, 16, 16), Color8(40, 36, 32), false, 1.0)
	draw_rect(Rect2(-4, -4, 8, 8), mark)
	# A short life pip, steady (no pulse).
	var frac := clampf(life / maxf(float(d.get("duration", 40.0)), 0.001), 0.0, 1.0)
	draw_rect(Rect2(-8, -10, int(round(16.0 * frac)), 1), Color8(200, 180, 120))
	Summons.draw_particles(self)
