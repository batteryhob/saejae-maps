shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

// Only the altar and the wish stone on its shelf receive this pass.
uniform vec3 wicks[3];
uniform int count;

void fragment() {
	float warm = 0.;
	for (int i = 0; i < count; i++) {
		vec3 ray = (VIEW_MATRIX * vec4(wicks[i], 1.)).xyz - VERTEX;
		float dist = length(ray);
		float facing = dot(NORMAL, ray / max(.001, dist));
		float falloff = 1. - smoothstep(.08, .55, dist);
		warm = max(warm, falloff * (.15 + .85 * smoothstep(-.30, .87, facing)));
	}
	float pulse = 1. + .05 * sin(TIME * 2.1 + wicks[0].x);
	ALBEDO = vec3(.56, .26, .075) * warm * pulse;
	ALPHA = 1. - smoothstep(16., 32., length(VERTEX));
}
