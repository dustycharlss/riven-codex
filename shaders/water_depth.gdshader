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
	float left = banks.r * 128.0 + delta.x;
	float right = banks.g * 128.0 - delta.x;
	float floor_d = banks.b * 128.0 - delta.y;
	float flags = floor(info.x + 0.5);
	bool surface = mod(flags, 2.0) >= 1.0;
	bool left_bank = mod(floor(flags / 2.0), 2.0) >= 1.0;
	bool right_bank = mod(floor(flags / 4.0), 2.0) >= 1.0;
	bool floor_bank = mod(floor(flags / 8.0), 2.0) >= 1.0;
	float sky_exposure = banks.a;
	float t = anim_time;
	float x = p.x;

	float wave = 0.0;
	float shore = min(left, right);
	if (surface) {
		float wave = sin(x * 0.145 - t * 1.65) * 0.65 + sin(x * 0.061 + t * 1.05 + 1.3) * 0.35;
		wave = floor(wave * 1.5 + 0.5) * 0.5;
		float meniscus = (1.0 - smoothstep(0.0, 4.0, max(shore, 0.0)));
		if (meniscus > 0.5) {
			wave = -1.0;
		}
		if (d < wave) {
			discard;
		}
	}
	float sd = surface ? d - wave : d;

	// Gentle, broad boundaries between clean depth bands.
	float bend = sin(x * 0.072 + 0.8) * 1.6 + sin(x * 0.137 + 2.1) * 0.8;
	float shallows = (1.0 - smoothstep(0.0, 15.0, max(shore, 0.0))) * 7.0;
	float near_floor = (1.0 - smoothstep(0.0, 8.0, max(floor_d, 0.0)));
	float effective = d + bend - shallows * (1.0 - smoothstep(30.0, 75.0, d));
	// A shallow shelf stays clearer; deep bottoms remain dark.
	effective -= near_floor * 4.0 * (1.0 - smoothstep(24.0, 40.0, d));

	vec4 col = shallow_color;
	if (effective >= 64.0) {
		col = bottom_color;
	} else if (effective >= 43.0) {
		col = deep_color;
	} else if (effective >= 29.0) {
		col = lower_color;
	} else if (effective >= 17.0) {
		col = middle_color;
	} else if (effective >= 8.0) {
		col = upper_color;
	}

	float fade = 1.0 - smoothstep(24.0, 62.0, d);
	float sun_fade = mix(0.45, 1.0, sky_exposure);

	// Soft, broad shafts of refracted light in the upper water.
	if (d > 5.0 && d < 52.0) {
		float ray_x = mod(x + d * 0.38 - t * 1.3 + sin(d * 0.12 + t * 0.6) * 1.2, 73.0);
		if (ray_x > 12.0 && ray_x < 20.0) {
			col = over(col, vec3(0.55, 0.88, 0.86), 0.10 * fade * sun_fade);
		} else if (ray_x > 24.0 && ray_x < 27.0) {
			col = over(col, vec3(0.55, 0.88, 0.86), 0.065 * fade * sun_fade);
		}
	}

	// Sparse, connected caustic arcs.
	if (d > 7.0 && d < 62.0) {
		float cx = x - t * 2.4;
		float curve = d + sin(cx * 0.105) * 2.6 + sin(cx * 0.047 + d * 0.055 + 1.7) * 1.8;
		float line = mod(curve, 12.5);
		float segment = sin(cx * 0.066 + floor(curve / 12.5) * 2.4 + 0.6);
		if (line < 1.0 && segment > 0.05) {
			col = over(col, vec3(0.65, 0.93, 0.88), 0.40 * fade * sun_fade);
		} else if (line >= 1.0 && line < 1.5 && segment > 0.55) {
			col = over(col, vec3(0.40, 0.79, 0.80), 0.16 * fade * sun_fade);
		}
		float cx2 = x + t * 1.5;
		float curve2 = d - sin(cx2 * 0.12 + 1.0) * 1.8 + 5.0;
		if (mod(curve2, 17.0) < 0.5 && sin(cx2 * 0.08 - d * 0.04 + 2.0) > 0.55 && d < 38.0) {
			col = over(col, vec3(0.72, 0.91, 0.93), 0.32 * fade * sun_fade);
		}
	}

	// Reflected sky immediately below the open surface.
	if (d >= -1.5 && d < 9.0) {
		float reflect_strength = mix(0.18, 1.0, sky_exposure);
		if (d < 6.5) {
			col = over(col, reflection_alt.rgb, (0.20 - 0.024 * max(d, 0.0)) * reflect_strength);
		}
		float rx = x + t * 1.8;
		float r1 = sin(rx * 0.092 + 0.4);
		float r2 = sin(rx * 0.073 + 2.8);
		if (d >= 2.5 && d < 3.5 && r1 > -0.15) {
			col = over(col, reflection_color.rgb, 0.78 * reflect_strength);
		}
		if (d >= 3.5 && d < 4.5 && r1 > 0.45) {
			col = over(col, reflection_color.rgb, 0.48 * reflect_strength);
		}
		if (d >= 5.5 && d < 6.5 && r2 > 0.05) {
			col = over(col, reflection_alt.rgb, 0.72 * reflect_strength);
		}
		if (d >= 7.5 && d < 8.0 && r1 > 0.65) {
			col = over(col, reflection_color.rgb, 0.42 * reflect_strength);
		}
	}

	if (surface) {
		vec3 crest = mix(vec3(0.55, 0.87, 0.88), reflection_color.rgb, 0.55 * sky_exposure);
		if (sd < 1.0) {
			col = over(col, crest, 0.94);
			if (wave < 0.0 && sin(x * 0.11 - t * 1.3 + 0.8) > -0.25) {
				col = over(col, mix(vec3(0.88, 0.94, 0.86), reflection_color.rgb, 0.40 * sky_exposure), 0.95);
			}
		} else if (sd < 1.5 && wave <= 0.0) {
			col = over(col, mix(vec3(0.36, 0.76, 0.78), reflection_alt.rgb, 0.35), 0.58);
		}
	}

	// Broken foam gathers against solid banks and fades with depth.
	vec3 foam = mix(vec3(0.72, 0.91, 0.87), reflection_color.rgb, 0.25 * sky_exposure);
	float wall = 128.0;
	if (left_bank) wall = min(wall, left);
	if (right_bank) wall = min(wall, right);
	if (wall < 7.0) {
		float lap = sin(t * 1.8 + x * 0.035) * 0.5 + 0.5;
		float reach = 3.0 + lap * 2.0;
		if (d < 2.0 && wall < reach + 1.0) {
			col = over(col, foam, 0.90);
		} else if (d >= 1.5 && d < 3.0 && wall < reach - 1.0) {
			col = over(col, foam, 0.66);
		} else if (d >= 3.5 && d < 4.5 && wall > reach && wall < reach + 1.5) {
			col = over(col, foam, 0.48);
		}
		if (wall < 1.0 && d >= 3.0) {
			float bits = sin(p.y * 0.36 - t * 1.4 + x * 0.21);
			if (bits > 0.05) {
				col = over(col, foam, mix(0.48, 0.20, smoothstep(10.0, 70.0, d)));
			}
		}
	}
	if (floor_bank && floor_d < 1.5) {
		float bits = sin(x * 0.22 + t * 0.9) + sin(x * 0.09 - t * 0.6) * 0.45;
		if (floor_d < 1.0 && bits > 0.35) {
			col = over(col, foam, mix(0.40, 0.22, smoothstep(20.0, 70.0, d)));
		} else if (floor_d >= 1.0 && bits > 1.05) {
			col = over(col, foam, 0.20);
		}
	}

	COLOR = col;
}
