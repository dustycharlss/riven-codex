// Per-biome palette grade for the world tile layers (RenderFX.grade_material). One 16^3 LUT strip per biome
// stacked in lut_atlas (256 x 16*rows); biome_map holds per-column weights (R Ashwood, G Cutstone, B Frost) so a
// border cross-fades. Identity LUTs = no change (the neutral default). Static: nothing here depends on time.
// Lighting (PointLight2D / DirectionalLight2D, CanvasTexture normal maps) still runs after this fragment.
shader_type canvas_item;
uniform sampler2D lut_atlas : filter_linear, repeat_disable;
uniform sampler2D biome_map : filter_linear, repeat_disable;
uniform float world_px_width = 16000.0;
uniform float lut_rows = 3.0;
uniform float strength = 1.0;
varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

vec3 lut(vec3 c, float row) {
	float n = 16.0;
	vec2 px = 1.0 / vec2(n * n, n * lut_rows);
	float bf = c.b * (n - 1.0);
	float b0 = floor(bf);
	float b1 = min(b0 + 1.0, n - 1.0);
	float r = c.r * (n - 1.0);   // bilinear inside a slice (r, g never cross a slice edge), linear across b
	float g = c.g * (n - 1.0);
	float y = (row * n + g + 0.5) * px.y;
	vec3 c0 = texture(lut_atlas, vec2((b0 * n + r + 0.5) * px.x, y)).rgb;
	vec3 c1 = texture(lut_atlas, vec2((b1 * n + r + 0.5) * px.x, y)).rgb;
	return mix(c0, c1, bf - b0);
}

void fragment() {
	vec4 col = COLOR;
	vec3 w = texture(biome_map, vec2(clamp(world_pos.x / world_px_width, 0.0, 1.0), 0.5)).rgb;
	float sum = max(w.r + w.g + w.b, 0.0001);
	vec3 graded = (lut(col.rgb, 0.0) * w.r + lut(col.rgb, 1.0) * w.g + lut(col.rgb, 2.0) * w.b) / sum;
	COLOR = vec4(mix(col.rgb, graded, strength), col.a);
}
