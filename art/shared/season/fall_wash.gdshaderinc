// 폭포가 적신 바위의 먹. fall_wash.gd가 적어 둔 물줄기 둘레의 바위에만 선다.
// The same indigo that wet.gdshaderinc grinds for the fall of D, laid along the real course
// of every other fall. Paint only: no normal, depth or collision changes, and a map without a
// fall leaves at the first line.
//
// 옅은 먹, 중간 먹, 진한 먹을 물가로 갈수록 겹친다. 겹마다 다른 데서 풀려 층이 지지 않고, 그 위로
// 세로 붓결이 흘러내리다 끊긴다. Every mark is measured on the rock in metres. Only the size of
// the brush follows ss_page(), as it does on every other wall of the valley.
const int FW_KNOTS=12;
uniform int fall_count=0;
uniform vec4 fall_course[48]; // 낙차마다 열두 마디. 물줄기의 x, z와 오른쪽, 왼쪽으로 먹이 풀리는 데까지의 거리
uniform vec4 fall_gauge[4];   // 머리의 높이, 발치의 높이, 물의 반폭, 씨
uniform vec4 fall_way[4];     // 물이 나가는 쪽의 왼쪽(x, z)과 나가는 쪽(x, z)

// 세 단의 청회색 먹. 볕 든 미색 바위에 얹으면 D의 폭포 옆 바위에서 읽은 세 색이 된다.
const vec3 FW_ROCK=vec3(.92,.84,.735);
const vec3 FW_PALE=vec3(.72,.86,.98); // 옅은 먹은 물보다 돌에 가깝다. 여기까지 푸르면 장마에서 세 단이 한 덩어리로 가라앉는다
const vec3 FW_MID=vec3(.385,.600,.850);
const vec3 FW_DEEP=vec3(.240,.435,.665);

// 푸른 바위나 그늘에 겹쳐도 쪽빛에 머문다. 남보라로 넘어가지 않는다.
vec3 fw_indigo(vec3 c_,vec2 least_){
    return max(c_,c_.b*vec3(least_,1.));
}
// 바위에 스민 얼룩. 거리와 상관없이 늘 같은 자리에 같은 크기로 있다. x_: 벽이 x쪽을 보는 정도.
float fw_stain(vec3 at_,float x_,vec2 size_,float soft_){
    float v_=0.;
    if(x_>.01)v_+=x_*textureLod(paper,ss_plumb(at_.zy,size_),soft_).r;
    if(x_<.99)v_+=(1.-x_)*textureLod(paper,ss_plumb(at_.xy,size_),soft_).r;
    return clamp((v_-.57)*mix(3.9,8.,clamp(soft_/5.,0.,1.)),-1.,1.);
}
// x: 물가에서 0, 먹이 다 풀리는 데서 1. y: 번짐의 크기. 큰 폭포가 1이고 낮은 여울은 작다. z: 씨. w: 물 머리 위로 솟은 높이(m).
// down_: 머리에서 0, 발치에서 1.
vec4 fw_near(vec3 at_,out float down_){
    vec4 best_=vec4(9.,1.,0.,0.);
    down_=0.;
    for(int i_=0;i_<fall_count;i_++){
        vec4 g_=fall_gauge[i_];
        float s_=(g_.x-at_.y)/(g_.x-g_.y);
        float k_=clamp(s_,0.,1.)*float(FW_KNOTS-1);
        int n_=min(int(k_),FW_KNOTS-2);
        vec4 c_=mix(fall_course[i_*FW_KNOTS+n_],fall_course[i_*FW_KNOTS+n_+1],k_-float(n_));
        vec2 d_=at_.xz-c_.xy;
        if(dot(d_,d_)>3600.)continue;
        float across_=dot(d_,fall_way[i_].xy);
        float size_=clamp(.125*sqrt(max(g_.x-g_.y,0.)),.26,1.2);
        float reach_=(across_>0.?c_.w:c_.z)-g_.z;
        // 벼랑의 머리에서는 물가만 젖고 내려가며 벌어진다. 발치에서는 물보라가 한 번 더 벌린다.
        // 낮은 여울은 곁의 바위가 물 머리보다 높으므로 머리에서 좁히지 않는다.
        reach_*=mix(mix(1.,.50,smoothstep(.40,.70,size_)),1.,smoothstep(0.,.35,s_))*(1.+.20*smoothstep(.70,1.,s_));
        // 양옆을 같은 폭으로 물들이면 물줄기 둘레에 검은 띠가 선다. 한쪽에는 먹을 오래 머물리고 맞은쪽은 먼저 풀어 볕을 들인다.
        reach_*=mix(.60,1.06,smoothstep(-.9,.9,(g_.w<.5?across_:-across_)/max(g_.z,.5)));
        float above_=max(at_.y-g_.x,0.);
        // 폭포를 등진 앞쪽 둔덕까지는 따라 나오지 않게, 물이 나가는 쪽으로는 더 빨리 푼다.
        vec3 off_=vec3(max(abs(across_)-g_.z,0.),
            1.35*max(abs(dot(d_,fall_way[i_].zw))-1.6,0.),
            above_+max(g_.y-3.-at_.y,0.));
        float e_=length(off_)/max(reach_,.5);
        if(e_<best_.x){best_=vec4(e_,size_,g_.w,above_);down_=clamp(s_,0.,1.);}
    }
    return best_;
}
// rock_: 드러난 바위의 몫. 흙, 풀, 눈, 길은 0이라 물들지 않는다. 돌려주는 값은 앉은 먹의 양 0..1이다.
float fw_soak(vec3 at_,vec3 dx_,vec3 dy_,vec3 nrm_,float metres_,float rock_,inout vec3 lit_,inout vec3 dark_){
    if(fall_count==0||rock_<.004)return 0.;
    float down_;
    vec4 near_=fw_near(at_,down_);
    if(near_.x>1.6)return 0.;
    float x_=ss_flank(nrm_);
    vec3 p_=at_+vec3(31.,17.,23.)*near_.z;

    float tide_=fw_stain(p_,x_,vec2(38.,150.)*near_.y,4.5);
    float tongue_=fw_stain(p_+vec3(7.3,0.,5.1),x_,vec2(17.,96.)*near_.y,3.);
    float run_=fw_stain(p_+vec3(2.9,11.,8.7),x_,vec2(8.5,64.)*near_.y,2.);
    float stroke_=ss_sujik(p_,dx_,dy_,x_,vec2(5.2,27.),metres_);
    float hair_=ss_sujik(p_+vec3(1.7,9.,4.1),dx_,dy_,x_,vec2(2.3,15.),metres_);

    // 흙이나 풀이 섞이기 시작하면 먹도 거기서부터 묽다.
    float q_=near_.x+.8*(1.-rock_);
    float pale_=1.-smoothstep(.50,1.10,q_+.26*tide_+.17*tongue_+.05*stroke_);
    float mid_=1.-smoothstep(.06,.54,q_+.18*tide_-.22*tongue_+.10*run_+.06*stroke_);
    // 가장 진한 먹은 물가를 따라 군데군데만 고인다. 물 양쪽을 고르게 메우면 폭포가 검은 판에 붙은 띠가 된다.
    float deep_=1.-smoothstep(-.04,.30,q_+.14*tide_+.16*tongue_-.15*run_+.07*stroke_);
    // 물 머리 위로 솟은 바위는 젖지 않는다. 옅은 먹만 조금 타고 오르다 풀린다.
    float dry_=near_.w+1.3*run_+.9*tongue_;
    mid_*=1.-.8*smoothstep(-.4,3.4,dry_);
    deep_*=1.-smoothstep(-.9,2.2,dry_);
    // 진한 먹은 머리와 허리에 있고 발치로 갈수록 묽어진다. 물보라가 이는 데서는 바위가 옅게 물러난다.
    float mist_=smoothstep(.50,1.,down_+.14*tide_+.10*tongue_)*smoothstep(.40,.70,near_.y);
    mid_*=1.-.42*mist_;
    deep_*=1.-.72*mist_;

    // 물감을 겹쳐 바위의 먹선은 쪽빛으로 남긴다. 물가로 갈수록 그 결이 잠겨, 떨어지는 것은 물뿐이다.
    vec3 glaze_=mix(mix(mix(vec3(1.),FW_PALE,.86*pale_),FW_MID,mid_),FW_DEEP,deep_);
    float own_=dot(lit_,vec3(.30,.55,.15));
    vec3 c_=vec3(mix(lit_.r,min(lit_.r,1.10*lit_.g),pale_),lit_.gb)*glaze_;
    vec3 calm_=FW_ROCK*glaze_*(1.+.30*(own_-.74));
    c_=mix(c_,calm_,max(.34*mid_,.70*deep_));
    // 젖은 자리의 잔 붓결. 먹 안에서만 두 색으로 갈리고, 군데군데 고요한 바탕을 남긴다.
    float fleck_=smoothstep(-.05,.20,hair_+.35*stroke_);
    c_*=mix(vec3(1.),mix(vec3(.75,.82,.87),vec3(1.14,1.12,1.09),fleck_),max(.45*mid_,.80*deep_)*(.45+.55*smoothstep(-.45,.30,tongue_-.6*run_)));

    // 먹을 실은 붓이 내려가다 마르며 끊긴다. 물에서 멀수록 획이 드물다.
    float bar_=mix(.08,.82,smoothstep(.10,1.05,q_+.16*tide_+.10*tongue_));
    float mark_=smoothstep(bar_,bar_+.20,-stroke_-.45*hair_)*(1.-smoothstep(.92,1.22,q_+.2*tide_));
    c_=mix(c_,min(c_*vec3(.44,.57,.72),vec3(.155,.275,.400)),.76*mark_);

    float hold_=smoothstep(0.,.45,rock_);
    lit_=mix(lit_,fw_indigo(c_,vec2(.46,.73)),hold_);
    dark_=mix(dark_,fw_indigo(ss_shade(lit_,0.),vec2(.44,.70)),hold_*clamp(1.5*max(pale_,mark_),0.,1.));
    return hold_*max(max(.40*pale_,.75*mid_),max(deep_,.75*mark_));
}
