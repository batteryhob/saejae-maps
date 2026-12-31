// 폭포 발치의 흰 포말. 자리는 surf.gd가 놓는다. 둥근 덩이 셋을 겹친 붓 자국 한 장이 물에서 부풀었다 꺼진다. 덩이가 겹치는 골과 등에만
// 짧은 먹 곡선을 긋고 둘레를 두르지 않는다. 그늘은 아래쪽에 옅은 쪽빛으로 한 번 앉힌다.
//
// 수면은 깊이를 적으므로, 제자리에 두면 아랫자락이 물에 잘려 도로 가로금이 된다. 낮은 눈에는 발치 앞의 수면이 지평선처럼 가로지르므로 더욱
// 그렇다. 화면의 자리는 그대로 두고 깊이만 눈 쪽으로 당겨 수면 앞에 칠한다. 바위와 사람 뒤에 있는지는 당기기 전의 깊이로 따로 잰다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform sampler2D page_depth : hint_depth_texture, filter_nearest, repeat_disable;
#include "res://art/d/fall/sight.gdshaderinc"
#include "res://art/shared/hydro/sansu_water.gdshaderinc"

varying flat vec2 span;     // 반너비와 반높이, m
varying flat float thick;   // 피고 꺼지는 때의 짙기
varying flat vec4 dice;
varying flat float stretch; // 당기기 전의 거리 / 당긴 거리
varying flat float level;   // 소의 수면

void vertex() {
    float clock = TIME / CUSTOM0.z + CUSTOM0.w * 17.;
    float age = fract(clock);
    level = VERTEX.y;
    dice = fract(vec4(17.31, 31.77, 53.13, 71.93) * CUSTOM0.w + floor(clock) * vec4(.618, .755, .431, .287));
    float swell = sin(PI * pow(age, .66));
    span = UV2 * vec2(.84 + .30 * age, .50 + .58 * swell) * (.86 + .28 * dice.w);
    thick = smoothstep(.0, .15, age) * (1. - smoothstep(.70, 1., age));
    vec3 p = VERTEX + vec3(CUSTOM0.x, 0., CUSTOM0.y) * (1. - pow(1. - age, 1.6));
    p.y += .46 * span.y; // 아래 귀퉁이는 수면 앞으로 걸친다
    vec3 eye = CAMERA_POSITION_WORLD;
    vec3 look = eye - p;
    float far = length(look);
    look /= max(far, .001);
    vec3 side = normalize(vec3(look.z, .0001, -look.x));
    p += side * UV.x * span.x + cross(look, side) * UV.y * span.y;
    float near = max(far - min(.55 * far, 16.), .001);
    stretch = far / near;
    VERTEX = eye + (p - eye) / stretch;
}

float wash(vec2 at, float lod, float gain) {
    return clamp((textureLod(paper, at, lod).r - .57) * gain, -1., 1.);
}

void fragment() {
    vec3 eye = CAMERA_POSITION_WORLD;
    vec3 at = eye + ((INV_VIEW_MATRIX * vec4(VERTEX, 1.)).xyz - eye) * stretch;
    float metres = length(VERTEX) * stretch;
    vec2 m = UV * span;
    vec2 pixel = fwidth(m);
    float broad = wash(m * vec2(.19, .25) + dice.xy * 3., 3., 6.);
    float hair = ss_tide(m * vec2(.55, .72) + dice.yz * 5.);
    vec2 q = UV + vec2(.05, .04) * broad;

    // 덩이 셋. 가운데 것이 높고 위는 둥글고 아래는 눌려 있다.
    vec3 lobe[3];
    lobe[0] = vec3(-.48 + .20 * dice.x, -.28 + .20 * dice.y, .36 + .10 * dice.z);
    lobe[1] = vec3(-.06 + .22 * dice.y, -.02 + .22 * dice.z, .44 + .10 * dice.x);
    lobe[2] = vec3(.46 - .20 * dice.z, -.26 + .22 * dice.w, .34 + .12 * dice.y);
    float form = -1.;
    float next = -1.;
    vec2 own = vec2(0.);
    float size = 1.;
    float pick = 0.;
    for (int i = 0; i < 3; i++) {
        vec2 o = q - lobe[i].xy;
        float f = lobe[i].z - length(vec2(o.x, o.y > 0. ? o.y : 1.5 * o.y));
        if (f > form) { next = form; form = f; own = o; size = lobe[i].z; pick = dice[i]; }
        else if (f > next) { next = f; }
    }
    float cover = smoothstep(-.012, .030, form + .045 * broad + .050 * hair);

    // 볕은 위에서 든다. 덩이마다 아랫배와 뒤의 덩이에 가린 골에 옅은 쪽빛을 한 번 놓는다.
    float lit = smoothstep(-.60, .25, own.y / size + .40 * broad + .22 * hair) * (1. - .45 * (1. - smoothstep(.0, .11, form - next)));
    vec3 paint = mix(vec3(.665, .850, .905), SS_FOAM, lit);
    // 먹은 덩이마다 한 획이다. 옆구리에서 일어나 등을 넘고 안으로 말려 들며 가늘어진다. 멀어도 획은 한 화소 남짓을 지키고, 덩이가 너무
    // 작아지면 걷힌다.
    float line = max(.60 * pixel.y, .009) / span.y;
    vec2 roll = vec2(pick > .5 ? own.x : -own.x, own.y > 0. ? own.y : 1.5 * own.y) / size;
    float along = (2.5 + .7 * pick - atan(roll.y, roll.x)) / 4.;
    float press = 1. - abs(2.2 * along - .8);
    float curl = (1. - smoothstep(.9 * line, 2.2 * line, abs(length(roll) - .90 + .50 * along * along) * size + .5 * line * (1. - press)))
        * smoothstep(.0, .06, along) * (1. - smoothstep(.72, .92, along)) * step(.22, fract(7.31 * pick + .37 * dice.w));
    paint = mix(paint, vec3(.330, .520, .610), .72 * curl * (1. - smoothstep(.07, .16, pixel.y / span.y)));

    // 바위, 땅, 사람에 가리는지는 제 깊이로 잰다. 다만 수면 아래로 걸친 자락을 발치 앞의 얕은 바닥이 가리면 도로 가로금이 된다. 소의
    // 수면보다 낮은 바닥은 물 밑이므로 가리지 않는 것으로 친다. 눈앞의 것은 사람이라 그대로 가린다.
    float behind = PROJECTION_MATRIX[3][2] / (textureLod(page_depth, SCREEN_UV, 0.).r * 2. - 1. + PROJECTION_MATRIX[2][2]);
    float deep = -VERTEX.z * stretch;
    bool drowned = at.y < level && behind > 7. && eye.y + (at.y - eye.y) * behind / deep < level + .10;
    if (!drowned) { cover *= smoothstep(.0, clamp(.35 * span.y, .06, .5), behind - deep); }
    // 걷는 이의 둘레와 눈앞에서는 걷힌다.
    cover *= mix(1., smoothstep(.6, 2.4, length(at.xz - yeoul_focus.xz)), .75);
    cover *= smoothstep(.8, 2.6, metres) * (.10 + .90 * yeoul_visible(eye, at));

    vec4 air = ss_veil(at, metres);
    ALBEDO = mix(paint, air.rgb, .65 * air.a);
#ifdef SS_MONSOON
    ALBEDO = mon_fall(ALBEDO, at, eye);
#endif
    float alpha = .96 * cover * thick;
    if (alpha < .02) { discard; }
    ALPHA = alpha;
}
