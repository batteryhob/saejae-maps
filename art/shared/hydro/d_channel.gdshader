// 너럭여울은 구워 둔 물길과 마루 좌표를 쓴다. 물빛과 붓질은 모든 계류에 공통이다. 봄의 여울은 비우고 소에만 옥빛을 채운다.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, depth_draw_always;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
#include "res://art/shared/hydro/sansu_water.gdshaderinc"
#include "res://art/shared/hydro/shoal.gdshaderinc"
#include "res://art/shared/hydro/current.gdshaderinc"
#include "res://art/d/fall/runnel.gdshaderinc"
uniform vec4 pools[2]; // baked impact centres and receiving widths
uniform vec4 feet[2]; // 낙수가 때리는 줄의 가운데와 반폭
uniform vec4 jets[2]; // 그 줄의 방향(x, z), 흰 물이 퍼지는 거리, 때리는 자리의 앞뒤 반경
uniform bool sunk = false; // the lens is under the surface. d_water.gd keeps it
varying vec3 world;
varying float crest;
varying vec4 note; // d_water.gd의 CUSTOM1. 그쪽 물가까지의 반폭, 흰 물, 0, 지울 몫

void vertex() {
    crest = CUSTOM0.x;
    note = CUSTOM1;
    world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
    // 얕은 물은 멀리서 바닥과 깊이 값이 같아진다. 다른 물길과 같이 거리에 비례해 눈 쪽으로 당긴다. 화면의 자리는 그대로다.
    VERTEX += (vec4((CAMERA_POSITION_WORLD - world) * .0008, 0.) * MODEL_MATRIX).xyz;
}

void fragment() {
    // From inside the water the back of the sheet is left open, or it lies over the walker
    // and the falls like a lid. d_deep.gdshader draws what is seen there. Half a degree short
    // of level still counts as the back. A far pool would flash there as a white thread.
    if (sunk) {
        vec3 eye = CAMERA_POSITION_WORLD-world;
        vec3 rise = normalize(cross(dFdx(world),dFdy(world)));
        if (dot(eye,rise)*sign(rise.y) < .009*length(eye)) { discard; }
    }
    float d = length(VERTEX);
    vec3 eye = CAMERA_POSITION_WORLD - world;
    float across = UV.x / .96 * note.x;
    vec2 course = vec2(across * .92 / pow(max(note.x / 1.7, 1.), .72), UV.y);
    float shore = note.x - abs(across);
    WaterInk ink = stream_ink(world, eye, course, UV2.x, UV2.y, shore, note.x, note.y, 0., 1.);
    for (int i = 0; i < 2; i++) {
        receiving_pool(pools[i], feet[i], jets[i], world, TIME, ink.tooth, ink.wave, ink.paint, ink.foam);
    }
    vec3 paint = mix(ink.paint, SS_FOAM, clamp(ink.foam, 0., 1.));
    float alpha = max(ink.cover, clamp(ink.foam, 0., 1.) * smoothstep(.0, .06, shore)) * smoothstep(.0, .030, UV2.x + .010 * ink.lap);
    alpha *= 1. - smoothstep(.30, .72, note.w + .26 * ink.wave + .16 * ink.tooth);
    if (crest > 0.) {
        // 마루로 감기는 물. 낙수의 첫 칸과 같은 붓이다.
        float roll = clamp(crest + .52 * crest * (1. - crest) * ink.wave, 0., 1.);
        paint = mix(paint, yeoul_runnel(world, TIME), roll);
        alpha = mix(alpha, 1. - smoothstep(.90, 1., abs(UV.x) + .10 * (1. - crest) * ink.tooth), roll);
    }
    vec4 veil = ss_veil(world, d);
    ALBEDO = mix(paint, veil.rgb, veil.a);
    if (alpha < .02) { discard; }
    ALPHA = alpha;
}
