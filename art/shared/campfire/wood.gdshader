shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform float heat = 1.;
#include "res://art/shared/season/sansu.gdshaderinc"
varying vec3 local_p;
varying vec3 world_p;
varying vec3 world_n;
varying vec3 direct;

void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float mark(float t, float w) {
	float aa = max(.001, fwidth(t));
	return (1. - smoothstep(w - aa, w + aa, abs(t))) * (1. - smoothstep(.10,.40,aa));
}

void fragment() {
	vec3 n = normalize(world_n);
	float d = length(VERTEX);
	float seed = UV2.x;
	vec2 grain = vec2(UV.x * .95 + seed * .34, UV.y * 1.5);
	float stain = texture(paper, grain * vec2(.93, 1.74)).r - .57;
	float dry = texture(paper, grain * vec2(1.7, 6.) + vec2(.12, .43)).r - .57;
	float side = UV.y + .012 * stain + .009 * sin(7. * UV.x + seed + UV.y * 14.);
	float cut = smoothstep(.40,.47,side) * (1. - smoothstep(.71,.74,side));
	float cracks = mark(fract(side * 13. + .6*dry) - .5, .052);
	float grain_load = clamp(.42 + .48*stain + .68*dry + .31*cut - .32 * cracks, 0., 1.);
	vec3 wood = mix(vec3(.135,.059,.069), vec3(.70,.342,.146), grain_load);
	if (UV2.y > .5) {
		// 광택 없는 갈라진 단면. 심을 살짝 비껴 놓고 바깥 껍질은 남긴다.
		vec2 knot = UV + .18 * vec2(sin(14. * seed),cos(8. * seed));
		float r = length(knot) + .043 * sin(7.*knot.x + 3.*knot.y) + .04 * stain;
		float ring = mark(fract(r * 3.9 + .55) - .5, .067);
		vec2 axis = vec2(cos(seed * 2.5), sin(seed * 2.5));
		float split = mark(dot(knot,axis) + .045*sin(12.*r), .013 + .019*r);
		split *= smoothstep(.35, .57, dot(knot,vec2(axis.y,-axis.x)));
		float tone = .65 + .22 * stain + .24 * dry - .21 * ring - .62 * split;
		wood = mix(vec3(.23,.092,.057),vec3(.99,.702,.378),tone);
		wood *= 1. - .47 * smoothstep(.75,.91,length(UV) + .055*stain);
	}
	float radius = length(local_p.xz);
	float coal = 1. - smoothstep(.12, .37, radius + .075*stain + .052*dry);
	wood = mix(wood,vec3(.105,.068,.084) + .08 * dry, coal * .91);
	float key = dot(n, SS_SUN);
	float edge = ss_contour(n, normalize(CAMERA_POSITION_WORLD-world_p), 1.1, ss_press(stain,key));
	vec3 colour = ss_hold(wood * (.85 + .15 * key), .75 * edge * ss_carry(d));
	vec4 air = ss_veil(world_p,d);
	vec3 lit = mix(colour,air.rgb,air.a);
	vec3 shade = mix(mix(ss_shade(colour,0.),colour,.24),air.rgb,air.a);
	ALBEDO = vec3(1.);
	EMISSION = shade;
	direct = ss_direct(lit,shade);
	// 불길을 향한 숯빛과 타고 있는 나뭇결. 불을 차면 주홍빛도 꺼진다.
	float face = dot(n,normalize(mat3(MODEL_MATRIX) * (vec3(0.,.39,0.)-local_p)));
	float bounce = smoothstep(-.40,.75,face) * (1.-smoothstep(.10,.53,radius));
	float burn = coal * (.06 + .5 * cracks + .33 * smoothstep(.05,.24,dry+stain));
	float pulse = 1. + .061*sin(6.1*TIME) * sin(2.3*TIME + world_p.x*.4);
	EMISSION += heat * pulse * (vec3(1.,.207,.042) * burn + vec3(.86,.335,.072) * bounce)
			* (1.-smoothstep(27.,63.,d));
}

void light() {
	DIFFUSE_LIGHT += direct * .195 * smoothstep(.31,.77,ATTENUATION);
}
