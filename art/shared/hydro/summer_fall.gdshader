// 입술에서 소까지의 낙수. 봄 폭포와 같은 흰빛과 옥빛이다. UV.y가 떨어진 몫의 제곱근이라 붓 자국이 아래로 갈수록 빨라진다.
// 그물의 변은 보이지 않는다. 입술 아래부터 가장자리가 가닥으로 풀리고, 물이 얇은 데로 젖은 바위가 비친다. 두어 걸음 높이의 낮은 턱에서는
// 흰 막이 판으로 보이지 않게, 물이 몇 가닥으로 갈려 그 사이로 바위가 더 드러난다.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, depth_draw_always;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
#include "res://art/d/fall/sight.gdshaderinc"
#include "res://art/shared/hydro/sansu_water.gdshaderinc"
uniform float cold = 0.;
varying vec3 world;
varying vec4 note; // film.gd의 CUSTOM0

void vertex() {
    note = CUSTOM0;
    world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
    // 바위에 바짝 붙은 막이라 멀리서는 깊이 값이 바위와 섞인다. 거리에 비례해 눈 쪽으로 당긴다. 화면의 자리는 그대로다.
    float pull = mix(.0008, .0022, smoothstep(.0, 1., note.w));
    VERTEX += (vec4((CAMERA_POSITION_WORLD - world) * pull, 0.) * MODEL_MATRIX).xyz;
}

void fragment() {
    float t = UV.y;
    float x = note.x;
    float hand = UV.x < .0 ? -1. : 1.;
    float d = length(VERTEX);
    // UV2.y는 바닥까지 떨어지는 시간(초)이다.
    float fall_time = t * UV2.y;
    float run = fall_time - TIME;
    float sway = ss_tide(vec2(x * .109, .17 * run));
    float stem = x + .15 * sway + .094 * sin(11.6 * t + x);
    float fibres = ss_tide(vec2(.82 * stem, .44 * run));
    float load = ss_tide(vec2(.28 * stem, .12 * run));
    vec2 hair = ss_current(vec2(stem * 1.64, fall_time * 2.6), TIME, 1.);
    float drop = 4.905 * UV2.y * UV2.y; // 입술에서 소까지, m
    float low = 1. - smoothstep(3., 9., drop);
    float loose = smoothstep(.15, min(5.5, .55 * drop), note.z);

    // 물길의 옥빛이 섞인 흰 막과 그 사이를 가르는 푸른 회색 가닥.
    vec3 sheet = mix(mix(vec3(.58, .82, .96), vec3(.62, .84, .98), cold), SS_FOAM,
        smoothstep(-.53 + .43 * low, .14 + .30 * low, .42 * sway + .30 * load + .18 * fibres + .26 * hair.x));
    sheet = mix(sheet, vec3(.24, .60, .79), .53 * hair.y);
    // 턱에 부딪힌 물은 희게 부서지고 소에 가까울수록 물안개가 된다.
    float burst = note.y * smoothstep(-.45, .25, fibres + .5 * note.y);
    sheet = mix(sheet, SS_FOAM, max(.65 * smoothstep(.72, .99, t), .85 * burst));

    // 가장자리. 바위에 붙박인 선이 느리게 굽고, 그 위에서 길게 내려그은 가닥이 붙었다 떨어진다. 높이로만 읽는 결은 크게 뭉갠다. 잔결을
    // 그대로 두면 옆선이 가로로 뜯긴 이가 된다.
    float still = clamp((textureLod(paper, vec2(.61 * hand + .021 * x, .0125 * note.z), 5.).r - .57) * 8., -1., 1.);
    float torn = ss_tide(vec2(.31 * stem + 1.7 * hand, .21 * run));
    float edge = abs(UV.x) + loose * (.10 * still + .19 * torn + .11 * fibres);
    float body = 1. - smoothstep(.80, .93, edge);
    float strand = smoothstep(.10, .62, hair.x + .55 * fibres) * (1. - smoothstep(.93, 1.10, edge)) * loose;
    // 물이 얇은 자리.
    float thin = loose * smoothstep(mix(.22, -.02, low), mix(.74, .18, low), -load - .42 * fibres - .30 * sway) * (1. - note.y * (1. - .6 * low));
    float cover = max(body * (1. - mix(.62, .90, low) * thin), .74 * strand);
    sheet = mix(sheet, vec3(.36, .68, .85), .30 * smoothstep(.55, .92, edge) * loose * (1. - burst));
    // 소 가까이에서는 다시 한 덩이로 모여 물안개 속으로 들고, 수면 아래에서 거품으로 풀린다.
    cover = mix(cover, max(cover, body * .92), smoothstep(.90, .985, t));
    cover *= 1. - smoothstep(1.005, 1.12, t + .05 * fibres);
    // 그물의 변에서는 언제나 사라진다.
    cover *= 1. - smoothstep(.955, 1., abs(UV.x));

    // 입술과 소의 바로 곁만 물길의 붓으로 잇는다. 긴 낙수의 중간은 그대로 두고, 낮은 턱에서는 그만큼 짧게 잇는다.
    float knit = clamp(.17 * drop, .16, 1.);
    float lip = 1. - smoothstep(.0, knit, note.w);
    float left = drop * (1. - t * t);
    float contact = max(lip, (1. - .6 * low) * (1. - smoothstep(.0, knit, left)));
    vec4 spill = ss_spill(world, x, UV.x, TIME);
    sheet = mix(sheet, spill.rgb, contact);
    vec4 veil = ss_veil(world, d);
    ALBEDO = mix(sheet, veil.rgb, mix(.65, 1., contact) * veil.a);
#ifdef SS_MONSOON
    ALBEDO = mon_fall(ALBEDO, world, CAMERA_POSITION_WORLD);
#endif
    float visibility = yeoul_visible(CAMERA_POSITION_WORLD, world);
    float alpha = mix(cover * mix(1., visibility, smoothstep(.0, .13, t)), spill.a, lip);
    if (alpha < .02) { discard; }
    ALPHA = alpha;
}
