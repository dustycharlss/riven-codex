## A house-raid structure: plank/stone door, barricade, ward totem, spike trap, or the house-core chest.
## HP states follow HOUSE_RAIDS.md: intact -> damaged (<= 60%) -> broken (0). No flash, no shake.
## Art: Squid's 32 px atlases (assets/house, assets/stone, assets/defences); states are atlas swaps, no flash.
## A piece's node sits at the bottom-left of its foot cell, so 1x2 pieces draw upward from the floor cell.
class_name RaidPiece
extends StaticBody2D

signal broke(piece: RaidPiece)

var kind := "plank_door"            # plank_door | stone_door | barricade | ward_totem | spike_trap | chest
                                     # | plank_wall | stone_wall (breach) | bed | crafting_bench | window | wall_lantern | banner | potted_fern
const FURNITURE := ["bed", "crafting_bench", "tinker_anvil", "emberkiln", "wortalembic", "ashhearth", "window", "wall_lantern", "banner", "potted_fern", "chest", "torch_wall", "torch_ground", "torch_wall_left", "torch_wall_right", "candle"]
## Batch 12: the four torch looks (Squid's 2x torch drop, one static frame each). torch_wall = the back-wall look.
const TORCH_KINDS := ["torch_ground", "torch_wall_left", "torch_wall_right", "torch_wall"]
const TORCH_ART := {"torch_ground": "torch_floor", "torch_wall_left": "torch_wall_side_left", "torch_wall_right": "torch_wall_side_right", "torch_wall": "torch_back_wall"}
static func is_torch(k: String) -> bool:
	return k in TORCH_KINDS
static func is_furniture(k: String) -> bool:
	return k in FURNITURE or FurnitureSets.is_piece(k) or Wiring.is_device(k) or BaseBuild.is_device(k)
## Squid's 2-frame flames (house_32 row 9-10): the _0 frame is a complete still; the 1 px lean (frame _1, 0.7 s)
## only runs behind Settings.light_flicker (comfort, default off). The light itself never changes.
## Batch 12: the torches are NOT here: their poses are single static images, never in the flicker-toggle frame swap.
const FLAME_KINDS := ["candle"]
const FLAME_FRAME_S := 0.7
var removed := false                 # packed door / chest slot: invisible, passable, keeps its place for a new kit
var room := false                    # a trader-room door / light placed off the lot (saved with "room": true)
var core := false                    # the house-core chest raiders loot
var def: Dictionary = {}
var cell := Vector2i.ZERO            # bottom (foot) cell
var size_tiles := Vector2i(1, 2)
var hp := 60.0
var max_hp := 60.0
var damaged_at := 36.0
var is_open := false                 # doors only: the player's own open state (passable, not "broken")
var floor_hp := 0.0                  # difficulty floor (stone on Standard can only dent)
var anim_t := 0.0
var spike_t := -1.0                  # >= 0 while the spike strip plays
var rearm_t := 0.0
var pulse_t := 0.0
var raid_active := false
var items: Dictionary = {}           # chest contents
var chest_open := false
var lit := true                      # lamps: intended on/off (blend fades over Wiring.FADE_S)
var light_blend := 1.0
var timer_on := false                # Tock Relay
var facing := 1                      # Quillport / Ember Vent
var pressed := false                 # Tread Plate
var _shape: CollisionShape2D

static func def_for(k: String) -> Dictionary:
	var c: Dictionary = GameData.defences
	if (c.get("defences", {}) as Dictionary).has(k):
		return c.defences[k]
	return (c.get("structures", {}) as Dictionary).get(k, {})

## Footprint in 32 px tiles: doors / totem / barricade / banner 1x2, bed + bench 2x1, the rest 1x1.
static func size_for(k: String) -> Vector2i:
	if FurnitureSets.is_piece(k):
		return FurnitureSets.size_for(k)
	if Wiring.is_device(k):
		return Wiring.size_for(k)
	if BaseBuild.is_device(k):
		return BaseBuild.size_for(k)
	var st: Array = def_for("chest_core" if k == "chest" else k).get("size_tiles", [1, 1 if k == "spike_trap" else 2])
	var sz := Vector2i(int(st[0]), int(st[1]))
	if k.ends_with("_door"):
		sz = Vector2i(1, 2)   # 64 px doorway at 32 px tiles (Chaz), Squid's 32x64 door
	elif k in ["bed", "crafting_bench"]:
		sz = Vector2i(2, 1)
	elif k == "chest":
		sz = Vector2i(1, 1)
	elif is_furniture(k) or k.ends_with("_wall"):
		sz = Vector2i(1, 2) if k in ["banner", "torch_ground"] else Vector2i(1, 1)
	return sz

func setup(p_kind: String, p_cell: Vector2i) -> RaidPiece:
	kind = p_kind
	cell = p_cell
	def = def_for("chest_core" if kind == "chest" else kind)
	size_tiles = size_for(kind)
	max_hp = float(def.get("hp", 1.0))
	hp = max_hp
	damaged_at = float(def.get("damaged_at", max_hp * 0.6))
	position = Vector2(cell.x * World.TILE, (cell.y + 1) * World.TILE)   # bottom-left of the foot cell
	collision_layer = 1
	collision_mask = 0
	_shape = CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(size_tiles) * World.TILE
	_shape.shape = rs
	_shape.position = Vector2(size_tiles.x * World.TILE * 0.5, -size_tiles.y * World.TILE * 0.5)
	add_child(_shape)
	z_index = 2
	add_to_group("raid_pieces")
	_update_collision()
	var lt := Lights.make(kind)
	if lt:
		add_child(lt)
		lt.position += Vector2(World.TILE * 0.5, -World.TILE * 0.5)   # Squid's offsets are from the painted (foot) cell centre
		# Hearths, kilns and campfires retain their normal-mapped stone and wood surfaces.
		if kind not in ["ashhearth", "emberkiln", "campfire"]:
			var m := CanvasItemMaterial.new()
			m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED   # the flame is not lit by its own light
			material = m
	set_process(kind in FLAME_KINDS)
	return self

func _ready() -> void:
	if is_torch(kind):
		set_process(false)   # batch 12: a torch is one static image and one static light: no per-frame work at all

## Flame frame: 0 always, unless the comfort flicker toggle is on (then the calm 0.7 s lean).
func flame_frame() -> int:
	if not Settings.flicker_on() or not kind in FLAME_KINDS:
		return 0
	return int(anim_t / FLAME_FRAME_S) % 2

func _process(delta: float) -> void:
	var f := flame_frame()
	anim_t += delta
	if flame_frame() != f:
		queue_redraw()
		_sync_halo()

## The bloom halo follows the flame frame (frame 0 always unless the comfort flicker toggle is on).
func _sync_halo() -> void:
	for l: Node in get_children():
		if l is PointLight2D:
			for h: Node in l.get_children():
				if h is Sprite2D and h.has_meta("frames"):
					var fr: Array = h.get_meta("frames")
					(h as Sprite2D).texture = fr[mini(flame_frame(), fr.size() - 1)]

func state_name() -> String:
	if kind == "chest":
		return "open" if chest_open else "closed"
	if hp <= 0.0:
		return "broken"
	if hp <= damaged_at:
		return "damaged"
	if is_open:
		return "open"
	return "intact"

func is_door() -> bool:
	return kind.ends_with("_door")

func flammable() -> bool:
	return bool(def.get("flammable", false))

## Solid pieces block movement; a door the player opened, or anything broken, is a path.
func blocks() -> bool:
	if removed:
		return false
	if is_door() or Wiring.is_hatch(kind):
		return hp > 0.0 and not is_open
	match kind:
		"barricade", "ward_totem":
			return hp > 0.0
	return false

func rect() -> Rect2:
	return Rect2(position + Vector2(0, -size_tiles.y * World.TILE), Vector2(size_tiles) * World.TILE)

func _update_collision() -> void:
	if _shape:
		_shape.set_deferred("disabled", not blocks())

## A raider (or anything) hits this piece. Fire (Pitchurn glob, Cinderhide maul) deals 1.25x to flammable pieces.
func take_damage(dmg: float, fire := false) -> void:
	if removed or is_furniture(kind) or hp <= 0.0 or max_hp <= 1.0:
		return
	if fire and flammable():
		dmg *= float(GameData.defences.get("rules", {}).get("flammable_fire_multiplier", 1.25))
	var was := state_name()
	hp = maxf(hp - dmg, floor_hp)
	var now := state_name()
	if now == "broken":
		_sfx("break")
		_update_collision()
		broke.emit(self)
	elif now == "damaged" and was != "damaged":
		_sfx("hit_damaged")
	queue_redraw()

func repair_cost() -> Dictionary:
	var st := state_name()
	if st == "broken":
		return def.get("repair_broken", {})
	if st == "damaged":
		return def.get("repair_damaged", {})
	return {}

func repair_time() -> float:
	return 2.0 if state_name() == "broken" else 1.2

func repair() -> void:
	hp = max_hp
	_update_collision()
	if not is_door():
		_sfx("arm")
	queue_redraw()

func toggle_door() -> void:
	if is_door() and hp > 0.0:
		is_open = not is_open
		_update_collision()
		Sfx.play("ui_click")
		queue_redraw()

func _sfx(what: String) -> void:
	if is_door():
		if what == "break":
			Sfx.play(String(def.get("break_sfx", "raid_door_break_plank")))
		return
	var s: String = String(def.get("sfx", {}).get(what, ""))
	if s != "" and s != "<null>":
		Sfx.play(s)

# --- defence behaviour (during an active raid only) ---
func tick_defence(delta: float, raiders: Array) -> void:
	anim_t += delta
	if hp <= 0.0:
		return
	var eff: Dictionary = def.get("effect", {}) if def.get("effect") is Dictionary else {}
	match kind:
		"spike_trap":
			# animation and hits run in Wiring.tick (also hits the player; never townsfolk)
			if spike_t < 0.0 and rearm_t <= 0.0 and raid_active:
				for r: Enemy in raiders:
					if r.hurtbox().intersects(rect()):
						spike_t = 0.0
						if has_meta("hit_done"):
							remove_meta("hit_done")
						_sfx("trigger")
						break
		"ward_totem":
			if not raid_active:
				return
			pulse_t += delta
			if pulse_t >= float(eff.get("interval_s", 2.0)):
				var rad := float(eff.get("radius_tiles", 4)) * World.TILE
				var any := false
				for r: Enemy in raiders:
					if r.global_position.distance_to(rect().get_center()) <= rad:
						any = true
						r.take_hit(float(eff.get("damage", 8)), Vector2.ZERO, {})
						r.slow_t = float(eff.get("slow_s", 1.5))
						r.slow_mult = float(eff.get("slow", 0.7))
				if any:
					pulse_t = 0.0
					_sfx("trigger")
	queue_redraw()

## Spike strip: 4 frames @20 fps, hold frame 3 for 0.3 s, then the same frames reversed (retract).
func _spike_len() -> float:
	return 4.0 / 20.0 + 0.3 + 4.0 / 20.0

func spike_frame() -> int:
	if spike_t < 0.0:
		return 0
	var up := 4.0 / 20.0
	if spike_t < up:
		return int(spike_t * 20.0)
	if spike_t < up + 0.3:
		return 3
	return clampi(3 - int((spike_t - up - 0.3) * 20.0), 0, 3)

## Pack-up refund (SLICE_GAPS §2): craft cost x 100% intact / 50% damaged / 25% broken, floor per material,
## then at least 1 of any material whose craft count >= 2 and whose raw refund is > 0.
static func refund_for(craft: Dictionary, hp_v: float, max_v: float, dmg_at: float) -> Dictionary:
	var pu: Dictionary = GameData.slice.get("pack_up", {})
	var ratio := float(pu.get("intact", 1.0))
	if max_v > 1.0 and hp_v <= 0.0:
		ratio = float(pu.get("broken", 0.25))
	elif max_v > 1.0 and hp_v <= dmg_at:
		ratio = float(pu.get("damaged", 0.5))
	var out := {}
	for k: String in craft.keys():
		var c := int(craft[k])
		var raw := c * ratio
		var n := int(floor(raw))
		if n == 0 and raw > 0.0 and c >= int(pu.get("min_one_if_craft_ge", 2)):
			n = 1
		if n > 0:
			out[k] = n
	return out

func refund() -> Dictionary:
	var craft: Dictionary = Bench.recipe(kind).get("craft", def.get("craft", {}))
	return refund_for(craft, hp, max_hp, damaged_at)

func to_dict() -> Dictionary:
	var d := {"kind": kind, "cell": [cell.x, cell.y], "hp": hp}
	if removed:
		d["removed"] = true
	if core:
		d["core"] = true
	if room:
		d["room"] = true
	if is_door() or Wiring.is_hatch(kind) or kind == "latch":
		d["open"] = is_open
	if kind == "chest":
		d["items"] = items.duplicate()
		d["open"] = chest_open
	if Wiring.is_light(kind):
		d["lit"] = lit
	if kind == "tock_relay":
		d["timer_on"] = timer_on
	if kind in ["quillport", "ember_vent"]:
		d["facing"] = facing
	return d

# --- 32 px atlas art -----------------------------------------------------------------------------------------
const SHEETS := {"anvil": "res://assets/house/tinker_anvil_32.png", "kiln": "res://assets/house/emberkiln_32.png", "alembic": "res://assets/house/wortalembic_32.png", "hearth": "res://assets/house/ashhearth_32.png", "house": "res://assets/house/house_32.png", "stone": "res://assets/stone/stone_32.png", "def": "res://assets/defences/defences_32.png"}
## kind -> state -> [sheet, col, row]; size comes from size_tiles. Missing state falls back to "intact".
const ART := {
	"plank_door": {"intact": ["house", 0, 3], "open": ["house", 1, 3], "damaged": ["house", 2, 3], "broken": ["house", 3, 3]},
	"stone_door": {"intact": ["stone", 0, 3], "open": ["stone", 1, 3], "damaged": ["stone", 2, 3], "broken": ["stone", 3, 3]},
	"chest": {"closed": ["house", 3, 2], "open": ["house", 4, 2]},
	"window": {"intact": ["house", 1, 2], "damaged": ["house", 1, 2], "broken": ["house", 2, 2]},
	"wall_lantern": {"intact": ["house", 5, 2]},
	"torch_wall": {"intact": ["house", 4, 9]},
	"torch_ground": {"intact": ["house", 6, 9]},
	"candle": {"intact": ["house", 0, 10]},
	"potted_fern": {"intact": ["house", 6, 2]},
	"banner": {"intact": ["house", 4, 3]},
	"bed": {"intact": ["house", 5, 3]},
	"crafting_bench": {"intact": ["house", 5, 4]},
	"tinker_anvil": {"intact": ["anvil", 0, 0]},   # Squid's 1x1 (fits the starter house; Chaz review of a5ade03). Unused variant: the 2x1 with tongs + gear at cols 1-2 (put "tinker_anvil" back in the 2x1 lists to use it)
	"emberkiln": {"intact": ["kiln", 0, 0]},
	"wortalembic": {"intact": ["alembic", 0, 0]},
	"ashhearth": {"intact": ["hearth", 0, 0]},

	"spike_trap": {"intact": ["def", 0, 0], "damaged": ["def", 1, 0], "broken": ["def", 2, 0]},
	"ward_totem": {"intact": ["def", 0, 1], "damaged": ["def", 1, 1], "broken": ["def", 2, 1]},
	"barricade": {"intact": ["def", 3, 1], "damaged": ["def", 4, 1], "broken": ["def", 5, 1]},
}
static var _tex: Dictionary = {}
## Squid's placement ghosts (assets/ghost): same cell layout as the source sheet, ok / blocked tint baked in.
const GHOSTS := {"house": "res://assets/ghost/ghost_house_32", "stone": "res://assets/ghost/ghost_stone_32", "def": "res://assets/ghost/ghost_defences_32"}

## [texture, region] of `k`'s placement ghost (ok or blocked), or [] if there is no art for it.
static func ghost_region(k: String, ok: bool) -> Array:
	var tbl: Dictionary = ART.get(k, {})
	if tbl.is_empty():
		return []
	var a: Array = tbl.get("intact", tbl.values()[0])
	var key := "ghost_%s_%s" % [a[0], "ok" if ok else "blocked"]
	if not _tex.has(key):
		var path := String(GHOSTS.get(String(a[0]), "")) + ("" if ok else "_blocked") + ".png"
		_tex[key] = HD.tex(path)
	var t: Texture2D = _tex[key]
	if t == null:
		return []
	var T := World.TILE
	var sz := size_for(k)
	return [t, Rect2(int(a[1]) * T, int(a[2]) * T, sz.x * T, sz.y * T)]

static func strip(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = RenderFX.load_lit(path)
	return _tex[path]

static func sheet(name: String) -> Texture2D:
	if not _tex.has(name):
		var path := String(SHEETS.get(name, ""))
		_tex[name] = RenderFX.load_lit(path)
	return _tex[name]

## [texture, region] for this piece's current state, or [] (no art: draw the placeholder).
func art_region() -> Array:
	if is_torch(kind):
		var tt := RenderFX.load_lit("res://assets/torch/world/%s.png" % String(TORCH_ART[kind]))
		return [tt, Rect2(Vector2.ZERO, tt.get_size())] if tt != null else []
	if FurnitureSets.is_piece(kind):
		return FurnitureSets.art_region(kind, "open" if is_door() and is_open else "intact")
	if Wiring.is_device(kind):
		var st := "open" if (is_open or (kind == "tock_relay" and timer_on) or (kind == "ember_vent" and pulse_t > 0.0)) else "intact"
		return Wiring.art_region(kind, st)
	if BaseBuild.is_device(kind):
		return BaseBuild.art_region(kind, facing)
	var tbl: Dictionary = ART.get(kind, {})
	if tbl.is_empty():
		return []
	var st := state_name()
	var a: Array = tbl.get(st, tbl.get("intact", tbl.values()[0]))
	var t := sheet(String(a[0]))
	if t == null:
		return []
	var T := World.TILE
	return [t, Rect2((int(a[1]) + flame_frame()) * T, int(a[2]) * T, size_tiles.x * T, size_tiles.y * T)]

func _draw() -> void:
	if removed:
		return
	var ar := art_region()
	if not ar.is_empty():
		var rr := Rect2(Vector2(0, -size_tiles.y * World.TILE), Vector2(size_tiles) * World.TILE)
		draw_texture_rect_region(ar[0], rr, ar[1])
		if kind == "ward_totem" and raid_active and state_name() == "intact":   # calm 0.5 Hz breathing rune
			var wt := strip("res://assets/defences/ward_totem_active.png")
			if wt:
				draw_texture_rect_region(wt, rr, Rect2((int(anim_t * 2.0) % 4) * 32, 0, 32, 64))
		if kind == "spike_trap" and spike_frame() > 0:
			var rise := strip("res://assets/defences/spike_trap_rise.png")
			if rise:
				draw_texture_rect_region(rise, rr, Rect2(spike_frame() * 32, 0, 32, 32))
		if hp > 0.0 and hp < max_hp and max_hp > 1.0 and kind != "chest" and not (is_furniture(kind)):
			draw_rect(Rect2(rr.position.x, rr.position.y - 4, rr.size.x * hp / max_hp, 2), Color("#e8c070"))
		return
	var r := Rect2(Vector2(0, -size_tiles.y * World.TILE), Vector2(size_tiles) * World.TILE)
	var st := state_name()
	var wood := Color("#7a5236")
	var stone := Color("#8a8790")
	var ember := Color("#ff9a3c")
	match kind:
		"plank_door", "stone_door":
			var c := stone if kind == "stone_door" else wood
			if st == "broken":
				draw_rect(Rect2(r.position.x, r.end.y - 4, r.size.x, 4), c.darkened(0.3))
			elif st == "open":
				draw_rect(Rect2(r.position.x, r.position.y, 3, r.size.y), c.darkened(0.2))
			else:
				draw_rect(r, c)
				draw_rect(r, c.darkened(0.35), false, 1.0)
				draw_rect(Rect2(r.end.x - 5, r.get_center().y, 2, 2), Color("#d8b46a"))
				if st == "damaged":
					draw_line(r.position + Vector2(3, r.size.y * 0.16), r.position + Vector2(r.size.x - 4, r.size.y * 0.44), c.darkened(0.6), 1.0)
		"barricade":
			if st == "broken":
				draw_rect(Rect2(r.position.x, r.end.y - 3, r.size.x, 3), wood.darkened(0.3))
			else:
				for k in 3:
					draw_rect(Rect2(r.position.x + 1 + k * 5, r.position.y + 2, 4, r.size.y - 2), wood.darkened(0.1 * k))
				draw_line(r.position + Vector2(0, 6), r.end - Vector2(0, 6), wood.lightened(0.2), 2.0)
				if st == "damaged":
					draw_rect(Rect2(r.position.x + 6, r.position.y, 4, 8), Color(0, 0, 0, 0.5))
		"ward_totem":
			if st == "broken":
				draw_rect(Rect2(r.position.x - 6, r.end.y - 5, r.size.x + 12, 5), stone.darkened(0.3))
			else:
				draw_rect(Rect2(r.position.x + 3, r.position.y + 2, r.size.x - 6, r.size.y - 2), stone)
				# steady rune; active raid = 0.5 Hz, one ramp step brighter at most (no blink)
				var glow := Color("#ffd27a") if st == "intact" else Color("#a08a5a")
				if raid_active and st == "intact" and int(anim_t * 2.0) % 4 == 2:
					glow = glow.lightened(0.15)
				draw_rect(Rect2(r.get_center().x - 2, r.position.y + 8, 4, 6), glow)
		"spike_trap":
			draw_rect(Rect2(r.position.x, r.end.y - 3, r.size.x, 3), Color("#3a3438"))
			var fr := spike_frame()
			var h: float = [1.0, 4.0, 9.0, 12.0][fr]
			if st != "broken":
				for k in 4:
					var sx := r.position.x + 2 + k * 4
					draw_colored_polygon(PackedVector2Array([Vector2(sx, r.end.y - 3), Vector2(sx + 1.5, r.end.y - 3 - h), Vector2(sx + 3, r.end.y - 3)]), stone.lightened(0.1))
				if fr == 0:
					draw_rect(Rect2(r.position.x + 1, r.end.y - 2, r.size.x - 2, 1), ember.darkened(0.4))   # dim steady armed seam
		"plank_wall", "stone_wall":   # breach target: cracks over the live wall tile (no flash)
			if hp < max_hp:
				var k := 1.0 - hp / max_hp
				draw_line(r.position + Vector2(3, 2), r.position + Vector2(3 + 9 * k, 6 + 8 * k), Color(0, 0, 0, 0.7), 1.0)
				draw_line(r.position + Vector2(12, 3), r.position + Vector2(12 - 6 * k, 9 + 6 * k), Color(0, 0, 0, 0.6), 1.0)
		"bed":
			draw_rect(Rect2(r.position + Vector2(0, 6), Vector2(r.size.x, r.size.y - 6)), wood)
			draw_rect(Rect2(r.position + Vector2(2, 3), Vector2(r.size.x - 4, 6)), Color("#c9b8a0"))
			draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(8, 5)), Color("#efe6d6"))
		"crafting_bench":
			draw_rect(Rect2(r.position + Vector2(0, 4), Vector2(r.size.x, 3)), wood.lightened(0.2))
			draw_rect(Rect2(r.position + Vector2(1, 7), Vector2(2, r.size.y - 7)), wood)
			draw_rect(Rect2(r.end.x - 3, r.position.y + 7, 2, r.size.y - 7), wood)
			draw_rect(Rect2(r.position + Vector2(4, 1), Vector2(5, 3)), stone)   # vice / hammer head
		"window":
			draw_rect(r.grow(-2), Color("#8fb4d8") if st != "broken" else Color(0.1, 0.1, 0.12))
			draw_rect(r.grow(-2), wood.darkened(0.3), false, 1.0)
			draw_line(Vector2(r.get_center().x, r.position.y + 2), Vector2(r.get_center().x, r.end.y - 2), wood.darkened(0.3), 1.0)
		"wall_lantern":   # steady glow, never flickers
			draw_rect(Rect2(r.get_center() - Vector2(2, 3), Vector2(5, 7)), Color("#3a3438"))
			draw_rect(Rect2(r.get_center() - Vector2(1, 2), Vector2(3, 4)), Color("#ffd27a"))
		"banner":
			draw_rect(Rect2(r.position.x + 3, r.position.y, r.size.x - 6, r.size.y - 3), Color("#8a2d3a"))
			draw_rect(Rect2(r.position.x + 6, r.position.y + 4, r.size.x - 12, 3), Color("#d8b46a"))
		"tinker_anvil":   # fallback only (Squid's 2x1 art is in ART); dark iron horn + face on a wood stump
			draw_rect(Rect2(r.position.x + 10, r.end.y - 12, 12, 12), wood)
			draw_rect(Rect2(r.position.x + 9, r.end.y - 12, 14, 2), wood.darkened(0.3))
			draw_rect(Rect2(r.position.x + 5, r.end.y - 19, 22, 7), Color("#3a3438"))
			draw_colored_polygon(PackedVector2Array([Vector2(r.position.x + 5, r.end.y - 19), Vector2(r.position.x - 1, r.end.y - 17), Vector2(r.position.x + 5, r.end.y - 15)]), Color("#3a3438"))
			draw_rect(Rect2(r.position.x + 5, r.end.y - 19, 22, 2), Color("#6a6670"))
			draw_rect(Rect2(r.position.x + 7, r.end.y - 13, 18, 1), ember.darkened(0.35))
		"potted_fern":
			draw_rect(Rect2(r.position.x + 4, r.end.y - 6, r.size.x - 8, 6), Color("#9a5a3a"))
			for k in 3:
				draw_line(Vector2(r.get_center().x, r.end.y - 6), Vector2(r.position.x + 3 + k * 5, r.position.y + 4), Color("#5e8a4a"), 1.0)
		"chest":
			var cr := Rect2(r.position + Vector2(2, 4), r.size - Vector2(4, 4))
			draw_rect(cr, wood)
			draw_rect(Rect2(cr.position, Vector2(cr.size.x, 4)), wood.lightened(0.15) if not chest_open else Color(0.1, 0.08, 0.06))
			draw_rect(Rect2(cr.get_center() - Vector2(1, 1), Vector2(3, 3)), Color("#d8b46a"))
	if hp > 0.0 and hp < max_hp and max_hp > 1.0 and kind != "chest":
		draw_rect(Rect2(r.position.x, r.position.y - 4, r.size.x * hp / max_hp, 2), Color("#e8c070"))
