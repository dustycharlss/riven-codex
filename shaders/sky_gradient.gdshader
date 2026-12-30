shader_type canvas_item;

uniform vec4 top_color : source_color = vec4(0.2, 0.3, 0.5, 1.0);
uniform vec4 mid_color : source_color = vec4(0.4, 0.4, 0.6, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.8, 0.6, 0.5, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.8, 0.6, 1.0);
uniform vec2 glow_position = vec2(488.0, 150.0);
uniform float glow_strength = 0.15;
uniform float cave_depth = 0.0;
varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float t = clamp(local_pos.y / 250.0, 0.0, 1.0);
	vec3 c;
	if (t < 0.5) {
		float u = t * 2.0;
		// Smooth curves with continuous slope through the middle colour.
		c = mix(top_color.rgb, mid_color.rgb, smoothstep(0.0, 1.0, u));
	} else {
		float u = (t - 0.5) * 2.0;
		c = mix(mid_color.rgb, horizon_color.rgb, smoothstep(0.0, 1.0, u));
	}
	vec2 d = (local_pos - glow_position) / vec2(310.0, 105.0);
	float glow = exp(-dot(d, d) * 1.6);
	c = mix(c, glow_color.rgb, glow * glow_strength);
	c = mix(c, vec3(0.03, 0.02, 0.04), cave_depth);
	COLOR = vec4(c, 1.0);
}
