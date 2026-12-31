// A와 F에서 J까지의 물길. 측량한 수면은 움직이지 않는다. 끊어진 은빛 붓질만 물길을 따라 미터로 잰 자리를 흐른다. 그래서 굽이를 돌아도
// 넓은 소에 들어도 붓의 크기가 같다. 물가는 그물의 변이 아니라 수심이 다하는 데서 풀린다.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, depth_draw_always;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
#include "res://art/d/fall/sight.gdshaderinc"
#include "res://art/shared/hydro/sansu_water.gdshaderinc"
#include "res://art/shared/hydro/current.gdshaderinc"
uniform float cold = 0.; // 1이면 눈석임물
uniform float rich = 1.; // 물감을 푸는 깊이의 배율. 얕은 개울뿐인 맵도 제 수심 안에서 짙은 빛까지 쓴다
uniform vec4 pools[4]; // 소의 가운데와 반지름
uniform vec4 feet[4]; // 낙수가 닿는 줄의 가운데와 반폭
uniform vec4 jets[4]; // 그 줄의 방향(x, z), 흰 물이 퍼지는 거리, 실제 착수 구간의 앞뒤 반경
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
    float d = length(VERTEX);
    vec3 eye = CAMERA_POSITION_WORLD - world;
    float across = UV.x / .96 * note.x;
    vec2 course = vec2(across * .92 / pow(max(note.x / 1.7, 1.), .72), UV.y);
    WaterInk ink = stream_ink(world, eye, course, depth * rich, UV2.y, note.x - abs(across), note.y, cold);
    float impact = 0.;
    for (int i = 0; i < 4; i++) {
        if (feet[i].w <= .0) { continue; }
        receiving_pool(pools[i], world, TIME, ink.tooth, ink.wave, ink.paint, ink.foam);
        // 낙수가 때리는 줄. 폭포의 폭만큼 하얗게 끓고 둘레로 갈수록 뜯어진다.
        vec3 off = world - feet[i].xyz;
        if (abs(off.y) < .8) {
            vec2 along = jets[i].xy;
            float side = max(abs(dot(off.xz, along)) - feet[i].w, .0);
            float reach_ = abs(dot(off.xz, vec2(-along.y, along.x)));
            float far = length(vec2(side, max(reach_ - jets[i].w, .0))) / jets[i].z;
            float boil = ss_tide(off.xz * .23 + vec2(.0, .11) * TIME) * .30 + .22 * ss_tide(off.xz * .61 - vec2(.09, .17) * TIME);
            float level = 1. - smoothstep(.12, .8, abs(off.y));
            ink.foam = max(ink.foam, level * (1. - smoothstep(.46, .92, far + boil)));
            // 흰 물의 중심은 유지하고 얇아지는 가장자리만 물결을 따른다.
            float fleck = far + .55 * boil * smoothstep(.18, .62, far);
            impact = max(impact, level * (1. - smoothstep(.20, .92, fleck)));
        }
    }
    // 입술과 소에서는 낙수와 같은 자리에 같은 물감을 놓는다.
    float lip = smoothstep(.32, 1., note.z);
    vec4 spill = ss_spill(world, UV.x, TIME);
    float contact = max(lip, impact);
    vec3 paint = mix(mix(ink.paint, SS_FOAM, clamp(ink.foam, 0., 1.)), spill.rgb, contact);
    vec4 veil = ss_veil(world, d);
    ALBEDO = mix(paint, veil.rgb, veil.a);
#ifdef SS_MONSOON
    ALBEDO = mon_river(ALBEDO, world, CAMERA_POSITION_WORLD, contact);
#endif

    // 물이 얇아지는 만큼 바닥이 비치고, 지류는 본류의 붓질에 풀린다.
    float alpha = smoothstep(.0, .036, depth + .011 * ink.lap);
    alpha *= 1. - smoothstep(.30, .72, note.w + .26 * ink.wave + .16 * ink.tooth);
    // 바위 속에 묻힌 마른 칸은 포말로 덮지 않는다.
    alpha = mix(alpha, spill.a * smoothstep(.0, .002, depth), lip);
    // 수면의 뒤는 그리지 않는다. 소에 선 사람을 올려다보면 카메라가 물에 잠기는데, 그때 뒷면은 사람과 폭포를 가리는 뚜껑이 된다.
    // 물속에서 본 물빛은 summer_deep.gdshader가 맡는다.
    vec3 rise = normalize(cross(dFdx(world), dFdy(world)));
    if (dot(eye, rise) * sign(rise.y) < -.004 * d) { alpha *= lip; }
    if (alpha < .02) { discard; }
    ALPHA = alpha;
}
