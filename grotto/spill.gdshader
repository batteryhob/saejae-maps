shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,shadows_disabled,fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform int site;
uniform float strength;
varying vec2 floor_p;
varying float phase;

void vertex() {
	floor_p = VERTEX.xz;
	phase = fract(dot(MODEL_MATRIX[3].xz, vec2(.127, .219))) * 6.283;
}

void fragment() {
	vec2 p = floor_p;
	float wash = texture(paper, p * vec2(.17, .081)).r - .57;
	float edge = .27 * wash;
	float pool;
	vec3 honey = vec3(.36, .144, .033);
	if (site == 1) {
		// A strip of light clears the wooden threshold and fans out between the front legs.
		float front = smoothstep(.34, .87, p.y) * (1. - smoothstep(.83, 2.67, p.y + edge));
		float side = abs(p.x) - .30 * p.y + edge;
		pool = front * (1. - smoothstep(.15, .68, side));
	} else if (site == 2) {
		// Six windows. Light softens across the shadow of each stone mullion.
		float r = length(p);
		float opening = .5 + .5 * cos(6. * atan(p.x, p.y + .00001));
		float ring = smoothstep(.28, .71, r) * (1. - smoothstep(.73, 2.48, r + edge));
		pool = ring * mix(.42, 1., smoothstep(.14, .90, opening + edge));
	} else {
		// The arch is at -2.45 m. Outside it the wash falls off into the yard.
		float outwards = max(0., -p.y - 2.45);
		float side = abs(p.x) - .26 * outwards + edge;
		float beam = (1. - smoothstep(.83, 1.65, side)) * (1. - smoothstep(.0, 3.06, outwards + edge));
		float core = 1. - smoothstep(.08, 1.36, abs(p.x) + edge);
		pool = beam * smoothstep(-1.72, -.85, -p.y) * mix(.80, 1.22, smoothstep(-3.2, .60, p.y));
		pool *= .91 + .33 * core;
		honey = vec3(.39, .186, .018);
	}
	float pulse = 1. + .044 * sin(phase + 2.1 * TIME) + .024 * sin(5.7 * TIME + phase * 2.3);
	float far_fade = 1. - smoothstep(24., 58., length(VERTEX));
	ALBEDO = honey * pulse * strength * max(0., pool) * clamp(1. + .85 * wash, .68, 1.32);
	ALPHA = far_fade;
}
