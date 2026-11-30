## Sfx autoload: event name -> random variation from res://assets/sfx/, routed to a bus.
## Bus layout (default_bus_layout.tres): Master -> SFX -> Combat | Spells | Foley ; Master -> UI.
## Usage: Sfx.play("hit_light")  /  Sfx.play_card("cinder_snap")
extends Node

const DIR := "res://assets/sfx/"
const POOL := 12
var events: Dictionary = {}
var card_sounds: Dictionary = {}
var _streams: Dictionary = {}     # base -> Array[AudioStream]
var _last: Dictionary = {}        # base -> last index (avoid repeats)
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _rng := RandomNumberGenerator.new()
var _cooldown: Dictionary = {}    # event -> msec of last play (stops machine-gun stacking)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_ensure_buses()
	var f := FileAccess.open("res://data/sfx.json", FileAccess.READ)
	if f:
		var d: Dictionary = JSON.parse_string(f.get_as_text())
		events = d.get("events", {})
		card_sounds = d.get("card_sounds", {})
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)

## Fallback if the project bus layout failed to load (keeps headless tests safe).
func _ensure_buses() -> void:
	for spec in [["SFX", "Master"], ["Combat", "SFX"], ["Spells", "SFX"], ["Foley", "SFX"], ["UI", "Master"]]:
		if AudioServer.get_bus_index(spec[0]) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, spec[0])
			AudioServer.set_bus_send(i, spec[1])

func variations(base: String) -> Array:
	if _streams.has(base):
		return _streams[base]
	var out: Array = []
	for i in range(1, 10):
		var path := "%s%s_%02d.ogg" % [DIR, base, i]
		if ResourceLoader.exists(path):
			out.append(load(path))
	_streams[base] = out
	return out

## Returns the chosen variation index (or -1 when nothing played), handy for tests.
func play(event: String, pitch_jitter := 0.05) -> int:
	var ev: Dictionary = events.get(event, {})
	if ev.is_empty():
		return -1
	var now := Time.get_ticks_msec()
	if now - int(_cooldown.get(event, -1000)) < 35:
		return -1
	_cooldown[event] = now
	var base := String(ev.get("base", event))
	var list := variations(base)
	if list.is_empty():
		return -1
	var idx := _rng.randi_range(0, list.size() - 1)
	if list.size() > 1 and idx == int(_last.get(base, -1)):
		idx = (idx + 1 + _rng.randi_range(0, list.size() - 2)) % list.size()
	_last[base] = idx
	var p := _players[_next]
	_next = (_next + 1) % POOL
	p.stream = list[idx]
	p.bus = String(ev.get("bus", "SFX"))
	p.volume_db = float(ev.get("gain_db", 0.0))
	p.pitch_scale = float(ev.get("pitch", 1.0)) * _rng.randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.play()
	return idx

func play_card(card_id: String) -> void:
	play("card_cast")
	var ev := String(card_sounds.get(card_id, ""))
	if ev != "":
		play(ev)

func _exit_tree() -> void:
	for p in _players:
		p.stop()
		p.stream = null
	_streams.clear()
