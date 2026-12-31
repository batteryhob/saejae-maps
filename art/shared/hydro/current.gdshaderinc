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
// 갈라 보인다. 물가에 흰 테나 나란한 금을 두르지 않는다. 젖은 흙은 땅의 붓이 칠하고(shoal.gdshaderinc) 물은 waterline()의 선에서 멎는다.
struct WaterInk {
    vec3 paint;
    float foam;
    float tooth;
    float wave;
    float cover; // 바닥을 가리는 몫. 물가의 선에서 0
    float reach; // 흰 물이 덮을 수 있는 몫. 같은 선에서 0
    float hem; // 둑이 없는 쪽과 합류부에서 물을 지우는 선의 들고 남
};

// 수면에서 값 하나가 자라는 쪽, 길이 1. at: 그 자리(x, z).
vec2 uphill(vec2 at, float value) {
    vec2 px = 1000. * dFdx(at); // 눈앞의 화소에서도 곱이 0으로 떨어지지 않게 mm로 잰다
    vec2 py = 1000. * dFdy(at);
    vec2 way = dFdx(value) * vec2(py.y, -py.x) + dFdy(value) * vec2(-px.y, px.x);
    return way * sign(px.x * py.y - px.y * py.x) / max(length(way), .000001);
}

// 물가의 선 하나. 물은 그물의 변까지 차지 않고 여기서 재는 만큼 물러선다. 폭을 이 자리가 아니라 곧장 나간 둑의 점에서 읽어 선이 물가를
// 따라서만 들고 나게 한다. 자리마다 읽거나 물살의 획과 잔결을 섞으면 선이 물가를 가로질러 여러 번 서서, 흙 위에 물 조각이 떨어지고 물속에
// 흙 구멍이 뚫리고 변이 점점이 부서진다.
// 땅의 혀는 한두 걸음에 걸쳐 들어오고 붓끝은 하류로 눕는다. 더 짧은 결은 물가에 수직으로 선 빗살이 되므로 손가락 폭만 둔다.
// run: 흐른 거리(m). 돌려주는 값은 x 물러선 거리(m), y 선이 풀리는 폭의 반(m), z 붓끝의 들고 남 -1..1.
vec3 waterline(vec3 world, float shore, float span, float run, float white) {
    vec2 own = -uphill(world.xz, shore);
    vec2 down = uphill(world.xz, run);
    float soft = max(.7 * fwidth(shore), .012); // 멀거나 비껴 보여도 한 화소보다 좁게 끊지 않는다
    if (shore > 1.6) { return vec3(0., soft, 0.); } // 선은 물가에서 1 m 안에 선다

    // 둑을 보는 쪽. 물가 지도의 값은 매끄럽게 이어지지만 좁은 도랑과 합류부에서는 다른 둑의 것이 섞인다. 거기서는 수면에서 잰 쪽을 쓴다.
    vec2 away = sh_bank(world).zw;
    float same = dot(away, own);
    away = mix(own, away * sign(same), smoothstep(.70, .94, abs(same)));
    away /= max(length(away), .000001);
    vec2 along = vec2(-away.y, away.x);
    float lean = shore * clamp(2. * dot(along, down), -1., 1.);
    vec2 edge = world.xz + away * shore;

    // 물러서는 폭은 자리마다 다르다. 어떤 데는 둑에 바짝 닿고 어떤 데는 반 걸음쯤 물러선다. 좁은 도랑에서도 가운데는 물로 남고, 부서지는
    // 물은 둑까지 찬다.
    float push = 1. - .55 * smoothstep(.45, .95, white);
    float seep = mix(.04, .70, smoothstep(-.34, .50, sh_stain(edge + vec2(31., 7.), 19., 4.5)));
    seep = push * max(min(seep, .46 * span), .02);
    float lobe = 0.;
    for (int i = 0; i < 5; i++) {
        lobe += textureLod(paper, (edge + vec2(47., 13.) + along * (.45 * float(i) - .90 - lean)) / 7.5, 5.).r;
    }
    lobe = push * min(.42, .30 * span) * smoothstep(-.12, .62, clamp((lobe / 5. - .57) * 10., -1., 1.));
    float tip = 0.;
    for (int i = 0; i < 3; i++) {
        tip += textureLod(paper, (edge + vec2(3., 29.) + along * (.45 * float(i) - .45 - 1.5 * lean)) / 9., 5.).r;
    }
    tip = clamp((tip / 3. - .57) * 8., -1., 1.);
    float brim = .05 + lobe + seep * (.43 + .20 * tip) + .03 * tip + .014 * sh_stain(edge, 2.3, 4.5);
    brim += (.008 + .03 * seep) * sin(1.2 * TIME + 5. * tip); // 물결이 닿을 때마다 손가락 폭만큼 선이 통째로 들고 난다
    return vec3(max(brim, .03), max(soft, .012 + .08 * seep), tip);
}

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

    // 물과 흰 물은 같은 선에서 멎는다. 흰 물이 따로 그물의 변까지 나가면 흙 위에 흰 조각이 남고 곧은 변이 드러난다.
    vec3 margin = waterline(world, shore, span, st.y, white);
    float inside = smoothstep(.0, .05, shore);
    float cover = smoothstep(margin.x - margin.y, margin.x + margin.y, shore) * inside;
    cover *= mix(.90, 1., smoothstep(.02, .12, depth));

    foot_wash(world, d, tooth, wave, drift, paint, foam);
    ink.paint = paint;
    ink.foam = foam;
    ink.tooth = tooth;
    ink.wave = wave;
    ink.cover = cover;
    ink.reach = smoothstep(margin.x - margin.y, margin.x + .3 * margin.y, shore) * inside;
    // 물가의 선 가까이에서는 붓끝만 따르고, 물끼리 만나는 안쪽에서만 물결로 뜯어 이음을 감춘다.
    ink.hem = mix(.22 * margin.z, .26 * wave + .16 * tooth, smoothstep(.10, .55, shore - margin.x));
    return ink;
}
