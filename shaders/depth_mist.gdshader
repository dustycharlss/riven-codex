// Visual Layer 6: soft valley mist between the far ridges and the midground silhouettes.
// Smooth analytic variation only: no texture, no bands, no hard edges. Static in Comfort.
shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform vec4 mist_color : source_color = vec4(0.78, 0.74, 0.84, 1.0);
uniform float opacity = 0.0;
uniform float drift = 0.0;
uniform float band_top = 118.0;
uniform float band_peak = 168.0;
uniform float band_bottom = 246.0;

varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float y = local_pos.y;
	float rise = smoothstep(band_top, band_peak, y);
	float fall = 1.0 - smoothstep(band_peak, band_bottom, y);
	float vertical = rise * fall;
	float x = local_pos.x + drift;
	float wave = 0.5 + 0.28 * sin(x * 0.0105) + 0.16 * sin(x * 0.023 + 1.7) + 0.06 * sin(x * 0.041 + y * 0.018);
	float density = vertical * mix(0.78, 1.0, clamp(wave, 0.0, 1.0));
	COLOR = vec4(mist_color.rgb, opacity * density);
}
