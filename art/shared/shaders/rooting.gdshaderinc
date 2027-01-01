// 나무 밑동을 땅의 모양대로 앉힌다. 줄기 밑과 뿌리는 평지에 선 꼴로 만들어 두었다. 낮은 점마다 평지에서 잰 자리와 높이를 실제 땅에서
// 다시 짚으므로, 비탈에서도 줄기 밑은 땅속에서 끝나고 뿌리는 땅의 겉을 따라간다. 위로 갈수록 옅어져 심은 자리, 키, 수관은 그대로다.
uniform sampler2D root_land : filter_nearest, repeat_disable; // 나무가 딛는 땅의 높이 격자(m). rooting.gd가 적는다
uniform vec3 root_grid; // 그 격자의 첫 점과 칸(m). 칸이 0이면 평지에 선 꼴로 둔다
varying float root_rise; // 땅에서 잰 높이(m). root_follow()가 돌려준다
const float ROOT_SOIL = .10;  // 평지에 심은 나무의 원점에서 땅까지(m)
const float ROOT_TOP = 1.4;   // 그물에서 이보다 높은 점은 움직이지 않는다
const float ROOT_CLIMB = .9;  // 비탈 위쪽으로 따라 오르는 한계. 그보다 높은 땅에는 뿌리가 파고든다
const float ROOT_DIVE = 2.5;  // 뿌리의 끝을 흙 속으로 더 내리는 깊이. 그 자리의 굵기(반지름)에 견준다
const float ROOT_BEND = .8;   // 땅이 기울기 1만큼 아래로 꺾인 등을 넘은 뿌리를 낮추는 깊이. 굵기에 견준다

// 땅의 높이와 1 m 갈 때 오르는 높이. ground.gd의 height()와 같은 삼각형이고 격자 밖은 가장자리를 잇는다.
vec3 root_soil(vec2 at) {
    ivec2 last = textureSize(root_land, 0) - 1;
    vec2 g = clamp((at - root_grid.xy) / root_grid.z, vec2(0.), vec2(last));
    ivec2 i = min(ivec2(g), last - 1);
    vec2 f = g - vec2(i);
    float a = texelFetch(root_land, i, 0).r;
    float b = texelFetch(root_land, i + ivec2(1, 0), 0).r;
    float c = texelFetch(root_land, i + ivec2(0, 1), 0).r;
    float d = texelFetch(root_land, i + ivec2(1, 1), 0).r;
    vec2 rise = vec2(d - c, d - b);
    if (abs(a - d) <= abs(b - c)) {
        rise = f.x >= f.y ? vec2(b - a, d - b) : vec2(d - c, c - a);
    } else if (f.x + f.y <= 1.) {
        rise = vec2(b - a, c - a);
    } else {
        a = b + c - d;
    }
    return vec3(a + dot(rise, f), rise / root_grid.z);
}

// xy: 평지에서 축과 arm만큼 떨어진 점이 땅 위에서 설 자리. 45도보다 급한 내리막은 내려간 높이로 길이를 세므로
// 벼랑 끝의 밑동도 제 길이보다 늘어지지 않고 벼랑에 붙는다. 격자 밖으로는 나가지 않는다.
// z, w: 축에서 거기까지 땅 위로 나오지도 위로 꺾이지도 않는 선의 높이와 끝 기울기. 묻힌 점을 이 선 밑에 두면 점 사이의 면도 묻힌다.
// soil: 그 자리의 땅(root_soil). bend: 축에서 거기까지 땅이 아래로 꺾인 기울기의 합.
vec4 root_path(vec2 at, vec2 arm, float pace, out vec3 soil, out float bend) {
    float left = length(arm);
    vec2 way = arm / max(left, .001);
    soil = root_soil(at);
    bend = 0.;
    float low = soil.x;
    float fall = 1e3; // 한 걸음에 그 선이 오르는 높이. 앞 걸음보다 커지지 않는다
    for (int k = 0; k < 9 && left > 0.; k++) {
        vec3 next = root_soil(at + way * pace);
        float cost = max(pace, soil.x - next.x);
        float go = min(1., left / cost);
        fall = min(fall, next.x - low);
        low += fall * go;
        at += way * pace * go;
        if (go < 1.) next = root_soil(at);
        // 걸음 앞뒤의 기울기를 걸음의 평균 기울기에 견주어, 걸음 사이에 든 등도 센다. 1 cm가 안 되는 걸음으로는 기울기를 재지 못한다.
        float rise = (next.x - soil.x) / (pace * go);
        if (pace * go > .01) bend += max(dot(soil.yz, way) - rise, 0.) + max(rise - dot(next.yz, way), 0.);
        left -= cost;
        soil = next;
    }
    at = clamp(at, root_grid.xy, root_grid.xy + vec2(textureSize(root_land, 0) - 1) * root_grid.z);
    return vec4(at, low, fall / pace);
}

// girth: 이 점이 든 줄기나 뿌리의 굵기. 밑동의 줄기가 1이고 뿌리는 끝으로 갈수록 0이다. unit: 굵기 1의 반지름(m)
float root_follow(inout vec3 at, inout vec3 face, float girth, float unit, mat4 pose) {
    if (at.y >= ROOT_TOP) return ROOT_TOP;
    float root = 1. - smoothstep(.72, .93, girth); // 줄기는 0, 뿌리는 1
    // 뿌리는 고리가 반쯤 묻힌 데부터 고리째 더 가파르게 내린다. 윗등은 그대로 드러나고, 끝은 뾰족하게 가늘어지기 전에 흙 속으로 든다.
    float wide = girth * unit;
    float core = at.y - face.y * wide - ROOT_SOIL; // 땅에서 잰 고리 한가운데의 높이
    at.y -= ROOT_DIVE * wide * root * (1. - smoothstep(-1.2 * wide, -.2 * wide + .001, core));
    if (root_grid.z <= 0.) return ROOT_TOP;
    mat3 turn = mat3(pose);
    mat3 back = inverse(turn);
    float size = length(turn[1]);
    float limb = root * smoothstep(.25, .55, length(at.xz)); // 줄기에서 벗어난 뿌리는 1. 낮은 데에서 땅을 온전히 따른다
    float low = 1. - smoothstep(.3 * limb, mix(ROOT_TOP, .7, limb), at.y);
    vec3 spot = turn * at;
    float high = spot.y - ROOT_SOIL;
    float seen = smoothstep(-.2, -.05, high); // 깊이 묻힌 점은 0, 땅 위와 바로 밑은 1
    // 줄기와 뿌리 모두 겉의 점마다 제 자리의 땅을 짚어 평지에서와 같은 높이에 선다. 평지에서 묻힌 데는 비탈에서도 묻힌다.
    // 다만 낮은 뿌리가 등 너머에서 다시 나오면 줄기에서 떨어진 조각으로 보이므로, 등을 넘은 뿌리는 꺾인 만큼 낮춘다.
    vec3 soil;
    float bend;
    vec4 path = root_path(pose[3].xz, spot.xz, .25 * size, soil, bend);
    float land = min(soil.x, pose[3].y + ROOT_SOIL + ROOT_CLIMB * size) - ROOT_BEND * wide * limb * size * bend;
    vec3 up = normalize(vec3(-soil.y, 1., -soil.z));
    vec3 to = vec3(path.x, land, path.y) + high * normalize(mix(vec3(0., 1., 0.), up, clamp(-8. * high, 0., 1.)));
    // 깊이 묻힌 점은 root_path()의 선 밑에 제 깊이대로 둔다. 내리막이 급할수록 축 쪽으로 당긴다.
    float dip = min(path.w, 0.);
    float pull = min(length(path.xy - pose[3].xz), high * dip / sqrt(1. + dip * dip));
    vec2 deep = path.xy - spot.xz / max(length(spot.xz), .001) * pull;
    to = mix(vec3(deep.x, min(path.z, land) + high, deep.y), to, seen);
    if (high < 0.) to.y = min(to.y, root_soil(to.xz).x + high); // 옮긴 자리의 땅이 더 낮아도 제 깊이를 지킨다
    at = mix(at, back * (to - pose[3].xyz), low);
    // 뿌리의 법선은 땅이 기운 만큼 기울인다. 묶음(MultiMesh)의 법선은 turn을 그대로 곱해 그리므로 그 방향에서 기울이고 되돌린다.
    vec3 lit = turn * face;
    lit.xz -= limb * low * lit.y * soil.yz;
    face = back * lit;
    return high;
}

// 땅에 닿는 데의 먹. 발치 한 뼘을 땅의 접지 음영과 같은 빛깔로 가라앉힌다. bark_는 wood.gdshader의 bark와 겹치지 않게 둔 이름이다.
vec3 root_shade(vec3 bark_, float rise, float rough) {
    return bark_ * mix(vec3(.46, .52, .66), vec3(1.), smoothstep(-.02, .26, rise + rough));
}
