shader_type spatial;
render_mode unshaded, cull_disabled;

// UV.y는 낙하 시간의 비율, UV2는 반폭과 전체 낙하 시간이다.
void fragment() {
	float t = UV.y * UV2.y - TIME;
	float u = UV.x * UV2.x;
	float streak = sin(7.5 * u + 0.6 * sin(5.3 * t + u)) + sin(15.7 * u - 2.9 * t);
	float foam = smoothstep(0.78, 1.0, UV.y) + 0.15 * sin(14.0 * t + 5.0 * u);
	float white = 0.51 - 0.30 * abs(UV.x) + 0.09 * streak + 0.48 * foam;
	ALBEDO = mix(vec3(0.45, 0.73, 0.79), vec3(0.94, 0.99, 1.0), clamp(white, 0.0, 1.0));
}
