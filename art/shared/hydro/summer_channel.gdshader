// A와 F에서 J까지의 물길. 측량한 수면은 움직이지 않는다. 끊어진 은빛 붓질만 물길을 따라 미터로 잰 자리를 흐른다. 그래서 굽이를 돌아도
// 넓은 소에 들어도 붓의 크기가 같다. 물가는 그물의 변이 아니라 수심이 다하는 데서 풀린다.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, depth_draw_always;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
#include "res://art/d/fall/sight.gdshaderinc"
#include "res://art/shared/hydro/current.gdshaderinc"
#include "res://art/shared/hydro/sansu_water.gdshaderinc"
uniform float cold = 0.; // 1이면 눈석임물
uniform float rich = 1.; // 물감을 푸는 깊이의 배율. 얕은 개울뿐인 맵도 제 수심 안에서 짙은 빛까지 쓴다
uniform vec4 pools[4]; // 소의 가운데와 반지름
uniform vec4 feet[4]; // 낙수가 닿는 줄의 가운데와 반폭
uniform vec4 jets[4]; // 그 줄의 방향(x, z)과 흰 물이 퍼지는 거리
varying vec3 world;
varying vec4 note; // film.gd의 CUSTOM0

void vertex() {
    note = CUSTOM0;
    world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
    // 얕은 물은 멀리서 바닥과 깊이 값이 같아진다. 거리에 비례해 눈 쪽으로 당긴다. 화면의 자리는 그대로다.
    VERTEX += (vec4((CAMERA_POSITION_WORLD - world) * .0008, 0.) * MODEL_MATRIX).xyz;
}

void fragment() {
    float depth = UV2.x;
    float rapid = smoothstep(.40, 1.24, UV2.y);
    float d = length(VERTEX);
    float detail = 1. - smoothstep(18., 61., d);
    float reach = distance(world, traveller);
    float calm = 1. - smoothstep(.75, 2.2, reach);
    float tooth = fibre(world.xz * vec2(.19, .28));
    float bed = fibre(world.xz * vec2(.45, .68) + .014 * tooth);
    // 붓질은 물길을 따라 미터로 놓인다. 넓은 소에서는 물결도 커지므로 가로만 조금 넓힌다.
    float across = UV.x / .96 * note.x;
    vec2 course = vec2(across * .92 / pow(max(note.x / 1.7, 1.), .72) + .14 * sin(UV.y * .83) + .07 * tooth, UV.y);
    float drift = fibre(course * vec2(.19, .12) - vec2(.0, .043) * TIME);
    float wave = fibre(course * vec2(.42, .27) - vec2(.0, .269) * TIME + .014 * drift);
    float grain = fibre(course * vec2(1.10, .46) - vec2(.0, .53) * TIME);
    float lap = .50 * wave + .30 * tooth + .20 * bed;

    // 여울목과 자갈 위의 옥빛, 깊은 소의 청록. 바닥의 빛깔은 물결을 따라 움직이지 않는다.
    float body = max(depth, 0.) * rich;
    float tint = body + .037 * tooth + .025 * bed + .014 * drift;
    vec3 paint = mix(ss_water(tint, cold), ss_water(floor(tint * 9. + .5) / 9., cold), .35);
    // 얕은 데서는 바닥의 자갈밭이 넓은 얼룩으로 비친다. 물결과 함께 움직이지 않는다.
    float shoal = detail * (1. - smoothstep(.075, .36, body));
    vec3 stone = mix(vec3(.26, .44, .45), vec3(.92, .91, .73),
        smoothstep(-.24, .34, .72 * bed + .28 * tooth));
    paint = mix(paint, stone, .26 / (rich * rich) * shoal);
    vec3 eye = CAMERA_POSITION_WORLD - world;
    paint = ss_gleam(paint, normalize(eye).y);

    vec3 hand = ss_galpil(course, TIME, d, rapid);
    paint = ss_stream(paint, hand, rapid, cold, calm);
    float foam = (.10 + .5 * rapid) * smoothstep(.62, .96, hand.x);
    foam += .8 * ss_glitter(world.xz, TIME, d, .42) * (.30 + .70 * hand.z);
    // 물살이 부서지는 데서만 흰 물이 덩어리로 일고 그 사이로 옥빛이 남는다.
    float churn = fibre(course * vec2(.33, .17) - vec2(.0, .21) * TIME + .05 * drift);
    foam = max(foam, note.y * (.45 + .55 * hand.z) * smoothstep(-.12, .40, .62 * churn + .38 * grain + .45 * note.y - .22));

    // 물가까지 남은 거리 m. 붓이 스친 흰 테가 끊기며 따라가고 그 안쪽은 젖어 짙다.
    float shore = note.x - abs(across);
    float rim = smoothstep(.0, .05, shore + .05 * lap) * (1. - smoothstep(.08, .24, shore + .13 * lap));
    foam += (.34 + .30 * rapid) * rim * smoothstep(-.20, .34, drift + .45 * tooth + .35 * grain);
    foam *= 1. - .82 * calm;
    paint = mix(paint, SS_BRINK, .22 * detail * smoothstep(.10, .20, shore + .10 * lap) * (1. - smoothstep(.24, .62, shore + .16 * lap)));

    float impact = 0.;
    for (int i = 0; i < 4; i++) {
        if (feet[i].w <= .0) { continue; }
        receiving_pool(pools[i], world, TIME, tooth, wave, paint, foam);
        // 낙수가 때리는 줄. 폭포의 폭만큼 하얗게 끓고 둘레로 갈수록 뜯어진다.
        vec3 off = world - feet[i].xyz;
        if (abs(off.y) < .8) {
            vec2 along = jets[i].xy;
            float side = max(abs(dot(off.xz, along)) - .86 * feet[i].w, .0);
            float far = length(vec2(side, dot(off.xz, vec2(-along.y, along.x)))) / jets[i].z;
            float boil = fibre(off.xz * .23 + vec2(.0, .11) * TIME) * .30 + .22 * fibre(off.xz * .61 - vec2(.09, .17) * TIME);
            float level = 1. - smoothstep(.12, .8, abs(off.y));
            foam = max(foam, level * (1. - smoothstep(.46, .92, far + boil)));
            impact = max(impact, level * (1. - smoothstep(.16, .78, far)));
        }
    }
    float splash = running * (1. - smoothstep(.27, 1.50, reach));
    float rings = sin(27. * length(world.xz - traveller.xz) - 10. * TIME + .6 * wave);
    paint = mix(paint, SS_BRINK, .60 * splash * smoothstep(.20, .95, -rings));
    foam = max(foam, smoothstep(.38, .96, rings + .30 * tooth) * splash);
    foot_wash(world, d, tooth, wave, drift, paint, foam);
    // 입술과 소에서는 낙수와 같은 자리에 같은 물감을 놓는다.
    float lip = smoothstep(.32, 1., note.z);
    vec4 spill = ss_spill(world, UV.x, TIME);
    paint = mix(mix(paint, SS_FOAM, clamp(foam, 0., 1.)), spill.rgb, max(lip, impact));
    vec4 veil = ss_veil(world, d);
    ALBEDO = mix(paint, veil.rgb, veil.a);

    // 물이 얇아지는 만큼 바닥이 비치고, 지류는 본류의 붓질에 풀린다.
    float alpha = smoothstep(.0, .036, depth + .011 * lap);
    alpha *= 1. - smoothstep(.30, .72, note.w + .26 * wave + .16 * tooth);
    // 바위 속에 묻힌 마른 칸은 포말로 덮지 않는다.
    alpha = mix(alpha, spill.a * smoothstep(.0, .002, depth), lip);
    // 수면의 뒤는 그리지 않는다. 소에 선 사람을 올려다보면 카메라가 물에 잠기는데, 그때 뒷면은 사람과 폭포를 가리는 뚜껑이 된다.
    // 물속에서 본 물빛은 summer_deep.gdshader가 맡는다.
    vec3 rise = normalize(cross(dFdx(world), dFdy(world)));
    if (dot(eye, rise) * sign(rise.y) < -.004 * d) { alpha *= lip; }
    if (alpha < .02) { discard; }
    ALPHA = alpha;
}
