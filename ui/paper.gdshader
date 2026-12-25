shader_type canvas_item;
// Hanji. Explored ground is painted on it: washes by height, ink on the ridges, contour lines.

#include "res://ui/chart.gdshaderinc"

uniform sampler2D relief : filter_linear, repeat_disable; // height in metres
uniform vec4 relief_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec2 relief_size = vec2(1.0);
uniform float relief_mix = 0.0;
uniform vec4 view = vec4(0.0, 0.0, 1.0, 1.0); // metres on show: corner, size
uniform float ratio = 1.0; // pixels per metre
uniform float blank = 1.0; // opacity of unexplored paper

const vec3 HANJI = vec3(0.93, 0.885, 0.775);
const vec3 FIELD = vec3(0.775, 0.79, 0.625);
const vec3 SLOPE = vec3(0.80, 0.765, 0.67);
const vec3 WASH = vec3(0.37, 0.375, 0.345);
const vec3 LINE = vec3(0.33, 0.25, 0.17);
const vec3 INK = vec3(0.11, 0.095, 0.085);

// Cubic B-spline in four taps, so coarse samples still give smooth lines.
float height_at(vec2 at) {
	vec2 st = (at - relief_rect.xy) / relief_rect.zw * relief_size - 0.5;
	vec2 i = floor(st);
	vec2 f = st - i;
	vec2 g = 1.0 - f;
	vec2 w0 = g * g * g / 6.0;
	vec2 w1 = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
	vec2 w3 = f * f * f / 6.0;
	vec2 s0 = w0 + w1;
	vec2 s1 = 1.0 - s0;
	vec2 p0 = (i - 0.5 + w1 / s0) / relief_size;
	vec2 p1 = (i + 1.5 + w3 / s1) / relief_size;
	return s0.y * (s0.x * texture(relief, p0).r + s1.x * texture(relief, vec2(p1.x, p0.y)).r)
			+ s1.y * (s0.x * texture(relief, vec2(p0.x, p1.y)).r + s1.x * texture(relief, p1).r);
}

vec3 paint(vec2 at, float grain) {
	const float STEP = 4.0;
	const float REACH = 17.0;
	float h = height_at(at);
	vec2 rise = vec2(height_at(at + vec2(STEP, 0.0)), height_at(at + vec2(0.0, STEP))) - h;
	rise /= STEP;
	float around = 0.25 * (height_at(at + vec2(REACH, 0.0)) + height_at(at - vec2(REACH, 0.0))
			+ height_at(at + vec2(0.0, REACH)) + height_at(at - vec2(0.0, REACH)));

	vec3 tone = mix(FIELD, SLOPE, smoothstep(15.0, 110.0, h));
	tone *= 1.0 + clamp((rise.x + rise.y) * 0.32, -0.2, 0.14); // light from the north-west
	tone = mix(tone, WASH, smoothstep(0.5, 1.5, length(rise)) * 0.5);
	tone = mix(tone, WASH, smoothstep(0.5, 3.6, h - around) * (0.3 + 0.4 * grain));

	float level = h / 10.0;
	float spread = max(fwidth(level), 0.0001);
	float line = 1.0 - smoothstep(0.45, 1.25, abs(fract(level - 0.5) - 0.5) / spread);
	line *= 1.0 - smoothstep(0.22, 0.5, spread);
	float fifth = step(abs(fract(level / 5.0 + 0.5) - 0.5), 0.1);
	return mix(tone, LINE, line * mix(0.26, 0.5, fifth));
}

void fragment() {
	vec4 tint = COLOR;
	vec2 at = view.xy + UV * view.zw;
	float grain = noise(at * 0.24);
	float cloud = noise(at * 0.021);
	vec3 paper = HANJI * (0.945 + 0.03 * grain + 0.05 * cloud);
	float seen = seen_at(at);
	vec3 tone = mix(FIELD * 1.06, paint(at, grain), relief_mix);
	tone *= 1.0 - 0.3 * seen * (1.0 - seen); // pigment gathers where the wash dries
	vec4 page = vec4(mix(paper, tone, seen), mix(blank, 1.0, seen));

	if (lens.z > 0.0) {
		vec2 off = at - lens.xy;
		float from_rim = (lens.z - length(off)) * ratio;
		float pen = 1.8 + 2.6 * noise(normalize(off + vec2(0.0001)) * 1.6 + 5.0);
		float ring = 1.0 - smoothstep(pen, pen + 1.2, from_rim);
		page.rgb *= 1.0 - 0.16 * (1.0 - smoothstep(0.0, 26.0, from_rim));
		page = mix(page, vec4(INK, 0.94), ring);
		page.a *= smoothstep(0.0, 1.2, from_rim);
	}
	COLOR = page * tint;
}
