shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Small, recessed cave pool. UV.x runs left-to-right; UV.y runs from the
// shaded back edge under the bridge (0) to the near bank (1).
// No screen texture, depth texture, or additional texture is required.
uniform vec4 water_color : source_color = vec4(0.055, 0.19, 0.20, 1.0);
uniform vec4 torch_color : source_color = vec4(0.95, 0.53, 0.16, 1.0);
uniform vec4 ore_color : source_color = vec4(0.12, 0.65, 0.72, 1.0);
uniform float ripple_speed : hint_range(0.0, 2.0) = 0.45;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.35;
uniform float torch_reflection : hint_range(0.0, 1.0) = 1.0;
uniform float ore_reflection : hint_range(0.0, 1.0) = 0.8;
uniform float torch_u : hint_range(0.0, 1.0) = 0.36;
uniform float ore_u : hint_range(0.0, 1.0) = 0.68;

void fragment() {
    float t = TIME * ripple_speed;
    float a = UV.y * 74.0 - t * 1.7 + 0.8 * sin(UV.x * 12.0 + t * 0.4);
    float b = UV.y * 113.0 + t * 1.1 - UV.x * 17.0;
    float wave = sin(a) * 0.72 + sin(b) * 0.28;
    float dx = cos(a) * 0.06 + cos(b) * -0.08;
    float dy = cos(a) * 0.70 + cos(b) * 0.25;
    NORMAL_MAP = normalize(vec3(-dx * ripple_strength, -dy * ripple_strength, 1.0)) * 0.5 + 0.5;

    float u = UV.x + 0.013 * sin(a) + 0.006 * sin(UV.y * 31.0 - t);
    float dash = smoothstep(0.0, 0.35, wave);
    float fade = pow(clamp(1.0 - UV.y, 0.0, 1.0), 0.65);
    float warm = 1.0 - smoothstep(0.018, 0.040, abs(u - torch_u));
    float blue = 1.0 - smoothstep(0.016, 0.037, abs(u - ore_u));
    float shadow = mix(0.48, 1.0, smoothstep(0.0, 0.35, UV.y));

    ALBEDO = water_color.rgb * shadow * (0.9 + 0.1 * wave);
    EMISSION = (torch_color.rgb * warm * torch_reflection
              + ore_color.rgb * blue * ore_reflection) * dash * fade * 0.65;
    ROUGHNESS = 0.68;
    SPECULAR = 0.20;
    METALLIC = 0.0;
}
