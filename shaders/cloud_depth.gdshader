shader_type canvas_item;

uniform vec4 light_color : source_color = vec4(1.0);
uniform vec4 mid_color : source_color = vec4(0.7);
uniform vec4 shadow_color : source_color = vec4(0.4);
uniform float opacity = 1.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 c = mid_color.rgb;
	if (tex.r < 0.25) {
		c = shadow_color.rgb;
	} else if (tex.r > 0.75) {
		c = light_color.rgb;
	}
	COLOR = vec4(c, tex.a * opacity);
}
