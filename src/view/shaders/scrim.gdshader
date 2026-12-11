shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// A dark band behind the FOILED announcement, so the words stay readable
// over bright glass. It fades out towards its edges instead of ending hard.

uniform float strength = 0.0;

void fragment() {
	float v = smoothstep(0.0, 0.14, UV.y) * (1.0 - smoothstep(0.86, 1.0, UV.y));
	float h = smoothstep(0.0, 0.07, UV.x) * (1.0 - smoothstep(0.93, 1.0, UV.x));
	ALBEDO = vec3(0.012, 0.012, 0.016);
	ALPHA = strength * v * h;
}
