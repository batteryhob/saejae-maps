// 물에 잠긴 카메라가 보는 물속. 소에 선 사람을 올려다볼 때만 summer.gd가 수면의 재질 뒤에 잇는다. 같은 그물을 한 번은 물밑 바닥에, 한 번은
// 수면의 뒤에 놓고, 빛이 물을 지나온 거리만큼 옥빛을 입힌다. 가까운 사람은 비치고 먼 바닥과 수면은 물빛에 잠긴다.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, depth_draw_never;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
#include "res://art/d/fall/sight.gdshaderinc"
#include "res://art/shared/hydro/sansu_water.gdshaderinc"
uniform float cold = 0.;
uniform vec4 pools[4];
uniform bool bed = false;
varying vec3 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
    float pull = .0;
    if (bed) {
        VERTEX.y -= max(UV2.x, 0.);
        world.y -= max(UV2.x, 0.);
        pull = .15; // 그물의 칸 사이에서 솟은 바닥보다 앞에 둔다. 화면의 자리는 그대로다.
    }
    VERTEX += (vec4((CAMERA_POSITION_WORLD - world) * pull, 0.) * MODEL_MATRIX).xyz;
}

void fragment() {
    float d = distance(CAMERA_POSITION_WORLD, world);
    if ((bed && UV2.x < .0) || (!bed && CAMERA_POSITION_WORLD.y > world.y)) { discard; }
    float ripple = ss_tide(world.xz * .13 + vec2(.011, .017) * TIME);
    float boil = 0.;
    for (int i = 0; i < 4; i++) {
        if (pools[i].w > .0) { boil = max(boil, ss_bubbles(pools[i], world, ripple)); }
    }
    if (!bed) { boil *= yeoul_visible(CAMERA_POSITION_WORLD, world); }
    vec4 wash = ss_submerged(world, d, cold, bed, boil);
    ALBEDO = wash.rgb;
    ALPHA = wash.a;
}
