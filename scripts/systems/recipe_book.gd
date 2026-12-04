## All craft recipes in one list, for the PACK recipe browser (batch 2 STEP 2). Original stations only:
## hand, bench (workbench), kiln (Emberkiln), anvil (Tinker's Anvil).
class_name RecipeBook
extends RefCounted

static func station_name(st: String) -> String:
	return {"hand": "by hand", "bench": "Workbench", "kiln": "Emberkiln", "anvil": "Tinker's Anvil", "alembic": "Wortalembic"}.get(st, st.capitalize())

## [{id, name, station, craft, yield, kind: bench|gear|tool}]
static func all_recipes() -> Array:
	var out: Array = []
	var seen := {}
	for r: Dictionary in Bench.recipes():
		var id := String(r.id)
		if seen.has(id):
			continue
		seen[id] = true
		var st := "hand" if bool(r.get("hand", false)) else String(r.get("station", "bench"))
		out.append({"id": id, "name": String(r.get("name", Bench.name_of(id))), "station": st,
			"craft": r.get("craft", {}), "yield": Bench.yield_of(id), "kind": "bench"})
	for id: String in Gear.items():
		if seen.has(id):
			continue
		seen[id] = true
		var d: Dictionary = Gear.def(id)
		out.append({"id": id, "name": Gear.name_of(id), "station": Gear.station(id),
			"craft": d.get("craft", {}), "yield": 1, "kind": "gear"})
	for id2: String in MinePicks.items():
		if seen.has(id2):
			continue
		seen[id2] = true
		var d2: Dictionary = MinePicks.def(id2)
		out.append({"id": id2, "name": MinePicks.name_of(id2), "station": MinePicks.station(id2),
			"craft": d2.get("craft", {}), "yield": 1, "kind": "tool"})
	return out

static func recipe(id: String) -> Dictionary:
	for r: Dictionary in all_recipes():
		if String(r.id) == id:
			return r
	return {}

static func display_name(id: String) -> String:
	if id == Gulth.ID:
		return Gulth.NAME
	var r := recipe(id)
	if not r.is_empty():
		return String(r.name)
	if Gear.is_gear(id) or id in Gear.MATERIALS:
		return Gear.name_of(id)
	if MinePicks.is_pick(id):
		return MinePicks.name_of(id)
	return Bench.name_of(id) if not Bench.recipe(id).is_empty() else id.replace("_", " ").capitalize()

## Recipes that produce `id`.
static func sources(id: String) -> Array:
	var out: Array = []
	for r: Dictionary in all_recipes():
		if String(r.id) == id:
			out.append(r)
	return out

## Recipes that consume `id`.
static func uses(id: String) -> Array:
	var out: Array = []
	for r: Dictionary in all_recipes():
		if (r.craft as Dictionary).has(id):
			out.append(r)
	return out
