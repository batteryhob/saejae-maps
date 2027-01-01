// 송곳니재. 바위와 같은 한지에 푸른 먹을 깔고 그 위에 밝은 새벽 안개를 가로로 푼다.
// 붓결을 골짜기에 고정해 카메라를 돌려도 그 자리를 지킨다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform sampler2D page_depth : hint_depth_texture,filter_nearest,repeat_disable;
#include "res://art/shared/season/sansu.gdshaderinc"
uniform vec4 bank;
uniform float width;
uniform float opening = 0.0;

float wash(vec2 at, float lod, float gain) {
    return clamp((textureLod(paper, at, lod).r - .57) * gain, -1., 1.);
}

void fragment() {
    // 붓의 위치는 문턱 가운데를 원점으로 한 m. 앞의 낮은 안개가 더 빠르게 흐른다.
    vec2 p = (UV - .5) * vec2(width * 1.42, -bank.z);
    float t = TIME * (.23 + .035 * bank.y);
    float x = p.x - t;
    vec2 wind = vec2(x, p.y - .16 * sin(.91 * x + bank.y));
    float bloom = wash(wind * vec2(.027, .046) + .27 * bank.y, 4., 8.);
    float curl = wash(wind * vec2(.035, .128) - .14 * bank.y, 3., 6.);
    float hair = wash(wind * vec2(.068, .29) + .39 * bank.y, 1.5, 4.);
    float brush = .57 * bloom + .34 * curl + .09 * hair;
    float ridge = .14 * sin(.56 * x + bank.y) + .12 * sin(.85 * x - bank.y);
    float up = p.y * 2. / bank.z - ridge - .32 * brush;
    float cloud = 1. - smoothstep(-.30, .86, up);
    float wisp = 1. - smoothstep(.05, .34, abs(up - .38 - .11 * curl));
    float tone = mix(.62, .99, smoothstep(-.8, .68, up + .45 * brush + .28 * hair));
    ALBEDO = vec3(tone * .93, tone * .98, tone);

    // 바닥과 벼랑에 닿는 자리는 깊이를 읽어 적시고, 안개 안에 들어가면 눈앞의 겹부터 걷는다.
    float behind = PROJECTION_MATRIX[3][2] / (textureLod(page_depth, SCREEN_UV, 0.).r * 2. - 1. + PROJECTION_MATRIX[2][2]);
    float soft = smoothstep(0., .95, behind + VERTEX.z) * smoothstep(.8, 3.6, -VERTEX.z);
    float edge = smoothstep(0., .14, min(UV.x, 1. - UV.x)) * smoothstep(0., .14, min(UV.y, 1. - UV.y));
    float path = abs(p.x) / width + .045 * brush;
    // 주초 옆으로 갈수록 윗안개가 낮아진다. 벼랑에 네모난 경계가 남지 않게 한다.
    float height = bank.x + p.y;
    float shoulder = smoothstep(.7, 4.1, height);
    edge *= 1. - smoothstep(.34, .68, path + .18 * shoulder - .03 * curl);
    float clear = opening * (.48 + .63 * (1. - smoothstep(.26, .53, path)));
    // 가운데가 갈라진 뒤 주초 양옆의 잔안개까지 마저 걷는다.
    clear = mix(clear, 1., smoothstep(.78, 1., opening));
    ALPHA = bank.w * edge * soft * clamp(cloud + .24 * wisp + .09 * brush * cloud, 0., 1.) * max(0., 1. - clear);
}
