// 4스테이지(J–L)의 해질녘. 게임의 붓질과 물감은 그대로 두고 햇빛, 그늘, 공기만 바꾼다.
// C에서 먼저 시험한 tools/woodland/weather/sunset의 식을 본편으로 옮겼다. 그 시험과 다른 것은 셋이다.
//   그늘은 보라가 아니라 남색이다. 해는 J와 L이 열리는 서쪽에 선다. 산 그늘은 짐작하지 않고 dusk.gd가
//   실제 지면에서 재어 vale의 A에 적은 높이로 가른다.
//
// 셰이더가 sansu.gdshaderinc를 부르는 자리에 대신 놓고, 그 다음 줄에서 swap.gdshaderinc를 부르면
// ss_veil과 ss_direct가 아래 식으로 돈다. 한낮의 볕 색과 그늘 색이 다 나온 다음 한 식으로 물들이므로,
// 풀과 땅처럼 한낮에 이어지던 색은 해질녘에도 이어진다. 태양은 그늘 위에 더해지기만 한다.
#ifndef SS_DUSK
#define SS_DUSK
#include "res://art/shared/season/sansu.gdshaderinc"

// 방위 254도, 고도 30도. dusk.gd의 SUN과 같은 값이다. 늦가을 새재의 해는 256~245도로 진다(docs/autumn/j.md).
const vec3 DUSK_SUN = vec3(-.8325,.5000,.2387);
const vec2 DUSK_WAY = vec2(-.9613,.2756);
const vec3 DUSK_LUM = vec3(.30,.55,.15);

// 1이면 해를 마주 본다. 공기와 얇은 잎이 그쪽에서 금빛으로 뜬다.
float dusk_toward(vec3 way_){
    return pow(clamp(dot(normalize(way_.xz+vec2(.0001)),DUSK_WAY),0.,1.),8.);
}
// 원화 12의 풀밭은 올리브빛이다. 봄의 석록을 제 밝기의 황록으로 돌리되 농담은 그대로 둔다. 땅과 풀잎이
// 같은 식을 쓰므로 둘은 이어진다. 흰 꽃과 밀짚은 녹색이 아니라 거의 움직이지 않는다. ripe_는 마른 붓질의 몫.
vec3 dusk_olive(vec3 c_,float ripe_,float take_){
    return mix(c_,dot(c_,DUSK_LUM)*mix(vec3(.965,1.075,.545),vec3(1.090,1.030,.500),ripe_),take_*smoothstep(-.02,.12,c_.g-c_.r));
}
// 볕. 마른 풀과 바위에는 금빛을 얹고 녹색은 황록으로 남긴다. 땅과 풀잎이 같은 식을 쓴다.
// 낮은 해는 누운 땅을 스칠 뿐이므로 조금 낮춰 둔다. 가장 밝은 금빛은 억새와 잎 가장자리의 몫이다.
vec3 dusk_gild(vec3 c_,float toward_){
    float leaf_=smoothstep(-.02,.14,c_.g-c_.r);
    // 원화의 초지는 노을에도 풀빛이다. 금빛은 마른 풀 쪽에만 남기고 잎 쪽은 노랑으로 넘기지 않는다.
    // 마른 풀도 주황이 아니라 밀짚빛에서 멈춘다.
    vec3 g_=c_*mix(vec3(.985,.895,.740),vec3(.930,.880,.720),leaf_)+mix(vec3(.040,.032,.018),vec3(.032,.020,.014),leaf_);
    return min(g_*(1.+.07*toward_),vec3(1.,.955,.850));
}
// 그늘. 밝은 땅과 바위에는 남색 먹이 앉고 짙은 잎은 제 초록을 지킨다. keep_는 수관에서만 1이다.
vec3 dusk_cool(vec3 c_,float keep_){
    float l_=dot(c_,DUSK_LUM);
    float pale_=smoothstep(.20,.42,l_)*(1.-.75*keep_);
    // 흙길과 마른 풀은 그늘에서 붉게 죽지 않고 푸른 잿빛으로 가라앉아, 짙은 풀 사이의 밝은 줄로 남는다.
    float clay_=smoothstep(.02,.14,c_.r-c_.g)*(1.-keep_);
    vec3 own_=c_*mix(vec3(.94,.92,.95),vec3(.80,.76,.96),pale_)*(1.+.14*clay_);
    // 솔잎의 밑색은 쪽빛이다. 그대로 식히면 남색으로 죽으므로 파랑을 던다.
    own_.b*=1.-.28*keep_*smoothstep(-.02,.09,c_.b-c_.g);
    return mix(own_,l_*vec3(.56,.70,1.10)+vec3(.016,.022,.052),mix(mix(.16,.44,pale_),.62,clay_));
}
// 암벽의 네 단계. tone_은 게임의 준법이 정한 밝기다.
vec3 dusk_cliff(float tone_,vec3 a_,vec3 b_,vec3 c_,vec3 d_){
    vec3 m_=mix(a_,b_,smoothstep(.10,.38,tone_));
    m_=mix(m_,c_,smoothstep(.36,.64,tone_));
    return mix(m_,d_,smoothstep(.66,.94,tone_));
}
// 하늘 가까운 산. 해 쪽에 선 먼 산은 0에서 1로 노을을 머금고, 해에서 멀어질수록 남빛에 남는다.
float dusk_glow(vec3 at_,float metres_,vec3 lens_){
    float near_=dot(normalize(at_.xz-lens_.xz+vec2(.0001)),DUSK_WAY);
    return smoothstep(.62,.97,near_)*smoothstep(40.,105.,metres_);
}
// 산 그늘. vale의 A는 그 자리에서 해가 비로소 보이는 높이(m)다. 그 아래는 서산 그늘에 잠기고 볕은
// 산의 어깨 위에 남는다. 그림자 지도는 44 m까지이므로 가까이서는 그쪽에 맡기고 그 밖을 이것이 잇는다.
float dusk_lee(vec3 at_){
    return smoothstep(-3.,3.,at_.y-textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.).a);
}
float dusk_open(vec3 at_,float metres_){
    return mix(1.,dusk_lee(at_),smoothstep(26.,42.,metres_));
}
// 해를 마주 보고 먼 절벽을 볼 때, 앞면과 턱은 산이 해를 가린다. 그림자 지도가 닿지 않는 거리라 그대로
// 두면 비스듬한 모서리만 볕을 받아 실선으로 뜬다. look_은 면이 눈을 보는 정도다.
float dusk_behind(vec3 at_,float metres_,vec3 lens_,float look_){
    float against_=smoothstep(.55,.90,dot(normalize(at_.xz-lens_.xz+vec2(.0001)),DUSK_WAY));
    return 1.-against_*smoothstep(36.,50.,metres_)*(1.-smoothstep(.16,.46,look_));
}
// ss_veil과 같은 두께의 공기와 물안개. 먼 산은 남빛으로 연해지고 해 쪽 골에는 살구빛이 고인다.
vec4 dusk_veil(vec3 at_,float metres_,vec3 lens_){
    vec4 g_=textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.);
    float stir_=clamp((textureLod(paper,at_.xz*.0027+vec2(.31,.17),5.).r-.57)*8.,-1.,1.);
    float h_=at_.y-g_.r+7.*stir_;
    float waist_=clamp(.56*g_.g,12.,64.);
    float low_=(.62*smoothstep(32.,128.,metres_)+.12*smoothstep(170.,420.,metres_))
        *(1.-smoothstep(.05*waist_,waist_,h_))*smoothstep(8.,28.,g_.g);
    float air_=.74*(1.-exp(-max(metres_-26.,0.)/290.));
    air_*=1.-.16*smoothstep(24.,90.,h_);
    float toward_=dusk_toward(at_-lens_);
    vec3 far_=mix(vec3(.355,.430,.640),vec3(.585,.610,.780),smoothstep(120.,620.,metres_));
    far_=mix(far_,vec3(.985,.735,.530),.70*toward_);
    vec3 mist_=mix(vec3(.585,.650,.830),vec3(1.,.815,.600),toward_);
    float a_=1.-(1.-air_)*(1.-low_);
    return vec4((far_*air_*(1.-low_)+mist_*low_)/max(a_,.0001),a_);
}
// 물. 볕을 받지 않는 재질이라 그림자 지도를 모른다. 한낮의 물빛을 다 그린 다음 여기서 한 번에 물들인다.
// 눕혀 볼수록 하늘을 돌려주므로 해 쪽 물은 살구빛, 돌아선 물은 남빛이 된다. 흰 물살은 가장 밝게 남는다.
vec3 dusk_water(vec3 c_,vec3 at_,vec3 lens_){
    vec3 way_=lens_-at_;
    float metres_=max(length(way_),.01);
    float toward_=dusk_toward(-way_);
    float sheer_=1.-clamp(abs(way_.y)/metres_,0.,1.);
    vec3 own_=mix(c_*vec3(.47,.58,.78)+vec3(.020,.024,.060),c_*vec3(.83,.80,.76)+vec3(.050,.030,.020),.70*dusk_lee(at_));
    vec3 sky_=mix(vec3(.520,.570,.780),vec3(1.,.780,.540),toward_);
    float foam_=smoothstep(.80,.96,min(c_.r,c_.g));
    own_=mix(own_,sky_,(.16+.46*sheer_*sheer_*sheer_)*(1.-.6*foam_));
    vec4 air_=dusk_veil(at_,metres_,lens_);
    return mix(own_,air_.rgb,air_.a);
}
// 그늘 base_ 위에 얹어 want_로 보이게 하는 볕. 태양은 화면 값으로 바뀐 뒤에 더해지므로 그 역이다.
vec3 dusk_add(vec3 want_,vec3 base_){
    vec3 d_=clamp(want_-base_,vec3(0.),vec3(1.));
    return d_*(d_*(d_*.3053+.6822)+.0125)/.195;
}
// 역광. 해를 등진 덩어리도 가장자리 한 겹은 금빛으로 뜬다.
// face_: 그 면이 해를 보는 정도 -1..1. edge_: 눈에서 본 가장자리 0..1.
float dusk_rim(float face_,float edge_,float toward_,float metres_){
    return edge_*smoothstep(-.60,.10,face_)*(.30+.50*toward_)*(1.-smoothstep(46.,96.,metres_));
}

// 그늘진 수관도 해 쪽 층의 윗가장자리는 넘어온 볕을 조금 머금는다.
vec3 dusk_shadow(vec3 dark_,float keep_,float face_,float edge_,float toward_,float metres_){
    float caught_=edge_*smoothstep(-.25,.25,face_)*(.30+.50*toward_)*(1.-smoothstep(46.,96.,metres_));
    return mix(dusk_cool(dark_,keep_),vec3(.740,.730,.280),.32*keep_*caught_);
}
vec3 dusk_base(vec3 dark_,float keep_,float face_,float edge_,vec3 at_,vec3 lens_){
    float metres_=length(at_-lens_);
    vec4 air_=dusk_veil(at_,metres_,lens_);
    return mix(dusk_shadow(dark_,keep_,face_,edge_,dusk_toward(at_-lens_),metres_),air_.rgb,air_.a);
}
vec3 dusk_ray(vec3 lit_,vec3 dark_,float keep_,float face_,float edge_,vec3 at_,vec3 lens_){
    float metres_=length(at_-lens_);
    float toward_=dusk_toward(at_-lens_);
    vec3 cool_=dusk_shadow(dark_,keep_,face_,edge_,toward_,metres_);
    vec3 warm_=mix(cool_,dusk_gild(lit_,toward_),smoothstep(-.12,.36,face_));
    warm_=mix(warm_,max(warm_,vec3(1.,.820,.500)),dusk_rim(face_,edge_,toward_,metres_));
    warm_=mix(cool_,warm_,dusk_open(at_,metres_));
    vec4 air_=dusk_veil(at_,metres_,lens_);
    return dusk_add(mix(warm_,air_.rgb,air_.a),mix(cool_,air_.rgb,air_.a));
}
#endif
