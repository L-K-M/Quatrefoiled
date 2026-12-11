shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Outline of where the piece in play will land.

uniform vec3 glass_colors[7];
uniform float cell_size = 0.2;
uniform float jitter = 0.08;
uniform float strength = 1.0;
uniform float clip_above = 1000.0;
uniform float clip_below = -1000.0;

varying vec4 inst;
varying vec3 wpos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	float n = hash21(p);
	return vec2(n, hash21(p + n + 17.3));
}

void vertex() {
	inst = INSTANCE_CUSTOM;
	float idx = floor(INSTANCE_CUSTOM.w);
	vec2 corner = vec2(mod(idx, 10.0), floor(idx / 10.0)) + UV;
	vec2 j = (hash22(corner + 3.7) - 0.5) * 2.0 * jitter;
	vec2 on_border = max(step(corner, vec2(0.5)), step(vec2(9.5, 19.5), corner));
	j *= 1.0 - on_border;
	VERTEX.xy = (UV + j) * cell_size;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (wpos.y > clip_above || wpos.y < clip_below) {
		discard;
	}
	int code = int(inst.x + 0.5);
	float flags = inst.z;
	vec2 uv = UV;
	float d = 1.0;
	if (mod(flags, 2.0) < 1.0) { d = min(d, uv.x); }
	if (mod(floor(flags / 2.0), 2.0) < 1.0) { d = min(d, 1.0 - uv.x); }
	if (mod(floor(flags / 4.0), 2.0) < 1.0) { d = min(d, uv.y); }
	if (mod(floor(flags / 8.0), 2.0) < 1.0) { d = min(d, 1.0 - uv.y); }
	float border = 1.0 - smoothstep(0.055, 0.095, d);
	ALBEDO = mix(glass_colors[code], vec3(1.0), 0.32) * 1.35 * strength;
	ALPHA = max(border * 0.72, 0.08) * strength;
}
