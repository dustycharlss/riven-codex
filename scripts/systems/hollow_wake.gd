## The Hollow Wake: a rare night event (Terraria batch 2 STEP 5). Original name; announced in
## steady HUD text; extra roam spawns and a unique Wakeshard drop. No flashing sky, no pulse.
class_name HollowWake
extends RefCounted

const BEGIN_NOTE := "The Hollow Wake has begun."
const END_NOTE := "The Hollow Wake fades."
const DROP_ID := "wakeshard"
const DROP_CHANCE := 0.28
const SPAWN_MULT := 1.75
const ODDS := 7                 # one night in seven, seeded
const TINT := Color8(48, 52, 78)
const TINT_MIX := 0.45          # at most, scaled by night_amount
const NOTE_S := 8.0

static func enabled(w: World) -> bool:
	return w != null and w.gen != null and bool(w.gen.settings.hollow_wake)

## Seeded roll for this world's day_index (stable across a save / reload).
static func due(w: World, day: int) -> bool:
	if not enabled(w):
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = w.gen.settings.stream_seed("hollow_wake") + day * 7919
	return rng.randi_range(0, ODDS - 1) == 0

static func is_active(w: World) -> bool:
	return w != null and bool(w.hollow_wake_active) and enabled(w)

static func spawn_boost(w: World) -> float:
	return SPAWN_MULT if is_active(w) else 1.0

## Surface veil: follows the existing 60 s dusk / dawn lerp. Channels capped at 246.
static func tint(base: Color, night_amt: float, w: World) -> Color:
	if not is_active(w) or night_amt <= 0.0:
		return base
	var c := base.lerp(TINT, TINT_MIX * clampf(night_amt, 0.0, 1.0))
	const CAP := 246.0 / 255.0
	c.r = minf(c.r, CAP)
	c.g = minf(c.g, CAP)
	c.b = minf(c.b, CAP)
	return c

## Call at dusk. Starts the night if this day is due. announce=false when restoring a mid-night save.
static func on_dusk(main: Node, announce := true) -> bool:
	if main == null or main.world == null or main.clock == null:
		return false
	var w: World = main.world
	if not enabled(w) or not due(w, int(main.clock.day_index)):
		return false
	return begin(main, announce)

static func begin(main: Node, announce := true) -> bool:
	var w: World = main.world
	w.hollow_wake_active = true
	if announce and not w.hollow_wake_noted:
		w.hollow_wake_noted = true
		if main.get("hud"):
			main.hud.show_note(BEGIN_NOTE, NOTE_S)
	return true

static func on_dawn(main: Node) -> void:
	if main == null or main.world == null:
		return
	var w: World = main.world
	if not w.hollow_wake_active:
		return
	w.hollow_wake_active = false
	w.hollow_wake_noted = false
	if enabled(w) and main.get("hud"):
		main.hud.show_note(END_NOTE, 6.0)

## Resume after a load: keep an already-active night, do not re-announce.
static func resume(main: Node) -> void:
	if main == null or main.world == null or main.clock == null:
		return
	var w: World = main.world
	if not enabled(w):
		w.hollow_wake_active = false
		return
	var night := WorldClock.phase_at(main.clock.clock_s) in ["dusk", "night", "dawn"]
	if w.hollow_wake_active and night:
		return
	if night and due(w, int(main.clock.day_index)) and WorldClock.phase_at(main.clock.clock_s) != "dusk":
		# Mid-night load of a night that rolled the Wake, but the flag was not saved (legacy): start quietly.
		begin(main, false)
		w.hollow_wake_noted = true
	elif not night:
		w.hollow_wake_active = false
		w.hollow_wake_noted = false

## A Wakeshard drop during the event (not raiders, not the boss). "" if none.
static func roll_drop(w: World, rng: RandomNumberGenerator, raider: bool, is_boss: bool) -> String:
	if raider or is_boss or not is_active(w) or rng == null:
		return ""
	return DROP_ID if rng.randf() < DROP_CHANCE else ""
