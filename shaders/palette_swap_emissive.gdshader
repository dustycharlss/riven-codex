// Unshaded twin of palette_swap for the hero's accent runes: same palette lookup, alpha *= the _e mask (the
// CanvasTexture specular), so the runes read in the dark. Steady: no time input.
shader_type canvas_item;
render_mode unshaded;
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
	COLOR = vec4(col.rgb, t.a * col.a * SPECULAR_SHININESS.r) * mod_color;
}
