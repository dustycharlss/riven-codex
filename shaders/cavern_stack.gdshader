// Visual Layer 7: far cavern, subterranean mist, and midground cavern in one lit pass.
// Clipped below the surface horizon so sky never receives cave pixels. No screen texture.
shader_type canvas_item;

uniform sampler2D far_tex : repeat_enable, filter_nearest;
uniform sampler2D mid_tex : repeat_enable, filter_nearest;
uniform sampler2D organic_far_tex : repeat_enable, filter_nearest;
uniform sampler2D organic_mid_tex : repeat_enable, filter_nearest;
uniform sampler2D zone_tex : filter_nearest;
uniform vec2 zone_size = vec2(1.0, 1.0);
uniform sampler2D surface_tex : filter_nearest;
uniform float far_parallax = 0.09;
uniform float mist_parallax = 0.13;
uniform float mid_parallax = 0.20;
uniform float drift = 0.0;
uniform float cam_x = 0.0;
uniform float cam_y = 0.0;
uniform float world_width = 640.0;
uniform float tile = 32.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float mid_opacity = 0.92;
uniform vec4 mist_color : source_color = vec4(0.55, 0.52, 0.62, 1.0);
uniform float mist_opacity = 0.22;
uniform vec2 tex_size = vec2(640.0, 360.0);

varying vec2 world_pos;

void vertex() {
	world_pos = VERTEX;
}

void fragment() {
	float u = clamp(world_pos.x / max(world_width, 1.0), 0.0, 0.9999);
	float surf = texture(surface_tex, vec2(u, 0.5)).r * 255.0;
	float horizon = (surf + 1.0) * tile;
	if (world_pos.y < horizon) {
		discard;
	}
	vec2 far_uv = vec2((world_pos.x - cam_x * (1.0 - far_parallax)) / tex_size.x, (world_pos.y - cam_y + tex_size.y * 0.5) / tex_size.y);
	vec2 mid_uv = vec2((world_pos.x - cam_x * (1.0 - mid_parallax)) / tex_size.x, (world_pos.y - cam_y + tex_size.y * 0.5) / tex_size.y);
	vec2 cell = floor(world_pos / tile);
	vec2 zuv = (cell + vec2(0.5)) / zone_size;
	float special = texture(zone_tex, zuv).r;
	vec4 far_c = texture(organic_far_tex, far_uv);
	vec4 mid_c = texture(organic_mid_tex, mid_uv);
	vec4 ruin_far = texture(far_tex, far_uv);
	vec4 ruin_mid = texture(mid_tex, mid_uv);
	far_c = mix(far_c, ruin_far, step(0.5, special));
	mid_c = mix(mid_c, ruin_mid, step(0.5, special));
	// Organic mid is opaque rock; keep it behind a light haze and darker than foreground.
	if (special < 0.5) {
		mid_c.a = 0.55;
	}
	vec3 col = far_c.rgb * tint.rgb;
	float depth_below = world_pos.y - horizon;
	float band = smoothstep(40.0, 120.0, depth_below) * (1.0 - smoothstep(220.0, 340.0, depth_below));
	float x = world_pos.x * mist_parallax + drift;
	float wave = 0.72 + 0.18 * sin(x * 0.012) + 0.10 * sin(x * 0.027 + 1.4);
	float mist_a = mist_opacity * band * clamp(wave, 0.0, 1.0);
	col = mix(col, mist_color.rgb, mist_a);
	float mid_a = mid_c.a * mid_opacity;
	col = mix(col, mid_c.rgb * tint.rgb, mid_a);
	COLOR = vec4(col, 1.0);
}
