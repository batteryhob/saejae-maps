shader_type canvas_item;
// One stroke of a wide ink brush, laid behind text.

#include "res://ui/ink.gdshaderinc"

uniform vec2 extent = vec2(400.0, 44.0); // pixels
uniform vec4 ink : source_color = vec4(0.09, 0.075, 0.065, 0.8);
uniform float grain = 0.0;

void fragment() {
	vec4 tint = COLOR;
	vec2 p = UV * extent;
	float bristle = noise(vec2(p.x * 0.016 + grain, p.y * 0.42 + grain));
	float edge = abs(UV.y - 0.5) * 2.0 + (noise(vec2(p.x * 0.028 + grain, 3.0)) - 0.5) * 0.26;
	float body = 1.0 - smoothstep(0.56, 1.0, edge);
	float run = min(p.x, extent.x - p.x) / (extent.y * 1.5);
	body *= smoothstep(0.0, 1.0, run + (bristle - 0.5) * 0.7);
	COLOR = vec4(ink.rgb, ink.a * body * mix(0.84, 1.0, bristle)) * tint;
}
