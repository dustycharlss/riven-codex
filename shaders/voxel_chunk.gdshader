// Stylized 2.5D voxel chunk shader (Godot 4.7 gl_compatibility).
// Opaque early-Z friendly: no ALPHA writes. Samples a Texture2DArray per chunk (1 draw call).
// UV = world-tiled quad coordinates; UV2.x = material layer index; COLOR.rgb = baked vertex AO * DarkWalls.
shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform sampler2DArray albedo_arr : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray normal_arr : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray orm_arr : filter_linear_mipmap, repeat_enable;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.85;
uniform float emission_energy : hint_range(0.0, 6.0) = 2.4;

varying float v_layer;

void vertex() {
	v_layer = floor(UV2.x + 0.5);
}

void fragment() {
	vec3 uvw = vec3(UV, v_layer);
	vec3 alb = texture(albedo_arr, uvw).rgb;
	vec3 orm = texture(orm_arr, uvw).rgb;
	ALBEDO = alb * COLOR.rgb;
	AO = orm.r;
	ROUGHNESS = clamp(orm.g, 0.15, 0.98);
	METALLIC = orm.b;
	vec2 nxy = texture(normal_arr, uvw).rg * 2.0 - 1.0;
	NORMAL_MAP = vec3(nxy, sqrt(max(0.0, 1.0 - dot(nxy, nxy)))) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_strength;
	EMISSION = int(v_layer) == 11 ? alb * vec3(0.74, 0.34, 1.0) * emission_energy : vec3(0.0);
	SPECULAR = 0.20;
}
