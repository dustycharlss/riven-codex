shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
void fragment() {
    float shade = max(COLOR.r, max(COLOR.g, COLOR.b));
    vec3 col = vec3(0.36, 0.12, 0.65) * (0.35 + shade);
    ALBEDO = col;
    EMISSION = col * 0.30;
    ROUGHNESS = 0.35;
    SPECULAR = 0.3;
}
