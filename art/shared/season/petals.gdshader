shader_type spatial;
render_mode world_vertex_coords, cull_disabled, unshaded, fog_disabled;

varying vec3 pigment;

void vertex() {
    vec3 base = MODEL_MATRIX[3].xyz;
    vec3 fold = VERTEX - base;
    float phase = INSTANCE_CUSTOM.r;
    float seed = INSTANCE_CUSTOM.g;
    float scale = 1.;
    if (INSTANCE_CUSTOM.b > .5) {
        float height = INSTANCE_CUSTOM.a;
        float age = fract(phase + TIME * (.39 + .24*seed) / height);
        float spin = 6.2831853 * seed + TIME * (1.72 + phase);
        base.y += height * (1.-age);
        base.xz += vec2(.69*sin(spin*.63), .43*cos(spin*.87));
        fold.yz = mat2(vec2(cos(spin),sin(spin)), vec2(-sin(spin),cos(spin))) * fold.yz;
        scale = smoothstep(0.,.11,age) * (1.-smoothstep(.85,1.,age));
    }
    float d = distance(CAMERA_POSITION_WORLD, base);
    scale *= smoothstep(1.9,3.8,d) * (1.-smoothstep(15.,29.,d));
    VERTEX = base + fold * scale;
    pigment = mix(vec3(.985,.545,.685), vec3(1.,.930,.930), seed);
    pigment *= .92 + .08 * smoothstep(-.012,.013,fold.y);
}

void fragment() {
    ALBEDO = pigment;
}
