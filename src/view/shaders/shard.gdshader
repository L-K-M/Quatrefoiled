shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;

// Flying shards. Each instance's transform carries its flight: origin = start,
// x axis = end - start, y axis = control - start, z axis = (start time,
// duration, size). INSTANCE_CUSTOM = (spin, seed, shrink at the end, glow).

uniform float time = 0.0;

varying vec3 tint;
varying float glow;
varying vec2 uvs;

void vertex() {
	vec3 start = MODEL_MATRIX[3].xyz;
	vec3 to_end = MODEL_MATRIX[0].xyz;
	vec3 to_ctrl = MODEL_MATRIX[1].xyz;
	vec3 prm = MODEL_MATRIX[2].xyz;
	float t = (time - prm.x) / max(prm.y, 0.001);
	float u = clamp(t, 0.0, 1.0);
	float e = u * u * (3.0 - 2.0 * u);
	vec3 c = start + to_ctrl;
	vec3 p = mix(mix(start, c, e), mix(c, start + to_end, e), e);
	float alive = (t >= 0.0 && t <= 1.0) ? 1.0 : 0.0;
	float s = prm.z * alive * (1.0 - smoothstep(0.7, 1.0, u) * INSTANCE_CUSTOM.z);
	float a = (time - prm.x) * (5.0 + INSTANCE_CUSTOM.x * 9.0) + INSTANCE_CUSTOM.y * 6.2831853;
	vec3 axis = normalize(vec3(INSTANCE_CUSTOM.x - 0.5, INSTANCE_CUSTOM.y - 0.5, 0.35));
	vec3 v = VERTEX * s;
	v = v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
	VERTEX = (VIEW_MATRIX * vec4(p + v, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	tint = COLOR.rgb;
	glow = INSTANCE_CUSTOM.w;
	uvs = UV;
}

void fragment() {
	ALBEDO = tint * (1.4 + 2.6 * glow);
}
