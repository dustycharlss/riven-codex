// Emissive tile layer without a grade (low LUT-less fallback): unshaded, alpha = the _e mask (CanvasTexture specular).
shader_type canvas_item;
render_mode unshaded;
void fragment() {
	COLOR.a *= SPECULAR_SHININESS.r;
}
