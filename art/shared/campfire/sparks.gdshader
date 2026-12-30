shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled, fog_disabled;
#include "res://art/shared/flame.gdshaderinc"
varying float glow;
uniform bool kicked = false;

void vertex() {
	vec3 pos = VERTEX;
	float seed = UV2.x;
	float t = fract(TIME * (.46 + .25 * UV2.y) + seed);
	float angle = seed * 31.7;
	glow = kicked ? .95 : smoothstep(0.,.18,t) * (1.-smoothstep(.59,1.,t));
	if (!kicked) {
		pos += vec3(.21*cos(angle), .34 + t*(.83 + .45*UV2.y), .21*sin(angle));
		pos.x += .093 * sin(4.5*t+angle) + .26*t*t;
		pos.z += .14*t*sin(angle+4.*t);
	}
	vec4 spot = MODELVIEW_MATRIX * vec4(pos,1.);
	vec2 tip = UV * 2. - 1.;
	tip.x += tip.y * .37 * sin(angle + 6.*t);
	spot.xy += tip * (kicked ? vec2(.125,.14) : vec2(.023,.042)) * (.6+.65*UV2.y);
	POSITION = PROJECTION_MATRIX * spot;
}
void fragment() {
	vec2 q = UV*2. - 1.;
	float d = abs(q.x) + abs(q.y);
	float halo = pow(max(1.-length(q),0.),3.);
	ALBEDO = FLAME_HALO * (halo + 1.-smoothstep(.17,.48,d)) + FLAME_HEART * (1.-smoothstep(.03,.27,d));
	ALPHA = glow;
}
