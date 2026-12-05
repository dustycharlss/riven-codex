## All craft recipes in one list, for the PACK recipe browser (batch 2 STEP 2). Original stations only:
## hand, bench (workbench), kiln (Emberkiln), anvil (Tinker's Anvil).
class_name RecipeBook
extends RefCounted

static func station_name(st: String) -> String:
	return {"hand": "by hand", "bench": "Workbench", "kiln": "Emberkiln", "anvil": "Tinker's Anvil", "alembic": "Wortalembic", "hearth": "Ashhearth"}.get(st, st.capitalize())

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
		var d: Dictionary = Gear.def(id)
		if String(d.get("station", "")) == "found" or (d.get("craft", {}) as Dictionary).is_empty():
			continue
		seen[id] = true
		out.append({"id": id, "name": Gear.name_of(id), "station": Gear.station(id),
			"craft": d.get("craft", {}), "yield": 1, "kind": "gear"})
	for id2: String in MinePicks.items():
		if seen.has(id2):
			continue
		var d2: Dictionary = MinePicks.def(id2)
		if String(d2.get("station", "")) == "found" or (d2.get("craft", {}) as Dictionary).is_empty():
			continue
		seen[id2] = true
		out.append({"id": id2, "name": MinePicks.name_of(id2), "station": MinePicks.station(id2),
			"craft": d2.get("craft", {}), "yield": 1, "kind": "tool"})
	for id3: String in Summons.staves():
		if seen.has(id3):
			continue
		var d3: Dictionary = Summons.def(id3)
		if String(d3.get("station", "")) == "found" or (d3.get("craft", {}) as Dictionary).is_empty():
			continue
		seen[id3] = true
		out.append({"id": id3, "name": Summons.name_of(id3), "station": Summons.station(id3),
			"craft": d3.get("craft", {}), "yield": 1, "kind": "staff"})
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
	if FurnitureSets.is_item(id):
		return FurnitureSets.name_of(id)
	if Wiring.is_item(id):
		return Wiring.name_of(id)
	if BaseBuild.is_item(id):
		return BaseBuild.name_of(id)
	if Companions.is_item(id):
		return Companions.name_of(id)
	if Farming.is_item(id):
		return Farming.name_of(id)
	if Summons.is_staff(id):
		return Summons.name_of(id)
	if Fishing.is_item(id):
		return Fishing.name_of(id)
	if Gear.is_gear(id) or id in Gear.MATERIALS:
		return Gear.name_of(id)
	if MinePicks.is_pick(id):
		return MinePicks.name_of(id)
	if GameData.cards.has(id):
		return String(GameData.cards[id].get("name", id))
	return Bench.name_of(id) if not Bench.recipe(id).is_empty() else id.replace("_", " ").capitalize()

## Recipes that produce `id`.
static func sources(id: String) -> Array:
	var out: Array = []
	for r: Dictionary in all_recipes():
		if String(r.id) == id:
			out.append(r)
	if Fishing.is_super_rare(id):
		out.append({"id": id, "name": Fishing.name_of(id), "station": "found", "craft": {},
			"yield": 1, "kind": "find", "info": Fishing.source_line(id)})
	return out

## Recipes that consume `id`.
static func uses(id: String) -> Array:
	var out: Array = []
	for r: Dictionary in all_recipes():
		if (r.craft as Dictionary).has(id):
			out.append(r)
	return out
