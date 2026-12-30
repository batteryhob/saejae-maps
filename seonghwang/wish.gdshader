shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
#include "res://art/shared/season/sansu.gdshaderinc"
varying vec3 world_p;
varying vec3 local_p;
varying vec3 world_n;
varying vec3 sunlight;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	local_p = VERTEX;
}

void fragment() {
	vec3 n = normalize(world_n);
	float d = length(VERTEX);
	vec2 at = local_p.xy + vec2(.37, .82) * local_p.z;
	float wash = ss_wash(at, dFdx(at), dFdy(at), d, .41);
	float key = dot(n, SS_SUN);
	float lightness = .64 + .23 * key + .10 * wash;
	lightness -= .23 * (1. - smoothstep(-.075, .16, local_p.y));
	vec3 colour = mix(ss_rock(ss_tone(lightness)), vec3(.52, .77, .77), .19);
	// 손에 들고 움직일 때도 옅은 석영 맥이 돌 표면에 남는다.
	float vein = local_p.y + .22 * local_p.x + .08 * local_p.z + .034 * wash;
	float aa = max(fwidth(vein), .002);
	float mark = 1. - smoothstep(.009, .018 + aa, abs(vein - .165));
	colour = mix(colour, vec3(1., .94, .73), .83 * mark * (1. - smoothstep(.02, .10, aa)));
	float foot = smoothstep(-.07, .19, local_p.y);
	colour *= mix(vec3(.64, .72, .83), vec3(1.), foot);
	float edge = ss_contour(n, normalize(CAMERA_POSITION_WORLD - world_p), 1.2, ss_press(wash, key));
	colour = ss_hold(colour, .8 * edge * ss_carry(d));
	vec4 air = ss_veil(world_p, d);
	vec3 lit = mix(colour, air.rgb, air.a);
	vec3 shade = mix(mix(ss_shade(colour, 0.), colour, .42), air.rgb, air.a);
	ALBEDO = vec3(1.);
	EMISSION = shade;
	sunlight = ss_direct(lit, shade);
}

void light() {
	DIFFUSE_LIGHT += sunlight * .195 * smoothstep(.31, .77, ATTENUATION);
}
