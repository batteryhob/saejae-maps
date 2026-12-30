shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

uniform vec2 bed_size;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
#include "res://art/shared/season/sansu.gdshaderinc"
varying vec3 world_p;
varying vec2 stone;
varying vec3 direct;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	stone = VERTEX.xz;
}

void fragment() {
	float d = length(VERTEX);
	vec2 brush = stone * vec2(.64, 1.15);
	float dry = ss_stroke(brush, dFdx(brush), dFdy(brush), d, .57);
	float stain = ss_wash(stone, dFdx(stone), dFdy(stone), d, .77);
	// The dark wash follows the rock's recess even on sunny slopes.
	float wall = smoothstep(.87, 1.59, abs(stone.x) + .09 * dry) * smoothstep(-2.96, -1.7, stone.y);
	float depth = smoothstep(-2.51, 1.38, stone.y + .15 * stain);
	float ink = .23 * wall + .59 * depth;
	float tone = .77 + .075 * dry + .06 * stain - ink;
	vec3 surface = ss_rock(mix(tone, ss_tone(tone), .38));
	surface = mix(surface, vec3(.34, .27, .23), .22 * (1. - depth));
	vec2 margin = min(UV, 1. - UV) * bed_size;
	float edge = min(margin.x, margin.y);
	float outside = 1. - smoothstep(-3.64, -2.05, stone.y);
	surface *= 1. + outside * (.21 * stain + .11 * dry - .07);
	surface = ss_hold(surface, .46 * (1. - smoothstep(.0, .057, edge + .025 * dry)));
	vec4 mist = ss_veil(world_p, d);
	vec3 day = mix(surface, mist.rgb, mist.a);
	vec3 shade = mix(ss_shade(surface, 0.), mist.rgb, mist.a);
	ALBEDO = vec3(1.);
	EMISSION = shade;
	direct = ss_direct(day, shade);
}

void light() {
	DIFFUSE_LIGHT += direct * .195 * smoothstep(.31, .77, ATTENUATION);
}
