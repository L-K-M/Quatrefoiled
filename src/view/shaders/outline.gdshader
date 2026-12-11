shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// A coloured frame drawn just inside the edges of the quad, used to outline
// a window that is about to receive a rival's cullet. Fades via `strength`.

uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float strength = 0.0;
uniform float border = 0.055;

void fragment() {
	float b = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float edge = 1.0 - smoothstep(border * 0.4, border, b);
	ALBEDO = tint.rgb;
	ALPHA = strength * edge * tint.a;
}
