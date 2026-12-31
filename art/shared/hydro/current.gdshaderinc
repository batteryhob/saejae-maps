uniform vec3 traveller = vec3(0.,-100.,0.);
uniform float running = 0.;
uniform vec4 footprints[4]; // world XYZ and remaining lifetime

// The wash sits on the surveyed water triangles. It cannot cover a bar,
// climb the falling sheet or cut across a bank. Opposing curls follow
// the two shear lobes where each jet spreads into its receiving reach.
float eddy(vec2 q, float t, float tooth, float wave) {
    float r = length(q);
    float hand = 2. * smoothstep(-.13, .13, q.x) - 1.;
    vec2 lobe = q - vec2(.32 * hand, .18);
    // Blend the opposing turns, not their clocks. Their phase gradient must stay bounded.
    float twist = 3.4 * length(lobe) - .68 * t;
    vec2 ink = lobe * cos(twist) + vec2(-lobe.y, lobe.x) * (hand * sin(twist));
    float curl = ss_tide(ink * .66 + .034 * wave);
    float brush = ss_tide(ink * 1.57 + .013 * tooth);
    float edge = r + .089 * tooth + .072 * curl;
    float arc = .5 + .5 * cos(17. * edge - 3.94 * t + brush);
    float froth = smoothstep(.34, .58, .54 * curl + .21 * brush + .72 * (1.-r));
    float crest = smoothstep(.61, .85, arc + .37 * curl + .12 * wave);
    return max(crest, froth) * (1. - smoothstep(.58, 1.06, edge));
}

void receiving_pool(vec4 pool, vec3 world, float now, float tooth, float wave, inout vec3 paint, inout float foam) {
    vec3 offset = world - pool.xyz;
    if (abs(offset.y) < .75 && dot(offset.xz,offset.xz) < 1.6*pool.w*pool.w) {
        vec2 q = offset.xz / pool.w;
        float churn = eddy(q,now,tooth,wave);
        float level = 1. - smoothstep(.35, .75, abs(offset.y));
        paint = mix(paint, SS_SILVER, .69 * level * (1.-smoothstep(.26,.94,length(q))));
        foam = max(foam, churn * level);
    }
}

void foot_wash(vec3 world, float d, float tooth, float wave, float drift, inout vec3 paint, inout float foam) {
    float reach = length(world - traveller);
    float splash = running * (1. - smoothstep(.27, 1.50, reach));
    float rings = sin(20. * length(world.xz - traveller.xz) - 9. * TIME + .6 * wave);
    paint = mix(paint, SS_BRINK, .42 * splash * smoothstep(.20, .95, -rings));
    foam = max(foam, smoothstep(.38, .96, rings + .30 * tooth) * splash);
    if (d < 21. && reach < 10.) {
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

// 두 수면 그물의 차이는 좌표와 물가까지의 거리뿐이다. 수심으로 바탕을 놓고
// 흐르는 방향으로 은빛 갈필을 얹는다. 흰 물은 여울, 물가, 발치에서만 부서진다.
struct WaterInk {
    vec3 paint;
    float foam;
    float tooth;
    float wave;
    float lap;
};

WaterInk stream_ink(vec3 world, vec3 eye, vec2 st, float depth, float speed,
        float shore, float white, float cold) {
    WaterInk ink;
    float d = length(eye);
    float rapid = smoothstep(.40, 1.24, speed);
    float calm = 1. - smoothstep(.75, 2.2, distance(world, traveller));
    float tooth = ss_tide(world.xz * vec2(.15, .20));
    st.x += .13 * sin(st.y * .83) + .065 * tooth;
    float drift = ss_tide(st * vec2(.19, .12) - vec2(.0, .043) * TIME);
    float wave = ss_tide(st * vec2(.42, .27) - vec2(.0, .269) * TIME + .014 * drift);
    float lap = .62 * wave + .38 * tooth;
    float tint = max(depth, 0.) + .026 * tooth + .018 * drift;
    vec3 paint = ss_gleam(ss_water(tint, cold), eye.y / max(.001, d));
    vec3 hand = ss_galpil(st, TIME, d, rapid);
    paint = ss_stream(paint, hand, rapid, cold, calm);
    float wet = shore + .10 * lap;
    float edge = smoothstep(.0, .07, wet) * (1. - smoothstep(.09, .26, wet));
    float bank = smoothstep(.09, .21, wet) * (1. - smoothstep(.24, .60, wet));
    paint = mix(paint, SS_BRINK, .18 * bank * (1. - smoothstep(18., 61., d)));
    float foam = .46 * rapid * smoothstep(.64, .98, hand.x);
    float curl = smoothstep(-.12, .43, .64 * wave + .36 * drift + .42 * white - .22);
    foam = max(foam, white * (.34 + .66 * hand.z) * curl);
    foam += (.30 + .27 * rapid) * edge * smoothstep(-.15, .36, drift + .45 * tooth + .35 * wave);
    foam *= 1. - .82 * calm;
    foot_wash(world, d, tooth, wave, drift, paint, foam);
    ink.paint = paint;
    ink.foam = foam;
    ink.tooth = tooth;
    ink.wave = wave;
    ink.lap = lap;
    return ink;
}
