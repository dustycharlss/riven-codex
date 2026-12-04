## Day / night clock (SLICE_GAPS §3): 1080 s cycle = 720 s day (last 60 s dusk) + 360 s night (last 60 s dawn).
## Lighting only ever lerps (60 s fades, no flicker). `clock_s` persists in the world save.
class_name WorldClock
extends Node

var day_index := 0
var dusk_rung_day := -1
var dusk_rings := 0
signal day_began   # crossing from night into day (Peddler restock)
signal dusk_began  # first crossing of dusk in a day (The Hollow Wake rolls here)

var clock_s := 120.0   # new worlds start mid-morning

static func cfg() -> Dictionary:
	return GameData.slice.get("clock", {})

static func cycle() -> float:
	return float(cfg().get("cycle_s", 1080))

static func phase_at(t: float) -> String:
	var c := cfg()
	var day := float(c.get("day_s", 720))
	var dusk := float(c.get("dusk_s", 60))
	var dawn := float(c.get("dawn_s", 60))
	t = fposmod(t, cycle())
	if t < day - dusk:
		return "day"
	if t < day:
		return "dusk"
	if t < cycle() - dawn:
		return "night"
	return "dawn"

static func _col(k: String) -> Color:
	return Color(String(cfg().get("modulate", {}).get(k, "#ffffff")))

## Surface modulate: day -> dusk colour -> night over the 60 s dusk; reversed over the 60 s dawn.
static func surface_color(t: float) -> Color:
	var c := cfg()
	var day := float(c.get("day_s", 720))
	var dusk := float(c.get("dusk_s", 60))
	var dawn := float(c.get("dawn_s", 60))
	t = fposmod(t, cycle())
	match phase_at(t):
		"day":
			return _col("day")
		"dusk":
			var u := (t - (day - dusk)) / dusk
			return _col("day").lerp(_col("dusk"), u * 2.0) if u < 0.5 else _col("dusk").lerp(_col("night"), u * 2.0 - 1.0)
		"night":
			return _col("night")
	var v := (t - (cycle() - dawn)) / dawn
	return _col("night").lerp(_col("dusk"), v * 2.0) if v < 0.5 else _col("dusk").lerp(_col("day"), v * 2.0 - 1.0)

## 0 = full day, 1 = full night (smooth over dusk / dawn) — drives the sun / moon discs and sky.
static func night_amount(t: float) -> float:
	var day := _col("day")
	var night := _col("night")
	var s := surface_color(t)
	return clampf((day.r - s.r) / maxf(day.r - night.r, 0.001), 0.0, 1.0)

## Standard / Hard raids may only arm in dusk or night (incl. dawn): clock_s in [day_s - dusk_s, cycle).
static func can_arm_raid(t: float, difficulty: String) -> bool:
	if difficulty == "relentless":
		return true
	return phase_at(t) != "day"

static func is_night(t: float) -> bool:
	return phase_at(t) in ["night", "dawn"]

## First second of dusk in the cycle (day_s - dusk_s).
static func dusk_start() -> float:
	return float(cfg().get("day_s", 720)) - float(cfg().get("dusk_s", 60))

func phase() -> String:
	return phase_at(clock_s)

func advance(delta: float) -> void:
	var before := clock_s
	clock_s += delta
	if clock_s >= cycle():
		clock_s = fposmod(clock_s, cycle())
	if before > clock_s:
		day_index += 1
		day_began.emit()
	var dusk0 := dusk_start()
	if before < dusk0 and clock_s >= dusk0 and dusk_rung_day != day_index:
		dusk_rung_day = day_index   # once per dusk: setting the clock back and re-crossing 660 never re-rings
		dusk_rings += 1
		Sfx.play("clock_dusk")   # Beans' soft dusk bell at clock_s 660 (one-shot, UI bus; never at dawn)
		dusk_began.emit()

func _physics_process(delta: float) -> void:
	advance(delta)
