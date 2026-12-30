// Cherry petals lying on the ground of E and F. The ones in the air are
// firstlight/flying_petals.gdshader, painted with the same two pinks.
shader_type spatial;
render_mode world_vertex_coords, cull_disabled, unshaded, fog_disabled;

varying vec3 pigment;

void vertex() {
    vec3 base = MODEL_MATRIX[3].xyz;
    vec3 fold = VERTEX - base;
    float d = distance(CAMERA_POSITION_WORLD, base);
    float scale = smoothstep(1.9,3.8,d) * (1.-smoothstep(15.,29.,d));
    VERTEX = base + fold * scale;
    pigment = mix(vec3(.985,.545,.685), vec3(1.,.930,.930), INSTANCE_CUSTOM.r);
    pigment *= .92 + .08 * smoothstep(-.012,.013,fold.y);
}

void fragment() {
    ALBEDO = pigment;
}
