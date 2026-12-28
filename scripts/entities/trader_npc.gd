## Ashpack Peddler (Squid art): stands at a trader camp, runs the shop, helps defend the house in raids.
## Shop: interact at the stall -> shop_open -> shop_loop + ShopPanel; close -> shop_open reversed -> idle.
## Raids (SLICE_GAPS §4): walks to the yard at T-10 (talk), idle facing raiders while active. HP 80 x tier;
## raiders never target him, only their swing rectangles can clip him. At 0 HP he is downed (lowered idle at 0.4x,
## invulnerable, no bolts) — he cannot die — and gets up 2 s after the raid ends, then walks home.
## The player can never hit him (he has no hurtbox in the enemies group).
class_name TraderNPC
extends Node2D

var art: CreatureArt
var anim := "idle"
var t := 0.0
var facing := 1
var reverse := false
var walk_to := Vector2.INF        # raid assist target / way home
var walk_queue: Array = []        # further points (e.g. crate drop, then home)
var raid_mode := ""               # "" | "warning" | "active"
var camp_key := ""
var kind := "peddler"
var is_town := false
var tier := 0
var home := Vector2.ZERO
var camp_pos := Vector2.ZERO      # the camp stall (home until he moves into a player room — Housing)
var max_hp := 80.0
var hp := 80.0
var downed := false
var get_up_t := 0.0
var flash := 0.0
const WALK_SPEED := 46.0
const TALK_RANGE := 28.0

func _ready() -> void:
	if kind == "":
		kind = "peddler"
	var art_id := "trader"
	if TownNpcs.is_town_key(kind):
		art_id = TownNpcs.art_kind(kind)
	art = CreatureArt.for_kind(art_id)
	z_index = 3
	add_to_group("traders")
	if home == Vector2.ZERO:
		home = position
	camp_pos = position if camp_pos == Vector2.ZERO else camp_pos
	var tr: Dictionary = GameData.slice.get("trader_raid", {})
	var mult: float = [1.0, 1.35, 1.8][clampi(tier, 0, 2)]
	max_hp = float(tr.get("hp", 80)) * mult
	hp = max_hp

func interact_box() -> Rect2:
	return Rect2(global_position + Vector2(-20, -48), Vector2(40, 48))

func hit_rect() -> Rect2:
	return Rect2(global_position + Vector2(-8, -44), Vector2(16, 44))

func away() -> bool:
	return raid_mode != "" or walk_to != Vector2.INF or get_up_t > 0.0 or global_position.distance_to(home) > World.TILE * 2

## T-10: leave the stall for the yard, calling out (talk).
func raid_call(yard: Vector2) -> void:
	_close_shop_now()
	walk_to = yard
	walk_queue.clear()
	raid_mode = "warning"
	_play("talk")

func raid_active() -> void:
	raid_mode = "active"
	if not downed:
		_play(_raid_idle())

## Squid's defend clip replaces idle while a raid is active (falls back to idle if the strip is missing).
func _raid_idle() -> String:
	return "defend" if art and not art.anim("defend").is_empty() else "idle"

func _has(a: String) -> bool:
	return art != null and not art.anim(a).is_empty()

## Bolt fired (RaidDirector): the cast clip plays once, then back to defend.
func bolt_cast() -> void:
	if _has("cast"):
		_play("cast")

## Where a bolt leaves: the art's bolt_spawn anchor for the Delver, else the old fixed point.
func bolt_origin() -> Vector2:
	if kind == "delver" and art != null and art.meta.has("bolt_spawn"):
		var xy: Array = art.meta.bolt_spawn.get("xy", [71, 34])
		var rel := Vector2(float(xy[0]), float(xy[1])) - art.pivot
		return global_position + Vector2(rel.x * (1.0 if facing >= 0 else -1.0), rel.y)
	return global_position + Vector2(0, -30)

## Raid over: get up if downed (2 s), optionally deliver the rebuild crate at `via`, then walk home.
func raid_over(home_pos: Vector2, via := Vector2.INF) -> void:
	raid_mode = ""
	home = home_pos
	walk_queue.clear()
	if via != Vector2.INF:
		walk_to = via
		walk_queue.append(home_pos)
	else:
		walk_to = home_pos
	if downed:
		get_up_t = float(GameData.slice.get("trader_raid", {}).get("get_up_s", 2.0))
	_play("idle")

## Housing: move in (or back to camp). He simply arrives — no long walk across the map.
func move_home(p: Vector2) -> void:
	home = p
	position = p
	walk_to = Vector2.INF
	walk_queue.clear()
	_play("idle")

## Town NPC eviction: they have no camp, so they leave the map.
func leave_town() -> void:
	_close_shop_now()
	queue_free()

## Only a raider's attack rectangle overlapping him calls this. Cannot die: downed at 0.
func take_raider_hit(dmg: float) -> void:
	if downed or raid_mode == "":
		return
	hp = maxf(hp - dmg, 0.0)
	flash = 0.1
	Sfx.play("trader_hurt")
	if hp <= 0.0:
		downed = true
		Sfx.play("trader_downed")
		_play("kneel_down" if _has("kneel_down") else "idle")

func can_bolt() -> bool:
	return raid_mode == "active" and not downed

func _process(delta: float) -> void:
	t += delta * (0.4 if downed and not _has("downed") else 1.0)   # the downed strip is already 0.4x speed
	if anim == "kneel_down" and t >= 0.6:
		_play("downed")
	elif anim == "cast" and t >= 0.5:
		_play(_raid_idle() if raid_mode == "active" else "idle")
	flash = maxf(flash - delta, 0.0)
	if get_up_t > 0.0:
		get_up_t -= delta
		if get_up_t <= 0.0:
			downed = false
			hp = max_hp
			_play("idle")
		queue_redraw()
		return
	if walk_to != Vector2.INF and not downed:
		var dx := walk_to.x - position.x
		if absf(dx) <= WALK_SPEED * delta:
			position.x = walk_to.x
			walk_to = walk_queue.pop_front() if not walk_queue.is_empty() else Vector2.INF
			if walk_to == Vector2.INF and absf(position.x - home.x) < 2.0:
				position = home   # a room home sits under a roof: the surface snap below would leave him on top
			if walk_to == Vector2.INF and raid_mode == "" and position.distance_to(home) < 2.0:
				_play("shop_loop")   # back home after a raid: shop_loop (shop open again)
		else:
			position.x += signf(dx) * WALK_SPEED * delta
			facing = 1 if dx > 0.0 else -1
		var m := get_tree().get_first_node_in_group("main")
		if m and m.world and walk_to != Vector2.INF:
			var cx := World.to_cell(position).x
			position.y = float(m.world.surface_y(cx)) * World.TILE
	if raid_mode != "" or downed:
		if raid_mode == "warning" and anim == "talk" and t > 1.0:
			_play("idle")
		queue_redraw()
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	var m2 := get_tree().get_first_node_in_group("main")
	var panel_open: bool = m2 != null and m2.shop != null and m2.shop.is_open()
	if p and walk_to == Vector2.INF:
		facing = 1 if p.global_position.x > global_position.x else -1
		var near := interact_box().grow(TALK_RANGE).has_point(p.global_position)
		var just_closed: bool = m2 != null and m2.shop != null and m2.shop.closed_frame == Engine.get_process_frames()
		if near and not panel_open and not just_closed and not p.input_locked and Input.is_action_just_pressed("interact"):
			interact()
		if not near and anim != "idle" and not panel_open:
			_play("idle")
	if art:
		var a := art.anim(anim)
		var n := int(a.get("frames", 1))
		if anim == "shop_open" and t * float(a.get("fps", 10)) >= n:
			if reverse:
				reverse = false
				_play("idle")
			else:
				_play("shop_loop")
	queue_redraw()

## Open the shop (or say where he is).
func interact() -> String:
	var m := get_tree().get_first_node_in_group("main")
	if away():
		if m:
			m.spawn_float("They're at your house.", Color("#ffd8a8"), global_position + Vector2(0, -64))
		return "away"
	reverse = false
	_play("shop_open")
	Sfx.play("shop_open")
	if m and m.shop:
		m.shop.open_for(self)
	return "open"

func shop_closed() -> void:
	reverse = true
	_play("shop_open")
	Sfx.play("shop_close")

func _close_shop_now() -> void:
	var m := get_tree().get_first_node_in_group("main")
	if m and m.shop and m.shop.is_open() and m.shop.trader == self:
		m.shop.close_panel()

func _play(a: String) -> void:
	anim = a
	t = 0.0

func _draw() -> void:
	if art == null:
		return
	var fr := art.clip_frame(anim, t)
	if anim == "shop_open" and reverse:
		fr = int(art.anim("shop_open").get("frames", 5)) - 1 - fr
	var mod := Color(1.15, 1.05, 1.0) if flash > 0.0 else TownNpcs.tint_of(kind)   # warm tint, never a white flash
	art.draw_frame(self, anim, fr, Vector2(0, 6) if downed and not _has("downed") else Vector2.ZERO, facing, mod)   # downed: lowered idle
	if raid_mode != "" and hp < max_hp:
		draw_rect(Rect2(-12, -56, 24, 2), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-12, -56, 24 * hp / max_hp, 2), Color("#cfe8ff"))
