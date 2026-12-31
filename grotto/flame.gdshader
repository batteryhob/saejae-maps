shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
#include "res://art/shared/flame.gdshaderinc"
varying float own;
varying vec2 point;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	own = fract(at.x * 3.7 + at.z * 5.1) * 6.283;
	vec3 sight = normalize(CAMERA_POSITION_WORLD - at);
	vec3 right = normalize(vec3(sight.z, 0., -sight.x) + vec3(.00001, 0., 0.));
	vec3 up = mix(vec3(0., 1., 0.), normalize(cross(sight, right)), .35);
	point = VERTEX.xy;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at + right * point.x + up * point.y, 1.);
}

void fragment() {
	float gust = fire_gust(TIME, own);
	vec2 p = point;
	float tip = .103 + .007 * gust;
	float rise = clamp(p.y / tip, 0., 1.);
	p.x += .014 * gust * rise * rise;
	float width = .023 * fire_width(rise);
	float aa = max(.001, .58 * fwidth(p.x));
	float flame = (1. - smoothstep(.62 * width - aa, width + aa, abs(p.x))) * smoothstep(0., aa, width);
	float heart = flame * (1. - smoothstep(.14, .72, rise)) * (1. - smoothstep(.0, .018, abs(p.x)));
	float r = length(p - vec2(0., .042));
	float halo = pow(max(1. - r / .31, 0.), 3.) * (.42 + .032 * gust);
	ALBEDO = FLAME_GOLD * flame + FLAME_HEART * heart + FLAME_HALO * halo;
	ALPHA = 1.;
}
