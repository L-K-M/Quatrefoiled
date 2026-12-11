shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Polished flagstones in world space: two tones in a running bond, thin
// grout, and a faint waviness so that reflections wobble like worn stone.

uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 stone_a : source_color = vec3(0.34, 0.32, 0.29);
uniform vec3 stone_b : source_color = vec3(0.20, 0.20, 0.20);
uniform float tile = 0.9;
uniform float polish = 0.2;

varying vec3 wpos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz / tile;
	float row = floor(p.y);
	p.x += 0.5 * mod(row, 2.0);
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float ex = min(f.x, 1.0 - f.x) * tile;
	float ey = min(f.y, 1.0 - f.y) * tile;
	float edge = min(ex, ey);
	float grout = 1.0 - smoothstep(0.003, 0.011, edge);
	float checker = mod(cell.x + cell.y, 2.0);
	float rnd = hash21(cell);
	float n1 = texture(noise_tex, wpos.xz * 0.09).r;
	float n2 = texture(noise_tex, wpos.xz * 0.8 + rnd * 3.0).r;
	vec3 col = mix(stone_a, stone_b, checker) * (0.88 + 0.24 * rnd);
	col *= 0.75 + 0.5 * n1;
	col = mix(col, col * 1.35, smoothstep(0.55, 0.75, n2) * 0.35);
	col = mix(col, vec3(0.025), grout);
	ALBEDO = col;
	ROUGHNESS = mix(polish + 0.16 * n1 + 0.08 * n2, 0.9, grout);
	SPECULAR = 0.5;
	vec3 nm = texture(normal_tex, wpos.xz * 0.22).rgb * 2.0 - 1.0;
	vec3 wn = vec3(nm.x * 0.05, 1.0, nm.y * 0.05);
	wn.x += (f.x < 0.5 ? 1.0 : -1.0) * (1.0 - smoothstep(0.0, 0.02, ex)) * 0.5;
	wn.z += (f.y < 0.5 ? 1.0 : -1.0) * (1.0 - smoothstep(0.0, 0.02, ey)) * 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn), 0.0)).xyz);
}
