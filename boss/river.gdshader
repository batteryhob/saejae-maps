shader_type spatial;
render_mode unshaded, cull_disabled;

// 답사용 수심 표시. UV.y는 상류부터의 거리, UV2는 수심과 유속이다.
void fragment() {
	float depth = max(UV2.x, 0.0);
	float speed = clamp(UV2.y, 0.0, 3.0);
	vec3 bed = mix(vec3(0.47, 0.71, 0.72), vec3(0.11, 0.36, 0.42), smoothstep(0.0, 1.0, depth));
	bed = mix(bed, vec3(0.048, 0.18, 0.24), smoothstep(0.9, 3.7, depth));
	float wave = UV.y - TIME * 1.45 + 0.42 * sin(13.0 * UV.x + UV.y * 0.57);
	float glint = smoothstep(0.78, 1.0, sin(wave * 3.2)) * smoothstep(0.0, 0.8, sin(UV.x * 31.0 - wave * 0.66));
	ALBEDO = mix(bed, vec3(0.86, 0.96, 1.0), glint * (0.04 + 0.12 * speed));
}
