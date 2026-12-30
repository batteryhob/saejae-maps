shader_type spatial;
render_mode unshaded, shadows_disabled;

// A warm core inside the six stone openings. Keep the edges in the eaves' shade.
varying float height;

void vertex() {
	height = VERTEX.y;
}

void fragment() {
	float edge = smoothstep(0.0, 0.14, abs(height + 0.015));
	float centre = smoothstep(0.05, 0.96, abs(dot(NORMAL, VIEW)));
	ALBEDO = mix(vec3(0.73, 0.29, 0.09), vec3(1.0, 0.86, 0.51),
			(1.0 - 0.77 * edge) * (0.32 + 0.68 * centre));
}
