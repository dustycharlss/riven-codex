shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// Warm amber-orange torch wash that blends back into cave depth haze.
// MultiMeshINSTANCE_CUSTOM.r carries per-echo depth attenuation (0.0..1.0).
uniform vec3 glow_color : source_color = vec3(1.0, 0.46, 0.10);
uniform float intensity : hint_range(0.0, 4.0) = 1.45;
uniform float falloff_power : hint_range(0.5, 4.0) = 1.8;

varying float v_depth_fade;

void vertex() {
	// Default to 1.0 when not driven by MultiMesh custom data.
	v_depth_fade = INSTANCE_CUSTOM.r > 0.001 ? INSTANCE_CUSTOM.r : 1.0;
}

void fragment() {
	vec2 centered = UV * 2.0 - vec2(1.0);
	float dist = clamp(length(centered), 0.0, 1.0);
	float radial = pow(1.0 - dist, falloff_power);
	float strength = radial * intensity * v_depth_fade;
	ALBEDO = glow_color * strength;
	ALPHA = clamp(radial * v_depth_fade, 0.0, 1.0);
}
