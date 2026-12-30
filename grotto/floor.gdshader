shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled, depth_draw_never;

uniform float lip;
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
	float chips = ss_wash(stone + vec2(3.2, 1.7), dFdx(stone), dFdy(stone), d, .24);
	float x = abs(stone.x);
	float front = -stone.y;
	float mouth = 1. - smoothstep(2.42, 3.78, front);
	float depth = smoothstep(-2.51, 1.38, stone.y + .15 * stain);
	float wall = smoothstep(.87, 1.59, x + .09 * dry) * mouth;
	float tone = .745 + .09 * dry + .085 * stain - .23 * wall - .59 * depth;
	vec3 surface = ss_rock(mix(tone, ss_tone(tone), .38));
	surface = mix(surface, vec3(.34, .27, .23), .17 * (1. - depth));

	// The tread widens under the arch, then frays across the actual grass or snow.
	float bend = .18 * sin(front * 1.53) * (1. - mouth);
	float side = abs(stone.x + bend) - (1.35 + .57 * mouth);
	float tip = front - lip + .12 * x * x;
	float rim = length(max(vec2(side, tip), vec2(0.))) + min(max(side, tip), 0.);
	float scatter = .38 * stain + .22 * dry + .18 * chips;
	float worn = rim + scatter;
	float core = 1. - smoothstep(-.30, .65, worn);
	float gravel = (1. - smoothstep(.33, 1.14, rim)) * smoothstep(.08, .38, -chips - .36 * dry);
	float clear = (1. - smoothstep(1.02, 1.55, x)) * (1. - smoothstep(lip - .27, lip + .15, front));
	float cover = max(clear, max(core, .82 * gravel));
	// Broken wet-ink shade under the two stone shoulders.
	float base = length(vec2(max(x - 2.85, 0.), max(front - 2.37, 0.)));
	float contact = smoothstep(1.1, 1.98, x) * (1. - smoothstep(.05, 1.28, base + .45 * scatter));
	vec3 grit = mix(vec3(.37, .31, .26), vec3(.85, .79, .65), smoothstep(-.24, .38, dry + .69 * chips));
	surface = mix(surface, grit, .56 * smoothstep(-.54, .12, worn) * (1. - depth));
	surface = mix(surface, vec3(.105, .17, .20), .68 * contact);
	ALPHA = max(cover, .62 * contact) * (1. - smoothstep(1.60, 2.0, stone.y));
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
