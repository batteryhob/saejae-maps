uniform vec3 traveller = vec3(0.,-100.,0.);
uniform float running = 0.;
uniform vec4 footprints[4]; // world XYZ and remaining lifetime
float fibre(vec2 uv) {
    return clamp((texture(paper,uv).r - .57)*4.1,-1.,1.);
}

// The wash sits on the surveyed water triangles. It cannot cover a bar,
// climb the falling sheet or cut across a bank. Opposing curls follow
// the two shear lobes where each jet spreads into its receiving reach.
float eddy(vec2 q, float t, float tooth, float wave) {
    float r = length(q);
    float hand = q.x > .0 ? 1. : -1.;
    vec2 lobe = q - vec2(.32 * hand, .18);
    float twist = hand * (3.4 * length(lobe) - .68 * t);
    vec2 ink = lobe * cos(twist) + vec2(-lobe.y, lobe.x) * sin(twist);
    float curl = fibre(ink * .66 + .034 * wave);
    float brush = fibre(ink * 1.57 + .013 * tooth);
    float edge = r + .089 * tooth + .072 * curl;
    float arc = .5 + .5 * cos(24. * edge - 3.94 * t + brush);
    float froth = smoothstep(.34, .58, .54 * curl + .21 * brush + .72 * (1.-r));
    float crest = smoothstep(.61, .85, arc + .37 * curl + .12 * wave);
    return max(crest, froth) * (1. - smoothstep(.58, 1.06, edge));
}

void receiving_pool(vec4 pool, vec3 world, float now, float tooth, float wave, inout vec3 paint, inout float foam) {
    vec3 offset = world - pool.xyz;
    if (abs(offset.y) < .75 && dot(offset.xz,offset.xz) < 1.6*pool.w*pool.w) {
        vec2 q = offset.xz / pool.w;
        float churn = eddy(q,now,tooth,wave);
        // The basin is stirred to milky jade. Its rings are white.
        paint = mix(paint,vec3(.620,.940,.885),.72*(1.-smoothstep(.26,.94,length(q))));
        foam = max(foam,churn);
    }
}

void foot_wash(vec3 world, float d, float tooth, float wave, float drift, inout vec3 paint, inout float foam) {
    if (d < 21. && length(world-traveller) < 10.) {
        for (int i = 0; i < 4; i++) {
            vec4 shoe = footprints[i];
            if (shoe.w <= .0 || abs(world.y-shoe.y) > .56) { continue; }
            float radius = length(world.xz-shoe.xz);
            float band = radius - (.125 + .493*(1.-shoe.w)) + .028*wave + .011*tooth;
            float arc = 1.-smoothstep(.009,.058,abs(band));
            float hit = smoothstep(.72,.93,shoe.w)*(1.-smoothstep(.06,.232,radius));
            float grain = smoothstep(-.21,.17,tooth+.37*drift+.39*shoe.w);
            float life = shoe.w*(1.-smoothstep(15.,21.,d));
            foam = max(foam,(.93*arc*grain + .51*hit)*life);
            paint = mix(paint,vec3(.010,.380,.490),.55*life*(1.-smoothstep(.06,.19,abs(band+.048))));
        }
    }
}
