// G–I 폭포의 물안개와 튀는 방울. 자리와 갈 길은 vapour.gd가 놓고, 여기서는 피고 풀리는 때와 붓, 바람을 맡는다.
//
// 한 장은 눈이 있는 자리를 보고 선다. 화면을 보고 서지 않으므로 카메라를 제자리에서 돌려도 모양이 그대로고, 붓 자국은 장에 붙어 간다.
// 빛나는 것도 테도 없다. 가장 짙은 데서도 뒤가 비치고, 폭포의 흰빛보다 늘 어둡다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform sampler2D page_depth : hint_depth_texture, filter_nearest, repeat_disable;
#include "res://art/d/fall/sight.gdshaderinc"
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/wind.gdshaderinc"
#ifdef SS_MONSOON
#define DAY weather
#else
const vec4 DAY = vec4(.9, 0., 0., 0.);
#endif

// 장의 갈래. vapour.gd의 순서와 같다
const int FOAM = 0;  // 포말에서 이는 것
const int BLOOM = 1; // 흰 물줄기 양옆으로 피는 것
const int DRIFT = 2; // 물길을 따라 낮게 흐르는 것
const int SKIM = 3;  // 수면에 누운 엷은 것
const int DROP = 4;  // 튀는 방울
const float LOB = 8.; // vapour.gd의 LOB

uniform vec4 feet[4]; // 낙수가 닿는 줄의 가운데와 반폭. 물길의 재질과 같은 값이다
uniform vec4 jets[4]; // 그 줄의 방향(x, z)

varying flat int kind;
varying flat int own;     // 몇째 폭포에서 핀 것인가
varying flat float age;   // 0 막 핀 때, 1 다 풀린 때
varying flat float thick; // 이 장이 가장 짙을 때의 짙기에 때와 거리를 곱한 것
varying flat float hand;  // 물줄기의 어느 쪽인가. 오른쪽 1, 왼쪽 -1
varying flat vec2 span;   // 반너비와 반높이, m
varying flat vec4 dice;
varying flat float level; // 발밑의 수면이나 땅의 높이
varying flat float near_foam; // 포말에 가까운 몫

vec4 roll(float seed, float turn) {
    return fract(vec4(17.31, 31.77, 53.13, 71.93) * seed + turn * vec4(.618, .755, .431, .287));
}

void vertex() {
    own = int(CUSTOM1.w + .5) >> 3;
    kind = int(CUSTOM1.w + .5) & 7;
    hand = COLOR.b > .5 ? 1. : -1.;
    near_foam = COLOR.a;
    vec2 out_ = COLOR.rg * 2. - 1.;
    vec3 eye = CAMERA_POSITION_WORLD;
    float rain = DAY.y;
    float clock = TIME / CUSTOM1.y + CUSTOM1.x * 17.;
    age = fract(clock);
    dice = roll(CUSTOM1.x, floor(clock));
    level = VERTEX.y + CUSTOM0.w;
    span = UV2;
    vec3 p = VERTEX;
    if (kind == SKIM) {
        age = .5;
        thick = CUSTOM1.z;
    } else if (kind == DROP) {
        // 물이 때린 자리에서 부챗살로 튀는 방울. 나가는 쪽으로 더 난다.
        float flight = CUSTOM1.y;
        float t = age * flight;
        p += CUSTOM0.xyz * t - vec3(0., 4.905 * t * t, 0.);
        thick = CUSTOM1.z * min(1., 5. * (1. - age));
        vec3 look = normalize(eye - p);
        vec3 side = normalize(vec3(look.z, .0001, -look.x));
        vec3 pace = CUSTOM0.xyz - vec3(0., 9.81 * t, 0.);
        p += side * UV.x * UV2.x + (.8 * cross(look, side) + .13 * pace) * UV.y * UV2.x;
    } else {
        // 필 때 빠르고 갈수록 느려진다. 낮게 흐르는 것은 물과 함께 고르게 간다.
        p += CUSTOM0.xyz * (kind == DRIFT ? age : 1. - pow(1. - age, 1.8));
        // 솟았다가 제 무게로 도로 내려앉는다. 굵은 비는 덜 솟게 누른다.
        p.y += LOB * abs(COLOR.b * 2. - 1.) * (1. - .25 * rain) * sin(PI * pow(age, .62));
        // 풀과 비를 미는 바람과 같은 쪽으로 밀린다(monsoon.gd의 pace). 벼랑으로 부는 몫은 벽을 타고 옆으로 돈다.
        vec2 wind = SW_WAY * mix(.57, 2.39, rain);
        wind -= out_ * min(dot(wind, out_), 0.);
        float carry = kind == FOAM ? .06 : (kind == BLOOM ? .10 + .16 * age : .08);
        p.xz += wind * carry * age * CUSTOM1.y * (1. + .3 * sin(.37 * TIME + 6. * CUSTOM1.x));
        // 풀릴수록 옆으로 퍼지고 납작해진다.
        float grow = .50 + .65 * smoothstep(0., .5, age);
        span *= kind == DRIFT ? vec2(.80 + .35 * age) : grow * vec2(1. + .45 * age, 1.12 - .42 * age);
        span *= vec2(1. + .22 * rain, 1. - .14 * rain) * (.85 + .3 * dice.w);
        vec3 look = eye - p;
        float far = length(look);
        look /= max(far, .001);
        vec3 side = normalize(vec3(look.z, .0001, -look.x));
        thick = CUSTOM1.z * smoothstep(0., kind == DRIFT ? .20 : .16, age) * (1. - smoothstep(.60, 1., age));
        // 눈앞의 것은 걷는다. 다 걷힌 장은 접어 칠하지 않는다.
        thick *= smoothstep(.45 * span.x + .6, 1.25 * span.x + 3.2, far);
        if (thick < .004) { span = vec2(0.); }
        p += side * UV.x * span.x + cross(look, side) * UV.y * span.y;
    }
    VERTEX = p;
}

// 이 자리 바로 뒤에 흰 물줄기가 서 있는 몫. 눈에서 이 자리를 지난 빛이 물줄기의 면에 닿는 데를 잰다.
float before_fall(vec3 eye, vec3 at, float torn) {
    vec2 side = jets[own].xy;
    vec2 out_ = vec2(-side.y, side.x);
    vec2 way = at.xz - eye.xz;
    float to = dot(feet[own].xz - eye.xz, out_);
    float pace = dot(way, out_);
    if (abs(pace) < .0001) { return 0.; }
    float t = to / pace;
    float off = abs(dot(eye.xz + way * t - feet[own].xz, side)) / feet[own].w;
    return smoothstep(.95, 1.07, t) * (1. - smoothstep(.50, 1.30, off + .30 * torn));
}

float wash(vec2 at, float lod, float gain) {
    return clamp((textureLod(paper, at, lod).r - .57) * gain, -1., 1.);
}
// 둥근 덩이를 이어 붙인 거리. 안쪽이 양수다
float puff(vec2 q, vec2 at, float r) {
    return r - length(q - at);
}
float join(float a, float b, float k) {
    float h = clamp(.5 + .5 * (a - b) / k, 0., 1.);
    return mix(b, a, h) + k * h * (1. - h);
}

void fragment() {
    vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.)).xyz;
    float metres = length(VERTEX);
    float show = yeoul_visible(CAMERA_POSITION_WORLD, at);
    float cover = 0.;
    float lit = 0.;
    float torn = 0.; // 붓 자국. 두 빛깔이 만나는 데를 이것으로 뜯는다
    if (kind == DROP) {
        float r = length(UV * vec2(1. + .45 * UV.y, 1.));
        cover = 1. - smoothstep(.45, .85, r);
        lit = 1.;
    } else {
        if (kind == SKIM) {
            // UV는 물길을 가로지른 자리와 흘러온 거리(m)다. 결이 물과 함께 내려간다.
            vec2 m = UV;
            float slow = wash(vec2(m.x * .050, m.y * .018 - .0085 * TIME) + .3 * UV2.y, 4., 8.);
            float fine = wash(vec2(m.x * .150, m.y * .040 - .021 * TIME) + .7 * UV2.y, 2.5, 5.);
            torn = fine;
            cover = smoothstep(-.25, .95, .72 * slow + .42 * fine) * UV2.x;
            // 낮은 눈에는 겹쳐 짙고 위에서 내려다보면 엷다.
            vec3 look = normalize(CAMERA_POSITION_WORLD - at);
            cover *= 1. - exp(-.17 / max(abs(look.y), .02));
            cover *= smoothstep(1.5, 6., metres);
            lit = .35 + .3 * fine;
        } else {
            vec2 q = UV;
            vec2 m = q * span;
            // 피면서 바깥으로 천천히 말린다.
            float turn = hand * (kind == DRIFT ? .05 : .34) * (age - .3);
            q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * q;
            vec2 spot = dice.xy * 3. + vec2(.05 * hand * age, -.02 * age);
            float broad = wash(m * vec2(.040, .055) + spot, 4., 8.);
            float tuft = wash(m * vec2(.095, .130) + spot.yx, 3., 6.);
            float hair = wash(m * vec2(.17, .23) + spot * 1.7, 0., 4.5);
            torn = .6 * tuft + .4 * broad;
            float form;
            if (kind == DRIFT) {
                // 길게 누운 붓질. 양 끝이 가늘고 등이 고르지 않다.
                float ends = pow(max(0., 1. - q.x * q.x), 1.4);
                form = .66 * ends * (.75 + .45 * broad) - abs(q.y + .12) * (q.y > -.12 ? .72 : 1.);
                form += (.20 * tuft + .08 * hair) * ends;
            } else {
                form = puff(q, vec2(0., -.16), .52);
                form = join(form, puff(q, vec2(-.36 + .16 * dice.x, -.05 + .2 * dice.y), .27 + .09 * dice.z), .16);
                form = join(form, puff(q, vec2(.38 - .16 * dice.y, -.02 + .2 * dice.z), .25 + .09 * dice.x), .16);
                form = join(form, puff(q, vec2(.24 * dice.w - .12, .26), .24 + .08 * dice.y), .16);
                form += .15 * broad + .11 * tuft + .06 * hair;
            }
            // 다 풀릴 즈음에는 붓 자국 사이로 한지가 먼저 드러난다.
            form -= .34 * smoothstep(.45, 1., age) * (1. - .5 * tuft);
            // 덩이는 등이 또렷하고, 깔린 것은 가장자리 없이 번진다.
            cover = kind == DRIFT ? .84 * smoothstep(-.06, .44, form) + .16 * smoothstep(.03, .14, form) : .76 * smoothstep(-.03, .30, form) + .24 * smoothstep(.02, .11, form);
            cover *= (1. - smoothstep(.80, .99, abs(UV.x))) * (1. - smoothstep(.80, .99, abs(UV.y)));
            lit = smoothstep(-.55, .60, q.y + .45 * tuft + .25 * hair);
        }
        // 바위와 땅에 스민다. 물은 깊이 그림에 없으므로 수면은 높이로 안다.
        float behind = PROJECTION_MATRIX[3][2] / (textureLod(page_depth, SCREEN_UV, 0.).r * 2. - 1. + PROJECTION_MATRIX[2][2]);
        float soft = kind == SKIM ? .30 : clamp(.30 * span.y, .20, 1.0);
        cover *= smoothstep(0., soft, behind + VERTEX.z);
        if (kind != SKIM) { cover *= smoothstep(-.02, .30 * span.y, at.y - level); }
        // 걷는 이의 둘레에서는 갈라져 발과 길이 보인다.
        vec2 gap = at.xz - yeoul_focus.xz;
        cover *= mix(1., smoothstep(.6, 2.6, length(gap)), .72);
        cover *= .10 + .90 * show;
    }
    // 흰 물줄기 앞에서는 엷어지고 물빛에 가까워진다. 낙수는 어디서 보아도 희다.
    float bright = before_fall(CAMERA_POSITION_WORLD, at, torn);
    if (kind != FOAM && kind != DROP) { cover *= 1. - .55 * bright; }
#ifdef SS_MONSOON
    vec3 white = mix(mon_low(), vec3(.925, .950, .960), .66);
    vec3 grey = mix(mon_low(), white, .50);
    vec4 air = mon_veil(at, metres);
#else
    vec3 white = vec3(.90, .94, .96);
    vec3 grey = vec3(.76, .84, .88);
    vec4 air = ss_veil(at, metres);
#endif
    vec3 paint = mix(grey, white, clamp(near_foam * (.45 + .55 * lit) + .22 * lit * (1. - near_foam), 0., 1.));
    paint *= mix(.88, 1., lit);
    paint = mix(paint, vec3(.938, .958, .967), .80 * bright);
    ALBEDO = mix(paint, air.rgb, .6 * air.a);
    ALPHA = clamp(cover * thick, 0., 1.);
}
