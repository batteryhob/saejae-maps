shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// COLOR.rgb  meadow tint, COLOR.a  trodden earth
// UV         metres to the nearest path edge and water edge, negative inside
// UV2.x      baked shade
// Edges are cut per pixel from those distances, so they stay crisp on a 1.5 m grid.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 earth : source_color = vec3(0.835, 0.725, 0.545);
uniform vec3 earth_worn : source_color = vec3(0.725, 0.600, 0.430);
uniform vec3 pebble : source_color = vec3(0.755, 0.725, 0.645);
uniform vec3 granite : source_color = vec3(0.835, 0.805, 0.750);
uniform vec3 granite_seam : source_color = vec3(0.590, 0.560, 0.520);
uniform float bare_rock = 0.0;

varying vec3 spot;
varying vec3 face;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	vec3 n = normalize(face);
	vec3 clump = texture(grain, spot.xz * 0.083).rgb;
	vec3 grit = texture(grain, spot.zx * 0.57).rgb;

	// Meadow: broad brush patches, then small dark tufts.
	vec3 ground = COLOR.rgb * (0.82 + 0.34 * clump.r);
	ground *= 1.0 - 0.20 * smoothstep(0.52, 0.72, grit.b);

	// Trodden earth frays into the grass through the noise.
	float edge = UV.x + (clump.g - 0.5) * 2.4 + (grit.g - 0.5) * 0.9;
	float trod = 1.0 - smoothstep(-0.30, 0.35, edge);
	float field = smoothstep(0.50, 0.66, COLOR.a + (clump.b - 0.5) * 0.95);
	vec3 dirt = mix(earth_worn, earth, smoothstep(0.30, 0.62, clump.r * 0.55 + grit.r * 0.45));
	ground = mix(ground, dirt, max(trod, field * 0.88));

	// Stream bed and its pebble margin.
	float shore = 1.0 - smoothstep(0.2, 2.6, UV.y + (clump.b - 0.5) * 3.6);
	vec3 stones = pebble * mix(0.72, 1.10, smoothstep(0.38, 0.62, grit.r));
	stones *= mix(0.70, 1.0, smoothstep(-1.4, 0.3, UV.y));
	ground = mix(ground, stones, shore);

	// Granite: long level strata, thin dark seams, faint rain streaks.
	vec3 w = abs(n);
	w = w * w * w;
	w /= w.x + w.y + w.z;
	vec3 strata = texture(grain, vec2(spot.z * 0.031, spot.y * 0.150)).rgb * w.x
			+ texture(grain, vec2(spot.x * 0.031, spot.y * 0.150)).rgb * w.z
			+ texture(grain, spot.xz * 0.110).rgb * w.y;
	float streak = texture(grain, vec2((spot.x + spot.z) * 0.090, spot.y * 0.012)).g;
	vec3 stone = mix(granite_seam, granite, smoothstep(0.26, 0.58, strata.r));
	stone *= 1.0 - 0.34 * (1.0 - smoothstep(0.0, 0.045, abs(strata.g - 0.5)));
	stone *= 1.0 - 0.16 * smoothstep(0.55, 0.75, streak);

	float steep = 1.0 - smoothstep(0.69, 0.80, n.y + (clump.r - 0.5) * 0.16);
	steep = max(steep, bare_rock);
	ALBEDO = mix(ground, stone, steep) * UV2.x;

	// Fine relief, fading with distance so far slopes stay calm.
	float close = 1.0 - smoothstep(25.0, 90.0, length(VERTEX));
	vec2 rough = texture(bump, spot.xz * 0.45).rg * 2.0 - 1.0;
	vec2 crack = texture(bump, vec2(spot.x + spot.z, spot.y) * 0.16).rg * 2.0 - 1.0;
	vec3 nudge = mix(vec3(rough.x, 0.0, rough.y) * 0.45,
			vec3(crack.x * n.z, crack.y, -crack.x * n.x) * 0.80, steep);
	NORMAL = normalize((VIEW_MATRIX * vec4(n + nudge * close, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
