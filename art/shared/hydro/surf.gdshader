// 폭포 발치의 흰 포말. 자리는 surf.gd가 놓는다. 마른 붓을 한 번 눌러 뗀 자국 한 장이 물에서 튀었다 부서진다. 심은 희게 수면에 붙고 위와 양
// 끝은 붓결째 갈라져, 그 사이로 뒤의 젖은 바위와 물이 비친다. 둘레를 두르지 않는다. 밑동과 마른 골에만 옅은 쪽빛과 묽은 먹을 놓는다.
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
varying flat vec2 way;      // 붓이 나간 쪽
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
    // 높이 튀는 장은 밀려 나가는 쪽으로 획을 세우고, 납작한 장은 수면을 따라 눕힌다.
    float stand = smoothstep(.20, .75, UV2.y / UV2.x);
    float lean = dot(CUSTOM0.xy, side.xz) / max(length(CUSTOM0.xy), .001) + 1.3 * (dice.x - .5);
    way = normalize(vec2(mix(dice.y > .5 ? 1. : -1., lean, stand), .10 + stand));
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
    float broad = wash(m * vec2(.40, .55) + dice.yz * 5., 3.5, 7.);
    // 한지의 결을 획의 쪽으로 돌려 읽는다. 한 단계 또렷하게 읽어야 갈라진 붓끝이 뭉개지지 않는다.
    vec2 run = vec2(dot(m, vec2(way.y, -way.x)), dot(m, way));
    float hair = clamp((texture(paper, ss_nib(run * vec2(.95, 1.55)) + dice.xy * 3., -1.).r - .57) * 4.1, -1., 1.);

    // 수면에서 위아래로, 가운데에서 양 끝으로 갈수록 붓이 마른다. 꺼질 때도 옅어지기 전에 먼저 부서진다.
    float rise = UV.y + .46;
    float ends = 1. - UV.x * UV.x;
    float dry = rise > 0. ? rise / max(1.46 * ends * (.70 + .30 * broad), .02) : -rise / max(.54 * ends * (.75 + .25 * broad), .02);
    float cover = smoothstep(.0, .16, .93 - 1.45 * dry + .95 * hair - .7 * (1. - thick) - .6 * smoothstep(.7, 1., abs(UV.y)));

    // 볕은 위에서 든다. 밑동과 붓이 마른 골에 옅은 쪽빛을, 그 가장 깊은 데에 묽은 먹을 놓는다.
    vec3 paint = mix(SS_FOAM, vec3(.560, .800, .870), .80 * smoothstep(-.25, .45, .25 * broad - hair - .55 * rise));
    paint = mix(paint, vec3(.235, .440, .555), .60 * smoothstep(.42, .70, -hair) * smoothstep(-.9, .1, -rise));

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
    float alpha = .96 * cover * smoothstep(.0, .35, thick);
    if (alpha < .02) { discard; }
    ALPHA = alpha;
}
