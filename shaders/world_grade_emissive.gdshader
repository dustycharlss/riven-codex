// The same grade for the emissive tile layer: unshaded, so ore glints read in dark caves (steady, no time input).
shader_type canvas_item;
render_mode unshaded;
#define EMISSIVE_MASK
#include "res://shaders/world_grade.gdshaderinc"
