// Shared by the map paper and the strokes on it. Positions are metres, x east and y south.

#include "res://ui/ink.gdshaderinc"

uniform sampler2D fog_was : filter_linear, repeat_disable;
uniform sampler2D fog_now : filter_linear, repeat_disable;
uniform float fog_mix = 1.0;
uniform vec4 fog_rect = vec4(0.0, 0.0, 1.0, 1.0); // corner, size
uniform vec3 lens = vec3(0.0); // centre and radius of the round minimap, radius 0 for a sheet

float fog_at(vec2 at) {
	vec2 uv = (at - fog_rect.xy) / fog_rect.zw;
	vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	return mix(texture(fog_was, uv).r, texture(fog_now, uv).r, fog_mix) * inside.x * inside.y;
}

// 0 on blank paper, 1 where the ground is painted. The edge wanders like a wet brush.
float seen_at(vec2 at) {
	vec2 bleed = at + (vec2(noise(at * 0.085), noise(at * 0.085 + 31.0)) - 0.5) * 15.0;
	float fog = 0.25 * (fog_at(bleed + vec2(5.0, 2.0)) + fog_at(bleed + vec2(-2.0, 5.0))
			+ fog_at(bleed + vec2(-5.0, -2.0)) + fog_at(bleed + vec2(2.0, -5.0)));
	return smoothstep(0.2, 0.85, fog + (noise(at * 0.4) - 0.5) * 0.25);
}
