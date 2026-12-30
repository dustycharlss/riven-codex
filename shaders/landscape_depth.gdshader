shader_type canvas_item;
render_mode unshaded;

uniform vec4 body_color : source_color = vec4(1.0);
uniform vec4 haze_color : source_color = vec4(1.0);
uniform float haze_top = 0.0;
uniform float haze_bottom = 0.0;
uniform float haze_start = 140.0;
uniform float haze_end = 250.0;
varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 shade = tex.rgb;
	vec3 c = body_color.rgb * shade;
	float h = mix(haze_top, haze_bottom, smoothstep(haze_start, haze_end, local_pos.y));
	c = mix(c, haze_color.rgb, h);
	COLOR = vec4(c, tex.a * COLOR.a);
}
