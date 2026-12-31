shader_type canvas_item;

// UI-only HSB accent tint shader for Squid's pure grayscale UI kit masks (*_mask*.png).
// Never applied to world nodes. Preserves mask luminance shading and alpha cleanly.
uniform vec4 accent_color : source_color = vec4(0.8745, 0.7059, 0.3922, 1.0);
uniform float brightness_boost : hint_range(0.5, 1.5) = 1.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float lum = tex.r;
	vec3 tinted = accent_color.rgb * lum * brightness_boost;
	// COLOR already holds texture(TEXTURE, UV) * vertex_color (which carries CanvasItem.modulate/self_modulate)
	float mod_a = (tex.a > 0.0001) ? (COLOR.a / tex.a) : 1.0;
	COLOR = vec4(clamp(tinted, vec3(0.0), vec3(1.0)), tex.a * accent_color.a * mod_a);
}
