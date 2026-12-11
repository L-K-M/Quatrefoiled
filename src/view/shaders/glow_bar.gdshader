shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Slivers of glass waiting in the tray. Colour comes from the instance,
// INSTANCE_CUSTOM.x brightens a sliver that is about to land.

uniform float energy = 2.2;

varying vec4 inst;
varying vec3 tint;

void vertex() {
	inst = INSTANCE_CUSTOM;
	tint = COLOR.rgb;
}

void fragment() {
	float ready = inst.x;
	float pulse = 0.5 + 0.5 * sin(TIME * 9.0);
	ALBEDO = tint * energy * (1.0 + 1.5 * ready) + vec3(0.30 + 0.35 * pulse) * ready;
}
