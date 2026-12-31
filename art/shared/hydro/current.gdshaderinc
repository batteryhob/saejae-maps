uniform vec3 traveller = vec3(0.,-100.,0.);
uniform float running = 0.;
uniform vec4 footprints[4]; // world XYZ and remaining lifetime

// 낙수를 받는 물. 때리는 줄에서 밀려난 물이 고르지 않은 활로 겹치고, 흰 물은 그 등에서 찢기며 옅어진다. 원화의 폭포 발치처럼 활은
// 한 바퀴를 돌지 않고 군데군데 붓을 뗀다. 한 점에서 퍼지는 별이나 소용돌이가 서지 않게, 거리는 소의 가운데가 아니라 때리는 줄에서 잰다.
// 측량한 수면 위에만 칠하므로 모래톱을 덮거나 낙수를 타고 오르지 않는다.
// pool: 소의 가운데와 반지름. foot: 때리는 줄의 가운데와 반폭. jet: 그 줄의 방향(x, z), 흰 물이 퍼지는 거리, 때리는 자리의 앞뒤 반경.
void receiving_pool(vec4 pool, vec4 foot, vec4 jet, vec3 world, float now, float tooth, float wave, inout vec3 paint, inout float foam) {
    vec3 off = world - foot.xyz;
    if (abs(off.y) > .8 || dot(off.xz, off.xz) > 5. * pool.w * pool.w) { return; }
    vec2 gap = max(abs(vec2(dot(off.xz, jet.xy), dot(off.xz, vec2(-jet.y, jet.x)))) - vec2(foot.w, jet.w), 0.);
    float far = length(gap);
    float reach = far / max(1.5 * pool.w, .8);
    float level = 1. - smoothstep(.35, .80, abs(off.y));
    float bend = sh_stain(world.xz + vec2(11., 3.), 14., 4.5);
    float lift = sh_stain(world.xz + vec2(2., 19.) + .5 * vec2(sin(.31 * now), cos(.23 * now)), 9., 3.5);
    float arc = sin(4.4 * clamp(4. / pool.w, .8, 2.) * pow(far + .60 * max(bend, -.9 * far) + .10 * wave, .78) - 1.9 * now);
    float fade = 1. - smoothstep(.10, 1., reach + .22 * bend);
    float crest = smoothstep(.42, .88, arc + .36 * tooth + .34 * wave) * smoothstep(-.10, .42, lift + 1.1 * (fade - .55));
    paint = mix(paint, SS_SILVER, .58 * level * (1. - smoothstep(.02, .70, reach + .20 * lift)));
    paint = mix(paint, SS_BRINK, .24 * level * fade * smoothstep(.50, .95, -arc + .25 * tooth) * smoothstep(-.20, .40, lift));
    foam = max(foam, .92 * level * fade * crest);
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

// 두 수면 그물의 차이는 좌표와 물가까지의 거리뿐이다. 수심으로 바탕을 놓고 흐르는 방향으로 갈필을 얹는다. 흰 물은 여울, 물목, 발치에서만
// 부서진다. 봄의 여울은 거꾸로 비운다. 얕고 빠른 물은 종이에 가깝게 두고 먹 실선과 옥빛을 물살이 모이는 데만 대어, 깊은 소의 옥빛과
// 갈라 보인다. 물가에 흰 테나 나란한 금을 두르지 않는다. 가장자리는 땅에 스미고 물가의 선은 땅의 붓이 긋는다(shoal.gdshaderinc).
struct WaterInk {
    vec3 paint;
    float foam;
    float tooth;
    float wave;
    float lap;
    float cover; // 바닥을 가리는 몫. 물가에서 0
};

// shore: 물가까지의 거리(m). span: 그쪽 물의 반폭(m). white: 물살이 부서지는 몫. open: 여울을 비우는 몫. 장마와 눈석임물은 0이다.
WaterInk stream_ink(vec3 world, vec3 eye, vec2 st, float depth, float speed,
        float shore, float span, float white, float cold, float open) {
    WaterInk ink;
    float d = length(eye);
    float slant = eye.y / max(.001, d);
    float rapid = smoothstep(.40, 1.24, speed);
    float calm = 1. - smoothstep(.75, 2.2, distance(world, traveller));
    float tooth = ss_tide(world.xz * vec2(.15, .20));
    st.x += .13 * sin(st.y * .83) + .065 * tooth;
    float drift = ss_tide(st * vec2(.19, .12) - vec2(.0, .043) * TIME);
    float wave = ss_tide(st * vec2(.42, .27) - vec2(.0, .269) * TIME + .014 * drift);
    float lap = .62 * wave + .38 * tooth;
    float tint = max(depth, 0.) + .026 * tooth + .018 * drift;
    vec3 paint = ss_water(tint, cold);
    vec3 hand = ss_galpil(st, TIME, d, rapid);
    paint = ss_stream(paint, hand, rapid, cold, calm);

    // 붓이 모이는 자리는 바닥에 붙박여 있다. 물목과 턱에서는 언제나 모이고, 그 사이에서는 붓을 든다.
    float knot = sh_stain(world.xz + vec2(3., 9.), 27., 5.);
    float load = smoothstep(-.18, .56, knot + .55 * white + .16 * drift);
    vec2 hair = ss_current(vec2(st.x * 2.3 + .35 * drift, st.y * .92), TIME, mix(.30, .72, rapid));
    float pool = smoothstep(.10, .34, depth) * (1. - smoothstep(.32, .78, speed));
    float bare = open * (1. - pool);
    if (bare > .004) {
        // 붓이 간 자리는 다른 물길과 같고 물감만 묽다. 종이에 옅은 옥빛을 한 번 깔고, 모인 데만 골과 먹 실선을 겹친다.
        vec3 clear = mix(vec3(.735, .900, .882), vec3(.838, .943, .924), smoothstep(-.34, .34, .60 * wave + .45 * tooth - .40 * load + .10));
        clear = mix(clear, vec3(.395, .690, .725), (.34 + .38 * load) * hand.y * (1. - .75 * calm));
        clear = mix(clear, vec3(.930, .978, .965), .78 * hand.z * (1. - .70 * calm));
        clear = mix(clear, vec3(.165, .345, .445), (.16 + .62 * load) * hair.y * (1. - .85 * calm));
        clear = mix(clear, SS_FOAM, .94 * max(hand.x, .8 * hair.x) * (1. - .8 * calm));
        paint = mix(paint, clear, bare);
    }

    // 멀리서는 붓이 몇 획으로 줄고 물이 하늘을 돌려준다.
    float far = smoothstep(30., 120., d);
    paint = mix(paint, mix(vec3(.735, .885, .890), vec3(.775, .885, .940), cold), mix(.26, .62, open) * far);
    paint = ss_gleam(paint, slant);

    float foam = .46 * rapid * smoothstep(.64, .98, hand.x);
    float curl = smoothstep(-.12, .43, .64 * wave + .36 * drift + .42 * white - .22);
    foam = max(foam, white * (.34 + .66 * hand.z) * curl * mix(1., .16, bare * (1. - smoothstep(.42, .90, white))));
    // 턱을 넘는 물은 흐르는 쪽으로 갈라진 붓이다. 희게만 채우면 붙여 놓은 판이 되므로 가닥 사이에 물빛과 먹의 골을 남긴다.
    float strand = .60 * hand.z + .50 * hand.x + .50 * hair.x - .60 * hand.y - .85 * hair.y + .24 * wave;
    foam = mix(foam, white * smoothstep(-.12 + .20 * bare, .52 + .20 * bare, strand), max(bare, smoothstep(.66, .92, white)));
    foam *= 1. - .82 * calm;

    // 바람머리가 지날 때만 이는 잔물결. 골은 물빛을 한 겹 짙게, 등은 한 겹 밝게 둔다. 잿빛이 섞이면 맑은 물이 탁해진다.
    // 발밑에서는 발목의 물결이 먼저고 물살이 부서지는 데는 비켜 간다. 비운 여울에도 남도록 여울을 칠한 다음에 얹는다.
    vec2 ruffle = ss_ruffle(world.xz, TIME, d, rapid) * (1. - .85 * calm) * (1. - .7 * white);
    paint = mix(paint, mix(SS_DEEP, SS_DEEP_COLD, cold), .22 * ruffle.y);
    paint = mix(paint, SS_FOAM, .30 * ruffle.x);

    // 물가. 풀리는 폭은 자리마다 다르다. 어떤 데는 붓이 딱 멎고 어떤 데는 반 걸음쯤 갈라진다. 고르게 번지지 않고 마른 붓의 끝으로
    // 뜯겨, 젖은 흙이 붓자국 사이로 든다. 좁은 도랑에서도 가운데는 물로 남는다.
    float seep = mix(.04, .70, smoothstep(-.34, .50, sh_stain(world.xz + vec2(31., 7.), 19., 4.5)));
    seep = max(min(seep, .46 * span), .02);
    // 단면을 이은 변은 곧다. 한두 걸음마다 땅이 혀처럼 조금씩 들어와 그 곧은 선을 끊는다. 손가락 깊이의 물이라 바닥이 그대로 비친다.
    float lobe = min(.42, .30 * span) * smoothstep(-.12, .62, sh_stain(world.xz + vec2(47., 13.), 7.5, 4.));
    float torn = .42 * wave + .38 * tooth + .34 * hand.z - .38 * hand.y;
    float cover = smoothstep(.26, .60, (shore - lobe) / seep + .62 * torn) * smoothstep(.0, .05, shore);
    cover *= mix(.90, 1., smoothstep(.02, .12, depth));

    foot_wash(world, d, tooth, wave, drift, paint, foam);
    ink.paint = paint;
    ink.foam = foam;
    ink.tooth = tooth;
    ink.wave = wave;
    ink.lap = lap;
    ink.cover = cover;
    return ink;
}
