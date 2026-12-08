## Trader housing (Chaz, 2026-11-30, Terraria-style). A room the player builds anywhere:
##  - enclosed: the air flood fill around the query cell never escapes (tiles and door pieces are walls),
##  - MIN_CELLS..MAX_CELLS tiles of air, a floor at least 3 wide with 2 tiles (64 px) of headroom,
##  - a door in its walls and a light source inside (LIGHT_KINDS: lantern, torch or candle). Doors and lights may be
##    placed anywhere (RaidDirector.place_kit off the lot), not only on the house lot.
##  - full back-wall coverage: every air cell of the room has a back wall (World.has_back_wall: the player's own
##    wood / stone back-wall layer, or the starter house's interior wall) — else "Missing: back wall".
##  - the starter house counts as a valid room (the Peddler can move in on day 1); later traders need rooms the player
##    builds. Not a room another trader already lives in.
## The inspect check (bench, I, pause "Check room") says "Valid room" or "Missing: door / light / ..." and stays
## steady while the player is in that room (Hud.room_check; no flashing). At dawn one camp trader moves into a pending
## room; if it stops being valid, the trader goes back to camp at the next dawn.
class_name Housing
extends RefCounted

const MIN_CELLS := 12
const MAX_CELLS := 150
const LIGHT_KINDS := ["wall_lantern", "torch_wall", "torch_ground", "torch_wall_left", "torch_wall_right", "candle"]   # Squid's art; all steady (Lights)

## Live door / light pieces in w's tree (house door included). Broken or packed doors are holes, not walls.
static func _pieces(w: World) -> Array:
	var out: Array = []
	if w == null or not w.is_inside_tree():
		return out
	for n: Node in w.get_tree().get_nodes_in_group("raid_pieces"):
		var pc := n as RaidPiece
		if pc and not pc.removed and not pc.is_queued_for_deletion() and (pc.kind in LIGHT_KINDS or FurnitureSets.is_lamp(pc.kind) or (pc.is_door() and pc.hp > 0.0)):
			out.append(pc)
	return out

static func _piece_cells(pc: RaidPiece) -> Array:
	var out: Array = []
	for dx in pc.size_tiles.x:
		for dy in pc.size_tiles.y:
			out.append(pc.cell + Vector2i(dx, -dy))
	return out

## {ok, reason, missing: Array[String], cells, stand: Vector2i, starter: bool, door: bool, light: bool}
static func check(w: World, start: Vector2i) -> Dictionary:
	var out := {"ok": false, "reason": "", "missing": [], "cells": [], "stand": Vector2i(-1, -1), "starter": false, "door": false, "light": false, "back_wall": false}
	var door_cells := {}
	var lights := {}
	for pc: RaidPiece in _pieces(w):
		for c: Vector2i in _piece_cells(pc):
			if pc.is_door():
				door_cells[c] = true
			elif Wiring.is_light(pc.kind) and not pc.lit:
				pass
			else:
				lights[c] = true
	if GameData.is_solid(w.gen.get_t(start.x, start.y)) or door_cells.has(start):
		out.reason = "Stand inside the room"
		out.missing = ["stand inside the room"]
		return out
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	var walls := {}
	var enclosed := true
	while not q.is_empty() and enclosed:
		var c: Vector2i = q.pop_back()
		if seen.size() > MAX_CELLS:
			enclosed = false
			break
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + d
			if n.x < 0 or n.y < 0 or n.x >= w.gen.width or n.y >= w.gen.height:
				enclosed = false
				break
			if seen.has(n) or walls.has(n):
				continue
			if GameData.is_solid(w.gen.get_t(n.x, n.y)) or door_cells.has(n):
				walls[n] = true
			else:
				seen[n] = true
				q.append(n)
	for c: Vector2i in walls:
		if door_cells.has(c):
			out.door = true
	for c: Vector2i in seen:
		if lights.has(c):
			out.light = true
		if w.house_back.has(c):
			out.starter = true
	var miss: Array = []
	if not enclosed:
		miss.append("walls (not enclosed, or over %d tiles)" % MAX_CELLS)
	elif seen.size() < MIN_CELLS:
		miss.append("space (%d+ tiles of air)" % MIN_CELLS)
	if enclosed:
		var stand := Vector2i(-1, -1)
		for c: Vector2i in seen:   # 3 floor tiles in a row, 2 tiles of air above each
			var ok := true
			for dx in 3:
				var f := c + Vector2i(dx, 0)
				if not (seen.has(f) and seen.has(f + Vector2i(0, -1)) and GameData.is_solid(w.gen.get_t(f.x, f.y + 1))):
					ok = false
					break
			if ok and (stand.x < 0 or c.x + 1 < stand.x or (c.x + 1 == stand.x and c.y > stand.y)):
				stand = c + Vector2i(1, 0)
		out.stand = stand
		if stand.x < 0:
			miss.append("floor (3 wide, 2 tiles headroom)")
	if not out.starter:   # the starter house is a valid room as built (Chaz)
		if not out.door:
			miss.append("door")
		if not out.light:
			miss.append("light")
	if enclosed:
		var full := true
		for c: Vector2i in seen:
			if not w.has_back_wall(c):
				full = false
				break
		out.back_wall = full
		if not full:
			miss.append("back wall")
	out.missing = miss
	out.ok = miss.is_empty()
	out.reason = "Valid room" if out.ok else "Missing: " + " / ".join(miss)
	out.cells = seen.keys() if enclosed else []
	out.comfort = ""
	out.comfort_name = ""
	if out.ok:
		var cs := FurnitureSets.comfort_set(w, out.cells)
		out.comfort = cs
		if cs != "":
			out.comfort_name = String(FurnitureSets.SETS[cs]["name"])
	return out

## The steady inspect line: "Valid room", "Valid room · the Peddler lives here", or "Missing: door / light / ...".
static func inspect_text(w: World, cell: Vector2i) -> String:
	var r := check(w, cell)
	if not bool(r.ok):
		return String(r.reason)
	var comfort := ""
	if String(r.get("comfort_name", "")) != "":
		comfort = " · %s comfort" % String(r.comfort_name)
	if occupant(w, r.cells) != "":
		return "Valid room · the %s lives here%s" % [TownNpcs.short_name(occupant(w, r.cells)), comfort]
	for pc: Array in w.housing_pending:
		if r.cells.has(Vector2i(int(pc[0]), int(pc[1]))):
			return "Valid room · a trader moves in at dawn" + comfort
	return "Valid room" + comfort

## True when the townsfolk at `key` lives in a room that holds a full matching furniture set.
static func has_comfort(w: World, key: String) -> bool:
	if w == null or not w.trader_homes.has(key):
		return false
	var hc: Array = w.trader_homes[key]
	var r := check(w, Vector2i(int(hc[0]), int(hc[1])))
	return bool(r.ok) and String(r.get("comfort", "")) != ""

## camp_key of the trader living in these room cells ("" if none).
static func occupant(w: World, cells: Array) -> String:
	for k: String in w.trader_homes:
		var hc: Array = w.trader_homes[k]
		if cells.has(Vector2i(int(hc[0]), int(hc[1]))):
			return k
	return ""

## Player query (pause menu "Check room"): validates the room at `cell` and queues it for the next dawn.
static func query(w: World, cell: Vector2i) -> String:
	var r := check(w, cell)
	if not bool(r.ok):
		return String(r.reason)
	if occupant(w, r.cells) != "":
		return "Valid room. A trader already lives here."
	var st: Vector2i = r.stand
	for pc: Array in w.housing_pending:
		if r.cells.has(Vector2i(int(pc[0]), int(pc[1]))):
			return "Valid room. A trader will move in at dawn."
	w.housing_pending.append([st.x, st.y])
	return "Valid room. A trader will move in at dawn."

## Dawn: re-check homes (broken -> back to camp, or a town NPC leaves), then move one
## homeless camp trader — or, if none, the next eligible town NPC — into the first pending room.
## The starter house still only takes a camp trader (the Peddler, day 1). Returns a HUD message.
static func dawn(w: World, traders: Array, main: Node = null) -> String:
	var msg := ""
	for k: String in w.trader_homes.keys():
		var hc: Array = w.trader_homes[k]
		if not bool(check(w, Vector2i(int(hc[0]), int(hc[1]))).ok):
			w.trader_homes.erase(k)
			for t: TraderNPC in traders:
				if t.camp_key == k:
					if t.is_town:
						t.leave_town()
						msg = _add(msg, TownNpcs.leave_message(k))
					else:
						t.move_home(t.camp_pos)
						msg = _add(msg, "The Ashpack Peddler went back to camp (the room broke).")
	var keep: Array = []
	for pc: Array in w.housing_pending:
		var c := Vector2i(int(pc[0]), int(pc[1]))
		var r := check(w, c)
		if not bool(r.ok) or occupant(w, r.cells) != "":
			continue
		var mover: TraderNPC = null
		for t: TraderNPC in traders:
			if not t.is_town and not w.trader_homes.has(t.camp_key):
				mover = t
				break
		if mover == null and main != null:
			var nk := TownNpcs.next_eligible(main, w, traders)
			if nk != "":
				var st0: Vector2i = r.stand
				mover = TownNpcs.spawn(main, nk, st0)
				traders.append(mover)
		if mover == null:
			keep.append(pc)
			continue
		var st: Vector2i = r.stand
		w.trader_homes[mover.camp_key] = [st.x, st.y]
		mover.move_home(stand_px(st))
		msg = _add(msg, TownNpcs.moved_message(mover.camp_key))
	w.housing_pending = keep
	# the starter house is a valid room from day 1: the first homeless camp trader (the Peddler) moves in
	var sc := starter_cell(w)
	if sc.x >= 0:
		var rs := check(w, sc)
		if bool(rs.ok) and occupant(w, rs.cells) == "":
			for t: TraderNPC in traders:
				if not t.is_town and not w.trader_homes.has(t.camp_key):
					var st2: Vector2i = rs.stand
					w.trader_homes[t.camp_key] = [st2.x, st2.y]
					t.move_home(stand_px(st2))
					msg = _add(msg, TownNpcs.moved_message(t.camp_key, true))
					break
	return msg

## An air cell inside the starter house ((-1, -1) if none).
static func starter_cell(w: World) -> Vector2i:
	var best := Vector2i(-1, -1)
	for c: Vector2i in w.house_back:
		if not GameData.is_solid(w.gen.get_t(c.x, c.y)) and (best.x < 0 or c.y > best.y or (c.y == best.y and c.x < best.x)):
			best = c
	return best

static func _add(msg: String, m: String) -> String:
	return m if msg == "" else msg + " " + m

static func stand_px(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * World.TILE, (c.y + 1) * World.TILE)
