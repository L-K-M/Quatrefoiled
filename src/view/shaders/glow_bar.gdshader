shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Slivers of glass waiting in the tray. Colour comes from the instance,
// INSTANCE_CUSTOM.x brightens a sliver that is about to land.

uniform float energy = 1.6;

varying vec4 inst;
varying vec3 tint;

void vertex() {
	inst = INSTANCE_CUSTOM;
	tint = COLOR.rgb;
}

void fragment() {
	float ready = inst.x;
	ALBEDO = tint * energy * (1.0 + 1.2 * ready) + vec3(0.25) * ready;
}
