// 가늘고 살짝 비스듬한 비. 세계에 고정된 빗줄기를 카메라 둘레의 상자 안에서만 되풀이해 그린다.
// 걸으면 비 사이를 지나가고 시점을 돌려도 빗줄기가 따라 돌지 않는다. 깊이는 읽기만 한다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 box = vec3(30.,24.,30.);
uniform vec3 pace = vec3(1.95,-9.4,-.50);     // m/s
uniform float exposure = .062;                // 줄기 하나가 담는 시간, s
uniform float strength = .46;
uniform float pixels = 1.15;                  // 가장 가는 폭
uniform float lead = 10.;                     // 상자를 시선 앞으로 미는 거리, m
uniform vec2 span = vec2(1.1,17.);            // 그리는 거리의 처음과 끝, m
uniform vec3 traveller = vec3(0.,-999.,0.);
varying float tone;

void vertex(){
    vec3 seed=MODEL_MATRIX[3].xyz;
    vec3 eye=CAMERA_POSITION_WORLD;
    vec3 heart=eye-INV_VIEW_MATRIX[2].xyz*lead;
    vec3 v=pace*(.86+.28*INSTANCE_CUSTOM.x);
    vec3 root=heart+mod(seed*box+v*TIME-heart+.5*box,box)-.5*box;
    vec3 way=normalize(v);
    vec3 look=root-eye;
    float far_=length(look);
    vec3 side=normalize(cross(way,look)+vec3(.00001,0.,0.));
    float px=2.*far_/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y);
    float len=length(v)*exposure*(.7+.6*INSTANCE_CUSTOM.y);
    VERTEX=root+way*len*(UV.y-.5)+side*(UV.x-.5)*max(.005,pixels*px)-seed;
    tone=strength*(.50+.50*INSTANCE_CUSTOM.z);
    tone*=smoothstep(span.x,2.2*span.x,far_)*(1.-smoothstep(.70*span.y,span.y,far_));
    // 눈과 인물 사이는 비워 윤곽을 지킨다.
    vec3 arm=traveller+vec3(0.,.95,0.)-eye;
    float t=clamp(dot(look,arm)/max(dot(arm,arm),.001),0.,1.);
    tone*=mix(.20,1.,smoothstep(.35,1.05,length((look-arm*t)*vec3(1.,.55,1.))));
}
void fragment(){
    ALBEDO=vec3(.900,.948,.976);
    ALPHA=tone*smoothstep(0.,.34,UV.y)*(1.-smoothstep(.74,1.,UV.y));
}
