shader_type canvas_item;

uniform float anim_time = 1.5;
uniform vec4 shallow_color : source_color = vec4(0.32, 0.76, 0.74, 0.46);
uniform vec4 upper_color : source_color = vec4(0.20, 0.64, 0.71, 0.53);
uniform vec4 middle_color : source_color = vec4(0.12, 0.49, 0.66, 0.60);
uniform vec4 lower_color : source_color = vec4(0.10, 0.35, 0.59, 0.67);
uniform vec4 deep_color : source_color = vec4(0.12, 0.23, 0.49, 0.72);
uniform vec4 bottom_color : source_color = vec4(0.14, 0.16, 0.40, 0.76);
uniform vec4 reflection_color : source_color = vec4(0.7, 0.85, 0.9, 1.0);
uniform vec4 reflection_alt : source_color = vec4(0.5, 0.7, 0.85, 1.0);

varying vec2 world_pos;
varying vec2 info;
varying vec4 banks;

void vertex() {
	world_pos = VERTEX;
	info = UV;
	banks = COLOR;
}

vec4 over(vec4 base, vec3 c, float a) {
	float out_a = a + base.a * (1.0 - a);
	vec3 out_c = (c * a + base.rgb * base.a * (1.0 - a)) / max(out_a, 0.001);
	return vec4(out_c, out_a);
}

void fragment() {
	// Half world units are single pixels in the 1280x720 canvas.
	vec2 p = floor(world_pos * 2.0 + 0.002) * 0.5 + vec2(0.25);
	vec2 delta = p - world_pos;
	float d = info.y + delta.y;
	float flags = floor(info.x + 0.5);
	bool surface = mod(flags, 2.0) >= 1.0;
	float sky_exposure = banks.a;
	float t = anim_time;
	float x = p.x;
	float shore = min(banks.r, banks.g) * 128.0;

	float wave = 0.0;
	if (surface) {
		wave = sin(x * 0.145 - t * 1.65) * 0.35 + sin(x * 0.061 + t * 1.05 + 1.3) * 0.20;
		wave = floor(wave * 2.0 + 0.5) * 0.5;
		if (d < wave) {
			discard;
		}
	}

	// Continuous, translucent gradient from shallow teal to deep blue-indigo.
	float shallows = (1.0 - smoothstep(0.0, 15.0, max(shore, 0.0))) * 4.0;
	float depth = max(d, 0.0) - shallows * (1.0 - smoothstep(12.0, 40.0, max(d, 0.0)));
	vec4 col = mix(shallow_color, upper_color, smoothstep(0.0, 12.0, depth));
	col = mix(col, middle_color, smoothstep(12.0, 24.0, depth));
	col = mix(col, lower_color, smoothstep(24.0, 36.0, depth));
	col = mix(col, deep_color, smoothstep(36.0, 52.0, depth));
	col = mix(col, bottom_color, smoothstep(52.0, 76.0, depth));

	// A broad, faint glow just beneath the open surface.
	float upper = 1.0 - smoothstep(0.0, 20.0, max(d, 0.0));
	float drift = 0.5 + 0.5 * sin(x * 0.045 - t * 0.55);
	col = over(col, vec3(0.48, 0.84, 0.82), upper * upper * (0.045 + 0.035 * drift) * mix(0.45, 1.0, sky_exposure));

	// Soft sky reflection, confined to the top of the water.
	float reflection_fade = 1.0 - smoothstep(0.0, 6.0, max(d, 0.0));
	float shimmer = 0.5 + 0.5 * sin(x * 0.085 - t * 1.1);
	vec3 reflected = mix(reflection_alt.rgb, reflection_color.rgb, shimmer);
	col = over(col, reflected, reflection_fade * reflection_fade * 0.24 * mix(0.18, 1.0, sky_exposure));

	// One to two screen pixels of gently undulating surface rim.
	float sd = surface ? d - wave : d;
	if (surface && sd < 1.0) {
		vec3 rim = mix(vec3(0.43, 0.75, 0.76), mix(reflection_alt.rgb, reflection_color.rgb, 0.45 + 0.40 * shimmer), 0.68 * sky_exposure);
		col = over(col, rim, sd < 0.5 ? 0.78 : 0.30);
	}

	COLOR = col;
}
