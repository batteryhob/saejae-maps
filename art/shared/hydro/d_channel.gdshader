// 너럭여울은 구워 둔 물가와 마루 좌표를 쓴다. 물빛과 붓질은 모든 계류에 공통이다.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
#include "res://art/shared/hydro/sansu_water.gdshaderinc"
#include "res://art/shared/hydro/current.gdshaderinc"
#include "res://art/d/fall/runnel.gdshaderinc"
uniform vec4 pools[2]; // baked impact centres and receiving widths
uniform bool sunk = false; // the lens is under the surface. d_water.gd keeps it
varying vec3 world;
varying float crest;

void vertex() {
    crest = CUSTOM0.x;
    world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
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
    float shore = (1. - abs(UV.x)) * 1.75;
    WaterInk ink = stream_ink(world, eye, vec2(1.65 * UV.x, UV.y), UV2.x, UV2.y, shore, crest, 0.);
    for (int i = 0; i < 2; i++) {
        receiving_pool(pools[i], world, TIME, ink.tooth, ink.wave, ink.paint, ink.foam);
    }
    vec3 paint = mix(ink.paint, SS_FOAM, clamp(ink.foam, 0., 1.));
    if (crest > 0.) {
        float roll = clamp(crest + .52 * crest * (1. - crest) * ink.wave, 0., 1.);
        paint = mix(paint, yeoul_runnel(world, TIME), roll);
    }
    vec4 veil = ss_veil(world, d);
    ALBEDO = mix(paint, veil.rgb, veil.a);
}
