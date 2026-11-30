## Trader housing (proposal — numbers for Chaz to confirm): a room the player builds anywhere, checked by tiles only
## (doors / lanterns are lot-only pieces, so they can't be required off the lot).
## Valid room: the air around the query cell is enclosed (flood fill never escapes), MIN_CELLS..MAX_CELLS cells,
## at least 3 floor tiles in a row with 2 tiles (64 px) of headroom, at least half of the walls player-placed, not the
## starter house and not a room another trader already lives in. At dawn one camp trader moves into a pending room;
## if its walls break, the trader goes back to camp at the next dawn.
class_name Housing
extends RefCounted

const MIN_CELLS := 12
const MAX_CELLS := 150
const MIN_BUILT_RATIO := 0.5

## {ok: bool, reason: String, cells: Array, stand: Vector2i (floor-standing cell for the trader)}
static func check(w: World, start: Vector2i) -> Dictionary:
	var out := {"ok": false, "reason": "", "cells": [], "stand": Vector2i(-1, -1)}
	if w.gen.get_t(start.x, start.y) != WorldGen.AIR and GameData.is_solid(w.gen.get_t(start.x, start.y)):
		out.reason = "Stand inside the room"
		return out
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	var walls := {}
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		if seen.size() > MAX_CELLS:
			out.reason = "Too big or not enclosed"
			return out
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + d
			if n.x < 0 or n.y < 0 or n.x >= w.gen.width or n.y >= w.gen.height:
				out.reason = "Not enclosed"
				return out
			if seen.has(n) or walls.has(n):
				continue
			if GameData.is_solid(w.gen.get_t(n.x, n.y)):
				walls[n] = true
			else:
				seen[n] = true
				q.append(n)
	if seen.size() < MIN_CELLS:
		out.reason = "Too small (needs %d tiles of air)" % MIN_CELLS
		return out
	for c: Vector2i in seen:
		if w.house_back.has(c):
			out.reason = "That's your own house"
			return out
	var built := 0
	for c: Vector2i in walls:
		if w.built.has(c):
			built += 1
	if float(built) < float(walls.size()) * MIN_BUILT_RATIO:
		out.reason = "Build at least half of the walls yourself"
		return out
	var stand := Vector2i(-1, -1)
	for c: Vector2i in seen:   # 3 floor tiles in a row, 2 tiles of air above each
		var ok := true
		for dx in 3:
			var f := c + Vector2i(dx, 0)
			if not (seen.has(f) and seen.has(f + Vector2i(0, -1)) and GameData.is_solid(w.gen.get_t(f.x, f.y + 1))):
				ok = false
				break
		if ok and (stand.x < 0 or c.x + 1 < stand.x):
			stand = c + Vector2i(1, 0)
	if stand.x < 0:
		out.reason = "Needs a floor 3 tiles wide with 2 tiles of headroom"
		return out
	out.ok = true
	out.cells = seen.keys()
	out.stand = stand
	return out

## Player query (pause menu "Check room"): validates the room at `cell` and queues it for the next dawn.
static func query(w: World, cell: Vector2i) -> String:
	var r := check(w, cell)
	if not bool(r.ok):
		return "Not a valid room: %s." % r.reason
	for k: String in w.trader_homes:
		var hc: Array = w.trader_homes[k]
		if r.cells.has(Vector2i(int(hc[0]), int(hc[1]))):
			return "A trader already lives here."
	var st: Vector2i = r.stand
	for pc: Array in w.housing_pending:
		if r.cells.has(Vector2i(int(pc[0]), int(pc[1]))):
			return "Valid room. A trader will move in at dawn."
	w.housing_pending.append([st.x, st.y])
	return "Valid room. A trader will move in at dawn."

## Dawn: re-check homes (broken -> back to camp), then move one camp trader into the first pending room.
## Returns a short message for the HUD ("" if nothing happened).
static func dawn(w: World, traders: Array) -> String:
	var msg := ""
	for k: String in w.trader_homes.keys():
		var hc: Array = w.trader_homes[k]
		if not bool(check(w, Vector2i(int(hc[0]), int(hc[1]))).ok):
			w.trader_homes.erase(k)
			for t: TraderNPC in traders:
				if t.camp_key == k:
					t.move_home(t.camp_pos)
			msg = "The Ashpack Peddler went back to camp (the room broke)."
	var keep: Array = []
	for pc: Array in w.housing_pending:
		var c := Vector2i(int(pc[0]), int(pc[1]))
		var r := check(w, c)
		if not bool(r.ok):
			continue
		var mover: TraderNPC = null
		for t: TraderNPC in traders:
			if not w.trader_homes.has(t.camp_key):
				mover = t
				break
		if mover == null:
			keep.append(pc)
			continue
		var st: Vector2i = r.stand
		w.trader_homes[mover.camp_key] = [st.x, st.y]
		mover.move_home(stand_px(st))
		msg = "The Ashpack Peddler moved into your room."
	w.housing_pending = keep
	return msg

static func stand_px(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * World.TILE, (c.y + 1) * World.TILE)
