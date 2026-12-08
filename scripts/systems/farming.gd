class_name Farming
extends RefCounted
## Tillable plot overlay, crop growth over in-game days, and cooked 'well fed' food.
## Plots are a saved world overlay, not worldgen tiles — GEN_VERSION stays put.

const HOE := "rillhoe"
const CAN := "rillcan"
const HEARTH := "ashhearth"
const CAN_USES := 8
const SEED_FROM_HERB := 0.35
const SEED_FROM_FISH := 0.15
const HARVEST_EXTRA_SEED := 0.25

## Ground tiles that take a hoe (air must sit above). ASH_SOIL is the underground
## soil row under ash grass — it is tillable too, but never a new gen id.
const TILLABLE := {
	WorldGen.ASH_GRASS: true,
	WorldGen.DIRT: true,
	WorldGen.FEN_GRASS: true,
	WorldGen.ASH_SOIL: true,
}

const CROPS := {
	"embergrain": {
		"name": "Embergrain",
		"seed": "embergrain_seed",
		"days": 2,
		"herb": "ashsprig",
		"stem": Color8(86, 122, 54),
		"head": Color8(196, 140, 56),
	},
	"rimeleek": {
		"name": "Rimeleek",
		"seed": "rimeleek_seed",
		"days": 2,
		"herb": "rimefrond",
		"stem": Color8(70, 130, 110),
		"head": Color8(150, 190, 180),
	},
	"cinderpod": {
		"name": "Cinderpod",
		"seed": "cinderpod_seed",
		"days": 2,
		"herb": "cinderspore",
		"stem": Color8(86, 56, 40),
		"head": Color8(200, 96, 48),
	},
	"veilshoot": {
		"name": "Veilshoot",
		"seed": "veilshoot_seed",
		"days": 3,
		"herb": "veilfrond",
		"stem": Color8(110, 124, 96),
		"head": Color8(176, 190, 160),
	},
	"siltgrain": {
		"name": "Siltgrain",
		"seed": "siltgrain_seed",
		"days": 2,
		"herb": "",
		"stem": Color8(96, 108, 70),
		"head": Color8(150, 132, 96),
	},
}

const FOODS := {
	"emberloaf": {
		"name": "Emberloaf",
		"craft": {"embergrain": 2, "wood": 1},
		"duration": 120.0,
		"fx": {"run_speed": 0.10},
		"line": "A warm loaf. +10% run speed while well fed.",
	},
	"rimebroth": {
		"name": "Rimebroth",
		"craft": {"rimeleek": 2, "ashfin": 1},
		"duration": 150.0,
		"fx": {"armor": 1},
		"line": "A chilled broth. +1 armor while well fed.",
	},
	"cinderpie": {
		"name": "Cinderpie",
		"craft": {"cinderpod": 2, "wood": 1},
		"duration": 120.0,
		"fx": {"mine_speed": 0.20},
		"line": "A peppered pie. +20% mine speed while well fed.",
	},
	"veilstew": {
		"name": "Veilstew",
		"craft": {"veilshoot": 2, "pale_blind": 1},
		"duration": 180.0,
		"fx": {"lamp_tiles": 3.0},
		"line": "A pale stew. A small lamp while well fed.",
	},
	"siltcake": {
		"name": "Siltcake",
		"craft": {"siltgrain": 2, "wood": 1},
		"duration": 120.0,
		"fx": {"magnet_tiles": 2, "bonus_drop": 0.08},
		"line": "A dense cake. +2 magnet tiles and a little extra drop luck.",
	},
}

const HERB_SEED := {
	"ashsprig": "embergrain_seed",
	"rimefrond": "rimeleek_seed",
	"cinderspore": "cinderpod_seed",
	"veilfrond": "veilshoot_seed",
}

const TOOL_NAMES := {
	HOE: "Rillhoe",
	CAN: "Rillcan",
	HEARTH: "Ashhearth",
}

const SEED_NAMES := {
	"embergrain_seed": "Embergrain seed",
	"rimeleek_seed": "Rimeleek seed",
	"cinderpod_seed": "Cinderpod seed",
	"veilshoot_seed": "Veilshoot seed",
	"siltgrain_seed": "Siltgrain seed",
}

const BASIN_SEED := {
	"forest": "embergrain_seed",
	"cave": "siltgrain_seed",
	"frost": "rimeleek_seed",
	"cinderblight": "cinderpod_seed",
	"palefen": "veilshoot_seed",
}


static func is_item(id: String) -> bool:
	return is_farm_tool(id) or is_seed(id) or is_crop(id) or is_food(id) or id == HEARTH


static func is_farm_tool(id: String) -> bool:
	return id == HOE or id == CAN


static func is_seed(id: String) -> bool:
	for k: String in CROPS.keys():
		if String(CROPS[k].get("seed", "")) == id:
			return true
	return false


static func is_crop(id: String) -> bool:
	return CROPS.has(id)


static func is_food(id: String) -> bool:
	return FOODS.has(id)


static func name_of(id: String) -> String:
	if TOOL_NAMES.has(id):
		return String(TOOL_NAMES[id])
	if SEED_NAMES.has(id):
		return String(SEED_NAMES[id])
	if CROPS.has(id):
		return String(CROPS[id].get("name", id))
	if FOODS.has(id):
		return String(FOODS[id].get("name", id))
	return id.replace("_", " ").capitalize()


static func crop_for_seed(seed_id: String) -> String:
	for k: String in CROPS.keys():
		if String(CROPS[k].get("seed", "")) == seed_id:
			return k
	return ""


static func key_of(c: Vector2i) -> String:
	return "%d,%d" % [c.x, c.y]


static func cell_of(key: String) -> Vector2i:
	var p := key.split(",")
	if p.size() < 2:
		return Vector2i(-1, -1)
	return Vector2i(int(p[0]), int(p[1]))


static func plot_at(world: World, c: Vector2i) -> Dictionary:
	if world == null:
		return {}
	var raw: Variant = world.plots.get(key_of(c), {})
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


static func set_plot(world: World, c: Vector2i, plot: Dictionary) -> void:
	if world == null:
		return
	world.plots[key_of(c)] = plot
	_dirty(world)


static func clear_plot(world: World, c: Vector2i) -> void:
	if world == null:
		return
	if world.plots.erase(key_of(c)):
		_dirty(world)


static func _dirty(world: World) -> void:
	if world and world.herb_fx:
		world.herb_fx.queue_redraw()


static func can_till(world: World, c: Vector2i) -> bool:
	if world == null:
		return false
	if not TILLABLE.has(world.get_tile(c)):
		return false
	if world.get_tile(c + Vector2i(0, -1)) != WorldGen.AIR:
		return false
	if not plot_at(world, c).is_empty():
		return false
	return true


static func till(world: World, c: Vector2i) -> bool:
	if not can_till(world, c):
		return false
	set_plot(world, c, {"crop": "", "stage": 0, "watered": false})
	return true


static func plant(world: World, c: Vector2i, seed_id: String) -> bool:
	var crop := crop_for_seed(seed_id)
	if crop == "":
		return false
	var plot := plot_at(world, c)
	if plot.is_empty() or String(plot.get("crop", "")) != "":
		return false
	plot["crop"] = crop
	plot["stage"] = 0
	set_plot(world, c, plot)
	return true


static func water(world: World, c: Vector2i) -> bool:
	var plot := plot_at(world, c)
	if plot.is_empty():
		return false
	if bool(plot.get("watered", false)):
		return false
	plot["watered"] = true
	set_plot(world, c, plot)
	return true


static func _wet_kind(kind: String) -> bool:
	return kind == "rain" or kind == "storm" or kind == "mist" or kind == "snow"


static func apply_rain(world: World, weather: Weather) -> void:
	if world == null or weather == null:
		return
	if not Settings.weather_enabled:
		return
	if weather.precip() == "clear":
		return
	world.farm_rained = true
	var dirty := false
	for k: Variant in world.plots.keys():
		var c := cell_of(String(k))
		var kind := weather.kind_at(world, c)
		if not _wet_kind(kind):
			continue
		var plot: Dictionary = world.plots[k]
		if not bool(plot.get("watered", false)):
			plot["watered"] = true
			world.plots[k] = plot
			dirty = true
	if dirty:
		_dirty(world)


static func dawn(world: World, weather: Weather = null) -> void:
	if world == null:
		return
	if weather:
		apply_rain(world, weather)
	var rained := bool(world.farm_rained)
	world.farm_rained = false
	for k: Variant in world.plots.keys():
		var c := cell_of(String(k))
		var plot: Dictionary = (world.plots[k] as Dictionary).duplicate()
		var crop := String(plot.get("crop", ""))
		var wet := bool(plot.get("watered", false)) or rained
		if weather and not wet:
			wet = _wet_kind(weather.kind_at(world, c))
		if crop != "" and wet:
			var need := int(CROPS.get(crop, {}).get("days", 2))
			plot["stage"] = mini(int(plot.get("stage", 0)) + 1, need)
		plot["watered"] = false
		world.plots[k] = plot
	_dirty(world)


static func harvest(world: World, c: Vector2i, player: Player) -> bool:
	var plot := plot_at(world, c)
	if plot.is_empty():
		return false
	var crop := String(plot.get("crop", ""))
	if crop == "" or not CROPS.has(crop):
		return false
	var need := int(CROPS[crop].get("days", 2))
	if int(plot.get("stage", 0)) < need:
		return false
	var count := 1 + (1 if absi(hash("%s:%d:%d" % [crop, c.x, c.y])) % 2 == 0 else 0)
	if player:
		player.add_item(crop, count)
		if absi(hash("%s-seed-%d-%d" % [crop, c.x, c.y])) % 100 < int(HARVEST_EXTRA_SEED * 100.0):
			var sid := String(CROPS[crop].get("seed", ""))
			if sid != "":
				player.add_item(sid, 1)
		player.farm_note = "Harvested %s." % name_of(crop)
		Achievements.bump(player, "harvests")
	plot["crop"] = ""
	plot["stage"] = 0
	plot["watered"] = false
	set_plot(world, c, plot)
	return true


static func clear_if_gone(world: World, c: Vector2i) -> void:
	if world == null:
		return
	var plot := plot_at(world, c)
	if plot.is_empty():
		return
	if not TILLABLE.has(world.get_tile(c)) or world.get_tile(c + Vector2i(0, -1)) != WorldGen.AIR:
		clear_plot(world, c)


static func is_water_cell(world: World, c: Vector2i) -> bool:
	# Real pool / sheet / cistern water only — open air over grass is often "fishable"
	# by span, and must not refill the can.
	if world == null or world.gen == null:
		return false
	var role := String(world.gen.pool.get(c, ""))
	return role.begins_with("water") or role.begins_with("sheet") or role == "top" or role == "body"


static func can_charges(player: Player) -> int:
	if player == null or player.character == null:
		return 0
	return int(player.character.can_charges)


static func set_charges(player: Player, n: int) -> void:
	if player and player.character:
		player.character.can_charges = clampi(n, 0, CAN_USES)


static func try_use(player: Player, c: Vector2i, selected: String) -> bool:
	if player == null or player.world == null:
		return false
	player.farm_note = ""
	var world: World = player.world
	if is_food(selected):
		return eat(player, selected)
	# Prefer the solid cell under an air aim (the ground the hoe / seed / can acts on).
	var ground := c
	if world.get_tile(c) == WorldGen.AIR:
		ground = c + Vector2i(0, 1)
	if selected == HOE:
		if till(world, ground):
			player.farm_note = "Tilled a plot."
			return true
		player.farm_note = "Nothing here to till."
		return true
	if selected == CAN:
		if is_water_cell(world, c) or is_water_cell(world, ground):
			set_charges(player, CAN_USES)
			player.farm_note = "Rillcan filled."
			return true
		if can_charges(player) <= 0:
			player.farm_note = "The Rillcan is empty."
			return true
		if water(world, ground):
			set_charges(player, can_charges(player) - 1)
			player.farm_note = "Watered the plot."
			return true
		player.farm_note = "Nothing here to water."
		return true
	if is_seed(selected):
		var plot := plot_at(world, ground)
		if plot.is_empty():
			player.farm_note = "Till a plot first."
			return true
		if String(plot.get("crop", "")) != "":
			player.farm_note = "A crop already sits here."
			return true
		if int(player.inventory.get(selected, 0)) <= 0:
			return true
		if plant(world, ground, selected):
			player.add_item(selected, -1)
			if int(player.inventory.get(selected, 0)) <= 0:
				player.inventory.erase(selected)
			player.farm_note = "Planted %s." % name_of(crop_for_seed(selected))
			return true
		return true
	# Bare hand / any tool: harvest a mature crop.
	if harvest(world, ground, player):
		return true
	return false


static func maybe_seed_from_herb(player: Player, herb: String) -> void:
	if player == null or not HERB_SEED.has(herb):
		return
	# Separate roll from worldgen / herb placement so checksums stay put.
	var h := absi(hash("%s:%s:%d" % [herb, str(player.inventory.get(herb, 0)), int(Time.get_ticks_msec())]))
	# Time-based chance is fine in play; tests call the explicit helper below.
	if (h % 100) < int(SEED_FROM_HERB * 100.0):
		player.add_item(String(HERB_SEED[herb]), 1)
		player.farm_note = "Gathered %s, and a seed." % Draughts.name_of(herb)


static func grant_seed_from_herb(player: Player, herb: String) -> String:
	if player == null or not HERB_SEED.has(herb):
		return ""
	var sid := String(HERB_SEED[herb])
	player.add_item(sid, 1)
	return sid


static func maybe_seed_from_catch(player: Player, basin: String, landed: String) -> void:
	if player == null or landed == "":
		return
	# Independent of the catch roll — do not change what was landed.
	var sid := String(BASIN_SEED.get(basin, "siltgrain_seed"))
	var h := absi(hash("%s:%s:%s" % [basin, landed, str(int(player.inventory.get(landed, 0)))]))
	if (h % 100) < int(SEED_FROM_FISH * 100.0):
		player.add_item(sid, 1)


static func foods() -> Array:
	var out: Array = []
	for id: String in FOODS.keys():
		var d: Dictionary = FOODS[id]
		out.append({
			"id": id,
			"name": String(d.get("name", id)),
			"craft": d.get("craft", {}),
			"station": "hearth",
			"line": String(d.get("line", "")),
			"duration": float(d.get("duration", 120.0)),
		})
	return out


static func food(id: String) -> Dictionary:
	return FOODS.get(id, {})


static func need_name(id: String) -> String:
	if is_item(id):
		return name_of(id)
	if Fishing.is_item(id):
		return Fishing.name_of(id)
	return Gulth.label(id)


static func can_cook(player: Player, id: String) -> String:
	if not FOODS.has(id):
		return "Unknown dish."
	if player == null:
		return "No cook."
	var craft: Dictionary = FOODS[id].get("craft", {})
	for k: String in craft.keys():
		if int(player.inventory.get(k, 0)) < int(craft[k]):
			return "Need %s." % need_name(k)
	return ""


static func cook(player: Player, id: String) -> String:
	var why := can_cook(player, id)
	if why != "":
		return why
	var craft: Dictionary = FOODS[id].get("craft", {})
	for k: String in craft.keys():
		player.add_item(k, -int(craft[k]))
	player.add_item(id, 1)
	Achievements.bump(player, "cooks")
	return ""


static func eat(player: Player, id: String) -> bool:
	if player == null or not FOODS.has(id):
		return false
	if int(player.inventory.get(id, 0)) <= 0:
		return false
	player.add_item(id, -1)
	if int(player.inventory.get(id, 0)) <= 0:
		player.inventory.erase(id)
	var d: Dictionary = FOODS[id]
	var fed := {
		"id": id,
		"t": float(d.get("duration", 120.0)),
		"dur": float(d.get("duration", 120.0)),
		"fx": (d.get("fx", {}) as Dictionary).duplicate(),
	}
	player.well_fed = fed
	if player.character:
		player.character.well_fed = fed.duplicate(true)
	player.farm_note = "Well fed — %s." % String(d.get("name", id))
	if player.has_method("gear_changed"):
		player.gear_changed()
	return true


static func tick_well_fed(player: Player, dt: float) -> void:
	if player == null:
		return
	var fed: Dictionary = player.well_fed
	if fed.is_empty():
		return
	fed["t"] = float(fed.get("t", 0.0)) - dt
	if float(fed["t"]) <= 0.0:
		player.well_fed = {}
		if player.character:
			player.character.well_fed = {}
		if player.has_method("gear_changed"):
			player.gear_changed()
		return
	player.well_fed = fed
	if player.character:
		player.character.well_fed = fed.duplicate(true)


static func apply_well_fed_fx(player: Player) -> void:
	if player == null:
		return
	var fed: Dictionary = player.well_fed
	if fed.is_empty():
		return
	var fx: Dictionary = fed.get("fx", {})
	for k: String in fx.keys():
		var cur: Variant = player.gfx.get(k, 0)
		var add: Variant = fx[k]
		if typeof(add) == TYPE_BOOL:
			player.gfx[k] = bool(add) or bool(cur)
		else:
			player.gfx[k] = float(cur) + float(add)


static func well_fed_line(fed: Dictionary) -> String:
	if fed.is_empty():
		return ""
	return "Well fed · %s" % name_of(String(fed.get("id", "")))


static func draw_plots(world: World, ci: CanvasItem, origin: Vector2) -> void:
	if world == null or ci == null:
		return
	var r2 := (World.TILE * 28.0) * (World.TILE * 28.0)
	for k: Variant in world.plots.keys():
		var c := cell_of(String(k))
		var at := Vector2(c * World.TILE)
		if origin != Vector2.ZERO and at.distance_squared_to(origin) > r2:
			continue
		var plot: Dictionary = world.plots[k]
		var wet := bool(plot.get("watered", false))
		var soil := Color8(92, 64, 40) if not wet else Color8(70, 52, 36)
		var lip := Color8(70, 50, 32) if not wet else Color8(56, 42, 28)
		# Tilled face sits on the top of the ground cell (steady, no pulse).
		ci.draw_rect(Rect2(at + Vector2(1, 1), Vector2(World.TILE - 2, 10)), soil)
		ci.draw_rect(Rect2(at + Vector2(1, 1), Vector2(World.TILE - 2, 10)), lip, false, 1.0)
		var crop := String(plot.get("crop", ""))
		if crop == "" or not CROPS.has(crop):
			continue
		var need := maxi(int(CROPS[crop].get("days", 2)), 1)
		var stage := clampi(int(plot.get("stage", 0)), 0, need)
		var stem: Color = CROPS[crop].get("stem", Color8(86, 122, 54))
		var head: Color = CROPS[crop].get("head", Color8(160, 140, 60))
		var air := at + Vector2(0, -World.TILE)
		if stage <= 0:
			# Just planted: a short sprout in the air cell.
			ci.draw_rect(Rect2(air + Vector2(14, 24), Vector2(4, 8)), stem)
		elif stage < need:
			ci.draw_rect(Rect2(air + Vector2(14, 14), Vector2(4, 18)), stem)
			ci.draw_rect(Rect2(air + Vector2(11, 12), Vector2(10, 6)), head)
		else:
			var tex: Texture2D = world.cursor_tex_icon(crop) if world.has_method("cursor_tex_icon") else null
			if tex:
				ci.draw_texture(tex, air)
			else:
				ci.draw_rect(Rect2(air + Vector2(13, 6), Vector2(6, 26)), stem)
				ci.draw_rect(Rect2(air + Vector2(9, 4), Vector2(14, 10)), head)
