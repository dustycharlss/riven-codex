// Palette swap for paper-doll layers. Layer PNGs are grayscale "index" art:
// R channel 0 / 85 / 170 / 255  ->  stops c0 (outline/dark) .. c3 (highlight). Alpha = coverage.
// Vertex colour (modulate, e.g. dodge fade) is preserved. Compatibility-renderer safe.
shader_type canvas_item;
uniform vec4 c0 : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform vec4 c1 : source_color = vec4(0.35, 0.35, 0.35, 1.0);
uniform vec4 c2 : source_color = vec4(0.6, 0.6, 0.6, 1.0);
uniform vec4 c3 : source_color = vec4(0.9, 0.9, 0.9, 1.0);
varying vec4 mod_color;

void vertex() {
	mod_color = COLOR;
}

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float i = t.r * 3.0;
	vec4 col = i < 0.5 ? c0 : (i < 1.5 ? c1 : (i < 2.5 ? c2 : c3));
	COLOR = vec4(col.rgb, t.a * col.a) * mod_color;
}
