## JSON save files. Character saves and world saves are separate (a character can enter any world).
##   <root>characters/<uuid>.json  -> CharacterData.to_dict()   (+ index.json listing)
##   <root>worlds/<slug>.json      -> WorldSettings + tile diff + houses + traders + raid state
class_name Saves
extends RefCounted

## Tests and scripted shots save into a per-run scratch folder (user://scratch/run-<pid>) that the test run deletes
## when it finishes; stale scratch runs older than an hour are swept on the next scratch start. Real play uses user://.
static var _root := ""
const SCRATCH := "user://scratch"

static func root() -> String:
	if _root == "":
		if Settings.persist_enabled():
			_root = "user://"
		else:
			_root = "%s/run-%d/" % [SCRATCH, OS.get_process_id()]
			sweep_scratch(3600)
	return _root

static func char_dir() -> String:
	return root() + "characters"

static func world_dir() -> String:
	return root() + "worlds"

static func _rm_tree(path: String) -> void:
	var da := DirAccess.open(path)
	if da == null:
		return
	for d in da.get_directories():
		_rm_tree(path.path_join(d))
	for f in da.get_files():
		da.remove(f)
	DirAccess.remove_absolute(path)

## Delete scratch runs older than max_age_s (0 = all, except the live one unless remove_own).
static func sweep_scratch(max_age_s: int, remove_own := false) -> int:
	var n := 0
	var da := DirAccess.open(SCRATCH)
	if da == null:
		return 0
	var now := int(Time.get_unix_time_from_system())
	var own := "run-%d" % OS.get_process_id()
	for d in da.get_directories():
		if d == own and not remove_own:
			continue
		var p := SCRATCH.path_join(d)
		var newest := 0
		for sub in ["", "characters", "worlds"]:
			var sd := DirAccess.open(p.path_join(sub))
			if sd:
				for f in sd.get_files():
					newest = maxi(newest, FileAccess.get_modified_time(p.path_join(sub).path_join(f)))
		if d == own or max_age_s <= 0 or now - newest > max_age_s:
			_rm_tree(p)
			n += 1
	return n
const WORLD_SAVE_VERSION := 2   # 2: 32 px tiles ("tile_px"), holes + lintels; v1 (16 px) migrates on load

static func slug(s: String) -> String:
	var out := ""
	for ch in s.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	return out if out != "" else "unnamed"

## Atomic write: serialize to <path>.tmp, flush/close, check it parses back, keep the previous file as <path>.bak,
## then rename the .tmp over the destination. A crash mid-write leaves the old file (or its .bak) intact.
static func _write(path: String, data: Dictionary) -> int:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var text := JSON.stringify(data, "\t")
	if text == "" or typeof(JSON.parse_string(text)) != TYPE_DICTIONARY:
		return ERR_INVALID_DATA
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.flush()
	f.close()
	if FileAccess.get_file_as_string(tmp).length() != text.length():
		DirAccess.remove_absolute(tmp)
		return ERR_FILE_CORRUPT   # short write (disk full / quota): keep the old save
	var da := DirAccess.open(path.get_base_dir())
	if da == null:
		return ERR_CANT_OPEN
	if da.file_exists(path.get_file()) and _parse(path).size() > 0:
		da.copy(path, path + BAK)   # the last good save, for _read to fall back on
	return da.rename(tmp.get_file(), path.get_file())

const BAK := ".bak"
## Paths whose main file was unreadable and that loaded from their .bak instead (shown once, then cleared).
static var recovered: Array = []

static func _parse(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var j := JSON.new()   # quiet parse: a corrupt save is expected input here, not an engine error
	if j.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	return j.data if typeof(j.data) == TYPE_DICTIONARY else {}

## The save at `path`; if it is missing, empty or corrupt, its last good backup (and the path is noted in `recovered`).
static func _read(path: String) -> Dictionary:
	var d := _parse(path)
	if d.is_empty() and FileAccess.file_exists(path + BAK):
		d = _parse(path + BAK)
		if not d.is_empty() and not path in recovered:
			recovered.append(path)
	return d

static func character_path(id: String) -> String:
	return "%s/%s.json" % [char_dir(), id]

static func save_character(c: CharacterData) -> String:
	c.updated_at = Time.get_datetime_string_from_system(true) + "Z"
	var path := character_path(c.id)
	_write(path, c.to_dict())
	_update_index()
	return path

static func delete_character(id: String) -> void:
	var da := DirAccess.open(char_dir())
	if da and da.file_exists(id + ".json"):
		da.remove(id + ".json")
	if da and da.file_exists(id + ".json" + BAK):
		da.remove(id + ".json" + BAK)
	_update_index()

static func list_characters() -> Array[CharacterData]:
	var out: Array[CharacterData] = []
	for p in list_saves(char_dir()):
		if p.ends_with("index.json"):
			continue
		var c := load_character(p)
		if c:
			out.append(c)
	out.sort_custom(func(a, b): return a.updated_at > b.updated_at)
	return out

static func is_name_taken(n: String, except_id := "") -> bool:
	var want := n.strip_edges().to_lower()
	for c in list_characters():
		if c.id != except_id and (c.char_name.strip_edges().to_lower() == want or slug(c.char_name) == slug(n)):
			return true
	return false

static func _update_index() -> void:
	var entries: Array = []
	for c in list_characters():
		entries.append({"id": c.id, "name": c.char_name, "origin": c.origin, "difficulty": c.difficulty, "updated_at": c.updated_at, "portrait": ""})
	_write(char_dir() + "/index.json", {"save_version": 1, "entries": entries})

static func load_character(path: String) -> CharacterData:
	var d := _read(path)
	return CharacterData.from_dict(d) if not d.is_empty() else null

static func list_saves(dir: String) -> Array:
	var out: Array = []
	var da := DirAccess.open(dir)
	if da:
		for f in da.get_files():
			if f.ends_with(".json") and f != "index.json":
				out.append(dir + "/" + f)
			elif f.ends_with(".json" + BAK) and f != "index.json" + BAK and not da.file_exists(f.trim_suffix(BAK)):
				out.append(dir + "/" + f.trim_suffix(BAK))   # the main file was lost mid-write: list it from its backup
	return out

## World save = settings (to regenerate) + diff of edited tiles + world-owned state.
static func world_to_dict(w: World, extra: Dictionary = {}) -> Dictionary:
	var cells := PackedInt32Array()
	var ids := PackedByteArray()
	for c in w.edits.keys():
		cells.append(c.y * w.gen.width + c.x)
		ids.append(w.edits[c])
	var traders: Array = []
	var houses: Array = []
	var nave := {}
	for s in w.gen.structures:
		if s.type == "trader_camp":
			var key := "%d" % s.cell.x
			traders.append({"cell": [s.cell.x, s.cell.y], "trader": "peddler", "camp_key": key, "home": w.trader_homes.get(key, [])})
		elif s.type == "house":
			houses.append({"id": "starter", "cell": [s.cell.x, s.cell.y], "door": [s.door.x, s.door.y], "bed": [s.bed.x, s.bed.y], "owner": ""})
		elif s.type == "nave":
			nave = {"door": [s.door.x, s.door.y], "x0": s.x0, "x1": s.x1, "boss": "embercantor", "defeated": bool(s.get("defeated", false))}
	for k: String in w.trader_homes.keys():
		if TownNpcs.is_town_key(k):
			traders.append({"cell": w.trader_homes[k], "trader": k, "camp_key": k, "home": w.trader_homes[k], "town": true})
	var d := {
		"save_version": WORLD_SAVE_VERSION,
		"tile_px": World.TILE,
		"holes": w.holes.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y, String(w.holes[c].mat), String(w.holes[c].role)]),
		"lintels": w.lintels.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y]),
		"settings": w.gen.settings.to_dict(),
		"tile_diff": {"cells": Array(cells), "ids": Array(ids)},
		"houses": extra.get("houses", houses),    # starter house + player-built houses (rooms validated later)
		"nave": extra.get("nave", nave),          # Embercantor arena state
		"traders": extra.get("traders", traders), # trader camps + who moved in
		"raids": extra.get("raids", w.raid_state if not w.raid_state.is_empty() else {"enabled": w.gen.settings.raids_enabled(), "next_raid_in_s": (900.0 / w.gen.settings.raid_frequency) if w.gen.settings.raids_enabled() else -1.0}),
		"clock_s": w.clock_s,                     # day / night clock (SLICE_GAPS §3)
		"day_index": w.day_index,
		"hollow_wake_active": w.hollow_wake_active,
		"hollow_wake_noted": w.hollow_wake_noted,
		"blight": w.blight.keys(),
		"latchwright_freed": w.latchwright_freed,
		"gen9_note_shown": w.gen9_note_shown,
		"gen10_note_shown": w.gen10_note_shown,
		"gen11_note_shown": w.gen11_note_shown,
		"shop": w.shop_state,
		"chests_opened": w.opened_chests.keys(),
		"herbs_taken": w.herbs_taken.keys(),
		"plots": w.plots.duplicate(true),
		"farm_rained": w.farm_rained,
		"chest_note_shown": w.chest_note_shown,
		"housing_pending": w.housing_pending.duplicate(true),
		"back_walls": w.back_walls.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y, String(w.back_walls[c])]),   # own layer
		"built": w.built.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y]),   # player-placed cells (raid sealed-path rule)                     # Peddler shelves (SLICE_GAPS §7)
		"chart_bits": Chart.bits_to_b64(w),
		"waymarks": w.waymarks.map(func(c: Vector2i) -> Array: return [c.x, c.y]),
		"slopes": w.slopes.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y, String(w.slopes[c])]),
		"strands": w.strands.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y]),
		"spans": w.spans.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y, String(w.spans[c])]),
		"stairs": w.stairs.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y, int(w.stairs[c])]),
		"weather": w.weather_save,
		"quests": w.quest_state,
		"liquids": w.liquids.to_save() if w.liquids != null else {},
		"checksum_after": w.gen.checksum(),
	}
	return d

static func save_world(w: World, extra: Dictionary = {}) -> String:
	w.clear_temp_tiles()
	var st := w.gen.settings
	var path := "%s/%s.json" % [world_dir(), st.world_id if st.world_id != "" else slug(st.world_name)]
	_write(path, world_to_dict(w, extra))
	return path

static func load_world_dict(path: String) -> Dictionary:
	return _read(path)

## 16 px (save v1, no "tile_px") -> 32 px: the world keeps its pixel size, so every cell halves. Each new cell
## takes the most common edited id among the up-to-4 old cells it covers (ties keep it open: AIR); built cells,
## raid pieces and holes map to the cell they fall in. Shop shelves restock (camps regenerate on the new grid).
static func migrate_world_dict(d: Dictionary) -> Dictionary:
	var old_px := int(d.get("tile_px", World.LEGACY_TILE))
	if old_px == World.TILE:
		return d
	var f := World.TILE / old_px   # 2
	var out := d.duplicate(true)
	var sd: Dictionary = out.get("settings", {})
	var ow := int(sd.get("width", 1000))
	sd["width"] = ceili(ow / float(f))
	sd["height"] = ceili(int(sd.get("height", 260)) / float(f))
	out["settings"] = sd
	var diff: Dictionary = d.get("tile_diff", {})
	var cells: Array = diff.get("cells", [])
	var ids: Array = diff.get("ids", [])
	var votes: Dictionary = {}   # new cell -> {id: count}
	for i in cells.size():
		var idx := int(cells[i])
		var nc := Vector2i(int(idx % ow) / f, int(idx / ow) / f)
		var vd: Dictionary = votes.get(nc, {})
		vd[int(ids[i])] = int(vd.get(int(ids[i]), 0)) + 1
		votes[nc] = vd
	var ncells: Array = []
	var nids: Array = []
	for nc: Vector2i in votes.keys():
		var vd: Dictionary = votes[nc]
		var best := WorldGen.AIR
		var bn := -1
		for id: int in vd.keys():
			var n := int(vd[id])
			if n > bn or (n == bn and id == WorldGen.AIR):
				best = id
				bn = n
		ncells.append(nc.y * int(sd["width"]) + nc.x)
		nids.append(best)
	out["tile_diff"] = {"cells": ncells, "ids": nids}
	var nb: Dictionary = {}
	for bc: Array in d.get("built", []):
		nb[Vector2i(int(bc[0]) / f, int(bc[1]) / f)] = true
	out["built"] = nb.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y])
	var rs: Dictionary = out.get("raids", {})
	var seen: Dictionary = {}
	var pieces: Array = []
	for pd: Dictionary in rs.get("pieces", []):
		var pk := String(pd.get("kind", ""))
		if pk in ["bed", "crafting_bench", "window"]:
			continue   # the 7x5 house became 5x3: starter furniture / windows are re-placed on the new house markers
		var pc: Array = pd.get("cell", [0, 0])
		var ncl := Vector2i(int(pc[0]) / f, int(pc[1]) / f)
		var key := "%s@%d,%d" % [pd.get("kind", ""), ncl.x, ncl.y]
		if seen.has(key):
			continue
		seen[key] = true
		var np := pd.duplicate(true)
		np["cell"] = [ncl.x, ncl.y]
		if pk.ends_with("_door"):
			np["house_door"] = true   # keeps its HP / open state on the new 2-tile doorway
		pieces.append(np)
	if rs.has("pieces"):
		rs["pieces"] = pieces
	out["raids"] = rs
	out["shop"] = {}
	out["tile_px"] = World.TILE
	out["migrated_from_px"] = old_px
	return out

## Rebuild a world from its save: regenerate from settings, then replay the tile diff.
static func apply_world_dict(w: World, d0: Dictionary) -> void:
	var d := migrate_world_dict(d0)
	var st := WorldSettings.from_dict(d.get("settings", {}))
	w.setup_with(st)
	w.liquids.suspended = true
	var diff: Dictionary = d.get("tile_diff", {})
	var cells: Array = diff.get("cells", [])
	var ids: Array = diff.get("ids", [])
	for i in cells.size():
		var idx := int(cells[i])
		w.set_tile(Vector2i(idx % st.width, idx / st.width), int(ids[i]))
	w.raid_state = (d.get("raids", {}) as Dictionary).duplicate(true)
	w.clock_s = float(d.get("clock_s", -1.0))
	w.day_index = int(d.get("day_index", 0))
	w.hollow_wake_active = bool(d.get("hollow_wake_active", false))
	w.hollow_wake_noted = bool(d.get("hollow_wake_noted", false))
	w.latchwright_freed = bool(d.get("latchwright_freed", false))
	w.gen9_note_shown = bool(d.get("gen9_note_shown", false))
	w.gen10_note_shown = bool(d.get("gen10_note_shown", false))
	w.gen11_note_shown = bool(d.get("gen11_note_shown", false))
	w.blight = {}
	for bk: Variant in d.get("blight", []):
		w.blight[String(bk)] = true
	w.shop_state = (d.get("shop", {}) as Dictionary).duplicate(true)
	w.set_opened_chests(d.get("chests_opened", []))
	w.set_herbs_taken(d.get("herbs_taken", []))
	w.plots = {}
	var raw_plots: Variant = d.get("plots", {})
	if raw_plots is Dictionary:
		for pk: Variant in raw_plots:
			var pv: Variant = raw_plots[pk]
			if pv is Dictionary:
				w.plots[String(pk)] = (pv as Dictionary).duplicate(true)
	w.farm_rained = bool(d.get("farm_rained", false))
	w.chest_note_shown = bool(d.get("chest_note_shown", false))
	w.built = {}
	for bc: Array in d.get("built", []):
		w.built[Vector2i(int(bc[0]), int(bc[1]))] = true
	Chart.bits_from_b64(w, String(d.get("chart_bits", "")))
	w.slopes = {}
	for sc: Array in d.get("slopes", []):
		if sc.size() >= 3:
			w.slopes[Vector2i(int(sc[0]), int(sc[1]))] = String(sc[2])
	w.strands = {}
	for wc: Array in d.get("strands", []):
		if wc.size() >= 2:
			w.strands[Vector2i(int(wc[0]), int(wc[1]))] = true
	w.spans = {}
	for sp: Array in d.get("spans", []):
		if sp.size() >= 2:
			w.spans[Vector2i(int(sp[0]), int(sp[1]))] = String(sp[2]) if sp.size() >= 3 else "wood"
	w.stairs = {}
	for sr: Array in d.get("stairs", []):
		if sr.size() >= 2:
			w.stairs[Vector2i(int(sr[0]), int(sr[1]))] = int(sr[2]) if sr.size() >= 3 else 1
	w.weather_save = (d.get("weather", {}) as Dictionary).duplicate(true)
	w.quest_state = (d.get("quests", {}) as Dictionary).duplicate(true)
	w.sky_weather = String((w.weather_save as Dictionary).get("sky_state", "clear")) if not w.weather_save.is_empty() else "clear"
	w.waymarks = []
	for mc: Array in d.get("waymarks", []):
		if mc.size() >= 2:
			w.waymarks.append(Vector2i(int(mc[0]), int(mc[1])))
	for bwc: Array in d.get("back_walls", []):
		w.back_walls[Vector2i(int(bwc[0]), int(bwc[1]))] = String(bwc[2])
	for hc: Array in d.get("holes", []):
		w.holes[Vector2i(int(hc[0]), int(hc[1]))] = {"mat": String(hc[2]), "role": String(hc[3])}
	for lc: Array in d.get("lintels", []):
		w.lintels[Vector2i(int(lc[0]), int(lc[1]))] = true
	for td: Dictionary in d.get("traders", []):
		var hm: Array = td.get("home", [])
		if hm.size() == 2 and td.has("camp_key"):
			w.trader_homes[String(td.camp_key)] = [int(hm[0]), int(hm[1])]
	for pc: Array in d.get("housing_pending", []):
		w.housing_pending.append([int(pc[0]), int(pc[1])])
	w.liquids.suspended = false
	w.liquids.from_save(d.get("liquids", null))
	w.repaint_loaded()
	var nd: Dictionary = d.get("nave", {})
	var nv := w.gen.find_structure("nave")
	if not nv.is_empty() and bool(nd.get("defeated", false)):
		nv["defeated"] = true

## [{path, settings: Dictionary}] newest first.
static func list_worlds() -> Array:
	var out: Array = []
	var paths := list_saves(world_dir())
	paths.sort_custom(func(a: String, b: String) -> bool: return FileAccess.get_modified_time(a) > FileAccess.get_modified_time(b))
	for p in paths:
		var d := _read(p)
		if not d.is_empty():
			out.append({"path": p, "settings": d.get("settings", {}), "data": d})
	return out
