shader_type spatial;
render_mode unshaded, shadows_disabled;

// The dark backing of a window under construction, with the glazier's faint
// guide grid. Local x runs across the window, y up from the sill.

uniform float cell_size = 0.2;
uniform float well_height = 4.0;

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	vec2 g = lpos.xy / cell_size;
	vec2 f = abs(fract(g) - 0.5);
	float line = smoothstep(0.465, 0.5, max(f.x, f.y));
	float inside = step(lpos.y, well_height);
	vec3 col = vec3(0.010, 0.012, 0.018) + vec3(0.030, 0.033, 0.042) * line * inside;
	ALBEDO = col;
}
