shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Dressed stone in world space: coursed blocks with mortar joints, mottled
// and pitted by two octaves of noise.

uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 base_color : source_color = vec3(0.45, 0.43, 0.40);
uniform vec3 shade_color : source_color = vec3(0.25, 0.24, 0.225);
uniform float course_height = 0.46;
uniform float block_length = 0.92;
uniform float detail_scale = 0.45;
uniform float bump = 0.9;

varying vec3 wpos;
varying vec3 wnrm;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 an = abs(n);
	vec2 plane;
	vec3 tx;
	vec3 ty;
	if (an.z >= an.x && an.z >= an.y) {
		plane = wpos.xy;
		tx = vec3(1.0, 0.0, 0.0);
		ty = vec3(0.0, 1.0, 0.0);
	} else if (an.x >= an.y) {
		plane = wpos.zy;
		tx = vec3(0.0, 0.0, 1.0);
		ty = vec3(0.0, 1.0, 0.0);
	} else {
		plane = wpos.xz;
		tx = vec3(1.0, 0.0, 0.0);
		ty = vec3(0.0, 0.0, 1.0);
	}
	float row = floor(plane.y / course_height);
	float along = plane.x / block_length + 0.5 * mod(row, 2.0) + hash21(vec2(row, 3.1)) * 0.4;
	vec2 cell = vec2(floor(along), row);
	vec2 f = vec2(fract(along), fract(plane.y / course_height));
	float jx = min(f.x, 1.0 - f.x) * block_length;
	float jy = min(f.y, 1.0 - f.y) * course_height;
	float joint = min(jx, jy);
	float mortar = 1.0 - smoothstep(0.004, 0.014, joint);
	float tint = hash21(cell);

	float big = texture(noise_tex, plane * 0.07).r;
	float fine = texture(noise_tex, plane * detail_scale).r;

	vec3 col = mix(shade_color, base_color, clamp(0.2 + 0.55 * big + 0.35 * fine, 0.0, 1.0));
	col *= 0.86 + 0.28 * tint;
	col = mix(col, col * 0.42, mortar);
	ALBEDO = col;
	ROUGHNESS = mix(0.82 + 0.14 * fine, 0.97, mortar);
	SPECULAR = 0.4;

	vec3 nm = texture(normal_tex, plane * detail_scale).rgb * 2.0 - 1.0;
	nm.xy *= bump;
	vec3 wn = normalize(n + tx * nm.x + ty * nm.y);
	// block edges roll off towards the joints
	float ex = 1.0 - smoothstep(0.0, 0.03, jx);
	float ey = 1.0 - smoothstep(0.0, 0.03, jy);
	wn = normalize(wn + tx * (f.x < 0.5 ? -ex : ex) * 0.5 + ty * (f.y < 0.5 ? -ey : ey) * 0.5);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
