## Terraria-style pack (user steer 2026-11-30 11:14): 40 slots = the hotbar row (slots 0-7, always on screen) + four
## backpack rows of 8. `Player.inventory` (id -> count) stays the one truth every system reads and writes (crafting,
## shop, raids, saves); the slot grid is the layout of those counts and is reconciled with `sync` whenever it is read:
## new counts top up the stacks of that id, then fill the first empty slot (hotbar first, like Terraria); spent counts
## come off the slot in use first (the selected hotbar slot), then from the back. Stacks: 999 for blocks / materials /
## everything else, 99 for torches, 1 for gear. Counts with no free slot stay in the pack total (overflow), and ground drops wait
## (Drop asks `Player.room_for`).
class_name Pack

const HOT := 8
const COLS := 8
const ROWS := 5          # hotbar row + 4 backpack rows
const SIZE := HOT * ROWS
const MAX_STACK := 999
const TORCH_STACK := 99   # batch 12: torches stack to 99

static func cap(id: String) -> int:
	return 1 if Gear.is_gear(id) or MinePicks.is_pick(id) or Fishing.is_rod(id) or Hammer.is_mallet(id) or Companions.is_item(id) or Farming.is_farm_tool(id) or Summons.is_staff(id) or id == "trace_frame" or id == "filament_spool" else (TORCH_STACK if id == "torch" else MAX_STACK)

static func blank() -> Array:
	var out: Array = []
	for i in SIZE:
		out.append({})
	return out


static func is_empty_slot(s: Variant) -> bool:
	return not (s is Dictionary) or (s as Dictionary).is_empty() or int((s as Dictionary).get("n", 0)) <= 0

static func mods_of(s: Dictionary) -> Dictionary:
	var m: Variant = s.get("mods", {})
	return (m as Dictionary).duplicate(true) if m is Dictionary else {}

static func with_mods(id: String, n: int, mods: Dictionary = {}) -> Dictionary:
	var d := {"id": id, "n": n}
	if not mods.is_empty():
		d["mods"] = mods.duplicate(true)
	return d

## First pack stack of `id` (modded stacks preferred), or {}.
static func peek_mods(slots: Array, id: String) -> Dictionary:
	var plain := {}
	for s: Variant in slots:
		if is_empty_slot(s) or String((s as Dictionary).id) != id:
			continue
		var m := mods_of(s as Dictionary)
		if not m.is_empty():
			return m
		plain = m
	return plain

## Attach `mods` to the first unmodded stack of `id` (after a just-added piece lands in the grid).
static func stamp_mods(slots: Array, id: String, mods: Dictionary) -> void:
	if mods.is_empty():
		return
	for i in slots.size():
		var s: Variant = slots[i]
		if is_empty_slot(s) or String((s as Dictionary).id) != id:
			continue
		if mods_of(s as Dictionary).is_empty():
			slots[i] = with_mods(id, int((s as Dictionary).n), mods)
			return

## Sort / migration order: blocks first (placeables in data order), back walls, kits & furniture, consumables and
## everything else, materials, coins, gear last; ties by id.
## Index of the pack stack that should be spent for this instance (`mods` empty = first unmodded).
static func find_stack(slots: Array, id: String, mods: Dictionary = {}) -> int:
	var fallback := -1
	for i in slots.size():
		if is_empty_slot(slots[i]) or String((slots[i] as Dictionary).id) != id:
			continue
		var m := mods_of(slots[i] as Dictionary)
		if m == mods or (mods.is_empty() and m.is_empty()):
			return i
		if fallback < 0:
			fallback = i
	return fallback


static func category(id: String) -> int:
	if Gear.is_gear(id):
		return 6
	if id == "ash_coin":
		return 5
	if GameData.placeable.has(id):
		return 0
	if id in Gear.MATERIALS or id == "ember_ore" or id == "palegleam":
		return 4
	if World.BACK_WALL_ITEMS.has(id):
		return 1
	if id in RaidDirector.KITS:
		return 2
	return 3

static func sort_key(id: String) -> String:
	var sub := GameData.placeable.keys().find(id) if GameData.placeable.has(id) else 0
	return "%d_%03d_%s" % [category(id), sub, id]

static func sorted_ids(ids: Array) -> Array:
	var out := ids.duplicate()
	out.sort_custom(func(a, b): return sort_key(String(a)) < sort_key(String(b)))
	return out

## Old saves (no slot layout): the pack's items fill the grid in sort order, hotbar first.
static func migrate(inv: Dictionary) -> Array:
	var slots := blank()
	var order := {}
	for id: String in sorted_ids(inv.keys()):
		order[id] = int(inv[id])
	sync(order, slots)
	return slots

## Make the slot counts (+ the held cursor stack) add up to `inv`. `prefer` = the slot to spend from first.
static func sync(inv: Dictionary, slots: Array, cursor: Dictionary = {}, prefer := -1) -> void:
	if slots.size() != SIZE:
		slots.resize(SIZE)
	var have := {}
	for i in SIZE:
		var s: Variant = slots[i]
		if is_empty_slot(s) or int(inv.get(String((s as Dictionary).id), 0)) <= 0:
			slots[i] = {}
			continue
		var id := String(s.id)
		var n := mini(int(s.n), cap(id))
		if n != int(s.n):
			slots[i] = with_mods(id, n, mods_of(s as Dictionary))
		have[id] = int(have.get(id, 0)) + n
	if not cursor.is_empty():
		have[String(cursor.id)] = int(have.get(String(cursor.id), 0)) + int(cursor.n)
	# spent: off the preferred slot, then from the back, then the cursor
	for id: String in have.keys():
		var extra := int(have[id]) - maxi(int(inv.get(id, 0)), 0)
		if extra <= 0:
			continue
		var order: Array = []
		if prefer >= 0 and prefer < SIZE:
			order.append(prefer)
		for i in range(SIZE - 1, -1, -1):
			if i != prefer and (is_empty_slot(slots[i]) or String((slots[i] as Dictionary).id) != id or mods_of(slots[i] as Dictionary).is_empty()):
				order.append(i)
		for i in range(SIZE - 1, -1, -1):
			if i != prefer and not order.has(i):
				order.append(i)
		for i: int in order:
			if extra <= 0:
				break
			var s: Dictionary = slots[i]
			if s.is_empty() or String(s.id) != id:
				continue
			var take := mini(extra, int(s.n))
			extra -= take
			slots[i] = {} if int(s.n) - take <= 0 else with_mods(id, int(s.n) - take, mods_of(s))
		if extra > 0 and not cursor.is_empty() and String(cursor.id) == id:
			cursor.n = int(cursor.n) - extra
			if int(cursor.n) <= 0:
				cursor.clear()
		have[id] = int(inv.get(id, 0))
	# gained: top up this id's stacks, then the first empty slot
	for id: String in inv.keys():
		var miss := int(inv[id]) - int(have.get(id, 0))
		if miss <= 0:
			continue
		var c := cap(id)
		for i in SIZE:
			if miss <= 0:
				break
			var s: Dictionary = slots[i]
			if not s.is_empty() and String(s.id) == id and int(s.n) < c and mods_of(s).is_empty():
				var add := mini(miss, c - int(s.n))
				slots[i] = with_mods(id, int(s.n) + add, {})
				miss -= add
		for i in SIZE:
			if miss <= 0:
				break
			if (slots[i] as Dictionary).is_empty():
				var add2 := mini(miss, c)
				slots[i] = with_mods(id, add2, {})
				miss -= add2

## How many of `id` still fit in the grid (stacks of that id + empty slots).
static func room_for(slots: Array, id: String) -> int:
	var c := cap(id)
	var room := 0
	for s: Dictionary in slots:
		if s.is_empty():
			room += c
		elif String(s.id) == id:
			room += maxi(c - int(s.n), 0)
	return room

## Counts that have no slot (the grid is full).
static func overflow(inv: Dictionary, slots: Array, cursor: Dictionary = {}) -> Dictionary:
	var have := {}
	for s: Dictionary in slots:
		if not s.is_empty():
			have[s.id] = int(have.get(s.id, 0)) + int(s.n)
	if not cursor.is_empty():
		have[cursor.id] = int(have.get(cursor.id, 0)) + int(cursor.n)
	var out := {}
	for id: String in inv:
		var extra := int(inv[id]) - int(have.get(id, 0))
		if extra > 0:
			out[id] = extra
	return out

## Sort the four backpack rows (the hotbar stays as you set it): same ids merge into full stacks, sort order.
static func sort_backpack(slots: Array) -> void:
	var tot := {}
	var inst: Array = []
	for i in range(HOT, SIZE):
		var s: Dictionary = slots[i]
		if not s.is_empty():
			var m := mods_of(s)
			if m.is_empty():
				tot[s.id] = int(tot.get(s.id, 0)) + int(s.n)
			else:
				inst.append(with_mods(String(s.id), int(s.n), m))
		slots[i] = {}
	var i := HOT
	for rec: Dictionary in inst:
		if i >= SIZE:
			break
		slots[i] = rec
		i += 1
	for id: String in sorted_ids(tot.keys()):
		var left := int(tot[id])
		while left > 0 and i < SIZE:
			var n := mini(left, cap(id))
			slots[i] = with_mods(id, n, {})
			left -= n
			i += 1

## Save form: [[id, n] or []] x 40.
static func to_save(slots: Array) -> Array:
	var out: Array = []
	for s: Variant in slots:
		if is_empty_slot(s):
			out.append([])
		else:
			var m := mods_of(s as Dictionary)
			out.append([String(s.id), int(s.n)] if m.is_empty() else [String(s.id), int(s.n), m])
	return out

static func from_save(raw: Variant, inv: Dictionary) -> Array:
	if not (raw is Array) or (raw as Array).is_empty():
		return migrate(inv)
	var slots := blank()
	var a: Array = raw
	for i in mini(a.size(), SIZE):
		var e: Variant = a[i]
		if e is Array and (e as Array).size() >= 2 and int(inv.get(String(e[0]), 0)) > 0 and int(e[1]) > 0:
			var rec := with_mods(String(e[0]), mini(int(e[1]), cap(String(e[0]))), {})
			if (e as Array).size() >= 3 and e[2] is Dictionary:
				rec = with_mods(String(e[0]), int(rec.n), e[2] as Dictionary)
			slots[i] = rec
	sync(inv, slots)
	return slots
