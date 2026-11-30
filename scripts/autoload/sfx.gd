## Sfx autoload: event name -> random variation from res://assets/sfx/, routed to a bus.
## Bus layout (default_bus_layout.tres): Master -> SFX -> Combat(-> Tells) | Spells | Foley | Voice | Boss ;
## Master -> UI ; Master -> Ambience. Unlisted event names play the file base directly (bus by prefix).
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
var prefix_buses: Dictionary = {}
var history: Array = []           # last events played (tests / debugging)
var _amb: AudioStreamPlayer
var _amb_name := ""
var _wx: AudioStreamPlayer          # second ambience layer: Relentless weather bed under the biome loop
var wx_level := 0.0                 # 0..1, follows the weather cross-fade
const WX_BED := "res://assets/ambience/weather_overcast_loop.ogg"
const WX_DB := -7.0                 # -24 LUFS file, ducked ~3 dB under the biome loop (-4)
const BUSES := [["SFX", "Master"], ["Combat", "SFX"], ["Tells", "Combat"], ["Spells", "SFX"], ["Foley", "SFX"], ["Voice", "SFX"], ["Boss", "SFX"], ["UI", "Master"], ["Ambience", "Master"]]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_quit_frames = quit_frames_arg()
	get_tree().auto_accept_quit = false   # window close goes through clean_quit() (audio released first)
	_rng.randomize()
	_ensure_buses()
	var f := FileAccess.open("res://data/sfx.json", FileAccess.READ)
	if f:
		var d: Dictionary = JSON.parse_string(f.get_as_text())
		events = d.get("events", {})
		card_sounds = d.get("card_sounds", {})
		prefix_buses = d.get("prefix_buses", {})
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_amb = AudioStreamPlayer.new()
	_amb.bus = "Ambience"
	add_child(_amb)
	_wx = AudioStreamPlayer.new()
	_wx.bus = "Ambience"
	add_child(_wx)

## Fallback if the project bus layout failed to load (keeps headless tests safe).
func _ensure_buses() -> void:
	for spec in BUSES:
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
	if out.is_empty() and ResourceLoader.exists("%s%s.ogg" % [DIR, base]):
		out.append(load("%s%s.ogg" % [DIR, base]))   # single-file events (boss / raid)
	_streams[base] = out
	return out

## Returns the chosen variation index (or -1 when nothing played), handy for tests.
func play(event: String, pitch_jitter := 0.05) -> int:
	if closed:
		return -1
	var ev: Dictionary = events.get(event, {})
	if ev.is_empty():
		ev = _auto_event(event)
		if ev.is_empty():
			return -1
	var now := Time.get_ticks_msec()
	if now - int(_cooldown.get(event, -100000)) < int(ev.get("cooldown_ms", 35)):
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
	history.append(event)
	if history.size() > 64:
		history.pop_front()
	return idx

## A raw file base ("enemy_keywarden_hurt") with its bus picked by prefix; {} if no such file.
func _auto_event(name: String) -> Dictionary:
	if variations(name).is_empty():
		return {}
	var bus := "SFX"
	for pre in prefix_buses.keys():
		if name.begins_with(String(pre)):
			bus = String(prefix_buses[pre])
			break
	var ev := {"base": name, "bus": bus, "gain_db": 0.0}
	events[name] = ev
	return ev

## Biome bed: Loop = On in the .import files (Godot does not auto-loop Ogg); forced on here too.
func set_ambience(name: String, volume_db := -4.0) -> void:
	if closed or name == _amb_name:
		return
	_amb_name = name
	var path := "res://assets/ambience/%s.ogg" % name
	if name == "" or not ResourceLoader.exists(path):
		_amb.stop()
		return
	var st: AudioStream = load(path)
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	_amb.stream = st
	_amb.volume_db = volume_db
	_amb.play()

## Weather bed level (0..1, linear): the same overcast loop sits under both overcast and ash haze; the 20 s weather
## fade drives the volume, so it cross-fades with the visuals. 0 stops the player (keeps its stream for a resume).
func set_weather_bed(level: float) -> void:
	wx_level = clampf(level, 0.0, 1.0)
	if _wx == null or closed:
		return
	if wx_level <= 0.001:
		if _wx.playing:
			_wx.stop()
		return
	if _wx.stream == null:
		if not ResourceLoader.exists(WX_BED):
			return
		var st: AudioStream = load(WX_BED)
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		_wx.stream = st
	_wx.volume_db = WX_DB + linear_to_db(wx_level)
	if not _wx.playing:
		_wx.play()

func weather_bed_playing() -> bool:
	return _wx != null and _wx.playing

func ambience_name() -> String:
	return _amb_name

func play_card(card_id: String) -> void:
	play("card_cast")
	var ev := String(card_sounds.get(card_id, ""))
	if ev != "":
		play(ev)

## Stop everything and drop streams (call a few frames before quitting so the audio thread lets go).
## Final: nothing plays again afterwards (main re-requests its biome bed every frame, which used to restart the loop
## right after the stop, so a playback was still alive at exit).
var closed := false

func shutdown() -> void:
	closed = true
	_stop_all()
	_amb_name = ""

## Why quits leaked: a stopped playback is only released after the audio mix thread has processed the stop and a later
## main-loop iteration has collected it. Stopping it during the final teardown (_exit_tree) is too late, so the looping
## biome bed was still referenced when the resource cache was cleared ("2 resources still in use at exit": the
## tools/check.sh flake; engine --quit-after gives the game no warning). Every quit now goes through clean_quit():
## stop everything, let ~0.2 s of loop iterations run, then quit. Window close -> NOTIFICATION_WM_CLOSE_REQUEST;
## tools/check.sh -> the user arg --quit-frames=N.
func _exit_tree() -> void:
	_stop_all()

const QUIT_DRAIN_S := 0.2
var _quit_frames := -1
var quitting := false

func clean_quit(code := 0) -> void:
	if quitting:
		return
	quitting = true
	shutdown()
	await get_tree().create_timer(QUIT_DRAIN_S, true, false, true).timeout
	get_tree().quit(code)

func _process(_d: float) -> void:
	if _quit_frames > 0 and Engine.get_process_frames() >= _quit_frames:
		_quit_frames = -1
		clean_quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		clean_quit()

static func quit_frames_arg() -> int:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--quit-frames="):
			return int(String(a).get_slice("=", 1))
	return -1

## Returns whether anything was playing.
func _stop_all() -> bool:
	var was_playing := false
	for p in _players:
		was_playing = was_playing or p.playing
		p.stop()
		p.stream = null
	_streams.clear()
	for ap: AudioStreamPlayer in [_amb, _wx]:
		if ap:
			was_playing = was_playing or ap.playing
			ap.stop()
			ap.stream = null
	wx_level = 0.0
	return was_playing
