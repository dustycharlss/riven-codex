shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform sampler2D layer_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 haze_color : source_color = vec4(0.66, 0.68, 0.65, 1.0);
uniform float haze = 0.0;
uniform float offset_x = 0.0;
uniform float bottom_limit = 0.998;
uniform float darkness = 0.0;

void fragment() {
    vec2 uv = vec2(UV.x + offset_x, clamp(UV.y, 0.002, bottom_limit));
    vec4 col = texture(layer_tex, uv);
    vec3 rgb = mix(col.rgb, haze_color.rgb, haze);
    ALBEDO = rgb * (1.0 - darkness);
    ALPHA = col.a;
}
