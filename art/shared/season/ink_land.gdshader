// 산, 벼랑, 큰 바위, 지은 것의 먹선. ink.gd가 지면, 벽, 바위, 건축 부품, 경계 밖의 산마다 같은 그물을 한 장 더 건다.
// Open cliff sheets have no back face at a cut. Let the near side of the
// expanded shell reach across that edge as well. Depth rejects the interior.
// The ink is thin, not opaque, so mist, rain and dusk behind it stay what they are.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#define SS_BACK
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool boulder = false;
uniform float stroke_scale = 1.; // 붓의 굵기에 곱하는 몫. 홍예의 갓돌처럼 가는 붓으로 그을 조각에만 준다.
uniform vec2 more = vec2(0.); // 먹을 더 싣는 몫. x는 가까이, y는 멀리. ink.gd가 조각의 종류마다 정한다.
// 한 물체의 몸. 지은 것은 부품이 몇이든 한 채의 상자를 함께 쓴다. ink.gd가 재어 적는다.
uniform mat4 whole = mat4(1.); // 세계 → 몸을 감싼 상자를 -1~1로 본 칸
// 상자를 위에서 본 그림. 칸마다 제 몸이 선 높이로 r은 1-아래, g는 위다. 흰색이면 상자를 다 채운 몸이다.
// 굽은 벼랑이나 처마가 넓은 집은 상자가 헐거워 그 안에 딴 물체가 든다. 상자 안이라도 제 몸이 없는 자리면 배경이다.
uniform sampler2D plan : hint_default_white,filter_linear,repeat_disable;
uniform float fold = 0.;       // 한 몸으로 치는 깊이의 한도(m). 0이면 몸을 따지지 않는다(지면과 먼 산)
uniform float girth = 1000.;   // 몸의 가장 긴 변(m). 작은 것은 두르지 않는다
uniform vec2 room = vec2(2.,.035); // 몸 뒤가 이만큼은 비어야 긋는다. x는 눈앞에서(m), y는 1 m 멀어질 때마다 더하는 몫
#include "res://art/shared/season/sansu.gdshaderinc"
varying vec3 at;
varying float lean;

void vertex(){
    at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    vec3 n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    vec3 seen=(VIEW_MATRIX*vec4(at,1.)).xyz;
    float metres=length(seen);
    // 누운 풀밭과 둔덕의 등은 가까이서 두르지 않는다. 멀어져 산이 되면 가는 선이 돌아온다.
    lean=1.-smoothstep(.55,.90,n.y)*mix(1.,.30,smoothstep(20.,120.,metres));
    // 볕을 등진 쪽은 붓을 누르고 볕 드는 쪽은 든다.
    lean*=mix(1.12,.86,smoothstep(-.10,.60,dot(n,SS_SUN)));
    POSITION=ss_swell(PROJECTION_MATRIX*vec4(seen,1.),mat3(VIEW_MATRIX)*n,1.7*ss_brush(metres)*stroke_scale+1.5,PROJECTION_MATRIX,VIEWPORT_SIZE);
    if(PROJECTION_MATRIX[3][3]!=0.||ss_big(girth)<=0.)POSITION=vec4(2.,2.,2.,1.);
}

void fragment(){
    float metres=length(VERTEX);
    float near_face=1.-smoothstep(14.,55.,metres);
    if(FRONT_FACING && near_face<=0.)discard;
    // A rounded rock should keep its crown against the next hillside,
    // even when that crown is flat enough to carry moss.
    float pressure=(boulder?max(lean,.86*near_face):lean)*ss_big(girth);
    if(pressure<=.001)discard;
    // 화면에서 바로 뒤에 칠해진 것이 제 몸을 벗어난 자리인지 먼저 본다. 물체의 안쪽은 여기서 다 떨어져 나가
    // 붓의 결도 고리도 세지 않는다.
    float own=-VERTEX.z;
    float gap=room.x+room.y*metres;
    float here=ss_deep(SCREEN_UV,PROJECTION_MATRIX);
    if(here-own<=gap)discard;
    float past=own;
    if(fold>0.){
        vec3 eye=INV_VIEW_MATRIX[3].xyz;
        vec3 spot=(whole*vec4(mix(eye,at,here/own),1.)).xyz*.5+.5; // 배경으로 칠해진 자리
        vec2 level=textureLod(plan,spot.xz,0.).rg;
        float mine=step(1.-level.r,spot.y)*step(spot.y,level.g);
        past+=min(own*(ss_past_box(eye,at,whole)-1.),fold*mine);
        if(here-past<=gap)discard;
    }
    // 눈앞의 땅은 가파른 턱만 긋는다. 걷는 풀밭의 등까지 힘을 주면 발밑에 테가 선다.
    float fore=ss_fore(metres);
    if(fold<=0.)pressure*=mix(1.,smoothstep(.25,.75,lean),smoothstep(0.,.5,fore));
    float width=ss_brush(metres)*stroke_scale*ss_touch(at,metres)*pressure;
    float ink=ss_meok_at(SCREEN_UV,VIEWPORT_SIZE,own,past,width,gap,.5+.10*metres,0.,PROJECTION_MATRIX,here);
    if(ink<.03)discard;
    ALBEDO=ss_sumi(metres);
    float weight=ss_load(metres)*(1.+mix(more.x,more.y,smoothstep(40.,80.,metres)));
    // 앞면은 뒷면 위에 덧칠하는 묽은 겹이다. 한 장으로 열린 벼랑은 이 한 겹뿐이라 눈앞에서는 묽히지 않는다.
    if(FRONT_FACING)weight*=mix(.68,1.,fore)*near_face;
    // 누른 자리에는 먹이 1을 넘게 고이므로 다 곱한 뒤에 위를 막는다.
    // 새벽의 원경 감쇠와 가는 선의 감쇠가 겹쳐도 먹 농도는 0에서 멈춘다.
    ALPHA=clamp(ink*weight*ss_near_gain(SS_ROCK_INK,metres),0.,.92);
}
