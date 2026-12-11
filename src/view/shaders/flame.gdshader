shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

// A candle flame on a camera-facing quad.

uniform float phase = 0.0;
uniform float energy = 5.0;

void vertex() {
	// face the camera, keep the quad's own size, centre it on the node
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sx, INV_VIEW_MATRIX[1] * sy, INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX.x = (VERTEX.x - 0.5) * (1.0 + 0.07 * sin(TIME * 9.0 + phase * 6.0));
	VERTEX.y *= 1.0 + 0.10 * sin(TIME * 13.0 + phase * 4.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float width = (1.0 - UV.y) * 0.62 + 0.04;
	float d = abs(p.x) / width;
	float body = smoothstep(1.0, 0.15, d) * smoothstep(1.0, 0.7, UV.y) * smoothstep(0.0, 0.14, UV.y);
	vec3 col = mix(vec3(1.0, 0.36, 0.06), vec3(1.0, 0.86, 0.55), body);
	col += vec3(0.15, 0.3, 1.0) * smoothstep(0.3, 0.0, UV.y) * 0.7;
	ALBEDO = col * body * energy;
	ALPHA = body;
}
