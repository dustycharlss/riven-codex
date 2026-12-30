## Visual Layer 6: subtle world-only per-biome colour grade.
## Folded into the existing world CanvasModulate and the backdrop modulate.
## No full-screen overlay, no screen texture, no extra draw call. HUD and weather canvases stay untinted.
class_name BiomeGrade
extends Node

const GRADES := {
	"ashwood": Color(1.0, 0.992, 0.972),
	"cutstone": Color(0.986, 0.982, 1.0),
	"frost": Color(0.955, 0.982, 1.0),
	"palefen": Color(0.962, 1.0, 0.982),
}
const CAVE := Color(1.0, 0.978, 0.948)

var main: Main
var backdrop_tint: CanvasModulate
var grade := Color.WHITE
var _base := Color.WHITE
var _written := Color(-1, -1, -1, -1)
var _have_base := false

static func biome_grade(biome: String) -> Color:
	return GRADES.get(biome, Color.WHITE)

static func grade_for(biome: String, depth: float) -> Color:
	var c := biome_grade(biome)
	return c.lerp(c * CAVE, clampf(depth, 0.0, 1.0))

static func mul(a: Color, b: Color) -> Color:
	return Color(a.r * b.r, a.g * b.g, a.b * b.b, a.a)

func _ready() -> void:
	name = "BiomeGrade"
	process_priority = 1000

## Called by ambient-light writers with the ungraded tint they want to show.
func commit_base(base: Color) -> void:
	_base = base
	_have_base = true
	_apply()

func ungraded() -> Color:
	if main != null and main.light_tint != null and _have_base and main.light_tint.color.is_equal_approx(_written):
		return _base
	if main != null and main.light_tint != null:
		return main.light_tint.color
	return Color.WHITE

func _process(_delta: float) -> void:
	if main == null or main.world == null or main.camera == null or main.world.gen == null:
		return
	var cam := main.camera.global_position
	var cx := clampi(int(cam.x / World.TILE), 0, main.world.gen.width - 1)
	var biome := "ashwood"
	match main.world.gen.biome_at(cx):
		WorldGen.Biome.CUTSTONE:
			biome = "cutstone"
		WorldGen.Biome.FROST:
			biome = "frost"
		WorldGen.Biome.PALEFEN:
			biome = "palefen"
	var surf := float(main.world.gen.surface[cx] * World.TILE)
	var depth := clampf((cam.y - surf) / 300.0, 0.0, 1.0)
	grade = grade_for(biome, depth)
	if main.light_tint != null:
		var shown := main.light_tint.color
		if not _have_base or not shown.is_equal_approx(_written):
			_base = shown
			_have_base = true
	_apply()

func _apply() -> void:
	if main == null:
		return
	if main.light_tint != null and _have_base:
		_written = mul(_base, grade)
		main.light_tint.color = _written
	if backdrop_tint != null:
		backdrop_tint.color = grade
