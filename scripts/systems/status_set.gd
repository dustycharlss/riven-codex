## Timed buffs / debuffs (step 6 spell variety). One set per Player / Enemy. Re-applying refreshes the timer to the
## longer of the two and adds stacks up to the effect's cap. Everything here is data; the owner reads the numbers.
##   player buffs : haste (move x1.3), ward (absorbs `mag` damage; re-cast tops up to the cap), empower (spell
##                  damage x1.25 per stack, 2 max), regen (2 HP/s per stack, 3 max)
##   enemy debuffs: slow (move + windup x0.6), weaken (their hits x0.7), vulnerable (damage taken +25 % per stack,
##                  2 max), root (can't move; the owner's root_t), burn (2 HP/s per stack, 5 max: the old Ignite),
##                  poison (1.5 HP/s per stack, 5 max)
## Icons are steady (no flash / pulse), colours <= 246; the timer is a bar that only shortens.
class_name StatusSet
extends RefCounted

const DEFS := {
	"haste": {"max": 1, "color": "#9fe0b8", "glyph": "H", "buff": true},
	"ward": {"max": 1, "color": "#c9d8f0", "glyph": "W", "buff": true, "mag_cap": 40.0},
	"empower": {"max": 2, "color": "#f2c46e", "glyph": "E", "buff": true},
	"regen": {"max": 3, "color": "#8fd98a", "glyph": "R", "buff": true},
	"shell": {"max": 1, "color": "#b8a890", "glyph": "C", "buff": true},
	"veinlight": {"max": 1, "color": "#c8b46a", "glyph": "L", "buff": true},
	"mossstep": {"max": 1, "color": "#8faf84", "glyph": "M", "buff": true},
	"gloamsee": {"max": 1, "color": "#7a86b0", "glyph": "G", "buff": true},
	"slow": {"max": 1, "color": "#8fc4f0", "glyph": "S"},
	"weaken": {"max": 1, "color": "#b89ad8", "glyph": "W"},
	"vulnerable": {"max": 2, "color": "#f08a7a", "glyph": "V"},
	"root": {"max": 1, "color": "#cfe8ff", "glyph": "R"},
	"burn": {"max": 5, "color": "#e8823c", "glyph": "B"},
	"poison": {"max": 5, "color": "#9ad25a", "glyph": "P"},
}
const HASTE_MULT := 1.3
const SHELL_MULT := 0.8
const EMPOWER_PER := 0.25
const REGEN_PER := 2.0
const SLOW_MULT := 0.6
const WEAKEN_MULT := 0.7
const VULN_PER := 0.25
const BURN_DPS := 2.0
const POISON_DPS := 1.5

var fx: Dictionary = {}   # id -> {"t": seconds left, "dur": full length, "stacks": n, "mag": value}

func apply(id: String, dur: float, stacks := 1, mag := 0.0) -> void:
	if not DEFS.has(id) or dur <= 0.0:
		return
	var cap := int(DEFS[id].max)
	if fx.has(id):
		var e: Dictionary = fx[id]
		e.t = maxf(float(e.t), dur)
		e.dur = maxf(float(e.dur), dur)
		e.stacks = mini(int(e.stacks) + stacks, cap)
		e.mag = minf(float(e.mag) + mag, float(DEFS[id].get("mag_cap", 1e9)))
	else:
		fx[id] = {"t": dur, "dur": dur, "stacks": mini(stacks, cap), "mag": minf(mag, float(DEFS[id].get("mag_cap", 1e9)))}

func has(id: String) -> bool:
	return fx.has(id)

func stacks(id: String) -> int:
	return int((fx.get(id, {}) as Dictionary).get("stacks", 0))

func time_left(id: String) -> float:
	return float((fx.get(id, {}) as Dictionary).get("t", 0.0))

func mag(id: String) -> float:
	return float((fx.get(id, {}) as Dictionary).get("mag", 0.0))

func clear(id: String) -> void:
	fx.erase(id)

## Counts every timer down; returns the damage over time owed this tick (burn + poison), the owner applies it.
func tick(delta: float) -> float:
	var dot := 0.0
	for id: String in fx.keys():
		var e: Dictionary = fx[id]
		var dt := minf(delta, float(e.t))
		if id == "burn":
			dot += BURN_DPS * int(e.stacks) * dt
		elif id == "poison":
			dot += POISON_DPS * int(e.stacks) * dt
		e.t = float(e.t) - delta
		if float(e.t) <= 0.0:
			fx.erase(id)
	return dot

## Ward soaks damage first; returns what gets through.
func absorb(dmg: float) -> float:
	if not fx.has("ward"):
		return dmg
	var e: Dictionary = fx.ward
	var soak := minf(float(e.mag), dmg)
	e.mag = float(e.mag) - soak
	if float(e.mag) <= 0.0:
		fx.erase("ward")
	return dmg - soak

func to_dict() -> Dictionary:
	return fx.duplicate(true)

## Steady icon row: 9x9 plate per effect (colour square, glyph), stack pips, a 1 px timer bar under it.
static func draw_row(ci: CanvasItem, fxd: Dictionary, at: Vector2, font: Font, step := 12.0) -> void:
	var x := at.x
	for id: String in DEFS.keys():
		if not fxd.has(id):
			continue
		var e: Dictionary = fxd[id]
		var col := Color(String(DEFS[id].color))
		ci.draw_rect(Rect2(x, at.y, 9, 9), Color(0.07, 0.05, 0.09, 0.9))
		ci.draw_rect(Rect2(x + 1, at.y + 1, 7, 7), Color(col, 0.85))
		if font:
			ci.draw_string(font, Vector2(x + 2, at.y + 8), String(DEFS[id].glyph), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(0.08, 0.06, 0.1))
		var frac := clampf(float(e.t) / maxf(float(e.dur), 0.01), 0.0, 1.0)
		ci.draw_rect(Rect2(x, at.y + 10, 9.0 * frac, 1), col)
		for s in mini(int(e.stacks), 5) - 1:
			ci.draw_rect(Rect2(x + 1 + s * 2, at.y - 2, 1, 1), col)
		x += step
