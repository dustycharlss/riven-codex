## Cosmetic pets and comfort-capped mounts (docs/design/COMPANIONS.md). Original names, not Terraria.
class_name Companions
extends RefCounted

const MOUNT_MAX_SPEED := 150.0   # never faster than a run (Player.RUN_SPEED / CameraRig.MAX_FOLLOW_SPEED)
const FOLLOW_SPEED := 110.0      # pets trail; slower than a run, no snap

const PETS := {
	"mossel": {"name": "Mossel"},
	"rimefleck": {"name": "Rimefleck"},
}

## Quest-reward pet cosmetics (docs/design/QUESTS.md): use one to put it on (or take it off) its pet.
const COSMETICS := {
	"mossel_ribbon": {"name": "Mossel Ribbon", "pet": "mossel"},
	"rimefleck_scarf": {"name": "Rimefleck Scarf", "pet": "rimefleck"},
}

const MOUNTS := {
	"ridgeback": {"name": "Ridgeback"},
	"softstrider": {"name": "Softstrider"},
}

static func is_pet(id: String) -> bool:
	return PETS.has(id)

static func is_mount(id: String) -> bool:
	return MOUNTS.has(id)

static func is_cosmetic(id: String) -> bool:
	return COSMETICS.has(id)

static func is_item(id: String) -> bool:
	return is_pet(id) or is_mount(id) or is_cosmetic(id)

static func name_of(id: String) -> String:
	if PETS.has(id):
		return String(PETS[id]["name"])
	if MOUNTS.has(id):
		return String(MOUNTS[id]["name"])
	if COSMETICS.has(id):
		return String(COSMETICS[id]["name"])
	return id

static func cap_h_speed(p, speed: float) -> float:
	if p == null or String(p.mounted_id) == "":
		return speed
	return clampf(speed, -MOUNT_MAX_SPEED, MOUNT_MAX_SPEED)

static func try_use(p) -> bool:
	if p == null:
		return false
	var id := String(p.selected_item)
	if not is_item(id):
		return false
	if int(p.inventory.get(id, 0)) <= 0:
		return false
	if is_cosmetic(id):
		var on := String(p.character.pet_cosmetic) == id if p.character else false
		if p.character:
			p.character.pet_cosmetic = "" if on else id
		p.feedback.emit(("%s off." if on else "%s on.") % name_of(id), Color("#c8b46a"), p.global_position + Vector2(0, -26))
		if p.companion != null and is_instance_valid(p.companion):
			p.companion.queue_redraw()
		if Sfx.play("ui_click") < 0:
			Sfx.play("pack_pickup")
		return true
	if is_pet(id):
		if String(p.companion_id) == id:
			_set_pet(p, "")
			p.feedback.emit("%s heads off." % name_of(id), Color("#aaaaaa"), p.global_position + Vector2(0, -26))
		else:
			_set_pet(p, id)
			p.feedback.emit("%s is following." % name_of(id), Color("#c8b46a"), p.global_position + Vector2(0, -26))
	else:
		if String(p.mounted_id) == id:
			p.mounted_id = ""
			p.feedback.emit("You dismount.", Color("#aaaaaa"), p.global_position + Vector2(0, -26))
		else:
			p.mounted_id = id
			p.feedback.emit("You mount the %s." % name_of(id), Color("#c8b46a"), p.global_position + Vector2(0, -26))
		if p.has_method("queue_redraw"):
			p.queue_redraw()
	_remember(p)
	if Sfx.play("ui_click") < 0:
		Sfx.play("pack_pickup")
	return true

static func sync(p) -> void:
	if p == null:
		return
	if not is_pet(String(p.companion_id)):
		p.companion_id = ""
	if not is_mount(String(p.mounted_id)):
		p.mounted_id = ""
	_set_pet(p, String(p.companion_id))

static func _set_pet(p, id: String) -> void:
	p.companion_id = id
	if p.companion != null and is_instance_valid(p.companion):
		p.companion.queue_free()
		p.companion = null
	if id == "":
		return
	var n := Companion.new()
	n.kind = id
	n.owner_player = p
	n.name = "Companion"
	var parent: Node = p.get_parent()
	if parent == null:
		p.add_child(n)
	else:
		parent.add_child(n)
	n.global_position = p.global_position + Vector2(-16.0 * float(p.facing), 4.0)
	p.companion = n

static func _remember(p) -> void:
	if p.character:
		p.character.companion_id = String(p.companion_id)
		p.character.mounted_id = String(p.mounted_id)

# ------------------------------------------------------------ batch 9 HD: Squid's pet / mount strips (2x only, no 1x twin)
## Meta (1x units) from assets/hd/<pets|mounts>/<id>/<id>.json, or {} (then the rects below draw, as live).
static var _meta: Dictionary = {}
static func sprite_meta(group: String, id: String) -> Dictionary:
	var k := group + "/" + id
	if not _meta.has(k):
		var d: Dictionary = {}
		var jp := "res://assets/hd/%s/%s/%s.json" % [group, id, id]
		if HD.art_scale() >= 2 and FileAccess.file_exists(jp):
			var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(jp))
			if typeof(v) == TYPE_DICTIONARY and HD.tex("res://assets/%s/%s/idle.png" % [group, id]) != null:
				d = v
		_meta[k] = d
	return _meta[k]

## Frame index for a clip at the current time (steady loop, no pulse).
static func _frame(m: Dictionary, anim: String) -> int:
	var a: Dictionary = (m.get("anims", {}) as Dictionary).get(anim, {})
	var n := maxi(int(a.get("frames", 1)), 1)
	return int(Time.get_ticks_msec() / 1000.0 * float(a.get("fps", 6))) % n

## Draw one strip frame with its pivot on `at`, flipped for facing < 0. True when drawn.
static func _draw_strip(ci: CanvasItem, group: String, id: String, file: String, m: Dictionary, fi: int, at: Vector2, f: float) -> bool:
	var t := HD.tex("res://assets/%s/%s/%s.png" % [group, id, file])
	if t == null:
		return false
	var fs: Array = m.get("frame_size", [24, 24])
	var pv: Array = m.get("pivot", [12, 12])
	var fw := float(fs[0])
	var fh := float(fs[1])
	ci.draw_set_transform(at, 0.0, Vector2(f, 1.0))
	ci.draw_texture_rect_region(t, Rect2(-float(pv[0]), -float(pv[1]), fw, fh), Rect2(fi * fw, 0.0, fw, fh))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

## Mounted rider lift (1x px) for the doll: rider_lift_px plus the per-frame anchor bob; 0 without the 2x strips.
static func rider_lift(kind: String, moving: bool) -> float:
	var m := sprite_meta("mounts", kind)
	if m.is_empty():
		return 0.0
	var anim := "walk" if moving else "idle"
	var a: Dictionary = (m.get("anims", {}) as Dictionary).get(anim, {})
	var anc: Array = a.get("rider_anchor", [])
	var bob := 0.0
	if anc.size() > 0:
		bob = float((anc[0] as Array)[1]) - float((anc[_frame(m, anim) % anc.size()] as Array)[1])
	return float(m.get("rider_lift_px", 0)) + bob

static func draw_pet(ci: CanvasItem, kind: String, facing: int, cosmetic := "", moving := false) -> void:
	var f := float(facing)
	var m := sprite_meta("pets", kind)
	if not m.is_empty():
		var anim := "walk" if moving else "idle"
		var fi := _frame(m, anim)
		if _draw_strip(ci, "pets", kind, anim, m, fi, Vector2.ZERO, f):
			if cosmetic != "" and cosmetic.begins_with(kind):
				_draw_strip(ci, "pets", kind, "%s_%s" % [cosmetic, anim], m, fi, Vector2.ZERO, f)
			return
	_draw_pet_body(ci, kind, f)
	if cosmetic == "mossel_ribbon" and kind == "mossel":
		ci.draw_rect(Rect2(Vector2(-6.0, -5.0), Vector2(12, 2)), Color8(168, 70, 64, 255))
		ci.draw_rect(Rect2(Vector2(-4.0 * f - 2.0, -8.0), Vector2(4, 3)), Color8(190, 92, 80, 255))
	elif cosmetic == "rimefleck_scarf" and kind == "rimefleck":
		ci.draw_rect(Rect2(Vector2(-5.0, -2.0), Vector2(10, 2)), Color8(196, 160, 72, 255))
		ci.draw_rect(Rect2(Vector2(-5.0 * f - 1.0, 0.0), Vector2(2, 4)), Color8(196, 160, 72, 255))

static func _draw_pet_body(ci: CanvasItem, kind: String, f: float) -> void:
	if kind == "rimefleck":
		ci.draw_rect(Rect2(Vector2(-5.0, -9.0), Vector2(10, 12)), Color8(110, 142, 168, 230))
		ci.draw_rect(Rect2(Vector2(-3.0, -6.0), Vector2(6, 7)), Color8(150, 176, 196, 255))
		ci.draw_rect(Rect2(Vector2(-2.0 * f - 1.0, -4.0), Vector2(2, 2)), Color8(48, 58, 70, 255))
		ci.draw_rect(Rect2(Vector2(-6.0 * f - 1.0, -2.0), Vector2(2, 2)), Color8(150, 176, 196, 200))
	else:
		# Mossel: a small moss-backed walker
		ci.draw_rect(Rect2(Vector2(-6.0, -4.0), Vector2(12, 10)), Color8(92, 118, 70, 255))
		ci.draw_rect(Rect2(Vector2(-4.0, -1.0), Vector2(8, 5)), Color8(120, 132, 88, 255))
		ci.draw_rect(Rect2(Vector2(2.0 * f - 1.0, -1.0), Vector2(2, 2)), Color8(40, 42, 36, 255))
		ci.draw_rect(Rect2(Vector2(-5.0, 6.0), Vector2(3, 3)), Color8(62, 82, 50, 255))
		ci.draw_rect(Rect2(Vector2(2.0, 6.0), Vector2(3, 3)), Color8(62, 82, 50, 255))

static func draw_mount(ci: CanvasItem, kind: String, facing: int, moving := false) -> void:
	var f := float(facing)
	var m := sprite_meta("mounts", kind)
	if not m.is_empty():   # batch 9 HD: Squid's mount on the ground under the hurtbox (player origin + (0, 13))
		var anim := "walk" if moving else "idle"
		if _draw_strip(ci, "mounts", kind, anim, m, _frame(m, anim), Vector2(0, 13), f):
			return
	if kind == "softstrider":
		ci.draw_rect(Rect2(Vector2(-14.0, 8.0), Vector2(26, 8)), Color8(154, 164, 172, 255))
		ci.draw_rect(Rect2(Vector2(6.0 * f - 2.0, 4.0), Vector2(10, 8)), Color8(154, 164, 172, 255))
		ci.draw_rect(Rect2(Vector2(10.0 * f - 1.0, 6.0), Vector2(2, 2)), Color8(50, 56, 62, 255))
		for lx in [-10.0, -3.0, 4.0, 10.0]:
			ci.draw_rect(Rect2(Vector2(lx, 16.0), Vector2(3, 6)), Color8(100, 110, 120, 255))
	elif kind != "":
		# Ridgeback: a low, ridged walker under the feet
		ci.draw_rect(Rect2(Vector2(-14.0, 8.0), Vector2(26, 9)), Color8(110, 96, 82, 255))
		ci.draw_rect(Rect2(Vector2(7.0 * f - 2.0, 5.0), Vector2(10, 8)), Color8(110, 96, 82, 255))
		ci.draw_rect(Rect2(Vector2(-8.0, 3.0), Vector2(3, 6)), Color8(128, 114, 96, 255))
		ci.draw_rect(Rect2(Vector2(-3.0, 2.0), Vector2(3, 7)), Color8(128, 114, 96, 255))
		ci.draw_rect(Rect2(Vector2(2.0, 3.0), Vector2(3, 6)), Color8(128, 114, 96, 255))
		ci.draw_rect(Rect2(Vector2(10.0 * f - 1.0, 7.0), Vector2(2, 2)), Color8(40, 36, 32, 255))
		for lx in [-10.0, -3.0, 4.0, 10.0]:
			ci.draw_rect(Rect2(Vector2(lx, 17.0), Vector2(3, 5)), Color8(70, 62, 54, 255))
