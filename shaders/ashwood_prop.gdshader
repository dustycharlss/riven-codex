shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2DArray albedo_arr : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray normal_arr : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray orm_arr : filter_linear_mipmap, repeat_enable;
uniform bool textured = false;
uniform bool vertex_colors = false;
uniform vec4 base_color : source_color = vec4(1.0);
uniform vec4 haze_color : source_color = vec4(0.45, 0.52, 0.60, 1.0);
uniform float haze = 0.0;
uniform float emission_strength = 0.0;
uniform float roughness_value = 0.92;
uniform float cave_fill = 0.0;
uniform bool ground_ruins = false;
uniform float ground_camera_height = 5.3068;
uniform float ground_camera_z = 16.0;

void vertex() {
    if (ground_ruins) {
        float origin_z = MODEL_MATRIX[3].z;
        float drop = ground_camera_height * max(0.0, -0.5 - origin_z) / (ground_camera_z + 0.5);
        VERTEX.y -= drop / max(length(MODEL_MATRIX[1].xyz), 0.001);
    }
}

void fragment() {
    vec3 col = base_color.rgb;
    float ao = 1.0;
    float rough = roughness_value;
    if (textured) {
        vec3 uvw = vec3(UV, 3.0);
        col *= texture(albedo_arr, uvw).rgb;
        vec3 orm = texture(orm_arr, uvw).rgb;
        ao = orm.r;
        rough = max(0.88, orm.g);
        vec2 nxy = texture(normal_arr, uvw).rg * 2.0 - 1.0;
        NORMAL_MAP = vec3(nxy, sqrt(max(0.0, 1.0 - dot(nxy, nxy)))) * 0.5 + 0.5;
    }
    if (vertex_colors) {
        col *= COLOR.rgb;
    }
    ALBEDO = mix(col, haze_color.rgb, haze);
    EMISSION = col * emission_strength + haze_color.rgb * haze * 0.18;
    if (cave_fill > 0.0) {
        float depth_fill = mix(0.30, 1.0, clamp(COLOR.r / 0.78, 0.0, 1.0));
        EMISSION += texture(albedo_arr, vec3(UV, 3.0)).rgb * vec3(0.62, 0.72, 0.90) * cave_fill * depth_fill;
    }
    AO = ao;
    ROUGHNESS = rough;
    SPECULAR = 0.18;
    METALLIC = 0.0;
}
