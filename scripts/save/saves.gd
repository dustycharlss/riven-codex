## JSON save files. Character saves and world saves are separate (a character can enter any world).
##   user://characters/<uuid>.json  -> CharacterData.to_dict()   (+ index.json listing)
##   user://worlds/<slug>.json      -> WorldSettings + tile diff + houses + traders + raid state
class_name Saves
extends RefCounted

const CHAR_DIR := "user://characters"
const WORLD_DIR := "user://worlds"
const WORLD_SAVE_VERSION := 1

static func slug(s: String) -> String:
	var out := ""
	for ch in s.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	return out if out != "" else "unnamed"

## Atomic write: serialize to <path>.tmp, flush/close, then rename over the destination.
static func _write(path: String, data: Dictionary) -> int:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(data, "\t"))
	f.flush()
	f.close()
	var da := DirAccess.open(path.get_base_dir())
	if da == null:
		return ERR_CANT_OPEN
	return da.rename(tmp.get_file(), path.get_file())

static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return v if typeof(v) == TYPE_DICTIONARY else {}

static func character_path(id: String) -> String:
	return "%s/%s.json" % [CHAR_DIR, id]

static func save_character(c: CharacterData) -> String:
	c.updated_at = Time.get_datetime_string_from_system(true) + "Z"
	var path := character_path(c.id)
	_write(path, c.to_dict())
	_update_index()
	return path

static func delete_character(id: String) -> void:
	var da := DirAccess.open(CHAR_DIR)
	if da and da.file_exists(id + ".json"):
		da.remove(id + ".json")
	_update_index()

static func list_characters() -> Array[CharacterData]:
	var out: Array[CharacterData] = []
	for p in list_saves(CHAR_DIR):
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
	_write(CHAR_DIR + "/index.json", {"save_version": 1, "entries": entries})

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
			traders.append({"cell": [s.cell.x, s.cell.y], "trader": "unassigned"})
		elif s.type == "house":
			houses.append({"id": "starter", "cell": [s.cell.x, s.cell.y], "door": [s.door.x, s.door.y], "bed": [s.bed.x, s.bed.y], "owner": ""})
		elif s.type == "nave":
			nave = {"door": [s.door.x, s.door.y], "x0": s.x0, "x1": s.x1, "boss": "embercantor", "defeated": bool(s.get("defeated", false))}
	var d := {
		"save_version": WORLD_SAVE_VERSION,
		"settings": w.gen.settings.to_dict(),
		"tile_diff": {"cells": Array(cells), "ids": Array(ids)},
		"houses": extra.get("houses", houses),    # starter house + player-built houses (rooms validated later)
		"nave": extra.get("nave", nave),          # Embercantor arena state
		"traders": extra.get("traders", traders), # trader camps + who moved in
		"raids": extra.get("raids", w.raid_state if not w.raid_state.is_empty() else {"enabled": w.gen.settings.raids_enabled(), "next_raid_in_s": (900.0 / w.gen.settings.raid_frequency) if w.gen.settings.raids_enabled() else -1.0}),
		"clock_s": w.clock_s,                     # day / night clock (SLICE_GAPS §3)
		"shop": w.shop_state,
		"built": w.built.keys().map(func(c: Vector2i) -> Array: return [c.x, c.y]),   # player-placed cells (raid sealed-path rule)                     # Peddler shelves (SLICE_GAPS §7)
		"checksum_after": w.gen.checksum(),
	}
	return d

static func save_world(w: World, extra: Dictionary = {}) -> String:
	w.clear_temp_tiles()
	var st := w.gen.settings
	var path := "%s/%s.json" % [WORLD_DIR, st.world_id if st.world_id != "" else slug(st.world_name)]
	_write(path, world_to_dict(w, extra))
	return path

static func load_world_dict(path: String) -> Dictionary:
	return _read(path)

## Rebuild a world from its save: regenerate from settings, then replay the tile diff.
static func apply_world_dict(w: World, d: Dictionary) -> void:
	var st := WorldSettings.from_dict(d.get("settings", {}))
	w.setup_with(st)
	var diff: Dictionary = d.get("tile_diff", {})
	var cells: Array = diff.get("cells", [])
	var ids: Array = diff.get("ids", [])
	for i in cells.size():
		var idx := int(cells[i])
		w.set_tile(Vector2i(idx % st.width, idx / st.width), int(ids[i]))
	w.raid_state = (d.get("raids", {}) as Dictionary).duplicate(true)
	w.clock_s = float(d.get("clock_s", -1.0))
	w.shop_state = (d.get("shop", {}) as Dictionary).duplicate(true)
	w.built = {}
	for bc: Array in d.get("built", []):
		w.built[Vector2i(int(bc[0]), int(bc[1]))] = true
	var nd: Dictionary = d.get("nave", {})
	var nv := w.gen.find_structure("nave")
	if not nv.is_empty() and bool(nd.get("defeated", false)):
		nv["defeated"] = true

## [{path, settings: Dictionary}] newest first.
static func list_worlds() -> Array:
	var out: Array = []
	for p in list_saves(WORLD_DIR):
		var d := _read(p)
		if not d.is_empty():
			out.append({"path": p, "settings": d.get("settings", {}), "data": d})
	return out
