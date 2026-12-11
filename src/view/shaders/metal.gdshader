shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Wrought iron, lead and brass: one shader, three presets.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 base_color : source_color = vec3(0.06, 0.06, 0.065);
uniform float metallic = 0.9;
uniform float roughness = 0.5;
uniform float wear = 0.3;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = texture(noise_tex, wpos.xy * 1.7 + wpos.z * 0.9).r;
	ALBEDO = base_color * (0.8 + 0.4 * n);
	METALLIC = metallic;
	ROUGHNESS = clamp(roughness + (n - 0.5) * wear, 0.05, 1.0);
	SPECULAR = 0.5;
}
