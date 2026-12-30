// Faceted ore: retains its readable mineral colour in darkness and catches local light on CanvasTexture normals.
shader_type canvas_item;

uniform vec3 ambient = vec3(0.5);
uniform bool lit = true;

void fragment() {
	vec4 c = COLOR;
	if (lit) {
		// Compensate for ambient tint so both ores remain easy to identify underground.
		c.rgb = c.rgb * 0.80 / max(ambient, vec3(0.12));
	}
	COLOR = c;
}

void light() {
	vec3 l = normalize(LIGHT_DIRECTION);
	float ndl = max(dot(NORMAL, l), 0.0);
	vec3 h = normalize(l + vec3(0.0, 0.0, 1.0));
	float spec = step(0.90, max(dot(NORMAL, h), 0.0));
	float facet = floor(ndl * 4.0 + 0.5) / 4.0;
	float mask = step(0.20, max(COLOR.r, max(COLOR.g, COLOR.b)));
	vec3 base = min(COLOR.rgb * max(ambient, vec3(0.12)) / 0.80, vec3(1.0));
	vec3 shine = mix(base, vec3(1.0, 0.95, 0.82), 0.65) * spec * 0.48;
	LIGHT = vec4(LIGHT_COLOR.rgb * LIGHT_ENERGY * (base * facet * 0.42 + shine) * mask, LIGHT_COLOR.a);
}
