shader_type canvas_item;

// Lens finish over the finished frame: vignette and a little film grain.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float vignette = 0.32;
uniform float grain = 0.03;

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	vec2 p = (SCREEN_UV - 0.5) * vec2(1.0, 0.85);
	float v = smoothstep(0.78, 0.28, length(p));
	c *= mix(1.0 - vignette, 1.0, v);
	float n = fract(sin(dot(FRAGCOORD.xy + fract(TIME) * 91.7, vec2(12.9898, 78.233))) * 43758.5453);
	c += (n - 0.5) * grain;
	COLOR = vec4(c, 1.0);
}
