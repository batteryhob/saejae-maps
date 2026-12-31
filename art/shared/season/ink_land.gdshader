// 산과 벼랑의 먹선. ink.gd가 지면, 벽, 큰 바위, 경계 밖의 산마다 같은 그물을 한 장 더 건다.
// Open cliff sheets have no back face at a cut. Let the near side of the
// expanded shell reach across that edge as well. Depth rejects the interior.
// The ink is thin, not opaque, so mist, rain and dusk behind it stay what they are.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#define SS_BACK
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool boulder = false;
uniform float stroke_scale = 1.;
uniform vec2 more = vec2(0.); // 먹을 더 싣는 몫. x는 가까이, y는 멀리. ink.gd가 조각의 종류마다 정한다.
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
    if(PROJECTION_MATRIX[3][3]!=0.)POSITION=vec4(2.,2.,2.,1.);
}

void fragment(){
    float metres=length(VERTEX);
    float near_face=1.-smoothstep(14.,55.,metres);
    if(FRONT_FACING && near_face<=0.)discard;
    // A rounded rock should keep its crown against the next hillside,
    // even when that crown is flat enough to carry moss.
    float pressure=boulder?max(lean,.86*near_face):lean;
    if(pressure<=.001)discard;
    // Reject the interior of a near face before sampling brush noise.
    // Contacts with the soil should still be below this depth gap.
    float gap=mix(.30+.045*metres,.055+.016*metres,near_face);
    float here=ss_deep(SCREEN_UV,PROJECTION_MATRIX);
    if(here+VERTEX.z<=gap)discard;
    float hand=ss_touch(at,metres);
    float width=ss_brush(metres)*stroke_scale*mix(hand,max(hand,.69),near_face)*pressure;
    float ink=ss_meok_at(SCREEN_UV,VIEWPORT_SIZE,-VERTEX.z,width,gap,.5+.10*metres,0.,PROJECTION_MATRIX,here);
    if(ink<.03)discard;
    ALBEDO=ss_sumi(metres);
    float weight=ss_load(metres)*(1.+mix(more.x,more.y,smoothstep(40.,80.,metres)));
    if(FRONT_FACING)weight*=.68*near_face;
    // 새벽의 원경 감쇠와 가는 선의 감쇠가 겹쳐도 먹 농도는 0에서 멈춘다.
    ALPHA=ink*clamp(weight*ss_near_gain(SS_ROCK_INK,metres),0.,.92);
}
