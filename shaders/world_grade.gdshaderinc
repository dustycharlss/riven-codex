// Per-biome palette grade for the world tile layers (RenderFX.grade_material). One 16^3 LUT strip per biome
// stacked in lut_atlas (256 x 16*rows); biome_map holds per-column weights (R Ashwood, G Cutstone, B Frost) so a
// border cross-fades; its alpha is the column's surface row / 255, and below it the caves LUT (row 3) takes over by
// depth. Identity LUTs = no change (the neutral default). Static: nothing here depends on time.
// Lighting (PointLight2D / DirectionalLight2D, CanvasTexture normal maps) still runs after this fragment.
#ifndef PALEFEN_GRADE
#define PALEFEN_GRADE 0
#endif
uniform sampler2D lut_atlas : filter_linear, repeat_disable;
uniform sampler2D biome_map : filter_linear, repeat_disable;
uniform float world_px_width = 16000.0;
uniform float lut_rows = 4.0;
uniform float tile_px = 32.0;
uniform float cave_from = 3.0;   // cells below the surface: caves grade starts
uniform float cave_full = 8.0;   // ... and is full
uniform float strength = 1.0;
uniform float cave_strength = 1.0;   // how far the caves LUT moves a colour (toward Squid's ungraded cave previews)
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
	vec4 bm = texture(biome_map, vec2(clamp(world_pos.x / world_px_width, 0.0, 1.0), 0.5));
	vec3 w = bm.rgb;
	float sum = max(w.r + w.g + w.b, 0.0001);
	// Skip LUT fetches for biomes that have no weight here, and the caves LUT when we are on the surface.
	// Zero-weight mixes were already a no-op; this is the same colour, fewer samples (most of a surface walk).
	vec3 graded = vec3(0.0);
	if (w.r > 0.0) graded += lut(col.rgb, 0.0) * w.r;
	if (w.g > 0.0) graded += lut(col.rgb, 1.0) * w.g;
	if (w.b > 0.0) graded += lut(col.rgb, 2.0) * w.b;
	// Pale Fen (batch 7): residual weight 1-(ash+cut+frost). Compiled in only when PALEFEN_GRADE is set,
	// so overworld chunks keep the cheaper 4-LUT path (same colour when p is 0).
#if PALEFEN_GRADE
	float p = max(1.0 - (w.r + w.g + w.b), 0.0);
	if (p > 0.0) { graded += lut(col.rgb, 4.0) * p; sum += p; }
#endif
	graded /= sum;
	float surf_px = bm.a * 255.0 * tile_px;
	float cave_w = smoothstep(surf_px + cave_from * tile_px, surf_px + cave_full * tile_px, world_pos.y);
	if (cave_w > 0.0) {
		graded = mix(graded, mix(col.rgb, lut(col.rgb, 3.0), cave_strength), cave_w);
	}
	COLOR = vec4(mix(col.rgb, graded, strength), col.a);
#ifdef EMISSIVE_MASK
	COLOR.a *= SPECULAR_SHININESS.r;   // the emissive layer: only Squid's _e pixels show
#endif
}
