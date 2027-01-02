shader_type spatial;
render_mode unshaded, cull_disabled;

// 답사용 수심 표시. UV.y는 상류부터의 거리, UV2는 수심과 유속이다.
void fragment() {
	float depth = max(UV2.x, 0.0);
	float speed = clamp(UV2.y, 0.0, 3.0);
	vec3 bed = mix(vec3(0.39, 0.68, 0.70), vec3(0.20, 0.50, 0.56), smoothstep(0.0, 1.7, depth));
	bed = mix(bed, vec3(0.07, 0.30, 0.39), smoothstep(1.5, 4.0, depth));
	float wave = UV.y - TIME * speed + 0.42 * sin(13.0 * UV.x + UV.y * 0.57);
	float glint = smoothstep(0.78, 1.0, sin(wave * 3.2)) * smoothstep(0.0, 0.8, sin(UV.x * 31.0 - wave * 0.66));
	ALBEDO = mix(bed, vec3(0.86, 0.96, 1.0), glint * (0.04 + 0.12 * speed));
}
