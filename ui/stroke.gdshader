shader_type canvas_item;
// Water, trails and cliffs. Their vertices are metres, and they show only where the paper is painted.

#include "res://ui/chart.gdshaderinc"

varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	COLOR.a *= seen_at(at) * mix(0.74, 1.0, smoothstep(0.25, 0.6, noise(at * 0.55)));
	if (lens.z > 0.0) {
		COLOR.a *= 1.0 - smoothstep(lens.z - 6.0, lens.z - 4.0, distance(at, lens.xy));
	}
}
