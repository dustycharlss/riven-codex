// Highlight cap (Squid's light budget: no pixel above 246). A static soft knee on the brightest channel, hue kept:
// below KNEE nothing changes; KNEE..1 eases into KNEE..CAP. Runs once over the world + backdrop (CanvasLayer 3, under
// the weather sheets and the UI). No time input: it never animates. Runs on EVERY tier (full, mobile, low): the low tier used to skip it and let pixels reach 255.
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float knee = 0.86;
uniform float cap = 0.9647;   // 246 / 255

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float m = max(c.r, max(c.g, c.b));
	if (m > knee) {
		float t = (m - knee) / (1.0 - knee);
		float y = knee + (cap - knee) * (1.0 - (1.0 - t) * (1.0 - t));   // ease-out into the cap, slope 2x at the knee
		y = min(y, cap);
		c *= y / m;
	}
	COLOR = vec4(c, 1.0);
}
