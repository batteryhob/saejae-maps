// 5스테이지(M–O)의 한겨울. 해의 자리, 붓질, 먹선은 한낮 그대로 두고 눈에 되비친 흰 빛과 얼음만 더한다.
// 셰이더가 sansu.gdshaderinc를 부르는 자리에 대신 놓고, 그 다음 줄에서 swap.gdshaderinc를 부른다(turn.gd).
#ifndef SS_STILL
#define SS_STILL
#include "res://art/shared/season/sansu.gdshaderinc"
#ifdef STILL_LAND
#define STILL_GROUND
#endif
#include "res://art/shared/season/frost/heap.gdshaderinc"

const vec3 STILL_LUM = vec3(.30,.55,.15);
// 한겨울의 볕. SS_GLOW보다 희어 눈은 순백, 바위는 회갈색으로 선다.
const vec3 STILL_GLOW = vec3(1.230,1.200,1.120);
// 눈밭에 둘러싸인 볕은 희고 차다. 누른 기와 초록 기를 재질마다 정한 만큼 던다. 이미 푸른 먼 산은 그대로다.
vec3 still_pale(vec3 c_,float take_){
    float dyed_=smoothstep(.02,.24,max(c_.r,c_.g)-c_.b);
    return mix(c_,dot(c_,STILL_LUM)*vec3(.985,1.,1.050),take_*dyed_);
}
// 눈 사이로 비치는 땅과 바위. 덜 마른 풀빛은 볏짚으로, 볕 든 벼랑의 미색은 종이의 회백색으로, 먼 벽의 옥색은 청회색으로 돌린다.
vec3 still_ground(vec3 c_,float take_,float metres_,float rock_){
    float l_=dot(c_,STILL_LUM);
    vec3 turf_=mix(c_,l_*vec3(1.060,1.030,.760),.85*smoothstep(-.01,.09,c_.g-max(c_.r,c_.b)));
    float warm_=turf_.r-turf_.b;
    // 젖은 길의 갈색은 절반을 남긴다. 흰 골에 하나뿐인 따뜻한 빛이다.
    turf_=mix(turf_,l_*vec3(.885,.875,.865),.38*take_*smoothstep(.02,.18,warm_)*(1.-.55*smoothstep(.24,.36,warm_)));
    vec3 cliff_=mix(c_,l_*vec3(.955,.985,1.030),smoothstep(-.10,.03,c_.r-c_.b));
    c_=mix(turf_,cliff_,rock_);
    float jade_=smoothstep(.0,.05,c_.g-c_.r)*smoothstep(-.10,.02,c_.g-c_.b);
    return mix(c_,l_*vec3(.930,1.,1.110),smoothstep(60.,200.,metres_)*mix(.55,.85,jade_));
}
// 서리 앉은 마른 풀. 밀짚의 농담은 남기고 빛깔을 은회색으로 반쯤 돌린다.
vec3 still_rime(vec3 c_){
    float l_=dot(c_,STILL_LUM);
    return mix(c_,l_*vec3(.965,.970,.955)+vec3(.085,.090,.100),.70*smoothstep(-.02,.16,max(c_.r,c_.g)-c_.b));
}


// ---- 쌓인 눈 -----------------------------------------------------------------
// 원화 11. 볕 든 눈은 따뜻한 종이의 흰빛, 그늘은 채도를 던 청회색이다. 두께는 흰 덩이의 두 턱으로만 말한다.
const vec3 STILL_CAP = vec3(.985,.978,.955);
const vec3 STILL_HOLLOW = vec3(.590,.700,.815);
// 푸른 눈 그늘에서 채도만 던다. 밝기는 그대로다.
vec3 still_calm(vec3 c_,float take_){
    float blue_=smoothstep(.04,.30,c_.b-c_.r);
    return mix(c_,dot(c_,STILL_LUM)*vec3(.900,.985,1.115),take_*blue_);
}
// 바람을 맞는 정도, -1(등진 쪽)..1(맞는 쪽)
float still_face(vec3 nrm_){
    return clamp(-dot(nrm_.xz,SW_WAY),-1.,1.);
}
// 수관, 돌이 눈을 더 이거나 덜 이는 몫. 낮은 골에서는 꼭대기에만, 높은 마루에서는 어깨 아래까지 덮인다.
float still_load(vec3 at_,vec3 nrm_,float thin_,float thick_){
    float level_=still_level(at_);
    return mix(thin_,thick_,level_)+.10*level_*still_face(nrm_);
}
// 눈 덩이의 아래 턱. cover_가 끊기는 자리에 푸른 그늘을 두어 한 겹 두께를 세운다.
vec3 still_lip(vec3 cap_,float in_,float level_){
    return cap_*mix(vec3(1.),vec3(.660,.780,.885),mix(.35,.85,level_)*(1.-smoothstep(.0,1.,in_)));
}
// 물체 위로 솟은 눈. 위를 보는 면의 점만 세계의 위로 민다. thick_: m
vec3 still_raise(vec3 up_,mat4 pose_,float thick_){
    return inverse(mat3(pose_))*vec3(0.,thick_*smoothstep(.10,.80,up_.y),0.);
}

// ---- 얼음 --------------------------------------------------------------------
// 물이 섰던 자리를 그대로 굳힌 붓이다. 눈의 흰빛과 바위의 회색 사이에서 옥빛으로 갈려, 걷는 언 개울과 붙을 수
// 없는 빙벽이 멀리서도 읽힌다. 무늬는 모두 물길과 벽의 좌표에 붙어 있다.
const vec3 STILL_WELL = vec3(.225,.440,.640);
const vec3 STILL_ICE = vec3(.470,.715,.865);
const vec3 STILL_GLAZE = vec3(.735,.900,.965);
const vec3 STILL_WHITE = vec3(.978,.994,1.);
vec3 still_ramp(float v_){
    vec3 c_=mix(STILL_WELL,STILL_ICE,smoothstep(.10,.36,v_));
    c_=mix(c_,STILL_GLAZE,smoothstep(.40,.66,v_));
    return mix(c_,STILL_WHITE,smoothstep(.74,.95,v_));
}
#ifdef STILL_LAND
uniform sampler2D ice : hint_default_black,filter_linear,repeat_disable; // R 얼음의 몫, G 물길 가운데에서 옆으로(m), B 물길을 따라(m)
uniform vec4 ice_bounds = vec4(0.,0.,1.,1.);
uniform int rims = 0;   // 빙벽의 가장자리 꼭짓점 수. 0이면 땅이다. 벽의 그물은 UV에 벽 좌표 (u, y)를 싣는다
uniform vec2 rim[32];

// 얼음판. 여러모로 갈라진 조각의 모서리(x)와 조각마다 다른 농담(y). 금은 종이 위에서 굵기가 같고 멀어지면 붓을 거둔다.
vec2 still_plate(vec2 m_,vec2 mx_,vec2 my_,float size_){
    vec2 at_=m_/size_;
    vec2 cell_=floor(at_);
    float first_=9.;
    float second_=9.;
    float own_=.5;
    for(int z_=-1;z_<=1;z_++){
        for(int x_=-1;x_<=1;x_++){
            vec2 g_=cell_+vec2(float(x_),float(z_));
            vec2 h_=ss_hash(g_+71.);
            float r_=distance(at_,g_+.5+.86*(h_-.5));
            if(r_<first_){second_=first_;first_=r_;own_=h_.y;}else if(r_<second_){second_=r_;}
        }
    }
    vec2 step_=(abs(mx_)+abs(my_))/size_;
    float wide_=max(step_.x,step_.y);
    float edge_=(second_-first_)*.5;
    return vec2((1.-smoothstep(.003+.45*wide_,.009+1.25*wide_,edge_))*(1.-smoothstep(.06,.22,wide_)),own_);
}
// 언 개울. 속이 비치는 옥빛 얼음판이고, 조각마다 농담이 다르며 흰 금이 드문드문 지난다. 둑에서는 눈이 붓끝처럼
// 덮어 들어오고, 바람이 쓸다 남긴 눈가루가 비스듬히 눕는다. 둑 밑에는 푸른 그늘이 한 줄 든다.
float still_rink(vec3 at_,vec3 nrm_,float metres_,out vec3 c_,out float bank_){
    vec4 s_=texture(ice,(at_.xz-ice_bounds.xy)/ice_bounds.zw);
    c_=vec3(0.);
    bank_=0.;
    vec2 m_=s_.gb;
    vec2 mx_=dFdx(m_);
    vec2 my_=dFdy(m_);
    if(s_.r<.02)return 0.;
    float wash_=ss_wash(m_,mx_,my_,metres_,3.4);
    float pull_=ss_stroke(m_,mx_,my_,metres_,2.6);
    float slow_=clamp((textureLod(paper,.017*m_+.31,4.).r-.57)*8.,-1.,1.);
    float body_=s_.r+.19*wash_+.08*pull_;
    float cover_=smoothstep(.40,.47,body_)*smoothstep(.55,.80,nrm_.y);
    bank_=smoothstep(.20,.38,body_)*(1.-smoothstep(.42,.60,body_));

    vec2 big_=still_plate(m_,mx_,my_,3.6);
    vec2 small_=still_plate(m_*vec2(1.,.8)+vec2(3.1,7.7),mx_,my_,1.25);
    float deep_=smoothstep(.55,1.,s_.r);
    float v_=.60-.16*deep_+.24*(big_.y-.5)+.13*wash_+.10*pull_;
    c_=mix(vec3(.290,.500,.670),vec3(.465,.695,.845),smoothstep(.12,.42,v_));
    c_=mix(c_,vec3(.690,.855,.935),smoothstep(.46,.74,v_));
    c_=mix(c_,vec3(.880,.960,.985),smoothstep(.80,1.,v_));
    float line_=max(big_.x*smoothstep(-.75,-.15,slow_),.55*small_.x*smoothstep(.10,.60,slow_+.4*wash_));
    c_=mix(c_,vec3(.955,.990,1.),.80*line_);
    // 눈가루
    vec2 lean_=vec2(m_.x*.86+m_.y*.50,m_.y*.86-m_.x*.50);
    float sweep_=ss_stroke(lean_,vec2(mx_.x*.86+mx_.y*.50,mx_.y*.86-mx_.x*.50),vec2(my_.x*.86+my_.y*.50,my_.y*.86-my_.x*.50),metres_,3.2);
    float dust_=smoothstep(.20,.46,.55*sweep_+.45*slow_+.62*(.74-s_.r));
    c_=mix(c_,vec3(.945,.972,.995),.92*dust_);
    c_=mix(c_,c_*vec3(.66,.79,.90),.70*(1.-smoothstep(.46,.60,body_)));
    return cover_;
}
float still_inside(vec2 p_){
    float d_=1e6;
    float s_=-1.;
    int j_=rims-1;
    for(int i_=0;i_<rims;i_++){
        vec2 e_=rim[j_]-rim[i_];
        vec2 w_=p_-rim[i_];
        vec2 b_=w_-e_*clamp(dot(w_,e_)/dot(e_,e_),0.,1.);
        d_=min(d_,dot(b_,b_));
        bvec3 up_=bvec3(p_.y>=rim[i_].y,p_.y<rim[j_].y,e_.x*w_.y>e_.y*w_.x);
        if(all(up_)||!any(up_))s_=-s_;
        j_=i_;
    }
    return s_*sqrt(d_);
}
// 빙벽. 언 물이 턱마다 함께 흘러 굵은 기둥이 되고, 턱 끝에서 크고 작은 고드름으로 끊긴다. 턱의 선은 벽을 따라
// 완만하게 굽고 그 밑은 그늘진 속얼음이다. glaze_: 얼음 둘레까지 푸르게 언 바위의 몫. 붙을 수 없는 면의 넓이와 같다.
const float STILL_TIER = 7.6;
// 멀리서 본 빙벽의 결. 두세 미터 굵기의 획이 벽을 타고 길게 내린다. 종이가 아니라 벽에 맞춘 크기라 한 폭에 대여섯 줄이 선다.
float still_run(vec2 m_,vec2 mx_,vec2 my_,vec2 size_){
    return clamp((textureGrad(paper,ss_nib(m_*size_),ss_nib(mx_*size_),ss_nib(my_*size_)).r-.57)*5.,-1.,1.);
}
float still_fall(vec2 m_,vec3 nrm_,float metres_,out vec3 c_,out float glaze_){
    vec2 mx_=dFdx(m_);
    vec2 my_=dFdy(m_);
    vec2 span_=abs(mx_)+abs(my_);
    float rim_=still_inside(m_);
    float broad_=ss_stroke(m_,mx_,my_,metres_,4.6);
    float pull_=ss_stroke(m_+vec2(3.7,1.9),mx_,my_,metres_,1.7);
    float bend_=clamp((textureLod(paper,vec2(.011,.0065)*m_+.17,5.).r-.57)*8.,-1.,1.);
    float sag_=clamp((textureLod(paper,vec2(.021,.0043)*m_+vec2(.53,.29),4.).r-.57)*7.,-1.,1.);

    float lane_=(m_.x+.42*bend_+.05*broad_)/.74;
    float own_=floor(lane_);
    float x_=fract(lane_)-.5;
    float px_=max(span_.x/.74,.012);
    float fine_=1.-smoothstep(.16,.44,px_);
    float rise_=(m_.y+2.4*sag_)/STILL_TIER;
    // 턱은 벽 앞에 선 사람의 것이다. 멀리서는 같은 간격의 가로줄이 사다리로 읽혀, 턱을 거두고 세로획으로 갈아 준다.
    float afar_=smoothstep(38.,105.,metres_);
    float tier_=(1.-smoothstep(.05,.16,span_.y/STILL_TIER))*(1.-afar_);
    float up_=fract(rise_)*STILL_TIER;   // 제 턱에서 위로
    float down_=STILL_TIER-up_;          // 윗단의 턱에서 아래로
    vec2 pick_=ss_hash(vec2(own_,floor(rise_)+1.));

    float round_=1.-4.*x_*x_;
    float side_=clamp(1.7*dot(normalize(vec2(nrm_.z,-nrm_.x)+vec2(.0001)),SS_SUN.xz),-1.,1.);
    float v_=.56+.21*broad_+.15*pull_+.10*(clamp(dot(nrm_,SS_SUN),-.2,1.)-.3);
    v_+=fine_*(.13*(round_-.62)+.12*side_*x_*2.);
    v_+=afar_*(.27*still_run(m_+vec2(5.,0.),mx_,my_,vec2(.040,.0085))+.15*still_run(m_+vec2(2.3,31.),mx_,my_,vec2(.095,.021)));
    // 턱 밑은 깊고, 그 아래 어깨가 볕을 받아 가장 밝다. 제 턱에 가까울수록 속이 비쳐 옥빛이 돈다.
    v_-=tier_*.40*(1.-smoothstep(.25,2.3,down_));
    v_+=tier_*(.15*smoothstep(1.7,3.1,down_)*(1.-smoothstep(3.6,6.2,down_))-.10*(1.-smoothstep(0.,1.3,up_)));
    if(fine_*tier_>.01){
        float long_=.35+3.3*pick_.x*pick_.x;
        float left_=clamp(1.-down_/long_,0.,1.);
        float half_=(.17+.25*pick_.y)*pow(left_,.50);
        float at_=x_-.22*(pick_.y-.5);
        float spike_=(1.-smoothstep(half_-px_,half_+px_,abs(at_)))*step(.004,left_)*fine_*tier_;
        float lit_=.60+.22*(1.-smoothstep(0.,.75,abs(at_/max(half_,.02)-.35*side_)))+.18*(1.-left_)+.08*pull_;
        v_=mix(v_,lit_,spike_);
    }
    c_=still_ramp(v_);
    // 가장자리의 얼음은 얇다. 기둥 끝마다 뾰족하게 물러나고 그 사이로 언 바위가 드러난다.
    glaze_=smoothstep(-.02,.42,rim_+.16*pull_);
    return smoothstep(0.,.14,rim_-1.05*abs(x_)*(.35+pick_.x)*fine_+.34*broad_-.16);
}
#endif

// ---- 땅에 쌓인 눈 ----
#ifdef STILL_LAND
varying float still_up; // 이 자리의 눈이 원래 땅 위로 솟은 높이(m)

// 눈밭의 결까지 더한 높이. 그물보다 잔 굴곡은 볕의 방향으로만 읽힌다.
float still_swell(vec2 p_){
    float fine_=clamp((textureLod(paper,still_lee(p_)*vec2(.031,.083)+vec2(.47,.09),4.).r-.57)*6.,-1.,1.);
    return still_heap(p_,bounds)+.055*still_level(vec3(p_.x,0.,p_.y))*fine_;
}
vec3 still_tilt(vec3 n_,vec3 at_,float metres_){
    float take_=smoothstep(.70,.88,n_.y)*(1.-smoothstep(70.,130.,metres_));
    if(take_<.01)return n_;
    const float e_=.65;
    float a_=still_swell(at_.xz);
    vec2 g_=vec2(still_swell(at_.xz+vec2(e_,0.))-a_,still_swell(at_.xz+vec2(0.,e_))-a_)/e_;
    return normalize(n_-1.5*take_*vec3(g_.x,0.,g_.y));
}
// 적설에 따라 눈이 앉는 문턱을 옮긴다. M에서는 볕 든 둔덕의 마른 풀이 드러나고 O에서는 바람 맞는 마루만 벗겨진다.
float still_more(float level_){
    return .60*level_-.37;
}
// 벼랑의 큰 여백. 1이면 바위가 드러난 자리, -1이면 눈이 넓게 붙은 자리다. 스무 걸음 안팎의 덩어리로 갈려
// 붓자국이 벽 전체에 고른 줄무늬로 서지 않는다. 떨어지는 눈과 들러붙은 눈이 같은 여백을 읽는다.
float still_bare(vec3 at_){
    return clamp((textureLod(paper,vec2(.0118*(at_.x-at_.z),.0068*at_.y)+vec2(.13,.37),5.).r-.57)*9.,-1.,1.);
}
// 가파른 땅에 남는 눈의 몫. 서서 버틸 수 없는 비탈부터 떨어지는 쪽으로 바위가 길게 드러난다.
float still_shed(vec3 at_,vec3 dx_,vec3 dy_,vec3 nrm_,float metres_){
    float cut_=1.-smoothstep(.715,.800,nrm_.y);
    if(cut_<.01)return 1.;
    float fall_=1.25*ss_sujik(at_+vec3(9.1,2.7,31.3),dx_,dy_,ss_flank(nrm_),vec2(4.2,26.),metres_);
    return 1.-.92*cut_*smoothstep(-.10,.26,.46*fall_+.80*still_bare(at_));
}
// 한낮의 붓이 칠한 눈밭 위에 바람결, 눈 덩이의 턱, 밟힌 자국, 벼랑에 들러붙은 눈을 얹는다. 아직 공기를 덮지 않은 색이다.
// snow_ 눈의 몫, path_ 길의 몫, soil_ 흙이 덮은 몫, hand_ 한지의 wash·stroke·fibre·mass
void still_drift(vec3 at_,vec3 dx_,vec3 dy_,vec3 nrm_,float metres_,float level_,float snow_,float path_,float soil_,vec4 hand_,
                 inout vec3 lit_,inout vec3 dark_){
    float near_=1.-smoothstep(45.,120.,metres_);
    float flat_=smoothstep(.72,.92,nrm_.y);
    // 눈이 반쯤 덮인 자리는 풀빛과 하늘빛이 섞여 옥색과 분홍 얼룩이 된다. 색을 거두고 밝기만 남긴다.
    float half_=4.*snow_*(1.-snow_);
    lit_=mix(lit_,dot(lit_,STILL_LUM)*vec3(1.,1.,.985),.80*half_);
    dark_=mix(dark_,dot(dark_,STILL_LUM)*vec3(.945,1.,1.055),.80*half_);
    lit_=mix(lit_,still_calm(lit_,.70),snow_);
    dark_=mix(dark_,still_calm(dark_,.62),snow_);
    // 눈이 걷힌 데는 젖은 흙이 아니라 누운 풀이다. 볏짚빛에 묵은 올리브가 섞인다.
    float turf_=(1.-snow_)*soil_*(1.-path_)*flat_*(wall?0.:1.);
    vec3 hay_=mix(vec3(.985,1.060,.680),vec3(1.130,1.015,.660),smoothstep(-.35,.40,hand_.y+.5*hand_.x));
    lit_=mix(lit_,(dot(lit_,STILL_LUM)*.80+.17)*hay_,.72*turf_);
    dark_=mix(dark_,dot(dark_,STILL_LUM)*mix(hay_,vec3(.88,1.01,1.04),.58),.60*turf_); // 그늘의 볏짚은 하늘빛에 식는다

    // 바람결. 등진 쪽으로 길게 끈 옅은 붓이고 깊은 눈일수록 또렷하다.
    if(near_*flat_*snow_>.02){
        vec2 m_=still_lee(at_.xz).yx;
        vec2 mx_=still_lee(dx_.xz).yx;
        vec2 my_=still_lee(dy_.xz).yx;
        float comb_=ss_stroke(m_+vec2(.35*hand_.x,0.),mx_,my_,metres_,3.4);
        float dent_=smoothstep(-.25,.95,-comb_)*near_*flat_*snow_*(1.-.7*path_)*mix(.20,1.,level_);
        lit_*=mix(vec3(1.),vec3(.895,.932,.965),dent_);
        dark_*=mix(vec3(1.),vec3(.925,.950,.975),dent_);
        // 밟힌 눈. 길은 한 톤 눌리고 발자국이 잔 붓점으로 엇갈려 찍힌다.
        vec2 walk_=at_.xz*mat2(vec2(.83,.56),vec2(-.56,.83))*3.3+.35*hand_.yz;
        float tread_=max(ss_dot_cell(walk_,.25),.8*ss_dot_cell(walk_.yx*.83+vec2(7.3,2.9),.22))*(1.-smoothstep(8.,22.,metres_));
        tread_*=smoothstep(.35,.75,path_)*snow_;
        vec3 press_=mix(vec3(1.),vec3(.850,.900,.945),path_*smoothstep(.25,.85,level_));
        press_*=mix(vec3(1.),vec3(.770,.840,.905),.75*tread_);
        lit_*=mix(vec3(1.),press_,snow_);
        dark_*=mix(vec3(1.),press_,.8*snow_);
    }
    // 눈이 끊기는 자리의 턱. 풀과 바위 쪽으로 좁은 그늘이 져 한 겹의 두께가 선다.
    float lip_=smoothstep(.10,.38,snow_)*(1.-smoothstep(.48,.86,snow_))*near_*mix(.25,1.,level_)*(1.-.8*path_);
    lit_*=mix(vec3(1.),vec3(.700,.785,.870),.70*lip_);
    dark_*=mix(vec3(1.),vec3(.820,.875,.925),.70*lip_);
    // 길가에 쌓인 눈의 둑. 길에서 눈밭으로 오르는 비탈을 한 톤 눌러 높이를 세우고, 볕을 등진 쪽을 더 누른다.
    if(!wall&&near_*snow_>.02){
        vec2 uv_=(at_.xz-bounds.xy)/bounds.zw;
        vec2 cell_=2.*vec2(1.)/bounds.zw;
        float open_=textureLod(drift,uv_,0.).r;
        vec2 rise_=vec2(textureLod(drift,uv_+vec2(cell_.x,0.),0.).r-textureLod(drift,uv_-vec2(cell_.x,0.),0.).r,
            textureLod(drift,uv_+vec2(0.,cell_.y),0.).r-textureLod(drift,uv_-vec2(0.,cell_.y),0.).r);
        float bank_=smoothstep(.06,.34,open_+.12*hand_.y)*(1.-smoothstep(.50,.92,open_+.12*hand_.y))*smoothstep(.10,.50,length(rise_));
        float away_=smoothstep(-.35,.55,dot(rise_,SS_SUN.xz)/max(length(rise_),.001));
        bank_*=near_*flat_*snow_*smoothstep(.18,.70,level_)*(.40+.60*away_);
        lit_*=mix(vec3(1.),vec3(.800,.868,.930),bank_);
        dark_*=mix(vec3(1.),vec3(.880,.920,.955),bank_);
    }

    // 흰 것은 눈이다. 선 바위는 그 뒤에서 두 단 가라앉아 눈밭을 받친다.
    float steep_=(1.-smoothstep(.62,.86,nrm_.y))*(1.-snow_);
    lit_*=mix(vec3(1.),vec3(.836,.838,.902),steep_); // 풀빛이 돌지 않게 초록을 눌러 잿빛 화강암으로 가라앉힌다
    dark_*=mix(vec3(1.),vec3(.830,.885,.970),steep_);
    // 벼랑에 들러붙은 눈. 바람을 맞는 면에 붓이 위에서 아래로 끊기며 남는다. 등반면의 바위결은 늘 절반 넘게 드러난다.
    float cling_=smoothstep(.34,.80,level_)*steep_;
    if(cling_>.02){
        float fall_=1.25*ss_sujik(at_+vec3(17.3,5.1,43.7),dx_,dy_,ss_flank(nrm_),vec2(5.8,31.),metres_);
        float seat_=smoothstep(.30,.62,.33*fall_-.66*still_bare(at_)+.16*hand_.z+.34*still_face(nrm_)+.42*nrm_.y+.30*level_-.20);
        // 먹이 깊은 틈에는 눈이 붙지 못한다. 흰 자리에도 획이 남아 벽이 빈 종이로 뜨지 않는다.
        cling_*=.86*seat_*mix(.16,1.,smoothstep(.26,.56,dot(lit_,STILL_LUM)));
        lit_=mix(lit_,vec3(.945,.955,.955),cling_);
        dark_=mix(dark_,vec3(.600,.690,.790),cling_);
    }
}
#endif

// 한낮의 볕 식(ss_direct)에 넘기기 전에 두 색을 이 철의 것으로 고친다. 두 색은 부른 자리의 변수에 그대로 남는다.
// 눈보라는 보는 이가 선 높이를 따라 세진다. 볕과 그늘이 서로 다가서고, 먼 곳부터 바람에 쓸리는 눈발에 묻힌다.
void still_gale(vec3 at_,float metres_,vec3 lens_,float now_,inout vec3 lit_,inout vec3 dark_){
    float gale_=still_level(lens_);
    if(gale_<.02)return;
    dark_=mix(dark_,lit_*vec3(.850,.890,.935),.20*smoothstep(.36,1.,gale_));
    vec2 m_=still_lee(at_.xz);
    vec2 sheet_=vec2(m_.x-now_*mix(1.5,12.,gale_),at_.y+.32*m_.y)*vec2(.0040,.0072);
    float stir_=clamp((textureLod(paper,sheet_,4.+log2(max(metres_,40.)*.025)).r-.57)*6.,-1.,1.);
    float hide_=.72*smoothstep(.10,1.,gale_)*(1.-exp(-max(metres_-16.,0.)/mix(420.,190.,gale_)));
    hide_*=1.+.48*stir_*smoothstep(.2,.8,gale_);
    vec3 air_=mix(vec3(.815,.870,.920),vec3(.925,.945,.962),.5+.5*stir_);
    lit_=mix(lit_,air_,hide_);
    dark_=mix(dark_,air_,hide_);
}
// 이미 공기를 덮은 색 위에 눈을 얹는다. 얹는 눈에도 같은 공기를 덮는다.
void still_dust(float in_,vec3 cap_,vec3 hollow_,vec3 at_,float metres_,inout vec3 lit_,inout vec3 dark_){
    if(in_<.004)return;
    vec4 air_=ss_veil(at_,metres_);
    lit_=mix(lit_,mix(cap_,air_.rgb,air_.a),in_);
    dark_=mix(dark_,mix(hollow_,air_.rgb,air_.a),in_);
}
// 해를 등진 벼랑은 드리운 그늘이 닿지 않는 먼 데서도 한 덩어리의 쪽빛이다. 눈구름이 덮일수록 볕과 그늘이 다가서지만 O의 마루에서도 절반은 남는다.
void still_lean(inout vec3 lit_,vec3 dark_,vec3 nrm_,float level_){
    float sun_=smoothstep(-.14,.30,dot(normalize(nrm_),SS_SUN));
    lit_=mix(lit_,dark_,(1.-sun_)*mix(1.,.62,smoothstep(.35,1.,level_)));
}
vec3 still_ray(inout vec3 lit_,inout vec3 dark_,vec3 at_,vec3 nrm_,vec2 uv_,vec3 lens_,float now_){
    float metres_=length(at_-lens_);
    vec3 glow_=STILL_GLOW;
#if defined(STILL_TURF)
    lit_=still_rime(lit_);
    dark_=still_rime(dark_);
    // 휜 잎등과 이삭 끝에 얹힌 눈. 깊은 눈에서도 밀짚빛 절반은 남긴다.
    float fleck_=clamp((textureLod(paper,at_.xz*.18+at_.y*vec2(.11,.07),4.).r-.57)*6.,-1.,1.);
    float tuft_=smoothstep(0.,.26,.55*fleck_+.90*(fract(uv_.y)-.55)+still_level(at_)-.92)*(1.-smoothstep(40.,90.,metres_));
    still_dust(tuft_,STILL_CAP,STILL_HOLLOW*1.06,at_,metres_,lit_,dark_);
#elif defined(STILL_LAND)
    float rock_=wall?1.:1.-smoothstep(.66,.84,nrm_.y);
    // 벼랑은 볕도 희게 받는다. 원화의 벼랑은 회백색이고 따뜻한 빛은 눈과 마른 풀에만 남는다
    glow_=mix(glow_,vec3(1.085,1.110,1.135),rock_*mix(.62,.95,smoothstep(.1,.6,still_level(at_))));
    lit_=still_ground(lit_,.88,metres_,rock_);
    dark_=still_ground(dark_,.75,metres_,rock_);
    still_lean(lit_,dark_,nrm_,still_level(at_));
    vec3 c_;
    float bank_=0.;
    float glaze_=0.;
    float cover_=rims>0?still_fall(uv_,nrm_,metres_,c_,glaze_):still_rink(at_,nrm_,metres_,c_,bank_);
    vec3 cool_=mix(vec3(1.),vec3(.62,.79,.93),glaze_)*mix(vec3(1.),vec3(.76,.87,.96),bank_);
    lit_*=cool_;
    dark_*=mix(vec3(1.),cool_,.75);
    if(cover_>.003){
        vec4 air_=ss_veil(at_,metres_);
        lit_=mix(lit_,mix(c_,air_.rgb,.86*air_.a),cover_);
        dark_=mix(dark_,mix(c_*vec3(.660,.790,.930)+vec3(.010,.018,.032),air_.rgb,.86*air_.a),cover_);
    }
#elif defined(STILL_BARK)
    lit_=still_pale(lit_,.40);
    dark_=still_pale(dark_,.26);
    // 줄기에 들러붙은 눈. 누운 가지의 등에 얹히고, 선 줄기는 바람을 맞는 쪽만 세로로 희다.
    vec3 n_=normalize(nrm_);
    float level_=still_level(at_);
    float grain_=clamp((textureLod(paper,vec2(.73*uv_.x+.11*at_.x,.19*at_.y+.07*at_.z),3.).r-.57)*6.,-1.,1.);
    float lid_=smoothstep(.30,.56,n_.y+.24*grain_-.42+.62*level_);
    float blow_=.86*smoothstep(.40,.72,still_face(n_)*(1.-abs(n_.y))+.46*grain_-.95+.80*level_);
    float key_=smoothstep(-.20,.50,dot(n_,SS_SUN));
    still_dust(max(lid_,blow_)*(1.-smoothstep(120.,220.,metres_)),mix(STILL_HOLLOW,STILL_CAP,key_),STILL_HOLLOW*.97,at_,metres_,lit_,dark_);
#elif defined(STILL_PINE)
    lit_=still_calm(still_pale(lit_,.40),.45);
    dark_=still_calm(still_pale(dark_,.26),.45);
#elif defined(STILL_STONE)
    lit_=still_calm(still_pale(lit_,.60),.60);
    dark_=still_calm(still_pale(dark_,.40),.55);
#elif defined(STILL_LINK)
    lit_=still_pale(lit_,.46);
    dark_=still_pale(dark_,.30);
#else
    lit_=still_pale(lit_,.46);
    dark_=still_pale(dark_,.30);
    // 잎 진 가지와 떨기나무. 마루로 갈수록 잔가지마다 눈꽃이 핀다.
    float fleck_=clamp((textureLod(paper,at_.xz*.16+at_.y*vec2(.13,.09),4.).r-.57)*6.,-1.,1.);
    float bloom_=.94*smoothstep(0.,.32,.52*fleck_+.34*normalize(nrm_).y+1.12*still_level(at_)-.80);
    still_dust(bloom_*(1.-smoothstep(130.,240.,metres_)),STILL_CAP,STILL_HOLLOW*1.02,at_,metres_,lit_,dark_);
#endif
    still_gale(at_,metres_,lens_,now_,lit_,dark_);
    return ss_direct(lit_,dark_)*(glow_/SS_GLOW);
}
#endif
