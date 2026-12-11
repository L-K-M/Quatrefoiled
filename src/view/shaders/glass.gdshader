shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// One quad per pane. INSTANCE_CUSTOM carries (glass code, piece id, flags,
// cell index + flash). Flags: 1 left, 2 right, 4 below, 8 above are set when
// the neighbouring pane belongs to the same piece (a thin seam instead of a
// lead came); 16 makes the pane round; 32 frees it from the window border.

uniform vec3 glass_colors[7];
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float cell_size = 0.2;
uniform float backlight = 1.8;
uniform float active_boost = 0.0;
uniform float clip_above = 1000.0;
uniform float pattern_strength = 0.4;
uniform float flash_gain = 1.0;
uniform float danger_gain = 0.0;
uniform float jitter = 0.08;
uniform float came_width = 0.05;
uniform float seam_width = 0.013;
uniform vec4 tint_override = vec4(0.0);
uniform bool round_shape = false;
uniform bool foil_shape = false;
uniform bool use_jitter = true;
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
	vec2 cell = vec2(mod(idx, 10.0), floor(idx / 10.0));
	vec2 corner = cell + UV;
	vec2 j = (hash22(corner + 3.7) - 0.5) * 2.0 * jitter;
	if (!use_jitter) {
		j = vec2(0.0);
	}
	if (INSTANCE_CUSTOM.z < 32.0) {
		// the outer border of the window stays straight
		vec2 on_border = max(step(corner, vec2(0.5)), step(vec2(9.5, 19.5), corner));
		j *= 1.0 - on_border;
	}
	if (!foil_shape && !round_shape) {
		VERTEX.xy = (UV + j) * cell_size;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (wpos.y > clip_above || wpos.y < clip_below) {
		discard;
	}
	int code = int(inst.x + 0.5);
	if (tint_override.a > 0.5) {
		code = 7;
	}
	float pid = inst.y;
	float flags = inst.z;
	float flash = fract(inst.w);
	float idx = floor(inst.w);
	vec2 cell = vec2(mod(idx, 10.0), floor(idx / 10.0));
	vec2 uv = UV;

	// lead came around the pane, thin seam towards panes of the same piece
	float wl = came_width;
	float wr = came_width;
	float wb = came_width;
	float wt = came_width;
	if (mod(flags, 2.0) >= 1.0) { wl = seam_width; }
	if (mod(floor(flags / 2.0), 2.0) >= 1.0) { wr = seam_width; }
	if (mod(floor(flags / 4.0), 2.0) >= 1.0) { wb = seam_width; }
	if (mod(floor(flags / 8.0), 2.0) >= 1.0) { wt = seam_width; }
	float sd;
	vec2 pdir;
	if (foil_shape) {
		// a quatrefoil: four semicircles on the sides of a square; the nearest foil decides the edge
		vec2 p = uv - 0.5;
		vec2 a = abs(p);
		vec2 d = a.x > a.y ? vec2(sign(p.x) * 0.25, 0.0) : vec2(0.0, sign(p.y) * 0.25);
		d = p - d;
		float r = length(d);
		sd = r - 0.25 + came_width;
		pdir = d / max(r, 0.0001);
	} else if (round_shape) {
		vec2 p = uv - 0.5;
		float r = length(p);
		sd = r - 0.5 + came_width;
		pdir = p / max(r, 0.0001);
	} else {
		vec2 c = vec2(0.5 + (wl - wr) * 0.5, 0.5 + (wb - wt) * 0.5);
		vec2 e = vec2(0.5 - (wl + wr) * 0.5, 0.5 - (wb + wt) * 0.5);
		vec2 p = uv - c;
		float r = 0.03;
		vec2 q = abs(p) - e + r;
		sd = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
		pdir = normalize(p + vec2(0.00001));
	}
	float aa = max(fwidth(sd), 0.0005) * 1.1;
	float came = smoothstep(-aa, aa, sd);
	float bevel = smoothstep(-0.08, 0.0, sd);

	// hand-rolled glass: streaks along a per-pane direction, clouds, and a
	// mark that belongs to the colour so that it can be told apart without hue
	float seed = hash21(cell * 7.31 + pid * 0.137 + 1.7);
	float ang = seed * 6.2831853;
	vec2 dir = vec2(cos(ang), sin(ang));
	vec2 q = vec2(dot(uv, dir), dot(uv, vec2(-dir.y, dir.x)));
	float streak = texture(noise_tex, vec2(q.x * 0.3 + seed * 7.0, q.y * 2.2 + seed * 3.0)).r;
	float cloud = texture(noise_tex, uv * 0.7 + vec2(seed * 5.0, seed * 9.0)).r;
	float body = mix(cloud, streak, 0.55);
	float mark = 0.5;
	if (code == 1) {
		mark = smoothstep(0.3, 0.5, abs(fract((uv.x + uv.y) * 3.0) - 0.5));
	} else if (code == 2) {
		vec2 g = fract(uv * 3.0) - 0.5;
		float h = hash21(floor(uv * 3.0) + cell * 1.3);
		mark = 1.0 - (1.0 - smoothstep(0.09, 0.16, length(g + (h - 0.5) * 0.4))) * step(0.4, h);
	} else if (code == 3) {
		mark = 0.5 + 0.5 * sin(length(uv - 0.5) * 36.0);
	} else if (code == 4) {
		vec2 g = fract(uv * 2.5) - 0.5;
		mark = 1.0 - smoothstep(0.18, 0.36, length(g));
	} else if (code == 5) {
		float d1 = abs(fract((uv.x + uv.y) * 2.0) - 0.5);
		float d2 = abs(fract((uv.x - uv.y) * 2.0) - 0.5);
		mark = 1.0 - smoothstep(0.36, 0.48, max(d1, d2)) * 0.7;
	}
	float tex = mix(1.0, 0.5 + body, 0.75) * mix(1.0, mix(0.7, 1.2, mark), pattern_strength);

	vec3 tint = tint_override.a > 0.5 ? tint_override.rgb : glass_colors[code];
	vec3 n_glass = normalize(vec3(pdir * bevel * 0.8, 1.0));
	vec3 n_view = normalize((VIEW_MATRIX * vec4(n_glass, 0.0)).xyz);
	vec3 view_world = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	float sky = mix(0.72, 1.12, smoothstep(-0.05, 0.3, view_world.y));
	float facing = clamp(dot(normalize(VIEW), n_view), 0.0, 1.0);
	float depth_glow = mix(0.66, 1.18, smoothstep(0.0, -0.28, sd));
	vec3 lit;
	vec3 albedo;
	float rough;
	if (code == 6) {
		vec2 g = uv * 1.6 + vec2(seed * 13.0, seed * 4.0);
		float a = texture(noise_tex, g).r;
		float b = texture(noise_tex, g * 1.7 + 5.3).r;
		float crack = 1.0 - smoothstep(0.0, 0.032, abs(a - b));
		albedo = tint * (0.18 + 0.25 * a);
		rough = 0.14 + 0.18 * b;
		lit = tint * backlight * (0.04 + 0.07 * a) + vec3(0.48, 0.58, 0.74) * crack * 0.14 * backlight;
	} else {
		float gain = code == 5 ? 0.56 : 0.92;
		albedo = tint * 0.1;
		rough = 0.08 + 0.1 * body;
		lit = tint * tex * depth_glow * (0.86 + 0.28 * seed) * backlight * sky * gain * (0.5 + 0.5 * facing);
		float glint = smoothstep(0.80, 0.9, texture(noise_tex, uv * 2.6 + vec2(seed * 11.0, seed * 2.0)).r);
		lit += mix(tint, vec3(1.0), 0.18) * glint * backlight * 0.38;
	}
	lit *= 1.0 + active_boost;
	// a window close to shattering glows hot at its edges
	lit += vec3(1.0, 0.10, 0.06) * danger_gain * (1.0 - came);
	lit += vec3(1.0, 0.96, 0.9) * flash * 9.0 * flash_gain + vec3(1.0) * bevel * bevel * 0.3 * active_boost;

	vec3 n_came = normalize((VIEW_MATRIX * vec4(normalize(vec3(pdir * 1.3, 0.6)), 0.0)).xyz);
	ALBEDO = mix(albedo, vec3(0.05, 0.052, 0.058), came);
	METALLIC = mix(0.0, 0.88, came);
	ROUGHNESS = mix(rough, 0.4, came);
	SPECULAR = mix(0.6, 0.5, came);
	EMISSION = lit * (1.0 - came);
	NORMAL = normalize(mix(n_view, n_came, came));
}
