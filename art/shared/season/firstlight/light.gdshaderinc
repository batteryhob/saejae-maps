// 1스테이지(A–C)의 달밤, 미명, 새벽. 게임의 붓질과 물감은 그대로 두고 빛, 그늘, 공기만 시각에 맞춰 바꾼다.
// 셰이더가 sansu.gdshaderinc를 부르는 자리에 대신 놓고, 빈 줄을 하나 두고 swap.gdshaderinc를 부른다(turn.gd).
// 한낮의 볕 색과 그늘 색이 다 나온 다음 한 식으로 물들이므로 풀과 땅처럼 이어지던 색은 밤에도 이어진다.
#ifndef SS_FIRSTLIGHT
#define SS_FIRSTLIGHT
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/firstlight/hour.gdshaderinc"

const vec3 FL_LUM = vec3(.30,.55,.15);
uniform vec4 fl_fires[4]; // 모닥불과 기도굴 촛불의 자리(m). w는 켜져 있으면 1, 굴 속의 촛불이면 2
uniform vec4 fl_den = vec4(0.,-9999.,0.,0.); // 그 굴의 자리(m)와 방위(라디안). 입구는 제 -z 2.5 m에 있다(grotto/)

// 물감이 품은 온기. 마른 풀, 솔 줄기, 흙에서 1이다. 달빛 아래서도 이것을 남겨 푸른 눈과 갈라 준다.
float fl_ochre(vec3 c_){
    return smoothstep(.02,.34,c_.r-c_.b);
}
// 빛을 받은 자리. 달빛은 색을 조금 덜어 은빛으로 묶고, 미명은 보랏빛에 잠기고, 새벽 볕은 물감 위에 금빛을 얹는다.
vec3 fl_lit(vec3 c_){
    vec3 own_=c_*fl_three(vec3(.545,.630,.820),vec3(.700,.700,.815),vec3(1.040,.925,.765));
    own_*=mix(vec3(1.),fl_three(vec3(1.150,.985,.750),vec3(1.040,.985,.910),vec3(1.)),fl_ochre(c_));
    vec3 one_=dot(c_,FL_LUM)*fl_three(vec3(.500,.640,.900),vec3(.660,.700,.870),vec3(1.040,.920,.740));
    return min(mix(own_,one_,fl_one(.20,.24,.06))+fl_three(vec3(.012,.020,.044),vec3(.020,.018,.034),vec3(.040,.018,.002)),vec3(1.,.985,.980));
}
// 그늘. 검게 닫지 않는다. 밤에도 눈은 쪽빛, 솔잎은 짙은 청록, 길은 흙빛으로 갈린다.
vec3 fl_shade(vec3 c_){
    vec3 own_=c_*fl_three(vec3(.360,.425,.625),vec3(.740,.715,.815),vec3(.880,.815,.925));
    own_*=mix(vec3(1.),fl_three(vec3(1.220,.970,.780),vec3(1.050,.985,.910),vec3(1.)),fl_ochre(c_));
    vec3 one_=dot(c_,FL_LUM)*fl_three(vec3(.290,.420,.760),vec3(.640,.700,.900),vec3(.800,.800,.980));
    return mix(own_,one_,fl_one(.20,.20,.14))+fl_three(vec3(.014,.024,.054),vec3(.020,.022,.040),vec3(.034,.016,.030));
}
// 굴 속의 촛불이 그 자리에 닿는 몫. 굴 안에는 다 들고, 밖에는 입구를 지나는 부채꼴로만 깔린다. 바위 겉은 어둡다.
float fl_mouth(vec3 at_,vec3 from_){
    vec2 way_=vec2(cos(fl_den.w),sin(fl_den.w));
    vec3 a_=from_-fl_den.xyz;
    vec3 b_=at_-fl_den.xyz;
    a_.xz=vec2(a_.x*way_.x-a_.z*way_.y,a_.x*way_.y+a_.z*way_.x);
    b_.xz=vec2(b_.x*way_.x-b_.z*way_.y,b_.x*way_.y+b_.z*way_.x);
    float inside_=smoothstep(-2.65,-2.25,b_.z);
    vec2 gate_=mix(a_.xy,b_.xy,clamp((a_.z+2.45)/max(a_.z-b_.z,.001),0.,1.));
    vec2 rim_=mix(vec2(1.75,2.75),vec2(2.05,3.10),inside_);
    return (1.-smoothstep(rim_.x-mix(.65,.25,inside_),rim_.x,abs(gate_.x)))*(1.-smoothstep(rim_.y-mix(.75,.20,inside_),rim_.y,gate_.y));
}
// 불빛이 드는 몫. 불 곁은 다 물들고 9 m에서 붓끝이 갈라지며 사라진다. 날이 밝으면 옅어진다.
float fl_hearth(vec3 at_){
    float near_=0.;
    for(int i_=0;i_<4;i_++){
        float reach_=min(fl_fires[i_].w,1.)*(1.-distance(at_,fl_fires[i_].xyz)/9.);
        if(reach_>0.&&fl_fires[i_].w>1.5)reach_*=fl_mouth(at_,fl_fires[i_].xyz);
        near_=max(near_,reach_);
    }
    if(near_<=0.)return 0.;
    near_+=.34*(textureLod(paper,at_.xz*.071+.13*at_.y,2.).r-.57)*smoothstep(0.,.2,near_);
    near_+=.018*sin(TIME*6.1)*sin(TIME*2.3+at_.x*.4);
    return smoothstep(.04,.80,near_)*fl_one(1.,.72,.34);
}

// ss_veil과 같은 두께의 공기와 물안개. 색만 그 시각의 하늘을 따른다. open_은 산 그늘 밖이면 1이다.
// vale의 A는 그 자리에서 빛이 비로소 닿는 높이(m)다(dawn.gd). 그림자 지도가 끝나는 26–42 m 밖을 이것이 잇는다.
vec4 fl_veil(vec3 at_,float metres_,vec3 lens_,out float open_){
    vec4 g_=textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.);
    open_=mix(1.,smoothstep(-3.,3.,at_.y-g_.a),smoothstep(26.,42.,metres_));
    float stir_=clamp((textureLod(paper,at_.xz*.0027+vec2(.31,.17),5.).r-.57)*8.,-1.,1.);
    float h_=at_.y-g_.r+7.*stir_;
    float waist_=clamp(.56*g_.g,12.,64.);
    float low_=(.66*smoothstep(32.,128.,metres_)+.12*smoothstep(170.,420.,metres_))
        *(1.-smoothstep(.05*waist_,waist_,h_))*smoothstep(8.,28.,g_.g);
    low_*=fl_one(.80,1.,1.);
    float air_=.76*(1.-exp(-max(metres_-26.,0.)/290.));
    air_*=1.-.16*smoothstep(24.,90.,h_);
    float toward_=fl_toward(at_-lens_);
    vec3 far_=mix(fl_three(vec3(.140,.225,.460),vec3(.350,.445,.690),vec3(.590,.665,.850)),fl_low(toward_),
        max(smoothstep(120.,620.,metres_),.45*toward_*fl_one(0.,1.,1.)));
    vec3 mist_=fl_three(mix(vec3(.290,.410,.690),vec3(.380,.505,.765),toward_),
        mix(vec3(.620,.675,.850),vec3(.900,.790,.770),toward_),
        mix(vec3(.900,.860,.885),vec3(1.,.890,.730),toward_));
    float a_=1.-(1.-air_)*(1.-low_);
    return vec4((far_*air_*(1.-low_)+mist_*low_)/max(a_,.0001),a_);
}
// 그늘 위에 얹어 보일 빛. 태양과 달은 화면 값으로 바뀐 뒤에 더해지므로 그 역이다. dark_는 부른 자리의 변수에 남아
// EMISSION이 된다. face_: 그 면이 빛을 보는 정도 -1..1
vec3 fl_ray(vec3 lit_,inout vec3 dark_,float face_,vec3 at_,vec3 lens_){
    float open_;
    vec4 air_=fl_veil(at_,length(at_-lens_),lens_,open_);
    vec3 cool_=fl_shade(dark_);
    vec3 warm_=mix(cool_,max(fl_lit(lit_),cool_),smoothstep(-.12,.36,face_));
    // 해 뜨기 전에는 온 하늘이 빛이라 드리운 그늘이 반쯤 풀린다. 형태를 세우는 면의 농담은 남는다.
    cool_=mix(cool_,warm_,fl_one(0.,.5,0.));
    warm_=mix(cool_,warm_,open_);
    float fire_=fl_hearth(at_);
    if(fire_>0.){
        cool_=mix(cool_,lit_*vec3(.930,.610,.330)+vec3(.050,.018,.010),fire_);
        warm_=mix(warm_,min(lit_*vec3(1.080,.830,.520)+vec3(.060,.026,.010),vec3(1.)),fire_);
    }
    dark_=mix(cool_,air_.rgb,air_.a);
    vec3 d_=clamp(mix(warm_,air_.rgb,air_.a)-dark_,vec3(0.),vec3(1.));
    return d_*(d_*(d_*.3053+.6822)+.0125)/.195;
}

// ---- 빛을 받지 않는 재질. 다 그린 색을 fragment() 끝에서 물들인다. ----
// 물. 눕혀 볼수록 하늘을 돌려준다. 흰 물살은 가장 밝게 남아 폭포가 밤에도 길잡이가 된다.
vec3 fl_water(vec3 c_,vec3 at_,vec3 lens_){
    vec3 way_=lens_-at_;
    float metres_=max(length(way_),.01);
    float open_;
    vec4 air_=fl_veil(at_,metres_,lens_,open_);
    float sheer_=1.-clamp(abs(way_.y)/metres_,0.,1.);
    float foam_=smoothstep(.72,.94,min(c_.r,c_.g));
    vec3 own_=mix(fl_shade(c_),fl_lit(c_),mix(.46,.92,foam_)*mix(.60,1.,open_));
    own_=mix(own_,fl_low(fl_toward(-way_)),(.08+.30*sheer_*sheer_*sheer_)*(1.-.80*foam_));
    float fire_=fl_hearth(at_);
    own_=mix(own_,c_*vec3(1.,.74,.44)+vec3(.040,.015,.0),.70*fire_);
    return mix(own_,air_.rgb,air_.a);
}
// 물보라
vec3 fl_vapour(vec3 c_){
    return mix(fl_shade(c_),fl_lit(c_),.70);
}
// 먼 산. 한낮의 하늘빛 산을 그 시각의 산빛으로 옮긴다. 발치의 안개는 하늘빛에 풀린다.
vec3 fl_far(vec3 c_,vec3 at_,vec3 lens_){
    float toward_=fl_toward(at_-lens_);
    float l_=dot(c_,FL_LUM);
    vec3 deep_=fl_three(vec3(.105,.175,.385),vec3(.300,.390,.640),vec3(.480,.560,.790));
    vec3 pale_=mix(fl_three(vec3(.350,.470,.750),vec3(.660,.690,.840),vec3(.930,.860,.870)),fl_low(toward_),fl_one(.25,.45,.55));
    return mix(deep_,pale_,smoothstep(.48,.99,l_));
}
// 먹선. 한낮의 먼 먹은 밤 산보다 밝다. 시각에 맞춰 짙은 쪽빛으로 되돌린다.
vec3 fl_sumi(float metres_){
    return mix(fl_three(vec3(.060,.105,.250),vec3(.170,.240,.430),vec3(.300,.350,.530)),
        fl_three(vec3(.030,.055,.130),vec3(.060,.100,.195),vec3(.090,.125,.225)),exp(-metres_/110.));
}
#endif
