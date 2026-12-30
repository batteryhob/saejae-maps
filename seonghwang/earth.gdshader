shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled, depth_draw_never;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
#include "res://art/shared/season/sansu.gdshaderinc"
varying vec3 world_p;
varying vec2 soil;
varying vec3 direct;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	soil = VERTEX.xz;
}

void fragment() {
	float d = length(VERTEX);
	vec2 brush = soil * vec2(.63, 1.14);
	float dry = ss_stroke(brush, dFdx(brush), dFdy(brush), d, .41);
	float stain = ss_wash(soil, dFdx(soil), dFdy(soil), d, .34);
	float grit = ss_wash(soil, dFdx(soil), dFdy(soil), d, .093);
	float edge = length(soil / vec2(.72,.60)) - 1.;
	float worn = edge + .22 * stain + .12 * dry + .14 * grit;
	float contact = 1. - smoothstep(-.09, .19, edge + .06 * stain);
	vec3 clay = mix(vec3(.35,.235,.159), vec3(.87,.75,.49), smoothstep(-.51,.60,dry+.52*grit));
	vec3 colour = mix(clay, vec3(.105,.157,.18), .82 * contact);
	ALPHA = max(.81 * (1.-smoothstep(.05,.54,worn)), .89*contact) * (1.-smoothstep(.42,.75,edge));
	vec4 mist = ss_veil(world_p,d);
	vec3 day = mix(colour,mist.rgb,mist.a);
	vec3 shade = mix(ss_shade(colour,0.),mist.rgb,mist.a);
	ALBEDO = vec3(1.);
	EMISSION = shade;
	direct = ss_direct(day,shade);
}

void light() {
	DIFFUSE_LIGHT += direct * .195 * smoothstep(.31,.77,ATTENUATION);
}
