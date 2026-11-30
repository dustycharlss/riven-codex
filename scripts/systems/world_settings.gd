## Every knob the world generator reads. Same seed + same settings => identical world.
## Persisted inside the world save (WorldSave). Tier is fixed at creation (no scaling to the character).
class_name WorldSettings
extends Resource

## World tier (frozen at creation). Named Settled/Wild/Riven so it never collides with
## character difficulty (Standard/Hard/Relentless), which lives on CharacterData.
enum Tier { SETTLED, WILD, RIVEN }
const TIER_NAMES := ["Settled", "Wild", "Riven"]
const SIZE_PRESETS := {
	"Small": Vector2i(300, 100),    # 32 px tiles: same pixel size as the 16 px 600 x 200
	"Medium": Vector2i(500, 130),
	"Large": Vector2i(800, 160),
}
## Content presets only touch abundance/density knobs, never size or seed.
const CONTENT_PRESETS := {
	"Classic": {"ore_abundance": 1.0, "biome_size": 1.0, "cave_density": 1.0, "structure_density": 1.0, "trader_count": 2, "enemy_spawn_rate": 1.0, "raid_frequency": 1.0},
	"Rich": {"ore_abundance": 1.8, "biome_size": 1.0, "cave_density": 1.2, "structure_density": 1.4, "trader_count": 3, "enemy_spawn_rate": 0.8, "raid_frequency": 0.6},
	"Harsh": {"ore_abundance": 0.6, "biome_size": 0.75, "cave_density": 1.4, "structure_density": 0.7, "trader_count": 1, "enemy_spawn_rate": 1.5, "raid_frequency": 1.6},
}

## Generator version the world was made with. New worlds get WorldGen.GEN_VERSION; a save keeps its own, so a v6
## world regenerates the v6 trees cell for cell (saves replay a tile diff over a regenerated world).
const LEGACY_GEN_VERSION := 6
@export var gen_version := WorldGen.GEN_VERSION
@export var world_id := ""   # UUID; houses on characters point here
@export var world_name := "New World"
@export var seed_value := 0
@export var size_preset := "Medium"
@export var width := 500
@export var height := 130
@export var tier: Tier = Tier.SETTLED
@export var content_preset := "Classic"
@export_range(0.0, 3.0) var ore_abundance := 1.0      # x ore vein frequency
@export_range(0.5, 2.0) var biome_size := 1.0         # x biome band width (smaller = denser biome alternation)
@export_range(0.0, 2.0) var cave_density := 1.0
@export_range(0.0, 2.0) var structure_density := 1.0  # ruins, pillars, trees
@export_range(0, 6) var trader_count := 2             # trader camps placed on the surface
@export_range(0.0, 3.0) var enemy_spawn_rate := 1.0   # runtime only (does not change tiles)
@export_range(0.0, 3.0) var raid_frequency := 1.0     # runtime only: house raids
@export_range(0, 3) var biome_density_ashwood := 2     # None / Low / Normal / High (WorldGen.DENSITY_NAMES); Normal = classic mix
@export_range(0, 3) var biome_density_cutstone := 2
@export_range(0, 3) var biome_density_frost := 2
const GEN_KEYS := ["gen_version", "seed_value", "width", "height", "tier", "ore_abundance", "biome_size", "cave_density", "structure_density", "trader_count", "biome_density_ashwood", "biome_density_cutstone", "biome_density_frost"]

static func make(p_seed: int, p_size := "Medium", p_content := "Classic", p_tier := Tier.SETTLED) -> WorldSettings:
	var s := WorldSettings.new()
	s.world_id = CharacterData.new_uuid()
	s.seed_value = p_seed
	s.apply_size(p_size)
	s.apply_content(p_content)
	s.tier = p_tier
	return s

func apply_size(name: String) -> void:
	size_preset = name
	var v: Vector2i = SIZE_PRESETS.get(name, SIZE_PRESETS["Medium"])
	width = v.x
	height = v.y

func apply_content(name: String) -> void:
	content_preset = name
	var p: Dictionary = CONTENT_PRESETS.get(name, CONTENT_PRESETS["Classic"])
	for k in p.keys():
		set(k, p[k])

## Enemy stat multipliers come from the world's fixed tier only.
func tier_hp_mult() -> float:
	return [1.0, 1.35, 1.8][tier]

func tier_damage_mult() -> float:
	return [1.0, 1.25, 1.6][tier]

## Raids are hard-disabled when raid_frequency <= 0.
func raids_enabled() -> bool:
	return raid_frequency > 0.0

## Deterministic sub-seed per generator subsystem so changing one knob never reshuffles another stream.
func stream_seed(subsystem: String) -> int:
	return ("%d|%s|%d" % [seed_value, subsystem, WorldGen.STREAM_VERSION]).hash() & 0x7fffffff

func to_dict() -> Dictionary:
	var d := {}
	for k in ["world_id", "world_name", "seed_value", "size_preset", "width", "height", "tier", "content_preset", "ore_abundance", "biome_size", "cave_density", "structure_density", "trader_count", "enemy_spawn_rate", "raid_frequency", "biome_density_ashwood", "biome_density_cutstone", "biome_density_frost"]:
		d[k] = get(k)
	d["gen_version"] = gen_version
	return d

static func from_dict(d: Dictionary) -> WorldSettings:
	var s := WorldSettings.new()
	s.gen_version = LEGACY_GEN_VERSION   # a save without the key predates v7: it keeps the v6 trees
	for k in d.keys():
		if k in s:
			var cur: Variant = s.get(k)
			var v: Variant = d[k]
			if typeof(cur) == TYPE_INT:
				v = int(v)
			elif typeof(cur) == TYPE_FLOAT:
				v = float(v)
			s.set(k, v)
	return s

func gen_signature() -> String:
	var parts: Array = []
	for k in GEN_KEYS:
		parts.append(str(get(k)))
	return "|".join(parts)
